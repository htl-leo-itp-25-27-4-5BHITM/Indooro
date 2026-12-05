## Context

Verified state (worktree base `eng/integration`, Flyway latest `V20`):

| Store | Where | Personal data | Retention today |
|---|---|---|---|
| `error_logs` | `V2`, `ErrorLogEntity` | path, message (may contain ids), stack trace; no user id | `ErrorLogRetentionJob`: 30 days, 50 000 rows |
| `upsell_suggestion_cache` | `V11` | none (product ids, response JSON) | `DataRetentionJob`: expired + 1 day |
| `upsell_events` | `V11`, `UpsellSuggestionService` ~l.616 | `session_hash` = unsalted SHA-256 of a client `sessionId`; `metadata_json` <= 4 000 chars (`UpsellDtos`) | 180 days |
| `upsell_dismissals` | `V11` | `session_hash` | 30 days after `suppressed_until` |
| `layout_versions` | `V1` | `created_by_label` (user name) | legacy OpenSearch-era versions pruned to 50 (`LayoutService.pruneLegacyVersions`); table rows none (history is EP-20) |
| `audit_logs` | `V1`, `V16` | `actor_label`, `actor_subject`, `before_json`/`after_json` (USER_ACCESS: e-mail) | none |
| `user_access_assignments` | `V4` | `username`, `email`, `keycloak_subject` | none; deactivate only sets `DISABLED` |
| iOS recordings | `NavigationRecorder.swift`, `documentDirectory` | session data, stop titles, shop name, hardware model | none on device; `scripts/field/anonymize_recording.py` before sharing |
| Lab storage | browser, `tools/beacon-lab/README.md` | recordings imported by the team | browser settings |

`TSD.md` NFR-07 (`docs/specs/TSD.md`, table row "Datenschutz") says: no customer id, no positions in the backend, upsell `sessionId = null`. The inventory records this as a documented fact and the coverage test keeps it honest for tables; it is not a legal statement.

Step-level facts that matter for the design: `DataRetentionService.executeDelete` is HQL bulk delete with `cutoff = now - days`; `AuditableEntity.@PreUpdate` does not run for HQL bulk updates, so `updated_at` stays as it was after anonymisation. `UserAccessAssignment` uniqueness is only on `keycloak_subject` for `ACTIVE` rows (`uk_user_access_active_subject`), so `anon-<id>` values cannot collide.

## Goals / Non-Goals

Goals: (1) a wrong value cannot silently delete a whole table; (2) the effective policy and the last run are visible to an admin; (3) the two stores of staff personal data get an opt-in, non-destructive anonymisation; (4) one document lists all stores and a test keeps it complete; (5) legal wording is left to the team and clearly marked.

Non-goals: see proposal "NOT in this change". No runtime-editable periods, no new table, no admin UI page, no change of defaults.

## Decisions

**D1 Registry in code, values from existing properties.** `RetentionPolicy` is an `@ApplicationScoped` bean that reads the same `@ConfigProperty` names as today and exposes `List<RetentionStep>` (`id`, `label` German, `target`, `kind`, `value`, `property`, `enabled`). Alternative: a `@ConfigMapping` interface that replaces the property names: rejected, it would force deployment changes (`DataRetentionJob` and `ErrorLogRetentionJob` keep their fields; they read through the registry only for validation and reporting, so existing unit tests with plain field injection stay valid). The registry has a package-private constructor taking plain ints for tests.

**D2 Validation at start, fail fast.** `RetentionStartupValidator` observes `StartupEvent` and calls `RetentionPolicy.validate()`, which throws `IllegalStateException("Ungueltiger Wert fuer <property>: <value> (erlaubt: >= <min>)")`. Alternative: clamp to a minimum with a warning: rejected, a silently different period is a worse surprise than a failed start, and the defaults are valid. Risk: an environment that sets `0` today fails to start; this is the intended protection (such a value deletes everything). The risk is listed under Migration.

**D3 Run log in memory.** `RetentionRunLog` is a `ConcurrentHashMap<String, RunResult>` with `record(stepId, Instant, long changed, boolean ok)`. Alternative: a table `retention_runs`: rejected for this size (migration, own retention for the log). Consequence: after a restart the endpoint shows `lastRun: null` until 03:15; stated in the response description. Multi-instance deployments show the instance that served the request; the pilot scales the backend deployment to one replica (`docs/pilot-readiness/operations/BACKUP_RESTORE.md`; verify in task 0.4).

**D4 Job wiring.** `DataRetentionJob.runStep(name, step)` becomes `runStep(id, step)` and writes into the run log in both success and failure. `ErrorLogRetentionJob.purge` records `error-logs` with `RetentionResult` (expired + overflow). `ErrorLogService.RetentionResult(expiredDeleted, overflowDeleted)` gives the count. The cron times do not change. New steps are appended to `DataRetentionJob.purge` after the four existing ones, each isolated.

**D5 Anonymisation steps as HQL bulk updates in `DataRetentionService`.** Same pattern as the deletes (cutoff parameter, returns row count). Audit actors:
`update AuditLogEntity a set a.actorLabel = :marker, a.actorSubject = null where a.createdAt < :cutoff and (a.actorRole is null or a.actorRole <> 'SYSTEM') and (a.actorSubject is not null or a.actorLabel is null or a.actorLabel <> :marker)`; then a second statement for `entityType = 'USER_ACCESS'` that nulls `beforeJson`, `afterJson` and sets `summary = action` where `(a.beforeJson is not null or a.afterJson is not null or a.summary <> a.action)`. The step reports the sum of both statement counts (documented as "changed rows, summed over statements"). Alternative: delete old audit rows: rejected, EP-48 makes the log append-only and the team has not decided (TD-15). Alternative: hash the label: rejected, a hash of a user name is reversible by guessing and keeps linkability.
Disabled access: `update UserAccessAssignmentEntity u set u.username = :marker, u.email = null, u.keycloakSubject = concat('anon-', cast(u.id as string)) where u.status = :disabled and u.updatedAt < :cutoff and u.keycloakSubject not like 'anon-%'` (`:disabled` is bound to `UserAccessStatus.DISABLED`, because `status` is a `@Enumerated(STRING)` field and a string literal is rejected by Hibernate 6; verify `cast` of UUID in task 2.2; if Hibernate 6 rejects the form, use a native query with `'anon-' || id::text`, tagged as PostgreSQL-only and covered by a PostgreSQL test like `UnderlayPostgresIT`). `updated_at` is not bumped by HQL bulk update, so the cutoff is not reset.
The audit rows of an anonymised assignment are handled by the audit step, using its own period. Both periods are independent on purpose; the inventory states the order the team should choose (audit period >= access period would leave audit rows naming a subject that no longer exists in the table, which is harmless).

**D6 Endpoint.** `RetentionResource` at `/api/admin/retention`, `@RolesAllowed("admin")`, new tag `admin-retention`. `operationId` `getRetentionPolicy`. Response `RetentionDtos.RetentionResponse(List<RetentionStepDto> steps)`, `RetentionStepDto(id, label, target, kind, value, property, enabled, lastRun)`, `LastRunDto(at, changed, result)`. The existing `ResourceAnnotationCoverageTest` requires a security annotation on every resource method; the openapi parity (`npm run contract:parity`) requires the contract entry.

**D7 Inventory document and test.** `docs/privacy/DATA_INVENTORY.md`: a Markdown table per store group with fixed header columns (German): `Speicher | Ort | Felder | Personenbezug | Quelle | Aufbewahrung | Löschweg | Zuständig | Rechtsgrundlage | Rechtstext`. The last two contain `TEAM-ENTSCHEIDUNG`. `DataInventoryCoverageTest` (plain JUnit, no Quarkus) resolves the repository root as the first parent of the working directory that contains `openspec/` (so `mvn` from `backend/indooro_server` works), scans `db/migration/*.sql` with the regex `(?i)create\s+table\s+(?:if\s+not\s+exists\s+)?([a-z_][a-z0-9_]*)`, and asserts each name occurs in the document as a backticked word. It builds `RetentionPolicy` with defaults and asserts each `property` occurs. It also asserts `TEAM-ENTSCHEIDUNG` count >= number of table entries and that the text does not contain the words `DSGVO-konform`, `rechtskonform`, `datenschutzkonform`.
Alternative: a Python checker in `scripts/docs` (lane `docs`): rejected, the registry lives in Java.
Directory choice `docs/privacy/` is new; `docs/**` outside `routine/` belongs to lane `docs`, but only one new file is added, no existing file is edited except one link line in `docs/pilot-readiness/operations/README.md`. If a `docs`-lane change is in progress, the doc tasks (group 5) wait, the code groups do not.

## Data shapes

Config (all under existing prefix): `indooro.retention.audit-actor-days=0`, `indooro.retention.disabled-access-days=0` (new); the six existing keys unchanged. Marker constant `RetentionPolicy.ANONYMISED = "anonymisiert"`.

Response example:
`{"steps":[{"id":"upsell-events","label":"Upsell-Ereignisse","target":"upsell_events","kind":"DAYS","value":180,"property":"indooro.retention.upsell-events-days","enabled":true,"lastRun":{"at":"2026-12-06T02:15:00Z","changed":12,"result":"OK"}}]}`

## Error cases

- Invalid value: start fails (D2).
- A step throws: `FAILED` recorded, WARN log as today, next steps run.
- Anonymisation HQL rejected by the database: the step is `FAILED`; no partial change within one statement (one transaction per statement, `@Transactional` on the service method).
- Inventory file missing: `DataInventoryCoverageTest` fails with a message naming the expected path.

## Risks

- Anonymising `USER_ACCESS` audit JSON removes the before/after state needed to understand an old permission change. Mitigation: off by default; the team chooses the period (TD-15).
- EP-48 may make `audit_logs` append-only (trigger or revoked UPDATE). Then the audit step must move to a purge path agreed there. The step is isolated behind one service method so it can be removed or replaced.
- In-memory run log is empty after restart; an admin may read "never ran". The response labels this.
- The inventory can drift for non-table stores (device files, lab). Only tables and registry steps are machine-checked; other rows are reviewed by humans (task 5.4, `(Mensch: Team)`).
- `session_hash` is an unsalted SHA-256; a low-entropy session id can be recovered by guessing. Not changed here (it would alter the `upsell_dismissals` lookup semantics); recorded in the inventory and in the open questions.

## Migration

No schema change. New properties default to off. Rollout: deploy, admin opens `GET /api/admin/retention`, checks the seven steps. Before deploying, verify that no environment sets a retention property to a value below 1 (`grep -rn "indooro.retention\|indooro.error-logs" docs/pilot-readiness deploy* k8s* 2>/dev/null` and the environment configuration, `(Mensch: Team)`). Enabling the opt-in steps is a later configuration change after TD-15.

## Open questions for the team (named, not decided)

1. TD-15 Legal: legal basis, privacy notice text, retention justification per store, data-subject procedure (access, erasure), controller and contact. Fills the two `TEAM-ENTSCHEIDUNG` columns. Counsel, not engineering.
2. Retention period for `audit_logs` actors and for disabled access assignments (values for the two opt-in steps), and whether audit rows may be anonymised at all given EP-48's append-only goal.
3. Should `session_hash` be salted or dropped (changes dismissal lookup)?
4. Is a retention period for device recordings (iOS `documentDirectory`) and for shared field recordings wanted, and who deletes them? An app change would be `(Lokal: macOS/Xcode)`.
5. Should the retention view get an admin-ui page (separate idea, `admin-ui` lane)?
