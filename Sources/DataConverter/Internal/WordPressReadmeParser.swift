//
//  WordPressReadmeParser.swift
//  DataConverter
//
//  WordPress.org's plugin readme parser, ported: the name, the header fields, the short description, the
//  sections, the FAQ, screenshots and upgrade notices.
//
//  Created by David Sherlock on 12/2/26.
//  Copyright © 2026 ArrayPress Limited. MIT licence.
//

import Foundation

/// WordPress.org's plugin readme parser, ported step for step from the plugin directory's `Readme\Parser`
/// (`wordpress.org/public_html/wp-content/plugins/plugin-directory/readme/class-parser.php`, read at
/// 3b2b38e9, 13 Nov 2026), so a preview shows what the plugin page will: what it reads, cleans, folds, cuts
/// and ignores. What needs WordPress.org itself (checking contributors are real accounts, the core version a
/// `Tested up to` may name) is left out.
struct WordPressReadmeParser {
    /// The sections the plugin page knows, in the order it shows them.
    static let expectedSections = ["description", "installation", "faq", "screenshots", "changelog", "upgrade_notice", "other_notes"]
    /// Other names for them.
    static let sectionAliases = ["frequently_asked_questions": "faq", "change_log": "changelog", "screenshot": "screenshots"]
    /// The header fields read, by the name written (lowercased) → the field.
    static let validHeaders = [
        "tested": "tested", "tested up to": "tested", "requires": "requires", "requires at least": "requires",
        "requires php": "requires_php", "tags": "tags", "contributors": "contributors", "donate link": "donate_link",
        "stable tag": "stable_tag", "license": "license", "license uri": "license_uri",
    ]
    /// Tags WordPress.org drops.
    static let ignoredTags: Set<String> = ["plugin", "wordpress"]
    /// The most words a section keeps; Changelog and FAQ keep more.
    static func wordLimit(_ section: String) -> Int { section == "changelog" || section == "faq" ? 5000 : 2500 }

    private var lines: [String]
    private var position = 0
    private var result = WordPressReadmeContents(
        name: nil, contributors: [], donateLink: nil, tags: [], ignoredTags: [], requires: nil, tested: nil, requiresPHP: nil,
        ignoredValues: [:], stableTag: nil, license: nil, licenseURI: nil, shortDescription: "", shortDescriptionLength: nil,
        shortDescriptionFromDescription: false, sections: [], faqIntroduction: "", faq: [], screenshots: [], upgradeNotices: [])

    init(_ text: String) {
        lines = WordPressReadmeText.lines(of: text)
    }

    /// The readme, read.
    mutating func parse() -> WordPressReadmeContents {
        readName()
        readHeaders(collectHeaders())
        let shortDescription = readShortDescription()
        readSections(collectSections(), shortDescription: shortDescription)
        return result
    }

    // MARK: - The queue of lines

    private mutating func shift() -> String? {
        guard position < lines.count else { return nil }
        defer { position += 1 }
        return lines[position]
    }

    private mutating func unshift(_ line: String) {
        lines.insert(line, at: position)
    }

    private mutating func firstNonWhitespace() -> String {
        while let line = shift() {
            if !WordPressReadmeText.trim(line).isEmpty { return line }
        }
        return ""
    }

    // MARK: - Name

    /// The first line that is not blank, stripped of `#`, `=` and spaces; none when it is a header field; the
    /// next short line when it is the template's own `Plugin Name`. A GitHub-style `===` or `---` line under it
    /// is dropped.
    private mutating func readName() {
        let first = firstNonWhitespace()
        result.name = WordPressReadmeText.stripTags(WordPressReadmeText.trim(first, "#= \t\0\u{0B}"))
        if Self.possibleHeader(first, onlyValid: true) != nil {
            unshift(first)
            result.name = nil
        }
        if position < lines.count, WordPressReadmeText.trim(lines[position], "=-").isEmpty { position += 1 }
        if result.name?.lowercased() == "plugin name" {
            result.name = nil
            let line = firstNonWhitespace()
            if line.utf8.count < 50, Self.possibleHeader(line, onlyValid: true) == nil {
                result.name = WordPressReadmeText.stripTags(WordPressReadmeText.trim(line, "#= \t\0\u{0B}"))
            } else {
                unshift(line)
            }
        }
    }

    // MARK: - Header fields

    /// `Name: value` lines until one that is not, blank lines among them allowed; an unknown name after a blank
    /// line ends them (it is the short description), an unknown one before is skipped.
    private mutating func collectHeaders() -> [String: String] {
        var headers: [String: String] = [:]
        var line: String? = firstNonWhitespace()
        var lastLineWasBlank = false
        while let current = line {
            if let (key, value) = Self.possibleHeader(current, onlyValid: false) {
                if let field = Self.validHeaders[key] {
                    headers[field] = value
                } else if lastLineWasBlank {
                    break
                }
                lastLineWasBlank = false
            } else if current.isEmpty {
                lastLineWasBlank = true
            } else {
                break
            }
            line = shift()
        }
        if let line { unshift(line) }
        return headers
    }

    /// A line as `(name, value)` when it has a colon and does not start with `#` or `=`: the name lowercased and
    /// trimmed of ` \t*-`, the value trimmed of ` \t*-<>`. With `onlyValid`, only a name WordPress.org reads.
    static func possibleHeader(_ line: String, onlyValid: Bool) -> (String, String)? {
        guard let colon = line.firstIndex(of: ":"), !line.hasPrefix("#"), !line.hasPrefix("=") else { return nil }
        let key = WordPressReadmeText.trim(String(line[..<colon]), " \t*-\r\n").lowercased()
        let value = WordPressReadmeText.trim(String(line[line.index(after: colon)...]), " \t*-\r\n<>")
        if onlyValid, validHeaders[key] == nil { return nil }
        return (key, value)
    }

    /// The fields, cleaned as WordPress.org cleans them.
    private mutating func readHeaders(_ headers: [String: String]) {
        func present(_ field: String) -> String? { headers[field].flatMap { $0.isEmpty ? nil : $0 } }
        if let tags = present("tags") { readTags(tags) }
        if let raw = present("requires") {
            result.requires = Self.cleanVersion(raw, phrases: ["WordPress", "WP", "or higher", "and above", "+"])
            if result.requires == nil { result.ignoredValues["Requires at least"] = raw }
        }
        if let raw = present("tested") {
            result.tested = Self.cleanVersion(raw, phrases: ["WordPress", "WP"])
            if result.tested == nil { result.ignoredValues["Tested up to"] = raw }
        }
        if let raw = present("requires_php") {
            let trimmed = WordPressReadmeText.trim(raw)
            if WordPressReadmeText.matches(trimmed, #"^\d+(\.\d+){1,2}$"#) {
                result.requiresPHP = trimmed
            } else {
                result.ignoredValues["Requires PHP"] = raw
            }
        }
        if let raw = present("contributors") {
            result.contributors = raw.split(separator: ",").map { WordPressReadmeText.trim(String($0)) }
                .map { $0.hasPrefix("@") ? String($0.drop { $0 == "@" }) : $0 }.filter { !$0.isEmpty }
        }
        if let raw = present("stable_tag") { result.stableTag = Self.cleanStableTag(raw) }
        result.donateLink = present("donate_link")
        readLicense(present("license"), uri: present("license_uri"))
    }

    /// Comma-separated, trimmed, `plugin` and `wordpress` dropped, five kept.
    private mutating func readTags(_ raw: String) {
        var tags = raw.split(separator: ",").map { WordPressReadmeText.trim(String($0)) }.filter { !$0.isEmpty }
        result.ignoredTags = tags.filter { Self.ignoredTags.contains($0) }
        tags.removeAll { Self.ignoredTags.contains($0) }
        if tags.count > 5 {
            result.ignoredTags += tags[5...]
            tags = Array(tags.prefix(5))
        }
        result.tags = tags
    }

    /// A licence with a link in it (`GPLv2 - https://…`) and no `License URI` gives the link to the URI.
    private mutating func readLicense(_ license: String?, uri: String?) {
        var license = license
        var uri = uri
        let edges = " -*\t\n\r()<>"
        if let text = license, uri == nil, let url = WordPressReadmeText.firstMatch(text, #"(https?://\S+)"#) {
            uri = WordPressReadmeText.trim(url, edges)
            license = WordPressReadmeText.trim(text.replacingOccurrences(of: url, with: ""), edges)
        }
        result.license = license.map(WordPressReadmeText.stripTags)
        result.licenseURI = uri
    }

    /// A WordPress version with `phrases` removed (any case) and any `-beta` suffix dropped, when what is left is
    /// `x.y` or `x.y.z`; nil otherwise, which WordPress.org ignores.
    static func cleanVersion(_ raw: String, phrases: [String]) -> String? {
        var version = WordPressReadmeText.trim(raw)
        for phrase in phrases { version = version.replacingOccurrences(of: phrase, with: "", options: .caseInsensitive) }
        version = String(WordPressReadmeText.trim(version).split(separator: "-", omittingEmptySubsequences: false).first ?? "")
        return WordPressReadmeText.matches(version, #"^\d+\.\d(\.\d+)?$"#) ? version : nil
    }

    /// Quotes, a `tags/` prefix and anything but letters, digits, `_`, `.` and `-` removed; a leading `.` reads as `0.`.
    static func cleanStableTag(_ raw: String) -> String {
        var tag = WordPressReadmeText.trim(WordPressReadmeText.trim(raw), "\"'")
        tag = WordPressReadmeText.replacing(tag, #"(?i)^/?tags/"#, with: "")
        tag = WordPressReadmeText.replacing(tag, #"(?i)[^a-z0-9_.-]"#, with: "")
        return tag.hasPrefix(".") ? "0" + tag : tag
    }

    // MARK: - Short description

    /// The lines after the fields, up to the first `==` or `##` heading, joined with spaces.
    private mutating func readShortDescription() -> String {
        var text = ""
        while let line = shift() {
            let trimmed = WordPressReadmeText.trim(line)
            if trimmed.isEmpty { continue }
            if trimmed.hasPrefix("==") || trimmed.hasPrefix("##") {
                unshift(line)
                break
            }
            text += line + " "
        }
        return WordPressReadmeText.trim(text)
    }

    // MARK: - Sections

    /// The rest by section: a line starting `==`, or `##` but not `###`, starts one; its name lowercased with
    /// `_` for spaces and aliased; a name the page does not know goes to Other Notes under its own title.
    private mutating func collectSections() -> [String: String] {
        var sections: [String: String] = [:]
        var current = ""
        var name = ""
        func finish() {
            guard !name.isEmpty else { return }
            let piece = WordPressReadmeText.trim(current)
            sections[name] = [sections[name], piece].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n\n")
        }
        while let line = shift() {
            let trimmed = WordPressReadmeText.trim(line)
            if trimmed.isEmpty {
                current += "\n"
                continue
            }
            let chars = Array(trimmed)
            if trimmed.hasPrefix("==") || (trimmed.hasPrefix("##") && chars.count > 2 && chars[2] != "#") {
                finish()
                current = ""
                let title = WordPressReadmeText.trim(line, "#= \t")
                var key = title.lowercased().replacingOccurrences(of: " ", with: "_")
                key = Self.sectionAliases[key] ?? key
                if !Self.expectedSections.contains(key) {
                    current += "### \(title)\n\n"
                    key = "other_notes"
                }
                name = key
                continue
            }
            current += line + "\n"
        }
        finish()
        return sections.filter { !WordPressReadmeText.trim($0.value).isEmpty }
    }

    /// Description (the short description when there is none, Other Notes after it), the upgrade notices taken
    /// out, every section cut to its word limit, the FAQ read as questions, the screenshots as captions.
    private mutating func readSections(_ collected: [String: String], shortDescription: String) {
        var sections = collected
        if sections["description"] == nil { sections["description"] = shortDescription }
        if let notes = sections.removeValue(forKey: "other_notes") {
            sections["description"] = [sections["description"] ?? "", notes].filter { !$0.isEmpty }.joined(separator: "\n\n")
        }
        if let notices = sections.removeValue(forKey: "upgrade_notice") {
            result.upgradeNotices = Self.parseSection(notices).filter { !$0.heading.isEmpty }
                .map { .init(heading: WordPressReadmeText.stripTags($0.heading), text: WordPressReadmeText.stripTags($0.text)) }
        }
        var cut: [String: Int] = [:]
        for (key, text) in sections {
            let (kept, words) = Self.trimWords(text, limit: Self.wordLimit(key))
            sections[key] = kept
            if kept != text { cut[key] = words }
        }
        if let faq = sections.removeValue(forKey: "faq") {
            let entries = Self.parseSection(faq)
            result.faqIntroduction = entries.first { $0.heading.isEmpty }?.text ?? ""
            result.faq = entries.filter { !$0.heading.isEmpty }
        }
        if let screenshots = sections.removeValue(forKey: "screenshots") {
            result.screenshots = WordPressReadmeText.listItems(screenshots)
        }
        readShortDescription(shortDescription, description: sections["description"] ?? "")
        result.sections = ["description", "installation", "changelog"].compactMap { key in
            guard let text = sections[key], !text.isEmpty else { return nil }
            return .init(key: key, title: Self.title(key), markdown: text, wordsBeforeCut: cut[key])
        }
    }

    /// The plain text the page shows under the name: the short description (the description's first line when
    /// there is none) with its Markdown and HTML removed, cut to 150 characters.
    private mutating func readShortDescription(_ written: String, description: String) {
        var text = written
        if text.isEmpty, let first = description.split(separator: "\n").first(where: { !WordPressReadmeText.trim(String($0)).isEmpty }) {
            text = String(first)
            result.shortDescriptionFromDescription = true
        }
        let plain = WordPressReadmeText.plainText(text)
        let shown = WordPressReadmeText.trimCharacters(plain, limit: 150)
        result.shortDescription = shown
        if shown != plain, !result.shortDescriptionFromDescription { result.shortDescriptionLength = plain.count }
    }

    /// The page's title for a section key.
    static func title(_ key: String) -> String {
        switch key {
        case "description": "Description"
        case "installation": "Installation"
        case "changelog": "Changelog"
        case "faq": "Frequently Asked Questions"
        case "screenshots": "Screenshots"
        default: "Upgrade Notice"
        }
    }

    // MARK: - Words

    /// The text cut to `limit` words, ` …` after it, as WordPress.org counts (whitespace runs between words), and
    /// the words it had.
    static func trimWords(_ text: String, limit: Int) -> (String, Int) {
        let pieces = WordPressReadmeText.whitespaceSplit(text)
        let words = pieces.filter { !WordPressReadmeText.trim($0).isEmpty }.count
        guard pieces.count >= limit * 2 else { return (text, words) }
        return (pieces.prefix(limit * 2).joined() + " …", words)
    }

    // MARK: - Questions and notices

    /// A section read as headings and their text, as WordPress.org reads the FAQ and the upgrade notices: lines
    /// starting `#` or `=` are the headings when any line does (outside a backtick block), else whole lines in
    /// `**bold**`; text before the first heading has an empty heading. A later repeat of a heading replaces its text.
    static func parseSection(_ text: String) -> [WordPressReadmeContents.Entry] {
        let lines = text.components(separatedBy: "\n")
        let trimmed = lines.map { WordPressReadmeText.trim($0) }
        let inCode = backtickBlocks(trimmed)
        let headingStyle = trimmed.indices.contains { i in
            !trimmed[i].isEmpty && !inCode[i] && (trimmed[i].hasPrefix("#") || trimmed[i].hasPrefix("="))
        }
        var entries: [WordPressReadmeContents.Entry] = []
        var key = ""
        var value = ""
        func store() {
            let text = WordPressReadmeText.trim(value)
            if let i = entries.firstIndex(where: { $0.heading == key }) {
                entries[i].text = text
            } else {
                entries.append(.init(heading: key, text: text))
            }
        }
        for (i, line) in lines.enumerated() {
            let t = trimmed[i]
            if t.isEmpty { value += "\n"; continue }
            if inCode[i] { value += line + "\n"; continue }
            let isHeading =
                headingStyle ? (t.hasPrefix("#") || t.hasPrefix("=")) : (t.hasPrefix("**") && t.hasSuffix("**") && t.count >= 4)
            if isHeading {
                if !value.isEmpty { store() }
                value = ""
                key = WordPressReadmeText.trim(line, String(t.first!) + " \t")
                continue
            }
            value += line + "\n"
        }
        if !key.isEmpty || !value.isEmpty { store() }
        return entries
    }

    /// Which lines sit inside an old-style backtick block: one opens on a line starting with its only backtick and
    /// closes on the next line with an odd number of them; one never closed is not a block.
    static func backtickBlocks(_ trimmed: [String]) -> [Bool] {
        var inCode = Array(repeating: false, count: trimmed.count)
        var i = 0
        while i < trimmed.count {
            let t = trimmed[i]
            if t.hasPrefix("`"), t.filter({ $0 == "`" }).count == 1 {
                var close = i + 1
                while close < trimmed.count, trimmed[close].filter({ $0 == "`" }).count % 2 == 0 { close += 1 }
                if close < trimmed.count {
                    for j in (i + 1)...close { inCode[j] = true }
                    i = close
                }
            }
            i += 1
        }
        return inCode
    }
}
