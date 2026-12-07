## Context

EP-121 design D3: when the waiter times out, the helper captures screenshot and `app.debugDescription`, evaluates `card.exists` once more and fails with
`Filialkarte <code> nicht rechtzeitig sichtbar: <summary>; nach der Diagnose <vorhanden|weiterhin nicht vorhanden>.` The summary is tested on Linux
(`testSummaryContainsCountAndDurationsAndNoMockHint`), the composition of the full text and the re-check are not. To exercise the re-check, a UI test needs a card that appears
after the waiter gave up but before the re-check. Data path today: `StoreMapPage.onAppear` calls `beaconManager.refreshMobileStores()` (`StoreMapPage.swift:104-107`), which assigns
`mobileStores` in the main-queue completion (`BeaconManager.swift:452-463`); the overview renders `storeCard-<code>` from that array. The mock answers within milliseconds, so the
card is never late on a healthy runner.

## Goals / Non-Goals

Goals: a deterministic late card in one UI test; a hook that cannot change release behaviour; the failure text tested on Linux; CI evidence named.
Non-goals: slowing other requests, a general fault-injection framework, changing the waiter rules, making the default `openStoreLayout` slower.

## Decisions

### D1 Launch argument and where the delay applies

`-uiTestingDelayStoreCard <seconds>` (two launch-argument tokens, like `-UIPreferredContentSizeCategoryName <value>`). In `indooroApp/UITestSupport.swift`:

```swift
static func storeCardDelay(arguments: [String], isDebugBuild: Bool) -> TimeInterval?   // pure
```

Rules: `nil` unless `isDebugBuild`, `arguments` contains `-uiTesting`, the flag is present and the next token parses as a finite number; a value `<= 0` gives `nil`; a value above 60 is
clamped to 60 (a typo cannot hang a run). A missing or malformed value gives `nil`, never a crash. The app reads it once through a DEBUG-only wrapper
`static var storeCardDelay: TimeInterval? { #if DEBUG storeCardDelay(arguments: ProcessInfo.processInfo.arguments, isDebugBuild: true) #else nil #endif }`.
In `BeaconManager.refreshMobileStores()` the success branch assigns `mobileStores` through `DispatchQueue.main.asyncAfter(deadline: .now() + delay)` when the wrapper returns a value, else exactly as today
(inside `#if DEBUG`, so the Release binary has no branch and no call; the pure parser stays in Release as unused code, which is what makes `isDebugBuild: false` testable). `isLoadingMobileStores` is reset immediately as today, so only the card is late, the loading state is not changed.
Alternative rejected: delaying inside `StoreMapPage` (view code, would also delay cached layouts and the `mobileStores.isEmpty` logic at `StoreMapPage.swift:56`); delaying the mock
(`scripts/dev/mock_mobile_api.py`, shared with the other tests, not per test, and the mock is not part of the claim). Alternative rejected: an environment variable (`launchEnvironment`) — the
existing UI-test switches are launch arguments, and the argument form keeps the two toggles in one file.

### D2 How inertness is tested

1. Unit (`MCindooroAppTests/UITestLaunchArgumentTests.swift`, runs in `swift-tests` with the app tests): `["-uiTestingDelayStoreCard","5"]` without `-uiTesting` gives `nil`; with `-uiTesting` gives 5;
   `isDebugBuild: false` gives `nil` even with both arguments (this is the Release rule as a pure function); `"0"`, `"-3"`, `"abc"`, `"nan"`, `"inf"` and a missing value give `nil`; `"600"` gives 60.
2. Compile (job `swift-tests`, step "Release build for iOS devices", already in `ios.yaml`): Release compiles with the DEBUG-only code removed.
3. Source guard (Linux, a `grep` task): every occurrence of `storeCardDelay` in `indooroApp/` outside `UITestSupport.swift` sits between `#if DEBUG` and `#endif`; the string `uiTestingDelayStoreCard` occurs only in `indooroApp/UITestSupport.swift` and the UI test folder.
4. UI (second test): the same launch without the argument opens the store and records no failure (the number of evaluations is not asserted: on a cold simulator the first look may legitimately be early, EP-121).
The first run of the Release build and the unit tests happens on CI; nothing here claims it before that run.

### D3 Making the late re-check deterministic

A single `card.exists` right after the diagnostics is racy (the diagnostics take 1-5 s). The helper gets `lateGrace: TimeInterval = 0` (default keeps the single look of EP-121):
the re-check is `card.exists || (lateGrace > 0 && card.waitForExistence(timeout: lateGrace))`. The test passes `lateGrace: 40`, a delay of 20 s and a policy
`ReadinessPolicy(minimumEvaluations: 1, budget: 2, hardCap: 8)`, so the waiter times out at 2-8 s, long before the card exists (t=20 s), and the re-check waits for it. If one slow evaluation
runs past 20 s the wait would be `ready` and the test would not test anything; the strict `XCTExpectFailure` of D4 then finds no matching issue and the test fails with a clear message instead of passing wrongly. `openStoreLayout` gets `policy: ReadinessPolicy = ReadinessPolicy()` and `lateGrace: TimeInterval = 0`; the call sites keep working.

### D4 Asserting the failure text without failing the suite

`XCTExpectFailure("...", options: ...) { UITestSupport.openStoreLayout(in: app, policy: ..., lateGrace: 40) }` with `issueMatcher` that accepts only an issue whose `compactDescription` contains
`nach der Diagnose vorhanden` and does not contain `weiterhin`. `XCTExpectFailure` is strict by default: if no matching issue is recorded (for example the card was ready in time) the test fails. The
text itself comes from a pure function in `ReadinessWaiter.swift`:

```swift
extension ReadinessOutcome { func storeCardFailureMessage(storeCode: String, policy: ReadinessPolicy, lateCardPresent: Bool) -> String }
```

`openStoreLayout` calls it, so the Linux tests pin both texts (`vorhanden` and `weiterhin nicht vorhanden`, summary included, no `Mock läuft`).

### D5 Time budget

The late test costs about 20-30 s (delay plus the grace wait ends when the card appears), the control test a few seconds. The suite takes 12-16 min today; accepted. Cost: the late test adds about 20-30 s of macOS runner time to every non-draft PR run of `swift-tests` (about 0.5 min per run). The repository is public, so macOS minutes are free today; if it becomes private they are billed at 10 times the Linux rate, so open question 2 is the lever. The test sets
`continueAfterFailure = false` like the others; no retry.

## Error cases

- Argument given twice: the first occurrence counts. Value like `5s`: not a number, `nil`.
- App backgrounded while the delay runs: the block still fires on the main queue; no state outlives the process.
- The mock answers with an error: the failure branch is unchanged, no delay (nothing to show late).

## Risks

- A test hook in app code (small, DEBUG-only). The Release build step and the unit test are the guard; the team may prefer a hook in the test double layer (open question 1).
- A very slow runner makes the 20 s delay shorter than one evaluation; the test then fails loudly (D3) rather than passes wrongly.

## Migration

None. No existing launch argument changes.

## Open questions for the team

1. Is a DEBUG-only delay in `BeaconManager.refreshMobileStores` acceptable, or should it live behind an injectable `AppDependencies` transport wrapper (`AppDependencies.live`, larger change)?
2. Is a 20 s delay plus about 25 s test time acceptable in the PR suite, or should the test run only in the nightly `ios-a11y-audit.yaml` job?
