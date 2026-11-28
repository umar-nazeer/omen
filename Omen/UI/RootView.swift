import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        Group {
            if let error = model.startupError {
                VStack(alignment: .leading, spacing: 20) {
                    Label("Omen braucht eine gültige Einrichtung", systemImage: "exclamationmark.shield").font(.title2.bold())
                    Text(error)
                    Text("Die lokalen Safari-Regeln konnten nicht geladen werden. Ein aktiver Website-Schutz ist nicht bestätigt.")
                }.padding(28)
            } else {
                TabView {
                    NavigationStack { HomeView() }.tabItem { Label("Übersicht", systemImage: "atom") }
                    NavigationStack { WebsitesView() }.tabItem { Label("Websites", systemImage: "globe") }
                    NavigationStack { AppsView() }.tabItem { Label("Apps", systemImage: "square.grid.2x2") }
                    NavigationStack { AdministrationView() }.tabItem { Label("Verwaltung", systemImage: "lock") }
                }
            }
        }
        .disabled(model.busy)
        .overlay(alignment: .top) {
            if model.busy { HStack { ProgressView(); Text("Änderung wird geprüft …").font(.footnote) }.padding().background(.regularMaterial, in: Capsule()).padding(.top) }
        }
        .alert("Omen", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
            Button("Verstanden", role: .cancel) { model.message = nil }
        } message: { Text(model.message ?? "") }
        // Läuft eine befristete Freigabe ab, während Omen geöffnet ist, wird sofort wieder gesperrt.
        .task(id: model.state?.policy.releasedUntil) {
            guard let until = model.state?.policy.releasedUntil else { return }
            let seconds = until.timeIntervalSinceNow
            if seconds > 0 { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000) + 500_000_000) }
            if !Task.isCancelled { await model.refresh() }
        }
    }
}
