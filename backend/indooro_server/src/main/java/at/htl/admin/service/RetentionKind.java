package at.htl.admin.service;

/** Art des Werts eines Aufbewahrungsschritts: Tage, Anzahl behaltener Versionen oder maximale Zeilenzahl. */
public enum RetentionKind {
    DAYS,
    COUNT,
    MAX_ROWS
}
