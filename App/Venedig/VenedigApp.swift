import SwiftUI
import VenedigCore
import VenedigModel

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
                .frame(minWidth: 1120, minHeight: 680)
                .task { model.start() }
        }
        .windowToolbarStyle(.unified)
        .windowBackgroundDragBehavior(.enabled)
        .defaultSize(width: 1280, height: 780)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .sidebar) {
                Divider()
                Button("Overview") { model.dismissDone(); model.selectedCategory = nil }
                    .keyboardShortcut("0", modifiers: .command)
                    .disabled(model.phase == .cleaning)
                ForEach(Array(JunkCategory.allCases.enumerated()), id: \.element) { index, category in
                    Button(category.title) { model.openPane(category) }
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                        .disabled(model.phase == .cleaning)
                }
            }
            CommandMenu("Scan") {
                Button("Scan Now") { model.scan() }
                    .keyboardShortcut("r", modifiers: .command)
                    .disabled(model.phase != .idle)
                Button("Stop Scan") { model.cancelScan() }
                    .keyboardShortcut(".", modifiers: .command)
                    .disabled(model.phase != .scanning)
                Divider()
                Button("Tick All") { model.apply(.all, in: model.selectedCategory) }
                    .keyboardShortcut("a", modifiers: [.command, .shift])
                Button("Tick Recommended Only") { model.apply(.recommended, in: model.selectedCategory) }
                Button("Invert Ticks") { model.apply(.invert, in: model.selectedCategory) }
                    .keyboardShortcut("i", modifiers: [.command, .shift])
                Button("Untick All") { model.apply(.none, in: model.selectedCategory) }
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
