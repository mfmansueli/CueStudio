//
//  PrompterProbe.swift
//  Cue Studio
//

#if DEBUG
import SwiftUI

/// UI tests' window into the prompter (`-uiTestPrompterProbe`): an invisible button whose label, refreshed on each tap, says where the text
/// is, whether it plays, records or counts down, and how many times the text's layout reported itself and display links run. A tap that
/// takes more than a moment to refresh it is a frozen screen; a layout count that keeps climbing while nothing moves is a layout loop
/// (the prompter froze that way on 17/12/2026). Only in Debug, only with the argument.
struct PrompterProbe: View {
    let viewModel: PrompterViewModel

    @State private var snapshot = "0"
    @State private var taps = 0

    /// Asked by the prompter (`PrompterView`).
    static let isOn = CommandLine.arguments.contains("-uiTestPrompterProbe")

    /// Times the text's paragraphs or its height were reported by the layout (`PrompterTextView`).
    static var layoutReports = 0
    /// Display links running now (`DisplayLinkDriver`): one while the text plays, none otherwise.
    static var liveDisplayLinks = 0

    var body: some View {
        Button {
            taps += 1
            snapshot = describe()
        } label: {
            Color.clear.frame(width: 14, height: 14).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: snapshot))
        .accessibilityIdentifier("prompter.probe")
    }

    /// `key=value` pairs separated by spaces; the tap's number first, so a test knows the label is new.
    private func describe() -> String {
        let engine = viewModel.engine
        let fields: [(String, String)] = [
            ("tap", "\(taps)"),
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
