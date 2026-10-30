import SwiftUI
import VenedigCore

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var newRoot = ""

    var body: some View {
        @Bindable var model = model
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
                        if !v.isEmpty, !model.projectRoots.contains(v) { model.projectRoots.append(v) }
                        newRoot = ""
                    }
                    Button("Choose…") {
                        let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; p.allowsMultipleSelection = true
                        if p.runModal() == .OK { for u in p.urls where !model.projectRoots.contains(u.path) { model.projectRoots.append(u.path) } }
                    }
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
        .frame(width: 560, height: 420)
    }
}
