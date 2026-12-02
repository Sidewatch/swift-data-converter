# Audit log

Last full audit: **17 Sep 2026** — every source file covered by the MECHANICAL checks below (build warnings, tests,
dead-code and risk-pattern scans, docs drift); line-by-line logic review was targeted at the areas changed since
5 Sep 2026, not the whole tree. Nothing needs re-scanning unless it changed after that date. Add a dated line under *History* when you audit again, and keep the
*Known non-issues* list current so the next pass skips them.

## What a full audit checks

1. `swift build` warnings (none allowed except those listed under known non-issues) and `swift test` green.
2. Dead code: every `func`/type/property declared once and referenced nowhere in the app or the family
   (`grep -w` across `*.swift` AND non-Swift files — selectors and MCP names live in strings). Protocol
   requirements, `override`s, `@objc` actions and public API are NOT dead because Sidewatch does not call them.
3. Risky patterns: `Timer` without `invalidate`, `addObserver(forName:)` without `removeObserver`, `as!`, `try!`
   outside literal regexes, `fatalError` outside `init?(coder:)`, `print(` outside harnesses, TODO/FIXME left behind.
4. Docs drift: every name in CLAUDE.md's module map exists; AGENTS.md mirrors CLAUDE.md; README Usage matches the API.

## Result on 17 Sep 2026

- Build: clean. Tests: green.
- Nothing to fix in this package.

## Logic review — 18 Sep 2026 (every source and test file, line by line)

Nothing to fix. Checked: `CSVTokenizer`'s quoted and unquoted states (a doubled quote inside quotes,
a CR LF pair ending one row, a last field with no terminator), `DataConverter`'s conversions and
`JSONFormatter`'s round trip, the byte-size and grouping extensions.

## Known non-issues (do not "fix" these again)

- None recorded.

## History

- 17 Sep 2026 — full audit (app + all 20 libraries), Claude with David.
- 18 Sep 2026 — logic review (every source and test file, line by line), Claude with David.
- 22 Sep 2026 — `CellOrder` moved in from Sidewatch (`Support/CellOrder.swift`; the CSV viewer and the database grid share it), made public, first tests written (`CellOrderTests`).
- 22 Sep 2026 — `DotEnv` added (`Support/`), `DotEnvTests`.
- 23 Sep 2026 — `DotEnv.replacingValue(in:line:with:)` (the .env table's in-place edits write through it).
- 24 Sep 2026 — `CSVEdit` (`Support/`) and `CSVTokenizer.fieldRanges(in:)` (the CSV table's in-place cell edits); `CSVEditTests`, nine tests; mutant: a field start not reset after a delimiter fails five.
- 25 Sep 2026 — `JSONEdit` (site by path, typed encoder), `YAMLEdit` (the YAML encoder), `StructuredEdit` (the shared vocabulary and escaper); `JSONEditTests`, `YAMLEditTests`.
- 9 Oct 2026 — corrupt-input pass (`HostileInputTests`). Fixed: `JSONEdit`'s scanner followed nesting down the
  stack — 100,000 `[` overflowed it (signal 11 in the test process) — and now refuses a document past 256
  levels (`Scanner.maxDepth`), the limit `JSONStructure` already had. Checked and sound: `JSONStructure` on the
  same input, `PropertyListStructure` on a binary plist whose only array contains itself (Foundation refuses it),
  `JupyterNotebook` on cells and outputs holding the wrong types.
- 27 Oct 2026 — a table's rows as text: `TableText` (CSV through `CSVEdit.encoded`, TSV, a Markdown table, JSON keeping
  each `TableCell`'s type), `ColumnNames`, `JQPath`. The converter's own CSV writer now quotes with `CSVEdit.encoded`
  too (one rule, where there were three), and `parseCSV` names repeated headers with `ColumnNames`, which fixes `id`,
  `id_2`, `id` coming out with two `id_2`. Tests: `TableTextTests`, `ColumnNamesTests`, `JQPathTests`. Mutants, each run
  and restored: CSV fields unquoted, TSV unquoted, Markdown pipes unescaped, numeric columns not right-aligned, JSON
  keys left repeated, infinity written as a number, the taken suffix not skipped, a jq keyword left bare, a non-ASCII
  letter taken as a bare name — all caught.
- 2 Dec 2026 — `WordPressReadme` (`Support/`) over `Internal/` WordPressReadmeParser, WordPressReadmeText and
  WordPressReadmeMarkdown: a port of WordPress.org's plugin readme parser read at wordpress.org 3b2b38e9, every rule
  and its source in `Docs/WordPressReadme.md`. `WordPressReadmeTests` (23 tests); mutants, each run and restored: the
  tag limit, the field-reading stop, section aliases, the backtick code trick, the HTML filter, kept line breaks, the
  150-character cut, other sections folded into Description — all caught. Not followed, and said in the document:
  triple-backtick fences, tables, repeated sections.
- 13 Nov 2026 — review. Fixed: `S:` with a declared length past the input reserved that many bytes and aborted (`PHPSerializedParser.readEscapedBody` reserves no more than the bytes left); `DotEnv.replacingValue` replaced only the first line of a value quoted over several, and dropped the CR of a bare value in a CRLF file. Three tests, each failing against the code before.
