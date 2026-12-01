//
//  WordPressReadmeMarkdown.swift
//  DataConverter
//
//  A readme section's Markdown made to read as WordPress.org renders it: its Markdown pass, then the HTML its
//  filter keeps.
//
//  Created by David Sherlock on 12/2/26.
//  Copyright © 2026 ArrayPress Limited. MIT licence.
//

import Foundation

/// A readme section's text turned into Markdown that renders as the plugin page does. WordPress.org runs its own
/// Markdown class (`class-markdown.php`: PHP Markdown Extra after two tricks) and then filters the HTML to a short
/// list of tags (`Parser::filter_text`); a renderer that runs plain Markdown would show things the page never
/// does. In order:
/// - `<code>` and `<pre><code>` written as HTML become backtick code;
/// - any backtick span that starts a line becomes an indented code block, the old bbPress way (so a line that is
///   only `` `define( 'X', true );` `` is a code block, not inline code);
/// - `= Heading =` anywhere becomes a fourth-level heading;
/// - the filter's cuts: images, HTML comments, tags outside its list (`a`, `blockquote`, `br`, `p`, `code`, `pre`,
///   `em`, `strong`, the lists, `h3`, `h4`), first-, second-, fifth- and sixth-level headings (their words stay as a
///   line), horizontal rules, and tables (their cells stay as lines of text);
/// - a video link on a line of its own (and the `[youtube]`, `[vimeo]` and `[wpvideo]` shortcodes), which the page
///   embeds, said as such, since a preview loads nothing from the network;
/// - a single line break kept as a line break, as the plugin page keeps it.
/// Triple-backtick and tilde fences are left as code blocks throughout.
enum WordPressReadmeMarkdown {
    /// The tags WordPress.org's filter keeps in a readme section.
    static let allowedTags: Set<String> = [
        "a", "blockquote", "br", "p", "code", "pre", "em", "strong", "ul", "ol", "dl", "dt", "dd", "li", "h3", "h4",
    ]
    /// Hosts whose links WordPress embeds when one stands on a line by itself (its default oEmbed providers that
    /// play video or sound).
    static let embedHosts = [
        "youtube.com", "youtu.be", "vimeo.com", "videopress.com", "video.wordpress.com", "wordpress.tv", "dailymotion.com",
        "dai.ly", "ted.com", "tiktok.com", "soundcloud.com", "spotify.com", "mixcloud.com", "kickstarter.com", "flickr.com",
        "animoto.com", "cloudup.com", "smugmug.com", "speakerdeck.com", "pocketcasts.com", "amazon.com",
    ]

    /// `text` (a section, an FAQ answer, an upgrade notice) as Markdown that renders as the plugin page shows it.
    static func transform(_ text: String) -> String {
        let normalised = WordPressReadmeText.trim(text).replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(
            of: "\r", with: "\n")
        let pieces = fenced(normalised).map { piece -> String in
            guard !piece.isFence else { return piece.text }
            var s = htmlCode(piece.text)
            s = backtickBlocks(s)
            s = equalsHeadings(s)
            return filtered(s)
        }
        return hardBreaks(WordPressReadmeText.trim(pieces.joined(separator: "\n")))
    }

    // MARK: - Fences

    /// The text as runs of fenced code (``` or ~~~, kept as they are) and the rest.
    private static func fenced(_ text: String) -> [(text: String, isFence: Bool)] {
        var pieces: [(String, Bool)] = []
        var current: [String] = []
        var fence: String?
        for line in text.components(separatedBy: "\n") {
            let t = WordPressReadmeText.trim(line)
            let marker = t.hasPrefix("```") ? "```" : t.hasPrefix("~~~") ? "~~~" : nil
            if fence == nil, let marker {
                if !current.isEmpty { pieces.append((current.joined(separator: "\n"), false)) }
                current = [line]
                fence = marker
            } else if let open = fence, t.hasPrefix(open) {
                current.append(line)
                pieces.append((current.joined(separator: "\n"), true))
                current = []
                fence = nil
            } else {
                current.append(line)
            }
        }
        if !current.isEmpty { pieces.append((current.joined(separator: "\n"), fence != nil)) }
        return pieces
    }

    // MARK: - The Markdown class's tricks

    /// `<pre><code>…</code></pre>` and `<code>…</code>` as backtick code, their entities decoded.
    static func htmlCode(_ s: String) -> String {
        replaceMatches(s, #"(?s)(<pre><code>|<code>)(.*?)(</code></pre>|</code>)"#) { groups in
            let code = WordPressReadmeText.decodeEntities(groups[2].replacingOccurrences(of: "<br />", with: ""))
            return groups[1] == "<pre><code>" ? "`\n\(code)\n`" : "`\(code)`"
        }
    }

    /// A backtick span that starts a line (after spaces) as an indented code block: each of its lines behind the
    /// span's own indent and four spaces.
    static func backtickBlocks(_ s: String) -> String {
        replaceMatches(s, #"(?s)(^|\n)([ \t]*?)`(.*?)`"#) { groups in
            let indent = groups[2] + "    "
            return groups[1] + groups[3].components(separatedBy: "\n").map { indent + $0 }.joined(separator: "\n")
        }
    }

    /// `= Heading =` (spaces inside the equals signs) as a fourth-level heading on its own line.
    static func equalsHeadings(_ s: String) -> String {
        replaceMatches(s, #"(?m)^[\s]*=[\s]+(.+?)[\s]+="#) { groups in "\n#### \(groups[1])\n" }
    }

    // MARK: - The filter

    /// What the HTML filter leaves, line by line outside code blocks.
    static func filtered(_ s: String) -> String {
        let text = WordPressReadmeText.replacing(s, #"(?s)<!--.*?(?:-->|$)"#, with: "")
        var out: [String] = []
        var lines = text.components(separatedBy: "\n")[...]
        var previousBlank = true
        while let line = lines.popFirst() {
            if isCode(line, afterBlank: previousBlank || isCode(out.last ?? "", afterBlank: false)) {
                out.append(line)
                previousBlank = false
                continue
            }
            if let next = lines.first, line.contains("|"), isTableSeparator(next) {
                out += tableAsText(header: line, rows: &lines)
                previousBlank = false
                continue
            }
            if let kept = filteredLine(line) { out.append(kept) }
            previousBlank = WordPressReadmeText.trim(line).isEmpty
        }
        return out.joined(separator: "\n")
    }

    /// One line through the filter: nil when nothing of it is shown (a rule, a heading's underline).
    private static func filteredLine(_ line: String) -> String? {
        let t = WordPressReadmeText.trim(line)
        if WordPressReadmeText.matches(t, #"^([-*_=])(\s*\1){2,}$"#) { return nil }
        if let embed = embedded(t) { return embed }
        var s = removingImages(line)
        s = removingTags(s)
        if let level = WordPressReadmeText.firstMatch(s, #"^\s*(#{1,6})\s"#)?.count, ![3, 4].contains(level) {
            s = WordPressReadmeText.replacing(s, #"^\s*#{1,6}\s+(.*?)\s*#*\s*$"#, with: "$1")
        }
        return s
    }

    /// Indented code: a tab or four spaces, at the start of a block or after more code.
    private static func isCode(_ line: String, afterBlank: Bool) -> Bool {
        afterBlank && (line.hasPrefix("    ") || line.hasPrefix("\t")) && !WordPressReadmeText.trim(line).isEmpty
    }

    /// Images, inline or by reference: the filter drops `<img>`.
    private static func removingImages(_ s: String) -> String {
        WordPressReadmeText.replacing(s, #"!\[[^\]]*\](\([^)]*\)|\[[^\]]*\])"#, with: "")
    }

    /// HTML tags the filter does not keep, removed (their words stay); code spans left alone; autolinks
    /// (`<https://…>`) are not tags.
    private static func removingTags(_ s: String) -> String {
        s.components(separatedBy: "`").enumerated().map { i, part in
            guard i % 2 == 0 else { return part }
            return replaceMatches(part, #"</?([A-Za-z][A-Za-z0-9]*)(?=[\s/>])[^>]*>"#) { groups in
                allowedTags.contains(groups[1].lowercased()) ? groups[0] : ""
            }
        }.joined(separator: "`")
    }

    /// A Markdown table's separator row (`| --- | :-: |`).
    private static func isTableSeparator(_ line: String) -> Bool {
        WordPressReadmeText.matches(line, #"^\s*\|?\s*:?-{3,}:?\s*(\|\s*:?-{3,}:?\s*)*\|?\s*$"#) && line.contains("-")
    }

    /// A table the filter unmakes: each row its cells' words on a line.
    private static func tableAsText(header: String, rows: inout ArraySlice<String>) -> [String] {
        func cells(_ row: String) -> String {
            WordPressReadmeText.trim(row, " \t|").components(separatedBy: "|").map { WordPressReadmeText.trim($0) }
                .filter { !$0.isEmpty }.joined(separator: " ")
        }
        var out = [cells(header)]
        _ = rows.popFirst()  // the separator
        while let row = rows.first, row.contains("|"), !WordPressReadmeText.trim(row).isEmpty {
            out.append(cells(row))
            _ = rows.popFirst()
        }
        return out
    }

    /// A line WordPress.org replaces with an embed, said in words: a video or audio link alone on its line, or the
    /// `[youtube]`, `[vimeo]` or `[wpvideo]` shortcode.
    static func embedded(_ t: String) -> String? {
        if let id = WordPressReadmeText.firstMatch(t, #"^\[wpvideo\s+([^\]\s]+)[^\]]*\]$"#) {
            return "*VideoPress video \(id), embedded on WordPress.org.*"
        }
        let url = WordPressReadmeText.firstMatch(t, #"^\[(?:youtube|vimeo)[\s=]+(\S+?)\]$"#) ?? (t.contains(" ") ? nil : t)
        guard let url, url.hasPrefix("http://") || url.hasPrefix("https://"),
            let host = URL(string: url)?.host?.lowercased(),
            embedHosts.contains(where: { host == $0 || host.hasSuffix("." + $0) })
        else { return nil }
        return "*Embedded on WordPress.org:* <\(url)>"
    }

    // MARK: - Line breaks

    /// A single line break kept: two spaces at the end of a line whose paragraph goes on, outside code.
    static func hardBreaks(_ s: String) -> String {
        let lines = s.components(separatedBy: "\n")
        var out: [String] = []
        var inFence: String?
        var previousBlank = true
        for (i, line) in lines.enumerated() {
            let t = WordPressReadmeText.trim(line)
            if let open = inFence {
                if t.hasPrefix(open) { inFence = nil }
                out.append(line)
                continue
            }
            if t.hasPrefix("```") || t.hasPrefix("~~~") {
                inFence = String(t.prefix(3))
                out.append(line)
                continue
            }
            let code = isCode(line, afterBlank: previousBlank || (i > 0 && isCode(lines[i - 1], afterBlank: true)))
            let next = i + 1 < lines.count ? WordPressReadmeText.trim(lines[i + 1]) : ""
            let continues =
                !t.isEmpty && !next.isEmpty && !code && !t.hasPrefix("#") && !next.hasPrefix("#")
                && !next.hasPrefix("```") && !next.hasPrefix("~~~")
            out.append(continues ? line + "  " : line)
            previousBlank = t.isEmpty
        }
        return out.joined(separator: "\n")
    }

    // MARK: - Regex with a callback

    /// `s` with every match of `pattern` replaced by `replacement(groups)` (group 0 the whole match; a group that
    /// did not take part is "").
    static func replaceMatches(_ s: String, _ pattern: String, _ replacement: ([String]) -> String) -> String {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return s }
        let ns = s as NSString
        var out = ""
        var last = 0
        for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            let groups = (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) }
            out += replacement(groups)
            last = m.range.location + m.range.length
        }
        return out + ns.substring(from: last)
    }
}
