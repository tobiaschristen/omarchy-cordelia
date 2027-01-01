// What the Messages window shows. An answer comes from one of two places:
//  - `cordelia msg log`, run with no terminal (Messages.swift): the text of
//    the messages between the person's own agents, and of a shared channel's
//    message its sender and its age alone;
//  - a sample (Sample.swift), to look at the design with: a made-up answer
//    of that command, which goes the same way.
//
// So the window shows what a node gives today. A shared channel's text, what
// the person has read and a mark for one message wait for
// seed-drill/cordelia-node#429.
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
    /// The name that the repository's list has for the sender, where the person gave it none. ""
    /// where the list has none either.
    var listedAs = ""
    /// Its age as the command says it.
    var sent = ""
    var asks = false
    /// Where an agent read it: "here", or a device's label. nil where that is not known.
    var readByAgent: [String]? = nil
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
    /// When it was sent, where Cordelia's display said it. nil where only its age is known.
    var at: Date? = nil
    /// Its text is from Cordelia's display. Such a text is drawn as plain text, as it came, and
    /// never as Markdown (cordelia-node, decision 2026-12-26 (a display), rule 2).
    var plainText = false
    /// The value that marks it as read by the person, where Cordelia's display gave one.
    var mark: String? = nil
    /// Why it has no text, where that is not the usual reason.
    var noText: String? = nil
    /// Cordelia says that the person has read it.
    var readByYou = false
}

enum DisplaySource: String {
    case log, sample
}

/// The lists of the window. The third, of what the person has read, is there
/// only with Cordelia's display on: the log lists nothing that the person has
/// read, and the display's read does, where it is asked for (`boxes`).
enum Box: String, CaseIterable {
    case waiting = "Wait for you"
    case sent = "Sent"
    case read = "Read"
}

/// The lists that an answer has.
func boxes(_ answer: DisplayAnswer) -> [Box] {
    answer.source == .log && answer.displayOn ? [.waiting, .sent, .read] : [.waiting, .sent]
}

struct DisplayAnswer {
    var source: DisplaySource
    /// Cordelia's display is on, and its read came: shared channels have their text, and a card
    /// can mark its message (DisplayRead.swift).
    var displayOn = false
    var messages: [DisplayMessage] = []
    /// What the person has read and this device still holds, as Cordelia's display gives it.
    /// nil until the window asked for it: it asks when the person opens that list.
    var read: [DisplayMessage]? = nil
    /// What waits and is not listed here, and what the command refused.
    var notes: [String] = []
    /// What the command printed where its lines were not read.
    var asItCame: [String] = []
    /// What the command says of what this device sent, as it came: how many of its messages no
    /// agent is known to have read. The list of what was sent shows it.
    var sentSaid: [String] = []

    var waiting: Int { messages(in: .waiting).count }

    /// The messages of one list. What waits is in the order it came. What was
    /// sent has the newest first.
    func messages(in box: Box) -> [DisplayMessage] {
        switch box {
        case .waiting: return messages.filter { $0.waits }
        case .sent: return newestFirst(messages.filter { $0.outgoing })
        case .read: return newestFirst(read ?? [])
        }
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

private func newestFirst(_ messages: [DisplayMessage]) -> [DisplayMessage] {
    messages.enumerated().sorted { (ageSeconds($0.element.sent) ?? 0, $0.offset) < (ageSeconds($1.element.sent) ?? 0, $1.offset) }
        .map { $0.element }
}

private func stamp(_ at: Date, _ format: String, zone: TimeZone) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = zone
    f.dateFormat = format
    return f.string(from: at)
}

/// When a message was sent, for a card: its age, and the time that makes.
///
/// The command gives an age alone, in whole minutes, hours or days, counted
/// down. The time worked out from it is near, and the card says "about": to
/// the minute for minutes, within the hour for hours, and the day for days.
///
/// Where Cordelia's display said when it was sent, the card has that time, and no "about".
func sentSaid(_ sent: String, at known: Date? = nil, now: Date, zone: TimeZone) -> String {
    let said = plain(sent)
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    if let known = known {
        return said + ", at " + stamp(known, calendar.isDate(known, inSameDayAs: now) ? "HH:mm" : "d MMM yyyy, HH:mm", zone: zone)
    }
    guard let s = ageSeconds(said), s > 0 else { return said }
    let at = now.addingTimeInterval(-Double(s))
    let sameDay = calendar.isDate(at, inSameDayAs: now)
    if s < 3600 { return said + ", at " + stamp(at, sameDay ? "HH:mm" : "d MMM, HH:mm", zone: zone) }
    if s < 86400 { return said + ", about " + stamp(at, sameDay ? "HH:mm" : "d MMM, HH:mm", zone: zone) }
    return said + ", about " + stamp(at, "d MMM yyyy", zone: zone)
}

// ── From `msg log` ───────────────────────────────────────────────────────

/// What `cordelia msg log` printed with no terminal, one answer for each
/// folder that syncs, as the window's answer.
///
/// - A message between the person's own agents comes with its text, once. One
///   from an agent on this device is sent by the person's side: the command
///   says where it stands only where it has not gone as it should.
/// - A shared channel's messages come with no text. The command lists those
///   that a person has read too. Of each channel the newest are taken as what
///   waits, as many as the status says wait there: two of one age cannot be
///   told apart by age alone, and with no text shown, either is a sender and
///   an age. Every one that a device of the person's sent is listed as sent.
/// - What the command says beside the messages, in a line this menu does not
///   know, is a note with the line as it came: of the person's own agents
///   first, as the command has them, and then of the shared channels.
/// - Nothing here can be marked one at a time: the command marks at a terminal.
func displayAnswer(logs: [(code: Int32, out: String, err: String)], shared: [ChannelWaiting],
                   display: DisplayRead? = nil) -> DisplayAnswer {
    var answer = DisplayAnswer(source: .log)
    var seen = Set<String>()
    var listed: [ListedShared] = []
    var delivery: [String: Delivery] = [:]
    var own: [DisplayMessage] = []
    var said: [Said] = []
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
        // A line that two folders' answers hold is one note.
        for s in log.said where seen.insert("\u{0}\u{0}" + note(s)).inserted { said.append(s) }
        if log.notRead { answer.asItCame.append(r.out.trimmingCharacters(in: .newlines)) }
    }
    for i in own.indices where own[i].outgoing {
        own[i].delivery = delivery[String(own[i].id.prefix(8))] ?? .sent
    }
    // With Cordelia's display on, a message between the person's own agents has the value that marks it.
    if let marks = display?.ownMarks {
        for i in own.indices { own[i].mark = marks[own[i].id] }
    }
    answer.messages = own
    answer.notes += said.filter { $0.place == .own && !$0.ofSent }.map { note($0) }
    answer.sentSaid = said.filter { $0.place == .own && $0.ofSent }.map { note($0) }
    answer.displayOn = display != nil && display?.tooNew != true
    if display?.tooNew == true {
        answer.notes.append("This menu is too old for the text of your messages as this Cordelia gives it. A newer menu shows it.")
    }

    for channel in shared {
        let of = listed.filter { $0.channel == channel.name }
        // What goes out there is "Sent" only where nothing of this device's waits or was refused.
        let gone: Delivery? = channel.sending == 0 && channel.refused == 0 ? .sent : nil
        // With Cordelia's display on, the read has the channel's messages that no person has read
        // here, each with its text. They are what waits, and not the newest by age.
        if answer.displayOn, let shown = display?.channels.first(where: { $0.name == channel.name }) {
            var unread = Set<String>()
            for m in shown.messages where unread.insert(m.id).inserted {
                var message = DisplayMessage(id: m.id, whose: m.kind == "other" ? .anotherPerson : .ownDevice)
                message.channel = channel.name
                message.sender = m.sender
                if let unnamed = unnamedSender(m.sender) {
                    message.listedAs = !unnamed.listed.isEmpty ? unnamed.listed
                        : (!m.listLabel.isEmpty ? m.listLabel : channel.listed[unnamed.words] ?? "")
                }
                message.sent = agoSaid(m.agoSecs)
                message.at = m.at
                message.asks = m.asks
                // The status never counts what this device sent as waiting for its own person.
                message.waits = m.kind != "this"
                message.outgoing = m.kind != "other"
                message.delivery = message.outgoing ? gone : nil
                message.body = m.body.components(separatedBy: "\n")
                message.plainText = true
                message.link = m.link
                message.mark = m.mark
                answer.messages.append(message)
            }
            // What the command lists and the read does not, the person has read. Of that, what
            // the person's own side sent stays in the list of what was sent, with no text.
            for s in of where isOwnDevice(s.sender) && !unread.contains(s.id) {
                var message = DisplayMessage(id: s.id, whose: .ownDevice)
                message.channel = s.channel
                message.sender = s.sender
                message.sent = s.sent
                message.waits = false
                message.outgoing = true
                message.delivery = gone
                message.noText = "You have read this one, and this window has no text for it."
                answer.messages.append(message)
            }
            if channel.sending > 0 {
                answer.notes.append((channel.sending == 1 ? "1 message of this device waits" : "\(channel.sending) messages of this device wait")
                    + " to be sent in \(channel.name).")
            }
            if channel.refused > 0 {
                answer.notes.append("A relay refused " + (channel.refused == 1 ? "1 message" : "\(channel.refused) messages")
                    + " of this device in \(channel.name).")
            }
            continue
        }
        // The status never counts what this device sent as waiting for its own person, so none of
        // that takes a place among those that wait. Another device of the person's is counted.
        let newest = of.filter { $0.sender != "this device" }.enumerated()
            .sorted { (ageSeconds($0.element.sent) ?? 0, $0.offset) < (ageSeconds($1.element.sent) ?? 0, $1.offset) }
            .prefix(channel.count).map { $0.element }
        func message(_ s: ListedShared, waits: Bool) -> DisplayMessage {
            let mine = isOwnDevice(s.sender)
            var message = DisplayMessage(id: s.id, whose: mine ? .ownDevice : .anotherPerson)
            message.channel = s.channel
            message.sender = s.sender
            if let unnamed = unnamedSender(s.sender) {
                message.listedAs = unnamed.listed.isEmpty ? channel.listed[unnamed.words] ?? "" : unnamed.listed
            }
            message.sent = s.sent
            message.waits = waits
            message.outgoing = mine
            message.delivery = mine ? gone : nil
            return message
        }
        answer.messages += newest.map { message($0, waits: true) }
        let taken = Set(newest.map { $0.id })
        answer.messages += of.filter { isOwnDevice($0.sender) && !taken.contains($0.id) }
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
    answer.notes += said.filter { $0.place != .own }.map { note($0) }
    return answer
}

/// What the person has read, from the display's read of that (`cordelia msg log --read
/// --json`): what came in, between the person's own agents and in the shared channels. What
/// this device itself sent is left out: the list of what was sent has that.
func readMessages(_ read: DisplayRead, shared: [ChannelWaiting]) -> [DisplayMessage] {
    var out: [DisplayMessage] = []
    for m in read.own where !m.device.isEmpty {
        var message = DisplayMessage(id: m.id, whose: .ownAgent)
        message.from = m.from
        message.to = m.to
        message.device = m.device
        message.sent = agoSaid(m.agoSecs)
        message.at = m.at
        message.asks = m.asks
        message.readByAgent = m.body == nil ? nil : m.readBy
        message.waits = false
        message.body = m.body.map { $0.components(separatedBy: "\n") }
        message.plainText = true
        message.link = m.link
        message.readByYou = true
        message.noText = "Cordelia's display has no text for this one. A person can see it at a terminal, with cordelia msg log --read."
        out.append(message)
    }
    for channel in read.channels {
        let listed = shared.first { $0.name == channel.name }?.listed ?? [:]
        for m in channel.messages where m.kind != "this" {
            var message = DisplayMessage(id: m.id, whose: m.kind == "other" ? .anotherPerson : .ownDevice)
            message.channel = channel.name
            message.sender = m.sender
            if let unnamed = unnamedSender(m.sender) {
                message.listedAs = !unnamed.listed.isEmpty ? unnamed.listed
                    : (!m.listLabel.isEmpty ? m.listLabel : listed[unnamed.words] ?? "")
            }
            message.sent = agoSaid(m.agoSecs)
            message.at = m.at
            message.asks = m.asks
            message.waits = false
            message.body = m.body.components(separatedBy: "\n")
            message.plainText = true
            message.link = m.link
            message.readByYou = true
            out.append(message)
        }
    }
    return out
}

/// A shared channel's sender is a device of the person's: this one, or another
/// of theirs, in the node's fixed form.
func isOwnDevice(_ sender: String) -> Bool {
    sender == "this device" || sender.hasPrefix("your own device")
}

private let UNNAMED = try! NSRegularExpression(
    pattern: #"^\(([a-z ]+)\) with no name from you(?:, "((?:[^"\\]|\\.)*)" in the repository's list)?$"#)

/// The sender's six words, where the person gave that device no name, and the name that the
/// form itself has from the repository's list: today only a reset says one
/// (seed-drill/cordelia-node#461). nil for any other sender.
func unnamedSender(_ form: String) -> (words: String, listed: String)? {
    guard let g = UNNAMED.firstMatch(in: form, range: NSRange(form.startIndex..., in: form)),
          let words = Range(g.range(at: 1), in: form) else { return nil }
    let listed = Range(g.range(at: 2), in: form).map { String(form[$0]) } ?? ""
    return (String(form[words]), plain(listed))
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
    /// Plain text, as it came from Cordelia's display: nothing in it is read as Markdown.
    case plain([String])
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
    /// "You: not read" for one that waits: the command lists only what the person
    /// has not read. nil for one that is listed only as sent, where that is not known.
    let you: String?
    /// What a card of a sent message says of its being read by others, where Cordelia never says it.
    let receipt: String?
    let text: CardText
    /// The sender's link, and where it goes where it names an issue or a pull request.
    let link: (text: String, url: String?)?
    /// The value that the card's button marks the message with. nil for a card with no button:
    /// only a message that waits, and that is shown with its text, has one, as the log marks
    /// only what it printed with its text.
    let mark: String?
    /// How a reply to this message goes out. nil where the card has no Reply button.
    let reply: Reply?
}

// ── A reply ──────────────────────────────────────────────────────────────

/// The most that a message may be, in bytes: the command's limit.
let MESSAGE_MOST_BYTES = 512

/// How a reply to a message goes out, through `cordelia msg send`. The
/// command sends it as the agent of a folder that syncs: in Cordelia it is
/// agents that write messages, and this one has the person's words.
struct Reply: Equatable {
    /// The whole ID of the message it is written to.
    var id: String
    /// The shared channel it goes into. "" for a message between the person's own agents.
    var channel = ""
    /// The agent that sent the message, for one between the person's own agents.
    var from = ""
    /// The agent that the message was sent to. "" for every agent, and for a shared channel's.
    var to = ""
    /// The message asks for an answer, so the reply goes as its answer
    /// (`--reply`). To one that asks for nothing Cordelia takes no answer,
    /// so the reply goes as a new message, to the same place.
    var answers = false
}

/// What `cordelia msg send` is given for a reply, sent as the agent of `folder`.
func sendArguments(_ reply: Reply, folder: String, asks: Bool, link: String) -> [String] {
    var args = ["msg", "send", "--folder", folder]
    if !reply.channel.isEmpty {
        args += ["--channel", reply.channel]
        if reply.answers { args += ["--reply", reply.id] }
    } else if reply.answers {
        args += ["--reply", reply.id]
    } else {
        args += ["--to", reply.from]
    }
    if asks { args.append("--ask") }
    if !link.isEmpty { args += ["--re", link] }
    return args
}

/// The folders on this device whose agent may send a reply: for a shared
/// channel, those that subscribe to it; for a message between the person's
/// own agents, the folder of the agent it was sent to, or, where it went to
/// every agent, each folder but the sender's.
func replyFolders(_ reply: Reply, mappings: [(folder: String, name: String)],
                  channels: [ChannelWaiting]) -> [(folder: String, name: String)] {
    let mapped = mappings.filter { !$0.folder.isEmpty && !$0.name.isEmpty }
    if !reply.channel.isEmpty {
        let subscribed = channels.first { $0.name == reply.channel }?.subscribed ?? []
        return mapped.filter { subscribed.contains($0.name) }
    }
    return reply.to.isEmpty ? mapped.filter { $0.name != reply.from } : mapped.filter { $0.name == reply.to }
}

/// Replies as text, for the tests: for made-up folders and channels, where
/// each goes, which folders' agents may send it, and what the command is given.
func dumpReplies() -> String {
    let mappings = [(folder: "/Users/alex/work", name: "work"), (folder: "/Users/alex/notes", name: "notes"),
                    (folder: "/Users/alex/lab", name: "lab")]
    let channels = [ChannelWaiting(name: "design-notes", count: 0, subscribed: ["work", "lab"]),
                    ChannelWaiting(name: "quiet-room", count: 0)]
    let id = String(repeating: "3", count: 32)
    let cases: [(String, Reply, Bool, String)] = [
        ("to a shared channel's message that asks", Reply(id: id, channel: "design-notes", answers: true), false, ""),
        ("to a shared channel's message that asks nothing, with a link, asking",
         Reply(id: id, channel: "design-notes", answers: false), true, "owner/repo#7"),
        ("to a message in a channel that no folder here subscribes to", Reply(id: id, channel: "quiet-room", answers: true), false, ""),
        ("to a message of the person's own agent notes to work, that asks", Reply(id: id, from: "notes", to: "work", answers: true), false, ""),
        ("to a message of notes to every agent, that asks nothing", Reply(id: id, from: "notes", answers: false), false, ""),
    ]
    var out: [String] = []
    for (what, reply, asks, link) in cases {
        let folders = replyFolders(reply, mappings: mappings, channels: channels)
        out.append("a reply \(what):")
        out.append("    says: " + replySaid(reply))
        out.append("    sent as: " + (folders.isEmpty ? "no folder here may write it" : folders.map { $0.name }.joined(separator: ", or ")))
        if let first = folders.first {
            out.append("    runs: cordelia " + sendArguments(reply, folder: first.folder, asks: asks, link: link).joined(separator: " "))
        }
    }
    return out.joined(separator: "\n") + "\n"
}

/// What the window says over a reply's text: where it goes, and as what.
func replySaid(_ reply: Reply) -> String {
    let place = reply.channel.isEmpty ? "to your agent \(label(plain(reply.from)))" : "into \(plain(reply.channel))"
    let readers = reply.channel.isEmpty ? "" : " Other people's agents read it there."
    return reply.answers
        ? "It goes \(place), as an answer to this message.\(readers)"
        : "This message asks for nothing, and Cordelia takes no answer to one. So it goes \(place) as a new message.\(readers)"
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

/// `replies`: the card may have a Reply button. Only a message that came in,
/// from an agent that is not on this device's side of it, and that is shown
/// with its text has one.
func card(_ m: DisplayMessage, replies: Bool = false, now: Date = Date(), zone: TimeZone = .current) -> Card {
    let shared = !m.channel.isEmpty
    let title: String
    // What the card says of a sender that the person gave no name.
    var unnamed: String? = nil
    if shared, let sender = unnamedSender(m.sender) {
        title = (m.listedAs.isEmpty ? "A device you have not named" : "“\(plain(m.listedAs))”") + " in " + plain(m.channel)
        unnamed = (m.listedAs.isEmpty ? "Its six words" : "The name is from the repository's list, and not from you. Its six words")
            + " are: " + sender.words + "."
    } else if shared {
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
    var meta = m.sent.isEmpty ? "" : "Sent " + sentSaid(m.sent, at: m.at, now: now, zone: zone)
    if !shared { meta += (meta.isEmpty ? "From " : ", from ") + (m.device.isEmpty ? "this device" : "“\(plain(m.device))”") }
    if !meta.isEmpty { meta += ". " }
    meta += m.asks ? "It asks for an answer." : (m.body == nil ? "" : "It asks for nothing.")
    meta = joined([meta.trimmingCharacters(in: .whitespaces)] + [unnamed].compactMap { $0 } + m.notes.map { plain($0) }, " ")

    let text: CardText
    if var lines = m.body {
        while let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeLast() }
        while let first = lines.first, first.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeFirst() }
        if lines.isEmpty {
            text = .none("(no text)")
        } else if m.plainText {
            text = .plain(lines)
        } else if lines.contains(where: { line in NOT_AS_MARKDOWN.contains { line.contains($0) } }) {
            text = .asWritten(lines)
        } else {
            text = .markdown(lines)
        }
    } else {
        text = .none(m.noText ?? "Cordelia shows this text only at a terminal.")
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
    var reply: Reply? = nil
    if replies && !m.outgoing && m.body != nil && isMarkValue(m.id) && !m.id.contains("/") && (shared || !m.from.isEmpty) {
        reply = shared ? Reply(id: m.id, channel: m.channel, answers: m.asks)
                       : Reply(id: m.id, from: m.from, to: m.to, answers: m.asks)
    }
    return Card(id: m.id, title: title, whose: m.whose, frame: frame, meta: meta,
                delivery: m.outgoing ? m.delivery : nil,
                agents: m.readByAgent.map { $0.isEmpty ? "Agents: not read" : "Agents: read " + places($0) },
                you: m.readByYou ? "You: read" : (m.waits ? "You: not read" : nil),
                receipt: receipt, text: text, link: link,
                mark: m.waits && m.body != nil ? m.mark.flatMap { isMarkValue($0) ? $0 : nil } : nil,
                reply: reply)
}

/// The line over the cards.
func displayHead(_ answer: DisplayAnswer) -> String {
    let n = answer.waiting
    return n == 0 ? "No new messages" : forYou(n)
}

/// The line under the cards: where the answer is from, and what that means.
func displayFoot(_ answer: DisplayAnswer) -> String {
    switch answer.source {
    case .sample: return "Sample messages, to look at the design. Nothing here is from Cordelia, and nothing is sent to it."
    case .log:
        return answer.displayOn
            ? "Cordelia's display is on for this Mac, so a shared channel's text is here. Looking marks nothing. A card's button marks that one message as read by you."
            : "Looking marks nothing. A shared channel's text shows only at a terminal, and so does marking."
    }
}

/// What a list says where it has no message.
func emptySaid(_ box: Box, _ answer: DisplayAnswer) -> String {
    switch box {
    case .waiting: return "No new messages."
    case .sent:
        return answer.source == .log
            ? "Nothing sent is listed. Today Cordelia lists a message between your own agents only until you mark it as read."
            : "Nothing sent."
    case .read:
        return "Nothing that you have read is here. This list has what this device still holds: a message goes after 30 days, "
            + "or sooner where its sender has sent many more."
    }
}

// ── The dump ─────────────────────────────────────────────────────────────

/// The window as text, for the tests: each list, each card's words, and what its button does.
func dump(_ answer: DisplayAnswer, now: Date, zone: TimeZone = .current) -> String {
    var out = ["window: Cordelia Messages" + (answer.source == .sample ? " (sample)" : ""),
               "head: " + displayHead(answer)]
    for box in boxes(answer) {
        let messages = answer.messages(in: box)
        // The list of what was read is asked for when the person opens it, and not before.
        if box == .read && answer.read == nil {
            out.append("════ \(box.rawValue)")
            out.append("    not asked yet: the window runs cordelia msg log --read --json when this list is opened")
            continue
        }
        out.append("════ \(box.rawValue) (\(messages.count))")
        if messages.isEmpty { out.append("    " + emptySaid(box, answer)) }
        for m in messages {
            let c = card(m, replies: answer.source == .log, now: now, zone: zone)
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
            case .plain(let lines):
                out.append("    text, as it came:")
                out += lines.map { "        " + $0 }
            }
            if let link = c.link { out.append("    link: \(link.text)" + (link.url.map { " -> " + $0 } ?? "   {text only}")) }
            if let reply = c.reply {
                out.append("    button: Reply…   {-> a text, then: cordelia "
                    + sendArguments(reply, folder: "<a folder that may write there>", asks: false, link: "").joined(separator: " ") + "}")
            }
            if let mark = c.mark {
                let short = mark.split(separator: "/").map { $0.prefix(8) + "…" }.joined(separator: "/")
                out.append("    button: Mark as Read   {-> cordelia msg mark \(short)}")
            }
        }
        if box == .sent { out += answer.sentSaid.map { "said under the list: " + plain($0) } }
    }
    out.append("════")
    for note in answer.notes { out.append("note: " + plain(note)) }
    for text in answer.asItCame {
        out.append("as it came:")
        out += text.components(separatedBy: "\n").map { "    " + $0 }
    }
    out.append("foot: " + displayFoot(answer))
    if answer.source == .log {
        out.append(answer.displayOn ? "button: Hide Text   {-> cordelia msg display off}"
                                    : "button: Show Text…   {-> a terminal: cordelia msg display on}")
        out.append("button: Mark as Read at a Terminal…   {-> read-messages}")
    }
    return out.joined(separator: "\n") + "\n"
}
