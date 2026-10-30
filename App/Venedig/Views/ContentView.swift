import SwiftUI
import VenedigCore

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @State private var showErrors = false

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            header
            Group {
                switch model.screen {
                case .overview: OverviewView()
                case .choose(let category): ChooseView(category: category)
                case .cleaning: CleaningView()
                case .done(let report): DoneView(report: report)
                }
            }
            .padding(.top, 12)
            .padding(.leading, 36)
            .padding(.trailing, 32)
            .padding(.bottom, 32)
            .animation(.easeInOut(duration: 0.2), value: screenKey)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Ink.ground)
        .foregroundStyle(Ink.text)
        .tint(Ink.mint)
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

    private var screenKey: String {
        switch model.screen {
        case .overview: "overview"
        case .choose(let c): "choose-\(c.rawValue)"
        case .cleaning: "cleaning"
        case .done: "done"
        }
    }

    private var header: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: 72)
            if case .choose = model.screen {
                Button {
                    model.selectedCategory = nil
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left").font(.system(size: 10, weight: .semibold))
                        Text("Overview")
                    }
                }
                .buttonStyle(HeaderButtonStyle())
                .keyboardShortcut(.escape, modifiers: [])
            }
            Spacer()
            if !model.errors.isEmpty {
                Button("\(model.errors.count) check\(model.errors.count == 1 ? "" : "s") failed") { showErrors = true }
                    .buttonStyle(HeaderButtonStyle())
                    .foregroundStyle(Ink.gold)
                    .popover(isPresented: $showErrors) { ScanErrorsPopover() }
            }
            if model.fdaStatus == .denied {
                Button("Full Disk Access off") { model.showFDASheet = true }
                    .buttonStyle(HeaderButtonStyle())
                    .foregroundStyle(Ink.gold)
            }
            Button("Scan again") { model.scan() }
                .buttonStyle(HeaderButtonStyle())
                .disabled(model.phase != .idle)
                .opacity(model.phase == .idle ? 1 : 0.4)
            Button("History") { model.showUndo = true }.buttonStyle(HeaderButtonStyle())
            SettingsLink { Text("Settings") }.buttonStyle(HeaderButtonStyle())
        }
        .padding(.trailing, 10)
        .frame(height: 52)
    }
}
