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
        case "home": home(.sample(), streak: L("12 days protected", "12 Tage geschützt"))
        case "home-stoerung": home(.sample(disabled: ["2"]), streak: L("12 days protected", "12 Tage geschützt"))
        case "home-freigabe": home(.sample(paused: true, releasedUntil: Date().addingTimeInterval(900)), streak: nil)
        case "home-neu": home(.sample(disabled: ["1", "2", "3", "personal"], screenTime: false, initialized: false), streak: nil)
        case "logo": ZStack { Color.black.ignoresSafeArea(); VStack(spacing: 36) { PolewardLogo(alive: true).frame(width: 200, height: 200); PolewardWordmark(size: 46); PolewardWordmark(size: 20) } }
        case "feier": MilestoneCelebration(step: 30) {}
        case "pause": ReleaseSheet { _, _ in }
        case "meilenstein": ZStack { OmenTheme.graphite.ignoresSafeArea(); VStack(spacing: 16) { MilestoneCard(days: 12); MilestoneCard(days: 30); MilestoneCard(days: 200) }.padding(20) }
        case "schaubild": ZStack { OmenTheme.graphite.ignoresSafeArea(); VStack(spacing: 20) { LayerChart(snapshot: .sample()); LayerChart(snapshot: .sample(disabled: ["2"], screenTime: false)) }.padding(30) }
        case "sog": ZStack { OmenTheme.graphite.ignoresSafeArea(); LayerChart(snapshot: .sample(), busy: true).padding(40) }
        case "intro": IntroView(onDone: {})
        case "sterne": ZStack { Color.black; VortexField(time: 1.5) }.ignoresSafeArea()
        case "start": setup(password: false, screenTime: false, enabled: 0, started: false)
        case "passwort": setup(password: false, screenTime: false, enabled: 0, started: true)
        case "bildschirmzeit": setup(password: true, screenTime: false, enabled: 0, started: true)
        case "safari": setup(password: true, screenTime: true, enabled: 2, started: true)
        case "fertig": setup(password: true, screenTime: true, enabled: 4, started: true)
        default: card(.sample())
        }
    }

    private func setup(password: Bool, screenTime: Bool, enabled: Int, started: Bool) -> some View {
        let slots = OmenConfiguration.slots
        let off = Array(slots.dropFirst(enabled))
        let progress = SetupProgress(passwordSet: password, passwordExists: false, screenTime: screenTime,
                                     extensions: slots.enumerated().map { index, slot in
                                         SetupProgress.Extension(id: slot, title: OmenConfiguration.slotTitle(slot), enabled: index < enabled)
                                     })
        return OnboardingView(progress: progress,
                              snapshot: .sample(disabled: Set(off), screenTime: screenTime, initialized: password),
                              setPassword: { _, _ in }, allowScreenTime: {}, recheck: {}, openSafariSettings: {},
                              directSafariLink: true, finish: {}, started: started)
    }

    private func home(_ snapshot: ProtectionSnapshot, streak: String?) -> some View {
        NavigationStack {
            HomeContent(snapshot: snapshot,
                        figures: HomeFigures(domains: 92_278, casinoDomains: 53_232, manualDomains: 4, apps: 6, streak: streak, days: streak == nil ? nil : 30, warnings: 1,
                                             listRetrieved: Date().addingTimeInterval(-86_400 * 3), lastReload: Date().addingTimeInterval(-3_600), lastCheck: nil),
                        relock: {}, updateList: {}, reloadSafari: {})
                .navigationTitle(L("Overview", "Übersicht")).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .principal) { PolewardWordmark(size: 20) } }
        }
    }

    private func card(_ snapshot: ProtectionSnapshot) -> some View {
        NavigationStack {
            ScrollView { ProtectionStatusCard(snapshot: snapshot, relock: {}).padding(20) }
                .background(Color(uiColor: .systemGroupedBackground))
                .navigationTitle(L("Overview", "Übersicht"))
        }
    }

    private func parts(_ snapshot: ProtectionSnapshot) -> some View {
        NavigationStack {
            ProtectionPartsList(snapshot: snapshot)
                .navigationTitle(L("Parts", "Bauteile"))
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
            .navigationTitle(L("Administration", "Verwaltung"))
        }
    }
}
#endif
