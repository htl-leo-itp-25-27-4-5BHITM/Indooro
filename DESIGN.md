---
name: Indooro Admin
description: A quiet tool for daily store upkeep
colors: { page: "#f4f7f8", surface: "#ffffff", brand: "#102a3b", brand-accent: "#7edcc6", text: "#173047", text-muted: "#506779", link: "#155a70", accent: "#167768", accent-strong: "#136c60", border: "#dce5e9", border-input: "#b6c9d1", focus-on-light: "#005f73", focus-on-dark: "#ffbf47" }
typography:
  body: { fontFamily: "system-ui, sans-serif" }
  code: { fontFamily: "ui-monospace, monospace" }
rounded: { control: "0.5rem", panel: "0.75rem", pill: "999px" }
---
# Design System: Indooro Admin

## Overview
Operate mode: staff scan, decide, act. Structure comes from alignment, dividers and spacing, not from boxes.
Scope: `admin-ui/`. The layout rules below are the target of `openspec/changes/restructure-admin-workspace-density`; older pages may not meet them yet.

## Colors
Source of truth: `design-tokens/tokens.json` (built to `design-tokens/dist/admin-ui.css`, aliased in `admin-ui/src/style.css`). Use the aliases (`--surface`, `--text-muted`, ...), never literals; the frontmatter shows light values.
- Dark theme overrides the same tokens (page `#0b151c`, surface `#15252f`, text `#e7f0f3`).
- Primary button: `accent-strong` fill with white text. Masthead: `brand`.
- State: `success-*`, `warning-*`, `danger-*`, `info-*` tokens, always with a text label, never colour alone.
- Focus: 3px outline, `focus-on-light` on page and surfaces, `focus-on-dark` only on the masthead.

## Typography
System UI font; monospace only for codes and ids. The layout editor uses its own `editor` stack (Inter, system fallback).
One `h1` per page, then `h2`, `h3` in order. Table headers small, uppercase, muted. No new sizes beyond the token scale.

## Layout
- **D1, one surface.** A card only for a separate object (dialog, menu, phone table row). Page sections are divided by heading, rule and space. Never a card inside a card, never a stack of full-width cards.
- **D2, three patterns.**
  - List (stores, products, beacons): header line, one filter line, table. First data row in the upper third at 1440 x 900.
  - Workspace (store detail, readiness): main column for work, side column for state and facts; one column below 1100 px.
  - Canvas (editor): one header line; panels scroll inside, the page does not.
- **Header line:** title, count or state, actions. No eyebrow label, no sentence repeating the title. Context that only an eyebrow carried (store name and code) moves into the line.
- **On request:** import, create and bulk-assign areas open from an action or a selection; closed by default.
- **D4, store detail.** Main: open set-up steps (finished ones collapse to a count), beacons (first five when a store has more than seven, expand in place), change history (last five entries and a link to the full log). Side: customer release, layout versions, master data, archiving. The two columns end within about a third of each other on realistic data. The release button is primary; while readiness has blocking findings it is a warning button with an inline warning (never disabled, see the release requirement). Tabs only if two columns fail with real data.
- Spacing and radii come from tokens. Attention items first; no link lists that repeat the sidebar.

## Elevation & Depth
Flat. Borders separate (`border`, `border-subtle`); shadows only for dialogs and popover menus (`--ind-shadow-admin-*`).

## Shapes
Controls `0.5rem`, panels `0.75rem`, status pills fully round.

## Components
- **Buttons:** 42px high, 34px inside table rows. One primary per view or selection.
- **Tables:** always `DataTable`; rows one or two lines. Prices, codes and dates do not wrap; lower-priority columns hide by container width; phones show rows as cards.
- **D3, row actions:** one visible primary action, the rest in `RowMenu`. Delete lives in the menu and keeps its confirmation.
- **Building blocks (code):** `PageHeader` (title, meta, actions on one line), `FilterBar` with `FilterField` (one filter line), `RowActions` (primary action plus `RowMenu`), `.page-section` (heading and rule instead of a card), `.page-split` (workspace main and side column). Contracts and the page-stylesheet convention: `docs/agents/admin-ui.md` section 6b.
- **Confirmations:** `confirmDialog` (modal `<dialog>`, `docs/agents/admin-ui.md` section 6b); the question is the title, the consequence the body, the confirm button names the action, destructive actions use the danger style. Never `window.confirm`.
- **Sidebar:** three labelled groups (Betrieb, Katalog, Verwaltung); the current page is marked by tint, weight, ring and dot, never by a side stripe.
- **States:** `LoadingState`, `EmptyState`, `ErrorState` with a next step.
- **Write controls:** shown only if the role may write (predicates in `admin-ui/src/routes.ts`).

## Copy

- **Sie.** One polite form of address everywhere (Sie, Ihr); never du or dein.
- **One word per concept.** A shop is a Store, not Markt or Filiale. Roles: Store-Manager, Store-Mitarbeiter. Keep the word the same in headings, buttons, errors and empty states.
- **Specific.** A button names its action ("Store anlegen", "Produkt löschen"), never "OK" or "Absenden". An empty state says what is missing and the next step. An error says what failed and what to do.
- **German numbers.** Decimal comma, thousands separator, no-break space before the unit ("63,3 %", "2,49 €", "8,5 m"), through the shared formatter only.
- **Codes second.** A backend code never stands alone: German label first, the code as small monospace text for support. Unknown codes fall back to a generic label.
- **Real umlauts** in text the UI writes; data from the database is shown as stored.

## Do's and Don'ts
### Do
- **Do** put help next to the control it explains.
- **Do** keep accessible names stable when moving controls.
- **Do** check 1440 x 900 and 1920 x 1080, light and dark, before calling a layout done.

### Don't
- **Don't** wrap each section in `.notice` or `.panel`.
- **Don't** stack row buttons or show Delete beside Edit.
- **Don't** add colours, fonts or a component library.
