## REMOVED Requirements

### Requirement: Offline comparison of the current pipeline and the positioning engine
**Reason**: The offline replay shares the same estimator math and its two-path schema cannot represent additional estimators. On-device adapter and radio input-delivery and timing parity remain required for the `BeaconManager` migration.
**Migration**: Use `indooro-replay` and the `positioning-strategy` replay requirements for offline estimator comparison, preserving truth rules, metrics and determinism. The tick-for-tick shared-core regression is covered by the golden trace and strategy agreement tests. (Mensch: Team-Entscheid) Task 9.7 of `modernize-ios-client-architecture` still requires on-device evidence of input-delivery and timing parity between the old and new radio paths, plus switching store detection and layout loading, before deleting `BeaconManager`. The team must agree how to collect and accept that evidence. N-strategy replay compares estimator outputs from the same delivered inputs.

### Requirement: Pre-registered decision rule for the positioning engine
**Reason**: The engine-versus-current decision rule compares two callers of the same estimator. The candidate strategy decision rule applies to algorithm selection.
**Migration**: `docs/pilot-readiness/hardware/POSITIONING_DECISION.md` is rewritten to compare a candidate strategy with a baseline strategy; see the requirement `Pre-registered decision rule compares strategies` in the capability `positioning-strategy`.
