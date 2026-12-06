## 0. Preconditions

- [x] 0.1 Branch `eng/fix-remaining-doc-path-drift` from `eng/integration`. Baseline: `node scripts/docs/check-doc-references.mjs; echo $?` (0) and `node --test "scripts/docs/*.test.mjs"` (all pass).
- [x] 0.2 Re-verify the evidence of `proposal.md` (a path may have been fixed meanwhile): `ls demoproducts.ndjson backend/indooro_server/demoproducts.ndjson`, `head -2 demoproducts.ndjson`, `ls openspec/specs | grep recording`, `git check-ignore -v tools/sim-lab/.work backend/indooro_server/src/main/resources/META-INF/resources/showcase`. Drop an item that no longer reproduces.

## 1. Tests first

- [x] 1.1 In `scripts/docs/check-doc-references.test.mjs` add a test that reads `scripts/docs/doc-reference-check.json` and asserts: no `allow` entry has `doc` `docs/RUNBOOK.md` or the token `backend/indooro_server/demoproducts.ndjson`; `exclude` contains `docs/RUNBOOK.md` and `docs/admin-rebuild/VERIFICATION_REPORT.md`, each with a non-empty reason; `include` covers `README.md`, `HANDOFF.md`, `DEPLOYMENT.md`, `recording/README.md`, `pilot-showcase/README.md`, `docs/admin-rebuild/*.md`, `tools/sim-lab/docs/*.md`. Add a second test that runs `checkRepo` on the real repository with the real configuration and asserts zero findings and that every `allow` entry still matches a finding (stale entries fail). Run `node --test "scripts/docs/*.test.mjs"`: the first test fails (expected red).
- [x] 1.2 In the configuration, widen `include` and run `node scripts/docs/check-doc-references.mjs`: 11 new findings of `proposal.md` appear (expected red; reproduced at review with `allow: []`: 21 before, 32 after widening).

## 2. Fix

- [x] 2.1 `scripts/pilot-data/README.md` line 82: `demoproducts.ndjson` (repository root). Remove the allow entry.
- [x] 2.2 `docs/RUNBOOK.md`: banner under the title, German like the document: `> **Historie:** Stand 2026-09-21, wird nicht mehr gepflegt. Aktueller Stand: docs/engineering/STATUS.md und docs/pilot-readiness/.` (use backticked paths that exist). No other edit. Add the `exclude` entry with reason, remove its three allow entries (five references).
- [x] 2.3 Full paths: `HANDOFF.md:30`, `docs/admin-rebuild/ROUTE_INVENTORY.md:62` (`admin-ui/src/api/client.ts`), `pilot-showcase/README.md:24` (`backend/indooro_server/src/main/resources/META-INF/resources/customer/route.js`) and `:25` (`swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/TourPlanner.swift`; confirm with `ls`). `docs/admin-rebuild/CHANGE_COORDINATION.md:14`: read the row; if it means the existing spec use `catalog-import-session.spec.ts`, else keep the name as a planned file and say so in the text.
- [x] 2.4 `recording/README.md:4`: if `openspec/specs/recording-format` still does not exist, drop the backticks around the future path or name only the change path.
- [x] 2.5 Allow entries with reason for `docs/admin-rebuild/DEVELOPER_OPERATIONS.md` `.../admin/next/` (output of `npm run package:candidate`; use the full path), `pilot-showcase/README.md` `.../showcase/` (git-ignored), `tools/sim-lab/docs/BENCHMARK.md` and `SENSITIVITY.md` `tools/sim-lab/.work` (`.gitignore` line "/tools/sim-lab/.work/"). `docs/admin-rebuild/VERIFICATION_REPORT.md`: no edit, `exclude` entry with reason "dated verification report, Stand 2026-10-16" (design decision 5). Other pure-history documents found go to `exclude` as well.
- [x] 2.6 Do not edit history (`docs/engineering/audit/**`, `docs/audit`, `docs/specs`, `docs/reviews`, archived changes) or any file outside the list of `proposal.md` Impact.

## 3. Final verification

- [x] 3.1 `node scripts/docs/check-doc-references.mjs; echo $?` prints nothing and `0`; `node --test "scripts/docs/*.test.mjs"` passes.
- [x] 3.2 Mutation check: change one token in `HANDOFF.md` to a missing path, confirm exit 1 and the line, restore it.
- [x] 3.3 `git diff --stat` touches only the files of `proposal.md` Impact.
- [x] 3.4 `npx -y @fission-ai/openspec@1.3.1 validate fix-remaining-doc-path-drift --strict` and `validate --all --strict` pass.
- [ ] 3.5 Set the backlog status in `docs/engineering/backlog.yaml`, tick this file, open the PR against `eng/integration` listing every allow and exclude entry with its reason under "Deviations".
