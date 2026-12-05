import SwiftUI

/// Lokales Protokoll: Freigaben, Passwortereignisse und abgeschaltete Schutzbausteine.
struct JournalView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        List {
            if model.events.isEmpty {
                Text("Noch keine Einträge.").foregroundStyle(.secondary)
            }
            ForEach(model.events) { event in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: event.level == .warning ? "exclamationmark.triangle.fill" : "checkmark.circle")
                        .foregroundStyle(event.level == .warning ? .orange : OmenTheme.accent)
                        .accessibilityLabel(event.level == .warning ? "Warnung" : "Hinweis")
                    VStack(alignment: .leading, spacing: 4) {
                        Text(event.text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                        Text(event.date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Section {
                Text("Das Protokoll bleibt auf diesem iPhone. Poleward erkennt abgeschaltete Bausteine erst beim nächsten Öffnen der App. Wird Poleward gelöscht, geht das Protokoll verloren; die erneute Einrichtung wird dann als Warnung vermerkt.")
            }.font(.footnote).foregroundStyle(.secondary)
        }.navigationTitle("Protokoll")
    }
}
