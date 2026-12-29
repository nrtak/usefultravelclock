import SwiftUI
import UserNotifications

@main
struct TravelToolsApp: App {
    @StateObject private var currency = ConverterStore()
    @StateObject private var clock = UsefulTravelClockStore()
    @StateObject private var calico = CalicoStore()
    @StateObject private var appLock = TripAppLock()
    @State private var sessionTab: Int?
    var body: some Scene {
        WindowGroup {
            TripAppLockGate(lock: appLock) { TravelDashboard(currency: currency, sessionTab: $sessionTab) }
                .task {
                    // Cancel reminders left by older builds without requesting notification access.
                    let center = UNUserNotificationCenter.current()
                    let requests = await center.pendingNotificationRequests()
                    let oldIDs = requests.map(\.identifier).filter { $0.hasPrefix("trip-reminder-") }
                    if !oldIDs.isEmpty { center.removePendingNotificationRequests(withIdentifiers: oldIDs) }
                }
                .environmentObject(appLock)
                .environmentObject(clock)
                .environmentObject(calico)
                .environment(\.calicoColors, CalicoColors.named(calico.data.accentName))
                .preferredColorScheme(clock.preferredColorScheme)
        }
    }
}
