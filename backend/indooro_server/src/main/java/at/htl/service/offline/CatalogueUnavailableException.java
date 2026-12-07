package at.htl.service.offline;

/** The search index could not be read; the manifest and the catalogue part answer 503. */
public class CatalogueUnavailableException extends RuntimeException {

    public CatalogueUnavailableException(String message, Throwable cause) {
        super(message, cause);
    }
}
