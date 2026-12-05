import Foundation
import UIKit
import SafariServices

/// Jede Safari-Erweiterung von Poleward wird über ihren Regelplatz (Slot) angesprochen.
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
                else { continuation.resume(throwing: OmenError.message(L("Safari reports no content blocker status.", "Safari meldet keinen Inhaltsblocker-Status."))) }
            }
        }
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

    /// Öffnet die Seite der Erweiterungen; kann iOS das nicht, die Einstellungen von Poleward.
    static func openOrSettings() {
        Task { @MainActor in
            if await open() { return }
            if let url = URL(string: UIApplication.openSettingsURLString) { _ = await UIApplication.shared.open(url) }
        }
    }

    /// Öffnet die Seite mit allen Poleward-Erweiterungen. false, wenn iOS das nicht kann oder ablehnt.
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
