import SwiftUI
import VenedigModel

enum Ink {
    static let ground = Color(red: 0.039, green: 0.051, blue: 0.078)
    static let pane = Color(red: 0.063, green: 0.078, blue: 0.118)
    static let paneDim = Color(red: 0.047, green: 0.059, blue: 0.090)
    static let paneRaised = Color(red: 0.090, green: 0.114, blue: 0.169)
    static let muntin = Color(red: 0.149, green: 0.180, blue: 0.251)
    static let line = Color(red: 0.110, green: 0.133, blue: 0.192)
    static let track = Color(red: 0.090, green: 0.110, blue: 0.157)
    static let used = Color(red: 0.227, green: 0.263, blue: 0.345)
    static let text = Color(red: 0.925, green: 0.937, blue: 0.957)
    static let textSoft = Color(red: 0.765, green: 0.788, blue: 0.839)
    static let muted = Color(red: 0.549, green: 0.580, blue: 0.651)
    static let faint = Color(red: 0.353, green: 0.384, blue: 0.459)
    static let faintest = Color(red: 0.227, green: 0.263, blue: 0.345)
    static let mint = Color(red: 0.490, green: 0.859, blue: 0.706)
    static let mintButton = Color(red: 0.561, green: 0.910, blue: 0.773)
    static let mintInk = Color(red: 0.024, green: 0.137, blue: 0.102)
    static let mintFill = Color(red: 0.067, green: 0.165, blue: 0.137)
    static let gold = Color(red: 0.851, green: 0.698, blue: 0.298)
}

extension Font {
    static func mono(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
    static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .medium)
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
            .font(.mono(11))
            .tracking(1.5)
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
                .tracking(-size * 0.05)
                .foregroundStyle(color)
            Text(parts.unit)
                .font(.system(size: max(12, size * 0.3), weight: .regular))
                .foregroundStyle(unitColor)
        }
        .monospacedDigit()
        .lineLimit(1)
        .fixedSize()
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
                        Rectangle().fill(s.color).frame(width: max(2, geo.size.width * s.fraction))
                    }
                }
                Rectangle().fill(Ink.track)
            }
        }
        .frame(height: height)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Ink.mintInk)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Ink.mintButton.opacity(configuration.isPressed ? 0.85 : 1), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(RoundedRectangle(cornerRadius: 8))
    }
}

struct GhostButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(Ink.text)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(RoundedRectangle(cornerRadius: 8).stroke(Ink.muntin, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 8))
    }
}

struct TextLinkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14))
            .foregroundStyle(configuration.isPressed ? Ink.text : Ink.muted)
            .underline(true, color: Ink.faintest)
            .contentShape(Rectangle())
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
