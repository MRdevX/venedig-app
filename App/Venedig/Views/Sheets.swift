import SwiftUI
import VenedigCore
import VenedigModel

struct FullDiskAccessSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Full Disk Access is off", systemImage: "lock.shield")
                .font(.title2.weight(.semibold))
            Text("macOS hides parts of your Library (Mail, Messages, Safari, the Trash) from apps without Full Disk Access. Venedig can still find most junk without it, but a few locations will be skipped and sizes may be lower than reality.")
                .fixedSize(horizontal: false, vertical: true)
            Text("Turn it on in System Settings → Privacy & Security → Full Disk Access. Venedig notices the change when you come back.")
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

    var body: some View {
        let items = model.selectedFindings
        let review = items.filter { !$0.selectedByDefault }
        let destructive = items.filter { $0.risk == .destructive }
        VStack(alignment: .leading, spacing: 16) {
            Text(model.cleanMode == .trash ? "Move \(ByteFormat.string(model.selectedBytes)) to the Trash?" : "Permanently delete \(ByteFormat.string(model.selectedBytes))?")
                .font(.title2.weight(.semibold))
            Text("\(counted(items.count, "item")) across \(counted(model.selectedByRule.count, "check")).")
                .foregroundStyle(.secondary)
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
                        Text(group.risk.verdict).font(.caption).foregroundStyle(group.risk.verdictColor)
                        Spacer()
                        Text(ByteFormat.string(group.bytes)).monospacedDigit()
                    }
                }
            }
            .frame(height: 240)
            if !review.isEmpty {
                Label("You ticked \(counted(review.count, "item")) that Venedig did not preselect. Make sure you no longer need them.", systemImage: "hand.raised")
                    .font(.callout).foregroundStyle(.secondary)
            }
            if model.selectedCommandCount > 0 {
                Label("Removed by their own tool (simctl, brew, docker), so they skip the Trash: \(counted(model.selectedCommandCount, "item")).", systemImage: "info.circle")
                    .font(.callout).foregroundStyle(.secondary)
            }
            if !destructive.isEmpty {
                Label("\(counted(destructive.count, "item")) you ticked may hold uncommitted work or be hard to recreate.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Ink.gold)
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
        .padding(24)
        .frame(width: 560)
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
                                    Button("Restore") { model.restoreFromHistory([e]); reload() }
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
                                Button("Restore all") { model.restoreFromHistory(session.entries); reload() }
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
