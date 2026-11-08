import SwiftUI
import VenedigModel

struct CleanConfirmSheet: View {
    @Environment(RemoteModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    private var needsLook: [Finding] { model.selectedFindings.filter { !$0.selectedByDefault } }
    private var permanent: Bool { model.status.cleanMode == .permanent }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Eyebrow(text: "\(counted(model.selectedFindings.count, "item")) on \(model.macName)")
                Amount(bytes: model.selectedBytes, size: 64).padding(.top, 18)
                Sentence(text: permanent
                         ? "will be deleted permanently on the Mac. This cannot be undone."
                         : "goes to the Mac's Trash. Nothing is gone until the Trash is emptied.")
                    .padding(.top, 12)

                if !needsLook.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Eyebrow(text: "You ticked these yourself", color: Ink.gold)
                        ForEach(needsLook) { f in
                            LedgerRow(mark: .gold, label: "\(f.name) · \(f.risk.verdict)", value: ByteFormat.string(f.bytes))
                        }
                    }
                    .padding(.top, 28)
                }

                Button(permanent ? "Delete \(ByteFormat.string(model.selectedBytes))" : "Move \(ByteFormat.string(model.selectedBytes)) to Trash") {
                    model.clean()
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, 32)
                Button("Cancel") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
                    .padding(.top, 10)
            }
            .padding(24)
        }
        .background(Ink.ground)
        .foregroundStyle(Ink.text)
        .presentationDetents([.medium, .large])
        .presentationBackground(Ink.ground)
    }
}
