// Cordelia for the macOS menu bar: the native twin of the Omarchy panel.
//
//   Cordelia                       run the menu bar item
//   Cordelia --dump-menu           print the menu as text and exit; with
//       [--status-file F]          a saved `status --json` instead of the node,
//       [--config F] [--home D]    another settings file or home directory
//       [--node-agent S]           ok, needs-approval or absent, instead of asking macOS
//       [--stored-bytes N]         that size of stored memory, instead of asking `cordelia stats`
//       [--now TIME]               that time, such as 2026-12-21T12:00:00Z, instead of the clock
//   Cordelia --dump-about          print what the About window says and exit; with
//       [--cli-version V]          that version instead of asking `cordelia` ("" for none)
//       [--make-about-image FILE]  write a picture of About Cordelia as a PNG, in place of the text
//   Cordelia --dump-release-notes  print the window of release notes as text and exit; with
//       --releases-file F          a saved answer of GitHub's list of releases: the dump asks GitHub nothing,
//                                  unless it is given --ask-github in its place
//       [--installed V] [--zone ID]   the version this Mac runs, and a time zone for the dates
//   Cordelia --make-release-notes-image FILE   write a picture of that window, with the same, and
//                                              [--text-scale N]
//   Cordelia --dump-add-device     print the command "Add a Device" would copy and what it
//       --clipboard TEXT --own KEY   would say, for that clipboard and that key of this device
//   Cordelia --dump-messages       print the page "Read Messages as Markdown" would open, and exit; with
//       --log-file F               what `cordelia msg log` printed with no terminal, saved; once for
//                                  each folder. The dump never runs that command itself
//       [--status-file F]          a saved `status --json`, for the shared channels where messages wait
//       [--now TIME] [--zone ID]   that time, and that time zone, such as UTC
//   Cordelia --dump-window         print the Messages window as text and exit; from one of
//       --sample                   the sample, or
//       --log-file F               what `cordelia msg log` printed with no terminal, saved; once for each
//                                  folder; with [--status-file F] for the shared channels where messages
//                                  wait. The dump never runs `msg log` itself
//       [--display-file F]         what `cordelia msg log --json` printed, saved: the window as it is
//                                  with Cordelia's display on. The dump never runs that command
//       [--read-file F]            with it, what `cordelia msg log --read --json` printed, saved: the
//                                  list of what was read, as it is once the person opened it
//       [--now TIME] [--zone ID]   that time, instead of the clock, and that time zone, such as UTC
//   Cordelia --dump-display-commands   print what the window runs for Cordelia's display: the read, a
//                                  mark, and the switch. Nothing is run
//   Cordelia --make-window-image FILE   write a picture of that window as a PNG, to look at; from the
//                                       same places, [--page] with the page's button in it,
//                                       [--text-scale N] with its text that many times its usual size, and
//                                       [--box sent|read] with that list showing, and
//                                       [--look dark|light] in that look, and not this Mac's own
//   Cordelia --dump-reply          print, for made-up messages, where a reply goes, which folders' agents may
//                                  send it, and what `cordelia msg send` is given
//   Cordelia --dump-reply-run      give a command a reply's arguments and its text, as Send does; with
//       --command FILE --folder D --id ID --text TEXT, and [--channel C] or [--from A], [--answers],
//       [--ask], [--re LINK]
//   Cordelia --make-reply-image FILE   write a picture of the sheet for a reply, with a made-up one in it;
//                                      [--refused] with what the command said where it did not send
//   Cordelia --dump-window-asks    print when the Messages window asks Cordelia and when it lets an answer go,
//                                  for a window that opens, closes and opens again; no window is drawn
//   Cordelia --dump-terminal       print the script of the terminal that marks messages as read, as the menu
//                                  opens it and as the Messages window does; nothing is run
//   Cordelia --dump-keys           print the keys that the windows take, such as Command-W for Close; no key
//                                  is pressed
//   Cordelia --dump-colours        print the colours of the Messages window, for a dark look and a light one
//   Cordelia --show-sample-window  run the menu bar item, and open the Messages window with the sample
//   Cordelia --login-item on|off|status   open this app at login, or not
//   Cordelia --make-iconset DIR    write the app icon's PNGs (used by build.sh)
//   Cordelia --make-menubar-image FILE   write the menu bar mark as a PNG, enlarged, to look at
//                                        (--bubble: with the speech bubble of messages waiting;
//                                         --sign red|amber|syncing|offline: with that sign)
//   Cordelia --version

import AppKit

let arguments = Array(CommandLine.arguments.dropFirst())

func option(_ flag: String) -> String? {
    guard let i = arguments.firstIndex(of: flag), i + 1 < arguments.count else { return nil }
    return arguments[i + 1]
}

if arguments.contains("--version") {
    print("Cordelia menu \(APP_VERSION) (panel \(TRACKS))")
    exit(0)
}

if arguments.contains("--dump-release-notes") || option("--make-release-notes-image") != nil {
    let list: [Release]
    if arguments.contains("--ask-github") {
        // The one way this dump uses the network: asked for by name, to see that the window's own ask works.
        var answer: ReleasesAnswer? = nil
        fetchReleases { answer = $0 }
        let until = Date().addingTimeInterval(20)
        while answer == nil && Date() < until { RunLoop.main.run(until: Date().addingTimeInterval(0.1)) }
        guard case .list(let asked)? = answer else {
            if case .failed(let why)? = answer { FileHandle.standardError.write("\(why)\n".data(using: .utf8)!) }
            exit(1)
        }
        list = asked
    } else {
        guard let file = option("--releases-file"), let data = FileManager.default.contents(atPath: file),
              let saved = releases(json: try? JSONSerialization.jsonObject(with: data)) else {
            FileHandle.standardError.write("give --releases-file, a saved answer of GitHub's list of releases\n".data(using: .utf8)!)
            exit(2)
        }
        list = saved
    }
    let installed = option("--installed") ?? ""
    let zone = option("--zone").flatMap(TimeZone.init(identifier:)) ?? .current
    if let image = option("--make-release-notes-image") {
        exit(writeReleaseNotesImage(image, releases: list, installed: installed,
                                    scale: option("--text-scale").flatMap(Double.init) ?? 1, zone: zone) ? 0 : 1)
    }
    print(dumpReleases(list, installed: installed, zone: zone), terminator: "")
    exit(0)
}

if arguments.contains("--dump-about") || option("--make-about-image") != nil {
    let version: String
    if let given = option("--cli-version") {
        version = given
    } else {
        let home = option("--home") ?? NSHomeDirectory()
        let config = Config.load(path: option("--config") ?? home + "/.config/cordelia/menubar.json", home: home)
        version = CLI(command: config.command).version()
    }
    let about = aboutText(cliVersion: version)
    if let file = option("--make-about-image") { exit(writeAboutImage(file, cliVersion: version) ? 0 : 1) }
    print("Cordelia\nVersion \(about.version)\n\(ABOUT_TAGLINE)\n\(about.detail)\n"
        + "button: View Release Notes   {-> release-notes}\nseeddrill.ai")
    exit(0)
}

if arguments.contains("--dump-add-device") {
    let made = addDeviceCommand(clipboard: option("--clipboard") ?? "", own: option("--own") ?? "")
    print("copies: \(made.command)\nsays: \(made.note)")
    exit(0)
}

if arguments.contains("--dump-messages") {
    var logs: [(code: Int32, out: String, err: String)] = []
    for (i, flag) in arguments.enumerated() where flag == "--log-file" && i + 1 < arguments.count {
        guard let data = FileManager.default.contents(atPath: arguments[i + 1]) else {
            FileHandle.standardError.write("cannot read \(arguments[i + 1])\n".data(using: .utf8)!)
            exit(2)
        }
        logs.append((0, String(decoding: data, as: UTF8.self), ""))
    }
    var shared: [ChannelWaiting] = []
    if let file = option("--status-file"), let data = FileManager.default.contents(atPath: file) {
        let status = (try? JSONSerialization.jsonObject(with: data)) as? JSON ?? [:]
        shared = Model(status: status, home: option("--home") ?? NSHomeDirectory()).channelsWaiting
    }
    let made = messagesPage(logs: logs, shared: shared, now: option("--now").flatMap(parseTime) ?? Date(),
                            zone: option("--zone").flatMap(TimeZone.init(identifier:)) ?? .current)
    print(made.page, terminator: "")
    exit(0)
}

if arguments.contains("--dump-window") || option("--make-window-image") != nil {
    let now = option("--now").flatMap(parseTime) ?? Date()
    let answer: DisplayAnswer
    if arguments.contains("--sample") {
        answer = sampleAnswer()
    } else {
        var logs: [(code: Int32, out: String, err: String)] = []
        for (i, flag) in arguments.enumerated() where flag == "--log-file" && i + 1 < arguments.count {
            guard let data = FileManager.default.contents(atPath: arguments[i + 1]) else {
                FileHandle.standardError.write("cannot read \(arguments[i + 1])\n".data(using: .utf8)!)
                exit(2)
            }
            logs.append((0, String(decoding: data, as: UTF8.self), ""))
        }
        var shared: [ChannelWaiting] = []
        if let file = option("--status-file"), let data = FileManager.default.contents(atPath: file) {
            let status = (try? JSONSerialization.jsonObject(with: data)) as? JSON ?? [:]
            shared = Model(status: status, home: option("--home") ?? NSHomeDirectory()).sharedChannels
        }
        // What `cordelia msg log --json` printed, saved: Cordelia's display is then on.
        var display: DisplayRead? = nil
        if let file = option("--display-file") {
            guard let data = FileManager.default.contents(atPath: file), let read = parseDisplayRead(data) else {
                FileHandle.standardError.write("cannot read \(file)\n".data(using: .utf8)!)
                exit(2)
            }
            display = read
        }
        var made = displayAnswer(logs: logs, shared: shared, display: display)
        // What `cordelia msg log --read --json` printed, saved: the list of what was read, as
        // it is once the person opened it.
        if let file = option("--read-file") {
            guard let data = FileManager.default.contents(atPath: file), let read = parseDisplayRead(data) else {
                FileHandle.standardError.write("cannot read \(file)\n".data(using: .utf8)!)
                exit(2)
            }
            made.read = readMessages(read, shared: shared)
        }
        answer = made
    }
    let zone = option("--zone").flatMap(TimeZone.init(identifier:)) ?? .current
    if let file = option("--make-window-image") {
        let box = option("--box").flatMap { name in Box.allCases.first { $0.rawValue.lowercased().hasPrefix(name.lowercased()) } }
        exit(writeMessagesWindowImage(file, answer: answer, now: now, offersPage: arguments.contains("--page"),
                                      scale: option("--text-scale").flatMap(Double.init) ?? 1,
                                      box: box ?? .waiting, zone: zone,
                                      dark: option("--look").map { $0 == "dark" }) ? 0 : 1)
    }
    print(dump(answer, now: now, zone: zone), terminator: "")
    exit(0)
}

// What the window runs for Cordelia's display (DisplayRead.swift). Nothing is run.
if arguments.contains("--dump-display-commands") {
    print(dumpDisplayCommands(), terminator: "")
    exit(0)
}

// A reply (Display.swift): where it goes and what the command is given, for made-up messages.
if arguments.contains("--dump-reply") {
    print(dumpReplies(), terminator: "")
    exit(0)
}

// The same, run: the command that is named is given a reply's arguments, and its
// text on its standard input, as the sheet's Send button gives them.
if arguments.contains("--dump-reply-run") {
    guard let command = option("--command"), let folder = option("--folder"), let id = option("--id"),
          let text = option("--text") else {
        FileHandle.standardError.write("--dump-reply-run needs --command FILE, --folder D, --id ID and --text TEXT\n".data(using: .utf8)!)
        exit(2)
    }
    let reply = Reply(id: id, channel: option("--channel") ?? "", from: option("--from") ?? "",
                      answers: arguments.contains("--answers"))
    let r = CLI(command: command).run(sendArguments(reply, folder: folder, asks: arguments.contains("--ask"),
                                                     link: option("--re") ?? ""), timeout: 10, input: text)
    print("code \(r.code)\n" + r.out + r.err, terminator: "")
    exit(0)
}

if let file = option("--make-reply-image") {
    exit(writeReplySheetImage(file, refused: arguments.contains("--refused")) ? 0 : 1)
}

if arguments.contains("--dump-window-asks") {
    print(dumpWindowAsks(), terminator: "")
    exit(0)
}

// The script of the terminal where messages are marked (Actions.swift), for a made-up app and process.
if arguments.contains("--dump-limits") {
    for act: Act in [.map(args: ["sync", "map", "/a"], cwd: "/a", under: "", title: "/a"),
                     .stop(target: "/a", title: "/a"), .setSync(on: true), .home(on: true), .home(on: false)] {
        print("\(act.name): \(Int(mostSeconds(for: act))) s")
    }
    exit(0)
}

if arguments.contains("--dump-terminal") {
    let log = ["msg", "log"]
    print("From the menu:\n" + terminalScript(command: "/Users/alex/.cordelia/bin/cordelia", args: log))
    print("From the Messages window:\n" + terminalScript(command: "/Users/alex/.cordelia/bin/cordelia", args: log,
                                                         back: (app: "/Users/alex/Alex's Apps/Cordelia.app", pid: 4242)),
          terminator: "")
    exit(0)
}

// The keys of the windows (Keys.swift): the menus that the app is given, read back.
if arguments.contains("--dump-keys") {
    print(dumpWindowKeys(), terminator: "")
    exit(0)
}

// The colours of the Messages window (Colours.swift).
if arguments.contains("--dump-colours") {
    print(dumpColours(), terminator: "")
    exit(0)
}

if arguments.contains("--dump-menu") {
    let home = option("--home") ?? NSHomeDirectory()
    let config = Config.load(path: option("--config") ?? home + "/.config/cordelia/menubar.json", home: home)
    let status: JSON
    // A saved status is drawn as if the node will start at login, unless the test says otherwise.
    var agent = option("--node-agent").flatMap(NodeAgent.init(rawValue:))
    if let file = option("--status-file") {
        if agent == nil { agent = .ok }
        guard let data = FileManager.default.contents(atPath: file) else {
            FileHandle.standardError.write("cannot read \(file)\n".data(using: .utf8)!)
            exit(2)
        }
        status = (try? JSONSerialization.jsonObject(with: data)) as? JSON ?? [:]
    } else {
        status = CLI(command: config.command).status()
    }
    let model = Model(status: status, home: home)
    // The size is asked of the node on this Mac only: never for a saved status.
    var stored = option("--stored-bytes").flatMap { Int($0) }
    if stored == nil && option("--status-file") == nil && maySize(model) {
        stored = CLI(command: config.command).storedBytes()
    }
    let tree = buildMenu(model, config: config, home: home,
                         nodeAgent: agent ?? nodeAgentState(home: home), storedBytes: stored,
                         now: option("--now").flatMap(parseTime) ?? Date())
    print(dump(tree), terminator: "")
    exit(0)
}

if let want = option("--login-item") {
    if want == "on" || want == "off", let problem = setOpenAtLogin(want == "on") {
        FileHandle.standardError.write("could not change the login item: \(problem)\n".data(using: .utf8)!)
        exit(1)
    }
    print(openAtLoginStatus())
    exit(0)
}

if let dir = option("--make-iconset") {
    exit(makeIconset(dir) ? 0 : 1)
}

if let file = option("--make-menubar-image") {
    let state = option("--state").flatMap(MarkState.init(rawValue:)) ?? .synced
    exit(writeMenuBarImage(file, state: state, light: arguments.contains("--light")) ? 0 : 1)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
// Close, Copy and their like by their keys, in every window (Keys.swift). The menus are never shown.
app.mainMenu = windowKeysMenu()
if arguments.contains("--show-sample-window") {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { delegate.showSampleWindow() }
}
app.run()
