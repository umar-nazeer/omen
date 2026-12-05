import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @State private var intro = true
    /// Die Einrichtung war in dieser Sitzung sichtbar; der Abschluss wird dann einmal gezeigt.
    @State private var setupSeen = false
    @State private var setupAcknowledged = false
    var body: some View {
        ZStack {
            main
            if intro { IntroView { withAnimation(.easeOut(duration: 0.35)) { intro = false } }.transition(.opacity).zIndex(1) }
        }
    }

    private var main: some View {
        Group {
            if let error = model.startupError {
                VStack(alignment: .leading, spacing: 20) {
                    Label("Poleward braucht eine gültige Einrichtung", systemImage: "exclamationmark.shield").font(.title2.bold())
                    Text(error)
                    Text("Die lokalen Safari-Regeln konnten nicht geladen werden. Ein aktiver Website-Schutz ist nicht bestätigt.")
                }.padding(28)
            } else if let progress = model.setupProgress, let snapshot = model.snapshot(),
                      model.needsSetup || (setupSeen && !setupAcknowledged) {
                // Bis Passwort, Bildschirmzeit und alle Safari-Erweiterungen einmal stehen, bleibt Poleward bei der Einrichtung.
                // Danach sperrt iOS die Schalter der Erweiterungen selbst; eine Lücke meldet dann die Übersicht.
                OnboardingView(progress: progress, snapshot: snapshot,
                               setPassword: { password, confirmation in model.run { try await model.setup(password: password, confirmation: confirmation) } },
                               allowScreenTime: { model.run { try await model.authorizeApps() } },
                               recheck: { Task { await model.refresh() } },
                               openSafariSettings: {
                                   Task { @MainActor in
                                       if await SafariSettingsLink.open() { return }
                                       if let url = URL(string: UIApplication.openSettingsURLString) { _ = await UIApplication.shared.open(url) }
                                   }
                               },
                               directSafariLink: SafariSettingsLink.available,
                               finish: { setupAcknowledged = true },
                               started: progress.passwordSet)
                    .onAppear { setupSeen = true }
            } else if model.state == nil {
                OmenTheme.graphite.ignoresSafeArea()
            } else {
                TabView {
                    NavigationStack { HomeView() }.tabItem { Label("Übersicht", systemImage: "atom") }
                    NavigationStack { WebsitesView() }.tabItem { Label("Websites", systemImage: "globe") }
                    NavigationStack { AppsView() }.tabItem { Label("Apps", systemImage: "square.grid.2x2") }
                }
            }
        }
        // Die Oberfläche bleibt bedienbar, während Poleward arbeitet: weitere Änderungen stellen sich hinten an.
        .overlay(alignment: .top) {
            if model.busy {
                HStack { ProgressView(); Text("Poleward arbeitet …").font(.footnote) }
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.regularMaterial, in: Capsule()).padding(.top)
                    .allowsHitTesting(false)
            }
        }
        .alert("Poleward", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
            Button("Verstanden", role: .cancel) { model.message = nil }
        } message: { Text(model.message ?? "") }
        // Läuft eine befristete Freigabe ab, während Poleward geöffnet ist, wird sofort wieder gesperrt.
        .task(id: model.state?.policy.releasedUntil) {
            guard let until = model.state?.policy.releasedUntil else { return }
            let seconds = until.timeIntervalSinceNow
            if seconds > 0 { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000) + 500_000_000) }
            if !Task.isCancelled { await model.refresh() }
        }
    }
}
