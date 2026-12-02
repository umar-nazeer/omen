import SwiftUI

@main
struct OmenApp: App {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase
    var body: some Scene {
        let appModel = model
        WindowGroup {
            content.environmentObject(model).tint(OmenTheme.accent).preferredColorScheme(.dark)
                .task { if galleryScene == nil { await model.launch() } }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { Task { await model.refresh() } }
                    if phase == .background { model.scheduleBackgroundRefresh() }
                }
        }
        // iOS weckt die App gelegentlich im Hintergrund, um die Sperrliste aktuell zu halten.
        .backgroundTask(.appRefresh(OmenConfiguration.refreshTaskID)) { await appModel.backgroundRefresh() }
    }

    /// Szene für automatische Bildschirmfotos. Nur im Debug-Build mit Startargument gesetzt.
    private var galleryScene: String? {
        #if DEBUG
        return DebugGallery.requested
        #else
        return nil
        #endif
    }

    @ViewBuilder private var content: some View {
        #if DEBUG
        if let scene = galleryScene { DebugGallery(name: scene) } else { RootView() }
        #else
        RootView()
        #endif
    }
}
