import SwiftUI
import VenedigCore
import VenedigModel

struct DoneView: View {
    @Environment(AppModel.self) private var model
    let report: CleanReport
    @State private var confirmEmptyTrash = false

    var body: some View {
        HStack(alignment: .top, spacing: 40) {
            summary.frame(width: 372)
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Eyebrow(text: "Six panes · \(clearedPanes) now clear")
                    Spacer()
                    Text("Panes keep their size so you can compare with before").font(.system(size: 12)).foregroundStyle(Ink.faint)
                }
                .padding(.horizontal, 2)
                PaneWindow(mode: .done)
            }
        }
        .confirmationDialog("Empty the Trash?", isPresented: $confirmEmptyTrash) {
            Button("Empty Trash", role: .destructive) { model.emptyTrash() }
        } message: {
            Text("This removes everything in the Trash, not only what Venedig moved there. It cannot be undone.")
        }
    }

    private var clearedPanes: Int {
        JunkCategory.allCases.filter { c in model.bytes(in: c) == 0 && report.items.contains { $0.finding.category == c && $0.freedBytes > 0 } }.count
    }
    private var skippedBytes: Int64 { report.skipped.reduce(0) { $0 + $1.finding.bytes } }
    private var remaining: Int64 { model.totalBytes }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 0) {
            Eyebrow(text: "Done · \(report.items.count - report.skipped.count - report.failed.count) items")
            Amount(bytes: report.freedBytes, size: 132).padding(.top, 26)
            Text(sentence)
                .font(.system(size: 19)).lineSpacing(5)
                .foregroundStyle(Ink.textSoft)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 330, alignment: .leading)
                .padding(.top, 20)

            VStack(alignment: .leading, spacing: 12) {
                LedgerRow(mark: .mint, label: report.trashedBytes > 0 ? "Moved to Trash" : "Deleted", value: ByteFormat.string(report.freedBytes))
                if !report.skipped.isEmpty {
                    LedgerRow(mark: .hollow, label: "Kept, \(report.skipped.count) in use", value: ByteFormat.string(skippedBytes), dimmed: true)
                }
                if !report.failed.isEmpty {
                    LedgerRow(mark: .gold, label: "Could not remove", value: "\(report.failed.count)")
                }
                LedgerRow(mark: .gold, label: "Still needs your look", value: ByteFormat.string(remaining))
            }
            .padding(.top, 30)

            actions.padding(.top, 34)
            Spacer(minLength: 20)
            DiskFooter(afterCleanup: report.trashedBytes)
        }
    }

    private var sentence: String {
        if report.trashedBytes > 0 { return "moved to Trash. The space is yours the moment you empty it." }
        if report.freedBytes > 0 { return "deleted. The space is free right now." }
        return "Nothing could be removed this time. The panes show what was kept and why."
    }

    @ViewBuilder
    private var actions: some View {
        if remaining > 0, let target = model.largestCategory {
            Button("Look at the remaining \(ByteFormat.string(remaining))") { model.dismissDone(); model.selectedCategory = target }
                .buttonStyle(PrimaryButtonStyle())
        } else {
            Button("Back to overview") { model.dismissDone() }.buttonStyle(PrimaryButtonStyle())
        }
        if report.trashedBytes > 0 {
            Button("Empty Trash now") { confirmEmptyTrash = true }
                .buttonStyle(GhostButtonStyle())
                .padding(.top, 10)
            Button("Undo this cleanup") { model.undoLastClean() }
                .buttonStyle(TextLinkButtonStyle())
                .frame(maxWidth: .infinity)
                .padding(.top, 14)
        }
    }
}
