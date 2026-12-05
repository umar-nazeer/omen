import FamilyControls
import ManagedSettings
import SwiftUI

/// Apps sperren: zuoberst drei Gruppen bekannter Apps (Social Media, Games, Browser), die sich beim Namen
/// anwählen und sperren lassen. Darunter das Auswahlfenster von iOS für jede andere App und die Pflicht-Apps.
struct AppsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var selection = FamilyActivitySelection()
    @State private var choosingEssential = false
    @State private var showPicker = false
    @State private var hasDraft = false
    @State private var removing: ApplicationToken?
    /// Katalog-App, deren Sperre gerade mit Passwort entfernt wird.
    @State private var unblocking: String?
    @State private var password = ""
    /// Im Katalog angewählte, noch nicht gesperrte Apps.
    @State private var picked: Set<String> = []
    /// Kurze Bestätigung nach einer neuen Sperre.
    @State private var toast = false
    @State private var appeared = false

    private var blockedBundles: Set<String> { Set(model.state?.policy.blockedBundles ?? []) }
    private var blockedCount: Int { ((try? model.selectedApps(essential: false).count) ?? 0) + blockedBundles.count }
    private var ready: Bool { model.appAccess && model.state?.policy.adminInitialized == true }

    static func colour(_ group: String) -> Color {
        switch group {
        case "social": return OmenTheme.porn
        case "games": return OmenTheme.casino
        default: return OmenTheme.words
        }
    }

    static func symbol(_ group: String) -> String {
        switch group {
        case "social": return "bubble.left.and.bubble.right.fill"
        case "games": return "gamecontroller.fill"
        default: return "globe"
        }
    }

    var body: some View {
        List {
            Section {
                ScreenHeader(title: "Apps sperren.", text: "Wähle in den Gruppen an, was gesperrt werden soll. Freigeben kann es nur deine Vertrauensperson.")
                    .staggered(0, shown: appeared)
                if !model.appAccess { accessCard.staggered(1, shown: appeared) }
                ForEach(Array(AppCatalog.groups.enumerated()), id: \.element.id) { index, group in
                    CatalogCard(group: group, colour: AppsView.colour(group.id), symbol: AppsView.symbol(group.id),
                                blocked: blockedBundles, picked: $picked, enabled: ready,
                                block: { bundles in
                                    model.run {
                                        try await model.blockBundles(bundles)
                                        picked.subtract(bundles)
                                    }
                                },
                                unblock: { bundle in unblocking = bundle })
                        .staggered(index + 2, shown: appeared)
                }
                Text("iOS sperrt diese Apps und blendet sie aus. Prüfe nach dem Sperren den Home-Bildschirm: Ist eine App noch da und lässt sich öffnen, wähle sie unten im Auswahlfenster von iOS.")
                    .font(.footnote).foregroundStyle(OmenTheme.steel)
            }
            .listRowBackground(Color.clear).listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 8, trailing: 4))

            appSection(essential: false)
            appSection(essential: true)
            if hasDraft {
                Section("Auswahl prüfen") {
                    Text("\(selection.applicationTokens.count) Apps ausgewählt")
                    Button(choosingEssential ? "Als Pflicht-Apps merken" : "Zur Sperrliste hinzufügen") {
                        let draft = selection, essential = choosingEssential
                        model.run {
                            try await model.addApps(draft, essential: essential)
                            hasDraft = false
                        }
                    }
                    Button("Auswahl verwerfen") { hasDraft = false }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(ZStack { OmenTheme.graphite; StarBackdrop() }.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .onAppear { appeared = true }
        .navigationTitle("Apps").navigationBarTitleDisplayMode(.inline)
        .overlay(alignment: .bottom) {
            if toast { BlockToast(text: "Gesperrt.", colour: OmenTheme.screenTime).padding(.bottom, 18).transition(.move(edge: .bottom).combined(with: .opacity)) }
        }
        .onChange(of: blockedCount) { old, new in
            guard new > old else { return }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { toast = true }
            Task {
                try? await Task.sleep(nanoseconds: 1_900_000_000)
                withAnimation(.easeIn(duration: 0.3)) { toast = false }
            }
        }
        .sensoryFeedback(.success, trigger: toast) { _, shown in shown }
        .familyActivityPicker(isPresented: $showPicker, selection: $selection)
        .onChange(of: showPicker) { _, visible in
            if !visible { hasDraft = !selection.applicationTokens.isEmpty || !selection.categoryTokens.isEmpty || !selection.webDomainTokens.isEmpty }
        }
        .alert("App freigeben", isPresented: Binding(get: { removing != nil || unblocking != nil },
                                                     set: { if !$0 { removing = nil; unblocking = nil; password = "" } })) {
            SecureField("Passwort der Vertrauensperson", text: $password)
            Button("Sperre entfernen", role: .destructive) {
                let token = removing, bundle = unblocking, value = password
                removing = nil; unblocking = nil; password = ""
                if let token { model.run { try await model.removeApp(token, essential: false, password: value) } }
                if let bundle { model.run { try await model.unblockBundle(bundle, password: value) } }
            }
            Button("Abbrechen", role: .cancel) { removing = nil; unblocking = nil; password = "" }
        } message: {
            Text(unblocking.map { AppCatalog.name(of: $0) + " wird wieder nutzbar." } ?? "Die App wird wieder nutzbar.")
        }
    }

    /// Ohne Bildschirmzeit-Zugriff lässt sich keine App sperren: der Knopf holt ihn.
    private var accessCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Zuerst die Bildschirmzeit erlauben", systemImage: "hourglass")
                .font(.system(.title3, design: .rounded).weight(.bold)).foregroundStyle(Color.white)
            Text("Ohne diesen Zugriff kann Poleward keine App sperren. iOS fragt einmal nach.")
                .font(.subheadline).foregroundStyle(OmenTheme.steel).fixedSize(horizontal: false, vertical: true)
            Button {
                model.run { try await model.authorizeApps() }
            } label: {
                Text("Bildschirmzeit erlauben").font(.headline).foregroundStyle(OmenTheme.graphite)
                    .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent).buttonBorderShape(.roundedRectangle(radius: 14)).tint(OmenTheme.screenTime)
        }
        .padding(18)
        .background(OmenTheme.screenTime.opacity(0.16), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(OmenTheme.screenTime.opacity(0.7), lineWidth: 1.2) }
    }

    @ViewBuilder private func appSection(essential: Bool) -> some View {
        Section {
            if let apps = try? model.selectedApps(essential: essential) {
                ForEach(Array(apps), id: \.self) { token in
                    Label(token)
                        .swipeActions {
                            Button("Entfernen") {
                                if essential { model.run { try await model.removeApp(token, essential: true, password: "") } }
                                else { removing = token }
                            }.tint(.red)
                        }
                }
            }
            Button(essential ? "Pflicht-Apps auswählen" : "Andere App im Fenster von iOS auswählen") {
                choosingEssential = essential
                selection = FamilyActivitySelection()
                hasDraft = false
                if model.appAccess { showPicker = true }
                else { model.run { try await model.authorizeApps() } }
            }.disabled(model.state?.policy.adminInitialized != true)
        } header: { Text(essential ? "Pflicht-Apps" : "Jede andere App") } footer: {
            Text(essential ? "Apps, die immer erreichbar bleiben müssen. Zum Streichen nach links wischen."
                           : "iOS zeigt hier alle installierten Apps. Zum Freigeben nach links wischen; das braucht das Passwort der Vertrauensperson.")
        }
    }
}

/// Eine Gruppe des Katalogs als farbige Karte: Symbol, Titel, Zweck, die Apps als Felder zum Anwählen,
/// und ein Knopf, der die Auswahl sperrt. Gesperrte Apps tragen ein Schloss; Antippen fragt nach dem Passwort.
struct CatalogCard: View {
    var group: CatalogGroup
    var colour: Color
    var symbol: String
    var blocked: Set<String>
    @Binding var picked: Set<String>
    var enabled: Bool
    var block: ([String]) -> Void
    var unblock: (String) -> Void

    private var free: [String] { group.apps.map { $0.bundle }.filter { !blocked.contains($0) } }
    private var chosen: [String] { free.filter { picked.contains($0) } }
    private var blockedHere: Int { group.apps.count - free.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.title2.weight(.semibold)).foregroundStyle(colour)
                    .symbolEffect(.pulse, options: .repeating)
                    .frame(width: 54, height: 54)
                    .background(colour.opacity(0.18), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(group.title).font(.system(.title2, design: .rounded).weight(.bold)).foregroundStyle(Color.white)
                    Text("\(blockedHere) von \(group.apps.count) gesperrt").font(.footnote.weight(.semibold)).foregroundStyle(colour)
                }
                Spacer(minLength: 0)
            }
            Text(group.subtitle).font(.subheadline).foregroundStyle(OmenTheme.steel).fixedSize(horizontal: false, vertical: true)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
                ForEach(group.apps) { app in
                    chip(app)
                }
            }
            HStack(spacing: 10) {
                Button(chosen.count == free.count && !free.isEmpty ? "Auswahl aufheben" : "Alle wählen") {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                        if chosen.count == free.count { picked.subtract(free) } else { picked.formUnion(free) }
                    }
                }
                .buttonStyle(.bordered).tint(colour)
                .disabled(free.isEmpty || !enabled)
                Button {
                    block(chosen)
                } label: {
                    Label(chosen.isEmpty ? "Sperren" : "\(chosen.count) sperren", systemImage: "lock.fill")
                        .font(.subheadline.weight(.bold)).foregroundStyle(OmenTheme.graphite).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(colour)
                .disabled(chosen.isEmpty || !enabled)
            }
        }
        .padding(18)
        .background(
            LinearGradient(colors: [colour.opacity(0.24), OmenTheme.graphiteRaised], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
        .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(colour.opacity(0.5), lineWidth: 1.2) }
        .shadow(color: colour.opacity(0.22), radius: 14)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: blocked)
    }

    private func chip(_ app: CatalogApp) -> some View {
        let locked = blocked.contains(app.bundle)
        let marked = picked.contains(app.bundle)
        return Button {
            if locked { unblock(app.bundle) }
            else {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                    if marked { picked.remove(app.bundle) } else { picked.insert(app.bundle) }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: locked ? "lock.fill" : (marked ? "checkmark.circle.fill" : "plus.circle"))
                    .font(.footnote.weight(.bold))
                Text(app.name).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 0)
            }
            .foregroundStyle(locked ? OmenTheme.graphite : (marked ? Color.white : OmenTheme.ink.opacity(0.85)))
            .padding(.horizontal, 10).frame(minHeight: 44)
            .background(locked ? colour : colour.opacity(marked ? 0.34 : 0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(colour.opacity(marked || locked ? 1 : 0.35), lineWidth: marked ? 1.6 : 1) }
            .shadow(color: colour.opacity(locked || marked ? 0.45 : 0), radius: 7)
            .scaleEffect(marked ? 1.04 : 1)
        }
        .buttonStyle(.plain)
        .disabled(!enabled && !locked)
        .accessibilityLabel(app.name)
        .accessibilityValue(locked ? "Gesperrt" : (marked ? "Angewählt" : "Nicht gesperrt"))
        .accessibilityHint(locked ? "Freigeben braucht das Passwort der Vertrauensperson." : "Wählt die App zum Sperren an.")
    }
}
