import SwiftUI

struct WebsitesView: View {
    @EnvironmentObject private var model: AppModel
    @State private var input = ""
    @State private var removing: String?
    @State private var password = ""
    /// Kurze Bestätigung nach einer neuen Sperre.
    @State private var toast = false
    var body: some View {
        List {
            Section {
                ScreenHeader(title: "Eigene Sperren.", text: "Sperre Websites, die in keiner Liste stehen. Entfernen kann sie nur deine Vertrauensperson.")
                    .listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 4, trailing: 4))
            }
            Section {
                TextField("Website oder vollständige URL", text: $input).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityLabel("Zusätzlich zu sperrende Website")
                Button("Website sperren", systemImage: "plus.circle.fill") {
                    let value = input
                    model.run { try await model.addWebsite(value); input = "" }
                }.disabled(input.trimmingCharacters(in: .whitespaces).isEmpty || model.state?.policy.adminInitialized != true)
            } header: { Text("Zusätzliche Sperre") } footer: {
                Text("Pornografie und Casino sind bereits gesperrt. Hier ergänzt du weitere Websites. Gesperrt wird die Domain mit allen Unterseiten und darunterliegenden Unterdomains; www. wird entfernt. Andere Unterdomains bleiben als eigener Zweig erhalten. Casino- und Gaming-Websites trägst du hier selbst ein; dafür liefert Poleward keine Liste mit.")
            }
            Section {
                if model.state?.policy.manualDomains.isEmpty != false { Text("Noch keine persönlichen Ergänzungen.").foregroundStyle(.secondary) }
                ForEach(model.state?.policy.manualDomains ?? [], id: \.self) { domain in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(domain).font(.body.weight(.medium)).textSelection(.enabled)
                        Text("Für den Safari-Inhaltsblocker gespeichert")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .swipeActions {
                        Button("Entfernen") { removing = domain }.tint(.red)
                    }
                }
            } header: { Text("Von dir gewählt") } footer: {
                Text("Zum Entfernen nach links wischen. Das braucht das Passwort der Vertrauensperson. Die ersten \(ShieldEnforcer.maximumFilterDomains) Einträge gelten mit Bildschirmzeit-Zugriff auch in anderen Browsern.")
            }
            Section {
                Text("Die Vertrauensperson kann alle Poleward-Sperren gemeinsam öffnen.")
                Text("Eine gespeicherte Domain ist noch kein Nachweis einer Sperre. Den Systemstatus findest du in der Übersicht.")
            }.font(.footnote).foregroundStyle(.secondary)
        }.navigationTitle("Websites").navigationBarTitleDisplayMode(.inline)
        .overlay(alignment: .bottom) {
            if toast { BlockToast(text: "Gesperrt.", colour: OmenTheme.words).padding(.bottom, 18).transition(.move(edge: .bottom).combined(with: .opacity)) }
        }
        .onChange(of: model.state?.policy.manualDomains.count ?? 0) { old, new in
            guard new > old else { return }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { toast = true }
            Task {
                try? await Task.sleep(nanoseconds: 1_900_000_000)
                withAnimation(.easeIn(duration: 0.3)) { toast = false }
            }
        }
        .sensoryFeedback(.success, trigger: toast) { _, shown in shown }
        .alert("Sperre entfernen", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil; password = "" } })) {
            SecureField("Passwort der Vertrauensperson", text: $password)
            Button("Entfernen", role: .destructive) {
                let domain = removing, value = password
                removing = nil; password = ""
                if let domain { model.run { try await model.removeWebsite(domain, password: value) } }
            }
            Button("Abbrechen", role: .cancel) { removing = nil; password = "" }
        } message: { Text("\(removing ?? "Diese Website") wird wieder erreichbar.") }
    }
}
