# demo-store-seed Specification

## Purpose
Defines the opt-in demo store seeder of the backend that creates one synthetic, released and ready store (`SYNTH-DEMO-001`) with beacons, layout and products. Implemented in `backend/indooro_server/src/main/java/at/htl/config/DemoStoreSeeder.java` with seed data under `src/main/resources/demo`.
## Requirements
### Requirement: Demo seed is opt-in and safe by default
The backend SHALL create the demo store only when `indooro.demo-seed.enabled` is `true`. The property SHALL default to `false` in every profile. In the `prod` profile the seeder MUST additionally require `indooro.demo-seed.allow-prod=true` and otherwise do nothing.

#### Scenario: Flag off
- **GIVEN** `indooro.demo-seed.enabled` is unset
- **WHEN** the backend starts
- **THEN** no region, store, beacon, layout or product with a `SYNTH` code exists afterwards

#### Scenario: Prod profile without second flag
- **GIVEN** profile `prod` and `indooro.demo-seed.enabled=true`, `allow-prod` unset
- **WHEN** the backend starts
- **THEN** the seeder writes nothing and logs that it was refused

### Requirement: Seeded data is labelled synthetic
Every seeded region, store, layout and beacon SHALL carry a visible synthetic label: names start with `SYNTHETISCH` (beacon codes with `SYNTH-`), the store notes state that the data is invented, and the seed file SHALL declare `origin` `synthetic`. The seed MUST NOT contain a real chain name, real address or real coordinates, and the seeder MUST abort loading a seed file whose `origin` is not `synthetic`.

#### Scenario: Labels present
- **GIVEN** a seeded database
- **WHEN** the store `SYNTH-DEMO-001` is read through `GET /api/stores/{id}`
- **THEN** its name starts with `SYNTHETISCH` and its notes contain "Keine Messung"

#### Scenario: Wrong origin
- **GIVEN** a seed file with `origin` `measured`
- **WHEN** the seeder loads it
- **THEN** nothing is written and one ERROR line is logged

### Requirement: Seeding is idempotent and never overwrites
The seeder SHALL identify the demo store by its store code. Running it again on a seeded database MUST NOT create or change any row. If a store with that code exists whose name does not start with `SYNTHETISCH`, the seeder SHALL stop with a warning and leave it untouched. A partially seeded store SHALL be completed on the next run.

#### Scenario: Second start
- **GIVEN** the demo store was seeded
- **WHEN** the seeder runs again
- **THEN** store, beacon, layout version and product counts are unchanged

#### Scenario: Foreign store with same code
- **GIVEN** a store `SYNTH-DEMO-001` named "Echter Markt"
- **WHEN** the seeder runs
- **THEN** that store is unchanged and a warning is logged

### Requirement: Seeded store is complete and valid
The seeded store SHALL have four assigned beacons, an active layout whose beacon elements carry the registry identity, 15 products whose layout codes exist in that layout, and SHALL be released for customers. Readiness evaluation of the seeded store SHALL be GREEN.

#### Scenario: Readiness green
- **GIVEN** a seeded database
- **WHEN** the readiness of the demo store is requested
- **THEN** the overall status is GREEN with no `NO_BEACONS`, `BEACON_WITHOUT_IDENTITY` or reachability error

#### Scenario: Customer visibility and search
- **GIVEN** a seeded database
- **WHEN** `GET /api/mobile/stores` and a product search for "Vollmilch" in that store are called
- **THEN** the store is listed and the search returns "Frische Vollmilch 1L" at layout code `210/1/1/1`

### Requirement: Seed data matches the pilot demo kit
The classpath seed resources SHALL stay equal to `docs/pilot-readiness/kit/demo/` apart from the documented label substitutions, enforced by an automated test.

#### Scenario: Drift detected
- **GIVEN** a change to `demo-layout.json` in the kit without the same change in the seed resources
- **WHEN** the backend tests run
- **THEN** the drift test fails and names the differing file

