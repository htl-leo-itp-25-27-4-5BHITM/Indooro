## Context

Audit findings on documentation drift are scattered over `audit/02` (lab docs), `audit/03` (backend and onboarding docs) and `audit/04` (status, counts). This change fixes the verified ones and adds a mechanical guard so that new drift of the cheapest kind (a path that does not exist) fails a pull request.

Verified state (worktree `eng/plan-fix-engineering-doc-drift`, base `eng/integration`):

- Markdown links: a scan of `docs/pilot-readiness`, `docs/engineering`, `docs/*.md` and `tools/beacon-lab/docs` finds 83 relative links, none broken. The defects are in backticked paths, not in link syntax.
- Backticked paths: 306 tokens that start with a repository top-level directory; 42 do not resolve from the repository root. After resolving against the document's own directory (`kit/…`, `docs/SYNTHETIC_DATA.md` inside `tools/beacon-lab`) the real defects are the ones listed in the proposal; the rest are branch names (`docs/engineering-program`), planned files (`recording/schema/indooro-recording-3.schema.json` in `CHANGE-BACKLOG.md`), symbol suffixes (`file.py::_aisle_labels`), placeholders (`docs/pilot-readiness/evidence/…`) and git-ignored files (`api-tests/httpyac/.env`).
- No Node tooling exists at the repository root for scripts of this kind besides `scripts/contract/*.mjs` (plain Node, `node --test`, e.g. `scripts/contract/check-parity.test.mjs`). The checker follows that pattern. `admin-ui/.nvmrc` pins the Node version used by CI workflows (`node-version-file`).
- `.github/workflows/spatial-model.yaml` is the precedent for a small path-filtered workflow in its own file, triggered on pull requests to `main` and `eng/integration`.

## Goals / Non-Goals

**Goals:**
- Fix every verified contradiction listed in the proposal, in the smallest wording change that makes the document true.
- A deterministic check that fails when a living document names a repository path that does not exist.
- Zero new dependencies, runs in a few seconds, no network.

**Non-Goals:**
- Verifying prose claims (numbers, behaviour). Only paths and links are machine-checked; the rest is fixed by hand here.
- Checking OpenSpec change documents (`openspec/changes/**`) or `docs/engineering/**` program documents: they name files that do not exist yet by design.
- Rewriting historical snapshots.

## Decisions

### 1. Which documents are "living"

`include` globs in `scripts/docs/doc-reference-check.json`: `docs/pilot-readiness/**/*.md`, `docs/*.md`, `tools/beacon-lab/docs/*.md`, `scripts/**/README.md`, `spatial/README.md`. `exclude`: `docs/pilot-readiness/0[1-8]_*.md` (dated analyses), `docs/pilot-readiness/releases/RELEASE_20*.md`, `docs/pilot-readiness/team/SPRINT_*.md`, `docs/reviews/**`, `docs/audit/**`, `docs/polish/**`, `docs/admin-rebuild/**`, `docs/specs/**`, `docs/engineering/**`, `**/node_modules/**`. The implementer runs the checker once with the include list, and moves a document to `exclude` only with a reason in the config (field `exclude` is a list of `{glob, reason}`); the default is to fix, not exclude.

Alternative: check every `*.md`. Rejected: historical analyses legitimately name files that were later moved; a noisy check gets disabled.

### 2. What counts as a path token

A token inside single backticks (code fences removed first) that: contains `/`; starts with a top-level directory that exists in the repository root (`ls` at run time, so new top-level directories need no config change); contains none of `* ? < > { } $ | …` and no space. Suffixes `:12`, `:12-20` and `::symbol` are stripped; a trailing `/` means directory. Resolution order: repository root, then the document's directory, then each ancestor directory of the document up to the repository root. The first hit passes. Markdown links `[text](target)`: `http(s):`, `mailto:` and `#anchor` skipped, fragment stripped, resolved relative to the document only (standard Markdown semantics).

Alternatives: (a) also check bare file names such as `BEACON_STANDARD.md` (rejected: ambiguous, too many false hits); (b) use a link-checker package such as `markdown-link-check` (rejected: external dependency, network, does not check backticked paths).

### 3. Allow list

`allow`: list of `{doc, token, reason}` in the JSON config. A token matches when `doc` equals the document path and `token` equals the stripped token. Used for branch names, planned files and git-ignored files. The checker reports an allow entry that matches no token as `STALE_ALLOW` and fails, so the list cannot rot. Expected initial entries: `docs/pilot-readiness/operations/SECRET_ROTATION.md` `api-tests/httpyac/.env` (git-ignored by design), `docs/pilot-readiness/team/SPRINT_01.md` is excluded instead. The implementer derives the real list from the first run; each entry needs a one-line reason.

### 4. Output and exit codes

One line per finding: `<doc>:<line>: MISSING_PATH <token>` or `BROKEN_LINK <target>` or `STALE_ALLOW <doc> <token>`; findings sorted by doc, line, token. Exit 0 when none, 1 when any, 2 on a bad config (missing key, invalid JSON, an `include` glob that matches no file). Output is identical on every run (deterministic order, no timestamps).

Glob matching: the checker walks the repository with `fs.readdirSync` (skipping `.git`, `node_modules`, `target`) and matches with a small own glob-to-regex converter (`**`, `*`, literal rest); no package. Node 22 offers `fs.globSync` only as experimental, so it is not used.

### 5. Wording fixes

- Counts (TESTING.md): replace "521 Tests in 47 Dateien" and "23 Tests" by the commands (`cd tools/beacon-lab && npm ci && npx vitest run`, `npm run test:e2e` if present in `package.json`; the implementer checks the script names) and the sentence "Die aktuelle Anzahl nennt die Ausgabe des Befehls." No new number is written (data honesty: no figure that was not just measured).
- IOS_INTEGRATION_SPEC.md: status line becomes "Format v2 ist in der App umgesetzt (archiviert als `2026-11-27-extend-navigation-recording-metadata`); der Recorder ist DEBUG-only." Section 1 table stays; only statements the audit marks stale change.
- STORE_DATA_ENTRY.md: the "Mensch: Diese Datei existiert noch nicht" sentence is removed; the document points at the existing file. Line 302 (to-do list) loses the "erstellen" item or becomes "Beacon-Modell festlegen" if `BEACON_STANDARD.md` still marks the model open (the implementer reads the file; if the model is open, the item stays but names the correct open point).
- kit/spar-markt/README.md: row becomes "ja" with the real flow (Beacons-Seite, Auswahl, "Auswahl zuweisen an", one action; the UI loops per beacon, so a failure of one beacon is reported separately by `assignNotice`). The "3 Minuten" estimate is removed because it was never measured.
- Archived change paths: replace `openspec/changes/<id>/` by `openspec/changes/archive/<date>-<id>/`. `BEACON_STANDARD.md` and `CHECKLIST_GROSSER_RAUM.md` "geplant" becomes a reference to `docs/pilot-readiness/hardware/PLANNER.md`.
- STATUS.md (pilot team): a banner as first line after the title: "Stand 2026-10-18. Historische Momentaufnahme; Testzahlen und offene Punkte sind überholt. Aktueller Programmstand: `docs/engineering/STATUS.md`." Check that file exists before writing the sentence (it does on `eng/integration`).

## Risks / Trade-offs

- False positives on the first run. Mitigation: the allow list with reasons and a documented triage step (tasks 2.3).
- Excluding too much weakens the guard. Mitigation: exclusion needs a reason and the default is fixing.
- A path that exists but is wrong in meaning (renamed file with the same name elsewhere) is not detected. Accepted.

## Migration

None. Documentation and tooling only; no data, no API.

## Open Questions (for the team)

- Should `openspec/changes/add-store-scoped-catalog/tasks.md` 4.3 be corrected (the iOS app now sends `storeCode`, `ProductSearchStore.swift:51`)? It belongs to a change of other people; this program does not edit it.
- Should the check become a required status check on `main`? Only the team can set branch protection; the workflow is informational until then.
- Should `docs/engineering/**` be checked after the program ends (when planned files exist)?
