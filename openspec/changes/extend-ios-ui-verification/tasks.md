## 1. Dark appearance and rename alert audits (Codex `ios-audit-dark`)

- [x] 1.1 Audit Start, Karte, Planung, Einkaufen, Rezepte and settings in dark appearance with the existing fixtures.
- [x] 1.2 Audit the list rename alert.
- [ ] 1.3 Fix real findings; add exclusions only with exact element and evidence.
- [ ] 1.4 Dispatch `ios-a11y-audit.yaml` on the branch until green; record run ids here.

## 2. Simulator evidence for unverified screens (Claude subagent)

- [ ] 2.1 Capture the upsell sheet, permission banner, study mode, list transfer sheets and the store map in light and dark, default and AccessibilityXXXL, on `Indooro-A11y` (iOS 18.6).
- [ ] 2.2 Fix real clipping, contrast or copy defects found; re-capture after the fix.
- [ ] 2.3 Write `docs/polish/ios-screens/README.md` with the screen list, findings and limits.

## 3. Close

- [ ] 3.1 Validate and archive this change after 1 and 2 are merged.

## Audit verification log

- Preflight dispatch `46247281615` (2026-11-29) was cancelled by the shared concurrency group before tests or artifact generation. The orchestrator confirmed this does not consume an audit cycle; wait for other runs to finish before dispatching.
- Local Swift syntax parsing, direct simulator-SDK type-checks of both edited UI-test files (with XCTest framework and Swift overlay search paths), DEBUG and non-DEBUG appearance-fixture type-checks, `openspec validate extend-ios-ui-verification --strict`, and `git diff --check` pass. Local simulator build is unavailable: Xcode reports iOS 26.2 is not installed and cannot resolve the existing iOS 18.6 simulator destination. CI provides runtime verification.
- Counted cycle 1: run `46251307131` on commit `e8e61e2b` (2026-11-29), dispatched after confirming the workflow was idle; failed: dark contrast on fixed accessibility text/accent colors, translucent fallback map tiles and native recipe prompt; dark predictive Dynamic Type/clipping findings require direct dark evidence. The rename alert audit crashed in UIKit collection flow layout (`NSRangeException`); its finding screenshot `5F515926` shows SpringBoard, so no exclusion is justified. Existing light empty-search also reported two nil-element contrast findings; all other light audits and existing maximum-size evidence passed.
- Cycle 1 evidence: dark scenes `C25E148C` (planning), `54D94128` (recipes), `A6AED91D` (settings), `D1CD0EC4` (shopping), `78BEEF05` (Start), `984B7B81` (map) confirm the real contrast defects. Fixes use generated tokens for adaptive text/tint and preserve solid white-on-color button fills. The small shared SwiftUI `Extensions/Color+AccessibilityPalette.swift` change avoids duplicating fixes in every view; this is the minimal scope exception.
