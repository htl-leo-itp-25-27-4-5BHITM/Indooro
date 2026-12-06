"""`BASELINE.md`: the report of the baseline run plus one history row per revision (design D7, D10)."""
from __future__ import annotations

from pathlib import Path
from typing import List

BEGIN, END = "<!-- baseline-report:begin -->", "<!-- baseline-report:end -->"
HEAD = ("# Benchmark baseline\n\n"
        "SIMULATED: model prediction on synthetic recordings, not a measurement of the real system.\n\n"
        "`baseline.json` is changed only by `simlab benchmark baseline --from RESULT --reason TEXT` in a reviewed commit "
        "(the revision then increases by one). History:\n\n"
        "| revision | reason | corpus | suites | strategies |\n|---|---|---|---|---|\n")


def update(path: Path, revision: int, reason: str, corpus_sha: str, suites: List[str], strategies: List[str], report_md: str) -> None:
    rows: List[str] = []
    if path.is_file():
        for line in path.read_text(encoding="utf-8").splitlines():
            if line.startswith("| ") and line[2:3].isdigit():
                rows.append(line)
    safe = reason.replace("|", "/").replace("\n", " ")
    rows.append(f"| {revision} | {safe} | `{corpus_sha[:12]}` | {', '.join(suites)} | {', '.join(strategies)} |")
    text = HEAD + "\n".join(rows) + "\n\n" + BEGIN + "\n" + report_md.rstrip() + "\n" + END + "\n"
    path.write_text(text, encoding="utf-8", newline="\n")
