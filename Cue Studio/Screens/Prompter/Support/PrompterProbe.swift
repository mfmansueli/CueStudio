//
//  PrompterProbe.swift
//  Cue Studio
//

#if DEBUG
import SwiftUI

/// UI tests' window into the prompter (`-uiTestPrompterProbe`): an invisible element whose label, refreshed by the main thread four times a
/// second, says when it was refreshed (`beat`, the device's uptime), where the text is, whether it plays, records or counts down, how
/// many times the text's layout reported itself and display links run, and the longest the main thread made it wait (`stall`). A beat
/// older than a moment is a frozen screen (the label itself is read through accessibility, which the main thread answers too); a layout
/// count that keeps climbing while nothing moves is a layout loop (the prompter froze that way on 17/12/2026). Only in Debug, only with
/// the argument.
struct PrompterProbe: View {
    let viewModel: PrompterViewModel

    @State private var snapshot = "0"
    /// The longest the main thread kept the probe's beat waiting since the recorder opened (beyond its own quarter second), while Cue was
    /// active: a stall between two reads shows here even when the screen answers again by the next one.
    @State private var stall: Double = 0

    /// Asked by the prompter (`PrompterView`).
    static let isOn = CommandLine.arguments.contains("-uiTestPrompterProbe")

    /// Times the text's paragraphs or its height were reported by the layout (`PrompterTextView`).
    static var layoutReports = 0
    /// Display links running now (`DisplayLinkDriver`): one while the text plays, none otherwise.
    static var liveDisplayLinks = 0

    var body: some View {
        // Read by the test, never touched (a tap on a clear button over the recorder never reached it, 17/12/2026). Refreshed from a task,
        // not from the body, so the probe observes nothing and never redraws with the text.
        Color.clear
            .frame(width: 14, height: 14)
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: snapshot))
            .accessibilityIdentifier("prompter.probe")
            .task {
                var last = ProcessInfo.processInfo.systemUptime
                var wasActive = UIApplication.shared.applicationState == .active
                while !Task.isCancelled {
                    snapshot = describe()
                    try? await Task.sleep(for: .milliseconds(250))
                    let now = ProcessInfo.processInfo.systemUptime
                    let isActive = UIApplication.shared.applicationState == .active
                    // Time away from Cue (the Home Screen, Siri, a call) isn't a stall.
                    if isActive, wasActive { stall = max(stall, now - last - 0.25) }
                    last = now
                    wasActive = isActive
                }
            }
    }

    /// `key=value` pairs separated by spaces; the beat first.
    private func describe() -> String {
        let engine = viewModel.engine
        let fields: [(String, String)] = [
            ("beat", String(format: "%.3f", ProcessInfo.processInfo.systemUptime)),
            ("stall", String(format: "%.2f", stall)),
            ("review", viewModel.reviewingTake == nil ? "0" : "1"),
            ("offset", String(format: "%.1f", engine.offset)),
            ("end", String(format: "%.1f", engine.endOffset)),
            ("playing", viewModel.isPlaying ? "1" : "0"),
            ("recording", viewModel.isRecording ? "1" : "0"),
            ("countdown", viewModel.countdown.map(String.init) ?? "-"),
            ("mode", "\(viewModel.mode)"),
            ("scroll", "\(viewModel.session.prompter.scrollMode)"),
            ("placed", viewModel.placedText.map { "\($0)" } ?? "-"),
            ("anchor", viewModel.layoutAnchor == nil ? "0" : "1"),
            ("layout", "\(Self.layoutReports)"),
            ("links", "\(Self.liveDisplayLinks)"),
        ]
        return fields.map { "\($0.0)=\($0.1)" }.joined(separator: " ")
    }
}
#endif
