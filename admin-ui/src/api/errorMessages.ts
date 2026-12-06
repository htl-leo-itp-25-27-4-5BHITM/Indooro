/** German texts for backend `code` values; codes not listed fall back to the status text or backend `detail`. */
export const errorMessages: Record<string, string> = {
  VALIDATION_FAILED: "Bitte die Eingaben prüfen.",
  DUPLICATE: "Ein Datensatz mit diesen Angaben existiert bereits.",
  CATALOG_UNAVAILABLE: "Der Produktkatalog ist nicht erreichbar.",
  STORE_REQUIRED: "Bitte einen Markt auswählen.",
  RATE_LIMITED: "Zu viele Anfragen. Bitte später erneut versuchen."
};
