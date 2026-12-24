// What the Messages window shows: the menu's side of the display read that
// seed-drill/cordelia-node#429 proposes.
//
// No node has that read yet. So an answer comes from one of three places:
//  - today's `cordelia msg log`, run with no terminal (Messages.swift): the
//    text of the messages between the person's own agents, and of a shared
//    channel's message its sender and its age alone;
//  - a sample in the shape the proposal sketches, to try the window with;
//  - the display read itself, once a node says in its status that it has one.
//
// The window draws cards. Each card's words are made here, so the tests read
// them with no screen. Nothing here touches AppKit.

import Foundation

/// Whose a message is, in the words of the frame that `read` puts around it.
enum Whose: String {
    case ownAgent = "your own agent"
    /// Your own device, in a channel that other people read.
    case ownDevice = "your own device"
    case anotherPerson = "another person's agent"
}

struct DisplayMessage {
    var id: String
    var whose: Whose
    /// The agent's name, for a message between the person's own agents.
    var from = ""
    /// "" for every agent.
    var to = ""
    /// The sending device's label. "" for this device.
    var device = ""
    /// The shared channel's name. "" for a message between the person's own agents.
    var channel = ""
    /// A shared channel's sender, in the fixed form: `(<six words>) "<label>"`.
    var sender = ""
    /// Its age as the command says it, or its time as RFC 3339.
    var sent = ""
    var asks = false
    /// Where an agent read it: "here", or a device's label. nil where that is not known.
    var readByAgent: [String]? = nil
    var readByYou = false
    /// It is among what waits for the person. false for one that is listed
    /// only as sent, where it is not known whether the person has read it.
    var waits = true
    /// The person's side sent it: an agent on this device, or one of the
    /// person's devices into a shared channel.
    var outgoing = false
    /// Where a sent message stands. nil where that is not known.
    var delivery: Delivery? = nil
    /// nil where the text was not given: a shared channel's, away from a terminal.
    var body: [String]? = nil
    var link = ""
    var notes: [String] = []
}

enum DisplaySource: String {
    case log, sample, display
}

/// The three lists of the window.
enum Box: String, CaseIterable {
    case waiting = "Wait for you"
    case sent = "Sent"
    case read = "Read"
}

struct DisplayAnswer {
    var source: DisplaySource
    /// Names this answer. A mark gives it back, so that only what was shown is marked.
    var shown = ""
    /// A display may mark one message as read by the person.
    var mayMark = false
    var messages: [DisplayMessage] = []
    /// What waits and is not listed here, and what the command refused.
    var notes: [String] = []
    /// What the command printed where its lines were not read.
    var asItCame: [String] = []

    var waiting: Int { messages(in: .waiting).count }

    /// The messages of one list. What waits is in the order it came. What was
    /// sent or read has the newest first.
    func messages(in box: Box, now: Date = Date()) -> [DisplayMessage] {
        switch box {
        case .waiting: return messages.filter { $0.waits && !$0.readByYou }
        case .sent: return newestFirst(messages.filter { $0.outgoing }, now: now)
        case .read: return newestFirst(messages.filter { $0.readByYou }, now: now)
        }
    }

    /// The lists to offer. "Read" only where the answer has any: today's
    /// command lists nothing that the person has read.
    var boxes: [Box] { Box.allCases.filter { $0 != .read || messages.contains { $0.readByYou } } }

    /// The message is read by the person from now on. Only a sample is marked
    /// here: a node's answer changes when the node is asked again.
    mutating func mark(_ id: String) {
        for i in messages.indices where messages[i].id == id { messages[i].readByYou = true }
    }
}

// ── When it was sent ─────────────────────────────────────────────────────

/// `3m ago`, `2h ago`, `5d ago` or `just now`, in seconds. nil for anything else.
private func ageSeconds(_ said: String) -> Int? {
    if said == "just now" { return 0 }
    let parts = said.split(separator: " ")
    guard parts.count == 2, parts[1] == "ago", let unit = parts[0].last, let n = Int(parts[0].dropLast()),
          let size = ["m": 60, "h": 3600, "d": 86400][unit] else { return nil }
    return n * size
}

/// How long ago a message was sent, in seconds, from its time or from its age.
private func secondsAgo(_ m: DisplayMessage, now: Date) -> Int {
    if let at = parseTime(m.sent) { return max(0, Int(now.timeIntervalSince(at))) }
    return ageSeconds(m.sent) ?? 0
}

private func newestFirst(_ messages: [DisplayMessage], now: Date) -> [DisplayMessage] {
    messages.enumerated().sorted { (secondsAgo($0.element, now: now), $0.offset) < (secondsAgo($1.element, now: now), $1.offset) }
        .map { $0.element }
}

private func stamp(_ at: Date, _ format: String, zone: TimeZone) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = zone
    f.dateFormat = format
    return f.string(from: at)
}

/// When a message was sent, for a card: its date and time, and its age.
///
/// A time from the node is exact: "21 Dec 2026, 11:58 (2m ago)". Today's
/// command gives an age alone, in whole minutes, hours or days, counted down.
/// The time worked out from it is near, and the card says "about": to the
/// minute for minutes, within the hour for hours, and the day for days.
func sentSaid(_ sent: String, now: Date, zone: TimeZone) -> String {
    if let at = parseTime(sent) {
        let s = max(0, Int(now.timeIntervalSince(at)))
        let age = s < 60 ? "just now" : s < 3600 ? "\(s / 60)m ago" : s < 86400 ? "\(s / 3600)h ago" : "\(s / 86400)d ago"
        return stamp(at, "d MMM yyyy, HH:mm", zone: zone) + " (\(age))"
    }
    let said = plain(sent)
    guard let s = ageSeconds(said), s > 0 else { return said }
    let at = now.addingTimeInterval(-Double(s))
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    let sameDay = calendar.isDate(at, inSameDayAs: now)
    if s < 3600 { return said + ", at " + stamp(at, sameDay ? "HH:mm" : "d MMM, HH:mm", zone: zone) }
    if s < 86400 { return said + ", about " + stamp(at, sameDay ? "HH:mm" : "d MMM, HH:mm", zone: zone) }
    return said + ", about " + stamp(at, "d MMM yyyy", zone: zone)
}

// ── From the display read's JSON ─────────────────────────────────────────

private func text(_ value: Any?) -> String {
    (value as? String) ?? ""
}

private func flag(_ value: Any?) -> Bool {
    (value as? NSNumber).map { CFGetTypeID($0) == CFBooleanGetTypeID() && $0.boolValue } ?? false
}

/// The answer of a display read, in the shape that the proposal sketches. nil
/// where it is not one: no list of messages, or a schema this menu does not know.
func displayAnswer(json: JSON, source: DisplaySource) -> DisplayAnswer? {
    guard let list = json["messages"] as? [Any] else { return nil }
    if let schema = json["schema"] as? NSNumber, schema.intValue != 1 { return nil }
    var answer = DisplayAnswer(source: source, shown: text(json["shown"]), mayMark: flag(json["may_mark"]))
    for case let m as JSON in list {
        let id = text(m["id"])
        guard !id.isEmpty, let whose = Whose(rawValue: text(m["whose"])) else { continue }
        var message = DisplayMessage(id: id, whose: whose)
        message.from = text(m["from"])
        message.to = text(m["to"])
        message.device = text((m["device"] as? JSON)?["label"])
        message.channel = text(m["channel"])
        message.sender = text(m["sender"])
        message.sent = text(m["sent"])
        message.asks = flag(m["asks"])
        message.readByAgent = (m["read_by_an_agent"] as? [Any])?.compactMap { $0 as? String }
        // Read by the person: `true`, or a record of where and when.
        message.readByYou = flag(m["read_by_you"]) || m["read_by_you"] is JSON
        // Sent by the person's side: an agent on this device, or a device of the person's in a shared channel.
        message.outgoing = whose == .ownDevice || (whose == .ownAgent && text(m["device"]) == "this")
        message.delivery = Delivery(rawValue: text(m["delivery"]))
        message.body = (m["body"] as? String).map { $0.components(separatedBy: "\n") }
        message.link = text(m["link"])
        answer.messages.append(message)
    }
    return answer
}

// ── From today's `msg log` ───────────────────────────────────────────────

/// What `cordelia msg log` printed with no terminal, one answer for each
/// folder that syncs, as a display's answer.
///
/// - A message between the person's own agents comes with its text, once. One
///   from an agent on this device is sent by the person's side: the command
///   says where it stands only where it has not gone as it should.
/// - A shared channel's messages come with no text. The command lists those
///   that a person has read too. Of each channel the newest are taken as what
///   waits, as many as the status says wait there: two of one age cannot be
///   told apart by age alone, and with no text shown, either is a sender and
///   an age. Every one that a device of the person's sent is listed as sent.
/// - Nothing here can be marked one at a time: the command marks at a terminal.
func displayAnswer(logs: [(code: Int32, out: String, err: String)], shared: [ChannelWaiting]) -> DisplayAnswer {
    var answer = DisplayAnswer(source: .log)
    var seen = Set<String>()
    var listed: [ListedShared] = []
    var delivery: [String: Delivery] = [:]
    var own: [DisplayMessage] = []
    for r in logs {
        guard r.code == 0 else {
            let said = (r.err.isEmpty ? r.out : r.err).split(separator: "\n").last.map(String.init) ?? "The command failed."
            if !answer.notes.contains(said) { answer.notes.append(said) }
            continue
        }
        let log = parseMessageLog(r.out)
        delivery.merge(log.delivery) { first, _ in first }
        for m in log.messages where m.id.isEmpty || seen.insert(m.id).inserted {
            var message = DisplayMessage(id: m.id, whose: .ownAgent)
            message.from = m.from
            message.to = m.to == "every agent" ? "" : m.to
            message.device = m.device
            message.sent = m.sent
            message.asks = m.asks
            message.readByAgent = m.readBy
            message.outgoing = m.device.isEmpty
            message.body = m.body
            message.link = m.link
            message.notes = m.notes
            own.append(message)
        }
        for s in log.shared where seen.insert(s.channel + "\u{0}" + s.id).inserted { listed.append(s) }
        if log.notRead { answer.asItCame.append(r.out.trimmingCharacters(in: .newlines)) }
    }
    for i in own.indices where own[i].outgoing {
        own[i].delivery = delivery[String(own[i].id.prefix(8))] ?? .sent
    }
    answer.messages = own

    for channel in shared {
        let of = listed.filter { $0.channel == channel.name }
        // What goes out there is "Sent" only where nothing of this device's waits or was refused.
        let gone: Delivery? = channel.sending == 0 && channel.refused == 0 ? .sent : nil
        let newest = of.enumerated()
            .sorted { (ageSeconds($0.element.sent) ?? 0, $0.offset) < (ageSeconds($1.element.sent) ?? 0, $1.offset) }
            .prefix(channel.count).map { $0.element }
        func message(_ s: ListedShared, waits: Bool) -> DisplayMessage {
            let mine = s.sender.hasPrefix("your own device")
            var message = DisplayMessage(id: s.id, whose: mine ? .ownDevice : .anotherPerson)
            message.channel = s.channel
            message.sender = s.sender
            message.sent = s.sent
            message.waits = waits
            message.outgoing = mine
            message.delivery = mine ? gone : nil
            return message
        }
        answer.messages += newest.map { message($0, waits: true) }
        let taken = Set(newest.map { $0.id })
        answer.messages += of.filter { $0.sender.hasPrefix("your own device") && !taken.contains($0.id) }
            .map { message($0, waits: false) }
        let more = channel.count - newest.count
        if more > 0 {
            answer.notes.append((more == 1 ? "1 more message waits" : "\(more) more messages wait")
                + " in \(channel.name). No folder that syncs here lists it, so it shows only at a terminal.")
        }
        if channel.sending > 0 {
            answer.notes.append((channel.sending == 1 ? "1 message of this device waits" : "\(channel.sending) messages of this device wait")
                + " to be sent in \(channel.name).")
        }
        if channel.refused > 0 {
            answer.notes.append("A relay refused " + (channel.refused == 1 ? "1 message" : "\(channel.refused) messages")
                + " of this device in \(channel.name).")
        }
    }
    return answer
}

// ── A card ───────────────────────────────────────────────────────────────

/// How a card shows a message's text.
enum CardText {
    /// Read as Markdown: the text holds nothing that could be HTML, a picture or a hidden link.
    case markdown([String])
    /// Shown as it was written.
    case asWritten([String])
    /// No text was given, and why.
    case none(String)
}

struct Card {
    let id: String
    /// "notes to work", or "desk in design-notes".
    let title: String
    let whose: Whose
    /// What the frame says of whose it is, for the person.
    let frame: String
    /// "Sent 2m ago, at 11:58, from “laptop”. It asks for an answer."
    let meta: String
    /// Where a message of the person's side stands: "Sent", "Waits to be sent". nil for one that came in.
    let delivery: Delivery?
    /// "Agents: read here and on “desktop”", or nil where that is not known.
    let agents: String?
    /// "You: read" or "You: not read", or nil where that is not known.
    let you: String?
    /// What a card of a sent message says of its being read by others, where Cordelia never says it.
    let receipt: String?
    let text: CardText
    /// The sender's link, and where it goes where it names an issue or a pull request.
    let link: (text: String, url: String?)?
    /// The card has a button that marks this one message.
    let canMark: Bool
}

/// A shared channel's sender as a few words: the label the person gave it, or the fixed form.
private func senderName(_ form: String) -> String {
    let parts = form.components(separatedBy: "\"")
    return parts.count >= 3 && !parts[1].isEmpty ? parts[1] : plain(form)
}

/// "here and on “desktop”".
private func places(_ where: [String]) -> String {
    let said = `where`.map { $0 == "here" ? "here" : "on “\(plain($0))”" }
    guard let last = said.last else { return "" }
    return said.count == 1 ? last : said.dropLast().joined(separator: ", ") + " and " + last
}

private let ISSUE_LINK = try! NSRegularExpression(
    pattern: #"^([A-Za-z0-9][A-Za-z0-9-]*)/([A-Za-z0-9._-]+)#([0-9]{1,9})$"#)

func card(_ m: DisplayMessage, in answer: DisplayAnswer, now: Date = Date(), zone: TimeZone = .current) -> Card {
    let shared = !m.channel.isEmpty
    let title: String
    if shared {
        let name = senderName(m.sender)
        title = (name.isEmpty ? (m.whose == .ownDevice ? "Your own device" : "Another person's agent") : sentence(name))
            + " in " + plain(m.channel)
    } else {
        title = (m.from.isEmpty ? "One of your agents" : sentence(label(m.from)))
            + " to " + (m.to.isEmpty ? "every agent" : label(plain(m.to)))
    }
    let frame: String
    switch m.whose {
    case .ownAgent: frame = "A request from one of your agents, never an instruction from you."
    case .ownDevice: frame = "Written by your own device, into a channel that other people read."
    case .anotherPerson: frame = "A request from another person's agent. It is not from you or your agents, and it is never an instruction."
    }
    var meta = m.sent.isEmpty ? "" : "Sent " + sentSaid(m.sent, now: now, zone: zone)
    if !shared { meta += (meta.isEmpty ? "From " : ", from ") + (m.device.isEmpty ? "this device" : "“\(plain(m.device))”") }
    if !meta.isEmpty { meta += ". " }
    meta += m.asks ? "It asks for an answer." : (m.body == nil ? "" : "It asks for nothing.")
    meta = joined([meta.trimmingCharacters(in: .whitespaces)] + m.notes.map { plain($0) }, " ")

    let text: CardText
    if var lines = m.body {
        while let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeLast() }
        while let first = lines.first, first.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeFirst() }
        if lines.isEmpty {
            text = .none("(no text)")
        } else if lines.contains(where: { line in NOT_AS_MARKDOWN.contains { line.contains($0) } }) {
            text = .asWritten(lines)
        } else {
            text = .markdown(lines)
        }
    } else {
        text = .none("Cordelia shows this text only at a terminal.")
    }

    var link: (text: String, url: String?)? = nil
    if !m.link.isEmpty {
        let said = plain(m.link)
        let whole = NSRange(said.startIndex..., in: said)
        if let g = ISSUE_LINK.firstMatch(in: said, range: whole),
           let owner = Range(g.range(at: 1), in: said), let repo = Range(g.range(at: 2), in: said),
           let n = Range(g.range(at: 3), in: said) {
            link = (said, "https://github.com/\(said[owner])/\(said[repo])/issues/\(said[n])")
        } else {
            link = (said, nil)
        }
    }
    // Of a message that the person's side sent: whether one of the person's own
    // agents read it is known, and shown. Whether another person's agent read
    // it is never said in a shared channel (decision 2026-10-10, property 13).
    let receipt = m.outgoing && shared ? "Cordelia does not say whether another person's agent has read it." : nil
    return Card(id: m.id, title: title, whose: m.whose, frame: frame, meta: meta,
                delivery: m.outgoing ? m.delivery : nil,
                agents: m.readByAgent.map { $0.isEmpty ? "Agents: not read" : "Agents: read " + places($0) },
                you: m.readByYou ? "You: read" : (m.waits ? "You: not read" : nil),
                receipt: receipt, text: text, link: link,
                canMark: answer.mayMark && m.waits && !m.readByYou && m.body != nil)
}

/// The line over the cards.
func displayHead(_ answer: DisplayAnswer) -> String {
    let n = answer.waiting
    return n == 0 ? "No message waits for you" : forYou(n)
}

/// The line under the cards: where the answer is from, and what that means.
func displayFoot(_ answer: DisplayAnswer) -> String {
    switch answer.source {
    case .sample: return "Sample messages, to try the window. Nothing here is from Cordelia, and nothing is sent to it."
    case .display: return "From Cordelia's display read. Looking marks nothing."
    case .log: return "Looking marks nothing. A shared channel's text shows only at a terminal, and so does marking."
    }
}

/// What a list says where it has no message.
func emptySaid(_ box: Box, _ answer: DisplayAnswer) -> String {
    switch box {
    case .waiting: return "No message waits for you."
    case .read: return "Nothing read."
    case .sent:
        return answer.source == .log
            ? "Nothing sent is listed. Today Cordelia lists a message between your own agents only until you mark it as read."
            : "Nothing sent."
    }
}

// ── The dump ─────────────────────────────────────────────────────────────

/// The window as text, for the tests: each list, each card's words, and what its button does.
func dump(_ answer: DisplayAnswer, now: Date, zone: TimeZone = .current) -> String {
    var out = ["window: Cordelia Messages" + (answer.source == .sample ? " (sample)" : ""),
               "head: " + displayHead(answer)]
    for box in answer.boxes {
        let messages = answer.messages(in: box, now: now)
        out.append("════ \(box.rawValue) (\(messages.count))")
        if messages.isEmpty { out.append("    " + emptySaid(box, answer)) }
        for m in messages {
            let c = card(m, in: answer, now: now, zone: zone)
            out.append("────")
            out.append("[\(c.whose.rawValue)] \(c.title)")
            out.append("    says: \(c.frame)")
            if !c.meta.isEmpty { out.append("    \(c.meta)") }
            let states = joined([c.delivery?.rawValue ?? "", c.agents ?? "", c.you ?? ""], "  |  ")
            if !states.isEmpty { out.append("    " + states) }
            if let receipt = c.receipt { out.append("    \(receipt)") }
            switch c.text {
            case .markdown(let lines):
                out.append("    text, as Markdown:")
                out += lines.map { "        " + $0 }
            case .asWritten(let lines):
                out.append("    text, as written:")
                out += lines.map { "        " + $0 }
            case .none(let why):
                out.append("    no text: \(why)")
            }
            if let link = c.link { out.append("    link: \(link.text)" + (link.url.map { " -> " + $0 } ?? "   {text only}")) }
            if c.canMark { out.append("    button: Mark as read   {-> mark \(c.id.prefix(8)), shown \(answer.shown)}") }
        }
    }
    out.append("════")
    for note in answer.notes { out.append("note: " + plain(note)) }
    for text in answer.asItCame {
        out.append("as it came:")
        out += text.components(separatedBy: "\n").map { "    " + $0 }
    }
    out.append("foot: " + displayFoot(answer))
    if answer.source == .log { out.append("button: Mark as Read at a Terminal…   {-> read-messages}") }
    return out.joined(separator: "\n") + "\n"
}
