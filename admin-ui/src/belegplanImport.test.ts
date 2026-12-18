import assert from "node:assert/strict";
import test from "node:test";
import { ApiClientError, createApiClient } from "./api/client";
import { sessionErrorText } from "./catalogImportSession";
import {
  belegplanPath, checkFiles, isRemovalBlocked, rejectionReport, reportCounters, reportPath,
  reportWarnings, scopeLabels, sha256Hex, uploadBelegplan, type ParseReport
} from "./belegplanImport";

const report = (over: Partial<ParseReport> = {}): ParseReport => ({
  pages: 2, textLines: 50, itemLines: 40, headers: [{ category: 310, meter: 2, page: 1, itemCount: 20 }],
  unparsedItemLines: 0, ignored: [], itemsOutsideHeader: 0, duplicateLayoutCodes: [], inconsistentItems: 0, priceListIssues: [], ...over
});

test("paths are store scoped and encoded", () => {
  assert.equal(belegplanPath("s 1"), "/api/stores/s%201/catalog/import-sessions/belegplan");
  assert.equal(reportPath("s1", "a/b"), "/api/stores/s1/catalog/import-sessions/a%2Fb/belegplan-report");
});

test("counters sum the duplicate layout codes", () => {
  const counters = reportCounters(report({ unparsedItemLines: 2, inconsistentItems: 1, itemsOutsideHeader: 3,
    duplicateLayoutCodes: [{ layoutCode: "310/2/1/2", count: 2 }, { layoutCode: "310/2/1/3", count: 3 }], priceListIssues: [{ line: 2, text: "x" }] }));
  assert.deepEqual(counters, { recognised: 40, ignored: 2, inconsistent: 1, withoutHeader: 3 });
});

test("a clean report has no warnings, a damaged one names every problem", () => {
  assert.deepEqual(reportWarnings(report()), []);
  const warnings = reportWarnings(report({ unparsedItemLines: 1, itemsOutsideHeader: 2, inconsistentItems: 3,
    duplicateLayoutCodes: [{ layoutCode: "310/2/1/2", count: 2 }], priceListIssues: [{ line: 2, text: "17;abc" }] }));
  assert.equal(warnings.length, 5);
  assert.match(warnings[0], /1 Artikelzeilen konnten nicht gelesen werden/);
  assert.match(warnings[3], /310\/2\/1\/2 \(2×\)/);
});

test("removal is blocked by the session option or by the report", () => {
  assert.equal(isRemovalBlocked({ options: { removeMissingBlockedReason: "BELEGPLAN_UNPARSED_LINES" } }), true);
  assert.equal(isRemovalBlocked({ options: { removeMissing: false } }, report({ unparsedItemLines: 1 })), true);
  assert.equal(isRemovalBlocked({ options: { removeMissing: false } }, report({ itemsOutsideHeader: 1 })), true);
  assert.equal(isRemovalBlocked({ options: { removeMissing: false } }, report()), false);
  assert.equal(isRemovalBlocked(null), false);
});

test("scope labels name category and meter", () => {
  assert.deepEqual(scopeLabels({ options: { missingScope: ["310/2", "530/1"] } }), ["Kategorie 310, Meter 2", "Kategorie 530, Meter 1"]);
  assert.deepEqual(scopeLabels({ options: undefined }), []);
});

test("file check mirrors the server limits", () => {
  assert.match(checkFiles(null, null), /PDF-Datei wählen/);
  assert.match(checkFiles({ name: "a.pdf", size: 0 }, null), /leer/);
  assert.match(checkFiles({ name: "a.pdf", size: 10 * 1024 * 1024 + 1 }, null), /10 MB/);
  assert.match(checkFiles({ name: "a.pdf", size: 10 }, { name: "p.csv", size: 256 * 1024 + 1 }), /256 KiB/);
  assert.equal(checkFiles({ name: "a.pdf", size: 10 }, { name: "p.csv", size: 10 }), "");
});

test("server codes become German hints", () => {
  const validation = (message: string) => new ApiClientError("validation", 422, message);
  assert.match(sessionErrorText(validation("PDF_NO_TEXT_LAYER: Das PDF enthält keinen Text (vermutlich ein Scan). OCR wird nicht unterstützt.")), /Scan.*OCR/);
  assert.match(sessionErrorText(validation("PDF_UNREADABLE: Die Datei ist kein lesbares, unverschlüsseltes PDF.")), /kein lesbares/);
  assert.match(sessionErrorText(new ApiClientError("validation", 400, "PDF-Datei ist zu gross (maximal 10 MB).")), /zu gross/);
  assert.equal(sessionErrorText(new ApiClientError("conflict", 409, "SESSION_STALE: x")), "Der Store wurde seit der Vorschau geändert. Gleichen Sie die Datei bitte erneut ab.");
});

test("a rejection carries the report of the server", () => {
  const withReport = new ApiClientError("validation", 422, "BELEGPLAN_NO_ITEMS: x", {}, undefined, undefined, undefined, { status: 422, report: report({ itemLines: 0 }) });
  assert.equal(rejectionReport(withReport)?.itemLines, 0);
  assert.equal(rejectionReport(new ApiClientError("validation", 422, "x", {}, undefined, undefined, undefined, { status: 422 })), null);
  assert.equal(rejectionReport(new Error("x")), null);
});

test("the upload posts multipart with file and prices and no JSON content type", async () => {
  let seen: { url: string; init: RequestInit } | null = null;
  const api = createApiClient({
    origin: "http://localhost",
    fetcher: async (url, init) => {
      seen = { url: String(url), init: init ?? {} };
      return new Response(JSON.stringify({ session: { id: "s", storeId: "st", status: "OPEN", createdAt: "2026-12-05T10:00:00Z" }, report: report() }),
        { status: 201, headers: { "content-type": "application/json" } });
    }
  });
  const result = await uploadBelegplan(api, "st", new File(["%PDF"], "plan.pdf", { type: "application/pdf" }), new File(["17;1,99"], "preise.csv"));
  assert.equal(result.report.itemLines, 40);
  assert.equal(seen!.url, "http://localhost/api/stores/st/catalog/import-sessions/belegplan");
  assert.equal(seen!.init.method, "POST");
  const body = seen!.init.body as FormData;
  assert.equal((body.get("file") as File).name, "plan.pdf");
  assert.equal((body.get("prices") as File).name, "preise.csv");
  assert.equal(new Headers(seen!.init.headers).has("content-type"), false);
});

test("the upload omits the price list when none was chosen", async () => {
  let body: FormData | null = null;
  const api = createApiClient({
    origin: "http://localhost",
    fetcher: async (_url, init) => {
      body = init?.body as FormData;
      return new Response(JSON.stringify({ session: {}, report: report() }), { status: 200, headers: { "content-type": "application/json" } });
    }
  });
  await uploadBelegplan(api, "st", new File(["%PDF"], "plan.pdf"), null);
  assert.equal(body!.has("prices"), false);
});

test("the file hash is the SHA-256 hex of the bytes", async () => {
  const bytes = new TextEncoder().encode("abc");
  const hash = await sha256Hex({ arrayBuffer: async () => bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer });
  assert.equal(hash, "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
});
