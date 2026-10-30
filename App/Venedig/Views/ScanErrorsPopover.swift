import SwiftUI
import VenedigCore

struct ScanErrorsPopover: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(model.errors.count) rule\(model.errors.count == 1 ? "" : "s") could not run")
                .font(.headline)
            ForEach(model.errors, id: \.ruleID) { e in
                VStack(alignment: .leading, spacing: 2) {
                    Text(RuleCatalog.rule(e.ruleID)?.name ?? e.ruleID.rawValue)
                        .font(.subheadline.weight(.medium))
                    Text(e.message)
                        .font(.caption).foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if model.errorsSuggestFullDiskAccess {
                Divider()
                Label("Some locations need Full Disk Access", systemImage: "lock.shield")
                    .font(.callout)
                Button("Open System Settings") { model.openFullDiskAccessSettings() }
            }
        }
        .padding(16)
        .frame(width: 380)
    }
}
