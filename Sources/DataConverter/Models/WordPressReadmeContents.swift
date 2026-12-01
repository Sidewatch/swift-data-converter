//
//  WordPressReadmeContents.swift
//  DataConverter
//
//  A WordPress plugin readme as WordPress.org's parser reads it.
//
//  Created by David Sherlock on 12/2/26.
//  Copyright © 2026 ArrayPress Limited. MIT licence.
//

import Foundation

/// A WordPress plugin readme as WordPress.org's own parser reads it (`WordPressReadme.parse`): the name, the
/// header fields after its cleaning, the short description as the plugin page shows it, the sections, FAQ,
/// screenshot captions and upgrade notices, and what the parser ignored or cut along the way.
public struct WordPressReadmeContents: Equatable, Sendable {
    /// The plugin's name; nil when the readme has no name line (WordPress.org then uses the plugin file's).
    public var name: String?
    /// WordPress.org usernames, a leading `@` dropped.
    public var contributors: [String]
    /// The donate link, as written.
    public var donateLink: String?
    /// The tags WordPress.org keeps: at most five, `plugin` and `wordpress` dropped.
    public var tags: [String]
    /// Tags it drops: `plugin` and `wordpress`, then any past the fifth.
    public var ignoredTags: [String]
    /// "Requires at least", cleaned (`WordPress 6.5 or higher` → `6.5`); nil when absent or ignored.
    public var requires: String?
    /// "Tested up to", cleaned; nil when absent or ignored.
    public var tested: String?
    /// "Requires PHP"; nil when absent or ignored.
    public var requiresPHP: String?
    /// Header values WordPress.org ignored as malformed, by field name (`Tested up to` → `WP latest`).
    public var ignoredValues: [String: String]
    /// "Stable tag", cleaned (`tags/1.2` → `1.2`).
    public var stableTag: String?
    /// The licence's name; a link written into it is split out into ``licenseURI``.
    public var license: String?
    /// The licence's link.
    public var licenseURI: String?
    /// The short description as the plugin page shows it: plain text, at most 150 characters.
    public var shortDescription: String
    /// The short description before it was cut, in characters; nil when it was not cut.
    public var shortDescriptionLength: Int?
    /// Whether there was no short description and the description's first line stands in for it.
    public var shortDescriptionFromDescription: Bool
    /// The sections in the plugin page's order, each as Markdown: Description (with any sections the
    /// parser does not know folded in), Installation, Changelog. FAQ, screenshots and upgrade notices are apart.
    public var sections: [Section]
    /// FAQ text before its first question.
    public var faqIntroduction: String
    /// FAQ questions and answers, in order.
    public var faq: [Entry]
    /// Screenshot captions, the first for `screenshot-1`.
    public var screenshots: [String]
    /// Upgrade notices by version, as plain text.
    public var upgradeNotices: [Entry]

    /// One section: its key (`description`, `installation`, `changelog`), its title as written, its Markdown,
    /// and the words it had when WordPress.org cut it to its limit (nil when it was not cut).
    public struct Section: Equatable, Sendable {
        public var key: String
        public var title: String
        public var markdown: String
        public var wordsBeforeCut: Int?
    }

    /// A heading and its text: an FAQ question and answer, or an upgrade notice's version and notice.
    public struct Entry: Equatable, Sendable {
        public var heading: String
        public var text: String
    }
}
