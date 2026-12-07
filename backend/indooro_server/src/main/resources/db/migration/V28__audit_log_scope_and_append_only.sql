-- Change add-admin-audit-log: every audit row that belongs to a store or region says so, and the table becomes
-- append-only. Order matters: columns, backfill (UPDATE) and only then the trigger that forbids UPDATE.
--
-- Settings read by the guard trigger (set per transaction with SET LOCAL, never by default):
--   indooro.audit_purge = 'on'      allows DELETE (reserved for an explicit retention job).
--   indooro.audit_anonymise = 'on'  allows an UPDATE that changes only actor_label, actor_subject, summary,
--                                   before_json, after_json (used by the opt-in retention step audit-actors).
-- A table owner or superuser can still drop the trigger: this guards against mistakes, not against a DBA.

ALTER TABLE audit_logs ADD COLUMN store_id UUID;
ALTER TABLE audit_logs ADD COLUMN region_id UUID;

UPDATE audit_logs a SET store_id = s.id
  FROM stores s WHERE a.entity_type = 'STORE' AND s.id::text = a.entity_id::text;

UPDATE audit_logs a SET region_id = r.id
  FROM regions r WHERE a.entity_type = 'REGION' AND r.id::text = a.entity_id::text;

UPDATE audit_logs a SET store_id = s.id
  FROM layout_versions lv JOIN stores s ON s.id = lv.store_id
  WHERE a.entity_type = 'LAYOUT' AND lv.id::text = a.entity_id::text;

UPDATE audit_logs a SET store_id = s.id
  FROM stores s WHERE a.entity_type IN ('LAYOUT_UNDERLAY', 'PRODUCT_CATALOG') AND s.id::text = a.entity_id::text;

UPDATE audit_logs a SET store_id = s.id
  FROM stores s WHERE a.entity_type = 'BEACON' AND a.action = 'ASSIGN'
  AND s.id::text = a.after_json ->> 'storeId';

UPDATE audit_logs a SET store_id = s.id
  FROM stores s WHERE a.entity_type = 'BEACON' AND a.action = 'RELEASE'
  AND s.id::text = a.before_json ->> 'storeId';

UPDATE audit_logs a SET region_id = s.region_id
  FROM stores s WHERE a.store_id = s.id AND a.region_id IS NULL;

CREATE INDEX idx_audit_logs_store ON audit_logs (store_id, created_at DESC, id DESC) WHERE store_id IS NOT NULL;
CREATE INDEX idx_audit_logs_region ON audit_logs (region_id, created_at DESC, id DESC) WHERE region_id IS NOT NULL;

CREATE FUNCTION audit_logs_guard() RETURNS trigger AS $$
BEGIN
  IF TG_OP = 'UPDATE' THEN
    IF coalesce(current_setting('indooro.audit_anonymise', true), '') = 'on'
       AND NEW.id = OLD.id
       AND NEW.entity_type = OLD.entity_type
       AND NEW.entity_id = OLD.entity_id
       AND NEW.action = OLD.action
       AND NEW.actor_role IS NOT DISTINCT FROM OLD.actor_role
       AND NEW.store_id IS NOT DISTINCT FROM OLD.store_id
       AND NEW.region_id IS NOT DISTINCT FROM OLD.region_id
       AND NEW.created_at = OLD.created_at THEN
      RETURN NEW;
    END IF;
    RAISE EXCEPTION 'audit_logs is append-only';
  END IF;
  IF TG_OP = 'DELETE' THEN
    IF coalesce(current_setting('indooro.audit_purge', true), '') <> 'on' THEN
      RAISE EXCEPTION 'audit_logs is append-only';
    END IF;
    RETURN OLD;
  END IF;
  RETURN NULL;
END
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_audit_logs_guard BEFORE UPDATE OR DELETE ON audit_logs
  FOR EACH ROW EXECUTE FUNCTION audit_logs_guard();
