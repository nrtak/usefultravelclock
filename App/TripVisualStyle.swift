import SwiftUI
import UIKit

extension Color {
    static let curranAccent = Look.adaptive(0x006D69, 0x65E3D2)
    static let curranDetail = Look.adaptive(0x166456, 0x9AE5CE)
    static let curranCoral = Look.adaptive(0xB7354A, 0xFF9A9D)
    static let curranBackground = Look.adaptive(0xFFFCF5, 0x101C1C)
    static let curranSurface = Look.adaptive(0xFFFFFF, 0x1D2C2D)
    static let curranButton = Look.rgb(0x007771)
}

// The shoreline stays behind the tab bar, independent of scrolling and clock updates.
struct CurranShoreline: View {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.verticalSizeClass) private var heightClass

    var body: some View {
        Color.curranBackground
            .overlay(alignment: .bottom) {
                if contrast != .increased && heightClass != .compact {
                    ZStack {
                        ShorelineBand(start: 0.12, end: 0.25, left: -0.04, right: 0.54)
                            .fill(Look.adaptive(0xFFF1D3, 0x292927))
                        ShorelineBand(start: 0.41, end: 0.20, left: 0.67, right: 0.06)
                            .fill(Look.adaptive(0xDCF7EF, 0x153833))
                        ShorelineBand(start: 0.55, end: 0.63, left: 0.23, right: 0.88)
                            .fill(LinearGradient(colors: [Look.adaptive(0xBBF0E7, 0x16423F),
                                                         Look.adaptive(0x9BE5DF, 0x154B49)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                    }.frame(height: 132)
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private struct ShorelineBand: Shape {
        let start, end, left, right: CGFloat
        func path(in rect: CGRect) -> Path {
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y)
            }
            return Path { p in
                p.move(to: point(0, start))
                p.addCurve(to: point(1, end), control1: point(0.32, left), control2: point(0.68, right))
                p.addLine(to: point(1, 1))
                p.addLine(to: point(0, 1))
                p.closeSubpath()
            }
        }
    }
}

// Static accents give content depth without running animations or changing layout.
struct TripCardBackground: View {
    var accent: Color = .curranAccent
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
    var color: Color = .curranAccent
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
            .foregroundStyle(enabled ? (primary ? (scheme == .dark ? Color.black : Color.white) : Color.curranAccent) : Color.secondary)
            .background(enabled && primary ? Color.curranAccent : Color(.systemBackground), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(enabled ? (primary ? Color.clear : Color.curranAccent.opacity(0.45)) : Color.secondary.opacity(0.25)))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 10))
    }
}

struct TripSectionLabel: View {
    let title: String
    let symbol: String
    var color: Color = .curranAccent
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
                .tint(Color.curranButton)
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

    func tripPanel(accent: Color = .curranAccent) -> some View {
        padding(12).background {
            TripCardBackground(accent: accent, cornerRadius: 18, surface: Color.curranSurface)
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
        }.foregroundStyle(Color.curranAccent.opacity(0.45)).accessibilityHidden(true)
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
                        .foregroundStyle(selected ? Color.curranAccent : Color.primary)
                        .background {
                            if selected {
                                Capsule().fill(Color.curranSurface)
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
