import LiveIslandCore
import SwiftUI

/// The first launch's note in the open island: on a Mac with a notch the idle island is the
/// notch itself, so this is the one moment that shows LiveIsland is there and how to reach it.
struct WelcomeHint: View {
    @EnvironmentObject private var model: IslandModel
    let layout: IslandLayout

    var body: some View {
        HStack(alignment: .top, spacing: YBZ.Space.s3) {
            // A grey glass well with a white outline icon: no colour, no gradient.
            Image(systemName: "cursorarrow.motionlines")
                .font(.system(size: YBZ.Size.iconMedium, weight: .semibold))
                .foregroundStyle(YBZ.Palette.iconActive)
                .frame(width: YBZ.Size.control, height: YBZ.Size.control)
                .background(RoundedRectangle(cornerRadius: YBZ.Radius.control, style: .continuous).fill(YBZ.Glass.active))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: YBZ.Space.s1) {
                Text("LiveIsland is running")
                    .ybzText(.title)
                    .foregroundStyle(YBZ.Palette.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(pointingHint)
                    .ybzText(.caption)
                    .foregroundStyle(YBZ.Palette.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                // One primary action; the rest are ghost buttons.
                HStack(spacing: YBZ.Space.s2) {
                    Button("Got it") { model.collapse() }
                        .buttonStyle(.ybzPrimary)
                    if model.hasNoSwitcher {
                        Button("Set up account switching") { model.openSettings(.accounts) }
                            .buttonStyle(.ybzGhost)
                            .help("claude-swap and ccswap switch Claude Code and Codex accounts, by hand or before one runs out")
                    }
                    Button("Settings") { model.openSettings(.island) }
                        .buttonStyle(.ybzGhost)
                }
                .padding(.top, YBZ.Space.s2)
            }
            Spacer(minLength: 0)
        }
        // A YBZ card on the island's glass: 16pt radius, a hairline, no shadow.
        .ybzGlassCard(padding: YBZ.Space.s4)
    }

    /// Where to point, as the island sits on this display.
    private var pointingHint: String {
        let target = layout.isFloating ? "the island" : layout.hasNotch ? "the notch" : "the top middle of the screen"
        return "Point at \(target) to open it, or click it. It shows what's playing, your agents, calls and timers, and closes when the pointer leaves."
    }
}
