import Foundation

enum OmenError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case let .message(text) = self { return text }; return nil }
}

struct PublicSuffixes {
    let exact: Set<String>
    let wildcard: Set<String>
    let exceptions: Set<String>

    init(text: String) {
        var exact = Set<String>(), wildcard = Set<String>(), exceptions = Set<String>()
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("//") else { continue }
            let marker = line.hasPrefix("!") ? "!" : (line.hasPrefix("*.") ? "*." : "")
            let host = String(line.dropFirst(marker.count))
            guard let ascii = URL(string: "https://" + host)?.host?.lowercased() else { continue }
            switch marker { case "!": exceptions.insert(ascii); case "*.": wildcard.insert(ascii); default: exact.insert(ascii) }
        }
        self.exact = exact; self.wildcard = wildcard; self.exceptions = exceptions
    }

    func isPublicSuffix(_ host: String) -> Bool {
        if exceptions.contains(host) { return false }
        if exact.contains(host) { return true }
        let labels = host.split(separator: ".")
        return labels.count < 2 || wildcard.contains(labels.dropFirst().joined(separator: "."))
    }
}

struct DomainNormalizer {
    let suffixes: PublicSuffixes

    func normalize(_ input: String) throws -> String {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.utf8.count <= 4096,
              !text.unicodeScalars.contains(where: { CharacterSet.whitespacesAndNewlines.union(.controlCharacters).contains($0) }),
              !text.contains("\\"), !text.contains("*") else {
            throw OmenError.message(L("Please enter a valid domain or a full http/https URL.", "Bitte eine gültige Domain oder eine vollständige http/https-URL eingeben."))
        }
        let candidate = text.contains("://") ? text : "https://" + text
        guard let parts = URLComponents(string: candidate),
              let scheme = parts.scheme?.lowercased(), ["http", "https"].contains(scheme),
              parts.user == nil, parts.password == nil,
              let url = parts.url, var host = url.host?.lowercased() else {
            throw OmenError.message(L("The address is invalid. Credentials and other URL schemes are not allowed.", "Die Adresse ist ungültig. Zugangsdaten und andere URL-Protokolle sind nicht erlaubt."))
        }
        if let port = parts.port, !(1...65535).contains(port) { throw OmenError.message(L("Invalid port number.", "Ungültige Portnummer.")) }
        // Foundation converts international hostnames to ASCII/IDNA. Never decode percent-escaped hosts.
        if host.hasSuffix(".") { host.removeLast() }
        if host.hasPrefix("www."), !suffixes.isPublicSuffix(String(host.dropFirst(4))) { host = String(host.dropFirst(4)) }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789-")
        guard host.utf8.count <= 253, labels.count >= 2,
              !host.unicodeScalars.contains(where: { $0.value > 127 }),
              labels.allSatisfy({ label in
                  !label.isEmpty && label.utf8.count <= 63 && !label.hasPrefix("-") && !label.hasSuffix("-") &&
                  label.unicodeScalars.allSatisfy { allowed.contains($0) }
              }), let last = labels.last, !last.allSatisfy(\.isNumber),
              !suffixes.isPublicSuffix(host) else {
            throw OmenError.message(L("Please enter a full website domain. IP addresses, wildcards and public domain suffixes are not allowed.", "Bitte eine vollständige Website-Domain eingeben. IP-Adressen, Platzhalter und öffentliche Domain-Endungen sind nicht zulässig."))
        }
        return host
    }

    static func covers(_ domain: String, _ host: String) -> Bool {
        host == domain || host.hasSuffix("." + domain)
    }
}
