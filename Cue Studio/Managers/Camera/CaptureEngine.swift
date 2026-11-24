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
    /// The angle the preview layer turns the image by (`CameraPreviewUIView`): the background effect's frames lie the same way.
    private var previewRotationAngle: CGFloat = 90
    /// The frame rate the settings ask for; the camera runs slower while it is under pressure (`CameraPressure`).
    private var askedFrameRate: FrameRate?
    private var pressure = CameraPressure.normal
    private var pressureObservation: NSKeyValueObservation?
    /// Told when the camera's pressure changes, so the camera area can say it needs to cool down.
    private var pressureHandler: (@Sendable (CameraPressure) -> Void)?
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

    func setPressureHandler(_ handler: (@Sendable (CameraPressure) -> Void)?) {
        pressureHandler = handler
    }

    /// The formats of the camera in use, for what it can record (`CaptureFormatSelector.recordableResolution`).
    var formatCandidates: [CaptureFormatCandidate] {
        videoInput.map { Self.candidates(of: $0.device) } ?? []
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
            // In a window beside another app (Split View, Stage Manager, Slide Over) the camera keeps running instead of pausing: iPadOS
            // 16 and later allow it without an entitlement. Where it isn't supported the session says so (`CameraInterruption.multitasking`).
            if session.isMultitaskingCameraAccessSupported {
                session.isMultitaskingCameraAccessEnabled = true
            }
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

    /// The preview layer turned (the interface in landscape on an iPad): the effect's frames follow it.
    func setPreviewRotationAngle(_ angle: CGFloat) {
        guard angle != previewRotationAngle else { return }
        previewRotationAngle = angle
        configurePreviewConnection()
    }

    /// The preview frames turned like the preview layer (upright in portrait, across in landscape) and mirrored like it.
    private func configurePreviewConnection() {
        guard let connection = videoDataOutput.connection(with: .video) else { return }
        if connection.isVideoRotationAngleSupported(previewRotationAngle) { connection.videoRotationAngle = previewRotationAngle }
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
        observePressure(of: device)
        return target
    }

    // MARK: - System pressure

    /// Follows the camera's system pressure (`CameraPressure`): the frame rate steps down before the system has to stop the camera.
    private func observePressure(of device: AVCaptureDevice) {
        pressure = CameraPressure(level: device.systemPressureState.level)
        // KVO can fire on any thread: the handler is @Sendable and hops onto the engine.
        pressureObservation = device.observe(\.systemPressureState, options: [.new]) { @Sendable [weak self] device, _ in
            let pressure = CameraPressure(level: device.systemPressureState.level)
            Task { await self?.pressureChanged(to: pressure) }
        }
    }

    private func pressureChanged(to newPressure: CameraPressure) {
        guard newPressure != pressure else { return }
        pressure = newPressure
        applyFrameRate()
        pressureHandler?(newPressure)
    }

    /// The asked frame rate, or the slower one the pressure allows.
    private func applyFrameRate() {
        guard let device = videoInput?.device, let askedFrameRate else { return }
        let rate = pressure.frameRate(for: askedFrameRate)
        let frameDuration = CMTime(value: 1, timescale: CMTimeScale(rate.rawValue))
        guard device.activeVideoMinFrameDuration != frameDuration || device.activeVideoMaxFrameDuration != frameDuration else { return }
        do {
            try device.lockForConfiguration()
            device.activeVideoMinFrameDuration = frameDuration
            device.activeVideoMaxFrameDuration = frameDuration
            device.unlockForConfiguration()
        } catch {
            // The camera keeps its rate; the system steps in if the pressure keeps rising.
        }
    }

    private static func candidates(of device: AVCaptureDevice) -> [CaptureFormatCandidate] {
        device.formats.map { format in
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
    }

    private func configureFormat(_ settings: CameraSettings) {
        guard let device = videoInput?.device else { return }
        let candidates = Self.candidates(of: device)
        guard let index = CaptureFormatSelector.bestIndex(in: candidates, resolution: settings.resolution, frameRate: settings.frameRate) else { return }
        let format = device.formats[index]
        askedFrameRate = settings.frameRate
        // Under pressure the camera starts at the slower rate (`CameraPressure`).
        let frameDuration = CMTime(value: 1, timescale: CMTimeScale(pressure.frameRate(for: settings.frameRate).rawValue))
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
