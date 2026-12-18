## Context

- `LayoutData.init(from:)` decodes `elements` with `container.decode([LayoutElement].self, forKey: .elements)`. Swift decodes an array element by element and throws on the first failure, so one bad element loses the layout.
- `LayoutElement` has `public let x: Double` and `y: Double`, non-optional, used by the graph (`IndoorGraphBuilder.footprintCells`), the beacon catalog, guidance and the map. Making them optional would touch every consumer; dropping the element keeps the type unchanged.
- The rule to implement is in `define-spatial-store-model`: an element whose `x` or `y` is missing or not finite is ignored. JSON cannot carry a non-finite number with the default `JSONDecoder`, so "missing" is the only case reachable from JSON text. `null` is treated as missing, as the Java and TypeScript readers do.
- Vector `invalid-size-ignored-and-missing-size` (6 x 1 grid): shelves at x=1 (width 0), x=3 (no size), x=5 (height -1) and one shelf without `x`. Expected `blockedRows` `["...#.."]`.
- EP-104 (plan PR #443) bounds present numbers and rewrites parts of `LayoutData.swift`; see D4.

## Goals / Non-Goals

Goals: a missing or null `x`/`y` drops only that element; the layout loads; the runner flag is removed; no behaviour change for any other input.

Non-Goals: tolerant `id`/`type`; non-positive sizes (D5); reporting; changing `LayoutElement` stored properties; the legacy Swift copies.

## Decisions

**D1. Drop in a wrapper at the array level, not inside `LayoutElement`.** `LayoutElementSlot: Decodable` (internal, in `IndooroModels`) opens a keyed container with only the keys `x` and `y`. If either key is absent or `decodeNil`, it stores `nil`; otherwise it calls `LayoutElement(from: decoder)` and stores the element, so every error inside a kept element propagates unchanged. `LayoutData.init(from:)` becomes `elements = try container.decode([LayoutElementSlot].self, forKey: .elements).compactMap(\.element)`. Order of kept elements is preserved.
- Alternative: `try?` around each element. Rejected: it would also hide wrong types, missing `id`, and EP-104's range errors, so a layout could silently lose beacons and shelves; the spec only allows ignoring missing coordinates.
- Alternative: make `x`/`y` optional in `LayoutElement`. Rejected: public API change, every consumer needs a guard, and the model says the element does not exist.
- Alternative: change `LayoutElement.init(from:)` to throw a dedicated error and catch it in the array. Rejected: edits the function EP-104 edits (conflict), and direct decoding of one element should keep failing loudly (tests and the app decode single elements in places).

**D2. What counts as missing.** Key absent, or present with JSON `null`. A present value of another type (`"3"`, `true`, an object) is not "missing": it keeps throwing `DecodingError.typeMismatch`. This is the conservative reading; the spec says "missing or not finite". Open question 1 asks whether a string coordinate should be dropped too (the backend rejects it, so no real data has it).

**D3. Which layouts are affected.** Every decode of `LayoutData` (mobile layout response, cache, bundled layout, replay CLI, tests). Direct decoding of a single `LayoutElement` or of a bare `[LayoutElement]` (several tests do this) is unchanged and still requires `x`/`y`. A dropped element is not logged (the package has no logging in models); Open question 2 asks whether a count should be exposed.

**D4. Interaction with EP-104.** Disjoint by construction: EP-104 changes how a present `x`/`y` is read inside `LayoutElement.init(from:)` (finite, magnitude at most 2000, else `dataCorrupted`). The wrapper runs before and never inspects the value, so a present `x: 1e30` reaches `LayoutElement.init` and throws as EP-104 specifies; an absent `x` is dropped. Both changes can land in either order. The shared file `LayoutData.swift` is edited here at line 26 only. If EP-104 merged first, the line number in tasks may have shifted by a few lines; the task names the code, not only the line.

**D5. Why the vector stays listed.** After the fix the layout of the vector decodes, but iOS blocks cell 1 (width 0 becomes `max(1, ceil(0))` = 1) and cell 5 (height -1 the same), so `blockedRows` is `".##.##"`-like instead of `"...#.."` (exact string measured in task 1.4). The runner's rule "a listed case must still differ" keeps the entry valid. The reason text changes to name only non-positive sizes. A follow-up change (EP-106b, to be queued by the orchestrator, not written here) ignores non-positive sizes in `IndoorGraphBuilder`/`RotatedRectGeometry`, a navigation-module edit in the hot file `IndoorGraph.swift` shared with EP-06; keeping it out here keeps this change to the models module.

## Data shapes

No new public type. Internal:

```swift
struct LayoutElementSlot: Decodable {
    let element: LayoutElement?
    private enum CoordinateKeys: String, CodingKey { case x, y }
    init(from decoder: Decoder) throws { /* absent or null x/y: element = nil; else try LayoutElement(from: decoder) */ }
}
```

## Error cases

| Input element | Result |
|---|---|
| no `x` or no `y` | dropped |
| `"x": null` | dropped |
| `"x": "3"` / `true` / `{}` | layout fails, `typeMismatch` (unchanged) |
| no `id` or no `type`, `x`/`y` present | layout fails, `keyNotFound` (unchanged) |
| element is a number or a string | layout fails, `typeMismatch` (unchanged) |
| no `x` and no `id` | dropped (coordinates are checked first; the element does not exist) |
| `"x": 1e30` with EP-104 | layout fails, `dataCorrupted` (EP-104) |
| all elements dropped | layout loads with an empty `elements` array |

## Risks

- A dropped element hides a mistake in the data (a shelf missing from the map, not an error). Accepted by the model rule; the editor and backend validation are the place to prevent it.
- `compactMap` of a large array: linear, no extra cost beyond one more container per element (the wrapper opens one keyed container before `LayoutElement` opens its own). Negligible; no benchmark task.
- The legacy copies of `LayoutData.swift` outside the package keep the old behaviour; they are not built by the package or the app target (task 0.3 checks with `grep`).

## Migration

None. No stored format changes; old caches decode as before or better.

## Open questions for the team

1. Should a non-numeric `x`/`y` (string, bool) also be dropped, as "not finite"? The proposal drops only absent and `null`.
2. Should `LayoutData` expose how many elements were dropped (for a diagnostics line)? Not needed for the rule.
3. Non-positive `width`/`height`: a follow-up change in `IndoorGraph.swift`; confirm it should come before or with EP-06.

## Verification done while planning (scratch copy, not committed)

On a scratch copy of the package (Docker `swift:6.2-noble`, 2026-12-06) the wrapper and the one-line `LayoutData` change were applied and the flag was removed from the vector entry: `SpatialGridVectorTests.testGridBlockedCellsAndComponentsMatchTheConformanceVectors` passed with `compared=42` and the vector `invalid-size-ignored-and-missing-size` reported as "blockedRows differs as listed" (decodes, still differs because of the non-positive sizes), `LayoutDecodingTests` (8) and `LayoutDecodingFuzzTests` (2) passed. With only the vector flag removed, `testUndecodableLayoutOfAnUnflaggedListedCaseFails` failed (2 assertions): its `broken` layout used an element without `x`, which now decodes. Reviewer check (same scratch setup): changing that element to `x: "a"` makes all 7 `SpatialGridVectorTests` and the 8 + 2 layout decoding tests pass; task 2.3 includes this edit. The two other synthetic tests keep their `layoutDoesNotDecode: true` entries unchanged.
