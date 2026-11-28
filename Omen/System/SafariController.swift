import Foundation
import SafariServices

/// Jede Safari-Erweiterung von Omen wird über ihren Regelplatz (Slot) angesprochen.
enum SafariController {
    static func reload(_ slot: String) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            SFContentBlockerManager.reloadContentBlocker(withIdentifier: OmenConfiguration.blockerID(slot)) { error in
                if let error = error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }
    static func isEnabled(_ slot: String) async throws -> Bool {
        try await withCheckedThrowingContinuation { continuation in
            SFContentBlockerManager.getStateOfContentBlocker(withIdentifier: OmenConfiguration.blockerID(slot)) { state, error in
                if let error = error { continuation.resume(throwing: error) }
                else if let state = state { continuation.resume(returning: state.isEnabled) }
                else { continuation.resume(throwing: OmenError.message("Safari meldet keinen Inhaltsblocker-Status.")) }
            }
        }
    }
}
