#!/usr/bin/env python3
"""Runs veraPDF on the PDFs of the PDF/A unit tests and compares.

The test runner writes the PDF of every CheckOutcome call (unit
tests/LandrixEInvoiceTestPdfSyntax.pas) with -pdfa-dump=<folder>, together
with the rule the test asserts, the expected outcome, the test message and
the outcome of every rule of the native check. This script runs veraPDF 1.30.4
under PDF/A-3b on those PDFs and reports, for each PDF:

- a rule the native check fails that veraPDF does not fail,
- a rule the native check passes that veraPDF fails,
- a test that expects the native check to be incomplete because veraPDF
  stops ("stop" or "throw" in its message) while veraPDF ends normally,
- a PDF veraPDF does not end normally on while the native check decides a
  rule,
- a PDF the native check expects veraPDF to stop on (every rule open) while
  veraPDF ends normally.

So every outcome a test asserts, and every other certain outcome of the
native check on the same PDF, is checked against veraPDF itself. Known
differences go to tools/pdfcheck/test-exceptions.txt (test message<TAB>rule
or *<TAB>reason; an unused line is an error).

Needs addons/java-tools/install-tools.ps1 (veraPDF 1.30.4, Java runtime) and a
test runner built for the toolchain (./tools/build.ps1 <tc> -NoRun).

Usage: python tools/pdfcheck/test-oracle.py [--toolchain fpc322-win64] [--java <java>] [--jobs 4] [--keep]
Output in build/test-oracle/. Exit code 0 when there is no unexpected difference.
"""

import argparse
import json
import os
import shutil
import subprocess
import sys
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
WORK = os.path.join(REPO, "build", "test-oracle")
EXCEPTIONS = os.path.join(HERE, "test-exceptions.txt")
sys.path.insert(0, HERE)


def load_glyph_oracle():
    import importlib.util
    spec = importlib.util.spec_from_file_location("glyph_oracle", os.path.join(HERE, "glyph-oracle.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def run_tests(toolchain):
    exe = os.path.join(REPO, "build", toolchain, "LandrixEInvoiceTests" + (".exe" if os.name == "nt" else ""))
    if not os.path.isfile(exe):
        sys.exit("%s missing: ./tools/build.ps1 %s -NoRun" % (exe, toolchain))
    pdfs = os.path.join(WORK, "pdfs")
    if os.path.isdir(pdfs):
        shutil.rmtree(pdfs)
    res = subprocess.run([exe, REPO, "-filter=PdfA", "-pdfa-dump=" + pdfs], stdout=subprocess.PIPE,
                         stderr=subprocess.STDOUT)
    out = res.stdout.decode("utf-8", "replace")
    if " test(s), " not in out:
        sys.exit("the test runner did not finish: " + out[-2000:])
    if res.returncode != 0:
        print("warning: unit tests failed (the oracle compares what the native check decides)")
    return pdfs


def read_index(pdfs):
    cases = []
    for line in open(os.path.join(pdfs, "index.txt"), encoding="utf-8", errors="replace"):
        parts = line.rstrip("\r\n").split("\t")
        if len(parts) < 5:
            continue
        ours = dict(item.split("=", 1) for item in parts[4].split())
        stop = len(parts) > 5 and parts[5] == "stop"
        cases.append({"file": parts[0], "rule": parts[1], "expected": parts[2], "message": parts[3], "ours": ours,
                      "stop": stop})
    return cases


def run_batch(java, jar, files, report):
    """veraPDF on files; their results, None for a file veraPDF does not end
    normally on (also when the whole run breaks off: then each file alone)."""
    try:
        with open(report, "wb") as out:
            subprocess.run([java, "-jar", jar, "--format", "xml", "-f", "3b", "--maxfailuresdisplayed", "1"] + files,
                           stdout=out, stderr=subprocess.DEVNULL, timeout=120 + 10 * len(files))
        got = read_report(report)
    except (subprocess.TimeoutExpired, ET.ParseError):
        got = {}
    out = {}
    for f in files:
        name = os.path.basename(f)
        if name in got:
            out[name] = got[name]
        elif len(files) > 1:
            out.update(run_batch(java, jar, [f], report + "." + name + ".xml"))
        else:
            out[name] = None
    return out


def run_verapdf(java, jar, files, jobs):
    from concurrent.futures import ThreadPoolExecutor
    batches = [files[i:i + 20] for i in range(0, len(files), 20)]
    out = {}
    with ThreadPoolExecutor(jobs) as pool:
        for got in pool.map(lambda ib: run_batch(java, jar, ib[1], os.path.join(WORK, "report-%03d.xml" % ib[0])),
                            enumerate(batches)):
            out.update(got)
    return out


def read_report(report):
    out = {}
    root = ET.parse(report).getroot()
    for job in root.iter("job"):
        name = os.path.basename(job.findtext("item/name") or "")
        vr = job.find("validationReport")
        if vr is None or vr.get("jobEndStatus", "") != "normal":
            out[name] = None
        else:
            out[name] = set("%s-%s" % (r.get("clause"), r.get("testNumber")) for r in vr.iter("rule")
                            if r.get("status") == "failed")
    return out


def load_exceptions():
    out = {}
    if os.path.isfile(EXCEPTIONS):
        for line in open(EXCEPTIONS, encoding="utf-8"):
            line = line.rstrip("\r\n")
            if line and not line.startswith("#"):
                parts = line.split("\t")
                if len(parts) < 3 or not parts[2].strip():
                    sys.exit("%s: needs message<TAB>rule<TAB>reason: %s" % (EXCEPTIONS, line))
                out[(parts[0], parts[1])] = False
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--toolchain", default="fpc322-win64")
    ap.add_argument("--java")
    ap.add_argument("--jobs", type=int, default=4, help="veraPDF processes")
    ap.add_argument("--keep", action="store_true", help="reuse build/test-oracle (PDFs and veraPDF results)")
    args = ap.parse_args()
    go = load_glyph_oracle()
    os.makedirs(WORK, exist_ok=True)
    pdfs = os.path.join(WORK, "pdfs")
    if not (args.keep and os.path.isfile(os.path.join(pdfs, "index.txt"))):
        pdfs = run_tests(args.toolchain)
    cases = read_index(pdfs)
    results = os.path.join(WORK, "verapdf.json")
    if args.keep and os.path.isfile(results):
        with open(results, encoding="utf-8") as f:
            vera = dict((k, None if v is None else set(v)) for k, v in json.load(f).items())
    else:
        jar = os.path.join(go.TOOLS, "verapdf", "bin", "cli-%s.jar" % go.VERSION)
        if not os.path.isfile(jar):
            sys.exit("veraPDF %s missing: run addons/java-tools/install-tools.ps1" % go.VERSION)
        vera = run_verapdf(go.find_java(args.java), jar, [os.path.join(pdfs, c["file"]) for c in cases], args.jobs)
        with open(results, "w", encoding="utf-8") as f:
            json.dump(dict((k, None if v is None else sorted(v)) for k, v in vera.items()), f, indent=0)
    exceptions = load_exceptions()
    problems = []

    def note(case, rule, text):
        key = (case["message"], rule)
        star = (case["message"], "*")
        if key in exceptions:
            exceptions[key] = True
        elif star in exceptions:
            exceptions[star] = True
        else:
            problems.append("%s [%s] %s: %s" % (case["file"], case["message"], rule, text))

    for case in cases:
        failed = vera.get(case["file"], None)
        stop_claim = case["expected"] == "incomplete" and any(w in case["message"].lower()
                                                              for w in ("stop", "throw"))
        if failed is None:
            decided = [r for r, o in case["ours"].items() if o in ("p", "f")]
            if decided:
                note(case, "*", "veraPDF does not end normally, the native check decides %s" % " ".join(decided[:5]))
            continue
        if stop_claim:
            note(case, case["rule"], "the test says veraPDF stops, veraPDF ends normally")
        elif case["stop"]:
            note(case, "*", "the native check expects veraPDF to stop, veraPDF ends normally")
        for rule, o in sorted(case["ours"].items()):
            if o == "f" and rule not in failed:
                note(case, rule, "native fails, veraPDF passes")
            elif o == "p" and rule in failed:
                note(case, rule, "native passes, veraPDF fails")
    for key, used in sorted(exceptions.items()):
        if not used:
            problems.append("unused exception: %s\t%s" % key)
    for p in problems:
        print(p)
    print("%d test PDF(s), %d difference(s)" % (len(cases), len(problems)))
    sys.exit(1 if problems else 0)


if __name__ == "__main__":
    main()
