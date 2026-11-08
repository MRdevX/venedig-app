import SwiftUI
import VenedigCore
import VenedigModel

enum SidebarItem: Hashable {
    case overview
    case pane(JunkCategory)
}

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @State private var showErrors = false

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            Sidebar()
                .navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 280)
        } detail: {
            detail
                .toolbar { toolbar }
                .navigationTitle(title)
        }
        .tint(Ink.mint)
        .onExitCommand { if model.selectedCategory != nil { model.selectedCategory = nil } }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in model.refreshStatus() }
        .sheet(isPresented: $model.showFDASheet) { FullDiskAccessSheet() }
        .sheet(isPresented: $model.showCleanSheet) { CleanSheet() }
        .sheet(isPresented: $model.showUndo) { UndoView() }
        .alert(model.alert?.title ?? "", isPresented: Binding(get: { model.alert != nil }, set: { if !$0 { model.alert = nil } }), presenting: model.alert) { _ in
            Button("OK") {}
        } message: { a in
            Text(a.message)
        }
    }

    private var detail: some View {
        Group {
            switch model.screen {
            case .overview: OverviewView()
            case .choose(let category): ChooseView(category: category)
            case .cleaning: CleaningView()
            case .done(let report): DoneView(report: report)
            }
        }
        .padding(.top, 12)
        .padding(.horizontal, 32)
        .padding(.bottom, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeInOut(duration: 0.2), value: screenKey)
        .safeAreaBar(edge: .top) { NoticeCapsule() }
        .background { BehindWindowBlur().ignoresSafeArea() }
    }

    private var title: String {
        switch model.screen {
        case .overview: "Venedig"
        case .choose(let c): c.title
        case .cleaning: "Cleaning"
        case .done: "Done"
        }
    }

    private var screenKey: String {
        switch model.screen {
        case .overview: "overview"
        case .choose(let c): "choose-\(c.rawValue)"
        case .cleaning: "cleaning"
        case .done: "done"
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            if model.phase == .scanning {
                Button("Stop Scan", systemImage: "stop.fill") { model.cancelScan() }
            } else if model.hasScanned {
                Button("Scan Again", systemImage: "arrow.clockwise") { model.scan() }
                    .disabled(model.phase != .idle)
            }
            Button("History", systemImage: "clock.arrow.circlepath") { model.showUndo = true }
        }
        if !model.errors.isEmpty || model.fdaStatus == .denied {
            ToolbarSpacer(.fixed, placement: .primaryAction)
            ToolbarItemGroup(placement: .primaryAction) {
                if !model.errors.isEmpty {
                    Button {
                        showErrors = true
                    } label: {
                        Label(counted(model.errors.count, "check") + " failed", systemImage: "exclamationmark.triangle")
                            .labelStyle(.titleAndIcon)
                    }
                    .foregroundStyle(Ink.gold)
                    .popover(isPresented: $showErrors) { ScanErrorsPopover() }
                }
                if model.fdaStatus == .denied {
                    Button {
                        model.showFDASheet = true
                    } label: {
                        Label("Full Disk Access off", systemImage: "lock.shield")
                            .labelStyle(.titleAndIcon)
                    }
                    .foregroundStyle(Ink.gold)
                }
            }
        }
    }
}

private struct Sidebar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List(selection: selection) {
            Label {
                Text("Overview")
            } icon: {
                Image(systemName: "square.grid.2x2.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 20, height: 20)
                    .background(Ink.mint.gradient, in: RoundedRectangle(cornerRadius: 5.2, style: .continuous))
            }
            .tag(SidebarItem.overview)
            Section("Panes") {
                ForEach(JunkCategory.allCases) { category in
                    row(category).tag(SidebarItem.pane(category))
                }
            }
        }
        .disabled(model.phase == .cleaning)
    }

    private var selection: Binding<SidebarItem?> {
        Binding(
            get: { model.selectedCategory.map(SidebarItem.pane) ?? .overview },
            set: { item in
                switch item {
                case .pane(let category): model.openPane(category)
                case .overview, nil:
                    model.dismissDone()
                    model.selectedCategory = nil
                }
            }
        )
    }

    private func row(_ category: JunkCategory) -> some View {
        let bytes = model.bytes(in: category)
        let safe = model.safeBytes(in: category)
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Label {
                    Text(category.title)
                } icon: {
                    CategoryIcon(category: category)
                }
                Spacer(minLength: 6)
                if model.isCategoryScanning(category), model.phase == .scanning {
                    ProgressView().controlSize(.mini)
                } else if bytes > 0 {
                    Text(ByteFormat.string(bytes)).monospacedDigit().foregroundStyle(.secondary)
                }
            }
            if bytes > 0 {
                SplitBar(segments: [
                    .init(fraction: Double(safe) / Double(bytes), color: Ink.mint),
                    .init(fraction: Double(bytes - safe) / Double(bytes), color: Ink.gold),
                ], height: 3)
                .padding(.leading, 28)
            }
        }
        .padding(.vertical, 2)
    }
}

private struct NoticeCapsule: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let notice = model.notice {
            Text(notice)
                .font(.system(size: 13, weight: .medium))
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .glassEffect(.regular, in: Capsule())
                .padding(.top, 6)
                .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}


private struct BehindWindowBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
