import AppKit
import AVFoundation
import Carbon.HIToolbox
import SwiftUI

/// Live state of everything the user has to do once. While the window is open this observes
/// input-source changes and app activation so each step ticks itself off the moment the user
/// finishes it in System Settings (with a lightweight timer as a fallback for permissions).
final class SetupModel: ObservableObject {
    @Published var keyboardAdded = false
    @Published var keyboardSelected = false
    @Published var microphone = AVAuthorizationStatus.notDetermined
    @Published var accessibility = false
    @Published var tab = SettingsTab.setup

    private var timer: Timer?
    private var distributedTokens: [NSObjectProtocol] = []
    private var localTokens: [NSObjectProtocol] = []

    // MARK: Derived state (shared with the sidebar / General views)

    var micGranted: Bool { microphone == .authorized }
    var isCoreSetupComplete: Bool { keyboardAdded && micGranted }
    var requiredTotalCount: Int { 3 }
    var requiredCompletedCount: Int { [keyboardAdded, keyboardSelected, micGranted].filter { $0 }.count }
    var remainingRequiredCount: Int { requiredTotalCount - requiredCompletedCount }
    var allStepsComplete: Bool { keyboardAdded && keyboardSelected && micGranted && accessibility }

    func startPolling() {
        refresh()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.refresh() }

        // Re-entry must not stack observers: clear any previous registration first.
        stopObserving()

        let tisNames = [
            NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            NSNotification.Name(kTISNotifyEnabledKeyboardInputSourcesChanged as String),
        ]
        distributedTokens = tisNames.map { name in
            DistributedNotificationCenter.default().addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.refresh()
            }
        }
        localTokens = [
            NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                self?.refresh()
            },
        ]
    }

    func stopPolling() {
        timer?.invalidate()
        timer = nil
        stopObserving()
    }

    private func stopObserving() {
        for token in distributedTokens { DistributedNotificationCenter.default().removeObserver(token) }
        distributedTokens.removeAll()
        for token in localTokens { NotificationCenter.default.removeObserver(token) }
        localTokens.removeAll()
    }

    deinit {
        stopPolling()
    }

    func refresh() {
        let source = Self.inputSource()
        keyboardAdded = source.map { Self.bool($0, kTISPropertyInputSourceIsEnabled) } ?? false
        keyboardSelected = Self.currentKeyboardBundleID() == Bundle.main.bundleIdentifier
        microphone = AVCaptureDevice.authorizationStatus(for: .audio)
        accessibility = AXIsProcessTrusted()
    }

    func selectKeyboard() {
        if let source = Self.inputSource() { TISSelectInputSource(source) }
        refresh()
    }

    func requestMicrophone() {
        if microphone == .notDetermined {
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] _ in DispatchQueue.main.async { self?.refresh() } }
        } else {
            Self.openSettings("Privacy_Microphone")
        }
    }

    static func openSettings(_ pane: String) {
        let url = pane.hasPrefix("com.apple") ? "x-apple.systempreferences:\(pane)"
                                              : "x-apple.systempreferences:com.apple.preference.security?\(pane)"
        if let url = URL(string: url) { NSWorkspace.shared.open(url) }
    }

    private static func inputSource() -> TISInputSource? {
        guard let id = Bundle.main.bundleIdentifier else { return nil }
        let filter = [kTISPropertyBundleID: id] as CFDictionary
        guard let list = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource] else { return nil }
        return list.first
    }

    static func currentKeyboardBundleID() -> String? {
        let current = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
        guard let raw = TISGetInputSourceProperty(current, kTISPropertyBundleID) else { return nil }
        return Unmanaged<CFString>.fromOpaque(raw).takeUnretainedValue() as String
    }

    private static func bool(_ source: TISInputSource, _ key: CFString) -> Bool {
        guard let raw = TISGetInputSourceProperty(source, key) else { return false }
        return CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(raw).takeUnretainedValue())
    }
}

struct SetupView: View {
    @ObservedObject var model: SetupModel
    @ObservedObject var languages = LanguagePreferences.shared
    let appName: String
    let onDone: () -> Void

    @State private var tryText = ""
    @FocusState private var tryFocused: Bool

    /// On-device region/keyboard suggestions for the playground quick-pick strip.
    @State private var suggestions = SmartLanguageSuggester.detect()

    // Expansion: automatic (the next incomplete required step) unless the user taps a header.
    // A manual choice is stamped with the progress count it was made at, so completing a step
    // hands expansion back to the next step automatically.
    @State private var manualStep: Int?
    @State private var manualStamp = -1

    private var hotkeyTitle: String { DictationController.shared.hotkeyKey.title }

    private var firstExampleRoman: String {
        languages.typingLanguage.examples.first?.roman ?? "namaste"
    }

    /// Playground picker selection: resolves the ID back to a catalog language
    /// and routes the choice through `LanguagePreferences` (sync-aware).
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

    private var automaticStep: Int? {
        if model.isCoreSetupComplete { return nil }
        if !model.keyboardAdded { return 1 }
        if !model.keyboardSelected { return 2 }
        if !model.micGranted { return 3 }
        return nil
    }

    private func isExpanded(_ step: Int) -> Bool {
        if manualStamp == model.requiredCompletedCount { return manualStep == step }
        return automaticStep == step
    }

    private func toggleStep(_ step: Int) {
        manualStep = isExpanded(step) ? nil : step
        manualStamp = model.requiredCompletedCount
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    if model.isCoreSetupComplete { successBanner }
                    stepsCard
                    tryItCard
                }
                .padding(.horizontal, 28)
                .padding(.top, 40)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(.easeInOut(duration: 0.25), value: model.isCoreSetupComplete)
            }
            .scrollIndicators(.hidden)

            Divider()
            footer
        }
        // MainView (the window root) owns the polling lifecycle so badges stay live on every
        // pane; starting here too is idempotent and keeps standalone hosts (debug renders) live.
        // Deliberately no stopPolling on disappear: switching panes must not kill polling.
        .onAppear { model.startPolling() }
    }

    // MARK: Header & progress

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("Set up \(appName)")
                    .font(.title2.weight(.semibold))
                Spacer(minLength: 12)
                if model.isCoreSetupComplete {
                    Text("Ready")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.green)
                } else {
                    Text("\(model.requiredCompletedCount) of \(model.requiredTotalCount)")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            ProgressView(
                value: Double(model.requiredCompletedCount),
                total: Double(model.requiredTotalCount)
            )
            .progressViewStyle(.linear)
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var successBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 15))
                .foregroundStyle(.green)
            Text("All set — start typing or hold \(hotkeyTitle) to speak.")
                .font(.callout)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.green.opacity(0.12)))
    }

    // MARK: Steps

    private var stepsCard: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return VStack(spacing: 0) {
            step1
            stepDivider
            step2
            stepDivider
            step3
            stepDivider
            step4
        }
        .background(shape.fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(shape.stroke(Color.primary.opacity(0.08), lineWidth: 0.5))
        .clipShape(shape)
    }

    private var stepDivider: some View {
        Rectangle()
            .fill(Color(nsColor: .separatorColor))
            .frame(height: 0.5)
            .padding(.leading, 46)
    }

    private var step1: some View {
        SetupStepRow(number: 1, title: "Add Keyboard", done: model.keyboardAdded,
                     isActive: automaticStep == 1, isExpanded: isExpanded(1),
                     onToggle: { toggleStep(1) }) {
            VStack(alignment: .leading, spacing: 8) {
                BreadcrumbBar(items: ["System Settings", "Keyboard", "Input Sources", "+", "Search “\(appName)”"])
                Text("Listed under English — scroll to K or type “\(appName)” in Search.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    Button("Open Keyboard Settings") { SetupModel.openSettings("com.apple.Keyboard-Settings.extension") }
                        .buttonStyle(.borderedProminent)
                    HStack(spacing: 5) {
                        Circle()
                            .fill(model.keyboardAdded ? Color.green : Color.secondary.opacity(0.5))
                            .frame(width: 6, height: 6)
                        Text(model.keyboardAdded ? "Added" : "Detects automatically")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var step2: some View {
        SetupStepRow(number: 2, title: "Switch to \(appName)", done: model.keyboardSelected,
                     isActive: automaticStep == 2, isExpanded: isExpanded(2),
                     enabled: model.keyboardAdded,
                     onToggle: { toggleStep(2) }) {
            HStack(spacing: 10) {
                Button("Switch to \(appName)") { model.selectKeyboard() }
                    .buttonStyle(.borderedProminent)
                    .disabled(!model.keyboardAdded)
                Text(model.keyboardAdded ? "Or pick it from the menu bar." : "Add \(appName) in Step 1 first.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var step3: some View {
        SetupStepRow(number: 3, title: "Allow Microphone", done: model.micGranted,
                     isActive: automaticStep == 3, isExpanded: isExpanded(3),
                     onToggle: { toggleStep(3) }) {
            VStack(alignment: .leading, spacing: 8) {
                Text(microphoneNote)
                    .font(.callout).foregroundStyle(.secondary)
                Button(model.microphone == .notDetermined ? "Allow Microphone" : "Open Microphone Settings") {
                    model.requestMicrophone()
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private var microphoneNote: String {
        switch model.microphone {
        case .denied: return "\(appName) is off. Turn it on, then come back."
        case .restricted: return "Microphone access is restricted on this Mac."
        default: return "Audio is sent to Google only while holding the key."
        }
    }

    private var step4: some View {
        SetupStepRow(number: 4, title: "Accessibility", done: model.accessibility,
                     isActive: automaticStep == 4, isExpanded: isExpanded(4),
                     optional: true,
                     onToggle: { toggleStep(4) }) {
            if model.accessibility {
                Text("Accessibility is on.")
                    .font(.callout).foregroundStyle(.secondary)
            } else {
                HStack(spacing: 10) {
                    Button("Grant Accessibility") {
                        DictationController.shared.requestAccessibility()
                        SetupModel.openSettings("Privacy_Accessibility")
                    }
                    .buttonStyle(.borderedProminent)
                    Text("Lets dictation work in other keyboards.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: Try it

    private var tryItCard: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text("Try it").font(.headline)
                Spacer(minLength: 12)
                keyboardStatus
                Picker("Typing language", selection: typingLanguageSelection) {
                    ForEach(LanguageCatalog.typingLanguages, id: \.id) { language in
                        Text(language.displayLabel).tag(language.id)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(width: 170)
                .help("Typing language")
            }

            if !suggestions.suggested.isEmpty {
                suggestedStrip
            }

            tryField

            if !languages.typingLanguage.examples.isEmpty {
                examplesLine
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(shape.stroke(Color.primary.opacity(0.08), lineWidth: 0.5))
        .clipShape(shape)
    }

    private var keyboardStatus: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(model.keyboardSelected ? Color.green : Color.orange)
                .frame(width: 7, height: 7)
            Text(model.keyboardSelected ? "\(appName) active" : "Not active")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var tryField: some View {
        ZStack(alignment: .trailing) {
            TextField("Type “\(firstExampleRoman)” + Space, or hold \(hotkeyTitle)", text: $tryText)
                .textFieldStyle(.roundedBorder)
                .focused($tryFocused)
            if !tryText.isEmpty {
                Button { tryText = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .padding(.trailing, 6)
                .accessibilityLabel("Clear")
            }
        }
    }

    // MARK: Suggested languages

    /// Compact quick picks derived on-device from the Mac's region,
    /// preferred languages, and enabled keyboards.
    private var suggestedStrip: some View {
        HStack(spacing: 6) {
            Text("Suggested:")
                .font(.caption).foregroundStyle(.secondary)
                .lineLimit(1)
            ForEach(Array(suggestions.suggested.prefix(4)), id: \.id) { language in
                suggestedChip(language)
            }
            Spacer(minLength: 0)
        }
    }

    private func suggestedChip(_ language: Language) -> some View {
        let isActive = languages.typingLanguageID == language.id || languages.dictationLanguageID == language.id
        return Button { languages.selectLanguage(language) } label: {
            HStack(spacing: 4) {
                if isActive {
                    Image(systemName: "checkmark")
                        .font(.system(size: 9, weight: .bold))
                }
                Text(language.name)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isActive ? Color.white : Color.primary)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(Capsule().fill(isActive ? Color.accentColor : Color.secondary.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .help("Use \(language.name)")
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    /// One-line tappable romanized → native examples for the active typing language.
    private var examplesLine: some View {
        HStack(spacing: 6) {
            ForEach(Array(languages.typingLanguage.examples.prefix(3).enumerated()), id: \.offset) { index, example in
                Button {
                    tryText = example.roman
                    tryFocused = true
                } label: {
                    Text("\(index > 0 ? "· " : "")\(example.roman) → \(example.native)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
                .help("Type \(example.roman), then press Space")
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 12) {
            Spacer(minLength: 12)
            if model.isCoreSetupComplete {
                Button("Done", action: onDone)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            } else {
                Button("Finish Later", action: onDone)
                    .buttonStyle(.bordered)
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 12)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

/// One numbered onboarding step inside the grouped steps card. Completed
/// steps collapse to a single quiet row (tap to revisit). Header is tappable.
private struct SetupStepRow<Content: View>: View {
    let number: Int
    let title: String
    let done: Bool
    let isActive: Bool
    let isExpanded: Bool
    var enabled = true
    var optional = false
    let onToggle: () -> Void
    @ViewBuilder let content: Content

    private var collapsedDone: Bool { done && !isExpanded }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: onToggle) {
                HStack(alignment: .center, spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(done ? Color.green : (isActive && isExpanded ? Color.accentColor : Color.secondary.opacity(0.14)))
                            .frame(width: 22, height: 22)
                        if done {
                            Image(systemName: "checkmark")
                                .font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                        } else {
                            Text("\(number)")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(isActive && isExpanded ? Color.white : Color.secondary)
                        }
                    }
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.body.weight(.medium))
                            .foregroundStyle(enabled ? Color.primary : Color.secondary)
                        if optional {
                            Text("Optional")
                                .font(.caption).foregroundStyle(.tertiary)
                        }
                    }
                    Spacer(minLength: 8)
                    if collapsedDone {
                        Text("Done").font(.caption).foregroundStyle(.secondary)
                    }
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 32)
                    .opacity(enabled ? 1 : 0.6)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, isExpanded ? 11 : 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: collapsedDone ? 38 : nil)
        .animation(.easeInOut(duration: 0.22), value: isExpanded)
        .animation(.easeInOut(duration: 0.22), value: done)
    }
}

/// Owns the setup window. Shown on first run and from "Setup Guide…" in the menus.
final class SetupWindowController: NSObject, NSWindowDelegate {
    static let shared = SetupWindowController()
    private static let doneKey = "setupCompleted"

    private var window: NSWindow?
    private let model = SetupModel()

    static var needsSetup: Bool { !UserDefaults.standard.bool(forKey: doneKey) }

    func show(_ tab: SettingsTab = .settings) {
        model.tab = tab
        if window == nil {
            let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Kalam"
            let host = NSHostingController(rootView: MainView(setup: model, settings: SettingsModel(), appName: name) { [weak self] in self?.finish() })
            let w = NSWindow(contentViewController: host)
            w.title = name
            w.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isMovableByWindowBackground = true
            w.isReleasedWhenClosed = false
            w.tabbingMode = .disallowed
            w.contentMinSize = NSSize(width: 700, height: 500)
            w.setContentSize(NSSize(width: 780, height: 580))
            w.delegate = self
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    private func finish() {
        UserDefaults.standard.set(true, forKey: Self.doneKey)
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        // Closing the window counts as seen; it stays reachable from the menu.
        UserDefaults.standard.set(true, forKey: Self.doneKey)
    }
}
