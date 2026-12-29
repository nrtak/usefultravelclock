import SwiftUI

// Information only: this guide does not open features or request permissions.
struct TripGettingStartedView: View {
    var body: some View {
        List {
            Section("Getting around") {
                Text("Currency opens first by default. Use the bottom tabs for Currency, Clocks and Alarms. In Currency, tap Saved to search your conversions by currency or note.")
            }
            Section("Currency") {
                Text("In Convert, choose two currencies and enter an amount on either side. Use the arrows to swap them. The rate below the amounts shows what one unit buys. Check the date before relying on saved rates.")
                Text("In Add prices, tap Next for another row or choose minus for a discount. Swipe to remove a row. Tap Done to review the total, then Use total to send it to Convert.")
                Text("Save a conversion with a note or photo. Open Saved to find it again. If you delete one by mistake, tap Undo before leaving the app session.")
            }
            Section("Clocks") {
                Text("Local shows the time on this iPhone. Swipe the dial to change faces. Use the moon for bedside mode or the expand button for full screen. The slider previews other times without changing the live dial.")
                Text("Choose World to see two clocks side by side. Tap the Home or destination clock to choose a city. Under Other cities, use the plus button to add a clock or Edit to reorder the list.")
                Text("Each offset shows the difference from Home. Drag Compare times to check another time. An orange outline marks the comparison. Tap Return to now to see the current time.")
            }
            Section("Alarms") {
                Text("On iOS 26 or later, tap + in Alarms. Choose This iPhone for local alarms and weekly repeats. Use Sleep for a one-time wake-up.")
                Text("For a call abroad, choose a city under Time zone. Enter the time there and check both dates before saving. The city alarm rings once at the same instant even if you travel.")
                Text("Allow alarms when prompted. Check the alarm permission in iPhone Settings if an alarm won’t turn on.")
            }
            Section("Camera and photos") {
                Text("In Currency, select Scan. When you point at a price, the camera holds recognized prices automatically. Tap a price to correct it or Scan again to start over. Check unmarked numbers carefully. You can also scan a photo.")
            }
            Section("Make it yours") {
                Text("In Settings, open Clock preferences, then World clock layout to choose your clock sections. Hold a bottom tab to reorder or hide it. Put your preferred starting tab first. Restore tabs in Appearance under Bottom tabs.")
                Text("Clock preferences control the time format, analog clocks, dates and offsets. Lock app in Privacy & security protects the app with Face ID, Touch ID or your passcode. Widgets remain visible when the app is locked.")
            }
        }.navigationTitle("App guide").navigationBarTitleDisplayMode(.inline)
    }
}
