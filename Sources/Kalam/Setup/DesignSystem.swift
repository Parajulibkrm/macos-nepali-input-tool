import AppKit
import SwiftUI

/// Shared spacing and geometry tokens for the settings chrome.
/// Sized to match macOS System Settings: 10pt continuous card corners,
/// compact rows, and 22pt icon badges.
enum AppMetrics {
    static let cardCornerRadius: CGFloat = 10
    static let badgeCornerRadius: CGFloat = 6
    static let rowHorizontalPadding: CGFloat = 12
    static let rowVerticalPadding: CGFloat = 9
    static let rowIconSpacing: CGFloat = 10
    static let iconBadgeSize: CGFloat = 22
    static let sectionSpacing: CGFloat = 6
    static let hairlineWidth: CGFloat = 0.5
}

extension Color {
    /// Card surface: `controlBackgroundColor` in Light, a subtle elevated
    /// white wash in Dark — flat like System Settings groups, no shadow.
    static var appCardBackground: Color {
        Color(nsColor: NSColor(name: nil, dynamicProvider: { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor.white.withAlphaComponent(0.055)
                : NSColor.controlBackgroundColor
        }))
    }
    static var appHairline: Color { Color.primary.opacity(0.09) }
}

/// Vibrant backdrop view for sidebar / after-window materials.
struct VisualEffectView: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode
    let state: NSVisualEffectView.State

    init(material: NSVisualEffectView.Material = .sidebar,
         blendingMode: NSVisualEffectView.BlendingMode = .behindWindow,
         state: NSVisualEffectView.State = .followsWindowActiveState) {
        self.material = material
        self.blendingMode = blendingMode
        self.state = state
    }

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = state
        view.isEmphasized = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        if nsView.material != material { nsView.material = material }
        if nsView.blendingMode != blendingMode { nsView.blendingMode = blendingMode }
        if nsView.state != state { nsView.state = state }
        nsView.isEmphasized = true
    }
}

/// Kalam app tile: the glossy blue-indigo `Aa + Mic` PNG when one can be found,
/// otherwise a crisp matching SwiftUI fallback. Never the SwiftPM resource-bundle
/// accessor — its generated code `fatalError`s when the `.bundle` sidecar isn't beside the
/// executable (exactly the bundled-`.app` case), so probe the main bundle, the
/// SwiftPM build-tree resource bundle, and the repo checkout instead.
struct AppIconMark: View {
    let size: CGFloat

    init(size: CGFloat = 36) {
        self.size = size
    }

    private static let appIconImage: NSImage? = {
        if let image = Bundle.main.url(forResource: "AppIcon", withExtension: "png")
            .flatMap(NSImage.init(contentsOf:)) {
            return image
        }
        let buildBundle = URL(fileURLWithPath: CommandLine.arguments[0])
            .deletingLastPathComponent()
            .appendingPathComponent("Kalam_Kalam.bundle/AppIcon.png")
        if let image = NSImage(contentsOf: buildBundle) { return image }
        let repoCheckout = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Resources/AppIcon.png")
        return NSImage(contentsOf: repoCheckout)
    }()

    var body: some View {
        if let appIconImage = Self.appIconImage {
            Image(nsImage: appIconImage)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
                .shadow(color: Color.black.opacity(0.18), radius: size * 0.08, y: size * 0.04)
                .shadow(color: Color.black.opacity(0.08), radius: size * 0.24, y: size * 0.10)
        } else {
            fallback
        }
    }

    @ViewBuilder
    private var fallback: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
        ZStack {
            shape.fill(
                LinearGradient(
                    stops: [
                        .init(color: Color(red: 0.16, green: 0.42, blue: 0.96), location: 0.0),
                        .init(color: Color(red: 0.24, green: 0.30, blue: 0.82), location: 0.52),
                        .init(color: Color(red: 0.37, green: 0.22, blue: 0.68), location: 1.0),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            // Soft top-light sheen, clipped to the tile.
            Ellipse()
                .fill(Color.white.opacity(0.22))
                .frame(width: size * 1.25, height: size * 0.72)
                .offset(y: -size * 0.42)
                .blur(radius: size * 0.10)
            // Deepen the lower edge for material depth.
            shape.fill(
                LinearGradient(
                    colors: [Color.clear, Color.black.opacity(0.16)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            HStack(alignment: .firstTextBaseline, spacing: size * 0.09) {
                Text("Aa")
                    .font(.system(size: size * 0.46, weight: .bold))
                Image(systemName: "mic.fill")
                    .font(.system(size: size * 0.30, weight: .semibold))
            }
            .foregroundColor(.white)
            .shadow(color: Color.black.opacity(0.28), radius: 2, y: 1)
            .offset(y: size * 0.02)
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(
            shape.stroke(
                LinearGradient(
                    colors: [Color.white.opacity(0.55), Color.white.opacity(0.16), Color.black.opacity(0.20)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1
            )
        )
        .overlay(
            shape.stroke(Color.white.opacity(0.14), lineWidth: 1)
                .padding(1)
        )
        .shadow(color: Color.black.opacity(0.18), radius: size * 0.08, y: size * 0.04)
        .shadow(color: Color.black.opacity(0.08), radius: size * 0.24, y: size * 0.10)
    }
}

/// System Settings-style section: optional header, elevated rounded card, optional footer.
struct SettingsSectionCard<Content: View>: View {
    let title: String?
    let footer: String?
    @ViewBuilder let content: Content

    init(_ title: String? = nil, footer: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.footer = footer
        self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: AppMetrics.cardCornerRadius, style: .continuous)
        VStack(alignment: .leading, spacing: AppMetrics.sectionSpacing) {
            if let title {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.primary)
            }
            // Flat System Settings group: hairline border only, no drop
            // shadow. The inner frame guarantees full width even when the
            // content (e.g. wrapping chips) would otherwise shrink-wrap.
            VStack(spacing: 0) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(shape.fill(Color.appCardBackground))
                .overlay(shape.stroke(Color.appHairline, lineWidth: AppMetrics.hairlineWidth))
                .clipShape(shape)
            if let footer {
                Text(footer)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One settings row: optional colored SF Symbol badge, title/subtitle, trailing control.
struct SettingsRow<Control: View>: View {
    let title: String
    let subtitle: String?
    let icon: String?
    let iconColor: Color
    let showDivider: Bool
    @ViewBuilder let control: Control

    init(_ title: String,
         subtitle: String? = nil,
         icon: String? = nil,
         iconColor: Color = .accentColor,
         showDivider: Bool = true,
         @ViewBuilder control: () -> Control) {
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.iconColor = iconColor
        self.showDivider = showDivider
        self.control = control()
    }

    private var dividerLeadingInset: CGFloat {
        AppMetrics.rowHorizontalPadding
            + (icon != nil ? AppMetrics.iconBadgeSize + AppMetrics.rowIconSpacing : 0)
    }

    var body: some View {
        // Genuinely compact when there is no subtitle (~38pt tall), like a
        // real System Settings row; a touch more air when one is present.
        let verticalPadding = subtitle == nil ? AppMetrics.rowVerticalPadding : AppMetrics.rowVerticalPadding + 1
        return HStack(alignment: .center, spacing: AppMetrics.rowIconSpacing) {
            if let icon {
                ZStack {
                    RoundedRectangle(cornerRadius: AppMetrics.badgeCornerRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [iconColor, iconColor.opacity(0.85)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    Image(systemName: icon)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white)
                }
                .frame(width: AppMetrics.iconBadgeSize, height: AppMetrics.iconBadgeSize)
                .overlay(
                    RoundedRectangle(cornerRadius: AppMetrics.badgeCornerRadius, style: .continuous)
                        .stroke(Color.white.opacity(0.18), lineWidth: 0.5)
                )
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            control
        }
        .padding(.horizontal, AppMetrics.rowHorizontalPadding)
        .padding(.vertical, verticalPadding)
        .overlay(alignment: .bottom) {
            if showDivider {
                Rectangle()
                    .fill(Color(nsColor: .separatorColor))
                    .frame(height: AppMetrics.hairlineWidth)
                    .padding(.leading, dividerLeadingInset)
                    .padding(.trailing, AppMetrics.rowHorizontalPadding)
            }
        }
    }
}

enum KeycapSize {
    case compact, regular, large
}

/// Sculpted macOS keycap: bevel gradient face, bottom-edge depth, hairline rim.
struct KeycapView: View {
    let label: String
    let symbol: String?
    let isHighlighted: Bool
    let size: KeycapSize

    init(_ label: String, symbol: String? = nil, isHighlighted: Bool = false, size: KeycapSize = .regular) {
        self.label = label
        self.symbol = symbol
        self.isHighlighted = isHighlighted
        self.size = size
    }

    private struct Metrics {
        let minWidth: CGFloat
        let minHeight: CGFloat
        let cornerRadius: CGFloat
        let fontSize: CGFloat
        let symbolSize: CGFloat
        let depth: CGFloat
        let horizontalPadding: CGFloat
    }

    private var metrics: Metrics {
        switch size {
        case .compact: return Metrics(minWidth: 24, minHeight: 22, cornerRadius: 5, fontSize: 11, symbolSize: 9, depth: 1.5, horizontalPadding: 6)
        case .regular: return Metrics(minWidth: 32, minHeight: 28, cornerRadius: 6, fontSize: 12, symbolSize: 11, depth: 2, horizontalPadding: 7)
        case .large: return Metrics(minWidth: 42, minHeight: 34, cornerRadius: 8, fontSize: 14, symbolSize: 13, depth: 2.5, horizontalPadding: 10)
        }
    }

    private static func adaptiveColor(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil, dynamicProvider: { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        }))
    }

    private static let faceTop = adaptiveColor(
        light: NSColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1),
        dark: NSColor(red: 0.34, green: 0.34, blue: 0.36, alpha: 1)
    )
    private static let faceBottom = adaptiveColor(
        light: NSColor(red: 0.94, green: 0.94, blue: 0.96, alpha: 1),
        dark: NSColor(red: 0.24, green: 0.24, blue: 0.26, alpha: 1)
    )
    private static let depthColor = adaptiveColor(
        light: NSColor(red: 0.78, green: 0.78, blue: 0.81, alpha: 1),
        dark: NSColor(red: 0.10, green: 0.10, blue: 0.11, alpha: 1)
    )

    var body: some View {
        let m = metrics
        let shape = RoundedRectangle(cornerRadius: m.cornerRadius, style: .continuous)
        // Content first, chrome as background/overlay: the cap hugs its label
        // (and never stretches to fill the row, however wide the parent is).
        content(metrics: m)
            .fixedSize(horizontal: true, vertical: true)
            .padding(.horizontal, m.horizontalPadding)
            .padding(.vertical, 3)
            .frame(minWidth: m.minWidth, minHeight: m.minHeight)
            .fixedSize(horizontal: true, vertical: true)
            .background(
                ZStack {
                    // Bottom-edge depth block, offset so the face sits proud of it.
                    shape.fill(Self.depthColor).offset(y: m.depth)
                    // Sculpted top-to-bottom keycap face.
                    shape.fill(LinearGradient(colors: [Self.faceTop, Self.faceBottom], startPoint: .top, endPoint: .bottom))
                    // Subtle top specular highlight & bottom shade.
                    shape.fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.25), Color.clear],
                            startPoint: .top,
                            endPoint: .center
                        )
                    )
                    shape.fill(
                        LinearGradient(
                            colors: [Color.clear, Color.black.opacity(0.06)],
                            startPoint: .center,
                            endPoint: .bottom
                        )
                    )
                    if isHighlighted {
                        shape.fill(Color.accentColor.opacity(0.16))
                    }
                }
            )
            .overlay(
                shape.stroke(
                    LinearGradient(
                        colors: [Color.white.opacity(0.50), Color.black.opacity(0.14)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.5
                )
            )
            .overlay(
                shape.stroke(
                    Color.accentColor,
                    lineWidth: isHighlighted ? 1.25 : 0
                )
            )
            .padding(.bottom, m.depth)
            .shadow(color: Color.accentColor.opacity(isHighlighted ? 0.35 : 0), radius: 6, y: 2)
            .shadow(color: Color.black.opacity(0.14), radius: 1.5, y: 1)
            .fixedSize(horizontal: true, vertical: true)
    }

    @ViewBuilder
    private func content(metrics m: Metrics) -> some View {
        HStack(spacing: symbol == nil || label.isEmpty ? 0 : 5) {
            if let symbol {
                symbolView(symbol, metrics: m)
            }
            if !label.isEmpty {
                Text(label)
                    .font(.system(size: m.fontSize, weight: .medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)
            }
        }
    }

    @ViewBuilder
    private func symbolView(_ symbol: String, metrics m: Metrics) -> some View {
        // Modifier glyphs (⌥ ⌘ ⌃ ⇧) are text, not SF Symbol names; render
        // whichever form the system recognizes so both call styles work.
        if NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil {
            Image(systemName: symbol)
                .font(.system(size: m.symbolSize, weight: .medium))
                .foregroundColor(.primary)
        } else {
            Text(symbol)
                .font(.system(size: m.symbolSize + 2, weight: .medium))
                .foregroundColor(.primary)
                .lineLimit(1)
        }
    }
}

/// Tinted capsule status badge with hairline border and status dot / symbol.
struct StatusPill: View {
    enum Tone {
        case neutral, positive, warning, active, accent
    }

    let text: String
    let icon: String?
    let tone: Tone

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPulsing = false

    init(_ text: String, icon: String? = nil, tone: Tone = .neutral) {
        self.text = text
        self.icon = icon
        self.tone = tone
    }

    var body: some View {
        HStack(spacing: 6) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(tone.color)
            } else {
                ZStack {
                    if tone == .active {
                        Circle()
                            .stroke(tone.color.opacity(0.55), lineWidth: 1)
                            .frame(width: 6, height: 6)
                            .scaleEffect(isPulsing ? 2.1 : 1.0)
                            .opacity(isPulsing ? 0 : 0.55)
                    }
                    Circle()
                        .fill(tone.color)
                        .frame(width: 6, height: 6)
                }
                .frame(width: 6, height: 6)
            }
            Text(text)
                .font(.caption.weight(.medium))
                .foregroundColor(tone == .neutral ? Color.secondary : tone.color)
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(tone.color.opacity(tone == .neutral ? 0.10 : 0.12)))
        .overlay(Capsule().stroke(tone.color.opacity(0.22), lineWidth: AppMetrics.hairlineWidth))
        .onAppear {
            guard tone == .active, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) {
                isPulsing = true
            }
        }
    }
}

private extension StatusPill.Tone {
    var color: Color {
        switch self {
        case .neutral: return Color.secondary
        case .positive: return Color(nsColor: .systemGreen)
        case .warning: return Color(nsColor: .systemOrange)
        case .active: return Color(nsColor: .systemTeal)
        case .accent: return Color.accentColor
        }
    }
}

/// Wrapping path guide: pill chips joined by chevron separators, last chip emphasized.
struct BreadcrumbBar: View {
    let items: [String]

    init(items: [String]) {
        self.items = items
    }

    var body: some View {
        BreadcrumbLayout(spacing: 6, lineSpacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                let isLast = index == items.count - 1
                Text(item)
                    .font(.caption.weight(.medium))
                    .foregroundColor(isLast ? Color.primary : Color.secondary)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.primary.opacity(isLast ? 0.08 : 0.04))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(Color.primary.opacity(isLast ? 0.10 : 0.06), lineWidth: AppMetrics.hairlineWidth)
                    )
                if !isLast {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundColor(Color.secondary.opacity(0.7))
                }
            }
        }
    }
}

private struct BreadcrumbLayout: Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 6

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

/// Compact sidebar pill: solid accent count, or tinted text tone.
struct SidebarBadge: View {
    private let displayText: String
    private let tone: StatusPill.Tone
    private let isCountBadge: Bool

    init(count: Int) {
        displayText = count > 99 ? "99+" : "\(max(count, 0))"
        tone = .accent
        isCountBadge = true
    }

    init(text: String, tone: StatusPill.Tone = .accent) {
        displayText = text
        self.tone = tone
        isCountBadge = false
    }

    var body: some View {
        if isCountBadge {
            Text(displayText)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(.white)
                .lineLimit(1)
                .padding(.horizontal, 5)
                .frame(minWidth: 18, minHeight: 16)
                .background(
                    Capsule().fill(
                        LinearGradient(
                            colors: [Color.accentColor, Color.accentColor.opacity(0.88)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                )
        } else {
            Text(displayText)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(tone == .neutral ? Color.secondary : tone.color)
                .lineLimit(1)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(tone.color.opacity(0.16)))
                .overlay(Capsule().stroke(tone.color.opacity(0.25), lineWidth: AppMetrics.hairlineWidth))
        }
    }
}
