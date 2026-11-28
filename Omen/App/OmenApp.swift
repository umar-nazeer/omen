import SwiftUI

@main
struct OmenApp: App {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase
    var body: some Scene {
        let appModel = model
        WindowGroup {
            RootView().environmentObject(model).tint(OmenTheme.accent)
                .task { await model.launch() }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { Task { await model.refresh() } }
                    if phase == .background { model.scheduleBackgroundRefresh() }
                }
        }
        // iOS weckt die App gelegentlich im Hintergrund, um die Sperrliste aktuell zu halten.
        .backgroundTask(.appRefresh(OmenConfiguration.refreshTaskID)) { await appModel.backgroundRefresh() }
    }
}
