// The menu as data: the same sections as Panel.qml, with its words, laid out
// the way a Mac menu is. StatusItem.swift draws it; `--dump-menu` prints it,
// which is what the tests compare.
//
// What Cordelia does only at a terminal is never run from here: making the
// recovery phrase, adding and accepting a device, clearing a notice. For each
// of those a command is copied, for a person to paste into a terminal.
// Removing a device is not offered: no command for it is copied.

import Foundation

/// What a row does when clicked. Actions.swift carries each one out.
enum Act {
    /// The switch: on or off, as the row showed it when it was clicked.
    case setSync(on: Bool)
    case startNode
    /// Open a terminal that runs `cordelia msg log`, where the person reads the messages
    /// and marks them read. The menu marks nothing itself.
    case readMessages
    /// Open the messages between the person's agents as a Markdown page (Messages.swift):
    /// `cordelia msg log` is run for each of `folders`, away from a terminal, where it marks
    /// nothing. Offered only where the settings ask for it.
    case messagesPage(folders: [String], shared: [ChannelWaiting])
    /// Open the Messages window (MessagesWindow.swift). It asks the node itself when it opens,
    /// and again when the person asks. Offered only where the settings ask for it.
    case messagesWindow
    case home(on: Bool)
    /// Sync a folder the node lists, with what its row says maps it.
    case map(args: [String], cwd: String, under: String, title: String)
    /// Stop syncing a mapped folder from this device: by its folder, which
    /// names one mapping and no other, or by its name where the node lists no
    /// folder for it.
    case stop(target: String, title: String)
    /// The notice of the folders that stopped syncing has been seen.
    case noticeSeen
    case copyKey
    /// Put a command on the clipboard and say `note`. Runs nothing.
    case copyText(String, note: String)
    /// The command that adds a device, with the other device's key in it
    /// where the clipboard holds one. `own` is this device's key, which is
    /// not taken for the other's. Runs nothing.
    case copyAddDevice(own: String)
    case open(String)
    case openURL(String)
    case openLoginItems
    /// Open a terminal that runs `cordelia status`.
    case statusInTerminal
    /// Follow the node's log in a terminal: its last lines, then each new one.
    case showLog(String)
    /// Ask the node again now.
    case refresh
    case about
    case quit

    /// A short name for the log and the dump. Never a key or a clipboard value.
    var name: String {
        switch self {
        case .setSync(let on): return "sync " + (on ? "on" : "off")
        case .startNode: return "start-node"
        case .readMessages: return "read-messages"
        case .messagesPage: return "messages-page"
        case .messagesWindow: return "messages-window"
        case .home(let on): return "home " + (on ? "on" : "off")
        case .map(_, _, let under, let title): return "map \(title)" + (under.isEmpty ? "" : " as \(under)")
        case .stop(_, let title): return "stop \(title)"
        case .noticeSeen: return "notice-seen"
        case .copyKey: return "copy-key"
        case .copyText: return "copy"
        case .copyAddDevice: return "copy-add-device"
        case .open(let path): return "open \(path)"
        case .openURL(let url): return "open-url \(url)"
        case .openLoginItems: return "open-login-items"
        case .statusInTerminal: return "status-in-terminal"
        case .showLog(let path): return "show-log \(path)"
        case .refresh: return "refresh"
        case .about: return "about"
        case .quit: return "quit"
        }
    }
}

/// The cordelia command a row runs, for the rows that run exactly one. Actions
/// runs what this returns and the dump prints it, so the tests cover what a
/// click would execute.
func command(for act: Act) -> [String]? {
    switch act {
    // Turning sync on again keeps what was set before: the folders that are mapped.
    case .setSync(let on): return on ? ["sync", "claude"] : ["sync", "off"]
    // Home memory is the home directory, mapped: on maps it under the name it
    // last had here, and off unmaps it.
    case .home(let on): return ["sync", "home", on ? "on" : "off"]
    case .map(let args, _, _, _): return args
    case .stop(let target, _): return ["sync", "unmap", target]
    case .noticeSeen: return ["sync", "status", "--seen"]
    // Once for each folder that syncs, in that folder, with no terminal.
    case .messagesPage, .messagesWindow: return ["msg", "log"]
    default: return nil
    }
}

/// How long a click's command may take, in seconds, before it is ended. The first sync of a
/// name brings what was written before the last change of devices, and `cordelia sync map`
/// waits up to 210 seconds for that. So it answers by itself, and is not cut off.
func mostSeconds(for act: Act) -> Double {
    switch act {
    case .map, .home(on: true): return 240
    default: return 60
    }
}

/// The add-device command for what the clipboard holds, and what to say of it.
///
/// What the clipboard holds is a key only as a whole: its two ends are
/// trimmed, and nothing in it is joined across a space or a line. This
/// device's own key is not taken for the other's.
func addDeviceCommand(clipboard: String, own: String) -> (command: String, note: String) {
    let key = clipboard.trimmingCharacters(in: .whitespacesAndNewlines)
    if isKey(key) && key != own {
        let shown = key.count > 22 ? String(key.prefix(16)) + "…" + String(key.suffix(6)) : key
        return ("cordelia add-device \(key) --name <label>",
                "Copied, with the key \(shown) from the clipboard. Put a name in and run it in a terminal.")
    }
    return ("cordelia add-device <key> --name <label>",
            "Copied. Put the key of the other device and a name in, and run it in a terminal.")
}

/// Whether macOS will start the node at the next login (see Login.swift).
enum NodeAgent: String {
    case ok
    case needsApproval = "needs-approval"
    case absent
}

enum Tone: String {
    case normal
    /// A line that only informs, greyed as a Mac menu greys it.
    case info
    /// A row that says something and does nothing, drawn as text and not
    /// greyed: it has no highlight, so it does not look as if a click did
    /// something.
    case plain
    /// What to know of: the node's amber.
    case amber
    /// What to act on now: the node's red, and what only this menu knows.
    case urgent
}

/// The colour of a row's symbol. A symbol with none is drawn as the row's text is.
enum Tint: String {
    case green, orange, red, grey
}

struct Row {
    var title: String
    var subtitle: String? = nil
    /// nil for a row with no tick column.
    var checked: Bool? = nil
    var act: Act? = nil
    var tip: String? = nil
    var tone: Tone = .normal
    var children: [Row] = []
    var separator = false
    /// An SF Symbol before the title, and its colour.
    var symbol: String? = nil
    var tint: Tint? = nil

    static let line = Row(title: "", separator: true)
    var enabled: Bool { act != nil || !children.isEmpty }
}

/// The dot before an amber row's words, as a character of its title, and its colour.
///
/// An amber row has its words in the menu's own text colour: orange words do
/// not read in a light menu, which lets through what is behind it. The amber
/// is a dot before the words. The dot is in the title and not a symbol beside
/// it, since a menu may show no symbols.
func dot(_ row: Row) -> Tint? {
    row.tone == .amber ? .orange : nil
}

/// A row with a level opens the full status at a terminal where it has
/// nothing else to do, and the command is installed. macOS greys the title of
/// a row that cannot be clicked, whatever its colour, and these are the rows
/// to read. A menu cuts a long line too, and the status has it whole.
func opened(_ rows: [Row], installed: Bool) -> [Row] {
    rows.map { row in
        var row = row
        row.children = opened(row.children, installed: installed)
        if installed, row.tone == .amber || row.tone == .urgent, !row.separator, row.act == nil, row.children.isEmpty {
            row.act = .statusInTerminal
        }
        return row
    }
}

/// A row that says something and does nothing. A Mac menu does not wrap, so a
/// long line is cut and the whole of it is the tip.
private func note(_ text: String, _ tone: Tone = .info) -> Row {
    let most = 96
    let value = cut(text, 100_000)
    return Row(title: cut(value, most), tip: value.count > most ? value : nil, tone: tone)
}

struct MenuTree {
    var symbol: String
    /// Red: drawn in red, as the menu bar draws what needs a person.
    var urgent: Bool
    /// Amber: the alert in outline at the mark's corner, and not highlighted.
    var amber: Bool
    /// Drawn dimmed, as an inactive menu bar item is: nothing is being passed on.
    var dimmed: Bool
    /// A speech bubble at the mark's corner: messages wait for the person (Panel.qml's bar mark).
    var bubble: Bool
    var tooltip: String
    var rows: [Row]
}

/// The sign drawn at the corner of Cordelia's mark (Mark.swift): the level
/// where one holds, and the state the node reports where none does. With no
/// sign the mark shows alone. The panel uses Nerd Font glyphs; these are their
/// equivalents.
let SYMBOLS: [String: String] = [
    "red": "exclamationmark.triangle.fill",
    "amber": "exclamationmark.triangle",
    "syncing": "arrow.triangle.2.circlepath",
    "offline": "icloud.slash",
]

// ── What the rows say, as Panel.qml says it ──────────────────────────────

/// What a folder that syncs has to say for itself, where it has anything:
/// why it did not sync, or what of it could not.
func folderSays(_ p: Project) -> String {
    if let error = p.error { return "Error: " + plain(error) }
    if p.waiting { return "Waiting for its channel to be fetched from a relay" }
    if p.tooLarge.count == 1 { return "Too large to sync: " + plain(p.tooLarge[0]) }
    if p.tooLarge.count > 1 { return "\(p.tooLarge.count) files too large to sync" }
    if p.failed > 0 { return p.failed == 1 ? "1 file could not be synced" : "\(p.failed) files could not be synced" }
    return ""
}

func homeSays(_ m: Model) -> String {
    let about = "What Claude remembers outside any project"
    if !m.home { return m.homeAvailable ? "Your other devices sync it" : about }
    let says = m.homeEntry.map(folderSays) ?? ""
    if !says.isEmpty { return says }
    if m.staysHere { return "Stays on this machine" }
    return m.homeName != "~" ? "Syncs as " + plain(m.homeName) : about
}

/// Where a relay stands: whether it is connected, whether it holds the latest
/// change of this person's devices, and what it last refused for room.
func relaySays(_ r: Relay) -> String {
    var says: [String] = []
    if r.connected {
        says.append(r.secs.map { "Connected " + duration($0) } ?? "Connected")
    } else if r.state.isEmpty {
        says.append("Not connected")
    } else {
        says.append(sentence(r.state) + (r.error.isEmpty ? "" : ": " + r.error))
    }
    if r.latest == "yes" { says.append("holds the latest change") }
    else if r.latest == "no" { says.append("does not hold the latest change yet") }
    else if r.latest == "unknown" { says.append("has not said whether it holds the latest change") }
    if !r.noRoom.isEmpty { says.append(r.noRoom) }
    return says.joined(separator: " · ")
}

/// A node goes on running the version it was started as until it is restarted.
func versionSays(_ m: Model) -> String {
    let node = m.nodeVersion.isEmpty ? "The node is older than the command, and"
        : "The node is version " + plain(m.nodeVersion) + " and"
    return node + " the command is version " + plain(m.version) + ". Restart the node."
}

/// `1.5 MB`, `12.0 KB`, as `cordelia stats` writes a size.
func bytes(_ n: Int) -> String {
    n > 1_048_576 ? String(format: "%.1f MB", Double(n) / 1_048_576) : String(format: "%.1f KB", Double(n) / 1024)
}

/// Whether `cordelia stats` may be run: only beside a running node of the
/// command's own version, on a person's device. It opens the database itself.
func maySize(_ m: Model) -> Bool {
    m.running && m.state != "busy" && !m.version.isEmpty && m.nodeVersion == m.version && m.role == "personal"
}

/// How much memory this device stores, as the first line says it while
/// memory is in step: "(221.2 KB)". "" where that is not known, or where the
/// node is not simply in step. The panel says the size in its foot, beside the
/// version of Cordelia. Here the size sits with the summary (CEO, 2026-10-09),
/// and the foot, since the contributor's layout (seed-drill/cordelia-node#391), has the version.
func stored(_ m: Model, storedBytes: Int?) -> String {
    guard m.state == "synced", let n = storedBytes, maySize(m) else { return "" }
    return " (" + bytes(n) + ")"
}

func buildMenu(_ m: Model, config: Config, home: String, cliVersion: String = "",
               nodeAgent: NodeAgent = .ok, storedBytes: Int? = nil, now: Date = Date()) -> MenuTree {
    let never = config.never
    let bad = violations(m, never: never, home: home)
    // The node runs now and will not be started at the next login.
    let blocked = m.installed && nodeAgent == .needsApproval
    // The level is the node's. Red is what to act on now: so is its state
    // "attention" where it gives no level, and so is what only this menu
    // knows. Amber is what to know of.
    let red = m.level == "red" || (m.level.isEmpty && m.state == "attention") || !bad.isEmpty || blocked
    let amber = !red && m.level == "amber"
    let sign = red ? "red" : (amber ? "amber" : m.state)
    var rows: [Row] = []

    // The foot (cordelia-node#391): what is behind the menu. The versions, of
    // Cordelia and of this menu, are in About Cordelia, and in no row of their own.
    var tail: [Row] = [.line]
    if m.installed {
        tail.append(Row(title: "Full status in Terminal", act: .statusInTerminal,
                        tip: "Opens a terminal that runs cordelia status"))
        tail.append(Row(title: "Show log", act: .showLog(home + "/.cordelia/logs/cordelia.log"),
                        tip: "Opens a terminal with the last lines of the node's log, and each new one"))
        tail.append(Row(title: "Refresh", act: .refresh, tip: "Asks the node again now"))
    }
    tail.append(Row(title: "About Cordelia", act: .about))
    tail.append(Row(title: "Quit Cordelia Menu", act: .quit, tip: "The node keeps running and memory keeps syncing"))
    func tree(_ rows: [Row]) -> MenuTree {
        MenuTree(symbol: SYMBOLS[sign] ?? MARK,
                 urgent: red,
                 amber: amber,
                 dimmed: !red && !amber && ["off", "stopped", "offline", "uninitialised"].contains(m.state),
                 // As the panel: only where no sign shows at the mark's corner.
                 bubble: m.unreadForYou > 0 && SYMBOLS[sign] == nil,
                 tooltip: (m.summary.isEmpty ? "Cordelia" : "Cordelia: " + plain(m.summary))
                     + (m.unreadForYou > 0 ? ". " + forYou(m.unreadForYou) : ""),
                 rows: opened(rows, installed: m.installed) + tail)
    }

    if !m.installed {
        rows.append(Row(title: "Not set up on this Mac", tone: .info))
        rows.append(.line)
        rows.append(Row(title: "Install Cordelia…", act: .openURL("https://seeddrill.ai/install")))
        return tree(rows)
    }

    // The answer in one line, with a dot of the level's colour (cordelia-node#391).
    // Where nothing holds: "Everything is in sync" while memory is in step and
    // nothing else needs the person, and the node's summary, in its own words,
    // otherwise; with how much memory this device stores while it is in step.
    // Where anything holds, each is listed in its place, red first, as the node
    // says it.
    if m.holds.isEmpty {
        let calm = m.state == "synced" && !red && !amber
        var head = note((calm ? "Everything is in sync" : sentence(m.summary.isEmpty ? m.state : m.summary))
                        + stored(m, storedBytes: storedBytes))
        head.symbol = "circle.fill"
        head.tint = red ? .red : (amber ? .orange : (calm ? .green : .grey))
        rows.append(head)
    } else {
        for h in m.holds {
            var held = note(sentence(h.says), h.level == "red" ? .urgent : .amber)
            held.symbol = "circle.fill"
            held.tint = h.level == "red" ? .red : .orange
            rows.append(held)
        }
    }
    // What only other people can end, as the node says it: no level, so no
    // colour, and nothing of it on the icon or in the tooltip.
    for n in m.notes { rows.append(note(sentence(n))) }
    // The node is not the version of the command: it is to be restarted.
    if m.otherVersion {
        rows.append(note(versionSays(m), .urgent))
        rows.append(note("Until then, the node refuses changes. You can still turn sync off."))
    }
    for v in bad {
        rows.append(Row(title: "Never-sync, but syncing: \(v)", tone: .urgent))
    }
    if config.broken {
        rows.append(Row(title: "menubar.json can't be read: everything counts as never-sync", tone: .urgent))
    }
    if blocked {
        rows.append(Row(title: "Allow Cordelia to Start at Login…", act: .openLoginItems,
                        tip: "macOS has the node's background item switched off, so memory stops syncing at the next login. "
                           + "Click to open Login Items, then switch “cordelia” on.",
                        tone: .urgent))
    }
    // A node that runs and was too busy to answer in time: there is nothing to
    // start, and the menu asks again by itself.
    if m.state == "busy" { return tree(rows) }
    if !m.running {
        rows.append(.line)
        rows.append(Row(title: "Start Cordelia", act: .startNode,
                        tip: "It runs in the background and keeps memory the same on all your computers"))
        return tree(rows)
    }

    // ── Messages for you ── Always shown (cordelia-node#391). You read them, and
    // mark them read, at a terminal: the click opens one that runs
    // `cordelia msg log`. The menu never runs it itself, and shows no text,
    // unless the settings ask for the window or the page below.
    if config.messagesWindow {
        // Where the settings say "messages_window": true, the row opens the
        // Messages window, whatever the count: the count leaves out a message
        // between two agents of one device. Looking there marks nothing, and a
        // button in the window opens the terminal. The window has the page's
        // button in it too, so the page gets no row of its own.
        rows.append(Row(title: m.unreadForYou > 0 ? forYou(m.unreadForYou) : "No new messages",
                        act: .messagesWindow,
                        tip: "Opens your messages in a window. Looking marks nothing. A button there opens a terminal to mark them read.",
                        symbol: m.unreadForYou > 0 ? "envelope.badge" : "envelope"))
    } else if m.unreadForYou > 0 {
        rows.append(Row(title: forYou(m.unreadForYou), act: .readMessages,
                        tip: "Opens a terminal to read them. There you can mark them read.",
                        symbol: "envelope.badge"))
    } else {
        rows.append(Row(title: "No new messages", tone: .plain, symbol: "envelope"))
    }
    // The messages between your own agents as a Markdown page, where the
    // settings say "messages_markdown": true. Always there then: the count
    // above leaves out a message between two agents of one device. The page
    // marks nothing, and holds no text of a shared channel.
    if !config.messagesWindow && config.messagesMarkdown {
        var folders: [String] = []
        for mapping in m.mappings where !mapping.folder.isEmpty && !folders.contains(mapping.folder) {
            folders.append(mapping.folder)
        }
        rows.append(Row(title: "Read Messages as Markdown",
                        act: .messagesPage(folders: folders, shared: m.channelsWaiting),
                        tip: "Opens the messages between your agents as a page. Nothing is marked read.",
                        symbol: "doc.text"))
    }

    // Conflicts and the notice stay at the head: they show only when
    // something needs you.
    if !m.conflicts.isEmpty {
        let n = m.conflicts.count
        rows.append(Row(title: n == 1 ? "1 Conflict to Merge" : "\(n) Conflicts to Merge", tone: .urgent,
                        children: m.conflicts.map {
                            Row(title: plain(fileName($0)), act: .open($0),
                                tip: "Two machines edited this at once. Merge it, then delete this file.")
                        }))
    }

    /// A folder that does not sync, as the node lists it. It can be turned on
    /// only where the node says `cordelia sync map` would sync that folder.
    /// Where it needs a name from a person, a click copies the command.
    /// Otherwise it shows the node's reason, and nothing to click.
    func folderItem(_ f: FolderRow) -> Row {
        let detail = f.detail.isEmpty ? nil : f.detail
        // A long path is cut in the middle, and the whole of it is in the tip.
        let long = f.title.count > 56
        let title = long ? String(f.title.prefix(26)) + "…" + String(f.title.suffix(28)) : f.title
        let whole = long ? " " + f.title : ""
        if onNever(never, name: f.under, cwd: f.cwd, home: home) {
            return Row(title: title, subtitle: "On your never-sync list", tip: long ? f.title : nil, tone: .info)
        }
        if let args = f.args, m.syncOn {
            return Row(title: title, subtitle: detail,
                       act: .map(args: args, cwd: f.cwd, under: f.under, title: f.title), tip: "Asks first." + whole)
        }
        if !f.command.isEmpty {
            return Row(title: title, subtitle: detail,
                       act: .copyText(f.command, note: "Copied. Put a name in and run it in a terminal."),
                       tip: "Click to copy the command. Run it in a terminal." + whole)
        }
        return Row(title: title, subtitle: detail, tip: long ? f.title : nil, tone: .info)
    }

    // ── Folders that stopped syncing ──
    if m.noticed {
        var stopped: [Row] = []
        if !m.stoppedSyncing.isEmpty {
            stopped.append(note((m.noticeDay.isEmpty ? "Only" : "Since " + plain(m.noticeDay) + " only") + " mapped folders sync."))
            stopped.append(note("These synced before. Turn on the ones you want to keep."))
        } else if m.noticeNotKnown {
            stopped.append(note("Folders stopped syncing: only mapped folders sync now."))
        } else {
            stopped.append(note("Every folder that stopped syncing is mapped again."))
        }
        if m.noticeNotKnown { stopped.append(note("Not all that stopped is known.")) }
        if !m.stoppedSyncing.isEmpty && !m.syncOn { stopped.append(note("Turn sync on to map one.")) }
        stopped += m.stoppedSyncing.map(folderItem)
        stopped.append(.line)
        stopped.append(Row(title: "I Have Seen This", act: .noticeSeen, tip: "Puts this notice away"))
        rows.append(Row(title: "Folders Stopped Syncing", children: stopped))
    }

    // ── Memory: one row, and in it when memory last changed, the switch, home
    // memory, each folder, what waits to be sent, and the folders found that
    // do not sync (cordelia-node#391). The title is red when any folder has an
    // error, so a fault is not hidden.
    rows.append(.line)
    var memory: [Row] = []
    let changed = ago(m.lastChangeAt, now: now)
    if !changed.isEmpty { memory.append(note("Last change " + changed)) }
    memory.append(Row(title: "Sync Memory on This Mac", checked: m.syncOn, act: .setSync(on: !m.syncOn),
                      tip: m.syncOn ? "Click to stop syncing memory on this device"
                                    : "Click to sync Claude Code's memory"))
    let syncing = m.syncOn ? m.projects.count + (m.home ? 1 : 0) : 0
    let fault = m.syncOn && (m.projects.contains { $0.error != nil } || (m.home && m.homeEntry?.error != nil))
    if m.syncOn {
        memory.append(.line)
        if m.staysHere && !m.projects.isEmpty {
            memory.append(note("This device sends nothing. These stay on this machine."))
        }
        if m.projects.isEmpty && !m.home {
            memory.append(Row(title: "Nothing syncs yet", tone: .info))
        }
        if m.home {
            memory.append(Row(title: "Home Memory", checked: true, act: .home(on: false),
                              tip: whole(homeSays(m)) + " Click to stop syncing it here.",
                              tone: m.homeEntry?.error == nil ? .normal : .urgent))
        } else if !onNever(never, name: "~", home: home) {
            memory.append(Row(title: "Home Memory", checked: false, act: .home(on: true),
                              tip: whole(homeSays(m)) + " Click to sync it. Asks first."))
        }
        for p in m.projects {
            let title = plain(p.cwd.map { shortPath($0, home: home) } ?? p.name)
            let says = folderSays(p)
            let how = !says.isEmpty ? says : (m.staysHere ? "Mapped as " : "Syncs as ") + plain(p.name)
            let folder = m.mappings.last { $0.name == p.name }?.folder ?? ""
            memory.append(Row(title: title, checked: true,
                              act: .stop(target: folder.isEmpty ? p.name : folder, title: title),
                              tip: whole(how) + " Click to stop syncing it here.",
                              tone: p.error == nil ? .normal : .urgent))
        }
        if m.waiting > 0 {
            memory.append(Row(title: "Waiting to send: \(m.waiting)", tone: .info))
        }

        // ── Turning more on: found here, and on the other devices ──
        // What is on the never-sync list is not offered, and not named.
        let visible = m.found.filter { !onNever(never, name: $0.under, cwd: $0.cwd, home: home) }
        let hidden = m.found.count - visible.count
        let listed = visible.map(folderItem)
        let offer = listed.filter { $0.act != nil }
        let reasons = listed.filter { $0.act == nil }
        if !listed.isEmpty || !m.elsewhere.isEmpty {
            var more: [Row] = offer
            if !m.elsewhere.isEmpty {
                if !more.isEmpty { more.append(.line) }
                more.append(Row(title: "On Your Other Devices", tone: .info))
                for n in m.elsewhere {
                    guard copyable(n) else {
                        more.append(Row(title: plain(n), subtitle: "This name cannot be copied safely", tone: .info))
                        continue
                    }
                    more.append(Row(title: plain(n),
                                    act: .copyText("cordelia sync map <folder> " + shellWord(n),
                                                   note: "Copied. Put the folder in and run it in a terminal."),
                                    tip: "Click to copy the command to sync it to a folder here"))
                }
            }
            // Found here, each with the node's reason why it cannot be mapped.
            if !reasons.isEmpty {
                if !more.isEmpty { more.append(.line) }
                more.append(Row(title: "Found Here, Cannot Be Mapped: \(reasons.count)", children: reasons))
            }
            if hidden > 0 {
                if !more.isEmpty { more.append(.line) }
                more.append(Row(title: "\(hidden) on your never-sync list, not shown", tone: .info))
            }
            memory.append(.line)
            let others = m.found.count
            memory.append(Row(title: others == 0 ? "Sync Another Folder"
                                  : plural(others, "other folder") + " not syncing", children: more))
        }
    }
    let memoryTitle = !m.syncOn ? "Memory does not sync on this Mac"
        : (syncing == 0 ? "No folder syncs yet" : "Memory syncs for " + plural(syncing, "folder"))
    rows.append(Row(title: memoryTitle, tone: fault ? .urgent : .normal, children: memory,
                    symbol: "arrow.triangle.2.circlepath"))

    // ── Team channels: one row each, with its members and what the node says
    // of it (cordelia-node#391). Nothing in it is clicked: what changes a channel is
    // run at a terminal.
    if !m.teams.isEmpty || !m.otherChannels.isEmpty {
        rows.append(.line)
        for t in m.teams {
            let joining = t.members.filter { $0.isIn == false }.count
            var title = plain(fileName(t.name)) + "  ·  " + plural(t.members.count, "device")
            if joining > 0 { title += "  ·  \(joining) still joining" }
            var members: [Row] = t.members.map { d in
                let name = d.label.isEmpty ? shortKey(d.key) : d.label
                let mine = !d.key.isEmpty && d.key == m.deviceKey ? "  (this device)" : ""
                return Row(title: name + mine, subtitle: d.isIn == false ? "not in yet" : nil,
                           checked: d.isIn == true ? true : nil, tone: .plain)
            }
            if members.isEmpty { members.append(note("No member listed yet")) }
            let fetched = ago(t.fetched, now: now)
            if !t.lines.isEmpty || !fetched.isEmpty { members.append(.line) }
            members += t.lines.map { note(plain($0.says), $0.amber ? .amber : .info) }
            if !fetched.isEmpty { members.append(note("Member list from your clone, last pulled " + fetched)) }
            rows.append(Row(title: cut(title, 96), tone: t.lines.contains { $0.amber } ? .amber : .normal,
                            children: members, symbol: "person.2.fill"))
        }
        for c in m.otherChannels {
            rows.append(Row(title: plain(fileName(c)), tone: .plain, symbol: "person.2.fill"))
        }
    }

    // ── The relays, then the devices (cordelia-node#391) ──
    rows.append(.line)
    let up = m.relays.filter { $0.connected }.count
    let relayTitle: String
    if up == 0 {
        relayTitle = "Not connected"
    } else if up < m.relays.count {
        relayTitle = "Connected to \(up) of \(m.relays.count) relays"
    } else {
        relayTitle = "Connected"
    }
    var relays: [Row] = m.relays.map {
        let name = plain($0.name)
        return Row(title: name.isEmpty ? "A relay" : name, subtitle: relaySays($0), tone: $0.connected ? .plain : .urgent)
    }
    if m.noRelay {
        relays.insert(note("No relay connected. Changes wait here until one is."), at: 0)
    }
    rows.append(Row(title: relayTitle, tone: up < m.relays.count || up == 0 ? .urgent : .normal, children: relays))

    // ── Your devices ──
    if m.hasPerson || !m.deviceKey.isEmpty {
        var devices: [Row] = []
        // No recovery phrase yet: nothing syncs, and there are three ways on,
        // as the node names them. Each is run at a terminal, so each is a
        // command to copy. The third is for a person who has lost every
        // device: a new phrase made first would be in the way of the recovery.
        if m.noPhrase {
            devices.append(note(sentence(m.personShort.isEmpty ? m.summary : m.personShort) + ". Memory stays on this machine."))
            devices.append(note("To go on, run one of these in a terminal:"))
            devices.append(Row(title: "cordelia phrase", subtitle: "Only if you have never made a phrase",
                               act: .copyText("cordelia phrase", note: "Copied. Run it in a terminal."),
                               tip: "Click to copy the command"))
            devices.append(Row(title: "cordelia accept <key>", subtitle: "After add-device on a machine that has the phrase",
                               act: .copyText("cordelia accept <key>",
                                              note: "Copied. Put in the key that add-device printed, and run it in a terminal."),
                               tip: "Click to copy the command"))
            devices.append(Row(title: "cordelia recover", subtitle: "If you lost every device. Do not make a new phrase.",
                               act: .copyText("cordelia recover",
                                              note: "Copied. Run it in a terminal. It asks for your twelve words."),
                               tip: "Click to copy the command"))
        }
        if !m.deviceKey.isEmpty && (m.noPhrase || !m.hasPerson) {
            devices.append(Row(title: "This Device's Key",
                               subtitle: shortKey(m.deviceKey) + (m.noPhrase ? " · for add-device there" : ""),
                               act: .copyKey, tip: "Click to copy this device's key"))
        }
        // Under a phrase: the devices of the last change and those added
        // since, as the node lists them. A removed key is not listed: a
        // removal that has not reached every device holds in amber at the head
        // of the menu, and `cordelia devices` lists the removed keys.
        if !m.cannotGoOn.isEmpty { devices.append(note(m.cannotGoOn, .urgent)) }
        // Only this device's own row is a row to click: it copies its key,
        // which another machine needs to add it or to be added from it.
        // Another device's row does nothing. A device is removed only at a
        // terminal, and the menu offers no row that looks as if it removed one.
        func deviceName(_ d: PersonDevice) -> String { d.label.isEmpty ? shortKey(d.key) : d.label }
        func deviceItem(_ d: PersonDevice) -> Row {
            let detail = joined([d.words, d.left ? "has left" : "", d.note], " · ")
            if d.thisDevice {
                return Row(title: deviceName(d) + "  (this device)", subtitle: detail.isEmpty ? nil : detail,
                           act: .copyKey, tip: "Click to copy this device's key")
            }
            return Row(title: deviceName(d), subtitle: detail.isEmpty ? nil : detail, tone: .plain)
        }
        devices += m.devices.map(deviceItem)
        if !m.added.isEmpty {
            devices.append(Row(title: "Added Since the Last Change", tone: .info))
            for d in m.added {
                devices.append(deviceItem(d))
                if !d.counted { devices.append(note(whole(joined(["Not counted", d.whyNot], ": ")))) }
            }
        }
        // What this device has to tell its person. It is cleared at a
        // terminal, which asks of each.
        if !m.notices.isEmpty {
            devices.append(.line)
            devices += m.notices.map { note(whole($0), .amber) }
            devices.append(Row(title: "Clear These Notices", subtitle: "Click to copy the command. Run it in a terminal.",
                               act: .copyText("cordelia devices --clear", note: "Copied. Run it in a terminal.")))
        }
        if m.mayAdd {
            devices.append(.line)
            devices.append(Row(title: "Add a Device", subtitle: "Copy the new machine's key first, then click here",
                               act: .copyAddDevice(own: m.deviceKey),
                               tip: "The menu copies the command and runs nothing. Run it in a terminal."))
        }
        // This device by name, then the others, as the contributor's menu says it.
        let all = m.devices + m.added
        let title: String
        if m.noPhrase || all.isEmpty {
            title = "Your Devices"
        } else {
            let mine = all.first { $0.thisDevice }.map(deviceName) ?? "This Mac"
            let others = all.filter { !$0.thisDevice && !$0.left }.map(deviceName)
            title = cut(mine + "  ·  " + (others.isEmpty ? "your only device so far" : "also on " + others.joined(separator: ", ")), 96)
        }
        rows.append(Row(title: title, children: devices))
    }

    return tree(rows)
}

/// How many messages wait for the person, in a few words (Panel.forYou).
func forYou(_ n: Int) -> String {
    n == 1 ? "1 message waits for you" : "\(n) messages wait for you"
}

// ── The dump ─────────────────────────────────────────────────────────────

/// A command as the dump prints it: a key in it is shortened, as a row shows one.
private func shown(_ command: String) -> String {
    command.split(separator: " ", omittingEmptySubsequences: false)
        .map { isKey(String($0)) ? shortKey(String($0)) : String($0) }
        .joined(separator: " ")
}

func dump(_ tree: MenuTree) -> String {
    var out = ["icon: \(tree.symbol)" + (tree.urgent ? " urgent" : "") + (tree.amber ? " amber" : "")
                   + (tree.dimmed ? " dimmed" : "") + (tree.bubble ? " bubble" : ""),
               "tooltip: \(tree.tooltip)",
               ""]
    func walk(_ rows: [Row], _ depth: Int) {
        let pad = String(repeating: "    ", count: depth)
        for r in rows {
            if r.separator {
                out.append(pad + "────")
                continue
            }
            var line = pad
            switch r.checked {
            case .some(true): line += "[x] "
            case .some(false): line += "[ ] "
            case .none: line += "    "
            }
            line += r.title
            if let s = r.subtitle { line += "  |  " + s }
            var tags: [String] = []
            if let symbol = r.symbol { tags.append("icon " + symbol + (r.tint.map { " " + $0.rawValue } ?? "")) }
            if let tint = dot(r) { tags.append("dot " + tint.rawValue) }
            if r.tone != .normal { tags.append(r.tone.rawValue) }
            if !r.enabled { tags.append("disabled") }
            if let a = r.act { tags.append("-> " + a.name) }
            if !r.children.isEmpty { tags.append("submenu") }
            if !tags.isEmpty { line += "   {" + tags.joined(separator: ", ") + "}" }
            out.append(line)
            if let a = r.act, let c = command(for: a) {
                out.append(pad + "        runs: cordelia " + c.joined(separator: " "))
            }
            if let a = r.act, case .copyText(let text, let note) = a {
                out.append(pad + "        copies: " + shown(text))
                out.append(pad + "        says: " + note)
            }
            if let t = r.tip { out.append(pad + "        tip: " + t) }
            walk(r.children, depth + 1)
        }
    }
    walk(tree.rows, 0)
    return out.joined(separator: "\n") + "\n"
}
