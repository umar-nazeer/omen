import SwiftUI

/// Zahlen und Daten der Übersicht, getrennt vom Modell, damit sich die Ansicht mit Beispielwerten prüfen lässt.
struct HomeFigures: Equatable {
    var domains: Int
    var casinoDomains: Int = 0
    var manualDomains: Int
    var apps: Int
    /// Anzahl Regeln des Wort-Filters.
    var wordRules: Int = 0
    /// Zähler der laufenden Sperre als Satz; nil während einer Freigabe oder ohne bekannten Beginn.
    var streak: String?
    /// Volle Tage der laufenden Sperre; nil während einer Pause oder ohne bekannten Beginn.
    var days: Int? = nil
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
                            relock: {
                                model.run {
                                    // Ohne Bildschirmzeit-Zugriff greifen die Sperren nicht: iOS fragt hier einmal nach.
                                    if !model.appAccess { try? await model.authorizeApps() }
                                    try await model.setReleased(false, password: "")
                                }
                            },
                            release: { password, minutes in
                                model.run { try await model.setReleased(true, password: password, minutes: minutes) }
                            },
                            updateList: { model.run { try await model.updateList() } },
                            reloadSafari: { model.run { try await model.reloadSafari() } },
                            openSafari: { SafariSettingsLink.openOrSettings() },
                            allowScreenTime: { model.run { try await model.authorizeApps() } },
                            busy: model.busy,
                            passwordMissing: { model.message = L("Please set a password first.", "Bitte lege zuerst ein Passwort fest.") },
                            passwordExists: model.credentialExists)
            } else {
                OmenTheme.graphite.ignoresSafeArea()
            }
        }
        .navigationTitle(L("Overview", "Übersicht")).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 0) {
                    PolewardWordmark(size: 18)
                    Text("by Umar Qureshi Nazeer").font(.system(size: 9, weight: .medium)).foregroundStyle(OmenTheme.steel)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func figures(_ state: SavedState) -> HomeFigures {
        let days = ProtectionStreak.days(since: state.policy.protectedSince, paused: state.policy.paused)
        return HomeFigures(domains: model.domainCount, casinoDomains: model.casinoCount,
                           manualDomains: state.policy.manualDomains.count,
                           apps: ((try? model.selectedApps(essential: false).count) ?? 0) + state.policy.blockedBundles.count,
                           wordRules: model.wordRuleCount,
                           streak: ProtectionStreak.label(days: days), days: days,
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
    /// true, während Poleward arbeitet: das Schaubild zeigt den Sog.
    var busy: Bool = false
    /// Wird ausgelöst, wenn jemand den Schutz aktivieren will, bevor ein Passwort festgelegt ist.
    var passwordMissing: () -> Void = {}
    /// true, wenn auf diesem iPhone bereits ein Passwort liegt, der Stand aber noch nicht eingerichtet ist.
    var passwordExists: Bool = false
    /// Das Fenster zum Festlegen des Passworts.
    @State private var settingPassword = false
    /// Die Anleitung für den ersten Start.
    @State private var guiding = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Im Zeichen angewähltes Bauteil. Reine Darstellung, kein Zustand des Schutzes.
    @State private var selected: String? = nil
    @State private var releasing = false
    /// true, sobald die Übersicht erschienen ist: dann gleiten die Karten herein und die Zahlen zählen hoch.
    @State private var appeared = false
    /// Meilenstein, der gerade über den ganzen Bildschirm gefeiert wird.
    @State private var celebrating: Int? = nil

    static let celebratedKey = "PolewardMilestoneShown"

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                hero.staggered(0, shown: appeared)
                MissionCarousel(domains: figures.domains).staggered(2, shown: appeared)
                // Der Zähler steht nur neben einem bestätigten Schutz.
                if let days = figures.days, snapshot.tone == .confirmed {
                    MilestoneCard(days: days).staggered(2, shown: appeared)
                }
                tiles.staggered(4, shown: appeared)
                partsCard.staggered(5, shown: appeared)
                // Ohne Passwort beginnt nichts: der Knopf dafür fällt bewusst auf.
                if snapshot.phase == .setup {
                    SetPasswordButton { settingPassword = true }.staggered(6, shown: appeared)
                    // Ultimate Lock ist der zweite Weg zum Passwort: Poleward wählt es selbst.
                    NavigationLink { UltimateLockView() } label: { UltimateLockLabel() }
                        .buttonStyle(.plain).staggered(7, shown: appeared)
                }
                quietLinks.staggered(7, shown: appeared)
            }
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 28)
            .frame(maxWidth: 560).frame(maxWidth: .infinity)
        }
        .background(ZStack { OmenTheme.graphite; StarBackdrop() }.ignoresSafeArea())
        .tint(OmenTheme.ice)
        .environment(\.colorScheme, .dark)
        .onAppear {
            appeared = true
            celebrateIfDue()
            // Wer neu ist, sieht einmal, welche Knöpfe wozu da sind.
            if snapshot.phase == .setup, !UserDefaults.standard.bool(forKey: GuideView.seenKey) {
                UserDefaults.standard.set(true, forKey: GuideView.seenKey)
                guiding = true
            }
        }
        .sheet(isPresented: $settingPassword) { SetPasswordSheet(existing: passwordExists) }
        .sheet(isPresented: $guiding) { GuideView { guiding = false } }
        .onChange(of: figures.days) { _, _ in celebrateIfDue() }
        // Sperren und Pausieren spürt man in der Hand.
        .sensoryFeedback(.impact(weight: .heavy), trigger: snapshot.canRelock)
        .sensoryFeedback(.selection, trigger: selected)
        .fullScreenCover(isPresented: Binding(get: { celebrating != nil }, set: { if !$0 { celebrating = nil } })) {
            MilestoneCelebration(step: celebrating ?? 7) { celebrating = nil }
        }
        .sheet(isPresented: $releasing) {
            ReleaseSheet { password, minutes in
                releasing = false
                release(password, minutes)
            }
        }
    }

    /// Zeigt den Moment eines Meilensteins einmal: am Tag selbst, und nur neben einem bestätigten Schutz.
    private func celebrateIfDue() {
        guard let days = figures.days, snapshot.tone == .confirmed, let step = Milestone.reached(days: days), step == days else { return }
        guard UserDefaults.standard.integer(forKey: HomeContent.celebratedKey) < step else { return }
        UserDefaults.standard.set(step, forKey: HomeContent.celebratedKey)
        celebrating = step
    }

    /// Warum es diese Kategorie gibt. Was das Bauteil technisch tut, steht nur unter «Bauteile».
    static func intent(for id: String) -> String {
        switch id {
        case PartStatus.screenTimeID:
            return L("Willpower gets tired, apps do not. What is locked needs no discipline today. And once it is routine, discipline comes by itself.",
                     "Willenskraft wird müde, Apps nicht. Was gesperrt ist, braucht heute keine Disziplin. Und sobald es Routine ist, kommt die Disziplin von selbst.")
        case RulePlanner.personalSlot:
            return L("Every relapse starts small: one search, one curious tap. Poleward stops the first step, so there is no second.",
                     "Jeder Rückfall beginnt klein: eine Suche, ein neugieriger Klick. Poleward stoppt den ersten Schritt, damit es keinen zweiten gibt.")
        case "3":
            return L("Gambling lives on the hope of winning it back. As long as a table is one tap away, that hope wins. Here the table is gone.",
                     "Glücksspiel lebt von der Hoffnung, es zurückzugewinnen. Solange ein Tisch einen Klick entfernt ist, gewinnt diese Hoffnung. Hier ist der Tisch weg.")
        default:
            return L("Nobody plans a relapse. It happens in one weak minute, alone, late at night. Poleward takes that minute away: there is nothing left to open.",
                     "Niemand plant einen Rückfall. Er passiert in einer schwachen Minute, allein, spät in der Nacht. Poleward nimmt dir diese Minute: Es gibt nichts mehr zu öffnen.")
        }
    }

    private func select(_ id: String?) {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { selected = selected == id ? nil : id }
    }

    // MARK: Der grosse Satz

    private var headline: some View {
        let colour = OmenTheme.color(snapshot.tone)
        return VStack(spacing: 10) {
            // Ohne aktiven Schutz sagt der Knopf darüber schon alles: dann rücken Feld und Erklärung nach oben.
            if snapshot.phase == .locked {
                Text(snapshot.callToAction)
                    .font(.system(.title2, design: .rounded).weight(.heavy))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(OmenTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            Label {
                Text(snapshot.headline)
            } icon: {
                Image(systemName: OmenTheme.symbol(snapshot.tone))
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(colour)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(colour.opacity(0.14), in: Capsule())
            Text(snapshot.explanation).font(.footnote).multilineTextAlignment(.center)
                .foregroundStyle(OmenTheme.steel).fixedSize(horizontal: false, vertical: true)
            // Was zu tun ist, lässt sich gleich hier erledigen.
            if let part = snapshot.openParts.first,
               let step = PartPanel.suggestion(for: part, openSafari: openSafari, allowScreenTime: allowScreenTime, reloadSafari: reloadSafari) {
                Button(action: step.run) {
                    Label(step.title, systemImage: step.symbol).font(.headline)
                        .foregroundStyle(OmenTheme.graphite).frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent).buttonBorderShape(.roundedRectangle(radius: 16)).tint(OmenTheme.layer(part.id))
                .padding(.top, 4)
            }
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
                LayerChart(snapshot: snapshot, highlight: selected, onSelect: { id in select(id ?? selected) }, busy: busy)
                    .frame(width: 250, height: 250)
            }
            .frame(height: 262)
            .accessibilityHidden(true)
            if busy {
                Label(L("Poleward is working. This can take up to 1 minute.", "Poleward arbeitet. Das kann bis zu 1 Minute dauern."), systemImage: "arrow.triangle.2.circlepath")
                    .font(.footnote.weight(.semibold)).foregroundStyle(OmenTheme.ice)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
            }
            // Ein- und Ausschalten sitzt direkt unter dem Kompass.
            mainAction
            // Der Stand in Worten folgt direkt unter dem Knopf, bewusst kleiner als der Kompass.
            headline
            CategoryChips(snapshot: snapshot, selected: selected, select: { id in select(id) })
            // Die Erklärung zur gewählten Kategorie steht gleich unter den Feldern.
            if let part = snapshot.parts.first(where: { $0.id == selected }) {
                PartPanel(part: part, action: PartPanel.suggestion(for: part, openSafari: openSafari,
                                                               allowScreenTime: allowScreenTime, reloadSafari: reloadSafari),
                          intent: HomeContent.intent(for: part.id))
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Sperren und Pausieren

    @ViewBuilder private var mainAction: some View {
        if snapshot.phase == .locked {
            Button { releasing = true } label: {
                Label(L("DEACTIVATE Protection", "Schutz DEAKTIVIEREN"), systemImage: "lock.open").font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.bordered).buttonBorderShape(.roundedRectangle(radius: 16))
            .accessibilityHint(L("Asks for the trusted person's password and the duration.", "Fragt nach dem Passwort der Vertrauensperson und der Dauer."))
        } else {
            // Ohne Passwort gibt es nichts zu aktivieren: dann erklärt eine Meldung den ersten Schritt.
            Button {
                // Ohne Passwort öffnet sich das Fenster zum Festlegen; mit Passwort beginnt die Sperre.
                if snapshot.canRelock { relock() } else { settingPassword = true }
            } label: {
                PulsingActionLabel(title: L("ACTIVATE Protection", "Schutz AKTIVIEREN"), symbol: "lock.fill")
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: Zahlen

    private var tiles: some View {
        let columns = dynamicTypeSize.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.flexible(), spacing: 10), GridItem(.flexible())]
        return LazyVGrid(columns: columns, spacing: 10) {
            tile(figures.domains, L("pornography websites blocked automatically", "Pornografie-Websites automatisch gesperrt"), OmenTheme.porn)
            tile(figures.casinoDomains, L("casino websites blocked automatically", "Casino-Websites automatisch gesperrt"), OmenTheme.casino)
            tile(figures.wordRules, L("word filter rules applied automatically", "Wortfilter-Regeln automatisch aktiv"), OmenTheme.words)
            tile(figures.manualDomains + figures.apps,
                 L("own blocks: \(figures.manualDomains) ", "eigene Sperren: \(figures.manualDomains) ") + (figures.manualDomains == 1 ? "Website" : "Websites")
                    + ", \(figures.apps) " + (figures.apps == 1 ? "App" : "Apps"), OmenTheme.screenTime)
        }
    }

    private func tile(_ value: Int, _ label: String, _ colour: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            CountUp(value: appeared ? Double(value) : 0)
                .font(.system(.title2, design: .rounded).weight(.bold)).foregroundStyle(colour)
                .lineLimit(1).minimumScaleFactor(0.6)
                .animation(.easeOut(duration: 1.5), value: appeared)
                .animation(.easeOut(duration: 0.6), value: value)
                .accessibilityLabel(value.formatted(.number))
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
            Text(L("Parts", "Bauteile")).font(.headline).foregroundStyle(OmenTheme.ink)
            ForEach(snapshot.parts) { part in
                Button { select(part.id) } label: {
                    StatusLine(title: part.title, detail: part.detail, tone: part.tone, layer: OmenTheme.layer(part.id))
                        .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(L("Shows what this part is for.", "Zeigt, wozu dieses Bauteil dient."))
            }
            Rectangle().fill(OmenTheme.line).frame(height: 1).accessibilityHidden(true)
            NavigationLink { ProtectionDetailView() } label: { row("circle.hexagongrid", L("View and touch the parts", "Bauteile ansehen und anfassen"), snapshot.openSummary) }
                .buttonStyle(.plain)
        }
    }

    // MARK: Aktualisieren

    private var toolsCard: some View {
        GraphiteCard {
            Button(action: updateList) { row("arrow.down.circle", L("Update blocklist", "Sperrliste aktualisieren"), date(L("As of", "Stand"), figures.listRetrieved), chevron: false) }
                .buttonStyle(.plain)
            Button(action: reloadSafari) {
                row("arrow.clockwise", L("Reload Safari rules", "Safari-Regeln neu laden"), date(L("Last applied", "Zuletzt übernommen"), figures.lastReload) ?? L("Not confirmed yet", "Noch nicht bestätigt"), chevron: false)
            }.buttonStyle(.plain)
        }
    }

    // MARK: Selten gebraucht

    private var quietLinks: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 4) {
                NavigationLink { PasswordView() } label: { quiet(L("Change password", "Passwort ändern")) }
                NavigationLink { RemovePasswordView() } label: { quiet(L("Remove password", "Passwort entfernen")) }
                if snapshot.phase == .setup {
                    Button { settingPassword = true } label: { quiet(L("Add password", "Passwort hinzufügen")) }.buttonStyle(.plain)
                }
                if snapshot.phase != .setup {
                    NavigationLink { FactoryResetView() } label: { quiet(L("Factory Reset", "Factory Reset")) }
                }
                NavigationLink { JournalView() } label: { quiet(figures.warnings == 0 ? L("Log", "Protokoll") : L("Log (\(figures.warnings) warnings)", "Protokoll (\(figures.warnings) Warnungen)")) }
                NavigationLink { LimitsView() } label: { quiet(L("Reach and privacy", "Reichweite und Datenschutz")) }
                LanguageRow()
            }
            .padding(.top, 6)
        } label: {
            Text(L("More settings", "Weitere Einstellungen")).font(.footnote).foregroundStyle(OmenTheme.steel)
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
        .accessibilityValue(complete ? L("Active", "Aktiv") : L("Incomplete", "Unvollständig"))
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
                    SecureField(L("Trusted person's password", "Passwort der Vertrauensperson"), text: $password)
                        .textContentType(.password)
                    Picker(L("Duration", "Dauer"), selection: $minutes) {
                        Text(L("15 minutes", "15 Minuten")).tag(15)
                        Text(L("1 hour", "1 Stunde")).tag(60)
                        Text(L("4 hours", "4 Stunden")).tag(240)
                        Text(L("No limit", "Unbegrenzt")).tag(0)
                    }
                } footer: {
                    Text(L("The pause opens all blocked websites and apps at once. When it ends, Poleward blocks again: Screen Time at once, Safari the next time you open Poleward.", "Die Pause öffnet alle gesperrten Websites und Apps gleichzeitig. Nach Ablauf sperrt Poleward wieder: die Bildschirmzeit sofort, Safari beim nächsten Öffnen von Poleward."))
                }
                Section {
                    Button(L("Pause now", "Jetzt pausieren"), role: .destructive) {
                        let value = password
                        let duration = minutes
                        password = ""
                        confirm(value, duration == 0 ? nil : duration)
                    }
                    .disabled(password.isEmpty)
                }
            }
            .navigationTitle(L("Pause protection", "Schutz pausieren")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Cancel", "Abbrechen")) { password = ""; dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Der Weg der laufenden Sperre: Tage als grosse Zahl in einem Ring, der sich zum nächsten Meilenstein füllt,
/// darunter die Meilensteine als Marken. Am Tag eines Meilensteins sprühen Funken.
struct MilestoneCard: View {
    var days: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Double = 0

    /// Farbe eines Meilensteins: je weiter, desto wärmer.
    static func colour(_ step: Int) -> Color {
        switch step {
        case 7: return OmenTheme.words
        case 30: return OmenTheme.screenTime
        case 90: return OmenTheme.casino
        case 180: return Color(red: 1.0, green: 0.78, blue: 0.25)
        default: return Color(red: 1.0, green: 0.55, blue: 0.75)
        }
    }

    private var goal: Int { Milestone.next(days: days) ?? Milestone.steps.last ?? 365 }
    private var celebrating: Bool { Milestone.reached(days: days) == days }

    var body: some View {
        let colour = MilestoneCard.colour(celebrating ? days : goal)
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 18) {
                ring(colour)
                VStack(alignment: .leading, spacing: 6) {
                    Text(days == 1 ? L("day on course", "Tag auf Kurs") : L("days on course", "Tage auf Kurs")).font(.caption.weight(.bold)).tracking(1.4)
                        .textCase(.uppercase).foregroundStyle(colour)
                    Text(Milestone.sentence(days: days))
                        .font(.system(.title3, design: .rounded).weight(.bold)).foregroundStyle(Color.white)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                ForEach(Milestone.steps.prefix(4), id: \.self) { step in
                    marker(step)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(18)
        .background(
            LinearGradient(colors: [colour.opacity(0.22), OmenTheme.graphiteRaised], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(colour.opacity(0.5), lineWidth: 1.2) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L("\(days) days on course. \(Milestone.sentence(days: days))", "\(days) Tage auf Kurs. \(Milestone.sentence(days: days))"))
        .onAppear {
            if OmenTheme.still(reduceMotion) { shown = Milestone.progress(days: days) }
            else { withAnimation(.easeOut(duration: 1.3)) { shown = Milestone.progress(days: days) } }
        }
    }

    private func ring(_ colour: Color) -> some View {
        ZStack {
            Circle().stroke(OmenTheme.line, lineWidth: 8)
            Circle().trim(from: 0, to: CGFloat(max(0.02, celebrating ? 1 : shown)))
                .stroke(AngularGradient(colors: [colour.opacity(0.5), colour], center: .center),
                        style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: colour.opacity(0.6), radius: 6)
            Text("\(days)").font(.system(size: 30, weight: .heavy, design: .rounded)).foregroundStyle(Color.white)
                .minimumScaleFactor(0.5).lineLimit(1).padding(.horizontal, 12)
            if celebrating && !OmenTheme.still(reduceMotion) { sparks(colour) }
        }
        .frame(width: 92, height: 92)
    }

    /// Funken, die am Tag eines Meilensteins vom Ring wegsprühen.
    private func sparks(_ colour: Color) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let time: Double = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
            ZStack {
                ForEach(0..<14, id: \.self) { index in
                    let phase: Double = LayerMotion.phase(time + Double(index) * 0.13, period: 1.6)
                    let angle: Double = Double(index) * (2 * Double.pi / 14)
                    let reach: Double = 46 + 30 * phase
                    Circle().fill(index % 2 == 0 ? colour : Color.white)
                        .frame(width: 4, height: 4)
                        .opacity(1 - phase)
                        .offset(x: CGFloat(cos(angle) * reach), y: CGFloat(sin(angle) * reach))
                }
            }
        }
    }

    private func marker(_ step: Int) -> some View {
        let done = days >= step
        let colour = MilestoneCard.colour(step)
        return VStack(spacing: 4) {
            Image(systemName: done ? "flag.checkered" : "flag")
                .font(.footnote.weight(.bold)).foregroundStyle(done ? colour : OmenTheme.steel)
            Text(Milestone.title(step)).font(.caption2.weight(.semibold))
                .foregroundStyle(done ? Color.white : OmenTheme.steel).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, minHeight: 46)
        .background((done ? colour : OmenTheme.line).opacity(done ? 0.2 : 0.35), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(colour.opacity(done ? 0.8 : 0), lineWidth: 1) }
    }
}

/// Was Poleward ist, in sechs kurzen Karten zum Wischen. Sie wechseln alle paar Sekunden von selbst.
struct MissionCarousel: View {
    var domains: Int
    @State private var index = 0

    private struct Slide: Identifiable {
        var id: Int
        var symbol: String
        var label: String
        var sentence: String
        var colour: Color
    }

    private var slides: [Slide] {
        // Die Übersicht erklärt die Absicht hinter Poleward; was jedes Bauteil technisch tut, steht unter «Bauteile».
        [Slide(id: 0, symbol: "safari.fill", label: L("The idea", "Die Idee"),
               sentence: L("One day. One decision. Done right once, and the choice is gone.", "Ein Tag. Eine Entscheidung. Einmal richtig gemacht, und du hast keine Wahl mehr."), colour: OmenTheme.ice),
         Slide(id: 1, symbol: "figure.walk", label: L("Why", "Warum"),
               sentence: L("Some get there through discipline. Some have to be forced. Both arrive.", "Manche schaffen es mit Disziplin. Manche müssen gezwungen werden. Beide kommen an."), colour: Color(red: 1.0, green: 0.84, blue: 0.3)),
         Slide(id: 2, symbol: OmenTheme.glyph("1"), label: L("Pornography", "Pornografie"),
               sentence: L("The pull is strongest when you are alone. So the door stays shut then, too.", "Der Sog ist am stärksten, wenn du allein bist. Darum bleibt die Tür auch dann zu."), colour: OmenTheme.porn),
         Slide(id: 3, symbol: OmenTheme.glyph("3"), label: "Casino",
               sentence: L("The next bet never wins the money back. Without a table there is no next bet.", "Der nächste Einsatz holt das Geld nie zurück. Ohne Tisch gibt es keinen nächsten Einsatz."), colour: OmenTheme.casino),
         Slide(id: 4, symbol: OmenTheme.glyph(RulePlanner.personalSlot), label: L("Word filter", "Wort-Filter"),
               sentence: L("Temptation starts with one search. It ends before the first result.", "Die Versuchung beginnt mit einer Suche. Sie endet vor dem ersten Treffer."), colour: OmenTheme.words),
         Slide(id: 5, symbol: OmenTheme.glyph(PartStatus.screenTimeID), label: L("Screen Time", "Bildschirmzeit"),
               sentence: L("Hours vanish in feeds and games. What is blocked gives them back.", "Stunden verschwinden in Feeds und Spielen. Was gesperrt ist, gibt sie dir zurück."), colour: OmenTheme.screenTime),
         Slide(id: 6, symbol: "repeat", label: L("Routine", "Routine"),
               sentence: L("Once it is routine, discipline comes by itself.", "Sobald es Routine ist, kommt die Disziplin von selbst."), colour: OmenTheme.casino),
         Slide(id: 7, symbol: "door.left.hand.open", label: L("The door", "Die Tür"),
               sentence: L("A new chapter is waiting. You only have to walk through.", "Ein neues Kapitel wartet. Du musst nur hindurchgehen."), colour: OmenTheme.ice)]
    }

    var body: some View {
        let all = slides
        VStack(spacing: 10) {
            TabView(selection: $index) {
                ForEach(all) { slide in
                    card(slide).padding(.horizontal, 2).tag(slide.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: 168)
            HStack(spacing: 7) {
                ForEach(all) { slide in
                    Capsule().fill(slide.id == index ? slide.colour : OmenTheme.line)
                        .frame(width: slide.id == index ? 22 : 7, height: 7)
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: index)
            .accessibilityHidden(true)
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 4_500_000_000)
                if Task.isCancelled { break }
                withAnimation(.easeInOut(duration: 0.6)) { index = (index + 1) % all.count }
            }
        }
    }

    private func card(_ slide: Slide) -> some View {
        HStack(spacing: 16) {
            Image(systemName: slide.symbol)
                .font(.title2.weight(.bold)).foregroundStyle(OmenTheme.graphite)
                .frame(width: 54, height: 54)
                .background(slide.colour, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .shadow(color: slide.colour.opacity(0.6), radius: 10)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(slide.label.uppercased()).font(.caption.weight(.bold)).tracking(1.6).foregroundStyle(slide.colour)
                Text(slide.sentence).font(.system(.title3, design: .rounded).weight(.bold)).foregroundStyle(Color.white)
                    .fixedSize(horizontal: false, vertical: true).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            LinearGradient(colors: [slide.colour.opacity(0.22), OmenTheme.graphiteRaised], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(slide.colour.opacity(0.45), lineWidth: 1.2) }
        .accessibilityElement(children: .combine)
    }
}



/// Sprachwahl: Englisch ist der Standard, Deutsch lässt sich hier einschalten.
struct LanguageRow: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        HStack {
            Text(L("Language", "Sprache")).font(.footnote).foregroundStyle(OmenTheme.steel)
            Spacer(minLength: 0)
            Picker(L("Language", "Sprache"), selection: Binding(get: { model.language }, set: { model.setLanguage($0) })) {
                ForEach(AppLanguage.allCases) { language in Text(language.name).tag(language) }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 190)
        }
        .frame(minHeight: 44)
    }
}
