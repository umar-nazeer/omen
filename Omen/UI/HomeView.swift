import SwiftUI

/// Zahlen und Daten der Übersicht, getrennt vom Modell, damit sich die Ansicht mit Beispielwerten prüfen lässt.
struct HomeFigures: Equatable {
    var domains: Int
    var manualDomains: Int
    var apps: Int
    /// Zähler der laufenden Sperre als Satz; nil während einer Freigabe oder ohne bekannten Beginn.
    var streak: String?
    var warnings: Int
    var listRetrieved: Date?
    var lastReload: Date?
    var lastCheck: Date?
}

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        Group {
            if let state = model.state, let snapshot = model.snapshot() {
                HomeContent(snapshot: snapshot, figures: figures(state),
                            relock: { model.run { try await model.setReleased(false, password: "") } },
                            updateList: { model.run { try await model.updateList() } },
                            reloadSafari: { model.run { try await model.reloadSafari() } })
            } else {
                OmenTheme.graphite.ignoresSafeArea()
            }
        }
        .navigationTitle("Übersicht").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("OMEN").font(.headline).tracking(5).accessibilityLabel("Omen").accessibilityAddTraits(.isHeader)
            }
        }
    }

    private func figures(_ state: SavedState) -> HomeFigures {
        let days = ProtectionStreak.days(since: state.policy.protectedSince, paused: state.policy.paused)
        return HomeFigures(domains: model.domainCount, manualDomains: state.policy.manualDomains.count,
                           apps: (try? model.selectedApps(essential: false).count) ?? 0,
                           streak: ProtectionStreak.label(days: days),
                           warnings: model.events.filter { $0.level == .warning }.count,
                           listRetrieved: state.baseline.retrievedAt, lastReload: model.lastSafariReload, lastCheck: model.lastListCheck)
    }
}

/// Die Übersicht: oben das O mit dem Zustand als Satz, darunter Zähler, Bestand und Bauteile.
/// Das O und sein Schein folgen allein dem bestätigten Zustand.
struct HomeContent: View {
    var snapshot: ProtectionSnapshot
    var figures: HomeFigures
    var relock: () -> Void
    var updateList: () -> Void
    var reloadSafari: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                hero
                if snapshot.canRelock {
                    Button(action: relock) {
                        Label("Alle Omen-Sperren aktivieren", systemImage: "lock.fill").font(.headline)
                            .foregroundStyle(OmenTheme.graphite).frame(maxWidth: .infinity, minHeight: 52)
                    }
                    .buttonStyle(.borderedProminent).buttonBorderShape(.roundedRectangle(radius: 16))
                }
                tiles
                partsCard
                moreCard
            }
            .padding(.horizontal, 20).padding(.bottom, 28)
            .frame(maxWidth: 560).frame(maxWidth: .infinity)
        }
        .background(OmenTheme.graphite.ignoresSafeArea())
        .tint(OmenTheme.ice)
        .environment(\.colorScheme, .dark)
    }

    // MARK: Zustand

    private var hero: some View {
        let colour = OmenTheme.color(snapshot.tone)
        return VStack(spacing: 16) {
            NavigationLink {
                ProtectionDetailView()
            } label: {
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [colour.opacity(0.26), colour.opacity(0)], center: .center, startRadius: 12, endRadius: 150))
                        .frame(width: 300, height: 300)
                    OmenMark(snapshot: snapshot).frame(width: 204, height: 204)
                }
                .frame(height: 232)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Bauteile ansehen")
            .accessibilityValue(snapshot.openSummary)

            Label {
                Text(snapshot.headline).foregroundStyle(OmenTheme.ink)
            } icon: {
                Image(systemName: OmenTheme.symbol(snapshot.tone)).foregroundStyle(colour)
            }
            .font(.title2.bold())
            .accessibilityAddTraits(.isHeader)
            Text(snapshot.explanation).font(.subheadline).multilineTextAlignment(.center)
                .foregroundStyle(OmenTheme.steel).fixedSize(horizontal: false, vertical: true)
            // Der Zähler steht nur neben einem bestätigten Schutz.
            if let streak = figures.streak, snapshot.tone == .confirmed {
                Text(streak).font(.subheadline.weight(.semibold)).foregroundStyle(colour)
                    .padding(.horizontal, 16).padding(.vertical, 9)
                    .background(colour.opacity(0.14), in: Capsule())
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Zahlen

    private var tiles: some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            tile(figures.domains.formatted(.number), "Websites in der Sperrliste")
            tile(figures.manualDomains.formatted(.number), figures.manualDomains == 1 ? "eigene Website" : "eigene Websites")
            tile(figures.apps.formatted(.number), figures.apps == 1 ? "gesperrte App" : "gesperrte Apps")
        }
    }

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value).font(.system(.title2, design: .rounded).weight(.bold)).foregroundStyle(OmenTheme.ink)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.caption).foregroundStyle(OmenTheme.steel).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 76, alignment: .topLeading).padding(14)
        .background(OmenTheme.graphiteRaised, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(OmenTheme.line, lineWidth: 1) }
        .accessibilityElement(children: .combine)
    }

    // MARK: Bauteile

    private var partsCard: some View {
        GraphiteCard {
            Text("Bauteile").font(.headline).foregroundStyle(OmenTheme.ink)
            ForEach(snapshot.parts) { part in
                StatusLine(title: part.title, detail: part.detail, tone: part.tone, layer: OmenTheme.layer(part.id))
            }
            Rectangle().fill(OmenTheme.line).frame(height: 1).accessibilityHidden(true)
            NavigationLink { ProtectionDetailView() } label: { row("circle.hexagongrid", "Alle Bauteile ansehen", snapshot.openSummary) }
                .buttonStyle(.plain)
        }
    }

    // MARK: Weiteres

    private var moreCard: some View {
        GraphiteCard {
            NavigationLink { JournalView() } label: {
                row("list.bullet.rectangle", "Protokoll", figures.warnings == 0 ? "Keine Warnungen" : "\(figures.warnings) Warnungen")
            }.buttonStyle(.plain)
            NavigationLink { LimitsView() } label: { row("info.circle", "Was Omen leisten kann", nil) }.buttonStyle(.plain)
            Rectangle().fill(OmenTheme.line).frame(height: 1).accessibilityHidden(true)
            Button(action: updateList) { row("arrow.down.circle", "Sperrliste aktualisieren", date("Stand", figures.listRetrieved), chevron: false) }
                .buttonStyle(.plain)
            Button(action: reloadSafari) {
                row("arrow.clockwise", "Safari-Regeln neu laden", date("Zuletzt übernommen", figures.lastReload) ?? "Noch nicht bestätigt", chevron: false)
            }.buttonStyle(.plain)
        }
    }

    private func date(_ prefix: String, _ value: Date?) -> String? {
        value.map { prefix + ": " + $0.formatted(date: .abbreviated, time: .shortened) }
    }

    private func row(_ symbol: String, _ title: String, _ detail: String?, chevron: Bool = true) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(OmenTheme.ice).frame(width: 22)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(OmenTheme.ink)
                if let detail {
                    Text(detail).font(.footnote).foregroundStyle(OmenTheme.steel).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            if chevron {
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(OmenTheme.steel).accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }
}
