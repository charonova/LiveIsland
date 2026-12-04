import LiveIslandCore
import SwiftUI

/// What the tuning panel asks the card to do.
struct LyricsTuningActions {
    var choose: (LyricsPreset) -> Void
    var settings: () -> Void
    var close: () -> Void
}

/// The card's own settings, attached to it: live sliders for what's tuned by eye, and chips
/// for the choices. Its sliders are drags, and its chips buttons, so they act on the first
/// click in a panel that never takes the keyboard.
struct LyricsTuningView: View {
    @ObservedObject var sing: SingWithMe
    @ObservedObject var window: LyricsWindowState
    let actions: LyricsTuningActions

    var body: some View {
        let look = sing.appearance
        VStack(alignment: .leading, spacing: YBZ.Space.s2) {
            HStack {
                Text("Sing With Me").ybzText(.title).foregroundStyle(YBZ.Palette.textPrimary)
                Spacer()
                CardIconButton(window: window, id: "tuning-close", symbol: "xmark", help: "Close", action: actions.close)
            }
            slider("Text size", fraction(look.textScale, LyricsTypography.scaleRange), "\(Int((look.textScale * 100).rounded())) %") {
                sing.appearance.textScale = value($0, LyricsTypography.scaleRange, step: 0.05)
            }
            slider("Tint", look.tint, percent(look.tint, none: "None", full: "Full")) { sing.appearance.tint = $0 }
            slider("Other lines", 1 - look.dimming, "\(Int((look.otherLinesOpacity * 100).rounded())) %") {
                sing.appearance.dimming = 1 - $0
            }
            slider("Corners", fraction(look.cornerRadius, LyricsAppearance.cornerRange), "\(Int(look.cornerRadius)) pt") {
                sing.appearance.cornerRadius = value($0, LyricsAppearance.cornerRange, step: 1)
            }
            slider("Timing", fraction(sing.offset, LyricsOffset.range), LyricsOffset.label(sing.offset)) {
                sing.offset = LyricsOffset.stepped(value($0, LyricsOffset.range, step: LyricsOffset.step), by: 0)
            }
            chips("Glass", LyricsAppearance.GlassStyle.allCases, selected: look.glass, title: \.title) { sing.appearance.glass = $0 }
            chips("Lines", LyricsLineCount.allCases, selected: look.lines, title: \.title) { sing.appearance.lines = $0 }
            chips("Highlight", LyricsAppearance.Highlight.allCases, selected: look.highlight,
                  title: { $0 == .fill ? "Fill" : $0 == .line ? "Line" : "Off" }) { sing.appearance.highlight = $0 }
            chips("Colour", LyricsAppearance.Background.allCases, selected: look.background,
                  title: { $0 == .artwork ? "Cover" : $0.title }) { sing.appearance.background = $0 }
            let preset = window.screen.map { sing.placement(for: $0.id).preset } ?? .small
            chips("Size", LyricsPreset.allCases.filter { $0 != .custom }, selected: preset,
                  title: { $0 == .band ? "Wide" : $0 == .fullScreen ? "Full" : $0.title }) { actions.choose($0) }
            Button("More in Settings…", action: actions.settings)
                .buttonStyle(.ybzGhost)
        }
        // A 12 pt inset rather than a card's 24: the panel's height is fixed, and every row
        // has to fit in it.
        .padding(YBZ.Space.s3)
        .frame(width: LyricsTuning.size.width, height: LyricsTuning.size.height, alignment: .top)
        .foregroundStyle(YBZ.Palette.textPrimary)
        .modifier(PanelGlass())
        .environment(\.colorScheme, .dark)
    }

    private func slider(_ title: String, _ fraction: Double, _ label: String, set: @escaping (Double) -> Void) -> some View {
        VStack(alignment: .leading, spacing: YBZ.Space.half) {
            HStack {
                Text(title).ybzText(.caption).foregroundStyle(YBZ.Palette.textSecondary)
                Spacer()
                Text(label).ybzText(.caption, numbers: true).foregroundStyle(YBZ.Palette.textMuted)
            }
            CapsuleSlider(value: fraction, tint: YBZ.Palette.actionBackground, label: title, onChange: set)
        }
        .accessibilityElement(children: .contain)
    }

    private func chips<Option: Hashable>(_ title: String, _ options: [Option], selected: Option, title name: @escaping (Option) -> String,
                                         pick: @escaping (Option) -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: YBZ.Radius.tab, style: .continuous)
        return VStack(alignment: .leading, spacing: YBZ.Space.s1) {
            Text(title).ybzText(.caption).foregroundStyle(YBZ.Palette.textSecondary)
            HStack(spacing: YBZ.Space.s1) {
                ForEach(options, id: \.self) { option in
                    let isSelected = option == selected
                    // YBZ's segmented tabs: the chosen one on the active fill in white, the
                    // others outlined, in muted grey.
                    Button { pick(option) } label: {
                        Text(name(option))
                            .ybzText(isSelected ? .tab : .caption)
                            .foregroundStyle(isSelected ? YBZ.Palette.textPrimary : YBZ.Palette.textMuted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .frame(maxWidth: .infinity)
                            .frame(height: 20)
                            .background(isSelected ? YBZ.Glass.active : .clear, in: shape)
                            .overlay(shape.strokeBorder(isSelected ? YBZ.Glass.inputEdge : YBZ.Glass.hairline,
                                                        lineWidth: YBZ.Size.hairline))
                            .contentShape(shape)
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
    }

    private func fraction(_ value: Double, _ range: ClosedRange<Double>) -> Double {
        (value - range.lowerBound) / (range.upperBound - range.lowerBound)
    }

    /// A slider's 0…1 as a value in `range`, on its steps.
    private func value(_ fraction: Double, _ range: ClosedRange<Double>, step: Double) -> Double {
        let raw = range.lowerBound + fraction * (range.upperBound - range.lowerBound)
        return min(max((raw / step).rounded() * step, range.lowerBound), range.upperBound)
    }

    private func percent(_ value: Double, none: String? = nil, full: String? = nil) -> String {
        if let none, value < 0.01 { return none }
        if let full, value > 0.99 { return full }
        return "\(Int((value * 100).rounded())) %"
    }
}

/// The tuning panel's background: frosted Liquid Glass tinted neutral dark, or a thick
/// material before macOS 26, as a YBZ card: 16 pt corners and a hairline edge.
private struct PanelGlass: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: YBZ.Radius.card, style: .continuous)
        if #available(macOS 26, *) {
            content.glassEffect(Glass.regular.tint(Color(nsColor: LyricsSurface.neutralDark).opacity(0.4)), in: shape)
                .overlay(shape.strokeBorder(YBZ.Glass.hairline, lineWidth: YBZ.Size.hairline))
        } else {
            content.background(.ultraThickMaterial, in: shape)
                .overlay(shape.strokeBorder(YBZ.Glass.hairline, lineWidth: YBZ.Size.hairline))
        }
    }
}
