import AppKit
import LiveIslandCore
import SwiftUI

/// The waveform beside a track: bars that move with the real sound, or the animated symbol
/// when LiveIsland can't hear it (turned off, not allowed, or before macOS 14.2).
///
/// YBZ is black, white and grey: the waveform is drawn in `color` only when that's a grey (a
/// `YBZ.Palette` text role); anything with a hue, such as the artwork's accent, draws as
/// `textPrimary`. The song's colour belongs to the glass tint, never to the bars.
struct Waveform: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.self) private var environment
    @ObservedObject var meter: AudioLevelMeter
    let style: LevelBarsView.Style
    var color: Color = YBZ.Palette.textPrimary
    let playing: Bool

    /// `color` if it's a grey here, otherwise YBZ's primary text.
    private var mono: Color { Self.mono(color, in: environment) }

    var body: some View {
        ZStack {
            if meter.isAvailable {
                // Kept on screen even while the symbol shows, so the meter knows to keep
                // listening and can switch back the moment sound arrives.
                LevelBars(meter: meter, style: style, color: mono, live: playing)
                    .opacity(meter.isHearing ? 1 : 0)
            }
            if !meter.isAvailable || !meter.isHearing {
                Image(systemName: "waveform")
                    .font(.system(size: style.symbolSize, weight: .semibold))
                    .foregroundStyle(mono)
                    .symbolEffect(.variableColor.iterative.reversing, isActive: playing && !reduceMotion)
            }
        }
        .frame(width: style.size.width, height: style.size.height)
        .animation(YBZ.Timing.reduced(YBZ.Timing.dialog, reduceMotion), value: meter.isHearing)
        // It only shows that sound plays, which the track's own label already says.
        .accessibilityHidden(true)
    }

    /// Lets greys through and turns any hue into `textPrimary`, resolved for this environment
    /// (the island is always dark, whatever the system's appearance).
    static func mono(_ color: Color, in environment: EnvironmentValues) -> Color {
        let resolved = color.resolve(in: environment)
        let channels = [resolved.red, resolved.green, resolved.blue]
        guard let high = channels.max(), let low = channels.min(), high - low < 0.02 else {
            return YBZ.Palette.textPrimary
        }
        return color
    }
}

private struct LevelBars: NSViewRepresentable {
    let meter: AudioLevelMeter
    let style: LevelBarsView.Style
    let color: Color
    let live: Bool

    func makeNSView(context: Context) -> LevelBarsView {
        let view = LevelBarsView(style: style)
        view.meter = meter
        return view
    }

    func updateNSView(_ view: LevelBarsView, context: Context) {
        // Resolved here, in SwiftUI's environment: the layers can't follow the island's dark
        // scheme on their own, and would otherwise draw a light appearance's near-black.
        let resolved = color.resolve(in: context.environment)
        view.color = NSColor(srgbRed: CGFloat(resolved.red), green: CGFloat(resolved.green),
                             blue: CGFloat(resolved.blue), alpha: CGFloat(resolved.opacity))
        view.isLive = live
    }
}

/// Capsules that grow from their middle, bass in the center and treble at the edges, in YBZ's
/// greys: a white core fading to `text-secondary` at both ends, no glow. The meter sets new
/// heights 30 times a second and Core Animation glides between them, so motion stays smooth at
/// any refresh rate.
final class LevelBarsView: NSView {
    struct Style {
        var bars: Int
        var width: CGFloat
        var gap: CGFloat
        var height: CGFloat
        var symbolSize: CGFloat

        /// Beside the notch.
        static let compact = Style(bars: 5, width: 3, gap: 2.2, height: 16, symbolSize: YBZ.Size.iconSmall)
        /// Next to the track title.
        static let large = Style(bars: 7, width: 3.6, gap: 2.8, height: 24, symbolSize: YBZ.Size.iconMedium)

        var size: CGSize {
            CGSize(width: CGFloat(bars) * width + CGFloat(bars - 1) * gap, height: height)
        }
    }

    weak var meter: AudioLevelMeter?
    var color: NSColor = .white {
        didSet { if color != oldValue { applyColor() } }
    }
    /// Paused bars settle into dots.
    var isLive = false {
        didSet { if isLive != oldValue, !isLive { rest() } }
    }

    /// In a window that some part of is visible: covered, ordered out or on a sleeping
    /// display, the bars don't need the meter.
    var isOnScreen: Bool {
        guard let window else { return false }
        return window.occlusionState.contains(.visible)
    }

    private let style: Style
    private var occlusionToken: NSObjectProtocol?
    private var bars: [CAGradientLayer] = []
    private var heights: [CGFloat]

    init(style: Style) {
        self.style = style
        heights = Array(repeating: style.width, count: style.bars)
        super.init(frame: CGRect(origin: .zero, size: style.size))
        wantsLayer = true
        layer?.masksToBounds = false
        let center = CGFloat(style.bars - 1) / 2
        for index in 0..<style.bars {
            let bar = CAGradientLayer()
            bar.cornerRadius = style.width / 2
            bar.startPoint = CGPoint(x: 0.5, y: 0)
            bar.endPoint = CGPoint(x: 0.5, y: 1)
            bar.locations = [0, 0.5, 1]
            // The middle bars are the brightest.
            bar.opacity = Float(1 - 0.3 * abs(CGFloat(index) - center) / max(center, 1))
            layer?.addSublayer(bar)
            bars.append(bar)
        }
        applyColor()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if let occlusionToken { NotificationCenter.default.removeObserver(occlusionToken) }
        occlusionToken = nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window {
            occlusionToken = NotificationCenter.default.addObserver(
                forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.meter?.visibilityChanged() }
            }
            meter?.attach(self)
        } else {
            meter?.detach(self)
        }
    }

    deinit {
        if let occlusionToken { NotificationCenter.default.removeObserver(occlusionToken) }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        let scale = window?.backingScaleFactor ?? 2
        for bar in bars { bar.contentsScale = scale }
    }

    override func layout() {
        super.layout()
        place(duration: 0)
    }

    /// New levels from the meter, bass first.
    func show(_ levels: [Float]) {
        guard isLive else { return }
        let values = AudioLevels.bars(levels, count: style.bars)
        // Playing bars never shrink to dots (those mean paused): the quietest is a short pill.
        let lowest = max(style.width * 1.5, style.height * 0.26)
        heights = values.map { lowest + (style.height - lowest) * CGFloat(pow(Double($0), 0.85)) }
        place(duration: AudioLevelMeter.tick)
    }

    private func rest() {
        heights = Array(repeating: style.width, count: style.bars)
        // YBZ's layout step: 300 ms, easing out.
        place(duration: 0.3, timing: .easeOut)
    }

    private func place(duration: CFTimeInterval, timing: CAMediaTimingFunctionName = .linear) {
        CATransaction.begin()
        if duration > 0 {
            CATransaction.setAnimationDuration(duration)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: timing))
        } else {
            CATransaction.setDisableActions(true)
        }
        let originX = (bounds.width - style.size.width) / 2
        for (index, bar) in bars.enumerated() {
            let height = heights[index]
            bar.frame = CGRect(x: originX + CGFloat(index) * (style.width + style.gap), y: bounds.midY - height / 2,
                               width: style.width, height: height)
        }
        CATransaction.commit()
    }

    private func applyColor() {
        // The grey itself in the middle, a step dimmer at both ends: YBZ's `text-secondary`
        // (#c7c7c7) against `text-primary` white, applied to whatever grey was asked for.
        let core = color.usingColorSpace(.sRGB) ?? color
        let ends = core.blended(withFraction: 1 - 0xC7 / 255.0, of: .black) ?? core
        let colors = [ends.cgColor, core.cgColor, ends.cgColor]
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.2)
        for bar in bars { bar.colors = colors }
        CATransaction.commit()
    }
}
