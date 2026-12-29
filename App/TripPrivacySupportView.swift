import SafariServices
import SwiftUI

struct TripPrivacySupportView: View {
    @State private var showingPolicy = false

    var body: some View {
        List {
            Section("Privacy") {
                Text("Curran World Time & Exchange Rates stores alarm labels, times, time zones, conversions, notes and selected reference photos on your iPhone. It does not operate its own cloud sync and includes no advertising or analytics SDK.")
                Text("Saved conversions use iOS file protection. Some files may be included in device backups. Your clock preferences and cities are shared with Curran widgets.")
                if let url = URL(string: "https://irvineapps.wordpress.com/privacy-policy/") {
                    Button("View privacy policy") { showingPolicy = true }
                        .accessibilityAddTraits(.isLink)
                        .sheet(isPresented: $showingPolicy) {
                            PrivacyPolicyBrowser(url: url)
                        }
                }
            }
            Section("Camera & photos") {
                Text("Camera access is used for scanning and capture. Text recognition runs on the device. The photo picker provides only images you select; saving may keep a reference copy. Entered amounts, notes and photos are not sent to the exchange-rate provider.")
            }
            Section("Exchange rates") {
                Text("Frankfurter supplies daily reference rates over HTTPS. Its service and network providers receive the requests and ordinary connection information. Rates are estimates; bank and card fees and final charges may differ.")
                Text("Downloaded and bundled exchange rates work offline. Updating rates requires internet. Dates and freshness messages identify older information.")
            }
            Section("Permissions & data control") {
                Text("With permission, iOS schedules your alarms. Their labels and times may be visible on the Lock Screen, even when app lock is on. Delete alarms in Alarms or manage permission in iPhone Settings.")
                Text("Camera and optional authentication permissions are managed by iOS. App lock uses your iPhone's configured security; widgets are not protected.")
                Text("Open Saved and swipe left on an entry to delete it. Saved conversions offer Undo for the most recent deletion during the app session. Removing the app removes its local files; backups follow your iPhone's backup settings.")
            }
            Section("Support") {
                Text("Curran World Time & Exchange Rates is maintained by Irvine Dynamics.")
                Text(verbatim: "Email support: irvineapps[@]mail[.]com")
                    .foregroundStyle(.primary)
                Text("When reporting a problem, include the version and build from About Curran, your iPhone model and iOS version, what you did, and what you expected. Remove personal information from screenshots.")
                Text("For battery reports, include the screen in use, whether live camera or the bedside clock was active, and approximate duration. iPhone Settings → Battery can help identify the period of use.")
            }
        }.navigationTitle("Privacy & support").navigationBarTitleDisplayMode(.inline)
    }
}

private struct PrivacyPolicyBrowser: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
