## ADDED Requirements

### Requirement: Store detail columns stay balanced for stores with many beacons
At a viewport width of at least 1100 px the store detail page SHALL keep the main column and the side column within 35 % of each other in height for a store with fifteen beacons. A store with more than seven beacons SHALL list its first five beacons and offer an in-place control that shows all of them; the assignment of a free beacon and the release of a beacon SHALL stay available in both states. No information of the page SHALL be removed.

#### Scenario: Store with fifteen beacons
- **GIVEN** a store with fifteen assigned beacons
- **WHEN** the store detail page opens at 1440 x 900
- **THEN** five beacon rows and the control "Alle 15 Beacons anzeigen" are shown, and the set-up status, the customer view and the release button are visible without scrolling

#### Scenario: Operator shows all beacons
- **WHEN** the operator activates "Alle 15 Beacons anzeigen"
- **THEN** all fifteen rows are shown and the control reads "Weniger anzeigen"

### Requirement: The release control warns about blocking readiness findings without blocking the release
While the readiness check of a store reports blocking findings, the store detail page SHALL show "Für Kunden freigeben" as a secondary warning button that stays enabled, SHALL show an inline warning with the number of blocking findings and a link to Pilot-Bereitschaft, and SHALL name the blocking findings in the confirmation. Without blocking findings the button SHALL be the primary action. The release SHALL still NOT depend on the readiness verdict.

#### Scenario: Release with blocking findings
- **GIVEN** an unreleased store whose readiness check reports six blocking findings
- **WHEN** an administrator opens the store detail page
- **THEN** "Für Kunden freigeben" is enabled and not the primary button, the warning names six blocking findings and links to Pilot-Bereitschaft, and the confirmation lists the first blocking findings

#### Scenario: Release without blocking findings
- **GIVEN** an unreleased store whose readiness check reports no blocking findings
- **WHEN** an administrator opens the store detail page
- **THEN** "Für Kunden freigeben" is the primary button and no warning is shown
