import Foundation

/// Ein Eintrag im lokalen Protokoll. Die Vertrauensperson sieht hier, wann der Schutz geschwächt war.
struct OmenEvent: Codable, Identifiable, Equatable {
    enum Level: String, Codable { case info, warning }
    var id = UUID()
    var date: Date
    var level: Level
    var text: String
}

struct JournalFile: Codable {
    var events: [OmenEvent] = []
    /// Zuletzt beobachteter Zustand je Schutzbaustein, damit nur Wechsel protokolliert werden.
    var observed: [String: Bool] = [:]
    var lastListCheck: Date?
}

/// Kleines Protokoll im gemeinsamen App-Group-Ordner. Es verlässt das Gerät nicht.
final class Journal {
    static let maximumEvents = 300
    private let url: URL
    private(set) var file: JournalFile

    init(root: URL) {
        url = root.appendingPathComponent("journal.json")
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        if let data = try? Data(contentsOf: url), let stored = try? decoder.decode(JournalFile.self, from: data) {
            file = stored
        } else {
            file = JournalFile()
        }
    }

    func log(_ text: String, level: OmenEvent.Level = .info, now: Date = Date()) {
        file.events.insert(OmenEvent(date: now, level: level, text: text), at: 0)
        if file.events.count > Self.maximumEvents { file.events.removeLast(file.events.count - Self.maximumEvents) }
        save()
    }

    /// Protokolliert nur den Wechsel eines Zustands. Die erste Beobachtung wird gemerkt, aber nicht gemeldet.
    func observe(_ key: String, value: Bool, lost: String, restored: String) {
        let previous = file.observed[key]
        guard previous != value else { return }
        file.observed[key] = value
        if let previous, previous != value {
            log(value ? restored : lost, level: value ? .info : .warning)
        } else {
            save()
        }
    }

    func setListCheck(_ date: Date) {
        file.lastListCheck = date
        save()
    }

    private func save() {
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(file) else { return }
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
