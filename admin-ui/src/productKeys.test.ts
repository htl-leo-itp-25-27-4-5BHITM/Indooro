import assert from "node:assert/strict";
import test from "node:test";
import { displayProductKey, normalizeProductKey } from "./productKeys";

/** Same table as backend/indooro_server/src/test/resources/product-key-vectors.json (copied as a literal list). */
const VECTORS: Array<{ input: string | null; ok: boolean; canonical?: string | null; reason?: string }> = [
  { input: "4006381333931", ok: true, canonical: "04006381333931" },
  { input: "04006381333931", ok: true, canonical: "04006381333931" },
  { input: "  4006381333931  ", ok: true, canonical: "04006381333931" },
  { input: "14006381333938", ok: true, canonical: "14006381333938" },
  { input: "4006381333932", ok: false, reason: "KEY_CHECKDIGIT" },
  { input: "96385074", ok: true, canonical: "00000096385074" },
  { input: "96385075", ok: false, reason: "KEY_CHECKDIGIT" },
  { input: "036000291452", ok: true, canonical: "00036000291452" },
  { input: "036000291453", ok: false, reason: "KEY_CHECKDIGIT" },
  { input: "001234", ok: true, canonical: "001234" },
  { input: "123456789", ok: true, canonical: "123456789" },
  { input: "ab-12/3", ok: true, canonical: "AB-12/3" },
  { input: "A.b_9", ok: true, canonical: "A.B_9" },
  { input: "X", ok: true, canonical: "X" },
  { input: "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA", ok: true, canonical: "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" },
  { input: "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA", ok: false, reason: "KEY_TOO_LONG" },
  { input: "a b", ok: false, reason: "KEY_INVALID" },
  { input: "-abc", ok: false, reason: "KEY_INVALID" },
  { input: "ä1", ok: false, reason: "KEY_INVALID" },
  { input: "", ok: true, canonical: null },
  { input: "   ", ok: true, canonical: null },
  { input: null, ok: true, canonical: null },
];

test("every shared vector normalises like the backend", () => {
  assert.ok(VECTORS.length > 10);
  for (const vector of VECTORS) {
    const result = normalizeProductKey(vector.input);
    const label = `input=${JSON.stringify(vector.input)}`;
    assert.equal(result.ok, vector.ok, label);
    if (vector.ok) {
      assert.equal(result.canonical, vector.canonical ?? null, label);
      assert.equal(result.reasonCode, null, label);
    } else {
      assert.equal(result.reasonCode, vector.reason, label);
      assert.equal(result.canonical, null, label);
      assert.ok((result.germanText ?? "").length > 0, label);
    }
  }
});

test("display form drops the GTIN padding and leaves retailer keys alone", () => {
  assert.equal(displayProductKey("04006381333931"), "4006381333931");
  assert.equal(displayProductKey("00000096385074"), "96385074");
  assert.equal(displayProductKey("00036000291452"), "036000291452");
  assert.equal(displayProductKey("AB-12/3"), "AB-12/3");
  assert.equal(displayProductKey(null), "");
});
