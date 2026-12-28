#!/usr/bin/env python3
"""Oracle for the EN 16931 rules: the unit test sets of CEN/TC 434
(ConnectingEurope/eInvoicing-EN16931, test/Invoice-unit-UBL,
test/CreditNote-unit-UBL and test/cii) hold one fragment per test with the
expected outcome of the rules in its scope ('success': the rule holds,
'error' or 'warning': it fires). Every fragment is written to
build/cen-oracle/<run>/docs/ and read and checked with RuleCheckProbe:
the tests of validation-1.3.16 with -cen (the rules of 1.3.16, the target
XRechnung 3.0 in the fragment's syntax), those of validation-1.3.17 twice
(UBL only, the CII tests are left out there: no CII target has these rules):
run 1.3.17 with -en16931 (the target plain EN 16931) and run 1.3.17-peppol
with -peppol (Peppol BIS Billing 3.1, whose EN 16931 rules are those of
1.3.17). For every expected rule
the target checks (its standard and syntax in the check table, the VAT
category rules) the verdict must agree: 'missed' means the test
expects the rule to fire and the library does not, 'extra' the other way
round. Only the rules a test names are compared, so the national rules of
the target do not matter. Fragments the probe cannot read are listed, not
compared; expected rules the target does not check are counted
(--unimplemented lists them), except those the mappers always meet
(ALWAYS_MET, as the header of LandrixEInvoiceCheck names them).

Known differences are listed in tools/rulecheck/cen-exceptions.txt
('run<TAB>file<TAB>missed RULE' or '... extra RULE', each with a reason
in the comment above; '*' in the file name stands for any text, 'all' as
run for every run); an unused line is an error.

Needs the test sets (landrix-einvoice-docs, folder CEN EN16931 validation,
see INHALT.md there) and the probe:
  ./tools/build.ps1 fpc322-win64 -Program tools/rulecheck/RuleCheckProbe.dpr -NoRun

Usage:
  python tools/rulecheck/cen-oracle.py [--version 1.3.16|1.3.17|1.3.17-peppol|all]
      [--tests <folder with validation-*>] [--probe <RuleCheckProbe>] [--unimplemented]
Exit code 0 = no unexpected difference.
"""

import argparse
import fnmatch
import glob
import os
import re
import shutil
import sys
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
TESTS = os.path.join(os.path.dirname(REPO), "landrix-einvoice-docs", "CEN EN16931 validation")
VERSIONS = {
    # run: (folder, probe option, test folders, {syntax: standard of the probe's target}, rule set)
    "1.3.16": ("validation-1.3.16-b6c9e06", "-cen", ["Invoice-unit-UBL", "CreditNote-unit-UBL", "cii"],
               {"esy_UBL": "est_XRechnung", "esy_CII": "est_XRechnung"}, "1316"),
    "1.3.17": ("validation-1.3.17-6e35e0a", "-en16931", ["Invoice-unit-UBL", "CreditNote-unit-UBL"],
               {"esy_UBL": "est_EN16931", "esy_CII": "est_EN16931"}, "1317"),
    "1.3.17-peppol": ("validation-1.3.17-6e35e0a", "-peppol", ["Invoice-unit-UBL", "CreditNote-unit-UBL"],
                      {"esy_UBL": "est_PeppolBIS", "esy_CII": "est_PeppolBIS"}, "1317"),
}
# the rules the mappers always meet (no row; the header of LandrixEInvoiceCheck names them); not compared
ALWAYS_MET = set(["BR-01", "BR-12", "BR-13", "BR-14", "BR-15", "BR-22", "BR-24", "BR-26", "BR-31", "BR-36", "BR-41",
                  "BR-43", "BR-45", "BR-46", "BR-48", "BR-49", "BR-CO-19", "BR-CO-20", "UBL-DT-01", "UBL-SR-12",
                  "UBL-SR-18", "UBL-SR-42", "UBL-SR-43", "UBL-SR-44"])
EXCEPTIONS = os.path.join(HERE, "cen-exceptions.txt")
OUT = os.path.join(REPO, "build", "cen-oracle")
VEFA = "{http://difi.no/xsd/vefa/validator/1.0}"

sys.path.insert(0, HERE)
oracle = __import__("rule-oracle")


def extract(folder, subfolders, docs):
    """{file: {'success': set, 'fire': set}} of every test fragment; the
    file name is <subfolder>-<test set>-<number>.xml."""
    cases = {}
    for sub in subfolders:
        for path in sorted(glob.glob(os.path.join(folder, "test", sub, "*.xml"))):
            stem = sub + "-" + os.path.splitext(os.path.basename(path))[0]
            root = ET.parse(path).getroot()
            if root.tag != VEFA + "testSet":
                sys.exit("%s: no testSet" % path)
            for n, test in enumerate(root.findall(VEFA + "test"), 1):
                expect = test.find(VEFA + "assert")
                documents = [c for c in test if not c.tag.startswith(VEFA)]
                if expect is None or len(documents) != 1:
                    sys.exit("%s: test %d has no assert or not one document" % (path, n))
                name = "%s-%02d.xml" % (stem, n)
                if name in cases:
                    sys.exit("%s: test name %s occurs twice" % (path, name))
                cases[name] = {
                    "success": set(e.text.strip() for e in expect.findall(VEFA + "success")),
                    "fire": set(e.text.strip() for e in expect.findall(VEFA + "error")) |
                            set(e.text.strip() for e in expect.findall(VEFA + "warning")),
                }
                ET.ElementTree(documents[0]).write(os.path.join(docs, name), encoding="utf-8",
                                                   xml_declaration=True)
    return cases


def applicable_rules(standards, ruleset):
    """{syntax: set of rule IDs} the library checks for the target of each
    syntax (standards: {syntax: standard}): the non-legacy rows of LandrixEInvoiceCheck whose standards and
    syntaxes include it, and the VAT category rules (rule-oracle's list, with
    the group names of the rule set: CEN 1.3.17 names AF and AG IG and IP)."""
    text = open(oracle.CHECK_UNIT, encoding="utf-8").read()
    consts = {
        "AllStandards": {"est_XRechnung", "est_FacturX", "est_PeppolBIS", "est_EN16931"},
        "AllSyntaxes": {"esy_CII", "esy_UBL"},
    }
    for name, items in re.findall(r"^\s+(\w+Standards) = \[([^\]]*)\];", text, re.M):
        if ".." not in items:
            consts[name] = set(i.strip() for i in items.split(","))

    def members(expr):
        expr = expr.strip()
        if expr in consts:
            return consts[expr]
        if expr.startswith("[") and expr.endswith("]"):
            return set(i.strip() for i in expr[1:-1].split(","))
        sys.exit("unknown set in the check table: %s" % expr)

    rows = re.findall(r"\(ID: '([^']+)'; Standards: ([^;]+); Syntaxes: ([^;]+);[^()]*?Legacy: (True|False);", text)
    if len(rows) != len(re.findall(r"\(ID: '[^']+';", text)):
        sys.exit("not every check row has the form ID; Standards; Syntaxes: adjust applicable_rules")
    implemented = oracle.implemented_rules()
    vat = set(r for r in implemented if r not in set(row[0] for row in rows))
    if ruleset == "1317":
        vat = set(r.replace("BR-AF-", "BR-IG-").replace("BR-AG-", "BR-IP-") for r in vat)
    result = {}
    for syntax in ("esy_CII", "esy_UBL"):
        ids = set(rid for rid, std, syn, legacy in rows
                  if legacy == "False" and rid in implemented and standards[syntax] in members(std) and
                  syntax in members(syn))
        result[syntax] = ids | vat
    return result


def load_exceptions():
    items = []
    if os.path.isfile(EXCEPTIONS):
        for line in open(EXCEPTIONS, encoding="utf-8"):
            line = line.rstrip("\r\n")
            if not line.strip() or line.startswith("#"):
                continue
            parts = line.split("\t")
            if len(parts) != 3:
                sys.exit("%s: not version<TAB>file<TAB>finding: %s" % (EXCEPTIONS, line))
            items.append([parts[0], parts[1], parts[2], False])
    return items


def run(version, args, exceptions):
    folder, option, subfolders, standards, ruleset = VERSIONS[version]
    applicable = applicable_rules(standards, ruleset)
    folder = os.path.join(args.tests, folder)
    if not os.path.isdir(folder):
        sys.exit("test sets not found: %s" % folder)
    out = os.path.join(OUT, version)
    docs = os.path.join(out, "docs")
    if os.path.isdir(out):
        shutil.rmtree(out)
    os.makedirs(docs)
    cases = extract(folder, subfolders, docs)
    if not cases:
        sys.exit("no test fragments in %s" % folder)
    ours, unread = oracle.probe_verdicts_args(args.probe, [option, docs])
    findings = []
    compared = 0
    rules_compared = set()
    lacking = {}
    for name in sorted(cases):
        if name not in ours:
            continue
        expected = cases[name]
        rules = applicable["esy_CII" if name.startswith("cii-") else "esy_UBL"]
        if rules & (expected["success"] | expected["fire"]):
            compared += 1
        for rid in sorted(expected["success"] | expected["fire"]):
            if rid in ALWAYS_MET:
                continue
            if rid not in rules:
                lacking[rid] = lacking.get(rid, 0) + 1
                continue
            rules_compared.add(rid)
            fires = rid in ours[name]
            if fires == (rid in expected["fire"]):
                continue
            finding = ("extra " if fires else "missed ") + rid
            covered = False
            for e in exceptions:
                if e[0] in (version, "all") and fnmatch.fnmatchcase(name, e[1]) and e[2] == finding:
                    e[3] = True
                    covered = True
            if not covered:
                findings.append("%s\t%s\t%s" % (version, name, finding))
    if not compared:
        sys.exit("nothing compared: did the probe read the fragments? Files in %s" % docs)
    print("%s: %d test fragments read, %d of them name a rule the target checks; %d rules compared, "
          "%d expected rules not checked for the target" %
          (version, len(ours), compared, len(rules_compared), len(lacking)))
    if args.unimplemented:
        for rid in sorted(lacking):
            print("  not checked: %s (%d tests)" % (rid, lacking[rid]))
    for u in unread:
        print("  not read: " + u)
    for f in findings:
        print("  " + f)
    return findings


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--version", default="all", choices=sorted(VERSIONS) + ["all"])
    ap.add_argument("--tests", default=TESTS)
    ap.add_argument("--probe", default=os.path.join(REPO, "build", "fpc322-win64", "RuleCheckProbe.exe"))
    ap.add_argument("--unimplemented", action="store_true", help="list the expected rules the target does not check")
    args = ap.parse_args()
    if not os.path.isfile(args.probe):
        sys.exit("probe not found: %s (build it, see --help)" % args.probe)
    exceptions = load_exceptions()
    versions = sorted(VERSIONS) if args.version == "all" else [args.version]
    findings = []
    for version in versions:
        findings += run(version, args, exceptions)
    unused = [e for e in exceptions if not e[3] and (args.version == "all" or e[0] in (args.version, "all"))]
    for e in unused:
        print("  unused exception: %s\t%s\t%s" % (e[0], e[1], e[2]))
    if findings or unused:
        print("%d unexpected difference(s), %d unused exception(s)" % (len(findings), len(unused)))
        return 1
    print("no unexpected difference")
    return 0


if __name__ == "__main__":
    sys.exit(main())
