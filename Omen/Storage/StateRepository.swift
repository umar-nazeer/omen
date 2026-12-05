import Foundation
import CryptoKit

enum OmenConfiguration {
    private static func info(_ key: String) -> String? { Bundle.main.object(forInfoDictionaryKey: key) as? String }
    static var groupID: String { info("OmenAppGroup") ?? "group.local.omen.personal" }
    static var blockerPrefix: String { info("OmenBlockerPrefix") ?? "local.omen.personal.Blocker" }
    static var refreshTaskID: String { info("OmenRefreshTaskID") ?? "local.omen.personal.refresh" }
    /// Anzahl der Erweiterungen für den Grundbestand. Muss zu den Targets im Xcode-Projekt passen.
    static var baselineShards: Int { max(1, min(8, Int(info("OmenBaselineShards") ?? "") ?? 3)) }
    static var slots: [String] { RulePlanner.slots(shards: baselineShards) }

    static func blockerID(_ slot: String) -> String {
        blockerPrefix + (slot == RulePlanner.personalSlot ? "Personal" : slot)
    }
    static func slotTitle(_ slot: String) -> String { RulePlanner.slotTitle(slot) }
}

/// Zeiger auf den gültigen Stand. `files` ordnet jeder Safari-Erweiterung die Prüfsumme ihrer Regeldatei zu.
struct GenerationPointer: Codable, Equatable {
    var generation: String
    var files: [String: String]
    var reloadSucceededAt: Date?
    /// Regelplatz → Prüfsumme, deren Übernahme Safari zuletzt bestätigt hat. Weicht sie von `files` ab
    /// (Erweiterung war deaktiviert oder der Abgleich wurde unterbrochen), lädt Poleward diesen Platz nach.
    var confirmed: [String: String]?

    func isConfirmed(_ slot: String) -> Bool {
        guard let hash = files[slot] else { return false }
        return confirmed?[slot] == hash
    }
}

struct LoadedState {
    var state: SavedState
    /// nil bei einem Speicherstand im früheren Format (eine einzige Regeldatei). Er wird beim Start neu geschrieben.
    var pointer: GenerationPointer?
}

final class StateRepository: @unchecked Sendable {
    let root: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(root: URL) throws {
        self.root = root
        encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("blobs", isDirectory: true), withIntermediateDirectories: true)
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        var directory = root; try directory.setResourceValues(values)
    }

    static func live() throws -> StateRepository {
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: OmenConfiguration.groupID) else {
            throw OmenError.message(L("The App Group entitlement is missing. The full app must be signed with matching Apple profiles.", "Die App-Group-Berechtigung fehlt. Die vollständige App muss mit passenden Apple-Profilen signiert werden."))
        }
        return try StateRepository(root: container.appendingPathComponent("Omen", isDirectory: true))
    }

    private var activeURL: URL { root.appendingPathComponent("active.json") }
    private var pendingURL: URL { root.appendingPathComponent("pending.json") }
    private func blobURL(_ hash: String) -> URL { root.appendingPathComponent("blobs", isDirectory: true).appendingPathComponent(hash + ".json") }
    private func stateURL(_ generation: String) -> URL { root.appendingPathComponent(generation, isDirectory: true).appendingPathComponent("state.json") }

    static func isHash(_ value: String) -> Bool {
        value.count == 64 && value.allSatisfy { "0123456789abcdef".contains($0) }
    }

    func load() throws -> LoadedState? {
        guard FileManager.default.fileExists(atPath: activeURL.path) else { return nil }
        let data = try Data(contentsOf: activeURL)
        if let pointer = try? decoder.decode(GenerationPointer.self, from: data) {
            guard UUID(uuidString: pointer.generation) != nil else { throw OmenError.message(L("Invalid saved state. No automatic reset.", "Ungültiger Speicherstand. Kein automatisches Zurücksetzen.")) }
            for hash in Set(pointer.files.values) {
                guard Self.isHash(hash), let rules = try? Data(contentsOf: blobURL(hash), options: .mappedIfSafe), Self.hash(rules) == hash else {
                    throw OmenError.message(L("The saved filter rules are damaged. Protection status unconfirmed.", "Die gespeicherten Filterregeln sind beschädigt. Schutzstatus unbestätigt."))
                }
            }
            return LoadedState(state: try loadState(pointer.generation), pointer: pointer)
        }
        // Früheres Format: { generation, ruleHash } mit einer einzigen rules.json im Generationsordner.
        struct LegacyPointer: Decodable { var generation: String; var ruleHash: String }
        let legacy = try decoder.decode(LegacyPointer.self, from: data)
        guard UUID(uuidString: legacy.generation) != nil else { throw OmenError.message(L("Invalid saved state. No automatic reset.", "Ungültiger Speicherstand. Kein automatisches Zurücksetzen.")) }
        return LoadedState(state: try loadState(legacy.generation), pointer: nil)
    }

    private func loadState(_ generation: String) throws -> SavedState {
        let state = try decoder.decode(SavedState.self, from: Data(contentsOf: stateURL(generation)))
        guard state.schema == 1 else { throw OmenError.message(L("Unknown storage format. The existing data stays in place.", "Unbekanntes Speicherformat. Die vorhandenen Daten bleiben erhalten.")) }
        return state
    }

    /// Schreibt den vorgeschlagenen Stand neben den gültigen. Unveränderte Regeldateien werden nicht erneut geschrieben.
    func stage(_ state: SavedState, rules: [String: Data]) throws -> GenerationPointer {
        let generation = UUID().uuidString
        let folder = root.appendingPathComponent(generation, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var files: [String: String] = [:]
        for (slot, data) in rules {
            let hash = Self.hash(data)
            let url = blobURL(hash)
            if !FileManager.default.fileExists(atPath: url.path) { try write(data, to: url) }
            files[slot] = hash
        }
        try write(encoder.encode(state), to: stateURL(generation))
        let pointer = GenerationPointer(generation: generation, files: files, reloadSucceededAt: nil)
        try write(encoder.encode(pointer), to: pendingURL)
        return pointer
    }

    func commit(_ pointer: GenerationPointer) throws {
        try write(encoder.encode(pointer), to: activeURL)
        try? discardPending()
        // Keep active + one previous generation only. Cleanup is optional and never removes active files.
        let entries = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.creationDateKey])) ?? []
        let generations = entries
            .filter { UUID(uuidString: $0.lastPathComponent) != nil }
            .sorted { ((try? $0.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast) > ((try? $1.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast) }
        for old in generations.dropFirst(2) where old.lastPathComponent != pointer.generation { try? FileManager.default.removeItem(at: old) }
        let keep = Set(pointer.files.values.map { $0 + ".json" })
        let blobs = (try? FileManager.default.contentsOfDirectory(at: root.appendingPathComponent("blobs", isDirectory: true), includingPropertiesForKeys: nil)) ?? []
        for blob in blobs where !keep.contains(blob.lastPathComponent) { try? FileManager.default.removeItem(at: blob) }
    }

    /// Aktualisiert nur den Zeiger des gültigen Stands, etwa nach einem nachgeholten Safari-Abgleich.
    func updateActive(_ pointer: GenerationPointer) throws {
        try write(encoder.encode(pointer), to: activeURL)
    }

    func hasPending() -> Bool { FileManager.default.fileExists(atPath: pendingURL.path) }

    func discardPending() throws {
        if FileManager.default.fileExists(atPath: pendingURL.path) { try FileManager.default.removeItem(at: pendingURL) }
    }

    private func write(_ data: Data, to url: URL) throws {
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func hash(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
}
