## MODIFIED Requirements

### Requirement: App logic is covered by an XCTest target and CI
The iOS project SHALL contain the unit test target `MCindooroAppTests` hosted by `MCindooroApp`, with tests for backend response decoding from JSON fixtures, shopping list persistence and merging, feature profile and environment parsing, search URL building and study export formatting. A CI workflow SHALL run `swift test` for the navigation package and the app unit tests on a macOS runner for every pull request to `pilot/first-store`, `main` and `eng/integration`, and a failing test SHALL fail the workflow. A second workflow (`swift-linux.yaml`) SHALL run `swift build --build-tests` and `swift test` for the portable targets of `Packages/IndooroKit` (`IndooroModels`, `IndooroNavigation`, `IndooroUpsell`) on `ubuntu-24.04` in the official Swift container, so navigation and positioning logic is testable without a Mac.

#### Scenario: Decoding regression
- **GIVEN** a change renames a field in `MobileLayoutResponse`
- **WHEN** a pull request is opened
- **THEN** the fixture-based decoding test fails and the CI workflow reports failure

#### Scenario: Windows contributor
- **GIVEN** a team member without a Mac opens a pull request that touches shared JSON fixtures
- **WHEN** CI runs
- **THEN** the Swift tests run on the macOS runner and their result is visible in the pull request

#### Scenario: Navigation logic change without a Mac
- **GIVEN** a contributor on Linux changes `IndooroNavigation/PositioningPipeline.swift`
- **WHEN** the configured workflows run for the pull request
- **THEN** the Linux job runs the portable package tests and reports the result, and the macOS job additionally runs the full suites
