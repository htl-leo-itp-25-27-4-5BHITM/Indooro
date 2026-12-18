## MODIFIED Requirements

### Requirement: Admin forms validate before submitting
The Admin UI SHALL validate store forms (region, store code, name, street, zip code, city, and country required; latitude within ±90; longitude within ±180), beacon forms (code and UUID required; UUID made of exactly 32 hexadecimal digits, because an iBeacon UUID is 128 bit and any shorter value can never be detected, where hyphens are allowed and ignored and the value has at most 40 characters including hyphens; major and minor not negative; UUID/major/minor unique among loaded beacons), product forms (positive integer id, name, non-negative price, layout code), and recipe forms (slug, title, servings of at least 1; for new recipes at least one ingredient with a selected catalog product and one step) and SHALL show the collected messages without sending a request. The backend SHALL remain the authoritative validator.

#### Scenario: Beacon minor is negative
- **GIVEN** the beacon drawer with minor `-1`
- **WHEN** the user submits
- **THEN** a field message about the invalid minor value is shown and no request is sent

#### Scenario: Product price is negative
- **GIVEN** the product drawer with price `-1`
- **WHEN** the user submits
- **THEN** a field message about the invalid price is shown and no request is sent

#### Scenario: Beacon UUID is too short
- **GIVEN** the beacon drawer with the UUID `7d3c1f2a` (8 hexadecimal digits)
- **WHEN** the user submits
- **THEN** a field message states that the UUID needs 32 hexadecimal digits and no request is sent

