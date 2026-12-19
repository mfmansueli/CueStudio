//
//  PrompterViewModel+Setup.swift
//  Cue Studio
//

import CoreGraphics
import Foundation

/// The recording setup on the Selfie screen — the platform recommendation card, the setup pill and
/// its sheet — and the remote: commands from another device and what the teleprompter reports back.
extension PrompterViewModel {
    // MARK: - Recommendation

    /// The card asking "Recommended for Shorts · Frame rate 30 fps → 60 fps", before the take starts, while something would change.
    var showsRecommendation: Bool {
        mode == .selfie && reviewingTake == nil && !isRecording && countdown == nil && session.choice == .undecided
            && !recommendationChanges.isEmpty
    }

    /// What "Use Recommended" would change against what is on screen now: the setup's fields, then the safe zone when it would move
    /// (the creator's Custom one, or another network's on this frame). Empty when the screen already matches.
    var recommendationChanges: [SetupChange] {
        guard let recommendation = session.recommendation else { return [] }
        var changes = session.changes
        if let zone = safeZoneChange(for: recommendation) { changes.append(zone) }
        return changes
    }

    /// The safe zone line: shown while the zone is on and the network's would replace the one on screen.
    private func safeZoneChange(for recommendation: SetupRecommendation) -> SetupChange? {
        guard recommendation.hasSafeZone, session.camera.showsSafeZones, let now = safeZone else { return nil }
        let aspect = recommendation.values.aspect ?? session.camera.aspect
        guard let after = SafeZoneChoice.resolve(pick: nil, network: recommendation.platform, aspect: aspect, rules: rules.rules),
              after != now else { return nil }
        return SetupChange(item: .safeZone, current: now.label, recommended: after.label, isManual: now == .custom)
    }

    /// A new recommendation for this recording (a script, another network): asked only when something on screen would change;
    /// otherwise it is settled at once, so a later change of frame never brings the card up by itself.
    func offerRecommendation() {
        // One more clip of a video being edited keeps that video's format, and so does a part of a video in parts (`matchTheFirstPart`).
        guard !recordsForEdit, partsInCamera == nil else { return }
        session.recommend(recordableRecommendation)
        if session.choice == .undecided, session.recommendation != nil, recommendationChanges.isEmpty { session.keepAsIs() }
    }

    /// The recommendation held to what the camera in use can record: a network's 4K on an iPad's front camera, which tops out at 1080p,
    /// is recommended as 1080p (nothing to change), never promised and corrected after the take.
    var recordableRecommendation: SetupRecommendation? {
        guard var recommendation else { return nil }
        if let asked = recommendation.values.resolution,
           let recordable = camera.recordableResolution(asked, frameRate: recommendation.values.frameRate ?? session.current.frameRate) {
            recommendation.values.resolution = recordable
        }
        return recommendation
    }

    /// The camera started and said what it can record: a recommendation still waiting for an answer is held to it.
    func cameraStarted() {
        guard session.choice == .undecided else { return }
        offerRecommendation()
    }

    /// "Use Recommended": exactly the lines the card lists, safe zone included, for this session only; Creator Setup stays as it is.
    func useRecommendedSetup() {
        guard let recommendation = session.recommendation else { return }
        let movesZone = recommendationChanges.contains { $0.item == .safeZone }
        session.useRecommended(includingSafeZone: movesZone)
        toast.show(String(localized: "Using \(recommendation.setupName)"))
    }

    /// "Keep as is": nothing changes.
    func keepAsIs() {
        session.keepAsIs()
    }

    /// Drops this take's changes and the accepted recommendation.
    func backToCreatorSetup() {
        session.backToCreatorSetup()
        toast.show(String(localized: "Back to your setup"))
    }

    // MARK: - Setup pill

    /// "4K · 9:16", next to the microphone on the recording screen.
    /// The chip's "1080P · 9:16": the quality the camera in use really records (an iPad's front camera stays at 1080p when 4K is asked),
    /// and, when the frame is cut from a recording lying across the screen (an iPad in landscape), the file's size instead: "606×1080 · 9:16",
    /// as Export options will say it (`ExportFrameSize`).
    var captureSummary: String {
        let setup = session.current
        let resolution = camera.recordableResolution(setup.resolution, frameRate: setup.frameRate) ?? setup.resolution
        if screenMetrics.cameraImageIsLandscape, let reduced = Self.landscapeCropSize(resolution: resolution, aspect: setup.aspect) {
            return BidiText.list([ExportFrameSize.label(reduced), setup.aspect.label])
        }
        guard resolution != setup.resolution else { return setup.captureSummary }
        return BidiText.list([resolution.label, setup.aspect.label])
    }

    /// The file's size when `aspect` is cut from a recording across the screen at `resolution` and leaves fewer pixels than the quality's
    /// name (9:16 from 1920 × 1080: 606 × 1080); nil when the name is true.
    static func landscapeCropSize(resolution: VideoResolution, aspect: AspectRatio) -> CGSize? {
        let upright = FrameGeometry.sensorPixels(resolution, landscape: true)
        let shortSide = CGFloat(resolution.landscapeHeight)
        return ExportFrameSize.reducedByCrop(uprightSize: upright, aspect: aspect, shortSide: shortSide, nominalShortSide: shortSide)
    }

    /// Nothing to change while a take runs or counts down.
    var canChangeSetup: Bool { !isRecording && countdown == nil }

    func openRecordingSetup() {
        guard canChangeSetup else { return }
        sheet = .recordingSetup
    }

    // MARK: - Remote

    var isRemoteConnected: Bool { remote.isConnected }

    func openRemoteControl() {
        sheet = .remote
    }

    /// A command from the remote (another iPhone or iPad, a keyboard, a pedal): Record and Stop start and end a take the way the Apple
    /// Watch does (`recordFromAnotherDevice`); the rest drives the text.
    func handle(_ command: RemoteCommand) {
        switch command {
        case .record:
            Task {
                await recordFromAnotherDevice()
                publishRemoteStatus()
            }
            return
        case .stop:
            Task {
                await stopFromAnotherDevice()
                publishRemoteStatus()
            }
            return
        default:
            break
        }
        guard reviewingTake == nil, hasScript else {
            remote.publish(remoteStatus)
            return
        }
        // A take counting down: play and pause leave it to the red button, as the Apple Watch does (the creator walking to their spot
        // presses the pedal to start the text, which starts with the take anyway). Studio's countdown only plays the text: play cancels it.
        if countdown != nil, mode == .selfie, Self.playsOrPauses(command) {
            remote.publish(remoteStatus)
            return
        }
        switch command {
        case .togglePlay: togglePlay()
        case .play: play()
        case .pause: pause()
        case .faster: setSpeed(SpeedScale.speed(steppedBy: RemoteCommand.speedStops, fromSpeed: session.prompter.speed))
        case .slower: setSpeed(SpeedScale.speed(steppedBy: -RemoteCommand.speedStops, fromSpeed: session.prompter.speed))
        case .forward: jump(lines: RemoteCommand.jumpLines)
        case .backward: jump(lines: -RemoteCommand.jumpLines)
        case .restart: rewind()
        case .record, .stop: break
        }
        publishRemoteStatus()
    }

    private static func playsOrPauses(_ command: RemoteCommand) -> Bool {
        switch command {
        case .togglePlay, .play, .pause: true
        default: false
        }
    }

    /// What the remote shows: the script being read (none while a take is reviewed), and whether it can record, the take's number and
    /// how long it has recorded.
    var remoteStatus: RemoteStatus {
        let settings = session.prompter
        let reading = reviewingTake == nil ? script : nil
        return RemoteStatus(
            scriptTitle: reading?.displayTitle,
            isPlaying: reading != nil && isPlaying,
            speed: settings.speed,
            followsVoice: settings.scrollMode == .voice,
            progress: reading == nil ? 0 : engine.progress,
            isRecording: isRecording,
            canRecord: recordsFromAnotherDevice,
            takeNumber: takes.nextNumber(for: scriptID),
            takeTitle: recordingTitle,
            recordingElapsed: isRecording ? recordingStartedAt.map { Date.now.timeIntervalSince($0) } : nil,
            isCountingDown: countdown != nil
        )
    }

    /// What the recorder calls the take it records, beside REC: "Take 4" ("Freestyle · Take 4" without a script); "Part 2" ("Part 2 again" on a
    /// redo) in a video recorded in parts, never the take's number there. The remote shows the same (`RemoteStatus.takeTitle`).
    var recordingTitle: String {
        if let part = recordingPart {
            return part.isAgain
                ? String(localized: "recorder.partAgain", defaultValue: "Part \(part.number) again")
                : String(localized: "recorder.part", defaultValue: "Part \(part.number)")
        }
        let number = String(localized: "Take \(takes.nextNumber(for: scriptID))")
        guard hasScript else { return String(localized: "Freestyle") + " · " + number }
        return number
    }

    /// Tells the remote and the Apple Watch what changed.
    func publishRemoteStatus() {
        remote.publishCurrent()
        watch?.publishCurrent()
    }

    // MARK: - Camera controls

    /// Lens and the rest change for this take; Creator Setup keeps the defaults.
    func flipCamera() {
        guard CameraLens.hasBackCameras else { return }
        session.camera.lens = session.camera.lens.isFront ? .wide : .front
    }

    /// The microphone pill: the input can't change mid-take (or while the countdown runs into one).
    var canChangeAudioInput: Bool { !isRecording && countdown == nil }

    func openAudioInput() {
        guard canChangeAudioInput else { return }
        sheet = .audioInput
    }

    /// Automatic left a connected Bluetooth headset out (`AutomaticMicrophone`): said once, with Undo, which records and listens with
    /// the headset for this take. From then on the mic pill names the mic in use. Never as a take starts or counts down to one (Undo
    /// would move the mic mid-take): it is said the next time the camera starts.
    func noticeAutomaticMicrophone() {
        guard canChangeAudioInput, session.camera.microphoneID == nil, !session.toldAutomaticMicrophone else { return }
        microphones.refreshInputs()
        guard let headset = AutomaticMicrophone.headsetLeftOut(among: microphones.inputs),
              let used = AutomaticMicrophone.input(among: microphones.inputs) else { return }
        session.toldAutomaticMicrophone = true
        let undo = ToastAction(title: String(localized: "Undo")) { [weak self] in self?.useMicrophone(headset) }
        toast.show(String(localized: "Using the \(used.name) mic, not \(headset.name)"), action: undo)
    }

    /// Records and listens with `input` for this take, as if picked in the mic pill's list (`MicrophoneList`). The notice's Undo stays a
    /// few seconds, so it can still be tapped once a take started (Record with no countdown): then it changes nothing, as the mic pill
    /// can't either, or the take's sound would switch to the headset partway through.
    private func useMicrophone(_ input: MicrophoneOption) {
        guard canChangeAudioInput else { return }
        var camera = session.camera
        camera.microphoneID = input.id
        camera.microphoneName = input.name
        session.camera = camera
        microphones.select(input.id)
    }
}
