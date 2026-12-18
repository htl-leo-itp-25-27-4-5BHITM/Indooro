## 1. Confirmation dialog

- [x] 1.1 `ConfirmDialog.tsx`: `confirmDialog`, `ConfirmHost`, `ConfirmDialog.css`, unit tests.
- [x] 1.2 Replace all `window.confirm` calls (14 files) and keep every confirmation and its wording.
- [x] 1.3 Playwright: `answerConfirms` helper, existing specs moved to it, new `confirm-dialog.spec.ts` (focus in, Tab containment, Escape, Abbrechen, focus return, axe).

## 2. Shell

- [x] 2.1 Sidebar groups (`navGroups`, `groupedRoutes`) with tests.
- [x] 2.2 Current-page marker without a side stripe.
- [x] 2.3 Linear scroll shadows; targeted reduced-motion rule; spinner pulse.

## 3. Verification

- [x] 3.1 Rendered Impeccable scan of the seven pages in light and dark: `side-tab` and `radial-spotlight-glow` gone, nothing new.
- [ ] 3.2 Regenerate the Linux visual baselines in CI (macOS diffs are expected).
