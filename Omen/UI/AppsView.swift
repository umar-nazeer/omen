import FamilyControls
import ManagedSettings
import SwiftUI

struct AppsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var selection = FamilyActivitySelection()
    @State private var choosingEssential = false
    @State private var showPicker = false
    @State private var hasDraft = false
    @State private var removing: ApplicationToken?
    @State private var password = ""
    /// Kurze Bestätigung nach einer neuen Sperre.
    @State private var toast = false

    private var blockedCount: Int { (try? model.selectedApps(essential: false).count) ?? 0 }

    var body: some View {
        List {
            Section {
                ScreenHeader(title: "Apps sperren.", text: "Manche Apps zeigen dieselben Inhalte wie die gesperrten Websites. Wähle sie hier aus.")
                    .listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 4, trailing: 4))
            }
            suggestions
            Section {
                Text("Wähle zuerst die Pflicht-Apps, die erreichbar bleiben müssen. Danach wählst du einzelne Apps zum Sperren.")
                if !model.appAccess {
                    Button("Bildschirmzeit erlauben") { model.run { try await model.authorizeApps() } }
                }
            } footer: {
                Text("Jede App wählst du selbst im Auswahlfenster von iOS. iOS zeigt Symbol und Namen; Poleward erhält nur eine nicht lesbare Kennung und weiss nicht, welche App dahintersteht.")
            }
            appSection(essential: true)
            appSection(essential: false)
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
        .alert("App freigeben", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil; password = "" } })) {
            SecureField("Passwort der Vertrauensperson", text: $password)
            Button("Aus Sperrliste entfernen", role: .destructive) {
                let token = removing, value = password
                removing = nil; password = ""
                if let token { model.run { try await model.removeApp(token, essential: false, password: value) } }
            }
            Button("Abbrechen", role: .cancel) { removing = nil; password = "" }
        } message: { Text("Die App wird wieder nutzbar.") }
    }

    /// Apps, in denen die gesperrten Inhalte trotzdem auftauchen. Poleward nennt sie nur beim Namen:
    /// auswählen muss sie der Nutzer im Fenster von iOS, weil iOS keine Vorauswahl erlaubt.
    private static let suggested: [(name: String, symbol: String, reason: String, colour: Color)] = [
        ("Reddit", "bubble.left.and.bubble.right.fill", "Foren mit frei zugänglichen Inhalten für Erwachsene.", OmenTheme.porn),
        ("X", "at", "Erlaubt Pornografie ausdrücklich.", OmenTheme.porn),
        ("Telegram", "paperplane.fill", "Kanäle und Gruppen ohne Filter.", OmenTheme.words),
        ("Discord", "headphones", "Server mit Kanälen für Erwachsene.", OmenTheme.words),
        ("Snapchat", "camera.fill", "Private Bilder und bezahlte Inhalte.", OmenTheme.screenTime),
        ("Chrome, Firefox, Edge", "globe", "Dort greift nur Apples Filter, nicht deine Listen. Ohne diese Browser bleibt Safari der einzige Weg.", OmenTheme.casino)
    ]

    private var suggestions: some View {
        Section {
            ForEach(AppsView.suggested, id: \.name) { item in
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: item.symbol)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(item.colour)
                        .symbolEffect(.pulse, options: .repeating)
                        .frame(width: 40, height: 40)
                        .background(item.colour.opacity(0.16), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.name).font(.body.weight(.semibold))
                        Text(item.reason).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, 2)
                .accessibilityElement(children: .combine)
            }
            Button("Diese Apps jetzt auswählen", systemImage: "hand.tap.fill") {
                choosingEssential = false
                selection = FamilyActivitySelection()
                hasDraft = false
                showPicker = true
            }
            .font(.body.weight(.semibold))
            .disabled(!model.appAccess || model.state?.policy.adminInitialized != true)
        } header: { Text("Oft betroffen") } footer: {
            Text("Tippe im Auswahlfenster von iOS die genannten Apps an. Poleward kann sie nicht selbst auswählen: iOS lässt das nur dich tun.")
        }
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
            Button(essential ? "Pflicht-Apps auswählen" : "Weitere Apps auswählen") {
                choosingEssential = essential
                selection = FamilyActivitySelection()
                hasDraft = false
                showPicker = true
            }.disabled(!model.appAccess || model.state?.policy.adminInitialized != true)
        } header: { Text(essential ? "1 · Pflicht-Apps" : "2 · Gemeinsame Sperrliste") } footer: {
            Text(essential ? "Zum Streichen nach links wischen." : "Zum Freigeben einer App nach links wischen. Das braucht das Passwort der Vertrauensperson.")
        }
    }
}
