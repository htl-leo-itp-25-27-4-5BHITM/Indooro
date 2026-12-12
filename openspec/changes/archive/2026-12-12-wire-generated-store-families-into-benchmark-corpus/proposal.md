## Why

EP-09 (`add-positioning-benchmark-harness`) scores estimators on three layouts from its own `simlab layoutgen` (`gen-a`, `gen-b`, `gen-c`), all with one block pattern (parallel aisles, optional cross aisles). EP-58 (`add-synthetic-store-generator`) adds a richer generator (five archetypes, front zone with entrance and checkout row, grid and island patterns, a structural fingerprint and a family selection by distance) and states in its proposal and design that wiring its output into the corpus is a follow-up edit of EP-09's corpus ("not in this change", Open Question on whether families go into the scoring suite). This change is that follow-up. Evidence (read from both change directories; neither is implemented yet, `tools/sim-lab/` holds only the old prototype modules `estimators.py`, `layout.py`, `metrics.py`, `signal.py`, `walker.py`):

- EP-09 design D2 and the spec requirement "The corpus is versioned and the tuning and scoring suites are disjoint": the corpus hash covers `corpus.json` and every referenced layout, plan, world and scenario file; a baseline is valid only for the hash it records (exit 5 otherwise). Any corpus addition therefore needs a deliberate baseline revision.
- EP-09 D5: plans are produced by `scripts/beacon-planner/plan.py` at corpus build time and committed as `benchmark/corpus/plans/<layout>-<spacing>.csv`; "the corpus builder never regenerates them silently". EP-58 produces layouts only, no plans.
- EP-58 D5/D6: `simlab storegen family --archetype ... --count N --min-distance D` writes layouts, manifests (`indooro-storegen-manifest/1`) and a family manifest (`indooro-storegen-family/1`) with accepted and skipped seeds and the pairwise distance matrix, deterministic for the same input.
- EP-08 validates the 13 catalogue scenarios only on the two builtin layouts. Some scenarios need structure a generated store may lack (`aisle-change` goes "via cross aisle", EP-08 D8; EP-58 `convenience` and `discounter` allow zero cross aisles). Without a rule, the corpus either fails at run time or skips cells silently.
- The word "family" is already used by EP-09 for the scenario families `matched` and `mismatched` (audit check `families`). This change says "store family" throughout and names the new suite `store-families`.

## What Changes

- New suite `store-families` in `benchmark/corpus.json` (corpus version minor bump): eight generated stores from `simlab storegen family` (five archetypes available, base seed 8001, minimum distance as set by EP-58 task 4.4), all 13 scenarios where applicable, the two held-out worlds `heldout-1`, `heldout-2`, seeds 1001 to 1010, same strategies as `scoring`. Scoring-grade: nobody tunes against it.
- Committed corpus data under `tools/sim-lab/benchmark/corpus/`: the eight layouts (`layouts/fam-<archetype>-s<seed>.json`), their `.storegen.json` manifests, the family manifest `families/store-families-v1.json`, and the beacon plans (`plans/fam-<archetype>-s<seed>-default.csv`) produced once by `scripts/beacon-planner/plan.py` with its default parameters. A new command `simlab benchmark corpus build-families` writes them; `... verify-families` regenerates into a temporary directory and fails on any byte difference, so nothing is regenerated silently.
- Explicit scenario applicability: `corpus.json` lists `excludeScenarios` per layout with a reason code from a closed set (`NO_CROSS_AISLE`, `FEWER_THAN_TWO_AISLES`, `NOT_GENERATABLE` plus free text). `build-families` runs `simlab generate` for every (layout, scenario) with the nominal world and seed 1 and fails on a generation error that has no listed reason; the audit prints the exclusions; at least 11 of 13 scenarios must apply per layout.
- Audit: new check `store-family-held-out` (suite `store-families`): the layout ids differ from every `tuning` and `scoring` layout, and the EP-58 fingerprint distance from every tuning layout (`demo-supermarket`, `testroom`) and every other scoring layout (`gen-a`, `gen-b`, `gen-c`) is at least the family minimum distance, else the store is not eligible. Check ids `held-out`, `families` and the others keep their meaning.
- Reports and gate: the per-archetype breakdown table (aggregate over the stores of one archetype, worst store listed), the headline "worst archetype" next to "worst family"; the existing regression rule applies to the `store-families` aggregates with the same tolerances; `baseline.json` gets an entry for the new suite at the next baseline revision.
- Existing suites do not change: `smoke`, `tuning`, `scoring` keep layouts, scenarios, worlds, seeds. A regression test compares their aggregates before and after the corpus edit (identical within the float tolerance of EP-09) and the baseline revision reason says so.
- CI: the `store-families` suite runs where `scoring` runs (schedule, `workflow_dispatch`, label `run-benchmark`), never on every pull request.

## Capabilities

### New Capabilities

- `benchmark-store-families`: committed generated store families in the benchmark corpus: reproducibility, held-out rule by structure, scenario applicability, reporting per archetype, baseline entry.

### Modified Capabilities

- None. The requirements of `positioning-benchmark` (EP-09, not yet archived, so a MODIFIED delta could not validate) are refined additively; nothing in them is contradicted. The human who archives both changes in order can fold the requirements together.

## Impact

- Files (lane `simlab`, `tools/sim-lab/**` only): new `indooro_sim/bench/families.py` (build, verify, applicability, held-out check), `tests/bench/test_families.py`, `tests/bench/test_corpus_families.py`, `benchmark/corpus/layouts/fam-*.json`, `benchmark/corpus/layouts/fam-*.storegen.json`, `benchmark/corpus/families/store-families-v1.json`, `benchmark/corpus/plans/fam-*-default.csv`, `benchmark/corpus/README.md` (planner and generator commands); edited `benchmark/corpus.json`, `indooro_sim/bench/corpus.py`, `audit.py`, `report.py`, `cli.py` (subcommands under the existing `benchmark` group), `benchmark/baseline.json` and `BASELINE.md` (via `simlab benchmark baseline`, one revision), `.github/workflows/benchmark.yaml` (suite name in the existing scoring job only; lane `ci` edit limited to that line), `tools/sim-lab/docs/BENCHMARK.md`.
- No Swift, backend, OpenAPI or product layout change. `scripts/beacon-planner/**` is used, not edited.
- Dependencies by EP id: hard EP-58 (`storegen family`, fingerprint, manifests) and EP-09 (corpus, runner, audit, baseline protocol, CI job); both depend on EP-08. Soft EP-62 (report generator also shows the per-archetype table), EP-26, EP-17 (may reference the family manifest), EP-84 (CI gate for simulated outputs: the committed families are such outputs).
- Shared files that can conflict: `corpus.json`, `baseline.json`, `BASELINE.md`, `cli.py`, `benchmark.yaml` (EP-09 owner, EP-62, EP-84). One writing change at a time in lane `simlab`.
- Cloud class 1 for everything except the first baseline run with the real `indooro-replay` binary, which EP-09 also performs in a Linux container (class 1 as designed there); the review of tolerances and of the first per-archetype numbers is `(Mensch: Team)`.
- NOT in this change: new archetypes or generator changes (EP-58), replacing or removing `gen-a/b/c`, moving the `tuning` suite, estimator changes, any claim that a generated store represents a real one, beacon planner changes, tolerance tuning beyond the first review, a nightly job for families separate from scoring.
