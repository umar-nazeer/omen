import Foundation

struct BlocklistImporter {
    let normalizer: DomainNormalizer
    let excludedPlatforms: Set<String>

    func parse(_ data: Data, minimum: Int = 1000) throws -> Set<String> {
        guard data.count <= 16_000_000, let text = String(data: data, encoding: .utf8) else {
            throw OmenError.message(L("The list is too large or not readable as UTF-8. The current list stays in place.", "Die Liste ist zu gross oder nicht als UTF-8 lesbar. Der bisherige Bestand bleibt erhalten."))
        }
        var domains = Set<String>()
        for (index, raw) in text.components(separatedBy: .newlines).enumerated() {
            let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if value.isEmpty || value.hasPrefix("#") { continue }
            guard !value.contains("/"), !value.contains(":"), !value.contains("@"), !value.contains("?"), !value.contains("#"),
                  let domain = try? normalizer.normalize(value) else {
                throw OmenError.message(L("Invalid list entry in line \(index + 1). The whole update was rejected.", "Ungültiger Listeneintrag in Zeile \(index + 1). Das gesamte Update wurde abgelehnt."))
            }
            // Tenant subdomains can be blocked without blocking the shared host itself.
            let tenantHosts: Set<String> = ["blogspot.com", "wordpress.com", "tumblr.com", "github.io"]
            if excludedPlatforms.contains(where: { domain == $0 || (!tenantHosts.contains($0) && DomainNormalizer.covers($0, domain)) }) { continue }
            domains.insert(domain)
        }
        guard domains.count >= minimum else { throw OmenError.message(L("The new list is empty or unusually small. The current list stays in place.", "Die neue Liste ist leer oder ungewöhnlich klein. Der bisherige Bestand bleibt erhalten.")) }
        return domains
    }
}

struct ContentRule: Codable, Equatable {
    struct Trigger: Codable, Equatable {
        var urlFilter: String
        enum CodingKeys: String, CodingKey { case urlFilter = "url-filter" }
    }
    struct Action: Codable, Equatable { var type: String }
    var trigger: Trigger
    var action: Action
}

enum SafariRuleCompiler {
    static let maximumRules = 150_000
    /// Regel für den freigegebenen Zustand: gültig, trifft aber keine echte Adresse.
    static let neutralRule = ContentRule(trigger: .init(urlFilter: "^https?://omen-disabled\\.invalid/"), action: .init(type: "block"))

    // HTTP(S), jede Unterdomain, optionale Zugangsdaten, DNS-Schlusspunkt und Port, alle Pfade. Die Domaingrenze ist zwingend.
    static func pattern(_ domain: String) -> String {
        let escaped = domain.replacingOccurrences(of: ".", with: "\\.")
        // WebKit's content-blocker parser rejects alternation. One optional prefix group covers subdomains and user info.
        return "^https?://([^/?#]*[.@])?" + escaped + "\\.?([:/?#].*)?$"
    }

    static func block(_ domain: String) -> ContentRule {
        ContentRule(trigger: .init(urlFilter: pattern(domain)), action: .init(type: "block"))
    }

    /// Gesamtliste in einer Datei. Die App verteilt die Regeln über RulePlanner; diese Form bleibt für Prüfungen.
    static func compile(baseline: Baseline, policy: ProtectionPolicy, searchRules: [ContentRule]) throws -> [ContentRule] {
        let domains = baseline.allDomains.union(policy.manualDomains)
        guard domains.count + searchRules.count <= maximumRules else {
            throw OmenError.message(L("The full list exceeds Safari's limit of 150,000 rules. Nothing was cut; the last valid list stays in place.", "Die vollständige Liste überschreitet Safaris Limit von 150 000 Regeln. Nichts wurde gekürzt; der letzte gültige Bestand bleibt erhalten."))
        }
        if policy.paused { return [neutralRule] }
        var rules = domains.sorted().map { block($0) }
        rules += searchRules
        return rules
    }
}

/// Mitgelieferte Casino-Liste: die Domains und dazu Regeln für Wörter im Namen einer Website.
struct CasinoList: Codable, Equatable {
    var domains: [String]
    var rules: [ContentRule]
    /// Grösse der Quelle. Domains, die schon ein Wortfilter trifft, stehen nicht einzeln in `domains`.
    var listed: Int? = nil

    /// Alle Regeln der Casino-Erweiterung, wie tools/prepare_data.py (casino_rules) sie schreibt.
    var contentRules: [ContentRule] { domains.sorted().map { SafariRuleCompiler.block($0) } + rules }
}

/// Verteilt die Regeln auf mehrere Safari-Erweiterungen: die Pornografie-Liste in gleich grosse Teile,
/// die Casino-Liste in den letzten Listenplatz, persönliche Domains und Wortfilter in eine eigene Erweiterung.
enum RulePlanner {
    static let personalSlot = "personal"

    /// Regelplatz der Casino-Liste bei `shards` Listenplätzen: der letzte.
    static func casinoSlot(shards: Int) -> String { String(max(1, shards)) }

    static func slots(shards: Int) -> [String] {
        (1...max(1, shards)).map { String($0) } + [personalSlot]
    }

    /// Anzeigename der Safari-Erweiterung eines Regelplatzes. Muss zu den Targets im Xcode-Projekt passen.
    static func slotTitle(_ slot: String) -> String {
        switch slot {
        case "1": return "Poleward Porn Blocker 1"
        case "2": return "Poleward Porn Blocker 2"
        case "3": return "Poleward Casino Blocker"
        case personalSlot: return "Poleward Word Filter"
        default: return "Poleward Blocker \(slot)"
        }
    }

    /// Ohne `casino` belegt die Liste alle `shards` Plätze. Mit `casino` trägt der letzte Listenplatz die
    /// Casino-Regeln, die Liste verteilt sich auf die Plätze davor.
    static func plan(baseline: Baseline, policy: ProtectionPolicy, searchRules: [ContentRule], shards: Int,
                     casino: [ContentRule]? = nil) throws -> [String: [ContentRule]] {
        let total = max(1, shards)
        if policy.paused {
            return Dictionary(uniqueKeysWithValues: slots(shards: total).map { ($0, [SafariRuleCompiler.neutralRule]) })
        }
        let count = casino == nil ? total : max(1, total - 1)
        let base = baseline.allDomains
        let sorted = base.sorted()
        let size = max(1, (sorted.count + count - 1) / count)
        guard size <= SafariRuleCompiler.maximumRules, (casino?.count ?? 0) <= SafariRuleCompiler.maximumRules else {
            throw OmenError.message(L("One part of the list exceeds Safari's limit of 150,000 rules. Nothing was cut; the last valid list stays in place.", "Ein Teil der Liste überschreitet Safaris Limit von 150 000 Regeln. Nichts wurde gekürzt; der letzte gültige Bestand bleibt erhalten."))
        }
        var result: [String: [ContentRule]] = [:]
        if let casino { result[casinoSlot(shards: total)] = casino.isEmpty ? [SafariRuleCompiler.neutralRule] : casino }
        for index in 0..<count {
            let start = min(index * size, sorted.count)
            let end = min(start + size, sorted.count)
            let rules = sorted[start..<end].map { SafariRuleCompiler.block($0) }
            result[String(index + 1)] = rules.isEmpty ? [SafariRuleCompiler.neutralRule] : rules
        }
        let personal = policy.manualDomains.filter { !base.contains($0) }.sorted()
        guard personal.count + searchRules.count <= SafariRuleCompiler.maximumRules else {
            throw OmenError.message(L("Your own blocks exceed Safari's limit of 150,000 rules.", "Die persönlichen Sperren überschreiten Safaris Limit von 150 000 Regeln."))
        }
        let personalRules = personal.map { SafariRuleCompiler.block($0) } + searchRules
        result[personalSlot] = personalRules.isEmpty ? [SafariRuleCompiler.neutralRule] : personalRules
        return result
    }

    /// Fertig kodierte Regeldateien je Erweiterung. Schrägstriche bleiben unmaskiert, das spart rund 3 Bytes je Regel.
    static func encodedPlan(baseline: Baseline, policy: ProtectionPolicy, searchRules: [ContentRule], shards: Int,
                            casino: [ContentRule]? = nil) throws -> [String: Data] {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes, .sortedKeys]
        return try plan(baseline: baseline, policy: policy, searchRules: searchRules, shards: shards, casino: casino)
            .mapValues { try encoder.encode($0) }
    }
}
