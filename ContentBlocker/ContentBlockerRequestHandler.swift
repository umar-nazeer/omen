import Foundation
import UniformTypeIdentifiers
import CryptoKit

/// Gemeinsamer Code aller Poleward-Inhaltsblocker. Jede Erweiterung liefert genau die Regeldatei ihres Platzes
/// (Info.plist-Schlüssel OmenRuleSlot): einen Teil des Grundbestands oder die persönlichen Sperren.
final class ContentBlockerRequestHandler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        do {
            guard let slot = Bundle.main.object(forInfoDictionaryKey: "OmenRuleSlot") as? String, !slot.isEmpty else {
                throw NSError(domain: "Omen", code: 6, userInfo: [NSLocalizedDescriptionKey: "Regelplatz fehlt."])
            }
            guard let provider = NSItemProvider(contentsOf: try rulesURL(slot: slot)) else { throw NSError(domain: "Omen", code: 5) }
            let item = NSExtensionItem(); item.attachments = [provider]
            context.completeRequest(returningItems: [item], completionHandler: nil)
        } catch { context.cancelRequest(withError: error) }
    }

    private func rulesURL(slot: String) throws -> URL {
        guard let fallback = Bundle.main.url(forResource: "rules-" + slot, withExtension: "json") else { throw NSError(domain: "Omen", code: 4) }
        guard let group = Bundle.main.object(forInfoDictionaryKey: "OmenAppGroup") as? String,
              let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else {
            throw NSError(domain: "Omen", code: 1, userInfo: [NSLocalizedDescriptionKey: "App Group fehlt."])
        }
        let root = container.appendingPathComponent("Omen")
        let pending = root.appendingPathComponent("pending.json"), active = root.appendingPathComponent("active.json")
        let pointerURL = FileManager.default.fileExists(atPath: pending.path) ? pending : active
        // Vor der Einrichtung gilt der mitgelieferte Bestand.
        guard FileManager.default.fileExists(atPath: pointerURL.path) else { return fallback }
        struct Pointer: Decodable { var generation: String; var files: [String: String]? }
        let pointer = try JSONDecoder().decode(Pointer.self, from: Data(contentsOf: pointerURL))
        guard UUID(uuidString: pointer.generation) != nil else { throw NSError(domain: "Omen", code: 2) }
        // Ein Stand im früheren Format wird von der App beim nächsten Start neu geschrieben; bis dahin gilt der mitgelieferte Bestand.
        guard let files = pointer.files else { return fallback }
        guard let hash = files[slot], hash.count == 64, hash.allSatisfy({ "0123456789abcdef".contains($0) }) else {
            throw NSError(domain: "Omen", code: 7)
        }
        let url = root.appendingPathComponent("blobs").appendingPathComponent(hash + ".json")
        // Verify integrity without decoding the ruleset in the constrained extension process.
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        let actual = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard actual == hash else { throw NSError(domain: "Omen", code: 3) }
        return url
    }
}
