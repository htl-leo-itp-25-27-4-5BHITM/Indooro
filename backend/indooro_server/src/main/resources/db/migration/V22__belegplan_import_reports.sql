-- Belegplan PDF import (change add-belegplan-pdf-catalog-import): parse report of a catalogue import session that was
-- created from a Belegplan PDF. Additive; removed together with the session. The PDF itself is not stored.
CREATE TABLE belegplan_import_reports (
    session_id UUID PRIMARY KEY REFERENCES catalog_import_sessions(id) ON DELETE CASCADE,
    source_sha256 VARCHAR(64),
    prices_sha256 VARCHAR(64),
    report JSONB NOT NULL,
    created_at TIMESTAMPTZ NOT NULL
);
