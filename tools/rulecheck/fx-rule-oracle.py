#!/usr/bin/env python3
"""Negative oracle for the business rule checks of the Factur-X targets: the
ZUGFeRD examples (corpus zugferd26 of tools/testdata/sync-local.py) and the
local CII examples (tests/data/local/cii, git-ignored) are mutated by a
fixed list of mutators, each aimed at rules whose test changed with
Factur-X 1.10 (a payee account removed, payment terms removed, VAT
categories swapped for IGIC or IPSI, the seller VAT identifier given another
prefix, a category on GROUP or DETAIL lines, a line net amount moved by
0.02 or 0.03, a total BT-106 to BT-109 moved by exactly the tolerance of
BR-FXEXT-CO-10 to -13, also after raising the allowance or charge amounts
by a fraction, ...). Originals and mutants are validated with the KoSIT validator
and the ZUGFeRD configuration and read and checked with RuleCheckProbe
-levels (LandrixEInvoiceCheckInvoice against the detected specification).
For every document of a Factur-X scenario with a schematron result, the
rules the library implements must agree, warnings included: 'missed' means
KoSIT reports the rule and the library does not, 'extra' the other way
round; a warning is written 'ID(w)'.

Known differences are listed in tools/rulecheck/fx-rule-exceptions.txt
('file<TAB>missed RULE' or 'file<TAB>extra RULE', each with a reason; '*'
in the file name stands for any text); an unused line is an error.

Needs addons/java-tools/install-tools.ps1 (validator, ZUGFeRD configuration,
Java runtime), tools/testdata/sync-local.py and the probe:
  ./tools/build.ps1 fpc322-win64 -Program tools/rulecheck/RuleCheckProbe.dpr -NoRun

Usage:
  python tools/rulecheck/fx-rule-oracle.py [--probe build/fpc322-win64/RuleCheckProbe.exe]
      [--java <java>] [--keep] [--mutator NAME] ...
Documents and KoSIT reports are kept in build/fx-rule-oracle/ (--keep
reuses them). Exit code 0 = no unexpected difference.
"""

import argparse
import decimal
import fnmatch
import glob
import os
import re
import shutil
import subprocess
import sys
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
EXCEPTIONS = os.path.join(HERE, "fx-rule-exceptions.txt")
SOURCES = [("z26", os.path.join(REPO, "tests", "data", "local", "sweep", "zugferd26")),
           ("cii", os.path.join(REPO, "tests", "data", "local", "cii"))]
OUT = os.path.join(REPO, "build", "fx-rule-oracle")

sys.path.insert(0, HERE)
oracle = __import__("rule-oracle")
fxcode = __import__("fx-code-oracle")

RSM = "urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100"
RAM = "urn:un:unece:uncefact:data:standard:ReusableAggregateBusinessInformationEntity:100"
NS = {"rsm": RSM, "ram": RAM}


def ram(local):
    return "{%s}%s" % (RAM, local)


def remove_all(root, path):
    """Removes every element matching path (relative to some parent)."""
    count = 0
    for parent in root.iter():
        for child in list(parent):
            if child.tag == ram(path):
                parent.remove(child)
                count += 1
    return count


def set_category(root, old, new):
    count = 0
    for el in root.iter(ram("CategoryCode")):
        if (el.text or "").strip() == old:
            el.text = new
            count += 1
    return count


def m_noaccount(root):
    """BR-50, BR-61: credit transfer without the payee account."""
    return remove_all(root, "PayeePartyCreditorFinancialAccount")


def m_noterms(root):
    """BR-CO-25: no payment terms and no due date."""
    return remove_all(root, "SpecifiedTradePaymentTerms")


def vat_prefix(prefix):
    def m(root):
        count = 0
        for party in root.iter(ram("SellerTradeParty")):
            for reg in party.findall("ram:SpecifiedTaxRegistration/ram:ID", NS):
                if reg.get("schemeID") == "VA" and reg.text and len(reg.text) > 2:
                    reg.text = prefix + reg.text[2:]
                    count += 1
        return count
    m.__doc__ = "BR-CO-09: seller VAT identifier with the prefix %s" % prefix
    return m


def category(old, new):
    def m(root):
        return set_category(root, old, new)
    m.__doc__ = "VAT category rules: every %s becomes %s" % (old, new)
    return m


def m_noseller_vat(root):
    """VAT category rules 02/03: no seller VAT identifier."""
    count = 0
    for party in root.iter(ram("SellerTradeParty")):
        for reg in list(party.findall("ram:SpecifiedTaxRegistration", NS)):
            party.remove(reg)
            count += 1
    return count


def both(*mutators):
    def m(root):
        counts = [f(root) for f in mutators]
        return all(counts)
    m.__doc__ = "; ".join(f.__doc__ for f in mutators)
    return m


def m_exemption_reason(root):
    """VAT category rules 10: an exemption reason on every VAT breakdown."""
    count = 0
    for tax in root.iter(ram("ApplicableTradeTax")):
        if tax.find("ram:CalculatedAmount", NS) is None or tax.find("ram:ExemptionReason", NS) is not None:
            continue
        reason = ET.Element(ram("ExemptionReason"))
        reason.text = "Mutant"
        # ExemptionReason follows CalculatedAmount and TypeCode
        children = list(tax)
        index = [i for i, c in enumerate(children) if c.tag == ram("TypeCode")]
        tax.insert(index[0] + 1 if index else 1, reason)
        count += 1
    return count


def line_category(statuses, new):
    """Sets category new (rate 0) on the lines whose status is in statuses."""
    def m(root):
        count = 0
        for item in root.iter(ram("IncludedSupplyChainTradeLineItem")):
            status = item.find("ram:AssociatedDocumentLineDocument/ram:LineStatusReasonCode", NS)
            if status is None or (status.text or "").strip() not in statuses:
                continue
            for tax in item.findall("ram:SpecifiedLineTradeSettlement/ram:ApplicableTradeTax", NS):
                code = tax.find("ram:CategoryCode", NS)
                rate = tax.find("ram:RateApplicablePercent", NS)
                if code is not None:
                    code.text = new
                    if rate is not None:
                        rate.text = "0"
                    count += 1
        return count
    m.__doc__ = "BR-FXEXT-xx-01: category %s on the %s lines" % (new, "/".join(statuses))
    return m



def line_amount(delta):
    """Adds delta to the net amount of the first line without status or with
    status DETAIL."""
    def m(root):
        for item in root.iter(ram("IncludedSupplyChainTradeLineItem")):
            status = item.find("ram:AssociatedDocumentLineDocument/ram:LineStatusReasonCode", NS)
            if status is not None and (status.text or "").strip() != "DETAIL":
                continue
            total = item.find("ram:SpecifiedLineTradeSettlement/ram:SpecifiedTradeSettlementLineMonetarySummation/"
                              "ram:LineTotalAmount", NS)
            if total is None or not (total.text or "").strip():
                continue
            total.text = str(decimal.Decimal(total.text.strip()) + decimal.Decimal(delta))
            return 1
        return 0
    m.__doc__ = "BR-FXEXT-CO-32: %s on the net amount of a DETAIL line" % delta
    return m


UDT_INDICATOR = "{urn:un:unece:uncefact:data:standard:UnqualifiedDataType:100}Indicator"


def header_total(element, sign, fraction=None):
    """Moves a total of an EXTENDED invoice by exactly the tolerance of its
    rule (0.01 per counted amount): BT-106 (BR-FXEXT-CO-10, every line),
    BT-107 (CO-11, the allowances), BT-108 (CO-12, the charges and logistics
    service charges), BT-109 (CO-13, the lines without status or with status
    DETAIL, the allowances and charges). With fraction (BT-107 and BT-108
    only), every document allowance or charge amount is first raised by it
    and the total with them, so that the sums are no longer exact binary
    fractions; documents with logistics service charges are left out."""
    def m(root):
        guideline = root.find("rsm:ExchangedDocumentContext/ram:GuidelineSpecifiedDocumentContextParameter/ram:ID", NS)
        if guideline is None or "extended" not in (guideline.text or "").lower():
            return 0
        settlement = root.find("rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement", NS)
        if settlement is None:
            return 0
        total = settlement.find("ram:SpecifiedTradeSettlementHeaderMonetarySummation/ram:" + element, NS)
        if total is None or not (total.text or "").strip():
            return 0
        lines = root.findall("rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem", NS)
        detail = 0
        for item in lines:
            status = item.find("ram:AssociatedDocumentLineDocument/ram:LineStatusReasonCode", NS)
            if status is None or (status.text or "").strip() == "DETAIL":
                detail += 1
        allowances = charges = 0
        raised = []
        for ac in settlement.findall("ram:SpecifiedTradeAllowanceCharge", NS):
            indicator = ac.find("ram:ChargeIndicator/" + UDT_INDICATOR, NS)
            value = (indicator.text or "").strip() if indicator is not None else ""
            if value in ("true", "1"):
                charges += 1
                if element == "ChargeTotalAmount":
                    raised.append(ac)
            elif value in ("false", "0"):
                allowances += 1
                if element == "AllowanceTotalAmount":
                    raised.append(ac)
        logistics = len(settlement.findall("ram:SpecifiedLogisticsServiceCharge", NS))
        charges += logistics
        moved = decimal.Decimal(0)
        if fraction is not None:
            if logistics or not raised:
                return 0
            for ac in raised:
                amount = ac.find("ram:ActualAmount", NS)
                if amount is None or not (amount.text or "").strip():
                    return 0
                amount.text = str(decimal.Decimal(amount.text.strip()) + decimal.Decimal(fraction))
                moved += decimal.Decimal(fraction)
        count = {"LineTotalAmount": len(lines), "AllowanceTotalAmount": allowances, "ChargeTotalAmount": charges,
                 "TaxBasisTotalAmount": detail + allowances + charges}[element]
        if count == 0:
            return 0
        total.text = str(decimal.Decimal(total.text.strip()) + moved + sign * decimal.Decimal("0.01") * count)
        return 1
    m.__doc__ = "BR-FXEXT-CO-10 to -13: %s moved by %s the tolerance%s" % (
        element, "+" if sign > 0 else "-", "" if fraction is None else ", amounts raised by " + fraction)
    return m


MUTATORS = {
    "noaccount": m_noaccount,
    "noterms": m_noterms,
    "vat-el": vat_prefix("EL"),
    "vat-an": vat_prefix("AN"),
    "vat-ss": vat_prefix("SS"),
    "s-to-l": category("S", "L"),
    "s-to-m": category("S", "M"),
    "z-to-l": category("Z", "L"),
    "z-to-m": category("Z", "M"),
    "noseller-vat": m_noseller_vat,
    "s-to-l-novat": both(category("S", "L"), m_noseller_vat),
    "s-to-m-novat": both(category("S", "M"), m_noseller_vat),
    "s-to-l-reason": both(category("S", "L"), m_exemption_reason),
    "s-to-m-reason": both(category("S", "M"), m_exemption_reason),
    "group-z": line_category(("GROUP", "INFORMATION"), "Z"),
    "detail-z": line_category(("DETAIL",), "Z"),
    "line-2c": line_amount("0.02"),
    "line-3c": line_amount("0.03"),
    "bt106-up": header_total("LineTotalAmount", 1),
    "bt106-down": header_total("LineTotalAmount", -1),
    "bt107-up": header_total("AllowanceTotalAmount", 1),
    "bt107-down": header_total("AllowanceTotalAmount", -1),
    "bt108-up": header_total("ChargeTotalAmount", 1),
    "bt108-down": header_total("ChargeTotalAmount", -1),
    "bt109-up": header_total("TaxBasisTotalAmount", 1),
    "bt109-down": header_total("TaxBasisTotalAmount", -1),
    "bt107-frac-up": header_total("AllowanceTotalAmount", 1, "0.23"),
    "bt107-frac-down": header_total("AllowanceTotalAmount", -1, "0.23"),
    "bt108-frac-up": header_total("ChargeTotalAmount", 1, "0.23"),
    "bt108-frac-down": header_total("ChargeTotalAmount", -1, "0.23"),
}


def register_namespaces(source):
    for _, (prefix, uri) in ET.iterparse(source, events=("start-ns",)):
        ET.register_namespace(prefix, uri)


def mutate(source, target, mutator):
    register_namespaces(source)
    tree = ET.parse(source)
    if not mutator(tree.getroot()):
        return False
    tree.write(target, encoding="utf-8", xml_declaration=True)
    return True


def implemented():
    """Rule identifiers the library implements, with the Factur-X 1.10 names
    of the IGIC and IPSI groups (BR-IG, BR-IP) next to the older ones."""
    rules = oracle.implemented_rules()
    for r in list(rules):
        for old, new in (("-AF-", "-IG-"), ("-AG-", "-IP-")):
            if old in r:
                rules.add(r.replace(old, new))
    return rules


def kosit_verdicts(files, out, rules):
    """{file: set of 'ID' (error) and 'ID(w)' (warning)} for documents of a
    Factur-X scenario with a schematron result, and the list of the others."""
    result, skipped = {}, []
    for f in files:
        name = os.path.basename(f)
        report = os.path.join(out, name[:-4] + "-report.xml")
        if not os.path.isfile(report):
            skipped.append(name + " (no report)")
            continue
        text = open(report, encoding="utf-8").read()
        if "</rep:report>" not in text[-200:]:
            skipped.append(name + " (no report)")
            continue
        scenario = re.search(r"<rep:scenarioMatched>[\s\S]*?<s:name>([^<]*)</s:name>", text)
        if not scenario or scenario.group(1).strip() not in fxcode.SCENARIOS:
            skipped.append(name + " (scenario %s)" % (scenario.group(1).strip() if scenario else "none"))
            continue
        if 'id="val-sch.' not in text:
            skipped.append(name + " (no schematron result)")
            continue
        codes = set()
        for level, code in re.findall(r'<rep:message [^>]*level="(\w+)"[^>]*code="([^"]+)"', text):
            if code not in rules:
                continue
            if level == "error":
                codes.add(code)
            elif level == "warning":
                codes.add(code + "(w)")
        result[name] = codes
    return result, skipped


def probe(probe_exe, folder, rules):
    res = subprocess.run([probe_exe, "-levels", folder], stdout=subprocess.PIPE, check=True)
    result, unread = {}, []
    for line in res.stdout.decode("utf-8", "replace").splitlines():
        parts = line.rstrip("\r").split("\t")
        if len(parts) < 2:
            continue
        if parts[1] != "ok":
            unread.append("%s (%s %s)" % (parts[0], parts[1], parts[2] if len(parts) > 2 else ""))
            continue
        ids = parts[2].split() if len(parts) > 2 else []
        result[parts[0]] = set(i for i in ids if i.replace("(w)", "") in rules)
    return result, unread


def selected(name, mutators):
    """True if the document NAME is part of a run with the selection MUTATORS (None: all)."""
    if not mutators:
        return True
    for m in MUTATORS:
        if name.endswith("-m-" + m + ".xml"):
            return m in mutators
    return True


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--probe", default=os.path.join(REPO, "build", "fpc322-win64", "RuleCheckProbe.exe"))
    ap.add_argument("--java")
    ap.add_argument("--keep", action="store_true", help="reuse the documents and KoSIT reports of an earlier run")
    ap.add_argument("--mutator", action="append", choices=sorted(MUTATORS),
                    help="only these mutators (default: all)")
    args = ap.parse_args()
    if args.keep and args.mutator:
        ap.error("--mutator needs a fresh run (--keep reuses the documents and the selection of the earlier run)")
    if not os.path.isfile(args.probe):
        sys.exit("probe not found: %s (build it, see --help)" % args.probe)
    docs = os.path.join(OUT, "docs")
    reports = os.path.join(OUT, "reports")
    selection = os.path.join(OUT, "mutators.txt")
    if args.keep and os.path.isfile(selection):
        # the kept documents come from a run with a selection of mutators
        with open(selection) as f:
            args.mutator = f.read().split() or None
    if not args.keep or not os.path.isdir(reports):
        if os.path.isdir(OUT):
            shutil.rmtree(OUT)
        os.makedirs(docs)
        bases = []
        for prefix, folder in SOURCES:
            for f in sorted(glob.glob(os.path.join(folder, "**", "*.xml"), recursive=True)):
                # blanks (one example name ends in a blank) do not survive the KoSIT report names
                name = re.sub(r"\s+", "_", os.path.basename(f)[:-4].strip()) + ".xml"
                target = os.path.join(docs, "%s_%s" % (prefix, name))
                shutil.copyfile(f, target)
                bases.append(target)
        if not bases:
            sys.exit("no documents: run tools/testdata/sync-local.py")
        if args.mutator:
            with open(selection, "w") as f:
                f.write(" ".join(sorted(args.mutator)) + "\n")
        for base in bases:
            for name in sorted(args.mutator or MUTATORS):
                target = base[:-4] + "-m-" + name + ".xml"
                try:
                    mutate(base, target, MUTATORS[name])
                except ET.ParseError:
                    pass
        fxcode.validate(oracle.find_java(args.java), sorted(glob.glob(os.path.join(docs, "*.xml"))), reports)
    rules = implemented()
    files = sorted(glob.glob(os.path.join(docs, "*.xml")))
    kosit, skipped = kosit_verdicts(files, reports, rules)
    ours, unread = probe(args.probe, docs, rules)
    exceptions = oracle.load_exceptions(EXCEPTIONS)
    findings, compared, by_rule, lost = [], 0, {}, []
    for name in sorted(kosit):
        if name not in ours:
            # KoSIT judged it under a Factur-X scenario, the probe did not read it
            lost.append(name)
            continue
        compared += 1
        for rid in sorted(kosit[name] ^ ours[name]):
            finding = ("missed " if rid in kosit[name] else "extra ") + rid
            covered = False
            for e in exceptions:
                if fnmatch.fnmatchcase(name, e[0]) and e[1] == finding:
                    e[2] = True
                    covered = True
            if not covered:
                findings.append("%s\t%s" % (name, finding))
                by_rule[finding] = by_rule.get(finding, 0) + 1
    if not compared:
        sys.exit("nothing compared: did the KoSIT validator run? Reports in %s" % reports)
    hits = set()
    for codes in kosit.values():
        hits |= codes
    print("%d documents compared (%d files), KoSIT reports %d implemented rules at least once" %
          (compared, len(files), len(hits)))
    # documents of another scenario (XRechnung, the generic EN 16931 one) and documents the probe
    # cannot assign to a specification are counted, not listed
    reasons = {}
    for s in skipped:
        reason = s.split(" (", 1)[1][:-1]
        reasons[reason] = reasons.get(reason, 0) + 1
    for reason, count in sorted(reasons.items()):
        print("  skipped: %d (%s)" % (count, reason))
    unread_kinds = {}
    for u in unread:
        kind = u.split(" (", 1)[1].split()[0]
        unread_kinds[kind] = unread_kinds.get(kind, 0) + 1
    for kind, count in sorted(unread_kinds.items()):
        print("  not read: %d (%s)" % (count, kind))
    for f in findings:
        print("  " + f)
    for finding, count in sorted(by_rule.items()):
        print("  summary: %-40s %d" % (finding, count))
    for name in lost:
        print("  not read by the probe: %s" % name)
    # with a selection of mutators only the exceptions of the unmutated documents and of the
    # selected mutators must be used
    unused = [e for e in exceptions if not e[2] and selected(e[0], args.mutator)]
    for e in unused:
        print("  unused exception: %s\t%s" % (e[0], e[1]))
    missing = [s for s in skipped if s.endswith("(no report)")]
    if findings or unused or missing or lost:
        print("%d unexpected difference(s), %d unused exception(s), %d missing report(s), %d not read" %
              (len(findings), len(unused), len(missing), len(lost)))
        return 1
    print("no unexpected difference")
    return 0


if __name__ == "__main__":
    sys.exit(main())
