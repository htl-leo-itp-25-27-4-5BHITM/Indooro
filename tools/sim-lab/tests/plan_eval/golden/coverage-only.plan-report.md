# Modellprognose, keine Messung

**SIMULATED: model prediction, not a measurement**

Beacon plan evaluation (`indooro-plan-evaluation/1`). Advisory: a model prediction on simulated radio worlds and scripted walkers. It is not a measurement and not a field verification.

**coverage only; no estimator run.** Only geometry, rule coverage and model coverage are reported.

## Inputs

- Layout `mini-layout.json` (SHA-256 `0da14f72518ff900be0f590d75a1c45efe54eea146faa39c29308bd146276455`), grid 26 x 16 m, 362 walkable cells, 9 aisle segments
- Suite `default` (SHA-256 `175bcb8f93fce1e01aa494bdb9c63f431651c53b05dbb4d00684f0177fdd241e`): scenarios coverage-tour, aisle-change, pause; worlds nominal, pessimistic, optimistic, device-low; seeds 1, 2, 3, 4, 5
- Plan `mini-plan-a` from `mini-plan-a.csv` (SHA-256 `bca1e393015c73adf761e3ec48b9b274c8ed842a9c1249482bdde44ac7f4666e`): 8 beacons
- Plan `mini-plan-b` from `mini-plan-b.csv` (SHA-256 `1820805987e25889344213693ffbf4fbfa24c1c618042f16c8032176c346b46a`): 7 beacons

## Coverage

Rule coverage: share of readiness-walkable cells with at least 3 beacons within 8 m (`coverage-rule.json`, profile market). Model coverage: share of walkable cells whose summed audible probability is at least 3, per radio world. The two shares differ because the physics differ; both are shown.

| plan | beacons | per 100 m2 | rule coverage | model: nominal | model: pessimistic | model: optimistic | model: device-low |
|---|---|---|---|---|---|---|---|
| mini-plan-a | 8 | 2.21 | 37.0 % | 100.0 % | 0.0 % | 100.0 % | 0.0 % |
| mini-plan-b | 7 | 1.93 | 28.2 % | 73.2 % | 0.0 % | 100.0 % | 0.0 % |

## Remaining field checks

This report does not replace any of the following:

1. Beacons heard at their planned places and their identities verified by a commissioning walk (add-store-commissioning-walk).
2. Reference RSSI at 1 m and path-loss exponent measured on site per docs/pilot-readiness/hardware/MEASUREMENT_PROTOCOL.md.
3. TX power and advertising interval set per docs/pilot-readiness/hardware/BEACON_STANDARD.md and read back from the beacons.
4. Mounting height and shelf material checked at the listed hot spots.
5. A marker walk through every hot-spot aisle.
6. Power supply and mounting practicalities (cables, batteries, ceiling or shelf fixing) checked.

## Limits

- Two-dimensional model: mount height and ceiling versus shelf mounting are not modelled; the mount column is carried into the report only.
- Shelf loss is an assumption (the UJI fit of about 1 dB per crossed shelf is for library stacks, not for supermarket shelving).
- The radio parameters are literature, external or assumption values (see docs/MODEL.md), swept over ranges but not measured in this store.
- The walkers are scripted, not shoppers; no moving carts, no interference and no crowd beyond the world files.
- CoreLocation `accuracy` and the 1 s aggregation are emulated; Android versus iOS is not distinguished.
- Plans that share beacon ids share random noise streams at different positions; paired intervals account for this only partly.
- The result can reveal weak plans and compare plans under the same assumptions. It cannot promise accuracy.

_Modellprognose, keine Messung. SIMULATED: model prediction, not a measurement._
