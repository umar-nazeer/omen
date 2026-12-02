import Foundation
import SafariServices

/// Jede Safari-Erweiterung von Omen wird über ihren Regelplatz (Slot) angesprochen.
enum SafariController {
    /// Lädt die Regeln einer Erweiterung neu. true: Safari hat sie übernommen. false: Safari hat innerhalb von `timeout`
    /// Sekunden nicht geantwortet. Bei grossen Listen kann das Übersetzen der Regeln lange dauern oder ganz ausbleiben;
    /// ohne Frist bliebe Omen dann endlos beim Laden stehen.
    static func reload(_ slot: String, timeout: TimeInterval) async throws -> Bool {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Bool, Error>) in
            let gate = OnceGate()
            SFContentBlockerManager.reloadContentBlocker(withIdentifier: OmenConfiguration.blockerID(slot)) { error in
                guard gate.claim() else { return }
                if let error = error { continuation.resume(throwing: error) } else { continuation.resume(returning: true) }
            }
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout) {
                guard gate.claim() else { return }
                continuation.resume(returning: false)
            }
        }
    }

    /// Fragt Safari, ob die Erweiterung eingeschaltet ist. Antwortet Safari nicht innerhalb von fünf Sekunden, gilt der Status als unbekannt.
    static func isEnabled(_ slot: String) async throws -> Bool {
        try await withCheckedThrowingContinuation { continuation in
            let gate = OnceGate()
            SFContentBlockerManager.getStateOfContentBlocker(withIdentifier: OmenConfiguration.blockerID(slot)) { state, error in
                guard gate.claim() else { return }
                if let error = error { continuation.resume(throwing: error) }
                else if let state = state { continuation.resume(returning: state.isEnabled) }
                else { continuation.resume(throwing: OmenError.message("Safari meldet keinen Inhaltsblocker-Status.")) }
            }
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 5) {
                guard gate.claim() else { return }
                continuation.resume(throwing: OmenError.message("Safari hat den Status nicht rechtzeitig gemeldet."))
            }
        }
    }
}

/// Lässt genau einen von mehreren Rückrufen durch: entweder Safaris Antwort oder den Ablauf der Frist.
final class OnceGate: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false
    func claim() -> Bool {
        lock.lock(); defer { lock.unlock() }
        if done { return false }
        done = true
        return true
    }
}

/// Öffnet in den Einstellungen direkt die Seite der Safari-Erweiterungen. iOS bietet das ab Version 26.2 an.
enum SafariSettingsLink {
    /// true, wenn dieses iPhone die Seite direkt öffnen kann.
    static var available: Bool {
        #if compiler(>=6.2.3)
        if #available(iOS 26.2, *) { return true }
        #endif
        return false
    }

    /// Öffnet die Seite mit allen Omen-Erweiterungen. false, wenn iOS das nicht kann oder ablehnt.
    @MainActor static func open() async -> Bool {
        #if compiler(>=6.2.3)
        if #available(iOS 26.2, *) {
            do {
                try await SFSafariSettings.openExtensionsSettings(forIdentifiers: OmenConfiguration.slots.map { OmenConfiguration.blockerID($0) })
                return true
            } catch { return false }
        }
        #endif
        return false
    }
}
