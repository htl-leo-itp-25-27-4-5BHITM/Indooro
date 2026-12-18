import assert from "node:assert/strict";
import { test } from "node:test";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { ConfirmDialogView, confirmDialog, confirmThen, splitConfirmText } from "./ConfirmDialog.tsx";

const view = (options: Parameters<typeof ConfirmDialogView>[0]["options"]) => renderToStaticMarkup(createElement(ConfirmDialogView, { options, onResult: () => undefined }));

test("dialog is a labelled modal with title, body and two named buttons", () => {
  const html = view({ title: "Beacon B-1 archivieren?", body: "Die aktive Zuweisung wird dabei beendet.", confirmLabel: "Archivieren", danger: true });
  assert.match(html, /^<dialog class="confirm-dialog" aria-modal="true" aria-labelledby="[^"]+-title" aria-describedby="[^"]+-body">/);
  assert.match(html, /<h2 id="[^"]+-title">Beacon B-1 archivieren\?<\/h2>/);
  assert.match(html, /<p id="[^"]+-body">Die aktive Zuweisung wird dabei beendet\.<\/p>/);
  assert.match(html, /<button type="button" class="button">Abbrechen<\/button>/);
  assert.match(html, /<button type="button" class="button danger-button">Archivieren<\/button>/);
});

test("a non-destructive confirmation uses the primary style and omits the empty body", () => {
  const html = view({ title: "Store freigeben?", confirmLabel: "Freigeben" });
  assert.match(html, /<button type="button" class="button primary">Freigeben<\/button>/);
  assert.doesNotMatch(html, /aria-describedby|<p/);
});

test("without a mounted host nothing is confirmed", async () => {
  assert.equal(await confirmDialog({ title: "Löschen?", confirmLabel: "Löschen", danger: true }), false);
});

test("confirmThen does not run the action without a confirmation", async () => {
  let ran = false;
  await confirmThen("Löschen? Sicher.", "Löschen", () => { ran = true; });
  assert.equal(ran, false);
});

test("splitConfirmText takes the first line, else the first question, as the title", () => {
  assert.deepEqual(splitConfirmText("Alias a auf b umschalten?\nBisher: x.\nEs wird kein Index gelöscht."), { title: "Alias a auf b umschalten?", body: "Bisher: x.\nEs wird kein Index gelöscht." });
  assert.deepEqual(splitConfirmText("Diesen Entwurf veröffentlichen? Die mobile Ansicht verwendet danach diese Version."), { title: "Diesen Entwurf veröffentlichen?", body: "Die mobile Ansicht verwendet danach diese Version." });
  assert.deepEqual(splitConfirmText("Neues Layout starten?"), { title: "Neues Layout starten?" });
  assert.deepEqual(splitConfirmText("A freigeben? Der Markt erscheint sofort.\n\nBlockierende Befunde: 2\nx"), { title: "A freigeben?", body: "Der Markt erscheint sofort.\n\nBlockierende Befunde: 2\nx" });
});
