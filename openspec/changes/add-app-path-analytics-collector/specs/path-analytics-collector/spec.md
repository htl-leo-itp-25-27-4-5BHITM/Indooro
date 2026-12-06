## ADDED Requirements

### Requirement: Collection is opt-in and off by default

The app SHALL collect and send walked cells only when both a build flag (`IndooroPathAnalytics` in `Info.plist`, default off) and a person's own switch (default off) are on. The collector SHALL store nothing and `observe` SHALL return nothing while it is not opted in. Switching the option off SHALL discard the collected set at once and cancel a pending send. No code path SHALL turn the option on except the person's own action in settings.

#### Scenario: Default state collects nothing

- **GIVEN** a new `PathWalkCollector` with a bound store and grid
- **WHEN** `observe` is called 100 times with points inside the grid
- **THEN** every call returns nil and a later `finish` returns nil

#### Scenario: Opt-out discards the set

- **GIVEN** an opted-in collector that holds 10 distinct cells
- **WHEN** `setOptIn(false)` is called and then `setOptIn(true)` again
- **THEN** `finish` returns nil (the earlier cells are gone)

#### Scenario: Flag off keeps the feature unreachable

- **GIVEN** the build flag `IndooroPathAnalytics` is `NO` (default)
- **WHEN** the app starts and the person has never opened the setting
- **THEN** no collector is created and no request to `/mobile/path-analytics/` is made

### Requirement: Cells come from trusted estimates and follow the shared grid

The collector SHALL map a position `(x, y)` in map metres to the cell `(floor(x), floor(y))` of a `PathGrid` built from `floor(gridSize.width)` and `floor(gridSize.height)` (1 to 1000 each), and SHALL ignore points that are not finite or lie outside the grid. The app SHALL feed it only the projected position of a tick that is trusted (`isTrusted`), never a raw solver point, a manual position or recorder data.

#### Scenario: Point to cell

- **GIVEN** a grid from width 40.7 and height 60.2
- **WHEN** the point `(3.99, 59.5)` is observed
- **THEN** the collected cell is `(3, 59)`, and the point `(40.7, 1.0)` is ignored because `x` is not below 40

#### Scenario: Invalid points are ignored

- **WHEN** points with NaN, infinity, a negative coordinate or `y = 60.2` are observed on that grid
- **THEN** no cell is added

#### Scenario: Invalid grid

- **WHEN** a grid is created from width 0.5 or height 1500
- **THEN** `PathGrid(width:height:)` returns nil and the collector collects nothing

### Requirement: The walk lives in memory only and never leaves a trace

The collector SHALL keep the current walk only as an in-memory set of distinct cells plus the time of the first and of the last accepted cell, and SHALL clear it on finish, discard, opt-out, store change and grid change. The `IndooroPathAnalytics` target SHALL import only `Foundation` and SHALL NOT write files, preferences or logs, and SHALL NOT send network requests. The app SHALL NOT pass the cells to the log, to `NavigationRecorder` or to any other store.

#### Scenario: Store change discards

- **GIVEN** an opted-in collector with 5 cells for store A
- **WHEN** `bind(storeId:grid:)` is called for store B
- **THEN** `finish` returns nil

#### Scenario: Grid change discards

- **GIVEN** an opted-in collector with cells for a 40 by 60 grid
- **WHEN** `bind` is called for the same store with a 30 by 50 grid
- **THEN** `finish` returns nil

#### Scenario: Source scan

- **WHEN** the test scans all `.swift` files of `Sources/IndooroPathAnalytics`
- **THEN** none contains `FileManager`, `UserDefaults`, `URLSession`, `Logger`, `os_log`, `print(`, `NSLog`, `dump(` or an import other than `Foundation` outside comments

### Requirement: A walk is finished by idle time, maximum duration or an explicit event

The collector SHALL finish a walk when `finish` is called, when an observation comes more than `idleTimeoutSeconds` (default 300) after the last accepted cell, or more than `maxWalkSeconds` (default 14400) after the first. The submission of the old walk SHALL be returned before the new observation starts a new walk. A walk SHALL yield a submission only if it has at least 3 and at most 2000 distinct cells and lasted at least `minWalkSeconds` (default 60); otherwise it SHALL be discarded.

#### Scenario: Idle timeout splits walks

- **GIVEN** an opted-in collector with cells observed at times 0, 30, 60, 90 and then an observation at time 500
- **WHEN** the observation at 500 is made
- **THEN** it returns the submission of the first walk and the new walk contains only the new cell

#### Scenario: Short walk is discarded

- **GIVEN** 3 distinct cells observed within 20 seconds
- **WHEN** `finish` is called
- **THEN** it returns nil

#### Scenario: Too few cells

- **GIVEN** 2 distinct cells observed over 200 seconds
- **WHEN** `finish` is called
- **THEN** it returns nil

#### Scenario: Duplicates count once and the cap holds

- **GIVEN** one cell observed 50 times and 2100 further distinct cells
- **WHEN** `finish` is called after 10 minutes
- **THEN** the payload has exactly 2000 distinct cells

#### Scenario: Clock does not run backwards

- **WHEN** an observation carries a time smaller than the previous one
- **THEN** it is treated as equal to the previous time and no walk is finished by it

### Requirement: The payload carries only a sorted cell set

`PathWalkPayload` SHALL serialise to a JSON object with exactly one key `cells`, an array of `[x, y]` integer pairs, sorted by `x` then `y`, without duplicates, with 3 to 2000 entries. It SHALL contain no store id, no time, no counter, no identifier and no order of visit. Creating a payload with fewer than 3 or more than 2000 cells SHALL fail.

#### Scenario: Exact bytes

- **GIVEN** the cells `(2,3)`, `(1,2)`, `(1,3)` collected in this order
- **WHEN** the payload is serialised
- **THEN** the bytes are `{"cells":[[1,2],[1,3],[2,3]]}`

#### Scenario: Only one key

- **WHEN** the serialised payload is decoded as a JSON object
- **THEN** its key set is exactly `["cells"]`

#### Scenario: Order of observation does not change the bytes

- **GIVEN** two collectors that observe the same cells in different orders
- **WHEN** both finish
- **THEN** the serialised payloads are byte-identical

#### Scenario: Bounds

- **WHEN** a payload is created from 2 cells or from 2001 cells
- **THEN** creation returns nil

### Requirement: One attempt per walk, no queue, no retry

The app SHALL send each finished walk at most once, after a random delay between 0 and `maxDelaySeconds` (default 120) drawn from a uniform distribution, with a request that carries no authorization, no cookie and no header beyond content type and accept, over an ephemeral session. The app SHALL ignore the response and every failure, SHALL NOT retry, SHALL NOT persist the walk and SHALL NOT use a background session.

#### Scenario: Delay range

- **GIVEN** a seeded random generator
- **WHEN** 10000 delays are drawn from `PathSendPolicy`
- **THEN** all lie in `0...120` and both the lowest and the highest decile of the range are hit

#### Scenario: No retry after failure

- **GIVEN** a stubbed server that answers 500 (or a network error)
- **WHEN** the walk is sent
- **THEN** the stub has received exactly one request (`(Lokal: macOS/Xcode)`)

#### Scenario: Request shape

- **WHEN** the endpoint is built for store id `S` and a payload
- **THEN** method is POST, path is `/mobile/path-analytics/stores/<S>/walks`, the body bytes equal the payload bytes, and the request has no `Authorization` or `Cookie` header (`(Lokal: macOS/Xcode)`)

#### Scenario: Opt-out cancels a pending send

- **GIVEN** a finished walk waiting for its delay
- **WHEN** the person switches the option off
- **THEN** the walk is never sent
