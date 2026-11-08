import SwiftUI
import VenedigCore
import VenedigModel

struct ChooseView: View {
    @Environment(AppModel.self) private var model
    let category: JunkCategory
    @State private var highlighted: Set<Finding.ID> = []

    private var rows: [Finding] { model.visibleFindings(in: category) }

    private var groups: [RuleGroup] {
        Dictionary(grouping: rows, by: \.ruleID)
            .map { RuleGroup(id: $0.key, findings: $0.value) }
            .sorted { $0.bytes > $1.bytes }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Rectangle().fill(Ink.line).frame(height: 1)
            controls
            if rows.isEmpty {
                emptyState
            } else {
                table.layoutPriority(1)
            }
            footer
        }
    }

    private var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    CategoryIcon(category: category, size: 34)
                    Text(category.title)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(Ink.text)
                }
                Text(category.summary + " Ticked items are part of the cleanup.")
                    .font(.system(size: 14)).lineSpacing(4)
                    .foregroundStyle(Ink.muted)
                    .lineLimit(3)
                    .frame(maxWidth: 520, alignment: .leading)
            }
            Spacer()
            Amount(bytes: model.bytes(in: category), size: 44)
        }
        .padding(.horizontal, 2)
        .padding(.bottom, 18)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var controls: some View {
        @Bindable var model = model
        return HStack(spacing: 14) {
            Menu("Tick") {
                Button("Tick All") { model.apply(.all, in: category) }
                Button("Tick Recommended Only") { model.apply(.recommended, in: category) }
                Button("Invert Ticks") { model.apply(.invert, in: category) }
                Divider()
                Button("Untick All") { model.apply(.none, in: category) }
            }
            .fixedSize()
            .help("Bulk ticks apply to the rows shown. Items marked Careful are only ticked one by one.")
            Picker("Verdict", selection: $model.riskFilter) {
                Text("All").tag(Risk?.none)
                ForEach([Risk.safe, .review, .destructive], id: \.self) { risk in
                    Text(risk.verdict).tag(Risk?.some(risk))
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            Toggle("Group by rule", isOn: $model.groupByRule)
                .toggleStyle(.checkbox)
            Spacer()
            TextField("Search", text: $model.searchText)
                .textFieldStyle(.roundedBorder)
                .frame(width: 200)
        }
        .font(.system(size: 12))
        .padding(.vertical, 10)
        .padding(.horizontal, 2)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var sortOrder: Binding<[FindingOrder]> {
        Binding(get: { [model.order] }, set: { model.order = $0.first ?? .largestFirst })
    }

    private var table: some View {
        Table(of: Finding.self, selection: $highlighted, sortOrder: sortOrder) {
            TableColumn("") { f in TickBox(finding: f) }
                .width(18)
            TableColumn("Item", sortUsing: FindingOrder(.name)) { f in ItemCell(finding: f) }
                .width(min: 240, ideal: 420)
            TableColumn("Last used", sortUsing: FindingOrder(.lastUsed)) { f in
                Text(f.lastUsed.map { $0.formatted(.relative(presentation: .named)) } ?? "–")
                    .foregroundStyle(Ink.muted)
            }
            .width(min: 90, ideal: 120, max: 160)
            TableColumn("Size", sortUsing: FindingOrder(.size)) { f in
                Text(ByteFormat.string(f.bytes))
                    .fontWeight(.medium).monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(min: 70, ideal: 90, max: 120)
            TableColumn("Verdict", sortUsing: FindingOrder(.risk)) { f in
                Text(f.risk.verdict).foregroundStyle(f.risk.verdictColor)
            }
            .width(min: 80, ideal: 100, max: 130)
        } rows: {
            if model.groupByRule {
                ForEach(groups) { group in
                    Section {
                        ForEach(group.findings) { TableRow($0) }
                    } header: {
                        GroupHeader(group: group)
                    }
                }
            } else {
                ForEach(rows) { TableRow($0) }
            }
        }
        .font(.system(size: 13))
        .scrollContentBackground(.hidden)
        .alternatingRowBackgrounds(.disabled)
        .contextMenu(forSelectionType: Finding.ID.self) { ids in
            menu(for: ids)
        } primaryAction: { ids in
            toggle(ids)
        }
        .onKeyPress(.space) {
            guard !highlighted.isEmpty else { return .ignored }
            toggle(highlighted)
            return .handled
        }
    }

    private func toggle(_ ids: Set<Finding.ID>) {
        model.setSelected(ids, !ids.allSatisfy(model.isSelected))
    }

    @ViewBuilder
    private func menu(for ids: Set<Finding.ID>) -> some View {
        let items = model.findings.filter { ids.contains($0.id) }
        if !items.isEmpty {
            Button(items.count == 1 ? "Tick" : "Tick \(items.count) Items") { model.setSelected(ids, true) }
            Button(items.count == 1 ? "Untick" : "Untick \(items.count) Items") { model.setSelected(ids, false) }
            Divider()
            Button("Reveal in Finder") { model.reveal(items) }
            Button(items.count == 1 ? "Copy Path" : "Copy Paths") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(items.map(\.url.path).joined(separator: "\n"), forType: .string)
            }
            Divider()
            Button("Exclude from Future Scans") { model.exclude(items) }
        }
    }

    private var emptyState: some View {
        let filtered = !model.searchText.isEmpty || model.riskFilter != nil
        return VStack(spacing: 8) {
            Text(filtered ? "No item matches" : "Nothing found in this pane")
                .font(.system(size: 15, weight: .medium)).foregroundStyle(Ink.muted)
            Text(filtered ? "Try a shorter word, or show all verdicts." : category.summary)
                .font(.system(size: 13)).foregroundStyle(Ink.faint)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var footer: some View {
        let panes = JunkCategory.allCases.filter { model.selectedBytes(in: $0) > 0 }.count
        let ticked = model.selectedCount(in: category)
        let total = model.findings(in: category).count
        return VStack(spacing: 0) {
            Rectangle().fill(Ink.line).frame(height: 1)
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Whole cleanup: \(Text(ByteFormat.string(model.selectedBytes)).fontWeight(.medium)) across \(counted(panes, "pane"))")
                        .font(.system(size: 14))
                    Text("\(ticked) of \(counted(total, "item")) ticked here, \(ByteFormat.string(model.selectedBytes(in: category))). " + (model.cleanMode == .trash ? "Goes to Trash first; undo is in History." : "Deleting permanently. Change this in Settings."))
                        .font(.system(size: 12)).foregroundStyle(Ink.faint)
                }
                Spacer()
                Button("Clean \(ByteFormat.string(model.selectedBytes))") { model.cleanNow() }
                    .buttonStyle(PrimaryButtonStyle())
                    .frame(width: 180)
                    .disabled(!model.canClean)
                    .opacity(model.canClean ? 1 : 0.4)
            }
            .padding(.top, 16)
        }
    }
}

private struct RuleGroup: Identifiable {
    let id: RuleID
    let findings: [Finding]
    var bytes: Int64 { findings.reduce(0) { $0 + $1.bytes } }
    var name: String { RuleCatalog.rule(id)?.name ?? id.rawValue }
}

private struct GroupHeader: View {
    @Environment(AppModel.self) private var model
    let group: RuleGroup

    var body: some View {
        let ticks = group.findings.filter(\.isBulkSelectable).map { f in
            Binding(get: { model.isSelected(f.id) }, set: { model.setSelected(f.id, $0) })
        }
        HStack(spacing: 10) {
            Toggle(group.name, sources: ticks, isOn: \.self)
                .toggleStyle(.checkbox)
                .labelsHidden()
                .disabled(ticks.isEmpty)
            Text(group.name).fontWeight(.semibold).foregroundStyle(Ink.text)
            Text(counted(group.findings.count, "item")).foregroundStyle(Ink.faint)
            Spacer()
            Text(ByteFormat.string(group.bytes)).monospacedDigit().foregroundStyle(Ink.muted)
        }
    }
}

private struct TickBox: View {
    @Environment(AppModel.self) private var model
    let finding: Finding

    var body: some View {
        Toggle(finding.name, isOn: Binding(get: { model.isSelected(finding.id) }, set: { model.setSelected(finding.id, $0) }))
            .toggleStyle(.checkbox)
            .labelsHidden()
    }
}

private struct ItemCell: View {
    @Environment(AppModel.self) private var model
    let finding: Finding

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(finding.name).fontWeight(.medium).foregroundStyle(Ink.text).lineLimit(1)
            Text(detailLine).font(.mono(11, weight: .regular)).foregroundStyle(Ink.faint).lineLimit(1).truncationMode(.middle)
        }
        .padding(.vertical, 4)
        .opacity(model.isEnabled(finding.ruleID) ? 1 : 0.45)
        .help(finding.url.path)
    }

    private var detailLine: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let path = finding.url.path.hasPrefix(home) ? "~" + finding.url.path.dropFirst(home.count) : finding.url.path
        return finding.detail.isEmpty ? path : "\(path) · \(finding.detail)"
    }
}
