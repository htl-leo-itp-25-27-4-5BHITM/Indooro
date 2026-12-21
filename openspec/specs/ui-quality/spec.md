# ui-quality Specification

## Purpose
Defines the shared design tokens (`design-tokens/tokens.json`, generators `design-tokens/build.mjs` and `design-tokens/build-swift.mjs`) and how web surfaces and the iOS app consume them. The visual-regression and accessibility gates of the web surfaces are specified in `admin-platform-management` and `customer-web-experience`; the iOS accessibility audit is not specified (see `docs/guides/ui-quality-gates.md`).
## Requirements
### Requirement: Shared design tokens have one typed source
The repository SHALL maintain `design-tokens/tokens.json` as the shared W3C Design Tokens Community Group (DTCG) format source using `$type` and `$value` for color, typography, spacing and radius values consumed by web and iOS. Token aliases SHALL resolve deterministically; invalid values, unresolved references and alias cycles SHALL fail generation. Platform-specific semantic tokens SHALL explicitly preserve existing differences where one shared value would change the appearance.

#### Scenario: Shared token changes
- **WHEN** a valid semantic token value is changed and generators run
- **THEN** the corresponding CSS custom property and Swift constant reflect the same source with documented platform conversion

#### Scenario: Token alias is invalid
- **WHEN** a token contains a missing reference or an alias cycle
- **THEN** generation exits unsuccessfully and does not leave partially updated outputs

### Requirement: Web applications consume generated CSS tokens
A deterministic generator SHALL produce CSS custom properties from `design-tokens/tokens.json` for `admin-ui`, `pilot-showcase`, customer web and landing. Web builds and static serving SHALL include those generated properties, and migrated shared design values SHALL use them. Generated files SHALL be committed with a generated-file marker and reproducible regeneration command. CI SHALL regenerate into temporary outputs and fail if committed outputs differ, including when the token source or generator changes.

> **Status 2026-12-12 — PARTLY MET:** `admin-ui`, `pilot-showcase`, `/customer/` and the backend landing page `index.html` consume the tokens. The legacy admin CSS (`admin/app.css`) and the GitHub Pages landing `docs/index.html` with `docs/style.css` do not. Tracked: none.

#### Scenario: Generated CSS is stale
- **GIVEN** tokens or generation logic changed without updating committed CSS
- **WHEN** CI checks generation drift
- **THEN** CI fails and reports the regeneration command

### Requirement: Canonical iOS app consumes generated Swift tokens
A deterministic generator SHALL produce typed Swift constants from the same token source for the canonical `MCindooroApp` target. The generated source SHALL compile in that target, preserve color components and map dimensions/typography explicitly to iOS units and types. Generated Swift SHALL be committed with a generated-file marker and regeneration command. CI SHALL fail for stale Swift output after source or generator changes.

#### Scenario: Generated Swift is consumed
- **WHEN** token generation and the canonical iOS build run
- **THEN** migrated views compile using generated constants and the committed output matches regeneration

### Requirement: Token migration preserves approved rendering
Token adoption SHALL be a pure refactor preserving existing appearance and German UI copy across the three web surfaces and canonical iOS app, including existing light/dark values and responsive behavior. Verification SHALL compare rendering before and after migration with identical fixtures, viewports, simulator and appearance settings. Web visual gates and iOS before/after evidence SHALL show no intentional visual change; migration SHALL NOT refresh baselines to conceal a change.

#### Scenario: Token conversion alters appearance
- **GIVEN** approved screenshots captured before token migration
- **WHEN** generated token adoption changes a color, dimension or typography in the matching capture
- **THEN** the conversion or consumer mapping is corrected before acceptance and the baseline is not updated to accept the drift

### Requirement: The editor canvas follows the colour theme
In the dark theme the layout editor SHALL draw its plan sheet, grid, element outlines, selection and analysis overlays with theme tokens that have dark values, so that the plan sheet is not white. Element shapes and selection SHALL keep a contrast of at least 3:1 against the plan sheet and element labels SHALL keep at least 4.5:1 against the element fill in both themes. Export and print output SHALL stay light.

#### Scenario: Operator opens the editor in the dark theme
- **GIVEN** the dark theme
- **WHEN** the operator opens a layout with shelves, walls, a QR anchor and beacons
- **THEN** the plan sheet uses the dark sheet token, every element is distinguishable from the sheet by fill or outline at 3:1, and every label reaches 4.5:1 on its fill

#### Scenario: Operator switches to the light theme
- **WHEN** the operator selects "Hell"
- **THEN** the plan sheet is white again

### Requirement: Admin pages keep their layout at every window width
Every admin route SHALL stay readable from 360 px to 2560 px window width with realistic data, including long store names, codes and e-mail addresses and lists of more than one page. The page SHALL NOT scroll sideways, and no text SHALL be squeezed into a column of a few characters. An automated browser check SHALL open every admin route with such data at common widths and next to each CSS breakpoint and SHALL fail on either defect.

#### Scenario: Store with many layout versions
- **GIVEN** a store with twelve layout versions
- **WHEN** an administrator opens the store detail page at any width from 360 px to 2560 px
- **THEN** each version shows its name, state, dates and editor link in readable lines inside its section
- **AND** the page does not scroll sideways

#### Scenario: Long account name in the audit log on a phone
- **GIVEN** an audit entry of an account with a 70 character e-mail address
- **WHEN** the audit log is opened at 360 px
- **THEN** the address wraps inside its card and the page does not scroll sideways

### Requirement: Admin tables keep their actions in view
An admin table SHALL show its first column, its state column and its row actions without sideways scrolling at every width from 360 px. When the width does not fit all columns, less important columns SHALL be hidden or the rows SHALL become cards. On windows wider than 1440 px the content SHALL use the additional width before a table hides a column.

#### Scenario: Product list on a laptop
- **GIVEN** products with long names, categories and store codes
- **WHEN** the product list is opened at 1280 px
- **THEN** the action button of every row is visible without scrolling sideways

### Requirement: The layout editor shows the plan at every width
The layout editor SHALL show the plan inside the first screen height at every width from 360 px, so that the operator does not see an empty canvas before scrolling.

#### Scenario: Editor on a tablet
- **WHEN** a layout is opened in the editor at 768 px width
- **THEN** the plan is visible without scrolling the page

