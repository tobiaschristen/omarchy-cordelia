// The Messages window: a person's messages as cards, each with whose it is,
// where it was read and its text. It draws what Display.swift made, and holds
// no logic of its own about messages. A card marks its message only where the
// person turned Cordelia's display on (DisplayRead.swift).
//
// The text is in memory while the window is open, and nowhere else: closing
// the window lets it go, and nothing is written to a file. Cordelia is asked
// only while the window is open, and an answer that comes after it closed is
// let go (MessagesStore.begin, take).

import AppKit
import SwiftUI

/// A reply that the person writes in the window. It is in memory while its
/// sheet is open, and goes with it.
struct ReplyDraft: Identifiable {
    let id = UUID()
    var reply: Reply
    /// The card's title: whose message it answers.
    var title: String
    /// The folders whose agent may send it, and the one chosen.
    var folders: [(folder: String, name: String)]
    var folder: String
    var text = ""
    var asks = false
    var link = ""
    var sending = false
    /// What the command said where it did not send.
    var said = ""

    var bytes: Int { text.trimmingCharacters(in: .whitespacesAndNewlines).utf8.count }
    var maySend: Bool { !sending && bytes > 0 && bytes <= MESSAGE_MOST_BYTES }
}

final class MessagesStore: ObservableObject {
    @Published var answer = DisplayAnswer(source: .log)
    @Published var loading = false
    /// The window shows the sample, and not the person's messages: only where
    /// it was opened with --show-sample-window.
    @Published var sample = false
    @Published var now = Date()
    /// The settings also offer the Markdown page.
    @Published var offersPage = false
    /// The list that shows: what waits, what was sent, or what was read.
    @Published var box: Box = .waiting
    /// Ask Cordelia's display for what the person has read: when that list is opened.
    var askRead: () -> Void = {}
    /// The time zone of the cards' dates. The person's own, but for a picture made for a test.
    var zone: TimeZone = .current
    /// How many times its usual size the text of the cards is: the person's
    /// choice (TextSize.swift).
    @Published var scale: Double = TextScale.saved() {
        didSet { if keepsScale { TextScale.keep(scale) } }
    }
    /// false for a picture of the window, which leaves the person's choice as it is.
    var keepsScale = true

    /// Ask again: for the sample, or for the person's messages.
    var reload: (_ sample: Bool) -> Void = { _ in }
    /// Open a terminal that runs `cordelia msg log`.
    var terminal: () -> Void = {}
    /// The reply that the person writes now, where there is one.
    @Published var draft: ReplyDraft? = nil
    /// Open the sheet for a reply to this message, and send what the sheet holds.
    var beginReply: (DisplayMessage) -> Void = { _ in }
    var send: () -> Void = {}
    var page: () -> Void = {}
    /// Cordelia's display is on, as the status says.
    @Published var textOn = false
    /// Turn Cordelia's display on, at a terminal, or off.
    var toggleText: () -> Void = {}
    /// Mark one message as read by the person.
    var mark: (DisplayMessage) -> Void = { _ in }
    /// A mark that Cordelia refused, and what it said. The next answer says so where the message
    /// is still in the list, and nowhere else: a second press needs no words.
    var refusedMark: (id: String, said: String)? = nil

    // ── Asking only while the window is open ─────────────────────────────

    /// The window is open.
    private(set) var open = false
    /// Counts the asks and the closes. An answer is taken only where neither
    /// another ask nor a close came after its own ask.
    private var asks = 0

    func opened() {
        open = true
        now = Date()
    }

    /// The window closed. The text goes with it, an ask that is still out is
    /// forgotten, and the next window shows the person's messages again.
    func closed() {
        open = false
        asks += 1
        box = .waiting
        answer = DisplayAnswer(source: .log)
        loading = false
        sample = false
        refusedMark = nil
        draft = nil
    }

    /// Begins an ask, and gives its number, which goes back in with its answer.
    /// nil where the window is closed: nothing is asked then.
    func begin() -> Int? {
        guard open else { return nil }
        asks += 1
        loading = true
        return asks
    }

    /// The ask `ask` is still the one the window waits for.
    func waits(for ask: Int) -> Bool { open && ask == asks }

    /// The number of the answer that shows, for an ask of what was read. nil for a closed window.
    func showing() -> Int? { open ? asks : nil }

    /// Takes what the person has read, for the answer that shows. It is let go where the window
    /// closed or asked again meanwhile.
    @discardableResult
    func takeRead(_ read: [DisplayMessage], of ask: Int) -> Bool {
        guard open, ask == asks, !loading else { return false }
        answer.read = read
        return true
    }

    /// Takes the answer of the ask `ask`. It is let go, and false is returned,
    /// where the window closed or another ask began meanwhile.
    @discardableResult
    func take(_ made: DisplayAnswer, of ask: Int) -> Bool {
        guard waits(for: ask) else { return false }
        var made = made
        if let refused = refusedMark, made.messages.contains(where: { $0.id == refused.id && $0.waits }) {
            made.notes.append("Cordelia did not mark that message. It said: " + refused.said)
        }
        refusedMark = nil
        answer = made
        loading = false
        // A list that the new answer does not have gives way to the first.
        if !boxes(made).contains(box) { box = .waiting }
        return true
    }
}

// ── Drawing ──────────────────────────────────────────────────────────────

/// A message's text read as Markdown, inline marks only, with its line breaks
/// kept and no link left in it: what is shown is all there is to click.
private func inlineMarkdown(_ lines: [String]) -> AttributedString {
    let source = lines.joined(separator: "\n")
    let options = AttributedString.MarkdownParsingOptions(
        allowsExtendedAttributes: false, interpretedSyntax: .inlineOnlyPreservingWhitespace,
        failurePolicy: .returnPartiallyParsedIfPossible)
    guard var text = try? AttributedString(markdown: source, options: options) else { return AttributedString(source) }
    let linked = text.runs.filter { $0.link != nil }.map { $0.range }
    for range in linked { text[range].link = nil }
    return text
}

private struct Pill: View {
    let text: String
    let done: Bool
    let scale: Double
    /// A symbol of its own, in place of the tick and the circle.
    var symbol: String? = nil
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol.map { done ? $0 + ".fill" : $0 } ?? (done ? "checkmark.circle.fill" : "circle"))
            Text(text)
        }
        .font(sized(10, scale))
        .foregroundColor(done ? DONE_COLOR : .secondary)
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(Capsule().fill(Color.primary.opacity(STATE_GROUND)))
    }
}

private struct CardView: View {
    let card: Card
    let scale: Double
    /// What the card's button does, where the card has one.
    var onMark: (() -> Void)? = nil
    var onReply: (() -> Void)? = nil

    /// Cordelia's own colours, and orange for another person's agent (Colours.swift).
    private var tint: Color { labelColor(card.whose) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(card.title).font(sized(14, scale, weight: .semibold))
                Spacer(minLength: 12)
                Text(card.whose.rawValue)
                    .font(sized(10, scale)).foregroundColor(tint)
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(Capsule().fill(tint.opacity(LABEL_GROUND)))
            }
            Text(card.frame).font(sized(10, scale)).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if !card.meta.isEmpty {
                Text(card.meta).font(sized(12, scale)).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                if let delivery = card.delivery {
                    Pill(text: delivery.rawValue, done: delivery == .sent, scale: scale, symbol: "paperplane")
                }
                if let agents = card.agents { Pill(text: agents, done: agents != "Agents: not read", scale: scale) }
                if let you = card.you { Pill(text: you, done: you == "You: read", scale: scale) }
            }
            if let receipt = card.receipt {
                Text(receipt).font(sized(10, scale)).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            switch card.text {
            case .markdown(let lines):
                Text(inlineMarkdown(lines)).font(sized(13, scale)).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            case .asWritten(let lines):
                Text(lines.joined(separator: "\n")).font(sized(12, scale, design: .monospaced)).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.05)))
                    .help("Shown as it was written: this text holds what Markdown could read as HTML, a picture or a link.")
            case .none(let why):
                Text(why).font(sized(12, scale)).italic().foregroundColor(.secondary)
            case .plain(let lines):
                Text(verbatim: lines.joined(separator: "\n")).font(sized(13, scale)).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let link = card.link {
                HStack(spacing: 4) {
                    Text("Link, as the sender wrote it:").font(sized(12, scale)).foregroundColor(.secondary)
                    if let url = link.url.flatMap(URL.init(string:)) {
                        Link(link.text, destination: url).font(sized(12, scale))
                    } else {
                        Text(link.text).font(sized(12, scale)).textSelection(.enabled)
                    }
                }
            }
            if (card.mark != nil && onMark != nil) || (card.reply != nil && onReply != nil) {
                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    if card.reply != nil, let onReply = onReply {
                        Button("Reply…", action: onReply)
                            .help("Write a reply. It is sent with cordelia msg send, as the agent of a folder that syncs.")
                    }
                    if card.mark != nil, let onMark = onMark {
                        Button("Mark as Read", action: onMark)
                            .help("Marks this one message as read by you, and no other. It cannot be taken back.")
                    }
                }
                .controlSize(.small)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(CARD_SHADES.color))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(card.whose == .anotherPerson ? tint.opacity(0.55) : Color.primary.opacity(0.12)))
    }
}

struct MessagesView: View {
    @ObservedObject var store: MessagesStore
    /// false for a picture of the whole window, which has no scrolling.
    var scrolls = true

    private var cards: some View {
        let listed = store.answer.messages(in: store.box)
        return VStack(alignment: .leading, spacing: 12) {
            Picker("", selection: $store.box) {
                ForEach(boxes(store.answer), id: \.self) { box in
                    // What was read has no count until it was asked for.
                    Text(box == .read && store.answer.read == nil ? box.rawValue
                         : "\(box.rawValue) (\(store.answer.messages(in: box).count))").tag(box)
                }
            }
            .pickerStyle(.segmented).labelsHidden()
            .onChange(of: store.box) { box in
                if box == .read && store.answer.read == nil { store.askRead() }
            }
            ForEach(Array(listed.enumerated()), id: \.offset) { _, message in
                CardView(card: card(message, replies: store.answer.source == .log, now: store.now, zone: store.zone),
                         scale: store.scale, onMark: { store.mark(message) }, onReply: { store.beginReply(message) })
            }
            if listed.isEmpty && !store.loading {
                Text(store.box == .read && store.answer.read == nil ? "Asking Cordelia…" : emptySaid(store.box, store.answer))
                    .font(sized(12, store.scale)).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .center).padding(.vertical, 28)
            }
            if store.box == .sent {
                ForEach(store.answer.sentSaid, id: \.self) { said in
                    Text(plain(said)).font(sized(12, store.scale)).foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            ForEach(store.answer.notes, id: \.self) { note in
                Text(plain(note)).font(sized(12, store.scale)).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(store.answer.asItCame, id: \.self) { text in
                VStack(alignment: .leading, spacing: 4) {
                    Text("The menu could not read these lines, so they are shown as they came.")
                        .font(sized(12, store.scale)).foregroundColor(.secondary)
                    Text(text).font(sized(10, store.scale, design: .monospaced)).textSelection(.enabled)
                }
            }
        }
        .padding(16)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: store.answer.waiting > 0 ? "envelope.badge" : "envelope")
                Text(store.loading ? "Asking Cordelia…" : displayHead(store.answer)).font(.headline)
                Spacer()
                TextSizeButtons(scale: $store.scale)
                Button { store.reload(store.sample) } label: { Image(systemName: "arrow.clockwise") }
                    .help("Ask again")
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            Divider()
            if scrolls { ScrollView { cards } } else { cards }
            Divider()
            // The words have a line of their own: with three buttons they do not fit beside them.
            VStack(alignment: .leading, spacing: 8) {
                Text(displayFoot(store.answer)).font(.caption).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if store.answer.source == .log {
                    HStack(spacing: 10) {
                        Spacer(minLength: 0)
                        if store.offersPage {
                            Button("Open as Markdown", action: store.page)
                                .help("Opens the messages between your agents as a page, in the app that opens Markdown.")
                        }
                        Button(store.textOn ? "Hide Text" : "Show Text…", action: store.toggleText)
                            .help(store.textOn
                                  ? "Turns Cordelia's display off on this Mac. A shared channel's text then shows only at a terminal."
                                  : "Opens a terminal that runs cordelia msg display on. It says what that opens and asks for your yes. Then a shared channel's text shows here, and a card can mark its message.")
                        Button("Mark as Read at a Terminal…", action: store.terminal)
                            .help("Opens a terminal that runs cordelia msg log. There you mark what it lists as read, and when it ends you come back here.")
                    }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
        }
        .frame(minWidth: 520, minHeight: scrolls ? 360 : 0)
        .background(WINDOW_SHADES.color)
        .sheet(item: $store.draft) { _ in ReplySheet(store: store) }
    }
}

/// The sheet where the person writes a reply: where it goes, as whose agent,
/// its text and how long it is, and what the command said where it refused.
struct ReplySheet: View {
    @ObservedObject var store: MessagesStore

    private func field<T>(_ path: WritableKeyPath<ReplyDraft, T>, _ none: T) -> Binding<T> {
        Binding(get: { store.draft?[keyPath: path] ?? none }, set: { store.draft?[keyPath: path] = $0 })
    }

    var body: some View {
        let draft = store.draft
        let bytes = draft?.bytes ?? 0
        return VStack(alignment: .leading, spacing: 10) {
            Text("Reply to " + (draft?.title ?? "")).font(.headline)
            Text(draft.map { replySaid($0.reply) } ?? "").font(.callout).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let folders = draft?.folders, folders.count > 1 {
                Picker("Sent as the agent", selection: field(\.folder, "")) {
                    ForEach(folders, id: \.folder) { Text(label($0.name)).tag($0.folder) }
                }
            } else if let only = draft?.folders.first {
                Text("Sent as the agent \(label(only.name)). In Cordelia it is agents that write messages: this one has your words.")
                    .font(.callout).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            TextEditor(text: field(\.text, ""))
                .font(.body).frame(minHeight: 130)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.2)))
            HStack {
                Text("\(bytes) of \(MESSAGE_MOST_BYTES) bytes").font(.caption)
                    .foregroundColor(bytes > MESSAGE_MOST_BYTES ? .red : .secondary)
                Spacer()
                Toggle("It asks for an answer", isOn: field(\.asks, false))
            }
            HStack {
                Text("Link").font(.callout)
                TextField("owner/repo#number, if there is one", text: field(\.link, ""))
                    .textFieldStyle(.roundedBorder)
            }
            if let said = draft?.said, !said.isEmpty {
                Text(plain(said)).font(.callout).foregroundColor(.red).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("Cancel") { store.draft = nil }.keyboardShortcut(.cancelAction)
                Button(draft?.sending == true ? "Sending…" : "Send", action: store.send)
                    .keyboardShortcut(.defaultAction).disabled(!(draft?.maySend ?? false))
            }
        }
        .padding(16)
        .frame(width: 480)
    }
}

// ── The window ───────────────────────────────────────────────────────────

final class MessagesWindow: NSObject, NSWindowDelegate {
    static let shared = MessagesWindow()
    let store = MessagesStore()
    private var window: NSWindow?

    func show() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 680),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable],
                             backing: .buffered, defer: false)
            w.title = "Cordelia Messages"
            // The bar with the title has the window's colour, so the colour goes from edge to edge.
            w.backgroundColor = WINDOW_SHADES.nsColor
            w.titlebarAppearsTransparent = true
            w.isReleasedWhenClosed = false
            w.contentViewController = NSHostingController(rootView: MessagesView(store: store))
            w.setContentSize(NSSize(width: 600, height: 680))
            w.center()
            w.setFrameAutosaveName("CordeliaMessages")
            w.delegate = self
            window = w
        }
        store.opened()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    /// The text goes with the window, and nothing is asked for a closed one.
    func windowWillClose(_ notification: Notification) {
        store.closed()
    }
}

/// A picture of the whole window for an answer, to look at: every card, with no scrolling.
/// `dark`: the look to draw it in. nil for the look that this Mac has.
func writeMessagesWindowImage(_ file: String, answer: DisplayAnswer, now: Date, offersPage: Bool, scale: Double = 1,
                              box: Box = .waiting, zone: TimeZone = .current, dark: Bool? = nil) -> Bool {
    _ = NSApplication.shared
    let store = MessagesStore()
    store.keepsScale = false
    store.scale = scale
    store.box = box
    store.zone = zone
    store.answer = answer
    store.sample = answer.source == .sample
    store.now = now
    store.offersPage = offersPage
    store.textOn = answer.displayOn
    let host = NSHostingView(rootView: MessagesView(store: store, scrolls: false).frame(width: 600))
    let size = host.fittingSize
    host.frame = NSRect(origin: .zero, size: size)
    let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
    if let dark = dark { window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua) }
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.4))
    guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return false }
    host.cacheDisplay(in: host.bounds, to: rep)
    guard let png = rep.representation(using: .png, properties: [:]) else { return false }
    return FileManager.default.createFile(atPath: file, contents: png)
}

/// A picture of the sheet for a reply, with a made-up one in it, to look at.
func writeReplySheetImage(_ file: String, refused: Bool) -> Bool {
    _ = NSApplication.shared
    let store = MessagesStore()
    store.keepsScale = false
    var draft = ReplyDraft(reply: Reply(id: String(repeating: "3", count: 32), channel: "design-notes", answers: true),
                           title: "Desk in design-notes",
                           folders: refused ? [("/Users/alex/work", "work")] : [("/Users/alex/work", "work"), ("/Users/alex/lab", "lab")],
                           folder: "/Users/alex/work")
    draft.text = "No objections.\nThe window first is right."
    draft.asks = refused
    if refused { draft.said = "work: this agent writes no more here until a person reads its messages." }
    store.draft = draft
    let host = NSHostingView(rootView: ReplySheet(store: store).background(Color(nsColor: .windowBackgroundColor)))
    host.frame = NSRect(origin: .zero, size: host.fittingSize)
    let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.4))
    guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return false }
    host.cacheDisplay(in: host.bounds, to: rep)
    guard let png = rep.representation(using: .png, properties: [:]) else { return false }
    return FileManager.default.createFile(atPath: file, contents: png)
}

// ── When the window asks ─────────────────────────────────────────────────

/// When the window asks Cordelia, and when it lets an answer go, as text for
/// the tests. The window's store is taken through an opening, a close and
/// another opening, with made-up answers. No window is drawn, and no command
/// is run.
func dumpWindowAsks() -> String {
    let store = MessagesStore()
    store.keepsScale = false
    let made = DisplayAnswer(source: .log, messages: [DisplayMessage(id: "a1a1a1a1", whose: .ownAgent)])
    // The asks are named in the order they began: the store's own numbers count the closes too.
    var begun: [Int] = []
    func name(_ n: Int) -> String { "ask \((begun.firstIndex(of: n) ?? -1) + 1)" }
    func ask() -> (said: String, number: Int?) {
        let n = store.begin()
        if let n = n { begun.append(n) }
        return (n.map { name($0) + " begins" } ?? "nothing is asked", n)
    }
    func answer(_ n: Int?, _ with: DisplayAnswer) -> String {
        guard let n = n else { return "there was no ask" }
        return "the answer of \(name(n)) is " + (store.take(with, of: n) ? "taken" : "let go")
    }
    func holds() -> String {
        (store.answer.messages.isEmpty ? "no message" : "\(store.answer.messages.count) message(s)") + " in memory"
            + (store.loading ? ", asking" : "") + (store.sample ? ", the sample" : "")
    }
    var out: [String] = []
    func say(_ what: String, _ did: String) { out.append("\(what): \(did); \(holds())") }

    say("before the window opens", ask().said)
    store.opened()
    let first = ask()
    say("the window opens", first.said)
    store.closed()
    say("it closes while that ask is out", "the window closed")
    say("the answer comes after the close", answer(first.number, made))
    say("an ask for the closed window", ask().said)

    store.opened()
    let second = ask()
    say("the window opens again", second.said)
    say("the answer of the ask before the close comes late", answer(first.number, made))
    let third = ask()
    say("the person asks again", third.said)
    say("the answer of the ask before that one comes", answer(second.number, made))
    say("the answer of the last ask comes", answer(third.number, made))

    store.sample = true
    let sample = ask()
    say("the sample is asked for", sample.said)
    say("the sample comes", answer(sample.number, sampleAnswer()))
    store.closed()
    say("it closes with the sample showing", "the window closed")
    say("an ask for the closed window", ask().said)
    return out.joined(separator: "\n") + "\n"
}
