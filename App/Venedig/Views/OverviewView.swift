import SwiftUI
import VenedigCore
import VenedigModel

struct OverviewView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(alignment: .top, spacing: 40) {
            summary.frame(width: 372)
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Eyebrow(text: "Six panes · sized by what they hold")
                    Spacer()
                    Text(model.hasScanned ? "Click a pane to open it" : "Panes fill in as the scan runs")
                        .font(.system(size: 12)).foregroundStyle(Ink.faint)
                }
                .padding(.horizontal, 2)
                PaneWindow(mode: .overview)
            }
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 0) {
            Eyebrow(text: eyebrow, color: model.phase == .scanning ? Ink.mint : Ink.muted)
            Group {
                if model.hasScanned || model.phase == .scanning {
                    Amount(bytes: model.totalBytes, size: 132)
                } else {
                    Text("Ready")
                        .font(.display(132)).tracking(-6.6)
                        .foregroundStyle(Ink.faintest)
                }
            }
            .padding(.top, 26)
            Text(sentence)
                .font(.system(size: 19))
                .lineSpacing(5)
                .foregroundStyle(Ink.textSoft)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 330, alignment: .leading)
                .padding(.top, 20)

            if model.hasScanned || model.phase == .scanning {
                VStack(alignment: .leading, spacing: 12) {
                    LedgerRow(mark: .mint, label: "Safe to remove", value: ByteFormat.string(model.safeBytes(in: nil)))
                    LedgerRow(mark: .gold, label: "Needs your look first", value: ByteFormat.string(model.reviewBytes(in: nil)))
                    if !model.errors.isEmpty {
                        LedgerRow(mark: .hollow, label: "Checks that could not run", value: "\(model.errors.count)", dimmed: true)
                    }
                }
                .padding(.top, 30)
            }

            GlassEffectContainer(spacing: 10) { VStack(spacing: 0) { actions } }.padding(.top, 34)
            Spacer(minLength: 20)
            DiskFooter()
        }
    }

    private var eyebrow: String {
        switch model.phase {
        case .scanning: "Scanning · \(model.rulesDone) of \(model.ruleTotal) checks"
        default:
            if model.scanWasStopped {
                "\(model.volumeName) · stopped after \(model.rulesDone) of \(model.ruleTotal) checks"
            } else if let last = model.lastScan {
                "\(model.volumeName) · scanned \(last.formatted(.relative(presentation: .named)))"
            } else {
                "\(model.volumeName) · not scanned yet"
            }
        }
    }

    private var sentence: String {
        if model.phase == .scanning { return "found so far. Each pane fills in as its checks finish." }
        if !model.hasScanned { return "Venedig looks where junk collects on a Mac and sorts what it finds into six panes." }
        if model.scanWasStopped { return "found before the scan was stopped. Scan again to check the rest." }
        if model.totalBytes == 0 { return "Nothing to clean. This Mac is tidy." }
        if model.safeBytes(in: nil) >= model.reviewBytes(in: nil) {
            return "of junk is sitting on this Mac. Most of it is copies your apps can fetch again."
        }
        return "of junk is sitting on this Mac. Most of it needs a quick decision from you."
    }

    @ViewBuilder
    private var actions: some View {
        switch model.phase {
        case .scanning:
            Button("Stop scan") { model.cancelScan() }.buttonStyle(GhostButtonStyle())
        default:
            if !model.hasScanned {
                Button("Scan this Mac") { model.scan() }.buttonStyle(PrimaryButtonStyle())
            } else {
                Button(model.selectionIsAllSafe ? "Clean \(ByteFormat.string(model.selectedBytes)) safely" : "Clean \(ByteFormat.string(model.selectedBytes))") { model.cleanNow() }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(!model.canClean)
                    .opacity(model.canClean ? 1 : 0.4)
                if let target = model.largestCategory {
                    Button("Choose what to clean instead") { model.selectedCategory = target }
                        .buttonStyle(TextLinkButtonStyle())
                        .frame(maxWidth: .infinity)
                        .padding(.top, 14)
                }
            }
        }
    }
}

struct DiskFooter: View {
    @Environment(AppModel.self) private var model
    var afterCleanup: Int64 = 0

    var body: some View {
        if let v = model.volume {
            let total = Double(v.totalBytes)
            let safe = model.safeBytes(in: nil)
            let review = model.reviewBytes(in: nil)
            let available = v.availableBytes + afterCleanup
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Eyebrow(text: afterCleanup > 0 ? "Disk after emptying Trash" : "Disk")
                    Spacer()
                    Eyebrow(text: "\(ByteFormat.string(available)) free of \(ByteFormat.string(v.totalBytes))")
                }
                SplitBar(segments: [
                    .init(fraction: Double(max(0, v.usedBytes - safe - review - afterCleanup)) / total, color: Ink.used),
                    .init(fraction: Double(safe) / total, color: Ink.mint),
                    .init(fraction: Double(review) / total, color: Ink.gold),
                ])
                Text(afterCleanup > 0
                     ? "Was \(ByteFormat.string(v.availableBytes)) free before this cleanup."
                     : model.cleanMode == .trash ? "Everything goes to Trash first. Undo is one click, in History." : "Deleting permanently. Change this in Settings.")
                    .font(.system(size: 12)).foregroundStyle(Ink.faint)
            }
        }
    }
}
