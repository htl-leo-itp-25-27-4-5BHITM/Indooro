package at.htl.admin.service;

/**
 * Ein automatischer Bereinigungs- oder Anonymisierungsschritt.
 *
 * @param id       stabile Kennung (z. B. {@code upsell-events})
 * @param label    deutsche Bezeichnung fuer die Admin-Ansicht
 * @param target   betroffene Tabelle oder betroffener Speicher
 * @param kind     Bedeutung von {@code value}
 * @param value    wirksamer Wert
 * @param property Konfigurationsschluessel des Wertes
 * @param enabled  {@code false}, wenn der Schritt abgeschaltet ist (nur Opt-in-Schritte)
 */
public record RetentionStep(String id, String label, String target, RetentionKind kind, int value,
                            String property, boolean enabled) {
}
