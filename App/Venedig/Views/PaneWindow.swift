import SwiftUI
import VenedigModel

struct PaneWindow: View {
    @Environment(AppModel.self) private var model
    let mode: PaneMode

    var body: some View {
        PaneLayout(
            mode: mode,
            arrangement: .heroBeside,
            panes: model.paneSummaries,
            hasScanned: model.hasScanned,
            lastCleanKeptItems: model.lastClean?.skipped.isEmpty == false,
            open: model.openPane
        )
    }
}
