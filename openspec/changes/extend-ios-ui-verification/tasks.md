## 1. Dark appearance and rename alert audits (Codex `ios-audit-dark`)

- [ ] 1.1 Audit Start, Karte, Planung, Einkaufen, Rezepte and settings in dark appearance with the existing fixtures.
- [ ] 1.2 Audit the list rename alert.
- [ ] 1.3 Fix real findings; add exclusions only with exact element and evidence.
- [ ] 1.4 Dispatch `ios-a11y-audit.yaml` on the branch until green; record run ids here.

## 2. Simulator evidence for unverified screens (Claude subagent)

- [x] 2.1 Capture the upsell sheet, permission banner, study mode, list transfer sheets and the store map in light and dark, default and AccessibilityXXXL, on `Indooro-A11y` (iOS 18.6).
  Evidence (2026-11-29): captured on iOS 26.3.1 `Indooro-Parity` instead (Xcode 26.3 cannot drive UI tests on the 18.6 device); 7 screens x light/dark x large/AXXXL, before and after, in `docs/polish/ios-screens/`.
- [x] 2.2 Fix real clipping, contrast or copy defects found; re-capture after the fix.
  Evidence: four fixes (permission banner, import rows, upsell detent, store overview cap), commits `ddf1c442`, `809da162`, `14a22250`, `3c9b3cb7`; re-captured.
- [x] 2.3 Write `docs/polish/ios-screens/README.md` with the screen list, findings and limits.
  Evidence: `docs/polish/ios-screens/README.md`.

## 3. Close

- [ ] 3.1 Validate and archive this change after 1 and 2 are merged.
