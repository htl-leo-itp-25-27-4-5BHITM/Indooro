## Why

PR 337 (EP-30 `fix-engineering-doc-drift`) lists under "Found, not fixed": `docs/RUNBOOK.md` and `scripts/pilot-data/README.md` name files that no longer exist (allowed, not rewritten). Reproduced on `eng/integration` (d5011d20), 2026-12-06:

- `node scripts/docs/check-doc-references.mjs` prints nothing, exit 0; `node --test "scripts/docs/*.test.mjs"` passes 36 of 36. The check is green only because `scripts/docs/doc-reference-check.json` allows the findings. Running the same checker with `allow: []` and the current `include` list prints 21 dead references. Five of them are the two documents of the source line:
  - `docs/RUNBOOK.md:6`, `:27`, `:35` `openspec/full-sync-2026-09-21` (branch name), `:37` `swift/indooro-EinkaeuferFinal.zip` (moved to the trash, git-ignored), `:38` `documentation/LEOCLOUD_HOSTING_GUIDE_GENERAL.md` (deliberately not committed). The document is a snapshot ("Stand 2026-09-21") and says so only in a table cell.
  - `scripts/pilot-data/README.md:82` `backend/indooro_server/demoproducts.ndjson`. This one is a plain error: the file now lives at the repository root (`demoproducts.ndjson`, 306 lines, `{"index": ...}` pairs, i.e. the `bulk-pairs` format the line describes). The allow entry says "no longer in the repository", which is wrong.
  - The other 16 are justified allow entries (generated render output, git-ignored `.env`, operator-created directory) and stay.
- The check only reads `docs/*.md`, `docs/pilot-readiness/**`, `tools/beacon-lab/docs/*.md`, `scripts/**/README.md`, `spatial/README.md`. Running it with `include` set to other living documents finds 11 more dead references, none of them guarded by CI:
  - `HANDOFF.md:30` `backend/.../META-INF/resources/` (abbreviated)
  - `docs/admin-rebuild/CHANGE_COORDINATION.md:14` `admin-ui/tests/browser/catalog-import.spec.ts` (the file is `catalog-import-session.spec.ts`)
  - `docs/admin-rebuild/DEVELOPER_OPERATIONS.md:19` `.../resources/admin/next/` (build output, not committed)
  - `docs/admin-rebuild/ROUTE_INVENTORY.md:62` `api/client.ts` (is `admin-ui/src/api/client.ts`)
  - `docs/admin-rebuild/VERIFICATION_REPORT.md:23` `backend/.../resources/admin/` (abbreviated)
  - `recording/README.md:4` `openspec/specs/recording-format` (not archived yet)
  - `pilot-showcase/README.md:24`, `:25`, `:72` (two abbreviated, `showcase/` is git-ignored)
  - `tools/sim-lab/docs/BENCHMARK.md:37`, `SENSITIVITY.md:26` `tools/sim-lab/.work` (git-ignored work directory)
- History is not part of this change and is not rewritten: dated audits and reports (`docs/engineering/audit/**`, `docs/audit/*`, `docs/specs/*`, `docs/reviews/*`, `docs/pilot-readiness/0?_*.md`, archived changes) show about 70 more dead references by design. `docs/engineering/**` is program text with its own conventions (future file names in the backlog) and stays out.

## What Changes

- `scripts/pilot-data/README.md` line 82: point to the root `demoproducts.ndjson` (verify the format first); remove its allow entry.
- `docs/RUNBOOK.md`: a one-line history banner under the title (snapshot of 2026-09-21, not maintained, current state in `docs/pilot-readiness/` and `docs/engineering/STATUS.md`). The text is not rewritten. `scripts/docs/doc-reference-check.json` gets an `exclude` entry for it with the reason "dated snapshot"; its five allow entries are removed.
- Extend `include` with the living documents above (`HANDOFF.md`, `DEPLOYMENT.md`, `README.md`, `recording/README.md`, `pilot-showcase/README.md`, `docs/admin-rebuild/*.md`, `tools/sim-lab/docs/*.md`). Fix the wrong paths in them (full path instead of `...`, correct file name), add an allow entry with reason for generated or git-ignored output, and mark `recording/README.md:4` correctly.
- Add the new requirement to `documentation-integrity`.

## Capabilities

### New Capabilities
None.

### Modified Capabilities
- `documentation-integrity` (ADDED requirement; the capability comes from EP-30 `fix-engineering-doc-drift`, still unarchived in `openspec/changes/`, so no MODIFIED text exists yet)

## Impact

- Files: `scripts/pilot-data/README.md`, `docs/RUNBOOK.md`, `HANDOFF.md`, `docs/admin-rebuild/{CHANGE_COORDINATION,DEVELOPER_OPERATIONS,ROUTE_INVENTORY,VERIFICATION_REPORT}.md`, `recording/README.md`, `pilot-showcase/README.md`, `tools/sim-lab/docs/{BENCHMARK,SENSITIVITY}.md` (only if a fix, not an allow entry, is chosen), `scripts/docs/doc-reference-check.json`, `scripts/docs/check-doc-references.test.mjs` (one config test).
- API, migrations, dependencies: none. Cloud class 1. Size about 60 changed lines. Lane `docs`; shares `scripts/docs/` and `doc-reference-check.json` with EP-30 (merged) and EP-63 (own file names only).
- Conflicts: other planned changes that edit `recording/README.md` (EP-25 family) or `tools/sim-lab/docs/*` (EP-59 etc.); the edits here are single lines.
- Not in the change: rewriting any history document, `docs/engineering/**`, `docs/specs`, `docs/audit`, `docs/reviews`, prose or number checks, Android, a rule for `...` abbreviations in the checker (the text is fixed instead).
