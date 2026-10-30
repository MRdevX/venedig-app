import SwiftUI
import VenedigCore

struct FullDiskAccessSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Full Disk Access is off", systemImage: "lock.shield")
                .font(.title2.weight(.semibold))
            Text("macOS hides parts of your Library (Mail, Messages, Safari, the Trash) from apps without Full Disk Access. Venedig can still find developer junk without it, but a few locations will be skipped and sizes may be lower than reality.")
                .fixedSize(horizontal: false, vertical: true)
            Text("Enable it in System Settings → Privacy & Security → Full Disk Access, then relaunch Venedig.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Open System Settings") { model.openFullDiskAccessSettings() }
                    .buttonStyle(.borderedProminent)
                Button("Re-check") { model.refreshStatus(); if model.fdaStatus == .granted { finish() } }
                Spacer()
                Button("Continue without it") { finish() }
            }
        }
        .padding(24)
        .frame(width: 520)
    }

    private func finish() {
        model.fdaDismissed = true
        dismiss()
        if model.phase == .idle, model.findings.isEmpty { model.scan() }
    }
}

struct CleanSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var confirmEmptyTrash = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let report = model.lastClean {
                result(report)
            } else if model.phase == .cleaning {
                progress
            } else {
                confirm
            }
        }
        .padding(24)
        .frame(width: 560)
        .interactiveDismissDisabled(model.phase == .cleaning)
        .confirmationDialog("Empty the Trash?", isPresented: $confirmEmptyTrash) {
            Button("Empty Trash", role: .destructive) { model.emptyTrash() }
        } message: {
            Text("This removes everything in the Trash, not only what Venedig moved there. It cannot be undone.")
        }
    }

    private var confirm: some View {
        let items = model.selectedFindings
        let destructive = items.filter { $0.risk == .destructive }
        return Group {
            Text(model.cleanMode == .trash ? "Move \(items.count) items to the Trash?" : "Permanently delete \(items.count) items?")
                .font(.title2.weight(.semibold))
            Text("\(ByteFormat.string(model.selectedBytes)) in total.")
            List(model.selectedByRule) { group in
                Section {
                    ForEach(group.findings) { f in
                        HStack {
                            Text(f.name).lineLimit(1).help(f.url.path)
                            Spacer()
                            Text(ByteFormat.string(f.bytes)).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    HStack {
                        Text(group.rule.name)
                        RiskBadge(risk: group.risk)
                        Spacer()
                        Text(ByteFormat.string(group.bytes)).monospacedDigit()
                    }
                }
            }
            .frame(height: 240)
            if model.selectedCommandCount > 0 {
                Label("\(model.selectedCommandCount) items are removed by their own tool (simctl, brew, docker) and cannot go to the Trash.", systemImage: "info.circle")
                    .font(.callout).foregroundStyle(.secondary)
            }
            if !destructive.isEmpty {
                Label("\(destructive.count) selected items contain uncommitted work or are hard to recreate.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
            if model.cleanMode == .permanent {
                Label("Permanent deletion cannot be undone.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(model.cleanMode == .trash ? "Move to Trash" : "Delete") { model.clean() }
                    .buttonStyle(.borderedProminent)
                    .tint(model.cleanMode == .permanent ? .red : .accentColor)
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    private var progress: some View {
        Group {
            Text("Cleaning…").font(.title2.weight(.semibold))
            ProgressView(value: Double(model.cleanDone), total: Double(max(1, model.cleanTotal)))
            Text(model.cleanCurrent ?? "")
                .foregroundStyle(.secondary).lineLimit(1)
        }
    }

    private func result(_ report: CleanReport) -> some View {
        Group {
            Label("Freed \(ByteFormat.string(report.freedBytes))", systemImage: "checkmark.circle.fill")
                .font(.title2.weight(.semibold)).foregroundStyle(.green)
            if report.trashedBytes > 0 {
                Text("\(ByteFormat.string(report.trashedBytes)) is now in the Trash. Available space: \(ByteFormat.string(report.freeBefore)) → \(ByteFormat.string(report.freeAfter)); it grows further once the Trash is emptied.")
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Available space: \(ByteFormat.string(report.freeBefore)) → \(ByteFormat.string(report.freeAfter))")
            }
            if !report.skipped.isEmpty {
                DisclosureGroup("\(report.skipped.count) skipped") {
                    ForEach(report.skipped, id: \.finding.id) { r in
                        if case .skipped(let why) = r.outcome {
                            Text("\(r.finding.name): \(why)").font(.callout).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if !report.failed.isEmpty {
                DisclosureGroup("\(report.failed.count) failed") {
                    ForEach(report.failed, id: \.finding.id) { r in
                        if case .failed(let why) = r.outcome {
                            Text("\(r.finding.name): \(why)").font(.callout).foregroundStyle(.red)
                        }
                    }
                }
            }
            HStack {
                if report.trashedBytes > 0 {
                    Button("Show Trash") { model.showTrash() }
                    Button("Empty Trash") { confirmEmptyTrash = true }
                    Button("Undo This Clean") { model.undoLastClean(); dismiss() }
                }
                Spacer()
                Button("Done") { model.lastClean = nil; dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
    }
}

struct UndoView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var sessions: [UndoSession] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Undo history").font(.title2.weight(.semibold))
            Text("Items moved to the Trash by Venedig can be restored until the Trash is emptied.")
                .foregroundStyle(.secondary)
            if sessions.isEmpty {
                ContentUnavailableView("No history", systemImage: "clock.arrow.circlepath")
                    .frame(height: 200)
            } else {
                List(sessions) { session in
                    Section {
                        ForEach(session.entries) { e in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(e.name)
                                    Text(e.original.path).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                                }
                                Spacer()
                                Text(ByteFormat.string(e.bytes)).monospacedDigit().foregroundStyle(.secondary)
                                if e.canRestore {
                                    Button("Restore") { model.restore([e]); reload() }
                                } else {
                                    Text(e.trashed == nil ? "Deleted" : "Gone").font(.caption).foregroundStyle(.tertiary)
                                }
                            }
                        }
                    } header: {
                        HStack {
                            Text(session.date.formatted(date: .abbreviated, time: .shortened))
                            Text(ByteFormat.string(session.bytes)).monospacedDigit().foregroundStyle(.secondary)
                            Spacer()
                            if session.entries.contains(where: \.canRestore) {
                                Button("Restore all") { model.restore(session.entries); reload() }
                                    .controlSize(.small)
                            }
                        }
                    }
                }
                .frame(minHeight: 260)
            }
            HStack { Spacer(); Button("Close") { dismiss() }.keyboardShortcut(.cancelAction) }
        }
        .padding(24)
        .frame(width: 640)
        .onAppear(perform: reload)
    }

    private func reload() { sessions = Undo.sessions(paths: model.paths) }
}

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
