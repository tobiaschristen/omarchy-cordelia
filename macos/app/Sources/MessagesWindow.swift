// The Messages window: a person's messages as cards, each with whose it is,
// both read states, its text, and, where a display may mark, a button that
// marks that one message. It draws what Display.swift made, and holds no
// logic of its own about messages.
//
// The text is in memory while the window is open, and nowhere else: closing
// the window lets it go, and nothing is written to a file.

import AppKit
import SwiftUI

final class MessagesStore: ObservableObject {
    @Published var answer = DisplayAnswer(source: .log)
    @Published var loading = false
    /// The window shows the sample, and not the person's messages.
    @Published var sample = false
    @Published var now = Date()
    /// The settings also offer the Markdown page.
    @Published var offersPage = false
    /// The list that shows: what waits, what was sent, or what was read.
    @Published var box: Box = .waiting
    /// The time zone of the cards' dates. The person's own, but for a picture made for a test.
    var zone: TimeZone = .current
    /// How many times its usual size the text of the cards is. The person's
    /// choice is kept for the next time the window opens.
    @Published var scale: Double = MessagesStore.savedScale() {
        didSet { if keepsScale { UserDefaults.standard.set(scale, forKey: MessagesStore.scaleKey) } }
    }
    /// false for a picture of the window, which leaves the person's choice as it is.
    var keepsScale = true

    static let scales: [Double] = [0.85, 1, 1.15, 1.3, 1.5, 1.75, 2]
    private static let scaleKey = "messagesTextScale"
    private static func savedScale() -> Double {
        let saved = UserDefaults.standard.double(forKey: scaleKey)
        return scales.contains(saved) ? saved : 1
    }
    var canGrow: Bool { scale < (MessagesStore.scales.last ?? 1) }
    var canShrink: Bool { scale > (MessagesStore.scales.first ?? 1) }
    func grow() { if let next = MessagesStore.scales.first(where: { $0 > scale }) { scale = next } }
    func shrink() { if let next = MessagesStore.scales.last(where: { $0 < scale }) { scale = next } }

    /// Ask again: for the sample, or for the person's messages.
    var reload: (_ sample: Bool) -> Void = { _ in }
    var mark: (_ message: DisplayMessage) -> Void = { _ in }
    /// Open a terminal that runs `cordelia msg log`.
    var terminal: () -> Void = {}
    var page: () -> Void = {}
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

/// The system's font at `size` points, times the person's choice.
private func sized(_ size: CGFloat, _ scale: Double, weight: Font.Weight = .regular,
                   design: Font.Design = .default) -> Font {
    .system(size: size * scale, weight: weight, design: design)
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
        .foregroundColor(done ? .green : .secondary)
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(Capsule().fill(Color.primary.opacity(0.06)))
    }
}

private struct CardView: View {
    let card: Card
    let scale: Double
    let mark: () -> Void

    private var tint: Color { card.whose == .anotherPerson ? .orange : (card.whose == .ownDevice ? .purple : .blue) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(card.title).font(sized(14, scale, weight: .semibold))
                Spacer(minLength: 12)
                Text(card.whose.rawValue)
                    .font(sized(10, scale)).foregroundColor(tint)
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(Capsule().fill(tint.opacity(0.15)))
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
            if card.canMark {
                HStack {
                    Spacer()
                    Button("Mark as read", action: mark)
                        .help("Marks this one message as read by you, and no other.")
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(card.whose == .anotherPerson ? tint.opacity(0.55) : Color.primary.opacity(0.12)))
    }
}

struct MessagesView: View {
    @ObservedObject var store: MessagesStore
    /// false for a picture of the whole window, which has no scrolling.
    var scrolls = true

    /// The list that shows: the person's choice, where the answer still has that list.
    private var box: Box { store.answer.boxes.contains(store.box) ? store.box : .waiting }

    private var cards: some View {
        let listed = store.answer.messages(in: box, now: store.now)
        return VStack(alignment: .leading, spacing: 12) {
            Picker("", selection: $store.box) {
                ForEach(store.answer.boxes, id: \.self) { box in
                    Text("\(box.rawValue) (\(store.answer.messages(in: box, now: store.now).count))").tag(box)
                }
            }
            .pickerStyle(.segmented).labelsHidden()
            ForEach(Array(listed.enumerated()), id: \.offset) { _, message in
                CardView(card: card(message, in: store.answer, now: store.now, zone: store.zone), scale: store.scale) {
                    store.mark(message)
                }
            }
            if listed.isEmpty && !store.loading {
                Text(emptySaid(box, store.answer)).font(sized(12, store.scale)).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .center).padding(.vertical, 28)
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
                Toggle("Sample", isOn: $store.sample)
                    .toggleStyle(.checkbox)
                    .help("Shows made-up messages, to try the window as it would be with Cordelia's display read. Nothing is sent to Cordelia.")
                // The size of the cards' text: smaller, larger, and Command-0 for its usual size.
                HStack(spacing: 2) {
                    Button { store.shrink() } label: { Image(systemName: "textformat.size.smaller") }
                        .keyboardShortcut("-", modifiers: .command)
                        .disabled(!store.canShrink)
                        .help("Smaller text (Command-Minus)")
                    Button { store.grow() } label: { Image(systemName: "textformat.size.larger") }
                        .keyboardShortcut("+", modifiers: .command)
                        .disabled(!store.canGrow)
                        .help("Larger text (Command-Plus)")
                }
                .background(
                    // Keys with no button of their own: Command-Equals grows too, and Command-0 is the usual size.
                    ZStack {
                        Button("") { store.grow() }.keyboardShortcut("=", modifiers: .command)
                        Button("") { store.scale = 1 }.keyboardShortcut("0", modifiers: .command)
                    }
                    .opacity(0).frame(width: 0, height: 0).accessibilityHidden(true)
                )
                Button { store.reload(store.sample) } label: { Image(systemName: "arrow.clockwise") }
                    .help("Ask again")
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            Divider()
            if scrolls { ScrollView { cards } } else { cards }
            Divider()
            HStack(spacing: 10) {
                Text(displayFoot(store.answer)).font(.caption).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 12)
                if store.answer.source == .log {
                    if store.offersPage {
                        Button("Open as Markdown", action: store.page)
                            .help("Opens the messages between your agents as a page, in the app that opens Markdown.")
                    }
                    Button("Mark as Read at a Terminal…", action: store.terminal)
                        .help("Opens a terminal that runs cordelia msg log. There you mark what it lists as read.")
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
        }
        .frame(minWidth: 520, minHeight: scrolls ? 360 : 0)
        .onChange(of: store.sample) { sample in store.reload(sample) }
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
            w.isReleasedWhenClosed = false
            w.contentViewController = NSHostingController(rootView: MessagesView(store: store))
            w.setContentSize(NSSize(width: 600, height: 680))
            w.center()
            w.setFrameAutosaveName("CordeliaMessages")
            w.delegate = self
            window = w
        }
        store.now = Date()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    /// The text goes with the window.
    func windowWillClose(_ notification: Notification) {
        store.box = .waiting
        store.answer = DisplayAnswer(source: .log)
        store.loading = false
        if store.sample { store.sample = false }
    }
}

/// A picture of the whole window for an answer, to look at: every card, with no scrolling.
func writeMessagesWindowImage(_ file: String, answer: DisplayAnswer, now: Date, offersPage: Bool, scale: Double = 1,
                              box: Box = .waiting, zone: TimeZone = .current) -> Bool {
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
    let host = NSHostingView(rootView: MessagesView(store: store, scrolls: false).frame(width: 600)
        .background(Color(nsColor: .windowBackgroundColor)))
    let size = host.fittingSize
    host.frame = NSRect(origin: .zero, size: size)
    let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.4))
    guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return false }
    host.cacheDisplay(in: host.bounds, to: rep)
    guard let png = rep.representation(using: .png, properties: [:]) else { return false }
    return FileManager.default.createFile(atPath: file, contents: png)
}
