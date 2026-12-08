import SwiftUI

// Information only: this guide does not open features or request permissions.
struct TripGettingStartedView: View {
    var body: some View {
        List {
            Section("Home") { Text("Choose Customize to add or replace the clocks and currency cards. Hold a card to reorder or remove it. Home adapts to your screen and text size. Tap a city to change it, or enter an amount on either side of Currency. Full converter opens the remaining currency tools.") }
            Section("Navigation") { Text("Use the Home, Currency, Time and Translate tabs to switch tools. Hold a tab to reorder or hide it. Restore hidden tabs in Settings → Bottom tabs. The gear opens Settings from any tab.") }
            Section("Currency") { Text("Choose From and To currencies, enter an amount, or swap them. Amounts use digit grouping when displayed, and switch back to the original input while editing. Rates are dated estimates; bank rates and fees may differ. Multiple prices supports addition and subtraction. Review recognized prices and quantities before saving.") }
            Section("Camera & photos") { Text("Live camera reads prices or text. Pause stops the scanner; Resume starts it again. Use the shutter for a reference photo, or choose an existing photo. Clear lighting helps recognition. Include unmarked numbers may also detect quantities or product IDs, so review every value.") }
            Section("Saved conversions") { Text("Save an amount with a note and optional reference photo. Open Saved to revisit it. Swipe to delete; Undo restores the most recent deletion during the current app session.") }
            Section("Time") { Text("Home time is highlighted first, with your other cities below. Each other city shows its offset from Home, such as +17 hr or -3 hr 30 min; these follow daylight-saving changes and the time you are comparing. Compare times stays above the bottom tabs while the city clocks scroll. Use its slider to compare cities; Return to now restores live time. Clocks use compact local dates, including when cities are on different dates. Date and weekday visibility follow Settings. Tap the Home clock or the first city below it to choose a city. Tap Edit to add, remove or reorder other cities. The plus button adds your first extra city.") }
            Section("Translate") { Text("Choose languages, then enter text or use Camera or Photo. Prepare for offline use downloads language resources while connected. Saved translations supports titles, search, editing, deletion and Undo. Leaving an edited translation prompts Save or Discard. Repeated Save taps for unchanged content keep one entry.") }
            Section("Settings & app lock") { Text("Settings offers themes, clock display choices and optional Face ID, Touch ID or device-passcode protection. Your Home card choices and order are remembered. Widgets are outside the app lock.") }
            Section("Battery & troubleshooting") { Text("Live camera and translation use more power than viewing saved information. Pause when you have the reading you need. The scanner shuts down when its screen is hidden or the app is inactive. For recognition problems, improve lighting or choose a clearer photo. To update exchange rates, reconnect and tap Refresh. Low-storage errors explain how to free space and retry.") }
        }.navigationTitle("App guide").navigationBarTitleDisplayMode(.inline)
    }
}
