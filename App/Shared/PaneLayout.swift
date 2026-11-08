import SwiftUI
import VenedigModel
import VenedigRemote

enum PaneMode { case overview, cleaning, done }

enum PaneSize { case hero, tall, medium, short }

enum PaneArrangement { case heroBeside, heroAbove }

struct PaneLayout: View {
    let mode: PaneMode
    let arrangement: PaneArrangement
    let panes: [JunkCategory: PaneSummary]
    let hasScanned: Bool
    let lastCleanKeptItems: Bool
    let open: (JunkCategory) -> Void

    private static let spacing: CGFloat = 8
    private static let heroAboveHeight: CGFloat = 230

    private func pane(_ category: JunkCategory) -> PaneSummary { panes[category] ?? PaneSummary() }

    private func weight(_ category: JunkCategory) -> Int64 {
        let p = pane(category)
        return mode == .done ? p.bytes + p.freedInLastClean : p.bytes
    }

    var body: some View {
        let hero = JunkCategory.allCases.max { weight($0) < weight($1) }.flatMap { weight($0) > 0 ? $0 : nil } ?? JunkCategory.allCases[0]
        let rest = JunkCategory.allCases.filter { $0 != hero }
        Group {
            switch arrangement {
            case .heroBeside:
                HStack(spacing: Self.spacing) {
                    cell(hero, size: .hero)
                    column(rest)
                }
            case .heroAbove:
                VStack(spacing: Self.spacing) {
                    cell(hero, size: .hero).frame(height: Self.heroAboveHeight)
                    column(rest)
                }
            }
        }
    }

    private func cell(_ category: JunkCategory, size: PaneSize) -> PaneCell {
        PaneCell(category: category, pane: pane(category), size: size, mode: mode, hasScanned: hasScanned, lastCleanKeptItems: lastCleanKeptItems) { open(category) }
    }

    private func column(_ categories: [JunkCategory]) -> some View {
        GeometryReader { geo in
            let heights = Self.heights(weights: categories.map(weight), total: geo.size.height, spacing: Self.spacing)
            VStack(spacing: Self.spacing) {
                ForEach(Array(zip(categories, heights)), id: \.0) { category, height in
                    cell(category, size: Self.size(for: height))
                        .frame(height: height)
                }
            }
        }
    }

    static func size(for height: CGFloat) -> PaneSize {
        switch height {
        case 150...: .tall
        case 88...: .medium
        default: .short
        }
    }

    static func heights(weights: [Int64], total: CGFloat, spacing: CGFloat) -> [CGFloat] {
        let emptyHeight: CGFloat = 34
        let minHeight: CGFloat = 54
        let available = total - spacing * CGFloat(max(0, weights.count - 1))
        let sum = Double(weights.reduce(0, +))
        guard sum > 0 else { return weights.map { _ in available / CGFloat(max(1, weights.count)) } }
        let emptyCount = weights.filter { $0 == 0 }.count
        let forFilled = available - CGFloat(emptyCount) * emptyHeight
        var heights = weights.map { $0 == 0 ? emptyHeight : max(minHeight, CGFloat(Double($0) / sum) * forFilled) }
        let filled = zip(weights, heights).filter { $0.0 > 0 }.map(\.1).reduce(0, +)
        if filled > forFilled {
            let pinned = zip(weights, heights).filter { $0.0 > 0 && $0.1 <= minHeight }.map(\.1).reduce(0, +)
            let flexible = filled - pinned
            let target = forFilled - pinned
            heights = zip(weights, heights).map { w, h in w > 0 && h > minHeight ? h * target / flexible : h }
        }
        return heights
    }
}

struct PaneCell: View {
    let category: JunkCategory
    let pane: PaneSummary
    let size: PaneSize
    let mode: PaneMode
    let hasScanned: Bool
    let lastCleanKeptItems: Bool
    let open: () -> Void
    @State private var hovering = false

    private static let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)

    var body: some View {
        Button { open() } label: {
            content
                .padding(.horizontal, size == .hero ? 22 : 20)
                .padding(.vertical, verticalPadding)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background { fill }
                .overlay(alignment: .bottom) { sill }
                .clipShape(Self.shape)
                .overlay { edge }
                .contentShape(Self.shape)
        }
        .buttonStyle(.plain)
        .disabled(!canOpen)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .accessibilityLabel(category.title)
        .accessibilityValue(accessibilityValue)
    }

    private var accessibilityValue: String {
        switch state {
        case .idle:
            if pane.scanning { return "scanning" }
            if bytes == 0 { return hasScanned ? "nothing found" : "not scanned yet" }
            return "\(ByteFormat.string(bytes)), \(ByteFormat.string(safe)) safe, \(ByteFormat.string(review)) to look at"
        case .cleaning(let freed, let target): return "cleaning, \(ByteFormat.string(freed)) of \(ByteFormat.string(target))"
        case .waiting(let target): return "waiting to clean \(ByteFormat.string(target))"
        case .cleared(let freed): return "cleared \(ByteFormat.string(freed))"
        case .skipped: return "\(ByteFormat.string(bytes)), not included"
        case .remaining(let left, let was): return "\(ByteFormat.string(left)) left of \(ByteFormat.string(was))"
        }
    }

    private var isLively: Bool {
        switch state {
        case .idle: bytes > 0
        case .cleaning, .waiting, .cleared: mode != .done
        case .skipped, .remaining: false
        }
    }

    private var fill: some View {
        ZStack(alignment: .bottomTrailing) {
            hovering && canOpen ? Ink.paneRaised : background
            if isLively {
                LinearGradient(
                    colors: [category.tint.opacity(0.20), category.tint.opacity(0.04)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
            if size == .hero || size == .tall {
                Image(systemName: category.symbol)
                    .font(.system(size: size == .hero ? 180 : 110, weight: .semibold))
                    .foregroundStyle(category.tint.opacity(isLively ? 0.13 : 0.05))
                    .offset(x: 28, y: 28)
                    .accessibilityHidden(true)
            }
        }
    }

    private var edge: some View {
        Self.shape.strokeBorder(
            hovering && canOpen
                ? AnyShapeStyle(category.tint.opacity(0.55))
                : AnyShapeStyle(LinearGradient(colors: [.white.opacity(0.10), .white.opacity(0.02)], startPoint: .top, endPoint: .bottom)),
            lineWidth: 1
        )
    }

    private var bytes: Int64 { pane.bytes }
    private var safe: Int64 { pane.safeBytes }
    private var review: Int64 { pane.reviewBytes }
    private var canOpen: Bool { mode != .cleaning && (bytes > 0 || hasScanned) }

    private var verticalPadding: CGFloat {
        switch size { case .hero: 20; case .tall: 16; case .medium: 12; case .short: 0 }
    }

    private enum State {
        case idle, cleaning(freed: Int64, target: Int64), waiting(target: Int64), cleared(freed: Int64), skipped, remaining(left: Int64, was: Int64)
    }

    private var state: State {
        switch mode {
        case .overview:
            return .idle
        case .cleaning:
            let target = pane.cleanTargetBytes
            guard target > 0 else { return bytes > 0 ? .skipped : .idle }
            let freed = pane.cleanFreedBytes
            if pane.cleanFinished { return .cleared(freed: freed) }
            if pane.cleaningItem != nil { return .cleaning(freed: freed, target: target) }
            return .waiting(target: target)
        case .done:
            let freed = pane.freedInLastClean
            if freed == 0 { return .idle }
            return bytes > 0 ? .remaining(left: bytes, was: bytes + freed) : .cleared(freed: freed)
        }
    }

    private var background: Color {
        switch state {
        case .cleared: mode == .done ? Ink.paneDim : Ink.mintFill
        case .remaining: Ink.paneDim
        case .skipped: Ink.paneDim
        case .idle: bytes == 0 && mode == .overview ? Ink.paneDim : (review > 0 && safe == 0 ? Ink.paneDim : Ink.pane)
        default: Ink.pane
        }
    }

    @ViewBuilder
    private var sill: some View {
        if mode == .overview, bytes > 0 {
            GeometryReader { geo in
                HStack(spacing: 0) {
                    Rectangle().fill(Ink.mint).frame(width: geo.size.width * CGFloat(Double(safe) / Double(bytes)))
                    Rectangle().fill(Ink.gold.opacity(safe == 0 ? 0.55 : 1))
                }
            }
            .frame(height: 3)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch size {
        case .short: shortRow
        case .medium: mediumStack
        case .tall, .hero: tallStack
        }
    }

    private var icon: some View {
        CategoryIcon(category: category, size: size == .short ? 18 : 22)
            .grayscale(isLively ? 0 : 1)
            .opacity(isLively ? 1 : 0.55)
    }

    private var title: some View {
        Text(labelText)
            .font(.system(size: size == .short ? 13 : 14, weight: .semibold))
            .foregroundStyle(labelColor)
            .lineLimit(1)
    }

    private var labelRow: some View {
        HStack(spacing: 9) {
            icon
            title
            Spacer(minLength: 8)
        }
    }

    private var tallStack: some View {
        VStack(alignment: .leading, spacing: 0) {
            labelRow
            if size == .hero || bytes > 0 {
                Text(descriptionText)
                    .font(.system(size: 13))
                    .lineSpacing(3)
                    .foregroundStyle(Ink.muted)
                    .lineLimit(3)
                    .frame(maxWidth: 280, alignment: .leading)
                    .padding(.top, 10)
            }
            Spacer(minLength: 8)
            amount(size == .hero ? 64 : 40)
            subline.padding(.top, 8)
        }
    }

    private var mediumStack: some View {
        VStack(alignment: .leading, spacing: 0) {
            labelRow
            Spacer(minLength: 6)
            HStack(alignment: .firstTextBaseline) {
                amount(32)
                Spacer()
                subline
            }
        }
    }

    private var shortRow: some View {
        HStack(spacing: 10) {
            icon
            title
            subline
            Spacer()
            amount(20)
        }
        .frame(maxHeight: .infinity)
    }

    @ViewBuilder
    private func amount(_ pt: CGFloat) -> some View {
        switch state {
        case .idle:
            if bytes > 0 {
                Amount(bytes: bytes, size: pt, color: safe == 0 && review > 0 ? Ink.textSoft : Ink.text)
            }
        case .cleaning(let freed, let target):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Amount(bytes: freed, size: pt, unitColor: Ink.muted)
                Text("of \(ByteFormat.string(target))").font(.system(size: max(12, pt * 0.3))).foregroundStyle(Ink.muted)
            }
        case .waiting(let target):
            Amount(bytes: target, size: pt)
        case .cleared(let freed):
            if mode == .done {
                Text("clear").font(.system(size: 13)).foregroundStyle(Ink.faint)
            } else {
                Amount(bytes: freed, size: pt, color: Ink.mint, unitColor: Ink.mint)
            }
        case .skipped:
            Amount(bytes: bytes, size: pt, color: Ink.faint, unitColor: Ink.faint)
        case .remaining(let left, _):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Amount(bytes: left, size: pt, color: Ink.faint, unitColor: Ink.faint)
                Text("left").font(.system(size: max(12, pt * 0.3))).foregroundStyle(Ink.faint)
            }
        }
    }

    @ViewBuilder
    private var subline: some View {
        Group {
            switch state {
            case .idle:
                if pane.scanning {
                    Text("scanning…").foregroundStyle(Ink.mint)
                } else if bytes == 0 {
                    Text(hasScanned ? "nothing found" : "not scanned yet").foregroundStyle(Ink.faint)
                } else if review == 0 {
                    Text("all safe").foregroundStyle(Ink.mint)
                } else if safe == 0 {
                    Text(category == .applications ? "always your call" : "all of it needs your look").foregroundStyle(Ink.gold)
                } else {
                    Text("\(Text("\(ByteFormat.string(safe)) safe").foregroundStyle(Ink.mint)) · \(Text("\(ByteFormat.string(review)) to look at").foregroundStyle(Ink.gold))")
                        .foregroundStyle(Ink.muted)
                }
            case .cleaning:
                Text(pane.cleaningItem.map { "Moving \($0)" } ?? "Starting").foregroundStyle(Ink.muted).lineLimit(1)
            case .waiting:
                Text("waiting").foregroundStyle(Ink.muted)
            case .cleared:
                if mode == .done {
                    Text("was \(ByteFormat.string(pane.freedInLastClean))").foregroundStyle(Ink.faint)
                } else if review > 0 {
                    Text("cleared · \(ByteFormat.string(review)) left for you").foregroundStyle(Ink.mint)
                } else {
                    Text("cleared").foregroundStyle(Ink.mint)
                }
            case .skipped:
                Text("not included, still your call").foregroundStyle(Ink.muted)
            case .remaining(_, let was):
                Text("was \(ByteFormat.string(was)) · \(Text("the rest is your call").foregroundStyle(Ink.gold))")
                    .foregroundStyle(Ink.faint)
            }
        }
        .font(.system(size: 12))
        .lineLimit(1)
    }

    private var labelText: String {
        if case .cleaning = state { return "\(category.title) · now" }
        return category.title
    }

    private var labelColor: Color {
        switch state {
        case .cleaning, .cleared: mode == .done ? Ink.faint : Ink.mint
        case .skipped, .remaining: Ink.faint
        case .idle: bytes == 0 && hasScanned ? Ink.faint : Ink.text
        case .waiting: Ink.muted
        }
    }

    private var descriptionText: String {
        switch state {
        case .remaining(let left, _) where category == .developer && lastCleanKeptItems:
            "\(ByteFormat.string(left)) stayed because an app that uses it was open."
        default:
            category.summary
        }
    }
}
