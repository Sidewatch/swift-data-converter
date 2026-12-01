//
//  WordPressReadmeTests.swift
//  DataConverterTests
//
//  A WordPress readme read by the port of WordPress.org's parser, rule by rule, and laid out as the plugin page.
//
//  Created by David Sherlock on 12/2/26.
//  Copyright © 2026 ArrayPress Limited. MIT licence.
//

import XCTest

@testable import DataConverter

final class WordPressReadmeTests: XCTestCase {
    private func parse(_ s: String) -> WordPressReadmeContents { WordPressReadme.parse(s) }
    private func md(_ s: String) -> String { WordPressReadme.markdown(from: s) }

    // MARK: - Recognising

    func testItRecognisesAReadme() {
        XCTAssertTrue(WordPressReadme.recognises("=== Tidy Widgets ===\nStable tag: 1.0\n"))
        XCTAssertTrue(WordPressReadme.recognises("\u{FEFF}\n\n  === Name ===  \n"), "a BOM and blank lines first")
        XCTAssertTrue(WordPressReadme.recognises("=== Name ===\r\nStable tag: 1.0\r\n"), "CRLF")
        XCTAssertTrue(WordPressReadme.recognises("Contributors: sam\nStable tag: 1.0\n\nA plugin."), "no name line, two fields")
        XCTAssertFalse(WordPressReadme.recognises("# Name\n\nA Markdown README."))
        XCTAssertFalse(WordPressReadme.recognises("Notes\nLicense: MIT\n"), "one field is not enough")
        XCTAssertFalse(WordPressReadme.recognises("Just some notes.\n=== not a name line ===\n"))
        XCTAssertFalse(WordPressReadme.recognises("=========\n"))
        XCTAssertFalse(WordPressReadme.recognises(""))
        XCTAssertTrue(WordPressReadme.recognises("=== N ===\n" + String(repeating: "word ", count: 2_000_000)), "reads from the start")
    }

    // MARK: - The name

    func testTheNameLine() {
        XCTAssertEqual(parse("=== Tidy Widgets ===\n").name, "Tidy Widgets")
        XCTAssertEqual(parse("# Tidy Widgets\n").name, "Tidy Widgets", "Markdown style")
        XCTAssertEqual(parse("Tidy Widgets\n============\nStable tag: 1.0\n").name, "Tidy Widgets", "GitHub underline dropped")
        XCTAssertEqual(parse("Tidy Widgets\n============\nStable tag: 1.0\n").stableTag, "1.0")
        XCTAssertEqual(parse("=== Plugin Name ===\nTidy Widgets\nStable tag: 1.0\n").name, "Tidy Widgets", "the template's placeholder")
        let nameless = parse("Contributors: sam\nStable tag: 1.0\n")
        XCTAssertNil(nameless.name, "a field first: no name line")
        XCTAssertEqual(nameless.contributors, ["sam"], "and the field is still read")
        XCTAssertTrue(md("Contributors: sam\nStable tag: 1.0\n").contains("*No plugin name line"))
    }

    // MARK: - Header fields

    func testHeaderFieldsAreReadAsWordPressOrgReadsThem() {
        let r = parse(
            """
            === N ===
            * Contributors: @sam, examplecorp
            Tested: 6.7-beta2
            Requires: WordPress 6.5 or higher
            Version: 9.9

            Requires PHP: 8.1
            Stable tag: 'tags/1.2.3'
            License: GPLv2 or later - https://www.gnu.org/licenses/gpl-2.0.html
            Donate link: <https://example.com/give>

            Short.
            """)
        XCTAssertEqual(r.contributors, ["sam", "examplecorp"], "a bullet and an @ dropped")
        XCTAssertEqual(r.tested, "6.7", "the short alias, a -beta suffix dropped")
        XCTAssertEqual(r.requires, "6.5", "'WordPress' and 'or higher' dropped")
        XCTAssertEqual(r.requiresPHP, "8.1", "read past a blank line inside the fields")
        XCTAssertEqual(r.stableTag, "1.2.3", "quotes and tags/ dropped")
        XCTAssertEqual(r.license, "GPLv2 or later")
        XCTAssertEqual(r.licenseURI, "https://www.gnu.org/licenses/gpl-2.0.html", "a link in the licence is its URI")
        XCTAssertEqual(r.donateLink, "https://example.com/give", "the autolink's <> dropped")
        XCTAssertEqual(r.shortDescription, "Short.")
    }

    func testAnUnknownFieldAfterABlankLineIsTheShortDescription() {
        let r = parse("=== N ===\nStable tag: 1.0\n\nNote: keeps widgets tidy.\n\n== Description ==\nBody\n")
        XCTAssertEqual(r.shortDescription, "Note: keeps widgets tidy.")
    }

    func testTagsKeepFiveAndDropPluginAndWordPress() {
        let r = parse("=== N ===\nTags: plugin, wordpress, a, b, c, d, e, f\n")
        XCTAssertEqual(r.tags, ["a", "b", "c", "d", "e"])
        XCTAssertEqual(r.ignoredTags, ["plugin", "wordpress", "f"])
        XCTAssertTrue(md("=== N ===\nTags: plugin, a\n").contains("| Tags | a *(ignored: plugin)* |"))
    }

    func testVersionsWordPressOrgCannotReadAreIgnoredAndSaid() {
        let r = parse("=== N ===\nTested up to: latest\nRequires PHP: PHP 8.1\nRequires at least: 6\n")
        XCTAssertNil(r.tested)
        XCTAssertNil(r.requiresPHP)
        XCTAssertNil(r.requires, "x.y at least")
        XCTAssertEqual(r.ignoredValues, ["Tested up to": "latest", "Requires PHP": "PHP 8.1", "Requires at least": "6"])
        XCTAssertTrue(md("=== N ===\nTested up to: latest\n").contains("| Tested up to | *ignored: latest* |"))
    }

    func testAStableTagStartingWithADotReadsAsZero() {
        XCTAssertEqual(WordPressReadmeParser.cleanStableTag(".9"), "0.9")
        XCTAssertEqual(WordPressReadmeParser.cleanStableTag("trunk"), "trunk")
    }

    // MARK: - The short description

    func testTheShortDescriptionIsPlainTextOnOneLine() {
        let r = parse("=== N ===\nStable tag: 1.0\n\n**Fast** [tidy](https://example.com) widgets\nfor `you`.\n\n== Description ==\nBody\n")
        XCTAssertEqual(r.shortDescription, "Fast tidy widgets for you.")
    }

    func testALongShortDescriptionIsCutAsWordPressOrgCutsIt() {
        let atStop = String(repeating: "word ", count: 25) + "end. " + String(repeating: "more ", count: 10)  // a stop at 129
        let a = parse("=== N ===\n\n\(atStop)\n")
        XCTAssertTrue(a.shortDescription.hasSuffix("end."), "cut at a full stop in the last fifth: \(a.shortDescription)")
        XCTAssertEqual(a.shortDescriptionLength, WordPressReadmeText.trim(atStop).count)
        let noStop = String(repeating: "word ", count: 40)
        let b = parse("=== N ===\n\n\(noStop)\n")
        // As PHP does it: the first 150 characters as they are (here ending in a space), then " …".
        XCTAssertEqual(b.shortDescription, String(noStop.prefix(150)) + " …")
        XCTAssertTrue(md("=== N ===\n\n\(noStop)\n").contains("shows the first 150 characters of the short description; this one has 199."))
    }

    func testWithoutAShortDescriptionTheDescriptionsFirstLineStandsIn() {
        let r = parse("=== N ===\nStable tag: 1.0\n\n== Description ==\n\nFirst line here.\nSecond.\n")
        XCTAssertEqual(r.shortDescription, "First line here.")
        XCTAssertTrue(r.shortDescriptionFromDescription)
    }

    // MARK: - Sections

    func testSectionsFollowThePagesOrderWithAliasesAndOtherNotesFolded() {
        let out = md(
            """
            === N ===

            Short.

            == Change Log ==
            * Fixed.
            ## Description
            The body.
            == Credits ==
            Thanks.
            == Screenshot ==
            1. The list.
            == Frequently Asked Questions ==
            = Why? =
            Because.
            == Installation ==
            Upload it.
            == Upgrade Notice ==
            = 1.0 =
            Upgrade now.
            """)
        let order = [
            "## Description", "### Credits", "## Screenshots", "## Installation", "## Frequently Asked Questions", "## Changelog",
            "## Upgrade Notice",
        ]
        let positions = order.map { out.range(of: "\n" + $0 + "\n")?.lowerBound }
        XCTAssertFalse(positions.contains(nil), "every heading present\n\(out)")
        XCTAssertEqual(positions.compactMap { $0 }, positions.compactMap { $0 }.sorted(), "in the page's order\n\(out)")
        XCTAssertTrue(out.contains("Shown in WordPress's update screens"))
    }

    func testWithoutADescriptionTheShortDescriptionIsIt() {
        XCTAssertEqual(parse("=== N ===\n\nA tidy plugin.\n\n== Installation ==\nUpload.\n").sections.first?.markdown, "A tidy plugin.")
    }

    func testASectionPastItsWordLimitIsCutAndSaid() {
        let long = (1...2600).map { "w\($0)" }.joined(separator: " ")
        let r = parse("=== N ===\n\nShort.\n\n== Description ==\n\(long)\n")
        let description = r.sections.first { $0.key == "description" }
        XCTAssertEqual(description?.wordsBeforeCut, 2600)
        // As PHP joins it: 5,000 pieces, words and the spaces between, the last a space, then " …".
        XCTAssertTrue(description?.markdown.hasSuffix("w2500  …") == true, String(description?.markdown.suffix(12) ?? ""))
        XCTAssertTrue(
            md("=== N ===\n\nShort.\n\n== Description ==\n\(long)\n").contains("first 2,500 words of this section; it has 2,600."))
        let changelog = (1...4000).map { "w\($0)" }.joined(separator: " ")
        XCTAssertNil(
            parse("=== N ===\n\n== Changelog ==\n\(changelog)\n").sections.first { $0.key == "changelog" }?.wordsBeforeCut, "5,000 there")
    }

    // MARK: - FAQ, screenshots, upgrade notices

    func testFAQQuestions() {
        let r = parse(
            """
            === N ===

            == FAQ ==
            Read this first.
            = Does it work? =
            Yes.
            `
            = not a question =
            `
            = Does it work? =
            Still yes.
            """)
        XCTAssertEqual(r.faqIntroduction, "Read this first.")
        XCTAssertEqual(r.faq.map(\.heading), ["Does it work?"], "a repeat replaces the answer")
        XCTAssertEqual(r.faq.first?.text, "Still yes.")
        let bold = parse("=== N ===\n\n== FAQ ==\n**Why bold?**\nBecause no = or # line.\n")
        XCTAssertEqual(bold.faq.map(\.heading), ["Why bold?"])
        let block = WordPressReadmeParser.parseSection("= Q =\n`\n= inside a block =\n`")
        XCTAssertEqual(block.map(\.heading), ["Q"], "a backtick block holds no questions")
    }

    func testScreenshotCaptionsAndTheirImages() {
        let text = "=== N ===\n\n== Screenshots ==\n1. The list\n   of events.\n2. A **profile**.\n"
        XCTAssertEqual(parse(text).screenshots, ["The list of events.", "A **profile**."])
        let out = WordPressReadme.markdown(from: text) { $0 == 1 ? "assets/screenshot-1.png" : nil }
        XCTAssertTrue(out.contains("**1.** The list of events.\n\n![Screenshot 1](assets/screenshot-1.png)"), out)
        XCTAssertFalse(out.contains("Screenshot 2]"))
    }

    // MARK: - What the plugin page renders

    func testOldStyleBacktickLinesAreCodeBlocks() {
        let t = WordPressReadmeMarkdown.transform("Add this:\n\n`define( 'TIDY', true );`\n\nDone.")
        XCTAssertTrue(t.contains("\n    define( 'TIDY', true );\n"), t)
        XCTAssertTrue(WordPressReadmeMarkdown.transform("<code>a &lt; b</code>").contains("a < b"))
    }

    func testEqualsHeadingsAreFourthLevel() {
        XCTAssertTrue(WordPressReadmeMarkdown.transform("= 1.0 =\n* Fixed.").contains("#### 1.0\n"))
    }

    func testTheFilterDropsWhatThePageNeverShows() {
        let t = WordPressReadmeMarkdown.transform(
            """
            # Big
            ##### Small
            ### Kept

            ![shot](a.png) <span>hi</span> <strong>ok</strong> <https://example.com> <!-- note -->

            ---

            | A | B |
            | --- | --- |
            | 1 | 2 |
            """)
        XCTAssertTrue(t.contains("Big") && !t.contains("# Big"), t)
        XCTAssertTrue(t.contains("Small") && !t.contains("#####"))
        XCTAssertTrue(t.contains("### Kept"))
        XCTAssertFalse(t.contains("![shot]"))
        XCTAssertFalse(t.contains("<span>"))
        XCTAssertTrue(t.contains("hi"))
        XCTAssertTrue(t.contains("<strong>ok</strong>"))
        XCTAssertTrue(t.contains("<https://example.com>"), "an autolink is not a tag")
        XCTAssertFalse(t.contains("note"))
        XCTAssertFalse(t.contains("---"))
        XCTAssertTrue(t.contains("A B") && t.contains("1 2") && !t.contains("|"), "a table's cells as lines\n\(t)")
    }

    func testEmbedsAreSaidInWords() {
        XCTAssertEqual(
            WordPressReadmeMarkdown.transform("https://www.youtube.com/watch?v=abc"),
            "*Embedded on WordPress.org:* <https://www.youtube.com/watch?v=abc>")
        XCTAssertTrue(WordPressReadmeMarkdown.transform("[wpvideo Ab12Cd]").contains("VideoPress video Ab12Cd"))
        XCTAssertTrue(WordPressReadmeMarkdown.transform("[vimeo https://vimeo.com/123]").contains("<https://vimeo.com/123>"))
        XCTAssertEqual(WordPressReadmeMarkdown.transform("https://example.com/page"), "https://example.com/page", "not a video host")
    }

    func testASingleLineBreakIsKept() {
        XCTAssertEqual(WordPressReadmeMarkdown.transform("Line one\nLine two\n\nNext"), "Line one  \nLine two\n\nNext")
        XCTAssertEqual(WordPressReadmeMarkdown.transform("```\na\nb\n```"), "```\na\nb\n```", "not in a fence")
    }

    func testAFenceIsLeftAlone() {
        XCTAssertTrue(
            WordPressReadmeMarkdown.transform("```\n= not a heading =\n<span>x</span>\n```").contains("= not a heading =\n<span>x</span>"))
    }

    // MARK: - Whole readmes

    func testCRLFReadmesReadTheSame() {
        let text = "=== N ===\nTags: a, b\nStable tag: 1.0\n\nShort.\n\n== Description ==\nBody\nmore\n\n== FAQ ==\n= Q =\nA\n"
        XCTAssertEqual(md(text.replacingOccurrences(of: "\n", with: "\r\n")), md(text))
    }

    func testTheNameDescriptionAndFieldsLeadThePage() {
        let out = md("=== Tidy Widgets ===\nContributors: sam\nLicense URI: https://example.com/l\n\nKeeps | things tidy.\n")
        XCTAssertTrue(
            out.hasPrefix("# Tidy Widgets\n\nKeeps \\| things tidy.\n\n| Field | Value |\n| --- | --- |\n| Contributors | sam |\n"), out)
        XCTAssertTrue(out.contains("| License URI | <https://example.com/l> |"))
    }
}
