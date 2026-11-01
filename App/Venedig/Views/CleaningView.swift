import SwiftUI
import VenedigCore
import VenedigModel

struct CleaningView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(alignment: .top, spacing: 40) {
            summary.frame(width: 372)
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Eyebrow(text: "Six panes · clearing smallest first")
                    Spacer()
                    Text("So you see progress early").font(.system(size: 12)).foregroundStyle(Ink.faint)
                }
                .padding(.horizontal, 2)
                PaneWindow(mode: .cleaning)
            }
        }
    }

    private var paneNumber: Int { min(model.cleanTargetCategories.count, model.finishedCategories.count + 1) }
    private var verb: String { model.cleanMode == .trash ? "moved to Trash" : "deleted" }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Circle().fill(Ink.mint).frame(width: 7, height: 7)
                Eyebrow(text: "Cleaning · pane \(paneNumber) of \(model.cleanTargetCategories.count)", color: Ink.mint)
            }
            Amount(bytes: model.cleanFreedBytes, size: 132).padding(.top, 26)
            Text("\(verb) so far. \(ByteFormat.string(max(0, model.cleanTargetBytes - model.cleanFreedBytes))) to go.")
                .font(.system(size: 19)).lineSpacing(5)
                .foregroundStyle(Ink.textSoft)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 330, alignment: .leading)
                .padding(.top, 20)

            SplitBar(segments: [.init(fraction: model.cleanTargetBytes > 0 ? Double(model.cleanFreedBytes) / Double(model.cleanTargetBytes) : 0, color: Ink.mint)])
                .padding(.top, 30)
            HStack {
                Text(model.cleanCurrent.map { "Now: \($0.name)" } ?? "Starting")
                    .lineLimit(1)
                Spacer()
                Text("\(model.cleanDone) of \(model.cleanTotal) items").monospacedDigit()
            }
            .font(.system(size: 13)).foregroundStyle(Ink.muted)
            .padding(.top, 10)

            if !model.recentlyCleaned.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Eyebrow(text: "Just moved", color: Ink.faint)
                    ForEach(model.recentlyCleaned, id: \.finding.id) { r in
                        HStack(alignment: .firstTextBaseline, spacing: 0) {
                            Text(r.finding.name).lineLimit(1)
                            Rectangle().fill(.clear).frame(height: 1)
                                .overlay(alignment: .bottom) { DottedLine().stroke(Ink.faintest, style: StrokeStyle(lineWidth: 1, dash: [1, 3])) }
                                .padding(.horizontal, 10)
                                .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 3 }
                            Text(ByteFormat.string(r.finding.bytes)).monospacedDigit()
                        }
                        .font(.system(size: 14)).foregroundStyle(Ink.textSoft)
                    }
                }
                .padding(.top, 30)
            }

            Button {
                model.cancelClean()
            } label: {
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 1.5).fill(Ink.text).frame(width: 10, height: 10)
                    Text("Stop after this item")
                }
            }
            .buttonStyle(GhostButtonStyle())
            .padding(.top, 34)

            Spacer(minLength: 20)
            Text(model.cleanMode == .trash ? "What is already in Trash stays there. Undo puts it back." : "What is already deleted cannot come back.")
                .font(.system(size: 12)).foregroundStyle(Ink.faint)
        }
    }
}
