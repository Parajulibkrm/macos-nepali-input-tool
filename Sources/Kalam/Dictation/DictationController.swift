import AppKit
import AVFoundation
import ServiceManagement

/// Hold the dictation key (Right Option by default), speak, release: the words are typed where the cursor is.
/// While this input method is the active keyboard the text goes straight into the app;
/// otherwise it's pasted (which, like the global hotkey, needs Accessibility).
final class DictationController: NSObject, NSMenuDelegate {
    static let shared = DictationController()

    private enum State { case idle, listening, working }

    let hotkey = Hotkey()
    private let overlay = Overlay()
    private var statusItem: NSStatusItem?
    private var recorder: Recorder?
    private var transcriber: Transcriber?
    private var pressedAt = Date()
    private var status = ""
    private var state = State.idle { didSet { refreshIcon() } }

    private let defaults = UserDefaults.standard

    /// Speech code for dictation ("ne-NP", "en-US", …), kept for existing callers
    /// (settings bindings, transcribers); the source of truth is `LanguagePreferences`.
    var lang: String {
        get { LanguagePreferences.shared.dictationLanguage.speechCode }
        set {
            if let language = LanguageCatalog.language(for: newValue) ?? LanguageCatalog.speechLanguage(for: newValue) {
                LanguagePreferences.shared.selectDictationLanguage(language)
            }
        }
    }

    /// Short HUD badge code for the active dictation language ("NE", "EN", "JA", "YUE", …).
    var langShortCode: String { LanguagePreferences.shared.dictationLanguage.shortCode }

    var mode: Mode {
        get { Mode(rawValue: defaults.string(forKey: "dictationMode") ?? "") ?? .atOnce }
        set { defaults.set(newValue.rawValue, forKey: "dictationMode") }
    }

    var hotkeyKey: HotkeyKey {
        get { (defaults.object(forKey: "hotkeyKeyCode") as? Int).flatMap { HotkeyKey.forKeyCode(UInt16($0)) } ?? .default }
        set { defaults.set(Int(newValue.keyCode), forKey: "hotkeyKeyCode"); hotkey.key = newValue }
    }

    var togglesHotkey: Bool {
        get { defaults.bool(forKey: "hotkeyToggle") }
        set { defaults.set(newValue, forKey: "hotkeyToggle"); hotkey.toggles = newValue }
    }

    var showsMenuBarIcon: Bool {
        get { defaults.object(forKey: "showMenuBarIcon") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "showMenuBarIcon"); refreshStatusItem() }
    }

    var playsSoundEffects: Bool {
        get { defaults.object(forKey: "playsSoundEffects") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "playsSoundEffects") }
    }

    func start() {
        hotkey.key = hotkeyKey
        hotkey.toggles = togglesHotkey
        hotkey.onPress = { [weak self] in self?.begin() }
        hotkey.onRelease = { [weak self] in self?.finish() }
        hotkey.onCancel = { [weak self] in self?.cancel() }
        refreshStatusItem()

        // First run: the setup guide walks through the permissions instead of a bare system prompt.
        if SetupWindowController.needsSetup {
            DispatchQueue.main.async { SetupWindowController.shared.show(.setup) }
        }
        // Global hotkey works once Accessibility is granted; until then dictation only
        // works while this keyboard is active (the input method sees the key itself).
        if AXIsProcessTrusted() {
            hotkey.startGlobalMonitoring()
        } else {
            Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
                guard AXIsProcessTrusted() else { return }
                timer.invalidate()
                self?.hotkey.startGlobalMonitoring()
            }
        }
        setStatus(idleStatus)
    }

    private var idleStatus: String {
        AXIsProcessTrusted()
            ? (togglesHotkey
                ? "Press \(hotkeyKey.title) to start and stop dictating"
                : "Hold \(hotkeyKey.title) to dictate, or double-press for hands-free")
            : "Dictation works in this keyboard only (Accessibility off)"
    }

    func requestAccessibility() {
        let prompt = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(prompt)
    }

    // MARK: Dictation

    private func begin() {
        guard state == .idle else { return }
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            break
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { _ in }
            setStatus("Allow microphone access, then try again")
            hotkey.reset()
            return
        default:
            fail("Microphone is off: System Settings → Privacy & Security → Microphone")
            hotkey.reset()
            return
        }

        let rec = Recorder()
        let live = mode.makeTranscriber(lang: LanguagePreferences.shared.dictationLanguage.speechCode)
        live.onText = { [weak self] in self?.overlay.text($0) }
        rec.onLevel = { [weak self] in self?.overlay.level($0) }
        rec.onSamples = { live.append($0) }
        do {
            try rec.start()
        } catch {
            live.cancel()
            fail(error.localizedDescription)
            hotkey.reset()
            return
        }
        recorder = rec
        transcriber = live
        pressedAt = Date()
        state = .listening
        overlay.show(.listening, langCode: langShortCode, toggles: hotkey.isHandsFree)
        if playsSoundEffects { NSSound(named: "Tink")?.play() }
    }

    private func finish() {
        guard state == .listening, let rec = recorder, let live = transcriber else { return }
        recorder = nil
        transcriber = nil
        let samples = rec.stop()
        // A tap shorter than this is almost certainly accidental (or the first tap of a double-press).
        guard Date().timeIntervalSince(pressedAt) > 0.3 else {
            live.cancel()
            state = .idle
            overlay.hide()
            return
        }

        state = .working
        overlay.show(.working, langCode: langShortCode, toggles: hotkey.isHandsFree)
        let speechCode = LanguagePreferences.shared.dictationLanguage.speechCode
        Task {
            do {
                let streamed = try await live.finish()
                // Streaming can come back empty when Google drops the utterance; retry once in one go.
                let text = streamed.isEmpty && live is StreamingSpeech
                    ? try await GoogleSpeech.transcribe(samples, lang: speechCode)
                    : streamed
                await MainActor.run {
                    self.overlay.hide()
                    self.state = .idle
                    if text.isEmpty {
                        self.fail("Didn't catch that")
                    } else {
                        self.deliver(text + " ")
                    }
                }
            } catch {
                await MainActor.run {
                    self.overlay.hide()
                    self.state = .idle
                    self.fail(error.localizedDescription)
                }
            }
        }
    }

    private func cancel() {
        guard state == .listening, let rec = recorder else { return }
        recorder = nil
        _ = rec.stop()
        transcriber?.cancel()
        transcriber = nil
        overlay.hide()
        state = .idle
    }

    private func deliver(_ text: String) {
        if let input = InputController.active, input.insertDictation(text) {
            setStatus(idleStatus)
        } else if AXIsProcessTrusted() {
            Paster.paste(text)
            setStatus(idleStatus)
        } else {
            fail("Turn on Accessibility to dictate into other keyboards")
        }
    }

    private func fail(_ message: String) {
        if playsSoundEffects { NSSound(named: "Basso")?.play() }
        setStatus(message)
        overlay.showError(message)
    }

    var statusText: String { status }

    private func setStatus(_ text: String) {
        status = text
    }

    // MARK: Menus

    private func refreshStatusItem() {
        if showsMenuBarIcon, statusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            let menu = NSMenu()
            menu.delegate = self
            item.menu = menu
            statusItem = item
            refreshIcon()
        } else if !showsMenuBarIcon, let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    private static let kalamMenuBarIcon: NSImage = {
        if let url = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "pdf"),
           let image = NSImage(contentsOf: url) {
            image.size = NSSize(width: 18, height: 18)
            image.isTemplate = true
            return image
        }
        // Fallback vector renderer matching MenuBarIcon.pdf (nib + 3-bar soundwave)
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.saveGState()
            ctx.translateBy(x: 5.7, y: 9.0)
            ctx.rotate(by: -0.22)
            let nib = CGMutablePath()
            nib.move(to: CGPoint(x: 0.0, y: 6.7))
            nib.addQuadCurve(to: CGPoint(x: 3.6, y: 0.4), control: CGPoint(x: 2.9, y: 3.6))
            nib.addLine(to: CGPoint(x: 2.2, y: -4.2))
            nib.addLine(to: CGPoint(x: -2.2, y: -4.2))
            nib.addLine(to: CGPoint(x: -3.6, y: 0.4))
            nib.addQuadCurve(to: CGPoint(x: 0.0, y: 6.7), control: CGPoint(x: -2.9, y: 3.6))
            nib.closeSubpath()
            let cutout = CGMutablePath()
            cutout.addPath(nib)
            cutout.addEllipse(in: CGRect(x: -0.95, y: -0.65, width: 1.9, height: 1.9))
            cutout.addRect(CGRect(x: -0.34, y: 0.9, width: 0.68, height: 4.5))
            ctx.addPath(cutout)
            ctx.fillPath(using: .evenOdd)
            ctx.addPath(CGPath(roundedRect: CGRect(x: -2.55, y: -6.2, width: 5.1, height: 1.45),
                               cornerWidth: 0.72, cornerHeight: 0.72, transform: nil))
            ctx.fillPath()
            ctx.restoreGState()
            for (x, h) in [(11.3, 4.6), (13.6, 9.2), (15.9, 6.0)] as [(CGFloat, CGFloat)] {
                let w: CGFloat = 1.55
                ctx.addPath(CGPath(roundedRect: CGRect(x: x - w / 2, y: 9.0 - h / 2, width: w, height: h),
                                   cornerWidth: w / 2, cornerHeight: w / 2, transform: nil))
                ctx.fillPath()
            }
            return true
        }
        image.isTemplate = true
        return image
    }()

    private static func tintedMenuBarIcon(_ color: NSColor) -> NSImage {
        let base = kalamMenuBarIcon
        let size = base.size
        let tinted = NSImage(size: size, flipped: false) { rect in
            base.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
        tinted.isTemplate = false
        return tinted
    }

    private func refreshIcon() {
        guard let button = statusItem?.button else { return }
        switch state {
        case .idle:
            button.image = Self.kalamMenuBarIcon
            button.contentTintColor = nil
        case .listening:
            button.image = Self.tintedMenuBarIcon(.systemRed)
            button.contentTintColor = nil
        case .working:
            let img = NSImage(systemSymbolName: "ellipsis.circle", accessibilityDescription: "Transcribing")
            img?.isTemplate = true
            button.image = img
            button.contentTintColor = nil
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        populate(menu, target: self, action: #selector(menuAction(_:)))
    }

    /// Dictation settings, shared by the menu-bar icon and the input method's own menu.
    /// Input-method menus send actions to the input controller, which forwards to `menuAction`.
    func populate(_ menu: NSMenu, target: AnyObject?, action: Selector) {
        menu.removeAllItems()
        func item(_ title: String, _ tag: String, on: Bool = false, symbol: String? = nil, keyEquivalent: String = "") -> NSMenuItem {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: keyEquivalent)
            i.target = target
            i.representedObject = tag
            i.state = on ? .on : .off
            if !keyEquivalent.isEmpty { i.keyEquivalentModifierMask = [.command] }
            if let symbol {
                i.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                    .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 14, weight: .regular))
            }
            return i
        }
        func sectionHeader(_ title: String) -> NSMenuItem {
            if #available(macOS 14.0, *) {
                return NSMenuItem.sectionHeader(title: title)
            }
            let header = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            header.isEnabled = false
            return header
        }
        func submenuItem(_ title: String, symbol: String, submenu: NSMenu) -> NSMenuItem {
            let i = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            i.submenu = submenu
            i.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 14, weight: .regular))
            return i
        }
        func languageItem(_ language: Language, tag: String, on: Bool, speakOnlySuffix: Bool = false) -> NSMenuItem {
            var title = language.displayLabel
            if speakOnlySuffix && !language.supportsTyping { title += " (Speak only)" }
            return item(title, tag, on: on)
        }

        let preferences = LanguagePreferences.shared

        let header = NSMenuItem(title: status, action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        let languageSummary = preferences.syncLanguages
            ? "Typing & Dictation: \(preferences.dictationLanguage.name)"
            : "Typing: \(preferences.typingLanguage.name) · Speech: \(preferences.dictationLanguage.name)"
        let languageHeader = NSMenuItem(title: languageSummary, action: nil, keyEquivalent: "")
        languageHeader.isEnabled = false
        menu.addItem(languageHeader)

        if !AXIsProcessTrusted() {
            menu.addItem(item("Enable Dictation in All Keyboards…", "accessibility", symbol: "hand.raised"))
        }

        // Quick language switcher: pinned favorites one click away, everything else in All Languages….
        if preferences.syncLanguages {
            menu.addItem(sectionHeader("Language"))

            var quickLanguages = preferences.favorites
            if quickLanguages.isEmpty {
                quickLanguages = [preferences.dictationLanguage]
            } else if !quickLanguages.contains(where: { $0.id == preferences.dictationLanguage.id }) {
                quickLanguages.append(preferences.dictationLanguage)
            }
            for language in quickLanguages {
                menu.addItem(languageItem(language, tag: "quicklang:\(language.id)", on: language.id == preferences.dictationLanguage.id, speakOnlySuffix: true))
            }
            menu.addItem(item("All Languages…", "languages", symbol: "globe"))
        } else {
            menu.addItem(sectionHeader("Languages"))

            let typingMenu = NSMenu()
            let typingFavorites = preferences.favorites.filter { $0.supportsTyping }
            for language in typingFavorites {
                typingMenu.addItem(languageItem(language, tag: "typelang:\(language.id)", on: language.id == preferences.typingLanguage.id))
            }
            if !typingFavorites.isEmpty { typingMenu.addItem(.separator()) }
            let pinnedTypingIDs = Set(typingFavorites.map(\.id))
            for language in LanguageCatalog.typingLanguages where !pinnedTypingIDs.contains(language.id) {
                typingMenu.addItem(languageItem(language, tag: "typelang:\(language.id)", on: language.id == preferences.typingLanguage.id))
            }
            typingMenu.addItem(.separator())
            typingMenu.addItem(item("All Languages…", "languages", symbol: "globe"))
            menu.addItem(submenuItem("Typing Language", symbol: "keyboard", submenu: typingMenu))

            let dictationMenu = NSMenu()
            var dictationFavorites = preferences.favorites
            if !dictationFavorites.contains(where: { $0.id == preferences.dictationLanguage.id }) {
                dictationFavorites.append(preferences.dictationLanguage)
            }
            for language in dictationFavorites {
                dictationMenu.addItem(languageItem(language, tag: "dictlang:\(language.id)", on: language.id == preferences.dictationLanguage.id))
            }
            dictationMenu.addItem(.separator())
            dictationMenu.addItem(item("All Languages…", "languages", symbol: "globe"))
            menu.addItem(submenuItem("Dictation Language", symbol: "waveform", submenu: dictationMenu))
        }

        menu.addItem(sectionHeader("Dictation"))

        let keyMenu = NSMenu()
        keyMenu.addItem(item("Key: \(hotkeyKey.title) — Change…", "settings"))
        keyMenu.addItem(.separator())
        keyMenu.addItem(item("Hold to Talk", "behavior:hold", on: !togglesHotkey))
        keyMenu.addItem(item("Press to Start / Stop", "behavior:toggle", on: togglesHotkey))
        menu.addItem(submenuItem("Dictation Key", symbol: "command", submenu: keyMenu))

        let modeMenu = NSMenu()
        for m in Mode.allCases { modeMenu.addItem(item(m.title, "mode:\(m.rawValue)", on: m == mode)) }
        menu.addItem(submenuItem("Dictation Mode", symbol: "slider.horizontal.3", submenu: modeMenu))

        menu.addItem(sectionHeader("General"))
        menu.addItem(item("Play Sound Effects", "sounds", on: playsSoundEffects, symbol: "speaker.wave.2"))
        menu.addItem(item("Show Icon in Menu Bar", "menubar", on: showsMenuBarIcon, symbol: "menubar.rectangle"))
        menu.addItem(item("Start at Login", "login", on: startsAtLogin, symbol: "sunrise.fill"))
        menu.addItem(.separator())
        menu.addItem(item("Settings…", "settings", symbol: "gearshape", keyEquivalent: ","))
        menu.addItem(item("Setup Guide…", "setup", symbol: "checklist"))
    }

    var startsAtLogin: Bool { SMAppService.mainApp.status == .enabled }

    /// Returns an error message when the system refuses.
    func setStartsAtLogin(_ on: Bool) -> String? {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    /// Resolves a menu tag's language id (or speech code) to a catalog language.
    private func language(forMenuTagValue value: Substring) -> Language? {
        let id = String(value)
        return LanguageCatalog.language(for: id) ?? LanguageCatalog.speechLanguage(for: id)
    }

    @objc func menuAction(_ sender: NSMenuItem) {
        let tag = sender.representedObject as? String ?? ""
        if tag.hasPrefix("quicklang:"), let language = language(forMenuTagValue: tag.dropFirst("quicklang:".count)) {
            LanguagePreferences.shared.selectLanguage(language)
        } else if tag.hasPrefix("typelang:"), let language = language(forMenuTagValue: tag.dropFirst("typelang:".count)) {
            LanguagePreferences.shared.selectTypingLanguage(language)
        } else if tag.hasPrefix("dictlang:"), let language = language(forMenuTagValue: tag.dropFirst("dictlang:".count)) {
            LanguagePreferences.shared.selectDictationLanguage(language)
        } else if tag.hasPrefix("lang:") {
            lang = String(tag.dropFirst(5))
        } else if tag.hasPrefix("behavior:") {
            togglesHotkey = tag == "behavior:toggle"
        } else if tag.hasPrefix("mode:"), let m = Mode(rawValue: String(tag.dropFirst(5))) {
            mode = m
        } else if tag == "sounds" {
            playsSoundEffects.toggle()
        } else if tag == "menubar" {
            showsMenuBarIcon.toggle()
        } else if tag == "login" {
            if let error = setStartsAtLogin(!startsAtLogin) { setStatus("Start at Login failed: \(error)") }
        }
        NotificationCenter.default.post(name: .dictationSettingsChanged, object: nil)
        switch tag {
        case "languages": SetupWindowController.shared.show(.languages)
        case "settings": SetupWindowController.shared.show(.settings)
        case "setup": SetupWindowController.shared.show(.setup)
        case "accessibility":
            requestAccessibility()
            SetupModel.openSettings("Privacy_Accessibility")
        default: break
        }
    }
}

extension Notification.Name {
    /// Posted when a setting changes from the menus, so an open settings window can follow.
    static let dictationSettingsChanged = Notification.Name("dictationSettingsChanged")
}
