import assert from "node:assert/strict";
import test from "node:test";
import { formatDate, formatDateTime, formatEuro, formatMetres, formatNumber, formatPercent, formatShare, formatTime, keepUnits, localizeDecimals } from "./format";

test("numbers use the decimal comma and de-AT grouping", () => {
  assert.equal(formatNumber(63.3, 1), "63,3");
  assert.equal(formatNumber(8, 1), "8,0");
  assert.equal(formatNumber(12345.6, { min: 0, max: 1 }), "12\u00a0345,6");
  assert.equal(formatNumber(1234), "1\u00a0234");
  assert.equal(formatNumber(Number.NaN), "–");
});

test("percent, share, metres and euro carry a non-breaking space before the unit", () => {
  assert.equal(formatPercent(63.3), "63,3\u00a0%");
  assert.equal(formatPercent(25), "25\u00a0%");
  assert.equal(formatShare(0.633), "63,3\u00a0%");
  assert.equal(formatMetres(8), "8,0\u00a0m");
  assert.equal(formatMetres(12.54, 2), "12,54\u00a0m");
  assert.equal(formatEuro(1.5), "1,50\u00a0€");
  assert.equal(formatEuro(null), "–");
  assert.equal(formatEuro(undefined, "kein Preis"), "kein Preis");
});

test("dates are de-AT and fall back for a missing or invalid value", () => {
  assert.equal(formatDate("2026-12-18T12:00:00Z").includes("2026"), true);
  assert.match(formatDateTime("2026-12-18T12:00:00Z"), /^\d{1,2}\.\d{1,2}\.2026, \d{2}:\d{2}:\d{2}$/);
  assert.match(formatTime("2026-12-18T12:00:00Z"), /^\d{2}:\d{2}$/);
  assert.equal(formatDateTime("not a date"), "–");
  assert.equal(formatDateTime(null, "offen"), "offen");
  assert.equal(formatDate(undefined), "–");
});

test("localizeDecimals converts decimals with a unit and leaves codes and identifiers alone", () => {
  assert.equal(localizeDecimals("4 von 10 begehbaren Zellen (63.3 %) haben weniger als 3 Beacons im Radius 8.0 m (erlaubt: 25.0 %)."), "4 von 10 begehbaren Zellen (63,3 %) haben weniger als 3 Beacons im Radius 8,0 m (erlaubt: 25,0 %).");
  assert.equal(localizeDecimals("Bereich B1 (x 1.5 bis 3.0 m, y 2.5 bis 4.0 m)"), "Bereich B1 (x 1,5 bis 3,0 m, y 2,5 bis 4,0 m)");
  assert.equal(localizeDecimals("Produkt 7 hat einen layoutCode (3.2.1), der kein Regal trifft."), "Produkt 7 hat einen layoutCode (3.2.1), der kein Regal trifft.");
  assert.equal(localizeDecimals("Version 1.2 ist aktiv"), "Version 1.2 ist aktiv");
});

test("keeps a number and its unit on one line", () => {
  assert.equal(keepUnits("Kürbiskernöl g.g.A. 0,5 l"), "Kürbiskernöl g.g.A. 0,5\u00a0l");
  assert.equal(keepUnits("Eier 10 Stück, Typ 2 mild"), "Eier 10\u00a0Stück, Typ 2 mild");
});
