import AppKit
import LiveIslandCore
import SwiftUI

/// The island's movement, toned down under Reduce Motion (System Settings › Accessibility ›
/// Display): springs become a short ease with no bounce, blurred swaps a plain fade, and
/// pulsing symbols and press-scales stay still. Views read the setting from the environment,
/// so they follow it the moment it changes; button actions, which can't, ask the workspace.
enum Motion {
    /// What a spring turns into: quick enough that nothing seems to lag, with no overshoot.
    static let reducedAnimation = Animation.easeInOut(duration: 0.18)

    /// `animation`, or a short ease under Reduce Motion.
    static func animation(_ animation: Animation, reduced: Bool) -> Animation {
        reduced ? reducedAnimation : animation
    }

    /// For `withAnimation` in a button's action, outside any view's environment.
    static func animation(_ animation: Animation) -> Animation {
        self.animation(animation, reduced: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    /// The island opening, closing and reshaping: a soft spring with only a hint of bounce,
    /// long enough to read as one smooth morph. (The island's own morph is YBZ's named motion
    /// exception, like FlipClock's flip.)
    static let island = Animation.spring(duration: 0.5, bounce: 0.12)

    /// The open island's content: it settles in from the top just after the shape starts to
    /// grow, and fades out quickly on the way back so the shrinking shape never squeezes it.
    static func islandContent(reduced: Bool) -> AnyTransition {
        if reduced { return .opacity }
        return .asymmetric(
            insertion: AnyTransition.opacity.combined(with: .scale(scale: 0.96, anchor: .top))
                .animation(.spring(duration: 0.45, bounce: 0.08).delay(0.06)),
            removal: AnyTransition.opacity.animation(.easeOut(duration: 0.14)))
    }

    /// One view giving way to another: a blur-and-fade, or only the fade.
    static func swap(reduced: Bool) -> AnyTransition {
        reduced ? .opacity : AnyTransition(.blurReplace).combined(with: .opacity)
    }
}

/// A symbol that pulses for attention (a call, a finished timer), and holds still under
/// Reduce Motion: the symbol and the word beside it already say enough (the island is
/// black, white and grey, so no colour is carrying the meaning).
struct PulsingSymbol: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.symbolEffect(.pulse, isActive: !reduceMotion)
    }
}

extension View {
    func pulsing() -> some View { modifier(PulsingSymbol()) }

    /// The now-playing cover, matched between the closed island and the open Media page so it
    /// grows from one into the other. Without the island's namespace (a preview), nothing.
    @ViewBuilder func islandCover(_ namespace: Namespace.ID?) -> some View {
        if let namespace {
            matchedGeometryEffect(id: "nowPlayingCover", in: namespace)
        } else {
            self
        }
    }
}

/// The island's morph namespace, handed down to the views that share the cover.
/// (An `EnvironmentKey`: `@Entry` is a macro, and its plugin ships only with Xcode.)
private struct IslandMorphKey: EnvironmentKey {
    static let defaultValue: Namespace.ID? = nil
}

extension EnvironmentValues {
    var islandMorph: Namespace.ID? {
        get { self[IslandMorphKey.self] }
        set { self[IslandMorphKey.self] = newValue }
    }
}

/// The closed island as VoiceOver reads it: one element saying what both wings show
/// together, which opens the island when activated. It reads the clock every 10 seconds,
/// so a timer or a working agent is told about with the right time, at almost no cost.
struct SpokenIsland: View {
    @EnvironmentObject private var model: IslandModel
    let activity: IslandActivity
    let request: AgentRequest?
    let meeting: MeetingLink?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 10)) { context in
            Color.clear
                .contentShape(Rectangle())
                .allowsHitTesting(false)
                .accessibilityElement()
                .accessibilityLabel(label(at: context.date))
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Opens the island")
                .accessibilityAction { model.expand() }
                .accessibilityActions {
                    if let meeting {
                        Button("Join on \(meeting.service.name)") { model.joinMeeting(meeting.url) }
                    }
                }
        }
    }

    private func label(at now: Date) -> String {
        // A paused timer doesn't count down: say what's actually left.
        if case .timer = activity, let remaining = model.timer?.remaining(at: now) {
            return IslandActivity.timer(endsAt: now.addingTimeInterval(remaining)).spokenLabel(now: now)
                + (model.timer?.isPaused == true ? ", paused" : "")
        }
        return activity.spokenLabel(now: now, request: request, hidingDetails: model.hidesDetails)
    }
}
