# Product

<!-- impeccable:product-schema 1 -->
<!-- Inferred from repository docs, not confirmed in an interview. Design work here covers the web UI; the iOS app has its own rules. -->

## Platform

web

## Users
- Staff, German-speaking: administrator, region manager, store manager, store editor, store viewer (read only). They do short, recurring upkeep between other work, mostly on a desktop.
- Customers (iOS app, web finder) search for a product in one store and follow a route. They do not use the Admin UI.

## Product Purpose
Indooro helps supermarket customers find a product inside one store: search, map, route. The Admin UI keeps that data right: stores, layout, beacons, products, readiness, release to customers.
Success: staff see what blocks a store and fix it without hunting or long scrolling.

## Operating Context
School project (HTL Leonding), heading for a first pilot store. Admin UI: `admin-ui/`, served at `/admin/next/`.
Typical jobs: find a blocking product and fix it, assign a free beacon, start a CSV import, open a store's layout editor.

## Capabilities and Constraints
- Roles limit scope and write access; the backend decides, the UI only presents.
- User-facing text is German.
- Editor and route bundles have fixed size budgets; no new component library.

## Brand Commitments
Name "Indooro Admin". A quiet tool for daily work. Existing colours, tokens and typeface stay (`design-tokens/tokens.json`).

## Evidence on Hand
Demo data only (`scripts/dev/seed_density_demo.py`). No real beacon measurement and no user research: make no accuracy, time-saving or customer claims.

## Product Principles
1. What needs attention comes first; history and rare data stay out of the way.
2. Compare by alignment on one screen, not by scrolling.
3. Destructive and customer-visible actions are confirmed.
4. Explain a rule next to the control it belongs to.

## Accessibility & Inclusion
WCAG 2.1 AA; the known-violations list stays empty. Keyboard operable, light, dark and system theme, no horizontal page scroll on phones.
