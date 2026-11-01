import SwiftUI
import VenedigRemote

struct PairingView: View {
    @Environment(RemoteModel.self) private var model
    let mac: DiscoveredMac
    let problem: String?
    @State private var code = ""
    @FocusState private var focused: Bool

    private static let codeLength = 6

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Button { model.disconnect() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold))
                        Text("Macs")
                    }
                }
                .buttonStyle(HeaderButtonStyle())
                .padding(.leading, -10)

                Eyebrow(text: "Pair with \(mac.service.name)").padding(.top, 24)
                Text("Enter the code")
                    .font(.display(40)).tracking(-1.5)
                    .padding(.top, 18)
                Text(mac.service.pairingOpen
                     ? "The Mac is showing a 6-digit code in Venedig's Settings › iPhone & iPad."
                     : "On the Mac, open Venedig's Settings › iPhone & iPad and choose Show pairing code.")
                    .font(.system(size: 17)).lineSpacing(4)
                    .foregroundStyle(Ink.textSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 14)

                TextField("000000", text: $code)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                    .font(.system(size: 40, weight: .medium, design: .monospaced))
                    .tracking(8)
                    .focused($focused)
                    .padding(.vertical, 14)
                    .padding(.horizontal, 18)
                    .background(RoundedRectangle(cornerRadius: 8).stroke(Ink.muntin, lineWidth: 1))
                    .padding(.top, 32)
                    .onChange(of: code) { _, new in code = String(new.filter(\.isNumber).prefix(Self.codeLength)) }

                if let problem {
                    Text(problem).font(.system(size: 14)).foregroundStyle(Ink.gold).padding(.top, 12)
                }

                Button("Pair") { model.pair(mac, code: code) }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(code.count != Self.codeLength)
                    .opacity(code.count == Self.codeLength ? 1 : 0.4)
                    .padding(.top, 28)
            }
            .frame(maxWidth: 480, alignment: .leading)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .onAppear { focused = true }
    }
}
