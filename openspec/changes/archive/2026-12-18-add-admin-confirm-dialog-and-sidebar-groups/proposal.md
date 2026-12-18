## Why

The Impeccable critique of the admin (PR #633, findings 16, 17 and 20, plus the detector findings `side-tab` and `radial-spotlight-glow`) left five defects that the density change did not touch: destructive actions ask with the browser's native `window.confirm`, which is unstyled, not covered by the axe gate and has no German buttons; the sidebar lists 12 entries without structure; the current page is marked by a side stripe; the table scroll shadow uses radial gradients; and the global reduced-motion rule switches off every transition instead of removing movement only.

## What Changes

- One accessible confirmation dialog replaces every `window.confirm` in `admin-ui/src` (14 files). Same questions and consequences as before, now with an action-named confirm button, "Abbrechen", danger style for destructive actions, focus handling and Escape.
- The sidebar groups its entries under Betrieb, Katalog and Verwaltung; a group without a visible entry for the role is omitted.
- The current page in the sidebar is marked by tint, weight, a full ring and a dot, not by a side stripe.
- The scroll shadow of tables uses linear gradients.
- Reduced motion removes movement (transform, sliding, spinning) and keeps short opacity and colour changes; the loading spinner pulses instead of turning.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `admin-platform-management`: confirmation dialog, grouped navigation, reduced-motion rule.

## Impact

- `admin-ui/src` (new `ConfirmDialog.tsx`, `routes.ts`, `main.tsx`, `style.css`, the 14 call sites), Playwright specs that used `page.on("dialog")`, Linux visual baselines.
- API, routes, roles and business rules: unchanged. Every confirmation that existed still exists.
- Not in this change: copy changes (du/Sie, number format), store detail layout, editor dark theme.
