## ADDED Requirements

### Requirement: The store summary is kept with the stored package
The app SHALL keep a summary of the store (`id`, `storeCode`, `name`, `city` and the optional address and coordinate fields) in the stored set of that store as a sidecar file `store.json`, written from the store data the app already holds, outside the verified parts and the manifest. A package update SHALL keep the existing sidecar. A sidecar that cannot be decoded or whose `id` differs from the store directory SHALL be ignored. A package without a usable summary SHALL NOT be used for store detection.

#### Scenario: Summary survives a package update
- **GIVEN** a stored set with a summary
- **WHEN** a sync replaces the set with a new package version
- **THEN** the summary is still readable for that store

#### Scenario: Summary of another store
- **GIVEN** a sidecar whose `id` is not the store directory's id
- **WHEN** the summary is read
- **THEN** it is ignored and the package is not used for detection

#### Scenario: Package without summary
- **GIVEN** a verified set without `store.json`
- **WHEN** the offline beacon index is built
- **THEN** the set contributes no beacon and the other sets are unaffected

### Requirement: A heard beacon is resolved to a store from the stored packages
The app SHALL resolve a heard beacon (UUID, major, minor) from the `beacons` parts of the verified stored packages with the rules of the server: first an exact entry (UUID, major and minor equal) in any usable package, only when none exists a UUID-only entry (`major` and `minor` null) with the same UUID, otherwise not found. A beacon with another major or minor SHALL NOT be matched through its UUID. Entries with an unparsable UUID, a major or minor outside 0 to 65535, or only one of them null SHALL be skipped. WHEN several usable packages contain the winning identity, the package with the latest confirmed time SHALL win, and equal confirmed times SHALL give no answer. A package whose confirmed time is unknown or older than the maximum age (provisional 30 days, not measured) SHALL NOT be used; a confirmed time in the future SHALL count as age 0. The result SHALL carry the stored store summary, the beacon code and the identity key (`<32 hex>:<major>:<minor>` or `<32 hex>`).

#### Scenario: Exact beacon of a stored store
- **GIVEN** a usable package of store A with the beacon `B-01` (uuid U, major 1, minor 2)
- **WHEN** the beacon (U, 1, 2) is resolved
- **THEN** the result is store A with beacon code `B-01` and identity key `<U as 32 hex>:1:2`

#### Scenario: Other minor is not matched through the UUID
- **GIVEN** a package with the beacon (U, 1, 2) only
- **WHEN** the beacon (U, 1, 3) is resolved
- **THEN** the result is not found

#### Scenario: UUID-only registration answers when no exact entry exists
- **GIVEN** a package of store A with a UUID-only entry for U and a package of store B with the exact entry (U, 1, 2)
- **WHEN** the beacon (U, 1, 2) is resolved
- **THEN** the result is store B
- **AND WHEN** the beacon (U, 9, 9) is resolved
- **THEN** the result is store A

#### Scenario: Same beacon in two packages
- **GIVEN** the exact entry (U, 1, 2) in the package of store A confirmed on day 20 and in the package of store B confirmed on day 5
- **WHEN** the beacon is resolved
- **THEN** the result is store A

#### Scenario: Same beacon, same confirmed time
- **GIVEN** the exact entry in two packages with equal confirmed times
- **WHEN** the beacon is resolved
- **THEN** there is no answer and neither store is named

#### Scenario: Stale or undated package
- **GIVEN** a package confirmed 31 days ago and a package without confirmed time, both containing the beacon
- **WHEN** the beacon is resolved
- **THEN** the result is not found

#### Scenario: Damaged beacons part
- **GIVEN** a stored set whose `beacons.json` no longer matches the manifest hash
- **WHEN** the offline beacon index is built
- **THEN** that set contributes no beacon and the other sets are unaffected

### Requirement: The offline beacon resolution core is portable
The offline beacon index, the matching rules and the fallback decision SHALL be implemented in the portable target `IndooroOfflinePackage` (Foundation and `IndooroModels` only), with an injected clock, and SHALL be covered by tests that run in the Linux job.

#### Scenario: Linux job runs the resolution tests
- **GIVEN** the Linux Swift job
- **WHEN** `swift test` runs
- **THEN** the offline beacon index and fallback tests run and pass
