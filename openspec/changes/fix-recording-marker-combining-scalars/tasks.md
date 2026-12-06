## 0. Preconditions

- [ ] 0.1 EP-03 is merged (`ls recording/schema/samples/expectations.json`). Swift lane: this change edits `NavigationReplay.swift` lines 354-375 and two test files only. It may run next to an in-progress swift-lane change if none touches those files: `for n in $(gh api repos/htl-leo-itp-25-27-4-5BHITM/Indooro/pulls --jq '.[].number'); do gh api repos/htl-leo-itp-25-27-4-5BHITM/Indooro/pulls/$n/files --paginate --jq '.[].filename' | grep -E "NavigationReplay.swift|RecordingMetadataTests|RecordingConformanceTests" && echo "PR $n"; done` prints nothing (checked 2026-12-06 for #433, #436, #444: no hit; #436 touches only `RecordingMetadataPropertyTests.swift`, `RecordingParserPropertyTests.swift`, `property-regressions.json`). Otherwise wait for that PR (lane_notes of EP-105).
- [ ] 0.2 Baseline: `python3 -I recording/conformance/run_conformance.py --check`, `python3 -I -m unittest discover -s recording/conformance -p 'test_*.py'`, `(cd tools/beacon-lab && npm ci --no-audit --no-fund && npx vitest run src/data)` and `docker run --rm -v "$PWD":/w -w /w/swift/indooro-EinkaeuferFinal/Packages/IndooroKit swift:6.2-noble swift test --filter "RecordingMetadataTests|RecordingConformanceTests"` are green.
- [x] 0.3 Is EP-69 merged (`ls swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Tests/IndooroNavigationTests/RecordingMetadataPropertyTests.swift`)? Record the answer: it decides task 3.3.

## 1. Tests and samples first

- [x] 1.1 Create `recording/schema/samples/invalid/v3-truth-marker-combining-scalar.jsonl`: the first four lines of `valid/v3-measured-minimal.jsonl`, then `{"type":"truth","t":1795000002.0,"x":1.5,"y":2.0,"marker":"M5\u0301"}` (JSON escape, ASCII file).
- [x] 1.2 Create `recording/schema/samples/invalid/v3-sync-label-combining-scalar.jsonl`: same four lines, then `{"type":"sync","t":1795000002.0,"label":"sync-5\u0301"}`.
- [x] 1.3 Add both to `recording/schema/samples/expectations.json` (`valid` false, `rule` `marker-grammar` / `sync-label-grammar`, `line` 5, readers `{"swift":"accepts","lab":"accepts"}`), keys sorted like the others.
- [x] 1.4 `recording/conformance/test_conformance.py`: add `test_label_grammar_is_ascii_only` (inline: `M5\u0301`, `M1\u20E3`, `M5\u200D`, `M\uFF15`, `M\u0663`, `M5\n`, `sync-5\u0301` all violate; `M0`, `M999`, `sync-9999` pass) and `test_combining_samples_keep_the_escape` (the two files contain the text `\u0301` and no raw U+0301).
- [x] 1.5 `RecordingMetadataTests.swift`: add the combining cases (`M5\u{301}`, `M1\u{20E3}`, `M12\u{301}`, `M5\u{200D}`, `sync-5\u{301}`, `M5\n`, fullwidth `M\u{FF15}`) as false; `M0`, `M999`, `sync-0`, `sync-9999` true. Expected to fail before 3.1.
- [x] 1.6 `RecordingConformanceTests.swift`: add `testLabelsOfEverySampleFollowTheHelpers` (valid samples: every parsed `truth.marker` and `sync.label` passes the helpers; the two new samples: the label fails). Expected to fail before 3.1.
- [x] 1.7 `scripts/field/test_check_recording_anonymized.py`: add one case asserting `check_lines` rejects `marker` `M5\u0301` and `label` `sync-5\u0301` (already true today; guards the fourth parser).
- [x] 1.8 `tools/beacon-lab/src/data/recordingConformance.test.ts`: add a test importing `invalid/v3-truth-marker-combining-scalar`: `ok` true, issue code `invalid-marker`, one reference with its x/y and `label === undefined`.

## 2. Schema and README

- [x] 2.1 `recording/schema/indooro-recording-3.schema.json`: add `"x-rule": "marker-grammar"` to `$defs.truth.properties.marker` and `"x-rule": "sync-label-grammar"` to `$defs.sync.properties.label`; patterns unchanged.
- [x] 2.2 `recording/README.md`: add both ids to the R5 row list (or a new row R8 if the table is renumbered by then: keep ids unique); one sentence under Conformance that grammar is judged on scalars.

## 3. Swift fix

- [x] 3.1 `NavigationReplay.swift` (`RecordingMetadata`): `isDigits` over `Substring.UnicodeScalarView`/scalar arrays with `0x30...0x39`; `isValidMarker` and `isValidSyncLabel` check the prefix on scalars. No change to `markerLabel`, `syncLabel`, public signatures.
- [x] 3.2 Run `swift test --filter "RecordingMetadataTests|RecordingConformanceTests"` in docker (command of 0.2): green.
- [ ] 3.3 If EP-69 is merged: in `RecordingMetadataPropertyTests.swift` rewrite `p4Combining` so that it expects rejection (drop `markerExpected`/`syncExpected`, both validators must return false for every digit including 9; the oracle check stays), rename `testKnownDefectDigitWithCombiningScalarIsAcceptedAsMarker` (no "KnownDefect") and turn its two `XCTAssertTrue(isValidMarker(...))` into `XCTAssertFalse`; in `Resources/property-regressions.json` set `P4.combining` to `"status": "fixed"` (`expect` is already `pass` by default, keep it) with a reason "fixed by fix-recording-marker-combining-scalars"; run full `swift test` (the executed-test guard in `swift-linux.yaml` must not drop). If EP-69 is not merged: write one line in the PR description naming these edits, and when this change merges first post the same line as a comment on PR #436 (`gh api repos/htl-leo-itp-25-27-4-5BHITM/Indooro/issues/436/comments -f body=...`), because the known-defect test of #436 fails on its next rebase.

## 4. Verification

- [x] 4.1 `python3 -I recording/conformance/run_conformance.py --check` and `python3 -I -m unittest discover -s recording/conformance -p 'test_*.py'`: the new samples report `ok`.
- [x] 4.2 `(cd tools/beacon-lab && npx vitest run src/data)` green.
- [ ] 4.3 Full `swift test` of IndooroKit in docker green. (Lokal: macOS/Xcode) `ios.yaml` macOS job green on the PR.
- [x] 4.4 `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'` (agreement tests include the new samples).
- [x] 4.5 `for f in recording/schema/samples/valid/*.jsonl; do python3 -I scripts/field/check_recording_anonymized.py "$f" || exit 1; done` unchanged; `npx -y @fission-ai/openspec@1.3.1 validate fix-recording-marker-combining-scalars --strict` and `validate --all --strict` pass.
