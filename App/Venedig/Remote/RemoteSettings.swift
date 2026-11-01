import SwiftUI

struct RemoteSettings: View {
    @Environment(RemoteHost.self) private var remote
    @State private var confirmForget = false

    var body: some View {
        @Bindable var remote = remote
        Form {
            Section {
                Toggle("Allow control from iPhone and iPad", isOn: $remote.enabled)
                Text("Open Venedig on an iPhone or iPad on the same Wi-Fi to scan and clean this Mac from there. Venedig has to stay open here.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let problem = remote.problem {
                    Text(problem).font(.caption).foregroundStyle(.red)
                }
            }
            if remote.enabled {
                pairing
                Section("Connected now") {
                    if remote.devices.isEmpty {
                        Text("No iPhone or iPad is connected.").foregroundStyle(.secondary)
                    } else {
                        ForEach(remote.devices) { Text($0.name) }
                    }
                }
                Section {
                    Button("Forget all paired devices…", role: .destructive) { confirmForget = true }
                } footer: {
                    Text("Every iPhone and iPad has to pair again with a new code.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .onDisappear { remote.closePairing() }
        .confirmationDialog("Forget all paired devices?", isPresented: $confirmForget) {
            Button("Forget", role: .destructive) { remote.forgetDevices() }
        }
    }

    @ViewBuilder
    private var pairing: some View {
        Section("Pair a new device") {
            if let code = remote.pairingCode {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Enter this code on the iPhone or iPad:")
                    Text(code.chunked)
                        .font(.system(size: 34, weight: .medium, design: .monospaced))
                        .tracking(4)
                        .textSelection(.enabled)
                    Text("The code stops working after the first device pairs, or after three wrong tries.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Button("Stop pairing") { remote.closePairing() }
            } else {
                Button("Show pairing code") { remote.openPairing() }
                    .disabled(!remote.listening)
            }
        }
    }
}

private extension String {
    var chunked: String {
        "\(prefix(3)) \(suffix(count - 3))"
    }
}
