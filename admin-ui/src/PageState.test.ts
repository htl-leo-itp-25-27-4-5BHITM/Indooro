import assert from "node:assert/strict";
import test from "node:test";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { ApiClientError, SESSION_REDIRECT_MESSAGE } from "./api/client";
import { describeError, ErrorState } from "./PageState";
import { describeReadinessError } from "./readiness";
import { describeIndexError } from "./searchIndex";
import { describeOfferError } from "./offers";

const expired = new ApiClientError("unauthorized", null, SESSION_REDIRECT_MESSAGE);
const render = (error: unknown) =>
  renderToStaticMarkup(createElement(ErrorState, { message: describeError(error), title: "Stores konnten nicht geladen werden", onRetry: () => {} }));

test("an expired session offers a new sign-in instead of a retry", () => {
  const html = render(expired);
  assert.match(html, /Sitzung abgelaufen<\/h2>/);
  assert.match(html, /Neu anmelden/);
  assert.doesNotMatch(html, /Erneut versuchen/);
});

test("a real network error keeps the connection message and the retry", () => {
  const html = render(new ApiClientError("network", null, "Verbindung fehlgeschlagen."));
  assert.match(html, /Verbindung zum Server ist unterbrochen/);
  assert.match(html, /Erneut versuchen/);
  assert.doesNotMatch(html, /Neu anmelden/);
});

test("pages with their own error mapping pass the expired session on", () => {
  assert.equal(describeReadinessError(expired).message, SESSION_REDIRECT_MESSAGE);
  assert.equal(describeIndexError(expired, "load").message, SESSION_REDIRECT_MESSAGE);
  assert.equal(describeOfferError(expired), SESSION_REDIRECT_MESSAGE);
});
