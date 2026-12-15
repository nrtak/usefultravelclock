import SwiftUI
import UIKit

extension Color {
    static let sapphire = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.37, green: 0.69, blue: 1, alpha: 1)
            : UIColor(red: 0.04, green: 0.33, blue: 0.79, alpha: 1)
    })
}

// Static accents give content depth without running animations or changing layout.
struct TripCardBackground: View {
    var accent: Color = .sapphire
    var cornerRadius: CGFloat = 22
    var surface: Color = Color(.secondarySystemBackground)
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        shape.fill(surface)
            .overlay {
                shape.fill(LinearGradient(colors: [accent.opacity(scheme == .dark ? 0.13 : 0.065), .clear], startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .overlay {
                shape.strokeBorder(contrast == .increased ? Color.primary.opacity(0.45) : accent.opacity(0.11), lineWidth: 1)
            }
            .shadow(color: .black.opacity(scheme == .dark ? 0 : 0.04), radius: 6, y: 3)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct TripFeatureIcon: View {
    let symbol: String
    var color: Color = .sapphire
    var size: CGFloat = 32
    var body: some View {
        Image(systemName: symbol).font(.system(size: size * 0.48, weight: .semibold))
            .symbolRenderingMode(.hierarchical).foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }
}

extension ToolbarContent {
    @ToolbarContentBuilder
    func tripToolbarBackground() -> some ToolbarContent {
        if #available(iOS 26.0, *) {
            // Let the system group and draw its native glass toolbar controls.
            self.sharedBackgroundVisibility(.automatic)
        } else {
            self
        }
    }
}

private struct TripLegacyButtonStyle: ButtonStyle {
    var primary = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 12).frame(minWidth: 44, minHeight: 44)
            .foregroundStyle(enabled ? (primary ? (scheme == .dark ? Color.black : Color.white) : Color.sapphire) : Color.secondary)
            .background(enabled && primary ? Color.sapphire : Color(.systemBackground), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(enabled ? (primary ? Color.clear : Color.sapphire.opacity(0.45)) : Color.secondary.opacity(0.25)))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 10))
    }
}

struct TripSectionLabel: View {
    let title: String
    let symbol: String
    var color: Color = .sapphire
    var body: some View {
        Label { Text(title) } icon: {
            TripFeatureIcon(symbol: symbol, color: color, size: 28)
        }.font(.headline)
    }
}

private struct TripPrimaryAction: ViewModifier {
    @Environment(\.isEnabled) private var enabled

    @ViewBuilder func body(content: Content) -> some View {
        if !enabled {
            content.buttonStyle(.bordered).buttonBorderShape(.capsule).tint(Color.secondary)
        } else if #available(iOS 26.0, *) {
            content.buttonStyle(.glassProminent).buttonBorderShape(.capsule)
                .tint(Color(red: 0.04, green: 0.33, blue: 0.79))
        } else {
            content.buttonStyle(TripLegacyButtonStyle(primary: true))
        }
    }
}

extension View {
    // Used only for actions. Information cards retain their opaque surfaces.
    @ViewBuilder
    func tripButtonStyle(primary: Bool = false) -> some View {
        if primary {
            self.modifier(TripPrimaryAction())
        } else if #available(iOS 26.0, *) {
            self.buttonStyle(.glass).buttonBorderShape(.capsule)
        } else {
            self.buttonStyle(TripLegacyButtonStyle())
        }
    }

    @ViewBuilder
    func tripToolbarButtonStyle(primary: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            // Toolbar buttons already get glass; don't layer another effect.
            self.buttonStyle(.automatic)
        } else {
            self.buttonStyle(TripLegacyButtonStyle(primary: primary))
        }
    }

    @ViewBuilder
    func tripNavigationAppearance() -> some View {
        if #available(iOS 26.0, *) {
            self.tabBarMinimizeBehavior(.never)
                .toolbarBackground(.automatic, for: .tabBar)
        } else {
            self
        }
    }

    func tripPanel(accent: Color = .sapphire) -> some View {
        padding(12).background {
            TripCardBackground(accent: accent, cornerRadius: 18, surface: Color(.secondarySystemGroupedBackground))
        }
    }
}
struct TripArtwork: View {
    let symbol: String
    var body: some View {
        HStack(spacing: 18) {
            Rectangle().frame(height: 1)
            ZStack {
                Image(systemName: symbol).font(.system(size: 35, weight: .ultraLight)).rotationEffect(.degrees(-8))
                Image(systemName: "airplane").font(.system(size: 17, weight: .ultraLight)).foregroundStyle(Color.orange.opacity(0.65)).offset(x: -37, y: -15)
                Image(systemName: "mappin").font(.system(size: 17, weight: .ultraLight)).foregroundStyle(Color.teal.opacity(0.65)).offset(x: 38, y: 16)
            }.frame(width: 110, height: 60)
            Rectangle().frame(height: 1)
        }.foregroundStyle(Color.sapphire.opacity(0.45)).accessibilityHidden(true)
    }
}
struct TripAnalogClock: View {
    let date: Date
    let zone: String
    var size: CGFloat = 54
    var body: some View {
        let calendar = Calendar.current
        let timeZone = TimeZone(identifier: zone) ?? .gmt
        let components = calendar.dateComponents(in: timeZone, from: date)
        let minute = Double(components.minute ?? 0)
        let hour = Double((components.hour ?? 0) % 12)
        ZStack {
            Circle().stroke(Color.primary.opacity(0.28), lineWidth: 1)
            ForEach(0..<12) { mark in
                let major = mark.isMultiple(of: 3)
                Capsule().frame(width: major ? 1.5 : 1, height: size * (major ? 0.08 : 0.045))
                    .offset(y: -size * 0.42)
                    .rotationEffect(.degrees(Double(mark) * 30)).opacity(major ? 0.75 : 0.45)
            }
            Capsule().frame(width: max(1.5, size / 27), height: size * 16 / 54).offset(y: -size * 8 / 54).rotationEffect(.degrees(hour * 30 + minute / 2))
            Capsule().frame(width: max(1, size / 36), height: size * 23 / 54).offset(y: -size * 11.5 / 54).rotationEffect(.degrees(minute * 6))
            Circle().frame(width: max(3, size * 4 / 54), height: max(3, size * 4 / 54))
        }.frame(width: size, height: size).accessibilityHidden(true)
    }
}

struct TripActionButton: View {
    let title: String
    let primary: Bool
    let action: () -> Void
    init(_ title: String, primary: Bool, action: @escaping () -> Void) {
        self.title = title; self.primary = primary; self.action = action
    }
    var body: some View {
        if primary {
            Button(action: action) { HStack(spacing: 6) { Image(systemName: "checkmark"); Text(title).fontWeight(.semibold) }.fixedSize(horizontal: true, vertical: false) }
                .tripToolbarButtonStyle(primary: true)
        } else {
            Button(action: action) { HStack(spacing: 6) { Image(systemName: "xmark"); Text(title) }.fixedSize(horizontal: true, vertical: false) }
                .tripToolbarButtonStyle()
        }
    }
}

struct TripNavigationButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: title == "Back" ? "arrow.left" : "checkmark")
                Text(title)
            }.font(.subheadline.weight(.semibold)).fixedSize(horizontal: true, vertical: false)
                .frame(minHeight: 32)
        }.tripToolbarButtonStyle()
    }
}

// Buttons allow the selected Photo segment to open the picker again.
enum TranslationMode: String, CaseIterable {
    case text = "Text", live = "Camera", photo = "Photo"
}

struct TripModeBar<Mode: Hashable & RawRepresentable>: View where Mode.RawValue == String {
    let modes: [Mode]
    let selection: Mode
    let select: (Mode) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize >= .xxLarge {
            // Keep content and the keyboard reachable at large text sizes.
            Menu {
                ForEach(modes, id: \.self) { mode in
                    Button(mode.rawValue) { select(mode) }
                }
            } label: {
                Label(selection.rawValue, systemImage: "chevron.up.chevron.down")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
        } else {
            segments
        }
    }

    private var segments: some View {
        HStack(spacing: 2) {
            ForEach(modes, id: \.self) { mode in
                let selected = selection == mode
                Button { select(mode) } label: {
                    Text(mode.rawValue)
                        .font(.subheadline.weight(selected ? .semibold : .regular))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(selected ? Color.sapphire : Color.primary)
                        .background {
                            if selected {
                                Capsule().fill(Color(.secondarySystemGroupedBackground))
                                    .shadow(color: .black.opacity(0.10), radius: 2, y: 1)
                            }
                        }
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }.padding(3).background(Color.primary.opacity(0.065), in: Capsule())
    }
}

struct ScanActions: View {
    let paused: Bool
    let busy: Bool
    var canRestart = true
    var hasResults = false
    let togglePause: () -> Void
    let restart: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout(spacing: 10))) {
            if !hasResults {
                Button(action: togglePause) {
                    Label(paused ? "Resume" : "Pause", systemImage: paused ? "play.fill" : "pause.fill")
                        .frame(maxWidth: .infinity, minHeight: 32)
                }.tripButtonStyle()
            }
            Button(action: restart) {
                Label("Scan again", systemImage: "arrow.clockwise")
                    .frame(maxWidth: .infinity, minHeight: 32)
            }.tripButtonStyle().disabled(!canRestart)
        }.font(.subheadline.weight(.medium)).disabled(busy)
    }
}
