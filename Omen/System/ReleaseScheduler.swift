import DeviceActivity
import Foundation

/// Meldet das Ende einer befristeten Freigabe bei iOS an, damit die Bildschirmzeit-Erweiterung wieder sperrt.
enum ReleaseScheduler {
    /// iOS lehnt kürzere Intervalle ab.
    static let minimumMinutes = 15
    private static let activity = DeviceActivityName(ShieldEnforcer.releaseActivityName)

    static func schedule(until end: Date, now: Date = Date()) throws {
        let center = DeviceActivityCenter()
        center.stopMonitoring([activity])
        let parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        let calendar = Calendar.current
        let schedule = DeviceActivitySchedule(intervalStart: calendar.dateComponents(parts, from: now),
                                              intervalEnd: calendar.dateComponents(parts, from: end),
                                              repeats: false)
        try center.startMonitoring(activity, during: schedule)
    }

    static func cancel() {
        DeviceActivityCenter().stopMonitoring([activity])
    }
}
