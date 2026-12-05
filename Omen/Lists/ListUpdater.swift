import Foundation
import CryptoKit

// This client deliberately refuses redirects and never sends personal settings or tokens.
final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

actor ListUpdater {
    private let importer: BlocklistImporter
    init(importer: BlocklistImporter) { self.importer = importer }

    func fetch() async throws -> Baseline {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30; configuration.timeoutIntervalForResource = 120
        configuration.httpShouldSetCookies = false; configuration.urlCache = nil
        let session = URLSession(configuration: configuration, delegate: NoRedirectDelegate(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let commitData = try await download(URL(string: "https://api.github.com/repos/hagezi/dns-blocklists/commits?path=wildcard/nsfw-onlydomains.txt&per_page=1")!, session: session, limit: 512_000)
        struct Commit: Decodable { let sha: String }
        guard let sha = try JSONDecoder().decode([Commit].self, from: commitData).first?.sha,
              sha.count == 40, sha.allSatisfy({ "0123456789abcdef".contains($0) }) else {
            throw OmenError.message(L("The source version could not be verified.", "Die Quellversion konnte nicht verifiziert werden."))
        }
        // Check licence at the same immutable revision before accepting its data.
        let licence = try await download(URL(string: "https://raw.githubusercontent.com/hagezi/dns-blocklists/\(sha)/LICENSE")!, session: session, limit: 100_000)
        let bundled = try BundleData.data("hagezi-license", extension: "txt")
        guard StateRepository.hash(licence) == StateRepository.hash(bundled) else {
            throw OmenError.message(L("The source licence has changed. The update is on hold for review.", "Die Quelllizenz hat sich geändert. Update zur Prüfung zurückgestellt."))
        }
        let data = try await download(URL(string: "https://raw.githubusercontent.com/hagezi/dns-blocklists/\(sha)/wildcard/nsfw-onlydomains.txt")!, session: session, limit: 16_000_000)
        let domains = try importer.parse(data)
        guard Set(ProtectionPolicy.requiredDomains.dropLast()).isSubset(of: domains) else {
            throw OmenError.message(L("The update does not contain all mandatory check entries. The last list stays in place.", "Das Update enthält nicht alle verpflichtenden Prüfeinträge. Der letzte Bestand bleibt erhalten."))
        }
        return Baseline(domains: domains, retrievedAt: Date(), sourceVersion: sha, sourceSHA256: StateRepository.hash(data))
    }

    private func download(_ url: URL, session: URLSession, limit: Int) async throws -> Data {
        guard url.scheme == "https", ["api.github.com", "raw.githubusercontent.com"].contains(url.host ?? "") else {
            throw OmenError.message(L("Update source not allowed.", "Nicht erlaubte Updatequelle."))
        }
        var request = URLRequest(url: url); request.setValue("Omen-Personal/1.0", forHTTPHeaderField: "User-Agent")
        // Die Antwort wird am Stück geladen. Die Quellen sind fest vorgegeben; die Grösse wird vor der Verwendung geprüft.
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, http.url?.host == url.host else {
            throw OmenError.message(L("The update source does not return a valid file.", "Die Updatequelle antwortet nicht mit einer gültigen Datei."))
        }
        guard data.count <= limit else { throw OmenError.message(L("The update exceeds the allowed file size.", "Update überschreitet die erlaubte Dateigrösse.")) }
        return data
    }
}

enum BundleData {
    static func data(_ name: String, extension ext: String) throws -> Data {
        guard let url = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Data") else {
            throw OmenError.message(L("The bundled base data is missing: \(name).", "Die mitgelieferten Grundbestandsdaten fehlen: \(name)."))
        }
        return try Data(contentsOf: url)
    }
    static func text(_ name: String, extension ext: String) throws -> String {
        guard let value = String(data: try data(name, extension: ext), encoding: .utf8) else { throw OmenError.message(L("Invalid text file: \(name)", "Ungültige Textdatei: \(name)")) }
        return value
    }
}
