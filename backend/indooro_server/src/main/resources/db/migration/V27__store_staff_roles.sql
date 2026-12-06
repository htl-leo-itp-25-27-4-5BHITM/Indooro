-- EP-49 add-store-staff-roles: two store-scoped roles below store-manager (one store, no region).
-- Constraint change only, no data change.
ALTER TABLE user_access_assignments DROP CONSTRAINT ck_user_access_role;
ALTER TABLE user_access_assignments ADD CONSTRAINT ck_user_access_role
    CHECK (role IN ('admin', 'region-manager', 'store-manager', 'store-editor', 'store-viewer'));

ALTER TABLE user_access_assignments DROP CONSTRAINT ck_user_access_scope;
ALTER TABLE user_access_assignments ADD CONSTRAINT ck_user_access_scope CHECK (
    (role = 'admin' AND region_id IS NULL AND store_id IS NULL)
    OR (role = 'region-manager' AND region_id IS NOT NULL AND store_id IS NULL)
    OR (role IN ('store-manager', 'store-editor', 'store-viewer') AND store_id IS NOT NULL)
);
