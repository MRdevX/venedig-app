import SwiftUI
import VenedigCore
import VenedigModel

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettings().tabItem { Label("General", systemImage: "gear") }
            RulesSettings().tabItem { Label("Rules", systemImage: "list.bullet.rectangle") }
            LocationsSettings().tabItem { Label("Locations", systemImage: "folder") }
            RemoteSettings().tabItem { Label("iPhone & iPad", systemImage: "ipad.and.iphone") }
        }
        .frame(width: 580, height: 480)
    }
}

private struct GeneralSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            Picker("Default clean mode", selection: $model.cleanMode) {
                Text("Move to Trash").tag(CleanMode.trash)
                Text("Delete permanently").tag(CleanMode.permanent)
            }
            Toggle("Scan when Venedig opens", isOn: $model.scanAtLaunch)
        }
        .formStyle(.grouped)
    }
}

private struct RulesSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            ForEach(JunkCategory.allCases) { category in
                Section(category.title) {
                    ForEach(RuleCatalog.rules(in: category), id: \.id) { rule in
                        Toggle(isOn: Binding(get: { model.isEnabled(rule.id) }, set: { model.setEnabled(rule.id, $0) })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rule.name)
                                Text(rule.explanation).font(.caption).foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
            Text("Turned-off rules are skipped by the next scan.").font(.caption).foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
        .safeAreaInset(edge: .bottom) { RescanBar() }
    }
}

private struct LocationsSettings: View {
    @Environment(AppModel.self) private var model
    @State private var newRoot = ""

    private var newRootIsDirectory: Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: (newRoot as NSString).expandingTildeInPath, isDirectory: &isDir) && isDir.boolValue
    }

    var body: some View {
        Form {
            Section("Project roots") {
                Text("Folders searched for Claude Code worktrees and build artifacts.")
                    .font(.caption).foregroundStyle(.secondary)
                ForEach(model.projectRoots, id: \.self) { root in
                    HStack {
                        Text(root)
                        Spacer()
                        Button(role: .destructive) { model.projectRoots.removeAll { $0 == root } } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.plain)
                    }
                }
                HStack {
                    TextField("~/Projects", text: $newRoot).textFieldStyle(.roundedBorder)
                    Button("Add") {
                        let v = newRoot.trimmingCharacters(in: .whitespaces)
                        if !model.projectRoots.contains(v) { model.projectRoots.append(v) }
                        newRoot = ""
                    }
                    .disabled(!newRootIsDirectory)
                    Button("Choose…") {
                        let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; p.allowsMultipleSelection = true
                        if p.runModal() == .OK { for u in p.urls where !model.projectRoots.contains(u.path) { model.projectRoots.append(u.path) } }
                    }
                }
                if !newRoot.isEmpty, !newRootIsDirectory {
                    Text("Not an existing folder.").font(.caption).foregroundStyle(.red)
                }
            }
            Section("Exclusions") {
                if model.excludedPaths.isEmpty {
                    Text("Nothing excluded. Right-click a finding to exclude it from future scans.").font(.caption).foregroundStyle(.secondary)
                } else {
                    ForEach(model.excludedPaths.sorted(), id: \.self) { p in
                        HStack {
                            Text(p).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Button { model.excludedPaths.remove(p) } label: { Image(systemName: "minus.circle") }.buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .safeAreaInset(edge: .bottom) { RescanBar() }
    }
}

private struct RescanBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.settingsChangedSinceScan {
            HStack {
                Text("Changes apply to the next scan.").foregroundStyle(.secondary)
                Spacer()
                Button("Scan Now") { model.scan() }.disabled(model.phase != .idle)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(.bar)
        }
    }
}
