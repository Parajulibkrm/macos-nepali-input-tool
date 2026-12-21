import AppKit
import AVFoundation
import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case setup = "Setup"
    case dictation = "Dictation"
    case typing = "Typing"
    case general = "General"

    /// Backward compatible alias: existing callers open Settings with `.settings`.
    static let settings: SettingsTab = .dictation

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .setup: return "checklist"
        case .dictation: return "waveform"
        case .typing: return "keyboard"
        case .general: return "gearshape"
        }
    }

    var subtitle: String {
        switch self {
        case .setup: return "Finish required steps"
        case .dictation: return "Language, shortcut & transcription"
        case .typing: return "Romanized Nepali typing"
        case .general: return "Permissions & app"
        }
    }

    /// Saturated badge tint for the sidebar's colored icon tile.
    var badgeColor: Color {
        switch self {
        case .setup: return Color(nsColor: .systemGreen)
        case .dictation: return Color(nsColor: .systemPurple)
        case .typing: return Color(nsColor: .systemBlue)
        case .general: return Color(nsColor: .systemGray)
        }
    }
}

/// Mirrors the dictation preferences so SwiftUI can bind to them; changes write straight through.
/// External changes (from the menus) arrive via `.dictationSettingsChanged` and are reloaded
/// under a guard flag so writing back never loops.
final class SettingsModel: ObservableObject {
    private let dictation = DictationController.shared
    private var observer: NSObjectProtocol?
    private var isReloading = false

    @Published var lang: String { didSet { guard !isReloading else { return }; dictation.lang = lang } }
    @Published var mode: Mode { didSet { guard !isReloading else { return }; dictation.mode = mode } }
    @Published var hotkey: HotkeyKey { didSet { guard !isReloading else { return }; dictation.hotkeyKey = hotkey } }
    @Published var toggles: Bool { didSet { guard !isReloading else { return }; dictation.togglesHotkey = toggles } }
    @Published var playsSoundEffects: Bool { didSet { guard !isReloading else { return }; dictation.playsSoundEffects = playsSoundEffects } }
    @Published var showsMenuBarIcon: Bool { didSet { guard !isReloading else { return }; dictation.showsMenuBarIcon = showsMenuBarIcon } }
    @Published var startsAtLogin: Bool
    @Published var loginError: String?

    init() {
        lang = dictation.lang
        mode = dictation.mode
        hotkey = dictation.hotkeyKey
        toggles = dictation.togglesHotkey
        playsSoundEffects = dictation.playsSoundEffects
        showsMenuBarIcon = dictation.showsMenuBarIcon
        startsAtLogin = dictation.startsAtLogin
        observer = NotificationCenter.default.addObserver(forName: .dictationSettingsChanged, object: nil, queue: .main) { [weak self] _ in
            self?.reload()
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    private func reload() {
        isReloading = true
        defer { isReloading = false }
        lang = dictation.lang
        mode = dictation.mode
        hotkey = dictation.hotkeyKey
        toggles = dictation.togglesHotkey
        playsSoundEffects = dictation.playsSoundEffects
        showsMenuBarIcon = dictation.showsMenuBarIcon
        startsAtLogin = dictation.startsAtLogin
    }

    func setStartsAtLogin(_ on: Bool) {
        loginError = dictation.setStartsAtLogin(on)
        startsAtLogin = dictation.startsAtLogin
    }
}

/// Modifier glyph for a dictation key (`⌥`, `⌘`, `⌃`, `⇧`, `fn`); F-keys show their title.
private func hotkeyGlyph(_ key: HotkeyKey) -> String {
    guard let flag = key.flag else { return key.title }
    if flag.contains(.option) { return "⌥" }
    if flag.contains(.command) { return "⌘" }
    if flag.contains(.control) { return "⌃" }
    if flag.contains(.shift) { return "⇧" }
    if flag.contains(.function) { return "fn" }
    return key.title
}

/// Compact hint like `⌥ Right Option` (or just `F5` / `fn` when the glyph says it all).
private func hotkeyHint(_ key: HotkeyKey) -> String {
    let glyph = hotkeyGlyph(key)
    return glyph.lowercased() == key.title.lowercased() ? glyph : "\(glyph) \(key.title)"
}

private func appVersion() -> String {
    Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
}

/// Enriched picker labels bound to the exact `DictationController.languages` codes.
private func languageDisplayName(code: String, name: String) -> String {
    switch code {
    case "ne-NP": return "Nepali · नेपाली"
    case "hi-IN": return "Hindi · हिन्दी"
    default: return name
    }
}

/// Scrollable settings pane: capped content column, clears the transparent titlebar at the top.
private struct SettingsPaneContainer<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            content()
                .padding(.horizontal, 24)
                .padding(.top, 40)
                .padding(.bottom, 24)
                .frame(maxWidth: 720, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }
}

private struct SettingsPaneHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.largeTitle.bold())
            Text(subtitle).foregroundStyle(.secondary)
        }
    }
}

/// Selectable native option card with an accent ring and checkmark when active.
private struct DictationOptionCard: View {
    let title: String
    let detail: String
    let icon: String
    var badge: String? = nil
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: icon)
                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                    Text(title).font(.headline)
                    if let badge {
                        Text(badge)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.accentColor.opacity(0.15)))
                            .foregroundStyle(Color.accentColor)
                    }
                    Spacer(minLength: 8)
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Color.accentColor)
                    }
                }
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isSelected ? Color.accentColor : Color(nsColor: .separatorColor).opacity(0.7),
                            lineWidth: isSelected ? 1.5 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Click, then press the key to use. Modifier keys are taken on press, so a key like Right Option
/// can be recorded without a combination. Esc cancels. The local monitor is always removed on
/// stop/disappear.
private struct HotkeyRecorder: View {
    @Binding var key: HotkeyKey
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var recording = false
    @State private var hint: String?
    @State private var pulse = false
    @State private var hovered = false
    @State private var monitor: Any?

    /// Glyph shown beside the title, unless it just repeats the title (F-keys, Fn).
    private var glyph: String? {
        let g = hotkeyGlyph(key)
        return g.lowercased() == key.title.lowercased() ? nil : g
    }

    var body: some View {
        HStack(spacing: 10) {
            if key != .default {
                Button("Reset") {
                    if recording { stop() }
                    key = .default
                }
                .buttonStyle(.link)
                .controlSize(.small)
                .help("Reset to Right Option")
            }
            Button(action: recording ? stop : start) {
                Group {
                    if recording {
                        HStack(spacing: 8) {
                            KeycapView(hint ?? "Press modifier or F-key…", isHighlighted: true, size: .regular)
                            KeycapView("Esc", size: .compact)
                        }
                    } else {
                        KeycapView(key.title, symbol: glyph, isHighlighted: hovered, size: .regular)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .scaleEffect(recording
                ? (reduceMotion ? 1 : (pulse ? 1.02 : 0.99))
                : (hovered ? 1.04 : 1))
            .offset(y: !recording && hovered ? -1 : 0)
            .opacity(recording && !reduceMotion ? (pulse ? 1 : 0.88) : 1)
            .animation(.easeOut(duration: 0.15), value: hovered)
            .animation(.easeInOut(duration: 0.75), value: pulse)
            .onHover { hovering in
                if !recording { hovered = hovering }
            }
            .help(recording ? "Press a modifier or F-key — Esc to cancel" : "Click to record")
            .accessibilityLabel("Dictation key: \(key.title)")
            .accessibilityHint(recording ? "Press a modifier or F-key, or Escape to cancel" : "Click to record a new dictation key")
        }
        .onDisappear(perform: stop)
    }

    private func start() {
        guard monitor == nil else { return }
        recording = true
        hint = nil
        if reduceMotion { pulse = true } else {
            withAnimation(.easeInOut(duration: 0.75).repeatForever(autoreverses: true)) { pulse = true }
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { e in
            if e.type == .keyDown && e.keyCode == 53 { stop(); return nil }
            if let k = HotkeyKey.forKeyCode(e.keyCode) {
                // A modifier counts when it goes down, not when it comes back up.
                if e.type == .flagsChanged, e.modifierFlags.rawValue & k.mask == 0 { return nil }
                key = k
                stop()
            } else if e.type == .keyDown {
                hint = "Use a modifier or F-key"
            }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
        hint = nil
        withAnimation(.easeOut(duration: 0.2)) { pulse = false }
    }
}

/// Window root: native sidebar shell with Setup, Dictation, Typing, and General panes.
/// Polling runs here so badges and the permissions dashboard stay live on every pane.
struct MainView: View {
    @ObservedObject var setup: SetupModel
    @ObservedObject var settings: SettingsModel
    let appName: String
    let onDone: () -> Void

    @State private var hoveredTab: SettingsTab?

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle()
                .fill(Color(nsColor: .separatorColor).opacity(0.6))
                .frame(width: 1)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(minWidth: 700, minHeight: 500)
        .onAppear { setup.startPolling() }
        .onDisappear { setup.stopPolling() }
    }

    private var content: some View {
        Group {
            switch setup.tab {
            case .setup: SetupView(model: setup, appName: appName, onDone: onDone)
            case .dictation: SettingsView(model: settings)
            case .typing: TypingReferenceView(setup: setup, appName: appName)
            case .general: GeneralSettingsView(model: settings, setup: setup, appName: appName)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: setup.tab)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                AppIconMark(size: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text(appName).font(.headline)
                    Text("Version \(appVersion())")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.top, 36)
            .padding(.bottom, 20)

            VStack(spacing: 4) {
                ForEach(SettingsTab.allCases) { tab in
                    sidebarRow(tab)
                }
            }
            .padding(.horizontal, 10)

            Spacer(minLength: 12)

            Rectangle()
                .fill(Color(nsColor: .separatorColor).opacity(0.6))
                .frame(height: 1)
                .padding(.horizontal, 16)

            VStack(alignment: .leading, spacing: 6) {
                if setup.isCoreSetupComplete {
                    StatusPill("Ready", icon: "checkmark.circle.fill", tone: .positive)
                } else {
                    StatusPill("Setup needed", icon: "exclamationmark.triangle.fill", tone: .warning)
                }
                Text("\(hotkeyHint(settings.hotkey)) to dictate")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
        }
        .frame(width: 210)
        .frame(maxHeight: .infinity)
        .background(
            VisualEffectView(material: .sidebar, blendingMode: .behindWindow)
                .ignoresSafeArea(edges: [.top, .bottom])
        )
    }

    private func sidebarRow(_ tab: SettingsTab) -> some View {
        let selected = setup.tab == tab
        return Button {
            withAnimation(.easeInOut(duration: 0.18)) { setup.tab = tab }
        } label: {
            HStack(spacing: 9) {
                sidebarBadge(tab)
                Text(tab.rawValue)
                    .font(.system(size: 13, weight: selected ? .semibold : .medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                Spacer(minLength: 6)
                sidebarRowTrailing(tab)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(rowBackgroundColor(selected: selected, tab: tab))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(rowStrokeColor(selected: selected), lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.rawValue)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .onHover { hovering in hoveredTab = hovering ? tab : nil }
    }

    /// 22×22 rounded colored tile with a white SF Symbol, System Settings style.
    private func sidebarBadge(_ tab: SettingsTab) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        return shape
            .fill(
                LinearGradient(
                    colors: [tab.badgeColor, tab.badgeColor.opacity(0.82)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .frame(width: 22, height: 22)
            .overlay(
                Image(systemName: tab.icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white)
            )
            .overlay(shape.stroke(Color.white.opacity(0.22), lineWidth: 0.5))
            .shadow(color: tab.badgeColor.opacity(0.28), radius: 2, y: 1)
            .fixedSize()
    }

    private func rowBackgroundColor(selected: Bool, tab: SettingsTab) -> Color {
        if selected { return Color(nsColor: .controlColor) }
        if hoveredTab == tab { return Color(nsColor: .controlColor).opacity(0.55) }
        return .clear
    }

    private func rowStrokeColor(selected: Bool) -> Color {
        // Hairline separator in both appearances; invisible when unselected.
        Color(nsColor: .separatorColor).opacity(selected ? 0.5 : 0)
    }

    @ViewBuilder
    private func sidebarRowTrailing(_ tab: SettingsTab) -> some View {
        if tab == .setup {
            if setup.remainingRequiredCount > 0 {
                SidebarBadge(count: setup.remainingRequiredCount)
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(.green)
            }
        }
    }
}

/// Dictation pane: speech, shortcut, trigger behavior, and transcription mode.
struct SettingsView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        SettingsPaneContainer {
            VStack(alignment: .leading, spacing: 18) {
                SettingsPaneHeader(title: "Dictation", subtitle: SettingsTab.dictation.subtitle)

                SettingsSectionCard("Speech & Language") {
                    SettingsRow("Language", subtitle: "The language you speak.", icon: "globe", iconColor: .blue) {
                        Picker("", selection: $model.lang) {
                            ForEach(DictationController.languages, id: \.0) { language in
                                Text(languageDisplayName(code: language.0, name: language.1)).tag(language.0)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 190)
                    }
                    SettingsRow("Sound Feedback",
                                subtitle: "Play subtle chimes when dictation starts or fails.",
                                icon: "speaker.wave.2.fill",
                                iconColor: .purple,
                                showDivider: false) {
                        Toggle("", isOn: $model.playsSoundEffects)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }

                SettingsSectionCard("Dictation Shortcut") {
                    SettingsRow("Dictation Key",
                                subtitle: "A modifier key (Option, Command, Control, Shift, Fn) or an F-key.",
                                icon: "command",
                                iconColor: .orange) {
                        HotkeyRecorder(key: $model.hotkey)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Trigger Behavior").font(.headline)
                        HStack(alignment: .top, spacing: 12) {
                            DictationOptionCard(title: "Hold to Talk",
                                                 detail: "Hold key while speaking, release to insert. Any other key cancels.",
                                                 icon: "waveform",
                                                 isSelected: !model.toggles) {
                                model.toggles = false
                            }
                            DictationOptionCard(title: "Press to Toggle",
                                                 detail: "Press once to start, press again to insert. Esc cancels.",
                                                 icon: "mic.fill",
                                                 isSelected: model.toggles) {
                                model.toggles = true
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 14)
                }

                SettingsSectionCard("Transcription Mode") {
                    HStack(alignment: .top, spacing: 12) {
                        DictationOptionCard(title: "At Once",
                                             detail: "Most accurate — sends pauses to Google in parallel and inserts clean text on release.",
                                             icon: "doc.text.fill",
                                             badge: "Recommended",
                                             isSelected: model.mode == .atOnce) {
                            model.mode = .atOnce
                        }
                        DictationOptionCard(title: "Streaming",
                                             detail: "Live preview — shows words in real time as you speak, though Google may occasionally drop words.",
                                             icon: "waveform",
                                             isSelected: model.mode == .streaming) {
                            model.mode = .streaming
                        }
                    }
                    .padding(14)
                }
            }
        }
    }
}

/// Typing pane: live keyboard status, romanized examples, and shortcuts reference.
struct TypingReferenceView: View {
    @ObservedObject var setup: SetupModel
    let appName: String

    private let examples: [(romanized: String, nepali: String)] = [
        ("namaste", "नमस्ते"),
        ("kathmandu", "काठमाडौँ"),
        ("dhanyabad", "धन्यवाद"),
        ("nepal", "नेपाल"),
        ("subha prabhat", "शुभ प्रभात"),
        ("kasto cha", "कस्तो छ"),
    ]

    var body: some View {
        SettingsPaneContainer {
            VStack(alignment: .leading, spacing: 18) {
                SettingsPaneHeader(title: "Typing", subtitle: SettingsTab.typing.subtitle)

                SettingsSectionCard {
                    HStack(alignment: .center, spacing: 14) {
                        ZStack {
                            Circle().fill(Color.accentColor.opacity(0.15)).frame(width: 36, height: 36)
                            Image(systemName: "keyboard").foregroundStyle(Color.accentColor)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Text(statusTitle).font(.headline)
                                statusPill
                            }
                            Text(statusDetail)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            if !setup.keyboardAdded {
                                BreadcrumbBar(items: ["System Settings", "Keyboard", "Input Sources", "+", "Nepali", appName])
                            }
                        }
                        Spacer(minLength: 12)
                        statusAction
                    }
                    .padding(14)
                }

                SettingsSectionCard("Romanized Typing") {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        ForEach(Array(examples.enumerated()), id: \.offset) { _, pair in
                            HStack(spacing: 8) {
                                Text(pair.romanized)
                                    .font(.system(.body, design: .monospaced))
                                    .fontWeight(.medium)
                                Image(systemName: "arrow.right")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(pair.nepali)
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 2)
                            .padding(.horizontal, 4)
                        }
                    }
                    .padding(14)
                }

                SettingsSectionCard("Shortcuts & Symbols") {
                    SettingsRow("Pick a suggestion directly") {
                        KeycapView("1–9", size: .compact)
                    }
                    SettingsRow("Commit top suggestion and insert space") {
                        KeycapView("Space", size: .compact)
                    }
                    SettingsRow("Commit highlighted suggestion") {
                        KeycapView("Return", size: .compact)
                    }
                    SettingsRow("Move between suggestions") {
                        HStack(spacing: 8) {
                            KeycapView("←", size: .compact)
                            KeycapView("→", size: .compact)
                        }
                    }
                    SettingsRow("Previous / next suggestion page") {
                        HStack(spacing: 8) {
                            KeycapView("-", size: .compact)
                            KeycapView("=", size: .compact)
                        }
                    }
                    SettingsRow("Insert Purnabiram (।)") {
                        KeycapView("/", size: .compact)
                    }
                    SettingsRow("Cancel current word", showDivider: false) {
                        KeycapView("Esc", size: .compact)
                    }
                }
            }
        }
    }

    private var statusTitle: String {
        if setup.keyboardSelected { return "\(appName) is active" }
        if setup.keyboardAdded { return "\(appName) is ready to switch to" }
        return "Add \(appName) to your keyboards"
    }

    private var statusDetail: String {
        if setup.keyboardSelected {
            return "Type romanized Nepali in any app — switch here from the input menu anytime."
        }
        if setup.keyboardAdded {
            return "Added to your keyboards. Switch to it to start typing Nepali."
        }
        return "Add \(appName) once, and we'll spot it automatically."
    }

    @ViewBuilder
    private var statusPill: some View {
        if setup.keyboardSelected {
            StatusPill("Active", icon: "checkmark.circle.fill", tone: .positive)
        } else if setup.keyboardAdded {
            StatusPill("Enabled", icon: "keyboard", tone: .accent)
        } else {
            StatusPill("Not Added", icon: "exclamationmark.triangle.fill", tone: .warning)
        }
    }

    @ViewBuilder
    private var statusAction: some View {
        if setup.keyboardSelected {
            EmptyView()
        } else if setup.keyboardAdded {
            Button("Switch to \(appName)") { setup.selectKeyboard() }
                .buttonStyle(.borderedProminent)
        } else {
            Button("Open Keyboard Settings") {
                SetupModel.openSettings("com.apple.Keyboard-Settings.extension")
            }
            .buttonStyle(.borderedProminent)
        }
    }
}

/// General pane: app preferences, live permissions dashboard, and about.
struct GeneralSettingsView: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var setup: SetupModel
    let appName: String

    var body: some View {
        SettingsPaneContainer {
            VStack(alignment: .leading, spacing: 18) {
                SettingsPaneHeader(title: "General", subtitle: SettingsTab.general.subtitle)

                SettingsSectionCard("Application") {
                    SettingsRow("Menu Bar Icon",
                                subtitle: "Show quick dictation controls and status in the menu bar.",
                                icon: "menubar.rectangle",
                                iconColor: .teal) {
                        Toggle("", isOn: $model.showsMenuBarIcon)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    SettingsRow("Start at Login",
                                subtitle: "Keep dictation ready in the background when you log in.",
                                icon: "sunrise.fill",
                                iconColor: .orange,
                                showDivider: model.loginError == nil) {
                        Toggle("", isOn: Binding(get: { model.startsAtLogin }, set: { model.setStartsAtLogin($0) }))
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    if let loginError = model.loginError {
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Text(loginError)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, 12)
                    }
                }

                SettingsSectionCard("Permissions & System Status") {
                    SettingsRow("Input Source",
                                subtitle: inputSourceSubtitle,
                                icon: "keyboard",
                                iconColor: .blue) {
                        HStack(spacing: 8) {
                            inputSourcePill
                            if !setup.keyboardSelected {
                                if setup.keyboardAdded {
                                    Button("Switch") { setup.selectKeyboard() }
                                        .controlSize(.small)
                                } else {
                                    Button("Open Settings") {
                                        SetupModel.openSettings("com.apple.Keyboard-Settings.extension")
                                    }
                                    .controlSize(.small)
                                }
                            }
                        }
                    }
                    SettingsRow("Microphone",
                                subtitle: microphoneSubtitle,
                                icon: "mic.fill",
                                iconColor: .purple) {
                        HStack(spacing: 8) {
                            microphonePill
                            switch setup.microphone {
                            case .authorized:
                                EmptyView()
                            case .notDetermined:
                                Button("Allow") { setup.requestMicrophone() }
                                    .controlSize(.small)
                            default:
                                Button("Open Settings") {
                                    SetupModel.openSettings("Privacy_Microphone")
                                }
                                .controlSize(.small)
                            }
                        }
                    }
                    SettingsRow("Accessibility",
                                subtitle: accessibilitySubtitle,
                                icon: "accessibility",
                                iconColor: .orange,
                                showDivider: false) {
                        HStack(spacing: 8) {
                            accessibilityPill
                            if !setup.accessibility {
                                Button("Grant") {
                                    DictationController.shared.requestAccessibility()
                                    SetupModel.openSettings("Privacy_Accessibility")
                                }
                                .controlSize(.small)
                            }
                        }
                    }
                }

                SettingsSectionCard {
                    HStack(alignment: .top, spacing: 12) {
                        AppIconMark(size: 32)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(appName).font(.headline)
                            Text("Version \(appVersion())")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text("Free Nepali transliteration and voice dictation powered by Google. Typed text and audio are never logged locally.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                }
            }
        }
    }

    private var inputSourceSubtitle: String {
        if setup.keyboardSelected { return "Nepali Input is your current keyboard." }
        if setup.keyboardAdded { return "Added — switch to it to start typing." }
        return "Required for romanized Nepali typing."
    }

    @ViewBuilder
    private var inputSourcePill: some View {
        if setup.keyboardSelected {
            StatusPill("Active", icon: "checkmark.circle.fill", tone: .positive)
        } else if setup.keyboardAdded {
            StatusPill("Enabled", icon: "keyboard", tone: .accent)
        } else {
            StatusPill("Not Added", icon: "exclamationmark.triangle.fill", tone: .warning)
        }
    }

    private var microphoneSubtitle: String {
        switch setup.microphone {
        case .authorized: return "Dictation can hear you."
        case .notDetermined: return "Required for dictation — you'll be asked to allow it."
        default: return "Dictation needs microphone access."
        }
    }

    @ViewBuilder
    private var microphonePill: some View {
        switch setup.microphone {
        case .authorized:
            StatusPill("Allowed", icon: "checkmark.circle.fill", tone: .positive)
        case .notDetermined:
            StatusPill("Not Set", icon: "questionmark.circle.fill", tone: .warning)
        default:
            StatusPill("Denied", icon: "exclamationmark.triangle.fill", tone: .warning)
        }
    }

    private var accessibilitySubtitle: String {
        setup.accessibility
            ? "The dictation key works in every keyboard."
            : "Optional — lets the dictation key work outside this keyboard."
    }

    @ViewBuilder
    private var accessibilityPill: some View {
        if setup.accessibility {
            StatusPill("Granted", icon: "checkmark.circle.fill", tone: .positive)
        } else {
            StatusPill("Optional", icon: "minus.circle.fill", tone: .neutral)
        }
    }
}
