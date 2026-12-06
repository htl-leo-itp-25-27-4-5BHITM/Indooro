package at.htl.service;

import org.apache.pdfbox.cos.COSArray;
import org.apache.pdfbox.cos.COSBase;
import org.apache.pdfbox.cos.COSName;
import org.apache.pdfbox.cos.COSStream;
import org.apache.pdfbox.filter.Filter;
import org.apache.pdfbox.filter.FilterFactory;
import org.apache.pdfbox.pdmodel.PDDocument;
import org.apache.pdfbox.pdmodel.PDPage;
import org.apache.pdfbox.pdmodel.PDResources;
import org.apache.pdfbox.pdmodel.graphics.PDXObject;
import org.apache.pdfbox.pdmodel.graphics.form.PDFormXObject;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.ArrayList;
import java.util.Collections;
import java.util.IdentityHashMap;
import java.util.List;
import java.util.Set;

/**
 * Counts the decoded bytes of the content streams of every page (and of the form XObjects reachable from the page
 * resources) before the text is extracted. PDFBox 3.0.1 holds a decoded page content stream fully in the heap; neither
 * the stream cache window nor the scratch cap bounds it, so this guard is the memory bound for that path.
 * The last filter of each stream decodes into a counting sink, so the decoded bytes are never kept.
 */
final class PdfDecodedSizeGuard {

    private static final int MAX_DEPTH = 16;

    private final long maxPerPage;
    private final long maxTotal;
    private final PdfParseBudget budget;
    private long total;
    private long page;
    private Set<COSBase> visited;
    private final Set<COSBase> onPath = Collections.newSetFromMap(new IdentityHashMap<>());

    private PdfDecodedSizeGuard(long maxPerPage, long maxTotal, PdfParseBudget budget) {
        this.maxPerPage = maxPerPage;
        this.maxTotal = maxTotal;
        this.budget = budget;
    }

    static void check(PDDocument doc, PdfParseLimits limits, PdfParseBudget budget) throws IOException {
        PdfDecodedSizeGuard guard = new PdfDecodedSizeGuard(limits.maxDecodedPageBytes(), limits.maxDecodedTotalBytes(), budget);
        for (PDPage p : doc.getPages()) {
            guard.page = 0;
            guard.onPath.clear();
            guard.visited = Collections.newSetFromMap(new IdentityHashMap<>());
            COSBase contents = p.getCOSObject().getDictionaryObject(COSName.CONTENTS);
            guard.countContents(contents);
            guard.countResources(p.getResources(), 0);
        }
    }

    private void countContents(COSBase contents) throws IOException {
        if (contents instanceof COSStream s) {
            countStream(s);
        } else if (contents instanceof COSArray array) {
            for (int i = 0; i < array.size(); i++) {
                if (array.getObject(i) instanceof COSStream s) countStream(s);
            }
        }
    }

    private void countResources(PDResources resources, int depth) throws IOException {
        if (resources == null) return;
        if (depth > MAX_DEPTH) {
            throw new PdfBudgetExceededException(PdfBudgetExceededException.Reason.MEMORY);
        }
        for (COSName name : resources.getXObjectNames()) {
            PDXObject xo = resources.getXObject(name);
            if (!(xo instanceof PDFormXObject form)) continue;
            COSStream cos = form.getCOSObject();
            // a form reachable from itself is re-decoded and buffered at every nesting level during extraction
            if (onPath.contains(cos)) {
                throw new PdfBudgetExceededException(PdfBudgetExceededException.Reason.MEMORY);
            }
            if (visited.contains(cos)) continue;
            onPath.add(cos);
            countStream(cos);
            countResources(form.getResources(), depth + 1);
            onPath.remove(cos);
        }
    }

    /**
     * Decodes the filter chain into a counting sink. {@code COSStream.createInputStream()} must not be used here: it
     * decodes the whole stream into a buffer first (verified with a 200 MiB bomb at -Xmx64m). The last filter streams
     * into the counter; intermediate stages of a multi-filter chain are held in a buffer that is capped at the
     * remaining allowance, so heap use stays below the cap in every case.
     */
    private void countStream(COSStream stream) throws IOException {
        if (!visited.add(stream)) return;
        List<COSName> filters = filterNames(stream);
        try (InputStream raw = stream.createRawInputStream()) {
            if (filters.isEmpty()) {
                raw.transferTo(new CountingSink());
                return;
            }
            InputStream current = raw;
            for (int i = 0; i < filters.size(); i++) {
                Filter filter = FilterFactory.INSTANCE.getFilter(filters.get(i));
                boolean last = i == filters.size() - 1;
                if (last) {
                    filter.decode(current, new CountingSink(), stream, i);
                } else {
                    CappedBuffer buffer = new CappedBuffer();
                    filter.decode(current, buffer, stream, i);
                    current = new ByteArrayInputStream(buffer.buf(), 0, buffer.size());
                }
            }
        }
    }

    private static List<COSName> filterNames(COSStream stream) {
        COSBase f = stream.getFilters();
        List<COSName> names = new ArrayList<>();
        if (f instanceof COSName n) {
            names.add(n);
        } else if (f instanceof COSArray array) {
            for (int i = 0; i < array.size(); i++) {
                if (array.getObject(i) instanceof COSName n) names.add(n);
            }
        }
        return names;
    }

    private void add(long n) {
        page += n;
        total += n;
        if (page > maxPerPage || total > maxTotal) {
            throw new PdfBudgetExceededException(PdfBudgetExceededException.Reason.MEMORY);
        }
        budget.checkTime();
    }

    private final class CountingSink extends OutputStream {
        @Override
        public void write(int b) {
            add(1);
        }

        @Override
        public void write(byte[] b, int off, int len) {
            add(len);
        }
    }

    private final class CappedBuffer extends ByteArrayOutputStream {
        @Override
        public synchronized void write(int b) {
            add(1);
            super.write(b);
        }

        @Override
        public synchronized void write(byte[] b, int off, int len) {
            add(len);
            super.write(b, off, len);
        }

        byte[] buf() {
            return buf;
        }
    }
}
