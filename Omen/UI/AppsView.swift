import FamilyControls
import ManagedSettings
import SwiftUI

/// Apps sperren. Es gibt nur noch eine Liste: die gesperrten Apps. Sperren geht ohne Passwort,
/// eine App wieder freigeben braucht das Passwort der Vertrauensperson.
struct AppsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var selection = FamilyActivitySelection()
    @State private var showPicker = false
    @State private var hasDraft = false
    @State private var removing: ApplicationToken?
    @State private var password = ""

    private var blocked: [ApplicationToken] { Array((try? model.blockedApps()) ?? []) }
    private var ready: Bool { model.appAccess && model.state?.policy.adminInitialized == true }

    var body: some View {
        List {
            Section {
                GlowHeader(symbol: "lock.app.dashed", color: OmenSymbols.appsColor, motion: .bounce,
                           title: "Apps sperren",
                           text: "Wähle die Apps, die gesperrt sein sollen. Eine gesperrte App öffnet sich erst wieder nach einer Freigabe durch die Vertrauensperson.")
                if !model.appAccess {
                    Button {
                        model.run { try await model.authorizeApps() }
                    } label: {
                        Label("Bildschirmzeit erlauben", systemImage: "hourglass").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .listRowBackground(Color.clear)

            Section {
                if blocked.isEmpty {
                    HStack(spacing: 12) {
                        GlowSymbol(name: "square.dashed", color: OmenTheme.steel, size: 15, motion: .still)
                        Text("Noch keine App gesperrt.").foregroundStyle(.secondary)
                    }
                }
                ForEach(blocked, id: \.self) { token in
                    HStack(spacing: 12) {
                        Label(token).labelStyle(.iconOnly).frame(width: 30, height: 30)
                        Label(token).labelStyle(.titleOnly)
                        Spacer(minLength: 0)
                        GlowSymbol(name: "lock.fill", color: OmenSymbols.appsColor, size: 12, motion: .breathe, halo: false)
                    }
                    .swipeActions {
                        Button("Freigeben") { removing = token }.tint(.red)
                    }
                }
                Button {
                    selection = FamilyActivitySelection()
                    hasDraft = false
                    showPicker = true
                } label: {
                    Label(blocked.isEmpty ? "Apps zum Sperren auswählen" : "Weitere Apps sperren", systemImage: "plus.circle.fill")
                }
                .disabled(!ready)
            } header: {
                Text(blocked.isEmpty ? "Gesperrte Apps" : "Gesperrte Apps · \(blocked.count) von 50")
            } footer: {
                Text("Zum Freigeben einer App nach links wischen. Das braucht das Passwort der Vertrauensperson. iOS zeigt Symbol und Namen; Omen erhält nur eine nicht lesbare Kennung und weiss nicht, welche App dahintersteht.")
            }

            if hasDraft {
                Section("Auswahl prüfen") {
                    Text(selection.applicationTokens.count == 1 ? "1 App ausgewählt" : "\(selection.applicationTokens.count) Apps ausgewählt")
                    Button("Jetzt sperren", systemImage: "lock.fill") {
                        let draft = selection
                        hasDraft = false
                        model.run { try await model.addApps(draft) }
                    }
                    Button("Auswahl verwerfen", role: .cancel) { hasDraft = false }
                }
            }
        }
        .navigationTitle("Apps")
        .animation(.snappy, value: blocked.count)
        .familyActivityPicker(isPresented: $showPicker, selection: $selection)
        .onChange(of: showPicker) { _, visible in
            if !visible { hasDraft = !selection.applicationTokens.isEmpty || !selection.categoryTokens.isEmpty || !selection.webDomainTokens.isEmpty }
        }
        .alert("App freigeben", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil; password = "" } })) {
            SecureField("Passwort der Vertrauensperson", text: $password)
            Button("Freigeben", role: .destructive) {
                let token = removing, value = password
                removing = nil; password = ""
                if let token { model.run { try await model.removeApp(token, password: value) } }
            }
            Button("Abbrechen", role: .cancel) { removing = nil; password = "" }
        } message: { Text("Die App wird wieder nutzbar.") }
    }
}
