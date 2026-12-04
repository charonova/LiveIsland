import AppKit
import LiveIslandCore
import SwiftUI

/// Settings › Accounts: every Claude Code and Codex account in one place. A switch picks the
/// tool; claude-swap runs the Claude accounts and ccswap the Codex ones. Each has the same
/// three tabs: its accounts as cards, its automatic switching, and a console with every
/// command's output and every switch as it happens.
struct AccountsSettingsPage: View {
    @EnvironmentObject private var model: IslandModel
    @EnvironmentObject private var navigation: SettingsNavigation

    var body: some View {
        VStack(alignment: .leading, spacing: YBZ.Space.s4) {
            HStack(spacing: YBZ.Space.s4) {
                SettingsIcon(symbol: SettingsSection.accounts.symbol, size: YBZ.Space.s10)
                VStack(alignment: .leading, spacing: YBZ.Space.s1) {
                    Text("Accounts").ybzText(.heading).foregroundStyle(YBZ.Palette.textPrimary)
                    Text("Switched by hand, or before one runs out").ybzText(.body).foregroundStyle(YBZ.Palette.textMuted)
                }
                Spacer(minLength: YBZ.Space.s3)
                ProviderSwitch(selection: $navigation.accountsKind,
                               counts: [.claude: model.claudeSwap.accounts?.count ?? model.accounts.count,
                                        .codex: model.codexSwap.accounts?.count ?? model.codexAccounts.count])
            }
            switch navigation.accountsKind {
            case .codex:
                SwapToolPage(tool: model.codexSwap, kind: .codex, signedIn: model.codexAccounts.first(where: \.isActive)?.identity.email) {
                    CodexBanners(swap: model.codexSwap)
                } accounts: {
                    CodexCards(swap: model.codexSwap)
                } consoleActions: {
                    EmptyView()
                }
            default:
                SwapToolPage(tool: model.claudeSwap, kind: .claude, signedIn: model.accounts.first(where: \.isActive)?.identity.email) {
                    ClaudeBanners(swap: model.claudeSwap)
                } accounts: {
                    ClaudeCards(swap: model.claudeSwap)
                } consoleActions: {
                    Button("Dashboard") { model.claudeSwap.openDashboard() }.buttonStyle(.ybzGhost).help("claude-swap's own dashboard, in Terminal")
                }
            }
        }
        .padding(.horizontal, YBZ.Space.s6)
        .padding(.top, YBZ.Space.s5)
        .padding(.bottom, YBZ.Space.s4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

enum AccountsTab: String, CaseIterable {
    case accounts, automatic, console

    var title: String { rawValue.capitalized }

    var symbol: String {
        switch self {
        case .accounts: return "person.2"
        case .automatic: return "arrow.triangle.2.circlepath"
        case .console: return "terminal"
        }
    }
}

// MARK: - The two tools

/// What the page needs from claude-swap's and ccswap's controllers.
@MainActor
protocol SwapTool: ObservableObject {
    var executable: String? { get }
    var version: String? { get }
    var newerVersion: String? { get }
    var busy: String? { get }
    var auto: ClaudeSwapController.Auto { get }
    var lastEvent: (summary: String, at: Date)? { get }
    var entries: [ClaudeSwapController.Entry] { get }
    var adding: String? { get }
    var autoSwitch: Bool { get set }
    var consoleInput: String { get set }
    var newAccountName: String { get set }
    var showChecks: Bool { get set }
    var isVisible: Bool { get set }
    var accountCount: Int? { get }
    var activeName: String? { get }
    var info: SwapToolInfo { get }
    func install() async
    func upgrade() async
    func refresh() async
    func switchToBest() async
    func addCurrent() async
    func addAccount()
    func runConsole() async
    func clearConsole()
    func setting(_ key: String) -> ClaudeSwapSetting?
    func setSetting(_ key: String, _ value: String) async
    /// Whether the sign-in being waited on can be called off, and calling it off.
    var canCancelAdding: Bool { get }
    func cancelAdding()
}

extension SwapTool {
    var canCancelAdding: Bool { false }
    func cancelAdding() {}
}

/// How a tool introduces itself on the page.
struct SwapToolInfo {
    struct Field {
        enum Kind { case number(unit: String, placeholder: String), choice([(value: String, label: String)], fallback: String) }
        let key: String
        let title: String
        let kind: Kind
    }

    let name: String
    let prompt: String
    let repository: String
    let pitch: String
    let consoleHint: String
    let autoDetail: String
    let fields: [Field]
    let terms: String
    let addCurrentTitle: String
    let signInHelp: String
}

extension ClaudeSwapController: SwapTool {
    var canCancelAdding: Bool { waitingForSignIn }
    var accountCount: Int? { accounts?.count }
    var activeName: String? { accounts?.first(where: \.isActive)?.name }
    var info: SwapToolInfo {
        SwapToolInfo(
            name: "claude-swap", prompt: "cswap", repository: "https://github.com/realiti4/claude-swap",
            pitch: "claude-swap keeps each Claude account's login and puts the one in use in place. LiveIsland installs it, runs it and shows what it says; it never reads a login itself.",
            consoleHint: "list · status · config list · threshold 2 85",
            autoDetail: "Every minute, claude-swap checks each account and moves Claude Code to the one with the most room before the one in use runs out. Running sessions follow within about 30 seconds.",
            fields: [
                // claude-swap's threshold is the line for every limit, unless the week has its
                // own: with no account on a 5-hour limit, it's the week's line.
                .init(key: "autoswitch.threshold",
                      title: ClaudeSwapAccount.anyHasFiveHourLimit(accounts ?? []) == false ? "Switch at" : "Switch at (5 hours)",
                      kind: .number(unit: "%", placeholder: "90")),
                .init(key: "autoswitch.weeklyThreshold", title: "Switch at (week)", kind: .number(unit: "%", placeholder: "same")),
                .init(key: "autoswitch.cooldownSeconds", title: "Wait between switches", kind: .number(unit: "s", placeholder: "300")),
                .init(key: "autoswitch.strategy", title: "Pick the account with",
                      kind: .choice([("best", "The most room"), ("consume-first", "The soonest weekly reset")], fallback: "best")),
            ],
            terms: "Anthropic's Consumer Terms forbid “bypassing any of our systems or protective measures”, and Claude Code's limits assume “ordinary, individual usage”. Anthropic doesn't say whether switching your own accounts automatically counts; if it decides it does, it could act on these accounts. Accounts that bill an API key stay out unless you change claude-swap's settings.",
            addCurrentTitle: "Add the account Claude Code uses now",
            signInHelp: "Opens Claude Code's sign-in in a folder of its own; the account in use stays as it is. Don't sign those folders out later: that cancels claude-swap's login too.")
    }
}

extension CodexSwapController: SwapTool {
    var accountCount: Int? { accounts?.count }
    var activeName: String? { accounts?.first(where: \.isActive)?.email }
    var info: SwapToolInfo {
        SwapToolInfo(
            name: "ccswap", prompt: "ccswap codex", repository: "https://github.com/errhythm/ccswap",
            pitch: "ccswap keeps each Codex account's login and puts the one in use in ~/.codex/auth.json. LiveIsland runs only its Codex commands, with its data in LiveIsland's own folder, so claude-swap and your Claude accounts stay as they are.",
            consoleHint: "list · status · usage · switch 2 · auto --once --dry-run",
            autoDetail: "Every minute, ccswap checks each Codex account and moves Codex to the one with the most room before the one in use runs out. Codex reads its login when it starts: restart a running session (codex resume) to use the new account.",
            fields: [
                .init(key: "autoswitch.threshold", title: "Switch at", kind: .number(unit: "%", placeholder: "90")),
                .init(key: "autoswitch.intervalSeconds", title: "Check every", kind: .number(unit: "s", placeholder: "60")),
                .init(key: "autoswitch.cooldownSeconds", title: "Wait between switches", kind: .number(unit: "s", placeholder: "300")),
            ],
            terms: "OpenAI's terms don't say whether switching your own accounts automatically is allowed; if OpenAI decides it isn't, it could act on these accounts. These settings are ccswap's own, apart from claude-swap's.",
            addCurrentTitle: "Add the account Codex uses now",
            signInHelp: "Opens codex login in a folder of its own, adds the account to ccswap, then deletes the folder; the account in use stays as it is. Avoid codex logout on these accounts: it cancels the login.")
    }
}

// MARK: - One tool's page

private struct SwapToolPage<Tool: SwapTool, Banners: View, Accounts: View, ConsoleActions: View>: View {
    @EnvironmentObject private var model: IslandModel
    @EnvironmentObject private var navigation: SettingsNavigation
    @ObservedObject var tool: Tool
    let kind: AgentKind
    /// The account the agent is signed in to now, which setting up adds.
    let signedIn: String?
    @ViewBuilder var banners: Banners
    @ViewBuilder var accounts: Accounts
    @ViewBuilder var consoleActions: ConsoleActions

    var body: some View {
        VStack(alignment: .leading, spacing: YBZ.Space.s4) {
            StatusCard(tool: tool, kind: kind)
            if tool.executable != nil {
                TabStrip(selection: $navigation.accountsTab, running: isRunning)
                switch navigation.accountsTab {
                case .accounts:
                    ScrollView {
                        VStack(alignment: .leading, spacing: YBZ.Space.s3) {
                            banners
                            // One column in a normal window, more when it's wide.
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 400), spacing: YBZ.Space.s3, alignment: .top)], spacing: YBZ.Space.s3) {
                                accounts
                                AddAccountCard(tool: tool)
                            }
                            diagnostics
                        }
                        .padding(.bottom, YBZ.Space.s2)
                    }
                    .scrollIndicators(.automatic)

                case .automatic:
                    AutomaticTab(tool: tool)
                case .console:
                    ConsoleTab(tool: tool) { consoleActions }
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: YBZ.Space.s3) {
                        SetUpCard(tool: tool, kind: kind, signedIn: signedIn)
                        diagnostics
                    }
                }
            }
        }
        .onAppear { tool.isVisible = true }
        .onDisappear { tool.isVisible = false }
    }

    private var isRunning: Bool {
        if case .running = tool.auto { return true }
        return false
    }

    private var diagnostics: some View {
        DiagnosticsCard(diagnostics: navigation.diagnostics, claude: model.claudeSwap, codex: model.codexSwap)
    }
}

/// The tool, its version and its automatic switching, at a glance.
private struct StatusCard<Tool: SwapTool>: View {
    @EnvironmentObject private var navigation: SettingsNavigation
    @ObservedObject var tool: Tool
    let kind: AgentKind

    var body: some View {
        let info = tool.info
        HStack(spacing: YBZ.Space.s4) {
            AgentAvatar(kind: kind, state: .idle, size: YBZ.Space.s10)
            VStack(alignment: .leading, spacing: YBZ.Space.s1) {
                HStack(spacing: YBZ.Space.s2) {
                    Text(info.name).ybzText(.title).foregroundStyle(YBZ.Palette.textPrimary)
                    if let version = tool.version { YBZBadge(text: version) }
                    if let newer = tool.newerVersion, tool.busy == nil { YBZBadge(text: "\(newer) available") }
                }
                Text(summary).ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted).lineLimit(2)
            }
            Spacer(minLength: YBZ.Space.s3)
            if let busy = tool.busy {
                ProgressView().controlSize(.small)
                Text(busy).ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted).lineLimit(1)
            } else if tool.executable != nil {
                if let newer = tool.newerVersion {
                    Button("Update to \(newer)") { Task { await tool.upgrade() } }.buttonStyle(.ybzGhost)
                }
                AutoPill(tool: tool)
                SwiftUI.Menu {
                    // Runs the update whether or not a newer version was announced: it says
                    // in the console what it found.
                    Button("Check for Updates") {
                        navigation.accountsTab = .console
                        Task { await tool.upgrade() }
                    }
                    if let url = URL(string: tool.info.repository) {
                        Button("\(tool.info.name) on GitHub") { NSWorkspace.shared.open(url, configuration: NSWorkspace.OpenConfiguration()) }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.system(size: YBZ.Size.iconButton, weight: .medium))
                        .foregroundStyle(YBZ.Palette.textTertiary)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .help("Update \(tool.info.name), or open its page")
                .accessibilityLabel("More for \(tool.info.name)")
            }
        }
        .ybzGlassCard(padding: YBZ.Space.s5)
    }

    private var summary: String {
        guard tool.executable != nil else { return "Not installed yet" }
        let count = tool.accountCount.map { Spoken.count($0, "account", "accounts") } ?? "Reading accounts…"
        let active = tool.activeName.map { " · on \($0)" } ?? ""
        let auto: String
        switch tool.auto {
        case .off: auto = ""
        case .running: auto = tool.lastEvent.map { "\n\($0.summary)" } ?? "\nAutomatic switching is on"
        case .restarting(let at, let why): auto = "\n\(why), again at \(at.formatted(date: .omitted, time: .shortened))"
        }
        return count + active + auto
    }
}

/// Automatic switching, on or off, with a live dot. On is a brighter fill and a solid dot; off
/// is an outline and a hollow one: brightness says it, not green.
private struct AutoPill<Tool: SwapTool>: View {
    @ObservedObject var tool: Tool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: YBZ.Radius.tab, style: .continuous)
        Button { tool.autoSwitch.toggle() } label: {
            HStack(spacing: YBZ.Space.s2) {
                AutoDot(auto: tool.auto)
                Text(tool.autoSwitch ? "Auto on" : "Auto off").ybzText(.tab)
            }
            .padding(.horizontal, YBZ.Space.s3).frame(height: YBZ.Space.s8 - YBZ.Space.s1)
            .background(tool.autoSwitch ? YBZ.Glass.active : .clear, in: shape)
            .overlay(shape.strokeBorder(tool.autoSwitch ? YBZ.Palette.textMuted : YBZ.Glass.inputEdge, lineWidth: YBZ.Size.hairline))
            .foregroundStyle(tool.autoSwitch ? YBZ.Palette.textPrimary : YBZ.Palette.textMuted)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .help(tool.autoSwitch ? "\(tool.info.name) switches before an account runs out. Click to turn off." : "Let \(tool.info.name) switch before an account runs out")
    }
}

/// The `auto` loop's state as a dot: solid while it runs, a ring while it waits to restart,
/// a dim dot when it's off.
private struct AutoDot: View {
    let auto: ClaudeSwapController.Auto

    var body: some View {
        Group {
            switch auto {
            case .off: Circle().fill(YBZ.Palette.iconInactive)
            case .running: Circle().fill(YBZ.Palette.iconActive)
            case .restarting: Circle().strokeBorder(YBZ.Palette.iconActive, lineWidth: YBZ.Size.hairline + YBZ.Size.hairline / 2)
            }
        }
        .frame(width: YBZ.Space.s2, height: YBZ.Space.s2)
        .accessibilityHidden(true)
    }
}

/// Before the tool is installed: what it does, the steps one button takes, and what they print.
private struct SetUpCard<Tool: SwapTool>: View {
    @ObservedObject var tool: Tool
    let kind: AgentKind
    let signedIn: String?

    var body: some View {
        let info = tool.info
        VStack(alignment: .leading, spacing: YBZ.Space.s5) {
            HStack(alignment: .top, spacing: YBZ.Space.s4) {
                SettingsIcon(symbol: "arrow.left.arrow.right", size: YBZ.Space.s10)
                VStack(alignment: .leading, spacing: YBZ.Space.s1) {
                    Text("Set up \(info.name)").ybzText(.title).foregroundStyle(YBZ.Palette.textPrimary)
                    Text("It switches your \(kind.displayName) accounts, by hand or before one runs out. One click installs it and adds your account.")
                        .ybzText(.body).foregroundStyle(YBZ.Palette.textMuted)
                }
            }
            VStack(alignment: .leading, spacing: YBZ.Space.s3) {
                SetUpStep(state: uvState, title: PythonTools.installer.map { "\($0) is ready" } ?? "Install uv",
                          detail: PythonTools.installer == nil ? "The installer for Python tools, from docs.astral.sh/uv, into ~/.local/bin" : "It installs \(info.name)")
                SetUpStep(state: toolState, title: "Install \(info.name)", detail: "MIT, from \(info.repository.replacingOccurrences(of: "https://", with: ""))")
                SetUpStep(state: accountState, title: signedIn.map { "Add \($0)" } ?? "Add your account",
                          detail: signedIn != nil ? "The account \(kind.displayName) uses now" : "Sign in to \(kind.displayName) first, or add accounts afterwards with Sign In…")
            }
            HStack(spacing: YBZ.Space.s3) {
                Button(lastFailed ? "Try Again" : "Install and Set Up") { Task { await tool.install() } }
                    .buttonStyle(.ybzPrimary)
                    .disabled(tool.busy != nil)
                if let busy = tool.busy {
                    ProgressView().controlSize(.small)
                    Text(busy).ybzText(.body).foregroundStyle(YBZ.Palette.textMuted)
                }
                Spacer()
                Button("About \(info.name)") { if let url = URL(string: info.repository) { NSWorkspace.shared.open(url, configuration: NSWorkspace.OpenConfiguration()) } }
                    .buttonStyle(.ybzGhost)
            }
            if !tool.entries.isEmpty {
                VStack(alignment: .leading, spacing: YBZ.Space.s2) {
                    ForEach(tool.entries.suffix(6)) { ConsoleLine(entry: $0) }
                }
                .ybzText(.code)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(YBZ.Space.s3)
                .modifier(ConsoleWell())
                .textSelection(.enabled)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(Card(padding: YBZ.Space.s6))
    }

    /// Whether the last command or note failed: an error earlier, followed by something that
    /// worked, no longer asks to try again. Automatic switching's events don't count.
    private var lastFailed: Bool {
        tool.entries.last(where: { $0.kind != .event && !$0.isRunning })?.isError == true
    }

    private var uvState: SetUpStep.State {
        if PythonTools.installer != nil { return .done }
        return tool.busy?.contains("uv") == true ? .running : .todo
    }

    private var toolState: SetUpStep.State {
        if tool.executable != nil { return .done }
        return tool.busy?.contains(tool.info.name) == true ? .running : .todo
    }

    private var accountState: SetUpStep.State {
        tool.busy?.hasPrefix("Adding") == true ? .running : .todo
    }
}

private struct SetUpStep: View {
    enum State { case todo, running, done }
    let state: State
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: YBZ.Space.s3) {
            Group {
                switch state {
                case .done: Image(systemName: "checkmark.circle.fill").foregroundStyle(YBZ.Palette.iconActive)
                case .running: ProgressView().controlSize(.small)
                case .todo: Image(systemName: "circle").foregroundStyle(YBZ.Palette.iconInactive)
                }
            }
            .font(.system(size: YBZ.Size.iconButton))
            .frame(width: YBZ.Size.iconMedium, height: YBZ.Size.iconMedium)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(state == .done ? "Done" : state == .running ? "In progress" : "To do")
            VStack(alignment: .leading, spacing: YBZ.Space.half) {
                Text(title).ybzText(.tab).foregroundStyle(state == .done ? YBZ.Palette.textMuted : YBZ.Palette.textPrimary)
                Text(detail).ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted)
            }
        }
    }
}

/// Accounts · Automatic · Console.
private struct TabStrip: View {
    @Binding var selection: AccountsTab
    let running: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: YBZ.Space.half) {
            ForEach(AccountsTab.allCases, id: \.self) { tab in
                let selected = selection == tab
                Button { selection = tab } label: {
                    HStack(spacing: YBZ.Space.s2) {
                        Image(systemName: tab.symbol).font(.system(size: YBZ.Size.iconSmall, weight: .medium))
                        Text(tab.title).ybzText(.tab)
                        if tab == .automatic && running {
                            Circle().fill(YBZ.Palette.iconActive).frame(width: YBZ.Space.s1 + YBZ.Space.half, height: YBZ.Space.s1 + YBZ.Space.half)
                        }
                    }
                    .padding(.horizontal, YBZ.Space.s3).frame(height: YBZ.Space.s8 - YBZ.Space.s1)
                    .frame(maxWidth: .infinity)
                    .background(YBZSegmentFill(isSelected: selected))
                    .foregroundStyle(selected ? YBZ.Palette.textPrimary : YBZ.Palette.textMuted)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3) // YBZ's segmented track padding.
        .ybzInset(radius: YBZ.Radius.control)
        .animation(YBZ.Timing.reduced(YBZ.Timing.tab, reduceMotion), value: selection)
    }
}

/// Claude Code | Codex, each with how many accounts it has.
private struct ProviderSwitch: View {
    @Binding var selection: AgentKind
    let counts: [AgentKind: Int]

    var body: some View {
        HStack(spacing: YBZ.Space.half) {
            ForEach([AgentKind.claude, .codex], id: \.self) { kind in
                let selected = selection == kind
                Button { selection = kind } label: {
                    HStack(spacing: YBZ.Space.s2) {
                        AgentGlyph(kind: kind, size: 9).frame(width: YBZ.Size.iconSmall, height: YBZ.Size.iconSmall)
                        Text(kind.displayName).ybzText(.tab).lineLimit(1).fixedSize()
                        Text("\(counts[kind] ?? 0)").ybzText(.micro, numbers: true)
                            .foregroundStyle(selected ? YBZ.Palette.textSecondary : YBZ.Palette.textMuted)
                    }
                    .padding(.horizontal, YBZ.Space.s3).frame(height: YBZ.Space.s8 - YBZ.Space.s1)
                    .background(YBZSegmentFill(isSelected: selected))
                    .foregroundStyle(selected ? YBZ.Palette.textPrimary : YBZ.Palette.textMuted)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(kind.displayName)
                .accessibilityValue(Spoken.count(counts[kind] ?? 0, "account", "accounts"))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3) // YBZ's segmented track padding.
        .ybzInset(radius: YBZ.Radius.control)
        .fixedSize()
    }
}

// MARK: - Accounts tab

/// One account as a card: who, its limits, and what can be done with it.
private struct AccountCard<Menu: View>: View {
    let number: Int
    let identity: AccountIdentity
    let subtitle: String?
    /// Each tag's text, and whether it's an error (a login that stopped working).
    let tags: [(String, Bool)]
    /// The limits it reports: 5 hours only when it has that limit, the week, models' weeks.
    let windows: [RateLimitWindow]
    let note: (text: String, isProblem: Bool)?
    let isActive: Bool
    let isBest: Bool
    let busy: Bool
    let onSwitch: () -> Void
    @ViewBuilder var menu: Menu

    var body: some View {
        VStack(alignment: .leading, spacing: YBZ.Space.s4) {
            HStack(spacing: YBZ.Space.s3) {
                AccountAvatar(identity: identity, size: YBZ.Space.s8 + YBZ.Space.s1)
                    .overlay(alignment: .bottomTrailing) {
                        // The number on the account in use is inverted (YBZ's action colours).
                        Text("\(number)").ybzText(.micro, numbers: true)
                            .foregroundStyle(isActive ? YBZ.Palette.actionText : YBZ.Palette.textSecondary)
                            .frame(width: YBZ.Space.s4, height: YBZ.Space.s4)
                            .background(Circle().fill(isActive ? YBZ.Palette.actionBackground : YBZ.Palette.stateActive))
                            .overlay(Circle().strokeBorder(YBZ.Palette.surfaceChrome, lineWidth: YBZ.Size.hairline))
                            .offset(x: YBZ.Space.s1, y: YBZ.Space.s1)
                    }
                VStack(alignment: .leading, spacing: YBZ.Space.s1) {
                    HStack(spacing: YBZ.Space.s2) {
                        Text(identity.displayName).ybzText(.tab).foregroundStyle(YBZ.Palette.textPrimary).lineLimit(1)
                        ForEach(Array(tags.enumerated()), id: \.offset) { _, tag in YBZBadge(text: tag.0, isError: tag.1) }
                    }
                    if let subtitle { Text(subtitle).ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted).lineLimit(1) }
                }
                Spacer(minLength: YBZ.Space.s2)
                if isActive {
                    Label("In use", systemImage: "checkmark.circle.fill").ybzText(.tab).foregroundStyle(YBZ.Palette.textPrimary)
                } else {
                    Button(isBest ? "Switch ★" : "Switch", action: onSwitch)
                        .buttonStyle(YBZButtonStyle(kind: isBest ? .primary : .ghost))
                        .disabled(busy)
                        .help(isBest ? "The account with the most room" : "Use this account")
                }
                SwiftUI.Menu { menu } label: {
                    Image(systemName: "ellipsis").font(.system(size: YBZ.Size.iconButton, weight: .medium))
                        .foregroundStyle(YBZ.Palette.textTertiary)
                }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .frame(width: YBZ.Space.s6)
                    .accessibilityLabel("More for this account")
            }
            HStack(spacing: YBZ.Space.s5) {
                if windows.isEmpty {
                    UsageBar(label: "Week", window: nil)
                }
                ForEach(windows) { window in
                    UsageBar(label: window.shortLabel, window: window)
                }
            }
            if let note {
                Label(note.text, systemImage: note.isProblem ? "exclamationmark.triangle" : "info.circle")
                    .ybzText(.caption).foregroundStyle(note.isProblem ? YBZ.Palette.textPrimary : YBZ.Palette.textMuted).lineLimit(2)
            }
        }
        .modifier(Card(padding: YBZ.Space.s5, highlight: isActive ? .strong : isBest ? .soft : nil))
    }
}

/// A limit as a bar that takes the room it's given.
struct UsageBar: View {
    let label: String
    let window: RateLimitWindow?

    var body: some View {
        let used = window.map { min(max($0.usedPercent, 0), 100) }
        VStack(alignment: .leading, spacing: YBZ.Space.s1) {
            HStack {
                Text(label).ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted)
                Spacer(minLength: YBZ.Space.s2)
                Text(used.map { "\(Int($0.rounded()))%" } ?? "–").ybzText(.tab, numbers: true).foregroundStyle(YBZ.Palette.textPrimary)
            }
            // Red only once the limit has actually run out, never for "almost".
            YBZProgressBar(value: (used ?? 0) / 100, isError: (used ?? 0) >= 100)
            Text(window?.resetsAt.map { "resets \(TaskTime.short($0))" } ?? (used == nil ? "not read yet" : " "))
                .ybzText(.caption, numbers: true).foregroundStyle(YBZ.Palette.textMuted).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct AddAccountCard<Tool: SwapTool>: View {
    @ObservedObject var tool: Tool

    var body: some View {
        VStack(alignment: .leading, spacing: YBZ.Space.s3) {
            Label("Add an account", systemImage: "person.crop.circle.badge.plus").ybzText(.tab).foregroundStyle(YBZ.Palette.textPrimary)
            HStack(spacing: YBZ.Space.s2) {
                TextField("", text: $tool.newAccountName, prompt: Text("A name for it, like Work").foregroundStyle(YBZ.Palette.textDisabled))
                    .textFieldStyle(.plain)
                    .ybzText(.body)
                    .foregroundStyle(YBZ.Palette.textPrimary)
                    .padding(.horizontal, YBZ.Space.s3)
                    .frame(height: YBZ.Space.s8)
                    .modifier(FieldWell())
                    .onSubmit { tool.addAccount() }
                Button("Sign In…") { tool.addAccount() }
                    .buttonStyle(.ybzPrimary)
                    .disabled(tool.newAccountName.trimmingCharacters(in: .whitespaces).isEmpty || tool.adding != nil)
            }
            if let adding = tool.adding {
                HStack(spacing: YBZ.Space.s2) {
                    ProgressView().controlSize(.small)
                    Text(adding).ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted).lineLimit(2)
                    Spacer(minLength: YBZ.Space.s2)
                    // Closing Terminal doesn't end the wait: this does, at once.
                    if tool.canCancelAdding {
                        Button("Cancel") { tool.cancelAdding() }.buttonStyle(.ybzGhost)
                            .help("Stop waiting for this sign-in")
                    }
                }
            } else if let outcome = SignInOutcome.latest(in: tool.entries) {
                // A failed sign-in is a real error; done and cancelled differ by brightness.
                Label(outcome.text, systemImage: outcome.isError ? "exclamationmark.triangle.fill" : outcome.isCancelled ? "xmark.circle" : "checkmark.circle.fill")
                    .ybzText(.caption)
                    .foregroundStyle(outcome.isError ? YBZ.Palette.errorText : outcome.isCancelled ? YBZ.Palette.textMuted : YBZ.Palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .privacySensitive()
            }
            Text(tool.info.signInHelp).ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: YBZ.Space.s2) {
                Button(tool.info.addCurrentTitle) { Task { await tool.addCurrent() } }.buttonStyle(.ybzGhost)
                Spacer()
                Button { Task { await tool.switchToBest() } } label: { Label("Switch to the best one", systemImage: "star") }
                    .buttonStyle(.ybzGhost)
                    .disabled((tool.accountCount ?? 0) < 2 || tool.busy != nil)
                Button { Task { await tool.refresh() } } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.ybzIcon).help("Ask \(tool.info.name) again")
                    .accessibilityLabel("Refresh")
            }
        }
        .padding(YBZ.Space.s5)
        .background(RoundedRectangle(cornerRadius: YBZ.Radius.card, style: .continuous)
            .strokeBorder(YBZ.Glass.inputEdge, style: StrokeStyle(lineWidth: YBZ.Size.hairline, dash: [YBZ.Space.s1, YBZ.Space.s1])))
    }
}

/// How the last sign-in ended, read from the console's notes, shown under Sign In… for a few
/// minutes: "Added Work to claude-swap.", a failure, or the person's own Cancel.
struct SignInOutcome {
    let text: String
    let isError: Bool
    let isCancelled: Bool

    /// How long the line stays.
    static let shownFor: TimeInterval = 300

    static func latest(in entries: [ClaudeSwapController.Entry], now: Date = Date()) -> SignInOutcome? {
        guard let entry = entries.last(where: { $0.kind == .note }), now.timeIntervalSince(entry.at) < shownFor else { return nil }
        let title = entry.title
        if title.hasPrefix("Added \u{201C}") { return SignInOutcome(text: title, isError: false, isCancelled: false) }
        if title.hasPrefix("Stopped") { return SignInOutcome(text: title, isError: false, isCancelled: true) }
        if title.contains("couldn't add \u{201C}") || title.contains("wasn't signed in within") {
            return SignInOutcome(text: title, isError: true, isCancelled: false)
        }
        return nil
    }
}

/// A heads-up above the accounts, with its buttons.
private struct Banner<Actions: View>: View {
    let symbol: String
    let title: String
    let text: String
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(alignment: .top, spacing: YBZ.Space.s3) {
            Image(systemName: symbol).font(.system(size: YBZ.Size.iconButton, weight: .medium))
                .foregroundStyle(YBZ.Palette.iconActive).frame(width: YBZ.Space.s5)
            VStack(alignment: .leading, spacing: YBZ.Space.s1) {
                Text(title).ybzText(.tab).foregroundStyle(YBZ.Palette.textPrimary)
                Text(text).ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: YBZ.Space.s2)
            HStack(spacing: YBZ.Space.s2) { actions }
        }
        .modifier(Card(padding: YBZ.Space.s4))
    }
}

private struct ClaudeBanners: View {
    @ObservedObject var swap: ClaudeSwapController

    var body: some View {
        if swap.menuBarServiceInstalled {
            Banner(symbol: "exclamationmark.triangle", title: "claude-swap's menu bar app starts at login",
                   text: "If it switches automatically too, turn that off there, so only one of them switches.") { EmptyView() }
        }
        // A stand-in claude-swap (LIVEISLAND_CSWAP) is a test: this Mac's old copies aren't its business.
        if swap.hasLegacyLogins, ProcessInfo.processInfo.environment["LIVEISLAND_CSWAP"] == nil {
            Banner(symbol: "key", title: "Old login copies in your Keychain",
                   text: "Earlier versions kept a copy of each Claude login under “LiveIsland: Claude login”. claude-swap does the switching now.") {
                Button("Delete…") {
                    if Prompt.confirm(title: "Delete LiveIsland's old login copies?",
                                      message: "This removes only the “LiveIsland: Claude login” items from your Keychain. Claude Code's own login and claude-swap's accounts stay as they are.",
                                      button: "Delete") {
                        Task { await swap.deleteLegacyLogins() }
                    }
                }
                .buttonStyle(.ybzDestructive)
            }
        }
    }
}

private struct CodexBanners: View {
    @ObservedObject var swap: CodexSwapController

    var body: some View {
        if swap.legacyLogins > 0, ProcessInfo.processInfo.environment["LIVEISLAND_CCSWAP"] == nil {
            Banner(symbol: "key", title: Spoken.plural(swap.legacyLogins, one: "1 saved Codex login from an earlier version",
                                         other: "\(swap.legacyLogins) saved Codex logins from an earlier version"),
                   text: "ccswap does the switching now: add them to it, then delete LiveIsland's copies.") {
                Button("Add to ccswap") { Task { await swap.importLegacyLogins() } }.buttonStyle(.ybzGhost).disabled(swap.busy != nil)
                Button("Delete…") {
                    if Prompt.confirm(title: "Delete LiveIsland's saved Codex logins?",
                                      message: "This removes only LiveIsland's own copies. Codex's login and ccswap's accounts stay as they are.",
                                      button: "Delete") {
                        swap.deleteLegacyLogins()
                    }
                }
                .buttonStyle(.ybzDestructive)
            }
        }
    }
}

private struct ClaudeCards: View {
    @EnvironmentObject private var model: IslandModel
    @ObservedObject var swap: ClaudeSwapController

    var body: some View {
        if let accounts = swap.accounts {
            if accounts.isEmpty { EmptyAccounts(text: "claude-swap has no accounts yet. Add the one Claude Code uses now, then the others.") }
            ForEach(accounts, id: \.number) { account in
                AccountCard(number: account.number,
                            identity: AccountIdentity(accountUUID: "", email: account.email, name: account.alias),
                            subtitle: account.alias != nil ? account.email : account.organizationName,
                            tags: tags(account), windows: account.windows, note: note(account),
                            isActive: account.isActive, isBest: model.bestAccount?.claudeSwapNumber == account.number,
                            busy: swap.busy != nil,
                            onSwitch: { Task { await swap.switchTo(account.number) } }) {
                    menu(account, count: accounts.count)
                }
            }
        } else {
            Loading(text: "Asking claude-swap…")
        }
    }

    private func tags(_ account: ClaudeSwapAccount) -> [(String, Bool)] {
        var tags: [(String, Bool)] = []
        if account.isDisabled { tags.append(("Out of rotation", false)) }
        if account.needsLogin { tags.append(("Sign in again", true)) }
        if let threshold = account.threshold { tags.append(("at \(Int(threshold))%", false)) }
        return tags
    }

    private func note(_ account: ClaudeSwapAccount) -> (String, Bool)? {
        if let error = account.usageError { return ("Couldn't read its usage: \(error)", true) }
        if account.willLastToReset == false, let runsOut = account.projectedExhaustionAt, runsOut > Date() {
            return ("At this pace its week runs out \(TaskTime.text(runsOut))", true)
        }
        return nil
    }

    @ViewBuilder private func menu(_ account: ClaudeSwapAccount, count: Int) -> some View {
        Button(account.isDisabled ? "Back in Automatic Rotation" : "Keep Out of Automatic Rotation") {
            Task { await swap.setEnabled(account.number, account.isDisabled) }
        }
        Button("Rename…") {
            if let name = Prompt.text(title: "Name for account \(account.number)", message: "A short name; leave it empty to show the email.", value: account.alias ?? "") {
                Task { await swap.setAlias(account.number, name) }
            }
        }
        Button("Switch Point…") {
            if let value = Prompt.text(title: "Switch away from account \(account.number) at", message: "Percent of its limit (50–99.9). Empty uses the default.", value: account.threshold.map { String(Int($0)) } ?? "") {
                Task { await swap.setThreshold(account.number, value) }
            }
        }
        Divider()
        Button("Move Up") { Task { await swap.move(account.number, to: account.number - 1) } }.disabled(account.number <= 1)
        Button("Move Down") { Task { await swap.move(account.number, to: account.number + 1) } }.disabled(account.number >= count)
        Divider()
        Button("Remove from claude-swap…", role: .destructive) {
            if Prompt.confirm(title: "Remove account \(account.number) (\(account.email)) from claude-swap?",
                              message: "claude-swap forgets its saved login. You can add it again later.", button: "Remove") {
                Task { await swap.remove(account.number) }
            }
        }
    }
}

private struct CodexCards: View {
    @EnvironmentObject private var model: IslandModel
    @ObservedObject var swap: CodexSwapController

    var body: some View {
        if let accounts = swap.accounts {
            if accounts.isEmpty { EmptyAccounts(text: "ccswap has no Codex accounts yet. Add the one Codex uses now, then the others.") }
            ForEach(accounts, id: \.number) { account in
                let known = model.codexAccounts.first { $0.ccswapNumber == account.number }
                AccountCard(number: account.number,
                            identity: known?.identity ?? AccountIdentity(accountUUID: "", email: account.email),
                            subtitle: known?.identity.name != nil ? account.email : nil,
                            tags: tags(account),
                            windows: [known?.fiveHour ?? account.fiveHour, known?.sevenDay ?? account.weekly].compactMap { $0 },
                            note: note(account), isActive: account.isActive,
                            isBest: model.bestCodexAccount?.ccswapNumber == account.number,
                            busy: swap.busy != nil,
                            onSwitch: { Task { await swap.switchTo(account.number) } }) {
                    if let banked = account.bankedResets, banked > 0 {
                        Button("Redeem a Banked Reset (\(banked) left)…") {
                            if Prompt.confirm(title: "Redeem one of \(account.email)'s banked resets?",
                                              message: "OpenAI resets this account's limits now and uses up one of its \(banked) banked resets.", button: "Redeem") {
                                Task { await swap.redeemReset(account.number) }
                            }
                        }
                        Divider()
                    }
                    Button("Remove from ccswap…", role: .destructive) {
                        if Prompt.confirm(title: "Remove Codex account \(account.number) (\(account.email)) from ccswap?",
                                          message: "ccswap forgets its saved login. You can add it again later.", button: "Remove") {
                            Task { await swap.remove(account.number) }
                        }
                    }
                }
            }
        } else {
            Loading(text: "Asking ccswap…")
        }
    }

    private func tags(_ account: CodexSwapAccount) -> [(String, Bool)] {
        var tags: [(String, Bool)] = []
        if let plan = account.plan { tags.append((plan, false)) }
        if account.authMode == "apikey" { tags.append(("API key", false)) }
        if account.isDisabled { tags.append(("Out of rotation", false)) }
        if account.needsLogin { tags.append(("Sign in again", true)) }
        if account.capturePending { tags.append(("Session running", false)) }
        return tags
    }

    private func note(_ account: CodexSwapAccount) -> (String, Bool)? {
        if account.needsLogin { return ("Its login stopped working: sign in to it again, then add it.", true) }
        if let error = account.usageError { return ("Couldn't read its usage: \(error)", true) }
        if let banked = account.bankedResets, banked > 0 { return (Spoken.plural(banked, one: "1 banked reset to redeem, from its menu", other: "\(banked) banked resets to redeem, from its menu"), false) }
        return nil
    }
}

private struct EmptyAccounts: View {
    let text: String

    var body: some View {
        Text(text).ybzText(.body).foregroundStyle(YBZ.Palette.textMuted)
            .frame(maxWidth: .infinity, alignment: .leading).modifier(Card(padding: YBZ.Space.s6))
    }
}

private struct Loading: View {
    let text: String

    var body: some View {
        HStack(spacing: YBZ.Space.s2) { ProgressView().controlSize(.small); Text(text).ybzText(.body).foregroundStyle(YBZ.Palette.textMuted) }
            .frame(maxWidth: .infinity, alignment: .leading).modifier(Card(padding: YBZ.Space.s6))
    }
}

// MARK: - Automatic tab

private struct AutomaticTab<Tool: SwapTool>: View {
    @ObservedObject var tool: Tool

    var body: some View {
        let info = tool.info
        ScrollView {
            VStack(alignment: .leading, spacing: YBZ.Space.s3) {
                VStack(alignment: .leading, spacing: YBZ.Space.s3) {
                    Toggle(isOn: $tool.autoSwitch) {
                        VStack(alignment: .leading, spacing: YBZ.Space.s1) {
                            Text("Switch automatically").ybzText(.tab).foregroundStyle(YBZ.Palette.textPrimary)
                            Text(info.autoDetail).ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .toggleStyle(.switch)
                    HStack(spacing: YBZ.Space.s2) {
                        AutoDot(auto: tool.auto)
                        Text(state).ybzText(.caption, numbers: true).foregroundStyle(YBZ.Palette.textSecondary).lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(Card(padding: YBZ.Space.s6, highlight: tool.autoSwitch ? .strong : nil))

                VStack(spacing: 0) {
                    ForEach(Array(info.fields.enumerated()), id: \.offset) { index, field in
                        if index > 0 { YBZDivider().padding(.leading, YBZ.Space.s6) }
                        FieldRow(tool: tool, field: field)
                    }
                }
                .modifier(Card(padding: 0))

                Label(info.terms, systemImage: "hand.raised")
                    .ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, YBZ.Space.s1)
            }
            .frame(maxWidth: 760, alignment: .leading)
            .padding(.bottom, YBZ.Space.s2)
        }
    }

    private var state: String {
        switch tool.auto {
        case .off: return "Off. Switch accounts on the Accounts tab, or turn it on."
        case .running(let since):
            return "On since \(since.formatted(date: .omitted, time: .shortened))" + (tool.lastEvent.map { " · \($0.summary)" } ?? "")
        case .restarting(let at, let why): return "\(why): starting again at \(at.formatted(date: .omitted, time: .standard))"
        }
    }
}

/// One of the tool's settings, applied when the prompt is confirmed or the choice is made.
private struct FieldRow<Tool: SwapTool>: View {
    @ObservedObject var tool: Tool
    let field: SwapToolInfo.Field

    var body: some View {
        let setting = tool.setting(field.key)
        HStack(spacing: YBZ.Space.s3) {
            Text(field.title).ybzText(.body).foregroundStyle(YBZ.Palette.textPrimary)
            Spacer()
            switch field.kind {
            case .number(let unit, let placeholder):
                let value = setting?.value ?? ""
                Text(value.isEmpty ? placeholder : value + unit).ybzText(.body, numbers: true)
                    .foregroundStyle(setting?.isSet == true ? YBZ.Palette.textPrimary : YBZ.Palette.textMuted)
                if setting?.isSet != true { YBZBadge(text: "default") }
                // A small prompt, so a half-typed value never reaches the tool.
                Button("Change…") {
                    let current = tool.setting(field.key)?.value ?? ""
                    if let value = Prompt.text(title: field.title, message: "Leave it empty for \(tool.info.name)'s default (\(placeholder)).", value: current) {
                        Task { await tool.setSetting(field.key, value) }
                    }
                }
                .buttonStyle(.ybzGhost)
            case .choice(let options, let fallback):
                Picker("", selection: Binding(get: { setting?.value ?? fallback },
                                              set: { value in Task { await tool.setSetting(field.key, value) } })) {
                    ForEach(options, id: \.value) { Text($0.label).tag($0.value) }
                }
                .labelsHidden()
                .fixedSize()
            }
        }
        .padding(.horizontal, YBZ.Space.s6)
        .padding(.vertical, YBZ.Space.s2)
        .frame(minHeight: YBZ.Size.control + YBZ.Space.s2)
    }
}

// MARK: - Console tab

/// Every command LiveIsland ran with its output, and every automatic switch, as text.
private struct ConsoleTab<Tool: SwapTool, Actions: View>: View {
    @ObservedObject var tool: Tool
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: YBZ.Space.s2) {
            HStack(spacing: YBZ.Space.s2) {
                Toggle(isOn: $tool.showChecks) {
                    Text("Show every check").ybzText(.body).foregroundStyle(YBZ.Palette.textSecondary)
                }
                .toggleStyle(.checkbox)
                Spacer()
                actions
                Button("Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(tool.entries.map(ConsoleLine.plain).joined(separator: "\n"), forType: .string)
                }
                Button("Clear") { tool.clearConsole() }
            }
            .buttonStyle(.ybzGhost)
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: YBZ.Space.s2) {
                            if tool.entries.isEmpty {
                                Text("Commands LiveIsland runs, and what \(tool.info.name) answers, show up here.")
                                    .foregroundStyle(YBZ.Palette.textMuted)
                            }
                            ForEach(tool.entries) { entry in
                                ConsoleLine(entry: entry).id(entry.id)
                            }
                        }
                        .ybzText(.code)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(YBZ.Space.s3)
                        .textSelection(.enabled)
                    }
                    .onAppear { if let id = tool.entries.last?.id { proxy.scrollTo(id, anchor: .bottom) } }
                    .onChange(of: tool.entries.last?.id) { _, id in
                        guard let id else { return }
                        withAnimation(Motion.animation(YBZ.Timing.tab)) { proxy.scrollTo(id, anchor: .bottom) }
                    }
                    .onChange(of: tool.entries.last?.output.count) { _, _ in
                        if let id = tool.entries.last?.id { proxy.scrollTo(id, anchor: .bottom) }
                    }
                }
                YBZDivider()
                HStack(spacing: YBZ.Space.s2) {
                    Text(tool.info.prompt).ybzText(.code).fontWeight(.semibold).foregroundStyle(YBZ.Palette.textPrimary)
                    Image(systemName: "chevron.right").font(.system(size: YBZ.Space.s3, weight: .semibold)).foregroundStyle(YBZ.Palette.iconInactive)
                    TextField("", text: $tool.consoleInput, prompt: Text(tool.info.consoleHint).foregroundStyle(YBZ.Palette.textDisabled))
                        .labelsHidden()
                        .textFieldStyle(.plain)
                        .ybzText(.code)
                        .foregroundStyle(YBZ.Palette.textPrimary)
                        .onSubmit { Task { await tool.runConsole() } }
                    Button("Run") { Task { await tool.runConsole() } }
                        .buttonStyle(.ybzGhost)
                        .disabled(tool.consoleInput.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .padding(.horizontal, YBZ.Space.s3)
                .frame(height: YBZ.Size.control)
            }
            .frame(maxHeight: .infinity)
            .modifier(ConsoleWell())
            Text("Runs \(tool.info.name) directly, never through a shell.")
                .ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct ConsoleLine: View {
    let entry: ClaudeSwapController.Entry

    static func plain(_ entry: ClaudeSwapController.Entry) -> String {
        let time = entry.at.formatted(date: .omitted, time: .standard)
        var text = "[\(time)] \(entry.title)"
        if !entry.output.isEmpty { text += "\n" + entry.output.trimmingCharacters(in: .newlines) }
        if let code = entry.exitCode { text += "\n(exit \(code))" }
        return text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: YBZ.Space.s1) {
            HStack(alignment: .firstTextBaseline, spacing: YBZ.Space.s2) {
                Text(entry.at.formatted(date: .omitted, time: .standard)).monospacedDigit().foregroundStyle(YBZ.Palette.textMuted)
                Text(entry.title).foregroundStyle(titleColor)
                    .fontWeight(entry.kind == .command || entry.event == "switch" ? .semibold : .regular)
                Spacer(minLength: YBZ.Space.s1)
                if entry.isRunning {
                    ProgressView().controlSize(.mini)
                } else if let code = entry.exitCode {
                    YBZBadge(text: code == 0 ? "ok" : "exit \(code)", isError: code != 0)
                }
            }
            if !entry.output.isEmpty {
                Text(entry.output.trimmingCharacters(in: .newlines))
                    .foregroundStyle(YBZ.Palette.textSecondary)
                    .padding(.leading, YBZ.Space.s8 * 2)
            }
        }
    }

    /// Commands and switches are the brightest and heaviest; notes and other events a step down;
    /// red only for a failure.
    private var titleColor: Color {
        if entry.isError { return YBZ.Palette.errorText }
        switch entry.kind {
        case .command: return YBZ.Palette.textPrimary
        case .event: return entry.event == "switch" ? YBZ.Palette.textPrimary : YBZ.Palette.textSecondary
        case .note: return YBZ.Palette.textSecondary
        }
    }
}

// MARK: - Small pieces

/// A YBZ card on Liquid Glass (16pt radius, a hairline), its edge brighter when it stands out:
/// `strong` for the account in use or switching that's on, `soft` for the best account.
struct Card: ViewModifier {
    enum Highlight { case strong, soft }
    var padding: CGFloat = YBZ.Space.s6
    var highlight: Highlight?

    func body(content: Content) -> some View {
        content
            .ybzGlassCard(padding: padding)
            .overlay {
                if let highlight {
                    RoundedRectangle(cornerRadius: YBZ.Radius.card, style: .continuous)
                        .strokeBorder(highlight == .strong ? YBZ.Palette.textMuted : YBZ.Glass.inputEdge, lineWidth: YBZ.Size.hairline)
                }
            }
    }
}

/// The console's well: YBZ's recessed ground and input edge, solid, in the system's appearance.
struct ConsoleWell: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: YBZ.Radius.control, style: .continuous)
        content
            .background(YBZ.Palette.bgRecessed, in: shape)
            .overlay(shape.strokeBorder(YBZ.Palette.borderInput, lineWidth: YBZ.Size.hairline))
            .clipShape(shape)
    }
}

/// A YBZ text field's ground: recessed, with the input edge.
private struct FieldWell: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: YBZ.Radius.control, style: .continuous)
        content
            .background(YBZ.Palette.bgRecessed, in: shape)
            .overlay(shape.strokeBorder(YBZ.Palette.borderInput, lineWidth: YBZ.Size.hairline))
    }
}

/// Small native prompts: SwiftUI's own state needs Xcode's plugins here.
enum Prompt {
    static func text(title: String, message: String, value: String) -> String? {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.stringValue = value
        alert.accessoryView = field
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        return alert.runModal() == .alertFirstButtonReturn ? field.stringValue : nil
    }

    static func confirm(title: String, message: String, button: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: button)
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }
}
