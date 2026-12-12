## Why

A JSON number outside the `Int` range kills the iOS process while a layout is decoded. EP-69 (PR #436, "Found, not fixed" item 1) found this with its layout fuzz test and kept the generator below the range because a trap cannot be replayed in process. This change reproduced it again on 2026-12-06 (Docker `swift:6.2-noble`, Swift 6.2, debug, one scratch test per case, `LayoutData` / `LayoutElement` decoded with a plain `JSONDecoder`). Each of these aborts the process (`Fatal error: Double value cannot be converted to Int ...`, exit signal 4):

| Input | Trapping call |
|---|---|
| element `"beaconMajor": 1e30`, `-1e30`, `9.3e18` | `Int(doubleValue)` in `decodeFlexibleIntIfPresent` (`LayoutData.swift:327`) |
| element `"beaconMinor"`, `"measuredPowerDbm"`, alias `"major"` / `"minor"` set to `1e30` | same function, same line (five keys call it, lines 147 to 153 of the same file) |
| element `"beaconMajor": 18446744073709551615` (`UInt64.max`, fails `Int` and `Int64`, arrives as `Double`) | same |
| layout `"layoutId": 1e30` or `18446744073709551615` | `Int64(doubleValue)` in `decodeFlexibleString` (`LayoutData.swift:293`; the same function also decodes `LayoutVersionSummary.layoutId`) |

Reachable inputs: the layout from `GET /api/mobile/stores/{id}/layout/current` and from the version routes (`LayoutRepository.decodeLayout` / `decodeMobileLayout`, `IndooroPositioning/LayoutRepository.swift:181-198`), the same bytes read back from the offline layout cache (`LayoutCacheStore`, same decode path), the bundled `layout.json` (`BeaconManager.swift:1624`) and layout files of the replay CLI (`IndooroReplay/ReplayComparison.swift:109`). A layout the backend rejects today (`LayoutDocumentValidator.integerOrNull` requires an integral number that fits a Java `int`) can still be in an old stored version or in a damaged cache file. Those call sites decode with `try?` and fall back to the cache or the bundled layout, so a thrown `DecodingError` is handled; a trap is not, and with a cached layout it would repeat at every start until the cache is cleared.

The same class exists one step later. A value that decodes without error is converted to `Int` by consumers without a range check. Verified by reading the code (Swift traps on every `Int(Double)` outside the range, as the reproduction shows); `gridSize` with `1e30` was reproduced to decode successfully (`LayoutData` accepts it):

| Site | Value that reaches it | Source |
|---|---|---|
| `Int(layout.gridSize.width / .height)` | `gridSize` (any finite `Double`, also negative) | `PositioningEngine.swift:23-24`, `LayoutGraphSnapshot.swift:45-46`, `NavigationReplay.swift:787-788`, `ReplayComparisonOutput.swift:164` |
| `Int(floor(element.x))`, `Int(ceil(element.width ?? 1))` and the rotated variant | element `x`, `y`, `width`, `height` | `IndoorGraph.swift:568-571`, `684-687` |
| `String(Int(quantity))` when `quantity.rounded() == quantity` (also true for `inf`) | recipe ingredient `quantity` (synthesised `Codable`, accepts `1e30`) | `RecipeModels.swift:205`, `219` |
| `Int(addedAt.timeIntervalSince1970 * 1000)` | stored shopping list `addedAt`; `ShoppingListFiles.swift:35` and `ShoppingListRepository.swift:268` use a default `JSONDecoder`, which reads a date as a number | `ShoppingModels.swift:220` |
| `Int(layout.rounded())` after `layout.isFinite` | `ReferenceRSSI.select(layout:...)`, a public function over any `Double` | `PositioningPipeline.swift:83` |

Also found, not a trap but a silent loss: `"beaconMajor": 1e999` (a token Foundation cannot hold as `Double`) and a numeric string such as `"99999999999999999999"` decode as an absent major, so the beacon silently loses its identity.

What the other readers do (so that Swift is consistent): the Java `LayoutDocumentValidator` rejects non-finite numbers (`requiredNumber`), non-integral or int-overflowing `major`/`minor` (`integerOrNull`, HTTP 400), `gridSize` above `MAX_GRID_DIMENSION = 1000`, coordinates outside the grid, and element ids above `9007199254740991` (`MAX_MOBILE_ELEMENT_ID`). The registry DTO limits `major` and `minor` to 0..65535 (`BeaconDtos.java:23-37`), the layout document does not (`api/openapi/indooro-mobile.yaml` `LayoutElement.major/minor` is `type: integer` without bounds; `layoutId` is `type: string`, "UUID or `bundled-default`"). The Swift app already narrows with `UInt16(clamping:)` (`BeaconCatalog.swift:41-42`). The TypeScript beacon lab (`tools/beacon-lab/src/data/layout.ts`) takes numbers through `num()` and does not trap, because JavaScript has no integer conversion that traps.

## What Changes

- `decodeFlexibleIntIfPresent` (`IndooroModels/LayoutData.swift`): a JSON number that is not finite or whose truncated value is outside `Int` throws `DecodingError.dataCorrupted` with the key in the coding path. A fractional number inside the range keeps today's truncation (`1.5` gives `1`); strings keep today's tolerance (see Open question 2).
- `decodeFlexibleString`: an integral `Double` outside `Int64` throws `DecodingError.dataCorrupted`; `layoutId` `1e999` keeps throwing `typeMismatch` (already so).
- New `public enum NumericConversion` in `IndooroModels` with total conversions `Double` to `Int` / `Int64` (`nil` when not representable) and a saturating `clampedInt`. Used by the two decoders and by the display sites `RecipeModels.swift`, `ShoppingModels.swift`, `PositioningPipeline.swift` (`ReferenceRSSI.select`); no `Int(Double)` on data from a decoder remains unchecked.
- `GridSize` gets a decoding initialiser: `width` and `height` finite and within `0...1000` (the backend limit `MAX_GRID_DIMENSION`). `LayoutElement` rejects `x`, `y`, `width`, `height` that are not finite or exceed `2000` in magnitude. The `1000` is the backend limit (`MAX_GRID_DIMENSION`; the backend also requires `> 0`, this change keeps `0` decodable). The `2000` is not taken from any source: it is a planner's margin (twice the grid limit, because the backend demands `0 <= x <= grid` and `0 < width <= grid` and old stored versions may lie slightly outside); the team can change it (Open question 5). These bounds make the five `Int(gridSize...)` sites and the `Int(...)` conversions of the `IndoorGraph` footprints safe without editing the navigation module (a lane-shared hot file) and cap one footprint loop at `2000 x 2000` cells per element (it prevents the `10^12` case, it is not a performance guarantee for 5000 such elements; Open question 4 is the real fix).
- Tests (all in-process now): decoding throws for each reproduced input, and a table test over every `Int(`/`Int64(` conversion site of the list above. The fuzz generator and regression registry of EP-69 are extended to the full range once EP-69 is merged (task group 4).

## Capabilities

- Modified: `ios-backend-integration` (requirement "Store and layout responses are decoded tolerantly"; two new requirements: out-of-range numbers are rejected not trapped, display conversions never trap).
- No new capability. `swift-core-property-testing` (EP-69, not yet archived) is touched only by test edits, no spec delta.

## Impact

- Files: `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroModels/LayoutData.swift`, new `IndooroModels/NumericConversion.swift`, `IndooroModels/RecipeModels.swift` (2 lines), `IndooroModels/ShoppingModels.swift` (1 line), `IndooroNavigation/PositioningPipeline.swift` (1 line); tests `Tests/IndooroModelsTests/LayoutDecodingTests.swift` (additions), new `NumericConversionTests.swift`, `RecipeDecodingTests.swift`, `ShoppingListDecodingTests.swift` (one test each), `Tests/IndooroNavigationTests/ReferenceRSSITests.swift`. Estimated 350 to 450 changed lines, one session.
- Shared files that can conflict: `LayoutData.swift` (EP-04, EP-05 and EP-80 may touch layout models), `PositioningPipeline.swift` (EP-04, EP-06). The edits are small and local; rebase after those merge. Swift lane: one writing session at a time.
- API: none. No contract change. The backend already rejects what the app now rejects; the app is stricter only for inputs the backend never produces.
- Behaviour change visible to users: a layout with an out-of-range number now fails to decode (the app shows its existing layout load error or falls back to the bundled layout per `ios-client-architecture`) instead of crashing. Nothing valid changes.
- Dependencies: hard EP-01 (Linux package build, `swift-linux.yaml`; merged). Soft EP-69 (`add-swift-core-property-and-fuzz-tests`, PR #436, in review, not merged): group 4 edits `LayoutDecodingFuzzTests.swift` and `property-regressions.json`, which exist only after it merges; groups 1 to 3 do not need it. Cloud class 1 (all verification runs on Linux; the same sources compile on macOS and need no Xcode-only API).
- Not in the change: the app target (`indooroApp/**`, for example `BeaconManager.swift:78-79`, `ARNavViewController.swift:444`, `StoreMapPage.swift:72`, `AccessibilityText.swift:18` convert solver or display `Double`s; they are not decoder outputs, listed in design.md D6 as follow-up); `UInt16` range of `beaconMajor`/`beaconMinor` (kept as clamping, Open question 1); `RecordingMetadata` marker defect (EP-69 item 2, separate); backend and TypeScript readers; clamping the footprint loops of `IndoorGraph`; Android.
