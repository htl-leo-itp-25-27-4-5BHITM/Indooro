## Context

`scripts/ops/tests/` contains `__init__.py` and eight test files. Six import their script by bare module name. unittest puts the start directory on `sys.path`: with `discover scripts/ops` that is `scripts/ops` (works), with `discover -s scripts/ops/tests` that is the tests directory (scripts not found). `__init__.py` is not executed when the start directory is the tests directory itself, so a path fix there does not help the second form.

## Goals / Non-goals

Goals: both forms run the same 203 tests; the second form stays green; the compose warning disappears. Non-goals: package layout change, behaviour change of any script.

## Decisions

D1. Per-file `sys.path` bootstrap. In each of the six files, before `import <script>`:
`sys.path.insert(0, str(Path(__file__).resolve().parent.parent))` guarded by `if p not in sys.path`. Alternatives: (a) shared helper module in `tests/`: fails, because in the CI form `tests` is a package and in the other form it is not, so one import statement cannot serve both; (b) a `conftest.py` or pytest: the project uses unittest only, no new dependency; (c) `tests/__init__.py`: not executed in the `-s` form; (d) `discover -s scripts/ops/tests -t scripts/ops` (top-level dir option) makes the imports work with no test edit (verified green), but only for callers who type `-t`; the natural command without `-t` stays broken, so the trap remains; (e) change docs to say "only the CI form": leaves the trap. `test_safety.py` and `test_smoke_check.py` already work because they use paths, not imports.
Note on `python3 -I`: isolated mode drops the script directory from `sys.path`, but explicit inserts and the discover top-level insert still work; verified by the CI form passing today.

D2. Compose: delete the line. Compose v2 and later ignore the key; the old `docker-compose` v1 binary is end-of-life and not used by `scripts/dev/stack.sh` (`docker compose`). Guard: text test in `test_safety.py` using a line regex `^version\s*:` (stdlib only, no YAML parser).

D3. CI: add a step `Test ops scripts (tests directory form)` running `python3 -I -m unittest discover -s scripts/ops/tests -p 'test_*.py'` after the existing step. `scripts/ci/check_test_inventory.py` (rule 2) only tests that each suite `command` occurs as a substring of its workflow file; the registered command `unittest discover scripts/ops` stays in the file, so no `.github/test-inventory.json` edit is needed (checked in the code, 2026-12-06). Cost: about 12 s CI time (measured 2026-12-06, local). Alternative: one run via a wrapper: rejected, hides which form broke.

## Error cases and risks

- Double import under two names: the path insert makes `pilot_smoke` importable as a top-level module in both forms, never as `scripts.ops.pilot_smoke`; no duplicate module objects.
- A future seventh script test copies the old pattern: the added CI step catches it.
- `ci.yaml` merge conflicts with EP-61/EP-67: change is one appended step; rebase, keep both sides.

## Migration

None. Removing `version` changes no behaviour on Compose v2+.

## Open questions for the team

1. Is the second CI step (about 12 s) wanted, or is a note in `scripts/ops/README.md` enough? Default here: step added.
2. Do other suites (`scripts/ci`, `scripts/dev`, `scripts/pilot-*`) have the same `-s <dir>/tests` trap? Not checked; a follow-up idea if yes.
