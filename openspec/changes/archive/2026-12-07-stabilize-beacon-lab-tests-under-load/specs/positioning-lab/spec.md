## ADDED Requirements

### Requirement: Lab test suite stays green under parallel machine load
The Lab unit and integration suite (`npm test` in `tools/beacon-lab`) SHALL pass when a second copy of the suite runs on the same machine at the same time. Every test that takes longer than 1000 ms when run alone SHALL declare its own timeout of about ten times that duration; the Vitest default and a global timeout raise SHALL NOT be the means of making it pass. A test that asserts a wall-clock limit SHALL scale that limit by a measured CPU load factor between 1 and 5 and SHALL keep the base limit as its meaning, so that a slowdown of one order of magnitude still fails the test. The change SHALL NOT alter what the affected tests assert about behaviour.

#### Scenario: Two suites run at the same time
- **GIVEN** an otherwise idle machine
- **WHEN** `npm run test:load` starts two `vitest run` processes of the Lab suite at the same time
- **THEN** both processes report zero failed tests

#### Scenario: Slow test declares its timeout
- **GIVEN** a test that needs more than 1000 ms alone
- **WHEN** the timeout audit script (`npm run test:slow`) runs
- **THEN** the test has an explicit timeout in its source and the script exits with code 0; a slow test without a timeout makes it exit non-zero and names the test

#### Scenario: Idle machine keeps the base limit
- **GIVEN** an idle machine where the calibration loop takes the reference time
- **WHEN** `perfBudgetMs(3000)` is called
- **THEN** it returns 3000

#### Scenario: Busy machine scales the limit within bounds
- **GIVEN** a calibration loop that takes three times the reference time
- **WHEN** `perfBudgetMs(2000)` is called
- **THEN** it returns 6000; for a calibration of twenty times the reference it returns 10000 (factor clamped at 5)

#### Scenario: Real regression still fails
- **GIVEN** a calibration at the reference time (factor 1) and a measured duration of ten times the alone duration of the 200k-row CSV import (about 19 000 ms)
- **WHEN** the duration is compared with `perfBudgetMs(3000)`
- **THEN** the comparison fails (19 000 is not below 3000)

#### Scenario: Slack never exceeds five times the base
- **GIVEN** any calibration result, including one hundred times the reference time
- **WHEN** `perfBudgetMs(base)` is called
- **THEN** it returns at most `5 * base`, and a calibration below the reference returns `base`
