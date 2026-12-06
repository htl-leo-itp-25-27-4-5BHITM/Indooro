"""Document skeleton, CSS and the one entry point `build_report` (design D1, D6, D7)."""
from __future__ import annotations

from pathlib import Path
from typing import Optional, Union

from .. import corpus as C
from . import provenance as P, sections as X
from .epochs import collect
from .load import InputError, Loaded, load_doc

CSP = "default-src 'none'; style-src 'unsafe-inline'"
CSS = """
:root{--bg:#ffffff;--ink:#1a1a1a;--muted:#555555;--line:#c8c8c8;--panel:#f4f4f4;--alarm:#b00020;--warn:#7a5200}
@media (prefers-color-scheme: dark){:root{--bg:#161616;--ink:#ececec;--muted:#b0b0b0;--line:#444444;--panel:#222222;--alarm:#ff7a8a;--warn:#e0b050}}
body{margin:0;padding:16px;background:var(--bg);color:var(--ink);font:15px/1.5 system-ui,-apple-system,"Segoe UI",Roboto,Helvetica,Arial,sans-serif}
main{max-width:960px;margin:0 auto}
h1{font-size:1.5rem;margin:.2em 0}h2{font-size:1.25rem;margin-top:1.6em;border-bottom:1px solid var(--line)}h3{font-size:1.05rem}
.banner{border:2px solid var(--ink);padding:12px 16px;background:var(--panel)}
.alarm{color:var(--alarm);font-weight:bold}.warn{color:var(--warn)}.note{color:var(--muted);font-size:.9rem}
.badge{display:inline-block;border:1px solid var(--ink);padding:0 6px;font-size:.8rem;font-weight:bold;white-space:nowrap}
figure{margin:1em 0;overflow-x:auto}figure svg{max-width:100%;height:auto}figcaption{font-size:.9rem;color:var(--muted)}
table{border-collapse:collapse;width:100%;font-size:.85rem;margin:.5em 0}caption{text-align:left;font-size:.85rem;color:var(--muted);padding:4px 0}
th,td{border:1px solid var(--line);padding:3px 6px;text-align:left;vertical-align:top;overflow-wrap:anywhere}th{background:var(--panel)}
details{margin:.4em 0;overflow-x:auto}summary{cursor:pointer}code{overflow-wrap:anywhere}nav ul{padding-left:1.2em}
@page{size:A4;margin:14mm}@media print{body{padding:0;font-size:11pt}figure,table,.banner{break-inside:avoid}details>summary{display:none}}
"""
NAV = (("sec-headline", "Headline"), ("sec-differences", "Strategy differences"), ("sec-distribution", "Error distribution and zones"),
       ("sec-calibration", "Calibration"), ("exploratory", "Exploratory cells, warnings, audit"), ("sec-identity", "Run identity"),
       ("sec-limits", "What this report does not show"))


class SelfCheckError(RuntimeError):
    """The finished HTML failed the provenance self-check (exit 3, nothing is written)."""


def build_report(result: Union[dict, Loaded], replay_dir: Optional[Union[str, Path]] = None, run_json: Optional[dict] = None,
                 corpus: Optional[Union[str, Path]] = None, title: Optional[str] = None) -> str:
    ld = result if isinstance(result, Loaded) else load_doc(result)
    if run_json is not None and (not isinstance(run_json, dict) or run_json.get("schema") != "indooro-benchmark-run/1"):
        raise InputError("run.json is not an indooro-benchmark-run/1 document")
    data, notes = None, []
    if replay_dir is not None:
        try:
            manifest = C.load_manifest(Path(corpus) if corpus else None)
        except C.CorpusError as e:
            raise InputError(str(e)) from e
        data, notes = collect(ld.doc, Path(replay_dir), manifest)
    heading = title if title else f"Positioning benchmark report: suite {ld.doc['suite']}"
    nav = '<nav aria-label="Sections"><ul>' + "".join(f'<li><a href="#{i}">{P.esc(t)}</a></li>' for i, t in NAV) + "</ul></nav>"
    body = "\n".join([X.banner(ld, heading), nav, X.headline(ld), X.differences(ld), X.distribution(ld, data, notes), X.calibration(ld),
                      X.exploratory(ld), X.identity_and_limits(ld, run_json)])
    html = (f'<!doctype html>\n<html lang="en">\n<head>\n<meta charset="utf-8">\n<meta name="viewport" content="width=device-width, initial-scale=1">\n'
            f'<meta http-equiv="Content-Security-Policy" content="{P.esc(CSP)}">\n<title>{P.esc(heading)}</title>\n<style>{CSS}</style>\n</head>\n'
            f'<body data-origin="{P.esc(ld.prov.origin)}">\n<main>\n{body}\n</main>\n</body>\n</html>\n')
    problems = P.check_provenance(html, ld.prov.origin)
    if problems:
        raise SelfCheckError("provenance self-check failed: " + "; ".join(problems[:5]))
    return html
