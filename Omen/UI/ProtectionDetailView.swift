import SwiftUI

/// Die Bauteile des Schutzes zum Anfassen: das O lässt sich kippen und antippen, jedes Bauteil lässt sich
/// anwählen und leuchtet dann in seiner Farbe. Darunter steht, wozu es dient, und was sich gerade tun lässt.
/// Anwählen ändert keine Berechtigung und keine Sperre.
struct ProtectionDetailView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        Group {
            if let snapshot = model.snapshot() {
                ProtectionPartsList(snapshot: snapshot,
                                    openSafari: { SafariSettingsLink.openOrSettings() },
                                    allowScreenTime: { model.run { try await model.authorizeApps() } },
                                    reloadSafari: { model.run { try await model.reloadSafari() } },
                                    busy: model.busy)
            }
        }
        .navigationTitle(L("Parts", "Bauteile"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ProtectionPartsList: View {
    var snapshot: ProtectionSnapshot
    var openSafari: () -> Void = {}
    var allowScreenTime: () -> Void = {}
    var reloadSafari: () -> Void = {}
    var busy: Bool = false
    /// Angewähltes Bauteil. Reine Darstellung, kein Zustand des Schutzes.
    @State private var selected: String? = nil

    /// Ohne Auswahl steht das erste offene Bauteil da, sonst das erste.
    private var current: PartStatus? {
        if let chosen = snapshot.parts.first(where: { $0.id == selected }) { return chosen }
        return snapshot.openParts.first ?? snapshot.parts.first
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                ScreenHeader(title: L("How Poleward protects you.", "So schützt dich Poleward."), text: L("Five parts work together. Tap one and read what it is for.", "Fünf Bauteile greifen ineinander. Tippe eines an und lies, wozu es da ist."))
                stage
                picker
                if let part = current {
                    PartPanel(part: part, action: PartPanel.suggestion(for: part, openSafari: openSafari,
                                                                   allowScreenTime: allowScreenTime, reloadSafari: reloadSafari))
                        .id(part.id)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
                Text(L("Tap a node in the chart or a field. Drag the chart to tilt it. Each node is a part; the needle in the middle holds its course as long as all are active.", "Tippe einen Knoten im Schaubild oder ein Feld an. Ziehe am Schaubild, um es zu kippen. Jeder Knoten ist ein Bauteil; die Nadel in der Mitte hält Kurs, solange alle aktiv sind."))
                    .font(.footnote).foregroundStyle(OmenTheme.steel).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 20).padding(.vertical, 16)
            .frame(maxWidth: 560).frame(maxWidth: .infinity)
        }
        .background(OmenTheme.graphite.ignoresSafeArea())
        .tint(OmenTheme.ice)
        .environment(\.colorScheme, .dark)
    }

    private func select(_ id: String?) {
        guard let id else { return }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { selected = id }
    }

    private var stage: some View {
        let colour = current.map { OmenTheme.layer($0.id) } ?? OmenTheme.ice
        return VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [colour.opacity(0.34), colour.opacity(0)], center: .center, startRadius: 12, endRadius: 170))
                    .frame(width: 340, height: 340)
                LayerChart(snapshot: snapshot, highlight: current?.id, onSelect: { id in select(id) }, busy: busy)
                    .frame(width: 270, height: 270)
            }
            .frame(height: 282)
            .accessibilityHidden(true)
            Label {
                Text(snapshot.headline).foregroundStyle(OmenTheme.ink)
            } icon: {
                Image(systemName: OmenTheme.symbol(snapshot.tone)).foregroundStyle(OmenTheme.color(snapshot.tone))
            }
            .font(.headline)
            Text(snapshot.openSummary).font(.subheadline).foregroundStyle(OmenTheme.steel)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }

    /// Jedes Bauteil als farbiges Feld; das angewählte leuchtet.
    private var picker: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], spacing: 8) {
            ForEach(snapshot.parts) { part in
                partButton(part)
            }
        }
    }

    private func partButton(_ part: PartStatus) -> some View {
        let colour = OmenTheme.layer(part.id)
        let active = current?.id == part.id
        return Button { select(part.id) } label: {
            HStack(spacing: 8) {
                Image(systemName: OmenTheme.symbol(part.tone)).font(.footnote)
                    .foregroundStyle(part.tone == .confirmed ? colour : OmenTheme.color(part.tone))
                Text(part.title.replacingOccurrences(of: "Poleward ", with: ""))
                    .font(.footnote.weight(.semibold)).foregroundStyle(OmenTheme.ink)
                    .lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).frame(minHeight: 48)
            .background(colour.opacity(active ? 0.26 : 0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(colour.opacity(active ? 0.95 : 0.3), lineWidth: active ? 1.5 : 1)
            }
            .shadow(color: colour.opacity(active ? 0.5 : 0), radius: 12)
            .scaleEffect(active ? 1.03 : 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(part.title)
        .accessibilityValue("\(part.tone.word). \(part.detail)")
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// Ein angewähltes Bauteil ausführlich: Kategorie in ihrer Farbe, Zustand, was es tut, wozu es dient,
/// und wenn etwas zu tun ist, der passende Knopf.
struct PartPanel: View {
    struct Action {
        var title: String
        var symbol: String
        var run: () -> Void
    }

    var part: PartStatus
    var action: Action? = nil
    /// In der Übersicht steht hier die Absicht hinter der Kategorie statt der technischen Beschreibung.
    var intent: String? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lit = false

    /// Was sich bei diesem Bauteil gerade tun lässt; nil, wenn nichts zu tun ist.
    static func suggestion(for part: PartStatus, openSafari: @escaping () -> Void, allowScreenTime: @escaping () -> Void,
                       reloadSafari: @escaping () -> Void) -> Action? {
        if part.tone == .released { return nil }
        if part.id == PartStatus.screenTimeID {
            return part.seated ? nil : Action(title: L("Allow Screen Time", "Bildschirmzeit erlauben"), symbol: "hourglass", run: allowScreenTime)
        }
        if !part.seated { return Action(title: L("Turn on in Safari", "In Safari einschalten"), symbol: "safari", run: openSafari) }
        if part.tone == .pending { return Action(title: L("Reload rules", "Regeln neu laden"), symbol: "arrow.clockwise", run: reloadSafari) }
        return nil
    }

    var body: some View {
        let colour = OmenTheme.layer(part.id)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Circle().fill(colour).frame(width: 10, height: 10).shadow(color: colour, radius: lit ? 8 : 3)
                Text(OmenTheme.category(part.id).uppercased()).font(.caption.weight(.bold)).tracking(1.6).foregroundStyle(colour)
            }
            if intent == nil {
                Text(part.title).font(.system(.title3, design: .rounded).weight(.bold)).foregroundStyle(OmenTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let intent {
                Text(intent).font(.body.weight(.medium)).foregroundStyle(OmenTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(part.function).font(.body.weight(.medium)).foregroundStyle(OmenTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if intent == nil, !part.purpose.isEmpty {
                Text(part.purpose).font(.subheadline).foregroundStyle(OmenTheme.steel)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: OmenTheme.symbol(part.tone)).foregroundStyle(OmenTheme.color(part.tone))
                Text("\(part.tone.word): \(part.detail)").font(.footnote).foregroundStyle(OmenTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(OmenTheme.graphite, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            if let action {
                Button(action: action.run) {
                    Label(action.title, systemImage: action.symbol).font(.headline)
                        .foregroundStyle(OmenTheme.graphite).frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent).buttonBorderShape(.roundedRectangle(radius: 14)).tint(colour)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(18)
        .background(
            LinearGradient(colors: [colour.opacity(0.2), OmenTheme.graphiteRaised], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(colour.opacity(lit ? 0.95 : 0.5), lineWidth: 1.5) }
        .shadow(color: colour.opacity(lit ? 0.5 : 0.2), radius: lit ? 18 : 8)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .combine)
        .onAppear {
            guard !OmenTheme.still(reduceMotion) else { return }
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { lit = true }
        }
    }
}

#if DEBUG
#Preview(L("Parts", "Bauteile")) {
    NavigationStack {
        ProtectionPartsList(snapshot: .sample(disabled: ["2"]))
            .navigationTitle(L("Parts", "Bauteile"))
            .navigationBarTitleDisplayMode(.inline)
    }
}
#endif
