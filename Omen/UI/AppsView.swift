import FamilyControls
import ManagedSettings
import SwiftUI

/// Apps sperren: zuoberst drei Gruppen bekannter Apps (Social Media, Games, Browser), die sich beim Namen
/// anwählen und sperren lassen. Darunter eine Karte für jede andere App über das Auswahlfenster von iOS.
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
        case "entertainment": return Color(red: 0.2, green: 0.84, blue: 0.86)
        default: return OmenTheme.words
        }
    }

    static func symbol(_ group: String) -> String {
        switch group {
        case "social": return "bubble.left.and.bubble.right.fill"
        case "games": return "gamecontroller.fill"
        case "entertainment": return "play.tv.fill"
        default: return "globe"
        }
    }

    var body: some View {
        List {
            Section {
                ScreenHeader(title: L("Block apps.", "Apps sperren."), text: L("Pick in the groups what should be blocked. Only your trusted person can unlock it.", "Wähle in den Gruppen an, was gesperrt werden soll. Freigeben kann es nur deine Vertrauensperson."))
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
                                unblock: { bundle in unblocking = bundle },
                                more: openPicker)
                        .staggered(index + 2, shown: appeared)
                }
                othersCard.staggered(AppCatalog.groups.count + 2, shown: appeared)
                Text(L("iOS blocks the apps from the groups and hides them. Check your Home Screen after blocking: if an app is still there and opens, choose it under “More apps”.", "iOS sperrt die Apps aus den Gruppen und blendet sie aus. Prüfe nach dem Sperren den Home-Bildschirm: Ist eine App noch da und lässt sich öffnen, wähle sie über «Weitere Apps»."))
                    .font(.footnote).foregroundStyle(OmenTheme.steel)
            }
            .listRowBackground(Color.clear).listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 8, trailing: 4))

            if hasDraft {
                Section(L("Check selection", "Auswahl prüfen")) {
                    Text(L("\(selection.applicationTokens.count) apps selected", "\(selection.applicationTokens.count) Apps ausgewählt"))
                    Button(L("Block now", "Jetzt sperren")) {
                        let draft = selection
                        model.run {
                            try await model.addApps(draft, essential: false)
                            hasDraft = false
                        }
                    }
                    .font(.body.weight(.semibold))
                    Button(L("Discard selection", "Auswahl verwerfen")) { hasDraft = false }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(ZStack { OmenTheme.graphite; StarBackdrop() }.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .onAppear { appeared = true }
        .navigationTitle("Apps").navigationBarTitleDisplayMode(.inline)
        .overlay(alignment: .bottom) {
            if toast { BlockToast(text: L("Blocked.", "Gesperrt."), colour: OmenTheme.screenTime).padding(.bottom, 18).transition(.move(edge: .bottom).combined(with: .opacity)) }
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
        .alert(L("Unlock app", "App freigeben"), isPresented: Binding(get: { removing != nil || unblocking != nil },
                                                     set: { if !$0 { removing = nil; unblocking = nil; password = "" } })) {
            SecureField(L("Trusted person's password", "Passwort der Vertrauensperson"), text: $password)
            Button(L("Remove block", "Sperre entfernen"), role: .destructive) {
                let token = removing, bundle = unblocking, value = password
                removing = nil; unblocking = nil; password = ""
                if let token { model.run { try await model.removeApp(token, essential: false, password: value) } }
                if let bundle { model.run { try await model.unblockBundle(bundle, password: value) } }
            }
            Button(L("Cancel", "Abbrechen"), role: .cancel) { removing = nil; unblocking = nil; password = "" }
        } message: {
            Text(unblocking.map { AppCatalog.name(of: $0) + L(" can be used again.", " wird wieder nutzbar.") } ?? L("The app can be used again.", "Die App wird wieder nutzbar."))
        }
    }

    /// Ohne Bildschirmzeit-Zugriff lässt sich keine App sperren: der Knopf holt ihn.
    private var accessCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(L("Allow Screen Time first", "Zuerst die Bildschirmzeit erlauben"), systemImage: "hourglass")
                .font(.system(.title3, design: .rounded).weight(.bold)).foregroundStyle(Color.white)
            Text(L("Without this access Poleward cannot block any app. iOS asks once.", "Ohne diesen Zugriff kann Poleward keine App sperren. iOS fragt einmal nach."))
                .font(.subheadline).foregroundStyle(OmenTheme.steel).fixedSize(horizontal: false, vertical: true)
            Button {
                model.run { try await model.authorizeApps() }
            } label: {
                Text(L("Allow Screen Time", "Bildschirmzeit erlauben")).font(.headline).foregroundStyle(OmenTheme.graphite)
                    .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent).buttonBorderShape(.roundedRectangle(radius: 14)).tint(OmenTheme.screenTime)
        }
        .padding(18)
        .background(OmenTheme.screenTime.opacity(0.16), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(OmenTheme.screenTime.opacity(0.7), lineWidth: 1.2) }
    }

    static let othersColour = Color(red: 1.0, green: 0.84, blue: 0.25)

    /// Öffnet das Auswahlfenster von iOS mit allen installierten Apps; ohne Zugriff fragt es zuerst danach.
    private func openPicker() {
        choosingEssential = false
        selection = FamilyActivitySelection()
        hasDraft = false
        if model.appAccess { showPicker = true }
        else { model.run { try await model.authorizeApps() } }
    }

    /// Jede andere App: eine gelbe Karte mit den im Fenster von iOS gewählten Apps.
    private var othersCard: some View {
        let colour = AppsView.othersColour
        let apps: [ApplicationToken] = Array((try? model.selectedApps(essential: false)) ?? [])
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: "square.grid.3x3.fill")
                    .font(.title2.weight(.semibold)).foregroundStyle(colour)
                    .symbolEffect(.pulse, options: .repeating)
                    .frame(width: 54, height: 54)
                    .background(colour.opacity(0.18), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("All other apps", "Alle anderen Apps")).font(.system(.title2, design: .rounded).weight(.bold)).foregroundStyle(Color.white)
                    Text(apps.count == 1 ? L("1 blocked", "1 gesperrt") : L("\(apps.count) blocked", "\(apps.count) gesperrt")).font(.footnote.weight(.semibold)).foregroundStyle(colour)
                }
                Spacer(minLength: 0)
            }
            Text(L("Not in the groups? iOS shows you every app on your iPhone. Whatever you choose there is blocked.", "Nicht in den Gruppen dabei? iOS zeigt dir jede App auf deinem iPhone. Was du dort wählst, ist gesperrt."))
                .font(.subheadline).foregroundStyle(OmenTheme.steel).fixedSize(horizontal: false, vertical: true)
            ForEach(apps, id: \.self) { token in
                HStack(spacing: 10) {
                    Label(token).foregroundStyle(Color.white)
                    Spacer(minLength: 0)
                    Button { removing = token } label: {
                        Image(systemName: "trash").font(.subheadline).foregroundStyle(OmenTheme.steel)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("Remove block", "Sperre entfernen"))
                    .accessibilityHint(L("Needs the trusted person's password.", "Braucht das Passwort der Vertrauensperson."))
                }
                .padding(.leading, 12)
                .background(colour.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            Button(action: openPicker) {
                Label(L("Choose app", "App auswählen"), systemImage: "plus.circle.fill")
                    .font(.subheadline.weight(.bold)).foregroundStyle(OmenTheme.graphite).frame(maxWidth: .infinity, minHeight: 34)
            }
            .buttonStyle(.borderedProminent).tint(colour)
            .disabled(model.state?.policy.adminInitialized != true)
        }
        .padding(18)
        .background(
            LinearGradient(colors: [colour.opacity(0.22), OmenTheme.graphiteRaised], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
        .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(colour.opacity(0.5), lineWidth: 1.2) }
        .shadow(color: colour.opacity(0.2), radius: 14)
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
    /// Öffnet das Auswahlfenster von iOS für Apps, die nicht in der Gruppe stehen.
    var more: () -> Void = {}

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
                    Text(L("\(blockedHere) of \(group.apps.count) blocked", "\(blockedHere) von \(group.apps.count) gesperrt")).font(.footnote.weight(.semibold)).foregroundStyle(colour)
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
                Button(L("More apps", "Weitere Apps"), action: more)
                    .buttonStyle(.bordered).tint(colour)
                Button {
                    block(chosen)
                } label: {
                    Label(chosen.isEmpty ? L("Block", "Sperren") : L("Block \(chosen.count)", "\(chosen.count) sperren"), systemImage: "lock.fill")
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
        .accessibilityValue(locked ? L("Blocked", "Gesperrt") : (marked ? L("Selected", "Angewählt") : L("Not blocked", "Nicht gesperrt")))
        .accessibilityHint(locked ? L("Unlocking needs the trusted person's password.", "Freigeben braucht das Passwort der Vertrauensperson.") : L("Selects the app for blocking.", "Wählt die App zum Sperren an."))
    }
}
