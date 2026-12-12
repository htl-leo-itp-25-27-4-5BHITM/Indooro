## ADDED Requirements

### Requirement: Abandoned and rejected parses are visible to the operator
When the caller of a PDF parse stops waiting while the parse body is still running (time budget plus grace exceeded, or the waiting thread interrupted), the backend SHALL count the parse as abandoned, SHALL write one WARN log line, and SHALL keep it counted as running until the parse body returns, when it SHALL write one INFO log line. When the parse pool refuses a parse because it is saturated, the backend SHALL count the rejection and SHALL write one WARN log line when the pool turns saturated (not one per rejected request). The backend SHALL publish three meters without tags: counter `indooro.pdf.parse.abandoned`, counter `indooro.pdf.parse.rejected`, gauge `indooro.pdf.parse.abandoned.running`. A parse that was still queued when the caller stopped waiting SHALL NOT count as abandoned. Log lines and meters MUST NOT contain file names, user names or PDF content. The HTTP answers (`422 PDF_TOO_COMPLEX`) and all limits MUST stay unchanged.

#### Scenario: Timed-out parse that ignores the interrupt is counted until it ends
- **GIVEN** a parse service with one pool thread and a body that ignores interrupts until a latch is released
- **WHEN** the caller times out
- **THEN** `PdfBudgetExceededException` with reason `TIME` is thrown, `indooro.pdf.parse.abandoned` is 1 and `indooro.pdf.parse.abandoned.running` is 1
- **AND** after the latch is released and the body returns, the gauge is 0, the counter stays 1, and an INFO line for the end was logged

#### Scenario: Saturated pool counts a rejection and logs once per episode
- **GIVEN** the pool of the previous scenario is still occupied by the abandoned body
- **WHEN** three more parses are submitted
- **THEN** each throws `PdfBudgetExceededException` with reason `BUSY`, `indooro.pdf.parse.rejected` is 3, and exactly one WARN "pool saturated" line was logged
- **AND** after a parse was accepted again, the next saturation writes a new line

#### Scenario: Parse that finishes in time changes nothing
- **GIVEN** a body that returns before the budget
- **WHEN** it is run with `runBounded`
- **THEN** the result is returned, and both counters and the gauge are 0

#### Scenario: Queued parse that times out is not abandoned
- **GIVEN** one pool thread occupied by another body and a queue of one
- **WHEN** a second body waits in the queue and its caller times out
- **THEN** the second body never runs, `indooro.pdf.parse.abandoned` does not count it, and the gauge counts only the first body

#### Scenario: Service without a meter registry still works
- **GIVEN** a `PdfImportService` created with `new` and no registry
- **WHEN** a body is abandoned and ends
- **THEN** no exception is thrown and the log lines are written
