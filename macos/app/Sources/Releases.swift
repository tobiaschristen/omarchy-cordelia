// Cordelia's release notes, for the window that About Cordelia opens.
//
// The notes are the releases of seed-drill/cordelia-node, as GitHub lists
// them. They are asked for only when a person opens that window or asks again
// in it: the menu fetches nothing by itself. The request names no person and
// no device, and carries nothing of this Mac but what any request to GitHub
// does.
//
// Nothing here touches AppKit or the network, so it runs headless in the
// tests: the window (ReleaseNotesWindow.swift) does the asking.

import Foundation

/// Where the list comes from, and the page a person can open in its place.
let RELEASES_API = "https://api.github.com/repos/seed-drill/cordelia-node/releases?per_page=30"
let RELEASES_PAGE = "https://github.com/seed-drill/cordelia-node/releases"

struct Release {
    /// "v0.2.0-alpha.27"
    let tag: String
    /// Its title, or its tag where it has none.
    let name: String
    /// When it was published, in RFC 3339.
    let published: String
    /// Its notes, in Markdown.
    let body: String
}

/// The releases in GitHub's answer, newest first as it lists them, without
/// drafts. nil where the answer is no list.
func releases(json: Any?) -> [Release]? {
    guard let list = json as? [Any] else { return nil }
    var out: [Release] = []
    for case let r as JSON in list {
        guard let tag = r["tag_name"] as? String, !tag.isEmpty, r["draft"] as? Bool != true else { continue }
        let name = (r["name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? tag
        out.append(Release(tag: plain(tag), name: plain(name), published: r["published_at"] as? String ?? "",
                           body: r["body"] as? String ?? ""))
    }
    return out
}

/// How a release stands beside the version this Mac runs.
enum ReleaseState: String {
    case newer = "Newer than yours"
    case installed = "Installed"
    case older = ""
}

/// Each release's state, where the version this Mac runs is among them. All
/// are `older`, which says nothing, where it is not.
func releaseStates(_ list: [Release], installed: String) -> [ReleaseState] {
    guard !installed.isEmpty, let at = list.firstIndex(where: { $0.tag == installed || $0.tag == "v" + installed }) else {
        return list.map { _ in .older }
    }
    return list.indices.map { $0 < at ? .newer : ($0 == at ? .installed : .older) }
}

/// The line over the list.
func releasesHead(_ list: [Release], installed: String) -> String {
    guard !list.isEmpty else { return "No release is listed" }
    guard !installed.isEmpty else { return list.count == 1 ? "1 release" : "\(list.count) releases" }
    let newer = releaseStates(list, installed: installed).filter { $0 == .newer }.count
    if !list.contains(where: { $0.tag == installed || $0.tag == "v" + installed }) {
        return "This Mac runs \(installed), which is not among these releases"
    }
    if newer == 0 { return "This Mac runs the newest release, \(installed)" }
    return (newer == 1 ? "1 release is" : "\(newer) releases are") + " newer than yours, \(installed)"
}

// ── The notes as blocks ──────────────────────────────────────────────────

/// One block of a release's notes. The text of each is Markdown still, with
/// its inline marks: the window reads those.
enum NoteBlock: Equatable {
    case heading(level: Int, text: String)
    /// A list's item: how deep it sits, its mark ("•", or "1."), and its text.
    case item(depth: Int, mark: String, text: String)
    case paragraph(String)
    case code([String])
}

private let NUMBERED = try! NSRegularExpression(pattern: #"^(\d{1,3})[.)] +(.*)$"#)

/// A release's notes as blocks: headings, lists, paragraphs and code. It is
/// the Markdown that release notes use, and no more of it: a table or a
/// quote comes out as a paragraph, as it was written.
func noteBlocks(_ body: String) -> [NoteBlock] {
    var blocks: [NoteBlock] = []
    var paragraph: [String] = []
    var code: [String]? = nil
    var fence = ""
    func endParagraph() {
        if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: " "))) }
        paragraph = []
    }
    for raw in body.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
        let line = raw.replacingOccurrences(of: "\t", with: "    ")
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if code != nil {
            if trimmed.hasPrefix(fence) && trimmed.drop(while: { $0 == fence.first }).isEmpty {
                blocks.append(.code(code ?? []))
                code = nil
            } else {
                code?.append(line)
            }
            continue
        }
        if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
            endParagraph()
            fence = String(trimmed.prefix(while: { $0 == trimmed.first }))
            code = []
            continue
        }
        if trimmed.isEmpty {
            endParagraph()
            continue
        }
        let hashes = trimmed.prefix(while: { $0 == "#" }).count
        if (1...6).contains(hashes), trimmed.dropFirst(hashes).hasPrefix(" ") {
            endParagraph()
            blocks.append(.heading(level: hashes, text: trimmed.dropFirst(hashes).trimmingCharacters(in: .whitespaces)))
            continue
        }
        let depth = line.prefix(while: { $0 == " " }).count / 2
        if let first = trimmed.first, "-*+".contains(first), trimmed.dropFirst().hasPrefix(" ") {
            endParagraph()
            blocks.append(.item(depth: depth, mark: "•", text: trimmed.dropFirst(2).trimmingCharacters(in: .whitespaces)))
            continue
        }
        let whole = NSRange(trimmed.startIndex..., in: trimmed)
        if let m = NUMBERED.firstMatch(in: trimmed, range: whole),
           let n = Range(m.range(at: 1), in: trimmed), let rest = Range(m.range(at: 2), in: trimmed) {
            endParagraph()
            blocks.append(.item(depth: depth, mark: "\(trimmed[n]).", text: String(trimmed[rest])))
            continue
        }
        // A line that goes on from an item above it belongs to that item.
        if paragraph.isEmpty, line.hasPrefix("  "), case .item(let d, let mark, let text)? = blocks.last {
            blocks[blocks.count - 1] = .item(depth: d, mark: mark, text: text + " " + trimmed)
            continue
        }
        paragraph.append(trimmed)
    }
    if let open = code { blocks.append(.code(open)) }
    endParagraph()
    return blocks
}

/// Whether a link in the notes may be clicked: only https, and only to
/// GitHub or to Cordelia's own site. Any other is shown as text.
func noteLinkAllowed(_ url: URL) -> Bool {
    guard url.scheme == "https", let host = url.host?.lowercased() else { return false }
    return host == "github.com" || host == "seeddrill.ai" || host == "www.seeddrill.ai"
}

/// "23 Dec 2026", from a release's time. "" where it has none.
func releaseDay(_ published: String, zone: TimeZone) -> String {
    guard let at = parseTime(published) else { return "" }
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = zone
    f.dateFormat = "d MMM yyyy"
    return f.string(from: at)
}

// ── The dump ─────────────────────────────────────────────────────────────

/// The window as text, for the tests: each release, its state, and its notes block by block.
func dumpReleases(_ list: [Release], installed: String, zone: TimeZone) -> String {
    var out = ["window: Cordelia Release Notes", "head: " + releasesHead(list, installed: installed)]
    let states = releaseStates(list, installed: installed)
    for (release, state) in zip(list, states) {
        out.append("────")
        out.append(joined([release.name, releaseDay(release.published, zone: zone), state.rawValue.isEmpty ? "" : "[\(state.rawValue)]"], "  |  "))
        for block in noteBlocks(release.body) {
            switch block {
            case .heading(let level, let text): out.append("    " + String(repeating: "#", count: level) + " " + text)
            case .item(let depth, let mark, let text): out.append("    " + String(repeating: "    ", count: depth) + mark + " " + text)
            case .paragraph(let text): out.append("    " + text)
            case .code(let lines):
                out.append("    code:")
                out += lines.map { "        " + $0 }
            }
        }
    }
    out.append("────")
    out.append("foot: From github.com, asked when this window opened. The menu fetches nothing by itself.")
    out.append("button: Open on GitHub   {-> open-url \(RELEASES_PAGE)}")
    return out.joined(separator: "\n") + "\n"
}
