## 1. Guard the deprecated bulk endpoint

- [x] Reuse the index-wide guard for both query-scoped and item-scoped requests.
- [x] Verify conflict, count failure and successful multi-store requests in backend tests.
- [x] Update backend documentation and the store-scoping status note, then regenerate the spec status page.
