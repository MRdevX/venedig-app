import SwiftUI
import VenedigCore

@main
struct VenedigApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup("Venedig") {
            ContentView()
                .environment(model)
                .frame(minWidth: 900, minHeight: 560)
                .task { model.start() }
        }
        .defaultSize(width: 1100, height: 700)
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
                Divider()
                Button("Reveal in Finder") { model.revealHighlighted() }
                    .keyboardShortcut("r", modifiers: [.command, .option])
                    .disabled(model.highlighted.isEmpty)
            }
            CommandMenu("Clean") {
                Button("Clean…") { model.showCleanSheet = true }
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
        }
    }
}
