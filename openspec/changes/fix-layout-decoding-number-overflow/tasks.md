## 0. Preconditions

- [ ] 0.1 Confirm EP-01 is merged: `ls swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Package.swift .github/workflows/swift-linux.yaml` and `grep -n "IndooroModelsTests" swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Package.swift` succeed. If not, stop.
- [ ] 0.2 Record the baseline (Docker image `swift:6.2-noble`, local, do not pull): `docker run --rm -v "$PWD":/src -w /src/swift/indooro-EinkaeuferFinal/Packages/IndooroKit swift:6.2-noble swift test --scratch-path /tmp/build 2>&1 | tail -5`; note the executed-test count and "0 failures" in the PR description.
- [ ] 0.3 Check whether EP-69 is merged: `ls swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Tests/IndooroModelsTests/LayoutDecodingFuzzTests.swift`. If missing, do groups 1 to 3 and 5, leave group 4 open and say so in the PR (soft dependency, not a blocker).
- [ ] 0.4 Create branch `eng/fix-layout-decoding-number-overflow` from `eng/integration`.

## 1. Tests first (the process-aborting cases need one test process each)

- [ ] 1.1 Scratch only (do not commit): reproduce the abort for `beaconMajor: 1e30` and confirm that a negative `gridSize.height` (`-1`) traps in `IndoorGraphBuilder.fromLayout` (design D3, `0..<gridHeight`). Record both outcomes in the PR; if the negative range does not trap, keep the `0...1000` rule anyway (it matches the backend).
- [ ] 1.2 Add `Tests/IndooroModelsTests/NumericConversionTests.swift`: table for `int(truncating:)`, `int(rounding:)`, `int64(truncating:)`, `clampedInt` with `nan`, `+inf`, `-inf`, `0`, `-0.0`, `1.5`, `-1.5`, `Double(Int.max)` (is 2^63, so `nil`), `9.3e18`, `-9.3e18`, `Double(Int.min)` (representable), `1e30`.
- [ ] 1.3 Extend `Tests/IndooroModelsTests/LayoutDecodingTests.swift` with a helper `assertDataCorrupted(_ json:, key:)` (decode throws `DecodingError.dataCorrupted`, last coding-path key equals `key`) and one test per scenario of the spec: `beaconMajor`/`beaconMinor` each with `1e30`, `-1e30`, `9.3e18`, `18446744073709551615`; `measuredPowerDbm: 1e30`; alias `major: 1e30`; `layoutId` `1e30` and `18446744073709551615` (on `LayoutData` and on `LayoutVersionSummary`); `gridSize` width `1e30`, `-1`, `1001`, `1000` (accepted), `0` (accepted); element `x: 1e30`, `width: 5000`, `width: 2000` (accepted); unchanged cases (`65535`, `"7"`, `-59.0`, `1718000000000`, `1.5` gives 1, `"abc"` gives nil). `1e999`: assert "no trap and (throws a `DecodingError` or major is nil)".
- [ ] 1.4 Add `testAllBundledLayoutFixturesStillDecode` to `LayoutDecodingTests.swift`: decode every layout JSON of `IndooroTestSupport/Resources` (`Layouts/layout-demosupermarkt.json`, `store-layout-current.json` and `store-layout-rotated-shelf-no-label.json`, both wrapped in `layout`), plus `IndooroNavigationTestKit/Resources/layout-demosupermarkt.json` and `Tests/IndooroNavigationTests/Resources/store-layout-with-anchors.json` (wrapped); the planner checked all of them against the bounds (largest grid 40 x 60, largest element coordinate 58) and assert no throw and the existing element counts. Guards the new bounds against real layouts.
- [ ] 1.5 `RecipeDecodingTests.swift`: ingredient JSON with `"quantity": 1e30` gives `amountText == "1e+30"`; built with `Double.infinity` gives `"inf"`; `2.0` still gives `"2"`, `0.5` gives `"0.5"`. `ShoppingListDecodingTests.swift`: item JSON with numeric `addedAt` `1e30`, no `sortOrder`, default `JSONDecoder`: `effectiveSortOrder == Int.max`; `sortOrder` present still wins.
- [ ] 1.6 `Tests/IndooroNavigationTests/ReferenceRSSITests.swift`: `select(layout: 1e30, byte: -59)` is `-59`; `layout: .infinity` and `.nan` are skipped; `-59` still wins.
- [ ] 1.7 Run each new test and expect failure or abort before the fix: `... swift test --scratch-path /tmp/build --filter 'LayoutDecodingTests/<name>'` one filter per aborting test (an abort ends the process; this is the red state).

## 2. Implementation

- [ ] 2.1 Add `Sources/IndooroModels/NumericConversion.swift` per design D1 (`Int(exactly:)` based, public enum, no stored state, doc comments in the file's language style: German comments are used in this package, keep that).
- [ ] 2.2 `Sources/IndooroModels/LayoutData.swift`: in `decodeFlexibleIntIfPresent` replace `return Int(doubleValue)` by the checked conversion and `throw DecodingError.dataCorruptedError(forKey:in:debugDescription:)`; in `decodeFlexibleString` replace `String(Int64(doubleValue))` per design D2. Leave the earlier branches and the string branch unchanged.
- [ ] 2.3 `LayoutData.swift`: give `GridSize` `init(from:)` (finite, `0...1000`) and a private helper `decodeBounded(_:forKey:limit:)` used by `LayoutElement.init(from:)` for `x`, `y`, `width`, `height` (finite, magnitude at most 2000; `width`/`height` stay optional). Keep `encode(to:)` synthesised and the public memberwise `init(width:height:)`. Name the three limits as `static let` constants (`maxGridDimension = 1000`, `maxElementMagnitude = 2000`) with a comment naming `LayoutDocumentValidator.MAX_GRID_DIMENSION`.
- [ ] 2.4 `Sources/IndooroModels/RecipeModels.swift` lines 205 and 219 and `ShoppingModels.swift` line 220 per design D4; `Sources/IndooroNavigation/PositioningPipeline.swift` line 83 per D4.
- [ ] 2.5 `grep -rnE '\b(Int|Int64|Int32|UInt16|UInt)\(' swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroModels swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/PositioningPipeline.swift`: every remaining match is either on an integer, a `String` parse, or listed as bounded in design D4. Put the list into the PR description.

## 3. Verification

- [ ] 3.1 Run the new tests green: `docker run --rm -v "$PWD":/src -w /src/swift/indooro-EinkaeuferFinal/Packages/IndooroKit swift:6.2-noble swift test --scratch-path /tmp/build --filter 'NumericConversionTests|LayoutDecodingTests|RecipeDecodingTests|ShoppingListDecodingTests|ReferenceRSSITests'`.
- [ ] 3.2 Full suite: same command without `--filter`; executed count is baseline plus the new tests, 0 failures, no fixture or replay baseline changes (`NavigationReplayTests` REPLAY lines identical before and after: diff of the two logs is empty).
- [ ] 3.3 `git diff --stat origin/eng/integration...HEAD`: no file under `indooroApp/`, `IndooroPositioning/`, `.github/`, `api/`, `backend/`; changed lines between 300 and 900.
- [ ] 3.4 Run the three process-aborting inputs from the proposal table once more in a scratch test (not committed): all now print a thrown `DecodingError`.
- [ ] 3.5 `npx -y @fission-ai/openspec@1.3.1 validate fix-layout-decoding-number-overflow --strict` and `... validate --all --strict`.

## 4. Fuzz and regression extension (after EP-69 is merged)

- [ ] 4.1 `Tests/IndooroModelsTests/LayoutDecodingFuzzTests.swift`: in `LayoutDecodingProperties.mutatedValue` add draws of `1e30`, `-1e30`, `Double(Int.max)`, `9.3e18`, `UInt64.max` (as `NSNumber`) and `Double.greatestFiniteMagnitude`; remove the "KNOWN DEFECT" paragraph of the comment, and replace it with a sentence naming this change. The property P5 (returns or throws, never traps) now covers the whole range. Keys: the `identityKeys` list plus `layoutId` on the root and `gridSize.width/height` and `x`, `y`, `width`, `height`.
- [ ] 4.2 `property-regressions.json` (EP-69 registry): add one entry per reproduced input of the proposal table (`P5.beaconMajor.1e30`, `P5.measuredPower.1e30`, `P5.layoutId.1e30`, `P5.layoutId.uint64max`, `P5.gridSize.1e30`), `expect` throwing (default `pass` if the registry format of EP-69 treats a thrown `DecodingError` as pass; read its `PropertyRegressionTests` first and follow it). These replay in process now, which the trap made impossible.
- [ ] 4.3 Run with `INDOORO_PROPERTY_ITERATIONS=2000` once; 0 failures. Run the filter `PropertyTests|FuzzTests|PropertyRegressionTests` three times, results identical.
- [ ] 4.4 If EP-69's `TESTING.md` section lists "known defects", remove the two entries for this defect.

## 5. Platform check and handoff

- [ ] 5.1 (Lokal: macOS/Xcode) Run `INDOORO_CORE_ONLY=1 swift test` and the full `swift test` in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit`; record how Foundation on macOS handles `"beaconMajor": 1e999` (the test accepts both outcomes; note which one). Optional: the app target builds (`xcodebuild`, no source in `indooroApp/` changed).
- [ ] 5.2 (Mensch: Team) Answer Open questions 1 to 5 of `design.md` (UInt16 range at decode, numeric strings, fractions, footprint loop clamp, element bound); record the decisions in the PR or open follow-up queue rows.
