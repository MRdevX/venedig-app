import SwiftUI
import VenedigModel

struct MacView: View {
    @Environment(RemoteModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            header
            if !isConnected {
                banner("Lost the Mac. Reconnecting…", color: Ink.gold)
            } else if model.status.fullDiskAccessMissing {
                banner("Full Disk Access is off on the Mac, so some checks cannot look everywhere.", color: Ink.gold)
            }
            Group {
                switch model.screen {
                case .overview: OverviewScreen()
                case .choose(let category): ChooseScreen(category: category)
                case .cleaning: CleaningScreen()
                case .done(let summary): DoneScreen(summary: summary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .disabled(!isConnected)
            .opacity(isConnected ? 1 : 0.5)
        }
    }

    private var isConnected: Bool {
        if case .connected = model.link { true } else { false }
    }

    private var header: some View {
        HStack(spacing: 0) {
            if case .choose = model.screen {
                Button { model.selectedCategory = nil } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold))
                        Text("Overview")
                    }
                }
                .buttonStyle(HeaderButtonStyle())
            } else {
                Button { model.disconnect() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "desktopcomputer").font(.system(size: 12))
                        Text(model.macName).lineLimit(1)
                    }
                }
                .buttonStyle(HeaderButtonStyle())
            }
            Spacer()
            if model.status.failedChecks > 0 {
                Text("\(model.status.failedChecks) check\(model.status.failedChecks == 1 ? "" : "s") failed")
                    .font(.mono(12)).foregroundStyle(Ink.gold)
                    .padding(.horizontal, 10)
            }
            Button("Scan again") { model.scan() }
                .buttonStyle(HeaderButtonStyle())
                .disabled(model.status.phase != .idle || !isConnected)
                .opacity(model.status.phase == .idle ? 1 : 0.4)
        }
        .padding(.horizontal, 10)
        .frame(height: 48)
    }

    private func banner(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(Ink.paneDim)
    }
}

struct PaneScreen<Summary: View>: View {
    @Environment(RemoteModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    let mode: PaneMode
    let caption: String
    @ViewBuilder let summary: Summary

    private static var compactPanesHeight: CGFloat { 640 }

    var body: some View {
        if sizeClass == .compact {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    summary
                    VStack(alignment: .leading, spacing: 12) {
                        Eyebrow(text: caption)
                        panes(.heroAbove).frame(height: Self.compactPanesHeight)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
        } else {
            HStack(alignment: .top, spacing: 32) {
                ScrollView { summary }.frame(width: 340)
                VStack(alignment: .leading, spacing: 12) {
                    Eyebrow(text: caption)
                    panes(.heroBeside)
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
    }

    private func panes(_ arrangement: PaneArrangement) -> some View {
        PaneLayout(
            mode: mode,
            arrangement: arrangement,
            panes: model.status.panes,
            hasScanned: model.hasScanned,
            lastCleanKeptItems: model.status.lastClean?.skipped.isEmpty == false,
            open: model.openPane
        )
    }
}

struct HeroAmount: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    let bytes: Int64
    var color: Color = Ink.text

    var body: some View {
        Amount(bytes: bytes, size: sizeClass == .compact ? 76 : 104, color: color)
    }
}

struct Sentence: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 17))
            .lineSpacing(4)
            .foregroundStyle(Ink.textSoft)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct MacDiskBar: View {
    @Environment(RemoteModel.self) private var model
    var afterCleanup: Int64 = 0

    var body: some View {
        if let total = model.status.diskTotalBytes, let availableNow = model.status.diskAvailableBytes {
            let available = availableNow + afterCleanup
            let used = total - availableNow
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Eyebrow(text: afterCleanup > 0 ? "Disk after emptying Trash" : "Mac disk")
                    Spacer()
                    Eyebrow(text: "\(ByteFormat.string(available)) free")
                }
                SplitBar(segments: [
                    .init(fraction: Double(max(0, used - model.safeBytes - model.reviewBytes - afterCleanup)) / Double(total), color: Ink.used),
                    .init(fraction: Double(model.safeBytes) / Double(total), color: Ink.mint),
                    .init(fraction: Double(model.reviewBytes) / Double(total), color: Ink.gold),
                ])
                Text(model.status.cleanMode == .trash ? "Everything goes to the Mac's Trash first." : "The Mac is set to delete permanently.")
                    .font(.system(size: 12)).foregroundStyle(Ink.faint)
            }
        }
    }
}
