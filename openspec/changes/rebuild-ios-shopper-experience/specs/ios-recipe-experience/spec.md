# ios-recipe-experience delta

## MODIFIED Requirements

### Requirement: Adding a recipe hands off to the shopping tab
WHEN the customer confirms the recipe add sheet, the iOS app SHALL convert selected ingredients through the local shopping-list recipe merge and SHALL dismiss the sheet; IF at least one list item was created or changed THEN the app SHALL re-synchronize the shopping tour when the target list is the active tour list and SHALL select the „Einkauf“ tab. A mapped ingredient whose product has no price or an empty layout code SHALL be treated like an unmapped ingredient.

> **Status 2026-12-12 — PROFILE full ONLY:** the „Rezepte“ tab is created only when `AppEnvironment.allowsExtendedFeatures` is true (`ContentView`); the shipped profile `pilot` has no recipe tab, so this behaviour is not reachable by a user. Tracked: none.

#### Scenario: Recipe added to the active tour list
- **GIVEN** the target list is the active tour list
- **WHEN** the customer confirms the sheet
- **THEN** the tour snapshot includes the new stops and the shopping tab is shown

#### Scenario: Nothing to add
- **GIVEN** free entries are disabled and all selected ingredients are unmapped
- **WHEN** the customer confirms the sheet
- **THEN** the sheet closes, no list changes, and the recipe tab stays selected

#### Scenario: Product without layout code
- **GIVEN** an ingredient maps to a product without layout code and free entries are enabled
- **WHEN** the recipe is added
- **THEN** the ingredient is added as a free entry without product id
