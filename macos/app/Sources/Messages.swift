// The messages between the person's agents, as one Markdown page.
//
// Only where the settings ask for it ("messages_markdown"), and only on a
// click. The app then runs `cordelia msg log` for each folder that syncs.
// Away from a terminal that command lists the messages of the folder's agent
// that no person has read, each body inside a frame, and marks nothing
// (cordelia-node, msg_cmd.rs: log, log_says). Its lines are read here and
// written as a page, which the Mac opens in whatever opens Markdown.
//
// A message of a shared channel is never on the page. Away from a terminal
// the command gives its sender and its age, and not its text (decision
// 2026-10-10 §5.1). The page says how many wait there, from the status.
//
// A line of the command's that this file does not know is never dropped: it
// is kept as a note, as it came, wherever in the answer it stands.
//
// Nothing here touches AppKit, so it runs headless in the tests.

import Foundation

/// One message as `msg log` listed it.
struct LoggedMessage {
    var id = ""
    var from = ""
    /// The sending device's label. "" for this device.
    var device = ""
    var to = ""
    /// Its age as the command says it: `just now`, `5m ago`.
    var sent = ""
    var asks = false
    /// Where an agent read it: "here", or a device's label. Empty where none has.
    var readBy: [String] = []
    /// What the command says between the message's line and its frame.
    var notes: [String] = []
    var body: [String] = []
    var link = ""
}

/// One message of a shared channel as `msg log` lists it away from a
/// terminal: its ID, its sender and its age, and never its text.
struct ListedShared {
    var channel = ""
    var id = ""
    /// The sender in the command's fixed form: `(<six words>) "<label>"`.
    var sender = ""
    var sent = ""
}

/// A line of the answer that is not a message, and that this file does not
/// know: what the command says, as it came.
struct Said: Equatable {
    /// Where in the answer the line stands.
    enum Place: Equatable {
        /// Before the shared channels, with the messages between the person's own agents.
        case own
        /// Under the shared channels, and under no channel's heading that was read.
        case channels
        /// Under a shared channel's heading, by the channel's name.
        case channel(String)
    }
    var place: Place
    var line: String
    /// The line is about what this device sent, so it stands with the list of what was sent.
    var ofSent = false
}

/// The line as a note that says where it stands: "In design-notes: 2 messages
/// from … are gone. …"
func note(_ s: Said) -> String {
    switch s.place {
    case .own: return "Of your own agents: " + s.line
    case .channels: return "Of the shared channels: " + s.line
    case .channel(let name): return "In \(name): " + s.line
    }
}

/// Where a message that this device sent stands, in the words a card shows.
enum Delivery: String {
    case sent = "Sent"
    case waiting = "Waits to be sent"
    case noRoom = "A relay had no room for it"
    case notEveryRelay = "May not have reached every relay"
    case notEveryDevice = "May not reach every device"
}

struct MessageLog {
    var messages: [LoggedMessage] = []
    /// The lines of the shared channels, read or not: the command lists both.
    var shared: [ListedShared] = []
    /// What else the command says, in lines this file does not know. A release
    /// of Cordelia can add such a line: v0.2.0-alpha.28 did for a shared
    /// channel's messages that are gone, and v0.2.0-alpha.30 for old messages
    /// that no agent is known to have read. Each is kept as it came, and never
    /// dropped. A message that waits for the hourly limit is such a line too.
    var said: [Said] = []
    /// What the command says of this device's own messages that have not gone as they
    /// should, by the eight characters of the ID that it prints.
    var delivery: [String: Delivery] = [:]
    /// The command listed messages, and none of them was read here: its lines
    /// are not laid out as this file expects. The page then shows them as
    /// they came.
    var notRead = false
}

/// A shared channel with messages that wait for the person, from the status.
struct ChannelWaiting {
    let name: String
    let count: Int
    /// How many of this device's messages wait to be sent there, and how many a relay refused.
    var sending = 0
    var refused = 0
    /// The names of the folders on this device whose agents subscribe to it: those that may write there.
    var subscribed: [String] = []
    /// The devices that the channel's own repository lists as members: the name there, by the
    /// device's six words. Whoever can change that list chose the name, and not the person.
    var listed: [String: String] = [:]
}

// ── Reading the command's lines ──────────────────────────────────────────

private let AGE = #"(just now|\d+[mhd] ago)"#
private let QUOTED = #""((?:[^"\\]|\\.)*)""#
/// `Message <id> from <agent> on this device|"<label>" [(<four words>)] to <agent>, <age>. <the rest>`
private let OWN = try! NSRegularExpression(
    pattern: #"^Message ([0-9a-f]{8,64}) from (.+?) on (?:this device|"# + QUOTED
        + #")(?: \([^)]*\))? to (.+?), "# + AGE + #"\. (.*)$"#)
/// `[<marker>] START. …`: the frame's first line. Its marker is new for each
/// message, so no body can hold the line that ends its own frame.
private let START = try! NSRegularExpression(pattern: #"^\[([0-9a-f]+)\] START\. "#)
private let ESCAPED = try! NSRegularExpression(pattern: #"\\(.)"#)
/// `"<name>" (channel <four words>)[, at <relays>]:`: a shared channel's heading.
private let CHANNEL = try! NSRegularExpression(pattern: "^" + QUOTED + #" \(channel [^)]*\)"#)
/// `  Message <id> from <sender>, sent <age>.`: a shared channel's message, with no text.
private let SHARED = try! NSRegularExpression(
    pattern: #"^\s+Message ([0-9a-f]{8,64}) from (.+), sent "# + AGE + #"\.$"#)
/// `… Read by an agent on "desktop" and here.`: where an agent read a message.
private let READ_BY = try! NSRegularExpression(pattern: #"Read by an agent (.+)\.$"#)
private let LABEL = try! NSRegularExpression(pattern: QUOTED)
/// `Message <8 hex> from this device waits to be sent.`, and the three lines like it.
/// The last of the four is of a node before v0.2.0-alpha.30. A later node says it
/// in one line for all such messages, with no ID, and that line is kept as a note.
private let OWN_STATE = try! NSRegularExpression(
    pattern: #"^Message ([0-9a-f]{8,32}) from this device (waits to be sent|did not go to a relay|may not have reached every relay|is from before the last change of your devices)"#)
private let OWN_STATES: [String: Delivery] = [
    "waits to be sent": .waiting, "did not go to a relay": .noRoom,
    "may not have reached every relay": .notEveryRelay,
    "is from before the last change of your devices": .notEveryDevice,
]
/// `Message <id> from <agent> on this device|"<label>" waits. It shows when …`, and
/// `Message <id> from <agent> on this device|"<label>".`: a message that the command
/// lists with no frame, because it waits for the hourly limit or is from a device
/// that is no longer the person's.
private let UNFRAMED = try! NSRegularExpression(
    pattern: #"^Message [0-9a-f]{8,64} from .+ on (?:this device|"# + QUOTED + #")(?: waits\. .*|\.)$"#)
private let THE_SENDERS_LINK = "Link, as the sender wrote it:"
/// The line over the shared channels, and the command's last line away from a
/// terminal, which follows the last channel with no empty line between.
private let SHARED_CHANNELS = "Shared channels on this device:"
private let NOT_MARKED = "The messages are not marked as read by a person. This did not run at a terminal."
/// Two lines of a channel that the window has no use for: the devices that write
/// there, each with the day this device first saw it, and that the channel has
/// no message to show.
private let CHANNEL_DEVICE = try! NSRegularExpression(pattern: #"^\s+Device .+, first seen on this device on .+\.$"#)
private let CHANNEL_EMPTY = "No message to show here."
/// The lines before the shared channels that a card or a note has no use for:
/// the answer's first line, the line over an agent's messages or the one that
/// says it has none, a thread's heading, and how many messages the person has
/// read. With the command's last line, they are all that is left out there.
private let FOR_A_PERSON = "This is for a person at a terminal."
private let MESSAGES_OF = "Messages of "
private let NO_MESSAGE = try! NSRegularExpression(pattern: #"^This device has no (?:new )?message of "#)
private let THREAD = try! NSRegularExpression(pattern: #"^Thread [0-9a-f]+:$"#)
private let YOU_HAVE_READ = "You have read "
/// How many of this device's own messages no agent is known to have read (seed-drill/cordelia-node#431).
private let NOT_KNOWN_READ = try! NSRegularExpression(
    pattern: #"^No agent is known to have read [0-9]+ messages? that this device sent "#)

private func leftOut(_ line: String) -> Bool {
    line.hasPrefix(FOR_A_PERSON) || line.hasPrefix(MESSAGES_OF) || line.hasPrefix(YOU_HAVE_READ) || line == NOT_MARKED
        || groups(NO_MESSAGE, line) != nil || groups(THREAD, line) != nil
}

private func groups(_ pattern: NSRegularExpression, _ line: String) -> [String]? {
    guard let m = pattern.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) else { return nil }
    return (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: line).map { String(line[$0]) } ?? "" }
}

/// A label as it was before the command wrote it between quotes.
private func unquoted(_ text: String) -> String {
    ESCAPED.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "$1")
}

/// Where an agent read a message, from the end of its line: "here", and each
/// other device by its label.
private func readBy(_ rest: String) -> [String] {
    guard let said = groups(READ_BY, rest)?[1] else { return [] }
    var out: [String] = []
    let whole = NSRange(said.startIndex..., in: said)
    for m in LABEL.matches(in: said, range: whole) {
        if let r = Range(m.range(at: 1), in: said) { out.append(unquoted(String(said[r]))) }
    }
    if said == "here" || said.hasSuffix(" here") { out.append("here") }
    return out
}

/// What `cordelia msg log` printed away from a terminal, as messages. Only a
/// message between the person's own agents has a frame, so only those are
/// read: a line of a shared channel has none.
///
/// No line is dropped but the few that this file knows and has no use for
/// (`leftOut`, and two of a shared channel). Any other line that is not part
/// of a message is kept as it came, in `said`.
func parseMessageLog(_ text: String) -> MessageLog {
    var log = MessageLog()
    var head: LoggedMessage? = nil
    /// The line that `head` was read from.
    var headLine = ""
    var open: LoggedMessage? = nil
    var marker = ""
    var listed = false
    /// The command listed a message with no frame, in a line this file knows.
    var unframed = false
    /// The note of a message that the command lists with no frame. What it
    /// says under that line, up to the next empty line, is of that message,
    /// and joins the note.
    var under: Int? = nil
    var channel = ""
    var inShared = false
    /// A message's line that no frame followed is kept as a note, with what
    /// the command said under it. No layout of today leaves one so.
    func keepHead() {
        if let message = head {
            log.said.append(Said(place: .own, line: ([headLine] + message.notes).joined(separator: " ")))
        }
        head = nil
    }
    for line in text.components(separatedBy: "\n") {
        // Inside a frame, only the line with its marker ends it.
        if var message = open {
            if line.hasPrefix("[\(marker)] END") {
                log.messages.append(message)
                open = nil
                continue
            }
            let link = "[\(marker)] \(THE_SENDERS_LINK)"
            if line.hasPrefix(link) {
                message.link = String(line.dropFirst(link.count)).trimmingCharacters(in: .whitespaces)
            } else {
                // The command writes a \ as \\.
                message.body.append(line.replacingOccurrences(of: "\\\\", with: "\\"))
            }
            open = message
            continue
        }
        if line.hasPrefix(MESSAGES_OF) { listed = true }
        // The shared channels come last, each under its heading. A channel's
        // lines end at an empty line, and all of them at the command's last line.
        if line == SHARED_CHANNELS {
            keepHead()
            under = nil
            inShared = true
            continue
        }
        if line == NOT_MARKED { inShared = false }
        if line.trimmingCharacters(in: .whitespaces).isEmpty || line == NOT_MARKED { channel = "" }
        if let g = groups(OWN_STATE, line), let state = OWN_STATES[g[2]] {
            log.delivery[String(g[1].prefix(8))] = state
            continue
        }
        if let g = groups(OWN, line) {
            keepHead()
            under = nil
            head = LoggedMessage(id: g[1], from: g[2], device: unquoted(g[3]), to: g[4], sent: g[5],
                                 asks: g[6].hasPrefix("It asks for an answer"), readBy: readBy(g[6]))
            headLine = line.trimmingCharacters(in: .whitespaces)
            continue
        }
        if let g = groups(CHANNEL, line) {
            channel = unquoted(g[1])
            continue
        }
        if !channel.isEmpty, let g = groups(SHARED, line) {
            log.shared.append(ListedShared(channel: channel, id: g[1], sender: g[2], sent: g[3]))
            continue
        }
        if let g = groups(START, line) {
            marker = g[1]
            open = head ?? LoggedMessage()
            head = nil
            under = nil
            continue
        }
        let said = line.trimmingCharacters(in: .whitespaces)
        // Any other line of the shared channels is kept as it came, but for the
        // two that this file knows and leaves out.
        if inShared || !channel.isEmpty {
            if !said.isEmpty && said != CHANNEL_EMPTY && groups(CHANNEL_DEVICE, line) == nil {
                log.said.append(Said(place: channel.isEmpty ? .channels : .channel(channel), line: said))
            }
            continue
        }
        // An empty line ends what the command says of one message.
        if said.isEmpty {
            keepHead()
            under = nil
            continue
        }
        // Between a message's line and its frame the command may say more of it.
        if head != nil {
            head?.notes.append(line)
            continue
        }
        if leftOut(said) { continue }
        // Any other line before the shared channels is kept as it came too: what
        // the command says after the threads, and a message that it lists with
        // no frame, with the lines under it.
        if let i = under {
            log.said[i].line += " " + said
            continue
        }
        log.said.append(Said(place: .own, line: said, ofSent: groups(NOT_KNOWN_READ, said) != nil))
        if groups(UNFRAMED, said) != nil {
            unframed = true
            under = log.said.count - 1
        }
    }
    // A frame that was cut off: what came of it is still shown.
    if let message = open { log.messages.append(message) }
    keepHead()
    // Messages were listed and none was read, with a frame or without one: the
    // whole answer is then shown as it came, so its lines are no notes as well.
    log.notRead = listed && log.messages.isEmpty && !unframed
    if log.notRead { log.said.removeAll { $0.place == .own } }
    return log
}

// ── Writing the page ─────────────────────────────────────────────────────

/// A name or a line of the command's, as text: Markdown reads nothing in it
/// as markup, and no `<` in it opens HTML.
func markdownText(_ text: String) -> String {
    var out = ""
    for ch in plain(text) {
        switch ch {
        case "<": out += "&lt;"
        case "&": out += "&amp;"
        case "\\", "`", "*", "_", "{", "}", "[", "]", "(", ")", "#", "+", "-", ".", "!", "|", "~":
            out.append("\\")
            out.append(ch)
        default: out.append(ch)
        }
    }
    return out
}

/// The longest run of backticks in the lines.
private func longestBackticks(_ lines: [String]) -> Int {
    var longest = 0, run = 0
    for ch in lines.joined(separator: "\n") {
        run = ch == "`" ? run + 1 : 0
        longest = max(longest, run)
    }
    return longest
}

/// Lines as they came, inside a code fence that nothing in them can close:
/// it is one backtick longer than their longest run of backticks.
private func fenced(_ lines: [String]) -> [String] {
    let fence = String(repeating: "`", count: max(3, longestBackticks(lines) + 1))
    return [fence] + lines + [fence]
}

/// A message's text for the page.
///
/// HTML needs a `<`, a picture needs `![`, and a link whose text hides where
/// it goes needs `](` or, for a link by reference, `]:`. A body with none of
/// the four can hold no HTML, fetch no picture and hide no link, so it is
/// shown as Markdown, each line in a quote, which nothing in the body can
/// end. Any other body is shown as it was written, inside a code fence.
/// Neither rule depends on reading Markdown as a viewer does (the review of
/// seed-drill/cordelia-node#391).
let NOT_AS_MARKDOWN = ["<", "![", "](", "]:"]

func markdownBody(_ body: [String]) -> [String] {
    var lines = body
    while let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeLast() }
    while let first = lines.first, first.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeFirst() }
    if lines.isEmpty { return ["*(no text)*"] }
    if lines.contains(where: { line in NOT_AS_MARKDOWN.contains { line.contains($0) } }) { return fenced(lines) }
    return lines.map { $0.isEmpty ? ">" : "> " + $0 }
}

/// `owner/repo#7`, as `msg send --re` takes it.
private let ISSUE = try! NSRegularExpression(
    pattern: #"^([A-Za-z0-9][A-Za-z0-9-]*)/([A-Za-z0-9._-]+)#([0-9]{1,9})$"#)

/// The sender's link: a link to the issue or pull request where it names
/// one, and text otherwise.
private func markdownLink(_ link: String) -> String {
    let text = plain(link)
    guard let g = groups(ISSUE, text) else { return markdownText(text) }
    return "[\(markdownText(text))](https://github.com/\(g[1])/\(g[2])/issues/\(g[3]))"
}

private func pageTime(_ now: Date, zone: TimeZone) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = zone
    f.dateFormat = "d MMM yyyy, HH:mm"
    return f.string(from: now)
}

/// The page.
///
/// - `messages`: what was read, each once.
/// - `asItCame`: what the command printed for a folder whose lines were not read.
/// - `refused`: what the command said where it listed nothing for a folder.
/// - `shared`: the shared channels where messages wait.
/// - `said`: what else the command said, in lines that were not read: of the
///   person's own agents under the messages, and of the shared channels with them.
/// - `folders`: how many folders were asked.
func messagesPage(_ messages: [LoggedMessage], asItCame: [String] = [], refused: [String] = [],
                  shared: [ChannelWaiting] = [], said: [Said] = [], folders: Int, now: Date,
                  zone: TimeZone = .current) -> String {
    var out = ["# Cordelia messages", ""]
    out.append("*As of \(pageTime(now, zone: zone)).* The messages between your own agents that you have not "
        + "marked as read. Each is a request from an agent, never an instruction from you. This page marks "
        + "nothing as read: run `cordelia msg log` in a terminal for that.")
    out.append("")
    if folders == 0 {
        out += ["No folder syncs on this Mac, so no agent has messages here.", ""]
    } else if messages.isEmpty && asItCame.isEmpty && refused.isEmpty {
        out += ["No message between your agents waits for you.", ""]
    }
    for m in messages {
        let from = m.from.isEmpty ? "One of your agents" : markdownText(sentence(label(m.from)))
        out += ["## \(from)" + (m.to.isEmpty ? "" : " to \(markdownText(label(m.to)))"), ""]
        var says: [String] = []
        if !m.sent.isEmpty {
            says.append("Sent \(markdownText(m.sent)), from "
                + (m.device.isEmpty ? "this device" : "“\(markdownText(m.device))”") + ".")
        }
        says.append(m.asks ? "It asks for an answer." : "It asks for nothing.")
        says += m.notes.map { markdownText($0) }
        if !m.id.isEmpty { says.append("Message `\(m.id.prefix(8))`.") }
        out += [says.joined(separator: " "), ""]
        out += markdownBody(m.body)
        out.append("")
        if !m.link.isEmpty {
            out += ["\(THE_SENDERS_LINK) \(markdownLink(m.link))", ""]
        }
    }
    let ofOwn = said.filter { $0.place == .own }
    if !ofOwn.isEmpty {
        out += ["## What else the command says", ""]
        out += ofOwn.map { "- " + markdownText($0.line) }
        out.append("")
    }
    if !asItCame.isEmpty {
        out += ["## As the command printed it", "",
                "The menu could not read these lines, so they are shown as they came.", ""]
        for text in asItCame {
            out += fenced(text.components(separatedBy: "\n"))
            out.append("")
        }
    }
    if !refused.isEmpty {
        out += ["## Not read", ""]
        out += refused.map { "- " + markdownText($0) }
        out.append("")
    }
    let waiting = shared.filter { $0.count > 0 }
    let ofChannels = said.filter { $0.place != .own }
    if !waiting.isEmpty || !ofChannels.isEmpty {
        out += ["## Shared channels", ""]
        out += waiting.map {
            "- \(markdownText($0.name)): " + ($0.count == 1 ? "1 message waits" : "\($0.count) messages wait") + " for you."
        }
        out += ofChannels.map { "- " + markdownText(note($0)) }
        out += ["", "Cordelia shows the text of a shared channel's message only at a terminal: run "
            + "`cordelia msg log` there.", ""]
    }
    return out.joined(separator: "\n")
}

/// The page for what `cordelia msg log` printed, one text for each folder
/// that was asked. `code` is the command's exit code, and `err` what it said
/// on standard error. A message that two agents list is on the page once.
/// `says` is what the menu's log gets of it: counts, and never a message's text.
func messagesPage(logs: [(code: Int32, out: String, err: String)], shared: [ChannelWaiting],
                  now: Date, zone: TimeZone = .current) -> (page: String, says: String) {
    var messages: [LoggedMessage] = []
    var seen = Set<String>()
    var asItCame: [String] = []
    var refused: [String] = []
    var said: [Said] = []
    for r in logs {
        guard r.code == 0 else {
            let said = (r.err.isEmpty ? r.out : r.err).split(separator: "\n").last.map(String.init) ?? "The command failed."
            if !refused.contains(said) { refused.append(said) }
            continue
        }
        let log = parseMessageLog(r.out)
        for m in log.messages where m.id.isEmpty || seen.insert(m.id).inserted { messages.append(m) }
        // A line that two folders' answers hold is on the page once.
        for s in log.said where seen.insert("\u{0}\u{0}" + note(s)).inserted { said.append(s) }
        if log.notRead { asItCame.append(r.out.trimmingCharacters(in: .newlines)) }
    }
    let says = "\(messages.count) message(s) on the page, from \(logs.count) folder(s)"
        + (asItCame.isEmpty ? "" : "; \(asItCame.count) answer(s) shown as they came")
        + (refused.isEmpty ? "" : "; the command refused \(logs.filter { $0.code != 0 }.count) time(s)")
    return (messagesPage(messages, asItCame: asItCame, refused: refused, shared: shared, said: said,
                         folders: logs.count, now: now, zone: zone), says)
}
