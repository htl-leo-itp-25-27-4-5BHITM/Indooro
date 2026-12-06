## ADDED Requirements

### Requirement: The package is stored only as a verified set
The app SHALL store the offline package of a store only as a complete set of `manifest.json`, `layout.json`, `beacons.json` and `catalogue.json`, SHALL replace a stored set only after every part of the new manifest is present and its SHA-256 equals the version in the manifest, SHALL write the new set to a staging location and swap it in as one step, and SHALL discard a stored set whose recomputed hashes or recomputed `packageVersion` differ from its manifest. A failed or interrupted sync SHALL leave the previous set unchanged.

#### Scenario: Interrupted replacement
- **GIVEN** a stored set and a sync that wrote two of three new parts into the staging location
- **WHEN** the process ends and the app starts again
- **THEN** the old set is used unchanged and the staging location is deleted

#### Scenario: Part with a wrong hash
- **GIVEN** the manifest lists the version of the catalogue part and the downloaded bytes hash to a different value
- **WHEN** the sync verifies the part
- **THEN** the part is not stored, the manifest is requested again and the stored set is unchanged

#### Scenario: Corrupt stored file
- **GIVEN** a stored set whose `catalogue.json` was modified on disk
- **WHEN** the set is loaded
- **THEN** the set is deleted and treated as absent

#### Scenario: Only changed parts are downloaded
- **GIVEN** a stored set and a new manifest in which only the `catalogue` version differs
- **WHEN** the sync runs
- **THEN** exactly one part request is sent, the new set contains the old verified `layout` and `beacons` bytes and the new `catalogue`

### Requirement: The manifest is validated before any download
The app SHALL accept a manifest only when its format is `indooro-offline-store-package/1`, its store id equals the requested store, it lists `layout`, `beacons` and `catalogue` exactly once with 64-digit lowercase hexadecimal versions, and its `packageVersion` equals the SHA-256 of the text `indooro-offline-store-package/1\nlayout:<v>\nbeacons:<v>\ncatalogue:<v>\n` built from those versions. Otherwise the app SHALL not download parts and SHALL keep the stored set.

#### Scenario: Unknown format
- **GIVEN** a manifest with format `indooro-offline-store-package/2`
- **WHEN** the sync validates it
- **THEN** the outcome is unsupported format, no part is requested and the stored set is unchanged

#### Scenario: Wrong package version
- **GIVEN** a manifest whose `packageVersion` does not match its part versions
- **WHEN** the sync validates it
- **THEN** the outcome is manifest inconsistent and nothing is downloaded

#### Scenario: Other store
- **GIVEN** a manifest for another store id
- **WHEN** the sync validates it
- **THEN** the outcome is store mismatch and nothing is stored

#### Scenario: Unchanged package
- **GIVEN** a complete stored set with the same `packageVersion` as the new manifest
- **WHEN** the sync runs
- **THEN** no part is requested, the confirmed time is updated and the outcome is up to date

### Requirement: Version drift is retried a bounded number of times
When a downloaded part does not match the version of the manifest the app SHALL request the manifest again and repeat, at most 3 attempts in total, and SHALL then end with the outcome inconsistent without changing the stored set.

#### Scenario: Data changed between manifest and part
- **GIVEN** the catalogue changes after the first manifest and the second manifest matches the part
- **WHEN** the sync runs
- **THEN** the second attempt succeeds and the new set is stored

#### Scenario: Permanent drift
- **GIVEN** every part request returns bytes that do not match the manifest
- **WHEN** the sync runs
- **THEN** exactly 3 manifests are requested and the outcome is inconsistent

### Requirement: Failures are silent and keep the stored data
The sync SHALL map 404 to not available, a connectivity failure to offline, 503 to server busy with the `Retry-After` value, and every other failure to failed, SHALL show no error to the person, and SHALL NOT start another sync for the same store before the minimum interval of 15 minutes, nor before `Retry-After` after a 503.

#### Scenario: Server busy
- **GIVEN** the manifest request answers 503 with `Retry-After: 30`
- **WHEN** the schedule is asked 10 seconds later
- **THEN** it does not allow a sync, and it allows one after 30 seconds if the minimum interval has also passed

#### Scenario: No package on the server
- **GIVEN** the manifest request answers 404
- **WHEN** the sync runs
- **THEN** the outcome is not available and an existing stored set is kept

#### Scenario: Store changed during the sync
- **GIVEN** a sync for store A is running
- **WHEN** the person activates store B and the sync of A finishes
- **THEN** only the directory of store A is written and the app state of store B is unchanged

### Requirement: Storage is bounded
The app SHALL keep at most 5 stored stores and SHALL remove the one with the oldest confirmed time when a sixth is stored, SHALL never remove the store being replaced, SHALL exclude the directory from backups, and SHALL delete leftover staging directories at start.

#### Scenario: Sixth store
- **GIVEN** five stored stores and a sync result for a sixth
- **WHEN** the sixth set is stored
- **THEN** the store with the oldest confirmed time is removed and the other four remain

### Requirement: The newest valid layout copy is used offline
When the layout of a store cannot be loaded from the server, the app SHALL use the stored package layout when it is valid and not older than the copy in the layout cache, SHALL use the layout cache copy otherwise, and SHALL show the confirmed time of the source it used.

#### Scenario: Package newer than cache
- **GIVEN** a valid package confirmed today and a layout cache copy from last week
- **WHEN** the server request fails
- **THEN** the layout of the package is applied and the description names the package date

#### Scenario: Cache newer than package
- **GIVEN** a valid package from last week and a layout cache copy saved today
- **WHEN** the server request fails
- **THEN** the cache copy is applied

#### Scenario: Corrupt package
- **GIVEN** a package whose layout file fails verification and a layout cache copy
- **WHEN** the server request fails
- **THEN** the cache copy is applied and the package is discarded

### Requirement: Offline product search uses the stored catalogue only after a connectivity failure
When a product search or a layout code prefix lookup fails with a connectivity error or with 502, 503 or 504, and a verified package of the active store exists, the app SHALL answer from the stored catalogue and SHALL say so. The match rule SHALL be: every query token (lower case, diacritics and `ß` folded, punctuation removed) is a prefix of a word of the product name or, for tokens of at least 3 characters, a substring of the name. Results SHALL be ordered by whole-word matches, then matches at the start of the name, then by name and id. Products without a price SHALL NOT be returned. A 4xx answer, a decoding error and an empty store package SHALL NOT trigger the offline answer.

#### Scenario: Offline search
- **GIVEN** a stored catalogue with "Vollmilch 1 l", "Milchschnitte" and "Butter" and no network
- **WHEN** the person searches "milch"
- **THEN** the results are "Milchschnitte" and "Vollmilch 1 l" in that order and the feedback says "Offline-Suche: Ergebnisse können von der Online-Suche abweichen."

#### Scenario: Umlaut and sharp s
- **GIVEN** a stored product "Süßkartoffel"
- **WHEN** the person searches "susskartoffel" offline
- **THEN** the product is found

#### Scenario: Server error that is not a connectivity problem
- **GIVEN** the search answers 400
- **WHEN** the search fails
- **THEN** the existing error text is shown and the stored catalogue is not used

#### Scenario: Online wins
- **GIVEN** a stored catalogue and a working connection
- **WHEN** the person searches
- **THEN** the server results are shown without an offline label

#### Scenario: Price missing
- **GIVEN** a stored product with `price: null`
- **WHEN** the person searches for its name offline
- **THEN** the product is not in the results and the feedback states the count of products without price

#### Scenario: Layout code prefix
- **GIVEN** stored products with layout codes `310/1/1/1`, `310/2/1/1` and `3100/1/1/1`
- **WHEN** the offline lookup asks for the prefix `310`
- **THEN** the first two are returned and `3100/1/1/1` is not

### Requirement: The age and the limits of the stored data are shown
Wherever stored package data is used, the app SHALL show "Offline-Paket vom <date>, <time>" in the format `dd.MM.yyyy, HH:mm` of the device time zone, or "Offline-Paket, Stand unbekannt" when the confirmed time is missing, SHALL show "Katalog unvollständig: mehr als 10 000 Produkte." when the catalogue part is truncated, and SHALL NOT present a truncated catalogue as complete.

#### Scenario: Known time
- **GIVEN** a package confirmed on 6 December 2026 at 14:30
- **WHEN** the text is built
- **THEN** it is "Offline-Paket vom 06.12.2026, 14:30"

#### Scenario: Truncated catalogue
- **GIVEN** a package whose catalogue part has `truncated: true`
- **WHEN** offline search results are shown
- **THEN** the second line says the catalogue is incomplete

### Requirement: The package core is portable and tested without Apple frameworks
The sync, storage, hashing, search, schedule, layout choice and text logic SHALL live in a Foundation-only target that builds and runs its tests on Linux, with the transport, the clock and the file system root injected. SHA-256 SHALL be verified against the NIST test vectors.

#### Scenario: Hash vectors
- **WHEN** the SHA-256 of the empty input, `abc` and one million `a` is computed
- **THEN** the results equal the NIST values `e3b0c442...b855`, `ba7816bf...15ad` and `cdc76e5c...2cd0`

#### Scenario: No Apple import
- **GIVEN** the sources of the target
- **WHEN** a source scan runs in the tests
- **THEN** no file imports `CryptoKit`, `Security`, `os`, `UIKit` or `SwiftUI`
