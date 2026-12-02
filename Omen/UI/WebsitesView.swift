import SwiftUI

struct WebsitesView: View {
    @EnvironmentObject private var model: AppModel
    @State private var input = ""
    @State private var removing: String?
    @State private var password = ""
    var body: some View {
        List {
            Section {
                GlowHeader(symbol: "globe", color: OmenTheme.layer("1"), motion: .rotate,
                           title: "Websites sperren",
                           text: "\((model.domainCount).formatted()) Websites sind bereits gesperrt. Hier ergänzt du eigene.")
            }
            .listRowBackground(Color.clear)
            Section {
                TextField("Website oder vollständige URL", text: $input).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityLabel("Zusätzlich zu sperrende Website")
                Button("Website sperren", systemImage: "plus.circle.fill") {
                    let value = input
                    model.run { try await model.addWebsite(value); input = "" }
                }.disabled(input.trimmingCharacters(in: .whitespaces).isEmpty || model.state?.policy.adminInitialized != true)
            } header: { Text("Zusätzliche Sperre") } footer: {
                Text("Der Grundschutz ist bereits enthalten. Hier ergänzt du weitere Websites. Gesperrt wird die Domain mit allen Unterseiten und darunterliegenden Unterdomains; www. wird entfernt. Andere Unterdomains bleiben als eigener Zweig erhalten. Casino- und Gaming-Websites trägst du hier selbst ein; dafür liefert Omen keine Liste mit.")
            }
            Section {
                if model.state?.policy.manualDomains.isEmpty != false { Text("Noch keine persönlichen Ergänzungen.").foregroundStyle(.secondary) }
                ForEach(model.state?.policy.manualDomains ?? [], id: \.self) { domain in
                    HStack(spacing: 12) {
                    GlowSymbol(name: "hand.raised.fill", color: OmenTheme.layer(RulePlanner.personalSlot), size: 12, motion: .still)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(domain).font(.body.weight(.medium)).textSelection(.enabled)
                        Text("Für den Safari-Inhaltsblocker gespeichert")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    }
                    .swipeActions {
                        Button("Entfernen") { removing = domain }.tint(.red)
                    }
                }
            } header: { Text("Von dir gewählt") } footer: {
                Text("Zum Entfernen nach links wischen. Das braucht das Passwort der Vertrauensperson. Die ersten \(ShieldEnforcer.maximumFilterDomains) Einträge gelten mit Bildschirmzeit-Zugriff auch in anderen Browsern.")
            }
            Section {
                Text("Die Vertrauensperson kann alle Omen-Sperren gemeinsam öffnen.")
                Text("Eine gespeicherte Domain ist noch kein Nachweis einer Sperre. Den Systemstatus findest du in der Übersicht.")
            }.font(.footnote).foregroundStyle(.secondary)
        }.navigationTitle("Websites")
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
