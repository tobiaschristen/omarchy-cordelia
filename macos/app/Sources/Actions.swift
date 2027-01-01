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

    /// `input`: what the command reads on its standard input, which then ends.
    /// Only `msg send` is given one: a message's text.
    func run(_ args: [String], timeout: TimeInterval = 60, cwd: String? = nil, input: String? = nil) -> Result {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: command)
        p.arguments = args
        if let cwd = cwd { p.currentDirectoryURL = URL(fileURLWithPath: cwd, isDirectory: true) }
        let outPipe = Pipe(), errPipe = Pipe()
        p.standardOutput = outPipe
        p.standardError = errPipe
        let inPipe = input.map { _ in Pipe() }
        if let inPipe = inPipe { p.standardInput = inPipe } else { p.standardInput = FileHandle.nullDevice }
        // A command that ends before it has read its input must not end this app with it.
        if inPipe != nil { signal(SIGPIPE, SIG_IGN) }
        do { try p.run() } catch { return (1, "", error.localizedDescription) }
        if let inPipe = inPipe, let input = input {
            try? inPipe.fileHandleForWriting.write(contentsOf: Data(input.utf8))
            try? inPipe.fileHandleForWriting.close()
        }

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
            run(command(for: act)!, timeout: mostSeconds(for: act))

        case .map(let args, let cwd, let under, let title):
            guard !args.isEmpty else { return }
            if onNever(never, name: under, cwd: cwd, home: home) {
                return Notifier.post("\(title) is on your never-sync list")
            }
            guard confirm("Start syncing \(title)" + (under.isEmpty ? "?" : " as \(label(under))?"),
                          detail: "Claude's memory for it will go to all your devices.",
                          ok: "Start Syncing") else { return }
            run(args, timeout: mostSeconds(for: act), show: .first)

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
            window.store.terminal = { [weak self] in
                logAction("read messages at a terminal, from the window")
                guard let self = self else { return }
                openScript(terminalScript(command: self.config().command, args: ["msg", "log"],
                                          back: (app: Bundle.main.bundlePath, pid: ProcessInfo.processInfo.processIdentifier)),
                           file: "cordelia-messages.command")
            }
            window.store.page = { [weak self] in self?.openMessagesPage() }
            window.store.toggleText = { [weak self] in self?.toggleDisplay() }
            window.store.mark = { [weak self] message in self?.markFromWindow(message) }
            window.store.askRead = { [weak self] in self?.loadRead() }
            window.store.beginReply = { [weak self] message in self?.beginReply(message) }
            window.store.send = { [weak self] in self?.sendReply() }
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
    /// `cordelia msg log` is run with no terminal, once in each folder that syncs,
    /// where it marks nothing. It is run only while the window is open: nothing is
    /// asked for a closed window, no folder is asked once the window has closed,
    /// and an answer that comes after the close is let go (MessagesStore.begin,
    /// waits, take). The menu's log gets counts, and never a message's text.
    /// The person came back from a terminal: the Messages window comes forward and asks again, so
    /// that what they marked there is gone from it. Where the window is closed, nothing opens and
    /// nothing is asked. The menu's own count is read again too.
    func backToMessages() {
        changed()
        let window = MessagesWindow.shared
        guard window.store.open else { return logAction("opened again: no Messages window is open") }
        logAction("opened again: the Messages window asks again")
        window.show()
        loadMessages(sample: window.store.sample)
    }

    fileprivate func loadMessages(sample: Bool) {
        let store = MessagesWindow.shared.store
        guard let ask = store.begin() else { return logAction("  window: closed, so nothing was asked") }
        store.now = Date()
        if sample {
            store.take(sampleAnswer(), of: ask)
            return logAction("  window: the sample")
        }
        let cli = CLI(command: config().command)
        DispatchQueue.global(qos: .userInitiated).async {
            // The window may close, or the person ask again, at any moment: each is looked for before every run.
            let stillWaits = { DispatchQueue.main.sync { store.waits(for: ask) } }
            guard stillWaits() else { return logAction("  window: closed, so nothing was asked") }
            let asked = self.foldersAndChannels(cli)
            var logs: [CLI.Result] = []
            for folder in asked.folders {
                guard stillWaits() else { return logAction("  window: closed while it asked, so the answer was let go") }
                logs.append(cli.run(["msg", "log"], timeout: 15, cwd: folder))
            }
            // With Cordelia's display on, its read gives the text of shared channels, and the
            // value that marks each message. It marks nothing. While the display is off, the
            // command is not run: the node would refuse it.
            var display: DisplayRead? = nil
            var refused: String? = nil
            if asked.displayOn {
                guard stillWaits() else { return logAction("  window: closed while it asked, so the answer was let go") }
                let read = cli.run(DISPLAY_READ, timeout: 20)
                display = read.code == 0 ? parseDisplayRead(Data(read.out.utf8)) : nil
                if display == nil {
                    refused = (read.err.isEmpty ? read.out : read.err).split(separator: "\n").last.map(String.init)
                        ?? "The command gave no answer."
                }
            }
            var made = displayAnswer(logs: logs, shared: asked.shared, display: display)
            if let refused = refused { made.notes.append("Cordelia's display is on, and its read did not come. Cordelia said: " + refused) }
            DispatchQueue.main.async {
                guard store.take(made, of: ask) else {
                    return logAction("  window: closed while it asked, so the answer was let go")
                }
                store.textOn = asked.displayOn
                // The list of what was read shows: it is asked for again with the new answer.
                if store.box == .read { self.loadRead() }
                logAction("  window: \(made.messages.count) message(s), \(made.messages.filter { $0.body != nil }.count) with text, "
                          + "from \(asked.folders.count) folder(s)"
                          + (made.asItCame.isEmpty ? "" : "; \(made.asItCame.count) answer(s) shown as they came"))
            }
        }
    }

    /// The window's button for Cordelia's display (DisplayRead.swift). Turning it on is the
    /// person's, at a terminal, where the command says what it opens and asks for a yes: the
    /// window opens that terminal, and the person comes back to the window as it ends. Turning
    /// it off needs no terminal, and asks nothing.
    fileprivate func toggleDisplay() {
        let cli = CLI(command: config().command)
        if MessagesWindow.shared.store.textOn {
            logAction("display off, from the window")
            work.async {
                let done = cli.run(DISPLAY_OFF, timeout: 20)
                DispatchQueue.main.async {
                    if done.code != 0 { Notifier.post("Cordelia did not turn the display off") }
                    self.changed()
                    self.loadMessages(sample: false)
                }
            }
        } else {
            logAction("display on at a terminal, from the window")
            openScript(terminalScript(command: config().command, args: DISPLAY_ON,
                                      back: (app: Bundle.main.bundlePath, pid: ProcessInfo.processInfo.processIdentifier)),
                       file: "cordelia-display.command")
        }
    }

    /// What the person has read, for the list of that: `cordelia msg log --read --json`, run when
    /// the person opens the list, and again where the window asks again while it shows. It marks
    /// nothing. It is run only with Cordelia's display on, and only while the window is open.
    fileprivate func loadRead() {
        let store = MessagesWindow.shared.store
        guard store.answer.displayOn, let ask = store.showing() else { return }
        logAction("  window: asks for what was read")
        let cli = CLI(command: config().command)
        DispatchQueue.global(qos: .userInitiated).async {
            let shared = Model(status: cli.status(), home: NSHomeDirectory()).sharedChannels
            let got = cli.run(DISPLAY_READ_ALSO, timeout: 30)
            let read = got.code == 0 ? parseDisplayRead(Data(got.out.utf8)) : nil
            DispatchQueue.main.async {
                guard let read = read, !read.tooNew else {
                    let said = (got.err.isEmpty ? got.out : got.err).split(separator: "\n").last.map(String.init) ?? "nothing"
                    if store.takeRead([], of: ask) {
                        store.answer.notes.append("Cordelia did not give what you have read. It said: " + (read?.tooNew == true ? "a newer form than this menu knows" : said))
                    }
                    return
                }
                let made = readMessages(read, shared: shared)
                if store.takeRead(made, of: ask) {
                    logAction("  window: \(made.count) read message(s)")
                }
            }
        }
    }

    /// A card's button: marks that one message as read by the person, with the value that the
    /// display's read gave with it, and asks again. What Cordelia says where it refuses is kept
    /// for the next answer, which shows it only where the message is still listed.
    fileprivate func markFromWindow(_ message: DisplayMessage) {
        guard let value = message.mark, let args = displayMark(value) else { return }
        logAction("mark one message as read, from the window")
        let cli = CLI(command: config().command)
        work.async {
            let done = cli.run(args, timeout: 20)
            DispatchQueue.main.async {
                let store = MessagesWindow.shared.store
                store.refusedMark = done.code == 0 ? nil
                    : (message.id, (done.err.isEmpty ? done.out : done.err).split(separator: "\n").last.map(String.init) ?? "nothing")
                logAction(done.code == 0 ? "  marked" : "  not marked")
                self.changed()
                self.loadMessages(sample: false)
            }
        }
    }

    /// A card's Reply button: opens the sheet for a reply to that message,
    /// once the status has said which folders' agents may write it.
    fileprivate func beginReply(_ message: DisplayMessage) {
        let store = MessagesWindow.shared.store
        guard store.answer.source == .log else { return }
        let made = card(message, replies: true)
        guard let reply = made.reply else { return }
        let cli = CLI(command: config().command)
        DispatchQueue.global(qos: .userInitiated).async {
            let model = Model(status: cli.status(), home: NSHomeDirectory())
            let folders = replyFolders(reply, mappings: model.mappings, channels: model.sharedChannels)
            DispatchQueue.main.async {
                guard store.open else { return }
                guard let first = folders.first else {
                    logAction("  window: no folder that syncs here may write that reply")
                    return Notifier.post("No folder that syncs on this Mac may write there.")
                }
                store.draft = ReplyDraft(reply: reply, title: made.title, folders: folders, folder: first.folder)
            }
        }
    }

    /// The sheet's Send button: `cordelia msg send`, as the agent of the folder
    /// chosen, with the reply's text on its standard input. The command decides
    /// whether it goes, and what it says where it refuses stays in the sheet.
    /// The menu's log gets the outcome, and never the text.
    fileprivate func sendReply() {
        let store = MessagesWindow.shared.store
        guard var draft = store.draft, draft.maySend else { return }
        let text = draft.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let args = sendArguments(draft.reply, folder: draft.folder, asks: draft.asks,
                                 link: draft.link.trimmingCharacters(in: .whitespacesAndNewlines))
        draft.sending = true
        draft.said = ""
        store.draft = draft
        let which = draft.id
        let cli = CLI(command: config().command)
        DispatchQueue.global(qos: .userInitiated).async {
            let r = cli.run(args, timeout: 30, input: text)
            DispatchQueue.main.async {
                let lines = (r.code == 0 ? r.out : (r.err.isEmpty ? r.out : r.err))
                    .split(separator: "\n").map(String.init).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                if r.code == 0 {
                    logAction("  window: a reply was sent")
                    Notifier.post(lines.first ?? "Sent.")
                    if store.draft?.id == which { store.draft = nil }
                    self.changed()
                    self.loadMessages(sample: false)
                } else {
                    let said = lines.last ?? "The command did not send it."
                    logAction("  window: a reply was not sent: \(plain(said))")
                    if store.draft?.id == which {
                        store.draft?.sending = false
                        store.draft?.said = said
                    }
                }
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
    openScript(terminalScript(command: command, args: args), file: file)
}

/// The script that such a terminal runs. With `back`, it goes back to the app as it ends, by Enter
/// or because the person closed the terminal: it opens the app, and the Messages window comes
/// forward where it is still open (Actions.backToMessages). This app has no icon in the Dock, so
/// a window behind a terminal is hard to find again. `pid` is the copy that opened the terminal:
/// where the person has quit it since, nothing is opened.
func terminalScript(command: String, args: [String], back: (app: String, pid: Int32)? = nil) -> String {
    var out = "#!/bin/bash\n"
    if let back = back {
        out += "back() { kill -0 \(back.pid) 2>/dev/null && /usr/bin/open \(shellQuoted(back.app)); }\ntrap back EXIT\n"
    }
    return out + "\(shellQuoted(command)) \(args.joined(separator: " "))\necho\n"
        + "read -r -p 'Press Enter to close. ' _\n"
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

/// About Cordelia: a window of this app's own, with the button for the release notes
/// (ReleaseNotesWindow.swift).
func showAbout(cliVersion: String) {
    AboutWindow.shared.show(cliVersion: cliVersion)
}
