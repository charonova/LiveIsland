import AppKit
import LiveIslandCore
import QuartzCore
import SwiftUI

/// What the lyrics card asks its window to do.
struct LyricsActions {
    var close: () -> Void
    var choose: (LyricsPreset) -> Void
    /// Opens or closes the card's tuning panel.
    var tune: () -> Void
    var beginMove: () -> Void
    var move: () -> Void
    var endMove: () -> Void
}

extension Color {
    init(_ color: LyricsColor) {
        self.init(.sRGB, red: color.red, green: color.green, blue: color.blue, opacity: color.alpha)
    }
}

extension LyricsColor {
    init(_ color: Color) {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? .white
        self.init(red: Double(ns.redComponent), green: Double(ns.greenComponent), blue: Double(ns.blueComponent),
                  alpha: Double(ns.alphaComponent))
    }
}

extension LyricsAppearance.Weight {
    var font: Font.Weight {
        switch self {
        case .regular: return .regular
        case .semibold: return .semibold
        case .bold: return .bold
        case .heavy: return .heavy
        }
    }
}

extension LyricsAlignment {
    var horizontal: HorizontalAlignment { self == .left ? .leading : self == .right ? .trailing : .center }
    var frame: Alignment { self == .left ? .leading : self == .right ? .trailing : .center }
    var text: TextAlignment { self == .left ? .leading : self == .right ? .trailing : .center }
    var unit: UnitPoint { self == .left ? .leading : self == .right ? .trailing : .center }
}

/// Sing With Me's card: the words of the song, the line being sung bright and filling in as
/// it's sung, the others dimmed, on whatever background the person chose. A small card shows
/// its buttons only while the pointer is on it; a big one has a header with the track.
struct LyricsView: View {
    @ObservedObject var sing: SingWithMe
    @ObservedObject var window: LyricsWindowState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Not observed: the view reads artwork from it, and redraws when `sing` or `window` change.
    let model: IslandModel
    let actions: LyricsActions

    var body: some View {
        let size = window.frame.size
        let look = sing.appearance
        let big = LyricsTypography.showsHeader(panel: size)
        let header = window.header
        let shape = RoundedRectangle(cornerRadius: look.cornerRadius, style: .continuous)
        ZStack(alignment: .top) {
            LyricsSurface(look: look, artwork: model.artwork(for: sing.track), materialFallback: false)
            VStack(spacing: 0) {
                if big {
                    LyricsHeader(sing: sing, window: window, model: model, actions: actions, layout: header)
                        .frame(height: header.height)
                        .padding(.top, header.topInset)
                }
                LyricsBody(sing: sing, look: look,
                           size: CGSize(width: size.width, height: big ? size.height - header.height - header.topInset : size.height),
                           onSeek: { sing.seek(toLine: $0) })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .overlay(alignment: .bottomTrailing) {
                if big, sing.lyrics != nil {
                    Text("Lyrics provided by LRCLIB")
                        .ybzText(.caption)
                        // The card's own colour, faded: the card may be light or dark.
                        .foregroundStyle(Color(look.resolvedCurrentColor).opacity(0.4))
                        .padding(.horizontal, YBZ.Space.s4)
                        .padding(.bottom, YBZ.Space.s3)
                        .allowsHitTesting(false)
                }
            }
            // The words stay inside the card; the glass keeps its own edge, unclipped.
            .clipShape(shape)
        }
        .frame(width: size.width, height: size.height)
        .contentShape(shape)
        .overlay(alignment: window.controlsAtTop ? .topTrailing : .bottomTrailing) {
            if !big {
                HoverControls(sing: sing, window: window, model: model, actions: actions)
                    .padding(LyricsControls.inset)
                    .opacity(window.isHovering || window.isTuning ? 1 : 0)
                    .allowsHitTesting(window.isHovering || window.isTuning)
                    .animation(YBZ.Timing.reduced(YBZ.Timing.hover, reduceMotion), value: window.isHovering || window.isTuning)
            }
        }
        // Dragging anywhere moves the card; a tap on a line still seeks.
        .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .global)
            .onChanged { _ in actions.move() }
            .onEnded { _ in actions.endMove() })
        .environment(\.colorScheme, look.hasLightBackground ? .light : .dark)
        .redacted(reason: window.hidesDetails ? .privacy : [])
    }
}

/// The card's background: Liquid Glass in the card's shape (frosted or clear), tinted with
/// the chosen colour (YBZ's neutral dark by default). The cover's colour only ever tints it
/// faintly: at most `YBZ.Glass.artworkTint`, the rest of the tint YBZ's neutral dark. Before
/// macOS 26 it's the tint over the window's frosted backdrop, or over a material in Settings'
/// preview.
struct LyricsSurface: View {
    let look: LyricsAppearance
    let artwork: ArtworkLook?
    /// Settings' preview has no window backdrop behind it: a material stands in before macOS 26.
    let materialFallback: Bool

    var body: some View {
        Color.clear
            .lyricsGlass(clear: look.glass == .clear, tint: Color(nsColor: tint).opacity(look.tint),
                         in: RoundedRectangle(cornerRadius: look.cornerRadius, style: .continuous),
                         materialFallback: materialFallback)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .allowsHitTesting(false)
    }

    /// YBZ's dark card surface and light page, fixed: the card picks its own light or dark,
    /// whatever the system's appearance.
    static let neutralDark = NSColor(hex: 0x111111)
    static let neutralLight = NSColor(hex: 0xF5F5F7)

    private var tint: NSColor {
        switch look.background {
        case .artwork:
            let cover = ArtworkPalette.deep(artwork.map { NSColor($0.accent) } ?? ArtworkPalette.fallback)
            // The cover's share of the tint, so it never shows stronger than YBZ allows.
            let share = min(1, YBZ.Glass.artworkTint / max(look.tint, 0.01))
            return Self.neutralDark.blended(withFraction: share, of: cover) ?? Self.neutralDark
        case .dark: return Self.neutralDark
        case .light: return Self.neutralLight
        case .custom: return NSColor(Color(look.customColor))
        }
    }
}

/// The tuning button and the ×, for a small card: they fade in while the pointer is on it.
private struct HoverControls: View {
    @ObservedObject var sing: SingWithMe
    @ObservedObject var window: LyricsWindowState
    let model: IslandModel
    let actions: LyricsActions

    var body: some View {
        CardIconButtons {
            CardIconButton(window: window, id: "tune", symbol: "slider.horizontal.3", isOn: window.isTuning,
                           help: "Size, look and timing", action: actions.tune)
            CardIconButton(window: window, id: "close", symbol: "xmark", help: "Close Sing With Me (Esc)", action: actions.close)
        }
    }
}

/// A row of card buttons: on macOS 26, one glass container, so their glass blends together.
struct CardIconButtons<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: YBZ.Space.s2) { HStack(spacing: YBZ.Space.s1) { content() } }
        } else {
            HStack(spacing: YBZ.Space.s1) { content() }
        }
    }
}

/// Every icon button on the card and its tuning panel: one size, one glass square with YBZ's
/// 8 pt icon-button corners (a dark one before macOS 26), and one hover look, YBZ's icon
/// button on glass: the glyph goes from tertiary grey to white and the glass lights up, in
/// YBZ's 150 ms, with no growth or bounce.
/// Hover comes from an AppKit tracking area, which works in a panel that never becomes key
/// (`.ybzIcon` hovers with SwiftUI's `onHover`, and is 28 pt: the buttons stay 22 pt so they
/// fit `LyricsControls.size`, which keeps them clear of the camera).
struct CardIconButton: View {
    @ObservedObject var window: LyricsWindowState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let id: String
    let symbol: String
    var isOn = false
    let help: String
    let action: () -> Void

    static let size: CGFloat = 22
    static let shape = RoundedRectangle(cornerRadius: YBZ.Radius.tab, style: .continuous)

    var body: some View {
        let hovered = window.hoveredButton == id
        let lit = hovered || isOn
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(lit ? YBZ.Palette.iconActive : YBZ.Palette.textTertiary)
                .frame(width: Self.size, height: Self.size)
                .modifier(ButtonGlass(lit: lit))
                .animation(YBZ.Timing.reduced(YBZ.Timing.hover, reduceMotion), value: lit)
                .contentShape(Self.shape)
        }
        .buttonStyle(PressableStyle())
        .background(HoverTracker { inside in window.setHovered(id, inside) })
        .help(help)
        .accessibilityLabel(help)
    }
}

/// A button's glass: neutral glass that brightens to YBZ's active state when lit, with a
/// hairline edge; a dark square before macOS 26.
private struct ButtonGlass: ViewModifier {
    let lit: Bool

    func body(content: Content) -> some View {
        let shape = CardIconButton.shape
        if #available(macOS 26, *) {
            content.glassEffect(Glass.regular.tint(lit ? YBZ.Glass.active : .clear).interactive(), in: shape)
                .overlay(shape.strokeBorder(YBZ.Glass.hairline, lineWidth: YBZ.Size.hairline))
        } else {
            content.background(shape.fill(Color(nsColor: LyricsSurface.neutralDark).opacity(0.8)))
                .background(shape.fill(lit ? YBZ.Glass.active : .clear))
                .overlay(shape.strokeBorder(lit ? YBZ.Glass.inputEdge : YBZ.Glass.hairline, lineWidth: YBZ.Size.hairline))
        }
    }
}

/// Tells when the pointer enters and leaves its view, whichever app is in front; clicks go
/// through it.
private struct HoverTracker: NSViewRepresentable {
    let onChange: (Bool) -> Void

    func makeNSView(context: Context) -> TrackerView { TrackerView(onChange: onChange) }
    func updateNSView(_ view: TrackerView, context: Context) { view.onChange = onChange }

    final class TrackerView: NSView {
        var onChange: (Bool) -> Void

        init(onChange: @escaping (Bool) -> Void) {
            self.onChange = onChange
            super.init(frame: .zero)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                           owner: self))
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func mouseEntered(with event: NSEvent) { onChange(true) }
        override func mouseExited(with event: NSEvent) { onChange(false) }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window == nil { onChange(false) }
        }
    }
}

/// A big card's header: the track on the left and the buttons on the right, each beside the
/// camera (or below it when there isn't room).
private struct LyricsHeader: View {
    @ObservedObject var sing: SingWithMe
    @ObservedObject var window: LyricsWindowState
    let model: IslandModel
    let actions: LyricsActions
    let layout: LyricsHeaderLayout

    var body: some View {
        let padding = YBZ.Space.s4
        HStack(spacing: 0) {
            trackInfo
                .frame(maxWidth: max(0, layout.leadingWidth - padding - YBZ.Space.s2), alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: layout.gap.map { $0.upperBound - $0.lowerBound } ?? YBZ.Space.s3)
            CardIconButtons {
                CardIconButton(window: window, id: "tune", symbol: "slider.horizontal.3", isOn: window.isTuning,
                               help: "Size, look and timing", action: actions.tune)
                CardIconButton(window: window, id: "close", symbol: "xmark", help: "Close Sing With Me (Esc)", action: actions.close)
            }
            .frame(maxWidth: max(0, layout.trailingWidth - padding), alignment: .trailing)
            .fixedSize()
        }
        .foregroundStyle(Color(sing.appearance.resolvedCurrentColor))
        .padding(.horizontal, padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private var trackInfo: some View {
        if let track = sing.track {
            HStack(spacing: YBZ.Space.s2) {
                Artwork(image: model.artwork(for: track)?.image, size: 26, corner: YBZ.Radius.chip)
                VStack(alignment: .leading, spacing: 0) {
                    Text(track.title).ybzText(.tab).lineLimit(1)
                    if !track.artist.isEmpty {
                        // The card's colour (light or dark), at about YBZ's muted step.
                        Text(track.artist).ybzText(.caption).opacity(0.6).lineLimit(1)
                    }
                }
            }
            .privacySensitive()
            .allowsHitTesting(false)
        } else {
            Label("Sing With Me", systemImage: "music.mic").ybzText(.tab).allowsHitTesting(false)
        }
    }
}

/// The lyrics themselves, or what stands in for them.
private struct LyricsBody: View {
    @ObservedObject var sing: SingWithMe
    let look: LyricsAppearance
    let size: CGSize
    let onSeek: (Int) -> Void

    var body: some View {
        let layout = LyricsTypography.layout(panel: size, lines: look.lines, scale: look.textScale)
        let color = Color(look.resolvedCurrentColor)
        Group {
            if !sing.isEnabled {
                SingWithMeOptIn(sing: sing)
            } else if let lyrics = sing.lyrics, LyricsVisibility.hasWords(lyrics) {
                if lyrics.kind == .synced, let count = layout.lines {
                    FocusLines(sing: sing, lyrics: lyrics, look: look, count: count, fontSize: layout.fontSize, onSeek: onSeek)
                } else {
                    ScrollingLines(sing: sing, lyrics: lyrics, look: look, size: size, fontSize: layout.fontSize, onSeek: onSeek)
                }
            }
            // Without words the card is hidden; nothing to say here as it fades.
        }
        .foregroundStyle(color)
        .padding(.vertical, LyricsTypography.padding(panel: size))
        .padding(.horizontal, max(YBZ.Space.s3, CGFloat(look.cornerRadius) * 0.5))
    }
}

/// A few lines around the one being sung, for a card that shows a set number: each new line
/// slides up (or fades), the rest move with it.
private struct FocusLines: View {
    @ObservedObject var sing: SingWithMe
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let lyrics: Lyrics
    let look: LyricsAppearance
    let count: Int
    let fontSize: CGFloat
    let onSeek: (Int) -> Void

    var body: some View {
        let range = LyricsLineCount.window(count: count, around: sing.currentIndex, total: lyrics.lines.count)
        VStack(alignment: look.alignment.horizontal, spacing: fontSize * 0.32) {
            ForEach(Array(range), id: \.self) { index in
                LyricLineView(line: lyrics.lines[index], index: index, current: sing.currentIndex, fill: sing.fill, synced: true,
                              fontSize: fontSize, look: look, compact: true, single: count == 1,
                              canSeek: sing.canSeek) { onSeek(index) }
                    .frame(maxWidth: .infinity, alignment: look.alignment.frame)
                    .transition(transition)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(animation, value: sing.currentIndex)
    }

    private var animation: Animation? {
        if look.lineAnimation == .none { return nil }
        // YBZ's layout step: 300 ms, eased out, no spring.
        return Motion.animation(YBZ.Timing.layout, reduced: reduceMotion)
    }

    private var transition: AnyTransition {
        if look.lineAnimation == .none { return .identity }
        if look.lineAnimation == .fade || reduceMotion { return .opacity }
        return .asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                           removal: .move(edge: .top).combined(with: .opacity))
    }
}

/// Every line, scrolled so the one being sung sits at the anchor (or, for unsynced lyrics,
/// all of them to read through).
private struct ScrollingLines: View {
    @ObservedObject var sing: SingWithMe
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let lyrics: Lyrics
    let look: LyricsAppearance
    let size: CGSize
    let fontSize: CGFloat
    let onSeek: (Int) -> Void

    var body: some View {
        let synced = lyrics.kind == .synced
        let anchor = LyricsTypography.anchor(height: size.height)
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                VStack(alignment: look.alignment.horizontal, spacing: fontSize * 0.5) {
                    Color.clear.frame(height: synced ? size.height * anchor : 0)
                    ForEach(Array(lyrics.lines.enumerated()), id: \.offset) { index, line in
                        LyricLineView(line: line, index: index, current: sing.currentIndex, fill: sing.fill, synced: synced,
                                      fontSize: fontSize, look: look, compact: false, single: false,
                                      canSeek: sing.canSeek) { onSeek(index) }
                            .frame(maxWidth: .infinity, alignment: look.alignment.frame)
                            .id(index)
                    }
                    Color.clear.frame(height: synced ? size.height * (1 - anchor) : fontSize)
                }
            }
            .scrollIndicators(.never)
            .onAppear { scroll(proxy, animated: false) }
            .onChange(of: sing.currentIndex) { _, _ in scroll(proxy, animated: true) }
            .onChange(of: size) { _, _ in scroll(proxy, animated: false) }
        }
    }

    private func scroll(_ proxy: ScrollViewProxy, animated: Bool) {
        guard lyrics.kind == .synced else { return }
        let anchor = UnitPoint(x: 0.5, y: LyricsTypography.anchor(height: size.height))
        let target = sing.currentIndex ?? 0
        if animated, look.lineAnimation != .none {
            withAnimation(Motion.animation(YBZ.Timing.layout, reduced: reduceMotion)) {
                proxy.scrollTo(target, anchor: anchor)
            }
        } else {
            proxy.scrollTo(target, anchor: anchor)
        }
    }
}

/// One line: the one being sung in the current-line colour (filling in as it's sung, when
/// that's the highlight), the others dimmed.
struct LyricLineView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let line: LyricLine
    let index: Int
    let current: Int?
    let fill: LyricsFill?
    let synced: Bool
    let fontSize: CGFloat
    let look: LyricsAppearance
    /// In a few-lines card: one line each, the current one may take two.
    let compact: Bool
    let single: Bool
    let canSeek: Bool
    let seek: () -> Void

    var body: some View {
        let isCurrent = synced && index == current && look.highlight != .off
        let fills = isCurrent && look.highlight == .fill && fill?.index == index && !line.isGap
        let bright = Color(look.resolvedCurrentColor)
        let opacity = look.highlight == .off || !synced ? 1 : (isCurrent && !fills ? 1 : look.otherLinesOpacity)
        styled(Text(line.isGap ? "♪" : line.text), isCurrent: isCurrent)
            .foregroundStyle(bright.opacity(opacity))
            .overlay {
                if fills, let fill {
                    LineFill(text: AnyView(styled(Text(line.text), isCurrent: true).foregroundStyle(bright)), fill: fill)
                        .allowsHitTesting(false)
                }
            }
            .shadow(color: .black.opacity(look.needsTextShadow ? (isCurrent ? 0.4 : 0.25) : 0), radius: isCurrent ? 4 : 3, y: 1)
            .privacySensitive()
            .animation(Motion.animation(YBZ.Timing.dialog, reduced: reduceMotion), value: isCurrent)
            .contentShape(Rectangle())
            .onTapGesture { if canSeek { seek() } }
            .help(canSeek ? "Play from here" : "")
            .accessibilityAddTraits(canSeek ? .isButton : [])
            .accessibilityAddTraits(isCurrent ? .isSelected : [])
            .accessibilityHint(canSeek ? "Plays the song from this line" : "")
    }

    /// The same layout for the line and its fill, so the fill lies exactly over the words.
    private func styled(_ text: Text, isCurrent: Bool) -> some View {
        text
            .font(.system(size: line.isGap ? fontSize * 0.8 : fontSize, weight: look.weight.font))
            .multilineTextAlignment(look.alignment.text)
            .lineLimit(compact ? (isCurrent || single ? 2 : 1) : nil)
            .minimumScaleFactor(compact ? 0.75 : 1)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The bright copy of the line being sung, shown through a mask that Core Animation sweeps
/// from left to right over the line's length: one animation per line, planned again on a
/// pause, a seek or a new rate, and still while paused.
private struct LineFill: NSViewRepresentable {
    let text: AnyView
    let fill: LyricsFill

    func makeNSView(context: Context) -> FillView { FillView(rootView: text) }

    func updateNSView(_ view: FillView, context: Context) {
        view.host.rootView = text
        view.apply(fill)
    }

    final class FillView: NSView {
        let host: NSHostingView<AnyView>
        private let gradient = CAGradientLayer()
        private var applied: LyricsFill?
        private static let soft = 0.08

        init(rootView: AnyView) {
            host = NSHostingView(rootView: rootView)
            super.init(frame: .zero)
            wantsLayer = true
            host.autoresizingMask = [.width, .height]
            addSubview(host)
            gradient.startPoint = CGPoint(x: 0, y: 0.5)
            gradient.endPoint = CGPoint(x: 1, y: 0.5)
            gradient.colors = [NSColor.black.cgColor, NSColor.black.cgColor, NSColor.clear.cgColor, NSColor.clear.cgColor]
            gradient.locations = Self.locations(0)
            layer?.mask = gradient
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func layout() {
            super.layout()
            host.frame = bounds
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            gradient.frame = bounds
            if layer?.mask !== gradient { layer?.mask = gradient }
            CATransaction.commit()
        }

        /// The soft edge sits at `progress` of the way across.
        static func locations(_ progress: Double) -> [NSNumber] {
            let edge = progress * (1 + soft)
            return [0, max(0, edge - soft), min(1, max(edge, 0)), 1].map { NSNumber(value: $0) }
        }

        func apply(_ fill: LyricsFill) {
            guard fill != applied else { return }
            applied = fill
            gradient.removeAnimation(forKey: "fill")
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            gradient.locations = Self.locations(fill.progress)
            CATransaction.commit()
            guard let remaining = fill.remaining, remaining > 0 else { return }
            let sweep = CABasicAnimation(keyPath: "locations")
            sweep.fromValue = Self.locations(fill.progress)
            sweep.toValue = Self.locations(1)
            sweep.duration = remaining
            sweep.timingFunction = CAMediaTimingFunction(name: .linear)
            sweep.fillMode = .forwards
            sweep.isRemovedOnCompletion = false
            gradient.add(sweep, forKey: "fill")
        }
    }
}

/// Before Sing With Me is on: what it does and what it sends, and the switch.
struct SingWithMeOptIn: View {
    @ObservedObject var sing: SingWithMe

    var body: some View {
        VStack(alignment: .leading, spacing: YBZ.Space.s2) {
            Text("Sing along with the lyrics").ybzText(.title)
            Text("Lyrics come from LRCLIB, a free lyrics database. To find them, LiveIsland sends it the song's title, artist, album and length, and nothing else. Each song is asked for once and kept on this Mac.")
                .ybzText(.caption)
                .opacity(0.75)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: YBZ.Space.s2) {
                Button("Not Now") { sing.close() }.buttonStyle(.ybzGhost)
                Button("Turn On") { sing.isEnabled = true }.buttonStyle(.ybzPrimary)
            }
            .padding(.top, YBZ.Space.s1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
