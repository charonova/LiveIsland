import AppKit
import LiveIslandCore
import SwiftUI

/// An in-content change (a tab, a pane, a player) in YBZ's timing, from a button's action where
/// there's no view environment to read Reduce Motion from: instant under Reduce Motion.
private func ybzMotion(_ animation: Animation = YBZ.Timing.tab) -> Animation? {
    YBZ.Timing.reduced(animation, NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
}

private extension View {
    /// An SF Symbol at one of YBZ's icon sizes (14, 16, 18), outside any text.
    func ybzIcon(_ size: CGFloat = YBZ.Size.iconSmall, weight: Font.Weight = .medium) -> some View {
        font(.system(size: size, weight: weight))
    }
}

/// YBZ's icon button, sized for the island's dense rows: tertiary grey at rest, white with a
/// glass hover fill under the pointer, the active fill while pressed. No scale, no bounce.
private struct IslandIconStyle: ButtonStyle {
    var size: CGFloat = YBZ.Space.s6
    var icon: CGFloat = YBZ.Size.iconSmall

    func makeBody(configuration: Configuration) -> some View {
        IslandIconBody(configuration: configuration, size: size, icon: icon)
    }
}

private struct IslandIconBody: View {
    let configuration: ButtonStyleConfiguration
    let size: CGFloat
    let icon: CGFloat
    @StateObject private var hover = YBZHover()
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: YBZ.Radius.tab, style: .continuous)
        configuration.label
            .ybzIcon(icon)
            .foregroundStyle(!isEnabled ? YBZ.Palette.textDisabled
                             : hover.isHovering || configuration.isPressed ? YBZ.Palette.iconActive
                             : YBZ.Palette.textTertiary)
            .frame(width: size, height: size)
            .background(configuration.isPressed ? YBZ.Glass.active : hover.isHovering ? YBZ.Glass.hover : .clear, in: shape)
            .contentShape(shape)
            .onHover { hovering in hover.isHovering = hovering }
            .animation(YBZ.Timing.reduced(YBZ.Timing.hover, reduceMotion), value: hover.isHovering)
            .animation(YBZ.Timing.reduced(YBZ.Timing.hover, reduceMotion), value: configuration.isPressed)
    }
}

/// The open island: tabs and status beside the notch, the chosen page below it.
struct ExpandedIsland: View {
    @EnvironmentObject private var model: IslandModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var tabs
    let layout: IslandLayout

    var body: some View {
        // The camera housing hides whatever is under it: the tabs and the status each get the
        // room beside the notch (less the page's margin and a step clear of the housing), and
        // the tabs drop their label when it wouldn't fit there.
        let width = layout.size(expanded: true, active: true).width
        let wing = max(0, (width - layout.headerGap) / 2 - YBZ.Space.s4 - YBZ.Space.s2)
        let header = max(layout.notch.height, YBZ.Space.s8)
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ViewThatFits(in: .horizontal) {
                    TabBar(namespace: tabs, labels: true)
                    TabBar(namespace: tabs, labels: false)
                }
                .frame(width: wing, alignment: .leading)
                Spacer(minLength: 0)
                StatusStrip().frame(width: wing, alignment: .trailing)
            }
            .padding(.horizontal, YBZ.Space.s4)
            .frame(height: header)

            ZStack(alignment: .top) {
                switch model.tab {
                case .media:
                    // Measured at the height it needs, so the island fits it instead of
                    // leaving empty glass below.
                    MediaPage()
                        .fixedSize(horizontal: false, vertical: true)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                            let total = (header + YBZ.Space.s2 + height + YBZ.Space.s4).rounded(.up)
                            if model.mediaPageHeight != total { model.mediaPageHeight = total }
                        }
                        .transition(page)
                case .agents: AgentsPage().transition(page)
                case .activity: ActivityPage().transition(page)
                case .accounts: AccountsPage().transition(page)
                }
            }
            .overlay(alignment: .top) {
                if model.showsWelcome { WelcomeHint(layout: layout).transition(.opacity) }
            }
            .padding(.horizontal, YBZ.Space.s4)
            .padding(.top, YBZ.Space.s2)
            .padding(.bottom, YBZ.Space.s4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .foregroundStyle(YBZ.Palette.textPrimary)
        .background { AmbientGlow() }
        .animation(YBZ.Timing.reduced(YBZ.Timing.tab, reduceMotion), value: model.tab)
    }

    /// Pages blur into each other, or only fade under Reduce Motion.
    private var page: AnyTransition { reduceMotion ? .opacity : AnyTransition(.blurReplace) }
}

// MARK: - Header

/// YBZ's navigation on glass: muted tabs, the selected one a brighter glass pill in white.
private struct TabBar: View {
    @EnvironmentObject private var model: IslandModel
    let namespace: Namespace.ID
    /// Show the selected tab's name (icons only when there's no room).
    var labels = true

    var body: some View {
        HStack(spacing: YBZ.Space.half) {
            ForEach(model.visibleTabs) { tab in
                TabButton(tab: tab, namespace: namespace, labels: labels)
            }
        }
        .padding(YBZ.Space.half)
        .liquidGlass(in: RoundedRectangle(cornerRadius: YBZ.Radius.control, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tabs")
    }
}

private struct TabButton: View {
    @EnvironmentObject private var model: IslandModel
    @StateObject private var hover = YBZHover()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let tab: IslandTab
    let namespace: Namespace.ID
    let labels: Bool

    var body: some View {
        let selected = model.tab == tab
        let shape = RoundedRectangle(cornerRadius: YBZ.Radius.tab, style: .continuous)
        Button {
            withAnimation(ybzMotion()) { model.tab = tab }
        } label: {
            HStack(spacing: YBZ.Space.s1) {
                Image(systemName: tab.symbol)
                if selected && labels {
                    Text(tab.label).fixedSize()
                }
            }
            .ybzText(.tab)
            .padding(.horizontal, selected && labels ? YBZ.Space.s2 : YBZ.Space.s1)
            .frame(minWidth: YBZ.Space.s6, minHeight: YBZ.Space.s6)
            .foregroundStyle(selected ? YBZ.Palette.textPrimary
                             : hover.isHovering ? YBZ.Palette.textSecondary : YBZ.Palette.iconInactive)
            .background {
                if selected {
                    shape.fill(YBZ.Glass.active)
                        .matchedGeometryEffect(id: "selection", in: namespace)
                } else if hover.isHovering {
                    shape.fill(YBZ.Glass.hover)
                }
            }
            .overlay(alignment: .topTrailing) { badge }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hovering in hover.isHovering = hovering }
        .animation(YBZ.Timing.reduced(YBZ.Timing.hover, reduceMotion), value: hover.isHovering)
        .help(tab.label)
        // Icons only when room is short: VoiceOver still says every tab's name.
        .accessibilityLabel(tab.label)
        .accessibilityValue(badgeDescription ?? "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// The badge's dot in words.
    private var badgeDescription: String? {
        guard tab == .agents, model.tab != .agents else { return nil }
        if model.sessions.contains(where: { $0.state == .waiting }) { return "An agent needs you" }
        if model.sessions.contains(where: { $0.state == .working }) { return "An agent is working" }
        return nil
    }

    /// A dot on Agents: white when one needs the person, a quieter grey while one works.
    @ViewBuilder private var badge: some View {
        if tab == .agents, model.tab != .agents {
            if model.sessions.contains(where: { $0.state == .waiting }) {
                Circle().fill(YBZ.Palette.textPrimary).frame(width: 6, height: 6)
                    .offset(x: -YBZ.Space.half, y: YBZ.Space.half)
            } else if model.sessions.contains(where: { $0.state == .working }) {
                Circle().fill(YBZ.Palette.textTertiary).frame(width: 6, height: 6)
                    .offset(x: -YBZ.Space.half, y: YBZ.Space.half)
            }
        }
    }
}

/// Privacy indicators, battery and the time, to the right of the notch.
private struct StatusStrip: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        // With five tabs beside a wide notch, room can run short: drop the percentage, never wrap.
        ViewThatFits(in: .horizontal) {
            strip(percent: true)
            strip(percent: false)
        }
    }

    private func strip(percent: Bool) -> some View {
        HStack(spacing: YBZ.Space.s2) {
            // Monochrome: the camera and the microphone say themselves with their symbols.
            if model.system.cameraOn {
                Image(systemName: "video.fill").foregroundStyle(YBZ.Palette.textPrimary)
                    .help("Camera in use").accessibilityLabel("Camera in use")
            }
            if !model.system.microphoneApps.isEmpty {
                Image(systemName: "mic.fill").foregroundStyle(YBZ.Palette.textPrimary)
                    .help("Microphone in use").accessibilityLabel("Microphone in use")
            }
            if let battery = model.system.battery {
                HStack(spacing: YBZ.Space.s1) {
                    if percent { Text("\(battery.percent)%") }
                    BatteryGlyph(percent: battery.percent, charging: battery.isCharging || battery.onPower)
                }
                .help("\(battery.percent)%")
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(battery.isCharging ? "Battery, charging" : battery.onPower ? "Battery, on power" : "Battery")
                .accessibilityValue("\(battery.percent)%")
            }
            TimelineView(.everyMinute) { context in
                Text(context.date, format: .dateTime.hour().minute())
            }
            Button { model.beginMovingIsland() } label: { Image(systemName: "pin") }
                .buttonStyle(IslandIconStyle())
                .help("Move the island: it follows the pointer; press ⌘ to place it")
                .accessibilityLabel("Move the island")
            Button { model.openSettings() } label: { Image(systemName: "gearshape") }
                .buttonStyle(IslandIconStyle())
                .help("Settings")
                .accessibilityLabel("Settings")
        }
        .lineLimit(1)
        .fixedSize()
        .ybzText(.caption, numbers: true)
        .foregroundStyle(YBZ.Palette.textSecondary)
    }
}

/// A battery drawn in greys: the outline muted, the charge white, a bolt on power.
struct BatteryGlyph: View {
    let percent: Int
    let charging: Bool
    var width: CGFloat = 22

    var body: some View {
        let height = width / 2
        // Its corners follow its size: it's a drawing of a battery, not a YBZ surface.
        HStack(spacing: 1) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: height * 0.3, style: .continuous)
                    .strokeBorder(YBZ.Palette.textMuted, lineWidth: YBZ.Size.hairline)
                RoundedRectangle(cornerRadius: height * 0.18, style: .continuous)
                    .fill(YBZ.Palette.textPrimary)
                    .frame(width: max(2, (width - 4) * CGFloat(min(percent, 100)) / 100))
                    .padding(YBZ.Space.half)
                if charging {
                    // Black on the white charge, with a black edge where it crosses the empty part.
                    Image(systemName: "bolt.fill")
                        .font(.system(size: height * 0.75, weight: .bold))
                        .foregroundStyle(YBZ.Palette.bgPage)
                        .shadow(color: YBZ.Palette.textPrimary, radius: 0.5)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(width: width, height: height)
            Capsule().fill(YBZ.Palette.textMuted).frame(width: 1.5, height: height * 0.4)
        }
    }
}

/// The only colour the open island keeps: the artwork's, as a faint tint over the glass on
/// Media. Every other page stays black, white and grey.
private struct AmbientGlow: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        if model.ambientGlow, model.tab == .media, let look = model.artwork(for: model.nowPlaying) {
            Rectangle()
                .fill(look.accent.opacity(YBZ.Glass.artworkTint))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .transition(.opacity)
        }
    }
}

// MARK: - Media

private struct MediaPage: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        if let track = model.nowPlaying {
            let accent = model.accent
            VStack(spacing: YBZ.Space.s3) {
                HStack(alignment: .top, spacing: YBZ.Space.s4) {
                    CoverArt(track: track).privacySensitive()
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .top, spacing: YBZ.Space.s3) {
                            VStack(alignment: .leading, spacing: YBZ.Space.s1) {
                                Text(track.title).ybzText(.title).lineLimit(1)
                                Text(subtitle(track)).ybzText(.body)
                                    .foregroundStyle(YBZ.Palette.textMuted).lineLimit(1)
                            }
                            .privacySensitive()
                            Spacer(minLength: 0)
                            Waveform(meter: model.levels, style: .large, color: YBZ.Palette.textPrimary, playing: track.isPlaying)
                                .opacity(track.isPlaying ? 1 : 0.45)
                                .padding(.top, YBZ.Space.half)
                        }
                        Spacer(minLength: YBZ.Space.s2)
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            ScrubBar(track: track, now: context.date)
                        }
                        Spacer(minLength: YBZ.Space.s1)
                        Controls(track: track, accent: accent)
                    }
                    .frame(height: CoverArt.size)
                }
                HStack(spacing: YBZ.Space.s3) {
                    PlayerSwitcher()
                    SingWithMeCard(sing: model.singWithMe, accent: accent,
                                   hidesDetails: model.hidesDetails) { model.toggleLyrics() }
                    Spacer(minLength: 0)
                    VolumeRow()
                }
                .frame(height: YBZ.Space.s8)
                QueueStrip()
            }
            .frame(maxHeight: .infinity, alignment: .top)
        } else {
            EmptyMedia()
        }
    }

    private func subtitle(_ track: NowPlaying) -> String {
        let parts = [track.artist, track.album].filter { !$0.isEmpty }
        return parts.isEmpty ? AppInfo.name(track.bundleIdentifier) ?? " " : parts.joined(separator: " — ")
    }
}

private struct CoverArt: View {
    @EnvironmentObject private var model: IslandModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.islandMorph) private var morph
    let track: NowPlaying

    static let size: CGFloat = 120

    var body: some View {
        Button { model.openPlayerApp() } label: {
            ZStack(alignment: .bottomTrailing) {
                Artwork(image: model.artwork(for: track)?.image, size: Self.size, corner: YBZ.Radius.card)
                    // Grows out of the closed island's cover as the island opens.
                    .islandCover(morph)
                    .overlay(RoundedRectangle(cornerRadius: YBZ.Radius.card, style: .continuous)
                        .strokeBorder(YBZ.Glass.hairline, lineWidth: YBZ.Size.hairline))
                    // Paused, the cover sinks back a little; under Reduce Motion it stays put.
                    .scaleEffect(track.isPlaying || reduceMotion ? 1 : 0.94)
                    .animation(YBZ.Timing.reduced(YBZ.Timing.layout, reduceMotion), value: track.isPlaying)
                if let icon = AppInfo.icon(track.bundleIdentifier) {
                    Image(nsImage: icon).resizable().frame(width: YBZ.Space.s8 - YBZ.Space.s1, height: YBZ.Space.s8 - YBZ.Space.s1)
                        .offset(x: YBZ.Space.s2, y: YBZ.Space.s2)
                }
            }
        }
        .buttonStyle(PressableStyle())
        .help("Open \(AppInfo.name(track.bundleIdentifier) ?? "the app")")
        .accessibilityLabel("Open \(AppInfo.name(track.bundleIdentifier) ?? "the app")")
    }
}

private struct ScrubBar: View {
    @EnvironmentObject private var model: IslandModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let track: NowPlaying
    let now: Date

    var body: some View {
        let duration = track.duration ?? 0
        let fraction = model.scrubbing ?? track.progress(at: now) ?? 0
        let position = model.scrubbing.map { $0 * duration } ?? track.position(at: now) ?? 0
        VStack(spacing: YBZ.Space.s1) {
            GeometryReader { proxy in
                // YBZ's progress bar, a step thicker while it's dragged.
                YBZProgressBar(value: fraction, height: model.scrubbing == nil ? YBZ.Size.progress : YBZ.Space.s2)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            guard duration > 0 else { return }
                            model.scrubbing = min(max(0, Double(drag.location.x / proxy.size.width)), 1)
                        }
                        .onEnded { drag in
                            guard duration > 0 else { return }
                            model.seek(to: min(max(0, Double(drag.location.x / proxy.size.width)), 1) * duration)
                            model.scrubbing = nil
                        })
                    .animation(YBZ.Timing.reduced(YBZ.Timing.hover, reduceMotion), value: model.scrubbing == nil)
            }
            .frame(height: YBZ.Space.s2)
            HStack {
                Text(Format.clock(position))
                Spacer()
                Text(duration > 0 ? "-" + Format.clock(max(0, duration - position)) : "Live")
            }
            .ybzText(.caption, numbers: true)
            .foregroundStyle(YBZ.Palette.textMuted)
        }
        // One slider for VoiceOver: where the track is, moved 15 seconds per swipe like the
        // buttons beside it. A live stream has nowhere to go.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Position")
        .accessibilityValue(duration > 0 ? "\(Spoken.duration(position)) of \(Spoken.duration(duration))" : "Live")
        .accessibilityAdjustableAction { direction in
            guard duration > 0 else { return }
            switch direction {
            case .increment: model.skip(by: 15)
            case .decrement: model.skip(by: -15)
            @unknown default: break
            }
        }
    }
}

private struct Controls: View {
    @EnvironmentObject private var model: IslandModel
    let track: NowPlaying
    let accent: Color

    var body: some View {
        HStack(spacing: 0) {
            control("gobackward.15", icon: YBZ.Size.iconButton, label: "Back 15 seconds") { model.skip(by: -15) }.help("Back 15 seconds")
            Spacer(minLength: 0)
            control("backward.fill", icon: YBZ.Size.iconMedium, label: "Previous track") { model.previousTrack() }
            Spacer(minLength: 0)
            Button { model.togglePlayPause() } label: {
                Image(systemName: track.isPlaying ? "pause.fill" : "play.fill")
                    .ybzIcon(YBZ.Size.iconMedium, weight: .semibold)
                    .foregroundStyle(YBZ.Palette.textPrimary)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: YBZ.Size.control, height: YBZ.Size.control)
                    .contentShape(Circle())
            }
            .buttonStyle(PressableStyle())
            // The artwork's colour may tint the glass, faintly; the symbol stays white.
            .liquidGlass(in: Circle(), tint: accent.opacity(YBZ.Glass.artworkTint), interactive: true)
            .accessibilityLabel(track.isPlaying ? "Pause" : "Play")
            Spacer(minLength: 0)
            control("forward.fill", icon: YBZ.Size.iconMedium, label: "Next track") { model.nextTrack() }
            Spacer(minLength: 0)
            control("goforward.15", icon: YBZ.Size.iconButton, label: "Forward 15 seconds") { model.skip(by: 15) }.help("Forward 15 seconds")
        }
        .padding(.horizontal, YBZ.Space.s1)
    }

    private func control(_ symbol: String, icon: CGFloat, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }
            .buttonStyle(IslandIconStyle(size: YBZ.Space.s8, icon: icon))
            .accessibilityLabel(label)
    }
}

/// Every player with something loaded (tap to switch), then installed players that are idle
/// (tap to open and play).
private struct PlayerSwitcher: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        HStack(spacing: YBZ.Space.s1) {
            ForEach(model.players, id: \.bundleIdentifier) { player in
                let selected = player.bundleIdentifier == model.nowPlaying?.bundleIdentifier
                Button {
                    withAnimation(ybzMotion()) { model.selectedPlayerID = player.bundleIdentifier }
                } label: {
                    chip(player.bundleIdentifier, named: selected, playing: player.isPlaying, selected: selected)
                }
                .buttonStyle(PressableStyle())
                .help(player.title)
                .accessibilityLabel(AppInfo.name(player.bundleIdentifier) ?? "Player")
                .accessibilityValue(player.isPlaying ? "Playing" : "Paused")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            ForEach(model.idlePlayers, id: \.self) { bundle in
                Button { model.launchPlayer(bundle) } label: {
                    chip(bundle, named: false, playing: false, selected: false).opacity(0.55)
                }
                .buttonStyle(PressableStyle())
                .help("Play in \(AppInfo.name(bundle) ?? "the app")")
                .accessibilityLabel("Play in \(AppInfo.name(bundle) ?? "the app")")
            }
        }
    }

    private func chip(_ bundle: String?, named: Bool, playing: Bool, selected: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: YBZ.Radius.tab, style: .continuous)
        return HStack(spacing: YBZ.Space.s1) {
            if let icon = AppInfo.icon(bundle) {
                Image(nsImage: icon).resizable().frame(width: YBZ.Size.iconButton, height: YBZ.Size.iconButton)
            }
            if named {
                Text(AppInfo.name(bundle) ?? "Player").ybzText(.caption).lineLimit(1)
                    .foregroundStyle(YBZ.Palette.textPrimary)
            }
            if playing {
                Image(systemName: "speaker.wave.2.fill").ybzText(.micro)
                    .foregroundStyle(YBZ.Palette.textSecondary)
            }
        }
        .padding(.horizontal, YBZ.Space.s2)
        .frame(height: YBZ.Space.s6)
        .background(selected ? YBZ.Glass.active : YBZ.Glass.hover, in: shape)
        .overlay(shape.strokeBorder(selected ? YBZ.Glass.inputEdge : YBZ.Glass.hairline, lineWidth: YBZ.Size.hairline))
        .contentShape(shape)
    }
}

/// Up Next from Music's playlist, or the tracks played earlier: tap one to play it.
private struct QueueStrip: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        let current = model.nowPlaying
        let queue = current?.bundleIdentifier.flatMap { model.upNext[$0] } ?? []
        let history = model.history.filter { $0.trackID != current?.trackID }
        if !queue.isEmpty || !history.isEmpty {
            VStack(alignment: .leading, spacing: YBZ.Space.s1) {
                // A micro-label: drawn in capitals, written (and spoken) in sentence case.
                Text(queue.isEmpty ? "Recently played" : "Up next")
                    .ybzText(.micro).foregroundStyle(YBZ.Palette.textMuted)
                    .accessibilityLabel(queue.isEmpty ? "Recently played" : "Up next")
                    .accessibilityAddTraits(.isHeader)
                ScrollView(.horizontal) {
                    HStack(spacing: YBZ.Space.s2) {
                        if let bundle = current?.bundleIdentifier, !queue.isEmpty {
                            ForEach(Array(queue.enumerated()), id: \.element.id) { index, item in
                                Button { model.play(item, in: bundle) } label: {
                                    TrackChip(title: item.title, artist: item.artist, image: nil, number: index + 1)
                                }
                                .buttonStyle(PressableStyle())
                                .accessibilityLabel(item.artist.isEmpty ? "Play \(item.title)" : "Play \(item.title) by \(item.artist)")
                            }
                        } else {
                            ForEach(history) { track in
                                Button { model.play(track) } label: {
                                    TrackChip(title: track.title, artist: track.artist, image: track.image, number: nil,
                                              badge: AppInfo.icon(track.bundleIdentifier))
                                }
                                .buttonStyle(PressableStyle())
                                .help("Play \(track.title) in \(AppInfo.name(track.bundleIdentifier) ?? "its app")")
                                .accessibilityLabel("Play \(track.title) in \(AppInfo.name(track.bundleIdentifier) ?? "its app")")
                            }
                        }
                    }
                }
                .scrollIndicators(.never)
            }
            .transition(.opacity)
        }
    }
}

private struct TrackChip: View {
    let title: String
    let artist: String
    let image: NSImage?
    let number: Int?
    var badge: NSImage? = nil

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: YBZ.Radius.control, style: .continuous)
        HStack(spacing: YBZ.Space.s2) {
            ZStack {
                if let image {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
                } else {
                    YBZ.Glass.active
                    Group {
                        if let number { Text("\(number)") } else { Image(systemName: "music.note") }
                    }
                    .ybzText(.caption, numbers: true)
                    .foregroundStyle(YBZ.Palette.textSecondary)
                }
            }
            .frame(width: YBZ.Space.s8, height: YBZ.Space.s8)
            .clipShape(RoundedRectangle(cornerRadius: YBZ.Radius.chip, style: .continuous))
            .overlay(alignment: .bottomTrailing) {
                if let badge {
                    Image(nsImage: badge).resizable().frame(width: YBZ.Space.s3, height: YBZ.Space.s3)
                        .offset(x: YBZ.Space.s1, y: YBZ.Space.s1)
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(title).ybzText(.caption).foregroundStyle(YBZ.Palette.textPrimary).lineLimit(1).privacySensitive()
                Text(artist).ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted).lineLimit(1).privacySensitive()
            }
            .frame(maxWidth: 112, alignment: .leading)
        }
        .padding(YBZ.Space.s1)
        .padding(.trailing, YBZ.Space.s2)
        .background(YBZ.Glass.hover, in: shape)
        .overlay(shape.strokeBorder(YBZ.Glass.hairline, lineWidth: YBZ.Size.hairline))
        .contentShape(shape)
    }
}

private struct VolumeRow: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        if let output = model.output {
            HStack(spacing: YBZ.Space.s2) {
                Button { model.volume.toggleMute() } label: {
                    Image(systemName: symbol(output)).contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(IslandIconStyle())
                .help(output.muted ? "Unmute" : "Mute")
                .accessibilityLabel(output.muted ? "Unmute" : "Mute")
                if output.canSetVolume {
                    CapsuleSlider(value: output.muted ? 0 : Double(output.volume), label: "Volume") { model.volume.setVolume(Float($0)) }
                        .frame(width: 120)
                }
                // The whole name when there's room ("MacBook Pro Speakers"); only a very long
                // one is shortened.
                OutputPicker(output: output)
                    .frame(maxWidth: 220, alignment: .leading)
                    .layoutPriority(1)
            }
        }
    }

    private func symbol(_ output: OutputVolume.State) -> String {
        if output.muted || output.volume == 0 { return "speaker.slash.fill" }
        return output.volume < 0.34 ? "speaker.wave.1.fill" : output.volume < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
    }

}

/// The output's name, which opens a menu of the other outputs (AirPods, speakers, a display)
/// to send the sound to. With only one output, it's a plain label.
private struct OutputPicker: View {
    @EnvironmentObject private var model: IslandModel
    let output: OutputVolume.State

    var body: some View {
        if output.choices.count > 1 {
            Menu {
                ForEach(output.choices) { choice in
                    Button { model.volume.select(choice.id) } label: {
                        Label(choice.name, systemImage: choice.id == output.uid ? "checkmark" : Self.symbol(choice))
                    }
                }
            } label: {
                label(chevron: true)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Choose where the sound plays")
            .accessibilityLabel("Sound output")
            .accessibilityValue(output.device)
        } else {
            label(chevron: false)
        }
    }

    private func label(chevron: Bool) -> some View {
        HStack(spacing: YBZ.Space.s1) {
            Image(systemName: Self.symbol(output))
            Text(output.device).lineLimit(1)
            if chevron { Image(systemName: "chevron.up.chevron.down") }
        }
        .ybzText(.caption)
        .foregroundStyle(YBZ.Palette.textMuted)
    }

    static func symbol(_ output: OutputVolume.State) -> String {
        if output.isBluetooth { return HeadphoneSymbol.name(for: output.device) }
        return output.isBuiltIn ? "laptopcomputer" : "hifispeaker.fill"
    }

    static func symbol(_ choice: AudioOutputChoice) -> String {
        switch choice.kind {
        case .builtIn: return "laptopcomputer"
        case .bluetooth: return HeadphoneSymbol.name(for: choice.name)
        case .display: return "display"
        case .airPlay: return "airplayaudio"
        case .wired, .virtual, .other: return "hifispeaker.fill"
        }
    }
}

/// YBZ's progress bar as a slider: a recessed track, a white fill. VoiceOver reads it as a
/// percentage and moves it 5% per swipe.
struct CapsuleSlider: View {
    let value: Double
    var tint: Color = YBZ.Palette.textPrimary
    var label = "Volume"
    let onChange: (Double) -> Void

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(YBZ.Glass.recessed)
                    .overlay(Capsule().strokeBorder(YBZ.Glass.hairline, lineWidth: YBZ.Size.hairline))
                Capsule().fill(tint)
                    .frame(width: max(YBZ.Size.progress, proxy.size.width * CGFloat(min(max(value, 0), 1))))
            }
            .frame(height: YBZ.Size.progress)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                onChange(min(max(0, Double(drag.location.x / proxy.size.width)), 1))
            })
        }
        .frame(height: YBZ.Space.s4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(Spoken.percent(value))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onChange(Spoken.stepped(value, up: true))
            case .decrement: onChange(Spoken.stepped(value, up: false))
            @unknown default: break
            }
        }
    }
}

private struct EmptyMedia: View {
    var body: some View {
        HStack(spacing: YBZ.Space.s4) {
            ZStack {
                RoundedRectangle(cornerRadius: YBZ.Radius.card, style: .continuous)
                    .fill(YBZ.Glass.hover)
                    .overlay(RoundedRectangle(cornerRadius: YBZ.Radius.card, style: .continuous)
                        .strokeBorder(YBZ.Glass.hairline, lineWidth: YBZ.Size.hairline))
                Image(systemName: "music.note").ybzText(.headline).foregroundStyle(YBZ.Palette.textGhost)
            }
            .frame(width: 112, height: 112)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: YBZ.Space.s2) {
                Text("Nothing playing").ybzText(.title)
                Text("Music, podcasts and videos from any app show up here, with controls.")
                    .ybzText(.body).foregroundStyle(YBZ.Palette.textMuted).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: YBZ.Space.s2) {
                    ForEach(["com.apple.Music", "com.spotify.client"], id: \.self) { bundle in
                        if let url = AppInfo.url(bundle) {
                            Button {
                                NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
                            } label: {
                                HStack(spacing: YBZ.Space.s2) {
                                    if let icon = AppInfo.icon(bundle) {
                                        Image(nsImage: icon).resizable().frame(width: YBZ.Size.iconButton, height: YBZ.Size.iconButton)
                                    }
                                    Text("Open \(AppInfo.name(bundle) ?? "")")
                                }
                            }
                            .buttonStyle(.ybzGhost)
                        }
                    }
                }
                .padding(.top, YBZ.Space.s1)
            }
            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity)
    }
}

// MARK: - Agents

private struct AgentsPage: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        HStack(alignment: .top, spacing: YBZ.Space.s3) {
            VStack(alignment: .leading, spacing: YBZ.Space.s2) {
                SessionsHeader()
                if model.sessions.isEmpty {
                    VStack(spacing: YBZ.Space.s2) {
                        HStack(spacing: -YBZ.Space.s2) {
                            AgentAvatar(kind: .claude, state: .idle, size: 36)
                            AgentAvatar(kind: .codex, state: .idle, size: 36)
                        }
                        Text("No agents running").ybzText(.title)
                        Text("Claude Code and Codex sessions show up here as they work.")
                            .ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted).multilineTextAlignment(.center)
                        // Claude's limits in percent need the status line: the way there.
                        if model.showClaude, model.agents.claudeLimits == nil {
                            Button { model.openSettings(.agents) } label: {
                                Label("Show Claude's limits in %", systemImage: "gauge.with.dots.needle.50percent")
                            }
                            .buttonStyle(.ybzGhost)
                            .help("Set up Claude Code's status line to pass its limits on, in Settings › AI Agents")
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        VStack(spacing: YBZ.Space.s2) {
                            ForEach(model.sessions.prefix(8)) { session in
                                AgentRow(session: session)
                            }
                        }
                    }
                    .scrollIndicators(.never)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            UsagePanel().frame(width: 216)
        }
    }
}

private struct SessionsHeader: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        let working = model.sessions.filter { $0.state == .working }.count
        let waiting = model.sessions.filter { $0.state == .waiting }.count
        HStack(spacing: YBZ.Space.s2) {
            Text("Sessions").ybzText(.label).foregroundStyle(YBZ.Palette.textMuted).accessibilityAddTraits(.isHeader)
            if working > 0 { Chip(text: "\(working) working", numbers: true) }
            if waiting > 0 { Chip(text: Spoken.plural(waiting, one: "1 needs you", other: "\(waiting) need you"), tone: .strong, numbers: true) }
            Spacer()
        }
    }
}

/// A small YBZ status chip. Quiet: muted text in a control edge. Strong (the person is needed,
/// the thing in use): white text on the active glass fill. Error: outlined in red, only for
/// something that has actually run out or failed.
struct Chip: View {
    enum Tone { case quiet, strong, error }

    let text: String
    var tone: Tone = .quiet
    /// Tabular figures, for a chip whose number updates in place.
    var numbers = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: YBZ.Radius.chip, style: .continuous)
        Text(text)
            .ybzText(.caption, numbers: numbers)
            .lineLimit(1)
            .foregroundStyle(tone == .strong ? YBZ.Palette.textPrimary : tone == .error ? YBZ.Palette.errorText : YBZ.Palette.textMuted)
            .padding(.horizontal, YBZ.Space.s2)
            .frame(height: YBZ.Space.s5)
            .background(tone == .strong ? YBZ.Glass.active : .clear, in: shape)
            .overlay(shape.strokeBorder(tone == .error ? YBZ.Palette.error : YBZ.Glass.inputEdge, lineWidth: YBZ.Size.hairline))
    }
}

/// The agent's mark on a glass square, in greys (YBZ has no brand colours), with a spinner
/// while it works, a white dot when it needs the person and a check when it's done.
struct AgentAvatar: View {
    let kind: AgentKind
    let state: AgentState
    var size: CGFloat = 32

    /// The agent's mark, for every place that draws it in grey.
    static func symbol(_ kind: AgentKind) -> String { kind == .claude ? "sparkle" : "terminal.fill" }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size >= 36 ? YBZ.Radius.control : YBZ.Radius.tab, style: .continuous)
        ZStack {
            shape.fill(YBZ.Glass.active)
                .overlay(shape.strokeBorder(YBZ.Glass.hairline, lineWidth: YBZ.Size.hairline))
            Image(systemName: Self.symbol(kind))
                .ybzIcon(size >= 36 ? YBZ.Size.iconMedium : YBZ.Size.iconSmall, weight: .semibold)
                .foregroundStyle(state == .idle ? YBZ.Palette.textSecondary : YBZ.Palette.textPrimary)
        }
        .frame(width: size, height: size)
        .overlay(alignment: .bottomTrailing) {
            if state == .working {
                ProgressView().controlSize(.mini).tint(YBZ.Palette.textPrimary)
                    .padding(1)
                    .background(Circle().fill(YBZ.Palette.bgPage))
                    .offset(x: YBZ.Space.s1, y: YBZ.Space.s1)
            } else if state == .waiting {
                Circle().fill(YBZ.Palette.textPrimary).frame(width: 9, height: 9)
                    .overlay(Circle().stroke(YBZ.Palette.bgPage, lineWidth: YBZ.Space.half))
                    .offset(x: YBZ.Space.half, y: YBZ.Space.half)
            } else if state == .done {
                Image(systemName: "checkmark.circle.fill").ybzText(.caption).foregroundStyle(YBZ.Palette.textSecondary)
                    .background(Circle().fill(YBZ.Palette.bgPage)).offset(x: YBZ.Space.s1, y: YBZ.Space.s1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(kind.displayName)
        .accessibilityValue(Self.spokenState(state))
    }

    static func spokenState(_ state: AgentState) -> String {
        switch state {
        case .working: return "Working"
        case .waiting: return "Needs you"
        case .done: return "Done"
        case .idle: return "Idle"
        }
    }
}

private struct AgentRow: View {
    @EnvironmentObject private var model: IslandModel
    let session: AgentSession

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: YBZ.Radius.control, style: .continuous)
        HStack(spacing: YBZ.Space.s3) {
            AgentAvatar(kind: session.kind, state: session.state)
            VStack(alignment: .leading, spacing: YBZ.Space.half) {
                Text(session.project).ybzText(.tab).lineLimit(1).privacySensitive()
                Text(session.title ?? session.kind.displayName).privacySensitive()
                    .ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted).lineLimit(1)
                if let request = session.request { RequestLine(request: request) }
            }
            Spacer(minLength: YBZ.Space.s2)
            StateChip(session: session)
            HStack(spacing: YBZ.Space.half) {
                if session.resumeCommand != nil {
                    rowButton(model.copiedSession == session.id ? "checkmark" : "doc.on.doc",
                              help: "Copy the command that resumes this session") { model.copyResumeCommand(session) }
                }
                if let host = session.host, let icon = AppInfo.icon(host.bundleIdentifier) {
                    Button { model.jump(to: session) } label: {
                        Image(nsImage: icon).resizable().frame(width: YBZ.Size.iconMedium, height: YBZ.Size.iconMedium)
                    }
                    .buttonStyle(IslandIconStyle(size: YBZ.Space.s6 + YBZ.Space.s1))
                    .help("Go to this session in \(AppInfo.name(host.bundleIdentifier) ?? "its app")")
                    .accessibilityLabel("Go to this session in \(AppInfo.name(host.bundleIdentifier) ?? "its app")")
                } else {
                    rowButton("folder", help: "Open the project folder") { model.openSession(session) }
                }
            }
        }
        .padding(.leading, YBZ.Space.s2)
        .padding(.trailing, YBZ.Space.s1)
        .padding(.vertical, YBZ.Space.s2)
        // A session at rest sits back: only its edge; one at work or waiting gets the hover fill.
        .background(session.state == .idle ? Color.clear : YBZ.Glass.hover, in: shape)
        .overlay(shape.strokeBorder(YBZ.Glass.hairline, lineWidth: YBZ.Size.hairline))
        .contentShape(shape)
        .onTapGesture { model.jump(to: session) }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Go to session") { model.jump(to: session) }
    }

    private func rowButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(IslandIconStyle(size: YBZ.Space.s6 + YBZ.Space.s1))
        .help(help)
        .accessibilityLabel(help)
    }
}

/// What the agent waits on the person for: the command it wants to run, the file it wants to
/// change, or its question, so "Needs you" can be answered without going to look first. It's
/// cut to two lines (the summary is already one short line, `AgentRequest.maxLength`) and
/// blurs while the screen is shared: commands and questions can say a lot about the work.
private struct RequestLine: View {
    let request: AgentRequest

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: YBZ.Space.s1) {
            Image(systemName: request.symbol)
            Text(request.text).privacySensitive()
                .lineLimit(2)
                .truncationMode(.tail)
                .fixedSize(horizontal: false, vertical: true)
        }
        // White, above the muted title: it's what the person has to answer.
        .ybzText(.caption)
        .foregroundStyle(YBZ.Palette.textPrimary)
        .padding(.top, YBZ.Space.half)
    }
}

private struct StateChip: View {
    let session: AgentSession

    var body: some View {
        switch session.state {
        case .working:
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let since = context.date.timeIntervalSince(session.workingSince ?? session.lastActivity)
                Chip(text: Format.span(since), numbers: true)
                    .accessibilityLabel("Working for \(Spoken.duration(since))")
            }
        case .waiting:
            Chip(text: "Needs you", tone: .strong)
        case .done where session.request?.kind == .question:
            // The turn ended on a question: it's the person's move, not finished work.
            Chip(text: "Asks you", tone: .strong)
        case .done:
            Chip(text: "Done")
        case .idle:
            TimelineView(.periodic(from: .now, by: 30)) { context in
                let since = context.date.timeIntervalSince(session.lastActivity)
                Text(Format.span(since) + " ago")
                    .ybzText(.caption, numbers: true)
                    .foregroundStyle(YBZ.Palette.textMuted)
                    .accessibilityLabel("Last active \(Spoken.duration(since)) ago")
            }
        }
    }
}

/// Which side of the usage panel is up. Kept for the session only: limits come back first
/// after a relaunch, since they're what most people look for.
private final class UsagePaneChoice: ObservableObject {
    static let shared = UsagePaneChoice()
    @Published var showsCost = false
}

/// Limits as rings (Claude Code on top, Codex below), or turned over: estimated cost and the
/// last 30 days. The window never resizes, so both sides share the same box and scroll.
private struct UsagePanel: View {
    @EnvironmentObject private var model: IslandModel
    @ObservedObject private var pane = UsagePaneChoice.shared

    var body: some View {
        VStack(alignment: .leading, spacing: YBZ.Space.s2) {
            if !model.showClaude && !model.showCodex {
                UsageOff()
            } else {
                ScrollView {
                    Group {
                        if pane.showsCost {
                            CostPane()
                        } else {
                            VStack(alignment: .leading, spacing: YBZ.Space.s3) {
                                if model.showClaude { ClaudeUsage() }
                                if model.showClaude && model.showCodex { YBZDivider() }
                                if model.showCodex { CodexUsage() }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
                }
                .scrollIndicators(.never)
                UsageFlip(showsCost: pane.showsCost) {
                    withAnimation(ybzMotion(YBZ.Timing.focus)) { pane.showsCost.toggle() }
                }
            }
        }
        .padding(YBZ.Space.s3)
        .frame(maxHeight: .infinity, alignment: .top)
        // A grouping inside the island's glass: a flat inset, not a second layer of glass.
        .ybzInset(radius: YBZ.Radius.card)
    }
}

private struct ProviderTitle: View {
    let kind: AgentKind
    let detail: String?
    /// When the account in use runs out at this pace, before its limit resets.
    var runsOut: Date? = nil

    var body: some View {
        HStack(spacing: YBZ.Space.s2) {
            Image(systemName: AgentAvatar.symbol(kind)).ybzText(.caption).foregroundStyle(YBZ.Palette.textSecondary)
                .accessibilityHidden(true)
            Text(kind.displayName).ybzText(.tab).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if let runsOut {
                // A forecast, not an error: white beside the muted detail, never red.
                Text("Runs out \(TaskTime.short(runsOut))").ybzText(.caption, numbers: true)
                    .foregroundStyle(YBZ.Palette.textPrimary)
                    .lineLimit(1).fixedSize().help("At this pace, its limit runs out before it resets")
            }
            if let detail {
                Text(detail).ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted).lineLimit(1).privacySensitive()
            }
        }
    }
}

private struct ClaudeUsage: View {
    @EnvironmentObject private var model: IslandModel

    /// The limits of the account in use. Once LiveIsland knows several accounts, only numbers
    /// filed under the active one count: right after a switch the status line still shows the
    /// previous account's until Claude answers on the new one. 5 hours only when the account
    /// has that limit; models' own weeks come from claude-swap.
    private var activeWindows: [RateLimitWindow]? {
        if model.accounts.count > 1 {
            let windows = model.accountsState.active?.windows ?? []
            return windows.isEmpty ? nil : windows
        }
        return model.agents.claudeLimits.map { $0.windows + (model.accountsState.active?.models ?? []) }
    }

    /// Which account, when there's more than one; else today's tokens.
    private func detail(_ usage: UsageSummary?) -> String? {
        if model.accounts.count > 1, let active = model.accountsState.active {
            return active.identity.email.components(separatedBy: "@").first
        }
        return usage.map { "Today \(Format.tokens($0.todayTokens))" }
    }

    var body: some View {
        let usage = model.agents.usage
        VStack(alignment: .leading, spacing: YBZ.Space.s2) {
            ProviderTitle(kind: .claude, detail: detail(usage), runsOut: model.limitForecast(.claude))
            if let windows = activeWindows {
                RingGauges(windows: windows)
            } else if let limit = model.agents.claudeLimit {
                // A limit that has actually run out: YBZ's one use of red.
                HStack(spacing: YBZ.Space.s3) {
                    Ring(fraction: 1, color: YBZ.Palette.error, size: YBZ.Size.control) {
                        Image(systemName: "hand.raised.fill").ybzText(.body).foregroundStyle(YBZ.Palette.errorText)
                    }
                    VStack(alignment: .leading, spacing: YBZ.Space.half) {
                        Text("\(limit.windowLabel) limit reached").ybzText(.caption).foregroundStyle(YBZ.Palette.errorText)
                        Text("Resets \(Format.until(limit.resetsAt))").ybzText(.caption, numbers: true).foregroundStyle(YBZ.Palette.textMuted)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(limit.windowLabel) limit reached")
                .accessibilityValue("100% used, resets in \(Spoken.duration(limit.resetsAt.timeIntervalSinceNow))")
            } else if let usage {
                HStack(spacing: YBZ.Space.s3) {
                    let fraction = usage.windowStart.map { min(1, Date().timeIntervalSince($0) / (5 * 3600)) } ?? 0
                    Ring(fraction: fraction, color: YBZ.Palette.textPrimary, size: YBZ.Size.control) {
                        Text(Format.tokens(usage.windowTokens)).ybzText(.micro, numbers: true).minimumScaleFactor(0.6)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Tokens this window")
                    .accessibilityValue("\(Format.tokens(usage.windowTokens)), \(Spoken.percent(fraction)) of the 5 hours gone")
                    VStack(alignment: .leading, spacing: YBZ.Space.half) {
                        Text(usage.windowStart == nil ? "No use in 5 hours" : "Tokens this window").ybzText(.caption)
                        Text(usage.windowEnd.map { "Window ends \(Format.until($0))" } ?? "\(usage.todayRequests) replies today")
                            .ybzText(.caption, numbers: true).foregroundStyle(YBZ.Palette.textMuted)
                        Button { model.openSettings(.agents) } label: {
                            Text("Show limits in %").ybzText(.caption).foregroundStyle(YBZ.Palette.textPrimary).underline()
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
            } else {
                HStack(spacing: YBZ.Space.s2) {
                    ProgressView().controlSize(.small)
                    Text("Counting…").ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted)
                }
            }
        }
    }
}

private struct CodexUsage: View {
    @EnvironmentObject private var model: IslandModel

    /// With several Codex accounts, only numbers filed under the one in use.
    private var activeWindows: [RateLimitWindow]? {
        if model.codexAccounts.count > 1 {
            let windows = model.accountsState.activeCodex?.windows ?? []
            return windows.isEmpty ? nil : windows
        }
        guard let windows = model.agents.codexLimits?.windows, !windows.isEmpty else { return nil }
        return windows
    }

    var body: some View {
        VStack(alignment: .leading, spacing: YBZ.Space.s2) {
            ProviderTitle(kind: .codex, detail: model.codexAccounts.count > 1
                          ? model.accountsState.activeCodex?.identity.email.components(separatedBy: "@").first : nil,
                          runsOut: model.limitForecast(.codex))
            if let windows = activeWindows {
                RingGauges(windows: windows)
            } else {
                VStack(alignment: .leading, spacing: YBZ.Space.half) {
                    Text("No recent sessions").ybzText(.caption).foregroundStyle(YBZ.Palette.textSecondary)
                    Text("Run codex in a terminal: its limits show here after its first reply.")
                        .ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// Both agents are turned off: say where to turn them on instead of showing an empty box.
private struct UsageOff: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        VStack(spacing: YBZ.Space.s2) {
            Image(systemName: "gauge.with.dots.needle.33percent").ybzIcon(YBZ.Size.iconMedium).foregroundStyle(YBZ.Palette.textGhost)
            Text("Limits are off").ybzText(.tab)
            Text("Turn on Claude Code or Codex to see their limits and cost here.")
                .ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button { model.openSettings(.agents) } label: {
                Text("Open AI Agents Settings")
            }
            .buttonStyle(.ybzGhost)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The panel's last line: today's total, which turns the panel over to cost and history.
private struct UsageFlip: View {
    @EnvironmentObject private var model: IslandModel
    let showsCost: Bool
    let flip: () -> Void

    private var today: String? {
        if model.showClaude, let usage = model.agents.usage {
            return "\(Format.cost(usage.todayCost)) today"
        }
        if model.showCodex, let tokens = model.agents.codexTodayTokens {
            return "\(Format.tokens(tokens)) tokens today"
        }
        return nil
    }

    var body: some View {
        Button(action: flip) {
            HStack(spacing: YBZ.Space.s1) {
                if showsCost {
                    Image(systemName: "chevron.left")
                    Text("Limits")
                    Spacer(minLength: 0)
                } else {
                    Text(today ?? "Cost and history")
                    Spacer(minLength: 0)
                    Text("History")
                    Image(systemName: "chevron.right")
                }
            }
            .ybzText(.caption, numbers: true)
            .foregroundStyle(YBZ.Palette.textSecondary)
            .frame(height: YBZ.Space.s4)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .help(showsCost ? "Show the usage limits" : "Show estimated cost and the last 30 days")
        .accessibilityLabel(showsCost ? "Show the usage limits" : "Show estimated cost and history")
        .accessibilityValue(showsCost ? "" : today ?? "")
    }
}

/// Estimated cost and token use: today, this window, the last 30 days and where they went.
private struct CostPane: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        VStack(alignment: .leading, spacing: YBZ.Space.s3) {
            if model.showClaude { ClaudeCost() }
            if model.showClaude && model.showCodex { YBZDivider() }
            if model.showCodex { CodexCost() }
        }
    }
}

private struct ClaudeCost: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        VStack(alignment: .leading, spacing: YBZ.Space.s2) {
            ProviderTitle(kind: .claude, detail: "Estimated")
                .help("What the same use would cost at API list prices. A subscription isn't billed per token.")
            if let usage = model.agents.usage {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(Format.cost(usage.todayCost)).ybzText(.title, numbers: true)
                        Text("today · \(usage.todayRequests) replies").ybzText(.caption, numbers: true).foregroundStyle(YBZ.Palette.textMuted)
                    }
                    Spacer(minLength: YBZ.Space.s1)
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(usage.windowStart == nil ? "–" : Format.cost(usage.windowCost))
                            .ybzText(.value, numbers: true)
                        Text("this window").ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted)
                    }
                }
                TokenKinds(counts: usage.today)
                let report = UsageReport(history: model.agents.usageHistory)
                HistoryLine(title: "30 days", total: report.trendIsCost ? Format.cost(report.cost) : "\(Format.tokens(report.tokens)) tokens",
                            levels: report.trend, empty: report.isEmpty)
                if !report.isEmpty {
                    Breakdown(title: "Models", slices: report.models, byCost: report.trendIsCost)
                    Breakdown(title: "Projects", slices: report.projects, byCost: report.trendIsCost).privacySensitive()
                }
            } else {
                HStack(spacing: YBZ.Space.s2) {
                    ProgressView().controlSize(.small)
                    Text("Counting…").ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted)
                }
            }
        }
    }
}

private struct CodexCost: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        let history = model.agents.codexHistory
        let total = history.reduce(0) { $0 + $1.tokens }
        VStack(alignment: .leading, spacing: YBZ.Space.s2) {
            ProviderTitle(kind: .codex, detail: "Tokens")
            if let today = model.agents.codexTodayTokens {
                VStack(alignment: .leading, spacing: 0) {
                    Text(Format.tokens(today)).ybzText(.title, numbers: true)
                    Text("tokens today").ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted)
                }
                HistoryLine(title: "30 days", total: "\(Format.tokens(total)) tokens", levels: UsageReport.levels(codex: history),
                            empty: total == 0)
            } else {
                Text("No recent sessions").ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted)
            }
        }
    }
}

/// Today's tokens by kind: cache reads are usually most of them but cost the least, so a
/// single sum would say little. One kind per line: YBZ's sizes need the panel's whole width.
private struct TokenKinds: View {
    let counts: TokenCounts

    var body: some View {
        let kinds = [("In", counts.input), ("Out", counts.output), ("Cache write", counts.cacheWrite), ("Cache read", counts.cacheRead)]
        VStack(alignment: .leading, spacing: YBZ.Space.half) {
            ForEach(kinds, id: \.0) { kind in
                HStack(spacing: YBZ.Space.s1) {
                    Text(kind.0).ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted)
                    Spacer(minLength: YBZ.Space.half)
                    Text(Format.tokens(kind.1)).ybzText(.caption, numbers: true)
                }
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

/// "30 days  $84" over a day-by-day bar sparkline.
private struct HistoryLine: View {
    let title: String
    let total: String
    let levels: [Double]
    let empty: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: YBZ.Space.s1) {
            HStack {
                Text(title).ybzText(.micro).foregroundStyle(YBZ.Palette.textMuted)
                Spacer(minLength: YBZ.Space.s1)
                Text(total).ybzText(.caption, numbers: true)
            }
            if empty {
                // Old transcripts are never read in full, so history starts when LiveIsland does.
                Text("History builds up from the day LiveIsland started counting.")
                    .ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted).fixedSize(horizontal: false, vertical: true)
            } else {
                Sparkline(levels: levels).frame(height: YBZ.Space.s6)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title): \(total)")
    }
}

/// A bar per day, today white, the days before grey. Plain shapes, drawn once per change:
/// nothing moves.
private struct Sparkline: View {
    let levels: [Double]

    var body: some View {
        ZStack(alignment: .bottom) {
            Rectangle().fill(YBZ.Glass.hairline).frame(height: YBZ.Size.hairline)
            DayBars(levels: levels, only: nil).fill(YBZ.Palette.textMuted)
            DayBars(levels: levels, only: levels.count - 1).fill(YBZ.Palette.textPrimary)
        }
    }
}

/// The bars as one path: a day with any use is at least 1.5 points tall, so it shows.
private struct DayBars: Shape {
    let levels: [Double]
    /// Only this day's bar (today, drawn on top), or every bar but the last when nil.
    let only: Int?

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard !levels.isEmpty else { return path }
        let slot = rect.width / CGFloat(levels.count)
        let gap = min(1.5, slot * 0.3)
        for (index, level) in levels.enumerated() where level > 0 {
            if let only { guard index == only else { continue } } else if index == levels.count - 1 { continue }
            let height = max(1.5, rect.height * CGFloat(min(level, 1)))
            let bar = CGRect(x: rect.minX + CGFloat(index) * slot, y: rect.maxY - height, width: max(0.5, slot - gap), height: height)
            path.addRoundedRect(in: bar, cornerSize: CGSize(width: 0.75, height: 0.75))
        }
        return path
    }
}

/// Where the last 30 days went: a line per model or project, with its share as a thin bar.
private struct Breakdown: View {
    let title: String
    let slices: [UsageReport.Slice]
    let byCost: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: YBZ.Space.s1) {
            Text(title).ybzText(.micro).foregroundStyle(YBZ.Palette.textMuted)
            ForEach(slices) { slice in
                VStack(alignment: .leading, spacing: YBZ.Space.half) {
                    HStack(spacing: YBZ.Space.s1) {
                        Text(slice.name).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: YBZ.Space.s1)
                        Text(byCost ? Format.cost(slice.cost) : Format.tokens(slice.tokens))
                    }
                    .ybzText(.caption, numbers: true)
                    ShareBar(share: slice.share, color: slice.name == "Other" ? YBZ.Palette.textMuted : YBZ.Palette.textPrimary)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// A thin recessed track filled to `share`, as a shape so it needs no layout pass of its own.
private struct ShareBar: View {
    let share: Double
    let color: Color

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(YBZ.Glass.recessed)
            Capsule().fill(color).scaleEffect(x: CGFloat(min(max(share, 0.01), 1)), y: 1, anchor: .leading)
        }
        .frame(height: YBZ.Space.s1)
    }
}

/// Two rings to a row: the panel is too narrow for a third (5 hours, the week and a model's week).
private struct RingGauges: View {
    let windows: [RateLimitWindow]

    var body: some View {
        VStack(alignment: .leading, spacing: YBZ.Space.s2) {
            ForEach(Array(stride(from: 0, to: windows.count, by: 2)), id: \.self) { start in
                HStack(spacing: 0) {
                    ForEach(windows[start..<min(start + 2, windows.count)]) { window in
                        RingGauge(window: window).frame(maxWidth: .infinity)
                    }
                    // A lone ring keeps its column instead of taking the row's middle.
                    if windows.count - start == 1, windows.count > 1 { Color.clear.frame(maxWidth: .infinity, maxHeight: 0) }
                }
            }
        }
    }
}

private struct RingGauge: View {
    let window: RateLimitWindow

    var body: some View {
        let used = min(max(window.usedPercent, 0), 100)
        // White as it fills, however full: red only once the limit has actually run out.
        let exhausted = used >= 100
        HStack(spacing: YBZ.Space.s2) {
            Ring(fraction: used / 100, color: exhausted ? YBZ.Palette.error : YBZ.Palette.textPrimary, size: 36) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text("\(Int(used.rounded()))").ybzText(.caption, numbers: true)
                    Text("%").ybzText(.micro)
                }
                .foregroundStyle(exhausted ? YBZ.Palette.errorText : YBZ.Palette.textPrimary)
                .minimumScaleFactor(0.8)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(window.model == nil && window.windowMinutes != 300 ? window.label : window.shortLabel)
                    .ybzText(.caption).lineLimit(1).minimumScaleFactor(0.8)
                Text(window.resetsAt.map { Format.until($0) } ?? "Fresh").ybzText(.caption, numbers: true)
                    .foregroundStyle(YBZ.Palette.textMuted)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        // The ring, its number and the reset as one gauge: "Week limit, 42% used, resets in 3 days".
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(window.model == nil && window.windowMinutes != 300 ? window.label : window.shortLabel) limit")
        .accessibilityValue("\(Int(used.rounded()))% used"
                            + (window.resetsAt.map { ", resets in \(Spoken.duration($0.timeIntervalSinceNow))" } ?? ""))
    }
}

/// A round YBZ progress: a glass track, one solid stroke, no gradient or glow.
struct Ring<Label: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let fraction: Double
    let color: Color
    var size: CGFloat = YBZ.Size.control
    var lineWidth: CGFloat = YBZ.Space.s1
    @ViewBuilder var label: Label

    var body: some View {
        ZStack {
            Circle().stroke(YBZ.Glass.active, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(min(max(fraction, 0), 1)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            label
        }
        .frame(width: size, height: size)
        .animation(YBZ.Timing.reduced(YBZ.Timing.layout, reduceMotion), value: fraction)
    }
}

// MARK: - Activity

private struct ActivityPage: View {
    var body: some View {
        Grid(horizontalSpacing: YBZ.Space.s2, verticalSpacing: YBZ.Space.s2) {
            GridRow {
                TimerTile()
                CalendarTile()
                BatteryTile()
            }
            GridRow {
                HeadphonesTile()
                MicrophoneTile()
                CameraTile()
            }
        }
    }
}

/// A symbol on a glass square, in white: YBZ is monochrome, so `tint` is kept for its callers
/// but not drawn.
struct IconBadge: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 20

    var body: some View {
        let radius = size >= 36 ? YBZ.Radius.control : size >= 24 ? YBZ.Radius.tab : YBZ.Radius.chip
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape.fill(YBZ.Glass.active)
            .overlay(shape.strokeBorder(YBZ.Glass.hairline, lineWidth: YBZ.Size.hairline))
            .overlay(Image(systemName: symbol).ybzIcon(iconSize, weight: .semibold).foregroundStyle(YBZ.Palette.textPrimary))
            .frame(width: size, height: size)
    }

    /// YBZ's icon sizes, the largest that leaves the square a margin.
    private var iconSize: CGFloat {
        size >= 36 ? YBZ.Size.iconMedium : size >= 24 ? YBZ.Size.iconSmall : YBZ.TextRole.caption.size
    }
}

private struct Tile<Accessory: View, Content: View>: View {
    let symbol: String
    let title: String
    @ViewBuilder var accessory: Accessory
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: YBZ.Space.s2) {
            HStack(spacing: YBZ.Space.s2) {
                IconBadge(symbol: symbol, tint: YBZ.Palette.textPrimary)
                Text(title).ybzText(.label).foregroundStyle(YBZ.Palette.textMuted).lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                accessory
            }
            content
            Spacer(minLength: 0)
        }
        .padding(YBZ.Space.s3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .ybzInset(radius: YBZ.Radius.card)
    }
}

extension Tile where Accessory == EmptyView {
    init(symbol: String, title: String, @ViewBuilder content: () -> Content) {
        self.init(symbol: symbol, title: title, accessory: { EmptyView() }, content: content)
    }
}

private struct TimerTile: View {
    @EnvironmentObject private var model: IslandModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var dial = TimerDial.shared

    var body: some View {
        Tile(symbol: "timer", title: "Timer") {
            if model.timer != nil {
                HStack(spacing: YBZ.Space.s1) {
                    small(model.timer?.isPaused == true ? "play.fill" : "pause.fill",
                          label: model.timer?.isPaused == true ? "Resume timer" : "Pause timer") { model.toggleTimerPause() }
                    small("xmark", label: "Cancel timer") { model.cancelTimer() }
                }
            } else if dial.minutes != nil {
                small("xmark", label: "Back to the presets") { dial.clear() }
            }
        } content: {
            if let timer = model.timer {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    HStack(spacing: YBZ.Space.s3) {
                        Ring(fraction: 1 - timer.progress(at: context.date), color: YBZ.Palette.textPrimary, size: YBZ.Size.control) {
                            Image(systemName: timer.isPaused ? "pause.fill" : "hourglass").ybzText(.caption)
                                .foregroundStyle(YBZ.Palette.textSecondary)
                        }
                        Text(Format.clock(timer.remaining(at: context.date)))
                            .ybzText(.heading, numbers: true)
                            .minimumScaleFactor(0.7)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(timer.isPaused ? "Timer, paused" : "Timer")
                    .accessibilityValue("\(Spoken.duration(timer.remaining(at: context.date))) left")
                }
            } else if model.timerFinished {
                Button { model.dismissTimerAlert() } label: {
                    Label("Time's up", systemImage: "bell.fill").ybzText(.title)
                        .foregroundStyle(YBZ.Palette.textPrimary)
                }
                .buttonStyle(PressableStyle())
            } else if let minutes = dial.minutes {
                VStack(alignment: .leading, spacing: YBZ.Space.s1) {
                    Text(TimerLength.label(minutes))
                        .ybzText(.title, numbers: true)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .contentTransition(.numericText(value: minutes))
                        .animation(YBZ.Timing.reduced(YBZ.Timing.focus, reduceMotion), value: minutes)
                    // The tile's one primary action.
                    Button {
                        model.startTimer(minutes: minutes)
                        dial.clear()
                    } label: {
                        Label("Start", systemImage: "play.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.ybzPrimary)
                }
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: YBZ.Space.s1), GridItem(.flexible(), spacing: YBZ.Space.s1)],
                          spacing: YBZ.Space.s1) {
                    ForEach([1.0, 5, 10, 25], id: \.self) { minutes in
                        Button { model.startTimer(minutes: minutes) } label: {
                            Text("\(Int(minutes)) min").monospacedDigit().frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.ybzGhost)
                        .accessibilityLabel("Start a \(Spoken.count(Int(minutes), "minute", "minutes")) timer")
                    }
                }
            }
        }
        // Scrolling picks any length without typing, so the island never needs the keyboard.
        // Only while no timer runs: a stray scroll shouldn't change one counting down.
        .background(ScrollCatcher(isActive: model.timer == nil && !model.timerFinished) { delta, precise in
            dial.scroll(delta, precise: precise)
        })
        .help(model.timer == nil ? "Scroll to pick any length" : "")
        .onDisappear { dial.clear() }
    }

    private func small(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }
            .buttonStyle(IslandIconStyle())
            .help(label)
            .accessibilityLabel(label)
    }
}

/// The length being picked by scrolling over the timer tile. Lives outside the view, since
/// SwiftUI's @State needs Xcode's plugins; nil shows the presets.
@MainActor
private final class TimerDial: ObservableObject {
    static let shared = TimerDial()
    @Published private(set) var minutes: Double?
    private var steps = ScrollSteps()

    func scroll(_ delta: Double, precise: Bool) {
        let count = steps.add(delta, precise: precise)
        guard count != 0 else { return }
        let next = TimerLength.step(minutes ?? TimerLength.initial, by: count)
        guard next != minutes else { return }
        minutes = next
        // A light tick per step on a Force Touch trackpad, like a picker wheel.
        if precise { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
    }

    func clear() {
        if minutes != nil { minutes = nil }
        steps.reset()
    }
}

/// Hands scroll-wheel events over its own bounds to `onScroll`, signed so that fingers or the
/// wheel moving up mean "more" (natural scrolling is flipped back). It listens with a local
/// monitor only while it's on screen and active, so idle costs nothing, and it never takes
/// clicks from the buttons above it.
private struct ScrollCatcher: NSViewRepresentable {
    var isActive: Bool
    var onScroll: (Double, Bool) -> Void

    func makeNSView(context: Context) -> CatcherView {
        let view = CatcherView()
        view.onScroll = onScroll
        view.isActive = isActive
        return view
    }

    func updateNSView(_ view: CatcherView, context: Context) {
        view.onScroll = onScroll
        view.isActive = isActive
    }

    final class CatcherView: NSView {
        var isActive = false { didSet { if isActive != oldValue { updateMonitor() } } }
        var onScroll: ((Double, Bool) -> Void)?
        private var monitor: Any?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            updateMonitor()
        }

        private func updateMonitor() {
            let wanted = isActive && window != nil
            if wanted, monitor == nil {
                monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                    guard let self, self.handle(event) else { return event }
                    return nil
                }
            } else if !wanted, let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }

        /// True when the scroll was over this view, and so is used up here.
        private func handle(_ event: NSEvent) -> Bool {
            guard let window, event.window === window,
                  bounds.contains(convert(event.locationInWindow, from: nil)) else { return false }
            // Momentum after the fingers lift would keep counting after the person stopped.
            guard event.momentumPhase.isEmpty else { return true }
            let vertical = abs(event.scrollingDeltaY) >= abs(event.scrollingDeltaX)
            let delta = vertical ? event.scrollingDeltaY : -event.scrollingDeltaX
            onScroll?(Double(event.isDirectionInvertedFromDevice ? -delta : delta), event.hasPreciseScrollingDeltas)
            return true
        }

        deinit {
            if let monitor { NSEvent.removeMonitor(monitor) }
        }
    }
}

private struct CalendarTile: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        Tile(symbol: "calendar", title: Date().formatted(.dateTime.weekday(.wide).day())) {
            let upcoming = Array(model.events.prefix(2))
            if upcoming.isEmpty {
                Text("No more events").ybzText(.title)
                Text("Enjoy the free time").ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted)
            } else {
                VStack(alignment: .leading, spacing: YBZ.Space.s2) {
                    ForEach(upcoming) { event in
                        HStack(spacing: YBZ.Space.s2) {
                            // Every calendar in one grey: YBZ is monochrome.
                            Capsule().fill(YBZ.Palette.textMuted).frame(width: YBZ.Space.half)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(event.title).ybzText(.tab).lineLimit(1).privacySensitive()
                                TimelineView(.everyMinute) { context in
                                    Text(event.start > context.date
                                         ? "\(event.start.formatted(date: .omitted, time: .shortened)) · \(Format.until(event.start, from: context.date))"
                                         : "Now · until \(event.end.formatted(date: .omitted, time: .shortened))")
                                }
                                .ybzText(.caption, numbers: true).foregroundStyle(YBZ.Palette.textMuted).lineLimit(1)
                            }
                            Spacer(minLength: 0)
                            JoinButton(event: event)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

/// Join, from shortly before a call starts until it ends: earlier, the tile stays calm. A
/// compact primary: white on black, the tile's one call to action.
private struct JoinButton: View {
    @EnvironmentObject private var model: IslandModel
    let event: CalendarProvider.Event

    var body: some View {
        let now = Date()
        if let link = model.meetingLink(for: event), event.end > now, event.start.timeIntervalSince(now) < ClockTicks.eventLead {
            Button { model.joinMeeting(link.url) } label: {
                Text("Join").ybzText(.caption)
                    .padding(.horizontal, YBZ.Space.s2).frame(height: YBZ.Space.s5)
                    .background(YBZ.Palette.actionBackground, in: RoundedRectangle(cornerRadius: YBZ.Radius.chip, style: .continuous))
                    .foregroundStyle(YBZ.Palette.actionText)
                    .contentShape(RoundedRectangle(cornerRadius: YBZ.Radius.chip, style: .continuous))
            }
            .buttonStyle(PressableStyle())
            .help("Join on \(link.service.name)")
            .accessibilityLabel("Join on \(link.service.name)")
        }
    }
}

private struct BatteryTile: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        let battery = model.system.battery
        Tile(symbol: "bolt.fill", title: "Battery") {
            if let battery {
                HStack(alignment: .center, spacing: YBZ.Space.s3) {
                    Text("\(battery.percent)%").ybzText(.heading, numbers: true)
                    BatteryGlyph(percent: battery.percent, charging: battery.isCharging || battery.onPower, width: 36)
                        .accessibilityHidden(true)
                }
                Text(detail(battery)).ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted).lineLimit(1)
            } else {
                Text("Desktop power").ybzText(.title)
            }
        }
    }

    private func detail(_ battery: SystemMonitor.Battery) -> String {
        let time = battery.minutesRemaining.map { Format.span(TimeInterval($0 * 60)) }
        if battery.isCharging { return time.map { "Charging · full in \($0)" } ?? "Charging" }
        if battery.onPower { return "On power" }
        return time.map { "\($0) left" } ?? "On battery"
    }
}

private struct HeadphonesTile: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        let headphones = model.system.headphones
        Tile(symbol: headphones.map { HeadphoneSymbol.name(for: $0.name) } ?? "headphones",
             title: headphones?.connected == true ? headphones!.name : "Headphones") {
            if let headphones, headphones.connected {
                HStack(spacing: YBZ.Space.s3) {
                    if let left = headphones.left { level("L", left) }
                    if let right = headphones.right { level("R", right) }
                    if let single = headphones.single { level("", single) }
                    if let caseLevel = headphones.caseLevel { level("Case", caseLevel) }
                    if headphones.summary == nil && headphones.caseLevel == nil {
                        Text("Connected").ybzText(.title)
                    }
                }
            } else {
                Text("Not connected").ybzText(.title).foregroundStyle(YBZ.Palette.textSecondary)
                if let output = model.output {
                    Text("Sound: \(output.device)").ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted).lineLimit(1)
                }
            }
        }
    }

    private func level(_ label: String, _ percent: Int) -> some View {
        VStack(alignment: .leading, spacing: YBZ.Space.s1) {
            Text("\(percent)%").ybzText(.value, numbers: true)
            YBZProgressBar(value: Double(percent) / 100, height: YBZ.Space.s1).frame(width: YBZ.Space.s8)
            if !label.isEmpty { Text(label).ybzText(.micro).foregroundStyle(YBZ.Palette.textMuted) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.spokenSide(label))
        .accessibilityValue("\(percent)%")
    }

    private static func spokenSide(_ label: String) -> String {
        switch label {
        case "L": return "Left"
        case "R": return "Right"
        case "": return "Battery"
        default: return label
        }
    }
}

private struct MicrophoneTile: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        let call = model.system.call
        let apps = model.system.microphoneApps
        Tile(symbol: call != nil ? "phone.fill" : "mic.fill",
             title: call != nil ? "Call" : "Microphone", accessory: {
            if call != nil { MicMuteButton(microphone: model.microphone) }
        }) {
            if let call {
                Text(call.app).ybzText(.title).lineLimit(1)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(Format.clock(context.date.timeIntervalSince(call.since)))
                }
                .ybzText(.caption, numbers: true).foregroundStyle(YBZ.Palette.textSecondary)
            } else if let app = apps.first {
                HStack(spacing: YBZ.Space.s2) {
                    Circle().fill(YBZ.Palette.textPrimary).frame(width: 6, height: 6)
                    Text(app).ybzText(.title).lineLimit(1)
                }
                Text(apps.count > 1 ? "+\(apps.count - 1) more listening" : "Listening now")
                    .ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted)
            } else {
                Text("Off").ybzText(.title).foregroundStyle(YBZ.Palette.textSecondary)
                Text("No app is listening").ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted)
            }
        }
    }
}

/// Mutes the Mac's microphone for the call; filled white while muted (a state, not an
/// error). LiveIsland gives the sound back when the call ends.
private struct MicMuteButton: View {
    @ObservedObject var microphone: MicrophoneMute

    var body: some View {
        if let state = microphone.state {
            let shape = RoundedRectangle(cornerRadius: YBZ.Radius.tab, style: .continuous)
            Button { microphone.toggle() } label: {
                Image(systemName: state.muted ? "mic.slash.fill" : "mic.fill")
                    .ybzText(.caption)
                    .foregroundStyle(state.muted ? YBZ.Palette.actionText : YBZ.Palette.textPrimary)
                    .frame(width: YBZ.Space.s6, height: YBZ.Space.s6)
                    .background(state.muted ? YBZ.Palette.actionBackground : YBZ.Glass.active, in: shape)
                    .contentShape(shape)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(PressableStyle())
            .help(state.muted ? "Unmute \(state.device)" : "Mute \(state.device)")
            .accessibilityLabel(state.muted ? "Unmute \(state.device)" : "Mute \(state.device)")
        }
    }
}

private struct CameraTile: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        Tile(symbol: "video.fill", title: "Camera") {
            if model.system.cameraOn {
                HStack(spacing: YBZ.Space.s2) {
                    Circle().fill(YBZ.Palette.textPrimary).frame(width: 6, height: 6)
                    Text("In use").ybzText(.title)
                }
                Text("An app is using the camera").ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted).lineLimit(1)
            } else {
                Text("Off").ybzText(.title).foregroundStyle(YBZ.Palette.textSecondary)
                Text("Nothing is watching").ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted)
            }
        }
    }
}

// MARK: - Shared

/// Where apps live, their icons and names, looked up once. Views ask on every redraw, and each
/// Launch Services lookup is a trip to another process, so missing apps are remembered too.
@MainActor
enum AppInfo {
    private static var icons: [String: NSImage] = [:]
    private static var names: [String: String] = [:]
    /// Misses expire after 10 minutes, or as soon as any app launches (one just installed, say);
    /// hits after an hour, in case an app was moved or deleted.
    private static var urls = LookupCache<String, URL>(hitLifetime: 3600, missLifetime: 600)
    private static var launchObserver: NSObjectProtocol?

    /// Where the app is installed, or nil when it isn't.
    static func url(_ bundleIdentifier: String) -> URL? {
        if launchObserver == nil {
            launchObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { urls.forgetMisses() }
            }
        }
        return urls.value(for: bundleIdentifier, at: Date()) {
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0)
        }
    }

    static func icon(_ bundleIdentifier: String?) -> NSImage? {
        guard let bundleIdentifier else { return nil }
        if let icon = icons[bundleIdentifier] { return icon }
        guard let url = url(bundleIdentifier) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icons[bundleIdentifier] = icon
        return icon
    }

    static func name(_ bundleIdentifier: String?) -> String? {
        guard let bundleIdentifier else { return nil }
        if let name = names[bundleIdentifier] { return name }
        guard let url = url(bundleIdentifier) else { return nil }
        let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        names[bundleIdentifier] = name
        return name
    }
}

/// Plain buttons that dip slightly and dim to YBZ's pressed opacity, with no bounce; under
/// Reduce Motion they only dim.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Pressed(label: configuration.label, isPressed: configuration.isPressed)
    }

    /// A view of its own, where the environment's Reduce Motion can be read.
    private struct Pressed<Label: View>: View {
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        let label: Label
        let isPressed: Bool

        var body: some View {
            label
                .scaleEffect(isPressed && !reduceMotion ? 0.96 : 1)
                .opacity(isPressed ? 0.65 : 1)
                .animation(YBZ.Timing.reduced(YBZ.Timing.hover, reduceMotion), value: isPressed)
        }
    }
}
