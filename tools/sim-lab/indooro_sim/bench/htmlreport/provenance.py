"""The single place that turns the origin of a result into label text, and the only emitter of `<figure>` and `<table>`.

Standard library only; no import from `indooro_sim.bench` (so another report can adopt it later).
"""
from __future__ import annotations

import html
from dataclasses import dataclass
from html.parser import HTMLParser
from typing import List, Optional, Sequence

ORIGINS = ("simulated", "external", "measured")

SIMULATED_TEXT = "SIMULATED: model prediction on synthetic recordings, not a measurement of the real system."
SIMULATED_DE = "Modellprognose, keine Messung"
_TEXT = {
    "simulated": SIMULATED_TEXT,
    "external": "EXTERNAL: public dataset {dataset}, not recorded by the team.",
    "measured": "MEASURED: as declared in the input file; this tool does not verify how the data was recorded.",
}


class MissingProvenance(ValueError):
    """A figure, table or SVG builder was called without a provenance value."""


@dataclass(frozen=True)
class Provenance:
    origin: str
    label_text: str          # banner text from the table above
    short_text: str          # drawn into every SVG
    suite: str
    corpus_sha8: str
    dataset: Optional[str] = None
    result_label: str = ""   # the `label` field of the result, printed next to label_text

    @property
    def word(self) -> str:
        return self.origin.upper()


def make(origin: str, suite: str, corpus_sha256: str, result_label: str = "", dataset: Optional[str] = None) -> Provenance:
    if origin not in ORIGINS:
        raise ValueError(f"unknown origin {origin!r}")
    name = dataset if dataset else "(name not given)"
    text = _TEXT[origin].format(dataset=name)
    sha8 = corpus_sha256[:8]
    short = f"{origin.upper()} | corpus {sha8} | {suite}"
    return Provenance(origin, text, short, suite, sha8, dataset, result_label)


def require(prov: object) -> Provenance:
    if not isinstance(prov, Provenance):
        raise MissingProvenance("a figure, table or SVG needs a Provenance value")
    return prov


def esc(value: object) -> str:
    return html.escape(str(value), quote=True)


def badge(prov: Provenance) -> str:
    """Text plus a shape (not colour alone): square = simulated, diamond = external, circle = measured."""
    shape = {"simulated": "■", "external": "◆", "measured": "●"}[prov.origin]
    return f'<span class="badge" data-origin="{esc(prov.origin)}">{shape} {esc(prov.short_text)}</span>'


def figure(svg_markup: str, caption: str, prov: Provenance, fig_id: str) -> str:
    """The only function that emits `<figure>`. `svg_markup` must come from `svg.py` (it carries the label itself)."""
    p = require(prov)
    if 'data-origin="' + p.origin + '"' not in svg_markup:
        raise MissingProvenance("the SVG does not carry the origin of this report")
    return (f'<figure id="{esc(fig_id)}" data-origin="{esc(p.origin)}">\n{svg_markup}\n'
            f'<figcaption>{badge(p)} {esc(caption)}</figcaption>\n</figure>')


def table(caption: str, header: Sequence[str], rows: Sequence[Sequence[object]], prov: Provenance, table_id: str = "") -> str:
    """The only function that emits `<table>`. All cells are escaped here."""
    p = require(prov)
    head = "".join(f'<th scope="col">{esc(h)}</th>' for h in header)
    body = "\n".join("<tr>" + "".join(f"<td>{esc(c)}</td>" for c in r) + "</tr>" for r in rows)
    ident = f' id="{esc(table_id)}"' if table_id else ""
    return (f'<table{ident} data-origin="{esc(p.origin)}">\n<caption>{badge(p)} {esc(caption)}</caption>\n'
            f"<thead><tr>{head}</tr></thead>\n<tbody>\n{body}\n</tbody>\n</table>")


class _Checker(HTMLParser):
    def __init__(self, origin: str):
        super().__init__(convert_charrefs=True)
        self.origin = origin
        self.problems: List[str] = []
        self._svg_depth = 0
        self._svg_text: List[str] = []
        self._svg_attrs: dict = {}
        self._in_text = False
        self.counts = {"figure": 0, "svg": 0, "table": 0}

    def _check(self, tag: str, attrs: dict) -> None:
        got = attrs.get("data-origin")
        ident = attrs.get("id") or attrs.get("aria-label") or ""
        if got is None:
            self.problems.append(f"<{tag}> without data-origin ({ident})")
        elif got != self.origin:
            self.problems.append(f"<{tag}> has data-origin {got!r}, expected {self.origin!r} ({ident})")

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if tag in self.counts:
            self.counts[tag] += 1
            self._check(tag, a)
        if tag == "svg":
            self._svg_depth += 1
            self._svg_text = []
            self._svg_attrs = a
        elif tag == "text" and self._svg_depth:
            self._in_text = True
        elif "data-origin" in a and a["data-origin"] != self.origin:
            self.problems.append(f"<{tag}> has foreign data-origin {a['data-origin']!r}")

    def handle_endtag(self, tag):
        if tag == "text":
            self._in_text = False
        elif tag == "svg" and self._svg_depth:
            self._svg_depth -= 1
            text = " ".join(self._svg_text)
            if self.origin.upper() not in text:
                self.problems.append(f"<svg> lacks the visible origin text ({self._svg_attrs.get('aria-label', '')})")
            for other in ORIGINS:
                if other != self.origin and other.upper() in text:
                    self.problems.append(f"<svg> contains the foreign origin {other.upper()}")

    def handle_data(self, data):
        if self._in_text:
            self._svg_text.append(data)


def check_provenance(markup: str, origin: str) -> List[str]:
    """Problems found in finished HTML (empty list = fine). Used before writing the file (exit 3)."""
    c = _Checker(origin)
    c.feed(markup)
    c.close()
    if c.counts["figure"] == 0 and c.counts["table"] == 0:
        c.problems.append("no figure and no table found")
    return c.problems
