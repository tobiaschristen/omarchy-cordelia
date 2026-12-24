// Everything the menu changes goes through the cordelia command line, as
// Service.qml's command functions do. Anything that widens what syncs asks
// first. What Cordelia does only at a terminal (the recovery phrase, adding,
// accepting and removing a device, clearing a notice) is never run from here:
// its command is copied.

import AppKit
import UserNotifications

// ── The node ─────────────────────────────────────────────────────────────

struct CLI {
    let command: String

    typealias Result = (code: Int32, out: String, err: String)

    func run(_ args: [String], timeout: TimeInterval = 60, cwd: String? = nil) -> Result {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: command)
        p.arguments = args
        if let cwd = cwd { p.currentDirectoryURL = URL(fileURLWithPath: cwd, isDirectory: true) }
        let outPipe = Pipe(), errPipe = Pipe()
        p.standardOutput = outPipe
        p.standardError = errPipe
        p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch { return (1, "", error.localizedDescription) }

        // Both pipes are read while the command runs, so a long answer on one
        // can't block it.
        var outData = Data(), errData = Data()
        let readers = DispatchGroup()
        let queue = DispatchQueue.global(qos: .userInitiated)
        readers.enter()
        queue.async { outData = outPipe.fileHandleForReading.readDataToEndOfFile(); readers.leave() }
        readers.enter()
        queue.async { errData = errPipe.fileHandleForReading.readDataToEndOfFile(); readers.leave() }
        let stop = DispatchWorkItem { if p.isRunning { p.terminate() } }
        queue.asyncAfter(deadline: .now() + timeout, execute: stop)
        p.waitUntilExit()
        stop.cancel()
        readers.wait()
        return (p.terminationStatus, String(decoding: outData, as: UTF8.self), String(decoding: errData, as: UTF8.self))
    }

    /// The node's answer to `status --json`, or [:] if there is no node.
    func status(timeout: TimeInterval = 8) -> JSON {
        let r = run(["status", "--json"], timeout: timeout)
        guard r.code == 0, let data = r.out.data(using: .utf8) else { return [:] }
        return (try? JSONSerialization.jsonObject(with: data)) as? JSON ?? [:]
    }

    /// How much memory this device stores: the size of its encrypted content,
    /// from `cordelia stats --json`; nil where it failed or does not say.
    /// `stats` opens the database itself, so the caller runs this only where
    /// `maySize` allows: beside a running node of the command's own version.
    func storedBytes() -> Int? {
        let r = run(["stats", "--json"], timeout: 5)
        guard r.code == 0, let data = r.out.data(using: .utf8),
              let stats = (try? JSONSerialization.jsonObject(with: data)) as? JSON,
              let n = stats["content_bytes_stored"] as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { return nil }
        return Int(n.doubleValue)
    }

    /// "0.2.0-alpha.3", from `cordelia --version`; "" if it can't be run.
    func version() -> String {
        let r = run(["--version"], timeout: 5)
        return r.code == 0 ? (r.out.split(whereSeparator: { $0.isWhitespace }).last.map(String.init) ?? "") : ""
    }
}

// ── Telling the person ───────────────────────────────────────────────────

/// One line per click, and its outcome, in ~/.cordelia/logs/menubar.log.
/// Never the clipboard's content.
func logAction(_ text: String, home: String = NSHomeDirectory()) {
    let stamp = ISO8601DateFormatter().string(from: Date())
    let line = "\(stamp) \(elide(text))\n"
    let path = home + "/.cordelia/logs/menubar.log"
    guard let data = line.data(using: .utf8) else { return }
    if let handle = FileHandle(forWritingAtPath: path) {
        handle.seekToEndOfFile()
        handle.write(data)
        handle.closeFile()
    } else {
        FileManager.default.createFile(atPath: path, contents: data)
    }
}

enum Notifier {
    private static var allowed = false

    /// Notifications come from the app itself when it runs from its bundle and
    /// the person allows them; otherwise through osascript, as the SwiftBar
    /// plugin sent them.
    static func setUp(delegate: UNUserNotificationCenterDelegate) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let centre = UNUserNotificationCenter.current()
        centre.delegate = delegate
        centre.requestAuthorization(options: [.alert]) { ok, _ in
            allowed = ok
            logAction("notifications: " + (ok ? "allowed" : "not allowed, so sent through osascript"))
        }
    }

    static func post(_ text: String, most: Int = 160) {
        let body = cut(text, most)
        guard !body.isEmpty else { return }
        if allowed {
            let content = UNMutableNotificationContent()
            content.title = "Cordelia"
            content.body = body
            UNUserNotificationCenter.current().add(
                UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
            return
        }
        let escaped = body.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", "display notification \"\(escaped)\" with title \"Cordelia\""]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try? p.run()
    }
}

/// Asks before doing. Cancel is the default button, so Return never widens
/// anything.
func confirm(_ question: String, detail: String, ok: String, destructive: Bool = false) -> Bool {
    NSApp.activate(ignoringOtherApps: true)
    let alert = NSAlert()
    alert.alertStyle = .warning
    alert.messageText = question
    alert.informativeText = detail
    alert.addButton(withTitle: "Cancel")
    let button = alert.addButton(withTitle: ok)
    if destructive { button.hasDestructiveAction = true }
    let yes = alert.runModal() == .alertSecondButtonReturn
    logAction("  confirm \(yes ? "yes" : "no or cancelled"): \(question)")
    return yes
}

// ── What each row does ───────────────────────────────────────────────────

final class Actions {
    private let home: String
    private let work = DispatchQueue(label: "ai.seeddrill.cordelia.menubar.actions")
    /// Called on the main thread when something may have changed.
    var changed: () -> Void = {}
    /// The settings, read again for every click so an edit takes effect at once.
    var config: () -> Config

    init(home: String, config: @escaping () -> Config) {
        self.home = home
        self.config = config
    }

    /// What of a finished command's output to show: its first line, its
    /// last, what it said before its first empty line, or nothing.
    private enum Show { case first, last, said, none }

    /// Reports a finished command the way the panel does: the error, or the
    /// part of its output that was asked for. A command that was refused says
    /// why, and nothing is shown as done.
    private func finish(_ r: CLI.Result, show: Show = .last) {
        let lines = { (s: String) in s.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "\n").map(String.init) }
        logAction("  exit \(r.code): \(lines(r.err.isEmpty ? r.out : r.err).first ?? "")")
        if r.code != 0 {
            Notifier.post(lines(r.err).first ?? lines(r.out).first ?? "The command failed")
        } else {
            switch show {
            case .first: if let text = lines(r.out).first { Notifier.post(text) }
            case .last: if let text = lines(r.out).last { Notifier.post(text) }
            case .said: Notifier.post(firstParagraph(r.out), most: 300)
            case .none: break
            }
        }
        DispatchQueue.main.async { self.changed() }
    }

    /// Runs a cordelia command off the main thread, then reports it.
    private func run(_ args: [String], timeout: TimeInterval = 60, show: Show = .last) {
        let cli = CLI(command: config().command)
        work.async { self.finish(cli.run(args, timeout: timeout), show: show) }
    }

    func perform(_ act: Act) {
        logAction("click: \(act.name)")
        let cfg = config()
        let never = cfg.never
        let cli = CLI(command: cfg.command)

        switch act {
        case .setSync(let on):
            run(command(for: act)!, show: on ? .none : .last)

        case .home(let on):
            if on && onNever(never, name: "~", home: home) {
                return Notifier.post("Home memory is on your never-sync list")
            }
            if on && !confirm("Sync home memory on this Mac?",
                              detail: "It goes to every device that syncs home memory.",
                              ok: "Sync Home Memory") { return }
            run(command(for: act)!)

        case .map(let args, let cwd, let under, let title):
            guard !args.isEmpty else { return }
            if onNever(never, name: under, cwd: cwd, home: home) {
                return Notifier.post("\(title) is on your never-sync list")
            }
            guard confirm("Start syncing \(title)" + (under.isEmpty ? "?" : " as \(label(under))?"),
                          detail: "Claude's memory for it will go to all your devices.",
                          ok: "Start Syncing") else { return }
            run(args, show: .first)

        // All that the command says of it is shown: it may say that this
        // device still holds the name.
        case .stop(_, let title):
            guard confirm("Stop syncing \(title) on this Mac?",
                          detail: "Its files stay where they are.",
                          ok: "Stop Syncing") else { return }
            run(command(for: act)!, show: .said)

        // The node puts the notice away, and the next status carries none.
        case .noticeSeen:
            run(command(for: act)!, show: .none)

        case .copyKey:
            work.async {
                let key = cli.status()["device"] as? String ?? ""
                guard !key.isEmpty else { return }
                DispatchQueue.main.async {
                    copyToClipboard(key)
                    Notifier.post("This device's key is on the clipboard")
                }
            }

        case .copyText(let text, let note):
            copyToClipboard(text)
            Notifier.post(note)

        // Adding a device is done at a terminal, where it asks a yes. This
        // puts the command on the clipboard, with the other device's key in
        // it where the clipboard held one, and says which key went in. It
        // runs nothing of Cordelia.
        case .copyAddDevice(let own):
            let made = addDeviceCommand(clipboard: NSPasteboard.general.string(forType: .string) ?? "", own: own)
            copyToClipboard(made.command)
            Notifier.post(made.note)

        case .open(let path):
            guard !path.isEmpty else { return }
            launch("/usr/bin/open", ["-t", path])

        case .openURL(let url):
            if let u = URL(string: url) { NSWorkspace.shared.open(u) }

        case .openLoginItems:
            openLoginItemsSettings()

        case .readMessages:
            inTerminal(command: cfg.command, args: ["msg", "log"], file: "cordelia-messages.command")

        // The command is run with no terminal, once in each folder that syncs. There it
        // lists that folder's agent's messages and marks nothing. The page is the person's
        // alone, in the temporary folder; the log gets a count, never a message's text.
        case .messagesPage(let folders, let shared):
            guard let args = command(for: act) else { return }
            work.async {
                let logs = folders.map { cli.run(args, timeout: 15, cwd: $0) }
                let made = messagesPage(logs: logs, shared: shared, now: Date())
                logAction("  " + made.says)
                guard writeMessagesPage(made.page) else {
                    return Notifier.post("Could not write the page of messages")
                }
                launch("/usr/bin/open", [messagesPageURL().path])
            }

        // The window asks for itself: now, and whenever the person asks again in it.
        case .messagesWindow:
            let window = MessagesWindow.shared
            window.store.offersPage = cfg.messagesMarkdown
            window.store.reload = { [weak self] sample in self?.loadMessages(sample: sample) }
            window.store.mark = { [weak self] message in self?.markMessage(message) }
            window.store.terminal = { [weak self] in self?.perform(.readMessages) }
            window.store.page = { [weak self] in self?.openMessagesPage() }
            window.show()
            loadMessages(sample: window.store.sample)

        case .statusInTerminal:
            inTerminal(command: cfg.command, args: ["status"], file: "cordelia-status.command")

        case .showLog(let path):
            // The node's log is never cut, and can be 100 MB: Console stalls on it, and tail does not.
            // tail follows in the background; Enter stops it and closes, as the other terminals do.
            openScript("#!/bin/bash\necho 'The last 200 lines of the node log, then each new one. Press Enter to close.'\n"
                       + "tail -n 200 -F \(shellQuoted(path)) &\nread -r _\nkill $! 2>/dev/null\n",
                       file: "cordelia-log.command")

        case .refresh:
            changed()

        case .startNode:
            work.async {
                let target = "gui/\(getuid())/ai.seeddrill.cordelia"
                if launch("/bin/launchctl", ["kickstart", "-k", target], wait: true) != 0 {
                    launch("/bin/launchctl", ["load", self.home + "/Library/LaunchAgents/ai.seeddrill.cordelia.plist"], wait: true)
                }
                Notifier.post("Starting the node…")
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.changed() }
            }

        case .about:
            work.async {
                let version = cli.version()
                DispatchQueue.main.async { showAbout(cliVersion: version) }
            }

        case .quit:
            NSApp.terminate(nil)
        }
    }
}

// ── The Messages window ──────────────────────────────────────────────────

extension Actions {
    /// The folders that sync, each once, and the shared channels where messages wait.
    private func foldersAndChannels(_ cli: CLI) -> (folders: [String], shared: [ChannelWaiting], displayOn: Bool) {
        let model = Model(status: cli.status(), home: NSHomeDirectory())
        var folders: [String] = []
        for mapping in model.mappings where !mapping.folder.isEmpty && !folders.contains(mapping.folder) {
            folders.append(mapping.folder)
        }
        return (folders, model.sharedChannels, model.displayOn)
    }

    /// Fills the window: with the sample, or with what the node says.
    ///
    /// Where the node's status says that it has a display read and that the person
    /// turned it on, that read is asked (seed-drill/cordelia-node#429; no node has
    /// it yet). Otherwise `cordelia msg log` is run with no terminal, once in each
    /// folder that syncs, where it marks nothing. The menu's log gets counts, and
    /// never a message's text.
    fileprivate func loadMessages(sample: Bool) {
        let store = MessagesWindow.shared.store
        store.now = Date()
        if sample {
            store.loading = false
            store.answer = sampleAnswer(now: Date())
            return logAction("  window: the sample")
        }
        store.loading = true
        let cli = CLI(command: config().command)
        DispatchQueue.global(qos: .userInitiated).async {
            let asked = self.foldersAndChannels(cli)
            var answer: DisplayAnswer? = nil
            if asked.displayOn {
                let r = cli.run(["msg", "display"], timeout: 15)
                if r.code == 0, let json = (try? JSONSerialization.jsonObject(with: Data(r.out.utf8))) as? JSON {
                    answer = displayAnswer(json: json, source: .display)
                }
            }
            let made = answer ?? displayAnswer(
                logs: asked.folders.map { cli.run(["msg", "log"], timeout: 15, cwd: $0) }, shared: asked.shared)
            logAction("  window: \(made.messages.count) message(s), \(made.messages.filter { $0.body != nil }.count) with text, "
                      + "from \(made.source == .display ? "the display read" : "\(asked.folders.count) folder(s)")"
                      + (made.asItCame.isEmpty ? "" : "; \(made.asItCame.count) answer(s) shown as they came"))
            DispatchQueue.main.async {
                // The person may have turned to the sample, or closed the window, meanwhile.
                guard !store.sample, store.loading else { return }
                store.answer = made
                store.loading = false
            }
        }
    }

    /// Marks one message as read by the person. A sample's mark is the window's
    /// alone. A node's is asked of its display read, with the value that names
    /// the answer it was shown in, and the window then asks again.
    fileprivate func markMessage(_ message: DisplayMessage) {
        let store = MessagesWindow.shared.store
        guard store.answer.mayMark else { return }
        logAction("click: mark \(message.id.prefix(8))" + (store.answer.source == .sample ? " (sample)" : ""))
        if store.answer.source == .sample { return store.answer.mark(message.id) }
        guard store.answer.source == .display else { return }
        let cli = CLI(command: config().command)
        let shown = store.answer.shown
        DispatchQueue.global(qos: .userInitiated).async {
            let r = cli.run(["msg", "display", "mark", message.id, "--shown", shown], timeout: 15)
            logAction("  exit \(r.code)")
            DispatchQueue.main.async {
                if r.code != 0 { Notifier.post(r.err.split(separator: "\n").first.map(String.init) ?? "The message was not marked") }
                self.loadMessages(sample: false)
            }
        }
    }

    /// The Markdown page, from the window's button, where the settings offer it too.
    fileprivate func openMessagesPage() {
        let cli = CLI(command: config().command)
        DispatchQueue.global(qos: .userInitiated).async {
            let asked = self.foldersAndChannels(cli)
            DispatchQueue.main.async {
                self.perform(.messagesPage(folders: asked.folders, shared: asked.shared.filter { $0.count > 0 }))
            }
        }
    }
}

/// What a command printed before its first empty line.
func firstParagraph(_ text: String) -> String {
    var out: [String] = []
    for line in text.components(separatedBy: "\n") {
        if !line.trimmingCharacters(in: .whitespaces).isEmpty { out.append(line) }
        else if !out.isEmpty { break }
    }
    return out.joined(separator: "\n")
}

/// Opens a terminal that runs one cordelia command: `msg log`, where the person reads the
/// messages and says whether to mark them read (Service.readMessages), or `status`. The menu
/// marks nothing. The arguments are the menu's own words, never the node's.
private func inTerminal(command: String, args: [String], file: String) {
    openScript("#!/bin/bash\n\(shellQuoted(command)) \(args.joined(separator: " "))\necho\n"
               + "read -r -p 'Press Enter to close. ' _\n", file: file)
}

/// A path or command in single quotes, for a script.
private func shellQuoted(_ text: String) -> String {
    "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

/// Writes a script to the temporary folder and opens it in a terminal. It is opened, not
/// scripted into Terminal: that needs no automation permission, and it opens in whichever
/// terminal the person has chosen for scripts.
private func openScript(_ script: String, file: String) {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(file)
    do {
        try script.write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
    } catch {
        Notifier.post("Could not open a terminal")
        return
    }
    launch("/usr/bin/open", [url.path])
}

/// Where the page of messages is written: the temporary folder, which is this person's alone.
func messagesPageURL() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("cordelia-messages.md")
}

/// Writes the page for its owner alone, in place of the one before.
private func writeMessagesPage(_ page: String) -> Bool {
    let path = messagesPageURL().path
    removeMessagesPage()
    return FileManager.default.createFile(atPath: path, contents: page.data(using: .utf8),
                                          attributes: [.posixPermissions: 0o600])
}

/// The page holds the text of messages, so it does not stay: it goes when the menu
/// starts and when it quits, and each new page takes the place of the last.
func removeMessagesPage() {
    try? FileManager.default.removeItem(at: messagesPageURL())
}

func copyToClipboard(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
}

@discardableResult
private func launch(_ path: String, _ args: [String], wait: Bool = false) -> Int32 {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: path)
    p.arguments = args
    p.standardOutput = FileHandle.nullDevice
    p.standardError = FileHandle.nullDevice
    guard (try? p.run()) != nil else { return 1 }
    guard wait else { return 0 }
    p.waitUntilExit()
    return p.terminationStatus
}

func showAbout(cliVersion: String) {
    let about = aboutText(cliVersion: cliVersion)
    let centred = NSMutableParagraphStyle()
    centred.alignment = .center
    let credits = NSAttributedString(
        string: "\(ABOUT_TAGLINE)\n\(about.detail)\nseeddrill.ai",
        attributes: [.font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
                     .foregroundColor: NSColor.secondaryLabelColor,
                     .paragraphStyle: centred])
    NSApp.activate(ignoringOtherApps: true)
    NSApp.orderFrontStandardAboutPanel(options: [
        .applicationName: "Cordelia",
        .applicationVersion: about.version,
        .version: "",
        .credits: credits,
    ])
}
