import SwiftUI
import VenedigRemote

struct MacPickerView: View {
    @Environment(RemoteModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Eyebrow(text: "Venedig")
                Text("Pick a Mac")
                    .font(.display(40)).tracking(-1.5)
                    .padding(.top, 18)
                Text("Venedig cleans Macs. This iPhone or iPad shows what a Mac holds and cleans it from here.")
                    .font(.system(size: 17)).lineSpacing(4)
                    .foregroundStyle(Ink.textSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 14)

                VStack(spacing: 1) {
                    if model.macs.isEmpty {
                        searching
                    } else {
                        ForEach(model.macs) { mac in row(mac) }
                    }
                }
                .background(Ink.muntin)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Ink.muntin, lineWidth: 1))
                .padding(.top, 32)
            }
            .frame(maxWidth: 560, alignment: .leading)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
    }

    private var searching: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Eyebrow(text: "Looking on this Wi-Fi", color: Ink.mint)
            }
            Text("On the Mac, open Venedig, then Settings › iPhone & iPad, and turn on “Allow control from iPhone and iPad”. Both devices need to be on the same Wi-Fi.")
                .font(.system(size: 14)).lineSpacing(3)
                .foregroundStyle(Ink.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Ink.pane)
    }

    private func row(_ mac: DiscoveredMac) -> some View {
        Button { model.choose(mac) } label: {
            HStack {
                Image(systemName: "desktopcomputer").foregroundStyle(Ink.muted)
                Text(mac.service.name).font(.system(size: 17, weight: .medium))
                Spacer()
                if mac.service.pairingOpen {
                    Text("ready to pair").font(.system(size: 12)).foregroundStyle(Ink.mint)
                }
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Ink.faint)
            }
            .padding(.horizontal, 20)
            .frame(minHeight: 60)
            .background(Ink.pane)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
