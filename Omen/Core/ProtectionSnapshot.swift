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
    /// Wozu es dient, warum es ein eigenes Bauteil ist und was es bewirkt.
    var purpose: String = ""
}

/// Eine einzige Lesart des Schutzzustands für Übersicht, Statusobjekt und Bauteil-Ansicht.
/// Sie entspricht `layerStates()` und `lageJetzt()` im Testlabor (Preview/testlabor/index.html).
struct ProtectionSnapshot: Equatable {
    enum Phase: Equatable {
        case setup
        case locked
        case released(until: Date?)
        /// Die Frist ist vorbei, der gespeicherte Stand aber noch nicht umgeschrieben: die Bildschirmzeit
        /// sperrt bereits wieder, Safari folgt, sobald Poleward die Regeln neu geladen hat.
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

    /// Ein kurzer Satz für die grosse Zeile der Übersicht: was jetzt zu tun ist, oder dass nichts zu tun ist.
    var callToAction: String {
        switch phase {
        case .setup: return "Richte Poleward ein."
        case .released: return "Der Schutz ist pausiert."
        case .expired: return "Der Schutz startet neu."
        case .locked: break
        }
        let missing = safari.filter { !$0.seated }.count
        if missing == 1 { return "Schalte 1 Erweiterung in Safari ein." }
        if missing > 1 { return "Schalte \(missing) Erweiterungen in Safari ein." }
        if !screenTime.seated { return "Erlaube die Bildschirmzeit." }
        if tone == .confirmed { return "Du bist geschützt." }
        return "Safari lädt die Regeln."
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
                ? "Die Bildschirmzeit sperrt bereits wieder. Safari folgt, sobald Poleward die Regeln neu geladen hat."
                : "Safari sperrt wieder, sobald Poleward die Regeln neu geladen hat. Der Bildschirmzeit-Zugriff fehlt."
        case .released(let until):
            headline = "Alles freigegeben"
            tone = .released
            if let until {
                explanation = facts.screenTime
                    ? "Freigegeben bis \(format(until)). Danach sperrt die Bildschirmzeit sofort wieder, Safari beim nächsten Öffnen von Poleward."
                    : "Freigegeben bis \(format(until)). Danach sperrt Safari wieder, sobald du Poleward öffnest."
            } else {
                explanation = "Unbegrenzt freigegeben. Der Schutz ist aus, bis du ihn in der Übersicht wieder aktivierst."
            }
        case .locked:
            if safariConfirmed && facts.screenTime {
                headline = "Schutz bestätigt"
                tone = .confirmed
                explanation = "Poleward filtert gelistete Websites und ausgewählte Suchbegriffe in Safari. Apples Filter greift zusätzlich in allen Browsern. Prüfe die Wirkung auf diesem iPhone."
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
                       function: function(of: slot, slots: facts.slots), purpose: purpose(of: slot, slots: facts.slots))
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
            return part(.pending, true, "Die Frist ist abgelaufen. Safari sperrt wieder, sobald Poleward die Regeln neu geladen hat.")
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
                       function: "Schützt ausserhalb von Safari: andere Browser, Apps und das Löschen von Poleward.",
                       purpose: "Die vier Erweiterungen wirken nur in Safari. Mit diesem Zugriff greift Apples Filter auch in Chrome, Firefox und In-App-Browsern, gesperrte Apps bleiben zu, und solange Poleward sperrt, lässt sich auf diesem iPhone keine App löschen.")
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
        if slot == RulePlanner.personalSlot { return "Filtert Suchbegriffe, verdächtige Wörter in Adressen und deine eigenen Sperren." }
        let lists = slots.filter { $0 != RulePlanner.personalSlot }
        guard lists.count > 1, let index = lists.firstIndex(of: slot) else { return "Sperrt in Safari die Websites der Sperrliste." }
        if index == lists.count - 1 { return "Sperrt Online-Casinos, Sportwetten und Poker in Safari." }
        if lists.count == 2 { return "Sperrt in Safari die Websites der Pornografie-Liste." }
        return "Sperrt in Safari Teil \(index + 1) von \(lists.count - 1) der Pornografie-Liste."
    }

    /// Wozu eine Safari-Erweiterung dient, warum sie ein eigenes Bauteil ist und was sie bewirkt.
    static func purpose(of slot: String, slots: [String]) -> String {
        if slot == RulePlanner.personalSlot {
            return "Fängt ab, was in keiner Liste steht: Suchanfragen nach Pornografie, Glücksspiel, Bordellen, Stripclubs und Escort, dazu Websites mit solchen Wörtern im Namen. Hier liegen auch die Websites, die du selbst sperrst."
        }
        let lists = slots.filter { $0 != RulePlanner.personalSlot }
        guard lists.count > 1, let index = lists.firstIndex(of: slot) else {
            return "Bekannte Websites laden gar nicht erst, auch nicht über Links oder Unterseiten."
        }
        if index == lists.count - 1 {
            return "Eine eigene Liste mit Zehntausenden Glücksspiel-Seiten, getrennt von der Pornografie, damit jede Kategorie für sich geprüft werden kann. Zusätzlich bleibt jede Adresse leer, die Wörter wie «casino» oder «poker» im Namen trägt."
        }
        if index == 0 {
            return "Bekannte Porno-Seiten laden gar nicht erst, auch nicht über Links oder Unterseiten. Die Liste ist sehr gross; in Teilen lädt Safari sie schnell und zuverlässig. Dieser Teil trägt den Anfang der Liste."
        }
        return "Setzt die Pornografie-Liste fort. Fehlt ein Teil, bleibt dieser Abschnitt der Liste offen: nur zusammen sind die Teile vollständig."
    }
}
