## ADDED Requirements

### Requirement: Whole store visible at start
The iOS store map SHALL show the complete store floor between the top bar and the tab bar when the shopper opens the map and no product, route or tour stop is selected.

#### Scenario: Open the map of a store wider than the screen
- **WHEN** the shopper opens the map of a 32 m x 25 m store on a portrait iPhone with no selection
- **THEN** all four edges of the floor are visible and no floor part lies under the top bar or the tab bar

#### Scenario: Return to the whole store
- **WHEN** the shopper has zoomed or panned the map and taps "Ganzen Markt zeigen"
- **THEN** the map shows the complete store floor again

### Requirement: One readable label per zone
The iOS store map SHALL draw one label for each group of connected shelves that share a title, and SHALL NOT draw labels that overlap each other.

#### Scenario: Four neighbouring shelves of one category
- **WHEN** four touching shelves carry the title "Drogerie & Körperpflege"
- **THEN** the map shows the title once, centred on the group

#### Scenario: Labels that would collide
- **WHEN** two zone labels would overlap at the current zoom
- **THEN** the map shows only the label of the larger zone until the shopper zooms in
