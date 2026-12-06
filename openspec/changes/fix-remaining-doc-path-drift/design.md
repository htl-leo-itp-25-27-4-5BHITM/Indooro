## Context

EP-30 added `scripts/docs/check-doc-references.mjs` with `include`, `exclude` and `allow` lists in `scripts/docs/doc-reference-check.json`; CI runs it in `.github/workflows/docs-check.yaml`. Its first run allowed everything it could not fix inside that change's scope. This change finishes that triage and widens the scope to the other living documents.

## Goals / Non-Goals

- Goal: no allow entry that hides a plain error; snapshot documents are marked as such instead of allowed token by token; the living documents that the check does not read yet are read.
- Non-goal: rewriting history; checking prose; changing the checker's logic.

## Decisions

1. **RUNBOOK is history, not living.** It says "Stand 2026-09-21", predates every `eng/` change and names the removed branch and archive as events. Alternatives: rewrite it (large, no reader, contradicts the rule that history is only marked); keep five allow entries (hides that the document is dead). Chosen: banner plus `exclude` with reason. Other documents that cite "RUNBOOK 0.4" in allow reasons stay valid (the text of RUNBOOK is unchanged).
2. **pilot-data README is a plain error**: fix the path to the root `demoproducts.ndjson`. Check with `head -2 demoproducts.ndjson` that it is the `bulk-pairs` form.
3. **Widen `include` by documents that people read as current**: root `README.md`, `HANDOFF.md`, `DEPLOYMENT.md`, `recording/README.md`, `pilot-showcase/README.md`, `docs/admin-rebuild/*.md` (top level, no `evidence/`), `tools/sim-lab/docs/*.md`. `README.md` and `DEPLOYMENT.md` pass already; they are included so they stay that way. Not widened: `docs/engineering/**` (names future files by design), `docs/specs`, `docs/audit`, `docs/reviews`, `docs/polish`, `docs/dev` (no findings, or history).
4. **Per finding rule**: wrong or abbreviated path: write the full path. Generated or git-ignored output (`admin/next/`, `showcase/`, `tools/sim-lab/.work`): allow entry with reason naming the ignore rule or generator. Spec not archived yet (`recording-format`): name the change path that holds it, as the text already does as a fallback; if `openspec/specs/recording-format` exists at implementation time, the finding is gone.
5. The `admin-rebuild` documents are dated evidence in part. If an implementer finds a document that is pure history (dated header, no maintenance), it goes to `exclude` with reason, like RUNBOOK; a living operations document is never excluded (EP-30 rule).

## Risks

- A widened `include` makes later unrelated PRs fail when they add a dead path to these documents. That is the purpose; the checker prints file and line.
- Stale allow entries fail the check: removing a document from `include` or fixing a path requires removing its allow entry in the same commit.

## Open questions for the team

- Is `docs/RUNBOOK.md` still wanted at all, or should it be deleted? (Banner for now.)
- Should `docs/engineering/**` get its own include with a convention for future file names? (Out of scope here.)
