import SwiftUI

// Information only: this guide does not open features or request permissions.
struct TripGettingStartedView: View {
    var body: some View {
        List {
            Section("Getting around") {
                Text("Currency opens first by default. Use the bottom tabs to switch between Currency, Clocks and Translate. Saved opens your conversions and translations from any tab. Search by currency, phrase or note.")
                Text("In Currency and Translate, choose a mode at the top. With larger text, tap the current mode to see the others.")
            }
            Section("Currency") {
                Text("In Convert, choose two currencies and enter an amount on either side. Use the arrows to swap them. The rate below the amounts shows what one unit buys. Check the date before relying on saved rates.")
                Text("In Add prices, tap Next for another row or choose minus for a discount. Swipe to remove a row. Tap Done to review the total, then Use total to send it to Convert.")
                Text("Save a conversion with a note or photo. Open Saved to find it again. If you delete one by mistake, tap Undo before leaving the app session.")
            }
            Section("Clocks") {
                Text("Tap the Home or destination clock to choose a city. Under Other cities, use the plus button to add a clock or Edit to reorder the list.")
                Text("Each offset shows the difference from Home. Drag Compare times to check another time. An orange outline marks the comparison. Tap Return to now to see the current time.")
            }
            Section("Translate") {
                Text("Choose Text, Camera or Photo and your languages. For typed text or a photo, tap Translate. Tap Done to hide the keyboard. Tap the copy icon to copy the result. Save a translation to find it later by title, text or note.")
                Text("Before going offline, open Offline languages and prepare the language pair while connected.")
            }
            Section("Camera and photos") {
                Text("In Currency, select Scan. When you point at a price, the camera holds recognized prices automatically. Tap a price to correct it or Scan again to start over. Check unmarked numbers carefully. In Translate, tap Pause to hold a reading. Both tools can also use a photo.")
            }
            Section("Make it yours") {
                Text("In Settings, open Clock preferences, then Clock layout to choose your clock sections. Hold a bottom tab to reorder or hide it. Put your preferred starting tab first. Restore tabs in Appearance under Bottom tabs.")
                Text("Clock preferences control the time format, analog clocks, dates and offsets. Lock app in Privacy & security protects the app with Face ID, Touch ID or your passcode. Widgets remain visible when the app is locked.")
            }
        }.navigationTitle("App guide").navigationBarTitleDisplayMode(.inline)
    }
}
