## ADDED Requirements

### Requirement: Beacon and product pages show write controls per role
The admin UI SHALL show a write control on the beacon page and the product page if and only if the signed-in role is accepted by the backend for that action, and SHALL NOT render the control otherwise. For beacons: edit, release, assign or move, and row selection with the bulk assign bar SHALL be available to `admin`, `region-manager`, `store-manager` and `store-editor` inside their scope and SHALL NOT be rendered for `store-viewer`; archive SHALL be available to `admin`, `region-manager` and `store-manager` and SHALL NOT be rendered for `store-editor` and `store-viewer`; create and bulk create SHALL stay `admin` only. For products: create, edit and delete SHALL NOT be rendered for `store-viewer`; the availability dialog and the CSV and Belegplan import SHALL NOT be rendered for `store-editor` and `store-viewer`. Read access (lists, search, filters, paging) SHALL stay unchanged for every role, an unknown or missing role SHALL get no write control, and the backend SHALL remain the only authority.

#### Scenario: Viewer opens the beacon page
- **GIVEN** a signed-in `store-viewer` of store A and a beacon assigned to store A
- **WHEN** the user opens the beacon page
- **THEN** the page lists the beacon and renders no "Bearbeiten", "Freigeben", "Archivieren", assign or move select, row checkbox or bulk assign control, and the browser sends no write request

#### Scenario: Editor opens the beacon page
- **GIVEN** a signed-in `store-editor` of store A and a beacon assigned to store A
- **WHEN** the user opens the row menu of that beacon
- **THEN** "Bearbeiten" and "Freigeben" are available and "Archivieren" is not rendered

#### Scenario: Manager keeps the archive control
- **GIVEN** a signed-in `store-manager` of store A and a beacon assigned to store A
- **WHEN** the user opens the row menu of that beacon
- **THEN** "Archivieren" is available, and "Beacon anlegen" is not rendered

#### Scenario: Viewer opens the product page
- **GIVEN** a signed-in `store-viewer` of store A with products in the list
- **WHEN** the user opens the product page
- **THEN** the product list, search and paging work and the page renders no "Produkt anlegen", "Bearbeiten", "Verfügbarkeit", "Löschen" or import control

#### Scenario: Editor opens the product page
- **GIVEN** a signed-in `store-editor` of store A with products in the list
- **WHEN** the user opens the product page
- **THEN** "Produkt anlegen", "Bearbeiten" and "Löschen" are available and "Verfügbarkeit" and the CSV and Belegplan import are not rendered

#### Scenario: Missing or unknown role
- **GIVEN** a user whose role is missing or not one of the five staff roles
- **WHEN** the control rules are evaluated
- **THEN** every write control is hidden
