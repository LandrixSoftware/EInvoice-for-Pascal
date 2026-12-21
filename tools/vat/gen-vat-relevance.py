#!/usr/bin/env python3
"""VAT relevance and finding groups of rule findings: proposal and generated unit.

The German VAT administration (BMF letter of 15.10.2025, Rn. 6a, 6b, 35a) tells format errors from business rule
errors and counts a business rule error only when it concerns a mandatory VAT detail of sections 14(4), 14a UStG.
KoSIT and FeRD map those details to the business terms of EN 16931 (tools/vat/ustg-table.json, transcribed from
their table of 25.07.2025). This tool

  --propose   matches the business terms each rule names (the rule text of the schematron rule files, the terms of
              our rule tables) against that table and writes build/vat/proposal.json and proposal.txt, a proposal
              to review; it decides nothing.
  (default)   reads the reviewed decisions (tools/vat/rules.json for the VAT relevance, tools/vat/groups.json
              for the finding groups of plan decision (c2): the subject each rule checks) and writes
              source/LandrixEInvoiceVatRelevance.pas, docs/vat-relevance.md and docs/finding-groups.md.
  --check     fails when an output is out of date or a decision names an unknown rule.

Rule sources (all versioned): the schematron rule files of the LandrixXML submodule
(external/landrix-xml/tests/data/schematron/rules), the rule tables of source/LandrixEInvoiceCheck.pas and
source/LandrixEInvoiceCheckPeppol.pas, the VAT category rules and the own rules of docs/rules.md, the BR-HYBRID
rules of the PDF checker, the Factur-X rules of the generated CII rule units, and tools/vat/external-rules.json
(the business terms of the Peppol and Factur-X rules outside the repository, written by extract-external.py).
"""

import argparse
import hashlib
import io
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
TABLE = os.path.join(ROOT, "tools", "vat", "ustg-table.json")
RULES = os.path.join(ROOT, "tools", "vat", "rules.json")
UNIT = os.path.join(ROOT, "source", "LandrixEInvoiceVatRelevance.pas")
SCHEMATRON = os.path.join(ROOT, "external", "landrix-xml", "tests", "data", "schematron", "rules")
CHECK = os.path.join(ROOT, "source", "LandrixEInvoiceCheck.pas")
CHECK_PEPPOL = os.path.join(ROOT, "source", "LandrixEInvoiceCheckPeppol.pas")
# generated units with the Factur-X rules checked on the CII syntax model
CII_RULES = [os.path.join(ROOT, "source", n) for n in ("LandrixEInvoiceCIICardinalityRules.pas",
                                                      "LandrixEInvoiceCIICodeRules.pas")]
RULES_DOC = os.path.join(ROOT, "docs", "rules.md")
# terms of the Peppol and Factur-X rules outside the repository (tools/vat/extract-external.py)
EXTERNAL = os.path.join(ROOT, "tools", "vat", "external-rules.json")
# reviewed decisions for the finding groups (plan decision (c2))
GROUP_RULES = os.path.join(ROOT, "tools", "vat", "groups.json")
OUT = os.path.join(ROOT, "build", "vat")

# The groups of the EN 16931-1 semantic model and their direct members.
GROUPS = {
    "BG-1": ["BT-21", "BT-22"],
    "BG-2": ["BT-23", "BT-24"],
    "BG-3": ["BT-25", "BT-26"],
    "BG-4": ["BT-27", "BT-28", "BT-29", "BT-30", "BT-31", "BT-32", "BT-33", "BT-34", "BG-5", "BG-6"],
    "BG-5": ["BT-35", "BT-36", "BT-162", "BT-37", "BT-38", "BT-39", "BT-40"],
    "BG-6": ["BT-41", "BT-42", "BT-43"],
    "BG-7": ["BT-44", "BT-45", "BT-46", "BT-47", "BT-48", "BT-49", "BG-8", "BG-9"],
    "BG-8": ["BT-50", "BT-51", "BT-163", "BT-52", "BT-53", "BT-54", "BT-55"],
    "BG-9": ["BT-56", "BT-57", "BT-58"],
    "BG-10": ["BT-59", "BT-60", "BT-61"],
    "BG-11": ["BT-62", "BT-63", "BG-12"],
    "BG-12": ["BT-64", "BT-65", "BT-164", "BT-66", "BT-67", "BT-68", "BT-69"],
    "BG-13": ["BT-70", "BT-71", "BT-72", "BG-14", "BG-15"],
    "BG-14": ["BT-73", "BT-74"],
    "BG-15": ["BT-75", "BT-76", "BT-165", "BT-77", "BT-78", "BT-79", "BT-80"],
    "BG-16": ["BT-81", "BT-82", "BT-83", "BG-17", "BG-18", "BG-19"],
    "BG-17": ["BT-84", "BT-85", "BT-86"],
    "BG-18": ["BT-87", "BT-88"],
    "BG-19": ["BT-89", "BT-90", "BT-91"],
    "BG-20": ["BT-92", "BT-93", "BT-94", "BT-95", "BT-96", "BT-97", "BT-98"],
    "BG-21": ["BT-99", "BT-100", "BT-101", "BT-102", "BT-103", "BT-104", "BT-105"],
    "BG-22": ["BT-106", "BT-107", "BT-108", "BT-109", "BT-110", "BT-111", "BT-112", "BT-113", "BT-114", "BT-115"],
    "BG-23": ["BT-116", "BT-117", "BT-118", "BT-119", "BT-120", "BT-121"],
    "BG-24": ["BT-122", "BT-123", "BT-124", "BT-125"],
    "BG-25": ["BT-126", "BT-127", "BT-128", "BT-129", "BT-130", "BT-131", "BT-132", "BT-133",
              "BG-26", "BG-27", "BG-28", "BG-29", "BG-30", "BG-31"],
    "BG-26": ["BT-134", "BT-135"],
    "BG-27": ["BT-136", "BT-137", "BT-138", "BT-139", "BT-140"],
    "BG-28": ["BT-141", "BT-142", "BT-143", "BT-144", "BT-145"],
    "BG-29": ["BT-146", "BT-147", "BT-148", "BT-149", "BT-150"],
    "BG-30": ["BT-151", "BT-152"],
    "BG-31": ["BT-153", "BT-154", "BT-155", "BT-156", "BT-157", "BT-158", "BT-159", "BG-32"],
    "BG-32": ["BT-160", "BT-161"],
}

VAT_GROUPS = ["S", "Z", "E", "AE", "IC", "G", "O", "AF", "AG", "IG", "IP"]


def members(group):
    """Every business term in a group, nested groups included."""
    result = set()
    for m in GROUPS.get(group, []):
        result.add(m)
        if m.startswith("BG-"):
            result |= members(m)
    return result


def row_terms(row):
    """The terms a table row covers. A group the row lists with none of its own members listed stands for all of
    them (e.g. BG-31 ITEM INFORMATION, BG-23 for the tax amount); a group listed as the heading of members
    (BG-4 SELLER: BT-27, BT-28) covers only those."""
    listed = set(row["terms"])
    covered = set(listed)
    for t in row["terms"]:
        if t.startswith("BG-") and not (listed & members(t)):
            covered |= members(t)
    return covered


def read_text(path):
    return io.open(path, encoding="utf-8").read()


def compact_path(path):
    """An XPath without namespace prefixes and entity escapes, for the path families of the finding groups."""
    path = path.replace("&quot;", '"').replace("&apos;", "'").replace("&lt;", "<").replace("&gt;", ">")
    return re.sub(r"\b[a-z]+:(?=[A-Za-z*])", "", path.replace("&amp;", "&"))


def schematron_rules():
    """ID -> {'flag', 'text', 'path', 'files'} from the schematron rule files; path is the rule context and the
    test of the assert."""
    rules = {}
    for name in sorted(os.listdir(SCHEMATRON)):
        if not name.endswith(".xml"):
            continue
        s = read_text(os.path.join(SCHEMATRON, name))
        for rm in re.finditer(r'<rule context="([^"]*)"[^>]*>(.*?)</rule>', s, re.S):
            for m in re.finditer(r'<assert id="([^"]*)" flag="([^"]*)"[^>]*?test="([^"]*)".*?<text>(.*?)</text>',
                                 rm.group(2), re.S):
                rid, flag, text = m.group(1), m.group(2), re.sub(r"\s+", " ", m.group(4)).strip()
                if not rid:
                    continue
                r = rules.setdefault(rid, {"flag": flag, "text": text, "files": [],
                                           "path": compact_path(rm.group(1) + " " + m.group(3))})
                r["files"].append(name)
    return rules


def table_rules(path):
    """ID -> terms from a rule table of a check unit."""
    rules = {}
    s = read_text(path)
    for m in re.finditer(r"\(ID: '([^']+)';(.*?)Terms: '([^']*)'", s, re.S):
        rules.setdefault(m.group(1), m.group(3))
    # rules the check reports directly, outside the table
    for m in re.finditer(r"Violation\(ADiagnostics, '([^']+)', '([^']*)'", s):
        rules.setdefault(m.group(1), m.group(2))
    return rules


def cii_rules():
    """The BR-FXEXT identifiers the generated CII rule units report."""
    return set(i for p in CII_RULES for i in re.findall(r"'(BR-FXEXT-\d+)'", read_text(p)))


def own_rules():
    """LX-* identifiers of docs/rules.md, without the retired ones."""
    return sorted(set(m.group(1) for m in re.finditer(r"^\| (LX-[A-Z]+-\d+) .*$", read_text(RULES_DOC), re.M)
                      if "retired" not in m.group(0)))


def vat_rule_ids(schematron):
    """The VAT category rule identifiers: those of the schematron files plus the names Factur-X 1.10 and
    CEN 1.3.17 use (IG, IP) and BR-FXEXT-xx-01."""
    ids = set()
    for rid in schematron:
        m = re.match(r"BR-(S|Z|E|AE|IC|G|O|AF|AG)-(\d\d)$", rid)
        if m:
            ids.add(rid)
            if m.group(1) in ("AF", "AG"):
                ids.add("BR-%s-%s" % ("IG" if m.group(1) == "AF" else "IP", m.group(2)))
    for g in VAT_GROUPS:
        ids.add("BR-FXEXT-%s-01" % g)
    return ids


def terms_in(text):
    return set(re.findall(r"\b(B[TG]-\d+)\b", text))


def propose():
    table = json.load(io.open(TABLE, encoding="utf-8"))
    rows = [(r, row_terms(r)) for r in table["rows"]]
    sch = schematron_rules()
    own = table_rules(CHECK)
    peppol = table_rules(CHECK_PEPPOL)
    ids = set(sch) | set(own) | set(peppol) | vat_rule_ids(sch) | set(own_rules())
    result = []
    for rid in sorted(ids):
        named = set()
        text = ""
        if rid in sch:
            text = sch[rid]["text"]
            named |= terms_in(text)
        for t in (own, peppol):
            if rid in t:
                named |= terms_in(t[rid])
        hits = []
        for row, covered in rows:
            found = sorted(named & covered)
            if found:
                hits.append({"ref": row["ref"], "detail": row["detail"], "terms": found,
                             "conditional": row["conditional"]})
        if hits:
            cls = "potential"
        elif named:
            cls = "unrelated"
        else:
            cls = "unknown"
        result.append({"id": rid, "proposal": cls, "named": sorted(named), "hits": hits,
                       "flag": sch.get(rid, {}).get("flag", ""), "text": text})
    os.makedirs(OUT, exist_ok=True)
    with io.open(os.path.join(OUT, "proposal.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(result, f, indent=1, ensure_ascii=False)
    with io.open(os.path.join(OUT, "proposal.txt"), "w", encoding="utf-8", newline="\n") as f:
        for r in result:
            refs = "; ".join("%s%s (%s)" % (h["ref"], " cond" if h["conditional"] else "", ",".join(h["terms"]))
                             for h in r["hits"])
            f.write("%s\t%s\t%s\t%s\t%s\n" % (r["id"], r["proposal"], ",".join(r["named"]), refs, r["text"][:160]))
    counts = {}
    for r in result:
        counts[r["proposal"]] = counts.get(r["proposal"], 0) + 1
    print("%d rules: %s" % (len(result), ", ".join("%s %d" % kv for kv in sorted(counts.items()))))




PDF_CHECK = os.path.join(ROOT, "source", "LandrixEInvoicePdfCheck.pas")
DOC = os.path.join(ROOT, "docs", "vat-relevance.md")
GROUP_DOC = os.path.join(ROOT, "docs", "finding-groups.md")
CLASSES = ("format", "potential", "unrelated", "unknown")
PAS_GROUP = {"unknown": "ergr_Unknown", "tax": "ergr_Tax", "amounts": "ergr_Amounts", "payment": "ergr_Payment",
             "parties": "ergr_Parties", "references": "ergr_References", "lines": "ergr_Lines", "form": "ergr_Form",
             "file": "ergr_File"}
PAS_CLASS = {"format": "evrc_Format", "potential": "evrc_Potential", "unrelated": "evrc_Unrelated",
             "unknown": "evrc_Unknown"}


def pdf_rules():
    """The BR-HYBRID identifiers the PDF checker reports."""
    return set(re.findall(r"'(BR-HYBRID-[0-9A-Z-]+)'", read_text(PDF_CHECK)))


def ref_key(ref):
    """Order of the references: section, subsection, then number (14(4) Nr. 6 before 14(4) Nr. 6a, 14(5), 14a,
    22c)."""
    m = re.match(r"(\d+)([a-z]?)(?:\((\d+)\))?(.*)$", ref)
    rest = [(int(n), l) for n, l in re.findall(r"(\d+)([a-z]*)", m.group(4))]
    return (int(m.group(1)), m.group(2), int(m.group(3) or 0), rest)


def fail(msg):
    sys.stderr.write("gen-vat-relevance: %s\n" % msg)
    sys.exit(1)


class Classifier(object):
    def __init__(self):
        self.table = json.load(io.open(TABLE, encoding="utf-8"))
        self.decisions = json.load(io.open(RULES, encoding="utf-8"))
        self.rows = [(r, row_terms(r)) for r in self.table["rows"]]
        self.sch = schematron_rules()
        self.own = table_rules(CHECK)
        self.peppol = table_rules(CHECK_PEPPOL)
        self.ids = (set(self.sch) | set(self.own) | set(self.peppol) | vat_rule_ids(self.sch) | set(own_rules())
                    | pdf_rules() | cii_rules())
        # rules only the external files know
        ext_file = json.load(io.open(EXTERNAL, encoding="utf-8"))
        self.sources = ext_file["sources"]
        external = ext_file["rules"]
        self.external = dict((k, v) for k, v in external.items() if k not in self.ids)
        self.ids |= set(self.external)
        self.order = []
        for r in self.table["rows"]:
            if r["ref"] not in self.order:
                self.order.append(r["ref"])
        self.added = self.decisions["addedTerms"]
        for t, a in self.added.items():
            for ref in a["refs"]:
                if ref not in self.order:
                    fail("addedTerms %s: reference %s is not in the table" % (t, ref))
        for rid, d in self.decisions["rules"].items():
            if rid not in self.ids:
                fail("rules.json: %s is no known rule" % rid)
            if ("terms" in d) == ("class" in d) or not d.get("reason"):
                fail("rules.json: %s needs either terms or class, and a reason" % rid)
            if d.get("class") not in (None,) + CLASSES:
                fail("rules.json: %s has the unknown class %s" % (rid, d["class"]))
            if d.get("class") == "potential" and not d.get("refs"):
                fail("rules.json: %s is potential without refs" % rid)
            if d.get("class") != "potential" and d.get("refs"):
                fail("rules.json: %s has refs but is not potential" % rid)
        self.cache = {}
        self.load_groups()

    def load_groups(self):
        g = json.load(io.open(GROUP_RULES, encoding="utf-8"))
        self.groups = g
        self.group_names = g["groups"]
        for grp in self.group_names:
            if grp not in PAS_GROUP or grp == "unknown" or not g["meanings"].get(grp):
                fail("groups.json: group %s needs a Pascal name and a meaning" % grp)
        self.term_group = {}
        for grp, lst in g["terms"].items():
            if grp not in self.group_names:
                fail("groups.json: unknown group %s" % grp)
            for t in lst:
                m = re.match(r"(B[TG])-(\d+)\.\.(B[TG])-(\d+)$", t)
                expanded = (["%s-%d" % (m.group(1), n) for n in range(int(m.group(2)), int(m.group(4)) + 1)]
                            if m else [t])
                for e in expanded:
                    if e in self.term_group:
                        fail("groups.json: %s is in %s and %s" % (e, self.term_group[e], grp))
                    self.term_group[e] = grp
        every = ["BT-%d" % n for n in range(1, 166) if n != 4] + ["BG-%d" % n for n in range(1, 33)]
        missing = [t for t in every if t not in self.term_group]
        if missing:
            fail("groups.json: no group for %s" % ", ".join(missing))
        for f in g["families"] + [g["unusedElements"]] + g["prefixes"] + g["paths"]:
            if f["group"] not in self.group_names:
                fail("groups.json: unknown group %s" % f["group"])
        for rid, d in g["rules"].items():
            if rid not in self.ids:
                fail("groups.json: %s is no known rule" % rid)
            if d.get("group") not in self.group_names + ["unknown"] or not d.get("reason"):
                fail("groups.json: %s needs a known group and a reason" % rid)
        self.group_cache = {}

    def ordered_terms(self, rid):
        """The business terms of a rule in the order its texts name them; a reviewed decision with terms
        (rules.json) comes first."""
        out = []
        d = self.decisions["rules"].get(rid)
        if d and "terms" in d:
            out += d["terms"]
        texts = []
        if rid in self.sch:
            texts.append(self.sch[rid]["text"])
        for t in (self.own, self.peppol):
            if rid in t:
                texts.append(t[rid])
        for tx in texts:
            for x in re.findall(r"\b(B[TG]-\d+)\b", tx):
                if x not in out:
                    out.append(x)
        if rid in self.external:
            out += [x for x in self.external[rid]["terms"] if x not in out]
        return out

    def group(self, rid):
        """(group, basis) of a rule identifier: decision, family, the business terms it names (the group most of
        its BTs, else its BGs, belong to; on a tie the first named), the path it checks, else unknown."""
        if rid in self.group_cache:
            return self.group_cache[rid]
        g = self.groups
        result = None
        d = g["rules"].get(rid)
        if d is not None:
            result = (d["group"], d["reason"])
        if result is None:
            text = self.sch.get(rid, {}).get("text", "")
            for fam in g["families"]:
                if re.match(fam["pattern"], rid) and re.search(fam.get("text", ""), text):
                    result = (fam["group"], "family: " + fam["reason"])
                    break
        if result is None and self.external.get(rid, {}).get("unused"):
            result = (g["unusedElements"]["group"], "not used: " + g["unusedElements"]["reason"])
        if result is None:
            terms = self.ordered_terms(rid)
            bts = [self.term_group[t] for t in terms if t.startswith("BT-") and t in self.term_group]
            use = bts or [self.term_group[t] for t in terms if t in self.term_group]
            if use:
                counts = dict((x, use.count(x)) for x in use)
                best = max(counts.values())
                grp = [x for x in use if counts[x] == best][0]
                result = (grp, "names " + ", ".join(t for t in terms if t in self.term_group))
        if result is None:
            path = self.sch.get(rid, {}).get("path") or self.external.get(rid, {}).get("path", "")
            for f in g["paths"]:
                if path and re.search(f["path"], path):
                    result = (f["group"], "checks " + path)
                    break
        if result is None:
            result = ("unknown", "no decision, term or path")
        self.group_cache[rid] = result
        return result

    def named(self, rid):
        named = set()
        if rid in self.sch:
            named |= terms_in(self.sch[rid]["text"])
        for t in (self.own, self.peppol):
            if rid in t:
                named |= terms_in(t[rid])
        if rid in self.external:
            named |= set(self.external[rid]["terms"])
        return named

    def judge(self, terms):
        """Class and references for the business terms a rule checks: its BTs, or its groups when it names
        no BT."""
        bts = set(t for t in terms if t.startswith("BT-"))
        judged = bts if bts else set(terms)
        refs = set()
        for row, covered in self.rows:
            if judged & covered:
                refs.add(row["ref"])
        for t in judged:
            if t in self.added:
                refs |= set(self.added[t]["refs"])
        if refs:
            return "potential", sorted(refs, key=ref_key), sorted(judged)
        if judged:
            return "unrelated", [], sorted(judged)
        return "unknown", [], []

    def classify(self, rid):
        """(class, refs, basis) of a rule identifier."""
        if rid in self.cache:
            return self.cache[rid]
        d = self.decisions["rules"].get(rid)
        result = None
        if d is not None:
            if "terms" in d:
                cls, refs, judged = self.judge(d["terms"])
                result = (cls, refs, "%s: %s" % (", ".join(judged), d["reason"]))
            else:
                result = (d["class"], d.get("refs", []), d["reason"])
        if result is None:
            for inh in self.decisions["inherit"]:
                if re.match(inh["pattern"], rid):
                    src = re.sub(inh["pattern"], inh["from"], rid)
                    if src not in self.ids:
                        fail("%s inherits from the unknown rule %s" % (rid, src))
                    cls, refs, _ = self.classify(src)
                    result = (cls, refs, "as %s: %s" % (src, inh["reason"]))
                    break
        if result is None:
            text = self.sch.get(rid, {}).get("text", "")
            for fam in self.decisions["families"]:
                if re.match(fam["pattern"], rid) and re.search(fam["text"], text):
                    result = (fam["class"], [], "family: " + fam["reason"])
                    break
        if result is None and self.external.get(rid, {}).get("extension"):
            ext = self.decisions["extensionFields"]
            result = (ext["class"], [], "extension field: " + ext["reason"])
        if result is None and self.external.get(rid, {}).get("unused"):
            unused = self.decisions["unusedElements"]
            result = (unused["class"], [], "not used: " + unused["reason"])
        if result is None:
            cls, refs, judged = self.judge(self.named(rid))
            if cls == "unknown":
                result = (cls, [], "names no business term")
            else:
                result = (cls, refs, "names " + ", ".join(judged))
        self.cache[rid] = result
        return result

    def all(self):
        return [(rid,) + self.classify(rid) for rid in sorted(self.ids)]


def pas_string(s):
    if any(ord(c) > 127 for c in s):
        fail("non-ASCII text: %r" % s)
    return "'" + s.replace("'", "''") + "'"


HEADER = """{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}
"""


def generate_unit(c, rows):
    version = c.decisions["version"]
    stored = [r for r in rows if r[1] != "unknown" or c.group(r[0])[0] != "unknown"]
    refs = [""]
    for r in stored:
        key = "; ".join(r[2])
        if key not in refs:
            refs.append(key)
    prefixes = c.decisions["prefixes"]
    group_prefixes = dict((p["prefix"], p["group"]) for p in c.groups["prefixes"])
    if sorted(group_prefixes) != sorted(p["prefix"] for p in prefixes):
        fail("groups.json and rules.json must list the same prefixes")
    group_counts = dict((g, sum(1 for r in rows if c.group(r[0])[0] == g)) for g in c.group_names)
    out = []
    w = out.append
    w(HEADER.rstrip("\n"))
    w("")
    w("{ GENERATED by tools/vat/gen-vat-relevance.py from tools/vat/rules.json,")
    w("  tools/vat/groups.json and tools/vat/ustg-table.json - do not edit;")
    w("  change the decisions and run the generator again. The mappings are")
    w("  documented rule by rule in docs/vat-relevance.md and")
    w("  docs/finding-groups.md.")
    w("  DE: ERZEUGT von tools/vat/gen-vat-relevance.py aus tools/vat/rules.json,")
    w("  tools/vat/groups.json und tools/vat/ustg-table.json - nicht von Hand")
    w("  aendern; die Entscheidungen aendern und den Generator erneut")
    w("  ausfuehren. Die Zuordnungen sind Regel fuer Regel in")
    w("  docs/vat-relevance.md und docs/finding-groups.md beschrieben.")
    w("")
    w("  Which rule findings can concern a mandatory VAT detail (sections 14(4),")
    w("  14(5), 14a, 22c UStG) as KoSIT and FeRD map those details to EN 16931")
    w("  (table of %s). %d rules can concern one, %d concern none that was" % (
        c.table["source"]["version"], sum(1 for r in rows if r[1] == "potential"),
        sum(1 for r in rows if r[1] == "unrelated")))
    w("  found, %d mean that the document is no permitted e-invoice (format);" % (
        sum(1 for r in rows if r[1] == "format")))
    w("  every other identifier is not classified. The rules of Peppol BIS 3.1.0")
    w("  and Factur-X 1.10 outside the repository are classified by the terms")
    w("  of tools/vat/external-rules.json. No tax advice.")
    w("  DE: Welche Regelbefunde eine umsatzsteuerliche Pflichtangabe (Paragraf")
    w("  14 Abs. 4, 14 Abs. 5, 14a, 22c UStG) betreffen koennen, wie KoSIT und")
    w("  FeRD diese Angaben EN 16931 zuordnen (Tabelle vom %s). %d Regeln" % (
        c.table["source"]["version"], sum(1 for r in rows if r[1] == "potential")))
    w("  koennen eine betreffen, bei %d wurde kein Bezug festgestellt, %d" % (
        sum(1 for r in rows if r[1] == "unrelated"), sum(1 for r in rows if r[1] == "format")))
    w("  bedeuten, dass das Dokument keine zulaessige E-Rechnung ist (Format);")
    w("  jede andere Kennung ist nicht eingeordnet. Schematron-Regeln von")
    w("  Peppol BIS 3.1.0 und Factur-X 1.10 ausserhalb des Repositorys werden")
    w("  nach den Begriffen von tools/vat/external-rules.json eingeordnet.")
    w("  Keine Steuerberatung. }")
    w("")
    w("{ The finding groups (plan decision (c2)): the subject each rule checks,")
    w("  a reading aid for invoice recipients (%s); it never changes verdict or" % ", ".join(
        "%s %d" % (g, group_counts[g]) for g in c.group_names))
    w("  severity.")
    w("  DE: Die Befundgruppen (Entscheidung (c2) im Plan): das Sachthema, das")
    w("  jede Regel prueft, eine Lesehilfe fuer Rechnungsempfaenger; sie")
    w("  aendert nie Urteil oder Schweregrad. }")
    w("")
    w("{ API: internal. May change in any release; use the facade LandrixEInvoice")
    w("  or the stable units instead.")
    w("  DE: API: intern. Kann sich in jeder Version aendern; stattdessen die")
    w("  Fassade LandrixEInvoice oder die stabilen Units verwenden. }")
    w("")
    w("unit LandrixEInvoiceVatRelevance;")
    w("")
    w("{$I LandrixEInvoice.inc}")
    w("")
    w("interface")
    w("")
    w("uses")
    w("  LandrixEInvoiceTypes;")
    w("")
    w("type")
    w("  { The class of a rule: not classified, can concern a mandatory VAT")
    w("    detail, no such detail found, its condition means the document is no")
    w("    permitted e-invoice (format).")
    w("    DE: Die Einordnung einer Regel: nicht eingeordnet, kann eine")
    w("    umsatzsteuerliche Pflichtangabe betreffen, kein Bezug festgestellt,")
    w("    ihre Bedingung bedeutet, dass das Dokument keine zulaessige")
    w("    E-Rechnung ist (Format). }")
    w("  TLandrixEInvoiceVatRuleClass = (evrc_Unknown, evrc_Potential, evrc_Unrelated, evrc_Format);")
    w("")
    w("  { The group of a rule: not decided, or the subject it checks (see")
    w("    docs/finding-groups.md).")
    w("    DE: Die Gruppe einer Regel: nicht entschieden oder das Sachthema, das")
    w("    sie prueft (siehe docs/finding-groups.md). }")
    w("  TLandrixEInvoiceRuleGroup = (ergr_Unknown, %s);" % ", ".join(
        PAS_GROUP[g] for g in c.group_names))
    w("")
    w("const")
    w("  { Version of the mapping (date of the reviewed decisions).")
    w("    DE: Stand der Zuordnung (Datum der geprueften Entscheidungen). }")
    w("  LandrixEInvoiceVatMappingVersion = %s;" % pas_string(version))
    w("")
    w("  { Version of the group mapping (date of the reviewed decisions).")
    w("    DE: Stand der Gruppenzuordnung (Datum der geprueften")
    w("    Entscheidungen). }")
    w("  LandrixEInvoiceGroupMappingVersion = %s;" % pas_string(c.groups["version"]))
    w("")
    w("{ The class of the rule ARuleID and, for evrc_Potential, the sections")
    w("  of the UStG it can concern in AReferences (e.g. '14(4) Nr. 7; 14(4)")
    w("  Nr. 8'; '' otherwise). An identifier the mapping does not know is")
    w("  evrc_Unknown.")
    w("  DE: Die Einordnung der Regel ARuleID und, fuer evrc_Potential, die")
    w("  Vorschriften des UStG, die sie betreffen kann, in AReferences (z. B.")
    w("  '14(4) Nr. 7; 14(4) Nr. 8'; sonst ''). Eine Kennung, die die Zuordnung")
    w("  nicht kennt, ist evrc_Unknown. }")
    w("function LandrixEInvoiceVatRuleClass(const ARuleID: TLandrixEInvoiceString;")
    w("  out AReferences: TLandrixEInvoiceString): TLandrixEInvoiceVatRuleClass;")
    w("")
    w("{ The group of the rule ARuleID; ergr_Unknown for an identifier the")
    w("  mapping does not know.")
    w("  DE: Die Gruppe der Regel ARuleID; ergr_Unknown fuer eine Kennung, die")
    w("  die Zuordnung nicht kennt. }")
    w("function LandrixEInvoiceRuleGroup(const ARuleID: TLandrixEInvoiceString): TLandrixEInvoiceRuleGroup;")
    w("")
    w("implementation")
    w("")
    w("type")
    w("  TVatRule = record")
    w("    ID: string;")
    w("    RuleClass: TLandrixEInvoiceVatRuleClass;")
    w("    Refs: Integer;")
    w("    Group: TLandrixEInvoiceRuleGroup;")
    w("  end;")
    w("")
    w("  TVatPrefix = record")
    w("    Prefix: string;")
    w("    RuleClass: TLandrixEInvoiceVatRuleClass;")
    w("    Group: TLandrixEInvoiceRuleGroup;")
    w("  end;")
    w("")
    w("const")
    w("  References: array[0..%d] of string = (" % (len(refs) - 1))
    for i, r in enumerate(refs):
        w("    %s%s" % (pas_string(r), "," if i < len(refs) - 1 else ""))
    w("  );")
    w("")
    w("  Rules: array[0..%d] of TVatRule = (" % (len(stored) - 1))
    for i, r in enumerate(stored):
        w("    (ID: %s; RuleClass: %s; Refs: %d; Group: %s)%s" % (
            pas_string(r[0]), PAS_CLASS[r[1]],
            refs.index("; ".join(r[2])), PAS_GROUP[c.group(r[0])[0]], "," if i < len(stored) - 1 else ""))
    w("  );")
    w("")
    w("  { identifiers outside the rule files, by prefix }")
    w("  Prefixes: array[0..%d] of TVatPrefix = (" % (len(prefixes) - 1))
    for i, p in enumerate(prefixes):
        if p["class"] == "potential":
            fail("a prefix cannot be potential (no references)")
        w("    (Prefix: %s; RuleClass: %s; Group: %s)%s" % (
            pas_string(p["prefix"]), "evrc_Unrelated" if p["class"] == "unrelated" else "evrc_Unknown",
            PAS_GROUP[group_prefixes[p["prefix"]]], "," if i < len(prefixes) - 1 else ""))
    w("  );")
    w("")
    w("{ ordinal comparison; the table is sorted by code point }")
    w("function CompareID(const A: TLandrixEInvoiceString; const B: string): Integer;")
    w("var")
    w("  I, N: Integer;")
    w("begin")
    w("  N := Length(A);")
    w("  if Length(B) < N then")
    w("    N := Length(B);")
    w("  for I := 1 to N do")
    w("    if Ord(A[I]) <> Ord(B[I]) then")
    w("    begin")
    w("      Result := Ord(A[I]) - Ord(B[I]);")
    w("      Exit;")
    w("    end;")
    w("  Result := Length(A) - Length(B);")
    w("end;")
    w("")
    w("{ index of ARuleID in Rules, -1 when it is not there }")
    w("function FindRule(const ARuleID: TLandrixEInvoiceString): Integer;")
    w("var")
    w("  Lo, Hi, Mid, C: Integer;")
    w("begin")
    w("  Lo := Low(Rules);")
    w("  Hi := High(Rules);")
    w("  while Lo <= Hi do")
    w("  begin")
    w("    Mid := (Lo + Hi) div 2;")
    w("    C := CompareID(ARuleID, Rules[Mid].ID);")
    w("    if C = 0 then")
    w("    begin")
    w("      Result := Mid;")
    w("      Exit;")
    w("    end;")
    w("    if C < 0 then")
    w("      Hi := Mid - 1")
    w("    else")
    w("      Lo := Mid + 1;")
    w("  end;")
    w("  Result := -1;")
    w("end;")
    w("")
    w("{ index of the prefix ARuleID starts with, -1 when there is none }")
    w("function FindPrefix(const ARuleID: TLandrixEInvoiceString): Integer;")
    w("var")
    w("  I: Integer;")
    w("begin")
    w("  for I := Low(Prefixes) to High(Prefixes) do")
    w("    if (Length(ARuleID) > Length(Prefixes[I].Prefix)) and")
    w("      (CompareID(Copy(ARuleID, 1, Length(Prefixes[I].Prefix)), Prefixes[I].Prefix) = 0) then")
    w("    begin")
    w("      Result := I;")
    w("      Exit;")
    w("    end;")
    w("  Result := -1;")
    w("end;")
    w("")
    w("function LandrixEInvoiceVatRuleClass(const ARuleID: TLandrixEInvoiceString;")
    w("  out AReferences: TLandrixEInvoiceString): TLandrixEInvoiceVatRuleClass;")
    w("var")
    w("  I: Integer;")
    w("begin")
    w("  AReferences := '';")
    w("  I := FindRule(ARuleID);")
    w("  if I >= 0 then")
    w("  begin")
    w("    Result := Rules[I].RuleClass;")
    w("    AReferences := TLandrixEInvoiceString(References[Rules[I].Refs]);")
    w("    Exit;")
    w("  end;")
    w("  I := FindPrefix(ARuleID);")
    w("  if I >= 0 then")
    w("    Result := Prefixes[I].RuleClass")
    w("  else")
    w("    Result := evrc_Unknown;")
    w("end;")
    w("")
    w("function LandrixEInvoiceRuleGroup(const ARuleID: TLandrixEInvoiceString): TLandrixEInvoiceRuleGroup;")
    w("var")
    w("  I: Integer;")
    w("begin")
    w("  I := FindRule(ARuleID);")
    w("  if I >= 0 then")
    w("  begin")
    w("    Result := Rules[I].Group;")
    w("    Exit;")
    w("  end;")
    w("  I := FindPrefix(ARuleID);")
    w("  if I >= 0 then")
    w("    Result := Prefixes[I].Group")
    w("  else")
    w("    Result := ergr_Unknown;")
    w("end;")
    w("")
    w("end.")
    text = "\n".join(out) + "\n"
    return text.replace("\n", "\r\n").encode("ascii")


def md_cell(s):
    return s.replace("|", "\\|")


def generate_doc(c, rows):
    src = c.table["source"]
    counts = dict((k, sum(1 for r in rows if r[1] == k)) for k in CLASSES)
    out = []
    w = out.append
    w("# VAT relevance of rule findings")
    w("")
    w("<!-- GENERATED by tools/vat/gen-vat-relevance.py from tools/vat/rules.json and tools/vat/ustg-table.json;")
    w("     do not edit. -->")
    w("")
    w("Mapping version %s. The validator marks each rule finding with one of these classes (see"
      % c.decisions["version"])
    w("[validation.md](validation.md#vat-relevance)). **This is no tax advice.** The mapping helps to read a")
    w("validation report; it does not say whether an invoice is correct, entitles to input tax deduction or must be")
    w("accepted. A wrong rate or amount that breaks no rule is not found, and `unknown` does not mean harmless.")
    w("")
    w("Source of the mandatory details: %s, %s, version %s" % (src["publisher"], src["title"], src["version"]))
    w("(<%s>, SHA-256 `%s`), mapped to %s. The BMF letter of 15 October 2025 (Rn. 35a) counts a" % (
        src["url"], src["sha256"], src["model"]))
    w("business rule error only when it concerns a mandatory detail of sections 14(4) or 14a UStG.")
    w("")
    w("| Class | Rules | Meaning |")
    w("|---|---:|---|")
    w("| `format` | %d | the rule's condition itself means the document is no permitted e-invoice (decided per rule) |" % counts["format"])
    w("| `potential` | %d | the finding can concern the mandatory VAT details named in column UStG |" % counts["potential"])
    w("| `unrelated` | %d | no mandatory VAT detail found among the business terms the rule checks |" % counts["unrelated"])
    w("| `unknown` | %d | not classified (also every identifier not listed here) |" % counts["unknown"])
    w("")
    w("Technical format errors (not well-formed, schema invalid, invoice not extractable from the PDF) are no rule of")
    w("this table: the validator marks them `format` from the step that failed.")
    w("")
    w("## How a rule is classified")
    w("")
    for n in c.decisions["notes"][1:2]:
        w(n)
        w("")
    w("Business terms added to the table:")
    w("")
    w("| Term | UStG | Reason |")
    w("|---|---|---|")
    for t in sorted(c.added, key=lambda x: int(x.split("-")[1])):
        a = c.added[t]
        w("| %s | %s | %s |" % (t, "; ".join(a["refs"]), md_cell(a["reason"])))
    w("")
    w("Identifiers outside the rule files, by prefix:")
    w("")
    for p in c.decisions["prefixes"]:
        w("- `%s...`: `%s`. %s" % (p["prefix"], p["class"], p["reason"]))
    w("")
    ext = c.decisions["extensionFields"]
    w("Rules outside the repository (Peppol BIS Billing 3.1.0 with its EN 16931 1.3.17 rules, Factur-X 1.10): "
      "`tools/vat/extract-external.py` reads their business terms into `tools/vat/external-rules.json` (no rule "
      "text): the BT and BG numbers of the rule text, the terms the Peppol syntax binding gives the element that "
      "names the rule, and for the Factur-X asserts `FX-SCH-A-...` the identifier of the checked path in the "
      "Factur-X field table. Those terms are judged like named terms. An assert on an extension field: `%s`, "
      "%d rules. %s" % (ext["class"], sum(1 for r in rows if r[3].startswith("extension field: ")), ext["reason"]))
    w("")
    unused = c.decisions["unusedElements"]
    w("A Factur-X report `FX-SCH-R-...` (a part not used in the profile): `%s`, %d rules. %s" % (
        unused["class"], sum(1 for r in rows if r[3].startswith("not used: ")), unused["reason"]))
    w("")
    w("| Source | File | SHA-256 |")
    w("|---|---|---|")
    for src in c.sources:
        w("| %s | `%s` | `%s` |" % (src["title"], src["file"], src["sha256"]))
    w("")
    fam = [r for r in rows if r[3].startswith("family: ")]
    for f in c.decisions["families"]:
        members = [r[0] for r in fam if r[3] == "family: " + f["reason"]]
        w("Family `%s`, text matching `%s`: `%s` (%d rules). %s" % (
            f["pattern"], f["text"], f["class"], len(members), f["reason"]))
        w("")
    w("## Rules")
    w("")
    w("Rules of the family above are not repeated here.")
    w("")
    w("| Rule | Class | UStG | Basis |")
    w("|---|---|---|---|")
    for rid, cls, refs, basis in rows:
        if basis.startswith("family: "):
            continue
        w("| %s | %s | %s | %s |" % (rid, cls, "; ".join(refs), md_cell(basis)))
    text = "\n".join(out) + "\n"
    return text.encode("utf-8")


def generate_group_doc(c, rows):
    g = c.groups
    groups = [(r[0],) + c.group(r[0]) for r in rows]
    counts = dict((k, sum(1 for r in groups if r[1] == k)) for k in c.group_names + ["unknown"])
    out = []
    w = out.append
    w("# Finding groups")
    w("")
    w("<!-- GENERATED by tools/vat/gen-vat-relevance.py from tools/vat/groups.json; do not edit. -->")
    w("")
    w("Mapping version %s. The validator marks each rule finding with the subject the rule checks (see" % g["version"])
    w("[validation.md](validation.md#finding-groups)), a reading aid for invoice recipients: which part of the invoice")
    w("needs attention. The group never changes the verdict or the severity. `tax` is a subject (VAT details and other")
    w("taxes) and independent of the VAT relevance ([vat-relevance.md](vat-relevance.md)): an amount rule can concern a")
    w("mandatory VAT detail without being in `tax`.")
    w("")
    w("| Group | Rules | Subject |")
    w("|---|---:|---|")
    for grp in c.group_names:
        w("| `%s` | %d | %s |" % (grp, counts[grp], md_cell(g["meanings"][grp])))
    w("| `unknown` | %d | no decision (also every identifier not listed here) |" % counts["unknown"])
    w("")
    w("## How a rule gets its group")
    w("")
    w("In this order: a decision for the rule (table below, basis without `names` or `checks`); a family of rule")
    w("identifiers; the Factur-X reports of parts a profile does not use; the business terms the rule names (the group")
    w("most of its BTs belong to, without BTs its BGs; on a tie the first named); the path a rule without terms checks")
    w("(its schematron rule context and test, first matching pattern below); else `unknown`. Identifiers outside the")
    w("rule files by prefix: %s." % ", ".join("`%s...` `%s`" % (p["prefix"], p["group"]) for p in g["prefixes"]))
    w("")
    w("Business terms per group (Factur-X terms above BT-165 from its field table):")
    w("")
    w("| Group | Terms |")
    w("|---|---|")
    for grp in c.group_names:
        if grp in g["terms"]:
            w("| `%s` | %s |" % (grp, ", ".join(x.replace("..", " to ") for x in g["terms"][grp])))
    w("")
    for f in g["families"]:
        n = sum(1 for r in groups if r[2] == "family: " + f["reason"])
        w("Family `%s`%s: `%s` (%d rules). %s" % (
            f["pattern"], ", text matching `%s`" % f["text"] if f.get("text") else "", f["group"], n, f["reason"]))
        w("")
    w("Factur-X reports (`FX-SCH-R-...`): `%s` (%d rules). %s" % (
        g["unusedElements"]["group"], sum(1 for r in groups if r[2].startswith("not used: ")),
        g["unusedElements"]["reason"]))
    w("")
    w("Path patterns, first match wins:")
    w("")
    w("| Pattern | Group |")
    w("|---|---|")
    for f in g["paths"]:
        w("| `%s` | `%s` |" % (md_cell(f["path"]), f["group"]))
    w("")
    w("## Rules")
    w("")
    w("Rules of a family and the Factur-X reports are not repeated here.")
    w("")
    w("| Rule | Group | Basis |")
    w("|---|---|---|")
    for rid, grp, basis in groups:
        if basis.startswith("family: ") or basis.startswith("not used: "):
            continue
        w("| %s | %s | %s |" % (rid, grp, md_cell(basis)))
    text = "\n".join(out) + "\n"
    return text.encode("utf-8")


def write_or_check(path, data, check, what):
    if check:
        try:
            with open(path, "rb") as f:
                current = f.read()
        except IOError:
            current = b""
        if current.replace(b"\r\n", b"\n") != data.replace(b"\r\n", b"\n"):
            sys.stderr.write("gen-vat-relevance: %s is not up to date; run the generator\n" % path)
            return False
        print("gen-vat-relevance: up to date: %s (%s)" % (os.path.basename(path), what))
        return True
    with open(path, "wb") as f:
        f.write(data)
    print("gen-vat-relevance: wrote %s (%s)" % (path, what))
    return True


def verify_table():
    table = json.load(io.open(TABLE, encoding="utf-8"))
    pdf = os.path.join(os.path.dirname(ROOT), "landrix-einvoice-docs", "ustg",
                       os.path.basename(table["source"]["url"]))
    if os.path.exists(pdf):
        with open(pdf, "rb") as f:
            digest = hashlib.sha256(f.read()).hexdigest()
        if digest != table["source"]["sha256"]:
            fail("SHA-256 of %s differs from ustg-table.json" % pdf)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--propose", action="store_true")
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()
    if args.propose:
        propose()
        return 0
    verify_table()
    c = Classifier()
    rows = c.all()
    counts = ", ".join("%s %d" % (k, sum(1 for r in rows if r[1] == k)) for k in CLASSES)
    ok = write_or_check(UNIT, generate_unit(c, rows), args.check, counts)
    ok = write_or_check(DOC, generate_doc(c, rows), args.check, counts) and ok
    gcounts = ", ".join("%s %d" % (k, sum(1 for r in rows if c.group(r[0])[0] == k))
                        for k in c.group_names + ["unknown"])
    ok = write_or_check(GROUP_DOC, generate_group_doc(c, rows), args.check, gcounts) and ok
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
