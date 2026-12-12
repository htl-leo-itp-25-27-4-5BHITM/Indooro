# customer-web-experience Specification

## Purpose
Defines the hosted anonymous customer web experience under `/customer/` (static finder in `backend/indooro_server/src/main/resources/META-INF/resources/customer/`), including public product search, legacy layout compatibility, deployment surface, and boundaries against customer accounts or analytics. It also covers the CI gates of the public web surfaces: the pilot showcase `pilot-showcase/` (served at `/showcase/`), the backend landing page `index.html` and `/customer/` (gated by `web-quality/`).
## Requirements
### Requirement: Customer web view is hosted by the backend
The system SHALL serve the customer web experience from the Quarkus backend under `/customer/` alongside the Admin Platform and landing page.

#### Scenario: Customer opens hosted page
- **GIVEN** the backend is running with static resources enabled
- **WHEN** a customer opens `/customer/`
- **THEN** the backend serves the customer web page without requiring Admin Platform login

#### Scenario: Customer route is deployed to LeoCloud
- **GIVEN** the LeoCloud ingress routes `/` to the backend service
- **WHEN** the customer web path is requested on the public host
- **THEN** the page is reachable through the same public host as the backend APIs

### Requirement: Customer web uses public catalog and layout APIs
The customer web experience SHALL use the public store list (`/api/mobile/stores`), the store's active layout (`/api/mobile/stores/{storeId}/layout/current`) and product search (`/api/products/search`) so anonymous users can search products and view the map. The search request SHALL include `storeCode` as soon as the store is known and SHALL omit the parameter otherwise.

#### Scenario: Anonymous customer searches
- **GIVEN** the customer page has loaded a store
- **WHEN** the customer enters a product query
- **THEN** the page calls product search with `storeCode` of that store without Keycloak login

#### Scenario: Customer map loads
- **GIVEN** the store has an active or default layout
- **WHEN** the customer page needs a map
- **THEN** it loads `/api/mobile/stores/{storeId}/layout/current` without Admin Platform authentication

### Requirement: Customer web does not create customer accounts
The customer web experience SHALL remain anonymous and SHALL NOT create customer profiles, payment flows, analytics tracking, or server-side live position storage as baseline behavior.

#### Scenario: Anonymous web user opens customer view
- **GIVEN** a user opens the customer page
- **WHEN** they search or view a layout
- **THEN** the system does not require registration or login

#### Scenario: Analytics is requested
- **GIVEN** a future change proposes customer analytics or behavior tracking
- **WHEN** the change is proposed
- **THEN** it must define consent, data retention, and privacy requirements before implementation

### Requirement: Web product finder works per store from a QR link
The customer web view SHALL accept `?store=<storeCode>` and optional `&a=<anchorId>`, SHALL load that store's active layout through the public mobile API, SHALL search products of that store, SHALL show each result's location in customer words (shelf label, board from the bottom, position) and highlight the shelf on an SVG map, SHALL let the customer build a list ordered by walking distance from the entrance or from the scanned anchor, and SHALL NOT set cookies or send analytics.

#### Scenario: Android customer at the entrance
- **GIVEN** the entrance QR code links to `/customer/?store=SPAR-Leonding-001&a=E1`
- **WHEN** an Android user scans it and searches „Backpulver“
- **THEN** the result shows „Gang 4 · links · Backzutaten“ and the shelf is highlighted on the map

#### Scenario: Unknown store
- **WHEN** the link contains an unknown store code
- **THEN** the page shows the store list instead of an error

### Requirement: Pilot showcase layout consistency
The pilot showcase SHALL render without horizontal page overflow at 375 px and 1440 px viewport width and SHALL use consistent German copy.

#### Scenario: Mobile viewport
- **WHEN** a visitor opens the pilot showcase at 375 px width
- **THEN** the document has no horizontal scroll and all sections are readable

### Requirement: Pilot showcase visual regressions fail CI
The `pilot-showcase` suite SHALL use Playwright `toHaveScreenshot` to compare the initial page, representative content tabs and tour state at viewport widths 390, 768 and 1440 px. It SHALL use fixed fixture data, stable readiness checks, `reducedMotion: "reduce"`, `animations: "disabled"`, masks for volatile dates/identifiers and nondeterministic maps/canvas, and `maxDiffPixelRatio` at most 0.01. CI SHALL run on `ubuntu-24.04` with Linux-specific baselines and fail on excessive differences or missing snapshots in normal comparison, publishing expected/actual/diff diagnostics.

#### Scenario: Showcase regresses at tablet width
- **GIVEN** a reviewed baseline for the same fixture and platform exists
- **WHEN** the 768 px screenshot exceeds the configured difference threshold
- **THEN** the visual job fails and publishes the screenshot comparison

### Requirement: Customer finder and landing visual regressions fail CI
The customer web and landing suite SHALL use Playwright `toHaveScreenshot` at viewport widths 390, 768 and 1440 px for the landing page and `/customer/` store selection, product results and map/list state. It SHALL use fixed fixture data, stable readiness checks, reduced motion, disabled screenshot animations, masks for volatile dates/identifiers and nondeterministic maps/canvas, and `maxDiffPixelRatio` at most 0.01. CI SHALL run on `ubuntu-24.04` against Linux-specific baselines and fail on excessive differences or missing baselines in normal comparison, with expected/actual/diff artifacts.

> **Status 2026-12-12 — PARTLY MET:** `web-quality/` (CI job `web-quality`) gates only the backend landing page `index.html` and `/customer/`. The public marketing landing `docs/index.html` (GitHub Pages, `docs/CNAME`) has no visual or accessibility test. Tracked: none.

#### Scenario: Customer search layout regresses
- **GIVEN** a fixed store and product search result fixture
- **WHEN** an unmasked result layout exceeds the allowed difference at 390 px
- **THEN** the customer visual job fails with comparison diagnostics

### Requirement: Public web baselines are reviewed before strict acceptance
The showcase and customer/landing suites SHALL support an explicit first-push Linux bootstrap using `--update-snapshots=missing`, upload their snapshot folders as artifacts and document `gh run download`, review and commit of those baselines. Subsequent CI runs SHALL compare strictly without snapshot updates; a bootstrap run alone SHALL NOT establish acceptance. macOS snapshots SHALL NOT replace Linux baselines. Later intentional visual changes SHALL require reviewed baseline commits.

#### Scenario: Public baseline bootstrap completes
- **GIVEN** the developer Mac has no Docker and the first implementation push lacks Linux snapshots
- **WHEN** CI generates missing snapshots on `ubuntu-24.04`
- **THEN** the developer can download and review each suite's snapshots, commit them and obtain a strict passing comparison on the next push

#### Scenario: Snapshot is accidentally removed
- **GIVEN** bootstrap has completed
- **WHEN** a pull request removes a required Linux baseline
- **THEN** strict CI fails instead of silently generating an accepted replacement

### Requirement: Public web accessibility violations fail CI
The showcase and customer/landing suites SHALL scan their visual-test page states with `@axe-core/playwright` using `wcag2a`, `wcag2aa`, `wcag21a` and `wcag21aa` tags at 390, 768 and 1440 px. Serious and critical violations SHALL fail CI; reports SHALL include all findings with rule identifiers, impact, affected nodes and remediation help. The customer and landing scans SHALL run anonymously with fixture data.

> **Status 2026-12-12 — PARTLY MET:** as for the visual gate, the scan covers the backend landing page and `/customer/`, not `docs/index.html`. Tracked: none.

#### Scenario: Showcase navigation is inaccessible
- **WHEN** axe reports a serious or critical violation in an active showcase tab or tour state
- **THEN** the showcase accessibility job fails and publishes the affected rule and nodes

#### Scenario: Customer or landing has an accessibility regression
- **GIVEN** the anonymous customer results page or landing page is ready
- **WHEN** its WCAG-tagged scan finds a serious or critical violation
- **THEN** the customer/landing accessibility job fails with actionable diagnostics

### Requirement: Customer web derives product location from the layout code
The customer web page SHALL derive a product's category code and meter from its `layoutCode` (`<categoryCode>/<meter>/<level>/<position>`), SHALL show the category name from the category catalog in search results, and SHALL highlight the layout element whose category and meter match. Products without a parseable layout code SHALL be shown with the hint „Kein Regalplatz hinterlegt“ instead of an error dialog.

#### Scenario: Customer selects a product with a layout code
- **GIVEN** product „Milch“ with layout code `520/2/3/1` and a layout element with category `520/2`
- **WHEN** the customer selects the product in the results
- **THEN** that element is highlighted and the result shows the category name for code 520

#### Scenario: Customer selects a product without a layout code
- **GIVEN** a product whose `layoutCode` is null
- **WHEN** the customer selects it
- **THEN** the page shows „Kein Regalplatz hinterlegt“ and no alert dialog

### Requirement: Customer web renders untrusted text safely
The customer web page SHALL insert layout labels, beacon ids, product names, and category names only as text and SHALL NOT create markup from API values.

#### Scenario: A product name contains markup
- **GIVEN** a product named `<script>alert(1)</script>`
- **WHEN** it appears in the search results
- **THEN** the name is displayed literally and no script runs

#### Scenario: A layout label contains markup
- **GIVEN** the current layout contains the label `<img src=x onerror=alert(1)>`
- **WHEN** the customer page renders the map
- **THEN** the label is displayed literally

### Requirement: Customer web loads no runtime third-party code
The customer web page SHALL load scripts and stylesheets only from the backend origin and SHALL NOT use the Tailwind Play CDN or any other runtime CDN.

#### Scenario: The page is loaded
- **GIVEN** the production deployment
- **WHEN** the browser loads `/customer/`
- **THEN** all script and stylesheet requests target the backend origin

#### Scenario: The CDN is unreachable
- **GIVEN** `cdn.tailwindcss.com` cannot be reached
- **WHEN** the page is loaded
- **THEN** the layout and styling are unchanged

