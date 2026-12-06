## 0. Preconditions

- [ ] 0.1 EP-03 is merged (`ls recording/schema/samples/expectations.json`). No `swift`-lane change is in progress (lane_notes: `NavigationReplay.swift`).
- [ ] 0.2 Baseline: `python3 -I recording/conformance/run_conformance.py --check`, `python3 -I -m unittest discover -s recording/conformance -p 'test_*.py'`, `(cd tools/beacon-lab && npm ci --no-audit --no-fund && npx vitest run src/data)` and `docker run --rm -v "$PWD":/w -w /w/swift/indooro-EinkaeuferFinal/Packages/IndooroKit swift:6.2-noble swift test --filter "RecordingMetadataTests|RecordingConformanceTests"` are green.
- [ ] 0.3 Is EP-69 merged (`ls swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Tests/IndooroNavigationTests/RecordingMetadataPropertyTests.swift`)? Record the answer: it decides task 3.3.

## 1. Tests and samples first

- [ ] 1.1 Create `recording/schema/samples/invalid/v3-truth-marker-combining-scalar.jsonl`: the first four lines of `valid/v3-measured-minimal.jsonl`, then `{"type":"truth","t":1795000002.0,"x":1.5,"y":2.0,"marker":"M5́"}` (JSON escape, ASCII file).
- [ ] 1.2 Create `recording/schema/samples/invalid/v3-sync-label-combining-scalar.jsonl`: same four lines, then `{"type":"sync","t":1795000002.0,"label":"sync-5́"}`.
- [ ] 1.3 Add both to `recording/schema/samples/expectations.json` (`valid` false, `rule` `marker-grammar` / `sync-label-grammar`, `line` 5, readers `{"swift":"accepts","lab":"accepts"}`), keys sorted like the others.
- [ ] 1.4 `recording/conformance/test_conformance.py`: add `test_label_grammar_is_ascii_only` (inline: `M5́`, `M1⃣`, `M5‍`, `M５`, `M٣`, `M5\n`, `sync-5́` all violate; `M0`, `M999`, `sync-9999` pass) and `test_combining_samples_keep_the_escape` (the two files contain the text `́` and no raw U+0301).
- [ ] 1.5 `RecordingMetadataTests.swift`: add the combining cases (`M5\u{301}`, `M1\u{20E3}`, `M12\u{301}`, `M5\u{200D}`, `sync-5\u{301}`, `M5\n`, fullwidth `M５`) as false; `M0`, `M999`, `sync-0`, `sync-9999` true. Expected to fail before 3.1.
- [ ] 1.6 `RecordingConformanceTests.swift`: add `testLabelsOfEverySampleFollowTheHelpers` (valid samples: every parsed `truth.marker` and `sync.label` passes the helpers; the two new samples: the label fails). Expected to fail before 3.1.
- [ ] 1.7a `scripts/field/test_check_recording_anonymized.py`: add one case asserting `check_lines` rejects `marker` `M5\u0301` and `label` `sync-5\u0301` (already true today; guards the fourth parser).
- [ ] 1.7 `tools/beacon-lab/src/data/recordingConformance.test.ts`: add a test importing `invalid/v3-truth-marker-combining-scalar`: `ok` true, issue code `invalid-marker`, one reference with its x/y and `label === undefined`.

## 2. Schema and README

- [ ] 2.1 `recording/schema/indooro-recording-3.schema.json`: add `"x-rule": "marker-grammar"` to `$defs.truth.properties.marker` and `"x-rule": "sync-label-grammar"` to `$defs.sync.properties.label`; patterns unchanged.
- [ ] 2.2 `recording/README.md`: add both ids to the R5 row list (or a new row R8 if the table is renumbered by then: keep ids unique); one sentence under Conformance that grammar is judged on scalars.

## 3. Swift fix

- [ ] 3.1 `NavigationReplay.swift` (`RecordingMetadata`): `isDigits` over `Substring.UnicodeScalarView`/scalar arrays with `0x30...0x39`; `isValidMarker` and `isValidSyncLabel` check the prefix on scalars. No change to `markerLabel`, `syncLabel`, public signatures.
- [ ] 3.2 Run `swift test --filter "RecordingMetadataTests|RecordingConformanceTests"` in docker (command of 0.2): green.
- [ ] 3.3 If EP-69 is merged: update `testKnownDefectDigitWithCombiningScalarIsAcceptedAsMarker` in `RecordingMetadataPropertyTests.swift` to assert rejection (rename without "KnownDefect"), set `P4.combining` in `Resources/property-regressions.json` to `expect: pass` with a reason "fixed by fix-recording-marker-combining-scalars", and run `swift test` (full IndooroKit; test count guard in `swift-linux.yaml` must not drop). If not merged: write one line in the PR description telling the EP-69 merger to do it.

## 4. Verification

- [ ] 4.1 `python3 -I recording/conformance/run_conformance.py --check` and `python3 -I -m unittest discover -s recording/conformance -p 'test_*.py'`: the new samples report `ok`.
- [ ] 4.2 `(cd tools/beacon-lab && npx vitest run src/data)` green.
- [ ] 4.3 Full `swift test` of IndooroKit in docker green. (Lokal: macOS/Xcode) `ios.yaml` macOS job green on the PR.
- [ ] 4.4 `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'` (agreement tests include the new samples).
- [ ] 4.5 `for f in recording/schema/samples/valid/*.jsonl; do python3 -I scripts/field/check_recording_anonymized.py "$f" || exit 1; done` unchanged; `npx -y @fission-ai/openspec@1.3.1 validate fix-recording-marker-combining-scalars --strict` and `validate --all --strict` pass.
