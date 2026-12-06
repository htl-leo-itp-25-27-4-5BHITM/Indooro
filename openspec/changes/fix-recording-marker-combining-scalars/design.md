## Context

`isDigits(_ text: Substring, maxCount:)` is `!text.isEmpty && text.count <= maxCount && text.allSatisfy { $0 >= "0" && $0 <= "9" }` on `Character`. A `Character` is an extended grapheme cluster: `5` + U+0301 is one `Character`, ordered by Unicode collation between "0" and "9", so it passes and counts as one position. `M5` + U+0301 therefore validates although it is two scalars after `M` that are not both ASCII digits. After `9` the cluster sorts above "9" and is rejected (hence "not after digit 9"). The schema regex works on code points and ASCII-only classes, so Python and JavaScript reject.

## Goals / Non-goals

- Goal: Swift helpers equal the schema regex for every input; one shared sample per grammar proves it for all three parsers.
- Non-goals: see proposal "Not in this change".

## Decisions

1. **Compare scalars, keep signatures.** `isValidMarker`: `let s = text.unicodeScalars`; `s.first == "M"` and the remaining scalars are 1...3 and each `0x30...0x39`. `isValidSyncLabel`: prefix `sync-` as scalar array of 5, then 1...4 ASCII digits. `isDigits` takes `String.UnicodeScalarView.SubSequence` (private helper, no caller outside the enum). Alternative `text.range(of: pattern, options: .regularExpression)`: rejected, `NSRegularExpression` `$` and `[0-9]` semantics on Linux Foundation add a trap surface (trailing `\n`) for no gain. Alternative `Character.isASCII && isNumber`: rejected, still grapheme based.
2. **Trailing newline and other scalars.** The scalar comparison rejects `M5\n` (the Python runner handles `$` before a trailing newline in `_pattern_matches`, the JS regex has no such case). Tests include it.
3. **Shared samples, two files.** One line violation each, line 5 of an otherwise valid `v3-measured-minimal`-shaped file (session, layout, two measurements, then the offending line), `"marker":"M5\u0301"` on a `truth` line without `kind`, `"label":"sync-5\u0301"` on a `sync` line. `expectations.json`: `valid: false`, `rule: marker-grammar` / `sync-label-grammar`, `line: 5`, readers `swift: accepts`, `lab: accepts` (both readers accept the file; Lab warns and drops the label). The invalid sample set test "violates one rule only" holds.
4. **Rule ids.** The two patterns have no `x-rule`, so a violation would be named by schema path and `test_every_rule_has_an_invalid_sample` would reject a sample naming it. Adding the annotations is a schema edit that changes no validation result; this is the only schema change.
5. **Swift checks the helpers against the samples.** `RecordingConformanceTests` gets a test: for every `valid/` sample every parsed `truth.marker` and `sync.label` satisfies the helpers; for the two new samples the offending value does not. This ties the helper to the same files Python and Lab use, without making the decoder validate (README ownership: Swift checks behaviour, Python owns patterns).
6. **Lab.** One test: the marker sample imports `ok` with an `invalid-marker` warning, the reference keeps its position, `label` undefined. No Lab code change (verified: `/^M[0-9]{1,3}$/.test("M5\u0301")` is `false`).

## Error cases

None new: helpers return `false`. A trap is impossible (no force unwrap, no conversion).

## Risks

- Another planner or EP-69 implementer edits the same test and entry: whoever merges second resolves; the flip touches `p4Combining`, one test and one JSON entry (task 3.3).
- Editors may normalise U+0301 in files: samples use the JSON escape; a test reads the file and asserts the raw text contains `\u0301`.

## Migration

None. Stored recordings are unaffected (the recorder never produced such labels).

## Open questions for the team

- Should `NavigationRecordLine.parse` reject or drop a `truth.marker` that fails the grammar (today it accepts and keeps the string)? Left as is; it changes the reader ownership rule of `recording/README.md`.
