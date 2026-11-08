import SwiftUI
import VenedigRemote

struct RootView: View {
    @Environment(RemoteModel.self) private var model

    var body: some View {
        Group {
            switch model.link {
            case .choosing:
                MacPickerView()
            case .needsCode(let mac, let problem):
                PairingView(mac: mac, problem: problem)
            case .connecting(let mac) where model.macName.isEmpty:
                ConnectingView(mac: mac)
            case .connecting, .connected, .lost:
                MacView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background)
        .foregroundStyle(Ink.text)
        .tint(Ink.mint)
        .alert("The Mac said no", isPresented: Binding(get: { model.refusal != nil }, set: { if !$0 { model.refusal = nil } })) {
            Button("OK") {}
        } message: {
            Text(model.refusal ?? "")
        }
    }
}

private struct ConnectingView: View {
    @Environment(RemoteModel.self) private var model
    let mac: DiscoveredMac

    var body: some View {
        VStack(spacing: 18) {
            ProgressView()
            Eyebrow(text: "Connecting to \(mac.service.name)")
            Button("Cancel") { model.disconnect() }.buttonStyle(TextLinkButtonStyle())
        }
    }
}
