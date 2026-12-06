import { describe, expect, it } from "vitest";
import { runImport } from "./import";
import { parseRecordingForRun } from "./recordingTruth";

const KNOWN = ["Indooro1", "Indooro2"];
const HASH = "0".repeat(64);
const SOURCE = `"source":{"kind":"simulator","generator":"g","version":"1","seed":1,"scenarioId":"s","parameterHash":"${HASH}"}`;

const session = (origin: string | null, schema = "indooro-recording/3") =>
  `{"type":"session","t":1,"schema":"${schema}"${origin ? `,"origin":"${origin}"` : ""},"receiver":"profile-ios-default",${SOURCE}}`;
const meas = (i: number) => `{"type":"measurement","t":${i},"source":"ranging","beacon":"Indooro1","rssi":${-60 - i},"accuracy":2,"proximity":"near"}`;
const cont = (t: number, x: number, y = 1) => `{"type":"truth","t":${t},"x":${x},"y":${y},"kind":"continuous"}`;
const build = (head: string | null, truth: string[]) =>
  [...(head ? [head] : []), ...Array.from({ length: 12 }, (_, i) => meas(i + 1)), ...truth].join("\n");
const codes = (o: { provenance: { issues: { code: string }[] } }) => o.provenance.issues.map((i) => i.code);
const sev = (o: { provenance: { issues: { code: string; severity: string }[] } }, code: string) =>
  o.provenance.issues.find((i) => i.code === code)?.severity;

const walk = Array.from({ length: 21 }, (_, i) => cont(i, i / 2));

describe("continuous truth import (origin gate)", () => {
  it("simulated: 21 continuous lines become a track, 0 references, info issue", async () => {
    const out = await runImport({ fileName: "walk.jsonl", text: build(session("simulated"), walk), knownBeaconIds: KNOWN });
    expect(out.ok).toBe(true);
    expect(out.references).toHaveLength(0);
    expect(out.continuousTruth).toHaveLength(21);
    expect(out.continuousTruth![20]).toMatchObject({ t: 20, position: { x: 10, y: 1 } });
    expect(sev(out, "continuous-truth")).toBe("info");
    expect(codes(out)).not.toContain("continuous-truth-ignored");
  });

  it("external keeps the track too", async () => {
    const out = await runImport({ fileName: "walk.jsonl", text: build(session("external"), walk), knownBeaconIds: KNOWN });
    expect(out.continuousTruth).toHaveLength(21);
  });

  it("60 continuous + 2 marker lines: 2 references, 60 track points", async () => {
    const truth = [
      ...Array.from({ length: 60 }, (_, i) => cont(i, i / 10)),
      '{"type":"truth","t":10,"x":1,"y":1,"marker":"M1","kind":"marker"}',
      '{"type":"truth","t":20,"x":2,"y":1,"kind":"marker"}',
    ];
    const out = await runImport({ fileName: "walk.jsonl", text: build(session("simulated"), truth), knownBeaconIds: KNOWN });
    expect(out.references).toHaveLength(2);
    expect(out.continuousTruth).toHaveLength(60);
  });

  it("truth line without kind is a marker, not a track point", async () => {
    const out = await runImport({ fileName: "walk.jsonl", text: build(session("simulated"), ['{"type":"truth","t":5,"x":1,"y":1}']), knownBeaconIds: KNOWN });
    expect(out.references).toHaveLength(1);
    expect(out.continuousTruth ?? []).toHaveLength(0);
  });

  it("measured: track dropped, warning continuous-truth-ignored", async () => {
    const head = session("measured").replace(SOURCE, '"deviceModel":"iPhone"').replace(',"deviceModel":"iPhone"', ',"deviceModel":"iPhone"');
    const out = await runImport({ fileName: "walk.jsonl", text: build(head, walk), knownBeaconIds: KNOWN });
    expect(out.continuousTruth ?? []).toHaveLength(0);
    expect(out.references).toHaveLength(0);
    expect(sev(out, "continuous-truth-ignored")).toBe("warning");
  });

  it("/2 recording (unknown origin): dropped, info continuous-truth-ignored", async () => {
    const head = '{"type":"session","t":1,"schema":"indooro-recording/2"}';
    const out = await runImport({ fileName: "walk.jsonl", text: build(head, walk), knownBeaconIds: KNOWN });
    expect(out.continuousTruth ?? []).toHaveLength(0);
    expect(sev(out, "continuous-truth-ignored")).toBe("info");
  });

  it("no session line: dropped, continuous-truth-ignored", async () => {
    const out = await runImport({ fileName: "walk.jsonl", text: build(null, walk), knownBeaconIds: KNOWN });
    expect(out.continuousTruth ?? []).toHaveLength(0);
    expect(codes(out)).toContain("continuous-truth-ignored");
  });

  it("session without origin (/3): dropped", async () => {
    const out = await runImport({ fileName: "walk.jsonl", text: build(session(null), walk), knownBeaconIds: KNOWN });
    expect(out.continuousTruth ?? []).toHaveLength(0);
    expect(codes(out)).toContain("continuous-truth-ignored");
  });

  it("track is sorted by time (stable) and equal times are reported", async () => {
    const out = await runImport({
      fileName: "walk.jsonl",
      text: build(session("simulated"), [cont(10, 5), cont(0, 0), cont(5, 2), cont(5, 3)]),
      knownBeaconIds: KNOWN,
    });
    expect(out.continuousTruth!.map((p) => p.t)).toEqual([0, 5, 5, 10]);
    expect(out.continuousTruth![1].position.x).toBe(2);
    const dup = out.provenance.issues.find((i) => i.code === "continuous-truth-duplicate-time");
    expect(dup?.severity).toBe("info");
    expect(dup?.count).toBe(1);
  });

  it("non-finite or non-numeric track lines never enter the track", async () => {
    const out = await runImport({
      fileName: "walk.jsonl",
      text: build(session("simulated"), [cont(0, 0), '{"type":"truth","t":1,"x":"a","y":1,"kind":"continuous"}', cont(2, 1)]),
      knownBeaconIds: KNOWN,
    });
    expect(out.continuousTruth).toHaveLength(2);
  });

  it("a recording without continuous lines has no continuousTruth key and no new issue code", async () => {
    const out = await runImport({ fileName: "walk.jsonl", text: build(session("simulated"), ['{"type":"truth","t":5,"x":1,"y":1,"kind":"marker"}']), knownBeaconIds: KNOWN });
    expect("continuousTruth" in out).toBe(false);
    expect(codes(out).filter((c) => c.startsWith("continuous-"))).toEqual([]);
  });
});

describe("recordingTruth: truth line without kind", () => {
  it("is a marker (continuous false); kind continuous is continuous", () => {
    const text = [
      session("simulated"),
      meas(1),
      '{"type":"truth","t":0,"x":0,"y":0}',
      '{"type":"truth","t":1,"x":1,"y":0,"kind":"marker"}',
      '{"type":"truth","t":2,"x":2,"y":0,"kind":"continuous"}',
    ].join("\n");
    const r = parseRecordingForRun(text, "x.jsonl").recording!;
    expect(r.truth.map((p) => p.continuous)).toEqual([false, false, true]);
  });
});
