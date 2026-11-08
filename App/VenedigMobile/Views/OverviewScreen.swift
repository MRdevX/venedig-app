import SwiftUI
import VenedigModel

struct OverviewScreen: View {
    @Environment(RemoteModel.self) private var model
    @State private var confirming = false

    var body: some View {
        PaneScreen(mode: .overview, caption: model.hasScanned ? "Six panes · tap one to open it" : "Panes fill in as the scan runs") {
            VStack(alignment: .leading, spacing: 0) {
                Eyebrow(text: eyebrow, color: model.status.phase == .scanning ? Ink.mint : Ink.muted)
                Group {
                    if model.hasScanned || model.status.phase == .scanning {
                        HeroAmount(bytes: model.totalBytes)
                    } else {
                        Text("Ready").font(.display(76)).tracking(-3.5).foregroundStyle(Ink.faintest)
                    }
                }
                .padding(.top, 18)
                Sentence(text: sentence).padding(.top, 14)

                if model.hasScanned || model.status.phase == .scanning {
                    VStack(alignment: .leading, spacing: 12) {
                        LedgerRow(mark: .mint, label: "Safe to remove", value: ByteFormat.string(model.safeBytes))
                        LedgerRow(mark: .gold, label: "Needs your look first", value: ByteFormat.string(model.reviewBytes))
                    }
                    .padding(.top, 24)
                }

                actions.padding(.top, 28)
                MacDiskBar().padding(.top, 28)
            }
        }
        .sheet(isPresented: $confirming) { CleanConfirmSheet() }
    }

    private var eyebrow: String {
        if model.status.phase == .scanning { return "Scanning · \(model.status.rulesDone) of \(model.status.ruleTotal) checks" }
        guard let last = model.status.lastScan else { return "\(model.macName) · not scanned yet" }
        return "\(model.macName) · scanned \(last.formatted(.relative(presentation: .named)))"
    }

    private var sentence: String {
        if model.status.phase == .scanning { return "found so far. Each pane fills in as its checks finish." }
        if !model.hasScanned { return "Venedig looks where junk collects on the Mac and sorts what it finds into seven panes." }
        if model.totalBytes == 0 { return "Nothing to clean. This Mac is tidy." }
        if model.safeBytes >= model.reviewBytes { return "of junk is sitting on the Mac. Most of it is copies its apps can fetch again." }
        return "of junk is sitting on the Mac. Most of it needs a quick decision from you."
    }

    @ViewBuilder
    private var actions: some View {
        if model.status.phase == .scanning {
            Button("Stop scan") { model.cancelScan() }.buttonStyle(GhostButtonStyle())
        } else if !model.hasScanned {
            Button("Scan the Mac") { model.scan() }.buttonStyle(PrimaryButtonStyle())
        } else {
            Button("Clean \(ByteFormat.string(model.selectedBytes))") { confirming = true }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!model.canClean)
                .opacity(model.canClean ? 1 : 0.4)
            if let target = model.largestCategory {
                Button("Choose what to clean instead") { model.openPane(target) }
                    .buttonStyle(TextLinkButtonStyle())
                    .frame(maxWidth: .infinity)
                    .padding(.top, 14)
            }
        }
    }
}
