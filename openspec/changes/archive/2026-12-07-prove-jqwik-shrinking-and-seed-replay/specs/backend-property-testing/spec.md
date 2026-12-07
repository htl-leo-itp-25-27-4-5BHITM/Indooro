## ADDED Requirements

### Requirement: Failure reporting and replay of property tests are proven by a deliberate failure
The backend test sources SHALL contain a test that runs a deliberately failing jqwik property through the JUnit Platform launcher with a temporary jqwik database, outside the normal surefire selection, and SHALL assert the shrunk counterexample, the seed in the report and the replay of the same failure from the same database and from the reported seed. The failing property SHALL NOT be selected by the normal test goal.

#### Scenario: Deliberately failing property reports a shrunk sample and a seed
- **GIVEN** a test-only fixture property that fails for every list containing an element of 10 or more
- **WHEN** the test runs the fixture through the launcher with a temporary `jqwik.database`
- **THEN** the report contains the shrunk sample `[10]` and a `seed = <number>` line

#### Scenario: Same database replays the same failure
- **GIVEN** the temporary database of a failed first run with seed `S`
- **WHEN** the fixture is run again on that database
- **THEN** it fails again with the sample `[10]` and the seed `S`

#### Scenario: Reported seed regenerates the same original sample
- **GIVEN** the temporary database of a failed first run with seed `S` and its original sample
- **WHEN** the fixture is run again with `jqwik.failures.after.default=PREVIOUS_SEED`
- **THEN** the report shows seed `S` and the same original sample as the first run

#### Scenario: Normal test goal does not run the fixture
- **GIVEN** the default surefire configuration of `backend/indooro_server`
- **WHEN** `mvn -B test` runs
- **THEN** no surefire report exists for the fixture class and the build does not fail because of it
