// About Cordelia, and the window of release notes that its button opens.
//
// About is a window of this app's own, so that it can hold the button: the
// system's About panel takes none. It says what the panel said, in the same
// order.
//
// The release notes are fetched from GitHub when a person opens their window
// or asks again in it, and at no other time (Releases.swift). They are kept in
// memory while the window is open, and written to no file.

import AppKit
import SwiftUI

// ── Asking GitHub ────────────────────────────────────────────────────────

enum ReleasesAnswer {
    case list([Release])
    case failed(String)
}

/// Asks GitHub for the releases, once. The session keeps no cookie and no
/// cache, and the request says only what program asks.
func fetchReleases(_ done: @escaping (ReleasesAnswer) -> Void) {
    guard let url = URL(string: RELEASES_API) else { return done(.failed("The address of the releases is not one.")) }
    var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
    request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
    request.setValue("cordelia-menu", forHTTPHeaderField: "User-Agent")
    let session = URLSession(configuration: .ephemeral)
    session.dataTask(with: request) { data, response, error in
        defer { session.finishTasksAndInvalidate() }
        if let error = error { return done(.failed("GitHub could not be reached: \(error.localizedDescription)")) }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200, let data = data else {
            return done(.failed(code == 403 || code == 429
                ? "GitHub answers no more requests from this address for now. Try again later."
                : "GitHub answered \(code), and no list of releases."))
        }
        guard let list = releases(json: try? JSONSerialization.jsonObject(with: data)) else {
            return done(.failed("GitHub's answer was not a list of releases."))
        }
        done(.list(list))
    }.resume()
}

// ── The release notes ────────────────────────────────────────────────────

final class ReleaseNotesStore: ObservableObject {
    @Published var releases: [Release] = []
    @Published var asking = false
    /// What went wrong at the last ask. "" where nothing did.
    @Published var failed = ""
    /// The version of Cordelia this Mac runs. "" where that is not known.
    @Published var installed = ""
    /// The size of the text, shared with the Messages window.
    @Published var scale: Double = MessagesStore.savedScale() {
        didSet { if keepsScale { UserDefaults.standard.set(scale, forKey: MessagesStore.scaleKey) } }
    }
    var keepsScale = true
    var zone: TimeZone = .current
    var ask: () -> Void = {}

    var canGrow: Bool { scale < (MessagesStore.scales.last ?? 1) }
    var canShrink: Bool { scale > (MessagesStore.scales.first ?? 1) }
    func grow() { if let next = MessagesStore.scales.first(where: { $0 > scale }) { scale = next } }
    func shrink() { if let next = MessagesStore.scales.last(where: { $0 < scale }) { scale = next } }
}

/// A block's text with its inline marks read. A link stays only where it
/// goes to GitHub or to Cordelia's site; any other is text.
private func noteText(_ markdown: String) -> AttributedString {
    let options = AttributedString.MarkdownParsingOptions(
        allowsExtendedAttributes: false, interpretedSyntax: .inlineOnlyPreservingWhitespace,
        failurePolicy: .returnPartiallyParsedIfPossible)
    guard var text = try? AttributedString(markdown: markdown, options: options) else { return AttributedString(markdown) }
    let refused = text.runs.filter { run in run.link.map { !noteLinkAllowed($0) } ?? false }.map { $0.range }
    for range in refused { text[range].link = nil }
    return text
}

private struct NoteBlockView: View {
    let block: NoteBlock
    let scale: Double

    var body: some View {
        switch block {
        case .heading(let level, let text):
            Text(noteText(text)).font(sized(level <= 2 ? 14 : 13, scale, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true).padding(.top, 4)
        case .item(let depth, let mark, let text):
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(mark).font(sized(13, scale)).foregroundColor(.secondary)
                Text(noteText(text)).font(sized(13, scale)).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, CGFloat(depth) * 16 * scale)
        case .paragraph(let text):
            Text(noteText(text)).font(sized(13, scale)).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        case .code(let lines):
            Text(lines.joined(separator: "\n")).font(sized(12, scale, design: .monospaced)).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.05)))
        }
    }
}

private struct ReleaseView: View {
    let release: Release
    let state: ReleaseState
    let scale: Double
    let zone: TimeZone

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(release.name).font(sized(14, scale, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 12)
                if !state.rawValue.isEmpty {
                    let tint: Color = state == .installed ? .green : .orange
                    Text(state.rawValue)
                        .font(sized(10, scale)).foregroundColor(tint)
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .background(Capsule().fill(tint.opacity(0.15)))
                        .fixedSize()
                }
            }
            let day = releaseDay(release.published, zone: zone)
            if !day.isEmpty { Text(day).font(sized(12, scale)).foregroundColor(.secondary) }
            ForEach(Array(noteBlocks(release.body).enumerated()), id: \.offset) { _, block in
                NoteBlockView(block: block, scale: scale)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 10)
            .stroke(state == .installed ? Color.green.opacity(0.55) : Color.primary.opacity(0.12)))
    }
}

struct ReleaseNotesView: View {
    @ObservedObject var store: ReleaseNotesStore
    /// false for a picture of the whole window, which has no scrolling.
    var scrolls = true

    private var list: some View {
        let states = releaseStates(store.releases, installed: store.installed)
        return VStack(alignment: .leading, spacing: 12) {
            if !store.failed.isEmpty {
                Text(store.failed).font(sized(12, store.scale)).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .center).padding(.vertical, 28)
            }
            ForEach(Array(store.releases.enumerated()), id: \.offset) { i, release in
                ReleaseView(release: release, state: states[i], scale: store.scale, zone: store.zone)
            }
        }
        .padding(16)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "doc.text")
                Text(store.asking ? "Asking GitHub…" : (store.failed.isEmpty || !store.releases.isEmpty
                    ? releasesHead(store.releases, installed: store.installed) : "The release notes could not be fetched"))
                    .font(.headline)
                Spacer()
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
                    ZStack {
                        Button("") { store.grow() }.keyboardShortcut("=", modifiers: .command)
                        Button("") { store.scale = 1 }.keyboardShortcut("0", modifiers: .command)
                    }
                    .opacity(0).frame(width: 0, height: 0).accessibilityHidden(true)
                )
                Button { store.ask() } label: { Image(systemName: "arrow.clockwise") }
                    .help("Ask GitHub again")
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            Divider()
            if scrolls { ScrollView { list } } else { list }
            Divider()
            HStack(spacing: 10) {
                Text("From github.com, asked when this window opened. The menu fetches nothing by itself.")
                    .font(.caption).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 12)
                if let page = URL(string: RELEASES_PAGE) {
                    Link("Open on GitHub", destination: page)
                        .help("Opens the releases in your browser")
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
        }
        .frame(minWidth: 520, minHeight: scrolls ? 360 : 0)
    }
}

final class ReleaseNotesWindow: NSObject, NSWindowDelegate {
    static let shared = ReleaseNotesWindow()
    let store = ReleaseNotesStore()
    private var window: NSWindow?

    /// Opens the window and asks GitHub. `installed` is the version of Cordelia this Mac runs.
    func show(installed: String) {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 700),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable],
                             backing: .buffered, defer: false)
            w.title = "Cordelia Release Notes"
            w.isReleasedWhenClosed = false
            w.contentViewController = NSHostingController(rootView: ReleaseNotesView(store: store))
            w.setContentSize(NSSize(width: 640, height: 700))
            w.center()
            w.setFrameAutosaveName("CordeliaReleaseNotes")
            w.delegate = self
            window = w
        }
        store.installed = installed
        store.scale = MessagesStore.savedScale()
        store.ask = { [weak self] in self?.ask() }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        ask()
    }

    private func ask() {
        guard !store.asking else { return }
        store.asking = true
        store.failed = ""
        logAction("click: release-notes")
        fetchReleases { [weak self] answer in
            DispatchQueue.main.async {
                guard let store = self?.store else { return }
                store.asking = false
                switch answer {
                case .list(let list):
                    store.releases = list
                    logAction("  release notes: \(list.count) release(s)")
                case .failed(let why):
                    store.failed = why
                    logAction("  release notes: not fetched")
                }
            }
        }
    }

    func windowWillClose(_ notification: Notification) {
        store.releases = []
        store.failed = ""
    }
}

// ── About Cordelia ───────────────────────────────────────────────────────

struct AboutView: View {
    let about: AboutText
    let notes: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 72, height: 72)
            Text("Cordelia").font(.system(size: 16, weight: .semibold))
            Text("Version \(about.version)").font(.system(size: 12)).textSelection(.enabled)
            VStack(spacing: 3) {
                Text(ABOUT_TAGLINE)
                Text(about.detail).textSelection(.enabled)
            }
            .font(.system(size: 11)).foregroundColor(.secondary).multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            Button("View Release Notes", action: notes)
                .help("Opens Cordelia's release notes in a window. They are fetched from github.com when you click.")
                .padding(.top, 4)
            if let site = URL(string: "https://seeddrill.ai") {
                Link("seeddrill.ai", destination: site).font(.system(size: 11))
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 20)
        .frame(width: 320)
    }
}

final class AboutWindow: NSObject {
    static let shared = AboutWindow()
    private var window: NSWindow?

    /// `cliVersion` is what `cordelia --version` says: "" where there is none to ask.
    func show(cliVersion: String) {
        let view = AboutView(about: aboutText(cliVersion: cliVersion)) {
            logAction("click: view-release-notes")
            ReleaseNotesWindow.shared.show(installed: cliVersion)
        }
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 320, height: 300),
                             styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = "About Cordelia"
            w.isReleasedWhenClosed = false
            window = w
        }
        let host = NSHostingController(rootView: view)
        window?.contentViewController = host
        window?.setContentSize(host.view.fittingSize)
        window?.center()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

// ── Pictures, to look at ─────────────────────────────────────────────────

/// A picture of a view, drawn off the screen.
private func writeImage<V: View>(_ file: String, _ view: V) -> Bool {
    _ = NSApplication.shared
    let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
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

/// A picture of the release notes for a saved answer of GitHub's.
func writeReleaseNotesImage(_ file: String, releases: [Release], installed: String, scale: Double, zone: TimeZone) -> Bool {
    let store = ReleaseNotesStore()
    store.keepsScale = false
    store.scale = scale
    store.zone = zone
    store.installed = installed
    store.releases = releases
    return writeImage(file, ReleaseNotesView(store: store, scrolls: false).frame(width: 640))
}

/// A picture of About Cordelia.
func writeAboutImage(_ file: String, cliVersion: String) -> Bool {
    _ = NSApplication.shared
    return writeImage(file, AboutView(about: aboutText(cliVersion: cliVersion), notes: {}))
}
