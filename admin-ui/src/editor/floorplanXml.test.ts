import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { budgetNote, perfBudgetMs } from "./perfBudget";
import { decodePlanBytes, parseXml, XML_LIMITS, type XmlNode } from "./floorplanXml";

const fixture = (name: string) => readFileSync(new URL(`./fixtures/plans/${name}`, import.meta.url), "utf8");
const ok = (text: string) => {
  const result = parseXml(text);
  assert.equal(result.ok, true, result.ok ? "" : result.error.message);
  return result.ok ? result : (undefined as never);
};
const failure = (text: string) => {
  const result = parseXml(text);
  assert.equal(result.ok, false);
  return result.ok ? (undefined as never) : result.error;
};

test("parses elements, attributes in both quote styles and strips element prefixes", () => {
  const { root } = ok(`<?xml version="1.0"?>\uFEFF<svg:svg xmlns:svg='http://www.w3.org/2000/svg' inkscape:label="A"><svg:rect x='1' y="2"/></svg:svg>`.replace("\uFEFF", ""));
  assert.equal(root.name, "svg");
  assert.equal(root.attrs["inkscape:label"], "A");
  assert.equal(root.children[0].name, "rect");
  assert.deepEqual({ ...root.children[0].attrs }, { x: "1", y: "2" });
});

test("accepts a leading BOM, comments, CDATA and processing instructions", () => {
  const { root, elementCount } = ok(`\uFEFF<?xml version="1.0"?><!-- <script> --><svg><![CDATA[ <script> & ]]><g/></svg>`);
  assert.equal(root.children.length, 1);
  assert.equal(elementCount, 2);
});

test("decodes the predefined and numeric character references in attribute values", () => {
  const { root } = ok(`<svg a="&amp;&lt;&gt;&quot;&apos;&#65;&#x42;"/>`);
  assert.equal(root.attrs.a, `&<>"'AB`);
});

test("parses the committed plan fixtures", () => {
  for (const name of ["spar-markt.svg", "default-layout.svg", "demo.svg", "unitless.svg", "with-curves.svg", "with-use.svg", "rotated-30.svg", "hidden-layer.svg"]) {
    ok(fixture(name));
  }
});

test("rejects DOCTYPE and ENTITY declarations", () => {
  const budget = perfBudgetMs(1000); // spec limit 1 s, scaled by machine load (clamped 1..5)
  const started = performance.now();
  const doctype = failure(fixture("hostile-doctype.svg"));
  assert.equal(doctype.code, "DOCTYPE");
  assert.match(doctype.message, /DOCTYPE/);
  assert.ok(performance.now() - started < budget, budgetNote(1000, budget));
  assert.equal(failure(`<!ENTITY x "y"><svg/>`).code, "ENTITY");
  assert.equal(failure(`<!doctype svg><svg/>`).code, "DOCTYPE");
});

test("rejects entity references other than the predefined ones, in attributes and text", () => {
  assert.equal(failure(fixture("hostile-external-entity.svg")).code, "ENTITY_REFERENCE");
  assert.equal(failure(`<svg>&lol;</svg>`).code, "ENTITY_REFERENCE");
  assert.equal(failure(`<svg a="&#xZZ;"/>`).code, "ENTITY_REFERENCE");
  assert.equal(failure(`<svg a="&#1114112;"/>`).code, "ENTITY_REFERENCE");
  assert.equal(failure(`<svg a="x & y"/>`).code, "MALFORMED");
});

test("rejects script and foreignObject elements", () => {
  assert.equal(failure(fixture("hostile-script.svg")).code, "SCRIPT");
  assert.equal(failure(`<svg><svg:script xmlns:svg="x"/></svg>`).code, "SCRIPT");
  assert.equal(failure(`<svg><foreignObject><div/></foreignObject></svg>`).code, "FOREIGN_OBJECT");
});

test("rejects unbalanced and malformed markup", () => {
  assert.equal(failure(`<svg><g></svg>`).code, "UNBALANCED");
  assert.equal(failure(`<svg></g></svg>`).code, "UNBALANCED");
  assert.equal(failure(`<svg><g>`).code, "UNBALANCED");
  assert.equal(failure(`<svg/><svg/>`).code, "MALFORMED");
  assert.equal(failure(``).code, "EMPTY");
  assert.equal(failure(`just text`).code, "EMPTY");
  assert.equal(failure(`<svg a="1" a="2"/>`).code, "MALFORMED");
  assert.equal(failure(`<svg a=1/>`).code, "MALFORMED");
  assert.equal(failure(`<svg><!-- open`).code, "MALFORMED");
});

test("enforces the nesting depth limit", () => {
  const deep = (levels: number) => `<svg>${"<g>".repeat(levels)}${"</g>".repeat(levels)}</svg>`;
  ok(deep(XML_LIMITS.maxDepth - 1));
  const error = failure(deep(60));
  assert.equal(error.code, "DEPTH");
  assert.match(error.message, /32/);
});

test("enforces the element count limit", () => {
  ok(`<svg>${"<g/>".repeat(1000)}</svg>`);
  const budget = perfBudgetMs(1000);
  const started = performance.now();
  const error = failure(`<svg>${"<g/>".repeat(60_000)}</svg>`);
  assert.equal(error.code, "TOO_MANY_ELEMENTS");
  assert.match(error.message, /50\D?000/);
  assert.ok(performance.now() - started < budget, budgetNote(1000, budget));
});

test("enforces the attribute value limit", () => {
  assert.equal(failure(`<svg a="${"x".repeat(XML_LIMITS.maxAttributeBytes + 1)}"/>`).code, "ATTRIBUTE_TOO_LARGE");
});

test("enforces the file size limit on text and bytes", () => {
  const big = new Uint8Array(XML_LIMITS.maxFileBytes + 1).fill(0x20);
  const decoded = decodePlanBytes(big);
  assert.equal(decoded.ok, false);
  assert.equal(decoded.ok ? "" : decoded.error.code, "FILE_TOO_LARGE");
  assert.equal(parseXml(" ".repeat(XML_LIMITS.maxFileBytes + 1)).ok, false);
});

test("rejects UTF-16 and invalid UTF-8", () => {
  const utf16 = decodePlanBytes(new Uint8Array([0xff, 0xfe, 0x3c, 0x00, 0x73, 0x00]));
  assert.equal(utf16.ok ? "" : utf16.error.code, "ENCODING");
  const utf16be = decodePlanBytes(new Uint8Array([0xfe, 0xff, 0x00, 0x3c]));
  assert.equal(utf16be.ok ? "" : utf16be.error.code, "ENCODING");
  const invalid = decodePlanBytes(new Uint8Array([0x3c, 0xc3, 0x28]));
  assert.equal(invalid.ok ? "" : invalid.error.code, "ENCODING");
  const good = decodePlanBytes(new TextEncoder().encode("\uFEFF<svg/>"));
  assert.equal(good.ok ? good.text : "", "<svg/>");
});

test("never evaluates or fetches anything", () => {
  const original = globalThis.fetch;
  globalThis.fetch = (() => { throw new Error("fetch called"); }) as typeof fetch;
  try {
    ok(fixture("hostile-use-href.svg"));
  } finally {
    globalThis.fetch = original;
  }
});

test("returns a plain tree without prototype pollution through attribute names", () => {
  const { root } = ok(`<svg __proto__="x" constructor="y"/>`);
  const node: XmlNode = root;
  assert.equal(Object.getPrototypeOf(node.attrs), null);
  assert.equal(node.attrs["__proto__"], "x");
  assert.equal(({} as Record<string, unknown>).polluted, undefined);
});
