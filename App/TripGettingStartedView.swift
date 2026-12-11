import SwiftUI

// Information only: this guide does not open features or request permissions.
struct TripGettingStartedView: View {
    var body: some View {
        List {
            Section("Clocks") {
                Text("Tap the Home or destination clock to choose a city. Under Other cities, use the plus button to add a clock or Edit to reorder the list.")
                Text("Each offset shows the difference from Home. Drag Compare times to see what time it will be in every city. Tap Return to now to see the current time.")
            }
            Section("Currency") {
                Text("Choose two currencies and enter an amount on either side. Use the arrows to swap them. The date below the amount tells you when the rate was set.")
                Text("In Add multiple prices, enter one price per row. Tap Add on a row to subtract a discount. Swipe to remove a row, then tap Use total to bring the sum back to Currency.")
                Text("Save a conversion with a note or photo. Open Saved to find it again. If you delete one by mistake, tap Undo before leaving the app session.")
            }
            Section("Translate") {
                Text("Choose your languages, then type or scan the text. Tap Done to hide the keyboard. Save a translation to find it later by title, text or note.")
                Text("Before going offline, open Offline languages and prepare the language pair while connected.")
            }
            Section("Camera and photos") {
                Text("Point the camera at a price or some text, or choose an existing photo. Pause to hold a reading. Check recognized prices before using them, especially when including unmarked numbers.")
            }
            Section("Make it yours") {
                Text("In Settings, open Home layout to choose your clock sections. Hold a bottom tab to reorder or hide it. Restore tabs in Settings under Bottom tabs.")
                Text("Clock settings control the time format, analog clocks, dates and offsets. App lock protects the app with Face ID, Touch ID or your passcode. Widgets remain visible when the app is locked.")
            }
        }.navigationTitle("App guide").navigationBarTitleDisplayMode(.inline)
    }
}
