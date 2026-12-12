## 0. Preconditions

- [x] 0.1 Confirm `add-simulation-lab-core` (EP-08) is merged: `ls tools/sim-lab/pyproject.toml tools/sim-lab/indooro_sim/{spatial,rng,cli}.py` and `grep -n "layout" tools/sim-lab/indooro_sim/rng.py`. If missing, stop and report BLOCKER (no private generator or private spatial code is written here).
- [x] 0.2 Confirm the spatial reference and vectors exist: `ls spatial/reference/spatial_model.py spatial/vectors/*.json` and that `python3 -I -m pytest tools/sim-lab/tests/test_spatial_vectors.py` passes.
- [x] 0.3 Record the starting state: `git log -1 --format=%H`, `python3 --version` (>= 3.11), `ls tools/sim-lab/indooro_sim tools/sim-lab/benchmark 2>/dev/null` (EP-09 may or may not be merged; if `simlab layoutgen` exists, read it and keep its names untouched), `grep -n "storegen" tools/sim-lab/indooro_sim/cli.py` (must be empty).
- [x] 0.4 Check the backend rules in `backend/indooro_server/src/main/java/at/htl/service/LayoutDocumentValidator.java` (methods `validate`, `validateMobileElementIds`, `validatePublishedShelfRouting`, constants) still match design D4 item 4; adapt design and spec if they changed.
- [x] 0.5 Create branch `eng/add-synthetic-store-generator` from `eng/integration`; run `npx -y @fission-ai/openspec@1.3.1 validate add-synthetic-store-generator --strict`.

## 1. Schemas, archetypes, samples (tests first)

- [x] 1.1 Write `tools/sim-lab/tests/storegen/test_archetype_schema.py`: valid and invalid samples (unknown key, `lo > hi`, aisle width 4, non-integer size, missing field, unknown pattern); expect failure until 1.2.
- [x] 1.2 Add `tools/sim-lab/storegen/schema/indooro-storegen-archetype-1.schema.json`, `...manifest-1...`, `...family-1...` and samples under `tools/sim-lab/storegen/schema/samples/{valid,invalid}/`; implement `indooro_sim/storegen/archetype.py` (`load`, `validate`, `sha256`) with canonical JSON hashing (sorted keys, no whitespace).
- [x] 1.3 Add the five archetype files from design D2 under `tools/sim-lab/storegen/archetypes/`; each value is class `assumption` except `supermarket` (`origin: demo-layout`); record in each file's `description` which numbers come from `default-layout.json`.
- [x] 1.4 Verification: `pytest tools/sim-lab/tests/storegen/test_archetype_schema.py`.

## 2. Generator and validation (tests first)

- [x] 2.1 Write `tests/storegen/test_build.py`: determinism (two runs equal bytes, other seed differs, other archetype differs), only types `shelf`/`checkout`/`entrance`, integer geometry, ids and categories per spec, `shopName` label, constant `exportDate`, no wall-clock use (monkeypatch `time.time` to raise), no absolute path in manifest.
- [x] 2.2 Write `tests/storegen/test_validate.py`: one positive case and one negative case per finding code (`E_OVERLAP`, `E_OUTSIDE_GRID`, `E_UNREACHABLE_SHELF`, `E_POCKET`, `E_AISLE_WIDTH`, `E_BACKEND_RULE`, `E_RANGE`), including a backend-rule negative test per rule of D4 item 4.
- [x] 2.3 Implement `indooro_sim/storegen/build.py` (D3: structure draw, grid computation, patterns `parallel`, `grid`, `islands`, front zone, entrance, checkouts, wall shelving, element emission, canonical JSON writer) using `indooro_sim.rng.stream`.
- [x] 2.4 Implement `indooro_sim/storegen/validate.py` (D4) using `indooro_sim.spatial.derive`; implement the redraw loop (at most 50 draws) and `E_STOREGEN_NO_FIT`.
- [x] 2.5 Calibrate the aisle probe (D4 item 3) on the first generated fixtures: confirm with `indooro_sim.spatial` that probe cells in the middle of block segments return the intended aisle; if a pattern needs a different probe rule, write it down in `STOREGEN.md` and in design D4 (a documented adjustment, not a loosened check).
- [x] 2.6 Write `tests/storegen/test_archetypes_batch.py`: seeds 1 to 200 for each archetype produce no finding and mean `draws` at most 5; size, shelf count and checkout count lie in the archetype ranges. Measure runtime; keep the batch under 60 s on the CI runner (reduce seeds per archetype, in a recorded edit of this task, if not).
- [x] 2.7 Verification: `pytest tools/sim-lab/tests/storegen`.

## 3. Fingerprint and family (tests first)

- [x] 3.1 Write `tests/storegen/test_fingerprint.py`: equal layouts distance 0, symmetry, bounds, each feature changes the distance in the expected direction on hand-built layouts, the demo layout `backend/indooro_server/src/main/resources/default-layout.json` yields a fingerprint without error, `deadEndAisles` on a hand-built dead-end aisle.
- [x] 3.2 Implement `indooro_sim/storegen/fingerprint.py` (features from the derived model only, scale table, `distance`).
- [x] 3.3 Write `tests/storegen/test_family.py`: threshold honoured for every pair, determinism, skipped seeds listed with reason, exhaustion exit code 4, manifest validates against the family schema.
- [x] 3.4 Implement `indooro_sim/storegen/family.py` (greedy acceptance, family manifest, pairwise matrix).
- [x] 3.5 Verification: `pytest tools/sim-lab/tests/storegen/test_fingerprint.py tools/sim-lab/tests/storegen/test_family.py`.

## 4. CLI, fixtures, documentation

- [x] 4.1 Write `tests/storegen/test_cli.py`: exit codes 0, 2, 3, 4; output confined to `--out`; unknown archetype lists ids; `describe archetypes|limits|schema`; `check` on the demo layout with `--no-archetype`; works with `indooro_sim.bench` not importable (stub import hook).
- [x] 4.2 Implement `indooro_sim/storegen/cli.py` and register the `storegen` group in `indooro_sim/cli.py` (one registration line; keep other groups untouched).
- [x] 4.3 Generate one fixture per archetype with seed 1 into `tools/sim-lab/storegen/fixtures/` and add `tests/storegen/test_fixtures.py` (regeneration equals committed bytes; deny-list scan with `tests/storegen/deny_list.txt` containing the demo shop name and chain terms; each fixture validates).
- [x] 4.4 Choose the default `--min-distance`: generate 100 seeds per archetype, compute within-archetype and between-archetype distance quantiles, write the numbers and the chosen default (provisional) into `STOREGEN.md` and set the constant; update spec scenario values only if the default is quoted there.
- [x] 4.5 Add `tools/sim-lab/docs/STOREGEN.md`: purpose, commands, archetype table with origin class, fingerprint features and scale table, limits (D7), "all outputs are synthetic" statement, how to add an archetype. Link it from `tools/sim-lab/README.md` (one line).
- [x] 4.6 If `tools/sim-lab/pyproject.toml` lists data files explicitly, add `storegen/**` as package data; verify `pip install -c tools/sim-lab/constraints.txt -e "tools/sim-lab[dev]"` and `simlab storegen describe archetypes` from a different working directory.
- [x] 4.7 Consumer smoke: for each fixture run `python3 -I scripts/beacon-planner/plan.py <fixture> --out <tmp>` and record exit codes in the PR; a failure is reported as a finding of the layout format assumption, not hidden.
- [ ] 4.8 (Mensch: store operator or team) Review the five archetypes for plausibility; record the outcome in `STOREGEN.md` under "Review status". Not required for merge; do not tick without a named reviewer.

## 5. Final verification

- [x] 5.1 `pytest tools/sim-lab/tests` (whole package, including EP-08 tests) passes without network.
- [x] 5.2 A 12-store family across all archetypes generated twice: `simlab storegen family --archetype convenience --archetype discounter --archetype supermarket --archetype large-store --archetype island-market --count 12 --base-seed 100 --out A` and `--out B`; `diff -r A B` is empty.
- [x] 5.3 `git diff --stat origin/eng/integration` shows only files listed in the proposal Impact plus the registration line in `indooro_sim/cli.py`.
- [x] 5.4 `npx -y @fission-ai/openspec@1.3.1 validate add-synthetic-store-generator --strict` passes.
- [x] 5.5 Update `docs/engineering/backlog.yaml` status of EP-58 and tick tasks only for steps done.
