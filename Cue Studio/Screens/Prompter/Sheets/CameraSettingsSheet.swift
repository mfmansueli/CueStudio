//
//  CameraSettingsSheet.swift
//  Cue Studio
//

import SwiftUI

/// Camera and recording options for this recording session. Lens, frame, quality, microphone and
/// safe zones change for this take only (the usual ones are in Settings › Creator Setup); grid,
/// stabilization, countdown and the rest are saved as before.
struct CameraSettingsSheet: View {
    private enum Tab: Hashable { case camera, recording }

    @Environment(SessionSetupService.self) private var session
    @Environment(CameraManager.self) private var camera
    @Environment(AudioInputManager.self) private var audio
    /// Tallest the sheet may grow, so the script above it stays readable. `nil` lets it go full height.
    var maxHeight: CGFloat?
    /// Opened from the review's tip (`ScriptEndTip`): on Recording, scrolled to "Stop when script ends".
    var startsAtScriptEnd = false

    @Environment(\.dismiss) private var dismiss
    @State private var tab: Tab = .camera
    /// Whether this iPhone can find people in video; nil until checked.
    @State private var canFindPeople: Bool?

    var body: some View {
        // A navigation bar of its own: Camera | Recording in its middle and Done at its end, as the system's toolbar items.
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        switch tab {
                        case .camera: cameraTab
                        case .recording: recordingTab
                        }
                    }
                    .padding(EdgeInsets(top: 4, leading: Metrics.gutter, bottom: 40, trailing: Metrics.gutter))
                }
                .task {
                    guard startsAtScriptEnd else { return }
                    tab = .recording
                    // After the Recording part is laid out.
                    try? await Task.sleep(for: .milliseconds(100))
                    proxy.scrollTo(Self.scriptEndRow, anchor: .center)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            // The sheet's own still background, not the navigation stack's.
            .containerBackground(Palette.surface, for: .navigation)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("Settings", selection: $tab) {
                        Text("Camera").tag(Tab.camera)
                        Text("Recording").tag(Tab.recording)
                    }
                    .pickerStyle(.segmented)
                    .fixedSize()
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("camera.doneButton")
                }
            }
        }
        .presentationDetents(detents)
        .presentationBackground(Palette.surface)
        .presentationBackgroundInteraction(maxHeight.map { .enabled(upThrough: .height($0)) } ?? .automatic)
        .onAppear { audio.refreshInputs() }
    }

    private static let scriptEndRow = "camera.stopsWhenScriptEnds"

    /// A Mac has one lens, the camera the system prefers (`CameraDiscovery`): nothing to pick there.
    private var showsLenses: Bool { CameraLens.hasBackCameras }

    private var detents: Set<PresentationDetent> {
        maxHeight.map { [.height($0)] } ?? [.fraction(0.75), .large]
    }

    // MARK: - Camera

    @ViewBuilder
    private var cameraTab: some View {
        @Bindable var session = session
        if showsLenses {
            SectionHeading(text: String(localized: "Lens")).padding(EdgeInsets(top: 8, leading: 4, bottom: 0, trailing: 4))
            if camera.availableLenses.isEmpty {
                Text("Cameras appear here once the camera is running.")
                    .cueFont(.footnote)
                    .foregroundStyle(Palette.ink2)
                    .padding(.horizontal, 4)
            } else {
                GroupedCard(background: Palette.surface2, radius: 22) {
                    ForEach(camera.availableLenses) { lens in
                        checkRow(title: lens.label, detail: camera.detail(of: lens), isSelected: session.camera.lens == lens) {
                            session.camera.lens = lens
                        }
                    }
                }
            }
        }

        SectionHeading(text: String(localized: "Frame"))
            .padding(EdgeInsets(top: showsLenses ? 12 : 8, leading: 4, bottom: 0, trailing: 4))
        HStack(spacing: 8) {
            ForEach(AspectRatio.allCases) { aspect in
                Button {
                    session.camera.aspect = aspect
                } label: {
                    SelectableCard(isSelected: session.camera.aspect == aspect) {
                        VStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 4)
                                .strokeBorder(Color.white, lineWidth: 2)
                                .frame(width: 26 * min(1, aspect.widthOverHeight), height: 26 * min(1, 1 / aspect.widthOverHeight))
                            Text(aspect.label).cueFont(.footnote, weight: .semibold)
                        }
                        .frame(height: 78)
                    }
                }
                .buttonStyle(.plain)
            }
        }

        GroupedCard(background: Palette.surface2, radius: 22) {
            segmentedRow(String(localized: "Resolution"), selection: $session.camera.resolution, options: VideoResolution.allCases) { $0.label }
            segmentedRow(String(localized: "Frame rate"), selection: $session.camera.frameRate, options: FrameRate.allCases) { $0.label }
            SettingToggleRow(
                title: String(localized: "Safe zone"),
                detail: String(localized: "Shows where app buttons and captions cover the frame"),
                isOn: $session.camera.showsSafeZones, minHeight: 52
            )
        }
        .padding(.top, 10)
        // Lens, frame, quality and safe zones are the Creator Setup's: a change here is for this take (`SessionSetupService.camera`).
        setupNote

        // Saved as they are (grid, stabilization) or for as long as the camera is open (fill): the note above isn't about them.
        GroupedCard(background: Palette.surface2, radius: 22) {
            SettingToggleRow(title: String(localized: "Grid"), isOn: $session.camera.showsGrid, minHeight: 52)
            SettingToggleRow(
                title: String(localized: "Fill the screen"),
                detail: String(localized: "The sides that don’t fit are still recorded, just not shown"),
                isOn: $session.fillsScreen, minHeight: 52
            )
            SettingToggleRow(title: String(localized: "Stabilization"), isOn: $session.camera.stabilization, minHeight: 52)
        }
        .padding(.top, 16)
        backgroundSection
    }

    // MARK: - Background

    /// The background behind the creator for the next takes: shown live, saved with the take as a
    /// recipe, the recording untouched.
    @ViewBuilder
    private var backgroundSection: some View {
        let effect = camera.background
        SectionHeading(text: String(localized: "Background")).padding(EdgeInsets(top: 12, leading: 4, bottom: 0, trailing: 4))
        HStack(spacing: 6) {
            ForEach([BackgroundStyle.original, .blur, .color]) { style in
                let isOn = effect.style == style
                Button {
                    var changed = effect
                    changed.style = style
                    changed.cutout = .person
                    Task { await camera.setBackground(changed) }
                } label: {
                    FilterChip(label: style.label, isSelected: isOn, height: 32)
                }
                .buttonStyle(.plain)
                .disabled(style != .original && canFindPeople == false)
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityIdentifier("camera.background.\(style.rawValue)")
            }
            Spacer(minLength: 0)
        }
        .disabled(camera.isRecording)
        if effect.style == .color {
            HStack(spacing: 10) {
                ForEach(OverlayColor.allCases) { color in
                    SwatchButton(color: color.color, isSelected: effect.color == color, accessibilityName: color.label) {
                        var changed = effect
                        changed.color = color
                        Task { await camera.setBackground(changed) }
                    }
                }
            }
            .padding(.top, 4)
        }
        Group {
            if canFindPeople == false {
                Text("This iPhone can’t find people in video, so the background can’t change here.")
                    .foregroundStyle(Palette.warnText)
            } else if effect.isActive, !camera.showsBackgroundLive {
                Text("This camera can’t show the effect while recording. It’s added to the take after you record.")
                    .foregroundStyle(Palette.warnText)
            }
            Text("Added after filming · Change it in Quick edit.")
                .foregroundStyle(Palette.ink2)
        }
        .cueFont(.footnote)
        .padding(EdgeInsets(top: 4, leading: 4, bottom: 0, trailing: 4))
        .task {
            if canFindPeople == nil { canFindPeople = await BackgroundSupport.canFindPeople() }
        }
    }

    // MARK: - Recording

    @ViewBuilder
    private var recordingTab: some View {
        @Bindable var session = session
        SectionHeading(text: String(localized: "Microphone")).padding(EdgeInsets(top: 8, leading: 4, bottom: 0, trailing: 4))
        MicrophoneList()
        // The microphone is the Creator Setup's, like the lens: a change here is for this take. What follows is saved as it is.
        setupNote

        SectionHeading(text: String(localized: "Take")).padding(EdgeInsets(top: 12, leading: 4, bottom: 0, trailing: 4))
        GroupedCard(background: Palette.surface2, radius: 22) {
            segmentedRow(String(localized: "Countdown"), selection: $session.camera.countdown, options: Countdown.allCases) { $0.label }
            SettingToggleRow(title: String(localized: "Start scrolling with recording"), isOn: $session.camera.scrollsWithRecording, minHeight: 52)
            SettingToggleRow(title: String(localized: "Stop when script ends"), isOn: $session.camera.stopsWhenScriptEnds, minHeight: 52)
                .id(Self.scriptEndRow)
            segmentedRow(VideoCodec.settingLabel, selection: $session.camera.codec, options: VideoCodec.allCases) { $0.label }
        }
        Text("HEVC keeps files small · H.264 suits older editors")
            .cueFont(.footnote)
            .foregroundStyle(Palette.ink2)
            .padding(EdgeInsets(top: 4, leading: 4, bottom: 0, trailing: 4))
    }

    /// Where the usual setup lives, so a change here isn't mistaken for a new default.
    private var setupNote: some View {
        Text("Changes apply to this take only.")
            .cueFont(.footnote)
            .foregroundStyle(Palette.ink2)
            .padding(EdgeInsets(top: 4, leading: 4, bottom: 0, trailing: 4))
    }

    // MARK: - Rows

    private func checkRow(title: String, detail: String?, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                    if let detail { Text(detail).cueFont(.footnote).foregroundStyle(Palette.ink2) }
                }
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Palette.accText)
                }
            }
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 16)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func segmentedRow<Option: Hashable & Identifiable>(
        _ title: String, selection: Binding<Option>, options: [Option], label: @escaping (Option) -> String
    ) -> some View {
        HStack {
            Text(title)
            Spacer(minLength: 12)
            Picker(title, selection: selection) {
                ForEach(options) { Text(label($0)).tag($0) }
            }
            .pickerStyle(.segmented)
            .fixedSize()
        }
        .frame(minHeight: 52)
        .padding(.horizontal, 16)
    }
}

#if DEBUG
#Preview {
    Color.black.cueSheet(isPresented: .constant(true)) {
        CameraSettingsSheet()
    }
    .environment(SessionSetupService(preferences: AppServices.preview.preferences))
    .previewEnvironment()
}
#endif
