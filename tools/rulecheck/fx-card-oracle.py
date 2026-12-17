#!/usr/bin/env python3
"""Oracle for the cardinality asserts (LandrixEInvoiceCIICardinalityRules):
the local CII example files (tests/data/local/cii and cii-invalid, git-ignored,
see fx-code-oracle.py) are validated with the KoSIT validator and the ZUGFeRD
2.6 configuration and read and checked with CIICodeProbe -cards (the CII writer
of each profile, then the cardinality check, as LandrixEInvoiceCheckCII runs
them). For every document whose scenario is a Factur-X 1.10 profile, the
cardinality asserts of that profile (FX-SCH-A-..., BR-FXEXT-13/-14 and the
CII-SR asserts of its schematron in tools/syntaxmodel/cii-cards.json) must
agree. A second pass (CEN) validates the same files with the KoSIT XRechnung
configuration: for every document of one of its CII scenarios (each runs the
EN 16931 CII schematron) the CII-SR count asserts must agree with the probe's
XRechnung CII run (token CEN; its findings and exceptions start with 'CEN/').
In both passes: 'missed' means KoSIT reports
the assert and the library does not, 'extra' the other way round, 'count ID k/o'
that both report it, KoSIT k times and the library o times (the number of
findings per identifier is compared), 'level ID k/o' that both report it
equally often, KoSIT with level k (the level the configuration gives the
assert, from the report's HTML table, else the message's) and the library
with level o (error, warning or information; not for the scenario EN16931
(CII) of the XRechnung configuration: the library checks EN 16931 CII only
as XRechnung CII, whose scenarios set levels of their own). With the
default folders, the level of each assert the XRechnung configuration
changes (cen_levels of cii-cards.json) must have been compared at least
once in an XRechnung scenario. An exception of the library's writer or
check is always a difference. Documents of another scenario, documents KoSIT
rejects on schema level (no schematron result) and documents the probe cannot
read are listed, not compared.

The examples are valid, so they hardly fail a cardinality assert. Each
compared document is therefore also mutated four times, always within the
schema of its profile (the schema of the profile in the KoSIT ZUGFeRD
configuration; CEN: the CII D16B schema of the XRechnung configuration). An
element that schema allows once is never doubled, one it requires is never
removed (the other profiles' schemas forbid more than the schematron does).
Mutation dup doubles the first child of every parent that an upper bound of
the profile counts, while the schema allows one more (for a counted path of
two also its first step); mutation leaf removes every element a lower bound
of the profile requires that contains no other such element, and every
attribute an assert of the profile requires; mutation top removes every
element a lower bound of the profile requires that is inside no other such
element; mutation pair adds, in a contact of the seller or the buyer, the
department name to a person name or the person name to a department name
(CII-SR-465/466, where the profile's schema allows both). No mutation leaves
an element empty (the CII writer does not write
an empty element, the library judges the model as it is written). BT-24,
which selects the scenario, is never removed or doubled, the VAT total of the
header is never doubled (two in the invoice currency make the KoSIT
schematron report nothing at all, see fx-code-oracle.py), and for CEN no
other amount of the header summation is doubled either (not compared), nor
an element the CII model holds once (the Factur-X EXTENDED schema allows it
once; the reader keeps the first one).
An assert with a '//' context (CII-SR-469) is not mutated; the examples
are its only comparison. The mutants are compared the same way (in
build/fx-card-oracle/fx/mutants/ and cen/mutants/).

Known differences are listed in tools/rulecheck/fx-card-exceptions.txt
('file<TAB>missed ID', 'file<TAB>extra ID', 'file<TAB>count ID k/o' or
'file<TAB>level ID k/o', each
with a reason; '*' in the file name stands for any text); an unused line is an error.

Needs addons/java-tools/install-tools.ps1 (validator, ZUGFeRD and XRechnung
configurations, Java runtime) and the probe:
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
# the CII schema of the KoSIT XRechnung configuration (CEN pass)
CEN_SCHEMA = os.path.join(REPO, "addons", "java-tools", "validator-configuration-xrechnung", "resources", "cii", "16b",
                          "xsd", "CrossIndustryInvoice_100pD16B.xsd")
CEN_CONFIG = os.path.join(REPO, "addons", "java-tools", "validator-configuration-xrechnung")
# scenarios of the XRechnung configuration that run the EN 16931 CII schematron
CEN_SCENARIOS = {
    "EN16931 XRechnung (CII)": "CEN",
    "EN16931 XRechnung Extension (CII)": "CEN",
    "EN16931 XRechnung CVD (CII)": "CEN",
    "EN16931 (CII)": "CEN",
}
# scenarios whose levels are not compared: the library checks EN 16931 CII
# only as XRechnung CII, whose scenarios set levels of their own
LEVELS_NOT_COMPARED = set(["EN16931 (CII)"])
# assert ids whose level was compared in a CEN scenario with levels
CEN_LEVELS_COMPARED = set()
EXCEPTIONS = os.path.join(HERE, "fx-card-exceptions.txt")
OUT = os.path.join(REPO, "build", "fx-card-oracle")

sys.path.insert(0, HERE)
oracle = __import__("rule-oracle")
codes = __import__("fx-code-oracle")

# profile token of the probe -> profile of cii-cards.json
PROBE_PROFILES = {"MINIMUM": "MINIMUM", "BASICWL": "BASIC WL", "BASIC": "BASIC", "EN16931": "EN16931",
                  "EXTENDED": "EXTENDED", "CEN": "CEN"}
GUIDELINE = "/rsm:CrossIndustryInvoice/rsm:ExchangedDocumentContext/ram:GuidelineSpecifiedDocumentContextParameter"
HEADER_TAX_TOTAL = ("/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/"
                    "ram:SpecifiedTradeSettlementHeaderMonetarySummation/ram:TaxTotalAmount")
MUTATIONS = ("dup", "leaf", "top", "pair")


XS = "{http://www.w3.org/2001/XMLSchema}"


class Schema(object):
    """Occurrences of an element and whether an attribute is required, by
    CII path (the schema of a profile in the KoSIT ZUGFeRD configuration, or
    for CEN the CII D16B schema of the XRechnung configuration: element
    declarations of the sequences and choices of each complex type, the
    attributes of its simple content)."""

    def __init__(self, profile):
        if profile == "CEN":
            main = CEN_SCHEMA
        else:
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
    optional}, {element path: (first, second) child of a notboth assert
    (CII-SR-465/466) the schema allows in it})."""
    schema = Schema(profile)
    double, remove, attrs, pairs = {}, set(), {}, {}
    for rid, profiles, context, conds, kind, child, filt, n, flag in rules:
        if profile not in profiles or context.startswith("//"):
            continue
        if kind == "notboth":
            a, b = [x.split("/") for x in child.split("|")]
            base = context + "/" + a[0]
            if schema.element(base + "/" + a[1]) is not None and schema.element(base + "/" + b[1]) is not None:
                pairs[base] = (a[1], b[1])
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
        if "/" in child and kind in ("max", "exact"):
            # a counted path (CII-SR): its first step too
            first = schema.element(context + "/" + child.split("/")[0])
            if first is not None and first[2] != 1:
                double[context + "/" + child.split("/")[0]] = first[2]
        if kind in ("exact", "min") and n >= 1 and e[1] == 0:
            remove.add(context + "/" + child)
    remove.discard(GUIDELINE)
    remove.discard(GUIDELINE + "/ram:ID")
    double.pop(GUIDELINE, None)
    # no amount of the header summation (TaxTotalAmount in the invoice
    # currency, and in the CII D16B schema of CEN every other one)
    summation = HEADER_TAX_TOTAL.rsplit("/", 1)[0] + "/"
    for p in [p for p in double if p.startswith(summation)]:
        del double[p]
    if profile == "CEN":
        # D16B lets elements repeat that the CII model (the Factur-X
        # EXTENDED schema) holds once: such a mutant is never compared
        model = Schema("EXTENDED")
        for p in list(double):
            e = model.element(p)
            if e is not None and e[2] == 1:
                del double[p]
    return double, remove, attrs, pairs


def mutate(source, target, kind, sets):
    """Writes source mutated; False if nothing changed."""
    double, remove, attrs, pairs = sets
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
        if kind == "pair" and path in pairs:
            # the first child without the second: the second after it, the
            # second without the first: the first before it (the schema order)
            names = [codes.qname(c.tag) for c in el]
            first, second = pairs[path]
            # a blank name is not written: no pair from it
            if (first in names) != (second in names) and \
                    (el[names.index(first if first in names else second)].text or "").strip(" \t\r\n"):
                have = first if first in names else second
                i = names.index(have)
                other = copy.deepcopy(el[i])
                other.tag = el[i].tag.rsplit("}", 1)[0] + "}" + (second if have == first else first).split(":")[1]
                other.text = "Mutated"
                el.insert(i + 1 if have == first else i, other)
                changed[0] += 1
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
    """(Counter of the cardinality assert ids KoSIT reports for a document,
    one message per failed context; {id: level}, None for a scenario of
    LEVELS_NOT_COMPARED). The level is the one of the report's HTML table
    (the configuration's level for the assert), else the level of the
    message."""
    text = open(os.path.join(reports, name[:-4] + "-report.xml"), encoding="utf-8").read()
    counts = collections.Counter()
    levels = {}
    for message in re.findall(r'<rep:message [^>]*>', text):
        code = re.search(r' code="([^"]+)"', message)
        level = re.search(r' level="([^"]+)"', message)
        if not code:
            continue
        code, level = code.group(1), level.group(1) if level else None
        if code in ids:
            counts[code] += 1
            levels.setdefault(code, level)
    for code, level in re.findall(r'<td[^>]*>([-A-Z0-9]+)</td>\s*<td[^>]*>([a-z]+)</td>', text):
        if code in levels:
            levels[code] = level
    scenario = re.search(r"<rep:scenarioMatched>[\s\S]*?<s:name>([^<]*)</s:name>", text)
    if scenario and scenario.group(1).strip() in LEVELS_NOT_COMPARED:
        levels = None
    return counts, levels


def compare(kosit, reports, ours, exceptions, ids, tag=""):
    """Compares the number of findings per assert id: 'missed' (KoSIT only),
    'extra' (probe only) or 'count' (both, a different number), and for the
    same number their level ('level', KoSIT's against the probe's); tag
    precedes the file name in findings and exceptions."""
    findings = []
    hits = set()
    compared = 0
    for name in sorted(kosit):
        if name not in ours:
            continue
        compared += 1
        profile = kosit[name][0]
        k_ids, k_levels = kosit_counts(name, reports, ids)
        o_ids = collections.Counter()
        o_levels = collections.defaultdict(set)
        for token in ours[name]:
            p, rid, level = token.split(":")
            if PROBE_PROFILES.get(p) == profile:
                o_ids[rid] += 1
                o_levels[rid].add(level)
        hits |= set(k_ids)
        for rid in sorted(set(k_ids) | set(o_ids)):
            if k_ids[rid] == o_ids[rid]:
                if not k_ids[rid] or k_levels is None:
                    continue
                if tag == "CEN/":
                    CEN_LEVELS_COMPARED.add(rid)
                if o_levels[rid] == set([k_levels[rid]]):
                    continue
                finding = "level %s %s/%s" % (rid, k_levels[rid], ",".join(sorted(o_levels[rid])))
            elif not o_ids[rid]:
                finding = "missed " + rid
            elif not k_ids[rid]:
                finding = "extra " + rid
            else:
                finding = "count %s %d/%d" % (rid, k_ids[rid], o_ids[rid])
            covered = False
            for e in exceptions:
                if fnmatch.fnmatchcase(tag + name, e[0]) and e[1] == finding:
                    e[2] = True
                    covered = True
            if not covered:
                findings.append("%s%s\t%s" % (tag, name, finding))
    return compared, hits, findings


def probe_all(probe, folders):
    """({file: list of PROFILE:rule:level tokens}, unreadable files, files whose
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


def run_pass(args, files, ours, rules, ids, exceptions, fresh, config, scenarios, sub, tag):
    """One configuration: validates the documents and their mutants with
    KoSIT (reports and mutants under OUT/sub) and compares them with the
    probe. Returns (compared, mutants compared, hits, findings, skipped,
    not read)."""
    out = os.path.join(OUT, sub)
    mutants_dir = os.path.join(out, "mutants")
    reports_dir = os.path.join(out, "reports")
    mutant_reports = os.path.join(out, "mutant-reports")
    if fresh:
        codes.validate(oracle.find_java(args.java), files, reports_dir, config)
    kosit, skipped = codes.kosit_verdicts(files, reports_dir, ids, scenarios)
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
        codes.validate(oracle.find_java(args.java), mutant_files, mutant_reports, config)
    mutant_files = sorted(glob.glob(os.path.join(mutants_dir, "*.xml")))
    m_kosit, m_skipped = codes.kosit_verdicts(mutant_files, mutant_reports, ids, scenarios)
    m_ours, m_unread, m_failed = probe_all(args.probe, [mutants_dir])
    compared, hits, findings = compare(kosit, reports_dir, ours, exceptions, ids, tag)
    m_compared, m_hits, m_findings = compare(m_kosit, mutant_reports, m_ours, exceptions, ids, tag)
    findings += m_findings + ["mutant " + tag + f for f in m_failed]
    skipped = [tag + s for s in skipped] + ["mutant " + tag + s for s in m_skipped]
    return compared, m_compared, hits | m_hits, findings, skipped, ["mutant " + tag + u for u in m_unread]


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
    fresh = not args.keep or not os.path.isdir(os.path.join(OUT, "fx", "reports")) or \
        not os.path.isdir(os.path.join(OUT, "cen", "reports"))
    if fresh and os.path.isdir(OUT):
        shutil.rmtree(OUT)
    ours, unread, failed = probe_all(args.probe, args.folders)
    exceptions = load_exceptions()
    passes = []
    for config, scenarios, sub, tag in ((codes.CONFIG, codes.SCENARIOS, "fx", ""),
                                        (CEN_CONFIG, CEN_SCENARIOS, "cen", "CEN/")):
        passes.append((tag or "Factur-X ",) + run_pass(args, files, ours, rules, ids, exceptions, fresh, config,
                                                        scenarios, sub, tag))
    findings = list(failed)
    hits = set()
    empty = []
    for label, compared, m_compared, p_hits, p_findings, skipped, m_unread in passes:
        print("%s: %d documents and %d mutants compared" % (label.rstrip("/ "), compared, m_compared))
        if not compared or not m_compared:
            empty.append(label.rstrip("/ "))
        hits |= p_hits
        findings += p_findings
        for s in skipped:
            print("  skipped: " + s)
        for u in m_unread:
            print("  not read: " + u)
    for u in unread:
        print("  not read: " + u)
    if empty:
        for f in findings:
            print("  " + f)
        sys.exit("nothing compared in %s: did the KoSIT validator run? Reports in %s" % (", ".join(empty), OUT))
    print("%d cardinality asserts; KoSIT reports %d of them at least once" % (len(ids), len(hits)))
    # every level the XRechnung configuration sets must have been compared
    # at least once (with the default folders)
    cen_levels = json.load(open(CARDS, encoding="utf-8")).get("cen_levels", {})
    print("CEN: levels of %d asserts compared in the XRechnung scenarios" % len(CEN_LEVELS_COMPARED))
    if args.folders == codes.FOLDERS:
        for rid in sorted(set(cen_levels) - CEN_LEVELS_COMPARED):
            findings.append("CEN/\tlevel of %s (%s in XRechnung) never compared" % (rid, cen_levels[rid]))
    for f in findings:
        print("  " + f)
    unused = [e for e in exceptions if not e[2]]
    for e in unused:
        print("  unused exception: %s\t%s" % (e[0], e[1]))
    missing = [s for p in passes for s in p[5] if s.endswith("(no report)")]
    if findings or unused or missing:
        print("%d unexpected difference(s), %d unused exception(s), %d missing report(s)" %
              (len(findings), len(unused), len(missing)))
        return 1
    print("no unexpected difference")
    return 0


if __name__ == "__main__":
    sys.exit(main())
