import AppKit
import LiveIslandCore
import SwiftUI

/// The menu bar icon: the island, with a little waveform in it.
enum MenuBarIcon {
    static let image: NSImage = {
        let image = NSImage(size: NSSize(width: 22, height: 16), flipped: false) { _ in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: NSRect(x: 1, y: 4, width: 20, height: 9), xRadius: 4.5, yRadius: 4.5).fill()
            // Cut the waveform and the camera dot out of the pill.
            NSGraphicsContext.current?.compositingOperation = .clear
            for (index, height) in [3.0, 5.0, 2.5].enumerated() {
                let x = 5.0 + Double(index) * 2.4
                NSBezierPath(roundedRect: NSRect(x: x, y: 8.5 - height / 2, width: 1.4, height: height), xRadius: 0.7, yRadius: 0.7).fill()
            }
            NSBezierPath(ovalIn: NSRect(x: 14.5, y: 6.75, width: 3.5, height: 3.5)).fill()
            return true
        }
        image.isTemplate = true
        return image
    }()
}

/// The panel under the menu bar icon: what's playing, quick switches, a timer, settings.
/// Its size never changes: a menu bar window that shrinks leaves a gap under the menu bar.
/// It follows the system appearance (YBZ dark or light) on macOS's own glass.
struct MenuBarPanel: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        VStack(spacing: YBZ.Space.s3) {
            header
            MiniPlayer()
            AccountStrip()
            QuickToggles()
            TimerRow()
            footer
        }
        .padding(YBZ.Space.s4)
        .frame(width: 330, height: 480, alignment: .top)
        .tint(YBZ.Palette.actionBackground)
        .foregroundStyle(YBZ.Palette.textPrimary)
    }

    private var header: some View {
        HStack(spacing: YBZ.Space.s3) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: YBZ.Space.s8 + YBZ.Space.s1, height: YBZ.Space.s8 + YBZ.Space.s1)
            VStack(alignment: .leading, spacing: YBZ.Space.half) {
                Text("LiveIsland").ybzText(.title).foregroundStyle(YBZ.Palette.textPrimary)
                Text(status).ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted).lineLimit(1)
            }
            Spacer(minLength: 0)
            Button { model.openSettings() } label: {
                Image(systemName: "gearshape").font(.system(size: YBZ.Size.iconButton, weight: .medium))
                    .foregroundStyle(YBZ.Palette.textSecondary)
                    .frame(width: YBZ.Space.s8, height: YBZ.Space.s8)
            }
            .buttonStyle(.plain)
            .liquidGlass(in: Circle(), interactive: true)
            .help("Settings")
            .accessibilityLabel("Settings")
        }
    }

    private var status: String {
        let working = model.sessions.filter { $0.state == .working }.count
        let waiting = model.sessions.filter { $0.state == .waiting }.count
        var parts: [String] = []
        if waiting > 0 { parts.append(Spoken.plural(waiting, one: "1 agent needs you", other: "\(waiting) agents need you")) }
        if working > 0 { parts.append("\(working) working") }
        if let player = model.players.first(where: \.isPlaying) { parts.append("\(AppInfo.name(player.bundleIdentifier) ?? "Music") playing") }
        return parts.isEmpty ? "All quiet" : parts.joined(separator: " · ")
    }

    private var footer: some View {
        HStack(spacing: YBZ.Space.s2) {
            Button { model.expand() } label: {
                Label("Open Island", systemImage: "capsule.portrait").frame(maxWidth: .infinity)
            }
            .buttonStyle(.ybzPrimary)
            Button { NSApp.terminate(nil) } label: {
                Label("Quit", systemImage: "power")
            }
            .buttonStyle(.ybzGhost)
            .keyboardShortcut("q")
        }
    }
}

private struct MiniPlayer: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        HStack(spacing: YBZ.Space.s3) {
            if let track = model.nowPlaying {
                Artwork(image: model.artwork(for: track)?.image, size: YBZ.Space.s10, corner: YBZ.Radius.control)
                    .accessibilityHidden(true)
                    .overlay(alignment: .bottomTrailing) {
                        if let icon = AppInfo.icon(track.bundleIdentifier) {
                            Image(nsImage: icon).resizable().frame(width: YBZ.Space.s4, height: YBZ.Space.s4)
                                .offset(x: YBZ.Space.s1, y: YBZ.Space.s1)
                        }
                    }
                VStack(alignment: .leading, spacing: YBZ.Space.half) {
                    Text(track.title).ybzText(.tab).foregroundStyle(YBZ.Palette.textPrimary).lineLimit(1)
                    Text(track.artist.isEmpty ? AppInfo.name(track.bundleIdentifier) ?? "" : track.artist)
                        .ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted).lineLimit(1)
                }
                Spacer(minLength: YBZ.Space.s1)
                Button { model.togglePlayPause() } label: {
                    Image(systemName: track.isPlaying ? "pause.fill" : "play.fill")
                        .frame(width: YBZ.Space.s8, height: YBZ.Space.s8).contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.ybzIcon)
                .accessibilityLabel(track.isPlaying ? "Pause" : "Play")
                Button { model.nextTrack() } label: {
                    Image(systemName: "forward.fill").frame(width: YBZ.Space.s6 + YBZ.Space.s1, height: YBZ.Space.s8)
                }
                .buttonStyle(.ybzIcon)
                .accessibilityLabel("Next track")
            } else {
                SettingsIcon(symbol: "music.note", size: YBZ.Space.s10)
                VStack(alignment: .leading, spacing: YBZ.Space.half) {
                    Text("Nothing playing").ybzText(.tab).foregroundStyle(YBZ.Palette.textPrimary)
                    Text("Play something in any app").ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(YBZ.Space.s3)
        .frame(height: YBZ.Space.s12 + YBZ.Space.s4)
        .ybzGlassCard(padding: 0)
    }
}

private struct QuickToggles: View {
    @EnvironmentObject private var model: IslandModel
    private let columns = Array(repeating: GridItem(.flexible(), spacing: YBZ.Space.s2), count: 3)

    var body: some View {
        LazyVGrid(columns: columns, spacing: YBZ.Space.s2) {
            QuickToggle(symbol: "music.note", title: "Media", isOn: $model.showMedia)
            QuickToggle(symbol: "sparkles", title: "Agents", isOn: $model.showAgents)
            QuickToggle(symbol: "phone", title: "Calls", isOn: $model.showCalls)
            QuickToggle(symbol: "airpodspro", title: "Devices", isOn: $model.showDevices)
            QuickToggle(symbol: "calendar", title: "Calendar", isOn: $model.showCalendar)
            QuickToggle(symbol: "cursorarrow.motionlines", title: "Hover", isOn: $model.expandOnHover)
        }
    }
}

/// On is YBZ's inverted action circle and a bright label; off is a grey circle and a muted one.
private struct QuickToggle: View {
    let symbol: String
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Button {
            withAnimation(Motion.animation(YBZ.Timing.hover)) { isOn.toggle() }
        } label: {
            VStack(spacing: YBZ.Space.s2) {
                ZStack {
                    Circle().fill(isOn ? YBZ.Palette.actionBackground : YBZ.Glass.active)
                    Image(systemName: symbol).font(.system(size: YBZ.Size.iconSmall, weight: .medium))
                        .foregroundStyle(isOn ? YBZ.Palette.actionText : YBZ.Palette.iconInactive)
                }
                .frame(width: YBZ.Space.s8, height: YBZ.Space.s8)
                Text(title).ybzText(isOn ? .tab : .caption)
                    .foregroundStyle(isOn ? YBZ.Palette.textPrimary : YBZ.Palette.textMuted)
            }
            .frame(maxWidth: .infinity, minHeight: YBZ.Space.s12 + YBZ.Space.s5)
            .contentShape(RoundedRectangle(cornerRadius: YBZ.Radius.card, style: .continuous))
        }
        .buttonStyle(QuickPressStyle())
        .modifier(Card(padding: 0, highlight: isOn ? .strong : nil))
        .help(isOn ? "Hide \(title.lowercased()) in the island" : "Show \(title.lowercased()) in the island")
        // A toggle in all but looks: VoiceOver says whether it's on.
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityHint(isOn ? "Hides \(title.lowercased()) in the island" : "Shows \(title.lowercased()) in the island")
    }
}

/// YBZ's press: a fade to 0.65, no scale and no bounce.
private struct QuickPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.65 : 1)
            .animation(Motion.animation(YBZ.Timing.hover), value: configuration.isPressed)
    }
}

private struct TimerRow: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        HStack(spacing: YBZ.Space.s2) {
            SettingsIcon(symbol: "timer", isOn: model.timer != nil)
            if let timer = model.timer {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(Format.clock(timer.remaining(at: context.date))).ybzText(.title, numbers: true)
                        .foregroundStyle(timer.isPaused ? YBZ.Palette.textMuted : YBZ.Palette.textPrimary)
                }
                Spacer()
                Button(timer.isPaused ? "Resume" : "Pause") { model.toggleTimerPause() }.buttonStyle(.ybzGhost)
                Button("Cancel") { model.cancelTimer() }.buttonStyle(.ybzGhost)
            } else {
                Text("Timer").ybzText(.tab).foregroundStyle(YBZ.Palette.textPrimary)
                Spacer()
                ForEach([1.0, 5, 10, 25], id: \.self) { minutes in
                    Button("\(Int(minutes))m") { model.startTimer(minutes: minutes) }.buttonStyle(.ybzGhost)
                }
            }
        }
    }
}

/// The account in use (Claude's, or Codex's for someone who only uses Codex), its limits,
/// and a menu to switch either.
private struct AccountStrip: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        HStack(spacing: YBZ.Space.s3) {
            if let active = model.accountsState.active ?? model.accountsState.activeCodex {
                AccountAvatar(identity: active.identity, size: YBZ.Space.s8)
                    .overlay(alignment: .bottomTrailing) {
                        AgentGlyph(kind: active.kind, size: 6).frame(width: YBZ.Space.s3, height: YBZ.Space.s3)
                            .background(Circle().fill(YBZ.Palette.surfaceChrome)).offset(x: YBZ.Space.s1, y: YBZ.Space.s1)
                    }
                VStack(alignment: .leading, spacing: YBZ.Space.half) {
                    Text(active.identity.displayName).ybzText(.tab).foregroundStyle(YBZ.Palette.textPrimary).lineLimit(1)
                    // Red only once a limit has actually run out.
                    Text(limits(active)).ybzText(.caption, numbers: true)
                        .foregroundStyle(active.isAtLimit ? YBZ.Palette.errorText : YBZ.Palette.textMuted).lineLimit(1)
                }
                Spacer(minLength: YBZ.Space.s1)
                let others = model.accounts.filter { !$0.isActive && $0.switcher != nil && !$0.needsLogin }
                let codex = model.codexAccounts.filter { !$0.isActive && $0.switcher != nil && !$0.needsLogin }
                if model.accountsState.switching != nil {
                    ProgressView().controlSize(.small)
                } else if !others.isEmpty || !codex.isEmpty {
                    Menu {
                        if !others.isEmpty {
                            Section("Claude Code") {
                                ForEach(others) { account in
                                    Button("\(account.identity.displayName) — \(usage(account))") { model.switchAccount(account) }
                                }
                            }
                        }
                        if !codex.isEmpty {
                            Section("Codex") {
                                ForEach(codex) { account in
                                    Button("\(account.identity.email) — \(usage(account))") { model.switchAccount(account) }
                                }
                            }
                        }
                    } label: {
                        Text("Switch").ybzText(.buttonGhost)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                } else if model.hasNoSwitcher {
                    Button("Set Up Switching") { model.openSettings(.accounts) }
                        .buttonStyle(.ybzGhost)
                        .help("claude-swap and ccswap switch accounts, by hand or before one runs out")
                }
            } else {
                SettingsIcon(symbol: "person.2", size: YBZ.Space.s8)
                Text("Accounts appear once Claude Code or Codex is used").ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted)
                    .lineLimit(2)
                Spacer(minLength: 0)
            }
        }
        .padding(YBZ.Space.s3)
        .frame(height: YBZ.Space.s12 + YBZ.Space.s1)
        .ybzGlassCard(padding: 0)
    }

    private func usage(_ account: Account) -> String {
        account.used.map { "\(Int($0.rounded()))% used" } ?? "not seen yet"
    }

    /// Only the limits the account reports: no "5 hours" for a plan without that limit.
    private func limits(_ account: Account) -> String {
        let windows = account.windows
        guard !windows.isEmpty else { return "Limits not seen yet" }
        return windows.map { "\($0.shortLabel) \(Int($0.usedPercent.rounded()))%" }.joined(separator: " · ")
    }
}
