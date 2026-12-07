## ADDED Requirements

### Requirement: A query parameter that cannot be converted is answered 400 with the error envelope
When a query parameter of a route cannot be converted to the declared type of the parameter (for example `size=abc` or `size=` for an integer), the backend SHALL answer status 400 with the schema `ApiErrorResponse`, `code` `BAD_REQUEST` and a German text, and SHALL NOT run the resource method. The body SHALL NOT contain a Java class name, a stack text or the offending value. A path parameter that cannot be converted SHALL remain a 404, because the URL then names no resource. A `NotFoundException` raised by application code (unknown store, recipe, product) SHALL remain a 404 with its own text. The OpenAPI document SHALL list the `400` response on every operation that has a query parameter of a numeric or uuid type.

#### Scenario: Non-numeric size on the product list
- **GIVEN** the product index is reachable
- **WHEN** a client calls `GET /api/products?size=abc`
- **THEN** the response status is 400, `code` is `BAD_REQUEST`, `title` is `Ungültige Anfrage`, `path` is `/api/products`, and the search service is not called

#### Scenario: Empty size on the product search
- **GIVEN** a search term
- **WHEN** a client calls `GET /api/products/search?q=mehl&size=`
- **THEN** the response status is 400 and `code` is `BAD_REQUEST`; with `size=5` the answer is 200 and with no `size` the default applies

#### Scenario: Malformed store id as query parameter
- **GIVEN** a recipe id
- **WHEN** a client calls `GET /api/mobile/recipes/{recipeId}/product-mapping?storeId=not-a-uuid`
- **THEN** the response status is 400 and `code` is `BAD_REQUEST`

#### Scenario: Malformed path parameter stays 404
- **GIVEN** the route `GET /api/mobile/stores/{storeId}/offers`
- **WHEN** a client calls `GET /api/mobile/stores/not-a-uuid/offers`
- **THEN** the response status is 404 and `code` is `NOT_FOUND`

#### Scenario: Malformed 36-character UUID in the path stays 404
- **GIVEN** the route `GET /api/mobile/stores/{storeId}/offers`
- **WHEN** a client calls `GET /api/mobile/stores/zzzzzzzz-zzzz-zzzz-zzzz-zzzzzzzzzzzz/offers`
- **THEN** the response status is 404 and `code` is `NOT_FOUND` (the framework message names only the first segment, and the classification must still see a path failure)

#### Scenario: Unknown resource stays 404 with its text
- **GIVEN** a well-formed store id that names no store
- **WHEN** the application raises a `NotFoundException("Filiale nicht gefunden.")`
- **THEN** the response status is 404 and `error` is `Filiale nicht gefunden.`

#### Scenario: Problem media type on request
- **GIVEN** a request with a malformed `size`
- **WHEN** the request lists `application/problem+json` in `Accept`
- **THEN** the response `Content-Type` is `application/problem+json` and the members are the same

### Requirement: A JSON body of the wrong shape is answered 400 with the error envelope
When a JSON request body cannot be bound because a value has the wrong type or format (a string for an array, an array for an object, a malformed UUID), the backend SHALL answer status 400 with the schema `ApiErrorResponse`, `code` `BAD_REQUEST` and the German text `Der Anfragetext hat nicht das erwartete Format.` The body SHALL NOT contain the Jackson members `objectName`, `attributeName`, `line`, `column` or `value`, a Java class name, or any part of the request body, in production and in test mode alike. The failure SHALL NOT store request content in the error log.

#### Scenario: Wrong type for the stops of a route order
- **GIVEN** an active store and a valid layout
- **WHEN** a client posts `{"stops":"x"}` to `/api/mobile/stores/{storeId}/route-order`
- **THEN** the response status is 400, `code` is `BAD_REQUEST`, `error` is `Der Anfragetext hat nicht das erwartete Format.`, and the body has no `objectName`, `attributeName` or `Class`

#### Scenario: Array instead of object
- **GIVEN** the same route
- **WHEN** a client posts `[]`
- **THEN** the response status is 400 with the same envelope (not an empty body)

#### Scenario: Malformed UUID in another JSON route
- **GIVEN** the route `POST /api/mobile/upsell/plan`
- **WHEN** a client posts `{"storeId":"not-a-uuid"}`
- **THEN** the response status is 400, `code` is `BAD_REQUEST`, and the body does not contain `not-a-uuid`

#### Scenario: Missing field is still a validation failure
- **GIVEN** the route `POST /api/mobile/stores/{storeId}/route-order`
- **WHEN** a client posts a body without `stops`
- **THEN** the response status is 400 and `code` is `VALIDATION_FAILED`

#### Scenario: Syntax error is unchanged
- **GIVEN** the route `POST /api/mobile/stores/{storeId}/route-order`
- **WHEN** a client posts `{bad`
- **THEN** the response status is 400 and `code` is `BAD_REQUEST`

#### Scenario: No request content in the error log
- **GIVEN** an anonymous client posting `{"stops":"x"}` to the route
- **WHEN** the backend answers
- **THEN** the error-log repository is not called
