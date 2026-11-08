import SwiftUI
import VenedigCore
import VenedigModel

struct ChooseView: View {
    @Environment(AppModel.self) private var model
    let category: JunkCategory

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            VStack(alignment: .leading, spacing: 14) {
                Eyebrow(text: "Panes").padding(.horizontal, 2)
                PaneRail(selected: category)
            }
            .frame(width: 236)
            detail
        }
    }

    private var rows: [Finding] { model.visibleFindings(in: category).sorted { $0.bytes > $1.bytes } }
    private var index: String { String(format: "%02d", (JunkCategory.allCases.firstIndex(of: category) ?? 0) + 1) }

    private var detail: some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 10) {
                    Eyebrow(text: "\(index) · \(category.title)")
                    Text(category.title)
                        .font(.system(size: 28, weight: .medium)).tracking(-0.8)
                        .foregroundStyle(Ink.text)
                    Text(category.summary + " Ticked items are part of the cleanup.")
                        .font(.system(size: 14)).lineSpacing(4)
                        .foregroundStyle(Ink.muted)
                        .frame(maxWidth: 520, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Amount(bytes: model.bytes(in: category), size: 44)
            }
            .padding(.horizontal, 2)
            .padding(.bottom, 18)
            .fixedSize(horizontal: false, vertical: true)

            Rectangle().fill(Ink.line).frame(height: 1)

            HStack(spacing: 14) {
                Color.clear.frame(width: 16)
                Eyebrow(text: "Item", color: Ink.faint)
                Spacer()
                TextField("Search", text: $model.searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(Ink.text)
                    .frame(width: 160, height: 18)
                Eyebrow(text: "Last used", color: Ink.faint).frame(width: 110, alignment: .leading)
                Eyebrow(text: "Size", color: Ink.faint).frame(width: 90, alignment: .trailing)
                Eyebrow(text: "Verdict", color: Ink.faint).frame(width: 110, alignment: .trailing)
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 2)
            .fixedSize(horizontal: false, vertical: true)

            Rectangle().fill(Ink.line).frame(height: 1)

            if rows.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(rows) { f in
                            FindingRow(finding: f)
                            Rectangle().fill(Ink.line).frame(height: 1)
                        }
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .layoutPriority(1)
            }

            footer
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Text(model.searchText.isEmpty ? "Nothing found in this pane" : "No item matches the search")
                .font(.system(size: 15, weight: .medium)).foregroundStyle(Ink.muted)
            Text(model.searchText.isEmpty ? category.summary : "Try a shorter word, or clear the search.")
                .font(.system(size: 13)).foregroundStyle(Ink.faint)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var footer: some View {
        let panes = JunkCategory.allCases.filter { model.selectedBytes(in: $0) > 0 }.count
        return VStack(spacing: 0) {
            Rectangle().fill(Ink.line).frame(height: 1)
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    (Text("Whole cleanup: ").foregroundStyle(Ink.text)
                        + Text(ByteFormat.string(model.selectedBytes)).fontWeight(.medium).foregroundStyle(Ink.text)
                        + Text(" across \(panes) pane\(panes == 1 ? "" : "s")").foregroundStyle(Ink.text))
                        .font(.system(size: 14))
                    Text(model.cleanMode == .trash ? "Goes to Trash first. Undo is one click, in History." : "Deleting permanently. Change this in Settings.")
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

private struct FindingRow: View {
    @Environment(AppModel.self) private var model
    let finding: Finding

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Toggle(finding.name, isOn: Binding(get: { model.isSelected(finding.id) }, set: { model.setSelected(finding.id, $0) }))
                .toggleStyle(DarkCheckboxStyle())
            VStack(alignment: .leading, spacing: 4) {
                Text(finding.name).font(.system(size: 15, weight: .medium)).foregroundStyle(Ink.text).lineLimit(1)
                Text(detailLine).font(.mono(12, weight: .regular)).foregroundStyle(Ink.faint).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 8)
            Text(finding.lastUsed.map { $0.formatted(.relative(presentation: .named)) } ?? "–")
                .font(.system(size: 13)).foregroundStyle(Ink.muted)
                .frame(width: 110, alignment: .leading)
            Text(ByteFormat.string(finding.bytes))
                .font(.system(size: 15, weight: .medium)).monospacedDigit().foregroundStyle(Ink.text)
                .frame(width: 90, alignment: .trailing)
            Text(finding.risk.verdict)
                .font(.system(size: 12)).foregroundStyle(finding.risk.verdictColor)
                .frame(width: 110, alignment: .trailing)
        }
        .padding(.vertical, 13)
        .padding(.horizontal, 2)
        .opacity(model.isEnabled(finding.ruleID) ? 1 : 0.45)
        .contentShape(Rectangle())
        .help(finding.url.path)
        .contextMenu {
            Button("Reveal in Finder") { model.reveal(finding) }
            Button("Copy Path") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(finding.url.path, forType: .string)
            }
            Divider()
            Button("Exclude from Future Scans") { model.exclude(finding) }
        }
    }

    private var detailLine: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let path = finding.url.path.hasPrefix(home) ? "~" + finding.url.path.dropFirst(home.count) : finding.url.path
        return finding.detail.isEmpty ? path : "\(path) · \(finding.detail)"
    }
}

private struct PaneRail: View {
    @Environment(AppModel.self) private var model
    let selected: JunkCategory

    var body: some View {
        GeometryReader { geo in
            let heights = PaneLayout.heights(weights: JunkCategory.allCases.map { model.bytes(in: $0) }, total: geo.size.height, spacing: 1)
            VStack(spacing: 1) {
                ForEach(Array(zip(JunkCategory.allCases, heights)), id: \.0) { category, height in
                    railCell(category, tall: height >= 80)
                        .frame(height: height)
                }
            }
        }
        .background(Ink.muntin)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Ink.muntin, lineWidth: 1))
    }

    private func railCell(_ category: JunkCategory, tall: Bool) -> some View {
        let isSelected = category == selected
        let bytes = model.bytes(in: category)
        let index = String(format: "%02d", (JunkCategory.allCases.firstIndex(of: category) ?? 0) + 1)
        return Button { model.selectedCategory = category } label: {
            Group {
                if tall {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack { Eyebrow(text: category.title, color: isSelected ? Ink.text : Ink.muted); Spacer(); Text(index).font(.mono(11, weight: .regular)).foregroundStyle(Ink.faint) }
                        Spacer(minLength: 6)
                        Amount(bytes: bytes, size: 30, color: bytes == 0 ? Ink.faint : Ink.text)
                    }
                } else {
                    HStack {
                        Eyebrow(text: category.title, color: isSelected ? Ink.text : Ink.muted)
                        Spacer()
                        if bytes == 0 {
                            Text("none").font(.system(size: 12)).foregroundStyle(Ink.faint)
                        } else {
                            Amount(bytes: bytes, size: 15, color: model.safeBytes(in: category) == 0 ? Ink.textSoft : Ink.text)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, tall ? 14 : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(isSelected ? Ink.paneRaised : (bytes == 0 ? Ink.paneDim : Ink.pane))
            .overlay(alignment: .leading) {
                if isSelected { Rectangle().fill(Ink.mint).frame(width: 2) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
