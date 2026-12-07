## MODIFIED Requirements

### Requirement: PDF import is a planned catalog ingestion capability
The system SHALL treat supermarket PDF catalog import as a staged capability. Current code may convert supported text-layer PDFs to JSON-like product data through utility endpoints, but fully automated production ingestion into the active catalog remains planned unless a future change verifies validation, review, persistence, rollback, and audit behavior. Documentation of the current runtime SHALL NOT describe PDF import as fully automated production catalog ingestion until an implementation change has added and verified it. A change that implements production catalog import from PDFs without operator review SHALL refine the unanswered parser, review, validation, persistence, rollback and audit details in its proposal before coding. Both sentences are documentation and proposal rules, checked in review.

#### Scenario: Current PDF conversion is used
- **GIVEN** a supported text-layer PDF is uploaded to the current conversion utility
- **WHEN** the backend parses the PDF successfully
- **THEN** it can return extracted product-like JSON data without claiming the active catalog was updated
