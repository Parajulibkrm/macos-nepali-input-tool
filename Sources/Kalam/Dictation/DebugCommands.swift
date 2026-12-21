import AppKit
import SwiftUI

/// Developer tools for testing dictation without the hotkey, e.g.
/// `Kalam --live sample.raw ne-NP`. Exits the process when a command ran.
func runDebugCommandIfRequested() throws {
    // Debug mode: `Kalam --transcribe <file.raw> [lang]` sends a 16 kHz mono s16le file
    // through the same pipeline as the app and prints the text.
    let args = CommandLine.arguments
    if args.count >= 3, args[1] == "--transcribe" {
        let data = try Data(contentsOf: URL(fileURLWithPath: args[2]))
        let samples = data.withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) }
        let lang = args.count >= 4 ? args[3] : "ne-NP"
        let sem = DispatchSemaphore(value: 0)
        Task {
            do {
                let chunks = Chunker.split(samples, sampleRate: GoogleSpeech.sampleRate)
                print("chunks: \(chunks.map { String(format: "%.1fs", Double($0.count) / 16_000) })")
                print(try await GoogleSpeech.transcribe(samples, lang: lang))
            } catch {
                print("error: \(error.localizedDescription)")
            }
            sem.signal()
        }
        sem.wait()
        exit(0)
    }

    // Debug mode: `Kalam --live|--stream <file.raw> [lang]` feeds the file at real-time speed
    // through the At Once or Streaming pipeline and reports the wait after "release".
    if args.count >= 3, args[1] == "--live" || args[1] == "--stream" {
        let data = try Data(contentsOf: URL(fileURLWithPath: args[2]))
        let samples = data.withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) }
        let lang = args.count >= 4 ? args[3] : "ne-NP"
        let sem = DispatchSemaphore(value: 0)
        let live = (args[1] == "--stream" ? Mode.streaming : Mode.atOnce).makeTranscriber(lang: lang)
        if args[1] == "--stream" { live.onText = { print("  … \($0)") } }
        Task {
            for i in stride(from: 0, to: samples.count, by: 1024) {
                live.append(Array(samples[i..<min(i + 1024, samples.count)]))
                try? await Task.sleep(nanoseconds: 64_000_000)
            }
            let released = Date()
            do {
                let text = try await live.finish()
                print(String(format: "(%.1fs after release) ", Date().timeIntervalSince(released)) + text)
            } catch {
                print("error: \(error.localizedDescription)")
            }
            sem.signal()
        }
        // Keep the main run loop alive so main-queue callbacks can run.
        while sem.wait(timeout: .now()) == .timedOut { RunLoop.main.run(until: Date() + 0.05) }
        exit(0)
    }

    // Debug mode: `Kalam --render-overlay <out.png> [text|--working|--error <msg>] [--lang <CODE>]`
    // renders the overlay HUD to an image: listening (compact, or with streaming text),
    // the transcribing spinner, or the error toast. `--lang` sets the badge code (default NE).
    if args.count >= 3, args[1] == "--render-overlay" {
        let model = Overlay.Model()
        model.isVisible = true
        model.togglesHotkey = true
        // Realistic multi-syllable speech envelope for the snapshot: distinct
        // bursts of varying height/width with quiet pauses between them, like
        // live voice levels (the HUD shows the most recent 22).
        let syllables: [(center: Double, height: Double, width: Double)] = [
            (7, 0.35, 1.6), (12, 0.65, 2.0), (17, 0.45, 1.5),
            (22, 0.85, 2.1), (27, 0.55, 1.4), (31, 0.95, 1.9), (35, 0.5, 1.5),
        ]
        model.levels = model.levels.indices.map { i in
            let x = Double(i)
            let burst = syllables.reduce(0.0) { total, syllable in
                let d = (x - syllable.center) / syllable.width
                return total + syllable.height * exp(-d * d)
            }
            let breath = 0.03 + 0.02 * (0.5 + 0.5 * sin(x * 1.3))
            return CGFloat(min(0.95, max(0.03, burst + breath)))
        }
        if args.count >= 4 {
            switch args[3] {
            case "--working":
                model.phase = .working
            case "--error":
                model.phase = .error(args.count >= 5 ? args[4] : "Didn't catch that")
            case "--listening", "--lang":
                break
            default:
                model.text = args[3]
            }
        }
        if let langIndex = args.firstIndex(of: "--lang"), langIndex + 1 < args.count {
            model.langCode = args[langIndex + 1].uppercased()
        }
        let tiff = MainActor.assumeIsolated { Overlay.snapshot(model)?.tiffRepresentation }
        if let tiff,
           let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: args[2]))
        }
        exit(0)
    }

    // Debug mode: `Kalam --render-setup <out.png> [--dark]` renders the full window
    // on the setup tab to an 800 x 620 image.
    if args.count >= 3, args[1] == "--render-setup" {
        let dark = args.contains("--dark")
        MainActor.assumeIsolated { renderMainView(tab: .setup, path: args[2], dark: dark) }
        exit(0)
    }

    // Debug mode: `Kalam --render-settings <out.png> [setup|languages|dictation|typing|general] [--dark]`
    // renders the full window on any settings tab to a high-DPI 800 x 620 PNG.
    if args.count >= 3, args[1] == "--render-settings" {
        let dark = args.contains("--dark")
        let tabArg = args.dropFirst(3).first(where: { !$0.hasPrefix("--") }) ?? ""
        let tab: SettingsTab = switch tabArg {
        case "languages": .languages
        case "typing": .typing
        case "general": .general
        case "setup": .setup
        default: .dictation
        }
        MainActor.assumeIsolated { renderMainView(tab: tab, path: args[2], dark: dark) }
        exit(0)
    }
}

/// Renders `MainView` on `tab` at 760 x 560 points to a 2x (1520 x 1120) PNG.
@MainActor private func renderMainView(tab: SettingsTab, path: String, dark: Bool = false) {
    _ = NSApplication.shared
    let setup = SetupModel()
    setup.refresh()
    setup.tab = tab
    let mainView = MainView(setup: setup, settings: SettingsModel(), appName: "Kalam", onDone: {})
    let view = mainView.frame(width: 760, height: 560)
    let host = NSHostingView(rootView: view)
    host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    host.frame = NSRect(x: 0, y: 0, width: 760, height: 560)
    host.layoutSubtreeIfNeeded()
    if let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1520, pixelsHigh: 1120,
                                  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) {
        rep.size = NSSize(width: 760, height: 560)
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    } else if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}
