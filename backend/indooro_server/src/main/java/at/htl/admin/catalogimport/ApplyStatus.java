package at.htl.admin.catalogimport;

/** Per-row write state during apply. UNKNOWN means a transport failure left the outcome unverified. */
public enum ApplyStatus {
    PENDING, SAVED, FAILED, UNKNOWN
}
