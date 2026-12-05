-- Catalogue import sessions (change add-catalog-import-sessions): server-side preview, apply and rollback of a
-- store's product catalogue. Additive: three new tables, nothing existing is altered.
CREATE TABLE catalog_import_sessions (
    id UUID PRIMARY KEY,
    store_id UUID NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
    store_code VARCHAR(50) NOT NULL,
    status VARCHAR(20) NOT NULL,
    source_file_name VARCHAR(255),
    source_sha256 VARCHAR(64),
    rows_sha256 VARCHAR(64) NOT NULL,
    idempotency_key VARCHAR(100),
    layout_version_id UUID,
    base_hash VARCHAR(64) NOT NULL,
    base_product_count INTEGER NOT NULL DEFAULT 0,
    options JSONB,
    summary JSONB,
    apply_request JSONB,
    apply_result JSONB,
    rollback_result JSONB,
    created_by_role VARCHAR(40),
    created_by_label VARCHAR(120),
    created_at TIMESTAMPTZ NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL,
    applied_at TIMESTAMPTZ,
    rolled_back_at TIMESTAMPTZ,
    expires_at TIMESTAMPTZ NOT NULL,
    CONSTRAINT ck_catalog_import_sessions_status CHECK (status IN
        ('OPEN', 'APPLYING', 'APPLIED', 'APPLY_PARTIAL', 'STALE', 'ROLLED_BACK', 'DISCARDED', 'EXPIRED'))
);

-- Same idempotency key twice for one store is one session.
CREATE UNIQUE INDEX uk_catalog_import_sessions_store_key
    ON catalog_import_sessions(store_id, idempotency_key) WHERE idempotency_key IS NOT NULL;
-- At most one session per store writes at a time.
CREATE UNIQUE INDEX uk_catalog_import_sessions_one_applying
    ON catalog_import_sessions(store_id) WHERE status = 'APPLYING';
CREATE INDEX idx_catalog_import_sessions_store_created
    ON catalog_import_sessions(store_id, created_at DESC);

CREATE TABLE catalog_import_rows (
    session_id UUID NOT NULL REFERENCES catalog_import_sessions(id) ON DELETE CASCADE,
    row_no INTEGER NOT NULL,
    source_line INTEGER NOT NULL,
    product_id INTEGER,
    action VARCHAR(12) NOT NULL,
    reason_code VARCHAR(40),
    reason_text VARCHAR(500),
    payload JSONB,
    before JSONB,
    apply_status VARCHAR(10) NOT NULL DEFAULT 'PENDING',
    apply_reason VARCHAR(500),
    post_apply_document_hash VARCHAR(64),
    PRIMARY KEY (session_id, row_no),
    CONSTRAINT ck_catalog_import_rows_action CHECK (action IN ('NEW', 'CHANGED', 'UNCHANGED', 'MISSING', 'REJECTED')),
    CONSTRAINT ck_catalog_import_rows_apply_status CHECK (apply_status IN ('PENDING', 'SAVED', 'FAILED', 'UNKNOWN'))
);
CREATE INDEX idx_catalog_import_rows_action ON catalog_import_rows(session_id, action, row_no);

CREATE TABLE catalog_import_snapshots (
    session_id UUID PRIMARY KEY REFERENCES catalog_import_sessions(id) ON DELETE CASCADE,
    products JSONB NOT NULL,
    created_at TIMESTAMPTZ NOT NULL
);
