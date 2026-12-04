import AppKit
import SwiftUI

/// The YBZ Design System (github.com/YassineBenZriouil/YBZ-Design-System, `DESIGN.md`) in
/// SwiftUI: every colour, type role, radius, spacing step and duration LiveIsland draws with.
/// Views use these roles, never a one-off hex, size or duration.
///
/// One deliberate exception to YBZ's flat surfaces: Liquid Glass. YBZ steps surfaces by
/// luminance; here the glass is the surface, and YBZ's rules are applied *to* it. Text, icons,
/// bars and controls are YBZ's solid greys; the states YBZ draws as grey fills (hover, active,
/// recessed wells, hairlines) are drawn as translucent white on dark glass and translucent black
/// on light glass, so the glass shows through. Those are `YBZ.Glass`, the only translucent values.
///
/// Black, white and grey only: `#ff3b30` means an error (a limit that has run out, a failure)
/// and nothing else. The only other colour is the album artwork's, as a faint glass tint.
enum YBZ {}

// MARK: - Colour

extension YBZ {
    /// Colour roles, each with YBZ's dark and light value. The island always draws dark (it sits
    /// on the black notch); Settings and the menu bar panel follow the system appearance.
    enum Palette {
        static let bgPage = dynamic(dark: 0x000000, light: 0xF5F5F7)
        static let bgRecessed = dynamic(dark: 0x000000, light: 0xF5F5F7)
        static let surfaceChrome = dynamic(dark: 0x0A0A0A, light: 0xFFFFFF)
        static let surfaceCard = dynamic(dark: 0x111111, light: 0xFAFAFA)
        static let borderDefault = dynamic(dark: 0x1A1A1A, light: 0xD5D5D5)
        static let borderSubtle = dynamic(dark: 0x1E1E1E, light: 0xE5E5E5)
        static let borderInput = dynamic(dark: 0x2A2A2A, light: 0xC7C7C7)
        static let stateHover = dynamic(dark: 0x141414, light: 0xF0F0F2)
        static let stateActive = dynamic(dark: 0x1A1A1A, light: 0xE8E8ED)

        /// Headlines, values, input text.
        static let textPrimary = dynamic(dark: 0xFFFFFF, light: 0x1D1D1F)
        /// Result values.
        static let textSecondary = dynamic(dark: 0xC7C7C7, light: 0x555555)
        /// Labels; readable text in dark only (light's value is not for essential text).
        static let textTertiary = dynamic(dark: 0x999999, light: 0x888888)
        /// Labels, metadata, helper text. Never on a hover or active fill.
        static let textMuted = dynamic(dark: 0x8A8A8A, light: 0x6E6E73)
        /// Inactive icons and non-essential chrome labels only: never text a person must read.
        static let textGhost = dynamic(dark: 0x6E6E6E, light: 0x8E8E93)
        static let textDisabled = dynamic(dark: 0x4A4A4A, light: 0xAEAEB2)

        /// The primary action: white on black in dark, near-black in light.
        static let actionBackground = dynamic(dark: 0xFFFFFF, light: 0x1D1D1F)
        static let actionText = dynamic(dark: 0x000000, light: 0xFFFFFF)

        /// The only hue. An error, and nothing else: never a warning, a brand or a highlight.
        static let error = Color(hex: 0xFF3B30)
        /// Error text: red in dark, near-black in light (red text fails contrast on white).
        static let errorText = dynamic(dark: 0xFF3B30, light: 0x1D1D1F)

        static let iconActive = dynamic(dark: 0xFFFFFF, light: 0x1D1D1F)
        static let iconInactive = dynamic(dark: 0x6E6E6E, light: 0x8E8E93)
        static let focusRing = dynamic(dark: 0xFFFFFF, light: 0x1D1D1F)

        private static func dynamic(dark: UInt32, light: UInt32) -> Color {
            Color(nsColor: NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return NSColor(hex: isDark ? dark : light)
            })
        }
    }

    /// YBZ's grey states drawn on Liquid Glass: translucent, so the glass stays glass.
    enum Glass {
        /// The 1px edge YBZ gives cards and controls (`border-subtle`).
        static let hairline = translucent(dark: 0.10, light: 0.08)
        /// A control's edge (`border-input`): ghost buttons, chips, fields.
        static let inputEdge = translucent(dark: 0.18, light: 0.16)
        /// `state-hover`.
        static let hover = translucent(dark: 0.06, light: 0.04)
        /// `state-active`: the selected tab, the pressed row.
        static let active = translucent(dark: 0.12, light: 0.07)
        /// A well inside glass (`bg-recessed`): progress tracks, fields.
        static let recessed = Color.black.opacity(0.28)
        /// How strongly the album artwork may tint glass: enough to feel the song, never a colour.
        static let artworkTint = 0.16

        private static func translucent(dark: Double, light: Double) -> Color {
            Color(nsColor: NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    ? NSColor.white.withAlphaComponent(dark)
                    : NSColor.black.withAlphaComponent(light)
            })
        }
    }
}

// MARK: - Typography

extension YBZ {
    /// YBZ's type roles in points (1rem = 16pt). SF Pro through the system font; weights 400–700
    /// only; tracking tightened on display text, loosened on uppercase micro-labels.
    enum TextRole {
        case headline, heading, display, title, value, body, tab, caption, label, appTitle, micro, tabBar
        case button, buttonGhost, input, code

        var size: CGFloat {
            switch self {
            case .headline: 32
            case .heading: 24
            case .display: 25.6
            case .title: 16
            case .value: 14.4
            case .body, .tab, .buttonGhost: 12.8
            case .caption, .code: 12
            case .label, .appTitle: 11.2
            case .micro: 10.4
            case .tabBar: 9.6
            case .button: 14
            case .input: 16
            }
        }

        var weight: Font.Weight {
            switch self {
            case .headline, .heading, .display: .bold
            case .title, .appTitle, .micro, .button: .semibold
            case .tab, .label, .tabBar, .buttonGhost: .medium
            case .value, .body, .caption, .input, .code: .regular
            }
        }

        /// Tracking in em, as YBZ gives it.
        var trackingEm: CGFloat {
            switch self {
            case .headline, .heading: -0.04
            case .display: -0.03
            case .title, .tab, .button: -0.01
            case .label, .appTitle, .micro: 0.12
            default: 0
            }
        }

        /// Micro-labels are the only uppercase text (the source strings stay in sentence case).
        var isUppercase: Bool { self == .label || self == .appTitle || self == .micro }

        var font: Font {
            self == .code
                ? .system(size: size, weight: weight, design: .monospaced)
                : .system(size: size, weight: weight)
        }
    }
}

extension View {
    /// Sets a YBZ type role: size, weight, tracking and case. `numbers` turns on tabular figures,
    /// for values that update in place (timers, percentages, times).
    func ybzText(_ role: YBZ.TextRole, numbers: Bool = false) -> some View {
        font(numbers ? role.font.monospacedDigit() : role.font)
            .tracking(role.size * role.trackingEm)
            .textCase(role.isUppercase ? .uppercase : nil)
    }
}

// MARK: - Shape, space, motion

extension YBZ {
    /// Radii by role. Nothing rounder than `card`, except `pill` for progress and the island's
    /// own silhouette, which follows the notch.
    enum Radius {
        static let chip: CGFloat = 6
        static let tab: CGFloat = 8
        static let control: CGFloat = 10
        static let card: CGFloat = 16
        static let cardCompact: CGFloat = 12
    }

    /// Every padding, margin and gap is a multiple of 4; 8 is the unit.
    enum Space {
        static let half: CGFloat = 2
        static let s1: CGFloat = 4
        static let s2: CGFloat = 8
        static let s3: CGFloat = 12
        static let s4: CGFloat = 16
        static let s5: CGFloat = 20
        static let s6: CGFloat = 24
        static let s8: CGFloat = 32
        static let s10: CGFloat = 40
        static let s12: CGFloat = 48
    }

    enum Size {
        static let iconSmall: CGFloat = 14
        static let iconButton: CGFloat = 16
        static let iconMedium: CGFloat = 18
        static let control: CGFloat = 40
        static let progress: CGFloat = 6
        static let hairline: CGFloat = 1
    }

    /// YBZ's durations. UI state changes take 300 ms at most and never bounce. The island's own
    /// open-and-close morph is the named exception (like FlipClock's flip) and stays in `Motion`.
    /// Under Reduce Motion every one of these becomes instant.
    enum Timing {
        static let hover = Animation.easeInOut(duration: 0.15)
        static let focus = Animation.easeInOut(duration: 0.2)
        static let tab = Animation.easeOut(duration: 0.2)
        static let dialog = Animation.easeOut(duration: 0.25)
        static let layout = Animation.easeOut(duration: 0.3)

        static func reduced(_ animation: Animation, _ reduceMotion: Bool) -> Animation? {
            reduceMotion ? nil : animation
        }
    }
}

// MARK: - Components on glass

extension View {
    /// A YBZ card on Liquid Glass: 16pt radius, a 1px hairline, no shadow. `padding` defaults to
    /// YBZ's 24; dense island cards pass a smaller step.
    func ybzGlassCard(padding: CGFloat = YBZ.Space.s6, radius: CGFloat = YBZ.Radius.card,
                      tint: Color? = nil) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return self.padding(padding)
            .liquidGlass(in: shape, tint: tint)
            .overlay(shape.strokeBorder(YBZ.Glass.hairline, lineWidth: YBZ.Size.hairline))
    }

    /// A flat YBZ grouping inside glass that's already there (a row group, a well): no second
    /// layer of glass, only a recessed fill or a hairline.
    func ybzInset(radius: CGFloat = YBZ.Radius.control, recessed: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(recessed ? YBZ.Glass.recessed : YBZ.Glass.hover, in: shape)
            .overlay(shape.strokeBorder(YBZ.Glass.hairline, lineWidth: YBZ.Size.hairline))
    }
}

/// YBZ's buttons. One primary per context; everything else is ghost; destructive is outlined in
/// error red, never filled. Hover and press follow YBZ: the primary fades to 0.85 and 0.65.
struct YBZButtonStyle: ButtonStyle {
    enum Kind { case primary, ghost, destructive, icon }
    var kind: Kind = .ghost

    func makeBody(configuration: Configuration) -> some View {
        YBZButtonBody(kind: kind, configuration: configuration)
    }
}

/// Hover lives in an object: SwiftUI's `@State` is off limits here (its macro plugin ships only
/// with Xcode).
final class YBZHover: ObservableObject {
    @Published var isHovering = false
}

private struct YBZButtonBody: View {
    let kind: YBZButtonStyle.Kind
    let configuration: ButtonStyleConfiguration
    @StateObject private var hover = YBZHover()
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        styled
            .contentShape(Rectangle())
            .onHover { hovering in hover.isHovering = hovering }
            .animation(YBZ.Timing.reduced(YBZ.Timing.hover, reduceMotion), value: hover.isHovering)
            .animation(YBZ.Timing.reduced(YBZ.Timing.hover, reduceMotion), value: configuration.isPressed)
    }

    @ViewBuilder private var styled: some View {
        switch kind {
        case .primary:
            let shape = RoundedRectangle(cornerRadius: YBZ.Radius.control, style: .continuous)
            configuration.label
                .ybzText(.button)
                .foregroundStyle(YBZ.Palette.actionText)
                .padding(.horizontal, YBZ.Space.s4)
                .padding(.vertical, YBZ.Space.s2)
                .background(isEnabled ? YBZ.Palette.actionBackground : YBZ.Palette.textDisabled, in: shape)
                .opacity(configuration.isPressed ? 0.65 : hover.isHovering ? 0.85 : 1)
        case .ghost, .destructive:
            let shape = RoundedRectangle(cornerRadius: YBZ.Radius.tab, style: .continuous)
            let destructive = kind == .destructive
            configuration.label
                .ybzText(.buttonGhost)
                .foregroundStyle(!isEnabled ? YBZ.Palette.textDisabled
                                 : destructive ? YBZ.Palette.errorText
                                 : hover.isHovering || configuration.isPressed ? YBZ.Palette.textPrimary
                                 : YBZ.Palette.textSecondary)
                .padding(.horizontal, YBZ.Space.s3)
                .padding(.vertical, 6)
                .background(configuration.isPressed ? YBZ.Glass.active : hover.isHovering ? YBZ.Glass.hover : .clear,
                            in: shape)
                .overlay(shape.strokeBorder(destructive ? YBZ.Palette.error
                                            : hover.isHovering ? YBZ.Palette.textPrimary.opacity(0.5)
                                            : YBZ.Glass.inputEdge,
                                            lineWidth: YBZ.Size.hairline))
        case .icon:
            let shape = RoundedRectangle(cornerRadius: YBZ.Radius.tab, style: .continuous)
            configuration.label
                .font(.system(size: YBZ.Size.iconButton, weight: .medium))
                .foregroundStyle(!isEnabled ? YBZ.Palette.textDisabled
                                 : hover.isHovering || configuration.isPressed ? YBZ.Palette.iconActive
                                 : YBZ.Palette.textTertiary)
                .frame(minWidth: 28, minHeight: 28)
                .background(configuration.isPressed ? YBZ.Glass.active : hover.isHovering ? YBZ.Glass.hover : .clear,
                            in: shape)
        }
    }
}

extension ButtonStyle where Self == YBZButtonStyle {
    static var ybzPrimary: YBZButtonStyle { YBZButtonStyle(kind: .primary) }
    static var ybzGhost: YBZButtonStyle { YBZButtonStyle(kind: .ghost) }
    static var ybzDestructive: YBZButtonStyle { YBZButtonStyle(kind: .destructive) }
    static var ybzIcon: YBZButtonStyle { YBZButtonStyle(kind: .icon) }
}

/// YBZ's progress bar: a 6pt pill, a recessed track, a white fill. `isError` turns the fill
/// red: only for a limit that has actually run out, never for "almost".
struct YBZProgressBar: View {
    var value: Double
    var isError = false
    var height: CGFloat = YBZ.Size.progress

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(YBZ.Glass.recessed)
                    .overlay(Capsule().strokeBorder(YBZ.Glass.hairline, lineWidth: YBZ.Size.hairline))
                Capsule().fill(isError ? YBZ.Palette.error : YBZ.Palette.textPrimary)
                    .frame(width: max(height, proxy.size.width * min(max(value, 0), 1)))
                    .opacity(value > 0 ? 1 : 0)
            }
        }
        .frame(height: height)
    }
}

/// A YBZ badge: a 6pt-radius chip with a control edge and muted micro text. `isError` outlines
/// it in red.
struct YBZBadge: View {
    let text: String
    var isError = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: YBZ.Radius.chip, style: .continuous)
        Text(text)
            .ybzText(.micro)
            .foregroundStyle(isError ? YBZ.Palette.errorText : YBZ.Palette.textMuted)
            .padding(.horizontal, 6)
            .padding(.vertical, YBZ.Space.half)
            .overlay(shape.strokeBorder(isError ? YBZ.Palette.error : YBZ.Glass.inputEdge,
                                        lineWidth: YBZ.Size.hairline))
    }
}

/// YBZ's divider: one 1pt hairline.
struct YBZDivider: View {
    var body: some View {
        Rectangle().fill(YBZ.Glass.hairline).frame(height: YBZ.Size.hairline)
    }
}

/// YBZ's segmented track on glass: a recessed track with 3pt padding, the selected segment a
/// brighter glass pill. Put it behind each segment, with the track drawn by `ybzInset`.
struct YBZSegmentFill: View {
    let isSelected: Bool
    var body: some View {
        RoundedRectangle(cornerRadius: YBZ.Radius.tab, style: .continuous)
            .fill(isSelected ? YBZ.Glass.active : .clear)
    }
}

/// YBZ's toggle: there is no switch, only a two-option segmented control, On then Off, both
/// in words. VoiceOver still meets a plain switch.
struct YBZToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: YBZ.Space.s3) {
            configuration.label
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                segment("On", selected: configuration.isOn) { configuration.isOn = true }
                segment("Off", selected: !configuration.isOn) { configuration.isOn = false }
            }
            .padding(3)
            .ybzInset(radius: YBZ.Radius.control, recessed: true)
            .fixedSize()
        }
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
        }
    }

    private func segment(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        YBZToggleSegment(title: title, selected: selected, action: action)
    }
}

private struct YBZToggleSegment: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    @StateObject private var hover = YBZHover()
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            Text(title)
                .ybzText(.tab)
                .foregroundStyle(!isEnabled ? YBZ.Palette.textDisabled
                                 : selected ? YBZ.Palette.textPrimary
                                 : hover.isHovering ? YBZ.Palette.textSecondary : YBZ.Palette.textMuted)
                .padding(.horizontal, YBZ.Space.s3)
                .padding(.vertical, YBZ.Space.half)
                .background(YBZSegmentFill(isSelected: selected))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.isHovering = $0 }
        .animation(YBZ.Timing.reduced(YBZ.Timing.tab, reduceMotion), value: selected)
    }
}

extension ToggleStyle where Self == YBZToggleStyle {
    static var ybz: YBZToggleStyle { YBZToggleStyle() }
}

// MARK: - Hex

extension Color {
    init(hex: UInt32) { self.init(nsColor: NSColor(hex: hex)) }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
