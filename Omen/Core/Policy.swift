import Foundation

struct ProtectionPolicy: Codable, Equatable {
    var paused = false
    var manualDomains: [String] = []
    var adminInitialized = false
    /// Ende einer zeitlich begrenzten Freigabe. nil bei aktiver Sperre oder bei unbegrenzter Freigabe.
    var releasedUntil: Date?
    /// Solange Poleward sperrt, verhindert iOS das Löschen von Apps (auch von Poleward selbst).
    var preventAppRemoval = true
    /// Beginn der laufenden Sperre: gesetzt bei der Einrichtung und bei jedem erneuten Sperren. nil bei älteren Ständen.
    var protectedSince: Date?
    /// Die geführte Einrichtung wurde einmal vollständig abgeschlossen. Erst danach schaltet Poleward Apples Filter ein:
    /// Solange der Filter läuft, sperrt iOS die Schalter der Safari-Erweiterungen in den Einstellungen.
    var setupCompleted = false
    /// Beim Namen gesperrte Apps aus dem Katalog (Bundle-IDs). Entfernen braucht das Passwort.
    var blockedBundles: [String] = []

    static let requiredDomains = ["pornhub.com", "xnxx.com", "xhamster.com", "xvideos.com", "youporn.com", "redtube.com", "toppornsites.com"]

    init() {}

    // Ältere Speicherstände kennen die neueren Felder nicht. Fehlende Werte erhalten den sicheren Standard.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        paused = try values.decodeIfPresent(Bool.self, forKey: .paused) ?? false
        manualDomains = try values.decodeIfPresent([String].self, forKey: .manualDomains) ?? []
        adminInitialized = try values.decodeIfPresent(Bool.self, forKey: .adminInitialized) ?? false
        releasedUntil = try values.decodeIfPresent(Date.self, forKey: .releasedUntil)
        preventAppRemoval = try values.decodeIfPresent(Bool.self, forKey: .preventAppRemoval) ?? true
        protectedSince = try values.decodeIfPresent(Date.self, forKey: .protectedSince)
        setupCompleted = try values.decodeIfPresent(Bool.self, forKey: .setupCompleted) ?? false
        blockedBundles = try values.decodeIfPresent([String].self, forKey: .blockedBundles) ?? []
    }

    func requiresPassword(comparedTo old: Self) -> Bool {
        if !old.paused && paused { return true }
        if old.adminInitialized && !adminInitialized { return true }
        if old.preventAppRemoval && !preventAppRemoval { return true }
        if old.setupCompleted && !setupCompleted { return true }
        // Eine laufende Freigabe darf ohne Passwort weder verlängert noch entfristet werden.
        if old.paused && paused {
            switch (old.releasedUntil, releasedUntil) {
            case (.some, .none): return true
            case let (.some(before), .some(after)) where after > before: return true
            default: break
            }
        }
        // A child cannot replace a blocked parent without authentication.
        for domain in old.manualDomains where !manualDomains.contains(where: { DomainNormalizer.covers($0, domain) }) { return true }
        // Eine beim Namen gesperrte App wird nur mit Passwort wieder frei.
        for bundle in old.blockedBundles where !blockedBundles.contains(bundle) { return true }
        return false
    }

    func validated() throws -> Self {
        guard Set(manualDomains).count == manualDomains.count else { throw OmenError.message(L("Duplicate website entries.", "Doppelte Website-Einträge.")) }
        guard Set(blockedBundles).count == blockedBundles.count else { throw OmenError.message(L("Duplicate app entries.", "Doppelte App-Einträge.")) }
        guard paused || releasedUntil == nil else { throw OmenError.message(L("An unlock time limit without an unlock is invalid.", "Eine Freigabefrist ohne Freigabe ist ungültig.")) }
        return self
    }
}

enum MutationGuard {
    static func check(old: ProtectionPolicy, new: ProtectionPolicy, authenticated: Bool) throws {
        if new.requiresPassword(comparedTo: old) && !authenticated {
            throw OmenError.message(L("This change needs the trusted person's password.", "Diese Änderung benötigt das Passwort der Vertrauensperson."))
        }
    }
}

struct Baseline: Codable, Equatable {
    var domains: Set<String>
    var retrievedAt: Date
    var sourceVersion: String
    var sourceSHA256: String
    var retainedDomains: Set<String> = []
    var allDomains: Set<String> { domains.union(retainedDomains).union(ProtectionPolicy.requiredDomains) }
}

struct SavedState: Codable, Equatable {
    var blockedApps: Data? = nil
    var essentialApps: Data? = nil
    var schema = 1
    var policy: ProtectionPolicy
    var baseline: Baseline
}

enum BaselineMerge {
    static func replacing(old: Baseline, with incoming: Baseline, approveRemovals: Bool) -> Baseline {
        var next = incoming
        next.retainedDomains = approveRemovals ? [] : old.allDomains.subtracting(incoming.allDomains)
        return next
    }
}

/// Zählt die Tage der laufenden Sperre. Während einer Freigabe gibt es keinen Zähler.
enum ProtectionStreak {
    /// Volle Kalendertage seit Beginn der Sperre; 0 am ersten Tag. nil ohne Beginn oder während einer Freigabe.
    static func days(since: Date?, paused: Bool, now: Date = Date(), calendar: Calendar = .current) -> Int? {
        guard let since, !paused, since <= now else { return nil }
        let start = calendar.startOfDay(for: since), today = calendar.startOfDay(for: now)
        return max(0, calendar.dateComponents([.day], from: start, to: today).day ?? 0)
    }

    static func label(days: Int?) -> String? {
        guard let days else { return nil }
        switch days {
        case 0: return L("Protected since today", "Seit heute geschützt")
        case 1: return L("1 day protected", "1 Tag geschützt")
        default: return L("\(days) days protected", "\(days) Tage geschützt")
        }
    }
}

/// Meilensteine der laufenden Sperre: eine Woche, ein Monat, drei Monate, ein halbes Jahr, ein Jahr.
enum Milestone {
    static let steps = [7, 30, 90, 180, 365]

    /// Der zuletzt erreichte Meilenstein; nil vor dem ersten.
    static func reached(days: Int) -> Int? { steps.last(where: { $0 <= days }) }

    /// Der nächste Meilenstein; nil nach dem letzten.
    static func next(days: Int) -> Int? { steps.first(where: { $0 > days }) }

    /// Weg vom letzten zum nächsten Meilenstein, 0 bis 1; 1 nach dem letzten.
    static func progress(days: Int) -> Double {
        guard let goal = next(days: days) else { return 1 }
        let from = reached(days: days) ?? 0
        return Double(max(0, days) - from) / Double(goal - from)
    }

    static func title(_ step: Int) -> String {
        switch step {
        case 7: return L("1 week", "1 Woche")
        case 30: return L("1 month", "1 Monat")
        case 90: return L("3 months", "3 Monate")
        case 180: return L("6 months", "6 Monate")
        case 365: return L("1 year", "1 Jahr")
        default: return L("\(step) days", "\(step) Tage")
        }
    }

    /// Ein Satz zum Stand: der erreichte Meilenstein am Tag selbst, sonst der Weg zum nächsten.
    static func sentence(days: Int) -> String {
        if let step = reached(days: days), step == days { return L("Milestone reached: \(title(step)).", "Meilenstein erreicht: \(title(step)).") }
        guard let goal = next(days: days) else { return L("More than a year on course.", "Über ein Jahr auf Kurs.") }
        let left = goal - days
        return left == 1 ? L("1 day left until \(title(goal)).", "Noch 1 Tag bis \(title(goal)).") : L("\(left) days left until \(title(goal)).", "Noch \(left) Tage bis \(title(goal)).")
    }
}
