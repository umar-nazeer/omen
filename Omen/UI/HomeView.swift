import SwiftUI

/// Zahlen und Daten der Übersicht, getrennt vom Modell, damit sich die Ansicht mit Beispielwerten prüfen lässt.
struct HomeFigures: Equatable {
    var domains: Int
    var casinoDomains: Int = 0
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
                            release: { password, minutes in
                                model.run { try await model.setReleased(true, password: password, minutes: minutes) }
                            },
                            updateList: { model.run { try await model.updateList() } },
                            reloadSafari: { model.run { try await model.reloadSafari() } },
                            openSafari: { SafariSettingsLink.openOrSettings() },
                            allowScreenTime: { model.run { try await model.authorizeApps() } })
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
        return HomeFigures(domains: model.domainCount, casinoDomains: model.casinoCount,
                           manualDomains: state.policy.manualDomains.count,
                           apps: (try? model.selectedApps(essential: false).count) ?? 0,
                           streak: ProtectionStreak.label(days: days),
                           warnings: model.events.filter { $0.level == .warning }.count,
                           listRetrieved: state.baseline.retrievedAt, lastReload: model.lastSafariReload, lastCheck: model.lastListCheck)
    }
}

/// Die Übersicht: ein grosser Satz, was zu tun ist, darunter das O zum Anfassen, die vier Kategorien in ihren
/// Farben, Sperren und Pausieren, Zahlen und Bauteile. Selten Gebrauchtes steht eingeklappt ganz unten.
struct HomeContent: View {
    var snapshot: ProtectionSnapshot
    var figures: HomeFigures
    var relock: () -> Void
    /// Pausiert den Schutz: Passwort der Vertrauensperson und Dauer in Minuten (nil = unbegrenzt).
    var release: (String, Int?) -> Void = { _, _ in }
    var updateList: () -> Void
    var reloadSafari: () -> Void
    var openSafari: () -> Void = {}
    var allowScreenTime: () -> Void = {}
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Im Zeichen angewähltes Bauteil. Reine Darstellung, kein Zustand des Schutzes.
    @State private var selected: String? = nil
    @State private var releasing = false

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                headline
                hero
                if let part = snapshot.parts.first(where: { $0.id == selected }) {
                    PartPanel(part: part, action: PartPanel.suggestion(for: part, openSafari: openSafari,
                                                                   allowScreenTime: allowScreenTime, reloadSafari: reloadSafari))
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
                mainAction
                tiles
                partsCard
                toolsCard
                quietLinks
            }
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 28)
            .frame(maxWidth: 560).frame(maxWidth: .infinity)
        }
        .background(OmenTheme.graphite.ignoresSafeArea())
        .tint(OmenTheme.ice)
        .environment(\.colorScheme, .dark)
        .sheet(isPresented: $releasing) {
            ReleaseSheet { password, minutes in
                releasing = false
                release(password, minutes)
            }
        }
    }

    private func select(_ id: String?) {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { selected = selected == id ? nil : id }
    }

    // MARK: Der grosse Satz

    private var headline: some View {
        let colour = OmenTheme.color(snapshot.tone)
        return VStack(spacing: 10) {
            Text(snapshot.callToAction)
                .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                .multilineTextAlignment(.center)
                .foregroundStyle(OmenTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Label {
                Text(snapshot.headline)
            } icon: {
                Image(systemName: OmenTheme.symbol(snapshot.tone))
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(colour)
            .padding(.horizontal, 14).padding(.vertical, 7)
            .background(colour.opacity(0.14), in: Capsule())
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Zeichen und Kategorien

    private var hero: some View {
        let colour = selected.map { OmenTheme.layer($0) } ?? OmenTheme.color(snapshot.tone)
        return VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [colour.opacity(0.3), colour.opacity(0)], center: .center, startRadius: 12, endRadius: 160))
                    .frame(width: 320, height: 320)
                OmenMark(snapshot: snapshot, highlight: selected, onSelect: { id in select(id ?? selected) })
                    .frame(width: 214, height: 214)
            }
            .frame(height: 244)
            .accessibilityHidden(true)
            CategoryChips(snapshot: snapshot, selected: selected, select: { id in select(id) })
            Text(snapshot.explanation).font(.subheadline).multilineTextAlignment(.center)
                .foregroundStyle(OmenTheme.steel).fixedSize(horizontal: false, vertical: true)
            // Der Zähler steht nur neben einem bestätigten Schutz.
            if let streak = figures.streak, snapshot.tone == .confirmed {
                Text(streak).font(.subheadline.weight(.semibold)).foregroundStyle(OmenTheme.color(.confirmed))
                    .padding(.horizontal, 16).padding(.vertical, 9)
                    .background(OmenTheme.color(.confirmed).opacity(0.14), in: Capsule())
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Sperren und Pausieren

    @ViewBuilder private var mainAction: some View {
        if snapshot.canRelock {
            Button(action: relock) {
                Label("Schutz wieder aktivieren", systemImage: "lock.fill").font(.headline)
                    .foregroundStyle(OmenTheme.graphite).frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.borderedProminent).buttonBorderShape(.roundedRectangle(radius: 16))
        } else if snapshot.phase == .locked {
            Button { releasing = true } label: {
                Label("Schutz pausieren", systemImage: "lock.open").font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.bordered).buttonBorderShape(.roundedRectangle(radius: 16))
            .accessibilityHint("Fragt nach dem Passwort der Vertrauensperson und der Dauer.")
        }
    }

    // MARK: Zahlen

    private var tiles: some View {
        let columns = dynamicTypeSize.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.flexible(), spacing: 10), GridItem(.flexible())]
        return LazyVGrid(columns: columns, spacing: 10) {
            tile(figures.domains.formatted(.number), "Pornografie-Websites gesperrt", OmenTheme.porn)
            tile(figures.casinoDomains.formatted(.number), "Casino-Websites gesperrt", OmenTheme.casino)
            tile(figures.manualDomains.formatted(.number), figures.manualDomains == 1 ? "eigene Website" : "eigene Websites", OmenTheme.words)
            tile(figures.apps.formatted(.number), figures.apps == 1 ? "gesperrte App" : "gesperrte Apps", OmenTheme.screenTime)
        }
    }

    private func tile(_ value: String, _ label: String, _ colour: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value).font(.system(.title2, design: .rounded).weight(.bold)).foregroundStyle(colour)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.caption).foregroundStyle(OmenTheme.steel).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 70, alignment: .topLeading).padding(14)
        .background(OmenTheme.graphiteRaised, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(colour.opacity(0.35), lineWidth: 1) }
        .accessibilityElement(children: .combine)
    }

    // MARK: Bauteile

    private var partsCard: some View {
        GraphiteCard {
            Text("Bauteile").font(.headline).foregroundStyle(OmenTheme.ink)
            ForEach(snapshot.parts) { part in
                Button { select(part.id) } label: {
                    StatusLine(title: part.title, detail: part.detail, tone: part.tone, layer: OmenTheme.layer(part.id))
                        .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Zeigt, wozu dieses Bauteil dient.")
            }
            Rectangle().fill(OmenTheme.line).frame(height: 1).accessibilityHidden(true)
            NavigationLink { ProtectionDetailView() } label: { row("circle.hexagongrid", "Bauteile ansehen und anfassen", snapshot.openSummary) }
                .buttonStyle(.plain)
        }
    }

    // MARK: Aktualisieren

    private var toolsCard: some View {
        GraphiteCard {
            Button(action: updateList) { row("arrow.down.circle", "Sperrliste aktualisieren", date("Stand", figures.listRetrieved), chevron: false) }
                .buttonStyle(.plain)
            Button(action: reloadSafari) {
                row("arrow.clockwise", "Safari-Regeln neu laden", date("Zuletzt übernommen", figures.lastReload) ?? "Noch nicht bestätigt", chevron: false)
            }.buttonStyle(.plain)
        }
    }

    // MARK: Selten gebraucht

    private var quietLinks: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 4) {
                NavigationLink { PasswordView() } label: { quiet("Passwort ändern") }
                NavigationLink { JournalView() } label: { quiet(figures.warnings == 0 ? "Protokoll" : "Protokoll (\(figures.warnings) Warnungen)") }
                NavigationLink { LimitsView() } label: { quiet("Reichweite und Datenschutz") }
            }
            .padding(.top, 6)
        } label: {
            Text("Weitere Einstellungen").font(.footnote).foregroundStyle(OmenTheme.steel)
        }
        .tint(OmenTheme.steel)
        .padding(.horizontal, 6)
    }

    private func quiet(_ title: String) -> some View {
        HStack {
            Text(title).font(.footnote).foregroundStyle(OmenTheme.steel)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(OmenTheme.line).accessibilityHidden(true)
        }
        .frame(minHeight: 44).contentShape(Rectangle())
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

/// Die vier Kategorien als farbige Felder. Antippen wählt das erste Bauteil der Kategorie im Zeichen an.
struct CategoryChips: View {
    var snapshot: ProtectionSnapshot
    var selected: String?
    var select: (String) -> Void

    /// Je Kategorie die Kennung ihres ersten Bauteils, in fester Reihenfolge.
    private var leaders: [PartStatus] {
        var seen: Set<String> = []
        var result: [PartStatus] = []
        for part in snapshot.parts {
            let name = OmenTheme.category(part.id)
            if seen.insert(name).inserted { result.append(part) }
        }
        return result
    }

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8)], spacing: 8) {
            ForEach(leaders) { part in
                chip(part)
            }
        }
    }

    private func chip(_ part: PartStatus) -> some View {
        let name = OmenTheme.category(part.id)
        let colour = OmenTheme.layer(part.id)
        let members = snapshot.parts.filter { OmenTheme.category($0.id) == name }
        let active = selected.map { OmenTheme.category($0) == name } ?? false
        let complete = members.allSatisfy { $0.seated && $0.tone != .fault }
        return Button { select(part.id) } label: {
            HStack(spacing: 8) {
                Circle().fill(colour).frame(width: 10, height: 10)
                    .shadow(color: colour.opacity(active ? 1 : 0.5), radius: active ? 7 : 3)
                Text(name).font(.footnote.weight(.semibold)).foregroundStyle(OmenTheme.ink)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Image(systemName: complete ? "checkmark" : "exclamationmark")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(complete ? colour : OmenTheme.color(.fault))
            }
            .padding(.horizontal, 12).frame(minHeight: 44)
            .background(colour.opacity(active ? 0.24 : 0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(colour.opacity(active ? 0.95 : 0.35), lineWidth: active ? 1.5 : 1)
            }
            .shadow(color: colour.opacity(active ? 0.45 : 0), radius: 10)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityValue(complete ? "Aktiv" : "Unvollständig")
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// Schutz pausieren: Passwort der Vertrauensperson und Dauer. Erst das Modell entscheidet, ob das Passwort stimmt.
struct ReleaseSheet: View {
    var confirm: (String, Int?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    /// Dauer in Minuten; 0 steht für unbegrenzt.
    @State private var minutes = 15

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("Passwort der Vertrauensperson", text: $password)
                        .textContentType(.password)
                    Picker("Dauer", selection: $minutes) {
                        Text("15 Minuten").tag(15)
                        Text("1 Stunde").tag(60)
                        Text("4 Stunden").tag(240)
                        Text("Unbegrenzt").tag(0)
                    }
                } footer: {
                    Text("Die Pause öffnet alle gesperrten Websites und Apps gleichzeitig. Nach Ablauf sperrt Omen wieder: die Bildschirmzeit sofort, Safari beim nächsten Öffnen von Omen.")
                }
                Section {
                    Button("Jetzt pausieren", role: .destructive) {
                        let value = password
                        let duration = minutes
                        password = ""
                        confirm(value, duration == 0 ? nil : duration)
                    }
                    .disabled(password.isEmpty)
                }
            }
            .navigationTitle("Schutz pausieren").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { password = ""; dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
