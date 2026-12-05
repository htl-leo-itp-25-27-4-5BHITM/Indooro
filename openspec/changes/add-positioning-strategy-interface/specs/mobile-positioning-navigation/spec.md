## REMOVED Requirements

### Requirement: Offline comparison of the current pipeline and the positioning engine
**Reason**: The comparison runs `PositioningEngine` and the app pipeline through the same `PositioningPipeline` maths (audit `docs/engineering/audit/01-ios-positioning.md`; the sample file of the original comparison shows identical numbers for both paths). It cannot show a gain and its two-path shape (`current`, `engine`) cannot take a third method. The macOS-only command line `compare-positioning` also cannot run on Linux CI.
**Migration**: Use the capability `positioning-strategy`: requirement "Headless replay runs any number of strategies over one recording" (command `indooro-replay`, schema `indooro-position-comparison/2`). The truth-track rules, the figures (median, P90, P95, shares within 2, 3 and 5 m, outage rate, jump rate), determinism, the SYNTHETIC label and the session statement carry over unchanged to the new requirements `Truth reference and figures of the replay` and `Replay output is deterministic and labelled`. The scenario "Both paths agree where they share the core" becomes the golden-trace requirement.

### Requirement: Pre-registered decision rule for the positioning engine
**Reason**: The rule decides on `PositioningEngine`, whose maths equals the app pipeline, and is therefore an answer to a question that no longer exists. Its structure (minimum number of runs, tolerance, outcomes, stated limits) is kept for the real candidate estimators (`gridBayes`).
**Migration**: `docs/pilot-readiness/hardware/POSITIONING_DECISION.md` is rewritten to compare a candidate strategy with a baseline strategy; see the requirement `Pre-registered decision rule compares strategies` in the capability `positioning-strategy`.
