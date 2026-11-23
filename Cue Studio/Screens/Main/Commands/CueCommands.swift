//
//  CueCommands.swift
//  Cue Studio
//

import SwiftUI

/// The iPad's menu bar (and what ⌘ held lists): New script ⌘N and Start recording ⌘R (it opens the sheet: recording itself stays on the
/// red button, DESIGN_PROJECT §10), Find ⌘F (Scripts' search), the tabs ⌘1–⌘4; the recorder's keys named in Prompter; and in Video the
/// editor's Space, ← →, ⌘B, ⌘D and ⌫. Each screen publishes what the menu drives (`focusedSceneValue`) only while it is the one in front,
/// so a command never acts behind a sheet. Not on the iPhone nor on a Mac (`KeyCommandRouting`): the screens keep their own keys there.
struct CueCommands: Commands {
    @FocusedValue(PresentationService.self) private var presentation
    @FocusedValue(PrompterViewModel.self) private var prompter
    @FocusedValue(QuickEditViewModel.self) private var editor

    private static let tabs: [(AppTab, LocalizedStringResource, KeyEquivalent)] = [
        (.scripts, "Scripts", "1"), (.takes, "Takes", "2"), (.profile, "Profile", "3"), (.settings, "Settings", "4"),
    ]

    private static let prompterKeys: [(RemoteCommand, KeyEquivalent)] = [
        (.togglePlay, .space), (.forward, .downArrow), (.backward, .upArrow), (.faster, .rightArrow), (.slower, .leftArrow), (.restart, .home),
    ]

    var body: some Commands {
        if KeyCommandRouting.menuBarCarriesKeys {
            CommandGroup(replacing: .newItem) {
                Button(String(localized: "New script")) { presentation?.present(.newScript()) }
                    .keyboardShortcut("n")
                    .disabled(!isAtTabs)
                Button(String(localized: "Start recording")) { presentation?.select(.record) }
                    .keyboardShortcut("r")
                    .disabled(!isAtTabs)
            }
            CommandGroup(after: .textEditing) {
                Button(String(localized: "Search")) { presentation?.openScriptsSearch() }
                    .keyboardShortcut("f")
                    .disabled(!isAtTabs)
            }
            CommandGroup(before: .toolbar) {
                ForEach(Self.tabs.indices, id: \.self) { index in
                    let (tab, title, key) = Self.tabs[index]
                    Button(String(localized: title)) { presentation?.select(tab) }
                        .keyboardShortcut(key)
                        .disabled(!isAtTabs)
                }
            }
            CommandMenu(String(localized: "Prompter")) {
                ForEach(Self.prompterKeys.indices, id: \.self) { index in
                    let (command, key) = Self.prompterKeys[index]
                    Button(command.label) { prompter?.handle(command) }
                        .keyboardShortcut(key, modifiers: [])
                        .disabled(prompter == nil)
                }
            }
            CommandMenu(String(localized: "Video")) { videoItems }
        }
    }

    private var isAtTabs: Bool { presentation?.isAtTabs ?? false }

    @ViewBuilder
    private var videoItems: some View {
        let editor = editor.flatMap { $0.acceptsEditorKeys ? $0 : nil }
        let stepsFrames = editor != nil && !KeyboardFocus.shared.holdsItem
        Button(editor?.player.isPlaying == true ? String(localized: "Pause") : String(localized: "Play")) { editor?.togglePlayback() }
            .keyboardShortcut(.space, modifiers: [])
            .disabled(editor == nil)
        Button(String(localized: "Previous frame")) { editor?.stepFrame(-1) }
            .keyboardShortcut(.leftArrow, modifiers: [])
            .disabled(!stepsFrames)
        Button(String(localized: "Next frame")) { editor?.stepFrame(1) }
            .keyboardShortcut(.rightArrow, modifiers: [])
            .disabled(!stepsFrames)
        Divider()
        toolItem(.split, title: String(localized: "Split"), key: "b", modifiers: .command, editor: editor)
        toolItem(.duplicate, title: String(localized: "Duplicate"), key: "d", modifiers: .command, editor: editor)
        toolItem(.delete, title: String(localized: "Delete"), key: .delete, modifiers: [], editor: editor)
    }

    private func toolItem(
        _ tool: EditorKeyTool, title: String, key: KeyEquivalent, modifiers: EventModifiers, editor: QuickEditViewModel?
    ) -> some View {
        Button(title) { editor?.performKeyTool(tool) }
            .keyboardShortcut(key, modifiers: modifiers)
            .disabled(editor?.keyTool(tool) == nil)
    }
}
