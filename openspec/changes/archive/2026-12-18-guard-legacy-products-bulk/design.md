## Decision

Run the guard once after authorization and request-level validation, before invoking the bulk write service. The legacy count covers the whole index, and each eligible write has a store supplied in the query or item. A request using multiple stores therefore needs one count for the whole batch. The resource uses the same count and exceptions as the admin bulk and import-session endpoints.

When the count is zero, the bulk service resolves each item's store and returns its existing ordered row outcomes. A guard failure stops indexing and the bulk mutation audit.
