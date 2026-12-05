import SwiftUI

/// Die Statuskarte der Übersicht: Zustand als Satz, das O als antippbares Statusobjekt, jedes Bauteil einzeln.
/// Sie liest nur den Schnappschuss des Modells. Erst eine bestätigte Änderung bewegt das Zeichen;
/// nach einer abgelehnten Passworteingabe bleibt die Karte, wie sie war.
struct ProtectionStatusCard: View {
    var snapshot: ProtectionSnapshot
    /// Hebt eine Freigabe auf. Sperren stärkt den Schutz und braucht kein Passwort.
    var relock: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .title2) private var markSize: CGFloat = 104

    var body: some View {
        GraphiteCard {
            VStack(alignment: .leading, spacing: 8) {
                Label {
                    Text(snapshot.headline)
                } icon: {
                    Image(systemName: OmenTheme.symbol(snapshot.tone)).foregroundStyle(OmenTheme.color(snapshot.tone))
                }
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
                Text(snapshot.explanation).font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if snapshot.canRelock {
                Button(L("Turn on all Poleward blocks", "Alle Poleward-Sperren aktivieren"), systemImage: "lock.fill", action: relock)
                    .buttonStyle(.bordered)
            }
            NavigationLink {
                ProtectionDetailView()
            } label: {
                markRow
            }
            .buttonStyle(.plain)
            Rectangle().fill(OmenTheme.line).frame(height: 1).accessibilityHidden(true)
            ForEach(snapshot.parts) { part in
                StatusLine(title: part.title, detail: part.detail, tone: part.tone, layer: OmenTheme.layer(part.id))
            }
        }
    }

    /// Bei sehr grosser Schrift steht das Zeichen über seiner Beschriftung statt daneben.
    private var markRow: some View {
        let large = dynamicTypeSize.isAccessibilitySize
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 16))
        let side = min(markSize, 150)
        return layout {
            OmenMark(snapshot: snapshot).frame(width: side, height: side)
            VStack(alignment: .leading, spacing: 4) {
                Text(L("View parts", "Bauteile ansehen")).font(.headline)
                Text(snapshot.openSummary).font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !large {
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// Kompakte Statuszeile für Formulare: das Zeichen, daneben Zustand und Erklärung als Text.
/// In der Verwaltung zeigt sie, was eine Eingabe bewirkt hat: erst die bestätigte Änderung bewegt das Zeichen.
struct ProtectionStatusRow: View {
    var snapshot: ProtectionSnapshot
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let large = dynamicTypeSize.isAccessibilitySize
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 14))
        layout {
            OmenMark(snapshot: snapshot).frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 3) {
                Label {
                    Text(snapshot.headline).foregroundStyle(OmenTheme.ink)
                } icon: {
                    Image(systemName: OmenTheme.symbol(snapshot.tone)).foregroundStyle(OmenTheme.color(snapshot.tone))
                }
                .font(.headline)
                Text(snapshot.explanation).font(.footnote).foregroundStyle(OmenTheme.steel)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .listRowBackground(OmenTheme.graphiteRaised)
    }
}

#if DEBUG
private struct StatusCardPreview: View {
    var snapshot: ProtectionSnapshot
    var body: some View {
        NavigationStack {
            ScrollView { ProtectionStatusCard(snapshot: snapshot, relock: {}).padding(20) }
                .background(Color(uiColor: .systemGroupedBackground))
        }
        .environmentObject(AppModel())
    }
}

#Preview("Schutz bestätigt") { StatusCardPreview(snapshot: .sample()) }

#Preview("Ein Segment fehlt") { StatusCardPreview(snapshot: .sample(disabled: ["2"])) }

#Preview("Freigabe mit Endzeit") {
    StatusCardPreview(snapshot: .sample(paused: true, releasedUntil: Date().addingTimeInterval(900)))
}

#Preview("Frist abgelaufen") {
    StatusCardPreview(snapshot: .sample(paused: true, releasedUntil: Date().addingTimeInterval(-60)))
}

#Preview("Noch nicht eingerichtet, kleines iPhone", traits: .fixedLayout(width: 375, height: 667)) {
    StatusCardPreview(snapshot: .sample(disabled: ["1", "2", "3", "personal"], screenTime: false, initialized: false))
}

#Preview("Statuszeile im Formular") {
    Form {
        Section { ProtectionStatusRow(snapshot: .sample()) }
        Section { ProtectionStatusRow(snapshot: .sample(paused: true, releasedUntil: Date().addingTimeInterval(900))) }
        Section { ProtectionStatusRow(snapshot: .sample(disabled: ["personal"])) }
    }
}

#Preview("Grosse Schrift") {
    StatusCardPreview(snapshot: .sample(disabled: ["personal"], screenTime: false))
        .dynamicTypeSize(.accessibility3)
}
#endif
