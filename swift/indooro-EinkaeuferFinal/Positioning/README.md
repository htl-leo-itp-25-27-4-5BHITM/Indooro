# Positioning (offline comparison, not part of the app)

This directory holds the code that compares the `PositioningEngine` (package `IndooroKit`, target `IndooroPositioning`,
`Packages/IndooroKit/Sources/IndooroPositioning`) with the current app pipeline on recorded walks. **No file here is part of the app target.** `MCindooroApp.xcodeproj` does not list
`Positioning/`, no `indooroApp/` file was changed, no flag is switched on, routing is unchanged.

Context: sprint story #195, openspec change `compare-positioning-pipelines`, decision rule
`docs/pilot-readiness/hardware/POSITIONING_DECISION.md`.

## Layout

| Directory | Content |
| --- | --- |
| `Compare/` | Truth track, metrics, the two replay paths, CSV/JSON/summary writers (public API: `PositioningComparison`) |
| `CLI/` | `compare-positioning` command line tool (SwiftPM executable `ComparePositioningCLI`) |

All of it is compiled into the SwiftPM target `IndooroNavigationCore` (root `Package.swift`) together with the
navigation sources from `indooroApp/Utilities/`. The engine itself comes from the `IndooroPositioning` product of
`Packages/IndooroKit`; there is no second copy of its sources. The root package and this tool run on macOS only.

## Use

```text
scripts/field/compare_positioning.sh <recording.jsonl> --store SPAR-Leonding-002      # from the repo root
cd swift/indooro-EinkaeuferFinal && swift run compare-positioning <recording.jsonl> --layout <layout.json> --out <dir>
cd swift/indooro-EinkaeuferFinal && swift test --filter IndooroPositioningCompareTests
```

Details, outputs and exit codes: `scripts/field/README.md`, section "Zwei Pipelines vergleichen".

How the two paths are driven (`Compare/ComparisonPaths.swift`): `ReplayPlan` fixes the tick schedule once (virtual clock from the
first line, tick every `updateIntervalSeconds`, lines up to the tick time first, no tick inside the warm-up).
`CurrentPipelinePath` feeds `BeaconMeasurementStore` / `RSSISampleBuffer` and calls `PositioningPipeline.tick` like
`BeaconManager`; a test shows it equals `NavigationReplay` tick for tick without warm-up. `EnginePath` creates a
`PositioningEngine` with a manual clock and a radio without samples, hands it the measurements through `ingest` (what a radio
would deliver) and calls `runTick()` once per scheduled tick.
