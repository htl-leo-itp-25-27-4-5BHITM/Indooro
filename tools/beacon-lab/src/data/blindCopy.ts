import { sha256HexSync } from "./sha256sync";

/**
 * The blind copy of a recording that the benchmark harness hands to the replay tool
 * (`tools/sim-lab/indooro_sim/bench/replay_adapter.py`, `strip_for_estimator`): truth lines removed, the simulator `source`
 * block reduced to `kind`, `generator`, `version` plus the constants seed 0, scenarioId "blind", parameterHash "blind",
 * every record re-serialised with sorted keys, compact separators and ASCII escapes (Python `json.dumps`), one record per
 * line, final newline. `simlab benchmark run --keep-replay` keeps the comparison of this copy, so its `recording.sha256`
 * is the hash of the copy. The Lab recomputes the copy to pair such a file with the kept recording (design D4).
 *
 * Numbers are copied token by token (JavaScript cannot tell `1.0` from `1`); this is exact for recordings that were
 * written by Python in canonical form, which the simulator does. Any difference simply fails the pairing.
 */
type Raw = { k: "obj"; v: [string, Raw][] } | { k: "arr"; v: Raw[] } | { k: "str"; v: string } | { k: "tok"; v: string };

class Parser {
  i = 0;
  constructor(private s: string) {}
  ws(): void {
    while (this.i < this.s.length && " \t\n\r".includes(this.s[this.i])) this.i++;
  }
  value(): Raw {
    this.ws();
    const c = this.s[this.i];
    if (c === "{") {
      this.i++;
      const v: [string, Raw][] = [];
      this.ws();
      if (this.s[this.i] === "}") {
        this.i++;
        return { k: "obj", v };
      }
      for (;;) {
        this.ws();
        const key = this.string();
        this.ws();
        if (this.s[this.i++] !== ":") throw new Error("colon");
        v.push([key, this.value()]);
        this.ws();
        const d = this.s[this.i++];
        if (d === "}") return { k: "obj", v };
        if (d !== ",") throw new Error("comma");
      }
    }
    if (c === "[") {
      this.i++;
      const v: Raw[] = [];
      this.ws();
      if (this.s[this.i] === "]") {
        this.i++;
        return { k: "arr", v };
      }
      for (;;) {
        v.push(this.value());
        this.ws();
        const d = this.s[this.i++];
        if (d === "]") return { k: "arr", v };
        if (d !== ",") throw new Error("comma");
      }
    }
    if (c === '"') return { k: "str", v: this.string() };
    const m = /^(?:-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?|true|false|null)/.exec(this.s.slice(this.i, this.i + 64));
    if (!m) throw new Error("token");
    this.i += m[0].length;
    return { k: "tok", v: m[0] };
  }
  string(): string {
    const start = this.i;
    if (this.s[this.i++] !== '"') throw new Error("string");
    while (this.i < this.s.length && this.s[this.i] !== '"') this.i += this.s[this.i] === "\\" ? 2 : 1;
    this.i++;
    return JSON.parse(this.s.slice(start, this.i)) as string;
  }
}

/** Python `json.dumps` string with `ensure_ascii=True`. */
function pyString(s: string): string {
  let out = '"';
  for (const ch of s) {
    const code = ch.codePointAt(0)!;
    if (ch === '"') out += '\\"';
    else if (ch === "\\") out += "\\\\";
    else if (ch === "\n") out += "\\n";
    else if (ch === "\r") out += "\\r";
    else if (ch === "\t") out += "\\t";
    else if (ch === "\b") out += "\\b";
    else if (ch === "\f") out += "\\f";
    else if (code >= 0x20 && code <= 0x7e) out += ch;
    else if (code > 0xffff) {
      const c = code - 0x10000;
      out += `\\u${(0xd800 + (c >> 10)).toString(16).padStart(4, "0")}\\u${(0xdc00 + (c & 0x3ff)).toString(16).padStart(4, "0")}`;
    } else out += `\\u${code.toString(16).padStart(4, "0")}`;
  }
  return out + '"';
}

const SOURCE_KEEP = ["kind", "generator", "version"];
const SOURCE_BLIND: [string, Raw][] = [
  ["seed", { k: "tok", v: "0" }],
  ["scenarioId", { k: "str", v: "blind" }],
  ["parameterHash", { k: "str", v: "blind" }],
];

function dump(r: Raw): string {
  switch (r.k) {
    case "tok":
      return r.v;
    case "str":
      return pyString(r.v);
    case "arr":
      return `[${r.v.map(dump).join(",")}]`;
    case "obj": {
      const sorted = [...r.v].sort((a, b) => (a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0));
      return `{${sorted.map(([k, v]) => `${pyString(k)}:${dump(v)}`).join(",")}}`;
    }
  }
}

/** Text of the blind copy; null when a line is not valid JSON (the pairing then falls back to the direct hash only). */
export function blindCopy(recording: string): string | null {
  const out: string[] = [];
  try {
    for (const line of recording.split("\n")) {
      if (line.trim() === "") continue;
      const p = new Parser(line);
      const doc = p.value();
      p.ws();
      if (p.i !== line.length || doc.k !== "obj") return null;
      const type = doc.v.find(([k]) => k === "type")?.[1];
      if (type?.k === "str" && type.v === "truth") continue;
      if (type?.k === "str" && type.v === "session") {
        const idx = doc.v.findIndex(([k]) => k === "source");
        if (idx >= 0 && doc.v[idx][1].k === "obj") {
          const src = doc.v[idx][1] as { k: "obj"; v: [string, Raw][] };
          // a `source` of kind "dataset" (external data) is kept as it is, exactly as strip_for_estimator does
          const kind = src.v.find(([k]) => k === "kind")?.[1];
          if (kind?.k === "str" && kind.v === "dataset") {
            out.push(dump(doc));
            continue;
          }
          doc.v[idx] = ["source", { k: "obj", v: [...src.v.filter(([k]) => SOURCE_KEEP.includes(k)), ...SOURCE_BLIND] }];
        }
      }
      out.push(dump(doc));
    }
  } catch {
    return null;
  }
  return out.join("\n") + "\n";
}

export function blindCopySha256(recording: string): string | null {
  const copy = blindCopy(recording);
  return copy === null ? null : sha256HexSync(copy);
}
