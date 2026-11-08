import SwiftUI
import VenedigModel

enum Ink {
    static let text = Color.primary
    static let textSoft = Color.primary.opacity(0.8)
    static let muted = Color.secondary
    static let faint = Color("Faint")
    static let faintest = Color("Faintest")
    static let pane = Color("Pane")
    static let paneDim = Color("PaneDim")
    static let paneRaised = Color("PaneRaised")
    static let line = Color("Line")
    static let track = Color("Track")
    static let used = Color("Used")
    static let mint = Color("Mint")
    static let mintInk = Color("MintInk")
    static let mintFill = Color("MintFill")
    static let gold = Color("Gold")
}

extension Font {
    static func mono(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
    static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .semibold, design: .rounded)
    }
}

extension Risk {
    var verdict: String {
        switch self { case .safe: "Safe"; case .review: "Have a look"; case .destructive: "Careful" }
    }
    var verdictColor: Color {
        self == .safe ? Ink.mint : Ink.gold
    }
}

struct Eyebrow: View {
    let text: String
    var color: Color = Ink.muted
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .tracking(0.6)
            .textCase(.uppercase)
            .foregroundStyle(color)
            .lineLimit(1)
    }
}

struct Amount: View {
    let bytes: Int64
    var size: CGFloat
    var color: Color = Ink.text
    var unitColor: Color = Ink.muted

    var body: some View {
        let parts = ByteFormat.parts(bytes)
        HStack(alignment: .firstTextBaseline, spacing: size * 0.09) {
            Text(parts.number)
                .font(.display(size))
                .tracking(-size * 0.03)
                .foregroundStyle(color)
                .contentTransition(.numericText())
            Text(parts.unit)
                .font(.system(size: max(12, size * 0.3), weight: .regular))
                .foregroundStyle(unitColor)
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.4)
        .animation(.snappy, value: bytes)
    }
}

struct LedgerRow: View {
    enum Mark { case mint, gold, hollow }
    let mark: Mark
    let label: String
    let value: String
    var dimmed = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Circle()
                .fill(mark == .hollow ? Color.clear : markColor)
                .overlay(Circle().stroke(mark == .hollow ? Ink.faint : .clear, lineWidth: 1))
                .frame(width: 7, height: 7)
                .padding(.trailing, 12)
                .alignmentGuide(.firstTextBaseline) { d in d[VerticalAlignment.center] + 4 }
            Text(label).foregroundStyle(dimmed ? Ink.muted : Ink.text)
            Rectangle()
                .fill(.clear)
                .frame(height: 1)
                .overlay(alignment: .bottom) { DottedLine().stroke(Ink.faintest, style: StrokeStyle(lineWidth: 1, dash: [1, 3])) }
                .padding(.horizontal, 10)
                .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 3 }
            Text(value)
                .fontWeight(dimmed ? .regular : .medium)
                .monospacedDigit()
                .foregroundStyle(dimmed ? Ink.muted : Ink.text)
        }
        .font(.system(size: 14))
    }

    private var markColor: Color { mark == .gold ? Ink.gold : Ink.mint }
}

struct DottedLine: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        return p
    }
}

struct SplitBar: View {
    struct Segment: Identifiable {
        let id = UUID()
        let fraction: Double
        let color: Color
    }
    let segments: [Segment]
    var height: CGFloat = 4

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 2) {
                ForEach(segments) { s in
                    if s.fraction > 0 {
                        Rectangle().fill(s.color.gradient).frame(width: max(2, geo.size.width * s.fraction))
                    }
                }
                Rectangle().fill(Ink.track)
            }
        }
        .frame(height: height)
        .clipShape(Capsule())
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Ink.mintInk)
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(Capsule())
            .glassEffect(.regular.tint(Ink.mint).interactive(), in: Capsule())
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

struct GhostButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(Ink.text)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Capsule())
            .glassEffect(.regular.interactive(), in: Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct TextLinkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TextLink(configuration: configuration)
    }

    private struct TextLink: View {
        let configuration: Configuration
        @State private var hovering = false

        var body: some View {
            configuration.label
                .font(.system(size: 14))
                .foregroundStyle(configuration.isPressed || hovering ? Ink.text : Ink.muted)
                .underline(true, color: hovering ? Ink.muted : Ink.faintest)
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
        }
    }
}

struct HeaderButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.mono(12))
            .foregroundStyle(configuration.isPressed ? Ink.text : Ink.muted)
            .padding(.horizontal, 10)
            .frame(height: 28)
            .contentShape(Rectangle())
    }
}

struct DarkCheckboxStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 3)
                    .fill(configuration.isOn ? Ink.mint : Color.clear)
                RoundedRectangle(cornerRadius: 3)
                    .stroke(configuration.isOn ? Ink.mint : Ink.faint, lineWidth: 1)
                if configuration.isOn {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Ink.mintInk)
                }
            }
            .frame(width: 16, height: 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

extension JunkCategory {
    var symbol: String {
        switch self {
        case .developer: "hammer.fill"
        case .caches: "archivebox.fill"
        case .applications: "app.dashed"
        case .downloads: "arrow.down.circle.fill"
        case .largeFiles: "doc.fill"
        case .appLeftovers: "shippingbox.fill"
        case .logsAndTemp: "doc.text.fill"
        }
    }

    var tint: Color {
        switch self {
        case .developer: .indigo
        case .caches: .teal
        case .applications: .purple
        case .downloads: .blue
        case .largeFiles: .pink
        case .appLeftovers: .orange
        case .logsAndTemp: .gray
        }
    }
}

struct CategoryIcon: View {
    let category: JunkCategory
    var size: CGFloat = 20

    var body: some View {
        Image(systemName: category.symbol)
            .font(.system(size: size * 0.55, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(category.tint.gradient, in: RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
            .shadow(color: .black.opacity(0.18), radius: 1, y: 0.5)
            .accessibilityHidden(true)
    }
}

func counted(_ count: Int, _ noun: String) -> String {
    String(AttributedString(localized: "^[\(count) \(noun)](inflect: true)").characters)
}

extension ByteFormat {
    static func parts(_ bytes: Int64) -> (number: String, unit: String) {
        let s = string(bytes)
        guard let space = s.lastIndex(of: " ") else { return (s, "") }
        return (String(s[..<space]), String(s[s.index(after: space)...]))
    }
}
