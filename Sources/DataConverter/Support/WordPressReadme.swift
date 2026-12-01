//
//  WordPressReadme.swift
//  DataConverter
//
//  A WordPress plugin readme (`readme.txt`) read as WordPress.org reads it, and laid out as Markdown the way the
//  plugin page shows it.
//
//  Created by David Sherlock on 12/2/26.
//  Copyright © 2026 ArrayPress Limited. MIT licence.
//

import Foundation
import FoundationExtensions

/// A WordPress plugin readme, read by a port of WordPress.org's own parser (``parse(_:)``) and laid out as one
/// Markdown document in the plugin page's order (``markdown(from:screenshot:)``): the name, the short description
/// as the page shows it, the header fields as a table, then Description, Screenshots, Installation, Frequently Asked
/// Questions, Changelog, and the upgrade notices. Where WordPress.org cuts or ignores something (a short
/// description past 150 characters, a sixth tag, a version it cannot read, a section past its word limit) the page
/// says so in a line of its own, so a readme can be checked before it is published.
public enum WordPressReadme {

    /// Whether `text` reads as a WordPress readme: its first line that is not blank is a name between equals signs
    /// (`=== My Plugin ===`), or its opening lines hold two or more of the header fields WordPress.org reads
    /// (`Stable tag:`, `Tested up to:`…). Reads only the start of the text, so it is cheap to ask of any document.
    public static func recognises(_ text: String) -> Bool {
        let lines = WordPressReadmeText.lines(of: String(text.prefix(4096))).filter { !WordPressReadmeText.trim($0).isEmpty }
        guard let first = lines.first else { return false }
        let t = WordPressReadmeText.trim(first)
        if t.hasPrefix("==="), t.hasSuffix("==="), !WordPressReadmeText.trim(t, "= \t").isEmpty { return true }
        return lines.prefix(20).filter { WordPressReadmeParser.possibleHeader($0, onlyValid: true) != nil }.count >= 2
    }

    /// The readme as WordPress.org's parser reads it.
    public static func parse(_ text: String) -> WordPressReadmeContents {
        var parser = WordPressReadmeParser(text)
        return parser.parse()
    }

    /// The readme laid out as one Markdown document the way the plugin page shows it. `screenshot(n)` is the path
    /// (relative to the readme) of the image for the `n`th screenshot caption, when the host has one to show.
    public static func markdown(from text: String, screenshot: (Int) -> String? = { _ in nil }) -> String {
        let readme = parse(text)
        var out: [String] = []
        out += heading(readme)
        out += fields(readme)
        for section in readme.sections where section.key == "description" { out += sectionBlock(section) }
        out += screenshots(readme.screenshots, image: screenshot)
        for section in readme.sections where section.key == "installation" { out += sectionBlock(section) }
        out += faq(readme)
        for section in readme.sections where section.key == "changelog" { out += sectionBlock(section) }
        out += upgradeNotices(readme.upgradeNotices)
        return out.joined(separator: "\n")
    }

    // MARK: - Parts

    /// The name, then the short description and any note about it.
    private static func heading(_ r: WordPressReadmeContents) -> [String] {
        var out = ["# " + escaped(r.name ?? "Plugin name"), ""]
        if r.name == nil { out += [note("No plugin name line: WordPress.org takes the name from the plugin's main file."), ""] }
        if !r.shortDescription.isEmpty { out += [escaped(r.shortDescription), ""] }
        if let length = r.shortDescriptionLength {
            out += [note("WordPress.org shows the first 150 characters of the short description; this one has \(length.grouped)."), ""]
        }
        if r.shortDescriptionFromDescription {
            out += [note("No short description: WordPress.org uses the description's first line."), ""]
        }
        return out
    }

    /// The header fields as a table, in the order the readme standard lists them; ignored values said as such.
    private static func fields(_ r: WordPressReadmeContents) -> [String] {
        func ignored(_ field: String) -> String? { r.ignoredValues[field].map { "*ignored: \(escaped($0))*" } }
        func link(_ s: String) -> String { s.hasPrefix("http://") || s.hasPrefix("https://") ? "<\(s)>" : escaped(s) }
        var rows: [(String, String)] = []
        if !r.contributors.isEmpty { rows.append(("Contributors", escaped(r.contributors.joined(separator: ", ")))) }
        if let donate = r.donateLink { rows.append(("Donate link", link(donate))) }
        if !r.tags.isEmpty || !r.ignoredTags.isEmpty {
            let dropped = r.ignoredTags.isEmpty ? "" : " *(ignored: \(escaped(r.ignoredTags.joined(separator: ", "))))*"
            rows.append(("Tags", escaped(r.tags.joined(separator: ", ")) + dropped))
        }
        if let v = r.requires ?? ignored("Requires at least") { rows.append(("Requires at least", v)) }
        if let v = r.tested ?? ignored("Tested up to") { rows.append(("Tested up to", v)) }
        if let v = r.requiresPHP ?? ignored("Requires PHP") { rows.append(("Requires PHP", v)) }
        if let v = r.stableTag, !v.isEmpty { rows.append(("Stable tag", escaped(v))) }
        if let v = r.license, !v.isEmpty { rows.append(("License", escaped(v))) }
        if let v = r.licenseURI { rows.append(("License URI", link(v))) }
        guard !rows.isEmpty else { return [] }
        return ["| Field | Value |", "| --- | --- |"] + rows.map { "| \($0.0) | \($0.1) |" } + [""]
    }

    /// A section under its title, with a note when WordPress.org cut it.
    private static func sectionBlock(_ s: WordPressReadmeContents.Section) -> [String] {
        var out = ["## " + s.title, "", WordPressReadmeMarkdown.transform(s.markdown), ""]
        if let words = s.wordsBeforeCut {
            let limit = WordPressReadmeParser.wordLimit(s.key)
            out += [note("WordPress.org shows the first \(limit.grouped) words of this section; it has \(words.grouped)."), ""]
        }
        return out
    }

    /// The screenshot captions, numbered as the images are, each with its image when the host has it.
    private static func screenshots(_ captions: [String], image: (Int) -> String?) -> [String] {
        guard !captions.isEmpty else { return [] }
        var out = ["## Screenshots", ""]
        for (i, caption) in captions.enumerated() {
            out += ["**\(i + 1).** " + WordPressReadmeMarkdown.transform(caption), ""]
            if let path = image(i + 1) { out += ["![Screenshot \(i + 1)](\(path.replacingOccurrences(of: " ", with: "%20")))", ""] }
        }
        return out
    }

    /// The FAQ: its text before the first question, then each question under its own heading.
    private static func faq(_ r: WordPressReadmeContents) -> [String] {
        guard !r.faq.isEmpty || !r.faqIntroduction.isEmpty else { return [] }
        var out = ["## Frequently Asked Questions", ""]
        if !r.faqIntroduction.isEmpty { out += [WordPressReadmeMarkdown.transform(r.faqIntroduction), ""] }
        for entry in r.faq {
            out += ["### " + escaped(entry.heading), ""]
            if !entry.text.isEmpty { out += [WordPressReadmeMarkdown.transform(entry.text), ""] }
        }
        return out
    }

    /// The upgrade notices, which WordPress shows in its update screens rather than on the plugin page.
    private static func upgradeNotices(_ notices: [WordPressReadmeContents.Entry]) -> [String] {
        guard !notices.isEmpty else { return [] }
        var out = ["## Upgrade Notice", "", note("Shown in WordPress's update screens, not on the plugin page."), ""]
        for notice in notices { out += ["### " + escaped(notice.heading), "", WordPressReadmeMarkdown.transform(notice.text), ""] }
        return out
    }

    // MARK: - Text

    /// An italic line saying what WordPress.org does with the readme.
    private static func note(_ text: String) -> String { "*\(text)*" }

    /// Plain text made safe to place in Markdown: its Markdown characters escaped.
    static func escaped(_ text: String) -> String {
        var out = ""
        for ch in text {
            if "\\`*_[]<>#|".contains(ch) { out.append("\\") }
            out.append(ch)
        }
        return out
    }
}
