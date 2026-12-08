import AppKit
import LiveIslandCore
import SwiftUI

enum SettingsSection: String, CaseIterable, Identifiable {
    case general, island, media, agents, accounts, updates, about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "General"
        case .island: return "Island"
        case .media: return "Media"
        case .agents: return "AI Agents"
        case .accounts: return "Accounts"
        case .updates: return "Software Update"
        case .about: return "About"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .island: return "capsule"
        case .media: return "music.note"
        case .agents: return "sparkles"
        case .accounts: return "person.2"
        case .updates: return "arrow.triangle.2.circlepath"
        case .about: return "info.circle"
        }
    }

    /// The sidebar's groups, like System Settings'.
    static let groups: [(title: String, sections: [SettingsSection])] = [
        ("", [.general, .island, .media]),
        ("Agents", [.agents, .accounts]),
        ("LiveIsland", [.updates, .about]),
    ]

    /// Every section in the sidebar's order, for the arrow keys.
    static let sidebarOrder: [SettingsSection] = groups.flatMap(\.sections)
}

/// Which page the settings window shows (SwiftUI's @State needs Xcode's plugins here).
@MainActor
final class SettingsNavigation: ObservableObject {
    @Published var section: SettingsSection? = .general
    /// A place on the page to scroll to, once.
    @Published var anchor: String?
    /// The Accounts page's tool and tab.
    @Published var accountsKind: AgentKind = .claude
    @Published var accountsTab: AccountsTab = .accounts
    /// The Accounts page's diagnostics card, kept while the window is.
    let diagnostics = Diagnostics()

    /// "codex", "console", "codex/console", "claude/automatic"…: the tool and the tab.
    /// Without a tool, a link means Claude Code's (as `settings/accounts/console` always has).
    func open(accounts anchor: String?) {
        let parts = (anchor ?? "").lowercased().split(separator: "/").map(String.init)
        accountsKind = parts.compactMap(AgentKind.init(rawValue:)).first ?? (parts.isEmpty ? accountsKind : .claude)
        accountsTab = parts.compactMap(AccountsTab.init(rawValue:)).first ?? .accounts
    }
}

/// One settings window, brought forward when asked for again.
@MainActor
final class SettingsWindowController {
    static let shared = SettingsWindowController()
    private var window: NSWindow?
    private let navigation = SettingsNavigation()

    func show(model: IslandModel, section: SettingsSection, anchor: String? = nil) {
        navigation.section = section
        if section == .accounts { navigation.open(accounts: anchor) } else { navigation.anchor = anchor }
        if window == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 540),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.title = "LiveIsland Settings"
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.toolbarStyle = .unified
            window.isReleasedWhenClosed = false
            window.contentMinSize = NSSize(width: 680, height: 480)
            window.contentView = NSHostingView(rootView: SettingsView().environmentObject(model).environmentObject(navigation))
            window.center()
            window.setFrameAutosaveName("LiveIslandSettings")
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

/// Settings follows the system appearance: YBZ dark in dark mode, YBZ light in light mode. The
/// window keeps macOS's own glass (the sidebar, the grouped form); YBZ's greys, type and spacing
/// go on top, and every native control is tinted in YBZ's mono action colour, never system blue.
struct SettingsView: View {
    @EnvironmentObject private var model: IslandModel
    @EnvironmentObject private var navigation: SettingsNavigation

    var body: some View {
        NavigationSplitView {
            SettingsSidebar()
                .navigationSplitViewColumnWidth(min: 190, ideal: 200, max: 240)
        } detail: {
            Group {
                switch navigation.section ?? .general {
                case .general: GeneralPage()
                case .island: IslandPage()
                case .media: MediaSettingsPage()
                case .agents: AgentsSettingsPage()
                case .accounts: AccountsSettingsPage()
                case .updates: SoftwareUpdatePage(updater: model.updater)
                case .about: AboutPage()
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .font(YBZ.TextRole.body.font)
            .foregroundStyle(YBZ.Palette.textPrimary)
        }
        .tint(YBZ.Palette.actionBackground)
        .toggleStyle(.ybz)
        .frame(minWidth: 680, minHeight: 480)
    }
}

// MARK: - Sidebar

/// YBZ's sidebar on macOS's own sidebar glass: rows with a grey fill for the page shown and a
/// lighter one on hover, no coloured bar. The arrow keys still move between pages.
private struct SettingsSidebar: View {
    @EnvironmentObject private var model: IslandModel
    @EnvironmentObject private var navigation: SettingsNavigation

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: YBZ.Space.half) {
                SidebarHeader()
                ForEach(SettingsSection.groups, id: \.title) { group in
                    if !group.title.isEmpty {
                        Text(group.title)
                            .ybzText(.micro)
                            .foregroundStyle(YBZ.Palette.textMuted)
                            .padding(.horizontal, YBZ.Space.s3)
                            .padding(.top, YBZ.Space.s4)
                            .padding(.bottom, YBZ.Space.s1)
                            .accessibilityAddTraits(.isHeader)
                    }
                    ForEach(group.sections) { section in
                        SidebarRow(section: section, isSelected: (navigation.section ?? .general) == section) {
                            if section == .updates { UpdateBadge(updater: model.updater) }
                            if section == .accounts { AutoBadge(claude: model.claudeSwap, codex: model.codexSwap) }
                        }
                    }
                }
            }
            .padding(.horizontal, YBZ.Space.s2)
            .padding(.bottom, YBZ.Space.s4)
        }
        .scrollIndicators(.never)
        .focusable()
        .focusEffectDisabled()
        .onMoveCommand { direction in
            let order = SettingsSection.sidebarOrder
            guard let index = order.firstIndex(of: navigation.section ?? .general) else { return }
            switch direction {
            case .up: if index > 0 { navigation.section = order[index - 1] }
            case .down: if index < order.count - 1 { navigation.section = order[index + 1] }
            default: break
            }
        }
    }
}

private struct SidebarRow<Accessory: View>: View {
    @EnvironmentObject private var navigation: SettingsNavigation
    @StateObject private var hover = YBZHover()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let section: SettingsSection
    let isSelected: Bool
    @ViewBuilder var accessory: Accessory

    var body: some View {
        Button { navigation.section = section } label: {
            HStack(spacing: YBZ.Space.s2 + YBZ.Space.half) {
                Image(systemName: section.symbol)
                    .font(.system(size: YBZ.Size.iconSmall, weight: .medium))
                    .foregroundStyle(isSelected ? YBZ.Palette.iconActive : YBZ.Palette.iconInactive)
                    .frame(width: YBZ.Size.iconMedium)
                Text(section.title)
                    .ybzText(isSelected ? .tab : .body)
                    .foregroundStyle(isSelected ? YBZ.Palette.textPrimary
                                     : hover.isHovering ? YBZ.Palette.textSecondary : YBZ.Palette.textMuted)
                    .lineLimit(1)
                Spacer(minLength: 0)
                accessory
            }
            .padding(.horizontal, YBZ.Space.s3)
            .padding(.vertical, YBZ.Space.s2)
            .background(isSelected ? YBZ.Glass.active : hover.isHovering ? YBZ.Glass.hover : .clear,
                        in: RoundedRectangle(cornerRadius: YBZ.Radius.tab, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.isHovering = $0 }
        .animation(YBZ.Timing.reduced(YBZ.Timing.hover, reduceMotion), value: hover.isHovering)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct SidebarHeader: View {
    var body: some View {
        HStack(spacing: YBZ.Space.s3) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: YBZ.Space.s8, height: YBZ.Space.s8)
            VStack(alignment: .leading, spacing: YBZ.Space.half) {
                Text("LiveIsland").ybzText(.title).foregroundStyle(YBZ.Palette.textPrimary)
                Text("Your notch, alive").ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, YBZ.Space.s3)
        .padding(.top, YBZ.Space.s2)
        .padding(.bottom, YBZ.Space.s3)
    }
}

// MARK: - Shared pieces

/// A Settings row's icon in YBZ: an outline-weight symbol on a grey glass tile, never a colour.
/// (The island's `IconBadge` keeps its own look; Settings and the menu bar panel use this one.)
struct SettingsIcon: View {
    let symbol: String
    var size: CGFloat = YBZ.Space.s6 + YBZ.Space.s1
    var isOn = true

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size >= YBZ.Space.s10 ? YBZ.Radius.control : YBZ.Radius.tab,
                                     style: .continuous)
        shape.fill(YBZ.Glass.active)
            .overlay(shape.strokeBorder(YBZ.Glass.hairline, lineWidth: YBZ.Size.hairline))
            .overlay(
                Image(systemName: symbol)
                    .font(.system(size: size >= YBZ.Space.s10 ? YBZ.Size.iconMedium : YBZ.Size.iconSmall, weight: .medium))
                    .foregroundStyle(isOn ? YBZ.Palette.iconActive : YBZ.Palette.iconInactive)
            )
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// A form section's title: YBZ's uppercase micro-label (the string stays in sentence case).
struct SettingsSectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).ybzText(.label).foregroundStyle(YBZ.Palette.textMuted)
    }
}

extension View {
    /// Help text and metadata under a row: YBZ's caption in muted grey.
    func settingsDetail() -> some View {
        ybzText(.caption).foregroundStyle(YBZ.Palette.textMuted)
    }
}

/// The big title at the top of each page.
struct PageHeader: View {
    let section: SettingsSection
    let detail: String

    var body: some View {
        HStack(spacing: YBZ.Space.s4) {
            SettingsIcon(symbol: section.symbol, size: YBZ.Space.s10)
            VStack(alignment: .leading, spacing: YBZ.Space.s1) {
                Text(section.title).ybzText(.heading).foregroundStyle(YBZ.Palette.textPrimary)
                Text(detail).ybzText(.body).foregroundStyle(YBZ.Palette.textMuted).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, YBZ.Space.s2)
    }
}

/// A toggle row with an icon, like System Settings. `tint` is only kept so older callers still
/// compile: YBZ draws every icon in grey and ignores it.
struct ToggleRow: View {
    let symbol: String
    var tint: Color? = nil
    let title: String
    var detail: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(spacing: YBZ.Space.s3) {
                SettingsIcon(symbol: symbol, isOn: isOn)
                VStack(alignment: .leading, spacing: YBZ.Space.half) {
                    Text(title).ybzText(.body).foregroundStyle(YBZ.Palette.textPrimary)
                    if let detail { Text(detail).settingsDetail() }
                }
            }
        }
        .toggleStyle(.ybz)
    }
}

/// A row's icon and title (and help text), for rows whose control isn't a toggle.
private struct RowLabel: View {
    let symbol: String
    let title: String
    var detail: String? = nil

    var body: some View {
        HStack(spacing: YBZ.Space.s3) {
            SettingsIcon(symbol: symbol)
            VStack(alignment: .leading, spacing: YBZ.Space.half) {
                Text(title).ybzText(.body).foregroundStyle(YBZ.Palette.textPrimary)
                if let detail { Text(detail).settingsDetail().fixedSize(horizontal: false, vertical: true) }
            }
        }
    }
}

/// A note with an icon: the icon and its weight carry the state, never a colour. `isError` is
/// only for something that actually failed.
struct SettingsNotice: View {
    let text: String
    let symbol: String
    var isError = false

    var body: some View {
        Label {
            Text(text).ybzText(.caption)
                .foregroundStyle(isError ? YBZ.Palette.errorText : YBZ.Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol)
                .font(.system(size: YBZ.Size.iconSmall, weight: .medium))
                .foregroundStyle(isError ? YBZ.Palette.error : YBZ.Palette.iconActive)
        }
    }
}

/// "Quiet in Focus", with what macOS lets LiveIsland know: without permission, sounds play
/// as before, and the row says so instead of pretending.
private struct QuietInFocusRow: View {
    @EnvironmentObject private var model: IslandModel
    @ObservedObject var focus: FocusStatus

    var body: some View {
        VStack(alignment: .leading, spacing: YBZ.Space.s2) {
            ToggleRow(symbol: "moon", title: "Stay quiet in Focus",
                      detail: "Agent sounds and the timer chime don't play during Do Not Disturb or any Focus",
                      isOn: $model.quietInFocus)
            if model.quietInFocus, focus.access != .allowed {
                HStack(spacing: YBZ.Space.s2) {
                    Text(focus.access == .notAsked
                         ? "LiveIsland needs to see whether a Focus is on. Until then, sounds play as usual."
                         : "macOS doesn't let LiveIsland see your Focus, so sounds play as usual. Allow it in System Settings › Privacy & Security › Focus.")
                        .settingsDetail().fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if focus.access == .notAsked {
                        Button("Allow") { focus.requestAccess() }.buttonStyle(.ybzGhost)
                    }
                }
            }
        }
        .onAppear { focus.refresh() }
    }
}

// MARK: - Pages

private struct GeneralPage: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        Form {
            Section { PageHeader(section: .general, detail: "How the island opens and when LiveIsland starts.") }
            Section {
                ToggleRow(symbol: "cursorarrow.motionlines", title: "Open on hover",
                          detail: "Point at the notch to open the island. Clicking always works.", isOn: $model.expandOnHover)
                LabeledContent {
                    HStack(spacing: YBZ.Space.s3) {
                        Slider(value: $model.hoverDelay, in: 0.05...0.6).frame(width: 180)
                        Text("\(Int(model.hoverDelay * 1000)) ms").ybzText(.body, numbers: true)
                            .foregroundStyle(YBZ.Palette.textSecondary).frame(width: 52, alignment: .trailing)
                    }
                } label: {
                    RowLabel(symbol: "timer", title: "Hover delay")
                }
                .disabled(!model.expandOnHover)
                ToggleRow(symbol: "rectangle.expand.vertical", title: "Open for a moment",
                          detail: "For 2 seconds when an agent finishes, an account switches or headphones connect. Not with Reduce Motion.",
                          isOn: $model.openOnMoments)
                ToggleRow(symbol: "power", title: "Open at login",
                          isOn: Binding(get: { model.launchAtLogin }, set: model.setLaunchAtLogin))
            } header: {
                SettingsSectionTitle("Behavior")
            }
            ShortcutSection(shortcut: model.shortcut)
            SwitchingSetUpSection(claude: model.claudeSwap, codex: model.codexSwap)
            Section {
                ToggleRow(symbol: "arrow.up.left.and.arrow.down.right", title: "Hide over full-screen apps",
                          detail: "Calls and timers still show", isOn: $model.hideOverFullScreen)
                ToggleRow(symbol: "rectangle.on.rectangle", title: "Hide details while sharing the screen",
                          detail: "Blurs titles, projects and emails while macOS's screen recording, Zoom sharing, OBS or Loom runs",
                          isOn: $model.hideDetailsWhileSharing)
                ToggleRow(symbol: "eye.slash", title: "Always hide details",
                          detail: "For sharing LiveIsland can't see, like a browser tab or a remote session", isOn: $model.alwaysHideDetails)
            } header: {
                SettingsSectionTitle("Full screen and sharing")
            }
            Section {
                ForEach([("liveisland://open", "Open the island"), ("liveisland://close", "Close it"),
                         ("liveisland://timer/5", "Start a 5-minute timer"),
                         ("liveisland://move", "Move the island (⌘ places it)")], id: \.0) { link, what in
                    LabeledContent {
                        Text(link).ybzText(.code).textSelection(.enabled).foregroundStyle(YBZ.Palette.textSecondary)
                    } label: {
                        Text(what).ybzText(.body).foregroundStyle(YBZ.Palette.textPrimary)
                    }
                }
                Text("Use these from Shortcuts, Raycast, Alfred or a terminal (`open liveisland://open`).")
                    .settingsDetail()
            } header: {
                SettingsSectionTitle("Links")
            }
        }
    }
}

/// The global shortcut: on or off, and a recorder for picking other keys.
private struct ShortcutSection: View {
    @ObservedObject var shortcut: IslandShortcut

    var body: some View {
        Section {
            ToggleRow(symbol: "keyboard", title: "Keyboard shortcut",
                      detail: "Opens the island from any app. Press again for the next tab; after the last one it closes.",
                      isOn: $shortcut.isEnabled)
            LabeledContent {
                HStack(spacing: YBZ.Space.s2) {
                    Button { shortcut.isRecording ? shortcut.stopRecording() : shortcut.startRecording() } label: {
                        Text(shortcut.isRecording ? "Type a shortcut…" : shortcut.shortcut.display)
                            .monospacedDigit().frame(minWidth: 120)
                    }
                    .buttonStyle(.ybzGhost)
                    .help(shortcut.isRecording ? "Press keys with ⌘, ⌃ or ⌥, or Escape to cancel" : "Click, then press the new shortcut")
                    if shortcut.shortcut != .standard {
                        Button("Reset") { shortcut.reset() }.buttonStyle(.ybzGhost)
                    }
                }
            } label: {
                HStack(spacing: YBZ.Space.s3) {
                    SettingsIcon(symbol: "command")
                    VStack(alignment: .leading, spacing: YBZ.Space.half) {
                        Text("Shortcut").ybzText(.body).foregroundStyle(YBZ.Palette.textPrimary)
                        if shortcut.isTaken {
                            // The shortcut couldn't be registered: a real failure.
                            Text("Another app uses this shortcut. Pick another one.")
                                .ybzText(.caption).foregroundStyle(YBZ.Palette.errorText)
                        }
                    }
                }
            }
            .disabled(!shortcut.isEnabled)
        } header: {
            SettingsSectionTitle("Keyboard")
        }
        .onDisappear { shortcut.stopRecording() }
    }
}

private struct IslandPage: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        Form {
            Section {
                PageHeader(section: .island, detail: "Choose what the island shows. The most important thing wins the notch.")
                IslandPreview().frame(maxWidth: .infinity).padding(.vertical, YBZ.Space.s2)
            }
            Section {
                ToggleRow(symbol: "music.note", title: "Now Playing", detail: "Artwork, waveform and controls", isOn: $model.showMedia)
                ToggleRow(symbol: "sparkles", title: "AI Agents", detail: "Claude Code and Codex at work", isOn: $model.showAgents)
                ToggleRow(symbol: "phone", title: "Calls, Microphone & Camera", detail: "FaceTime, Zoom, Teams and more", isOn: $model.showCalls)
                ToggleRow(symbol: "airpodspro", title: "AirPods & Charging", detail: "Battery levels when they connect", isOn: $model.showDevices)
                ToggleRow(symbol: "calendar", title: "Calendar", detail: "Events starting within 10 minutes", isOn: $model.showCalendar)
            } header: {
                SettingsSectionTitle("Show in the island")
            }
            Section {
                ForEach(Array(model.tabOrder.enumerated()), id: \.element) { index, tab in
                    TabOrderRow(tab: tab, index: index, count: model.tabOrder.count)
                }
            } header: {
                SettingsSectionTitle("Tabs")
            } footer: {
                HStack(alignment: .top) {
                    Text("The island shows its tabs in this order. When nothing's going on, it opens on the first one with something to show; an agent that needs you or a call still opens its own tab. A tab that's off leaves the open island, and what it would have opened shows on the first tab instead.")
                        .settingsDetail()
                    Spacer(minLength: YBZ.Space.s3)
                    if model.tabOrder != IslandTab.allCases || !model.hiddenTabs.isEmpty {
                        Button("Reset") { withAnimation(Motion.animation(YBZ.Timing.layout)) { model.resetTabOrder() } }
                            .buttonStyle(.ybzGhost)
                    }
                }
            }
            DisplaySection()
            Section {
                ToggleRow(symbol: "sun.max", title: "Background glow",
                          detail: "Color the open island: the cover's colors on Media, the agents' on Agents", isOn: $model.ambientGlow)
            } header: {
                SettingsSectionTitle("Look")
            }
        }
    }
}

/// Which display the island lives on, for people with more than one.
private struct DisplaySection: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        Section {
            LabeledContent {
                Picker("", selection: $model.islandDisplay) {
                    Text(automaticName).tag(DisplayChoice.automatic)
                    Divider()
                    ForEach(model.displays) { display in
                        Text(display.name).tag(DisplayChoice.display(display.id))
                    }
                    if case let .display(id) = model.islandDisplay, !model.displays.contains(where: { $0.id == id }) {
                        Text("A display that isn't connected").tag(model.islandDisplay)
                    }
                }
                .labelsHidden()
                .fixedSize()
            } label: {
                RowLabel(symbol: "display.2", title: "Show on", detail: detail)
            }
            LabeledContent {
                HStack(spacing: YBZ.Space.s2) {
                    if model.islandPlacement != nil {
                        Button("Back to the Top") { model.islandPlacement = nil }.buttonStyle(.ybzGhost)
                    }
                    Button("Move…") { model.beginMovingIsland() }.buttonStyle(.ybzGhost)
                }
            } label: {
                RowLabel(symbol: "arrow.up.and.down.and.arrow.left.and.right",
                         title: model.islandPlacement == nil ? "On the top edge" : "Where you put it",
                         detail: "Click the pin in the open island (or Move…): it follows the pointer, on any display. Click it or press ⌘ to place it, Escape to cancel; near the top middle, it goes back to the top.")
            }
        } header: {
            SettingsSectionTitle("Display")
        }
    }

    private var automaticName: String {
        model.displays.contains(where: \.hasNotch) ? "Automatic (the notch)" : "Automatic (the menu bar's display)"
    }

    private var detail: String {
        if case let .display(id) = model.islandDisplay, !model.displays.contains(where: { $0.id == id }) {
            return "It's not connected, so the island is on the automatic one until it is."
        }
        return "On a display without a notch, the island is a small pill under the top edge, unless you move it."
    }
}

/// One tab in the order list, with buttons to move it up or down.
private struct TabOrderRow: View {
    @EnvironmentObject private var model: IslandModel
    let tab: IslandTab
    let index: Int
    let count: Int

    var body: some View {
        let shown = !model.hiddenTabs.contains(tab)
        HStack(spacing: YBZ.Space.s3) {
            SettingsIcon(symbol: tab.symbol, isOn: shown)
            Text(tab.label).ybzText(.body).foregroundStyle(shown ? YBZ.Palette.textPrimary : YBZ.Palette.textMuted)
            Spacer()
            Toggle(isOn: Binding(get: { shown }, set: { value in withAnimation(Motion.animation(YBZ.Timing.layout)) { model.setTab(tab, shown: value) } })) { EmptyView() }
                .toggleStyle(.ybz)
                .fixedSize()
                .accessibilityLabel("Show \(tab.label) tab")
                // The last tab shown stays: the open island needs a page.
                .disabled(shown && model.visibleTabs.count == 1)
                .help(shown ? "Shown in the open island. Turn off to leave \(tab.label) out." : "Left out of the open island. Turn on to show \(tab.label).")
            Button { withAnimation(Motion.animation(YBZ.Timing.layout)) { model.moveTab(tab, by: -1) } } label: {
                Image(systemName: "chevron.up")
            }
            .buttonStyle(.ybzIcon)
            .disabled(index == 0)
            .help("Move \(tab.label) left")
            .accessibilityLabel("Move \(tab.label) left")
            Button { withAnimation(Motion.animation(YBZ.Timing.layout)) { model.moveTab(tab, by: 1) } } label: {
                Image(systemName: "chevron.down")
            }
            .buttonStyle(.ybzIcon)
            .disabled(index == count - 1)
            .help("Move \(tab.label) right")
            .accessibilityLabel("Move \(tab.label) right")
        }
    }
}

/// A small, still picture of the island, so the page shows what it changes. The island always
/// draws dark (it sits on the black notch), so its preview does too.
private struct IslandPreview: View {
    var body: some View {
        HStack(spacing: 0) {
            RoundedRectangle(cornerRadius: YBZ.Radius.chip, style: .continuous)
                .fill(YBZ.Glass.active)
                .frame(width: YBZ.Space.s6, height: YBZ.Space.s6)
                .overlay(Image(systemName: "music.note").font(.system(size: YBZ.Space.s3, weight: .bold)).foregroundStyle(YBZ.Palette.textPrimary))
            Spacer()
            HStack(spacing: YBZ.Space.s2) {
                AgentGlyph(kind: .claude, size: 11)
                Image(systemName: "waveform").font(.system(size: YBZ.Size.iconSmall, weight: .bold)).foregroundStyle(YBZ.Palette.textPrimary)
            }
        }
        .padding(.horizontal, YBZ.Space.s3)
        .frame(width: 300, height: 36)
        // The notch's own black: the silhouette follows the notch, not a YBZ surface.
        .background(IslandShape(bottomRadius: 14, topRadius: 6).fill(.black))
        .environment(\.colorScheme, .dark)
        .accessibilityHidden(true)
    }
}

private struct MediaSettingsPage: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        Form {
            Section { PageHeader(section: .media, detail: "Any app that plays audio or video shows up, with controls.") }
            Section {
                ToggleRow(symbol: "play.circle", title: "Spotify and Music, always",
                          detail: "Read them directly, so a paused Spotify stays one tap away while a video plays elsewhere",
                          isOn: $model.controlPlayers)
                Text("macOS asks once for permission to talk to each app. LiveIsland never opens them on its own.")
                    .settingsDetail()
            } header: {
                SettingsSectionTitle("Players")
            }
            Section {
                ToggleRow(symbol: "waveform", title: "Live waveform",
                          detail: "Bars that move with the music you're playing", isOn: $model.liveWaveform)
                Text("macOS asks once for permission to record system audio. LiveIsland only measures how loud each part of the sound is while music plays; it never records or stores it. Without permission, the island shows the animated symbol.")
                    .settingsDetail()
            } header: {
                SettingsSectionTitle("Waveform")
            }
            SingWithMeSettings(sing: model.singWithMe)
            Section {
                if model.players.isEmpty {
                    Text("Nothing is playing").ybzText(.body).foregroundStyle(YBZ.Palette.textMuted)
                }
                ForEach(model.players, id: \.bundleIdentifier) { player in
                    HStack(spacing: YBZ.Space.s3) {
                        Artwork(image: model.artwork(for: player)?.image, size: YBZ.Space.s8 + YBZ.Space.s1, corner: YBZ.Radius.tab)
                        VStack(alignment: .leading, spacing: YBZ.Space.half) {
                            Text(player.title).ybzText(.body).foregroundStyle(YBZ.Palette.textPrimary).lineLimit(1)
                            Text([AppInfo.name(player.bundleIdentifier), player.artist.isEmpty ? nil : player.artist]
                                .compactMap { $0 }.joined(separator: " · "))
                                .settingsDetail().lineLimit(1)
                        }
                        Spacer()
                        // Playing is brighter and heavier than paused: no colour needed.
                        Text(player.isPlaying ? "Playing" : "Paused")
                            .ybzText(player.isPlaying ? .tab : .caption)
                            .foregroundStyle(player.isPlaying ? YBZ.Palette.textPrimary : YBZ.Palette.textMuted)
                    }
                }
            } header: {
                SettingsSectionTitle("Playing now")
            }
            if let output = model.output {
                Section {
                    LabeledContent {
                        HStack(spacing: YBZ.Space.s2) {
                            Image(systemName: "speaker.fill").foregroundStyle(YBZ.Palette.iconInactive)
                            Slider(value: Binding(get: { Double(output.volume) }, set: { model.volume.setVolume(Float($0)) }))
                                .frame(width: 200)
                                .disabled(!output.canSetVolume)
                            Image(systemName: "speaker.wave.3.fill").foregroundStyle(YBZ.Palette.iconInactive)
                        }
                    } label: {
                        RowLabel(symbol: output.isBluetooth ? HeadphoneSymbol.name(for: output.device) : "hifispeaker", title: output.device)
                    }
                    if output.choices.count > 1 {
                        Picker(selection: Binding(get: { output.uid }, set: { model.volume.select($0) })) {
                            ForEach(output.choices) { choice in
                                Text(choice.name).tag(choice.id)
                            }
                        } label: {
                            Text("Play sound through").ybzText(.body).foregroundStyle(YBZ.Palette.textPrimary)
                        }
                    }
                } header: {
                    SettingsSectionTitle("Sound output")
                }
            }
        }
    }
}

private struct AgentsSettingsPage: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        Form {
            Section { PageHeader(section: .agents, detail: "Follow coding agents from the notch: who's working, who needs you, and how much is left.") }
            Section {
                agentToggle(.claude, detail: "Sessions from ~/.claude/projects", isOn: $model.showClaude)
                agentToggle(.codex, detail: "Sessions from ~/.codex/sessions", isOn: $model.showCodex)
                ToggleRow(symbol: "speaker.wave.2", title: "Play a sound",
                          detail: "When an agent finishes, or stops to ask you something", isOn: $model.agentSounds)
                ToggleRow(symbol: "bell.badge", title: "Notify when the island is hidden",
                          detail: "When an agent needs you over a full-screen app or while the screen is locked. Focus decides when it shows.",
                          isOn: $model.notifyWhenHidden)
                if model.notificationsDenied {
                    SettingsNotice(text: "Notifications are off for LiveIsland. Allow them in System Settings › Notifications.",
                                   symbol: "exclamationmark.triangle")
                }
                QuietInFocusRow(focus: model.focus)
            } header: {
                SettingsSectionTitle("Agents")
            }
            AccountsShortcutSection()
            Section {
                if model.agents.claudeLimits == nil, let jq = ClaudeStatusLine.missingJQNote {
                    SettingsNotice(text: jq, symbol: "exclamationmark.triangle")
                }
                if ClaudeStatusLine.needsUpdate {
                    VStack(alignment: .leading, spacing: YBZ.Space.s2) {
                        Text("Your status line has LiveIsland's lines from an earlier version, which don't say which session reported the limits. Update them so each account gets its own numbers.")
                            .ybzText(.body).foregroundStyle(YBZ.Palette.textSecondary).fixedSize(horizontal: false, vertical: true)
                        Button("Update My Status Line") { model.installStatusLine() }.buttonStyle(.ybzPrimary)
                    }
                }
                if let limits = model.agents.claudeLimits {
                    ForEach(limits.windows, id: \.windowMinutes) { window in
                        LabeledContent {
                            HStack(spacing: YBZ.Space.s2) {
                                YBZProgressBar(value: min(window.usedPercent, 100) / 100, isError: window.usedPercent >= 100)
                                    .frame(width: 140)
                                Text("\(Int(window.usedPercent.rounded()))%").ybzText(.body, numbers: true)
                                    .foregroundStyle(YBZ.Palette.textPrimary)
                                    .frame(width: 40, alignment: .trailing)
                            }
                        } label: {
                            Text(window.windowMinutes == 300 ? "5-hour limit" : "Weekly limit").ybzText(.body)
                        }
                    }
                    LabeledContent {
                        Text(limits.observedAt, format: .relative(presentation: .named))
                            .ybzText(.body, numbers: true).foregroundStyle(YBZ.Palette.textSecondary)
                    } label: {
                        Text("Updated").ybzText(.body)
                    }
                } else if ClaudeStatusLine.isInstalled {
                    SettingsNotice(text: "Added to your status line. The numbers appear after Claude Code's next reply.",
                                   symbol: "checkmark.circle.fill")
                } else {
                    VStack(alignment: .leading, spacing: YBZ.Space.s3) {
                        Text("Claude Code shares its usage limits, in percent, only with its status line. LiveIsland can add three lines to your status line script that pass them on; your script keeps working as before, and a copy of it is saved first.")
                            .ybzText(.body).foregroundStyle(YBZ.Palette.textSecondary).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: YBZ.Space.s2) {
                            Button("Add to My Status Line") { model.installStatusLine() }.buttonStyle(.ybzPrimary)
                            Button("Copy the Lines") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(ClaudeStatusLine.block, forType: .string)
                            }
                            .buttonStyle(.ybzGhost)
                        }
                        if let note = model.statusLineNote {
                            Text(note).ybzText(.caption).foregroundStyle(YBZ.Palette.textSecondary).fixedSize(horizontal: false, vertical: true)
                        }
                        Text("They go inside the status line script, after it reads its input. Typed into a terminal they do nothing: there's no input there.")
                            .settingsDetail().fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, YBZ.Space.s1)
                }
                // Numbers land on an account only from a session started after the latest
                // switch, or when they match its reset times: say so, not "the last one used".
                Text("These are the latest numbers Claude Code reported, from the account it was using. With several accounts, each one keeps its own: the island and the Accounts tab show the account in use, with numbers from sessions started after you switched to it.")
                    .settingsDetail().fixedSize(horizontal: false, vertical: true)
            } header: {
                SettingsSectionTitle("Claude Code limits")
            }
            if let usage = model.agents.usage {
                Section {
                    valueRow("This 5-hour window", "\(Format.tokens(usage.windowTokens)) · \(usage.windowRequests) replies")
                    valueRow("Today", "\(Format.tokens(usage.todayTokens)) · \(usage.todayRequests) replies")
                    valueRow("Today by kind", "In \(Format.tokens(usage.today.input)) · Out \(Format.tokens(usage.today.output)) · Cache write \(Format.tokens(usage.today.cacheWrite)) · Cache read \(Format.tokens(usage.today.cacheRead))")
                    valueRow("Estimated cost today", Format.cost(usage.todayCost))
                    if usage.windowStart != nil {
                        valueRow("Estimated cost this window", Format.cost(usage.windowCost))
                    }
                    let report = UsageReport(history: model.agents.usageHistory)
                    if !report.isEmpty {
                        valueRow("Last 30 days", "\(Format.cost(report.cost)) · \(Format.tokens(report.tokens)) tokens")
                    }
                    Text("Estimates at API list prices, cache reads left out of the token counts. A subscription isn't billed per token. A \"+\" means some replies came from a model without a known price.")
                        .settingsDetail().fixedSize(horizontal: false, vertical: true)
                } header: {
                    SettingsSectionTitle("Claude Code tokens")
                }
            }
            if model.showCodex, let tokens = model.agents.codexTodayTokens {
                Section {
                    valueRow("Today", Format.tokens(tokens))
                    valueRow("Last 30 days", Format.tokens(model.agents.codexHistory.reduce(0) { $0 + $1.tokens }))
                } header: {
                    SettingsSectionTitle("Codex tokens")
                }
            }
        }
    }

    /// A label and its number, the number in tabular figures (it updates in place).
    private func valueRow(_ title: String, _ value: String) -> some View {
        LabeledContent {
            Text(value).ybzText(.body, numbers: true).foregroundStyle(YBZ.Palette.textSecondary)
        } label: {
            Text(title).ybzText(.body).foregroundStyle(YBZ.Palette.textPrimary)
        }
    }

    private func agentToggle(_ kind: AgentKind, detail: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: YBZ.Space.s3) {
                AgentAvatar(kind: kind, state: .idle, size: 28)
                VStack(alignment: .leading, spacing: YBZ.Space.half) {
                    Text(kind.displayName).ybzText(.body).foregroundStyle(YBZ.Palette.textPrimary)
                    Text(detail).settingsDetail()
                }
            }
        }
        .toggleStyle(.ybz)
    }
}

/// About, as a YBZ panel: left-aligned, the app's name as the headline, one primary action.
private struct AboutPage: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        VStack(alignment: .leading, spacing: YBZ.Space.s6) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 128, height: 128)
            VStack(alignment: .leading, spacing: YBZ.Space.s1) {
                Text("LiveIsland").ybzText(.headline).foregroundStyle(YBZ.Palette.textPrimary)
                Text("Version \(version)").ybzText(.body, numbers: true).foregroundStyle(YBZ.Palette.textMuted)
                AboutUpdateLine(updater: model.updater)
            }
            Text("Now playing, AI agents, calls, AirPods, timers and your calendar, living in the notch.")
                .ybzText(.body).foregroundStyle(YBZ.Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: YBZ.Space.s2) {
                Button("Open the Island") { model.expand() }.buttonStyle(.ybzPrimary)
                Button("Island Settings") { model.openSettings(.island) }.buttonStyle(.ybzGhost)
            }
            Spacer(minLength: YBZ.Space.s6)
            VStack(alignment: .leading, spacing: YBZ.Space.s1) {
                Text("© 2026 Aissam Irhir · MIT License")
                Text("Now playing through mediaremote-adapter by ungive (BSD-3-Clause)")
            }
            .settingsDetail()
        }
        .frame(maxWidth: 400, alignment: .leading)
        .padding(.horizontal, YBZ.Space.s10)
        .padding(.top, YBZ.Space.s12)
        .padding(.bottom, YBZ.Space.s6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// Software Update, like the one in System Settings: the version running, whether a newer
/// one is out and what's in it, and the button that installs it.
private struct SoftwareUpdatePage: View {
    @EnvironmentObject private var model: IslandModel
    @ObservedObject var updater: Updater

    var body: some View {
        Form {
            Section { PageHeader(section: .updates, detail: "New versions of LiveIsland, from its releases on GitHub.") }
            Section {
                status
                if let release = updater.availableRelease {
                    if !release.notes.isEmpty {
                        Text(notes(release.notes)).ybzText(.body).foregroundStyle(YBZ.Palette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: YBZ.Space.s2) {
                        // After a failure the same button tries again, and the page is where to get it by hand.
                        Button(isFailed ? "Try Again" : "Update Now") { Task { await updater.install() } }.buttonStyle(.ybzPrimary)
                        Link(isFailed ? "Open Release Page" : "Release Notes", destination: release.page).buttonStyle(.ybzGhost)
                        Spacer()
                        if release.size > 0 {
                            Text(ByteCountFormatter.string(fromByteCount: Int64(release.size), countStyle: .file))
                                .settingsDetail().monospacedDigit()
                        }
                    }
                }
            }
            Section {
                ToggleRow(symbol: "clock.arrow.circlepath", title: "Check for updates automatically",
                          detail: "Once a day, LiveIsland asks GitHub whether a newer version is out. It never installs one without you.",
                          isOn: $model.checkForUpdates)
                Text("Updating replaces LiveIsland where it is and opens the new version. Until LiveIsland is notarized by Apple, macOS may ask again for the permissions it uses.")
                    .settingsDetail()
            }
        }
    }

    /// The state's symbol: brightness and the symbol carry it; red only for a failure.
    private func stateIcon(_ symbol: String, color: Color = YBZ.Palette.iconActive) -> some View {
        Image(systemName: symbol).font(.system(size: YBZ.Space.s6, weight: .regular)).foregroundStyle(color)
            .frame(width: YBZ.Space.s8)
    }

    @ViewBuilder private var status: some View {
        HStack(spacing: YBZ.Space.s3) {
            switch updater.state {
            case .checking:
                ProgressView().controlSize(.small).frame(width: YBZ.Space.s8)
                Text("Checking for updates…").ybzText(.body)
            case .downloading(let release, let progress):
                stateIcon("arrow.down.circle")
                VStack(alignment: .leading, spacing: YBZ.Space.s1) {
                    Text("Downloading LiveIsland \(release.version.description)…").ybzText(.body)
                    // A bar that fills as the bytes arrive, or an indeterminate one until they do.
                    if let fraction = progress?.fraction {
                        YBZProgressBar(value: fraction)
                    } else {
                        ProgressView().progressViewStyle(.linear)
                    }
                    if let progress, progress.expected > 0 {
                        Text("\(bytes(progress.received)) of \(bytes(progress.expected))")
                            .ybzText(.caption, numbers: true).foregroundStyle(YBZ.Palette.textMuted)
                    }
                }
            case .installing(let release):
                ProgressView().controlSize(.small).frame(width: YBZ.Space.s8)
                Text("Installing LiveIsland \(release.version.description). It reopens in a moment.").ybzText(.body)
            case .available(let release):
                stateIcon("arrow.down.circle.fill")
                VStack(alignment: .leading, spacing: YBZ.Space.half) {
                    Text("LiveIsland \(release.version.description) is available").ybzText(.tab)
                    Text("You have version \(updater.currentVersion)").settingsDetail()
                }
            case .failed(let message, _):
                stateIcon("exclamationmark.triangle.fill", color: YBZ.Palette.error)
                Text(message).ybzText(.body).foregroundStyle(YBZ.Palette.errorText).fixedSize(horizontal: false, vertical: true)
            case .upToDate, .idle:
                stateIcon(updater.state == .upToDate ? "checkmark.seal.fill" : "app.badge",
                          color: updater.state == .upToDate ? YBZ.Palette.iconActive : YBZ.Palette.iconInactive)
                VStack(alignment: .leading, spacing: YBZ.Space.half) {
                    Text(updater.state == .upToDate ? "LiveIsland is up to date" : "LiveIsland \(updater.currentVersion)")
                        .ybzText(.tab)
                    Text(checkedLine).settingsDetail()
                }
            }
            Spacer()
            if updater.canCancel {
                Button("Cancel") { updater.cancel() }.buttonStyle(.ybzGhost)
            } else if updater.availableRelease == nil {
                Button("Check Now") { Task { await updater.check() } }
                    .buttonStyle(.ybzGhost)
                    .disabled(updater.isBusy)
            }
        }
    }

    private var isFailed: Bool {
        if case .failed = updater.state { return true }
        return false
    }

    private func bytes(_ count: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: count, countStyle: .file)
    }

    private var checkedLine: String {
        guard let checked = updater.lastChecked else { return "Version \(updater.currentVersion)" }
        let ago = Date().timeIntervalSince(checked) < 60 ? "just now" : RelativeDateTimeFormatter().localizedString(for: checked, relativeTo: Date())
        return "Version \(updater.currentVersion) · checked \(ago)"
    }

    /// The release notes' Markdown, shown with its bold and code; lines stay lines.
    private func notes(_ markdown: String) -> AttributedString {
        (try? AttributedString(markdown: markdown, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(markdown)
    }
}

/// A count in the sidebar, like System Settings' Software Update, when a new version is out:
/// YBZ's mono action colours, since a new version isn't an error.
private struct UpdateBadge: View {
    @ObservedObject var updater: Updater

    var body: some View {
        if updater.availableRelease != nil {
            Text("1").ybzText(.micro, numbers: true).foregroundStyle(YBZ.Palette.actionText)
                .padding(.horizontal, YBZ.Space.s1 + YBZ.Space.half).padding(.vertical, YBZ.Space.half)
                .background(YBZ.Palette.actionBackground, in: RoundedRectangle(cornerRadius: YBZ.Radius.chip, style: .continuous))
        }
    }
}

/// Under the version on About: a way to the update, when there is one.
private struct AboutUpdateLine: View {
    @EnvironmentObject private var model: IslandModel
    @ObservedObject var updater: Updater

    var body: some View {
        if let release = updater.availableRelease {
            Button("Version \(release.version.description) is available") { model.openSettings(.updates) }
                .buttonStyle(.ybzGhost)
                .padding(.top, YBZ.Space.s1)
        }
    }
}

/// Times for accounts, with their time zone, so a reset isn't misread, in the person's own
/// 12- or 24-hour clock. The formatters are kept (they're asked for on every redraw) and made
/// again when the clock setting, the language or the time zone changes.
enum TaskTime {
    private static let format: TaskTimeFormat = {
        let format = TaskTimeFormat()
        for name in [NSLocale.currentLocaleDidChangeNotification, .NSSystemTimeZoneDidChange] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in format.reset() }
        }
        return format
    }()

    /// "15:40 CET" today, "Wed 3 Dec, 15:40 CET" another day.
    static func text(_ date: Date) -> String { format.text(date) }

    /// For the island, where there's little room: "23:56", or "Wed 03:40" on another day.
    static func short(_ date: Date) -> String { format.short(date) }
}

/// While neither switcher is installed: what they do, and the way to set one up. It goes
/// once claude-swap or ccswap is there.
private struct SwitchingSetUpSection: View {
    @EnvironmentObject private var model: IslandModel
    @ObservedObject var claude: ClaudeSwapController
    @ObservedObject var codex: CodexSwapController

    var body: some View {
        if claude.executable == nil && codex.executable == nil {
            Section {
                HStack(spacing: YBZ.Space.s3) {
                    RowLabel(symbol: SettingsSection.accounts.symbol, title: "Switch Claude Code and Codex accounts",
                             detail: "By hand from the island, or before one runs out. One click installs the switcher and adds the account you use now.")
                    Spacer(minLength: YBZ.Space.s2)
                    Button("Set Up Account Switching") { model.openSettings(.accounts) }.buttonStyle(.ybzPrimary)
                }
            } header: {
                SettingsSectionTitle("Accounts")
            }
        }
    }
}

/// The Accounts page, one click away for each tool.
private struct AccountsShortcutSection: View {
    @EnvironmentObject private var model: IslandModel

    var body: some View {
        Section {
            row(.claude, tool: "claude-swap", count: model.claudeSwap.accounts?.count, installed: model.claudeSwap.executable != nil)
            row(.codex, tool: "ccswap", count: model.codexSwap.accounts?.count, installed: model.codexSwap.executable != nil)
        } header: {
            SettingsSectionTitle("Accounts")
        }
    }

    private func row(_ kind: AgentKind, tool: String, count: Int?, installed: Bool) -> some View {
        HStack(spacing: YBZ.Space.s3) {
            AgentAvatar(kind: kind, state: .idle, size: 28)
            VStack(alignment: .leading, spacing: YBZ.Space.half) {
                Text("\(kind.displayName) accounts").ybzText(.body).foregroundStyle(YBZ.Palette.textPrimary)
                Text(installed ? "Switched by \(tool)" + (count.map { " · " + Spoken.count($0, "account", "accounts") } ?? "") : "Set up \(tool) to switch them")
                    .settingsDetail()
            }
            Spacer()
            Button("Open") { model.openSettings(.accounts, anchor: kind.rawValue) }.buttonStyle(.ybzGhost)
        }
    }
}

/// "Auto" in the sidebar while a tool switches accounts automatically: a YBZ badge, no green.
private struct AutoBadge: View {
    @ObservedObject var claude: ClaudeSwapController
    @ObservedObject var codex: CodexSwapController

    var body: some View {
        if (claude.autoSwitch && claude.executable != nil) || (codex.autoSwitch && codex.executable != nil) {
            YBZBadge(text: "Auto")
        }
    }
}
