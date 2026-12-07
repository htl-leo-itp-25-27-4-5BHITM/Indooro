## 0. Preconditions

- [ ] 0.1 `scripts/field/positioning_verdict.py` has `_figure` without `isfinite`: `grep -n "isfinite" scripts/field/positioning_verdict.py` is empty. If not, stop.
- [ ] 0.2 No other change is writing in lane `field` (`docs/engineering/backlog.yaml` lanes; `routine/LOG.md`).
- [ ] 0.3 Baseline: `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'` passes (this is the command of `.github/workflows/field-tools.yaml`).

## 1. Test first

- [ ] 1.1 In `scripts/field/test_positioning_verdict.py` add tests with `comparison_v2` and `comparison` (use `float("nan")`, `float("inf")`, `float("-inf")`; `json.dumps` writes them as `NaN`, `Infinity`, `-Infinity`): (a) three runs with candidate median and p90 NaN: `pv.evaluate` has `accepted == []`, three rejections with "nicht berechenbar", `verdict == "EXPLORATIV"`, and the CLI output (`self.verdict`) contains "ERGEBNIS: EXPLORATIV" and not "GLEICHWERTIG"; (b) `qualify` for candidate `p90` `inf`, baseline `median` `-inf`, `outageRate` NaN: no run, reason has "nicht berechenbar"; (c) `epochsWithTruth` NaN and `inf`: no run; (d) the same cases for the legacy `/1` helper (`engine` NaN); (e) finite equal runs still give GLEICHWERTIG (existing test stays).
- [ ] 1.2 Run `python3 -I -m unittest scripts.field.test_positioning_verdict` from the repo root (or the discover command): the new tests fail on the NaN and inf cases.

## 2. Fix

- [ ] 2.1 In `scripts/field/positioning_verdict.py` add `import math`; make `_figure` return `float(value)` only when `math.isfinite(value)`, else `None`.
- [ ] 2.2 In `qualify`, after computing `delta[key]`, return `None, f"{key} nicht berechenbar (keine gültigen Schätzungen oder Paare)"` when `not math.isfinite(delta[key])`.
- [ ] 2.3 Task 1.1 passes.

## 3. Verification

- [ ] 3.1 `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'` passes.
- [ ] 3.2 Re-run the reproduction of `proposal.md` (scratch dir outside the repo, `python3 -I`): `rejected` has three entries, verdict `EXPLORATIV`.
- [ ] 3.3 `npx -y @fission-ai/openspec@1.3.1 validate reject-non-finite-figures-in-positioning-verdict --strict` and `validate --all --strict`.
- [ ] 3.4 (Mensch: archive order) `positioning-strategy` exists only in the unarchived change `add-positioning-strategy-interface`. Archive that change first, then this one. Do not run `openspec archive` in this change.
