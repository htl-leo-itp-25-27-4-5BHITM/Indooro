package at.htl.service;

import java.time.Duration;

/** Limits of one PDF parse. Production uses {@link #DEFAULT}; tests pass tiny values. */
record PdfParseLimits(long maxBytes, int maxPages, int maxPageChars, int maxTotalChars, Duration budget,
                      Duration hardGrace, long maxScratchBytes, int poolThreads, int poolQueue,
                      long maxDecodedPageBytes, long maxDecodedTotalBytes) {

    static final PdfParseLimits DEFAULT = new PdfParseLimits(
            PdfImportService.MAX_PDF_BYTES, PdfImportService.MAX_PDF_PAGES,
            PdfImportService.MAX_PAGE_CHARS, PdfImportService.MAX_TEXT_CHARS,
            PdfImportService.PARSE_BUDGET, Duration.ofSeconds(2), 256L << 20, 2, 4,
            PdfImportService.MAX_DECODED_PAGE_BYTES, PdfImportService.MAX_DECODED_TOTAL_BYTES);
}
