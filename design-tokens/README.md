# Shared web design tokens

`tokens.json` is the shared source for web and the generated SwiftUI constants in `swift/indooro-EinkaeuferFinal/indooroApp/DesignSystem/IndooroTokens.swift`. It follows
[DTCG 2025.10](https://www.designtokens.org/tr/2025.10/format/), including typed
sRGB color objects, `{value, unit}` dimensions, font-family arrays, shadow
composites, and whole-token `{path.to.token}` aliases. The stable color format
uses `colorSpace`, `components`, `alpha` and optional six-digit `hex`, rather than
legacy hex-string `$value` examples. Swift consumers should resolve aliases and
read these typed values directly; `dist/tokens.ts` contains web CSS strings.

## Names and outputs

Names are lowercase kebab-case. A dot-separated token path becomes a custom
property: `color.brand.primary` → `--ind-color-brand-primary`. The generator
rejects flattened name collisions, missing references, cycles, mismatched alias
types and unsupported types. Every leaf declares its own `$type`.

- `color.palette`: exact existing colors, named by their source hex value;
  shorter/longer spellings intentionally coexist to make source matching explicit.
- `color.brand`, `color.admin`, `color.showcase`, `color.scene`: semantic aliases.
  The apps retain their distinct palettes. Brand primary follows admin; the mint
  accent follows showcase. These are not a new theme or a palette unification.
- `space`, `radius`, `font-size`: existing px/rem scales, named by value and unit
  (`0-5rem` means `0.5rem`). Units are not converted to preserve root font behavior.
- `font-family`, `shadow`, `z-index`: named stacks, portable static shadows and
  existing stacking levels. Context-dependent shadows remain local.

From the repository root (Node 22 or 24; no dependencies):

```sh
node design-tokens/build.mjs
node design-tokens/build.mjs --check
node --test design-tokens/build.test.mjs
```

The generator works from any current directory. Commit both `dist/tokens.css`
and `dist/tokens.ts`, plus the served backend CSS copy; CI's contract job rejects missing or stale output. The
local `.gitignore` explicitly allows these generated artifacts. CSS preserves
aliases as `var(...)`; TS exports resolved CSS values keyed by token path.
Three.js consumes TS values because its colors cannot resolve CSS variables.

## Adding a token

1. Find an exact existing value in `INVENTORY.md` or inspect the stylesheet.
   Reuse an existing primitive when it matches; do not approximate values.
2. Add a typed DTCG leaf, then a semantic alias if the value has an application
   role. For example, `{"$type":"color","$value":"{color.palette.hex-102a3b}"}`.
3. Run the generator and replace exact literals with the generated property.
   Keep app-level variable names and Tailwind theme names as adapters.
4. Run `--check`, the affected app build and its Playwright suite. Review
   screenshots when changing values; this migration only changes their source.
5. Commit the source and both outputs together. Coordinate source changes with
   Swift consumers; never encode CSS syntax as a DTCG dimension or shadow value.

## Inventory and static customer integration

`INVENTORY.md` records the pre-refactor colors, spacing, radii, fonts, shadows and
z-index for all admin CSS, showcase CSS/3D theme, customer CSS and landing inline
CSS. It also records values intentionally left local: percentages, context-based
expressions, font shorthands and RGB overlays not represented by a shared token.
Tailwind's own utility scales and component TSX styles are outside this migration.
The 3D `CEILING` is geometry, not a design dimension, and remains unchanged.

Quarkus serves files directly from
`backend/indooro_server/src/main/resources/META-INF/resources/`. The generator
writes and checks `/design-tokens/tokens.css` there; both landing and customer
HTML load it before their local styles. Matching color literals use invariant
palette tokens inside the existing local light/dark rules. Matching spacing,
radii and font sizes use generated properties with the original units. Landing
sets `data-theme="light"` to retain its existing light-only color scheme even
when the shared sheet includes system dark overrides. Customer retains its
existing explicit/system theme selectors. The web-quality server allowlists
only the generated CSS file alongside the existing customer/landing assets.

## Swift generation and migration

The shared `build.mjs` command calls `build-swift.mjs` and writes/checks
`swift/indooro-EinkaeuferFinal/indooroApp/DesignSystem/IndooroTokens.swift`.
This source is compiled by the canonical MCindooroApp target. No Node runtime or
Xcode build phase is needed. `--check` detects stale and missing Swift output
without rewriting files. Validation and Swift name collisions fail before writes.

- `Color`: fixed sRGB components/alpha for palette colors; semantic colors with
  `indooro.dark` use a trait-dependent UIColor wrapped in SwiftUI.Color. Whole
  aliases inherit referenced dark values unless they supply their own override.
  Web-only aliases are omitted. No native view switches to a new semantic color.
- `Spacing`, `Radius`, `FontSize`: typed CGFloat constants. px is 1:1 points;
  rem is multiplied by an explicit **16-point reference root**. This conversion
  exposes portable values, not Dynamic Type scaling. Only exact existing point
  matches migrate; do not infer that a web rem font is an iOS semantic font.
- `FontFamily`: typed SwiftUI.Font.Design values from the stack's native fallback
  (system/sans-serif → default, mono → monospaced, serif → serif). Web font names
  are not iOS PostScript names; no web font is installed or substituted. Preserve
  existing `.system` styles, weights and `@ScaledMetric` behavior at call sites.
  Font weights remain local because the source has no fontWeight tokens.

Canonical views use exact spacing/radius/font-size constants. Native decimal RGB,
asset/system colors, semantic text styles and unmatched layout values remain
local. `INVENTORY.md` records their source and appearance semantics. Node tests
cover aliases, units, font fallbacks, mode inheritance, deterministic output and
stale/missing Swift. `MCindooroAppTests/IndooroTokensTests.swift` checks source
components/alpha, dimensions, native font designs and light/dark trait resolution.
CI's existing contract drift check and ios.yaml token paths cover these changes;
audit checks remain nightly/on demand by the accepted workflow decision.
Same-simulator appearance/Dynamic Type capture parity is still task 3.7.

## Web color modes

Semantic color tokens can define a typed sRGB dark value in
`$extensions["indooro.dark"]`. The generator preserves each light declaration
and appends explicit `[data-theme=dark]` overrides and system dark overrides for
`:root:not([data-theme=light])`. Palette and scene tokens remain mode independent.
New web-only aliases use `$extensions["indooro.web-only"]: true` so these web-only aliases are omitted from generated
iOS constants. Both web apps persist `indooro-theme` as `light`,
`dark`, or `system`; system removes the attribute so CSS tracks OS changes live.

The web entry points import generated `dist/admin-ui.css` and
`dist/pilot-showcase.css`. These contain the tokens referenced in each app's
source and their transitive dependencies; palette aliases are resolved inline
with exactly the same values. This keeps both themes inside existing CSS bundle
budgets. The complete `dist/tokens.css`, TS export and backend copy remain
available. Re-run the generator after adding or removing a token reference in
app source; `--check` also validates these app-specific outputs.
