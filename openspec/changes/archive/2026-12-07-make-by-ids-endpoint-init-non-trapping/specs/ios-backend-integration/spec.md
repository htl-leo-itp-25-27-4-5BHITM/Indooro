## ADDED Requirements

### Requirement: By-ids request refuses more than 100 ids without crashing
The iOS app's `ProductsByIdsEndpoint` SHALL accept at most 100 distinct product ids and SHALL report a larger number by throwing the typed error `ProductsByIdsEndpoint.IDLimitError.tooManyIDs(count:max:)` from its initialiser, where `count` is the number of distinct ids and `max` is 100. It SHALL NOT terminate the process, SHALL NOT silently drop ids and SHALL NOT build a request for such input. Ids SHALL be counted after removal of duplicates, so that input with more than 100 entries but at most 100 distinct ids is accepted.

#### Scenario: 101 distinct ids
- **GIVEN** the ids 1 to 101
- **WHEN** a by-ids endpoint is created
- **THEN** creation throws `IDLimitError.tooManyIDs(count: 101, max: 100)` and no endpoint exists

#### Scenario: Duplicates do not count twice
- **GIVEN** 150 ids that contain exactly 100 distinct values
- **WHEN** a by-ids endpoint is created
- **THEN** creation succeeds and the query is `ids=` followed by the 100 values in ascending order

#### Scenario: Exactly 100 ids
- **GIVEN** the ids 1 to 100
- **WHEN** a by-ids endpoint is created
- **THEN** creation succeeds and `ids.count` is 100

#### Scenario: The limit matches the refresh batch size
- **GIVEN** the batch size of the shopping list refresh and the maximum of the by-ids endpoint
- **WHEN** they are compared
- **THEN** both are 100
