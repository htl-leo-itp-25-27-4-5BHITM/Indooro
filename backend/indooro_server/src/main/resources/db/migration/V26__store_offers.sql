-- Store offers (change add-offers-and-promotion-placements). Additive: a new table, no data change.
-- Offers live next to the product catalogue, not in it, so a catalogue re-import cannot overwrite them.
-- No EXCLUDE constraint for overlapping periods (would need the btree_gist extension); the service checks the
-- overlap in the same transaction under a lock on the store row.
CREATE TABLE store_offers (
    id                    UUID PRIMARY KEY,
    store_id              UUID           NOT NULL REFERENCES stores (id),
    product_id            INTEGER        NOT NULL,
    product_key           VARCHAR(40),
    label                 VARCHAR(80)    NOT NULL,
    offer_price           NUMERIC(10, 2) NOT NULL,
    valid_from            DATE           NOT NULL,
    valid_to              DATE           NOT NULL,
    placement_layout_code VARCHAR(40),
    route_stop            BOOLEAN        NOT NULL DEFAULT FALSE,
    status                VARCHAR(12)    NOT NULL,
    created_at            TIMESTAMPTZ    NOT NULL,
    updated_at            TIMESTAMPTZ    NOT NULL,
    CONSTRAINT ck_store_offers_price CHECK (offer_price > 0),
    CONSTRAINT ck_store_offers_period CHECK (valid_to >= valid_from),
    CONSTRAINT ck_store_offers_status CHECK (status IN ('ACTIVE', 'WITHDRAWN'))
);

CREATE INDEX idx_store_offers_store_valid_to ON store_offers (store_id, valid_to);
CREATE INDEX idx_store_offers_store_product ON store_offers (store_id, product_id);
