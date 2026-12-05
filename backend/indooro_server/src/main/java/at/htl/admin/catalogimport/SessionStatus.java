package at.htl.admin.catalogimport;

/** Lifecycle of an import session (see design decision 1 of add-catalog-import-sessions). */
public enum SessionStatus {
    OPEN, APPLYING, APPLIED, APPLY_PARTIAL, STALE, ROLLED_BACK, DISCARDED, EXPIRED;

    public boolean isTerminal() {
        return this == APPLIED || this == STALE || this == ROLLED_BACK || this == DISCARDED || this == EXPIRED;
    }
}
