import SwiftUI
import VenedigCore

@main
struct VenedigApp: App {
    @State private var model: AppModel
    @State private var remote: RemoteHost

    init() {
        let model = AppModel()
        _model = State(initialValue: model)
        _remote = State(initialValue: RemoteHost(model: model))
    }

    var body: some Scene {
        WindowGroup("Venedig") {
            ContentView()
                .environment(model)
                .preferredColorScheme(.dark)
                .frame(minWidth: 1040, minHeight: 680)
                .task { model.start() }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1180, height: 760)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Scan") {
                Button("Scan Now") { model.scan() }
                    .keyboardShortcut("r", modifiers: .command)
                    .disabled(model.phase != .idle)
                Button("Stop Scan") { model.cancelScan() }
                    .keyboardShortcut(".", modifiers: .command)
                    .disabled(model.phase != .scanning)
                Divider()
                Button("Select All Safe Items") { model.selectAllSafe(in: model.selectedCategory) }
                    .keyboardShortcut("a", modifiers: [.command, .shift])
                Button("Deselect All") { model.deselectAll(in: model.selectedCategory) }
                    .keyboardShortcut("d", modifiers: [.command, .shift])
            }
            CommandMenu("Clean") {
                Button("Clean Selected") { model.cleanNow() }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(!model.canClean)
                Divider()
                Button("Undo History…") { model.showUndo = true }
                    .keyboardShortcut("y", modifiers: [.command, .shift])
            }
        }

        Settings {
            SettingsView()
                .environment(model)
                .environment(remote)
        }
    }
}
