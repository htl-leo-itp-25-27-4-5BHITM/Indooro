# ios-backend-integration delta

## MODIFIED Requirements

### Requirement: Layout requests validate HTTP status
`StoreContext` SHALL treat a store list or layout response as a failure WHEN there is a transport error, the status is outside 200–299, or the body cannot be decoded, and SHALL expose a German reason: „Der Server meldet einen Fehler (HTTP <code>).“, „Die Anfrage hat zu lange gedauert.“, „Die Verbindung zum Server ist nicht verfügbar.“, „Der Marktplan konnte nicht gelesen werden.“ for a layout and „Filialen konnten nicht gelesen werden.“ for the store list.

#### Scenario: Server returns 500
- **GIVEN** `/mobile/stores/{id}/layout/current` returns HTTP 500 and no offline copy of that store exists
- **WHEN** the response is processed
- **THEN** the selection fails with „Der Server meldet einen Fehler (HTTP 500).“
