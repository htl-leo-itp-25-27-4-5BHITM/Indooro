/** German texts for backend `code` values; codes not listed fall back to the status text or backend `detail`. */
export const errorMessages: Record<string, string> = {
  VALIDATION_FAILED: "Bitte prüfen Sie die Eingaben.",
  DUPLICATE: "Ein Datensatz mit diesen Angaben existiert bereits.",
  CATALOG_UNAVAILABLE: "Der Produktkatalog ist nicht erreichbar.",
  STORE_REQUIRED: "Bitte wählen Sie einen Store aus.",
  RATE_LIMITED: "Zu viele Anfragen. Bitte versuchen Sie es in einigen Minuten erneut."
};
