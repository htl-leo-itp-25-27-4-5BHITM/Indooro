#!/usr/bin/env python3
"""Derive compound word candidates from the committed demo catalogue (EP-110, design D7).

A helper for the person who maintains backend/indooro_server/src/test/resources/search-quality/compound-parts.csv.
It reads only committed files, writes nothing and always exits with 0 (a report, not a gate; the gate is the
Java test CompoundWordListTest). Python 3 standard library only, no network.

Section 1: catalogue tokens of 8 or more folded letters that have no fixture line, with the sub-words the
           current word list already emits for them (model of Lucene's dictionary_decompounder,
           only_longest_match=false, sub-word 4..15 letters, never the whole token).
Section 2: fixture lines whose token no longer exists in the catalogue or in the compound-query rows.
"""
import json
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
BACKEND = os.path.join(ROOT, "backend", "indooro_server")
DEMO = os.path.join(ROOT, "demoproducts.ndjson")
EXTRA = os.path.join(BACKEND, "src", "test", "resources", "search-quality", "extra-products.ndjson")
QUERIES = os.path.join(BACKEND, "src", "test", "resources", "search-quality", "queries.csv")
FIXTURE = os.path.join(BACKEND, "src", "test", "resources", "search-quality", "compound-parts.csv")
WORDS = os.path.join(BACKEND, "src", "main", "resources", "opensearch", "compound_words_de.txt")

MIN_WORD, MIN_SUB, MAX_SUB = 8, 4, 15


def fold(text):
    """Like ProductIndexDefinition.normalizeRule: lowercase, umlauts resolved, sharp s to ss."""
    text = text.lower()
    for src, dst in (("ä", "a"), ("ö", "o"), ("ü", "u"), ("ß", "ss")):
        text = text.replace(src, dst)
    return text


def tokens(text):
    """Index tokens, approximated: whitespace split, split on every non letter or digit, plus the catenation of
    the letter parts of a hyphenated word (word_delimiter_graph with catenate_words)."""
    result = []
    for word in text.lower().split():
        raw = [p for p in re.split(r"[^\wäöüß]+", word) if p]
        pieces = [fold(p) for p in raw if re.fullmatch(r"[a-zäöüß]+", p)]
        letters = [p for p in raw if re.fullmatch(r"[a-zäöüß]+", p)]
        result.extend(pieces)
        if len(pieces) > 1:
            # word_delimiter_graph runs before german_normalization: catenate first, fold afterwards
            result.append(fold("".join(letters)))
    return result


def read_lines(path):
    with open(path, encoding="utf-8") as handle:
        return handle.read().splitlines()


def catalogue_names():
    names = []
    for path in (DEMO, EXTRA):
        for line in read_lines(path):
            if not line.strip():
                continue
            node = json.loads(line)
            if "id" in node and "name" in node:
                names.append(node["name"])
    return names


def query_terms(kind):
    terms = []
    for line in read_lines(QUERIES)[1:]:
        parts = line.split(",")
        if len(parts) >= 3 and parts[2].strip() == kind:
            terms.extend(tokens(parts[0]))
    return terms


def word_list():
    return [fold(l.strip()) for l in read_lines(WORDS) if l.strip() and not l.startswith("#")]


def fixture():
    lines = {}
    for line in read_lines(FIXTURE):
        if not line.strip() or line.startswith("#") or line.startswith("token;"):
            continue
        token, parts, source = line.split(";")
        # a piece with the prefix ~ is a left-out segment, not a listed part
        lines[token] = ([p for p in parts.split("|") if not p.startswith("~")], source)
    return lines


def emitted(token, words):
    if len(token) < MIN_WORD:
        return []
    found = []
    for i in range(len(token)):
        for length in range(MIN_SUB, MAX_SUB + 1):
            sub = token[i:i + length]
            if len(sub) == length and sub != token and sub in words and sub not in found:
                found.append(sub)
    return found


def main():
    words = set(word_list())
    lines = fixture() if os.path.exists(FIXTURE) else {}
    catalogue_tokens = set()
    for name in catalogue_names():
        for tok in tokens(name):
            if re.fullmatch(r"[a-z]+", tok) and len(tok) >= MIN_WORD:
                catalogue_tokens.add(tok)
    query_tokens = {t for t in query_terms("compound-query") if re.fullmatch(r"[a-z]+", t) and len(t) >= MIN_WORD}

    print("# Section 1: tokens of %d or more letters without a fixture line (token -> sub-words of the current list)"
          % MIN_WORD)
    for tok in sorted(catalogue_tokens | query_tokens):
        if tok not in lines:
            origin = "catalogue" if tok in catalogue_tokens else "query"
            print("%s;%s;%s" % (tok, "|".join(emitted(tok, words)), origin))
    print()
    print("# Section 2: fixture lines whose token is not in the catalogue or the compound-query rows")
    for tok in sorted(lines):
        if tok not in catalogue_tokens and tok not in query_tokens:
            print(tok)
    return 0


if __name__ == "__main__":
    sys.exit(main())
