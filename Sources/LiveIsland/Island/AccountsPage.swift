import AppKit
import LiveIslandCore
import SwiftUI

/// Every Claude and Codex account used on this Mac, with the limits it reports (5 hours only
/// when it has that limit, the week, each model's week), and a Switch button when switching
/// is set up.
struct AccountsPage: View {
    @EnvironmentObject private var model: IslandModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let state = model.accountsState
        VStack(alignment: .leading, spacing: YBZ.Space.s2) {
            HStack(spacing: YBZ.Space.s2) {
                KindPicker()
                Spacer(minLength: YBZ.Space.s2)
                if let message = state.message {
                    // Red only for a failure; a success says itself in grey.
                    Label(message, systemImage: state.messageIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .ybzText(.caption)
                        .foregroundStyle(state.messageIsError ? YBZ.Palette.errorText : YBZ.Palette.textSecondary)
                        .lineLimit(1)
                        .transition(.opacity)
                }
                Button { model.openSettings(.accounts, anchor: model.accountsKind.rawValue) } label: {
                    Image(systemName: "slider.horizontal.3")
                }
                .buttonStyle(.ybzIcon)
                .help("Account settings")
                .accessibilityLabel("Account settings")
            }
            if state.accounts.isEmpty && state.codexAccounts.isEmpty {
                VStack(spacing: YBZ.Space.s2) {
                    Image(systemName: "person.2").ybzText(.heading).foregroundStyle(YBZ.Palette.textGhost)
                        .accessibilityHidden(true)
                    Text("No accounts yet").ybzText(.title)
                    Text("Use Claude Code or Codex once and the account shows up here. Log in to more with /login or codex login.")
                        .ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted).multilineTextAlignment(.center)
                    if model.hasNoSwitcher {
                        Button { model.openSettings(.accounts) } label: {
                            Label("Set Up Account Switching", systemImage: "arrow.left.arrow.right")
                        }
                        .buttonStyle(.ybzPrimary)
                        .padding(.top, YBZ.Space.s1)
                        .help("claude-swap and ccswap switch accounts, by hand or before one runs out")
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let codex = model.accountsKind == .codex
                ScrollView {
                    VStack(alignment: .leading, spacing: YBZ.Space.s2) {
                        if codex {
                            CodexSwapHeader(swap: model.codexSwap)
                            if state.codexAccounts.isEmpty {
                                Text("Use Codex once and its account shows up here. Add more in Settings › Accounts › Codex.")
                                    .ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted).padding(.top, YBZ.Space.s2)
                            }
                            ForEach(state.codexAccounts) { account in
                                AccountRow(account: account, isBest: account.id == model.bestCodexAccount?.id)
                            }
                        } else {
                            ClaudeSwapHeader(swap: model.claudeSwap)
                            ForEach(state.accounts) { account in
                                AccountRow(account: account, isBest: account.id == model.bestAccount?.id)
                            }
                        }
                    }
                }
                .scrollIndicators(.never)
            }
        }
        .animation(YBZ.Timing.reduced(YBZ.Timing.dialog, reduceMotion), value: state.message)
    }
}

/// Claude Code or Codex, with how many accounts each has: YBZ's segmented control on glass.
private struct KindPicker: View {
    var body: some View {
        HStack(spacing: YBZ.Space.half) {
            ForEach([AgentKind.claude, .codex], id: \.self) { kind in
                KindSegment(kind: kind)
            }
        }
        .padding(YBZ.Space.half)
        .ybzInset(radius: YBZ.Radius.control, recessed: true)
    }
}

private struct KindSegment: View {
    @EnvironmentObject private var model: IslandModel
    @StateObject private var hover = YBZHover()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let kind: AgentKind

    var body: some View {
        let selected = model.accountsKind == kind
        let count = kind == .claude ? model.accounts.count : model.codexAccounts.count
        let shape = RoundedRectangle(cornerRadius: YBZ.Radius.tab, style: .continuous)
        Button {
            withAnimation(YBZ.Timing.reduced(YBZ.Timing.tab, NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)) {
                model.accountsKind = kind
            }
        } label: {
            HStack(spacing: YBZ.Space.s1) {
                Image(systemName: AgentAvatar.symbol(kind)).ybzText(.caption)
                Text(kind.displayName).ybzText(.tab)
                // Muted is never drawn on the active fill: the selected count steps up to secondary.
                Text("\(count)").ybzText(.caption, numbers: true)
                    .foregroundStyle(selected ? YBZ.Palette.textSecondary : YBZ.Palette.textMuted)
            }
            .padding(.horizontal, YBZ.Space.s2)
            .frame(height: YBZ.Space.s6)
            .background(YBZSegmentFill(isSelected: selected))
            .background(!selected && hover.isHovering ? YBZ.Glass.hover : .clear, in: shape)
            .foregroundStyle(selected ? YBZ.Palette.textPrimary
                             : hover.isHovering ? YBZ.Palette.textSecondary : YBZ.Palette.textMuted)
            .contentShape(shape)
        }
        .buttonStyle(PressableStyle())
        .onHover { hovering in hover.isHovering = hovering }
        .animation(YBZ.Timing.reduced(YBZ.Timing.hover, reduceMotion), value: hover.isHovering)
        .accessibilityLabel(kind.displayName)
        .accessibilityValue(Spoken.count(count, "account", "accounts"))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Automatic switching as a chip: on, a white chip on the active fill, with a white dot while
/// the loop runs; off, a quiet outline.
private struct AutoChip: View {
    let isOn: Bool
    let running: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: YBZ.Radius.chip, style: .continuous)
        HStack(spacing: YBZ.Space.s1) {
            Circle().fill(running ? YBZ.Palette.textPrimary : YBZ.Palette.textGhost).frame(width: 6, height: 6)
            Text(isOn ? "Auto" : "Auto off").ybzText(.caption)
        }
        .padding(.horizontal, YBZ.Space.s2)
        .frame(height: YBZ.Space.s5)
        .foregroundStyle(isOn ? YBZ.Palette.textPrimary : YBZ.Palette.textMuted)
        .background(isOn ? YBZ.Glass.active : .clear, in: shape)
        .overlay(shape.strokeBorder(YBZ.Glass.inputEdge, lineWidth: YBZ.Size.hairline))
        .contentShape(shape)
    }
}

/// Claude accounts are switched by claude-swap: whether it's there, and its automatic
/// switching, one tap away.
private struct ClaudeSwapHeader: View {
    @EnvironmentObject private var model: IslandModel
    @ObservedObject var swap: ClaudeSwapController

    var body: some View {
        HStack(spacing: YBZ.Space.s2) {
            if swap.executable == nil {
                Button { model.openSettings(.accounts, anchor: "claude") } label: {
                    Label("Set up claude-swap", systemImage: "arrow.left.arrow.right")
                }
                .buttonStyle(.ybzGhost)
                .help("claude-swap switches your Claude accounts: install it in Settings › Accounts")
            } else {
                Chip(text: "claude-swap")
                Button { swap.autoSwitch.toggle() } label: {
                    AutoChip(isOn: swap.autoSwitch, running: running)
                }
                .buttonStyle(PressableStyle())
                .help(swap.autoSwitch ? "claude-swap switches before an account runs out. Tap to turn off." : "Let claude-swap switch before an account runs out")
                .accessibilityLabel("Automatic switching")
                .accessibilityValue(swap.autoSwitch ? (running ? "On, running" : "On") : "Off")
                Button { model.openSettings(.accounts, anchor: "claude/console") } label: {
                    Image(systemName: "terminal")
                }
                .buttonStyle(.ybzIcon)
                .help("claude-swap's console: every command and its output")
                .accessibilityLabel("claude-swap's console")
                if let last = swap.lastEvent, swap.autoSwitch {
                    Text(last.summary).ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted).lineLimit(1).privacySensitive()
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var running: Bool {
        if case .running = swap.auto { return true }
        return false
    }
}

/// Codex accounts are switched by ccswap: whether it's there, and its automatic switching,
/// one tap away.
private struct CodexSwapHeader: View {
    @EnvironmentObject private var model: IslandModel
    @ObservedObject var swap: CodexSwapController

    var body: some View {
        HStack(spacing: YBZ.Space.s2) {
            if swap.executable == nil {
                Button { model.openSettings(.accounts, anchor: "codex") } label: {
                    Label("Set up ccswap", systemImage: "arrow.left.arrow.right")
                }
                .buttonStyle(.ybzGhost)
                .help("ccswap switches your Codex accounts: install it in Settings › Accounts › Codex")
            } else {
                Chip(text: "ccswap")
                Button { swap.autoSwitch.toggle() } label: {
                    AutoChip(isOn: swap.autoSwitch, running: running)
                }
                .buttonStyle(PressableStyle())
                .help(swap.autoSwitch ? "ccswap switches Codex before an account runs out. Tap to turn off." : "Let ccswap switch Codex before an account runs out")
                .accessibilityLabel("Automatic switching for Codex")
                .accessibilityValue(swap.autoSwitch ? (running ? "On, running" : "On") : "Off")
                Button { model.openSettings(.accounts, anchor: "codex/console") } label: {
                    Image(systemName: "terminal")
                }
                .buttonStyle(.ybzIcon)
                .help("ccswap's console: every command and its output")
                .accessibilityLabel("ccswap's console")
                if let last = swap.lastEvent, swap.autoSwitch {
                    Text(last.summary).ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted).lineLimit(1).privacySensitive()
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var running: Bool {
        if case .running = swap.auto { return true }
        return false
    }
}

private struct AccountRow: View {
    @EnvironmentObject private var model: IslandModel
    let account: Account
    let isBest: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: YBZ.Radius.control, style: .continuous)
        HStack(spacing: YBZ.Space.s3) {
            AccountAvatar(identity: account.identity, size: 32).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: YBZ.Space.half) {
                HStack(spacing: YBZ.Space.s1) {
                    Text(account.identity.displayName).ybzText(.tab).lineLimit(1).privacySensitive()
                    if let plan = account.identity.plan {
                        YBZBadge(text: plan)
                    }
                }
                Text(account.identity.email).ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted).lineLimit(1).privacySensitive()
            }
            .frame(width: 168, alignment: .leading)
            .accessibilityElement(children: .combine)
            let windows = account.windows
            if windows.isEmpty {
                LimitMeter(label: "Week", window: nil)
            } else {
                // Room for two meters as they are; more (models' weeks too) share it.
                let width = min(108, (300 - YBZ.Space.s3 * CGFloat(windows.count - 1)) / CGFloat(windows.count))
                ForEach(windows) { window in
                    LimitMeter(label: window.shortLabel, window: window, width: width)
                }
            }
            Spacer(minLength: YBZ.Space.s1)
            action
        }
        .padding(.horizontal, YBZ.Space.s3)
        .padding(.vertical, YBZ.Space.s2)
        .background(account.isActive ? YBZ.Glass.active : YBZ.Glass.hover, in: shape)
        .overlay(shape.strokeBorder(border, lineWidth: YBZ.Size.hairline))
        .accessibilityElement(children: .contain)
    }

    /// The account in use gets a brighter edge (red once it has actually run out); the one with
    /// the most room a control edge; the rest YBZ's hairline.
    private var border: Color {
        if account.isActive { return account.isAtLimit ? YBZ.Palette.error : YBZ.Palette.textMuted }
        return isBest ? YBZ.Glass.inputEdge : YBZ.Glass.hairline
    }

    @ViewBuilder private var action: some View {
        if account.isActive {
            Chip(text: account.isAtLimit ? "Out of room" : "In use", tone: account.isAtLimit ? .error : .strong)
        } else if model.accountsState.switching == account.id {
            ProgressView().controlSize(.small).frame(width: 64).accessibilityLabel("Switching")
        } else if account.needsLogin {
            Chip(text: "Sign in again", tone: .strong)
                .help(account.kind == .codex ? "Sign in to \(account.identity.email) again in Settings › Accounts › Codex" : "Log in to \(account.identity.email) once with /login in Claude Code")
        } else if account.switcher != nil {
            // The best account's Switch is the page's primary action; the others are ghost.
            Button { model.switchAccount(account) } label: {
                Text(isBest ? "Switch ★" : "Switch")
            }
            .buttonStyle(YBZButtonStyle(kind: isBest ? .primary : .ghost))
            .disabled(model.accountsState.switching != nil)
            .help(isBest ? "The account with the most room" : "Use this account in \(account.kind.displayName)")
            .accessibilityLabel(isBest ? "Switch, the account with the most room" : "Switch to this account")
        } else if account.kind == .codex ? model.accountsState.ccswapInstalled : model.accountsState.claudeSwapInstalled {
            Text(account.kind == .codex ? "Not in ccswap" : "Not in claude-swap").ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted)
                .help(account.kind == .codex ? "Add it in Settings › Accounts › Codex" : "Add it in Settings › Accounts")
        }
    }
}

/// One limit as YBZ's progress bar, its percentage and when it resets. White however full:
/// red only once the limit has actually run out.
struct LimitMeter: View {
    let label: String
    let window: RateLimitWindow?
    var width: CGFloat = 108

    var body: some View {
        let used = window.map { min(max($0.usedPercent, 0), 100) }
        let exhausted = (used ?? 0) >= 100
        VStack(alignment: .leading, spacing: YBZ.Space.s1) {
            HStack(spacing: YBZ.Space.s1) {
                Text(label).ybzText(.micro).foregroundStyle(YBZ.Palette.textMuted)
                Spacer(minLength: 0)
                Text(used.map { "\(Int($0.rounded()))%" } ?? "—").ybzText(.caption, numbers: true)
                    .foregroundStyle(exhausted ? YBZ.Palette.errorText : YBZ.Palette.textPrimary)
            }
            YBZProgressBar(value: (used ?? 0) / 100, isError: exhausted)
            Text(window?.resetsAt.map { "resets \(Format.until($0))" } ?? (used == nil ? "not seen yet" : "fresh"))
                .ybzText(.caption, numbers: true).foregroundStyle(YBZ.Palette.textMuted).lineLimit(1)
        }
        .frame(width: width)
        // A gauge, read as one: "Week limit, 42% used, resets in 3 days".
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) limit")
        .accessibilityValue(used.map { "\(Int($0.rounded()))% used" + (window?.resetsAt.map { ", resets in \(Spoken.duration($0.timeIntervalSinceNow))" } ?? "") }
                            ?? "Not seen yet")
    }
}

/// Initials on a glass circle. YBZ is monochrome, so accounts are told apart by their
/// initials and names, not by a colour.
struct AccountAvatar: View {
    let identity: AccountIdentity
    var size: CGFloat = 32

    var body: some View {
        Circle()
            .fill(YBZ.Glass.active)
            .overlay(Circle().strokeBorder(YBZ.Glass.inputEdge, lineWidth: YBZ.Size.hairline))
            .overlay(Text(initials).ybzText(size >= 36 ? .tab : .label).foregroundStyle(YBZ.Palette.textPrimary))
            .frame(width: size, height: size)
    }

    private var initials: String {
        let words = identity.displayName.split(whereSeparator: { $0 == " " || $0 == "." || $0 == "@" })
        return String(words.prefix(2).compactMap(\.first)).uppercased()
    }
}
