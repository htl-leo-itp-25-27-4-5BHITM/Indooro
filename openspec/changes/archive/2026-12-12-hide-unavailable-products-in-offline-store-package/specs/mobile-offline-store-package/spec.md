## ADDED Requirements

### Requirement: Catalogue part shows relocated products at their current place
The `catalogue` part SHALL be built from the shopper view of each product document (`ProductAvailability.shopperView`, the rule of the public product reads): a product with availability `RELOCATED` and a non-blank `relocatedLayoutCode` SHALL carry that code as `layoutCode`; a `RELOCATED` product without target SHALL carry its home `layoutCode`; products without availability data SHALL be serialised exactly as before, so their entries, the part version and the `packageVersion` do not change. Applying the view SHALL NOT add or remove entries or change their order, `count` or `truncated`. The part SHALL NOT contain `availabilityReason`, `relocatedLayoutCode` or `availabilityUpdatedAt`. How `UNAVAILABLE` products are shipped (keep, drop, optional `availability` property) is not specified here; it is decided by TD-26 and a follow-up change.

#### Scenario: Relocated product
- **GIVEN** a store product with `layoutCode` `330/2/1/1`, availability `RELOCATED` and `relocatedLayoutCode` `330/5/2/1`
- **WHEN** the `catalogue` part is built
- **THEN** its entry has `layoutCode` `330/5/2/1` and the same `id`, `name` and `price`

#### Scenario: Relocated product without target
- **GIVEN** a product with availability `RELOCATED` and no `relocatedLayoutCode`
- **WHEN** the `catalogue` part is built
- **THEN** its entry has the home `layoutCode`

#### Scenario: Product without availability data keeps its bytes
- **GIVEN** a store whose products have no availability fields
- **WHEN** the `catalogue` part is built before and after this change
- **THEN** the bytes, the part version and the `packageVersion` are identical

#### Scenario: Relocation changes the part version
- **GIVEN** a cached package of a store and a product that is then marked `RELOCATED` with a target
- **WHEN** the catalogue part is built again after the cache time to live
- **THEN** the catalogue part version and the `packageVersion` differ from before, while the layout and beacons part versions are unchanged

#### Scenario: Relocation does not add or remove entries
- **GIVEN** a store with three products, one `RELOCATED` with target, one `RELOCATED` without target, one available
- **WHEN** the `catalogue` part is built
- **THEN** it has three entries sorted by id and the manifest `count` is 3
