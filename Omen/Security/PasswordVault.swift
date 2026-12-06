import Foundation
import Security
import CommonCrypto

struct PasswordRecord: Codable {
    var salt: Data
    var derivedKey: Data
    var rounds: UInt32
    var failures = 0
    var lockedUntil: Date?
    /// Zeitpunkt, zu dem ein Zurücksetzen ohne altes Passwort angefragt wurde. Eine erfolgreiche Passwortprüfung löscht die Anfrage.
    var resetRequestedAt: Date?
}

protocol CredentialStorage {
    func read() throws -> Data?
    func write(_ data: Data) throws
    func delete() throws
}

struct KeychainCredentialStorage: CredentialStorage {
    fileprivate var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "Omen.Administration.v1",
         kSecAttrAccount as String: "trusted-person",
         kSecAttrSynchronizable as String: false]
    }
    func read() throws -> Data? {
        var q = query; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw OmenError.message(L("The keychain is not accessible (\(status)). No password reset was performed.", "Der Schlüsselbund ist nicht zugänglich (\(status)). Kein Passwort-Reset ausgeführt.")) }
        return data
    }
    func write(_ data: Data) throws {
        let attributes: [String: Any] = [kSecValueData as String: data,
                                      kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            let added = SecItemAdd(query.merging(attributes) { _, new in new } as CFDictionary, nil)
            guard added == errSecSuccess else { throw OmenError.message(L("The password could not be saved to the keychain (\(added)).", "Passwort konnte nicht im Schlüsselbund gespeichert werden (\(added)).")) }
        } else if status != errSecSuccess { throw OmenError.message(L("Keychain error (\(status)).", "Schlüsselbund-Fehler (\(status)).")) }
    }
}

extension KeychainCredentialStorage {
    func delete() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw OmenError.message(L("Keychain error (\(status)).", "Schlüsselbund-Fehler (\(status))."))
        }
    }
}

actor PasswordVault {
    /// Wartefrist zwischen Anfrage und Zurücksetzen ohne altes Passwort.
    static let resetDelay: TimeInterval = 7 * 24 * 3600

    private let storage: any CredentialStorage
    private let rounds: UInt32
    init(storage: any CredentialStorage = KeychainCredentialStorage(), rounds: UInt32 = 600_000) {
        self.storage = storage; self.rounds = rounds
    }
    func exists() throws -> Bool { try storage.read() != nil }

    private func validate(_ password: String) throws {
        guard password.trimmingCharacters(in: .whitespacesAndNewlines).count >= 12, password.utf8.count <= 1024 else {
            throw OmenError.message(L("The password needs at least 12 characters and at most 1024 UTF-8 bytes.", "Das Passwort braucht mindestens 12 Zeichen und höchstens 1024 UTF-8-Bytes."))
        }
    }

    private func makeRecord(_ password: String) throws -> PasswordRecord {
        let salt = try Self.randomSalt()
        return PasswordRecord(salt: salt, derivedKey: try Self.derive(password, salt: salt, rounds: rounds), rounds: rounds)
    }

    private func loadRecord() throws -> PasswordRecord? {
        guard let data = try storage.read() else { return nil }
        let record = try JSONDecoder().decode(PasswordRecord.self, from: data)
        guard (100_000...2_000_000).contains(record.rounds), record.salt.count == 32, record.derivedKey.count == 32,
              (0...100).contains(record.failures) else { throw OmenError.message(L("Invalid keychain entry.", "Ungültiger Schlüsselbundeintrag.")) }
        return record
    }

    /// Entfernt das gespeicherte Passwort ohne Prüfung. Nur für eine frische Installation und nach einer bereits geprüften Eingabe.
    func wipe() throws { try storage.delete() }

    func createPassword(_ password: String, initialized: Bool) throws {
        guard !initialized, try !exists() else { throw OmenError.message(L("Poleward is already set up.", "Die Verwaltung ist bereits eingerichtet.")) }
        try validate(password)
        try storage.write(JSONEncoder().encode(try makeRecord(password)))
    }

    func verifyPassword(_ password: String, now: Date = Date()) throws {
        guard password.utf8.count <= 1024, var record = try loadRecord() else { throw OmenError.message(L("The password cannot be checked.", "Passwortprüfung nicht möglich.")) }
        if let until = record.lockedUntil, until > now {
            throw OmenError.message(L("Too many failed attempts. Please wait another \(Int(ceil(until.timeIntervalSince(now)))) seconds.", "Zu viele Fehlversuche. Bitte noch \(Int(ceil(until.timeIntervalSince(now)))) Sekunden warten."))
        }
        let result = try Self.derive(password, salt: record.salt, rounds: record.rounds)
        let passwordMatches = Self.constantTimeEqual(result, record.derivedKey)
        if !passwordMatches {
            record.failures = min(record.failures + 1, 100)
            if record.failures >= 5 {
                let delay = min(3600.0, 30.0 * pow(2.0, Double(min(record.failures - 5, 7))))
                record.lockedUntil = now.addingTimeInterval(delay)
            }
            try storage.write(JSONEncoder().encode(record))
            throw OmenError.message(L("The password is not correct.", "Das Passwort stimmt nicht."))
        }
        // Wer das Passwort kennt, braucht kein Zurücksetzen: eine offene Anfrage verfällt.
        record.failures = 0; record.lockedUntil = nil; record.resetRequestedAt = nil
        try storage.write(JSONEncoder().encode(record))
    }

    func changePassword(old: String, new: String, now: Date = Date()) throws {
        try validate(new)
        try verifyPassword(old, now: now)
        try storage.write(JSONEncoder().encode(try makeRecord(new)))
    }

    /// Startet die Wartefrist. Gibt den Zeitpunkt zurück, ab dem ein neues Passwort gesetzt werden darf.
    func requestReset(now: Date = Date()) throws -> Date {
        guard var record = try loadRecord() else { throw OmenError.message(L("No password has been set yet.", "Es ist noch kein Passwort eingerichtet.")) }
        if let requested = record.resetRequestedAt { return requested.addingTimeInterval(Self.resetDelay) }
        record.resetRequestedAt = now
        try storage.write(JSONEncoder().encode(record))
        return now.addingTimeInterval(Self.resetDelay)
    }

    func resetPossibleAt() throws -> Date? {
        try loadRecord()?.resetRequestedAt?.addingTimeInterval(Self.resetDelay)
    }

    /// Prüft, ob ein angefragtes Zurücksetzen fällig ist. Wirft sonst mit dem Grund.
    func requireDueReset(now: Date = Date()) throws {
        guard let record = try loadRecord(), let requested = record.resetRequestedAt else {
            throw OmenError.message(L("No reset has been requested.", "Es wurde kein Zurücksetzen angefragt."))
        }
        guard now >= requested.addingTimeInterval(Self.resetDelay) else {
            throw OmenError.message(L("The 7-day waiting period has not passed yet.", "Die Wartefrist von 7 Tagen ist noch nicht abgelaufen."))
        }
    }

    func completeReset(newPassword: String, now: Date = Date()) throws {
        guard let record = try loadRecord(), let requested = record.resetRequestedAt else {
            throw OmenError.message(L("No reset has been requested.", "Es wurde kein Zurücksetzen angefragt."))
        }
        guard now >= requested.addingTimeInterval(Self.resetDelay) else {
            throw OmenError.message(L("The 7-day waiting period has not passed yet.", "Die Wartefrist von 7 Tagen ist noch nicht abgelaufen."))
        }
        try validate(newPassword)
        try storage.write(JSONEncoder().encode(try makeRecord(newPassword)))
    }
    private static func randomSalt() throws -> Data {
        var salt = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, salt.count, &salt) == errSecSuccess else { throw OmenError.message(L("Secure randomness is not available.", "Sicherer Zufall ist nicht verfügbar.")) }
        return Data(salt)
    }
    static func derive(_ password: String, salt: Data, rounds: UInt32) throws -> Data {
        let bytes = Array(password.utf8); var output = [UInt8](repeating: 0, count: 32)
        let result = bytes.withUnsafeBytes { pass in
            salt.withUnsafeBytes { saltBytes in
                CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), pass.bindMemory(to: Int8.self).baseAddress,
                    bytes.count, saltBytes.bindMemory(to: UInt8.self).baseAddress, salt.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), rounds, &output, 32)
            }
        }
        guard result == kCCSuccess else { throw OmenError.message(L("Password derivation failed.", "Passwortableitung fehlgeschlagen.")) }
        return Data(output)
    }
    static func constantTimeEqual(_ a: Data, _ b: Data) -> Bool {
        guard a.count == b.count else { return false }
        var mismatch: UInt8 = 0
        for (x, y) in zip(a, b) { mismatch |= x ^ y }
        return mismatch == 0
    }
}
