import SwiftUI
import VenedigCore

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @State private var showErrors = false

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 220, ideal: 250)
        } detail: {
            FindingsView(category: model.selectedCategory)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { BottomBar() }
        .toolbar {
            if model.phase == .scanning {
                ToolbarItem(placement: .status) {
                    ProgressView(value: Double(model.rulesDone), total: Double(max(1, model.ruleTotal)))
                        .progressViewStyle(.linear)
                        .frame(width: 120)
                        .help("\(model.rulesDone) of \(model.ruleTotal) rules done")
                }
            }
            ToolbarItemGroup(placement: .primaryAction) {
                if !model.errors.isEmpty {
                    Button { showErrors = true } label: {
                        Label("\(model.errors.count) rules failed", systemImage: "exclamationmark.triangle")
                    }
                    .foregroundStyle(.orange)
                    .popover(isPresented: $showErrors) { ScanErrorsPopover() }
                }
                if model.phase == .scanning {
                    Button { model.cancelScan() } label: { Label("Stop", systemImage: "stop.fill") }
                } else {
                    Button { model.scan() } label: { Label("Scan", systemImage: "arrow.clockwise") }
                        .disabled(model.phase != .idle)
                }
                Button { model.showUndo = true } label: { Label("Undo History", systemImage: "arrow.uturn.backward.circle") }
            }
        }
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
}

struct SidebarView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        List(selection: $model.selectedCategory) {
            Section {
                row(title: "All junk", image: "internaldrive", category: nil)
                    .tag(Optional<JunkCategory>.none)
            }
            Section("Categories") {
                ForEach(JunkCategory.allCases) { cat in
                    row(title: cat.title, image: cat.systemImage, category: cat)
                        .tag(Optional(cat))
                }
            }
            if let v = model.volume {
                Section("Disk") {
                    VStack(alignment: .leading, spacing: 6) {
                        ProgressView(value: Double(v.usedBytes), total: Double(v.totalBytes))
                        Text("\(ByteFormat.string(v.availableBytes)) available of \(ByteFormat.string(v.totalBytes))")
                            .font(.caption).foregroundStyle(.secondary)
                        if v.purgeableBytes > 0 {
                            Text("\(ByteFormat.string(v.purgeableBytes)) purgeable by macOS")
                                .font(.caption2).foregroundStyle(.tertiary)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            if model.fdaStatus == .denied {
                Section("Access") {
                    Button {
                        model.showFDASheet = true
                    } label: {
                        Label("Full Disk Access off", systemImage: "exclamationmark.shield")
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.orange)
                }
            }
        }
        .listStyle(.sidebar)
    }

    @ViewBuilder
    private func row(title: String, image: String, category: JunkCategory?) -> some View {
        let bytes = model.bytes(in: category)
        let scanning = category.map(model.isCategoryScanning) ?? (model.phase == .scanning)
        HStack {
            Label(title, systemImage: image)
            Spacer()
            if scanning {
                ProgressView().controlSize(.mini)
            } else if bytes > 0 {
                Text(ByteFormat.string(bytes))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct BottomBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(model.selectedFindings.count) item\(model.selectedFindings.count == 1 ? "" : "s") selected · \(ByteFormat.string(model.selectedBytes))")
                    .font(.headline.monospacedDigit())
                if let v = model.volume {
                    let projected = v.availableBytes + (model.cleanMode == .trash ? 0 : model.selectedBytes)
                    Text(model.cleanMode == .trash
                         ? "Items go to the Trash; space frees once you empty it (\(ByteFormat.string(v.availableBytes)) available now)"
                         : "Projected available after clean: \(ByteFormat.string(projected))")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Picker("Mode", selection: $model.cleanMode) {
                Text("Move to Trash").tag(CleanMode.trash)
                Text("Delete permanently").tag(CleanMode.permanent)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 280)
            Button {
                model.showCleanSheet = true
            } label: {
                Label("Clean…", systemImage: "trash")
                    .frame(minWidth: 90)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!model.canClean)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }
}
