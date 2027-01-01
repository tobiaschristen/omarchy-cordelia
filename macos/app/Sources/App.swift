// The menu bar item: draws MenuTree as a native menu, and holds no state of
// its own. It asks the node again every few seconds and whenever the menu
// opens.

import AppKit
import UserNotifications

private final class Boxed {
    let act: Act
    init(_ act: Act) { self.act = act }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, UNUserNotificationCenterDelegate {
    private let home = NSHomeDirectory()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private var timer: Timer?
    private var cliVersion = ""
    /// This copy is the one in the menu bar, and not a second one that gave way.
    private var inTheBar = false
    private lazy var actions = Actions(home: home, config: { [unowned self] in self.config() })

    private var configPath: String { home + "/.config/cordelia/menubar.json" }
    private func config() -> Config { Config.load(path: configPath, home: home) }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // One icon only: a second copy started by hand gives way to the first.
        if let id = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: id).count > 1 {
            NSApp.terminate(nil)
            return
        }
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        item.button?.imagePosition = .imageOnly
        actions.changed = { [weak self] in self?.refresh() }
        Notifier.setUp(delegate: self)
        inTheBar = true
        removeMessagesPage()
        logAction("started: Cordelia menu \(APP_VERSION), panel \(TRACKS), pid \(ProcessInfo.processInfo.processIdentifier)")
        draw(tree(timeout: 2))
        refresh()
        let t = Timer(timeInterval: 10, repeats: true) { [weak self] _ in self?.refresh() }
        t.tolerance = 2
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// The app was opened while it runs: by the terminal that the Messages window opened, as it
    /// ends, or by the person. An open Messages window comes forward and asks again.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        actions.backToMessages()
        return false
    }

    /// The Messages window with its sample, to look at: no command is run for it.
    func showSampleWindow() {
        MessagesWindow.shared.store.sample = true
        actions.perform(.messagesWindow)
    }

    /// A second copy that gave way leaves the first one's page where it is.
    func applicationWillTerminate(_ notification: Notification) {
        if inTheBar { removeMessagesPage() }
    }

    /// The menu as the node describes it now. The size of what this device
    /// stores is read only when the menu opens, and only where the status
    /// just read allows it (see `maySize`).
    private func tree(timeout: TimeInterval, sizes: Bool = false) -> MenuTree {
        let cfg = config()
        let cli = CLI(command: cfg.command)
        let model = Model(status: cli.status(timeout: timeout), home: home)
        let stored = sizes && maySize(model) ? cli.storedBytes() : nil
        return buildMenu(model, config: cfg, home: home, cliVersion: cliVersion,
                         nodeAgent: nodeAgentState(home: home), storedBytes: stored)
    }

    /// Asks the node off the main thread and redraws the icon.
    private func refresh() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            if self.cliVersion.isEmpty { self.cliVersion = CLI(command: self.config().command).version() }
            let tree = self.tree(timeout: 8)
            DispatchQueue.main.async { self.draw(tree) }
        }
    }

    /// What the mark shows, and while memory syncs, where its dot is.
    private var shown = MarkState.synced
    private var degrees: CGFloat?
    private var turning: Timer?
    private var painted: (state: MarkState, degrees: CGFloat?)?

    private func draw(_ tree: MenuTree) {
        guard let button = item.button else { return }
        shown = MarkState(tree)
        button.appearsDisabled = tree.dimmed
        button.toolTip = tree.tooltip
        // The dot goes round while memory syncs, unless this Mac asks for less motion.
        if shown == .syncing && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            if turning == nil {
                let t = Timer(timeInterval: 1.0 / 15, repeats: true) { [weak self] _ in self?.turn() }
                RunLoop.main.add(t, forMode: .common)
                turning = t
            }
        } else {
            turning?.invalidate()
            turning = nil
            degrees = nil
        }
        paint()
    }

    /// One step of the dot round the ring, clockwise: once round in 1.6 seconds.
    private func turn() {
        degrees = (degrees ?? 40) - 15
        paint()
    }

    /// Gives the button a new image only when the mark changes. The image takes
    /// the colours of the bar by itself.
    private func paint() {
        guard let button = item.button else { return }
        if let painted = painted, painted.state == shown, painted.degrees == degrees { return }
        painted = (shown, degrees)
        button.image = degrees.map { menuBarImage(shown, degrees: $0) } ?? menuBarImage(shown)
    }

    // The status call takes about 10 ms, so the menu is filled as it opens.
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === self.menu else { return }
        let tree = self.tree(timeout: 2, sizes: true)
        draw(tree)
        menu.removeAllItems()
        items(tree.rows).forEach(menu.addItem)
    }

    private func items(_ rows: [Row]) -> [NSMenuItem] {
        rows.map { row in
            if row.separator { return .separator() }
            let item = NSMenuItem(title: row.title, action: nil, keyEquivalent: "")
            var title = row.title
            if let subtitle = row.subtitle {
                if #available(macOS 14.4, *) {
                    item.subtitle = subtitle
                } else {
                    title += "  ·  " + subtitle
                    item.title = title
                }
            }
            // Red for what to act on now. What to know of is amber: a dot
            // in amber before its words (`dot`), and the words as text, since
            // orange words do not read in a light menu. A plain row does
            // nothing and is still drawn as text: a row that cannot be
            // clicked would otherwise be greyed like a note.
            if row.tone == .urgent || row.tone == .amber || row.tone == .plain {
                let colour: NSColor = row.tone == .urgent ? .systemRed : .labelColor
                let font = NSFont.menuFont(ofSize: 0)
                let text = NSMutableAttributedString()
                if let tint = dot(row) {
                    text.append(NSAttributedString(string: "● ", attributes: [.foregroundColor: dotColour(tint), .font: font]))
                }
                text.append(NSAttributedString(string: title, attributes: [.foregroundColor: colour, .font: font]))
                item.attributedTitle = text
            }
            if let checked = row.checked { item.state = checked ? .on : .off }
            // A symbol before the title: in its tint where it has one, and
            // otherwise drawn as the menu draws text.
            // A row with a dot in its title has no dot as a symbol too.
            if let symbol = row.symbol, !(dot(row) != nil && symbol == "circle.fill"),
               let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) {
                if let tint = row.tint {
                    let colour: NSColor = [.green: .systemGreen, .orange: .systemOrange,
                                           .red: .systemRed, .grey: .systemGray][tint] ?? .labelColor
                    item.image = image.withSymbolConfiguration(NSImage.SymbolConfiguration(paletteColors: [colour])) ?? image
                } else {
                    image.isTemplate = true
                    item.image = image
                }
            }
            item.toolTip = row.tip
            if !row.children.isEmpty {
                let sub = NSMenu()
                sub.autoenablesItems = false
                items(row.children).forEach(sub.addItem)
                item.submenu = sub
            }
            if let act = row.act {
                item.target = self
                item.action = #selector(clicked(_:))
                item.representedObject = Boxed(act)
            }
            item.isEnabled = row.enabled
            return item
        }
    }

    /// The colour of a dot in a title. In a light menu the system's orange is too pale for a
    /// small mark, so a light look has a dark amber.
    private func dotColour(_ tint: Tint) -> NSColor {
        let dark: NSColor = [.green: .systemGreen, .orange: .systemOrange, .red: .systemRed, .grey: .systemGray][tint] ?? .labelColor
        guard tint == .orange else { return dark }
        return NSColor(name: nil) { look in
            look.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? dark : NSColor(srgbRed: 0xb4 / 255.0, green: 0x53 / 255.0, blue: 0x09 / 255.0, alpha: 1)
        }
    }

    @objc private func clicked(_ sender: NSMenuItem) {
        guard let box = sender.representedObject as? Boxed else { return }
        actions.perform(box.act)
    }

    // A notification still shows while one of our own dialogs is in front.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner])
    }
}
