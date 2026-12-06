## Context

- EP-104 (merged) makes `LayoutData` decoding total and bounded: `GridSize` 0...1000, element `x`, `y`, `width`, `height` finite and within 2000. It does not bound `rotation` and `accessAngle` (any `Double` the decoder yields) and does not touch code that builds a `GridSize` or calls the graph builder directly.
- EP-109 (merged) added `IndoorGraphBuilder.hasUsableGeometry` (finite `x`/`y`, present sizes finite and > 0) used by `footprintCells`, `ShelfAccessCells` and the DEBUG `unreachableShelves`.
- `LayoutElement` and `LayoutData` have only `init(from:)`; `GridSize` also has a public `init(width:height:)`. So "built in code" elements and layouts exist only as decoded values (always bounded), and the unbounded paths that really reach the graph are `rotation` and the `Int` parameters of `fromLayout`/`ShelfAccessCells`. `GridSize.init(width:height:)` and any future element initializer are unbounded but cannot reach a `LayoutData` today (defence in depth).
- Reproduction results are in the proposal table (Docker `swift:6.2-noble`, 2026-12-06).

## Goals / Non-Goals

Goals: graph building (`fromLayout`, `footprintCells`, `RotatedRectGeometry`, `ShelfAccessCells`, `LayoutGraphSnapshot`, `NavigationReplay.makeGraph`) never traps for any `Double` or `Int` input; one stated bound, the EP-104 one; behaviour for valid layouts byte-identical.

Non-Goals: decode rules; clamping elements into the grid; a new `LayoutElement` initializer; app target; changing which element types block.

## Decisions

**D1. Out-of-bound geometry is "not usable" and ignored (not clamped).** `hasUsableGeometry` additionally requires `abs(x), abs(y) <= LayoutElement.maxElementMagnitude`, the same for a present `width`/`height`, and a finite `rotation` if present. Reasoning: the decoder already rejects such layouts, so for every layout that reaches the app nothing changes; the second rule (EP-109) already decided that unusable geometry means "block nothing, no target, no entrance", so a third reason fits the same code path and the same test table. `x = 1e300` blocks no cell either way (it is far outside the grid). A width of 1e300 starting inside the grid would block the rest of the row if clamped, but the shared spatial model treats nothing above 2000 as meaningful because the editor cannot produce it.
- Alternative: clamp each number to `-2000...2000` and keep the element. Rejected: invents a position for a number nobody wrote; blocks cells that no editor could have meant.
- Alternative: only convert safely (`NumericConversion.int`, nil gives no cells) and keep `hasUsableGeometry` unchanged. Rejected as the sole fix: access cells compute a centre `x + width / 2` in `Double` and compare distances (`AccessCells.swift` lines 84-85 and 200-201); a value near `greatestFiniteMagnitude` overflows to infinity there (no trap, but a meaningless target). One definition of usable geometry keeps the three consumers equal. The safe conversion is still added as the second layer (D3) so totality does not depend on the guard.
- Spatial-model divergence: the reference (`spatial/reference/spatial_model.py`) treats a finite size above 2000 as valid. After this change Swift ignores such elements, but only code-built ones can contain them (decode rejects them), so no vector is affected; one sentence in `spatial/DIVERGENCES.md` section 2 (task 2.8) records it. Open question 1.

**D2. Non-finite `rotation`, and a finite one whose radians overflow: element unusable, not "unrotated".** `Double.greatestFiniteMagnitude * .pi / 180` is infinite, so `cos`/`sin` are NaN and `Int(floor(NaN))` traps; this variant needs no lenient decoder (reviewer scratch run with `rotation: 1.7e308`, default `JSONDecoder`) and is the reachable one. `hasUsableGeometry` therefore tests `rotation.isFinite && (rotation * .pi / 180).isFinite`. Alternative: treat NaN/infinity as no rotation. Rejected: guessing the user's intent; for infinity the decoder only produces it with a non-default `nonConformingFloatDecodingStrategy`, i.e. a deliberately lenient reader, and ignoring the element is the same outcome the model gives for other non-finite numbers. A finite `rotation` up to about 5.7e307 (for example 1e300) stays valid: `rotationDegrees * .pi / 180`, `cos` and `sin` are finite. Alternative: reduce `rotation` modulo 360 before the multiplication. Rejected: it changes the floating-point result of ordinary rotations such as 450 by rounding and could move golden cells for no gain. `accessAngle` is unchanged: `ShelfAccessCells` already ignores it when not finite and `truncatingRemainder(dividingBy: 360)` makes the rest safe; a test pins 1e300.

**D3. Safe conversion at the conversion sites (second layer).** In the unrotated branch:

```swift
static func axisAlignedCells(x: Double, y: Double, width: Double?, height: Double?,
                             gridWidth: Int, gridHeight: Int) -> Set<GridPoint> {
    guard let ex = NumericConversion.int(truncating: floor(x)),
          let ey = NumericConversion.int(truncating: floor(y)),
          let ew = NumericConversion.int(truncating: ceil(width ?? 1)),
          let eh = NumericConversion.int(truncating: ceil(height ?? 1)) else { return [] }
    let (x1, o1) = ex.addingReportingOverflow(max(1, ew))
    let (y1, o2) = ey.addingReportingOverflow(max(1, eh))
    guard !o1, !o2 else { return [] }
    // clamp both ranges to the grid first: the loops never exceed gridWidth * gridHeight
    ...
}
```

`RotatedRectGeometry.blockedCells` converts the four extremes with `NumericConversion.int(truncating:)` and returns `[]` for nil (non-finite corners). Cell results for valid input are identical to today (golden table of EP-109 stays the check); iteration is over `max(0, ex)..<min(gridWidth, ex + ew)` instead of testing every cell of the element rectangle, which also removes a 2000 x 2000 loop for a huge element.

**D4. Grid sizes.** `NumericConversion.gridDimension(_:)`: NaN gives 0; otherwise `min(max(truncated, 0), 1000)` with saturating conversion for infinity (`clampedInt` exists; `gridDimension` is `min(max(clampedInt(v), 0), GridSize.maxGridDimension)`). `GridSize.columns`/`rows` call it. `fromLayout` and `ShelfAccessCells.init` start with `let gridWidth = Self.clampedGridDimension(gridWidth)` (the same `0...1000` for the `Int` parameters). Valid decoded layouts are inside the range, so nothing changes for them. Negative grids become empty graphs instead of crashes. Alternative: make the graph builder failable. Rejected: public signature change for 5 callers and the app, with no use for the failure. Alternative: bound by node count (`gridWidth * gridHeight <= 1_000_000`) instead of per side: the same effect for the decoder range, but two numbers to explain; per side matches `GridSize`.
- Large but valid grids (1000 x 1000) already take time and memory today; not addressed here.

**D5. Testing without a constructor.** The Double-level core (`hasUsableGeometry(x:y:width:height:rotation:)`, `axisAlignedCells`, plus the existing `RotatedRectGeometry.blockedCells(x:...)` which already takes `Double`s) is `static`, internal, called by the element functions. Tests (`@testable import IndooroNavigation`) pass the extreme values directly. Element-level tests use JSON: `x: 1e300` (expect `DecodingError`), `rotation: "inf"` with `.convertFromString` (expect no crash, empty footprint), huge `rotation` 1e300 (expect same cells as the rotation modulo-free math gives: finite, no crash). No test-only initializer is added to `LayoutElement` (open question 2).

## Error cases

| Input | Result |
|---|---|
| `x`, `y`, `width`, `height` NaN, infinite, or abs > 2000 | element ignored (no cells, no target, no entrance) |
| `rotation` NaN, infinite, or finite with `rotation * .pi / 180` infinite (abs above about 5.7e307) | element ignored |
| `rotation` finite, radians finite | as before |
| `GridSize` NaN, negative, infinite, > 1000 | `columns`/`rows` saturate to 0...1000 |
| `fromLayout`/`ShelfAccessCells` with negative or huge `Int` grid | normalised to 0...1000, empty graph for 0 |

## Risks

- A test or fixture with a grid above 1000 or an element beyond 2000 would change. Checked 2026-12-06: no test or source under `Packages/IndooroKit` builds a grid above 1000 (`SpatialVectorFilesTests` line 110 only asserts that 1001 is not comparable); `RandomLayouts` generators stay below. Task 3.3 reruns the full suite.
- `IndoorGraph.swift` is shared (EP-06, EP-32): small conflicts only, in `footprintCells` and the head of `fromLayout`.

## Migration

None. No stored data, no API.

## Open questions for the team

1. Is "ignore" the wanted outcome for finite geometry above 2000 m, or should Swift follow the reference (valid, clamped)? Only code-built input can differ; decode rejects it either way.
2. Should `LayoutElement` get a public memberwise initializer (needed for tests and for the app to build layouts in code)? Not decided here; if added later, the guards of this change make it safe.
3. Should a non-finite `rotation` rather be rejected at decode time (EP-104 style, `DecodingError`) as well? It would remove the lenient-decoder path; kept out here because EP-104 chose to leave `rotation` untouched.
