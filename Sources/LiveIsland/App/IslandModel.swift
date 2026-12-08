import AppKit
import LiveIslandCore
import os
import SwiftUI

private let log = Logger(subsystem: "com.aissam.liveisland", category: "island")

enum IslandTab: String, CaseIterable, Identifiable {
    case media = "Media"
    case agents = "Agents"
    case activity = "Activity"
    case accounts = "Accounts"

    var id: String { rawValue }

    /// The name people see. `rawValue` is the saved tab order and the `liveisland://open/<tab>`
    /// token, so it must never change when the wording, or the language, does.
    var label: String {
        switch self {
        case .media: return String(localized: "Media")
        case .agents: return String(localized: "Agents")
        case .activity: return String(localized: "Activity")
        case .accounts: return String(localized: "Accounts")
        }
    }

    var symbol: String {
        switch self {
        case .media: return "music.note"
        case .agents: return "sparkles"
        case .activity: return "square.grid.2x2.fill"
        case .accounts: return "person.2.fill"
        }
    }
}

/// A track that played earlier, to play again with a tap.
struct PlayedTrack: Identifiable {
    var title: String
    var artist: String
    var bundleIdentifier: String
    var trackID: String
    var image: NSImage?
    var id: String { bundleIdentifier + "|" + trackID }
}

/// A track's artwork, decoded once, with the color the island tints itself with.
struct ArtworkLook {
    let image: NSImage
    let accent: Color
}

/// Everything the island knows, and what it should show right now.
@MainActor
final class IslandModel: ObservableObject {
    // Live data
    /// The app the system's media controls point at (any app: browsers, Music, Spotify, …).
    @Published private(set) var systemPlayer: NowPlaying? {
        didSet {
            levels.isPlaying = players.contains(where: \.isPlaying)
            singWithMe.update(track: nowPlaying)
        }
    }
    /// Spotify and Music, read directly, so they show even when another app has the controls.
    @Published private(set) var scriptedPlayers: [NowPlaying] = [] {
        didSet {
            levels.isPlaying = players.contains(where: \.isPlaying)
            singWithMe.update(track: nowPlaying)
        }
    }
    /// The player picked in the island; nil follows whatever is playing.
    @Published var selectedPlayerID: String? {
        didSet { singWithMe.update(track: nowPlaying) }
    }
    @Published private(set) var output: OutputVolume.State?
    /// Spotify and Music tracks played since launch, newest first.
    @Published private(set) var history: [PlayedTrack] = []
    /// What Music plays next, per player.
    @Published private(set) var upNext: [String: [ScriptedPlayers.QueueItem]] = [:]
    @Published private(set) var agents = AgentMonitor.Snapshot()
    @Published private(set) var system = SystemMonitor.Snapshot()
    @Published private(set) var events: [CalendarProvider.Event] = []
    @Published private(set) var timer: CountdownTimer?
    @Published private(set) var timerFinished = false
    @Published private(set) var transient: IslandActivity?
    /// Bumped every 30 s, only while something on screen changes with time alone ("starts in
    /// 8m", a limit about to reset), so the idle island isn't redrawn for nothing. Only a redraw
    /// trigger: what's shown reads the time itself.
    @Published private(set) var clock = Date()
    /// The Mac is going to sleep or sleeps: anything periodic can wait for the wake.
    @Published private(set) var isAsleep = false
    /// Nobody can see the screen (displays asleep, locked, another user): on-screen work pauses.
    @Published private(set) var isScreenAway = false

    // Island state (lives here: SwiftUI's @State needs Xcode's plugins to build)
    @Published private(set) var isExpanded = false
    @Published private(set) var isHovering = false
    @Published var tab: IslandTab = .media {
        didSet {
            singWithMe.cardVisible = isExpanded && tab == .media
            accountsMonitor.isVisible = isExpanded && tab == .accounts
            claudeSwap.showingInIsland = isExpanded && tab == .accounts
            codexSwap.showingInIsland = isExpanded && tab == .accounts
        }
    }
    /// Claude and Codex accounts and their limits.
    @Published private(set) var accountsState = AccountsMonitor.Snapshot()
    /// Which accounts the Accounts page lists.
    @Published var accountsKind: AgentKind = .claude
    /// Where the pointer is dragging the progress bar, 0…1.
    @Published var scrubbing: Double?
    /// How tall the open island's Media page wants to be, measured as it lays out; nil until then.
    @Published var mediaPageHeight: CGFloat?
    /// The open island's height when it's less than the full size: Media is only as tall as its
    /// content. The other pages (and the welcome hint) take the full height.
    var expandedHeight: CGFloat? {
        tab == .media && !showsWelcome ? mediaPageHeight : nil
    }
    @Published var copiedSession: String?
    /// Why adding the lines to Claude Code's status line didn't work, if it didn't.
    @Published private(set) var statusLineNote: String?

    // Settings
    @Published var showMedia: Bool { didSet { save(showMedia, Key.media) } }
    @Published var showAgents: Bool { didSet { save(showAgents, Key.agents) } }
    @Published var showCalls: Bool { didSet { save(showCalls, Key.calls) } }
    @Published var showDevices: Bool { didSet { save(showDevices, Key.devices) } }
    @Published var showCalendar: Bool { didSet { save(showCalendar, Key.calendar) } }
    @Published var showClaude: Bool { didSet { save(showClaude, Key.claude) } }
    @Published var showCodex: Bool { didSet { save(showCodex, Key.codex) } }
    @Published var expandOnHover: Bool { didSet { save(expandOnHover, Key.hover) } }
    @Published var hoverDelay: Double { didSet { defaults.set(hoverDelay, forKey: Key.hoverDelay) } }
    @Published var ambientGlow: Bool { didSet { save(ambientGlow, Key.glow) } }
    @Published var agentSounds: Bool {
        didSet {
            save(agentSounds, Key.sounds)
            if agentSounds, quietInFocus { focus.requestAccess() }
        }
    }
    /// Agent sounds and the timer chime stay quiet while a Focus (Do Not Disturb included) is on.
    @Published var quietInFocus: Bool {
        didSet {
            save(quietInFocus, Key.quietInFocus)
            if quietInFocus { focus.requestAccess() }
        }
    }
    /// Send a notification when an agent needs the person and the island can't be seen. Off
    /// until the person turns it on; turning it on asks macOS for permission.
    @Published var notifyWhenHidden: Bool {
        didSet {
            save(notifyWhenHidden, Key.notify)
            if notifyWhenHidden { askToNotify() }
        }
    }
    /// macOS said no to notifications (or LiveIsland's are off in System Settings).
    @Published private(set) var notificationsDenied = false
    /// Hidden over a full-screen app right now, as the island's window last said. Opening the
    /// island for a moment would show it there, so that waits too. Not published: nothing on
    /// screen depends on it.
    private(set) var islandHidden = false
    /// Open the island for a moment when an agent finishes, an account switches or headphones
    /// connect. Never with Reduce Motion, while it's in use, or over something more important.
    @Published var openOnMoments: Bool { didSet { save(openOnMoments, Key.moments) } }
    /// Whether LiveIsland asks GitHub once a day for a newer version (it never installs on its own).
    @Published var checkForUpdates: Bool {
        didSet {
            save(checkForUpdates, Key.updates)
            updater.checksAutomatically = checkForUpdates
        }
    }
    /// The order of the island's tabs, picked in Settings › Island.
    @Published var tabOrder: [IslandTab] {
        didSet { defaults.set(tabOrder.map(\.rawValue), forKey: Key.tabOrder) }
    }
    /// Tabs turned off in Settings › Island: they leave the open island altogether.
    @Published private(set) var hiddenTabs: Set<IslandTab> {
        didSet { defaults.set(hiddenTabs.map(\.rawValue).sorted(), forKey: Key.hiddenTabs) }
    }
    /// The island's tabs as it shows them: in the picked order, without the hidden ones.
    var visibleTabs: [IslandTab] {
        Ordering.shown(tabOrder, hidden: Set(hiddenTabs.map(\.rawValue)), name: \.rawValue)
    }
    /// The first launch opens the island once with a hint, since the idle island is the notch.
    @Published private(set) var showsWelcome = false
    /// Bars that move with the real sound, instead of the animated symbol.
    @Published var liveWaveform: Bool {
        didSet {
            save(liveWaveform, Key.waveform)
            levels.isEnabled = liveWaveform
        }
    }
    @Published var controlPlayers: Bool {
        didSet {
            save(controlPlayers, Key.players)
            if controlPlayers { scripted.start() } else { scripted.stop(); scriptedPlayers = [] }
        }
    }
    @Published private(set) var launchAtLogin = LoginItem.isEnabled
    /// The display the island lives on, picked in Settings › Island.
    @Published var islandDisplay: DisplayChoice {
        didSet { defaults.set(islandDisplay.saved, forKey: Key.display) }
    }
    /// Where the island floats after it was moved; nil hangs it from the top edge (the notch).
    @Published var islandPlacement: IslandPlacement? {
        didSet { defaults.set(islandPlacement?.saved, forKey: Key.placement) }
    }
    /// The displays connected now, for the picker; the island's controller keeps it current.
    @Published private(set) var displays: [IslandDisplay] = []
    /// Over a full-screen app, show the island only for a call or a timer.
    @Published var hideOverFullScreen: Bool { didSet { save(hideOverFullScreen, Key.fullScreen) } }
    /// Blur titles, project names and emails while the screen looks shared or recorded.
    @Published var hideDetailsWhileSharing: Bool { didSet { save(hideDetailsWhileSharing, Key.sharing) } }
    /// Blur them all the time, for sharing LiveIsland can't see (a browser tab, a remote session).
    @Published var alwaysHideDetails: Bool { didSet { save(alwaysHideDetails, Key.hideDetails) } }
    /// A screen recorder or a screen share is running, as far as LiveIsland can tell.
    @Published private(set) var screenShared = false

    /// Whether the island blurs what's private right now (views marked `privacySensitive`).
    var hidesDetails: Bool { alwaysHideDetails || (hideDetailsWhileSharing && screenShared) }

    func setScreenShared(_ shared: Bool) {
        if shared != screenShared { screenShared = shared }
    }

    let media = NowPlayingProvider()
    let volume = OutputVolume()
    let microphone = MicrophoneMute()
    let focus = FocusStatus()
    let levels = AudioLevelMeter()
    let updater = Updater()
    /// Lyrics for the song playing (off until the person turns it on).
    let singWithMe = SingWithMe()
    let claudeSwap = ClaudeSwapController()
    let codexSwap = CodexSwapController()
    /// The global shortcut that opens the island and steps through its tabs.
    let shortcut = IslandShortcut()
    private let accountsMonitor = AccountsMonitor()
    private let scripted = ScriptedPlayers()
    private let agentMonitor = AgentMonitor()
    private let systemMonitor = SystemMonitor()
    private let calendar = CalendarProvider()
    private let defaults = UserDefaults.standard
    private var hoverWork: DispatchWorkItem?
    private var timerWork: DispatchWorkItem?
    /// Clears the finished alert after a while; cancelled when a new timer starts, so the
    /// first timer's alert can't clear the second.
    private var timerAlertWork: DispatchWorkItem?
    private let screen = ScreenWatcher()
    private let notifier = AgentNotifier()
    private var transientWork: DispatchWorkItem?
    /// Closes an island that opened by itself for a moment; nil once someone uses it.
    private var briefWork: DispatchWorkItem?
    private var briefOpen = BriefOpen()
    /// Notice a limit that reset, for "Claude is back".
    private var claudeReturn = LimitReturn()
    private var codexReturn = LimitReturn()
    private var clockTimer: Timer?
    private var playerRefresh: Timer?
    private var artworkCache: [String: ArtworkLook] = [:]

    init() {
        // Nothing saved at all: LiveIsland has never run here (read before anything is written).
        isFirstRun = defaults.object(forKey: Key.welcomed) == nil
            && (defaults.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?.isEmpty ?? true)
        defaults.register(defaults: [Key.media: true, Key.agents: true, Key.calls: true, Key.devices: true,
                                     Key.calendar: true, Key.claude: true, Key.codex: true, Key.hover: true,
                                     Key.hoverDelay: 0.12, Key.glow: true, Key.sounds: false, Key.players: true,
                                     Key.waveform: true, Key.updates: true, Key.fullScreen: false, Key.sharing: true,
                                     Key.hideDetails: false, Key.moments: true, Key.quietInFocus: true])
        showMedia = defaults.bool(forKey: Key.media)
        showAgents = defaults.bool(forKey: Key.agents)
        showCalls = defaults.bool(forKey: Key.calls)
        showDevices = defaults.bool(forKey: Key.devices)
        showCalendar = defaults.bool(forKey: Key.calendar)
        showClaude = defaults.bool(forKey: Key.claude)
        showCodex = defaults.bool(forKey: Key.codex)
        expandOnHover = defaults.bool(forKey: Key.hover)
        hoverDelay = defaults.double(forKey: Key.hoverDelay)
        ambientGlow = defaults.bool(forKey: Key.glow)
        agentSounds = defaults.bool(forKey: Key.sounds)
        notifyWhenHidden = defaults.bool(forKey: Key.notify)
        openOnMoments = defaults.bool(forKey: Key.moments)
        quietInFocus = defaults.bool(forKey: Key.quietInFocus)
        liveWaveform = defaults.bool(forKey: Key.waveform)
        checkForUpdates = defaults.bool(forKey: Key.updates)
        tabOrder = Ordering.restore(defaults.stringArray(forKey: Key.tabOrder) ?? [], all: IslandTab.allCases, name: \.rawValue)
        hiddenTabs = Set((defaults.stringArray(forKey: Key.hiddenTabs) ?? []).compactMap(IslandTab.init(rawValue:)))
        controlPlayers = defaults.bool(forKey: Key.players)
        islandDisplay = DisplayChoice(saved: defaults.string(forKey: Key.display))
        islandPlacement = IslandPlacement(saved: defaults.string(forKey: Key.placement))
        hideOverFullScreen = defaults.bool(forKey: Key.fullScreen)
        hideDetailsWhileSharing = defaults.bool(forKey: Key.sharing)
        alwaysHideDetails = defaults.bool(forKey: Key.hideDetails)
    }

    /// Following the pointer after a click on the pin, until ⌘ sets it down.
    @Published private(set) var isMovingIsland = false

    func beginMovingIsland() {
        collapse()
        isMovingIsland = true
    }

    func endMovingIsland() {
        isMovingIsland = false
    }

    /// Where the island was set down: that display, floating there or (nil) on its top edge.
    func placeIsland(on display: String?, at placement: IslandPlacement?) {
        if let display { islandDisplay = .display(display) }
        islandPlacement = placement
    }

    func setDisplays(_ list: [IslandDisplay]) {
        if list != displays { displays = list }
    }

    func start() {
        media.onChange = { [weak self] in self?.systemPlayer = $0 }
        scripted.onChange = { [weak self] in self?.receivePlayers($0) }
        scripted.onQueue = { [weak self] in self?.upNext = $0 }
        volume.onChange = { [weak self] in self?.output = $0 }
        agentMonitor.onUpdate = { [weak self] in self?.receive($0) }
        notifier.onOpen = { [weak self] id in
            guard let self, let session = self.agents.sessions.first(where: { $0.id == id }) else { return }
            self.jump(to: session)
        }
        if notifyWhenHidden { askToNotify() }
        systemMonitor.onUpdate = { [weak self] in
            self?.system = $0
            self?.microphone.isActive = $0.call != nil
        }
        systemMonitor.onEvent = { [weak self] in self?.flash($0) }
        calendar.onUpdate = { [weak self] in self?.events = $0 }
        singWithMe.seek = { [weak self] in self?.seek(to: $0) }
        singWithMe.refreshPlayers = { [weak self] in
            guard let self, self.controlPlayers else { return }
            self.scripted.refreshAll()
        }
        media.start()
        volume.start()
        levels.isEnabled = liveWaveform
        updater.checksAutomatically = checkForUpdates
        updater.start()
        accountsMonitor.onUpdate = { [weak self] in
            self?.accountsState = $0
            self?.noticeLimitsComingBack()
        }
        accountsMonitor.start()
        claudeSwap.onAccounts = { [weak self] in self?.accountsMonitor.claudeSwap = $0 }
        claudeSwap.onNotableEvent = { [weak self] in self?.announce($0) }
        claudeSwap.start()
        codexSwap.onAccounts = { [weak self] in self?.accountsMonitor.ccswap = $0 }
        codexSwap.onNotableEvent = { [weak self] in self?.announce($0) }
        codexSwap.start()
        if controlPlayers { scripted.start() }
        agentMonitor.start()
        systemMonitor.start()
        calendar.start()
        startClock()
        screen.onChange = { [weak self] in self?.receivePresence($0) }
        screen.onWake = { [weak self] in self?.didWake() }
        screen.start()
        shortcut.onPress = { [weak self] in self?.shortcutPressed() }
        shortcut.start()
        if isFirstRun { welcome() }
    }

    // MARK: - First run

    private let isFirstRun: Bool

    /// On a Mac with a notch the idle island is the notch itself, so nothing would show that
    /// LiveIsland started: open it once, a moment after launch, with a hint.
    private func welcome() {
        defaults.set(true, forKey: Key.welcomed)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self, !self.isExpanded else { return }
            self.showsWelcome = true
            self.expand()
        }
    }

    /// Whether neither claude-swap nor ccswap is installed, for the "set up switching" buttons.
    var hasNoSwitcher: Bool { claudeSwap.executable == nil && codexSwap.executable == nil }


    func stop() {
        singWithMe.close()
        media.stop()
        volume.stop()
        microphone.stop()
        levels.stop()
        updater.stop()
        accountsMonitor.stop()
        claudeSwap.stop()
        codexSwap.stop()
        scripted.stop()
        agentMonitor.stop()
        systemMonitor.stop()
        calendar.stop()
        clockTimer?.invalidate()
        playerRefresh?.invalidate()
        screen.stop()
    }

    // MARK: - Sleep and wake

    private func startClock() {
        clockTimer?.invalidate()
        clock = Date()
        clockTimer = Timer.scheduledTimer(withTimeInterval: ClockTicks.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tickClock() }
        }
        clockTimer?.tolerance = 5
    }

    private func receivePresence(_ presence: ScreenPresence) {
        if isAsleep != presence.isAsleep { isAsleep = presence.isAsleep }
        if isScreenAway != presence.isAway { isScreenAway = presence.isAway }
        levels.isSuspended = presence.isAway
        if presence.isAway {
            // Nobody sees "starts in 8m" or an open island now; catch up when they're back.
            clockTimer?.invalidate()
            clockTimer = nil
            if isExpanded { collapse() }
        } else if clockTimer == nil {
            startClock()
        }
    }

    private func didWake() {
        // Deadlines counted in uptime missed the sleep: settle the timer by the wall clock.
        scheduleTimerEnd()
        levels.rebuild("Woke from sleep")
    }

    // MARK: - Players

    /// Every player with something loaded: the system's first, then Spotify and Music.
    var players: [NowPlaying] {
        var list = systemPlayer.map { [$0] } ?? []
        for player in scriptedPlayers where player.bundleIdentifier != systemPlayer?.bundleIdentifier {
            list.append(player)
        }
        return list
    }

    /// The player the island shows: the one picked, else the one playing, else the first.
    var nowPlaying: NowPlaying? {
        let list = players
        if let selectedPlayerID, let picked = list.first(where: { $0.bundleIdentifier == selectedPlayerID }) { return picked }
        return list.first(where: \.isPlaying) ?? list.first
    }

    func artwork(for player: NowPlaying?) -> ArtworkLook? {
        guard let player, let data = player.artwork else { return nil }
        let key = "\(player.bundleIdentifier ?? "")|\(player.title)|\(data.count)"
        if let cached = artworkCache[key] { return cached }
        guard let image = NSImage(data: data) else { return nil }
        let look = ArtworkLook(image: image, accent: Color(nsColor: ArtworkPalette.accent(of: image)))
        if artworkCache.count > 12 { artworkCache.removeAll() }
        artworkCache[key] = look
        return look
    }

    var accent: Color {
        artwork(for: nowPlaying)?.accent ?? Color(nsColor: ArtworkPalette.fallback)
    }

    private func routesThroughScript(_ player: NowPlaying) -> Bool {
        player.bundleIdentifier != systemPlayer?.bundleIdentifier && scripted.handles(player.bundleIdentifier)
    }

    /// Notes the track a player moved on from, for Recently Played.
    private func receivePlayers(_ next: [NowPlaying]) {
        for old in scriptedPlayers {
            guard let bundle = old.bundleIdentifier, let trackID = old.trackID,
                  next.first(where: { $0.bundleIdentifier == bundle })?.trackID != trackID
            else { continue }
            let played = PlayedTrack(title: old.title, artist: old.artist, bundleIdentifier: bundle, trackID: trackID,
                                     image: artwork(for: old)?.image)
            history.removeAll { $0.id == played.id }
            history.insert(played, at: 0)
            if history.count > 12 { history.removeLast() }
        }
        scriptedPlayers = next
    }

    /// Players that are installed but have nothing loaded: one tap opens and plays them.
    /// Asked on every redraw, so where each app lives comes from `AppInfo`'s cache.
    var idlePlayers: [String] {
        guard controlPlayers else { return [] }
        let loaded = Set(players.compactMap(\.bundleIdentifier))
        return ScriptedPlayers.all.map(\.bundleIdentifier).filter {
            !loaded.contains($0) && AppInfo.url($0) != nil
        }
    }

    func launchPlayer(_ bundleIdentifier: String) {
        selectedPlayerID = bundleIdentifier
        scripted.launchAndPlay(bundleIdentifier)
    }

    func play(_ track: PlayedTrack) {
        selectedPlayerID = track.bundleIdentifier
        scripted.play(trackID: track.trackID, in: track.bundleIdentifier)
    }

    func play(_ item: ScriptedPlayers.QueueItem, in bundleIdentifier: String) {
        selectedPlayerID = bundleIdentifier
        scripted.play(trackID: item.trackID, in: bundleIdentifier)
    }

    func togglePlayPause() { control(.togglePlayPause, .playPause) }
    func nextTrack() { control(.nextTrack, .next) }
    func previousTrack() { control(.previousTrack, .previous) }

    private func control(_ system: NowPlayingProvider.Command, _ script: ScriptedPlayers.Command) {
        guard let player = nowPlaying else { return media.send(system) }
        if routesThroughScript(player), let bundle = player.bundleIdentifier {
            // Keep showing this player even as it starts or stops playing.
            selectedPlayerID = bundle
            scripted.send(script, to: bundle)
        } else {
            media.send(system)
        }
    }

    func seek(to seconds: Double) {
        guard let player = nowPlaying else { return }
        if routesThroughScript(player), let bundle = player.bundleIdentifier {
            scripted.seek(bundle, to: seconds)
        } else {
            media.seek(to: seconds)
        }
    }

    // MARK: - Sing With Me

    /// Opens the lyrics window (asking first while Sing With Me is off); the island closes
    /// so the words aren't hidden behind it.
    func openLyrics() {
        collapse()
        singWithMe.open()
    }

    func closeLyrics() { singWithMe.close() }

    func toggleLyrics() {
        if singWithMe.isOpen { closeLyrics() } else { openLyrics() }
    }

    func skip(by seconds: Double) {
        guard let player = nowPlaying, let position = player.position(at: Date()) else { return }
        seek(to: min(max(0, position + seconds), player.duration ?? .greatestFiniteMagnitude))
    }

    func openPlayerApp() {
        guard let bundle = nowPlaying?.bundleIdentifier,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        collapse()
    }

    // MARK: - Agents

    /// Sessions of the agents the user wants to see.
    var sessions: [AgentSession] {
        agents.sessions.filter { $0.kind == .claude ? showClaude : showCodex }
    }

    private func receive(_ next: AgentMonitor.Snapshot) {
        let before = Dictionary(agents.sessions.map { ($0.id, $0.state) }, uniquingKeysWith: { first, _ in first })
        let finished = next.sessions.first {
            before[$0.id] == .working && $0.state == .done && ($0.kind == .claude ? showClaude : showCodex)
        }
        if agentSounds {
            for session in next.sessions where before[session.id] == .working {
                if session.state == .waiting { playSound("Funk"); break }
                if session.state == .done { playSound("Glass"); break }
            }
        }
        agents = next
        notifier.observe(sessions, enabled: notifyWhenHidden && showAgents, unseen: islandHidden || isScreenAway,
                         hidingDetails: hidesDetails)
        accountsMonitor.observe(limits: next.claudeLimits, notice: next.claudeLimit, codexLimits: next.codexLimits)
        if showAgents, let finished {
            openBriefly(for: .agentDone(finished.kind, project: finished.project), on: .agents)
        }
    }

    /// The island's window says when it hides over a full-screen app (and shows again).
    func setIslandHidden(_ hidden: Bool) {
        islandHidden = hidden
    }

    /// Asks for permission to notify; a "no" turns the setting back off and says why in Settings.
    private func askToNotify() {
        notifier.requestPermission { [weak self] granted in
            guard let self else { return }
            if self.notificationsDenied == granted { self.notificationsDenied = !granted }
            if !granted, self.notifyWhenHidden { self.notifyWhenHidden = false }
        }
    }

    // MARK: - Claude accounts

    var accounts: [Account] { accountsState.accounts }
    var codexAccounts: [Account] { accountsState.codexAccounts }

    /// The account in use, when it ran out: by its own numbers, which include the limit Claude
    /// gave when it refused a request. A refusal still pending from the previous account
    /// doesn't count.
    var exhaustedAccount: Account? {
        guard let active = accountsState.active, active.current(at: Date()).isAtLimit else { return nil }
        return active
    }

    /// Where to go next: the account with the most room that can be switched to.
    var bestAccount: Account? { Account.best(accounts, at: Date()) }

    var exhaustedCodexAccount: Account? {
        guard let active = accountsState.activeCodex, active.current(at: Date()).isAtLimit else { return nil }
        return active
    }

    var bestCodexAccount: Account? { Account.best(codexAccounts, at: Date()) }

    /// Claude accounts switch through claude-swap, Codex ones through ccswap.
    /// Only says "Now on" when the switch happened; one switch at a time.
    func switchAccount(_ account: Account) {
        guard accountsState.switching == nil else { return }
        guard account.kind == .claude else { return switchCodex(account) }
        guard let number = account.claudeSwapNumber else { return }
        guard claudeSwap.busy == nil else {
            return accountsMonitor.announce("claude-swap is busy: try again in a moment", isError: true)
        }
        accountsMonitor.setSwitching(account.id)
        Task {
            let switched = await claudeSwap.switchTo(number)
            accountsMonitor.setSwitching(nil)
            accountsMonitor.announce(switched ? "Now on \(account.identity.displayName)"
                                              : (Self.lastLine(of: claudeSwap.entries, from: "$ cswap switch") ?? "claude-swap couldn't switch"),
                                     isError: !switched)
        }
    }

    private func switchCodex(_ account: Account) {
        guard let number = account.ccswapNumber else { return }
        guard codexSwap.busy == nil else {
            return accountsMonitor.announce("ccswap is busy: try again in a moment", isError: true)
        }
        accountsMonitor.setSwitching(account.id)
        Task {
            let switched = await codexSwap.switchTo(number)
            accountsMonitor.setSwitching(nil)
            accountsMonitor.announce(switched ? "Codex now on \(account.identity.email): restart Codex to use it"
                                              : (Self.lastLine(of: codexSwap.entries, from: "$ ccswap codex switch") ?? "ccswap couldn't switch"),
                                     isError: !switched)
        }
    }

    /// The last thing a failed switch printed, to say why.
    private static func lastLine(of entries: [ClaudeSwapController.Entry], from title: String) -> String? {
        entries.last { $0.title.hasPrefix(title) }?.output
            .split(whereSeparator: \.isNewline).last.map { $0.trimmingCharacters(in: .whitespaces) }
    }

    /// ccswap's automatic switching for Codex, in the notch, the same way.
    private func announce(_ event: CodexSwapEvent) {
        guard showAgents, case .swap(let inner) = event else { return }
        switch inner {
        case .switched(_, _, let to, false):
            let moment = IslandActivity.accountSwitched(to: "Codex · " + (to?.email ?? "another account"))
            show(moment, for: 6)
            openBriefly(for: moment, on: .accounts, accounts: .codex)
        case .allExhausted, .quarantined, .error:
            show(.accountSwitched(to: "Codex · " + inner.summary), for: 6)
        default:
            return
        }
    }

    /// claude-swap's automatic switching, in the notch: a switch, or every account running out.
    private func announce(_ event: ClaudeSwapEvent) {
        guard showAgents else { return }
        switch event {
        case .switched(_, _, let to, false):
            let name = claudeSwap.accounts?.first { $0.number == to?.number }?.name ?? to?.email ?? "another account"
            show(.accountSwitched(to: name), for: 6)
            openBriefly(for: .accountSwitched(to: name), on: .accounts, accounts: .claude)
        case .allExhausted, .quarantined, .error:
            show(.accountSwitched(to: event.summary), for: 6)
        default:
            return
        }
    }

    // MARK: - Limits coming back

    /// "Claude is back": the account in use was at its limit and the limit reset. Checked when
    /// the accounts change and on the clock, which keeps ticking while a limit is shown.
    private func noticeLimitsComingBack() {
        let now = Date()
        let claudeBack = claudeReturn.observe(accountsState.active, at: now)
        let codexBack = codexReturn.observe(accountsState.activeCodex, at: now)
        guard showAgents else { return }
        if claudeBack, showClaude, let account = accountsState.active {
            show(.limitReset(.claude, account: account.identity.displayName), for: 8)
        } else if codexBack, showCodex, let account = accountsState.activeCodex {
            show(.limitReset(.codex, account: account.identity.email), for: 8)
        }
    }

    /// No account has room: the one that's back first, to count down to.
    private func limitWait(_ kind: AgentKind) -> IslandActivity? {
        let now = Date()
        let list = kind == .claude ? accounts : codexAccounts
        let exhausted = kind == .claude ? exhaustedAccount : exhaustedCodexAccount
        guard let exhausted, (kind == .claude ? bestAccount : bestCodexAccount) == nil else { return nil }
        // The one in use isn't always in the list (one account, nothing to switch with).
        let candidates = list.contains { $0.id == exhausted.id } ? list : list + [exhausted]
        guard let first = LimitWait.firstBack(candidates, at: now) else { return nil }
        return .limitWaiting(kind, account: name(of: first.account), resetsAt: first.at)
    }

    /// When the account in use runs out at this pace, if it's before its limit resets; for
    /// Claude, claude-swap's own projection of the week counts too.
    func limitForecast(_ kind: AgentKind) -> Date? {
        let now = Date()
        guard let active = kind == .claude ? accountsState.active : accountsState.activeCodex else { return nil }
        let swap = kind == .claude
            ? active.claudeSwapNumber.flatMap { number in claudeSwap.accounts?.first { $0.number == number } }
            : nil
        return LimitForecast.runsOut(active, projected: swap?.projectedExhaustionAt, willLastToReset: swap?.willLastToReset, at: now)
    }

    private func name(of account: Account) -> String {
        account.kind == .claude ? account.identity.displayName : account.identity.email
    }

    func installStatusLine() {
        do {
            _ = try ClaudeStatusLine.install()
            statusLineNote = nil
        } catch {
            statusLineNote = error.localizedDescription
        }
        objectWillChange.send()
    }

    func copyResumeCommand(_ session: AgentSession) {
        guard let command = session.resumeCommand else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(command, forType: .string)
        copiedSession = session.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
            if self?.copiedSession == session.id { self?.copiedSession = nil }
        }
    }

    /// Brings forward the editor or terminal the session runs in; the folder when it's gone.
    func jump(to session: AgentSession) {
        guard let host = session.host else { return openSession(session) }
        collapse()
        SessionJump.go(to: host, cwd: session.cwd)
    }

    func openSession(_ session: AgentSession) {
        let folder = session.cwd.map { URL(fileURLWithPath: $0) } ?? URL(fileURLWithPath: session.id).deletingLastPathComponent()
        // The synchronous open can wait a second on a sandbox check; this one doesn't hold up the island.
        NSWorkspace.shared.open([folder], withApplicationAt: URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app"),
                                configuration: NSWorkspace.OpenConfiguration())
        collapse()
    }

    // MARK: - What to show

    var activities: [IslandActivity] {
        var list: [IslandActivity] = []
        let now = Date()
        if showCalls, let call = system.call { list.append(.call(app: call.app, since: call.since)) }
        if timerFinished { list.append(.timerFinished) }
        if showAgents {
            for session in sessions {
                switch session.state {
                case .waiting: list.append(.agentNeedsYou(session.kind, project: session.project))
                case .done: list.append(.agentDone(session.kind, project: session.project))
                case .working: list.append(.agentWorking(session.kind, project: session.project, since: session.workingSince ?? session.lastActivity))
                case .idle: break
                }
            }
        }
        if showAgents, let exhausted = exhaustedAccount, let best = bestAccount {
            list.append(.accountLimit(account: exhausted.identity.displayName, switchTo: best.identity.displayName))
        }
        if showAgents, let exhausted = exhaustedCodexAccount, let best = bestCodexAccount {
            list.append(.accountLimit(account: "Codex · " + exhausted.identity.email, switchTo: best.identity.email))
        }
        if showAgents {
            if showClaude, let wait = limitWait(.claude) { list.append(wait) }
            if showCodex, let wait = limitWait(.codex) { list.append(wait) }
            // Only near the end, and while that agent works: hours ahead, or with nothing running,
            // it's a number to look up, not a reason to look.
            for kind in [AgentKind.claude, .codex] where sessions.contains(where: { $0.kind == kind && $0.state == .working }) {
                guard let runsOut = limitForecast(kind), LimitForecast.isNear(runsOut, at: now),
                      let active = kind == .claude ? accountsState.active : accountsState.activeCodex
                else { continue }
                list.append(.limitForecast(kind, account: name(of: active), runsOutAt: runsOut))
            }
        }
        if let transient { list.append(transient) }
        if showCalendar, let event = upcomingEvent(at: now) { list.append(.eventSoon(title: event.title, startsAt: event.start)) }
        if showCalls {
            if system.cameraOn { list.append(.cameraOn(app: nil)) }
            if let app = system.microphoneApps.first { list.append(.microphoneOn(app: app)) }
        }
        if let timer, !timer.isFinished(at: now) { list.append(.timer(endsAt: timer.endsAt)) }
        if showMedia, let player = players.first(where: \.isPlaying) ?? nowPlaying {
            list.append(.nowPlaying(title: player.title, isPlaying: player.isPlaying))
        }
        return list
    }

    var primary: IslandActivity? {
        guard let activity = IslandActivity.mostImportant(activities) else { return nil }
        // Paused music alone isn't worth widening the notch for.
        if case .nowPlaying(_, false) = activity { return nil }
        return activity
    }

    /// Music playing that the island may show beside another activity.
    var musicPlaying: Bool {
        showMedia && players.contains(where: \.isPlaying)
    }

    /// The track the compact island shows: whichever is playing.
    var compactPlayer: NowPlaying? {
        players.first(where: \.isPlaying) ?? nowPlaying
    }

    /// An event starting within 10 minutes, or that started in the last 2.
    func upcomingEvent(at now: Date) -> CalendarProvider.Event? {
        events.first { ClockTicks.isSoon($0.start, at: now) }
    }

    /// Redraws the island only when the time alone changes what it shows; otherwise a 30 s
    /// bump would redraw every view for nothing, all day.
    private func tickClock() {
        // A limit resets by the clock alone, with no new numbers to say so.
        noticeLimitsComingBack()
        let now = Date()
        // As of the last redraw: a limit that reset since then is gone now, and must be redrawn away.
        let limitShown = showAgents && [accountsState.active, accountsState.activeCodex].contains {
            $0?.current(at: clock).isAtLimit == true
        }
        let needed = ClockTicks.needed(since: clock, now: now,
                                       timerRunning: timer != nil,
                                       inCall: showCalls && system.call != nil,
                                       limitShown: limitShown,
                                       eventStarts: showCalendar ? events.map(\.start) : [])
        if needed { clock = now }
    }

    // MARK: - Hover and expansion

    /// `dwell` is the least time the pointer has to stay before the island opens: longer at the
    /// top edge of a display without a notch, where the pointer often goes for the menu bar.
    func setHovering(_ hovering: Bool, dwell: TimeInterval = 0) {
        guard hovering != isHovering else { return }
        isHovering = hovering
        // Pointed at while open for a moment: it's theirs now, and closes the usual way.
        if hovering { cancelBriefClose() }
        hoverWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if hovering, self.expandOnHover { self.expand() } else if !hovering { self.collapse() }
        }
        hoverWork = work
        // Open quickly, close a little later, so passing the mouse by doesn't flicker it.
        DispatchQueue.main.asyncAfter(deadline: .now() + (hovering ? max(hoverDelay, dwell) : 0.35), execute: work)
    }

    func expand(on requested: IslandTab? = nil) {
        // A hidden tab never opens: the first one shown does instead.
        let requested = requested.flatMap { Ordering.pick($0, in: visibleTabs) }
        if isExpanded, let requested { tab = requested }
        guard !isExpanded else { return }
        tab = Ordering.pick(requested ?? suggestedTab, in: visibleTabs) ?? .activity
        isExpanded = true
        singWithMe.cardVisible = tab == .media
        accountsMonitor.isVisible = tab == .accounts
        claudeSwap.showingInIsland = tab == .accounts
        codexSwap.showingInIsland = tab == .accounts
        if timerFinished { dismissTimerAlert() }
        // Spotify and Music don't say when someone seeks inside them; check while open.
        if controlPlayers {
            scripted.refreshAll()
            playerRefresh = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.tab == .media else { return }
                    self.scripted.refreshAll()
                }
            }
        }
    }

    func collapse() {
        cancelBriefClose()
        isExpanded = false
        singWithMe.cardVisible = false
        showsWelcome = false
        accountsMonitor.isVisible = false
        claudeSwap.showingInIsland = false
        codexSwap.showingInIsland = false
        scrubbing = nil
        selectedPlayerID = nil
        playerRefresh?.invalidate()
        playerRefresh = nil
    }

    /// Opens on whatever the island is showing.
    private var suggestedTab: IslandTab {
        switch primary {
        case .agentNeedsYou, .agentDone, .agentWorking, .limitReset, .limitWaiting, .limitForecast: return .agents
        case .accountSwitched: return .accounts
        case .accountLimit(let account, _):
            accountsKind = account.hasPrefix("Codex") ? .codex : .claude
            return .accounts
        case .nowPlaying: return .media
        case .call, .timer, .timerFinished, .headphonesConnected, .charging, .lowBattery, .eventSoon, .cameraOn, .microphoneOn: return .activity
        case nil: return visibleTabs.first(where: hasContent) ?? visibleTabs.first ?? .activity
        }
    }

    /// Whether a tab has something to show, so a quiet island opens on the first one that does.
    private func hasContent(_ tab: IslandTab) -> Bool {
        switch tab {
        case .media: return nowPlaying != nil
        case .agents: return !sessions.isEmpty
        case .activity: return true
        case .accounts: return !accounts.isEmpty || !codexAccounts.isEmpty
        }
    }

    // MARK: - Tab order

    func moveTab(_ tab: IslandTab, by offset: Int) {
        guard let index = tabOrder.firstIndex(of: tab) else { return }
        tabOrder = Ordering.move(tabOrder, from: index, by: offset)
    }

    func resetTabOrder() {
        tabOrder = IslandTab.allCases
        hiddenTabs = []
    }

    /// Shows or hides a tab in the open island. The last one shown stays: the island needs a page.
    func setTab(_ tab: IslandTab, shown: Bool) {
        if shown {
            hiddenTabs.remove(tab)
        } else if visibleTabs.count > 1 || !visibleTabs.contains(tab) {
            hiddenTabs.insert(tab)
            if isExpanded, self.tab == tab, let first = visibleTabs.first { self.tab = first }
        }
    }

    // MARK: - Timer

    func startTimer(minutes: Double) {
        timer = CountdownTimer(duration: minutes * 60)
        dismissTimerAlert()
        scheduleTimerEnd()
    }

    func toggleTimerPause() {
        guard var current = timer else { return }
        if current.isPaused {
            current.resume(at: Date())
            timer = current
            scheduleTimerEnd()
        } else {
            current.pause(at: Date())
            timer = current
            timerWork?.cancel()
        }
    }

    func cancelTimer() {
        timer = nil
        timerWork?.cancel()
    }

    func dismissTimerAlert() {
        timerAlertWork?.cancel()
        timerAlertWork = nil
        timerFinished = false
    }

    /// Schedules the chime by the wall clock (`wallDeadline`), which keeps counting while the
    /// Mac sleeps; uptime doesn't, so a 10-minute timer would ring 10 minutes after waking.
    private func scheduleTimerEnd() {
        timerWork?.cancel()
        timerWork = nil
        guard let timer, !timer.isPaused else { return }
        let work = DispatchWorkItem { [weak self] in self?.finishTimerIfDue() }
        timerWork = work
        DispatchQueue.main.asyncAfter(wallDeadline: .now() + timer.remaining(at: Date()), execute: work)
    }

    private func finishTimerIfDue() {
        guard let timer, timer.isFinished(at: Date()) else {
            // Woken a little early (the clock moved): try again at the real end.
            if timer != nil { scheduleTimerEnd() }
            return
        }
        self.timer = nil
        timerWork = nil
        timerFinished = true
        playSound("Glass")
        timerAlertWork?.cancel()
        let clear = DispatchWorkItem { [weak self] in
            self?.timerFinished = false
            self?.timerAlertWork = nil
        }
        timerAlertWork = clear
        DispatchQueue.main.asyncAfter(wallDeadline: .now() + 12, execute: clear)
    }

    // MARK: - Other actions

    private func flash(_ activity: IslandActivity) {
        guard showDevices else { return }
        show(activity, for: 5)
        if case .headphonesConnected = activity { openBriefly(for: activity, on: .activity) }
    }

    /// Something that just happened, in the closed notch for a few seconds.
    private func show(_ activity: IslandActivity, for seconds: TimeInterval) {
        transient = activity
        transientWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.transient = nil }
        transientWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    // MARK: - Opening for a moment

    /// Opens on `tab` for two seconds, like the iPhone's island when something happens, then
    /// closes unless someone points at it. Only when it wouldn't be in the way: see `BriefOpen`.
    private func openBriefly(for moment: IslandActivity, on tab: IslandTab, accounts kind: AgentKind? = nil) {
        let outranked = (IslandActivity.mostImportant(activities)?.priority ?? 0) > moment.priority
        let conditions = BriefOpen.Conditions(
            enabled: openOnMoments,
            reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
            expanded: isExpanded, hovering: isHovering,
            unavailable: isMovingIsland || isScreenAway || isAsleep || islandHidden,
            outranked: outranked)
        guard briefOpen.shouldOpen(conditions, at: Date()) else { return }
        if let kind { accountsKind = kind }
        expand(on: tab)
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.briefWork != nil else { return }
            self.briefWork = nil
            if !self.isHovering { self.collapse() }
        }
        briefWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + BriefOpen.duration, execute: work)
    }

    private func cancelBriefClose() {
        briefWork?.cancel()
        briefWork = nil
    }

    // MARK: - Meetings

    /// The call link of the event the island shows, when it has one.
    func meetingLink(for event: CalendarProvider.Event) -> MeetingLink? {
        event.meetingURL.flatMap(MeetingLink.recognize)
    }

    /// Opens the call in its app or the browser. Asynchronous: the synchronous open can wait
    /// seconds on a sandbox check, and the island must not stall while it does.
    func joinMeeting(_ url: URL) {
        collapse()
        NSWorkspace.shared.open(url, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            if let error { log.error("Couldn't open the meeting link: \(error.localizedDescription, privacy: .public)") }
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        try? LoginItem.setEnabled(enabled)
        launchAtLogin = LoginItem.isEnabled
    }

    func openSettings(_ section: SettingsSection = .general, anchor: String? = nil) {
        collapse()
        SettingsWindowController.shared.show(model: self, section: section, anchor: anchor)
    }

    /// Every sound LiveIsland makes goes through here, so a Focus can keep them all quiet.
    private func playSound(_ name: NSSound.Name) {
        guard SoundPolicy.mayPlay(quietInFocus: quietInFocus, focused: focus.isFocused) else { return }
        NSSound(named: name)?.play()
    }

    private func save(_ value: Bool, _ key: String) {
        defaults.set(value, forKey: key)
    }

    private enum Key {
        static let media = "showMedia"
        static let agents = "showAgents"
        static let calls = "showCalls"
        static let devices = "showDevices"
        static let calendar = "showCalendar"
        static let claude = "showClaude"
        static let codex = "showCodex"
        static let hover = "expandOnHover"
        static let hoverDelay = "hoverDelay"
        static let glow = "ambientGlow"
        static let sounds = "agentSounds"
        static let notify = "notifyAgentsWhenHidden"
        static let quietInFocus = "quietInFocus"
        static let players = "controlPlayers"
        static let waveform = "liveWaveform"
        static let tabOrder = "tabOrder"
        static let hiddenTabs = "hiddenTabs"
        static let welcomed = "shownWelcome"
        static let updates = "checkForUpdates"
        static let display = "islandDisplay"
        static let placement = "islandPlacement"
        static let fullScreen = "hideOverFullScreen"
        static let sharing = "hideDetailsWhileSharing"
        static let hideDetails = "alwaysHideDetails"
        static let moments = "openOnMoments"
    }
}
