## Context

- EP-09 corpus (`add-positioning-benchmark-harness`, design D2, D5, D7, D9): manifest `corpus.json` with suites `smoke`, `tuning`, `scoring`; corpus hash over manifest plus referenced files; `baseline.json` per gated suite with `corpus.sha256`, `revision`, `changeReason`; `simlab benchmark run|check|baseline|report|audit`; exit 5 on a stale baseline; anti-circularity checks in `audit.checks[]` (`held-out` compares layout ids, seeds and swept world values of tuning and scoring); plans committed under `benchmark/corpus/plans/`.
- EP-58 (`add-synthetic-store-generator`, design D2 to D6): archetype files, deterministic `(archetype, seed)` generation, fingerprint and distance, `simlab storegen family` with a family manifest (accepted seeds, skipped seeds with reason, nearest distance, archetype hashes, distance matrix). All outputs labelled synthetic.
- Neither is implemented in `eng/integration` yet (`tools/sim-lab/` has only the prototype). This change is specified against the two merged designs and is not implementable before both are merged (task 0.1).

## Goals / Non-Goals

Goals: a second scoring-grade suite on structurally varied stores; reproducible and reviewable corpus files; no silent skipping; the old suites and baselines keep their meaning; results readable per archetype.

Non-goals: changing EP-09 `layoutgen` corpus layouts, tuning on families, setting accuracy targets (AD-1 sets them only after the first baseline and real recordings), estimator work.

## Decisions

### D1. A new suite, not a replacement or an extension of `scoring`

Alternatives: (a) replace `gen-a/b/c` by families: would invalidate every `scoring` baseline value and remove the only layouts that already exist as EP-09 acceptance material; rejected. (b) Add the stores to `scoring`: the suite's cell count and runtime grow for every scoring run, and one headline mixes two generators; rejected. (c) New suite `store-families` next to `scoring`, same gate rule, own baseline entry: chosen; both suites stay separately interpretable.

Corpus hash: EP-09 defines one hash over the whole corpus, so adding a suite changes it and makes every baseline stale (exit 5). Alternative: make the hash per suite. That changes an EP-09 definition and the meaning of recorded baselines; deferred to the team (Open Question 1). Chosen here: keep the definition, bump `corpusVersion` (minor), re-record the baseline once with `simlab benchmark baseline --reason "add store-families suite; smoke and scoring unchanged"`, and protect the claim "unchanged" with a test (D6).

### D2. Which stores

`simlab storegen family --archetype convenience --archetype discounter --archetype supermarket --archetype large-store --archetype island-market --count 8 --base-seed 8001 --min-distance <EP-58 default> --out <tmp>` (EP-58 D5: for each seed all archetypes in the given order; a candidate is accepted when its distance to every accepted store is at least the minimum). The result is committed, not regenerated at run time. Generation seeds 8001 and up are disjoint from the simulation seeds 1001 to 1010 and from `layoutgen` seeds 9001 to 9003 (EP-09 task 2.2). Layout id: `fam-<archetype>-s<seed>`. The family manifest `families/store-families-v1.json` is the EP-58 family manifest plus `generator`, the exact command line and the sha256 of every committed file.

Eligibility beyond EP-58: the fingerprint distance of a candidate from every `tuning` layout and every other `scoring` layout (`demo-supermarket`, `testroom`, `gen-a`, `gen-b`, `gen-c`, fingerprints computed with the EP-58 `fingerprint.compute` on their files) must be at least the family minimum distance; a candidate below it is skipped with reason `NEAR_EXISTING` and recorded in the manifest like other skipped seeds. This is stronger than the id-disjointness of EP-09 `held-out` and reflects AD-6: held-out by structure, not by name. The `supermarket` archetype is anchored in the demo layout (EP-58 D2), so some `supermarket` seeds will be skipped; that is expected.

### D3. Beacon plans

For each committed layout: `python3 -I scripts/beacon-planner/plan.py <layout> --out <tmp>` with the planner's defaults (target 0.95, `--max-beacons 200`, HDOP 2.5), then the produced `beacons-plan.csv` is copied to `benchmark/corpus/plans/<layout-id>-default.csv`. Exit 0 and exit 2 (target not reached, files still written) are accepted; exit 2 is recorded in the family manifest as `planTargetReached: false` with the printed coverage, because a store the planner cannot cover is a legitimate benchmark condition and dropping it would bias the corpus towards easy stores. Exit 1 and 3 fail the build. The planner command and its version (git blob hash of `plan.py`) are written to `benchmark/corpus/README.md`. The EP-09 rule "the corpus builder never regenerates plans silently" is kept by D5.

### D4. Scenario applicability

`corpus.json` entry per layout: `excludeScenarios: [{"id": "aisle-change", "reason": "NO_CROSS_AISLE", "note": "..."}]`. `build-families` generates every (layout, scenario) with world `nominal`, seed 1 and the layout's plan through the EP-08 generator; success means applicable. A generation error (exit 3 of `simlab generate`) without a matching listed exclusion fails the build and names layout and scenario. The reason codes are checked against the layout: `NO_CROSS_AISLE` only when the EP-58 manifest shows 0 cross aisles, `FEWER_THAN_TWO_AISLES` only when the fingerprint shows fewer than two aisles; otherwise the exclusion itself is an error. At least 11 of the 13 scenarios must apply to each layout (provisional; a layout below that is skipped with reason `TOO_FEW_SCENARIOS`). The audit and the report list every exclusion; the cell counts in the result are the real counts.

### D5. Build and verify commands

`simlab benchmark corpus build-families --out tools/sim-lab/benchmark/corpus [--force]` writes the files of D2 to D4 and refuses to overwrite existing files without `--force`. `simlab benchmark corpus verify-families` regenerates into a temporary directory and compares bytes with the committed files; exit 0 equal, exit 5 different (message names the first differing file). `verify-families` is part of `pytest` (test marker `corpus`, runs in the normal `sim-lab` workflow) so an edited archetype file or generator change that alters committed families fails loudly and needs a deliberate rebuild commit plus a baseline revision.

### D6. Existing suites stay identical

A test `test_corpus_families.py::test_existing_suites_unchanged` compares the `smoke`, `tuning` and `scoring` sections of `corpus.json` with a pinned copy `tests/bench/data/corpus-before-families.json` (the sections as merged by EP-09, copied by task 0.4) and fails on any difference. A run-level check in task 4.4 compares the `smoke` and `scoring` aggregates of the old and the new baseline run within the EP-09 float tolerance (1e-4 relative); the baseline `changeReason` records the outcome.

### D7. Aggregation, report and gate

Cells stay (suite, layout, scenario, world, strategy) over seeds (EP-09 D6). New aggregate level: archetype, the stratified bootstrap over the stores of one archetype (stores as strata, seeds within). The report adds the table "per archetype" (all four aisle shares together, calibration counts, `n` of stores and seeds, `exploratory` when a stratum has fewer than 2 stores) and names the worst store per archetype. Headline: next to EP-09's "worst family" (scenario family) a "worst archetype" value per gated metric. Gate: the existing `regression-rule.json` tolerances apply per (strategy, scenario) aggregate of the suite, as for `scoring`; no new numbers are invented here. A single-store archetype stratum is reported but not gated (a stratum of one store says little about the archetype).

### D8. Audit check

`store-family-held-out` runs in `simlab benchmark audit --suite store-families`: (1) layout ids of the suite are disjoint from `tuning` and `scoring`; (2) simulation seeds are disjoint from `tuning`; (3) pairwise fingerprint distances as in D2; (4) every layout carries `origin: synthetic` in its manifest; (5) every exclusion has a valid reason (D4); (6) `verify-families` passes. It is stored in `audit.checks[]` of every `store-families` result. The checks of EP-09 (`blind-input`, `no-shared-parameters`, `mismatch-margin`, `held-out`, `families`, `external-cross-check`, `labels`) also run on this suite unchanged; `held-out` compares against the `tuning` suite as before.

### D9. CI

`.github/workflows/benchmark.yaml` (EP-09 D11): the job that runs `scoring` also runs `store-families` (same triggers: schedule, `workflow_dispatch`, label `run-benchmark`), uploads the result artefact separately. `smoke` is untouched. The `baseline-revision-check` step covers the new baseline entry through the unchanged rule.

## Risks / Trade-offs

- Runtime: eight stores x up to 13 scenarios x 2 worlds x 10 seeds is 2080 recordings per run, more than `scoring` (3 layouts, 780). Large stores (EP-58 `large-store` up to 72 x 84 m) make recordings longer. Mitigation: nightly and label only; task 4.2 measures generation and replay time and may reduce worlds to one or seeds to the minimum of 10 only within the EP-09 rule (at least 10 seeds per cell); if the measured budget is still exceeded the suite shrinks to the stores with the largest mutual distance, recorded in the family manifest.
- One-time baseline churn for all suites (hash changes). Mitigation: D6 evidence and one reasoned baseline revision.
- Generator drift: a change to EP-58 archetypes changes the committed files' reproduction. Mitigation: `verify-families` in `pytest`.
- Plans that miss the coverage target are kept (D3); the per-archetype numbers then mix strategy weakness with poor beacon coverage. The manifest flag and the report column make it visible.
- Stores generated by the same generator share its blind spots (rectangular outline, integer metre geometry, no pillars, EP-58 D7). A better score on families is not evidence for a real store.

## Migration Plan

Additive. Rollback: remove the suite from `corpus.json`, the `fam-*` files and the new commands, rebuild the baseline with a reason; EP-09 suites are untouched throughout.

## Test Strategy

- Linux, no Swift (stub replay binary of EP-09): `test_families.py` (build is deterministic, eligibility skip `NEAR_EXISTING`, plan exit 2 recorded, reason code validation, applicability failure without exclusion, refuse overwrite without `--force`); `test_corpus_families.py` (existing sections identical, hash changes with a family plan byte, audit check passes and fails on a planted shared id and on a too-close fingerprint, `verify-families` detects a changed byte); report golden file with a stub result containing two archetypes.
- Real `indooro-replay` run in a Linux container for the first baseline (same method as EP-09 task 4.5).
- Local macOS and devices: not needed.

## Definition of Done

- `simlab benchmark audit --suite store-families` passes; `pytest tools/sim-lab/tests -q` green; `verify-families` exit 0.
- `corpus.json` sections of `smoke`, `tuning`, `scoring` identical to the pinned copy; baseline revision recorded with reason; `check` passes for all gated suites.
- `npx -y @fission-ai/openspec@1.3.1 validate wire-generated-store-families-into-benchmark-corpus --strict` passes.

## Open Questions for the team

1. Hash per suite instead of one corpus hash (would avoid cross-suite baseline churn; changes an EP-09 definition).
2. Should the `scoring` suite eventually include families so the headline covers both generators (needs agreement of the EP-09 owner and a baseline revision)?
3. Eight stores and the provisional 11-of-13 applicability rule: enough, or should a store with a missing scenario class be fixed in the archetype instead of excluded?
4. Keep stores whose beacon plan misses the coverage target (decision D3), or require a reached target?
