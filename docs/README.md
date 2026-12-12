# Documentation map

One place for project documentation: `docs/`. Documentation that describes one component stays next to that component (for example `tools/sim-lab/docs/`, `admin-ui/README.md`).

| Folder | Content | Status |
|---|---|---|
| [`agents/`](agents/) | Knowledge base for AI coding agents. Entry point is [`AGENTS.md`](../AGENTS.md) in the repository root. | living |
| [`specs/`](specs/) | Functional specification [`FSD.md`](specs/FSD.md) and older design documents. Requirements per capability are in `openspec/specs/`. | `FSD.md` living, rest history |
| [`guides/`](guides/) | How-to and reference pages: local stack, API, Keycloak check, upsell flow, UI quality gates. | living, not re-verified on 2026-12-12 |
| [`privacy/`](privacy/) | Data inventory. A backend test fails when a table is missing here. | living |
| [`pilot-readiness/`](pilot-readiness/) | Pilot planning, kit, hardware, operations runbooks, evidence. | `operations/` living, rest dated |
| [`engineering/`](engineering/) | Engineering programme of 2026-12: decisions, research, audits, routine logs. | frozen on 2026-12-08 |
| [`admin-rebuild/`](admin-rebuild/) | Evidence of the admin rebuild. Scripts in `admin-ui/scripts/` write here. | history, evidence target |
| [`audit/`](audit/) | Full-stack audit of 2026-09-17. | history |
| [`archive/`](archive/) | Superseded documents: sprint documents, reviews, UI polish evidence, presentations, hand-over notes. | history |
| `RUNBOOK.md` | Entry point of 2026-09-21. | history |

The files `index.html`, `style.css`, `CNAME`, `robots.txt`, `sitemap.xml`, `icons/` and `img/` are the public project web page, not documentation.

## Rules

- New living documentation goes into `guides/` or next to the component. Do not create new top-level documentation folders.
- A document that is no longer maintained moves to `archive/` and is not edited afterwards.
- Current state, known problems and open work are only in `agents/STATE.md`, `agents/KNOWN-ISSUES.md` and `agents/generated/`.
- `node scripts/docs/check-doc-references.mjs` checks that living documents name only paths that exist.
