import SwiftUI
import VenedigModel
import VenedigRemote

struct DoneScreen: View {
    @Environment(RemoteModel.self) private var model
    let summary: RemoteCleanSummary
    @State private var confirmEmptyTrash = false

    private var keptBytes: Int64 { summary.skipped.reduce(0) { $0 + $1.bytes } }

    var body: some View {
        PaneScreen(mode: .done, caption: "Six panes · sized as before the cleanup") {
            VStack(alignment: .leading, spacing: 0) {
                Eyebrow(text: "Done · \(counted(summary.removedCount, "item")) removed")
                HeroAmount(bytes: summary.freedBytes).padding(.top, 18)
                Sentence(text: sentence).padding(.top, 14)

                VStack(alignment: .leading, spacing: 12) {
                    LedgerRow(mark: .mint, label: summary.trashedBytes > 0 ? "Moved to Trash" : "Deleted", value: ByteFormat.string(summary.freedBytes))
                    if !summary.skipped.isEmpty {
                        LedgerRow(mark: .hollow, label: "Kept back, \(counted(summary.skipped.count, "item"))", value: ByteFormat.string(keptBytes), dimmed: true)
                    }
                    if !summary.failed.isEmpty {
                        LedgerRow(mark: .gold, label: "Could not remove", value: counted(summary.failed.count, "item"))
                    }
                    LedgerRow(mark: .gold, label: "Still needs your look", value: ByteFormat.string(model.totalBytes))
                }
                .padding(.top, 24)

                ForEach(Array((summary.skipped + summary.failed).enumerated()), id: \.offset) { _, problem in
                    Text("\(problem.name): \(problem.reason)")
                        .font(.system(size: 12)).foregroundStyle(Ink.faint)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 8)
                }

                actions.padding(.top, 28)
                MacDiskBar(afterCleanup: summary.trashedBytes).padding(.top, 28)
            }
        }
        .confirmationDialog("Empty the Mac's Trash?", isPresented: $confirmEmptyTrash, titleVisibility: .visible) {
            Button("Empty Trash", role: .destructive) { model.emptyTrash() }
        } message: {
            Text("This removes everything in the Mac's Trash, not only what Venedig moved there. It cannot be undone.")
        }
    }

    private var sentence: String {
        if summary.trashedBytes > 0 { return "moved to the Mac's Trash. The space is free the moment the Trash is emptied." }
        if summary.freedBytes > 0 { return "deleted. The space is free right now." }
        return "Nothing could be removed this time. The panes show what was kept and why."
    }

    @ViewBuilder
    private var actions: some View {
        if model.totalBytes > 0, let target = model.largestCategory {
            Button("Look at the remaining \(ByteFormat.string(model.totalBytes))") { model.openPane(target) }
                .buttonStyle(PrimaryButtonStyle())
        } else {
            Button("Back to overview") { model.dismissDone() }.buttonStyle(PrimaryButtonStyle())
        }
        if summary.trashedBytes > 0 {
            Button("Empty Trash on the Mac") { confirmEmptyTrash = true }
                .buttonStyle(GhostButtonStyle())
                .padding(.top, 10)
        }
    }
}
