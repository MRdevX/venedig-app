import SwiftUI
import VenedigModel

struct ChooseScreen: View {
    @Environment(RemoteModel.self) private var model
    let category: JunkCategory
    @State private var confirming = false
    @State private var order = FindingOrder.largestFirst

    private var rows: [Finding] { model.visibleFindings(in: category).sorted(using: order) }
    private var index: String { String(format: "%02d", (JunkCategory.allCases.firstIndex(of: category) ?? 0) + 1) }

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Eyebrow(text: "\(index) · \(category.title)")
                    HStack(alignment: .firstTextBaseline) {
                        Text(category.title).font(.system(size: 28, weight: .medium)).tracking(-0.8)
                        Spacer()
                        Amount(bytes: model.pane(category).bytes, size: 32)
                    }
                    .padding(.top, 10)
                    Text(category.summary + " Ticked items are part of the cleanup.")
                        .font(.system(size: 14)).lineSpacing(4)
                        .foregroundStyle(Ink.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 8)

                    HStack(spacing: 18) {
                        Button("Tick all") { model.apply(.all, in: category) }
                        Button("Invert") { model.apply(.invert, in: category) }
                        Button("Untick all") { model.apply(.none, in: category) }
                        Spacer()
                        sortMenu
                    }
                    .buttonStyle(TextLinkButtonStyle())
                    .padding(.top, 18)

                    TextField("Search", text: $model.searchText)
                        .font(.system(size: 15))
                        .padding(.vertical, 10)
                        .padding(.horizontal, 12)
                        .background(RoundedRectangle(cornerRadius: 8).stroke(Ink.line, lineWidth: 1))
                        .padding(.top, 16)

                    Rectangle().fill(Ink.line).frame(height: 1).padding(.top, 16)
                    if rows.isEmpty {
                        Text(model.searchText.isEmpty ? "Nothing found in this pane" : "No item matches the search")
                            .font(.system(size: 15, weight: .medium)).foregroundStyle(Ink.muted)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 48)
                    } else {
                        LazyVStack(spacing: 0) {
                            ForEach(rows) { f in
                                MobileFindingRow(finding: f)
                                Rectangle().fill(Ink.line).frame(height: 1)
                            }
                        }
                    }
                }
                .frame(maxWidth: 720, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
            }
            footer
        }
        .sheet(isPresented: $confirming) { CleanConfirmSheet() }
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sort by", selection: Binding(get: { order.key }, set: { order = FindingOrder($0) })) {
                ForEach(FindingOrder.Key.allCases) { key in
                    Text(key.title).tag(key)
                }
            }
            Button(order.order == .forward ? "Reverse order" : "Default order") {
                order.order = order.order == .forward ? .reverse : .forward
            }
        } label: {
            Label(order.key.title, systemImage: "arrow.up.arrow.down")
        }
    }

    private var footer: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Ink.line).frame(height: 1)
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Whole cleanup: \(ByteFormat.string(model.selectedBytes))").font(.system(size: 14, weight: .medium))
                    Text("\(ByteFormat.string(model.selectedBytes(in: category))) from this pane").font(.system(size: 12)).foregroundStyle(Ink.faint)
                }
                Spacer()
                Button("Clean") { confirming = true }
                    .buttonStyle(PrimaryButtonStyle())
                    .frame(width: 130)
                    .disabled(!model.canClean)
                    .opacity(model.canClean ? 1 : 0.4)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .background(.background)
    }
}

private struct MobileFindingRow: View {
    @Environment(RemoteModel.self) private var model
    let finding: Finding

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Toggle(finding.name, isOn: Binding(get: { model.selection.contains(finding.id) }, set: { model.setSelected(finding.id, $0) }))
                .toggleStyle(DarkCheckboxStyle())
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(finding.name).font(.system(size: 15, weight: .medium)).lineLimit(1)
                    Spacer(minLength: 8)
                    Text(ByteFormat.string(finding.bytes)).font(.system(size: 15, weight: .medium)).monospacedDigit()
                }
                Text(detailLine).font(.mono(11, weight: .regular)).foregroundStyle(Ink.faint).lineLimit(2).truncationMode(.middle)
                HStack {
                    Text(finding.lastUsed.map { "Used \($0.formatted(.relative(presentation: .named)))" } ?? "Never used")
                        .foregroundStyle(Ink.muted)
                    Spacer()
                    Text(finding.risk.verdict).foregroundStyle(finding.risk.verdictColor)
                }
                .font(.system(size: 12))
            }
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .onTapGesture { model.setSelected(finding.id, !model.selection.contains(finding.id)) }
    }

    private var detailLine: String {
        let path = finding.url.path.replacing(/^\/Users\/[^\/]+/, with: "~")
        return finding.detail.isEmpty ? path : "\(path) · \(finding.detail)"
    }
}
