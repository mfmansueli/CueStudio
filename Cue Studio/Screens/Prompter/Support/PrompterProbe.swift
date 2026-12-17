//
//  PrompterProbe.swift
//  Cue Studio
//

#if DEBUG
import SwiftUI

/// UI tests' window into the prompter (`-uiTestPrompterProbe`): an invisible element whose label, refreshed by the main thread four times a
/// second, says when it was refreshed (`beat`, the device's uptime), where the text is, whether it plays, records or counts down, and how
/// many times the text's layout reported itself and display links run. A beat older than a moment is a frozen screen (the label itself is
/// read through accessibility, which the main thread answers too); a layout count that keeps climbing while nothing moves is a layout loop
/// (the prompter froze that way on 17/12/2026). Only in Debug, only with the argument.
struct PrompterProbe: View {
    let viewModel: PrompterViewModel

    @State private var snapshot = "0"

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
                while !Task.isCancelled {
                    snapshot = describe()
                    try? await Task.sleep(for: .milliseconds(250))
                }
            }
    }

    /// `key=value` pairs separated by spaces; the beat first.
    private func describe() -> String {
        let engine = viewModel.engine
        let fields: [(String, String)] = [
            ("beat", String(format: "%.3f", ProcessInfo.processInfo.systemUptime)),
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
