//
//  AudioRoute.swift
//  Cue Studio
//

import AVFAudio
import Synchronization

/// The app's audio session as recording sees it: the inputs connected, the one in use and the one
/// the creator picked. The camera and the Audio Input picker both go through here, so the mic named
/// on the recording screen is the one that ends up in the take.
nonisolated enum AudioRoute {
    /// The last choice (`prefer(inputID:)`): an input's id, or nil for Automatic, which is also the choice before any.
    private static let choice = Mutex<String?>(nil)

    /// Records video with sound. Bluetooth HFP lets AirPods and Bluetooth mics show up as inputs.
    static func configureForCapture() throws {
        AudioSessionRelease.shared.claim()
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .videoRecording, options: [.allowBluetoothHFP, .defaultToSpeaker])
        allowHapticsDuringRecording(true)
        // The capture session activates it too; doing it here makes the route (and the inputs
        // list) current before the first frame. Blocks, so never on the main thread.
        try? session.setActive(true)
    }

    /// Without a recording category the system lists no inputs.
    static func prepareToListInputs() {
        let session = AVAudioSession.sharedInstance()
        guard session.category != .playAndRecord else { return }
        try? session.setCategory(.playAndRecord, mode: .videoRecording, options: [.allowBluetoothHFP, .defaultToSpeaker])
        allowHapticsDuringRecording(true)
    }

    /// While the audio session records (and the recorder's microphone is always on, to meter the voice) the system turns the phone's haptics and
    /// system sounds off, unless the session says otherwise: the speed slider and the buttons of Selfie were silent, unlike Studio's. The
    /// recorder allows them, except while a take records (`PrompterViewModel`), when the motor's buzz could be heard in the take's audio.
    static func allowHapticsDuringRecording(_ allowed: Bool) {
        try? AVAudioSession.sharedInstance().setAllowHapticsAndSystemSoundsDuringRecording(allowed)
    }

    /// Built-in, wired, Bluetooth and USB inputs connected now.
    static func availableInputs() -> [MicrophoneOption] {
        (AVAudioSession.sharedInstance().availableInputs ?? []).map(option(for:))
    }

    /// The input the audio comes from right now. Nil while the session isn't set up to record.
    static func currentInput() -> MicrophoneOption? {
        AVAudioSession.sharedInstance().currentRoute.inputs.first.map(option(for:))
    }

    /// The input picked with `prefer(inputID:)`, while it's connected.
    static func preferredInputID() -> String? {
        AVAudioSession.sharedInstance().preferredInput?.uid
    }

    /// Makes `id` the input to record from. Nil is Automatic: the system's pick (the mic plugged in last, or the iPhone's), except a
    /// Bluetooth headset (`AutomaticMicrophone`). An input that is no longer connected hands the choice back to the system.
    static func prefer(inputID id: String?) {
        choice.withLock { $0 = id }
        apply(id)
    }

    /// Applies the last choice again: once the audio session is active (Studio's meter, dictation), and when an input connects or goes
    /// away while the recorder shows. AirPods taken out of the case mid-session stay out of Automatic, a mic plugged in next to them takes
    /// over, and a picked mic that comes back records again.
    static func applyChoiceAgain() {
        apply(choice.withLock { $0 })
    }

    private static func apply(_ id: String?) {
        let session = AVAudioSession.sharedInstance()
        let target = id ?? AutomaticMicrophone.input(among: availableInputs())?.id
        let port = target.flatMap { id in session.availableInputs?.first { $0.uid == id } }
        guard session.preferredInput?.uid != port?.uid else { return }
        try? session.setPreferredInput(port)
    }

    private static func option(for port: AVAudioSessionPortDescription) -> MicrophoneOption {
        MicrophoneOption(id: port.uid, name: port.portType == .builtInMic ? builtInName() : port.portName, port: port.portType)
    }

    /// The built-in mic is named for the device: "iPhone" or "iPad" (the catalog's device variant), and "Mac" where Cue runs as an iPad
    /// app on a Mac, which picks the iPad variant and would read "IPAD" on the recorder's chip. "Mac" is Apple's name in every language.
    static func builtInName(onMac: Bool = ProcessInfo.processInfo.isiOSAppOnMac) -> String {
        onMac ? "Mac" : String(localized: "iPhone")
    }
}
