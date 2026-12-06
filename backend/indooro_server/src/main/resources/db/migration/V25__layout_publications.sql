-- Append-only publication history of store layouts (change add-layout-publish-workflow).
-- Additive: no change to layout_versions, no backfill (history starts at deployment).
-- previous_layout_id is a plain UUID without foreign key so the history stays readable on its own.
CREATE TABLE layout_publications (
    id UUID PRIMARY KEY,
    store_id UUID NOT NULL REFERENCES stores(id),
    layout_id UUID NOT NULL REFERENCES layout_versions(id),
    version_no INTEGER NOT NULL,
    previous_layout_id UUID,
    previous_version_no INTEGER,
    kind VARCHAR(20) NOT NULL,
    note TEXT,
    published_by_role VARCHAR(40),
    published_by_label VARCHAR(120),
    published_at TIMESTAMPTZ NOT NULL,
    created_at TIMESTAMPTZ NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL,
    CONSTRAINT ck_layout_publications_kind CHECK (kind IN ('PUBLISH', 'ROLLBACK'))
);

CREATE INDEX idx_layout_publications_store_published ON layout_publications(store_id, published_at DESC);
