import Foundation
import ManagedSettings

/// Beschreibung der Bildschirmzeit-Sperren. Die App schreibt sie bei jeder Änderung in den gemeinsamen
/// App-Group-Ordner; die Bildschirmzeit-Erweiterung liest sie, um nach Ablauf einer Freigabe wieder zu sperren.
struct ShieldPlan: Codable, Equatable {
    var blockedApps: Data?
    var essentialApps: Data?
    /// Persönliche Domains für Apples systemweiten Filter. iOS verarbeitet hier nur kurze Listen zuverlässig.
    var filterDomains: [String]
    var preventAppRemoval: Bool
    var paused: Bool
    var releasedUntil: Date?
    /// false lässt Apples Filter für Websites aus, solange die Einrichtung läuft: Mit eingeschaltetem Filter sperrt iOS
    /// die Schalter der Safari-Erweiterungen. nil (ältere Dateien) bedeutet eingeschaltet.
    var webFilter: Bool? = nil
    /// Beim Namen gesperrte Apps (Bundle-IDs). nil bei älteren Dateien.
    var blockedBundles: [String]? = nil
}

enum ShieldEnforcer {
    static let releaseActivityName = "omen.release"
    /// In Entwicklerforen scheitern Listen ab rund 50 bis 100 Einträgen vollständig. 30 lässt Abstand.
    static let maximumFilterDomains = 30

    private static var store: ManagedSettingsStore { ManagedSettingsStore(named: ManagedSettingsStore.Name("Omen")) }

    static func tokens(_ data: Data?) throws -> Set<ApplicationToken> {
        guard let data else { return [] }
        return try JSONDecoder().decode(Set<ApplicationToken>.self, from: data)
    }

    /// Setzt alle Poleward-Sperren der Bildschirmzeit: gewählte Apps, Apples Filter für nicht jugendfreie Websites
    /// in Safari und anderen WebKit-Browsern, Löschschutz und automatische Uhrzeit.
    static func lock(_ plan: ShieldPlan) throws {
        let selected = try tokens(plan.blockedApps).subtracting(tokens(plan.essentialApps))
        let settings = store
        settings.shield.applications = selected.isEmpty ? nil : selected
        // Apps aus dem Katalog kennt Poleward nur über ihre Kennung: iOS sperrt sie und blendet sie aus.
        let named = Set((plan.blockedBundles ?? []).map { Application(bundleIdentifier: $0) })
        settings.application.blockedApplications = named.isEmpty ? nil : named
        let extra = Set(plan.filterDomains.prefix(maximumFilterDomains).map { WebDomain(domain: $0) })
        settings.webContent.blockedByFilter = plan.webFilter == false ? nil : WebContentSettings.FilterPolicy.auto(extra, except: [])
        settings.application.denyAppRemoval = plan.preventAppRemoval ? true : nil
        // Ohne automatische Uhrzeit liessen sich Wartezeiten und Freigabefristen über das Datum umgehen.
        settings.dateAndTime.requireAutomaticDateAndTime = true
    }

    /// Entfernt ausschliesslich die von Poleward gesetzten Sperren.
    static func release() {
        let settings = store
        settings.shield.applications = nil
        settings.application.blockedApplications = nil
        settings.webContent.blockedByFilter = nil
        settings.application.denyAppRemoval = nil
        settings.dateAndTime.requireAutomaticDateAndTime = nil
    }

    // MARK: Gemeinsame Datei

    private static func planURL() throws -> URL {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "OmenAppGroup") as? String,
              let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else {
            throw NSError(domain: "Omen", code: 1, userInfo: [NSLocalizedDescriptionKey: "App Group fehlt."])
        }
        let folder = container.appendingPathComponent("Omen", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("shield.json")
    }

    static func save(_ plan: ShieldPlan) throws {
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(plan).write(to: try planURL(), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func loadPlan() throws -> ShieldPlan {
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(ShieldPlan.self, from: Data(contentsOf: try planURL()))
    }
}
