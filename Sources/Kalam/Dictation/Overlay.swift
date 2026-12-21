import AppKit
import SwiftUI

/// Small frosted dark-glass capsule at the bottom of the screen under the mouse:
/// live words (Streaming mode) above a row of level bars while listening, a spinner
/// while Google transcribes, and a brief toast when dictation fails.
/// Never takes focus or mouse clicks, and never logs what was said.
final class Overlay {
    enum Phase: Equatable { case listening, working, error(String) }

    final class Model: ObservableObject {
        @Published var phase = Phase.listening
        @Published var levels = [CGFloat](repeating: 0, count: 36)
        @Published var text = ""
        @Published var langCode = "NE"
        @Published var togglesHotkey = false
        /// Drives the spring scale/opacity transition on show and hide.
        @Published var isVisible = false

        func push(_ level: CGFloat) {
            levels.removeFirst()
            levels.append(level)
        }
    }

    let model = Model()
    private static let size = NSSize(width: 600, height: 180)

    private var hideWork: DispatchWorkItem?
    private var errorWork: DispatchWorkItem?

    /// Bumped on every show/hide. Scheduled blocks capture it and bail when a
    /// newer transition superseded them, so stale work can never hide a fresh pill
    /// (belt-and-braces alongside cancelling the work items themselves).
    private var generation = 0

    private lazy var panel: NSPanel = {
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: Self.size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .statusBar
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.contentView = NSHostingView(rootView: PillView(model: model)
            .frame(width: Self.size.width, height: Self.size.height))
        return p
    }()

    func show(_ phase: Phase, langCode: String = "NE", toggles: Bool = false) {
        cancelPendingError()
        cancelPendingHide()
        generation += 1
        model.langCode = langCode
        model.togglesHotkey = toggles
        model.phase = phase
        if phase == .listening {
            model.levels = model.levels.map { _ in 0 }
            model.text = ""
        }
        if !panel.isVisible {
            positionPanel()
        }
        panel.orderFrontRegardless()
        model.isVisible = true
    }

    /// Brief feedback toast; auto-hides after ~2 seconds unless a new
    /// dictation (or another error) supersedes it first.
    func showError(_ message: String) {
        cancelPendingError()
        cancelPendingHide()
        model.phase = .error(message)
        if !panel.isVisible {
            positionPanel()
        }
        panel.orderFrontRegardless()
        model.isVisible = true
        generation += 1
        let token = generation
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.generation == token else { return }
            self.hide()
        }
        errorWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: work)
    }

    func level(_ value: Float) {
        model.push(CGFloat(value))
    }

    func text(_ value: String) {
        model.text = value
    }

    func hide() {
        cancelPendingError()
        cancelPendingHide()
        generation += 1
        let token = generation
        model.isVisible = false
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.generation == token, !self.model.isVisible else { return }
            self.panel.orderOut(nil)
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: work)
    }

    private func cancelPendingHide() {
        hideWork?.cancel()
        hideWork = nil
    }

    private func cancelPendingError() {
        errorWork?.cancel()
        errorWork = nil
    }

    private func positionPanel() {
        // Bottom-center of the screen the mouse is on.
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        if let f = screen?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: f.midX - Self.size.width / 2, y: f.minY + 36))
        }
    }

    /// Renders the card offscreen (for `Dictate --render-overlay`) on a neutral
    /// macOS-style backdrop so the dark glass and its shadow read clearly.
    @MainActor static func snapshot(_ model: Model) -> NSImage? {
        let wasVisible = model.isVisible
        model.isVisible = true
        defer { model.isVisible = wasVisible }
        let backdrop = LinearGradient(
            colors: [
                Color(red: 0.84, green: 0.88, blue: 0.94),
                Color(red: 0.70, green: 0.78, blue: 0.90),
                Color(red: 0.58, green: 0.68, blue: 0.84),
            ],
            startPoint: .top, endPoint: .bottom)
        let renderer = ImageRenderer(content: PillView(model: model)
            .frame(width: size.width, height: size.height)
            .background(backdrop))
        renderer.scale = 2
        return renderer.nsImage
    }
}

/// Custom transcription spinner: a faint full track with a bright arc sweeping it.
/// Pure SwiftUI (no AppKit-backed `ProgressView`, which `ImageRenderer` draws as a
/// forbidden symbol), so it snapshots cleanly: at rest it is a crisp arc from the top,
/// and live it rotates seamlessly — 360° ≡ 0° on every repeat.
private struct HUDActivitySpinner: View {
    @State private var spinning = false

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.16), lineWidth: 2)
            Circle()
                .trim(from: 0, to: 0.68)
                .stroke(
                    AngularGradient(
                        gradient: Gradient(colors: [Color.white.opacity(0.95), Color.white.opacity(0)]),
                        center: .center,
                        startAngle: .degrees(0),
                        endAngle: .degrees(360 * 0.68)),
                    style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
        .frame(width: 14, height: 14)
        .rotationEffect(.degrees(-90))
        .rotationEffect(.degrees(spinning ? 360 : 0))
        .onAppear {
            withAnimation(.linear(duration: 0.85).repeatForever(autoreverses: false)) {
                spinning = true
            }
        }
        .accessibilityHidden(true)
    }
}

private struct PillView: View {
    @ObservedObject var model: Overlay.Model
    @State private var pulsing = false

    private static let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

    /// Rich dark glass: near-black at 90% opacity, lit from the top.
    private static let base = Color(white: 0.08, opacity: 0.90)

    /// Top specular sheen, fading down the capsule.
    private static let sheen = LinearGradient(
        colors: [Color.white.opacity(0.16), Color.white.opacity(0.04), Color.white.opacity(0.0)],
        startPoint: .top, endPoint: .bottom)

    /// Soft luminous rim, brighter along the top edge.
    private static let rim = LinearGradient(
        colors: [Color.white.opacity(0.24), Color.white.opacity(0.10), Color.white.opacity(0.06)],
        startPoint: .top, endPoint: .bottom)

    /// Compact until there are words to show; errors size to their message.
    private var pillWidth: CGFloat {
        switch model.phase {
        case .error(let message):
            return message.count > 30 ? 400 : 320
        case .listening, .working:
            return model.text.isEmpty ? 260 : 400
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            switch model.phase {
            case .listening:
                if !model.text.isEmpty {
                    transcript
                }
                listeningRow
            case .working:
                workingRow
            case .error(let message):
                errorRow(message)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(width: pillWidth)
        .background(
            ZStack {
                Self.shape.fill(Self.base)
                Self.shape.fill(Self.sheen)
            })
        .overlay(Self.shape.strokeBorder(Self.rim, lineWidth: 0.75))
        .shadow(color: Color.black.opacity(0.45), radius: 18, x: 0, y: 10)
        .scaleEffect(model.isVisible ? 1 : 0.92)
        .opacity(model.isVisible ? 1 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .padding(.bottom, 24)
        .animation(.spring(response: 0.32, dampingFraction: 0.82), value: model.isVisible)
        .animation(.spring(response: 0.38, dampingFraction: 0.86), value: pillWidth)
        .animation(.spring(response: 0.38, dampingFraction: 0.86), value: model.phase)
    }

    private var transcript: some View {
        Text(model.text)
            .font(.system(size: 14, weight: .medium))
            .foregroundColor(.white.opacity(0.94))
            .lineLimit(3)
            .truncationMode(.head)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var listeningRow: some View {
        HStack(spacing: 10) {
            recordDot
            langBadge
            bars
            if model.togglesHotkey {
                Text("Esc")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundColor(.white.opacity(0.55))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color.white.opacity(0.08)))
                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5))
            }
        }
        .frame(height: 22)
    }

    private var workingRow: some View {
        HStack(spacing: 9) {
            HUDActivitySpinner()
            Text("Transcribing…")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white.opacity(0.88))
            Spacer(minLength: 8)
            langBadge
        }
        .frame(height: 22)
    }

    private func errorRow(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.orange)
            Text(message)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white.opacity(0.92))
                .lineLimit(2)
                .truncationMode(.tail)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(minHeight: 22)
    }

    /// Subtle glowing crimson dot, breathing gently while listening.
    private var recordDot: some View {
        Circle()
            .fill(Color(red: 1.0, green: 0.24, blue: 0.30))
            .frame(width: 8, height: 8)
            .scaleEffect(pulsing ? 1.18 : 0.88)
            .opacity(pulsing ? 1 : 0.75)
            .shadow(color: Color(red: 1.0, green: 0.25, blue: 0.30).opacity(pulsing ? 0.8 : 0.35),
                    radius: pulsing ? 6 : 3)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.85).repeatForever(autoreverses: true)) {
                    pulsing = true
                }
            }
    }

    private var langBadge: some View {
        Text(model.langCode.uppercased())
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .tracking(0.5)
            .lineLimit(1)
            .fixedSize()
            .foregroundColor(.white.opacity(0.88))
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.white.opacity(0.13)))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5))
    }

    /// Recent voice levels as fixed-width capsules: subtle dots when quiet,
    /// rising luminous bars with your voice. Widths are fixed (never stretched
    /// by the pill widening 260pt → 400pt for streaming text) and the row is
    /// centered in the space left for it. Only the latest levels are shown —
    /// at 2.5pt + 3pt spacing, 22 bars fit beside the badge/Esc chip in the
    /// compact pill, where all 36 buffered levels would overflow.
    private var bars: some View {
        let shown = Array(model.levels.suffix(22))
        return HStack(spacing: 3) {
            ForEach(shown.indices, id: \.self) { i in
                let value = min(max(shown[i], 0), 1)
                Capsule()
                    .fill(Color.white.opacity(0.28 + 0.67 * Double(value)))
                    .frame(width: 2.5, height: max(3, min(20, value * 20)))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 22)
        .animation(.easeOut(duration: 0.10), value: model.levels)
    }
}
