package at.htl.admin.catalogimport;

/** Classification of one row of an import session against the store's current catalogue. */
public enum ImportAction {
    NEW, CHANGED, UNCHANGED, MISSING, REJECTED
}
