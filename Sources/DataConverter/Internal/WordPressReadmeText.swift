//
//  WordPressReadmeText.swift
//  DataConverter
//
//  The string work WordPress.org's readme parser does in PHP: trimming sets of characters, stripping tags,
//  splitting lines and words, cutting a short description.
//
//  Created by David Sherlock on 12/2/26.
//  Copyright © 2026 ArrayPress Limited. MIT licence.
//

import Foundation

/// The string work WordPress.org's readme parser does with PHP's own functions, so the port reads the same.
enum WordPressReadmeText {
    /// The text's lines (PHP's `\R`: `\r\n`, `\n`, `\r` and the Unicode line ends), a leading byte-order mark dropped.
    static func lines(of text: String) -> [String] {
        let body = text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
        return body.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
    }

    /// PHP's `trim($s, $chars)`; by default its whitespace set.
    static func trim(_ s: String, _ chars: String = " \t\n\r\0\u{0B}") -> String {
        let set = Set(chars)
        let start = s.firstIndex { !set.contains($0) } ?? s.endIndex
        let end = s.lastIndex { !set.contains($0) }.map(s.index(after:)) ?? start
        return start < end ? String(s[start..<end]) : ""
    }

    /// The text without HTML tags or comments (PHP's `strip_tags`), trimmed.
    static func stripTags(_ s: String) -> String {
        trim(replacing(replacing(s, #"(?s)<!--.*?(?:-->|$)"#, with: ""), #"<[^>]*>"#, with: ""))
    }

    static func matches(_ s: String, _ pattern: String) -> Bool { firstMatch(s, pattern) != nil }

    /// The first match of `pattern` (its first group when it has one).
    static func firstMatch(_ s: String, _ pattern: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern),
            let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s))
        else { return nil }
        let range = m.numberOfRanges > 1 && m.range(at: 1).location != NSNotFound ? m.range(at: 1) : m.range
        return Range(range, in: s).map { String(s[$0]) }
    }

    static func replacing(_ s: String, _ pattern: String, with template: String) -> String {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return s }
        return re.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: template)
    }

    /// The text as runs of non-space and space, as PHP's `preg_split('/(\s+)/', …, DELIM_CAPTURE)` gives them.
    static func whitespaceSplit(_ s: String) -> [String] {
        var pieces: [String] = []
        var current = ""
        var inSpace: Bool?
        for ch in s {
            let space = ch.isWhitespace
            if let inSpace, inSpace != space {
                pieces.append(current)
                current = ""
            }
            current.append(ch)
            inSpace = space
        }
        if !current.isEmpty || pieces.isEmpty { pieces.append(current) }
        // PHP's split always starts with a word (possibly empty) when the text starts with space.
        if s.first?.isWhitespace == true { pieces.insert("", at: 0) }
        return pieces
    }

    /// A short description cut to `limit` characters as WordPress.org cuts it: at a full stop in the last fifth
    /// when the cut is not at one, else with ` …` after it.
    static func trimCharacters(_ s: String, limit: Int) -> String {
        guard s.count > limit else { return trim(s) }
        var cut = String(s.prefix(limit))
        if cut.last != "." {
            if let stop = cut.lastIndex(of: "."), cut.distance(from: cut.startIndex, to: stop) > Int(0.8 * Double(limit)) {
                cut = String(cut[...stop])
            } else {
                cut += " …"
            }
        }
        return trim(cut)
    }

    /// Markdown and HTML reduced to the words a reader sees: tags and images gone, links to their text, emphasis
    /// and code marks removed, runs of space as one.
    static func plainText(_ markdown: String) -> String {
        var s = stripTags(markdown)
        s = replacing(s, #"!\[[^\]]*\]\([^)]*\)"#, with: "")
        s = replacing(s, #"\[([^\]]*)\]\([^)]*\)"#, with: "$1")
        s = replacing(s, #"(\*\*|__)(.+?)\1"#, with: "$2")
        s = replacing(s, #"(?<![\w*])[*_](?!\s)(.+?)(?<!\s)[*_](?![\w*])"#, with: "$1")
        s = s.replacingOccurrences(of: "`", with: "")
        s = decodeEntities(s)
        return trim(replacing(s, #"\s+"#, with: " "))
    }

    /// The few entities a readme writes.
    static func decodeEntities(_ s: String) -> String {
        [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&#039;", "'"), ("&nbsp;", " "), ("&amp;", "&")]
            .reduce(s) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }

    /// The items of a Markdown list (numbered or bulleted), each with its continuation lines joined, as the
    /// screenshot captions WordPress.org reads from the section's `<li>`s.
    static func listItems(_ markdown: String) -> [String] {
        var items: [String] = []
        for line in markdown.components(separatedBy: "\n") {
            let t = trim(line)
            if let item = firstMatch(t, #"^(?:\d+[.)]|[*+-])\s+(.*)$"#) {
                items.append(item)
            } else if !t.isEmpty, !items.isEmpty {
                items[items.count - 1] += " " + t
            }
        }
        return items.map { trim($0) }
    }
}
