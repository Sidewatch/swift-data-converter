# WordPress readme rules

What WordPress.org does with a plugin's `readme.txt`, as `WordPressReadme` follows it. The source is the plugin
directory's own parser and Markdown class in `WordPress/wordpress.org` (`plugin-directory/readme/class-parser.php`,
`class-validator.php` and `class-markdown.php`, read at commit 3b2b38e9, 13 Nov 2026), with the handbook pages
"How Your Readme.txt Works" and "Plugin Assets" for what the code does not show. Re-read those files before
changing a rule here; the tests in `WordPressReadmeTests` pin each one.

## Reading the file

- Lines split on any line end (`\r\n`, `\n`, `\r`); a UTF-8 byte-order mark is dropped.
- **The name** is the first line that is not blank, trimmed of `#`, `=` and spaces, so `=== Name ===` and `# Name`
  both work. If that line is a header field, there is no name line (the plugin file's `Plugin Name` is used). If it
  is the template's own `Plugin Name`, the next line under 50 bytes that is not a field is the name. A line of only
  `=` or `-` under it (a GitHub-style underline) is dropped.
- **Header fields** follow: `Name: value` lines, blank lines among them allowed. The name is lowercased and trimmed
  of spaces, `*` and `-`; the value trimmed of spaces, `*`, `-`, `<` and `>`. A line starting `#` or `=` is never a
  field. Eleven names are read: `Contributors`, `Donate link`, `Tags`, `Requires at least` (or `Requires`), `Tested up
  to` (or `Tested`), `Requires PHP`, `Stable tag`, `License`, `License URI`. An unknown name is skipped, unless a
  blank line came before it: then the fields have ended and that line starts the short description.
- **Cleaning:**
  - Tags: comma-separated; `plugin` and `wordpress` dropped; the first five kept.
  - Requires at least: `WordPress`, `WP`, `or higher`, `and above` and `+` removed (any case), a `-beta` suffix
    dropped; kept only as `x.y` or `x.y.z` (one digit after the first dot), else ignored.
  - Tested up to: the same with `WordPress` and `WP` removed.
  - Requires PHP: kept only as `x.y` or `x.y.z`.
  - Contributors: comma-separated, a leading `@` dropped (WordPress.org also drops names that are not accounts,
    which a local preview cannot check).
  - Stable tag: quotes and a `tags/` prefix dropped, anything but letters, digits, `_`, `.` and `-` removed, a
    leading `.` read as `0.`.
  - License: a link written into it (`GPLv2 - https://…`) becomes the License URI when there is none.
- **The short description** is every line after the fields up to the first line starting `==` or `##`, joined with
  spaces. The page shows it as plain text (Markdown and HTML removed), cut to 150 characters: when the cut does not
  end on a full stop, it ends at the last full stop past 120 characters, else ` …` is added. With no short
  description, the description's first line stands in.
- **Sections** start at a line starting `==`, or `##` but not `###`. The title is trimmed of `#`, `=` and spaces; its
  key is lowercased with `_` for spaces: `description`, `installation`, `faq`, `screenshots`, `changelog`,
  `upgrade_notice`, `other_notes`, and the aliases `frequently_asked_questions`, `change_log`, `screenshot`. Any
  other section joins Description, under its own title as a third-level heading. Text before the first section
  (after the short description) is not shown. With no Description, the short description (uncut) is the
  description.
- **Length:** each section is cut at 2,500 words, Changelog and FAQ at 5,000, with ` …` after the cut.
- **FAQ:** its questions are the lines starting `#` or `=` (any number of them), unless no line does, when lines
  wholly in `**bold**` are; text before the first question is shown before the questions; a repeated question keeps
  the later answer. Lines inside an old-style backtick block (a line starting with its only backtick, up to the next
  line with an odd number of backticks) are never questions.
- **Screenshots:** the section's list items are the captions of `screenshot-1`, `screenshot-2`… The images live in
  the plugin's `assets` folder on WordPress.org (lowercase names; png or jpg, the sample readme adds jpeg and gif;
  up to 10 MB), localised as `screenshot-1-de.png`.
- **Upgrade Notice:** read like the FAQ, one notice per version, plain text; shown in WordPress's update screens,
  not on the plugin page.

## Rendering a section

- `<code>…</code>` and `<pre><code>…</code></pre>` written as HTML become Markdown code.
- A backtick span starting a line (after spaces) becomes an indented code block, each of its lines indented: a line
  that is only `` `define( 'X', true );` `` shows as a code block.
- `= Heading =` (spaces inside the signs) anywhere becomes a fourth-level heading.
- The Markdown is PHP Markdown Extra. A single line break is kept as a line break.
- The HTML is then filtered to `a` (href, title, rel), `blockquote`, `br`, `p`, `code`, `pre`, `em`, `strong`, `ul`,
  `ol`, `dl`, `dt`, `dd`, `li`, `h3`, `h4`. So images are not shown, nor tables (their words stay), nor first-,
  second-, fifth- and sixth-level headings (their words stay), nor rules; HTML comments are removed.
- A YouTube or Vimeo link alone on a line is embedded (and anything else WordPress embeds by default); VideoPress
  through `[wpvideo ID]`.
- The plugin page shows, in order: the name, the short description, Description, Screenshots, Installation, FAQ,
  Changelog.

## What a local preview cannot do

- Check contributors are WordPress.org accounts, or a `Tested up to` against the current WordPress release.
- Embed videos (a preview loads nothing from the network: it says what would be embedded).
- Read the plugin file's own headers (`Version`, and since WordPress 5.8 its `Requires at least` and `Requires PHP`).

## Not followed exactly

- Triple-backtick and tilde fences are kept as code blocks; WordPress.org's backtick trick mangles them.
- A table's cells are shown as lines of words, one row a line; WordPress.org's filter leaves the words run together.
- A section that appears twice is joined with a blank line; WordPress.org runs the two together.
