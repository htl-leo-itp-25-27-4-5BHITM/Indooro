## Context

`LayoutData` and `LayoutElement` decode tolerantly (`ios-backend-integration`): a number may arrive as `Int`, `Double` or string. The tolerance is implemented with `try? decode(...)` chains in two private helpers of `IndooroModels/LayoutData.swift`:

- `decodeFlexibleIntIfPresent` (used for `beaconMajor`, `beaconMinor`, `measuredPowerDbm` and the aliases `major`, `minor`): `Int`, then `Int64` (`Int(clamping:)`), then `Double` through `Int(doubleValue)`, then a trimmed string through `Int(String)`, else `nil`.
- `decodeFlexibleString` (`layoutId` of `LayoutData` and `LayoutVersionSummary`): `String`, `Int`, `Int64`, then `Double`: if integral `String(Int64(doubleValue))`, else `String(doubleValue)`; else `typeMismatch`.

On a 64-bit platform `Int` equals `Int64`, so the `Int64` branches are unreachable for values the `Int` branch rejects. A JSON integer above `Int64.max` (for example `UInt64.max`) and every number written with an exponent beyond that range arrive in the `Double` branch, and `Int(Double)` / `Int64(Double)` trap outside their range (reproduced: `Fatal error: Double value cannot be converted to Int because the result would be greater than Int.max`). Foundation's `JSONDecoder` itself throws for `1e999` as `Double`; that is why `try?` turns it into "absent".

Verified numbers (reproduced 2026-12-06, Linux, Swift 6.2, debug, simulated inputs, no hardware): `1e30`, `-1e30`, `9.3e18`, `18446744073709551615` as `beaconMajor` trap; `1e30` as `measuredPowerDbm` and as alias `major` trap; `1e30` and `18446744073709551615` as `layoutId` trap; `1.5` as `beaconMajor` returns `1`; `1e999` as `beaconMajor` returns `nil`; `"99999999999999999999"` as `beaconMajor` returns `nil`; `1e999` as `layoutId` throws `typeMismatch`; `gridSize.width = 1e30` decodes successfully.

## Goals / Non-Goals

Goals:
- No JSON number in a layout, recipe or stored shopping list can abort the process through a `Double` to integer conversion.
- Out-of-range input is reported as `DecodingError.dataCorrupted` with a coding path, so the existing error handling (layout load error, cache discard) works.
- One conversion helper with its own table test, so a new decoder has a total conversion to use (a source scan for `Int(` was considered and rejected: too many legitimate bounded conversions, see D4).
- Behaviour for all valid input is unchanged (all fixtures decode identically).

Non-goals:
- Validating layouts (reachability, ids, overlaps): that is the backend and EP-12/EP-13/EP-16.
- Narrowing `beaconMajor`/`minor` to 0...65535 at decode time (Open question 1).
- Touching the app target or `IndooroPositioning` (Apple only), see D6.
- Replacing the tolerant string path (Open question 2).

## Decisions

### D1 Total conversion helper in IndooroModels

```swift
public enum NumericConversion {
    /// nil when `value` is NaN, infinite, or its truncation is outside Int.
    public static func int(truncating value: Double) -> Int?     // Int(exactly: value.rounded(.towardZero))
    public static func int(rounding value: Double) -> Int?       // Int(exactly: value.rounded())
    public static func int64(truncating value: Double) -> Int64?
    /// Saturating: NaN gives 0, +inf and too large give Int.max, -inf and too small give Int.min.
    public static func clampedInt(_ value: Double) -> Int
}
```

`Int(exactly:)` is the standard-library total conversion; it returns `nil` for non-finite and out-of-range values, so no manual `2^63` comparison is needed (`Double(Int.max)` is `2^63`, which is itself out of range, and `Int(exactly:)` handles that edge). `IndooroModels` has no dependencies and is the lowest module of the package (`Package.swift`), so Navigation, Positioning, Replay and Persistence can all use it. Alternative rejected: a `Double` extension in each module (duplicates, drifts).

### D2 Decoder rules

`decodeFlexibleIntIfPresent`, `Double` branch: `NumericConversion.int(truncating:)`; `nil` throws `DecodingError.dataCorruptedError(forKey: key, in: self, debugDescription: "Number is not a finite Int")`. The earlier branches are unchanged, so every value that decoded before decodes identically. The string branch is unchanged (D5). Alternative: return `nil` ("absent") for out-of-range. Rejected: for `beaconMajor` the app would then treat a beacon as having no identity and fall back to the name suffix (`BeaconCatalog.trailingInteger`), a silent mis-assignment; the existing precedent for corrupt data in this file (`typeMismatch` for `layoutId`) is to throw.

`decodeFlexibleString`, `Double` branch: integral and `Int64`-representable gives `String(Int64)` as today; integral and outside gives `dataCorrupted`; fractional gives `String(doubleValue)` as today. A `Double` that is infinite cannot reach the branch (Foundation throws first) but the branch handles it the same as out-of-range, so a different decoder strategy cannot reintroduce the trap.

Fractions: `1.5` as `beaconMajor` keeps truncation to 1. The backend rejects non-integral major/minor (`integerOrNull`), so a fraction cannot come from a validated layout; changing it is a behaviour change without a crash and is left as Open question 3.

### D3 Geometry bounds at decode time

`GridSize` becomes decodable with an explicit `init(from:)`: `width` and `height` must be finite and within `0...1000`. Reason: five sites do `Int(gridSize.width)` and `IndoorGraphBuilder.fromLayout` iterates `0..<gridHeight`, which traps for a negative `Int` (Swift `Range` requires `lowerBound <= upperBound`; to be confirmed by a scratch test in task 1.1) and allocates `gridWidth * gridHeight` nodes (a `1e6` grid is 10^12 nodes). 1000 is the backend's `MAX_GRID_DIMENSION` (`LayoutDocumentValidator.java:21`, checked at line 117 together with `> 0`); the backend rejects zero, this change still accepts it: zero stays accepted because today it yields an empty graph and the existing fixtures and tests use positive values only, so tightening to `> 0` would be a behaviour change not needed for safety.

`LayoutElement`: `x`, `y`, `width`, `height` (and the rotated bounding box derived from them) must be finite with magnitude at most `2000`, twice the backend grid limit, because the backend requires `0 <= x <= grid` and `0 < width <= grid` (`LayoutDocumentValidator` lines 151-159) and older stored layouts may sit slightly outside. `IndoorGraph.footprintCells` iterates `ex..<(ex+ew)` times `ey..<(ey+eh)` without clamping to the grid, so an element of width `1e6` costs 10^12 iterations; with `ew, eh <= 2000` one element costs at most `2000 x 2000` iterations (4 million; many such elements are still slow, which only the loop clamp of Open question 4 fixes). The value `2000` has no source in the code or the contract: it is the planner's choice (twice `MAX_GRID_DIMENSION`), any value that keeps real layouts (largest repository fixture: grid 72 x 76, element extent 100) and the `Int` conversions safe works; it is Open question 5. Alternative: clamp the loops in `IndoorGraph` (correct and cheaper, but edits a lane-shared navigation hot file; named in Open question 4 and left out). `rotation` and `accessAngle` stay unbounded: the code that uses them reduces them with `truncatingRemainder` or trigonometry and has no integer conversion of the raw value (`AccessCells.swift:176-179` guards `isFinite`).

### D4 Display and pipeline conversions

`RecipeIngredient.amountText` and `quantityTextForList`: `quantity.rounded() == quantity ? String(Int(quantity)) : String(quantity)` becomes "if `NumericConversion.int(truncating: quantity)` is non-nil and `Double(that) == quantity` use it, else `String(quantity)`" (so `1e30` prints `1e+30`, `inf` prints `inf`, as `String(Double)` does). `ShoppingListItem.effectiveSortOrder`: `NumericConversion.clampedInt(addedAt.timeIntervalSince1970 * 1000)`. `ReferenceRSSI.select`: `NumericConversion.int(rounding: layout).map(isValidMeasuredPower) == true`. `BeaconMeasurementStore.recordRSSI` converts `Double(sum of Ints) / count`, which is bounded by its Int inputs and stays as is. `ComparisonMetrics.percentile`, `NavigationReplay.swift:859`, `IndoorGraph.swift:403`, `AccessCells.swift:179` convert values bounded by array counts, `atan2` or a guarded modulo: reviewed, no change. `IndooroNavigationTestKit` conversions (`TestLayouts`, `SyntheticRecording`) work on test-generated finite values and are not production code.

### D5 Strings stay tolerant

`"99999999999999999999"` as `beaconMajor` decodes as absent today. It stays (the requirement says tolerant decoding; the string path never traps). Open question 2 asks whether it should throw like the number path.

### D6 Out of the package: app target

`BeaconManager.swift:78-79` and `ARNavViewController.swift:444` (`Int64((point.x * 1000).rounded())`), `StoreMapPage.swift:72`, `AccessibilityText.swift:18` convert distances and solver positions, not decoder output. A non-finite position would come from a solver defect, not from data; they cannot be built or tested on Linux. They are listed for a follow-up `(Lokal: macOS/Xcode)` that can reuse `NumericConversion`; not part of this change.

## Data shapes

No schema change. New public API: `NumericConversion` (above). `GridSize.init(from:)` and `LayoutElement.init(from:)` throw `DecodingError.dataCorrupted` additionally.

## Error cases

| Input | Result before | Result after |
|---|---|---|
| `beaconMajor: 1e30` (also `-1e30`, `9.3e18`, `18446744073709551615`) | process abort | `DecodingError.dataCorrupted`, path `...beaconMajor` |
| `measuredPowerDbm: 1e30`, alias `major: 1e30` | process abort | same |
| `layoutId: 1e30`, `18446744073709551615` | process abort | `DecodingError.dataCorrupted`, path `layoutId` |
| `beaconMajor: 1.5` | `1` | `1` (unchanged) |
| `beaconMajor: 1e999` | absent | absent (unchanged, Foundation refuses the token) |
| `gridSize.width: 1e30`, `-1`, `1001` | decoded | `DecodingError.dataCorrupted` |
| element `x: 1e30` / `width: 5000` | decoded, trap in graph build | `DecodingError.dataCorrupted` |
| recipe `quantity: 1e30` | decoded, trap in `amountText` | decoded, `amountText` is `1e+30` |

## Risks

- A stricter decoder can reject a layout that worked before: only layouts whose grid exceeds 1000, or with negative or very large coordinates. The backend never accepted those (a repository scan of every layout JSON found none outside the bounds except the deliberate `grid-too-large` case 1001 x 1000 of `spatial/vectors/reachability.json`; `SpatialAccessVectorTests` decodes only its elements; a future vector runner that decodes whole layouts, e.g. EP-102, must skip that case or expect the throw), bundled and fixture layouts are checked by the existing fixture tests plus a new test that decodes every `*.json` layout fixture in `IndooroTestSupport/Resources` (task 1.4). The risk that remains is an old stored version; the failure is a normal decode error, not a crash.
- Platform difference: Foundation on macOS may parse `1e999` differently from swift-corelibs-foundation. The tests for that token accept "absent" or a thrown `DecodingError`, never a trap. Task 5.2 `(Lokal: macOS/Xcode)` records the macOS outcome.

## Migration

None. No stored data format changes.

## Open questions for the team

1. Should `beaconMajor`/`beaconMinor` outside `0...65535` be rejected at decode (iBeacon width, registry DTO limit) instead of being clamped later by `UInt16(clamping:)` in `BeaconCatalog`? The layout contract has no bound, so this change does not decide it.
2. Should a numeric string that does not fit (`"99999999999999999999"`) throw like the number path instead of decoding as absent?
3. Should a fractional `beaconMajor` (`1.5`) throw, as the backend does, instead of truncating?
4. Clamp the footprint loops in `IndoorGraph` to the grid as well (removes the need for the `2000` element bound), after the navigation lane is free?
5. Is a decode-time bound on element `x`, `y`, `width`, `height` wanted at all, and is `2000` the right value (rejecting a whole layout for one far-out element), or should only the loops be clamped (Open question 4) and the decoder reject non-finite numbers only?
