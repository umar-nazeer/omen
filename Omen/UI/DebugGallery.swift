#if DEBUG
import SwiftUI

/// Bildschirme mit Beispielzuständen für automatische Bildschirmfotos im Simulator.
/// Nur im Debug-Build und nur mit dem Startargument `-OmenGalerie <Name>`. Keine Gerätedaten, keine Sperren.
struct DebugGallery: View {
    /// Name der gewünschten Szene aus den Startargumenten, sonst nil.
    static var requested: String? { UserDefaults.standard.string(forKey: "OmenGalerie") }

    var name: String

    var body: some View {
        switch name {
        case "stoerung": card(.sample(disabled: ["2"]))
        case "systemoffen": card(.sample(screenTime: false))
        case "freigabe": card(.sample(paused: true, releasedUntil: Date().addingTimeInterval(900)))
        case "abgelaufen": card(.sample(paused: true, releasedUntil: Date().addingTimeInterval(-60)))
        case "neu": card(.sample(disabled: ["1", "2", "3", "personal"], screenTime: false, initialized: false))
        case "bauteile": parts(.sample(disabled: ["2"]))
        case "bauteile-ok": parts(.sample())
        case "verwaltung": rows
        default: card(.sample())
        }
    }

    private func card(_ snapshot: ProtectionSnapshot) -> some View {
        NavigationStack {
            ScrollView { ProtectionStatusCard(snapshot: snapshot, relock: {}).padding(20) }
                .background(Color(uiColor: .systemGroupedBackground))
                .navigationTitle("Übersicht")
        }
    }

    private func parts(_ snapshot: ProtectionSnapshot) -> some View {
        NavigationStack {
            ProtectionPartsList(snapshot: snapshot)
                .navigationTitle("Bauteile")
                .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var rows: some View {
        NavigationStack {
            Form {
                Section { ProtectionStatusRow(snapshot: .sample()) }
                Section { ProtectionStatusRow(snapshot: .sample(paused: true, releasedUntil: Date().addingTimeInterval(900))) }
                Section { ProtectionStatusRow(snapshot: .sample(disabled: ["personal"])) }
            }
            .navigationTitle("Verwaltung")
        }
    }
}
#endif
