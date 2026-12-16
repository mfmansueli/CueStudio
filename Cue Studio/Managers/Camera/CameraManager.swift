//
//  CameraManager.swift
//  Cue Studio
//

import AVFoundation

/// The camera, as screens see it: status, lenses and recording. The heavy lifting happens in
/// `CaptureEngine`, off the main thread.
@MainActor
@Observable
final class CameraManager: CameraControlling {
    private(set) var status: CameraStatus = .idle
    private(set) var isRecording = false
    private(set) var availableLenses: [CameraLens] = []
    /// The name of each lens's camera, for the lens list (`detail(of:)`).
    private(set) var cameraNames: [CameraLens: String] = [:]
    private(set) var activeLens: CameraLens?
    /// Unique ID of the camera in use.
    private(set) var activeDeviceID: String?
    /// The front camera is a TrueDepth one (Face ID): most iPads without Face ID have a plain one.
    private(set) var hasFrontTrueDepth = true

    /// Rotation for recorded video, kept current by the preview's rotation coordinator.
    var captureRotationAngle: CGFloat = 90
    /// Rotation the preview layer shows the image with, kept current by the preview's rotation coordinator: the background effect's frames
    /// follow it. Upright is 90° on most cameras and 0° on the front one of the iPhone 17 and later, which is mounted upright.
    var previewRotationAngle: CGFloat = 90 {
        didSet {
            guard previewRotationAngle != oldValue else { return }
            let angle = previewRotationAngle
            Task { await engine.setPreviewRotationAngle(angle) }
        }
    }
    /// The formats of the camera in use, once it runs: what it can really record (`recordableResolution`).
    private(set) var formatCandidates: [CaptureFormatCandidate] = []
    /// The camera's system pressure (`CameraPressure`): at `critical` the camera area says it needs to cool down.
    private(set) var pressure = CameraPressure.normal

    /// The background effect for this session's takes.
    private(set) var background = BackgroundEffect()
    /// The camera's frames with the effect, for the preview; nil when off or not drawn yet.
    private(set) var backgroundFrame: CGImage?
    /// Whether this camera can give frames for the live preview next to the recording.
    private(set) var showsBackgroundLive = true
    /// The camera stopped for a while (a call, another app, Split View, heat): the camera area says so, and the record button waits.
    private(set) var interruption: CameraInterruption?
    /// The session itself is interrupted (not only Cue saying the device is hot): only its end clears the message.
    @ObservationIgnored private var sessionInterrupted = false
    /// The session's interruption and error notices; the manager lives as long as the app.
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    /// The last start or stop asked for: each waits for the one before it, so the last one wins. Interleaved, a stop during a start (✕ right
    /// after Record, Selfie to Studio at once) left the session running behind a closed prompter, or `.running` over a stopped session, a
    /// black preview from then on; and a closing prompter's stop ended the session the next one just started (a queued "Record" shortcut).
    @ObservationIgnored private var lastSessionCall: Task<Void, Never>?
    /// What the open prompter asked the camera for, until it stops: a camera plugged in or out is applied to it (`camerasChanged`).
    @ObservationIgnored private var wantedSettings: CameraSettings?

    private let engine = CaptureEngine()

    /// A take ended without Stop (storage full, an interruption): the recorder files what was saved.
    var onRecordingEnded: (@MainActor (RecordedClip?, RecordingEndReason) -> Void)?

    /// For the preview layer only.
    var previewSession: AVCaptureSession { engine.session }

    init() {
        let center = NotificationCenter.default
        let session = engine.session
        observers = [
            center.addObserver(forName: AVCaptureSession.wasInterruptedNotification, object: session, queue: .main) { [weak self] note in
                let reason = (note.userInfo?[AVCaptureSessionInterruptionReasonKey] as? Int).flatMap(AVCaptureSession.InterruptionReason.init)
                MainActor.assumeIsolated {
                    self?.sessionInterrupted = true
                    self?.interruption = CameraInterruption(reason: reason)
                }
            },
            center.addObserver(forName: AVCaptureSession.interruptionEndedNotification, object: session, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.sessionInterrupted = false
                    self?.interruption = nil
                    self?.updatePressureInterruption()
                }
            },
            center.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: .main) { [weak self] note in
                let error = note.userInfo?[AVCaptureSessionErrorKey] as? AVError
                let message = error?.localizedDescription ?? String(localized: "Something went wrong with the camera.")
                MainActor.assumeIsolated {
                    guard let self else { return }
                    Task { await self.recover(message: message) }
                }
            },
        ]
        for name in [AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                guard (note.object as? AVCaptureDevice)?.hasMediaType(.video) == true else { return }
                MainActor.assumeIsolated {
                    guard let self else { return }
                    Task { await self.camerasChanged() }
                }
            })
        }
    }

    /// A camera was plugged in or out (a USB-C camera on an iPad; Continuity Camera or a USB one on a Mac, whose one lens is then the
    /// camera the system prefers): the lenses are listed again, and the open prompter's camera takes the lens it asked for, or another
    /// when its camera went away (`CaptureEngine.useLens`). A camera that stopped when its own went away, or a Mac that had none, starts
    /// with the one there is now. Not during a take: one whose camera goes away ends by itself.
    private func camerasChanged() async {
        availableLenses = await engine.availableLenses()
        cameraNames = await engine.cameraNames()
        guard let settings = wantedSettings, !isRecording else { return }
        switch status {
        case .running:
            await apply(settings)
        case .unavailable, .failed:
            guard !availableLenses.isEmpty else { return }
            status = .idle
            await start(with: settings)
        case .idle, .starting, .unauthorized:
            break
        }
    }

    /// The lens list's second line: an external camera's own name ("USB Camera"), "TrueDepth" only under a front camera that is one.
    func detail(of lens: CameraLens) -> String? {
        if lens == .external, let name = cameraNames[lens] { return name }
        return lens.detail(hasTrueDepth: hasFrontTrueDepth)
    }

    /// The session stopped on an error (the media services were reset, mostly after a call): it starts again once, and only if that
    /// fails does the camera area say it stopped, with the reason.
    private func recover(message: String) async {
        guard status == .running else { return }
        interruption = nil
        if await engine.restart() { return }
        if isRecording { _ = await stopRecording() }
        status = .failed(message)
    }

    // MARK: - Session

    func start(with settings: CameraSettings) async {
        await inTurn { await self.startNow(with: settings) }
    }

    func stop() async {
        await inTurn { await self.stopNow() }
    }

    /// Runs a start or a stop once the ones asked for before it are done.
    private func inTurn(_ call: @escaping @MainActor () async -> Void) async {
        let previous = lastSessionCall
        let task = Task {
            await previous?.value
            await call()
        }
        lastSessionCall = task
        await task.value
    }

    private func startNow(with settings: CameraSettings) async {
        if status == .running {
            await apply(settings)
            return
        }
        status = .starting
        wantedSettings = settings
        // No point asking for permission on a device without a camera.
        availableLenses = await engine.availableLenses()
        hasFrontTrueDepth = AVCaptureDevice.default(.builtInTrueDepthCamera, for: .video, position: .front) != nil
        cameraNames = await engine.cameraNames()
        guard !availableLenses.isEmpty else {
            status = .unavailable
            return
        }
        guard await Self.requestAccess(for: .video) else {
            status = .unauthorized
            return
        }
        let hasAudio = await Self.requestAccess(for: .audio)
        await engine.setPressureHandler { [weak self] pressure in
            Task { @MainActor in self?.pressureChanged(to: pressure) }
        }
        do {
            activeLens = try await engine.start(settings: settings, includeAudio: hasAudio)
            activeDeviceID = await engine.activeDeviceID
            formatCandidates = await engine.formatCandidates
            status = .running
            // A background chosen before the camera ran shows now.
            if background.isActive { await showBackground() }
        } catch {
            status = .failed(error.localizedDescription)
        }
    }

    func apply(_ settings: CameraSettings) async {
        if wantedSettings != nil { wantedSettings = settings }
        guard status == .running, !isRecording else { return }
        let lens = activeLens
        activeLens = await engine.apply(settings: settings)
        activeDeviceID = await engine.activeDeviceID
        formatCandidates = await engine.formatCandidates
        // The front camera's preview is mirrored; the effect's frames follow.
        if activeLens != lens, background.isActive { await showBackground() }
    }

    /// Sets the background for the next takes and starts (or stops) its live preview. Not while
    /// recording: the take keeps what it started with.
    func setBackground(_ effect: BackgroundEffect) async {
        guard !isRecording else { return }
        background = effect
        await showBackground()
    }

    private func showBackground() async {
        let render = status == .running ? BackgroundRender.prepare(background, cacheKey: "live") : nil
        if render == nil { backgroundFrame = nil }
        var handler: (@Sendable (CGImage) -> Void)?
        if render != nil {
            handler = { [weak self] frame in
                Task { @MainActor [weak self] in
                    guard let self, self.background.isActive else { return }
                    self.backgroundFrame = frame
                }
            }
        }
        showsBackgroundLive = await engine.setBackgroundPreview(render, mirrored: activeLens == .front, handler: handler)
    }

    private func stopNow() async {
        wantedSettings = nil
        if isRecording { _ = await stopRecording() }
        _ = await engine.setBackgroundPreview(nil, mirrored: false, handler: nil)
        backgroundFrame = nil
        await engine.stop()
        interruption = nil
        sessionInterrupted = false
        if status == .running { status = .idle }
    }

    // MARK: - Recording

    @discardableResult
    func startRecording() async throws -> URL? {
        let url = URL.temporaryDirectory.appending(path: "take-\(UUID().uuidString).mov")
        await engine.setRecordingEndedHandler { [weak self] clip, reason in
            Task { @MainActor in
                guard let self, self.isRecording else { return }
                self.isRecording = false
                self.onRecordingEnded?(clip, reason)
            }
        }
        try await engine.startRecording(to: url, rotationAngle: captureRotationAngle)
        isRecording = true
        return url
    }

    func stopRecording() async -> RecordedClip? {
        let clip = await engine.stopRecording()
        isRecording = false
        updatePressureInterruption()
        return clip
    }

    /// What the camera in use records when `resolution` at `frameRate` is asked; nil until it runs.
    func recordableResolution(_ resolution: VideoResolution, frameRate: FrameRate) -> VideoResolution? {
        CaptureFormatSelector.recordableResolution(in: formatCandidates, resolution: resolution, frameRate: frameRate)
    }

    // MARK: - System pressure

    private func pressureChanged(to newPressure: CameraPressure) {
        pressure = newPressure
        updatePressureInterruption()
    }

    /// At `critical` the camera area says it needs to cool down and no new take starts, as when the system interrupts the camera for
    /// heat; a take recording keeps going at the slower rate. It goes once the pressure eases (or the take stops at `critical`).
    private func updatePressureInterruption() {
        if pressure == .critical, !isRecording {
            if interruption == nil { interruption = .systemPressure }
        } else if pressure != .critical, interruption == .systemPressure, !sessionInterrupted {
            interruption = nil
        }
    }

    func setAudioHandler(_ handler: (@Sendable (AVAudioPCMBuffer) -> Void)?) {
        engine.setAudioHandler(handler)
    }

    func setLevelHandler(_ handler: (@Sendable (AudioLevelSample) -> Void)?) {
        engine.setLevelHandler(handler)
    }

    // MARK: - Permissions

    private static func requestAccess(for media: AVMediaType) async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: media) {
        case .authorized: true
        case .notDetermined: await AVCaptureDevice.requestAccess(for: media)
        default: false
        }
    }
}
