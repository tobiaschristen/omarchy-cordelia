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
private let OWN_STATE = try! NSRegularExpression(
    pattern: #"^Message ([0-9a-f]{8,32}) from this device (waits to be sent|did not go to a relay|may not have reached every relay|is from before the last change of your devices)"#)
private let OWN_STATES: [String: Delivery] = [
    "waits to be sent": .waiting, "did not go to a relay": .noRoom,
    "may not have reached every relay": .notEveryRelay,
    "is from before the last change of your devices": .notEveryDevice,
]
private let THE_SENDERS_LINK = "Link, as the sender wrote it:"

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
func parseMessageLog(_ text: String) -> MessageLog {
    var log = MessageLog()
    var head: LoggedMessage? = nil
    var open: LoggedMessage? = nil
    var marker = ""
    var listed = false
    var channel = ""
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
        if line.hasPrefix("Messages of ") { listed = true }
        if let g = groups(OWN_STATE, line), let state = OWN_STATES[g[2]] {
            log.delivery[String(g[1].prefix(8))] = state
            continue
        }
        if let g = groups(OWN, line) {
            head = LoggedMessage(id: g[1], from: g[2], device: unquoted(g[3]), to: g[4], sent: g[5],
                                 asks: g[6].hasPrefix("It asks for an answer"), readBy: readBy(g[6]))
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
            continue
        }
        // Between a message's line and its frame the command may say more of it.
        if head != nil {
            if line.trimmingCharacters(in: .whitespaces).isEmpty { head = nil } else { head?.notes.append(line) }
        }
    }
    // A frame that was cut off: what came of it is still shown.
    if let message = open { log.messages.append(message) }
    log.notRead = listed && log.messages.isEmpty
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
/// - `folders`: how many folders were asked.
func messagesPage(_ messages: [LoggedMessage], asItCame: [String] = [], refused: [String] = [],
                  shared: [ChannelWaiting] = [], folders: Int, now: Date, zone: TimeZone = .current) -> String {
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
    if !waiting.isEmpty {
        out += ["## Shared channels", ""]
        out += waiting.map {
            "- \(markdownText($0.name)): " + ($0.count == 1 ? "1 message waits" : "\($0.count) messages wait") + " for you."
        }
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
    for r in logs {
        guard r.code == 0 else {
            let said = (r.err.isEmpty ? r.out : r.err).split(separator: "\n").last.map(String.init) ?? "The command failed."
            if !refused.contains(said) { refused.append(said) }
            continue
        }
        let log = parseMessageLog(r.out)
        for m in log.messages where m.id.isEmpty || seen.insert(m.id).inserted { messages.append(m) }
        if log.notRead { asItCame.append(r.out.trimmingCharacters(in: .newlines)) }
    }
    let says = "\(messages.count) message(s) on the page, from \(logs.count) folder(s)"
        + (asItCame.isEmpty ? "" : "; \(asItCame.count) answer(s) shown as they came")
        + (refused.isEmpty ? "" : "; the command refused \(logs.filter { $0.code != 0 }.count) time(s)")
    return (messagesPage(messages, asItCame: asItCame, refused: refused, shared: shared,
                         folders: logs.count, now: now, zone: zone), says)
}
