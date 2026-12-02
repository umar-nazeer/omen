import SwiftUI

/// Die Bauteile des Schutzes einzeln: was jedes leistet und in welchem Zustand es ist.
/// Die Ansicht liest nur. Ansehen ändert keine Berechtigung und keine Sperre.
struct ProtectionDetailView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        Group {
            if let snapshot = model.snapshot() { ProtectionPartsList(snapshot: snapshot) }
        }
        .navigationTitle("Bauteile")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ProtectionPartsList: View {
    var snapshot: ProtectionSnapshot
    /// Im Zeichen hervorgehobenes Bauteil. Reine Darstellung, kein Zustand des Schutzes.
    @State private var selected: String? = nil

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    OmenMark(snapshot: snapshot, highlight: selected)
                        .frame(maxWidth: 220)
                        .frame(maxWidth: .infinity)
                    Label {
                        Text(snapshot.headline).foregroundStyle(OmenTheme.ink)
                    } icon: {
                        Image(systemName: OmenTheme.symbol(snapshot.tone)).foregroundStyle(OmenTheme.color(snapshot.tone))
                    }
                    .font(.headline)
                    Text(snapshot.openSummary).font(.subheadline).foregroundStyle(OmenTheme.steel)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 8)
                .accessibilityElement(children: .combine)
                .listRowBackground(OmenTheme.graphiteRaised)
            }
            Section {
                ForEach(snapshot.parts) { part in
                    Button {
                        selected = selected == part.id ? nil : part.id
                    } label: {
                        PartRow(part: part, selected: selected == part.id)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected == part.id ? .isSelected : [])
                    .accessibilityHint("Hebt das Bauteil im Zeichen hervor.")
                }
            } header: {
                Text("\(snapshot.parts.count) Bauteile")
            } footer: {
                Text("Die Ringsegmente stehen für die Safari-Erweiterungen, die Umlaufbahn für den Bildschirmzeit-Zugriff. Antippen hebt ein Bauteil im Zeichen hervor. Ansehen ändert keine Berechtigung und keine Sperre.")
            }
        }
    }
}

/// Ein Bauteil: Name, Zustand als Wort und Satz, darunter die Funktion in einem Satz.
private struct PartRow: View {
    var part: PartStatus
    var selected: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Capsule().fill(OmenTheme.layer(part.id)).frame(width: 4, height: 34).accessibilityHidden(true)
            Image(systemName: OmenTheme.symbol(part.tone))
                .foregroundStyle(OmenTheme.listColor(part.tone))
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(part.title).font(.body.weight(.semibold))
                Text("\(part.tone.word): \(part.detail)").font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                Text(part.function).font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if selected {
                Image(systemName: "scope").foregroundStyle(.tint).accessibilityHidden(true)
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}

#if DEBUG
#Preview("Bauteile: ein Segment fehlt") {
    NavigationStack { ProtectionPartsList(snapshot: .sample(disabled: ["2"])).navigationTitle("Bauteile") }
}

#Preview("Bauteile: grosse Schrift, dunkel") {
    NavigationStack { ProtectionPartsList(snapshot: .sample(unconfirmed: ["personal"], screenTime: false)).navigationTitle("Bauteile") }
        .dynamicTypeSize(.accessibility3)
        .preferredColorScheme(.dark)
}
#endif
