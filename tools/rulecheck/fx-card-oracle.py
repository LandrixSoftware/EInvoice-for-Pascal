#!/usr/bin/env python3
"""Oracle for the Factur-X cardinality asserts (LandrixEInvoiceCIICardinalityRules):
the local CII example files (tests/data/local/cii and cii-invalid, git-ignored,
see fx-code-oracle.py) are validated with the KoSIT validator and the ZUGFeRD
2.6 configuration and read and checked with CIICodeProbe -cards (the CII writer
of each profile, then the cardinality check, as LandrixEInvoiceCheckCII runs
them). For every document whose scenario is a Factur-X 1.10 profile, the
cardinality asserts of that profile (FX-SCH-A-... and BR-FXEXT-13/-14 of
tools/syntaxmodel/cii-cards.json) must agree: 'missed' means KoSIT reports
the assert and the library does not, 'extra' the other way round, 'count ID k/o'
that both report it, KoSIT k times and the library o times (the number of
findings per identifier is compared). An exception of the library's writer or
check is always a difference. Documents of another scenario, documents KoSIT
rejects on schema level (no schematron result) and documents the probe cannot
read are listed, not compared.

The examples are valid, so they hardly fail a cardinality assert. Each
compared document is therefore also mutated three times, always within the
schema of its profile (from the KoSIT configuration: an element that schema
allows once is never doubled, one it requires is never removed, and the
other profiles' schemas forbid more than the schematron does): mutation dup
doubles the first child of every parent that an upper bound of the profile
counts (while the schema allows one more); mutation leaf removes every element a lower bound of the profile
requires that contains no other such element, and every attribute an assert
of the profile requires; mutation top removes every element a lower bound of
the profile requires that is inside no other such element. No mutation
leaves an element empty (the CII writer does not write an empty element, the
library judges the model as it is written), BT-24, which selects the
scenario, is never removed, and the VAT total of the header is never doubled
(two in the invoice currency make the KoSIT schematron report nothing at
all, see fx-code-oracle.py). The mutants are compared the same way (in
build/fx-card-oracle/mutants/).

Known differences are listed in tools/rulecheck/fx-card-exceptions.txt
('file<TAB>missed ID', 'file<TAB>extra ID' or 'file<TAB>count ID k/o', each
with a reason; '*' in the file name stands for any text); an unused line is an error.

Needs addons/java-tools/install-tools.ps1 (validator, ZUGFeRD configuration,
Java runtime) and the probe:
  ./tools/build.ps1 fpc322-win64 -Program tools/rulecheck/CIICodeProbe.dpr -NoRun

Usage:
  python tools/rulecheck/fx-card-oracle.py [--probe build/fpc322-win64/CIICodeProbe.exe]
      [--java <java>] [--keep] [folder ...]
The KoSIT reports are kept in build/fx-card-oracle/ (--keep reuses them).
Exit code 0 = no unexpected difference.
"""

import argparse
import collections
import copy
import fnmatch
import glob
import json
import os
import re
import shutil
import subprocess
import sys
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
CARDS = os.path.join(REPO, "tools", "syntaxmodel", "cii-cards.json")
PROFILE_SCHEMAS = {
    "MINIMUM": "0_Factur-X_1.10.0_MINIMUM/Factur-X_1.10.0_MINIMUM.xsd",
    "BASIC WL": "1_Factur-X_1.10.0_BASICWL/Factur-X_1.10.0_BASICWL.xsd",
    "BASIC": "2_Factur-X_1.10.0_BASIC/Factur-X_1.10.0_BASIC.xsd",
    "EN16931": "3_Factur-X_1.10.0_EN16931/Factur-X_1.10.0_EN16931.xsd",
    "EXTENDED": "4_Factur-X_1.10.0_EXTENDED/Factur-X_1.10.0_EXTENDED.xsd",
}
EXCEPTIONS = os.path.join(HERE, "fx-card-exceptions.txt")
OUT = os.path.join(REPO, "build", "fx-card-oracle")

sys.path.insert(0, HERE)
oracle = __import__("rule-oracle")
codes = __import__("fx-code-oracle")

# profile token of the probe -> profile of cii-cards.json
PROBE_PROFILES = {"MINIMUM": "MINIMUM", "BASICWL": "BASIC WL", "BASIC": "BASIC", "EN16931": "EN16931",
                  "EXTENDED": "EXTENDED"}
GUIDELINE = "/rsm:CrossIndustryInvoice/rsm:ExchangedDocumentContext/ram:GuidelineSpecifiedDocumentContextParameter"
HEADER_TAX_TOTAL = ("/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/"
                    "ram:SpecifiedTradeSettlementHeaderMonetarySummation/ram:TaxTotalAmount")
MUTATIONS = ("dup", "leaf", "top")


XS = "{http://www.w3.org/2001/XMLSchema}"


class Schema(object):
    """Occurrences of an element and whether an attribute is required, by
    CII path (the schema of a profile in the KoSIT configuration: element
    declarations of the sequences and choices of each complex type, the
    attributes of its simple content)."""

    def __init__(self, profile):
        main = os.path.join(codes.CONFIG, "Schema", "factur-x-1.10", PROFILE_SCHEMAS[profile])
        self.types = {}
        self.root_type = None
        prefix_of = dict(codes.PREFIXES)
        for f in glob.glob(os.path.join(os.path.dirname(main), "*.xsd")):
            nsmap = dict(ev[1] for ev in ET.iterparse(f, events=["start-ns"]))
            doc = ET.parse(f).getroot()
            tns = prefix_of[doc.get("targetNamespace")]

            def qn(text):
                pre, _, local = text.rpartition(":")
                uri = nsmap.get(pre)
                return (prefix_of.get(uri, "xs") if uri else "xs") + ":" + local

            def particles(node):
                """the element declarations of a content model, not those of
                nested anonymous types"""
                for c in node:
                    if c.tag == XS + "element":
                        yield c
                    elif c.tag in (XS + "sequence", XS + "choice", XS + "complexContent", XS + "extension",
                                   XS + "restriction"):
                        for e in particles(c):
                            yield e

            def complex_type(ct, name):
                children, attrs = [], {}
                for e in particles(ct):
                    child = qn(e.get("ref")) if e.get("ref") else tns + ":" + e.get("name")
                    inline = e.find(XS + "complexType")
                    if e.get("type"):
                        ctype = qn(e.get("type"))
                    elif inline is not None:
                        ctype = name + "/" + child
                        complex_type(inline, ctype)
                    else:
                        ctype = None
                    children.append((child, ctype, int(e.get("minOccurs", "1")),
                                     -1 if e.get("maxOccurs") == "unbounded" else int(e.get("maxOccurs", "1"))))
                for a in ct.iter(XS + "attribute"):
                    attrs[a.get("name")] = a.get("use") == "required"
                self.types[name] = (children, attrs)

            for ct in doc.findall(XS + "complexType"):
                complex_type(ct, tns + ":" + ct.get("name"))
            if os.path.abspath(f) == os.path.abspath(main):
                for e in doc.findall(XS + "element"):
                    if e.get("name") == "CrossIndustryInvoice":
                        self.root_type = qn(e.get("type"))
        if self.root_type is None:
            sys.exit("%s: no root element" % main)

    def element(self, path):
        """(type, min, max) of the last step; max -1 = unbounded; None if
        the path is not in the schema."""
        steps = path.strip("/").split("/")
        if steps[0] != "rsm:CrossIndustryInvoice":
            return None
        t, mn, mx = self.root_type, 1, 1
        for s in steps[1:]:
            ch = [c for c in self.types.get(t, ([], {}))[0] if c[0] == s]
            if not ch:
                return None
            t, mn, mx = ch[0][1], ch[0][2], ch[0][3]
        return t, mn, mx

    def attribute_required(self, path, name):
        e = self.element(path)
        if e is None or e[0] not in self.types:
            return None
        return self.types[e[0]][1].get(name)


def mutation_sets(rules, profile):
    """({path an upper bound of the profile counts that its schema lets
    repeat: the schema's maximum, -1 = unbounded}, paths a lower bound requires that the schema leaves optional,
    {element path: attributes an assert requires that the schema leaves
    optional})."""
    schema = Schema(profile)
    double, remove, attrs = {}, set(), {}
    for rid, profiles, context, conds, kind, child, filt, n in rules:
        if profile not in profiles:
            continue
        if kind == "attr":
            if schema.attribute_required(context, child[1:]) is False:
                attrs.setdefault(context, set()).add(child[1:])
            continue
        e = schema.element(context + "/" + child)
        if e is None:
            # not in the profile's schema: the profile cannot hold it
            continue
        if kind in ("max", "exact") and e[2] != 1:
            double[context + "/" + child] = e[2]
        if kind in ("exact", "min") and n >= 1 and e[1] == 0:
            remove.add(context + "/" + child)
    remove.discard(GUIDELINE)
    double.pop(HEADER_TAX_TOTAL, None)
    return double, remove, attrs


def mutate(source, target, kind, sets):
    """Writes source mutated; False if nothing changed."""
    double, remove, attrs = sets
    ET.register_namespace("rsm", "urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100")
    for uri, prefix in codes.PREFIXES.items():
        ET.register_namespace(prefix, uri)
    tree = ET.parse(source)
    changed = [0]

    def has_inner(el, path):
        for c in el:
            p = path + "/" + codes.qname(c.tag)
            if p in remove or has_inner(c, p):
                return True
        return False

    def walk(el, path, inside):
        if kind == "dup":
            firsts, counts = {}, {}
            for i, c in enumerate(list(el)):
                p = path + "/" + codes.qname(c.tag)
                counts[p] = counts.get(p, 0) + 1
                if p in double and p not in firsts:
                    firsts[p] = i
            # only while the schema leaves room for one more
            firsts = dict((p, i) for p, i in firsts.items() if double[p] < 0 or counts[p] < double[p])
            # from the back, so the earlier indexes stay valid
            for i in sorted(firsts.values(), reverse=True):
                el.insert(i + 1, copy.deepcopy(el[i]))
                changed[0] += 1
        for c in list(el):
            p = path + "/" + codes.qname(c.tag)
            if p in remove:
                drop = (kind == "leaf" and not has_inner(c, p)) or (kind == "top" and not inside)
                # never the last child: an empty element is not written
                if drop and len(el) > 1:
                    el.remove(c)
                    changed[0] += 1
                    continue
            if kind == "leaf":
                for name in sorted(attrs.get(p, ())):
                    if name in c.attrib:
                        del c.attrib[name]
                        changed[0] += 1
            walk(c, p, inside or p in remove)

    root = tree.getroot()
    walk(root, "/" + codes.qname(root.tag), False)
    if not changed[0]:
        return False
    tree.write(target, encoding="utf-8", xml_declaration=True)
    return True


def load_exceptions():
    return oracle.load_exceptions(EXCEPTIONS)


def kosit_counts(name, reports, ids):
    """Counter of the cardinality assert ids KoSIT reports for a document
    (one message per failed context)."""
    text = open(os.path.join(reports, name[:-4] + "-report.xml"), encoding="utf-8").read()
    return collections.Counter(c for c in re.findall(r'<rep:message [^>]*code="([^"]+)"', text) if c in ids)


def compare(kosit, reports, ours, exceptions, ids):
    """Compares the number of findings per assert id: 'missed' (KoSIT only),
    'extra' (probe only) or 'count' (both, a different number)."""
    findings = []
    hits = set()
    compared = 0
    for name in sorted(kosit):
        if name not in ours:
            continue
        compared += 1
        profile = kosit[name][0]
        k_ids = kosit_counts(name, reports, ids)
        o_ids = collections.Counter()
        for token in ours[name]:
            p, _, rid = token.partition(":")
            if PROBE_PROFILES.get(p) == profile:
                o_ids[rid] += 1
        hits |= set(k_ids)
        for rid in sorted(set(k_ids) | set(o_ids)):
            if k_ids[rid] == o_ids[rid]:
                continue
            if not o_ids[rid]:
                finding = "missed " + rid
            elif not k_ids[rid]:
                finding = "extra " + rid
            else:
                finding = "count %s %d/%d" % (rid, k_ids[rid], o_ids[rid])
            covered = False
            for e in exceptions:
                if fnmatch.fnmatchcase(name, e[0]) and e[1] == finding:
                    e[2] = True
                    covered = True
            if not covered:
                findings.append("%s\t%s" % (name, finding))
    return compared, hits, findings


def probe_all(probe, folders):
    """({file: list of PROFILE:rule tokens}, unreadable files, files whose
    writer or check raised)."""
    ours, unread, failed = {}, [], []
    for d in folders:
        res = subprocess.run([probe, "-cards", d], stdout=subprocess.PIPE, check=True)
        for line in res.stdout.decode("utf-8", "replace").splitlines():
            parts = line.rstrip("\r").split("\t")
            if len(parts) < 2:
                continue
            if parts[1] == "ok":
                ours[parts[0]] = parts[2].split() if len(parts) > 2 else []
            elif parts[1] == "check-exception":
                failed.append("%s\tcheck exception %s" % (parts[0], parts[2] if len(parts) > 2 else ""))
            else:
                unread.append("%s (%s %s)" % (parts[0], parts[1], parts[2] if len(parts) > 2 else ""))
    return ours, unread, failed


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--probe", default=os.path.join(REPO, "build", "fpc322-win64", "CIICodeProbe.exe"))
    ap.add_argument("--java")
    ap.add_argument("--keep", action="store_true", help="reuse the KoSIT reports of an earlier run")
    ap.add_argument("folders", nargs="*", default=codes.FOLDERS)
    args = ap.parse_args()
    files = sorted(f for d in args.folders for f in glob.glob(os.path.join(d, "*.xml")))
    if not files:
        sys.exit("no test documents in %s" % ", ".join(args.folders))
    if not os.path.isfile(args.probe):
        sys.exit("probe not found: %s (build it, see --help)" % args.probe)
    rules = json.load(open(CARDS, encoding="utf-8"))["rules"]
    ids = set(r[0] for r in rules)
    mutants_dir = os.path.join(OUT, "mutants")
    reports_dir = os.path.join(OUT, "reports")
    mutant_reports = os.path.join(OUT, "mutant-reports")
    fresh = not args.keep or not os.path.isdir(reports_dir)
    if fresh:
        if os.path.isdir(OUT):
            shutil.rmtree(OUT)
        codes.validate(oracle.find_java(args.java), files, reports_dir)
    kosit, skipped = codes.kosit_verdicts(files, reports_dir, ids)
    ours, unread, failed = probe_all(args.probe, args.folders)
    by_name = dict((os.path.basename(f), f) for f in files)
    if fresh:
        os.makedirs(mutants_dir)
        mutant_files = []
        sets = {}
        for name in sorted(kosit):
            if name not in ours:
                continue
            profile = kosit[name][0]
            if profile not in sets:
                sets[profile] = mutation_sets(rules, profile)
            for kind in MUTATIONS:
                target = os.path.join(mutants_dir, name[:-4] + "-" + kind + ".xml")
                if mutate(by_name[name], target, kind, sets[profile]):
                    mutant_files.append(target)
        codes.validate(oracle.find_java(args.java), mutant_files, mutant_reports)
    mutant_files = sorted(glob.glob(os.path.join(mutants_dir, "*.xml")))
    m_kosit, m_skipped = codes.kosit_verdicts(mutant_files, mutant_reports, ids)
    m_ours, m_unread, m_failed = probe_all(args.probe, [mutants_dir])
    exceptions = load_exceptions()
    compared, hits, findings = compare(kosit, reports_dir, ours, exceptions, ids)
    m_compared, m_hits, m_findings = compare(m_kosit, mutant_reports, m_ours, exceptions, ids)
    findings += failed + ["mutant " + f for f in m_failed]
    if not compared or not m_compared:
        for f in failed + ["mutant " + f for f in m_failed]:
            print("  " + f)
        sys.exit("nothing compared (%d documents, %d mutants): did the KoSIT validator run? Reports in %s" %
                 (compared, m_compared, OUT))
    print("%d documents and %d mutants compared, %d cardinality asserts; KoSIT reports %d of them at least once" %
          (compared, m_compared, len(ids), len(hits | m_hits)))
    for s in skipped + ["mutant " + s for s in m_skipped]:
        print("  skipped: " + s)
    for u in unread + ["mutant " + u for u in m_unread]:
        print("  not read: " + u)
    for f in findings + m_findings:
        print("  " + f)
    unused = [e for e in exceptions if not e[2]]
    for e in unused:
        print("  unused exception: %s\t%s" % (e[0], e[1]))
    missing = [s for s in skipped + m_skipped if s.endswith("(no report)")]
    if findings or m_findings or unused or missing:
        print("%d unexpected difference(s), %d unused exception(s), %d missing report(s)" %
              (len(findings) + len(m_findings), len(unused), len(missing)))
        return 1
    print("no unexpected difference")
    return 0


if __name__ == "__main__":
    sys.exit(main())
