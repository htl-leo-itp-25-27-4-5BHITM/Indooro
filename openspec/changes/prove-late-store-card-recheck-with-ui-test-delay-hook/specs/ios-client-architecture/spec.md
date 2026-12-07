## ADDED Requirements

### Requirement: A late store card is proven reported as late by a UI test hook
The iOS app SHALL honour the launch argument `-uiTestingDelayStoreCard <seconds>` only in DEBUG builds and only when `-uiTesting` is also present; it SHALL publish the loaded stores that many seconds late (clamped to at most 60 seconds) and SHALL ignore the argument in every other case, including a missing, non-numeric, non-finite, zero or negative value. A UI test SHALL use the argument to make `storeCard-UITEST-001` appear after the readiness waiter timed out and SHALL assert that the failure text of `UITestSupport.openStoreLayout` states `nach der Diagnose vorhanden`. The failure text for both outcomes of the re-check SHALL be produced by one pure function that is tested without Xcode.

#### Scenario: A card that appears after the wait is reported as late
- **GIVEN** the app is launched with `-uiTesting` and `-uiTestingDelayStoreCard 20` and a readiness policy with a budget of 2 s and a hard cap of 8 s
- **WHEN** `openStoreLayout` times out, captures the diagnostics and re-checks the card with a grace of 40 s
- **THEN** the recorded failure contains `nach der Diagnose vorhanden`, does not contain `weiterhin nicht vorhanden`, and the job log of `swift-tests` contains a `READINESS karte-filialkarte timedOut` line

#### Scenario: A card that never appears is reported as absent
- **GIVEN** an outcome `timedOut` with three evaluations and a card that is still absent at the re-check
- **WHEN** the failure text is built by `ReadinessOutcome.storeCardFailureMessage`
- **THEN** the text contains `3 Auswertungen`, ends with `weiterhin nicht vorhanden.` and does not contain `Mock läuft`

#### Scenario: The delay argument is inert outside the UI-test mode
- **GIVEN** the arguments `-uiTestingDelayStoreCard 5` without `-uiTesting`, or with both arguments in a Release build
- **WHEN** the app parses its launch arguments
- **THEN** no delay is applied and the stores are published as soon as they are loaded

#### Scenario: Malformed delay values are ignored
- **GIVEN** `-uiTesting` and the delay argument with the value `abc`, `nan`, `0` or `-3`, or with no value
- **WHEN** the app parses its launch arguments
- **THEN** no delay is applied and the app does not crash; a value of 600 is clamped to 60 seconds

#### Scenario: The default launch is unchanged
- **GIVEN** a UI test launch without the delay argument
- **WHEN** `openStoreLayout` opens the store
- **THEN** the first evaluation of the waiter is satisfied and the trace line reads `READINESS karte-filialkarte ready evaluations=1`
