import SwiftUI

struct SavedConversionNotice: View {
    @ObservedObject var saved: SavedConversions
    let openSaved: () -> Void
    var body: some View {
        if saved.lastSavedID != nil {
            HStack(spacing: 8) {
                Button {
                    saved.clearSaveNotice()
                    openSaved()
                } label: {
                    Label("Saved on this device", systemImage: "checkmark.circle.fill")
                        .font(.subheadline).frame(minHeight: 44)
                }.accessibilityHint("View saved items")
                Spacer(minLength: 0)
                Button { saved.clearSaveNotice() } label: {
                    Image(systemName: "xmark").frame(width: 44, height: 44)
                }.accessibilityLabel("Dismiss saved confirmation")
            }.padding(.horizontal, 10).background(Color.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        }
    }
}
