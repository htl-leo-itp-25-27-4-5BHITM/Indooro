import assert from "node:assert/strict";
import { test } from "node:test";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { FilterBar, FilterField } from "./FilterBar.tsx";
import { PageHeader } from "./PageHeader.tsx";
import { RowActions } from "./RowActions.tsx";

test("PageHeader puts title, meta and actions in one header and renders no eyebrow", () => {
  const html = renderToStaticMarkup(createElement(PageHeader, { title: "Produkte", meta: "42 Produkte", actions: createElement("button", { type: "button" }, "Neu") }));
  assert.match(html, /^<header class="page-header">/);
  assert.match(html, /<h1>Produkte<\/h1>/);
  assert.match(html, /page-header-meta">42 Produkte</);
  assert.match(html, /page-header-actions"><button type="button">Neu<\/button>/);
  assert.doesNotMatch(html, /eyebrow|<p/);
});

test("PageHeader omits empty slots and supports an h2 inside a page", () => {
  const html = renderToStaticMarkup(createElement(PageHeader, { title: "Layouts", level: 2 }));
  assert.match(html, /<h2>Layouts<\/h2>/);
  assert.doesNotMatch(html, /page-header-meta|page-header-actions/);
});

test("FilterBar is a named search landmark and the label names the control", () => {
  const html = renderToStaticMarkup(createElement(FilterBar, { label: "Produktfilter", action: "/x/", method: "get", actions: createElement("button", { type: "submit" }, "Anwenden"),
    children: createElement(FilterField, { label: "Suche", size: "wide", children: createElement("input", { name: "q" }) }) }));
  assert.match(html, /<form class="filter-bar" role="search" aria-label="Produktfilter" action="\/x\/" method="get">/);
  assert.match(html, /<label class="filter-field filter-field-wide">Suche<input name="q"\/><\/label>/);
  assert.match(html, /filter-bar-actions"><button type="submit">Anwenden<\/button>/);
});

test("FilterBar as div is a labelled group without a form", () => {
  const html = renderToStaticMarkup(createElement(FilterBar, { label: "Filter", as: "div", children: createElement(FilterField, { label: "Status", children: createElement("select") }) }));
  assert.match(html, /^<div class="filter-bar" role="group" aria-label="Filter">/);
  assert.doesNotMatch(html, /<form/);
});

test("RowActions renders the primary action and a menu only when there is one", () => {
  const withMenu = renderToStaticMarkup(createElement(RowActions, { primary: createElement("a", { href: "/d" }, "Details"), menuLabel: "Weitere Aktionen für A", menu: () => createElement("button", { type: "button", className: "danger" }, "Löschen") }));
  assert.match(withMenu, /row-primary"><a href="\/d">Details<\/a>/);
  assert.match(withMenu, /aria-label="Weitere Aktionen für A"/);
  assert.match(withMenu, /Löschen/);
  const without = renderToStaticMarkup(createElement(RowActions, { primary: createElement("a", { href: "/d" }, "Details") }));
  assert.doesNotMatch(without, /row-menu/);
});
