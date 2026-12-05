# Open tasks for humans

Maintained by the routine. Tasks tagged `(Lokal: …)`, `(Gerät: …)`, `(Mensch: …)` of merged changes.


## define-spatial-store-model (EP-02, merged into eng/integration, PR #287)

- (Mensch: Team, TD-9) Confirm the spatial model decisions in `spatial/README.md` / `spatial/DIVERGENCES.md`: `poi` no longer blocks; coolers, freezers and checkouts block in web and sim; `entranceSnapMaxMeters` 2.0; `aisleReach` 3; `accessAngle` convention (side = floor(angle/90 + 0.5) mod 4, 0 = top); unknown element types keep blocking.
- (Mensch: owner of `LAYOUT_CONVENTIONS.md`) State origin top left, y down and rotation direction there; reconcile its 5–200 m `gridSize` range with the validator's limit of 1000.
- Archive order: run `openspec archive define-spatial-store-model` only after the team confirmed the decisions above.
