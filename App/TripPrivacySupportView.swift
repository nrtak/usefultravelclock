import SafariServices
import SwiftUI

struct TripPrivacySupportView: View {
    @State private var showingPolicy = false

    var body: some View {
        List {
            Section("Privacy") {
                Text("Timi World Clock & Utilities stores translations, conversions, notes and selected reference photos on your iPhone. It does not operate its own cloud sync and includes no advertising or analytics SDK.")
                Text("Saved translations and conversions use iOS file protection. Some files may be included in device backups. Your clock preferences and cities are shared with Timi Clock widgets.")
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
            Section("Rates & translation") {
                Text("Frankfurter supplies daily reference rates over HTTPS. Its service and network providers receive the requests and ordinary connection information. Rates are estimates; bank and card fees and final charges may differ.")
                Text("Translation uses Apple's Translation framework; downloading languages requires internet. These services follow their providers' privacy practices.")
                Text("Downloaded and bundled exchange rates work offline. Updating rates and downloading languages require internet. Dates and freshness messages identify older information.")
            }
            Section("Permissions & data control") {
                Text("Camera and optional authentication permissions are managed by iOS. App lock uses your iPhone's configured security; widgets are not protected.")
                Text("Open Saved and swipe left on an entry to delete it. Saved translations and conversions offer Undo for the most recent deletion during the app session. Removing the app removes its local files; backups follow your iPhone's backup settings.")
            }
            Section("Support") {
                Text("Timi World Clock & Utilities is maintained by Irvine Dynamics.")
                Text(verbatim: "Email support: irvineapps[@]mail[.]com")
                    .foregroundStyle(.primary)
                Text("When reporting a problem, include the version and build from About Timi Clock, your iPhone model and iOS version, what you did, and what you expected. Remove personal information from screenshots.")
                Text("For battery reports, include the screen in use, whether live camera or translation was active, and approximate duration. iPhone Settings → Battery can help identify the period of use.")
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
