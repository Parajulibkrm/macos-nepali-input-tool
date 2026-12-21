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
    let appName: String
    let onDone: () -> Void

    @State private var tryText = ""
    @FocusState private var tryFocused: Bool

    // Expansion: automatic (the next incomplete required step) unless the user taps a header.
    // A manual choice is stamped with the progress count it was made at, so completing a step
    // hands expansion back to the next step automatically.
    @State private var manualStep: Int?
    @State private var manualStamp = -1

    private var hotkeyTitle: String { DictationController.shared.hotkeyKey.title }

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

    private var remainingText: String {
        switch automaticStep {
        case 1: return "Add the keyboard to get started"
        case 2: return "Switch to \(appName) next"
        case 3: return "Allow the microphone next"
        default: return "Almost there"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    if model.isCoreSetupComplete { successBanner } else { progressCard }
                    VStack(spacing: 12) {
                        step1
                        step2
                        step3
                        step4
                    }
                    tryItCard
                }
                .padding(28)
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
        VStack(alignment: .leading, spacing: 5) {
            Text(model.requiredCompletedCount == 0 ? "Welcome to \(appName)" : "Set up \(appName)")
                .font(.system(size: 28, weight: .bold))
            Text("Type Nepali on a romanized keyboard, or hold \(hotkeyTitle) and speak instead of typing.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var progressCard: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("\(model.requiredCompletedCount) of \(model.requiredTotalCount) complete")
                    .font(.headline)
                Text(remainingText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ProgressTrack(fraction: Double(model.requiredCompletedCount) / Double(model.requiredTotalCount))
            }
            progressPill
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.secondary.opacity(0.15), lineWidth: 1))
    }

    @ViewBuilder private var progressPill: some View {
        if model.remainingRequiredCount == 0 {
            StatusPill("Ready", icon: "checkmark", tone: .positive)
        } else if model.remainingRequiredCount == 1 {
            StatusPill("1 step left", icon: "flag.checkered", tone: .accent)
        } else {
            StatusPill("\(model.remainingRequiredCount) steps left", icon: "flag.checkered", tone: .accent)
        }
    }

    private var successBanner: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 26))
                .foregroundStyle(.green)
            VStack(alignment: .leading, spacing: 8) {
                Text("All set!")
                    .font(.headline)
                Text("You can type in Nepali or hold \(hotkeyTitle) to dictate anywhere.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                ProgressTrack(fraction: 1)
            }
            Spacer(minLength: 12)
            StatusPill("Ready to use", icon: "checkmark", tone: .positive)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.green.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.green.opacity(0.35), lineWidth: 1))
    }

    // MARK: Steps

    private var step1: some View {
        StepCard(number: 1, title: "Add the Keyboard", done: model.keyboardAdded,
                 isActive: automaticStep == 1, isExpanded: isExpanded(1),
                 onToggle: { toggleStep(1) }) {
            VStack(alignment: .leading, spacing: 10) {
                BreadcrumbBar(items: ["System Settings", "Keyboard", "Input Sources", "+", "Nepali", appName])
                Text("macOS keeps new keyboards hidden until you add them. We'll spot \(appName) the moment it lands.")
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 12) {
                    Button("Open Keyboard Settings") { SetupModel.openSettings("com.apple.Keyboard-Settings.extension") }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    Spacer(minLength: 12)
                    HStack(spacing: 6) {
                        Circle()
                            .fill(model.keyboardAdded ? Color.green : Color.secondary.opacity(0.5))
                            .frame(width: 7, height: 7)
                        Text(model.keyboardAdded ? "Added" : "Detects automatically once added")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var step2: some View {
        StepCard(number: 2, title: "Switch to \(appName)", done: model.keyboardSelected,
                 isActive: automaticStep == 2, isExpanded: isExpanded(2),
                 enabled: model.keyboardAdded,
                 onToggle: { toggleStep(2) }) {
            VStack(alignment: .leading, spacing: 10) {
                if model.keyboardAdded {
                    Text("One click here, or pick \(appName) from the input menu at the top-right of the menu bar.")
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Add \(appName) in Step 1 first — this lights up as soon as it's added.")
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button("Switch to \(appName)") { model.selectKeyboard() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(!model.keyboardAdded)
            }
        }
    }

    private var step3: some View {
        StepCard(number: 3, title: "Allow Microphone", done: model.micGranted,
                 isActive: automaticStep == 3, isExpanded: isExpanded(3),
                 onToggle: { toggleStep(3) }) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Audio is only captured while holding the dictation key and sent directly to Google for transcription.")
                    .fixedSize(horizontal: false, vertical: true)
                switch model.microphone {
                case .denied:
                    Text("\(appName) is off. Turn it on below, then come back here.")
                        .fixedSize(horizontal: false, vertical: true)
                case .restricted:
                    Text("Microphone access is restricted on this Mac.")
                        .fixedSize(horizontal: false, vertical: true)
                default:
                    EmptyView()
                }
                HStack(spacing: 12) {
                    Button(model.microphone == .notDetermined ? "Allow Microphone" : "Open Microphone Settings") {
                        model.requestMicrophone()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    Spacer(minLength: 12)
                    micStatusPill
                }
            }
        }
    }

    @ViewBuilder private var micStatusPill: some View {
        switch model.microphone {
        case .authorized:
            StatusPill("Allowed", icon: "checkmark", tone: .positive)
        case .notDetermined:
            StatusPill("Not asked yet", tone: .neutral)
        case .denied:
            StatusPill("Off", icon: "mic.slash", tone: .warning)
        case .restricted:
            StatusPill("Restricted", icon: "mic.slash", tone: .warning)
        @unknown default:
            StatusPill("Unknown", icon: "mic.slash", tone: .warning)
        }
    }

    private var step4: some View {
        StepCard(number: 4, title: "Dictate in Every App", done: model.accessibility,
                 isActive: automaticStep == 4, isExpanded: isExpanded(4),
                 optional: true,
                 onToggle: { toggleStep(4) }) {
            VStack(alignment: .leading, spacing: 10) {
                if model.accessibility {
                    Text("Accessibility is on — the dictation key works and dictated text pastes even when another keyboard is active.")
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Accessibility lets the dictation key work in every app — and paste dictated text — even when another keyboard is active.")
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Grant Accessibility") {
                        DictationController.shared.requestAccessibility()
                        SetupModel.openSettings("Privacy_Accessibility")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
            }
        }
    }

    // MARK: Try it

    private var tryItCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text("Try it right here").font(.headline)
                Spacer(minLength: 12)
                if model.keyboardSelected {
                    StatusPill("\(appName) active", icon: "checkmark", tone: .positive)
                } else {
                    StatusPill("Switch keyboard to test typing", icon: "keyboard", tone: .warning)
                }
            }
            Text("Type romanized Nepali, or hold \(hotkeyTitle) and speak. This box is live — try both.")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                TextField("Type “namaste” then Space, or hold \(hotkeyTitle) and speak", text: $tryText)
                    .textFieldStyle(.plain)
                    .focused($tryFocused)
                    .font(.system(size: 15))
                if !tryText.isEmpty {
                    Button { tryText = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear")
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .textBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(tryFocused ? Color.accentColor.opacity(0.7) : Color.secondary.opacity(0.25), lineWidth: tryFocused ? 1.5 : 1))
            .animation(.easeInOut(duration: 0.15), value: tryFocused)

            HStack(spacing: 8) {
                ForEach(Array(Self.examples.enumerated()), id: \.offset) { _, example in
                    Button {
                        tryText = example.0
                        tryFocused = true
                    } label: {
                        Text("\(example.0) → \(example.1)").font(.callout)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Capsule().fill(Color.secondary.opacity(0.12)))
                }
                Spacer(minLength: 0)
            }

            ViewThatFits {
                HStack(spacing: 18) { keyHints }
                VStack(alignment: .leading, spacing: 8) { keyHints }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.secondary.opacity(0.15), lineWidth: 1))
    }

    private static let examples: [(String, String)] = [
        ("namaste", "नमस्ते"),
        ("nepal", "नेपाल"),
        ("dhanyabad", "धन्यवाद"),
        ("/", "।"),
    ]

    @ViewBuilder private var keyHints: some View {
        KeycapHint(text: "pick a suggestion") { KeycapView("1–9") }
        KeycapHint(text: "commit") { KeycapView("Space") }
        KeycapHint(text: "hold to dictate") { KeycapView(hotkeyTitle) }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 12) {
            Text("You can reopen Setup anytime from the menu bar.")
                .font(.caption).foregroundStyle(.secondary)
            Spacer(minLength: 12)
            if model.isCoreSetupComplete {
                Button("Done", action: onDone)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            } else {
                Button("Finish Later", action: onDone)
                    .buttonStyle(.bordered)
                    .controlSize(.large)
            }
        }
        .padding(.horizontal, 28).padding(.vertical, 14)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

/// One numbered onboarding step. Completed steps collapse to a compact row (tap to revisit);
/// the active step gets an accent border. The header is always tappable.
private struct StepCard<Content: View>: View {
    let number: Int
    let title: String
    let done: Bool
    let isActive: Bool
    let isExpanded: Bool
    var enabled = true
    var optional = false
    let onToggle: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: onToggle) {
                HStack(alignment: .center, spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(done ? Color.green : (isActive && isExpanded ? Color.accentColor : Color.secondary.opacity(0.15)))
                            .frame(width: 28, height: 28)
                        if done {
                            Image(systemName: "checkmark")
                                .font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                        } else {
                            Text("\(number)")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(isActive && isExpanded ? Color.white : Color.secondary)
                        }
                    }
                    HStack(spacing: 8) {
                        Text(title).font(.headline)
                            .foregroundStyle(done || enabled ? Color.primary : Color.secondary)
                        if optional { StatusPill("Optional", tone: .neutral) }
                    }
                    Spacer(minLength: 8)
                    if done && !isExpanded {
                        Text("Completed").font(.caption.weight(.medium)).foregroundStyle(.green)
                    }
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                content
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .opacity(enabled ? 1 : 0.6)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(isActive && isExpanded ? Color.accentColor.opacity(0.55) : Color.secondary.opacity(0.15), lineWidth: isActive && isExpanded ? 1.5 : 1))
        .animation(.easeInOut(duration: 0.22), value: isExpanded)
        .animation(.easeInOut(duration: 0.22), value: done)
    }
}

private struct ProgressTrack: View {
    let fraction: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.16))
                Capsule().fill(Color.green)
                    .frame(width: geo.size.width * min(max(fraction, 0), 1))
            }
        }
        .frame(height: 6)
        .animation(.easeInOut(duration: 0.35), value: fraction)
    }
}

private struct KeycapHint<Content: View>: View {
    let text: String
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 7) {
            content
            Text(text).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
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
            let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Nepali Input"
            let host = NSHostingController(rootView: MainView(setup: model, settings: SettingsModel(), appName: name) { [weak self] in self?.finish() })
            let w = NSWindow(contentViewController: host)
            w.title = name
            w.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isMovableByWindowBackground = true
            w.isReleasedWhenClosed = false
            w.tabbingMode = .disallowed
            w.contentMinSize = NSSize(width: 740, height: 560)
            w.contentMaxSize = NSSize(width: 980, height: 780)
            w.setContentSize(NSSize(width: 800, height: 620))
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
