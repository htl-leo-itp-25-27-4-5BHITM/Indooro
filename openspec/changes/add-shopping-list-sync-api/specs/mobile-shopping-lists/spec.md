## MODIFIED Requirements

### Requirement: Shared backend shopping lists are future scope
The system SHALL NOT treat local mobile shopping lists as shared backend shopping-list persistence unless a future OpenSpec change defines customer identity, synchronization, conflict handling, and privacy boundaries. Since the change `add-shopping-list-sync-api`, the capability `shopping-list-sync` defines these four boundaries for an optional server copy of one list. The local list SHALL remain the default and the source of truth; the app SHALL work without any server list, and no existing endpoint SHALL require a list token or a customer identity.

#### Scenario: Backend sync is requested
- **GIVEN** local shopping-list functionality exists
- **WHEN** a future change requests cross-device or server-backed shopping lists
- **THEN** the proposal must define identity, storage, synchronization, and privacy behavior before implementation

#### Scenario: Server copy is not used
- **GIVEN** a customer never enables a server copy for a list
- **WHEN** the app creates, edits and shops from that list
- **THEN** no request to `/api/mobile/shopping-lists` is made and the list works exactly as before
