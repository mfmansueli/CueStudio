//
//  CaptureEngine.swift
//  Cue Studio
//

import AVFoundation

/// Owns the capture session. Runs on its own serial queue (the actor's executor) because starting
/// and configuring a session blocks, and must never happen on the main thread.
actor CaptureEngine {
    nonisolated let session = AVCaptureSession()

    private let queue = DispatchSerialQueue(label: "studio.cue.capture")
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    private let movieOutput = AVCaptureMovieFileOutput()
    /// Hands the microphone audio (and its level) to Voice follow while it listens. Sits next to
    /// the movie output (both may be active together since iOS 16), so the recording is untouched.
    private let audioDataOutput = AVCaptureAudioDataOutput()
    private let audioTap = AudioBufferTap()
    private let audioQueue = DispatchSerialQueue(label: "studio.cue.capture.audio")
    /// Small frames for the live background preview, next to the movie output (both at once since
    /// iOS 16); only added while a background effect is on.
    private let videoDataOutput = AVCaptureVideoDataOutput()
    private let backgroundFeed = BackgroundPreviewFeed()
    private let videoQueue = DispatchSerialQueue(label: "studio.cue.capture.video")
    private var mirrorsPreview = false
    private var videoInput: AVCaptureDeviceInput?
    private var activeLens: CameraLens?
    private var isConfigured = false
    private var hasAudioInput = false
    private var recordingDelegate: RecordingDelegate?
    /// Told when a take ends without Stop (storage full, an interruption).
    private var endedByItself: (@Sendable (RecordedClip?, RecordingEndReason) -> Void)?

    func setRecordingEndedHandler(_ handler: (@Sendable (RecordedClip?, RecordingEndReason) -> Void)?) {
        endedByItself = handler
    }

    /// Unique ID of the camera in use, for the preview's rotation coordinator.
    var activeDeviceID: String? { videoInput?.device.uniqueID }

    // MARK: - Devices

    /// The lenses this device has now (`CameraDiscovery`).
    func availableLenses() -> [CameraLens] {
        CameraDiscovery.cameras().map(\.lens)
    }

    /// The name of each lens's camera ("FaceTime HD Camera", a USB camera's own).
    func cameraNames() -> [CameraLens: String] {
        Dictionary(uniqueKeysWithValues: CameraDiscovery.cameras().map { ($0.lens, $0.device.localizedName) })
    }

    // MARK: - Session

    /// Configures inputs and outputs and starts the session. Returns the lens actually in use.
    func start(settings: CameraSettings, includeAudio: Bool) throws -> CameraLens {
        // Cue sets up the audio session itself: left to the capture session, it resets the input
        // picked in Audio Input and leaves Bluetooth mics (AirPods) out. Every start, because
        // Studio mode's meter changes the session in between.
        session.automaticallyConfiguresApplicationAudioSession = false
        if includeAudio {
            try? AudioRoute.configureForCapture()
            AudioRoute.prefer(inputID: settings.microphoneID)
        }
        session.beginConfiguration()
        if !isConfigured {
            session.sessionPreset = .high
            // The audio device records from whichever input the audio session routes.
            if includeAudio,
               let microphone = AVCaptureDevice.default(for: .audio),
               let input = try? AVCaptureDeviceInput(device: microphone),
               session.canAddInput(input) {
                session.addInput(input)
                hasAudioInput = true
                if session.canAddOutput(audioDataOutput) {
                    audioDataOutput.setSampleBufferDelegate(audioTap, queue: audioQueue)
                    session.addOutput(audioDataOutput)
                }
            }
            if session.canAddOutput(movieOutput) {
                session.addOutput(movieOutput)
            }
            isConfigured = true
        }
        let lens: CameraLens
        do {
            lens = try useLens(settings.lens)
        } catch {
            session.commitConfiguration()
            throw error
        }
        configureFormat(settings)
        configureConnection(settings)
        session.commitConfiguration()
        if !session.isRunning {
            session.startRunning()
        }
        return lens
    }

    /// Applies changed settings to the running session. Returns the lens in use.
    /// Starts (or stops, with nil) the live background preview, drawing `render` on each frame for
    /// `handler`. Returns whether the camera can give frames next to the recording; never changes
    /// anything while recording.
    func setBackgroundPreview(_ render: BackgroundRender?, mirrored: Bool, handler: (@Sendable (CGImage) -> Void)?) -> Bool {
        guard !movieOutput.isRecording else { return session.outputs.contains(videoDataOutput) }
        mirrorsPreview = mirrored
        guard let render, let handler else {
            backgroundFeed.configure(render: nil, handler: nil)
            if session.outputs.contains(videoDataOutput) {
                session.beginConfiguration()
                session.removeOutput(videoDataOutput)
                session.commitConfiguration()
            }
            return true
        }
        if !session.outputs.contains(videoDataOutput) {
            session.beginConfiguration()
            guard session.canAddOutput(videoDataOutput) else {
                session.commitConfiguration()
                return false
            }
            Self.configureForPreview(videoDataOutput)
            videoDataOutput.setSampleBufferDelegate(backgroundFeed, queue: videoQueue)
            session.addOutput(videoDataOutput)
            session.commitConfiguration()
        }
        configurePreviewConnection()
        backgroundFeed.configure(render: render, handler: handler)
        return true
    }

    /// Small BGRA frames, late ones dropped. Preview-sized buffers can only be asked for once the
    /// output stops choosing its own dimensions: in the other order AVFoundation throws an
    /// Objective-C exception and the app stops (turning on a background on an iPhone 15 Pro).
    nonisolated static func configureForPreview(_ output: AVCaptureVideoDataOutput) {
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.alwaysDiscardsLateVideoFrames = true
        output.automaticallyConfiguresOutputBufferDimensions = false
        output.deliversPreviewSizedOutputBuffers = true
    }

    /// The preview frames upright (the app is portrait) and mirrored like the preview layer.
    private func configurePreviewConnection() {
        guard let connection = videoDataOutput.connection(with: .video) else { return }
        if connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
        if connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = mirrorsPreview
        }
    }

    func apply(settings: CameraSettings) -> CameraLens? {
        guard isConfigured, !movieOutput.isRecording else { return activeLens }
        if hasAudioInput {
            AudioRoute.prefer(inputID: settings.microphoneID)
        }
        session.beginConfiguration()
        _ = try? useLens(settings.lens)
        configureFormat(settings)
        configureConnection(settings)
        session.commitConfiguration()
        configurePreviewConnection()
        return activeLens
    }

    /// Starts the session again after a runtime error. False when it doesn't run.
    func restart() -> Bool {
        guard isConfigured else { return false }
        if !session.isRunning { session.startRunning() }
        return session.isRunning
    }

    func stop() {
        if session.isRunning {
            session.stopRunning()
        }
    }

    /// Switches the video input, falling back to another camera when this device doesn't have the lens now (`CameraLens.fallback`).
    /// The same lens can be another camera than before (another one plugged in), which is switched to like a lens.
    private func useLens(_ lens: CameraLens) throws -> CameraLens {
        let cameras = CameraDiscovery.cameras()
        let available = cameras.map(\.lens)
        let target = available.contains(lens) ? lens : (lens.fallback(among: available) ?? lens)
        guard let device = cameras.first(where: { $0.lens == target })?.device else { throw CaptureEngineError.noCamera }
        if target == activeLens, videoInput?.device.uniqueID == device.uniqueID { return target }
        let input = try AVCaptureDeviceInput(device: device)
        if let videoInput { session.removeInput(videoInput) }
        guard session.canAddInput(input) else {
            if let videoInput { session.addInput(videoInput) }
            throw CaptureEngineError.cannotUseCamera
        }
        session.addInput(input)
        videoInput = input
        activeLens = target
        return target
    }

    private func configureFormat(_ settings: CameraSettings) {
        guard let device = videoInput?.device else { return }
        let candidates = device.formats.map { format in
            let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            let subtype = CMFormatDescriptionGetMediaSubType(format.formatDescription)
            return CaptureFormatCandidate(
                width: Int(dimensions.width),
                height: Int(dimensions.height),
                maxFrameRate: format.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 0,
                isStandardPixelFormat: subtype == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
                    || subtype == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
            )
        }
        guard let index = CaptureFormatSelector.bestIndex(in: candidates, resolution: settings.resolution, frameRate: settings.frameRate) else { return }
        let format = device.formats[index]
        let frameDuration = CMTime(value: 1, timescale: CMTimeScale(settings.frameRate.rawValue))
        do {
            try device.lockForConfiguration()
            if device.activeFormat != format { device.activeFormat = format }
            device.activeVideoMinFrameDuration = frameDuration
            device.activeVideoMaxFrameDuration = frameDuration
            device.unlockForConfiguration()
        } catch {
            // The previous format keeps working; nothing else to do.
        }
    }

    private func configureConnection(_ settings: CameraSettings) {
        guard let connection = movieOutput.connection(with: .video) else { return }
        if connection.isVideoStabilizationSupported {
            connection.preferredVideoStabilizationMode = settings.stabilization ? .auto : .off
        }
        let codec: AVVideoCodecType = settings.codec == .hevc ? .hevc : .h264
        if movieOutput.availableVideoCodecTypes.contains(codec) {
            movieOutput.setOutputSettings([AVVideoCodecKey: codec], for: connection)
        }
    }

    // MARK: - Recording

    func startRecording(to url: URL, rotationAngle: CGFloat) throws {
        guard !movieOutput.isRecording else { return }
        guard let connection = movieOutput.connection(with: .video), connection.isActive else {
            throw CaptureEngineError.notRunning
        }
        if connection.isVideoRotationAngleSupported(rotationAngle) {
            connection.videoRotationAngle = rotationAngle
        }
        let delegate = RecordingDelegate(resolution: deliveredResolution, frameRate: deliveredFrameRate)
        delegate.setEndedByItself(endedByItself)
        recordingDelegate = delegate
        movieOutput.startRecording(to: url, recordingDelegate: delegate)
    }

    /// The format the camera records in now, which can be smaller than the one asked for (`CaptureFormatSelector` falls back).
    private var deliveredResolution: VideoResolution? {
        guard let format = videoInput?.device.activeFormat else { return nil }
        let size = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
        return VideoResolution.nearest(shortSide: CGFloat(min(size.width, size.height)))
    }

    private var deliveredFrameRate: FrameRate? {
        guard let duration = videoInput?.device.activeVideoMinFrameDuration, duration.isValid, duration.seconds > 0 else { return nil }
        return FrameRate.nearest(to: 1 / duration.seconds)
    }

    func stopRecording() async -> RecordedClip? {
        guard let delegate = recordingDelegate else { return nil }
        delegate.markStopRequested()
        if movieOutput.isRecording {
            movieOutput.stopRecording()
        }
        let clip = await delegate.waitUntilFinished()
        recordingDelegate = nil
        return clip
    }

    /// Sends the microphone audio to `handler` on the capture audio queue. Nil stops it.
    nonisolated func setAudioHandler(_ handler: (@Sendable (AVAudioPCMBuffer) -> Void)?) {
        audioTap.setHandler(handler)
    }

    /// Sends each microphone buffer's level to `handler` as it arrives, on the capture audio
    /// queue. It's the audio the movie records, so the level is the take's. Nil stops it.
    nonisolated func setLevelHandler(_ handler: (@Sendable (AudioLevelSample) -> Void)?) {
        audioTap.setLevelHandler(handler)
    }
}
