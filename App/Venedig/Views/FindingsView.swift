import SwiftUI
import VenedigCore

struct FindingsView: View {
    @Environment(AppModel.self) private var model
    let category: JunkCategory?

    @State private var sortOrder = [KeyPathComparator(\Finding.bytes, order: .reverse)]

    private var rows: [Finding] { model.visibleFindings(in: category).sorted(using: sortOrder) }

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            if let category {
                CategoryHeader(category: category)
            }
            if rows.isEmpty {
                emptyState
            } else {
                table
            }
        }
        .navigationTitle(category?.title ?? "All junk")
        .navigationSubtitle(subtitle)
        .searchable(text: $model.searchText, placement: .toolbar, prompt: "Name, detail or path")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Picker("Risk", selection: $model.riskFilter) {
                        Text("Any risk").tag(Optional<Risk>.none)
                        Text("Safe").tag(Optional(Risk.safe))
                        Text("Review").tag(Optional(Risk.review))
                        Text("Careful").tag(Optional(Risk.destructive))
                    }
                    .pickerStyle(.inline)
                    Toggle("Selected only", isOn: $model.selectedOnly)
                    if model.isFiltering {
                        Divider()
                        Button("Clear Filters") { model.clearFilters() }
                    }
                } label: {
                    Label("Filter", systemImage: model.isFiltering ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                }
                .help("Filter findings by risk or selection")
            }
        }
    }

    private enum EmptyState { case neverScanned, scanning, nothingFound, allClean, noMatches }

    private var emptyState: some View {
        let state: EmptyState = switch true {
        case model.phase == .scanning: .scanning
        case !model.hasScanned: .neverScanned
        case !model.findings(in: category).isEmpty: .noMatches
        case model.freedSinceScan > 0 && model.findings.isEmpty: .allClean
        default: .nothingFound
        }
        return Group {
            switch state {
            case .neverScanned:
                ContentUnavailableView {
                    Label("Not scanned yet", systemImage: "magnifyingglass")
                } description: {
                    Text("Scan this Mac to find developer junk.")
                } actions: {
                    Button("Scan Now") { model.scan() }.buttonStyle(.borderedProminent)
                }
            case .scanning:
                ContentUnavailableView {
                    Label("Scanning…", systemImage: "magnifyingglass")
                } description: {
                    Text("\(model.rulesDone) of \(model.ruleTotal) rules done. Results appear as each rule finishes.")
                }
            case .allClean:
                ContentUnavailableView {
                    Label("All clean", systemImage: "sparkles")
                } description: {
                    Text("Freed \(ByteFormat.string(model.freedSinceScan)) this session.")
                }
            case .noMatches:
                ContentUnavailableView {
                    Label("No matches", systemImage: "line.3.horizontal.decrease.circle")
                } description: {
                    Text("No finding matches the current search or filter.")
                } actions: {
                    Button("Clear Filters") { model.clearFilters() }
                }
            case .nothingFound:
                ContentUnavailableView {
                    Label("Nothing found", systemImage: "checkmark.circle")
                } description: {
                    Text(category == nil ? "No developer junk on this Mac." : "No junk in this category.")
                }
            }
        }
    }

    private var subtitle: String {
        let total = ByteFormat.string(model.bytes(in: category))
        if model.phase == .scanning { return "\(model.rulesDone) of \(model.ruleTotal) rules · \(total) so far" }
        if !model.hasScanned { return "Not scanned yet" }
        if let d = model.scanDuration { return "\(total) found in \(String(format: "%.0f", d)) s" }
        return total
    }

    private var table: some View {
        @Bindable var model = model
        return Table(rows, selection: $model.highlighted, sortOrder: $sortOrder) {
            TableColumn("") { f in
                Toggle("Select \(f.name)", isOn: Binding(get: { model.isSelected(f.id) }, set: { model.setSelected(f.id, $0) }))
                    .labelsHidden()
                    .toggleStyle(.checkbox)
            }
            .width(28)

            TableColumn("Name", value: \.name) { f in
                HStack(spacing: 6) {
                    Image(systemName: f.category.systemImage).foregroundStyle(.secondary)
                    Text(f.name).lineLimit(1)
                    if f.risk == .destructive {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                            .help("Has uncommitted work or is not easily recreated")
                            .accessibilityLabel("Contains uncommitted work or is hard to recreate")
                    }
                }
                .help(f.url.path)
            }
            .width(min: 180, ideal: 260)

            TableColumn("Rule", value: \.ruleName) { f in
                Text(f.ruleName).foregroundStyle(.secondary).lineLimit(1)
            }
            .width(min: 100, ideal: 150)

            TableColumn("Size", value: \.bytes) { f in
                Text(ByteFormat.string(f.bytes)).monospacedDigit()
            }
            .width(90)
            .alignment(.trailing)

            TableColumn("Items", value: \.itemCount) { f in
                Text(f.itemCount.formatted()).monospacedDigit().foregroundStyle(.secondary)
            }
            .width(70)
            .alignment(.trailing)

            TableColumn("Last used", value: \.sortableLastUsed) { f in
                Text(f.lastUsed.map { $0.formatted(.relative(presentation: .named)) } ?? "–")
                    .foregroundStyle(.secondary)
            }
            .width(110)

            TableColumn("Risk", value: \.risk) { f in
                RiskBadge(risk: f.risk)
            }
            .width(80)

            TableColumn("Details", value: \.detail) { f in
                Text(f.detail).foregroundStyle(.secondary).lineLimit(1).help(f.detail)
            }
        }
        .contextMenu(forSelectionType: Finding.ID.self) { ids in
            let items = rows.filter { ids.contains($0.id) }
            Button("Select") { for i in ids { model.setSelected(i, true) } }
            Button("Deselect") { for i in ids { model.setSelected(i, false) } }
            Divider()
            if items.count == 1, let f = items.first {
                Button("Reveal in Finder") { model.reveal(f) }
                Button("Copy Path") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(f.url.path, forType: .string)
                }
                Divider()
                Button("Exclude from Future Scans") { model.exclude(f) }
            }
        } primaryAction: { ids in
            if let f = rows.first(where: { ids.contains($0.id) }) { model.reveal(f) }
        }
        .onKeyPress(.space) {
            model.toggleSelection(model.highlighted)
            return .handled
        }
    }
}

private extension Finding {
    var sortableLastUsed: Date { lastUsed ?? .distantPast }
    var ruleName: String { RuleCatalog.rule(ruleID)?.name ?? ruleID.rawValue }
}

struct CategoryHeader: View {
    @Environment(AppModel.self) private var model
    let category: JunkCategory

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.rules(in: category).isEmpty {
                HStack {
                    Text("All rules in this category are turned off.").font(.subheadline).foregroundStyle(.secondary)
                    SettingsLink { Text("Rules settings…") }.controlSize(.small)
                }
            }
            ForEach(model.rules(in: category), id: \.id) { rule in
                HStack(alignment: .top, spacing: 8) {
                    if let error = model.error(for: rule.id) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).padding(.top, 2)
                            .help(error.message)
                    } else {
                        Image(systemName: "info.circle").foregroundStyle(.secondary).padding(.top, 2)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(rule.name).font(.subheadline.weight(.semibold))
                        Text(rule.explanation).font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    if model.activeRules.contains(rule.id) { ProgressView().controlSize(.small) }
                }
            }
            HStack {
                Button("Select all safe") { model.selectAllSafe(in: category) }
                Button("Select recommended") { model.selectRecommended(in: category) }
                Button("Deselect all") { model.deselectAll(in: category) }
                Spacer()
                Text("\(ByteFormat.string(model.selectedBytes(in: category))) selected")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            .controlSize(.small)
        }
        .padding(12)
        .background(.quaternary.opacity(0.4))
        .overlay(alignment: .bottom) { Divider() }
    }
}

struct RiskBadge: View {
    let risk: Risk
    var body: some View {
        Text(label)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(color.opacity(0.18), in: Capsule())
            .foregroundStyle(color)
            .accessibilityLabel("Risk: \(label)")
    }
    private var label: String {
        switch risk { case .safe: "Safe"; case .review: "Review"; case .destructive: "Careful" }
    }
    private var color: Color {
        switch risk { case .safe: .green; case .review: .blue; case .destructive: .orange }
    }
}
