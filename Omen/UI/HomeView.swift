import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let state = model.state, let snapshot = model.snapshot() {
                    // Zuerst der lesbare Schutzstatus, dann das O als Statusobjekt, dann jedes Bauteil einzeln.
                    ProtectionStatusCard(snapshot: snapshot) {
                        model.run { try await model.setReleased(false, password: "") }
                    }
                    if !state.policy.adminInitialized {
                        OmenCard {
                            Text("Gemeinsam einrichten").font(.headline)
                            Text("Deine Vertrauensperson legt ihr Passwort fest. Danach aktivierst du die Omen-Erweiterungen in Safari und erlaubst den Bildschirmzeit-Zugriff.").font(.subheadline)
                            NavigationLink("Einrichtung öffnen") { AdministrationView() }
                        }
                    } else if model.safariEnabled != true {
                        Text("Safari: Einstellungen → Apps → Safari → Erweiterungen → alle \(model.slots.count) Omen-Einträge aktivieren. Der genaue Pfad hängt von deiner iOS-Version ab.").font(.footnote).foregroundStyle(.secondary)
                    }
                    baselineCard(state)
                    NavigationLink { JournalView() } label: { Label(journalTitle, systemImage: "list.bullet.rectangle") }
                    NavigationLink { LimitsView() } label: { Label("Was Omen leisten kann", systemImage: "info.circle") }
                }
            }.padding(20)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Übersicht").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("OMEN").font(.headline).tracking(5).accessibilityLabel("Omen").accessibilityAddTraits(.isHeader)
            }
        }
    }

    @ViewBuilder private func baselineCard(_ state: SavedState) -> some View {
        OmenCard {
            Text("Dein Grundschutz").font(.headline)
            HStack(alignment: .firstTextBaseline) { Text(model.domainCount, format: .number).font(.system(.largeTitle, design: .rounded).bold()); Text("Domains im Bestand").foregroundStyle(.secondary) }
            Text("Die Domainliste ist für Safari vorbereitet. Sie erkennt keine neuen, noch nicht gelisteten Websites automatisch.").font(.subheadline)
            Divider()
            LabeledContent("Zusätzliche Websites", value: "\(state.policy.manualDomains.count)")
            Text("Grundbestand abgerufen: \(state.baseline.retrievedAt.formatted(date: .abbreviated, time: .shortened))").font(.footnote).foregroundStyle(.secondary)
            if let last = model.lastSafariReload { Text("Safari-Regeln zuletzt übernommen: \(last.formatted(date: .abbreviated, time: .shortened))").font(.footnote).foregroundStyle(.secondary) }
            else { Text("Noch kein erfolgreicher Safari-Regelabgleich bestätigt.").font(.footnote).foregroundStyle(.secondary) }
            if let check = model.lastListCheck { Text("Liste zuletzt geprüft: \(check.formatted(date: .abbreviated, time: .shortened))").font(.footnote).foregroundStyle(.secondary) }
            if state.policy.adminInitialized {
                Button("Sperrliste jetzt aktualisieren", systemImage: "arrow.down.circle") { model.run { try await model.updateList() } }
                Button("Safari-Regeln neu laden", systemImage: "arrow.clockwise") { model.run { try await model.reloadSafari() } }
            }
        }
    }

    private var journalTitle: String {
        let warnings = model.events.filter { $0.level == .warning }.count
        return warnings == 0 ? "Protokoll" : "Protokoll (\(warnings) Warnungen)"
    }
}
