import { formatNumber } from "../format";
/**
 * Hardened XML tokenizer for the SVG floor-plan import. It is deliberately not a general XML parser:
 * no DOCTYPE, no entities beyond the five predefined and numeric references, no scripts, no network,
 * and fixed limits. Nothing in the file is evaluated, fetched or rendered.
 */

export const XML_LIMITS = {
  maxFileBytes: 5 * 1024 * 1024,
  maxElements: 50_000,
  maxDepth: 32,
  maxAttributeBytes: 1024 * 1024,
  maxPathCommands: 200_000,
  maxShapes: 20_000,
  /** The caller terminates the worker after this time. */
  timeoutMs: 10_000,
} as const;

export interface XmlNode {
  /** Local name (prefix stripped). */
  name: string;
  /** Attribute names keep their prefix (`inkscape:label`); the map has no prototype. */
  attrs: Record<string, string>;
  children: XmlNode[];
}

export type XmlErrorCode =
  | "EMPTY" | "FILE_TOO_LARGE" | "ENCODING" | "DOCTYPE" | "ENTITY" | "ENTITY_REFERENCE" | "SCRIPT" | "FOREIGN_OBJECT"
  | "UNBALANCED" | "MALFORMED" | "DEPTH" | "TOO_MANY_ELEMENTS" | "ATTRIBUTE_TOO_LARGE";

export interface XmlError { code: XmlErrorCode; message: string }
export type XmlResult = { ok: true; root: XmlNode; elementCount: number } | { ok: false; error: XmlError };

const fail = (code: XmlErrorCode, message: string): { ok: false; error: XmlError } => ({ ok: false, error: { code, message } });
const MIB = 1024 * 1024;

/** Decodes the raw file bytes: size check first, UTF-8 only (UTF-16 and invalid UTF-8 are rejected), BOM dropped. */
export function decodePlanBytes(bytes: Uint8Array): { ok: true; text: string } | { ok: false; error: XmlError } {
  if (bytes.length > XML_LIMITS.maxFileBytes) {
    return fail("FILE_TOO_LARGE", `Die Datei ist größer als ${XML_LIMITS.maxFileBytes / MIB} MiB.`);
  }
  if (bytes.length >= 2 && ((bytes[0] === 0xff && bytes[1] === 0xfe) || (bytes[0] === 0xfe && bytes[1] === 0xff))) {
    return fail("ENCODING", "UTF-16-Dateien werden nicht unterstützt. Bitte als UTF-8 exportieren.");
  }
  try {
    return { ok: true, text: new TextDecoder("utf-8", { fatal: true, ignoreBOM: false }).decode(bytes).replace(/^\uFEFF/, "") };
  } catch {
    return fail("ENCODING", "Die Datei ist kein gültiges UTF-8.");
  }
}

const NAME_START = /[A-Za-z_:]/;
const NAME_CHAR = /[A-Za-z0-9_:.-]/;
const isSpace = (code: number) => code === 0x20 || code === 0x09 || code === 0x0a || code === 0x0d;
const PREDEFINED: Record<string, string> = { amp: "&", lt: "<", gt: ">", quot: '"', apos: "'" };

/** Validates (and in attributes decodes) character references; returns an error message or the decoded value. */
function decodeReferences(value: string, decode: boolean): { value: string } | { error: XmlError } {
  if (value.indexOf("&") < 0) return { value };
  let out = "";
  let last = 0;
  for (let at = value.indexOf("&"); at >= 0; at = value.indexOf("&", last)) {
    out += value.slice(last, at);
    const end = value.indexOf(";", at);
    const body = end < 0 || end - at > 12 ? null : value.slice(at + 1, end);
    if (body === null || body === "") {
      return { error: { code: "MALFORMED", message: "Die Datei enthält ein einzelnes „&“ ohne gültige Referenz." } };
    }
    let char: string | null = null;
    if (body in PREDEFINED && Object.hasOwn(PREDEFINED, body)) char = PREDEFINED[body];
    else if (/^#\d{1,7}$/.test(body) || /^#x[0-9a-fA-F]{1,6}$/.test(body)) {
      const point = body[1] === "x" ? parseInt(body.slice(2), 16) : parseInt(body.slice(1), 10);
      if (point > 0 && point <= 0x10ffff && !(point >= 0xd800 && point <= 0xdfff)) char = String.fromCodePoint(point);
    }
    if (char === null) {
      return { error: { code: "ENTITY_REFERENCE", message: `Die Datei enthält die nicht erlaubte Entity-Referenz „&${body};“. Nur die fünf Standard-Referenzen und numerische Zeichenreferenzen sind erlaubt.` } };
    }
    out += decode ? char : "";
    last = end + 1;
  }
  return { value: out + value.slice(last) };
}

const localName = (name: string) => name.slice(name.lastIndexOf(":") + 1);

export function parseXml(text: string): XmlResult {
  if (text.length > XML_LIMITS.maxFileBytes) {
    return fail("FILE_TOO_LARGE", `Die Datei ist größer als ${XML_LIMITS.maxFileBytes / MIB} MiB.`);
  }
  const length = text.length;
  let pos = text.charCodeAt(0) === 0xfeff ? 1 : 0;
  const stack: XmlNode[] = [];
  let root: XmlNode | null = null;
  let elementCount = 0;

  while (pos < length) {
    const lt = text.indexOf("<", pos);
    const chunk = text.slice(pos, lt < 0 ? length : lt);
    if (chunk.length) {
      if (stack.length === 0) {
        if (chunk.trim() !== "") return fail(root ? "MALFORMED" : "EMPTY", root ? "Nach dem Wurzelelement steht Text." : "Die Datei enthält kein SVG-Element.");
      } else {
        const refs = decodeReferences(chunk, false);
        if ("error" in refs) return { ok: false, error: refs.error };
      }
    }
    if (lt < 0) break;
    pos = lt;
    if (text.startsWith("<!--", pos)) {
      const end = text.indexOf("-->", pos + 4);
      if (end < 0) return fail("MALFORMED", "Ein Kommentar ist nicht geschlossen.");
      pos = end + 3;
    } else if (text.startsWith("<![CDATA[", pos)) {
      const end = text.indexOf("]]>", pos + 9);
      if (end < 0) return fail("MALFORMED", "Ein CDATA-Abschnitt ist nicht geschlossen.");
      pos = end + 3;
    } else if (text.startsWith("<?", pos)) {
      const end = text.indexOf("?>", pos + 2);
      if (end < 0) return fail("MALFORMED", "Eine Verarbeitungsanweisung ist nicht geschlossen.");
      pos = end + 2;
    } else if (text.startsWith("<!", pos)) {
      const head = text.slice(pos, pos + 9).toUpperCase();
      if (head.startsWith("<!DOCTYPE")) return fail("DOCTYPE", "Die Datei enthält eine DOCTYPE-Deklaration und wird aus Sicherheitsgründen abgelehnt.");
      if (head.startsWith("<!ENTITY")) return fail("ENTITY", "Die Datei enthält eine ENTITY-Deklaration und wird aus Sicherheitsgründen abgelehnt.");
      return fail("MALFORMED", "Die Datei enthält eine nicht unterstützte Deklaration.");
    } else if (text.charCodeAt(pos + 1) === 0x2f) {
      // closing tag
      let at = pos + 2;
      const start = at;
      while (at < length && NAME_CHAR.test(text[at])) at += 1;
      const name = text.slice(start, at);
      while (at < length && isSpace(text.charCodeAt(at))) at += 1;
      if (!name || text[at] !== ">") return fail("MALFORMED", "Ein schließendes Tag ist fehlerhaft.");
      const open = stack.pop();
      if (!open || open.name !== localName(name)) {
        return fail("UNBALANCED", `Das schließende Tag „${name}“ passt zu keinem geöffneten Element.`);
      }
      pos = at + 1;
    } else {
      // opening tag
      let at = pos + 1;
      const nameStart = at;
      if (!NAME_START.test(text[at] ?? "")) return fail("MALFORMED", "Ein Tag hat keinen gültigen Namen.");
      while (at < length && NAME_CHAR.test(text[at])) at += 1;
      const name = localName(text.slice(nameStart, at));
      if (name.toLowerCase() === "script") return fail("SCRIPT", "Die Datei enthält ein <script>-Element und wird aus Sicherheitsgründen abgelehnt.");
      if (name.toLowerCase() === "foreignobject") return fail("FOREIGN_OBJECT", "Die Datei enthält ein <foreignObject>-Element und wird aus Sicherheitsgründen abgelehnt.");
      if (stack.length === 0 && root) return fail("MALFORMED", "Die Datei hat mehr als ein Wurzelelement.");
      elementCount += 1;
      if (elementCount > XML_LIMITS.maxElements) {
        return fail("TOO_MANY_ELEMENTS", `Die Datei enthält mehr als ${formatNumber(XML_LIMITS.maxElements)} Elemente.`);
      }
      const node: XmlNode = { name, attrs: Object.create(null) as Record<string, string>, children: [] };
      let selfClosing = false;
      for (;;) {
        const before = at;
        while (at < length && isSpace(text.charCodeAt(at))) at += 1;
        const c = text[at];
        if (c === undefined) return fail("UNBALANCED", "Die Datei endet mitten in einem Tag.");
        if (c === ">") { at += 1; break; }
        if (c === "/" && text[at + 1] === ">") { selfClosing = true; at += 2; break; }
        if (at === before || !NAME_START.test(c)) return fail("MALFORMED", `Das Element „${name}“ hat ein fehlerhaftes Attribut.`);
        const attrStart = at;
        while (at < length && NAME_CHAR.test(text[at])) at += 1;
        const attr = text.slice(attrStart, at);
        while (at < length && isSpace(text.charCodeAt(at))) at += 1;
        if (text[at] !== "=") return fail("MALFORMED", `Das Attribut „${attr}“ hat keinen Wert.`);
        at += 1;
        while (at < length && isSpace(text.charCodeAt(at))) at += 1;
        const quote = text[at];
        if (quote !== '"' && quote !== "'") return fail("MALFORMED", `Der Wert des Attributs „${attr}“ ist nicht in Anführungszeichen.`);
        const end = text.indexOf(quote, at + 1);
        if (end < 0) return fail("MALFORMED", `Der Wert des Attributs „${attr}“ ist nicht geschlossen.`);
        if (end - at - 1 > XML_LIMITS.maxAttributeBytes) {
          return fail("ATTRIBUTE_TOO_LARGE", `Ein Attributwert ist größer als ${XML_LIMITS.maxAttributeBytes / MIB} MiB.`);
        }
        const raw = text.slice(at + 1, end);
        if (raw.indexOf("<") >= 0) return fail("MALFORMED", `Der Wert des Attributs „${attr}“ enthält „<“.`);
        const decoded = decodeReferences(raw, true);
        if ("error" in decoded) return { ok: false, error: decoded.error };
        if (attr in node.attrs) return fail("MALFORMED", `Das Attribut „${attr}“ kommt doppelt vor.`);
        node.attrs[attr] = decoded.value;
        at = end + 1;
      }
      if (stack.length) stack[stack.length - 1].children.push(node);
      else root = node;
      if (!selfClosing) {
        stack.push(node);
        if (stack.length > XML_LIMITS.maxDepth) {
          return fail("DEPTH", `Die Verschachtelung ist tiefer als ${XML_LIMITS.maxDepth} Ebenen.`);
        }
      }
      pos = at;
    }
  }
  if (stack.length) return fail("UNBALANCED", "Die Datei endet, bevor alle Elemente geschlossen sind.");
  if (!root) return fail("EMPTY", "Die Datei enthält kein SVG-Element.");
  return { ok: true, root, elementCount };
}
