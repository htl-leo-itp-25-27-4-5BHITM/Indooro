## ADDED Requirements

### Requirement: iOS shows an explicit no-route state for unreachable shelves
When a store layout is applied, the iOS app SHALL compute the shelves that cannot be reached from the entrance with `IndoorGraph.unreachableShelves` in all build configurations (not only DEBUG). When a product target resolves to such a shelf, or no route can be built to its access cell, the app SHALL clear the route line, SHALL show the German text "Kein Weg zu diesem Regal" on the target or stop card, and SHALL still show the shelf label and product location text. The app SHALL NOT draw a partial or straight-line route, and SHALL NOT upload the unreachable shelf list.

#### Scenario: Target on an unreachable shelf
- **GIVEN** a store layout in which shelf `110/1` is enclosed and a product with layoutCode `110/1/1/1`
- **WHEN** the customer selects the product as target
- **THEN** no route line is drawn, the card shows "Kein Weg zu diesem Regal" and the shelf label

#### Scenario: Release build
- **GIVEN** a Release build of the app
- **WHEN** the same layout is applied
- **THEN** the unreachable shelf is detected as in a Debug build

#### Scenario: Reachable shelf
- **WHEN** the customer selects a product on a reachable shelf
- **THEN** the route is drawn as before and no no-route text appears
