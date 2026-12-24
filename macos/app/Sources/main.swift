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
//       --sample                   the sample,
//       --display-file F           a saved answer of the display read (seed-drill/cordelia-node#429), or
//       --log-file F               what `cordelia msg log` printed with no terminal, saved; once for each
//                                  folder; with [--status-file F] for the shared channels where messages
//                                  wait. The dump never runs `msg log` itself
//       [--now TIME] [--zone ID]   that time, instead of the clock, and that time zone, such as UTC
//   Cordelia --make-window-image FILE   write a picture of that window as a PNG, to look at; from the
//                                       same places, [--page] with the page's button in it,
//                                       [--text-scale N] with its text that many times its usual size, and
//                                       [--box sent|read] with that list showing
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
        answer = sampleAnswer(now: now)
    } else if let file = option("--display-file") {
        guard let data = FileManager.default.contents(atPath: file),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? JSON,
              let read = displayAnswer(json: json, source: .display) else {
            FileHandle.standardError.write("\(file) is no answer of a display read\n".data(using: .utf8)!)
            exit(2)
        }
        answer = read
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
        answer = displayAnswer(logs: logs, shared: shared)
    }
    let zone = option("--zone").flatMap(TimeZone.init(identifier:)) ?? .current
    if let file = option("--make-window-image") {
        let box = option("--box").flatMap { name in Box.allCases.first { $0.rawValue.lowercased().hasPrefix(name.lowercased()) } }
        exit(writeMessagesWindowImage(file, answer: answer, now: now, offersPage: arguments.contains("--page"),
                                      scale: option("--text-scale").flatMap(Double.init) ?? 1,
                                      box: box ?? .waiting, zone: zone) ? 0 : 1)
    }
    print(dump(answer, now: now, zone: zone), terminator: "")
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
    exit(writeMenuBarImage(file, bubble: arguments.contains("--bubble"), sign: option("--sign")) ? 0 : 1)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
if arguments.contains("--show-sample-window") {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { delegate.showSampleWindow() }
}
app.run()
