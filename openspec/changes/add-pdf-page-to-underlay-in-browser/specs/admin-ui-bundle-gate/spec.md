## ADDED Requirements

### Requirement: Vendored lazy assets are copied pinned and verified, outside the module graph
Third-party code that is too large for the lazy-chunk limit and is loaded only on user demand SHALL be shipped as vendored files: copied byte for byte after `vite build` from a pinned npm package to `dist/vendor/<name>/<version>/`, with the expected sha256 of every source file stored in `admin-ui/scripts/pdfjs-vendor.json`. The copy step SHALL fail the build when the installed package version, its licence field or any hash differs. Vendored files SHALL NOT be part of the Rollup module graph, SHALL NOT appear in the initial set or in any route set of the build manifest, and SHALL be accompanied by the licence text of the package.

#### Scenario: Copy succeeds
- **GIVEN** `node_modules/pdfjs-dist` at the version and with the hashes of `pdfjs-vendor.json`
- **WHEN** `node scripts/vendor-pdfjs.mjs` runs after a build
- **THEN** `dist/vendor/pdfjs/<version>/` contains `pdf.min.js`, `pdf.worker.min.js` and `LICENSE`, each byte-identical to its source, and the exit code is 0

#### Scenario: Hash mismatch
- **GIVEN** a source file whose sha256 differs from the manifest
- **WHEN** the script runs
- **THEN** it exits with code 1 and names the file, the expected and the actual hash, and `dist/vendor/` is not left half written

#### Scenario: Version drift
- **GIVEN** `package.json` pins `pdfjs-dist` to a version different from `pdfjs-vendor.json`
- **WHEN** `npm test` runs
- **THEN** the vendor test fails and names both versions

#### Scenario: Eager import
- **GIVEN** a build manifest in which an initial or route file lies under `vendor/`
- **WHEN** the gate measures it
- **THEN** it reports an error naming the file and `check:bundle` exits with code 1

### Requirement: Vendored files have their own budget group
`bundle-budget.json` SHALL contain an optional group `vendorLazy` with `raw` and `gzip` limits. The gate SHALL sum all files under `dist/vendor/` into `vendorLazy`, SHALL exclude them from `totalJS`, `chunkJS` and `routeJS`, SHALL print a `vendorLazy` row and SHALL fail when a limit is exceeded. This group SHALL NOT change the values of `initialJS`, `totalJS`, `css` or `chunkJS`. The limits SHALL be the measured size of the vendored files plus 10 percent, rounded up to the next 5000 bytes, and every later raise SHALL be a team decision.

#### Scenario: Build with vendored files
- **GIVEN** a build whose Rollup output is unchanged and which has 1746199 raw and 514092 gzip bytes of vendored files
- **WHEN** `npm run check:bundle` runs with `vendorLazy` 1925000 raw and 570000 gzip
- **THEN** `initialJS`, `totalJS` and `chunkJS` in the output equal the values of the same build without the vendor folder and the exit code is 0

#### Scenario: Vendor group over its limit
- **GIVEN** vendored files of 1925001 raw bytes
- **WHEN** the gate runs
- **THEN** the message `vendorLazy.raw: 1925001 exceeds budget 1925000 bytes` is printed and the exit code is 1

#### Scenario: No vendor folder
- **GIVEN** a build without `dist/vendor/` and without `scripts/pdfjs-vendor.json`
- **WHEN** the gate runs
- **THEN** no `vendorLazy` row is required and the result is the same as before this change

#### Scenario: Vendor step forgotten
- **GIVEN** `scripts/pdfjs-vendor.json` exists but `dist/vendor/pdfjs/<version>/` is missing
- **WHEN** `npm run check:bundle` runs
- **THEN** it fails with "vendored files missing: run vendor-pdfjs" and exit code 1

#### Scenario: Existing limits are not raised
- **WHEN** the unit test compares `bundle-budget.json` with the committed base values
- **THEN** `initialJS` is 300000 raw and 100000 gzip, `totalJS` 805000 and 275000, `css` 120000 and 20000, `chunkJS` 120000 and 25000

### Requirement: Third-party notice for served third-party code
`admin-ui/THIRD-PARTY-NOTICES.md` SHALL list every third-party package whose files are served from `dist/vendor/` with its exact version, SPDX licence, source URL, the served files and the files of the package that are not served. A test SHALL fail when the version or licence in the notice differs from `package.json`, `pdfjs-vendor.json` or the installed package.

#### Scenario: Notice matches
- **GIVEN** the repository after this change
- **WHEN** `npm test` runs
- **THEN** the notice names `pdfjs-dist`, the pinned version, `Apache-2.0` and the two served files

#### Scenario: Bump without notice
- **GIVEN** a change that bumps `pdfjs-dist` in `package.json` and `pdfjs-vendor.json` but not in the notice
- **WHEN** `npm test` runs
- **THEN** the test fails and names the notice file
