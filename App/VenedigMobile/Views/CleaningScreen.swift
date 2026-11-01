import SwiftUI
import VenedigModel

struct CleaningScreen: View {
    @Environment(RemoteModel.self) private var model

    private var paneNumber: Int { min(model.cleanTargetPanes, model.cleanFinishedPanes + 1) }
    private var verb: String { model.status.cleanMode == .trash ? "moved to Trash" : "deleted" }
    private var progress: Double {
        model.status.cleanTargetBytes > 0 ? Double(model.cleanFreedBytes) / Double(model.status.cleanTargetBytes) : 0
    }

    var body: some View {
        PaneScreen(mode: .cleaning, caption: "Six panes · clearing smallest first") {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Circle().fill(Ink.mint).frame(width: 7, height: 7)
                    Eyebrow(text: "Cleaning · pane \(paneNumber) of \(model.cleanTargetPanes)", color: Ink.mint)
                }
                HeroAmount(bytes: model.cleanFreedBytes).padding(.top, 18)
                Sentence(text: "\(verb) so far. \(ByteFormat.string(max(0, model.status.cleanTargetBytes - model.cleanFreedBytes))) to go.")
                    .padding(.top, 14)

                SplitBar(segments: [.init(fraction: progress, color: Ink.mint)]).padding(.top, 24)
                HStack {
                    Text(model.status.cleanCurrentItem.map { "Now: \($0)" } ?? "Starting").lineLimit(1)
                    Spacer()
                    Text("\(model.status.cleanDone) of \(model.status.cleanTotal) items").monospacedDigit()
                }
                .font(.system(size: 13)).foregroundStyle(Ink.muted)
                .padding(.top, 10)

                if !model.status.recentlyCleaned.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Eyebrow(text: "Just moved", color: Ink.faint)
                        ForEach(Array(model.status.recentlyCleaned.enumerated()), id: \.offset) { _, item in
                            LedgerRow(mark: .mint, label: item.name, value: ByteFormat.string(item.bytes))
                        }
                    }
                    .padding(.top, 24)
                }

                Button { model.cancelClean() } label: {
                    HStack(spacing: 10) {
                        RoundedRectangle(cornerRadius: 1.5).fill(Ink.text).frame(width: 10, height: 10)
                        Text("Stop after this item")
                    }
                }
                .buttonStyle(GhostButtonStyle())
                .padding(.top, 28)
            }
        }
    }
}
