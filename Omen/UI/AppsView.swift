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

    var body: some View {
        List {
            Section {
                Text("Wähle zuerst die Pflicht-Apps, die erreichbar bleiben müssen. Danach wählst du einzelne Apps zum Sperren.")
                if !model.appAccess {
                    Button("Bildschirmzeit erlauben") { model.run { try await model.authorizeApps() } }
                }
            } footer: {
                Text("Jede App wählst du selbst im Auswahlfenster von iOS. iOS zeigt Symbol und Namen; Omen erhält nur eine nicht lesbare Kennung und weiss nicht, welche App dahintersteht.")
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
        .navigationTitle("Apps")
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
