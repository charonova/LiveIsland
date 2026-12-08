import LiveIslandCore
import SwiftUI

private let islandSpring = Motion.island

/// The island: a black shape growing out of the notch, with compact wings beside it or the
/// full panel below it. Dragged away from the notch, it floats and opens toward the side with room.
struct IslandView: View {
    @EnvironmentObject private var model: IslandModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Shared by the closed island's cover and the Media page's, so one grows into the other.
    @Namespace private var morph
    let layout: IslandLayout

    var body: some View {
        let moving = model.isMovingIsland
        let primary = moving ? nil : model.primary
        let size = layout.size(expanded: model.isExpanded, active: primary != nil, height: model.expandedHeight)
        let shape = IslandShape(bottomRadius: model.isExpanded ? 32 : (primary != nil ? 14 : 10),
                                topRadius: model.isExpanded ? 12 : 6, floating: layout.isFloating)
        ZStack(alignment: layout.opensDown ? .top : .bottom) {
            ZStack(alignment: .top) {
                // The notch is hardware black, so the silhouette is too (YBZ's dark `bg-page`).
                shape.fill(Color.black)
                Group {
                    if moving {
                        Text("Click or press ⌘ to place it")
                            .ybzText(.caption)
                            .foregroundStyle(YBZ.Palette.textSecondary)
                            .frame(maxHeight: .infinity)
                            .transition(.opacity)
                    } else if model.isExpanded {
                        ExpandedIsland(layout: layout)
                            .transition(Motion.islandContent(reduced: reduceMotion))
                    } else if let primary {
                        CompactIsland(activity: primary, layout: layout)
                            .id(CompactIsland.identity(of: primary))
                            .transition(Motion.swap(reduced: reduceMotion))
                    }
                }
                .frame(width: size.width, height: size.height, alignment: .top)
                .environment(\.islandMorph, reduceMotion ? nil : morph)
            }
            .frame(width: size.width, height: size.height)
            .clipShape(shape)
            .contentShape(shape)
            .onTapGesture {
                // Tapping the island puts Sing With Me's words away.
                if model.singWithMe.isOpen { model.closeLyrics() } else if !model.isExpanded { model.expand() }
            }
            .overlay {
                // While it follows the pointer, an outline shows where it will land.
                if moving { shape.stroke(YBZ.Palette.textTertiary, lineWidth: YBZ.Size.hairline) }
            }
            // Floating, it needs a little shadow even closed, or it's lost on a dark desktop.
            .shadow(color: .black.opacity(model.isExpanded ? 0.5 : (layout.isFloating ? 0.35 : 0)),
                    radius: model.isExpanded ? 22 : 8, y: model.isExpanded ? 12 : 3)
            .offset(x: layout.horizontalOffset(expanded: model.isExpanded, active: primary != nil, height: model.expandedHeight))
        }
        .frame(width: IslandLayout.canvas.width, height: IslandLayout.canvas.height,
               alignment: layout.opensDown ? .top : .bottom)
        .animation(Motion.animation(islandSpring, reduced: reduceMotion), value: model.isExpanded)
        // Switching to a shorter or taller page reshapes the island the same way it opens.
        .animation(Motion.animation(islandSpring, reduced: reduceMotion), value: model.expandedHeight)
        .animation(Motion.animation(islandSpring, reduced: reduceMotion), value: primary.map(CompactIsland.identity(of:)))
        .environment(\.colorScheme, .dark)
        // While the screen is shared (or always, if asked), views marked `privacySensitive` blur.
        .redacted(reason: model.hidesDetails ? .privacy : [])
    }
}

/// Top corners curve outward into the menu bar, like the notch itself; bottom corners round in.
/// Floating away from the top edge, every corner rounds in.
struct IslandShape: Shape {
    var bottomRadius: CGFloat
    var topRadius: CGFloat
    var floating = false

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(bottomRadius, topRadius) }
        set { (bottomRadius, topRadius) = (newValue.first, newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard rect.height > 0, rect.width > 0 else { return path }
        if floating {
            let radius = min(bottomRadius, rect.height / 2, rect.width / 2)
            return Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
        }
        let top = min(topRadius, rect.width / 4, rect.height / 2)
        let bottom = min(bottomRadius, (rect.width - 2 * top) / 2, rect.height - top)
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.minX + top, y: rect.minY + top), control: CGPoint(x: rect.minX + top, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + top, y: rect.maxY - bottom))
        path.addQuadCurve(to: CGPoint(x: rect.minX + top + bottom, y: rect.maxY), control: CGPoint(x: rect.minX + top, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - top - bottom, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - top, y: rect.maxY - bottom), control: CGPoint(x: rect.maxX - top, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - top, y: rect.minY + top))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.maxX - top, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

// MARK: - Compact

/// Two small wings beside the notch: an icon on the left, a detail on the right.
struct CompactIsland: View {
    @EnvironmentObject private var model: IslandModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.islandMorph) private var morph
    let activity: IslandActivity
    let layout: IslandLayout

    var body: some View {
        let split = sharesWithMusic
        HStack(spacing: 0) {
            Group {
                if split {
                    HStack(spacing: YBZ.Space.s2) {
                        leading
                        status.minimumScaleFactor(0.7)
                    }
                    .transition(Motion.swap(reduced: reduceMotion))
                } else {
                    leading
                }
            }
            .frame(width: IslandLayout.wingWidth - YBZ.Space.s3, height: layout.notch.height, alignment: .leading)
            .padding(.leading, YBZ.Space.s3)
            middle
            Group {
                if split {
                    Waveform(meter: model.levels, style: .compact, color: YBZ.Palette.textPrimary, playing: true)
                        .transition(Motion.swap(reduced: reduceMotion))
                } else {
                    trailing
                }
            }
            .frame(width: IslandLayout.wingWidth - YBZ.Space.s3, height: layout.notch.height, alignment: .trailing)
            .padding(.trailing, YBZ.Space.s3)
        }
        // Every number in the wings ticks in place: tabular figures throughout.
        .ybzText(.tab, numbers: true)
        .foregroundStyle(YBZ.Palette.textPrimary)
        .lineLimit(1)
        // "Microsoft Teams" or "Needs you" shrink a little rather than lose their end.
        .minimumScaleFactor(0.7)
        .animation(YBZ.Timing.reduced(YBZ.Timing.layout, reduceMotion), value: split)
        // Icons, clocks and a waveform mean little one by one: VoiceOver gets one sentence for
        // both wings, and the Join button as an action of it.
        .accessibilityHidden(true)
        .overlay { SpokenIsland(activity: activity, request: spokenRequest, meeting: meetingLink) }
    }

    /// What the agent behind the activity waits on, for the spoken label.
    private var spokenRequest: AgentRequest? {
        switch activity {
        case .agentNeedsYou(let kind, let project), .agentDone(let kind, let project): return request(kind, project)
        default: return nil
        }
    }

    /// Where the camera would be. On a notch nothing can be drawn there; on a pill without one
    /// it would be blank, so it names the track or the project.
    @ViewBuilder private var middle: some View {
        if !layout.hasNotch, let caption = activity.caption {
            Text(caption)
                .ybzText(.caption)
                .foregroundStyle(YBZ.Palette.textSecondary)
                .truncationMode(.tail)
                .minimumScaleFactor(1)
                .frame(width: layout.notch.width, height: layout.notch.height)
                .privacySensitive()
        } else {
            Spacer(minLength: layout.notch.width)
        }
    }

    /// Music playing behind an agent or a timer: like the iPhone's island with two things going
    /// on, the activity takes the left wing and the music's waveform the right one.
    private var sharesWithMusic: Bool {
        guard model.musicPlaying else { return false }
        switch activity {
        case .agentWorking, .agentDone, .agentNeedsYou, .timer: return true
        default: return false
        }
    }

    /// The activity's detail, short enough to sit beside its icon in the left wing.
    @ViewBuilder private var status: some View {
        switch activity {
        case .agentDone(let kind, let project) where request(kind, project)?.kind == .question:
            Image(systemName: "questionmark.bubble.fill").foregroundStyle(YBZ.Palette.textPrimary)
        case .agentDone:
            Image(systemName: "checkmark").fontWeight(.bold).foregroundStyle(YBZ.Palette.textPrimary)
        case .agentNeedsYou(let kind, let project):
            Image(systemName: request(kind, project)?.symbol ?? "hand.raised.fill")
                .foregroundStyle(YBZ.Palette.textPrimary).pulsing()
        default:
            trailing
        }
    }

    /// What the agent behind the activity waits on the person for, from its session. Two
    /// sessions of one project share an activity; the first that asks something speaks for it.
    private func request(_ kind: AgentKind, _ project: String) -> AgentRequest? {
        model.sessions.first { $0.kind == kind && $0.project == project && $0.request != nil }?.request
    }

    /// The wing's short word for a request: the tool ("Bash?") or "Question". While details
    /// are hidden (the screen is shared) it stays "Needs you", since even a tool name says
    /// something about the work.
    private func label(for request: AgentRequest?) -> String {
        guard let request, !model.hidesDetails else { return "Needs you" }
        return request.compactLabel
    }

    /// The call link of the event about to start, for its Join button.
    private var meetingLink: MeetingLink? {
        guard case .eventSoon(let title, let startsAt) = activity,
              let event = model.upcomingEvent(at: Date()), event.title == title, event.start == startsAt
        else { return nil }
        return model.meetingLink(for: event)
    }

    /// The small badge on an agent's glyph: YBZ's smallest type size, so it stays a role.
    private static let badgeFont = Font.system(size: YBZ.TextRole.tabBar.size, weight: .bold)

    /// Changes in detail (a clock ticking) keep the identity; a different activity animates in.
    static func identity(of activity: IslandActivity) -> String {
        switch activity {
        case .call: return "call"
        case .timerFinished: return "timerFinished"
        case .timer: return "timer"
        case .agentNeedsYou(let kind, let project): return "needs-\(kind)-\(project)"
        case .agentDone(let kind, let project): return "done-\(kind)-\(project)"
        case .accountLimit(let account, _): return "limit-\(account)"
        case .accountSwitched(let to): return "switched-\(to)"
        case .agentWorking(let kind, let project, _): return "working-\(kind)-\(project)"
        case .limitReset(let kind, _): return "back-\(kind)"
        case .limitWaiting(let kind, let account, _): return "wait-\(kind)-\(account)"
        case .limitForecast(let kind, _, _): return "forecast-\(kind)"
        case .headphonesConnected: return "headphones"
        case .charging: return "charging"
        case .lowBattery(let device, _): return "low-\(device ?? "mac")"
        case .eventSoon(let title, _): return "event-\(title)"
        case .cameraOn: return "camera"
        case .microphoneOn: return "microphone"
        case .nowPlaying(let title, let playing): return "media-\(title)-\(playing)"
        }
    }

    @ViewBuilder private var leading: some View {
        switch activity {
        case .call:
            Image(systemName: "phone.fill").foregroundStyle(YBZ.Palette.iconActive).pulsing()
        case .timerFinished:
            Image(systemName: "bell.fill").foregroundStyle(YBZ.Palette.iconActive).pulsing()
        case .timer:
            TimerRing(size: YBZ.Size.iconMedium)
        case .agentNeedsYou(let kind, _), .agentDone(let kind, _):
            AgentGlyph(kind: kind, size: YBZ.Size.iconSmall)
        case .accountSwitched:
            Image(systemName: "arrow.triangle.2.circlepath.circle.fill").foregroundStyle(YBZ.Palette.iconActive)
        case .accountLimit:
            // The account in use has run out: a real limit, so its badge is YBZ's error red.
            Image(systemName: "person.crop.circle.badge.exclamationmark.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(YBZ.Palette.iconActive, YBZ.Palette.error)
        case .agentWorking(let kind, _, _):
            AgentGlyph(kind: kind, size: YBZ.Size.iconSmall, spinning: true)
        case .limitReset(let kind, _):
            AgentGlyph(kind: kind, size: YBZ.Size.iconSmall)
        case .limitWaiting(let kind, _, _):
            ZStack(alignment: .bottomTrailing) {
                AgentGlyph(kind: kind, size: YBZ.Size.iconSmall)
                // Ran out, with nothing to switch to: an error, so the badge is red.
                Image(systemName: "hourglass.circle.fill").font(Self.badgeFont)
                    .symbolRenderingMode(.palette).foregroundStyle(YBZ.Palette.actionText, YBZ.Palette.error)
            }
        case .limitForecast(let kind, _, _):
            ZStack(alignment: .bottomTrailing) {
                AgentGlyph(kind: kind, size: YBZ.Size.iconSmall)
                // Only a forecast, not an error: a grey badge.
                Image(systemName: "gauge.with.needle.fill").font(Self.badgeFont).foregroundStyle(YBZ.Palette.textSecondary)
            }
        case .eventSoon(_, let startsAt) where meetingLink != nil:
            // The right wing holds Join: the countdown moves here, beside the icon.
            HStack(spacing: YBZ.Space.s1) {
                Image(systemName: "calendar").foregroundStyle(YBZ.Palette.iconActive)
                TimelineView(.periodic(from: .now, by: 15)) { context in
                    Text(startsAt > context.date ? Format.span(startsAt.timeIntervalSince(context.date)) : "Now")
                        .foregroundStyle(YBZ.Palette.textPrimary).minimumScaleFactor(0.7)
                }
            }
        case .headphonesConnected(let name, _):
            Image(systemName: HeadphoneSymbol.name(for: name)).foregroundStyle(YBZ.Palette.iconActive)
        case .charging:
            Image(systemName: "bolt.fill").foregroundStyle(YBZ.Palette.iconActive).pulsing()
        case .lowBattery(let device, _):
            // Low, not out: the symbol and the number say it, in grey (red is for errors only).
            if let device {
                Image(systemName: HeadphoneSymbol.name(for: device)).foregroundStyle(YBZ.Palette.iconActive)
            } else {
                Image(systemName: "battery.25percent").foregroundStyle(YBZ.Palette.iconActive)
            }
        case .eventSoon:
            Image(systemName: "calendar").foregroundStyle(YBZ.Palette.iconActive)
        case .cameraOn:
            Image(systemName: "video.fill").foregroundStyle(YBZ.Palette.iconActive)
        case .microphoneOn:
            Image(systemName: "mic.fill").foregroundStyle(YBZ.Palette.iconActive)
        case .nowPlaying:
            Artwork(image: model.artwork(for: model.compactPlayer)?.image, size: layout.notch.height - 10,
                    corner: YBZ.Radius.chip)
                .islandCover(morph)
                .privacySensitive()
        }
    }

    @ViewBuilder private var trailing: some View {
        switch activity {
        case .call(_, let since):
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(Format.clock(context.date.timeIntervalSince(since))).foregroundStyle(YBZ.Palette.textPrimary)
            }
        case .timerFinished:
            Text("Done").foregroundStyle(YBZ.Palette.textPrimary)
        case .timer(let endsAt):
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(Format.clock(model.timer?.remaining(at: context.date) ?? endsAt.timeIntervalSince(context.date)))
                    .foregroundStyle(YBZ.Palette.textPrimary)
            }
        case .agentNeedsYou(let kind, let project):
            Text(label(for: request(kind, project))).foregroundStyle(YBZ.Palette.textPrimary).minimumScaleFactor(0.75)
        case .accountLimit:
            Text("Switch").foregroundStyle(YBZ.Palette.textPrimary)
        case .accountSwitched:
            Text("Switched").foregroundStyle(YBZ.Palette.textPrimary)
        case .agentDone(let kind, let project) where request(kind, project)?.kind == .question:
            // The turn ended on a question: the person's move, not finished work.
            Text("Asks you").foregroundStyle(YBZ.Palette.textPrimary).minimumScaleFactor(0.75)
        case .agentDone:
            Label("Done", systemImage: "checkmark").labelStyle(.titleAndIcon).foregroundStyle(YBZ.Palette.textPrimary)
        case .agentWorking(_, _, let since):
            // Still working is the quiet state: a step down from what asks for the person.
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(Format.span(context.date.timeIntervalSince(since))).foregroundStyle(YBZ.Palette.textSecondary)
            }
        case .limitReset:
            Text("Back").foregroundStyle(YBZ.Palette.textPrimary)
                .accessibilityLabel("Its limit reset")
        case .limitWaiting(_, _, let resetsAt):
            // Minutes are all a wait of hours needs; the clock bumps the island every 30 s anyway.
            TimelineView(.periodic(from: .now, by: 30)) { context in
                Text(Format.span(max(0, resetsAt.timeIntervalSince(context.date))))
                    .foregroundStyle(YBZ.Palette.textPrimary).minimumScaleFactor(0.7)
            }
            .help("Back \(TaskTime.short(resetsAt))")
        case .limitForecast(_, _, let runsOutAt):
            Text("Out \(TaskTime.short(runsOutAt))").foregroundStyle(YBZ.Palette.textSecondary).minimumScaleFactor(0.7)
                .accessibilityLabel("At this pace, runs out at \(TaskTime.short(runsOutAt))")
        case .eventSoon where meetingLink != nil:
            if let link = meetingLink {
                Button { model.joinMeeting(link.url) } label: {
                    // YBZ's primary action, sized to fit beside the notch: white on black.
                    Text("Join").ybzText(.tab)
                        .padding(.horizontal, YBZ.Space.s3).frame(height: 20)
                        .background(RoundedRectangle(cornerRadius: YBZ.Radius.control, style: .continuous)
                            .fill(YBZ.Palette.actionBackground))
                        .foregroundStyle(YBZ.Palette.actionText)
                        .contentShape(RoundedRectangle(cornerRadius: YBZ.Radius.control, style: .continuous))
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Join on \(link.service.name)")
            }
        case .headphonesConnected(_, let battery):
            if let battery {
                BatteryBadge(percent: battery)
            } else {
                Text("Connected").foregroundStyle(YBZ.Palette.textSecondary)
            }
        case .charging(let percent):
            Text("\(percent)%").foregroundStyle(YBZ.Palette.textPrimary)
        case .lowBattery(_, let percent):
            Text("\(percent)%").foregroundStyle(YBZ.Palette.textPrimary)
        case .eventSoon(_, let startsAt):
            TimelineView(.periodic(from: .now, by: 15)) { context in
                Text(Format.until(startsAt, from: context.date)).foregroundStyle(YBZ.Palette.textPrimary)
            }
        case .cameraOn:
            Circle().fill(YBZ.Palette.iconActive).frame(width: YBZ.Space.s2, height: YBZ.Space.s2)
        case .microphoneOn(let app):
            Text(app).foregroundStyle(YBZ.Palette.textSecondary)
        case .nowPlaying(_, let playing):
            Waveform(meter: model.levels, style: .compact, color: YBZ.Palette.textPrimary, playing: playing)
        }
    }
}

// MARK: - Shared pieces

struct AgentGlyph: View {
    let kind: AgentKind
    var size: CGFloat = 14
    var spinning = false

    var body: some View {
        ZStack {
            Image(systemName: kind == .claude ? "sparkle" : "terminal.fill")
                .font(.system(size: size, weight: .bold))
                .foregroundStyle(color)
            if spinning {
                // A system spinner is drawn by Core Animation: smooth, and nearly free on the CPU.
                ProgressView()
                    .progressViewStyle(.circular)
                    .controlSize(.small)
                    .tint(YBZ.Palette.textTertiary)
                    .scaleEffect((size + 12) / 20)
            }
        }
        .frame(width: size + 10, height: size + 10)
        // Always beside the agent's name, or inside a label that says it.
        .accessibilityHidden(true)
    }

    /// Every agent draws in YBZ's primary grey: the symbol (sparkle or terminal) tells them apart,
    /// not a brand colour.
    var color: Color { YBZ.Palette.iconActive }
}

struct Artwork: View {
    let image: NSImage?
    let size: CGFloat
    let corner: CGFloat

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                // No cover: a quiet grey tile with a note, never a made-up colour.
                ZStack {
                    YBZ.Palette.stateActive
                    Image(systemName: "music.note").font(.system(size: size * 0.45, weight: .semibold))
                        .foregroundStyle(YBZ.Palette.iconInactive)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .accessibilityHidden(true)
    }
}

struct BatteryBadge: View {
    let percent: Int

    var body: some View {
        HStack(spacing: YBZ.Space.s1) {
            // Charge shows as how full the ring is, in white on a recessed track: low is not an error.
            ZStack {
                Circle().stroke(YBZ.Glass.active, lineWidth: 2.5)
                Circle()
                    .trim(from: 0, to: CGFloat(percent) / 100)
                    .stroke(YBZ.Palette.textPrimary, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: YBZ.Size.iconSmall, height: YBZ.Size.iconSmall)
            Text("\(percent)%").monospacedDigit()
        }
        .foregroundStyle(YBZ.Palette.textPrimary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Battery")
        .accessibilityValue("\(percent)%")
    }
}

struct TimerRing: View {
    @EnvironmentObject private var model: IslandModel
    let size: CGFloat

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            ZStack {
                Circle().stroke(YBZ.Glass.active, lineWidth: 2.5)
                Circle()
                    .trim(from: 0, to: 1 - (model.timer?.progress(at: context.date) ?? 1))
                    .stroke(YBZ.Palette.textPrimary, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: size, height: size)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Timer")
            .accessibilityValue(model.timer.map { Spoken.duration($0.remaining(at: context.date)) + " left" } ?? "")
        }
    }
}

enum HeadphoneSymbol {
    static func name(for device: String) -> String {
        let name = device.lowercased()
        if name.contains("max") { return "airpodsmax" }
        if name.contains("pro") { return "airpodspro" }
        if name.contains("airpods") { return "airpods" }
        if name.contains("beats") { return "beats.headphones" }
        return "headphones"
    }
}
