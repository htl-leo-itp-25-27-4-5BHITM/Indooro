# Engineering Program: implementation roadmap

Window: until Thursday 2026-12-10 14:00. Scope per change: `CHANGE-BACKLOG.md`. Machine-readable: `backlog.yaml`.
Rules for cloud sessions: `CLOUD-IMPLEMENTATION-GUIDE.md`.

## Dependency graph

Solid arrow: must be merged first. Dotted arrow: better after, not required.

```mermaid
flowchart LR
  subgraph F[Foundation]
    EP01[EP-01 port-navigation-core-to-linux]
    EP02[EP-02 define-spatial-store-model]
    EP03[EP-03 extend-recording-format-provenance]
  end
  subgraph A[Program A: positioning]
    EP05[EP-05 add-positioning-strategy-interface]
    EP04[EP-04 fix-positioning-pipeline-defects]
    EP06[EP-06 add-grid-bayes-position-estimator]
    EP07[EP-07 use-aisle-confidence-in-navigation]
  end
  subgraph B[Program B: simulation lab]
    EP08[EP-08 add-simulation-lab-core]
    EP10[EP-10 import-external-ble-datasets]
    EP09[EP-09 add-positioning-benchmark-harness]
    EP11[EP-11 extend-positioning-lab-for-benchmarks]
  end
  subgraph C[Program C: digitalisation]
    EP12[EP-12 add-layout-reachability-validation]
    EP13[EP-13 add-floorplan-vector-import]
    EP14[EP-14 unify-beacon-registry-identity]
    EP15[EP-15 add-catalog-import-sessions]
    EP16[EP-16 add-staged-store-readiness]
  end
  subgraph I[Integration]
    EP17[EP-17 evaluate-beacon-plans-by-simulation]
    EP18[EP-18 add-store-commissioning-walk]
  end
  EP01 --> EP05 --> EP04
  EP02 --> EP04
  EP01 --> EP06
  EP02 --> EP06
  EP05 --> EP06
  EP05 --> EP07
  EP06 -.-> EP07
  EP04 -.-> EP07
  EP02 --> EP08
  EP03 --> EP08
  EP03 --> EP10
  EP05 -.-> EP10
  EP01 --> EP09
  EP03 --> EP09
  EP05 --> EP09
  EP08 --> EP09
  EP09 -.-> EP06
  EP03 --> EP11
  EP09 --> EP11
  EP02 --> EP12 --> EP16
  EP02 -.-> EP13
  EP14 -.-> EP16
  EP08 --> EP17
  EP09 --> EP17
  EP16 -.-> EP17
  EP06 --> EP18
  EP08 --> EP18
  EP10 --> EP18
  EP16 -.-> EP18
```

## Classes

| Class | Changes |
|---|---|
| Foundation (everything waits for these) | EP-01, EP-02, EP-03 |
| Independent (start at once) | EP-13, EP-15; EP-14 after team decision TD-1 |
| Dependent | EP-04, EP-05, EP-06, EP-08, EP-09, EP-10, EP-12, EP-16 |
| Integration | EP-07, EP-11, EP-17, EP-18 |
| Validation only with hardware or macOS | device tasks inside EP-04, EP-06, EP-07, EP-18; all tasks tagged `(Gerät: …)` and `(Lokal: macOS/Xcode)` |

## Lanes (who may write where)

Two sessions never write the same lane at the same time. Lanes and paths: `backlog.yaml` → `lanes`.

| Lane | Order inside the lane |
|---|---|
| swift | EP-01 → EP-05 → EP-04 → EP-06 → EP-07 |
| spatial | EP-02 (others only add runners) |
| recording | EP-03 |
| simlab | EP-08 → EP-09 → EP-17 → EP-18 (tool part) |
| datasets | EP-10 |
| beaconlab | EP-11 (EP-03 touches the importer first) |
| readiness (backend + checklist) | EP-12 → EP-16 |
| editor (admin-ui) | EP-13; EP-12 overlay after EP-13 or coordinated |
| beacons (backend) | EP-14 |
| catalog (backend + admin-ui) | EP-15 |

The Swift lane is the critical path: five changes in sequence. It decides how much of Program A lands in the
window. Everything in it needs a macOS CI run before merge.

## Waves

| Wave | Parallel sessions | Changes | Gate to next wave |
|---|---|---|---|
| 1 | 5 | EP-01, EP-02, EP-03, EP-13, EP-15 | EP-01, EP-02, EP-03 merged; macOS CI green |
| 2 | 5 | EP-05, EP-08, EP-10, EP-12, (EP-14 if TD-1 decided) | EP-05 and EP-08 merged |
| 3 | 4–5 | EP-04, EP-09, EP-16 (if TD-2 decided), then EP-06 | first benchmark baseline committed |
| 4 | 3–4 | EP-07, EP-11, EP-17, EP-18 (tool part) | |

Recommended: **4 implementation sessions in parallel plus 1 review/integration session**. More than five brings
little: the Swift lane is sequential, and every merge needs CI time and a review.

Realistic for the window until 2026-12-10 14:00: waves 1 and 2 complete, wave 3 started (EP-09 baseline, EP-04).
EP-06 and wave 4 are stretch goals. Order of value if time runs short: EP-01, EP-03, EP-02, EP-05, EP-08, EP-09,
EP-12, EP-15, EP-06.

## First cloud sessions

| Session | Change | Why first |
|---|---|---|
| S1 | `port-navigation-core-to-linux` | unlocks all Swift work and the benchmark in the cloud |
| S2 | `define-spatial-store-model` | shared by positioning, simulation and readiness |
| S3 | `extend-recording-format-provenance` | every data producer and consumer needs the format |
| S4 | `add-catalog-import-sessions` | independent backend value, no shared files |
| S5 | `add-floorplan-vector-import` | independent admin-ui value |

S1 and S3 touch files that open PR #226 also touches. Before starting them: check whether #226 is merged
(`gh pr view 226 --json state`). If it is open, base on `main` anyway and expect a rebase; do not edit the files
listed in the change's "shared files" section beyond what the tasks name.

## Merge policy

- One PR per change, branch `eng/<change-id>`, target `eng/integration`. Nothing is pushed or merged to `main`
  automatically. The autonomous routine (`CLOUD-ROUTINE.md`) may merge a verified and reviewed change into
  `eng/integration`. A human (Erik) brings `eng/integration` to `main` through the standing draft PR, after
  macOS CI and the local checks. Merge order follows the lane order.
- Required before merge: tasks of the change that are possible in the cloud are ticked; `openspec validate --all
  --strict` passes; the component test commands pass in CI; macOS CI green when Swift changed; independent review
  done (`pr-review` or a second session) and findings answered.
- Tasks tagged `(Lokal: …)`, `(Gerät: …)`, `(Mensch: …)` stay open after merge. The change is archived only when
  they are done.

## Needs macOS, iOS device or beacons

| What | Changes | Who |
|---|---|---|
| Xcode build, simulator UI tests, SwiftUI checks | EP-01, EP-04, EP-05, EP-06, EP-07, EP-12 (iOS part) | macOS CI + Erik |
| CPU and memory of `gridBayes` on a real iPhone | EP-06 | Person A / Erik |
| Positioning on device with beacons, aisle behaviour | EP-04, EP-06, EP-07 | field team |
| Real commissioning walk, first `measured` recordings | EP-18, `establish-pilot-field-measurement` | field team |
| Beacon configuration read-out (TX power, interval) | TD-5, EP-14 data | Person C |
| Real floor plan file from a store | EP-13 acceptance | team |
