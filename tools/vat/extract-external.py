#!/usr/bin/env python3
"""Business terms of the rules outside the repository, for gen-vat-relevance.py.

The schematron rules of Peppol BIS Billing 3.1.0 (with the EN 16931 1.3.17 rules it ships) and of Factur-X 1.10 are
not part of the repository. This tool reads them from the documentation folder (landrix-einvoice-docs, see its
INHALT.md) and writes tools/vat/external-rules.json: per rule identifier only the business terms it concerns and
the source, no rule text. The terms come from

  - the BT and BG numbers in the rule text (Peppol and Factur-X schematron);
  - the Peppol syntax binding (structure/syntax of the Peppol repository, tag 3.1.0): the terms of the element
    that names the rule;
  - for the Factur-X asserts FX-SCH-A-... the path the assert checks (tools/syntaxmodel/cii-cards.json and
    cii-codes.json) and the identifier of that path in the Factur-X 1.10.0 field table; an assert on an
    extension field (BT-X-..., BG-X-...) names no term of EN 16931 and is marked "extension";
  - the Factur-X reports FX-SCH-R-... (warnings that an element, element variant or attribute is not used in the
    profile) name no term and are marked "unused"; a report with another text stops the tool;
  - for a rule without terms that the repository's schematron files do not hold, the path it checks (rule context
    and test without namespace prefixes, no rule text), from which gen-vat-relevance.py takes its finding group.

gen-vat-relevance.py uses these terms only for identifiers that no versioned source knows. Run it again for a new
Peppol or Factur-X release; the SHA-256 of every input is recorded.
"""

import argparse
import glob
import hashlib
import importlib.util
import io
import json
import os
import re
import sys
import xml.etree.ElementTree as ET

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "tools", "vat", "external-rules.json")
DOCS = os.path.join(os.path.dirname(ROOT), "landrix-einvoice-docs")
PEPPOL = "Peppol BIS Billing 3.1.0"
PEPPOL_SCH = ["PEPPOL-EN16931-UBL.sch", "CEN-EN16931-UBL.sch"]
PEPPOL_STRUCTURE = "structure-syntax"
PEPPOL_DOCS = ["ubl-invoice.xml", "ubl-creditnote.xml"]
FACTURX = os.path.join("zugferd26-facturx1010", "zugferd26de")
FACTURX_SCH = "Schema/*/FACTUR-X_*.sch"
FACTURX_TABLE = os.path.join("Dokumentation", "1_FACTUR-X 1.10.0 - EN FR.xlsx")
# the schematron rules in the repository (their path comes from there)
SCHEMATRON = os.path.join(ROOT, "external", "landrix-xml", "tests", "data", "schematron", "rules")
CII_CARDS = os.path.join(ROOT, "tools", "syntaxmodel", "cii-cards.json")
CII_CODES = os.path.join(ROOT, "tools", "syntaxmodel", "cii-codes.json")


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        h.update(f.read())
    return h.hexdigest()


def terms_in(text):
    return set(re.findall(r"\b(B[TG]-\d+)\b", text))


def sch_rules(path):
    """ID -> terms named in the assert texts of a schematron file."""
    s = re.sub(r"<!--.*?-->", "", io.open(path, encoding="utf-8").read(), flags=re.S)
    rules = {}
    for m in re.finditer(r"<(?:sch:)?assert\b([^>]*)>(.*?)</(?:sch:)?assert>", s, re.S):
        idm = re.search(r'\bid="([^"]+)"', m.group(1))
        if idm:
            rules.setdefault(idm.group(1), set()).update(terms_in(re.sub(r"<[^>]+>", " ", m.group(2))))
    return rules


def sch_paths(path):
    """ID -> rule context and test of each assert of a schematron file, without namespace prefixes (the subject of
    a rule that names no term, for the finding groups)."""
    s = re.sub(r"<!--.*?-->", "", io.open(path, encoding="utf-8").read(), flags=re.S)
    paths = {}
    for rm in re.finditer(r"<(?:sch:)?rule\b([^>]*)>(.*?)</(?:sch:)?rule>", s, re.S):
        cm = re.search(r'\bcontext="([^"]*)"', rm.group(1))
        for m in re.finditer(r"<(?:sch:)?assert\b([^>]*)>", rm.group(2)):
            idm = re.search(r'\bid="([^"]+)"', m.group(1))
            tm = re.search(r'\btest="([^"]*)"', m.group(1))
            if idm and cm and idm.group(1) not in paths:
                paths[idm.group(1)] = compact_path(cm.group(1) + " " + (tm.group(1) if tm else ""))
    return paths


def compact_path(path):
    path = path.replace("&quot;", '"').replace("&apos;", "'").replace("&lt;", "<").replace("&gt;", ">")
    return " ".join(re.sub(r"\b[a-z]+:(?=[A-Za-z*])", "", path.replace("&amp;", "&")).split())


UNUSED_TEXT = re.compile(r"^(Element|Element variant|Attribute) .* marked as not used in the given context\.$")


def sch_reports(path):
    """ID -> no terms for the reports of a Factur-X schematron file, which all say that a part is not used in the
    profile."""
    s = re.sub(r"<!--.*?-->", "", io.open(path, encoding="utf-8").read(), flags=re.S)
    rules = {}
    for m in re.finditer(r"<(?:sch:)?report\b([^>]*)>(.*?)</(?:sch:)?report>", s, re.S):
        rid = re.search(r'\bid="([^"]+)"', m.group(1)).group(1)
        text = " ".join(re.sub(r"<[^>]+>", " ", m.group(2)).split())
        if not UNUSED_TEXT.match(text):
            raise SystemExit("extract-external: %s: report %s does not say 'not used': %s" % (path, rid, text))
        rules[rid] = set()
    return rules


def local(e):
    return e.tag.split("}")[-1]


def binding_rules(folder, doc):
    """Rule -> terms of the Peppol syntax binding: the terms of the element (or attribute) that references the
    rule. An element without terms gives none (its ancestors' groups would name details the rule does not
    check)."""
    rules = {}

    def visit(node):
        tag = local(node)
        if tag == "Include":
            visit(ET.parse(os.path.join(folder, node.text.strip())).getroot())
            return
        if tag in ("Element", "Attribute"):
            kids = list(node)
            own = set()
            for k in kids:
                if local(k) == "Reference" and k.get("type") == "BUSINESS_TERM":
                    own |= terms_in(k.text or "")
            for k in kids:
                if local(k) == "Reference" and k.get("type") == "RULE":
                    rules.setdefault(k.text.strip(), set()).update(own)
        for ch in node:
            visit(ch)

    visit(ET.parse(os.path.join(folder, doc)).getroot())
    return rules


def field_rows(table):
    """CII path -> identifiers of every row of the Factur-X field table with that path (several rows share a
    path: allowance and charge, VAT and local tax registration, ...), and identifier -> business term name."""
    spec = importlib.util.spec_from_file_location("fieldmap", os.path.join(ROOT, "tools", "fieldmap", "fieldmap.py"))
    fieldmap = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(fieldmap)
    manifest = json.load(io.open(os.path.join(ROOT, "tools", "fieldmap", "manifest.json"), encoding="utf-8"))
    if sha256(table) != manifest["table"]["sha256"]:
        sys.exit("extract-external: the field table differs from tools/fieldmap/manifest.json")
    spec = manifest["table"]
    sheets = fieldmap.read_xlsx(table, set(spec["sheets"].values()))
    paths = {}
    names = {}
    for prof in fieldmap.PROFILES:
        rows = sheets[spec["sheets"][prof]]
        head = rows[spec["header_row"]]
        ci = {h.strip(): i for i, h in enumerate(head) if h}
        i_xp = [i for i, h in enumerate(head) if h.startswith("Xpath")][-1]
        for r in rows[spec["header_row"] + 1:]:
            r = r + [""] * (len(head) - len(r))
            rid = r[ci["ID"]].strip()
            names.setdefault(rid, " ".join(r[ci["Business Term"]].split()))
            for xp in (r[i_xp] or "").split("\n"):
                xp = xp.strip()
                if xp.startswith("/rsm:") and rid and rid not in paths.setdefault(xp, []):
                    paths[xp].append(rid)
    return paths, names


# The conditions of cii-cards.json and cii-codes.json that tell rows of the same path apart, as a test on the
# identifier and on the name of its business term (the name of the main row, e.g. BT-31 for BT-31-0). A charge
# can be a non-VAT tax (EXTENDED); a reason code from list 5153 (ListID5153) names that tax.
DOCUMENT_TERMS = {"50": ["BT-17"], "130": ["BT-18"], "916": ["BG-24", "BT-122", "BT-123", "BT-124", "BT-125"]}


def matches(cond, rid, name):
    name = name.lower()
    if cond == "Charge":
        return "charge" in name or "non-vat tax" in name
    if cond == "ListID5153":
        return "non-vat tax" in name
    if cond == "NoListID":
        return "non-vat tax" not in name
    if cond == "Allowance":
        return "discount" in name or "allowance" in name
    if cond == "SchemeVA":
        return "vat" in name
    if cond == "SchemeFC":
        return "vat" not in name
    if cond == "TaxCurrency":
        return "accounting currency" in name
    if cond == "InvoiceCurrency":
        return "accounting currency" not in name
    m = re.match(r"(?:Norm)?Document(\d+)$", cond)
    if m:
        return base_id(rid) in DOCUMENT_TERMS[m.group(1)]
    return True


def base_id(rid):
    m = re.match(r"(B[TG]-(?:X-)?\d+)", rid)
    return m.group(1) if m else rid


def path_terms(path, conds, paths, names):
    """Terms of a CII path and whether it is an extension field: the identifiers of the path (or of its nearest
    ancestor in the table), narrowed by the conditions of the rule; an extension identifier (BT-X-..., BG-X-...)
    names no EN 16931 term. A path starting with // matches every table path ending with it."""
    if path.startswith("//"):
        tail = path[1:]
        cands = [p for p in paths if p.endswith(tail)]
    else:
        cands = [path]
    result = set()
    ids = []
    for p in cands:
        while p and p not in paths:
            p = p.rsplit("/", 1)[0] if "/" in p else ""
        if not p:
            continue
        rows = paths[p]
        for cond in conds:
            kept = [i for i in rows if matches(cond, i, names.get(base_id(i), names.get(i, "")))]
            if kept:
                rows = kept
        ids += rows
        for i in rows:
            result |= terms_in(i)
    return result, bool(ids) and all(re.match(r"B[TG]-X-", i) for i in ids)


def facturx_asserts(paths, names):
    """FX-SCH-A-... -> terms of the checked path (cardinality and code asserts), and the identifiers whose
    paths are all extension fields."""
    rules = {}
    ext = {}

    def take(rid, path, conds):
        terms, extension = path_terms(path, conds, paths, names)
        rules.setdefault(rid, set()).update(terms)
        ext[rid] = ext.get(rid, True) and extension

    for r in json.load(io.open(CII_CARDS, encoding="utf-8"))["rules"]:
        if r[0].startswith("FX-SCH-A-"):
            conds = [c[0] for c in r[3]] + ([r[6]] if r[6] else [])
            take(r[0], r[2].rstrip("/") + "/" + r[5], conds)
    for r in json.load(io.open(CII_CODES, encoding="utf-8"))["rules"]:
        if r[1].startswith("FX-SCH-A-"):
            take(r[1], r[2], [c[0] for c in r[3]])
    return rules, set(rid for rid, e in ext.items() if e)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--docs", default=DOCS, help="landrix-einvoice-docs folder")
    ap.add_argument("--check", action="store_true", help="fail when tools/vat/external-rules.json is out of date")
    args = ap.parse_args()
    sources = []
    rules = {}

    def add(found, source):
        for rid, terms in found.items():
            r = rules.setdefault(rid, {"source": source, "terms": set()})
            r["terms"] |= terms

    def note(path, title):
        sources.append({"title": title, "file": os.path.relpath(path, args.docs).replace(os.sep, "/"),
                        "sha256": sha256(path)})

    peppol = os.path.join(args.docs, PEPPOL)
    xpaths = {}
    for name in PEPPOL_SCH:
        path = os.path.join(peppol, name)
        note(path, "Peppol BIS Billing 3.1.0 schematron")
        add(sch_rules(path), "Peppol BIS Billing 3.1.0")
        for rid, xp in sch_paths(path).items():
            xpaths.setdefault(rid, xp)
    folder = os.path.join(peppol, PEPPOL_STRUCTURE)
    for doc in PEPPOL_DOCS:
        note(os.path.join(folder, doc), "Peppol BIS Billing 3.1.0 syntax binding (tag 3.1.0, commit 35f81dfd97a0)")
        add(binding_rules(folder, doc), "Peppol BIS Billing 3.1.0")
    for part in sorted(glob.glob(os.path.join(folder, "part", "*.xml"))):
        note(part, "Peppol BIS Billing 3.1.0 syntax binding (tag 3.1.0, commit 35f81dfd97a0)")
    facturx = os.path.join(args.docs, FACTURX)
    for path in sorted(glob.glob(os.path.join(facturx, FACTURX_SCH))):
        note(path, "Factur-X 1.10.0 schematron")
        add(sch_rules(path), "Factur-X 1.10.0")
        for rid, xp in sch_paths(path).items():
            xpaths.setdefault(rid, xp)
        unused = sch_reports(path)
        add(unused, "Factur-X 1.10.0")
        for rid in unused:
            rules[rid]["unused"] = True
    table = os.path.join(facturx, FACTURX_TABLE)
    note(table, "Factur-X 1.10.0 field table")
    fx, extension = facturx_asserts(*field_rows(table))
    add(fx, "Factur-X 1.10.0")
    for rid in extension:
        rules[rid]["extension"] = True

    head = {"comment": "GENERATED by tools/vat/extract-external.py from the files under sources (folder "
                       "landrix-einvoice-docs); per rule the business terms it concerns, no rule text. Input of "
                       "tools/vat/gen-vat-relevance.py for identifiers no versioned source knows.",
            "sources": sources}
    lines = ["{"]
    for k, v in head.items():
        lines.append("  %s: %s," % (json.dumps(k), json.dumps(v, indent=None)))
    lines.append('  "rules": {')
    ids = sorted(rules)
    known = set()
    for name in sorted(os.listdir(SCHEMATRON)):
        if name.endswith(".xml"):
            known |= set(re.findall(r'<assert id="([^"]+)"', io.open(os.path.join(SCHEMATRON, name),
                                                                        encoding="utf-8").read()))
    for i, rid in enumerate(ids):
        r = rules[rid]
        terms = sorted(r["terms"], key=lambda t: (t[:2], int(t[3:])))
        rec = {"source": r["source"], "terms": terms}
        if r.get("extension"):
            rec["extension"] = True
        if r.get("unused"):
            rec["unused"] = True
        elif not terms and rid in xpaths and rid not in known:
            rec["path"] = xpaths[rid]
        lines.append("    %s: %s%s" % (json.dumps(rid), json.dumps(rec),
                                       "," if i < len(ids) - 1 else ""))
    lines += ["  }", "}"]
    text = "\n".join(lines) + "\n"
    if args.check:
        old = io.open(OUT, encoding="utf-8", newline="").read() if os.path.isfile(OUT) else ""
        if old != text:
            print("extract-external: %s is out of date" % os.path.relpath(OUT, ROOT))
            return 1
        print("extract-external: up to date (%d rules)" % len(rules))
        return 0
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    json.load(io.open(OUT, encoding="utf-8"))
    print("extract-external: %d rules from %d files, %d without terms" % (
        len(rules), len(sources), sum(1 for r in rules.values() if not r["terms"])))
    return 0


if __name__ == "__main__":
    sys.exit(main())
