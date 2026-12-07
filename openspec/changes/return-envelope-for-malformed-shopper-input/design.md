## Context

Verified 2026-12-07 on `origin/eng/integration` (`dad97c0b`), Quarkus 3.6.0. Mappers live in `backend/indooro_server/src/main/java/at/htl/resource/admin/`: `ApiViolationExceptionMapper` (`ValidationException`, `@Priority(USER)`), `ApiWebApplicationExceptionMapper` (`WebApplicationException`, `USER`), `ApiThrowableExceptionMapper` (`Throwable`, `USER + 1`), all building bodies with `ApiProblems.build`/`response` and `ApiErrorCode`. `ApiErrorCode.BAD_REQUEST` exists. There is no `@ServerExceptionMapper` in the code base.

Why the two defects slip through (measured with a scratch copy of the module, `mvn -o test`, a test that prints the answers; the scratch files stay outside the repository):

- Param conversion: `ParameterHandler` (resteasy-reactive 3.6.0, bytecode read with `javap`) throws `new NotFoundException(Throwable)` for query and path parameters and `new BadRequestException(Throwable)` for header and cookie parameters. Printed from a scratch `ExceptionMapper<NotFoundException>`: cause `NumberFormatException: For input string: "abc"` with `q={size=[abc]}`, `pathParams={}`; cause `NumberFormatException: For input string: ""` for `size=`; cause `IllegalArgumentException: Invalid UUID string: not-a-uuid` with `pathParams={storeId=[not-a-uuid]}`; an unknown route has `cause=null`.
- Body: `ServerJacksonMessageBodyReader.readFrom` wraps `StreamReadException`/`DatabindException` in `WebApplicationException(400)` (hence the envelope for `{bad`) but lets `MismatchedInputException` through; `DefaultMismatchedInputException` answers it. Both bodies (`{"stops":"x"}`, `[]`) were answered by a scratch user mapper once it was registered, so a user mapper wins over the built-in one.

## Goals / Non-goals

- Goals: a failed query-parameter conversion and a Jackson type mismatch of a body are answered with the EP-50 envelope, status 400, existing code `BAD_REQUEST`, German text, no Java type or value; everywhere, not per resource.
- Non-goals: field-level violations, new codes, path parameters, UI or iOS changes.

## Decisions

**D1. Hook into `ApiWebApplicationExceptionMapper` for parameters instead of a new `ExceptionMapper<NotFoundException>`.** A second mapper for `NotFoundException` would take over every 404 of the application and would have to copy the logging and body building of the existing mapper. Alternative rejected: parsing `size` as `String` in `ProductResource` (the queue's first suggestion): fixes two operations only, adds parsing code to each, leaves the other 25 parameters. The hook is a pure helper (`ParameterConversionFailure.isQueryConversion(NotFoundException, UriInfo)`) so it is unit-testable without Quarkus.

**D2. Detection rule.** `exception instanceof NotFoundException`, `getCause()` is a `NumberFormatException` or an `IllegalArgumentException` (`NumberFormatException` is a subtype; `UUID.fromString` throws plain `IllegalArgumentException`), and no non-empty value of `uriInfo.getPathParameters()` "matches" the cause message. The last condition separates query from path: the framework gives the same exception for both (`ParameterHandler` has one branch for PATH, QUERY and MATRIX, verified with `javap`). A path value matches when the message contains it, or when the quoted token of the message (the text between the first and last `"`, empty when there is none) is non-empty and the path value contains the token. The second form is needed because the JDK 21 `UUID.fromString` reports only the failing segment for a 36-character value: `zzzzzzzz-zzzz-zzzz-zzzz-zzzzzzzzzzzz` gives `NumberFormatException: Error at index 0 in: "zzzzzzzz"`, which does not contain the whole value (measured by the reviewer with `java T.java` on 21.0.13; `not-a-uuid` gives `Invalid UUID string: not-a-uuid` and does contain it). With the whole-value rule alone a malformed UUID in a path would be answered 400, which contradicts the 404 pin. Known limits: a query value that is equal to or contains the same text as a path value is classified as a path failure (404 as before, never a wrong 400); an unclassifiable failure stays 404. The unit test builds its causes with the real `UUID.fromString` and `Integer.valueOf`, not with hand-written messages, so a JDK message change is caught. Application code does not throw `NotFoundException` with such a cause (grep `new NotFoundException(` in `backend/indooro_server/src/main`: message only). Alternative considered: all conversion failures 400, including paths. Rejected for this change because `MobileOfferResourceTest.notAUuidIs404` pins 404 and a non-existent id is reasonably a missing resource; listed as open question 1.

**D3. Body mapper is a separate `ExceptionMapper<MismatchedInputException>`.** It covers `InvalidFormatException` (wrong scalar format, for example a UUID) and the empty-path case (`[]`) as subclasses/instances. Priority `Priorities.USER` like the siblings; it replaces `DefaultMismatchedInputException`. Alternative: a `@ServerExceptionMapper` method: not used anywhere in the code base, and the class form matches the three siblings.

**D4. No details in the body, no stack in the log.** The text is constant. The field path is not returned (EP-171: "no field internals"). `ErrorLogService.record` is called with `throwable = null`: for anonymous callers a 4xx is not persisted anyway (`shouldPersist`); for authenticated admin callers the row has status, method, path and the constant text, but no stack text, because a Jackson message can contain a body excerpt and `route-order` and the shopper routes promise not to store bodies. A debug log line may carry the exception class and the first path element names (not values); to keep it simple the implementation logs only `LOG.debugf` with the exception class name.

**D5. Code is `BAD_REQUEST`, not `VALIDATION_FAILED`.** `VALIDATION_FAILED` carries `violations` with field names (Bean Validation, `MobileRouteResourceTest` asserts it for missing fields); a type mismatch is a malformed request, as the syntax error already is (`BAD_REQUEST`).

**D6. Contract: document the 400, bump the version.** The ten operations with a typed query parameter and without `400` get `"400": { $ref: "#/components/responses/BadRequest" }` (`components/responses/BadRequest` exists and `searchProducts` already uses it). One sentence in the error description of `info.description`/the error section: "A query parameter that cannot be converted to its type, or a JSON body whose values do not match the schema, is answered with 400 `BAD_REQUEST`." The change is additive (a response is added, no schema changes), expected non-breaking for oasdiff, but it is a documented-response change, so R6 requires a new `info.version` and the mobile yaml and the generated types change. EP-123 (#521) did the same for an added schema reference.

## Data shapes

400 body, both cases: `status` 400, `error` and `detail` the German text, `method`, `path`, `timestamp`, `type` `about:blank`, `title` `Ungültige Anfrage`, `instance`, `code` `BAD_REQUEST`; no `correlationId` (4xx), no `violations`. Content type `application/problem+json` when the request lists it, else `application/json`. Texts: `Ein Abfrageparameter hat einen ungültigen Wert.` and `Der Anfragetext hat nicht das erwartete Format.`

## Error cases

- Empty body, wrong content type, syntax error: unchanged (existing mappers).
- `ErrorLogService.record` failing: swallowed, answer unchanged (as in the siblings).
- Real not-found with a cause (a future `new NotFoundException(msg, cause)` with an `IllegalArgumentException`): would be misread as 400. Mitigation: the unit test lists the rule; the helper looks only at the cause class, and no such throw exists today.
- `MismatchedInputException` thrown by server-side parsing (not by the body reader) propagates as 400 as before (the built-in mapper answered 400 too); only the body changes.

## Risks

Low. Clients that relied on 404 for a malformed query value get 400 (no known client; the admin UI and iOS send typed values). The classification heuristic for path versus query (D2). Contract edits collide with EP-128 on `info.version`; hence the dependency.

## Migration

None.

## Open questions for the team

1. Should a malformed path parameter (`/api/products/abc`, `/api/mobile/stores/not-a-uuid/offers`) also be 400 instead of 404? This change keeps 404 (D2). Switching is a one-line change in `ParameterConversionFailure` plus two tests, but makes the contract statement "every parameter".
2. Should body mismatches name the field (`VALIDATION_FAILED` with `violations`, like missing fields) so form users see which field? Left out per EP-171; names of DTO fields are public API names, so this is a product choice, not a leak, but the type names stay out either way.
