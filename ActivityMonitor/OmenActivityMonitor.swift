import DeviceActivity
import Foundation

/// Läuft ohne geöffnete App. Endet eine zeitlich begrenzte Freigabe, setzt die Erweiterung die
/// Bildschirmzeit-Sperren wieder. Die Safari-Regeln folgen beim nächsten Öffnen von Poleward.
final class OmenActivityMonitor: DeviceActivityMonitor {
    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        guard activity.rawValue == ShieldEnforcer.releaseActivityName,
              let plan = try? ShieldEnforcer.loadPlan() else { return }
        // Unbegrenzte Freigaben und noch laufende Fristen bleiben unberührt.
        if plan.paused {
            guard let until = plan.releasedUntil, until.timeIntervalSinceNow <= 60 else { return }
        }
        try? ShieldEnforcer.lock(plan)
    }
}
