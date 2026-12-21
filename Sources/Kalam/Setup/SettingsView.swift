import AppKit
import AVFoundation
import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case setup = "Setup"
    case languages = "Languages"
    case dictation = "Dictation"
    case typing = "Typing"
    case general = "General"

    /// Backward compatible alias: existing callers open Settings with `.settings`.
    static let settings: SettingsTab = .dictation

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .setup: return "checklist"
        case .languages: return "globe"
        case .dictation: return "waveform"
        case .typing: return "keyboard"
        case .general: return "gearshape"
        }
    }

    var subtitle: String {
        switch self {
        case .setup: return "Finish required steps"
        case .languages: return "Choose what you type and speak, and pin favorites to the menu bar."
        case .dictation: return "Language, shortcut & transcription"
        case .typing: return "Romanized typing in 29+ scripts"
        case .general: return "Permissions & app"
        }
    }

    /// Saturated badge tint for the sidebar's colored icon tile.
    var badgeColor: Color {
        switch self {
        case .setup: return Color(nsColor: .systemGreen)
        case .languages: return Color(nsColor: .systemIndigo)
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

/// Scrollable settings pane: uses full available width, clears the transparent titlebar at the top.
private struct SettingsPaneContainer<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            content()
                .padding(.horizontal, 28)
                .padding(.top, 40)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }
}

/// Pane title only — System Settings never puts a subtitle under it.
private struct SettingsPaneHeader: View {
    let title: String

    var body: some View {
        Text(title).font(.title2.weight(.semibold))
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
            .help(recording ? "Press a modifier or F-key — Esc to cancel" : "Click to record — Option, Command, Control, Shift, Fn, or an F-key")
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
    @ObservedObject private var languages = LanguagePreferences.shared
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
            case .languages: LanguagesSettingsView()
            case .dictation: SettingsView(model: settings, setup: setup)
            case .typing: TypingReferenceView(setup: setup, appName: appName)
            case .general: GeneralSettingsView(model: settings, setup: setup, appName: appName)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: setup.tab)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                AppIconMark(size: 32)
                Text(appName).font(.system(size: 15, weight: .semibold))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.top, 36)
            .padding(.bottom, 18)

            VStack(spacing: 2) {
                ForEach(SettingsTab.allCases) { tab in
                    sidebarRow(tab)
                }
            }
            .padding(.horizontal, 10)

            Spacer(minLength: 12)

            HStack(spacing: 7) {
                Circle()
                    .fill(setup.isCoreSetupComplete ? Color(nsColor: .systemGreen) : Color(nsColor: .systemOrange))
                    .frame(width: 7, height: 7)
                Text(sidebarLanguageHint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .help("\(hotkeyHint(settings.hotkey)) to dictate")
        }
        .frame(width: 200)
        .frame(maxHeight: .infinity)
        .background(
            VisualEffectView(material: .sidebar, blendingMode: .behindWindow)
                .ignoresSafeArea(edges: [.top, .bottom])
        )
    }

    /// Live footer hint, e.g. `NE · ⌥ Right Option` (or `NE / EN · …` when
    /// typing and dictation use different languages).
    private var sidebarLanguageHint: String {
        let typingCode = languages.typingLanguage.shortCode.uppercased()
        let dictationCode = languages.dictationLanguage.shortCode.uppercased()
        let codes = typingCode == dictationCode ? typingCode : "\(typingCode) / \(dictationCode)"
        return "\(codes) · \(hotkeyHint(settings.hotkey))"
    }

    private func sidebarRow(_ tab: SettingsTab) -> some View {
        let selected = setup.tab == tab
        return Button {
            withAnimation(.easeInOut(duration: 0.18)) { setup.tab = tab }
        } label: {
            HStack(spacing: 8) {
                sidebarBadge(tab)
                Text(tab.rawValue)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                Spacer(minLength: 6)
                sidebarRowTrailing(tab)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(rowBackgroundColor(selected: selected, tab: tab))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.rawValue)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .onHover { hovering in hoveredTab = hovering ? tab : nil }
    }

    /// 20×20 rounded colored tile with a white SF Symbol, System Settings style.
    private func sidebarBadge(_ tab: SettingsTab) -> some View {
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        return shape
            .fill(
                LinearGradient(
                    colors: [tab.badgeColor, tab.badgeColor.opacity(0.85)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .frame(width: 20, height: 20)
            .overlay(
                Image(systemName: tab.icon)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.white)
            )
            .overlay(shape.stroke(Color.white.opacity(0.18), lineWidth: 0.5))
            .fixedSize()
    }

    private func rowBackgroundColor(selected: Bool, tab: SettingsTab) -> Color {
        if selected { return Color.accentColor.opacity(0.15) }
        if hoveredTab == tab { return Color.primary.opacity(0.06) }
        return .clear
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
    @ObservedObject var setup: SetupModel
    @ObservedObject private var languages = LanguagePreferences.shared

    /// Favorites-first quick list for the dictation picker; the active language
    /// is always present so the picker never renders blank.
    private var quickDictationLanguages: [Language] {
        var quick = languages.favorites.isEmpty ? LanguageCatalog.speechLanguages : languages.favorites
        if !quick.contains(where: { $0.id == languages.dictationLanguage.id }) {
            quick.insert(languages.dictationLanguage, at: 0)
        }
        return quick
    }

    private var dictationLanguageSelection: Binding<String> {
        Binding(
            get: { languages.dictationLanguageID },
            set: { id in
                let pool = quickDictationLanguages + LanguageCatalog.speechLanguages
                if let language = pool.first(where: { $0.id == id }) {
                    languages.selectDictationLanguage(language)
                    model.lang = language.speechCode
                }
            }
        )
    }

    private var triggerSelection: Binding<Int> {
        Binding(
            get: { model.toggles ? 1 : 0 },
            set: { model.toggles = $0 == 1 }
        )
    }

    private var modeSelection: Binding<Int> {
        Binding(
            get: { model.mode == .streaming ? 1 : 0 },
            set: { model.mode = $0 == 1 ? .streaming : .atOnce }
        )
    }

    /// One dynamic sentence under the card, replacing per-row explanations.
    private var dictationFooter: String {
        let trigger = model.toggles
            ? "Press \(hotkeyHint(model.hotkey)) to start, press again to insert."
            : "Hold \(hotkeyHint(model.hotkey)) to speak, or double-press for hands-free."
        let mode = model.mode == .atOnce
            ? "At Once sends pauses for highest accuracy."
            : "Streaming shows live text as you speak."
        return "\(trigger) \(mode)"
    }

    var body: some View {
        SettingsPaneContainer {
            VStack(alignment: .leading, spacing: 16) {
                SettingsPaneHeader(title: "Dictation")

                SettingsSectionCard(footer: dictationFooter) {
                    SettingsRow("Language", icon: "globe", iconColor: .blue) {
                        HStack(spacing: 8) {
                            Picker("", selection: dictationLanguageSelection) {
                                ForEach(quickDictationLanguages, id: \.id) { language in
                                    Text(language.displayLabel).tag(language.id)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 170)
                            Button("All…") { setup.tab = .languages }
                                .buttonStyle(.link)
                                .controlSize(.small)
                                .fixedSize()
                        }
                    }
                    SettingsRow("Dictation Key", icon: "command", iconColor: .orange) {
                        HotkeyRecorder(key: $model.hotkey)
                            .help("A modifier key (Option, Command, Control, Shift, Fn) or an F-key")
                    }
                    SettingsRow("Trigger", icon: "waveform", iconColor: .purple) {
                        Picker("", selection: triggerSelection) {
                            Text("Hold").tag(0)
                            Text("Toggle").tag(1)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                    }
                    SettingsRow("Mode", icon: "doc.text.fill", iconColor: .teal) {
                        Picker("", selection: modeSelection) {
                            Text("At Once").tag(0)
                            Text("Streaming").tag(1)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                    }
                    SettingsRow("Sound Effects",
                                icon: "speaker.wave.2.fill",
                                iconColor: .purple,
                                showDivider: false) {
                        Toggle("", isOn: $model.playsSoundEffects)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }
                }
            }
        }
    }
}

/// Languages pane: pick typing/dictation languages, pin menu-bar favorites, and browse the full catalog.
struct LanguagesSettingsView: View {
    @ObservedObject private var languages = LanguagePreferences.shared
    @State private var suggestions = SmartLanguageSuggester.detect()
    @State private var searchText = ""
    @State private var capabilityFilter: CapabilityFilter = .all

    private enum CapabilityFilter: Hashable {
        case all, typeAndSpeak, speakOnly

        var title: String {
            switch self {
            case .all: return "All"
            case .typeAndSpeak: return "Typing"
            case .speakOnly: return "Voice"
            }
        }
    }

    private static let regionOrder: [LanguageRegion] = [
        .southAsian, .eastAsian, .middleEastern, .european, .african, .global,
    ]

    private static func regionTitle(_ region: LanguageRegion) -> String {
        switch region {
        case .southAsian: return "South Asian"
        case .eastAsian: return "East Asian"
        case .middleEastern: return "Middle Eastern"
        case .european: return "European & Cyrillic"
        case .african: return "African"
        case .global: return "English & Global"
        }
    }

    private var filteredLanguages: [Language] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return LanguageCatalog.all.filter { language in
            switch capabilityFilter {
            case .all:
                break
            case .typeAndSpeak:
                guard language.supportsTyping else { return false }
            case .speakOnly:
                guard !language.supportsTyping else { return false }
            }
            guard !query.isEmpty else { return true }
            let haystacks = [
                language.name, language.nativeName, language.shortCode,
                language.speechCode, language.displayLabel, Self.regionTitle(language.region),
            ]
            return haystacks.contains { $0.lowercased().contains(query) }
        }
    }

    private var groupedLanguages: [(region: LanguageRegion, languages: [Language])] {
        Self.regionOrder.compactMap { region in
            let languages = filteredLanguages.filter { $0.region == region }
            return languages.isEmpty ? nil : (region: region, languages: languages)
        }
    }

    var body: some View {
        SettingsPaneContainer {
            VStack(alignment: .leading, spacing: 16) {
                SettingsPaneHeader(title: "Languages")

                syncCard
                menuBarCard
                allLanguagesCard
            }
        }
    }

    /// Languages that are suggested but not yet pinned to the menu bar.
    private var unpinnedSuggestions: [Language] {
        suggestions.suggested.filter { !languages.isFavorite($0.id) }
    }

    // MARK: Sync & active summary

    private var syncCard: some View {
        SettingsSectionCard {
            SettingsRow("Sync Typing & Dictation",
                        icon: "arrow.triangle.2.circlepath",
                        iconColor: .blue) {
                Toggle("", isOn: $languages.syncLanguages)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
            }
            if languages.syncLanguages {
                SettingsRow("Active Language",
                            icon: "globe",
                            iconColor: .blue,
                            showDivider: false) {
                    activeLanguagePill(languages.typingLanguage.supportsTyping ? languages.typingLanguage : languages.dictationLanguage)
                }
            } else {
                SettingsRow("Typing", icon: "keyboard", iconColor: .blue) {
                    Picker("", selection: typingPickerSelection) {
                        ForEach(LanguageCatalog.typingLanguages, id: \.id) { language in
                            Text(language.displayLabel).tag(language.id)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 170)
                }
                SettingsRow("Dictation",
                            icon: "mic.fill",
                            iconColor: .purple,
                            showDivider: false) {
                    Picker("", selection: dictationPickerSelection) {
                        ForEach(LanguageCatalog.speechLanguages, id: \.id) { language in
                            Text(language.displayLabel).tag(language.id)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 170)
                }
            }
        }
    }

    private var typingPickerSelection: Binding<String> {
        Binding(
            get: { languages.typingLanguageID },
            set: { id in
                if let language = LanguageCatalog.typingLanguages.first(where: { $0.id == id }) {
                    languages.selectTypingLanguage(language)
                }
            }
        )
    }

    private var dictationPickerSelection: Binding<String> {
        Binding(
            get: { languages.dictationLanguageID },
            set: { id in
                if let language = LanguageCatalog.speechLanguages.first(where: { $0.id == id }) {
                    languages.selectDictationLanguage(language)
                }
            }
        )
    }

    private func activeLanguagePill(_ language: Language) -> some View {
        HStack(spacing: 6) {
            Text(language.shortCode.uppercased())
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Color.accentColor)
            Text(language.displayLabel)
                .font(.caption.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Capsule().fill(Color.accentColor.opacity(0.14)))
        .overlay(Capsule().stroke(Color.accentColor.opacity(0.35), lineWidth: AppMetrics.hairlineWidth))
    }

    // MARK: Menu bar favorites & suggestions

    /// One full-width card: pinned favorites on top, then — below a
    /// hairline, only while any remain unpinned — region suggestions.
    private var menuBarCard: some View {
        SettingsSectionCard("Menu Bar") {
            VStack(alignment: .leading, spacing: 0) {
                if languages.favorites.isEmpty {
                    Text("No pinned languages — star one below.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(12)
                } else {
                    WrappingChipLayout(spacing: 6, lineSpacing: 6) {
                        ForEach(languages.favorites, id: \.id) { language in
                            favoriteChip(language)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                }

                if !unpinnedSuggestions.isEmpty {
                    Rectangle()
                        .fill(Color(nsColor: .separatorColor))
                        .frame(height: AppMetrics.hairlineWidth)
                        .padding(.horizontal, 12)

                    HStack(alignment: .top, spacing: 10) {
                        Text(suggestions.headerTitle)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.top, 4)
                        WrappingChipLayout(spacing: 6, lineSpacing: 6) {
                            ForEach(unpinnedSuggestions, id: \.id) { language in
                                suggestedChip(language)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(12)
                }
            }
        }
    }

    private func favoriteChip(_ language: Language) -> some View {
        let isActive = languages.typingLanguageID == language.id || languages.dictationLanguageID == language.id
        return HStack(spacing: 4) {
            Button { activate(language) } label: {
                HStack(spacing: 5) {
                    Text(language.shortCode.uppercased())
                        .font(.system(size: 10, weight: .bold))
                    Text(language.nativeName)
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                    if isActive {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9, weight: .bold))
                    }
                }
                .foregroundStyle(isActive ? Color.accentColor : Color.primary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Use \(language.name)")
            Button { languages.toggleFavorite(language.id) } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(Color.secondary)
            }
            .buttonStyle(.plain)
            .help("Remove \(language.name) from menu bar favorites")
            .accessibilityLabel("Remove \(language.name) from menu bar favorites")
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Capsule().fill(isActive ? Color.accentColor.opacity(0.14) : Color.secondary.opacity(0.08)))
        .overlay(Capsule().stroke(isActive ? Color.accentColor.opacity(0.35) : Color.secondary.opacity(0.15),
                                   lineWidth: AppMetrics.hairlineWidth))
    }

    private func suggestedChip(_ language: Language) -> some View {
        let isActive = languages.typingLanguageID == language.id || languages.dictationLanguageID == language.id
        return Button { selectSuggested(language) } label: {
            HStack(spacing: 4) {
                Image(systemName: "plus")
                    .font(.system(size: 8, weight: .bold))
                Text(language.name)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                if isActive {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                }
            }
            .foregroundStyle(isActive ? Color.accentColor : Color.primary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Capsule().fill(isActive ? Color.accentColor.opacity(0.14) : Color.secondary.opacity(0.08)))
            .overlay(Capsule().stroke(isActive ? Color.accentColor.opacity(0.35) : Color.secondary.opacity(0.15),
                                       lineWidth: AppMetrics.hairlineWidth))
        }
        .buttonStyle(.plain)
        .help("Use \(language.name) and pin to menu bar favorites")
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    /// One tap from the suggestion strip: activate the language and pin it
    /// to the menu bar favorites (already-pinned languages stay pinned).
    private func selectSuggested(_ language: Language) {
        activate(language)
        if !languages.isFavorite(language.id) {
            languages.toggleFavorite(language.id)
        }
    }

    private func activate(_ language: Language) {
        if languages.syncLanguages {
            languages.selectLanguage(language)
        } else if language.supportsTyping {
            languages.selectTypingLanguage(language)
        } else {
            languages.selectDictationLanguage(language)
        }
    }

    // MARK: All languages — search header + grouped rows in one card

    private var allLanguagesCard: some View {
        SettingsSectionCard("All Languages") {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        TextField("Search languages…", text: $searchText)
                            .textFieldStyle(.plain)
                        if !searchText.isEmpty {
                            Button { searchText = "" } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Clear search")
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .frame(minWidth: 160, maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.secondary.opacity(0.10))
                    )

                    Picker("", selection: $capabilityFilter) {
                        Text(CapabilityFilter.all.title).tag(CapabilityFilter.all)
                        Text(CapabilityFilter.typeAndSpeak.title).tag(CapabilityFilter.typeAndSpeak)
                        Text(CapabilityFilter.speakOnly.title).tag(CapabilityFilter.speakOnly)
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.small)
                    .labelsHidden()
                    .fixedSize()
                    .layoutPriority(1)
                }
                .padding(12)

                Rectangle()
                    .fill(Color(nsColor: .separatorColor))
                    .frame(height: AppMetrics.hairlineWidth)
                    .padding(.horizontal, 12)

                if groupedLanguages.isEmpty {
                    Text(searchText.isEmpty ? "No languages available." : "No languages match “\(searchText)”.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(20)
                } else {
                    ForEach(Array(groupedLanguages.enumerated()), id: \.offset) { groupIndex, group in
                        Text(Self.regionTitle(group.region))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 12)
                            .padding(.top, groupIndex == 0 ? 10 : 14)
                            .padding(.bottom, 2)

                        ForEach(Array(group.languages.enumerated()), id: \.offset) { index, language in
                            LanguageListRow(languages: languages, language: language,
                                            showDivider: index < group.languages.count - 1)
                        }
                    }
                    .padding(.bottom, 8)
                }
            }
        }
    }
}

/// One catalog row: name + native name on one line, capability caption,
/// mode actions, and the menu-bar favorite star.
private struct LanguageListRow: View {
    @ObservedObject var languages: LanguagePreferences
    let language: Language
    var showDivider: Bool = true

    private var isFavorite: Bool { languages.favoriteIDs.contains(language.id) }
    private var isActiveTyping: Bool { languages.typingLanguageID == language.id }
    private var isActiveDictation: Bool { languages.dictationLanguageID == language.id }

    var body: some View {
        // Single-line ~34pt row: name + native name, capability caption,
        // mode action, star. The short code lives in the tooltip.
        HStack(spacing: 10) {
            Text(language.name)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
            Text(language.nativeName)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Spacer(minLength: 10)

            Text(language.supportsTyping ? "Type & Speak" : "Voice")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            actions
            starButton
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            if showDivider {
                Rectangle()
                    .fill(Color(nsColor: .separatorColor))
                    .frame(height: AppMetrics.hairlineWidth)
                    .padding(.leading, 12)
                    .padding(.trailing, 12)
            }
        }
        .help("\(language.name) · \(language.nativeName) · \(language.shortCode.uppercased())")
    }

    @ViewBuilder private var actions: some View {
        if languages.syncLanguages {
            if isActiveDictation || (language.supportsTyping && isActiveTyping) {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                    Text("Active")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(Color(nsColor: .systemGreen))
                .lineLimit(1)
                .fixedSize()
            } else {
                Button("Use") { languages.selectLanguage(language) }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .fixedSize()
            }
        } else {
            HStack(spacing: 6) {
                if language.supportsTyping {
                    modePill(title: "Type", isActive: isActiveTyping, tint: Color(nsColor: .systemBlue)) {
                        languages.selectTypingLanguage(language)
                    }
                }
                modePill(title: "Speak", isActive: isActiveDictation, tint: Color(nsColor: .systemPurple)) {
                    languages.selectDictationLanguage(language)
                }
            }
        }
    }

    private func modePill(title: String, isActive: Bool, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if isActive {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                }
                Text(title)
                    .font(.caption.weight(.semibold))
            }
            .foregroundStyle(isActive ? Color.white : Color.primary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(isActive ? tint : Color.secondary.opacity(0.10)))
        }
        .buttonStyle(.plain)
        .help(isActive ? "\(title) language is active" : "Use for \(title.lowercased())")
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    private var starButton: some View {
        Button { languages.toggleFavorite(language.id) } label: {
            Image(systemName: isFavorite ? "star.fill" : "star")
                .font(.system(size: 13))
                .foregroundStyle(isFavorite ? Color.orange : Color.secondary)
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(isFavorite ? "Remove from menu bar favorites" : "Pin to menu bar favorites")
        .accessibilityLabel(isFavorite
            ? "Remove \(language.name) from menu bar favorites"
            : "Pin \(language.name) to menu bar favorites")
    }
}

/// Left-to-right wrapping layout for the favorites chips.
private struct WrappingChipLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    private func rows(sizes: [CGSize], maxWidth: CGFloat?) -> [[Int]] {
        guard let maxWidth, maxWidth > 0 else { return [Array(sizes.indices)] }
        var result: [[Int]] = []
        var current: [Int] = []
        var currentWidth: CGFloat = 0
        for (index, size) in sizes.enumerated() {
            let added = current.isEmpty ? size.width : spacing + size.width
            if !current.isEmpty, currentWidth + added > maxWidth {
                result.append(current)
                current = [index]
                currentWidth = size.width
            } else {
                current.append(index)
                currentWidth += added
            }
        }
        if !current.isEmpty { result.append(current) }
        return result.isEmpty ? [[]] : result
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let rowIndices = rows(sizes: sizes, maxWidth: proposal.width)
        var totalHeight: CGFloat = 0
        var maxRowWidth: CGFloat = 0
        for (rowIndex, row) in rowIndices.enumerated() {
            let rowHeight = row.map { sizes[$0].height }.max() ?? 0
            let rowWidth = row.reduce(CGFloat(0)) { $0 + sizes[$1].width } + spacing * CGFloat(max(row.count - 1, 0))
            maxRowWidth = max(maxRowWidth, rowWidth)
            totalHeight += rowHeight + (rowIndex < rowIndices.count - 1 ? lineSpacing : 0)
        }
        return CGSize(width: maxRowWidth, height: totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        guard !subviews.isEmpty else { return }
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let rowIndices = rows(sizes: sizes, maxWidth: bounds.width)
        var y = bounds.minY
        for (rowIndex, row) in rowIndices.enumerated() {
            let rowHeight = row.map { sizes[$0].height }.max() ?? 0
            var x = bounds.minX
            for index in row {
                let size = sizes[index]
                subviews[index].place(
                    at: CGPoint(x: x, y: y + (rowHeight - size.height) / 2),
                    anchor: .topLeading,
                    proposal: .unspecified
                )
                x += size.width + spacing
            }
            y += rowHeight + (rowIndex < rowIndices.count - 1 ? lineSpacing : 0)
        }
    }
}

/// Typing pane: live keyboard status, romanized examples, and shortcuts reference.
struct TypingReferenceView: View {
    @ObservedObject var setup: SetupModel
    @ObservedObject private var languages = LanguagePreferences.shared
    let appName: String

    private var activeLang: Language { languages.typingLanguage }

    private var typingLanguageSelection: Binding<String> {
        Binding(
            get: { languages.typingLanguageID },
            set: { id in
                if let language = LanguageCatalog.typingLanguages.first(where: { $0.id == id }) {
                    languages.selectTypingLanguage(language)
                }
            }
        )
    }

    var body: some View {
        SettingsPaneContainer {
            VStack(alignment: .leading, spacing: 16) {
                SettingsPaneHeader(title: "Typing")

                if !setup.keyboardSelected {
                    noticeBar
                }

                SettingsSectionCard {
                    SettingsRow("Language") {
                        Picker("", selection: typingLanguageSelection) {
                            ForEach(LanguageCatalog.typingLanguages, id: \.id) { language in
                                Text(language.displayLabel).tag(language.id)
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                        .frame(width: 190)
                    }
                }

                SettingsSectionCard("Examples") {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        ForEach(Array(activeLang.examples.enumerated()), id: \.offset) { _, example in
                            HStack(spacing: 8) {
                                Text(example.roman)
                                    .font(.system(.body, design: .monospaced))
                                    .fontWeight(.medium)
                                Image(systemName: "arrow.right")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(example.native)
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 2)
                            .padding(.horizontal, 4)
                        }
                    }
                    .padding(12)
                }

                SettingsSectionCard("Shortcuts") {
                    SettingsRow("Pick suggestion") {
                        KeycapView("1–9", size: .compact)
                    }
                    SettingsRow("Commit + space") {
                        KeycapView("Space", size: .compact)
                    }
                    SettingsRow("Commit") {
                        KeycapView("Return", size: .compact)
                    }
                    SettingsRow("Move selection") {
                        HStack(spacing: 6) {
                            KeycapView("←", size: .compact)
                            KeycapView("→", size: .compact)
                        }
                    }
                    SettingsRow("Change page") {
                        HStack(spacing: 6) {
                            KeycapView("-", size: .compact)
                            KeycapView("=", size: .compact)
                        }
                    }
                    if activeLang.usesDanda {
                        SettingsRow("Insert danda (।)") {
                            KeycapView("/", size: .compact)
                        }
                    }
                    SettingsRow("Cancel", showDivider: false) {
                        KeycapView("Esc", size: .compact)
                    }
                }
            }
        }
    }

    /// Slim one-line notice, shown only while Kalam isn't the active
    /// keyboard: an icon, one short phrase, and the single next action.
    private var noticeBar: some View {
        let added = setup.keyboardAdded
        return HStack(spacing: 8) {
            Image(systemName: "keyboard")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(added ? Color.accentColor : Color(nsColor: .systemOrange))
            Text(added ? "\(appName) is not active" : "\(appName) is not added")
                .font(.system(size: 13, weight: .medium))
                .lineLimit(1)
            Spacer(minLength: 8)
            if added {
                Button("Switch to \(appName)") { setup.selectKeyboard() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .fixedSize()
            } else {
                Button("Open Keyboard Settings") {
                    SetupModel.openSettings("com.apple.Keyboard-Settings.extension")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .fixedSize()
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill((added ? Color.accentColor : Color(nsColor: .systemOrange)).opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke((added ? Color.accentColor : Color(nsColor: .systemOrange)).opacity(0.25),
                        lineWidth: AppMetrics.hairlineWidth)
        )
    }
}

/// General pane: app preferences, live permissions dashboard, and about.
struct GeneralSettingsView: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var setup: SetupModel
    let appName: String

    var body: some View {
        SettingsPaneContainer {
            VStack(alignment: .leading, spacing: 16) {
                SettingsPaneHeader(title: "General")

                SettingsSectionCard {
                    SettingsRow("Show in Menu Bar",
                                icon: "menubar.rectangle",
                                iconColor: .teal) {
                        Toggle("", isOn: $model.showsMenuBarIcon)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }
                    SettingsRow("Start at Login",
                                subtitle: model.loginError,
                                icon: "sunrise.fill",
                                iconColor: .orange,
                                showDivider: false) {
                        Toggle("", isOn: Binding(get: { model.startsAtLogin }, set: { model.setStartsAtLogin($0) }))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }
                }

                SettingsSectionCard("Permissions") {
                    SettingsRow("Keyboard", icon: "keyboard", iconColor: .blue) {
                        HStack(spacing: 8) {
                            inputSourcePill
                            if !setup.keyboardSelected {
                                if setup.keyboardAdded {
                                    Button("Switch") { setup.selectKeyboard() }
                                        .controlSize(.small)
                                        .fixedSize()
                                } else {
                                    Button("Open Settings") {
                                        SetupModel.openSettings("com.apple.Keyboard-Settings.extension")
                                    }
                                    .controlSize(.small)
                                    .fixedSize()
                                }
                            }
                        }
                    }
                    SettingsRow("Microphone", icon: "mic.fill", iconColor: .purple) {
                        HStack(spacing: 8) {
                            microphonePill
                            switch setup.microphone {
                            case .authorized:
                                EmptyView()
                            case .notDetermined:
                                Button("Allow") { setup.requestMicrophone() }
                                    .controlSize(.small)
                                    .fixedSize()
                            default:
                                Button("Open Settings") {
                                    SetupModel.openSettings("Privacy_Microphone")
                                }
                                .controlSize(.small)
                                .fixedSize()
                            }
                        }
                    }
                    SettingsRow("Accessibility",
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
                                .fixedSize()
                            }
                        }
                    }
                }

                // Quiet about line — no card.
                HStack(spacing: 10) {
                    AppIconMark(size: 28)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            Text(appName)
                                .font(.system(size: 13, weight: .semibold))
                            Text("Version \(appVersion())")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text("Powered by Google · Nothing is logged.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.top, 4)
            }
        }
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

    @ViewBuilder
    private var accessibilityPill: some View {
        if setup.accessibility {
            StatusPill("Granted", icon: "checkmark.circle.fill", tone: .positive)
        } else {
            StatusPill("Optional", icon: "minus.circle.fill", tone: .neutral)
        }
    }
}
