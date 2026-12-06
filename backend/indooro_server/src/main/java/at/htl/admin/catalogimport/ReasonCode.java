package at.htl.admin.catalogimport;

/** Machine-readable reasons why a row is REJECTED. The German text is built where the reason is raised. */
public enum ReasonCode {
    ID_INVALID,
    ID_DUPLICATE_IN_FILE,
    ID_AMBIGUOUS,
    NAME_EMPTY,
    NAME_TOO_LONG,
    PRICE_MISSING,
    PRICE_INVALID,
    LAYOUT_CODE_FORMAT,
    FACH_OUT_OF_RANGE,
    REIHE_OUT_OF_RANGE,
    SHELF_NOT_FOUND,
    SHELF_LABEL_MISMATCH,
    KEY_INVALID,
    KEY_CHECKDIGIT,
    KEY_TOO_LONG,
    KEY_ID_MISMATCH,
    KEY_DUPLICATE_IN_FILE,
    KEY_CONFLICT,
    BELEGPLAN_HEADER_MISMATCH,
    BELEGPLAN_POS_MISMATCH,
    BELEGPLAN_NO_HEADER
}
