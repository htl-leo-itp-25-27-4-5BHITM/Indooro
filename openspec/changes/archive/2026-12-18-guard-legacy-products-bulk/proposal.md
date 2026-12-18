## Why

The deprecated product bulk endpoint can write store-scoped documents alongside legacy documents without a store code. Both documents can represent the same product.

## What Changes

- Apply the existing migration guard to the entire deprecated bulk request before any write, even when stores are supplied only in the items.

## Capabilities

### Modified Capabilities

- `product-catalog-search` requires the deprecated bulk endpoint to enforce the migration guard.

## Impact

- `POST /api/products/bulk` can return HTTP 409 with the existing migration message, or HTTP 500 if the legacy count fails.
