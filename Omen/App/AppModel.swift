import Foundation
import SwiftUI
import FamilyControls
import ManagedSettings
import BackgroundTasks

/// Alles, was beim Start von der Platte gelesen wird. Das Laden läuft ausserhalb des Hauptthreads.
struct Bootstrap {
    var searchRules: [ContentRule]
    var casino: CasinoList
    var normalizer: DomainNormalizer
    var excludedPlatforms: Set<String>
    var repository: StateRepository
    var state: SavedState
    var pointer: GenerationPointer?
    /// true, wenn beim letzten Lauf eine Änderung unterbrochen wurde. Safari kann dann einen verworfenen Stand geladen haben.
    var interrupted: Bool
}

enum Bootstrapper {
    static func load() throws -> Bootstrap {
        let searchRules = try JSONDecoder().decode([ContentRule].self, from: BundleData.data("search-rules", extension: "json"))
        let casino = try JSONDecoder().decode(CasinoList.self, from: BundleData.data("casino", extension: "json"))
        let suffixes = PublicSuffixes(text: try BundleData.text("public_suffix_list", extension: "dat"))
        let platforms = try BundleData.text("shared-platforms", extension: "txt")
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let repository = try StateRepository.live()
        let interrupted = repository.hasPending()
        try repository.discardPending()
        if let loaded = try repository.load() {
            return Bootstrap(searchRules: searchRules, casino: casino, normalizer: DomainNormalizer(suffixes: suffixes), excludedPlatforms: Set(platforms),
                             repository: repository, state: loaded.state, pointer: loaded.pointer,
                             interrupted: interrupted)
        }
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        let baseline = try decoder.decode(Baseline.self, from: BundleData.data("baseline", extension: "json"))
        let sourceHash = StateRepository.hash(try BundleData.data("hagezi-source", extension: "txt"))
        guard baseline.sourceSHA256 == sourceHash else {
            throw OmenError.message(L("The checksum of the bundled base list does not match.", "Die Prüfsumme des mitgelieferten Grundbestands stimmt nicht."))
        }
        return Bootstrap(searchRules: searchRules, casino: casino, normalizer: DomainNormalizer(suffixes: suffixes), excludedPlatforms: Set(platforms),
                         repository: repository, state: SavedState(policy: ProtectionPolicy(), baseline: baseline), pointer: nil, interrupted: false)
    }
}

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var state: SavedState?
    @Published private(set) var domainCount = 0
    @Published private(set) var busy = false
    /// Gewählte Sprache der Oberfläche. Englisch ist der Standard.
    @Published private(set) var language = AppLanguage.current
    /// Regelplatz → in Safari aktiviert. Fehlt ein Eintrag, hat Safari keinen Status gemeldet.
    @Published private(set) var blockerStatus: [String: Bool] = [:]
    @Published private(set) var lastSafariReload: Date?
    /// Regelplätze, deren aktuelle Regeldatei Safari bestätigt übernommen hat.
    @Published private(set) var confirmedSlots: Set<String> = []
    @Published private(set) var credentialExists = false
    @Published private(set) var appAccess = false
    @Published private(set) var events: [OmenEvent] = []
    @Published private(set) var resetPossibleAt: Date?
    @Published private(set) var lastListCheck: Date?
    @Published var message: String?
    @Published private(set) var startupError: String?

    static let listCheckInterval: TimeInterval = 7 * 24 * 3600

    private let vault = PasswordVault()
    private var repository: StateRepository?
    private var journal: Journal?
    private var normalizer: DomainNormalizer?
    /// Aufteilung der Regeln auf die Erweiterungen. Eine neue Zahl lässt bestehende Installationen einmal neu schreiben.
    static let ruleLayout = 2
    static let ruleLayoutKey = "OmenRuleLayout"
    private var searchRules: [ContentRule] = []
    private var casino = CasinoList(domains: [], rules: [])
    /// Anzahl Websites der mitgelieferten Casino-Liste.
    @Published private(set) var casinoCount = 0
    /// Anzahl Regeln des Wort-Filters (Suchbegriffe und Wörter in Adressen).
    @Published private(set) var wordRuleCount = 0
    private var excludedPlatforms: Set<String> = []
    private var activePointer: GenerationPointer?
    private var launched = false
    /// Serialisiert alle Änderungen. `busy` zeigt nur die für den Nutzer sichtbaren.
    private var working = false
    /// Die zuletzt angenommene Änderung und die Zahl der noch offenen.
    private var queue: Task<Void, Never>?
    private var queued = 0
    /// true, sobald Poleward in diesem Lauf einmal von selbst nach dem Bildschirmzeit-Zugriff gefragt hat.
    private var askedForAccess = false
    private var listTask: Task<Void, Never>?
    private var listRetryAfter: Date?

    var slots: [String] { OmenConfiguration.slots }

    /// true, wenn jede Poleward-Erweiterung in Safari aktiviert ist; nil, wenn der Status nicht vollständig vorliegt.
    var safariEnabled: Bool? {
        guard blockerStatus.count == slots.count else { return nil }
        return blockerStatus.values.allSatisfy { $0 }
    }

    /// Stand der geführten Einrichtung; nil, solange der gespeicherte Stand noch nicht geladen ist.
    /// true, bis die geführte Einrichtung einmal vollständig abgeschlossen wurde.
    var needsSetup: Bool { state?.policy.setupCompleted == false }

    var setupProgress: SetupProgress? {
        guard let state else { return nil }
        return SetupProgress(passwordSet: state.policy.adminInitialized, passwordExists: credentialExists, screenTime: appAccess,
                             extensions: slots.map { SetupProgress.Extension(id: $0, title: OmenConfiguration.slotTitle($0), enabled: blockerStatus[$0]) })
    }

    /// Lesart des Schutzzustands für Übersicht, Statusobjekt und Bauteil-Ansicht. Es fliessen nur Werte ein, die das
    /// Modell nach einer bestätigten Änderung übernommen hat: eine abgelehnte Passworteingabe ändert die Darstellung nicht.
    /// Wechselt die Sprache; die Oberfläche baut sich danach neu auf.
    static let installedKey = "PolewardInstalled"

    func setLanguage(_ language: AppLanguage) {
        guard language != self.language else { return }
        AppLanguage.choose(language)
        self.language = language
    }

    func snapshot(now: Date = Date()) -> ProtectionSnapshot? {
        guard let state else { return nil }
        let facts = ProtectionFacts(initialized: state.policy.adminInitialized, paused: state.policy.paused,
                                    releasedUntil: state.policy.releasedUntil, preventAppRemoval: state.policy.preventAppRemoval,
                                    slots: slots, enabled: blockerStatus, confirmed: confirmedSlots, screenTime: appAccess)
        return ProtectionSnapshot(facts: facts, now: now)
    }

    // MARK: Start und Abgleich

    func launch() async {
        guard !launched else { await refresh(); return }
        launched = true
        working = true; busy = true
        defer { working = false; busy = queued > 0 }
        let boot: Bootstrap
        do {
            boot = try await Task.detached(priority: .userInitiated) { try Bootstrapper.load() }.value
        } catch {
            startupError = error.localizedDescription
            return
        }
        searchRules = boot.searchRules
        casino = boot.casino
        casinoCount = boot.casino.listed ?? boot.casino.domains.count
        wordRuleCount = boot.searchRules.count
        normalizer = boot.normalizer
        excludedPlatforms = boot.excludedPlatforms
        repository = boot.repository
        let journal = Journal(root: boot.repository.root)
        self.journal = journal
        events = journal.file.events
        lastListCheck = journal.file.lastListCheck
        var pointer = boot.pointer
        // Nach einer Unterbrechung gilt keine Übernahme mehr als bestätigt: aktive Erweiterungen werden neu geladen.
        if boot.interrupted { pointer?.confirmed = [:] }
        adoptPointer(pointer)
        adopt(boot.state)
        do {
            credentialExists = try await vault.exists()
            // Der Schlüsselbund überlebt das Löschen der App. Nach einer frischen Installation beginnt jeder ohne Passwort:
            // ein übrig gebliebenes wird entfernt, solange auf diesem Stand noch nichts eingerichtet ist.
            if !UserDefaults.standard.bool(forKey: AppModel.installedKey) {
                if credentialExists, !boot.state.policy.adminInitialized {
                    try await vault.wipe()
                    credentialExists = false
                }
                UserDefaults.standard.set(true, forKey: AppModel.installedKey)
            }
            resetPossibleAt = try await vault.resetPossibleAt()
            if boot.state.policy.adminInitialized {
                applyShields(boot.state)
                // Ein Stand im früheren Format wird einmalig neu geschrieben. Sonst lädt der Abgleich nur nach, was unbestätigt ist.
                // Dasselbe gilt nach einem Update mit neuer Aufteilung der Regeln (Casino-Liste, neue Wortfilter).
                let layout = UserDefaults.standard.integer(forKey: AppModel.ruleLayoutKey)
                // Der Löschschutz gehört fest zum Schutz: ein früher ausgeschalteter Stand wird wieder eingeschaltet.
                var current = boot.state
                let unprotected = !current.policy.preventAppRemoval
                current.policy.preventAppRemoval = true
                if boot.pointer == nil || layout != AppModel.ruleLayout || unprotected {
                    try await commit(current, authenticated: false, force: true)
                    UserDefaults.standard.set(AppModel.ruleLayout, forKey: AppModel.ruleLayoutKey)
                }
            }
        } catch { message = L("System sync incomplete: ", "Systemabgleich unvollständig: ") + error.localizedDescription }
        await synchronize()
    }

    /// Beim Wechsel in den Vordergrund: Status lesen, abgelaufene Freigabe beenden, Liste bei Bedarf prüfen.
    func refresh() async {
        guard launched, !working, startupError == nil else { return }
        working = true
        defer { working = false }
        await synchronize()
    }

    /// Führt eine Änderung aus. Läuft schon eine, stellt sich die neue hinten an, statt verloren zu gehen:
    /// so lassen sich mehrere Dinge nacheinander antippen.
    func run(_ action: @escaping () async throws -> Void) {
        let previous = queue
        queued += 1
        busy = true
        queue = Task {
            await previous?.value
            // Ein stiller Abgleich im Hintergrund darf zuerst fertig werden.
            while working { try? await Task.sleep(nanoseconds: 100_000_000) }
            working = true
            do { try await action() } catch { message = error.localizedDescription }
            await synchronize()
            working = false
            queued -= 1
            if queued == 0 { busy = false }
        }
    }

    private func synchronize() async {
        var approved = AuthorizationCenter.shared.authorizationStatus == .approved
        // Der Bildschirmzeit-Zugriff gehört fest zu Poleward. Fehlt er nach der Einrichtung, oder meldet iOS ihn direkt
        // nach dem Start noch nicht, fragt Poleward einmal pro Start von selbst nach. Mit bestehendem Zugriff
        // kehrt die Anfrage ohne Dialog zurück.
        if !approved, !askedForAccess, state?.policy.adminInitialized == true {
            askedForAccess = true
            try? await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            approved = AuthorizationCenter.shared.authorizationStatus == .approved
        }
        appAccess = approved
        var status: [String: Bool] = [:]
        for slot in slots {
            if let enabled = try? await SafariController.isEnabled(slot) { status[slot] = enabled }
        }
        blockerStatus = status
        if let exists = try? await vault.exists() { credentialExists = exists }
        if let date = try? await vault.resetPossibleAt() { resetPossibleAt = date } else { resetPossibleAt = nil }
        observeProtection()
        await completeSetupIfReady()
        // Nach einem Widerruf verwirft iOS die Sperren. Sie werden bei jedem Abgleich neu gesetzt, sobald der Zugriff wieder besteht.
        if let state, state.policy.adminInitialized { applyShields(state) }
        await relockIfReleaseExpired()
        await reconcileSafari()
        startListCheckIfDue()
    }

    /// Schliesst die Einrichtung ab, sobald Passwort, Bildschirmzeit und alle Safari-Erweiterungen stehen. Erst ab hier
    /// läuft Apples Filter; iOS sperrt damit zugleich die Schalter der Erweiterungen gegen das Ausschalten.
    private func completeSetupIfReady() async {
        guard var next = state, next.policy.adminInitialized, !next.policy.setupCompleted, appAccess, safariEnabled == true else { return }
        next.policy.setupCompleted = true
        do {
            try await commit(next, authenticated: false)
            log(L("Setup is complete. Apple's filter is running; the Safari extensions can no longer be turned off.", "Die Einrichtung ist abgeschlossen. Apples Filter läuft; die Safari-Erweiterungen lassen sich jetzt nicht mehr ausschalten."))
        } catch { message = L("Setup could not be completed: ", "Die Einrichtung konnte nicht abgeschlossen werden: ") + error.localizedDescription }
    }

    private func adoptPointer(_ pointer: GenerationPointer?) {
        activePointer = pointer
        lastSafariReload = pointer?.reloadSucceededAt
        confirmedSlots = Set(slots.filter { pointer?.isConfirmed($0) == true })
    }

    /// Lädt Regeln für aktivierte Erweiterungen nach, deren Übernahme nicht bestätigt ist: etwa weil die
    /// Erweiterung bei der letzten Änderung deaktiviert war. Deaktivierte Erweiterungen lädt Safari beim Aktivieren selbst.
    private func reconcileSafari() async {
        guard let repository, var pointer = activePointer, state?.policy.adminInitialized == true else { return }
        var reloaded = false
        for slot in slots where blockerStatus[slot] == true && !pointer.isConfirmed(slot) {
            guard (try? await SafariController.reload(slot)) != nil, let hash = pointer.files[slot] else { continue }
            var confirmed = pointer.confirmed ?? [:]
            confirmed[slot] = hash
            pointer.confirmed = confirmed
            reloaded = true
        }
        guard reloaded else { return }
        pointer.reloadSucceededAt = Date()
        try? repository.updateActive(pointer)
        adoptPointer(pointer)
    }

    private func adopt(_ next: SavedState) {
        state = next
        domainCount = next.baseline.allDomains.count
    }

    private func log(_ text: String, level: OmenEvent.Level = .info) {
        guard let journal else { return }
        journal.log(text, level: level)
        events = journal.file.events
    }

    /// Hält fest, wenn ein Schutzbaustein zwischen zwei Besuchen der App abgeschaltet wurde.
    private func observeProtection() {
        guard let journal, let state, state.policy.adminInitialized else { return }
        for slot in slots {
            guard let enabled = blockerStatus[slot] else { continue }
            let title = OmenConfiguration.slotTitle(slot)
            journal.observe("safari." + slot, value: enabled,
                            lost: L("Safari extension “\(title)” was turned off.", "Safari-Erweiterung «\(title)» wurde deaktiviert."),
                            restored: L("Safari extension “\(title)” is turned on again.", "Safari-Erweiterung «\(title)» ist wieder aktiviert."))
        }
        journal.observe("screentime", value: appAccess,
                        lost: L("Screen Time access was revoked. App blocks, the system-wide filter and delete protection have no effect.", "Der Bildschirmzeit-Zugriff wurde entzogen. App-Sperren, systemweiter Filter und Löschschutz wirken nicht."),
                        restored: L("Screen Time access has been granted again.", "Der Bildschirmzeit-Zugriff ist wieder erteilt."))
        events = journal.file.events
    }

    private func relockIfReleaseExpired() async {
        guard var next = state, next.policy.adminInitialized, next.policy.paused,
              let until = next.policy.releasedUntil, until <= Date() else { return }
        next.policy.paused = false
        next.policy.releasedUntil = nil
        next.policy.protectedSince = Date()
        let wasBusy = busy
        busy = true
        defer { busy = wasBusy }
        do {
            try await commit(next, authenticated: false)
            ReleaseScheduler.cancel()
            log(L("The timed unlock has expired. All blocks are active again.", "Die befristete Freigabe ist abgelaufen. Alle Sperren sind wieder aktiv."))
        } catch { message = L("The unlock has expired, but blocking again failed: ", "Die Freigabe ist abgelaufen, das erneute Sperren ist aber fehlgeschlagen: ") + error.localizedDescription }
    }

    // MARK: Einrichtung, Freigabe, Passwort

    private func verify(_ password: String) async throws {
        do { try await vault.verifyPassword(password) }
        catch {
            log(L("Failed password entry.", "Fehlgeschlagene Passworteingabe."), level: .warning)
            throw error
        }
        resetPossibleAt = nil
    }

    func setup(password: String, confirmation: String) async throws {
        guard var next = state else { throw OmenError.message(L("Storage is not available.", "Der Speicher ist nicht verfügbar.")) }
        let reinstalled = try await vault.exists()
        if reinstalled { try await verify(password) }
        else {
            guard password == confirmation else { throw OmenError.message(L("The passwords do not match.", "Die Passwörter stimmen nicht überein.")) }
            try await vault.createPassword(password, initialized: next.policy.adminInitialized)
        }
        credentialExists = true
        next.policy.adminInitialized = true
        // Das Passwort allein sperrt noch nichts: der Schutz beginnt mit «ACTIVATE Protection» in der Übersicht.
        next.policy.paused = true
        next.policy.preventAppRemoval = true
        next.policy.releasedUntil = nil
        try await commit(next, authenticated: true)
        log(reinstalled ? L("Poleward was set up again with the existing password. An earlier state on this device was lost or the app was reinstalled.", "Poleward wurde mit dem bestehenden Passwort neu eingerichtet. Ein früherer Stand auf diesem Gerät ging verloren oder die App wurde neu installiert.")
                        : L("A password was set. Protection starts with “ACTIVATE Protection”.", "Ein Passwort wurde festgelegt. Der Schutz beginnt mit «ACTIVATE Protection»."), level: reinstalled ? .warning : .info)
    }

    /// `minutes == nil` gibt unbegrenzt frei, bis jemand wieder sperrt.
    func setReleased(_ released: Bool, password: String, minutes: Int? = nil) async throws {
        guard var next = state, next.policy.adminInitialized else { throw OmenError.message(L("Please set a password first.", "Bitte lege zuerst ein Passwort fest.")) }
        if released {
            if let minutes, minutes < ReleaseScheduler.minimumMinutes {
                throw OmenError.message(L("The shortest unlock lasts \(ReleaseScheduler.minimumMinutes) minutes.", "Die kürzeste Freigabe dauert \(ReleaseScheduler.minimumMinutes) Minuten."))
            }
            try await verify(password)
            next.policy.paused = true
            next.policy.releasedUntil = minutes.map { Date().addingTimeInterval(Double($0) * 60) }
        } else {
            next.policy.paused = false
            next.policy.releasedUntil = nil
            next.policy.protectedSince = Date()
        }
        try await commit(next, authenticated: released)
        if released, let until = next.policy.releasedUntil {
            do { try ReleaseScheduler.schedule(until: until) }
            catch { message = L("Unlock active. Automatic re-blocking only takes effect the next time Poleward is opened: ", "Freigabe aktiv. Das automatische Wieder-Sperren greift erst beim nächsten Öffnen von Poleward: ") + error.localizedDescription }
            log(L("All blocks were unlocked until \(until.formatted(date: .abbreviated, time: .shortened)).", "Alle Sperren wurden bis \(until.formatted(date: .abbreviated, time: .shortened)) freigegeben."), level: .warning)
        } else {
            ReleaseScheduler.cancel()
            log(released ? L("All blocks were unlocked with no limit.", "Alle Sperren wurden unbegrenzt freigegeben.") : L("All blocks were turned back on.", "Alle Sperren wurden wieder aktiviert."), level: released ? .warning : .info)
        }
    }

    func setAppRemovalProtection(_ enabled: Bool, password: String) async throws {
        guard var next = state, next.policy.adminInitialized else { throw OmenError.message(L("Please set a password first.", "Bitte lege zuerst ein Passwort fest.")) }
        if !enabled { try await verify(password) }
        next.policy.preventAppRemoval = enabled
        try await commit(next, authenticated: !enabled)
        log(enabled ? L("Delete protection was turned on.", "Der Löschschutz wurde eingeschaltet.") : L("Delete protection was turned off.", "Der Löschschutz wurde ausgeschaltet."), level: enabled ? .info : .warning)
    }

    func changePassword(old: String, new: String, confirmation: String) async throws {
        guard new == confirmation else { throw OmenError.message(L("The new passwords do not match.", "Die neuen Passwörter stimmen nicht überein.")) }
        do { try await vault.changePassword(old: old, new: new) }
        catch {
            log(L("Failed attempt to change the password.", "Fehlgeschlagener Versuch, das Passwort zu ändern."), level: .warning)
            throw error
        }
        resetPossibleAt = nil
        log(L("The trusted person's password was changed.", "Das Passwort der Vertrauensperson wurde geändert."), level: .warning)
    }

    /// Entfernt das Passwort nach geprüfter Eingabe. Der Schutz endet, eigene Sperren bleiben gespeichert,
    /// und Poleward steht wieder am Anfang: ohne Passwort, bis ein neues festgelegt wird.
    func removePassword(_ password: String) async throws {
        guard var next = state else { throw OmenError.message(L("Storage is not available.", "Der Speicher ist nicht verfügbar.")) }
        let stored: Bool = try await vault.exists()
        guard stored || next.policy.adminInitialized else {
            throw OmenError.message(L("No password is set. You are already starting fresh.", "Es ist kein Passwort festgelegt. Du beginnst bereits von vorn."))
        }
        // Liegt ein Passwort vor, muss es stimmen. Fehlt es trotz eingerichtetem Stand, liesse sich sonst nie mehr etwas ändern.
        if stored { try await verify(password) }
        if next.policy.adminInitialized {
            log(L("The password was removed. Protection is off until a new password is set and protection is activated.",
                  "Das Passwort wurde entfernt. Der Schutz ist aus, bis ein neues Passwort festgelegt und der Schutz aktiviert wird."), level: .warning)
            next.policy.adminInitialized = false
            next.policy.setupCompleted = false
            // Ohne Passwort gilt keine Sperre: der Stand ruht wie bei einer unbegrenzten Freigabe.
            next.policy.paused = true
            next.policy.releasedUntil = nil
            next.policy.protectedSince = nil
            try await commit(next, authenticated: true)
            ReleaseScheduler.cancel()
        }
        try await vault.wipe()
        credentialExists = false
        resetPossibleAt = nil
    }

    /// Prüft das Passwort, ohne etwas zu ändern.
    func checkPassword(_ password: String) async throws { try await verify(password) }

    /// Ultimate Lock: legt einen zufälligen 12-stelligen Code als Passwort fest, der nirgends angezeigt oder gespeichert wird,
    /// und schaltet sofort alle Sperren ein. Zurück führt nur das Zurücksetzen mit Wartefrist.
    /// Besteht schon ein Passwort, muss es zuerst entfernt werden: Ultimate Lock wählt sein eigenes.
    func ultimateLock() async throws {
        guard let current = state else { throw OmenError.message(L("Storage is not available.", "Der Speicher ist nicht verfügbar.")) }
        let stored: Bool = try await vault.exists()
        guard !stored, !current.policy.adminInitialized else {
            throw OmenError.message(L("Remove your existing password first. Ultimate Lock sets its own.", "Entferne zuerst dein bestehendes Passwort. Ultimate Lock legt ein eigenes fest."))
        }
        let code: String = (0..<12).map { _ in String(Int.random(in: 0...9)) }.joined()
        try await setup(password: code, confirmation: code)
        log(L("Ultimate Lock was activated. The password is a random code nobody knows.", "Ultimate Lock wurde aktiviert. Das Passwort ist ein Zufallscode, den niemand kennt."), level: .warning)
        // Ohne Bildschirmzeit-Zugriff greifen die Sperren nicht: iOS fragt hier einmal nach.
        if !appAccess { try? await authorizeApps() }
        try await setReleased(false, password: "")
    }

    func requestPasswordReset() async throws {
        let date = try await vault.requestReset()
        if resetPossibleAt == nil {
            log(L("A password reset was requested. Possible from \(date.formatted(date: .abbreviated, time: .shortened)).", "Ein Zurücksetzen des Passworts wurde angefragt. Möglich ab \(date.formatted(date: .abbreviated, time: .shortened))."), level: .warning)
        }
        resetPossibleAt = date
    }

    func completePasswordReset(new: String, confirmation: String) async throws {
        guard new == confirmation else { throw OmenError.message(L("The new passwords do not match.", "Die neuen Passwörter stimmen nicht überein.")) }
        try await vault.completeReset(newPassword: new)
        resetPossibleAt = nil
        log(L("The password was reset without the old password after the waiting period.", "Das Passwort wurde nach Ablauf der Wartefrist ohne das alte Passwort neu gesetzt."), level: .warning)
    }

    /// Factory Reset: nach abgelaufener Wartefrist wird das Passwort ohne Eingabe entfernt. Alles ist wieder offen,
    /// eigene Sperren bleiben gespeichert, und Poleward beginnt von vorn.
    func factoryReset() async throws {
        guard var next = state else { throw OmenError.message(L("Storage is not available.", "Der Speicher ist nicht verfügbar.")) }
        try await vault.requireDueReset()
        if next.policy.adminInitialized {
            log(L("Factory Reset after the waiting period: the password was removed and protection is off.",
                  "Factory Reset nach Ablauf der Wartefrist: Das Passwort wurde entfernt, der Schutz ist aus."), level: .warning)
            next.policy.adminInitialized = false
            next.policy.setupCompleted = false
            next.policy.paused = true
            next.policy.releasedUntil = nil
            next.policy.protectedSince = nil
            try await commit(next, authenticated: true)
            ReleaseScheduler.cancel()
        }
        try await vault.wipe()
        credentialExists = false
        resetPossibleAt = nil
    }

    // MARK: Apps

    func authorizeApps() async throws {
        try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
        appAccess = AuthorizationCenter.shared.authorizationStatus == .approved
        if let state, state.policy.adminInitialized { applyShields(state) }
    }

    private func tokens(_ data: Data?) throws -> Set<ApplicationToken> { try ShieldEnforcer.tokens(data) }

    private func encoded(_ tokens: Set<ApplicationToken>) throws -> Data? {
        if tokens.isEmpty { return nil }
        return try JSONEncoder().encode(tokens)
    }

    func addApps(_ selection: FamilyActivitySelection, essential: Bool) async throws {
        guard var next = state, next.policy.adminInitialized else { throw OmenError.message(L("Please set a password first.", "Bitte lege zuerst ein Passwort fest.")) }
        guard selection.categoryTokens.isEmpty, selection.webDomainTokens.isEmpty, !selection.applicationTokens.isEmpty else {
            throw OmenError.message(L("Please choose single apps. Whole categories may contain apps you need.", "Bitte einzelne Apps auswählen. Ganze Kategorien enthalten möglicherweise Pflicht-Apps."))
        }
        let selected = selection.applicationTokens
        let blocked = try tokens(next.blockedApps)
        let required = try tokens(next.essentialApps)
        guard selected.isDisjoint(with: essential ? blocked : required) else {
            throw OmenError.message(L("This selection overlaps with the other list.", "Diese Auswahl überschneidet sich mit der anderen Liste."))
        }
        if essential { next.essentialApps = try encoded(required.union(selected)) }
        else {
            guard AuthorizationCenter.shared.authorizationStatus == .approved else {
                throw OmenError.message(L("App access is missing. Please allow Screen Time for Poleward.", "App-Zugriff fehlt. Bitte Bildschirmzeit für Poleward erlauben."))
            }
            let combined = blocked.union(selected)
            guard combined.count <= 50 else { throw OmenError.message(L("Choose at most 50 single apps.", "Höchstens 50 einzelne Apps auswählen.")) }
            next.blockedApps = try encoded(combined)
        }
        try await commit(next, authenticated: false)
    }

    /// Eine gesperrte App freizugeben schwächt den Schutz und braucht das Passwort. Pflicht-Apps lassen sich frei streichen.
    func removeApp(_ token: ApplicationToken, essential: Bool, password: String) async throws {
        guard var next = state, next.policy.adminInitialized else { throw OmenError.message(L("Please set a password first.", "Bitte lege zuerst ein Passwort fest.")) }
        if essential {
            var required = try tokens(next.essentialApps)
            required.remove(token)
            next.essentialApps = try encoded(required)
            try await commit(next, authenticated: false)
        } else {
            try await verify(password)
            var blocked = try tokens(next.blockedApps)
            blocked.remove(token)
            next.blockedApps = try encoded(blocked)
            try await commit(next, authenticated: true)
            log(L("An app was removed from the blocklist.", "Eine App wurde aus der Sperrliste entfernt."), level: .warning)
        }
    }

    func selectedApps(essential: Bool) throws -> Set<ApplicationToken> {
        try tokens(essential ? state?.essentialApps : state?.blockedApps)
    }

    // MARK: Websites

    func addWebsite(_ input: String) async throws {
        guard var next = state, let normalizer else { return }
        let domain = try normalizer.normalize(input)
        if next.policy.manualDomains.contains(where: { DomainNormalizer.covers($0, domain) }) {
            throw OmenError.message(L("This website is already covered by one of your own blocks.", "Diese Website ist bereits durch eine persönliche Sperre abgedeckt."))
        }
        next.policy.manualDomains.append(domain)
        try await commit(next, authenticated: false)
        message = confirmedSlots.contains(RulePlanner.personalSlot)
            ? L("Website saved, Safari has applied the rule. Check the block on this iPhone.", "Website gespeichert, Safari hat die Regel übernommen. Die Sperrwirkung muss auf diesem iPhone geprüft werden.")
            : L("Website saved. The extension “\(OmenConfiguration.slotTitle(RulePlanner.personalSlot))” is not active in Safari; the block only works there once it is turned on.", "Website gespeichert. Die Erweiterung «\(OmenConfiguration.slotTitle(RulePlanner.personalSlot))» ist in Safari nicht aktiv; dort wirkt die Sperre erst nach dem Aktivieren.")
    }

    /// Sperrt Apps aus dem Katalog beim Namen. Braucht den Bildschirmzeit-Zugriff, aber kein Passwort.
    func blockBundles(_ bundles: [String]) async throws {
        guard var next = state, next.policy.adminInitialized else { throw OmenError.message(L("Please set a password first.", "Bitte lege zuerst ein Passwort fest.")) }
        guard AuthorizationCenter.shared.authorizationStatus == .approved else {
            throw OmenError.message(L("App access is missing. Please allow Screen Time for Poleward.", "App-Zugriff fehlt. Bitte Bildschirmzeit für Poleward erlauben."))
        }
        let fresh = bundles.filter { AppCatalog.known.contains($0) && !next.policy.blockedBundles.contains($0) }
        guard !fresh.isEmpty else { return }
        next.policy.blockedBundles.append(contentsOf: fresh)
        try await commit(next, authenticated: false)
        log(L("Blocked by name: ", "Beim Namen gesperrt: ") + fresh.map { AppCatalog.name(of: $0) }.joined(separator: ", ") + ".", level: .info)
    }

    /// Gibt eine beim Namen gesperrte App wieder frei. Braucht das Passwort der Vertrauensperson.
    func unblockBundle(_ bundle: String, password: String) async throws {
        guard var next = state, next.policy.adminInitialized else { throw OmenError.message(L("Please set a password first.", "Bitte lege zuerst ein Passwort fest.")) }
        try await verify(password)
        next.policy.blockedBundles.removeAll { $0 == bundle }
        try await commit(next, authenticated: true)
        log(L("The block for \(AppCatalog.name(of: bundle)) was removed.", "Die Sperre für \(AppCatalog.name(of: bundle)) wurde entfernt."), level: .warning)
    }

    /// Gibt mehrere beim Namen gesperrte Apps mit einer einzigen Passworteingabe frei.
    func unblockBundles(_ bundles: [String], password: String) async throws {
        guard var next = state, next.policy.adminInitialized else { throw OmenError.message(L("Please set a password first.", "Bitte lege zuerst ein Passwort fest.")) }
        try await verify(password)
        next.policy.blockedBundles.removeAll { bundles.contains($0) }
        try await commit(next, authenticated: true)
        let names: String = bundles.map { AppCatalog.name(of: $0) }.joined(separator: ", ")
        log(L("The block was removed for: \(names).", "Die Sperre wurde entfernt für: \(names)."), level: .warning)
    }

    func removeWebsite(_ domain: String, password: String) async throws {
        guard var next = state, next.policy.adminInitialized else { throw OmenError.message(L("Please set a password first.", "Bitte lege zuerst ein Passwort fest.")) }
        try await verify(password)
        next.policy.manualDomains.removeAll { $0 == domain }
        try await commit(next, authenticated: true)
        log(L("Your own block for \(domain) was removed.", "Die persönliche Sperre für \(domain) wurde entfernt."), level: .warning)
    }

    /// Lädt alle Safari-Regeln neu, ohne den Bestand zu ändern.
    func reloadSafari() async throws {
        guard let state, state.policy.adminInitialized else { throw OmenError.message(L("Please set a password first.", "Bitte lege zuerst ein Passwort fest.")) }
        try await commit(state, authenticated: false, force: true)
        message = confirmedSlots.count == slots.count
            ? L("Safari has applied all Poleward rules again.", "Safari hat alle Poleward-Regeln neu übernommen.")
            : L("Safari has reloaded \(confirmedSlots.count) of \(slots.count) Poleward extensions. The others are not turned on in Safari.", "Safari hat \(confirmedSlots.count) von \(slots.count) Poleward-Erweiterungen neu geladen. Die übrigen sind in Safari nicht aktiviert.")
    }

    // MARK: Listen-Update

    private func fetchBaseline() async throws -> Baseline {
        guard let normalizer else { throw OmenError.message(L("Storage is not available.", "Der Speicher ist nicht verfügbar.")) }
        let updater = ListUpdater(importer: BlocklistImporter(normalizer: normalizer, excludedPlatforms: excludedPlatforms))
        return try await updater.fetch()
    }

    /// Übernimmt einen neuen Grundbestand. Bisherige Einträge bleiben erhalten, auch wenn die Quelle sie streicht.
    private func applyBaseline(_ incoming: Baseline) async throws -> Bool {
        guard let current = state, current.policy.adminInitialized else { throw OmenError.message(L("Please set a password first.", "Bitte lege zuerst ein Passwort fest.")) }
        journal?.setListCheck(Date())
        lastListCheck = journal?.file.lastListCheck
        guard incoming.sourceVersion != current.baseline.sourceVersion else { return false }
        var next = current
        next.baseline = BaselineMerge.replacing(old: current.baseline, with: incoming, approveRemovals: false)
        try await commit(next, authenticated: false)
        log(L("The blocklist was updated: \(domainCount.formatted()) domains.", "Die Sperrliste wurde aktualisiert: \(domainCount.formatted()) Domains."))
        return true
    }

    /// Manuelles Update aus der Oberfläche.
    func updateList() async throws {
        let changed = try await applyBaseline(try await fetchBaseline())
        message = changed ? L("The blocklist was updated and applied by Safari.", "Die Sperrliste wurde aktualisiert und von Safari übernommen.") : L("The blocklist is already up to date.", "Die Sperrliste ist bereits aktuell.")
    }

    private func startListCheckIfDue() {
        guard listTask == nil, let state, state.policy.adminInitialized else { return }
        if let last = lastListCheck, Date().timeIntervalSince(last) < Self.listCheckInterval { return }
        if let retry = listRetryAfter, retry > Date() { return }
        listTask = Task { [weak self] in
            await self?.silentListCheck()
            self?.listTask = nil
        }
    }

    private func silentListCheck() async {
        guard let incoming = try? await fetchBaseline() else {
            // Offline oder Quelle nicht erreichbar: frühestens in sechs Stunden erneut versuchen.
            listRetryAfter = Date().addingTimeInterval(6 * 3600)
            return
        }
        guard !working else { return }
        working = true; busy = true
        defer { working = false; busy = queued > 0 }
        if (try? await applyBaseline(incoming)) == nil { listRetryAfter = Date().addingTimeInterval(6 * 3600) }
    }

    // MARK: Hintergrund

    func scheduleBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: OmenConfiguration.refreshTaskID)
        request.earliestBeginDate = Date().addingTimeInterval(24 * 3600)
        try? BGTaskScheduler.shared.submit(request)
    }

    /// Von iOS im Hintergrund geweckt: Zustand abgleichen und die Liste prüfen, falls fällig.
    func backgroundRefresh() async {
        scheduleBackgroundRefresh()
        if launched { await refresh() } else { await launch() }
        _ = await listTask?.value
    }

    // MARK: Übernahme

    private func shieldPlan(for state: SavedState) -> ShieldPlan {
        ShieldPlan(blockedApps: state.blockedApps, essentialApps: state.essentialApps,
                   filterDomains: Array(state.policy.manualDomains.prefix(ShieldEnforcer.maximumFilterDomains)),
                   preventAppRemoval: state.policy.preventAppRemoval, paused: state.policy.paused,
                   releasedUntil: state.policy.releasedUntil, webFilter: state.policy.setupCompleted,
                   blockedBundles: state.policy.blockedBundles)
    }

    private func applyShields(_ state: SavedState) {
        let plan = shieldPlan(for: state)
        try? ShieldEnforcer.save(plan)
        // Eine abgelaufene Freigabe zählt bereits als gesperrt, auch wenn der Stand noch nicht umgeschrieben ist.
        let expired = state.policy.releasedUntil.map { $0 <= Date() } ?? false
        if !state.policy.adminInitialized || (state.policy.paused && !expired) { ShieldEnforcer.release(); return }
        do { try ShieldEnforcer.lock(plan) }
        catch { message = L("The Screen Time blocks could not be set: ", "Die Bildschirmzeit-Sperren konnten nicht gesetzt werden: ") + error.localizedDescription }
    }

    private func commit(_ proposed: SavedState, authenticated: Bool, force: Bool = false) async throws {
        guard let repository, let old = state else { throw OmenError.message(L("Local storage is not available.", "Lokaler Speicher ist nicht verfügbar.")) }
        _ = try proposed.policy.validated()
        try MutationGuard.check(old: old.policy, new: proposed.policy, authenticated: authenticated)
        if !authenticated {
            if old.baseline != proposed.baseline, !old.baseline.allDomains.isSubset(of: proposed.baseline.allDomains) {
                throw OmenError.message(L("Removing existing list entries needs the trusted person's password.", "Das Entfernen bisheriger Listeneinträge benötigt das Passwort der Vertrauensperson."))
            }
            if old.blockedApps != proposed.blockedApps, !(try tokens(old.blockedApps).isSubset(of: tokens(proposed.blockedApps))) {
                throw OmenError.message(L("Removing blocked apps needs the trusted person's password.", "Das Entfernen gesperrter Apps benötigt das Passwort der Vertrauensperson."))
            }
        }
        // Ohne Passwort wird nichts gespeichert. Einzige Ausnahme: das Passwort wird gerade mit geprüfter Eingabe entfernt.
        guard proposed.policy.adminInitialized || (authenticated && old.policy.adminInitialized) else {
            throw OmenError.message(L("Please set a password first.", "Bitte lege zuerst ein Passwort fest."))
        }
        // Fehlt der Bildschirmzeit-Zugriff, wird Safari trotzdem gesperrt; die Übersicht meldet die Lücke.
        // Regeln erzeugen und schreiben kostet bei rund 92 000 Domains spürbar Zeit: nicht auf dem Hauptthread.
        let rules = searchRules
        let casinoList = casino
        let shards = OmenConfiguration.baselineShards
        var pointer = try await Task.detached(priority: .userInitiated) { () throws -> GenerationPointer in
            // Was die Pornografie-Liste schon sperrt, steht nicht noch einmal in der Casino-Erweiterung.
            let known = proposed.baseline.allDomains
            let own = CasinoList(domains: casinoList.domains.filter { !known.contains($0) }, rules: casinoList.rules)
            let files = try RulePlanner.encodedPlan(baseline: proposed.baseline, policy: proposed.policy, searchRules: rules,
                                                    shards: shards, casino: own.contentRules)
            return try repository.stage(proposed, rules: files)
        }.value
        let previous = activePointer
        // Nur Erweiterungen mit geänderter Regeldatei neu laden. Eine neue Website betrifft so nur die kleine persönliche Liste.
        var confirmed: [String: String] = [:]
        var targets: [String] = []
        for slot in slots {
            if !force, let hash = pointer.files[slot], previous?.files[slot] == hash {
                if previous?.isConfirmed(slot) == true { confirmed[slot] = hash }
                continue
            }
            // Eine in Safari deaktivierte Erweiterung wird nicht geladen; Safari fragt sie beim Aktivieren selbst ab.
            if (try? await SafariController.isEnabled(slot)) == false { continue }
            targets.append(slot)
        }
        var touched: [String] = []
        do {
            for slot in targets {
                touched.append(slot)
                try await SafariController.reload(slot)
                confirmed[slot] = pointer.files[slot]
            }
            pointer.confirmed = confirmed
            pointer.reloadSucceededAt = targets.isEmpty ? previous?.reloadSucceededAt : Date()
            try repository.commit(pointer)
            adoptPointer(pointer)
            adopt(proposed)
            applyShields(proposed)
        } catch {
            // Zurück zum gültigen Stand: Zeiger verwerfen und alle angefassten Erweiterungen erneut laden.
            var failures: [String] = []
            do { try repository.discardPending() } catch { failures.append(error.localizedDescription) }
            var restored = previous
            for slot in touched {
                do { try await SafariController.reload(slot) }
                catch {
                    failures.append(error.localizedDescription)
                    restored?.confirmed?[slot] = nil
                }
            }
            if let restored, restored != previous {
                try? repository.updateActive(restored)
                adoptPointer(restored)
            }
            if let first = failures.first {
                throw OmenError.message(L("Change failed. The last saved state stays in place, but restoring it in the system is unconfirmed: \(first)", "Änderung fehlgeschlagen. Der letzte gespeicherte Bestand bleibt erhalten, aber die Wiederherstellung im System ist unbestätigt: \(first)"))
            }
            throw error
        }
    }
}
