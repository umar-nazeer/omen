import Foundation

/// Ton eines Bauteils. In der Oberfläche trägt jeder Ton ein Wort, ein Symbol und einen Satz;
/// Farbe und Bewegung allein tragen keine Aussage.
enum PartTone: String, Equatable, CaseIterable {
    /// Vom Modell bestätigte Konfiguration.
    case confirmed
    /// Eingerichtet, aber ein Baustein fehlt.
    case fault
    /// Von der Vertrauensperson gewollte Freigabe.
    case released
    /// Aktiv oder unterwegs, aber noch nicht bestätigt.
    case pending
    /// Noch nicht eingerichtet.
    case idle

    var word: String {
        switch self {
        case .confirmed: return "Bestätigt"
        case .fault: return "Störung"
        case .released: return "Freigegeben"
        case .pending: return "Offen"
        case .idle: return "Nicht eingerichtet"
        }
    }
}

/// Was das Modell über Einrichtung, Safari und Bildschirmzeit weiss. Reine Werte ohne Systemaufrufe,
/// damit sich die Lesart ohne iPhone prüfen lässt.
struct ProtectionFacts: Equatable {
    var initialized: Bool
    var paused: Bool
    /// Ende einer zeitlich begrenzten Freigabe. nil bei aktiver Sperre oder bei unbegrenzter Freigabe.
    var releasedUntil: Date?
    var preventAppRemoval: Bool
    /// Regelplätze in Anzeigereihenfolge.
    var slots: [String]
    /// Regelplatz → in Safari aktiviert. Fehlt ein Eintrag, hat Safari keinen Status gemeldet.
    var enabled: [String: Bool]
    /// Regelplätze, deren aktuelle Regeldatei Safari bestätigt übernommen hat.
    var confirmed: Set<String>
    var screenTime: Bool
}

/// Ein Bauteil des Schutzes: eine Safari-Erweiterung oder der Bildschirmzeit-Zugriff.
struct PartStatus: Equatable, Identifiable {
    static let screenTimeID = "screentime"
    /// Regelplatz der Safari-Erweiterung oder `screenTimeID`.
    var id: String
    var title: String
    var tone: PartTone
    /// false: das Bauteil fehlt und bleibt in der Darstellung sichtbar offen.
    var seated: Bool
    /// Der vorhandene Status in einem Satz.
    var detail: String
    /// Was das Bauteil leistet, in einem Satz.
    var function: String
}

/// Eine einzige Lesart des Schutzzustands für Übersicht, Statusobjekt und Bauteil-Ansicht.
/// Sie entspricht `layerStates()` und `lageJetzt()` im Testlabor (Preview/testlabor/index.html).
struct ProtectionSnapshot: Equatable {
    enum Phase: Equatable {
        case setup
        case locked
        case released(until: Date?)
        /// Die Frist ist vorbei, der gespeicherte Stand aber noch nicht umgeschrieben: die Bildschirmzeit
        /// sperrt bereits wieder, Safari folgt, sobald Omen die Regeln neu geladen hat.
        case expired
    }

    var phase: Phase
    /// Ein Eintrag je Safari-Erweiterung, in der Reihenfolge der Regelplätze.
    var safari: [PartStatus]
    var screenTime: PartStatus
    var headline: String
    var tone: PartTone
    var explanation: String

    var parts: [PartStatus] { safari + [screenTime] }
    var openParts: [PartStatus] { parts.filter { !$0.seated } }

    static let baselineID = "baseline"

    /// Bauteile für die Übersicht: Die Teile der Sperrliste stehen als eine Zeile, solange sie denselben Stand haben.
    /// Weicht ein Teil ab, steht jeder einzeln da.
    var summaryParts: [PartStatus] {
        let lists = Array(safari.dropLast())
        guard lists.count > 1, let first = lists.first, let personal = safari.last,
              lists.allSatisfy({ $0.tone == first.tone && $0.seated == first.seated && $0.detail == first.detail }) else { return parts }
        let merged = PartStatus(id: Self.baselineID, title: "Omen Browsing Blocker", tone: first.tone, seated: first.seated,
                                detail: first.detail, function: "Sperrt in Safari die Websites der Sperrliste, verteilt auf \(lists.count) Teile.")
        return [merged, personal, screenTime]
    }

    /// Eine Zeile neben dem Zeichen. Sie widerspricht der Überschrift nie: Während einer Freigabe und nach
    /// Ablauf der Frist steht der Grund da, sonst jedes offene oder unbestätigte Bauteil beim Namen.
    var openSummary: String {
        switch phase {
        case .released: return "Alle Bauteile freigegeben"
        case .expired: return "Safari wartet auf neue Regeln"
        case .setup, .locked: break
        }
        let names = parts.filter { !$0.seated || $0.tone == .pending }.map { $0.title }
        if names.isEmpty { return "Kein Bauteil offen" }
        if names.count == parts.count { return "Alle \(names.count) Bauteile offen" }
        return "Offen: " + names.joined(separator: ", ")
    }

    /// true, solange eine Freigabe im gespeicherten Stand steht: laufend oder abgelaufen und noch nicht umgeschrieben.
    var canRelock: Bool {
        switch phase {
        case .released, .expired: return true
        case .setup, .locked: return false
        }
    }

    init(facts: ProtectionFacts, now: Date = Date(),
         format: (Date) -> String = { $0.formatted(date: .abbreviated, time: .shortened) }) {
        let phase: Phase
        if !facts.initialized {
            phase = .setup
        } else if facts.paused {
            if let until = facts.releasedUntil, until <= now { phase = .expired } else { phase = .released(until: facts.releasedUntil) }
        } else {
            phase = .locked
        }
        let release = facts.releasedUntil.map { "Freigegeben bis " + format($0) } ?? "Unbegrenzt freigegeben"
        let safari = facts.slots.map { Self.safariPart($0, facts: facts, phase: phase, release: release) }
        let screenTime = Self.screenTimePart(facts: facts, phase: phase, release: release)
        let all = safari + [screenTime]
        let safariConfirmed = !facts.slots.isEmpty
            && facts.slots.allSatisfy({ facts.enabled[$0] == true && facts.confirmed.contains($0) })

        self.phase = phase
        self.safari = safari
        self.screenTime = screenTime
        switch phase {
        case .setup:
            headline = "Noch nicht eingerichtet"
            tone = .idle
            explanation = "Zuerst legt deine Vertrauensperson ihr Passwort fest."
        case .expired:
            headline = "Frist abgelaufen"
            tone = .pending
            explanation = facts.screenTime
                ? "Die Bildschirmzeit sperrt bereits wieder. Safari folgt, sobald Omen die Regeln neu geladen hat."
                : "Safari sperrt wieder, sobald Omen die Regeln neu geladen hat. Der Bildschirmzeit-Zugriff fehlt."
        case .released(let until):
            headline = "Alles freigegeben"
            tone = .released
            if let until {
                explanation = facts.screenTime
                    ? "Freigegeben bis \(format(until)). Danach sperrt die Bildschirmzeit sofort wieder, Safari beim nächsten Öffnen von Omen."
                    : "Freigegeben bis \(format(until)). Danach sperrt Safari wieder, sobald du Omen öffnest."
            } else {
                explanation = "Unbegrenzt freigegeben. Der Schutz ist aus, bis jemand in der Verwaltung wieder sperrt."
            }
        case .locked:
            if safariConfirmed && facts.screenTime {
                headline = "Schutz bestätigt"
                tone = .confirmed
                explanation = "Omen filtert gelistete Websites und ausgewählte Suchbegriffe in Safari. Apples Filter greift zusätzlich in allen Browsern. Prüfe die Wirkung auf diesem iPhone."
            } else if safariConfirmed {
                headline = "Safari bestätigt, System offen"
                tone = .fault
                explanation = "Ohne Bildschirmzeit-Zugriff bleiben andere Browser, In-App-Browser und Apps ungefiltert."
            } else {
                headline = "Einrichtung prüfen"
                tone = all.contains(where: { $0.tone == .fault }) ? .fault : .pending
                explanation = all.contains(where: { !$0.seated })
                    ? "Der Schutz wirkt nur teilweise, bis die offenen Bauteile wieder aktiv sind."
                    : "Safari hat die aktuellen Regeln noch nicht bestätigt."
            }
        }
    }

    // MARK: Bauteile

    private static func safariPart(_ slot: String, facts: ProtectionFacts, phase: Phase, release: String) -> PartStatus {
        func part(_ tone: PartTone, _ seated: Bool, _ detail: String) -> PartStatus {
            PartStatus(id: slot, title: RulePlanner.slotTitle(slot), tone: tone, seated: seated, detail: detail,
                       function: function(of: slot, slots: facts.slots))
        }
        guard let enabled = facts.enabled[slot] else {
            return part(facts.initialized ? .pending : .idle, false, "Safari-Status ist nicht verfügbar.")
        }
        guard enabled else {
            return facts.initialized
                ? part(.fault, false, "In Safari deaktiviert. Dieser Teil der Sperrliste wirkt dort nicht.")
                : part(.idle, false, "In Safari noch nicht aktiviert.")
        }
        let confirmed = facts.confirmed.contains(slot)
        switch phase {
        case .setup:
            // Vor der Einrichtung liefert die Erweiterung den mitgelieferten Bestand.
            return part(.pending, true, "Aktiviert mit dem mitgelieferten Bestand. Die Einrichtung ist offen.")
        case .expired:
            return part(.pending, true, "Die Frist ist abgelaufen. Safari sperrt wieder, sobald Omen die Regeln neu geladen hat.")
        case .released:
            return confirmed
                ? part(.released, true, release + ". So lange gelten hier keine Regeln.")
                : part(.pending, true, "Aktiviert. Übernahme der Freigabe unbestätigt.")
        case .locked:
            return confirmed
                ? part(.confirmed, true, "Aktiviert; aktuelle Regeln von Safari übernommen.")
                : part(.pending, true, "Aktiviert. Übernahme der aktuellen Regeln unbestätigt.")
        }
    }

    private static func screenTimePart(facts: ProtectionFacts, phase: Phase, release: String) -> PartStatus {
        func part(_ tone: PartTone, _ seated: Bool, _ detail: String) -> PartStatus {
            PartStatus(id: PartStatus.screenTimeID, title: "Bildschirmzeit-Zugriff", tone: tone, seated: seated, detail: detail,
                       function: "Erlaubt Apples Filter in allen Browsern, die App-Sperren und den Löschschutz.")
        }
        guard facts.screenTime else {
            return facts.initialized
                ? part(.fault, false, "Kein Zugriff. Andere Browser, In-App-Browser und Apps bleiben ungefiltert.")
                : part(.idle, false, "Noch nicht erlaubt.")
        }
        let shields = facts.preventAppRemoval ? "Systemfilter, App-Sperren und Löschschutz" : "Systemfilter und App-Sperren"
        switch phase {
        case .setup:
            return part(.pending, true, "Zugriff erteilt. Die Einrichtung ist offen.")
        case .expired:
            // Eine abgelaufene Freigabe zählt für die Bildschirmzeit bereits als gesperrt (AppModel.applyShields).
            return part(.confirmed, true, "Die Frist ist abgelaufen: \(shields) gelten wieder.")
        case .released:
            return part(.released, true, release + ". So lange ruhen Systemfilter, App-Sperren und Löschschutz.")
        case .locked:
            return part(.confirmed, true, facts.preventAppRemoval
                ? "Zugriff erteilt: \(shields) sind gesetzt."
                : "Zugriff erteilt: \(shields) sind gesetzt. Der Löschschutz ist aus.")
        }
    }

    /// Die Aufgabe einer Safari-Erweiterung in einem Satz.
    static func function(of slot: String, slots: [String]) -> String {
        if slot == RulePlanner.personalSlot { return "Sperrt in Safari deine eigenen Domains und filtert ausgewählte Suchanfragen." }
        let shards = slots.filter { $0 != RulePlanner.personalSlot }
        guard shards.count > 1, let index = shards.firstIndex(of: slot) else { return "Sperrt in Safari die Domains des Grundbestands." }
        return "Sperrt in Safari Teil \(index + 1) von \(shards.count) des Grundbestands."
    }
}
