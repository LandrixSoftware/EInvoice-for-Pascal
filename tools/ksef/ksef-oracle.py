#!/usr/bin/env python3
"""Oracle for LandrixEInvoiceKsef: compares the check and the HTML page of
KSeF FA(3) invoices with other engines.

  schema  verdict and the lines of the errors against xmllint
  page    byte for byte against Saxon (the one inside the KoSIT validator)

Corpus: tests/data/ksef/ and tests/data/local/ksef/ (every *.xml), and mutants
of each valid invoice: every leaf element once emptied, once given an
unlikely value, and every element once removed and once doubled (a sample of
--mutants per invoice, chosen evenly). The pages of the mutants are compared
too.

The official files refer to each other by http addresses. For the reference
engines the script copies them to build/ksef-oracle/files/ with these
addresses replaced by the plain file names; the library reads the originals.

Needs addons/ksef/install-ksef.ps1, the probe (./tools/build.ps1 fpc322-win64
-Program tools/ksef/KsefProbe.dpr -NoRun), addons/java-tools/install-tools.ps1
(validator, Java runtime) and xmllint (on Windows the one in WSL).

Usage:
  python tools/ksef/ksef-oracle.py [--probe <exe>] [--java <java>] [--mutants 60]
Output in build/ksef-oracle/. Exit code 0 = no difference.
"""

import argparse
import copy
import glob
import os
import platform
import re
import shutil
import subprocess
import sys
import xml.etree.ElementTree as ET
import xml.parsers.expat

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
TOOLS = os.path.join(REPO, "addons", "java-tools")
FA3 = os.path.join(REPO, "addons", "ksef", "fa3")
WORK = os.path.join(REPO, "build", "ksef-oracle")
CORPUS = [os.path.join(REPO, "tests", "data", "ksef"), os.path.join(REPO, "tests", "data", "local", "ksef")]
NS = "http://crd.gov.pl/wzor/2025/06/25/13775/"


def find_java(explicit):
    if explicit:
        return explicit
    osname = {"Windows": "windows", "Darwin": "macos"}.get(platform.system(), "linux")
    arch = "aarch64" if platform.machine().lower() in ("arm64", "aarch64") else "x64"
    exe = "java.exe" if osname == "windows" else "java"
    for c in (os.path.join(TOOLS, "jre", "%s-%s" % (osname, arch), "bin", exe),
              os.path.join(TOOLS, "jre", "%s-%s" % (osname, arch), "Contents", "Home", "bin", exe)):
        if os.path.isfile(c):
            return c
    return shutil.which("java") or sys.exit("no Java runtime: run addons/java-tools/install-tools.ps1")


def local_copies(folder):
    """The official files with plain file names in place of the addresses."""
    os.makedirs(folder)
    names = [n for n in os.listdir(FA3) if n.endswith((".xsd", ".xsl"))]
    for n in names:
        data = open(os.path.join(FA3, n), "rb").read()
        for m in names:
            data = re.sub(rb"http://crd\.gov\.pl/[A-Za-z0-9/]*/" + re.escape(m.encode()), m.encode(), data)
        open(os.path.join(folder, n), "wb").write(data)


def mutants(data, limit):
    """(name, bytes) of changed copies of a valid invoice; one element per
    line, so that the line of an error names one place."""
    root = ET.fromstring(data)
    count = len(list(root.iter()))
    plans = []
    for i in range(1, count):
        leaf = len(list(root.iter())[i]) == 0
        for kind in (("empty", "value") if leaf else ()) + ("removed", "doubled"):
            plans.append((i, kind))
    step = max(1.0, len(plans) / float(limit))
    chosen = [plans[int(k * step)] for k in range(min(limit, len(plans)))]
    for i, kind in chosen:
        tree = copy.deepcopy(root)
        elem = list(tree.iter())[i]
        parent = next(p for p in tree.iter() if elem in list(p))
        if kind == "empty":
            elem.text = None
        elif kind == "value":
            elem.text = "x-1"
        elif kind == "removed":
            parent.remove(elem)
        else:
            parent.insert(list(parent).index(elem), copy.deepcopy(elem))
        for e in tree.iter():
            e.tail = "\n"
            if len(e):
                e.text = "\n"
        yield "%03d-%s" % (i, kind), ET.tostring(tree, encoding="utf-8", xml_declaration=True)


def run_xmllint(folder, src):
    """{name: set of error lines} of the invalid files."""
    if os.name == "nt":
        def wsl(p):
            p = os.path.abspath(p).replace("\\", "/")
            return "/mnt/" + p[0].lower() + p[2:]
        cmd = ["wsl.exe", "-e", "bash", "-c",
               "cd '%s' && xmllint --nonet --noout --schema '%s/schemat.xsd' *.xml 2>&1" % (wsl(src), wsl(folder))]
    else:
        cmd = ["bash", "-c", "cd '%s' && xmllint --nonet --noout --schema '%s/schemat.xsd' *.xml 2>&1"
               % (src, folder)]
    res = subprocess.run(cmd, stdout=subprocess.PIPE)
    text = res.stdout.decode("utf-8", "replace")
    valid = set(re.findall(r"^(\S+\.xml) validates$", text, re.M))
    invalid = {}
    for m in re.finditer(r"^(\S+\.xml):(\d+): ", text, re.M):
        invalid.setdefault(m.group(1), set()).add(int(m.group(2)))
    for m in re.finditer(r"^(\S+\.xml) fails to validate$", text, re.M):
        invalid.setdefault(m.group(1), set())
    names = set(os.path.basename(f) for f in glob.glob(os.path.join(src, "*.xml")))
    if valid | set(invalid) != names or valid & set(invalid):
        sys.exit("xmllint gave no clear verdict:\n" + text[:2000])
    return invalid


def run_saxon(java, folder, src, dst):
    """Writes the pages; returns {name: message} of the refused files and the
    console text."""
    jar = glob.glob(os.path.join(TOOLS, "validator", "validator-*-standalone.jar"))
    if not jar:
        sys.exit("KoSIT validator missing: run addons/java-tools/install-tools.ps1")
    os.makedirs(dst)
    res = subprocess.run([java, "-cp", jar[0], "net.sf.saxon.Transform", "-s:" + src,
                          "-xsl:" + os.path.join(folder, "styl.xsl"), "-o:" + dst],
                         stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    text = res.stdout.decode("utf-8", "replace")
    # a failed run leaves an unfinished page
    failed = dict(re.findall(r"^While processing (.+?\.xml): (.*)$", text, re.M))
    for name in failed:
        page = os.path.join(dst, name)
        if os.path.isfile(page):
            os.remove(page)
    return failed, text


def start_lines(path):
    """{line of an end tag: line of its start tag}, the innermost element
    first. The library reports missing content at the end tag, xmllint at the
    start tag of the element."""
    out = {}
    stack = []
    parser = xml.parsers.expat.ParserCreate()
    parser.StartElementHandler = lambda name, attrs: stack.append(parser.CurrentLineNumber)
    parser.EndElementHandler = lambda name: out.setdefault(parser.CurrentLineNumber, stack.pop())
    with open(path, "rb") as f:
        parser.ParseFile(f)
    return out


def error_lines(path, errors):
    starts = start_lines(path)
    return set(starts.get(line, line) if code == "cvc-complex-type.2.4.b" else line for line, code, _ in errors)


def run_probe(probe, src, dst):
    os.makedirs(dst)
    res = subprocess.run([probe, FA3, src, dst], stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    text = res.stdout.decode("utf-8", "replace")
    if res.returncode != 0:
        sys.exit("probe failed:\n" + text[-2000:])
    out = {}
    name = None
    for line in text.splitlines():
        parts = line.split("\t")
        if parts[0]:
            name = parts[0]
            out[name] = {"valid": parts[1] == "valid", "page": parts[2], "errors": []}
        else:
            out[name]["errors"].append((int(parts[1]), parts[2], "\t".join(parts[3:])))
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--probe", default=os.path.join(REPO, "build", "fpc322-win64",
                                                    "KsefProbe" + (".exe" if os.name == "nt" else "")))
    ap.add_argument("--java")
    ap.add_argument("--mutants", type=int, default=60, help="mutants per valid invoice (default 60)")
    args = ap.parse_args()
    if not os.path.isfile(args.probe):
        sys.exit("missing probe %s: ./tools/build.ps1 fpc322-win64 -Program tools/ksef/KsefProbe.dpr -NoRun"
                 % args.probe)
    if not os.path.isfile(os.path.join(FA3, "styl.xsl")):
        sys.exit("no FA(3) files: run addons/ksef/install-ksef.ps1")
    java = find_java(args.java)

    if os.path.isdir(WORK):
        shutil.rmtree(WORK)
    files = os.path.join(WORK, "files")
    local_copies(files)
    src = os.path.join(WORK, "in")
    os.makedirs(src)
    originals = [f for d in CORPUS for f in sorted(glob.glob(os.path.join(d, "*.xml")))]
    for f in originals:
        shutil.copyfile(f, os.path.join(src, os.path.basename(f)))
    invalid = run_xmllint(files, src)
    ET.register_namespace("", NS)
    total = 0
    for f in originals:
        base = os.path.basename(f)
        if base in invalid:
            continue
        for name, data in mutants(open(f, "rb").read(), args.mutants):
            open(os.path.join(src, "%s-%s.xml" % (base[:-4], name)), "wb").write(data)
            total += 1

    invalid = run_xmllint(files, src)
    refused, messages = run_saxon(java, files, src, os.path.join(WORK, "saxon"))
    probe = run_probe(args.probe, src, os.path.join(WORK, "probe"))

    names = sorted(os.path.basename(f) for f in glob.glob(os.path.join(src, "*.xml")))
    problems = []
    pages = both = 0
    for n in names:
        p = probe.get(n)
        if p is None:
            problems.append("%s: the probe reported nothing" % n)
            continue
        if p["valid"] == (n in invalid):
            problems.append("%s: xmllint %s, probe %s %s" % (n, "invalid" if n in invalid else "valid",
                            "valid" if p["valid"] else "invalid", p["errors"][:2]))
        elif n in invalid and error_lines(os.path.join(src, n), p["errors"]) != invalid[n]:
            problems.append("%s: error lines xmllint %s, probe %s" % (n, sorted(invalid[n]), p["errors"][:4]))
        a = os.path.join(WORK, "saxon", n)
        b = os.path.join(WORK, "probe", n[:-4] + ".html")
        if not os.path.isfile(a) and not os.path.isfile(b):
            # the one reason known: a control character HTML does not allow
            if "Illegal HTML character" in refused.get(n, "") and "SERE0014" in p["page"]:
                both += 1
            else:
                problems.append("%s: no page: Saxon %s, probe %s" % (n, refused.get(n, "(no message)"), p["page"]))
        elif not os.path.isfile(a) or not os.path.isfile(b):
            problems.append("%s: page only of %s (%s)" % (n, "the probe" if os.path.isfile(b) else "Saxon", p["page"]))
        else:
            x, y = open(a, "rb").read(), open(b, "rb").read()
            if x == y:
                pages += 1
            else:
                i = next((i for i in range(min(len(x), len(y))) if x[i] != y[i]), min(len(x), len(y)))
                problems.append("%s: page differs at byte %d: Saxon %r, probe %r"
                                % (n, i, x[max(0, i - 30):i + 40], y[max(0, i - 30):i + 40]))
    print("%d invoices, %d mutants: %d valid, %d invalid (xmllint); %d pages identical, %d refused by both"
          % (len(originals), total, len(names) - len(invalid), len(invalid), pages, both))
    if not pages:
        print(messages[-2000:])
        problems.append("Saxon and the probe share no page")
    for p in problems:
        print(p)
    print("%d problem(s)" % len(problems))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
