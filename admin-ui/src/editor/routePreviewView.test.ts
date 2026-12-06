import assert from "node:assert/strict";
import test from "node:test";
import { endpointMessage, endpointLabel, pathPoints, resultLine, unreachableText, unreachableMarkerBox } from "./routePreviewView";

test("route line names metres and turns with German singular and plural", () => {
  assert.equal(resultLine({ status: "route", cells: [], lengthM: 23, turns: 4, cost: 29 }), "Weg: 23 m, 4 Abbiegungen");
  assert.equal(resultLine({ status: "route", cells: [], lengthM: 5, turns: 1, cost: 6.5 }), "Weg: 5 m, 1 Abbiegung");
  assert.equal(resultLine({ status: "route", cells: [], lengthM: 5, turns: 0, cost: 5 }), "Weg: 5 m, 0 Abbiegungen");
});

test("no route, same cell, not computed and error use the specified wording", () => {
  assert.equal(resultLine({ status: "no-route" }), "Kein Weg zwischen A und B. Prüfen Sie, ob Regale oder Wände den Gang schließen.");
  assert.equal(resultLine({ status: "same-cell" }), "Start und Ziel liegen in derselben Zelle.");
  assert.equal(resultLine("not-computed"), "Route nicht berechnet: Das Gitter ist zu groß oder fehlt.");
  assert.equal(resultLine("error"), "Routenvorschau nicht verfügbar.");
  assert.equal(resultLine("busy"), "Route wird berechnet …");
  assert.ok(!resultLine("not-computed").includes("Kein Weg"));
  assert.ok(!resultLine("error").includes("Kein Weg"));
});

test("endpoint problems have a German reason each", () => {
  assert.equal(endpointMessage("entrance-off-grid"), "Der Eingang liegt nicht auf begehbarer Fläche");
  assert.equal(endpointMessage("no-access"), "Kein begehbarer Zugang zu diesem Element");
  assert.equal(endpointMessage("no-walkable-near"), "Kein begehbarer Bereich in der Nähe");
  assert.equal(endpointMessage("missing", "end"), "Das Ziel-Element existiert nicht mehr.");
  assert.equal(endpointMessage("missing", "start"), "Das Start-Element existiert nicht mehr.");
});

test("path points are cell centres in SVG point syntax", () => {
  assert.equal(pathPoints([[0, 0], [1, 0], [1, 1]]), "0.5,0.5 1.5,0.5 1.5,1.5");
  assert.equal(pathPoints([]), "");
});

test("labels and unreachable text carry the code and the words, not colour", () => {
  assert.equal(endpointLabel({ label: "Regal A", layoutCode: "110/1/1/1" }), "Regal A (110/1/1/1)");
  assert.equal(endpointLabel({ label: "Regal A", layoutCode: "" }), "Regal A");
  assert.equal(unreachableText({ label: "Regal A", layoutCode: "110/1/1/1" }), "Regal A (110/1/1/1): nicht erreichbar");
  assert.equal(unreachableMarkerBox({ minX: 1, minY: 2, maxX: 4, maxY: 3 }).width, 3.2);
});
