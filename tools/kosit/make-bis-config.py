#!/usr/bin/env python3
"""Builds a KoSIT validator configuration for Peppol BIS Billing 3.1.0, which
KoSIT does not publish (its newest BIS configuration is 3.0.21): a copy of
addons/java-tools/validator-configuration-bis whose two Schematron steps run
the rules of 3.1.0 instead, CEN-EN16931-UBL.sch and PEPPOL-EN16931-UBL.sch
from tests/data/local/kosit/peppol (tools/testdata/sync-local.py).

The .sch files are compiled to XSLT with the ISO Schematron skeleton
(iso_svrl_for_xslt2.xsl of addons/java-tools/iso-schematron) on the Saxon of
the KoSIT validator jar; the result is brought into the form of KoSIT's BIS
XSLTs (apply-templates also select attributes, active-pattern carries a
"documents" attribute). Done with the 3.0.21 sources of the May 2026
release, this reproduces KoSIT's two 3.0.21 XSLTs as XML trees, except the
code 0158 in the PEPPOL list $eaid, which that source has and KoSIT's XSLT
lacks (a difference of the sources, not of the procedure). The
scenarios keep their names and steps; the XSLT locations point to the new
files and the descriptions name 3.1.0 (the date stays that of KoSIT's
release).

Output: build/kosit-bis-3.1.0/ (scenarios.xml, resources/). Used by
tools/kosit/kosit-oracle.py --corpus peppol.

Needs addons/java-tools/install-tools.ps1 (validator, JRE, validator
configuration bis, iso-schematron) and sync-local.py.

Usage:
  python tools/kosit/make-bis-config.py [--java <java>]
"""

import argparse
import glob
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
TOOLS = os.path.join(REPO, "addons", "java-tools")
SOURCE_CONFIG = os.path.join(TOOLS, "validator-configuration-bis")
RULES = os.path.join(REPO, "tests", "data", "local", "kosit", "peppol")
OUT = os.path.join(REPO, "build", "kosit-bis-3.1.0")
VERSION_DIR = "resources/peppol/billing-bis/3.1.0"
STEPS = ("CEN-EN16931-UBL", "PEPPOL-EN16931-UBL")

sys.path.insert(0, HERE)
oracle = __import__("kosit-oracle")


def kosit_form(xslt):
    """The skeleton output in the form of KoSIT's BIS XSLTs."""
    xslt, n1 = re.subn(r'(<xsl:apply-templates\s+select=")\*("\s+mode="M\d+"\s*/>)', r"\1@*|*\2", xslt)
    xslt, n2 = re.subn(r'(<svrl:active-pattern>\s*<xsl:attribute name="document">\s*'
                       r'<xsl:value-of select="document-uri\(/\)"\s*/>\s*</xsl:attribute>)',
                       r'\1<xsl:attribute name="documents"><xsl:value-of select="document-uri(/)"/>'
                       r'</xsl:attribute>', xslt)
    left = len(re.findall(r'<xsl:apply-templates\s+select="\*"\s+mode=', xslt))
    patterns = xslt.count("<svrl:active-pattern>")
    if n1 == 0 or left or n2 != patterns:
        sys.exit("unexpected skeleton output: %d apply-templates rewritten, %d left; %d of %d active-pattern"
                 % (n1, left, n2, patterns))
    return xslt


def compile_sch(java, jar, skeleton, sch, out):
    raw = out + ".raw"
    subprocess.run([java, "-cp", jar, "net.sf.saxon.Transform", "-s:" + sch, "-xsl:" + skeleton, "-o:" + raw],
                   check=True)
    with open(raw, encoding="utf-8") as f:
        text = kosit_form(f.read())
    os.remove(raw)
    with open(out, "w", encoding="utf-8") as f:
        f.write(text)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--java", help="Java runtime (default: the JRE of addons/java-tools)")
    args = ap.parse_args()
    java = oracle.find_java(args.java)
    jars = glob.glob(os.path.join(TOOLS, "validator", "validator-*-standalone.jar"))
    svrl = os.path.join(TOOLS, "iso-schematron", "svrl", "iso_svrl_for_xslt2.xsl")
    skeleton = os.path.join(TOOLS, "iso-schematron", "skeleton", "iso_schematron_skeleton_for_saxon.xsl")
    scenarios = os.path.join(SOURCE_CONFIG, "scenarios.xml")
    for path in [svrl, skeleton, scenarios] + [os.path.join(RULES, s + ".sch") for s in STEPS]:
        if not os.path.isfile(path):
            sys.exit("missing %s: run addons/java-tools/install-tools.ps1 and tools/testdata/sync-local.py" % path)
    if not jars:
        sys.exit("no KoSIT validator jar: run addons/java-tools/install-tools.ps1")
    # built next to the output and moved there only when complete, so that a
    # failed run leaves no configuration the oracle would take
    work = OUT + ".tmp"
    for folder in (work, OUT):
        if os.path.isdir(folder):
            shutil.rmtree(folder)
    shutil.copytree(SOURCE_CONFIG, work)
    target = os.path.join(work, *VERSION_DIR.split("/"))
    os.makedirs(target)
    with tempfile.TemporaryDirectory() as tmp:
        # the SVRL stylesheet imports the skeleton from its own folder
        shutil.copy(svrl, tmp)
        shutil.copy(skeleton, tmp)
        for step in STEPS:
            compile_sch(java, jars[0], os.path.join(tmp, os.path.basename(svrl)),
                        os.path.join(RULES, step + ".sch"), os.path.join(target, step + ".xslt"))
    path = os.path.join(work, "scenarios.xml")
    with open(path, encoding="utf-8") as f:
        text = f.read()
    text, n = re.subn(r"resources/peppol/billing-bis/[0-9.]+/(%s)\.xslt" % "|".join(STEPS),
                      VERSION_DIR + r"/\1.xslt", text)
    # two scenarios (invoice, credit note), each with both steps
    for step in STEPS:
        found = text.count("<location>%s/%s.xslt</location>" % (VERSION_DIR, step))
        if found != 2:
            sys.exit("scenarios.xml: %s found %d times, expected 2" % (step, found))
    if n != 4 or re.search(r"resources/peppol/billing-bis/(?!3\.1\.0/)[^<]*\.xslt", text):
        sys.exit("scenarios.xml: unexpected Schematron steps (%d rewritten)" % n)
    # the descriptions name the release of the rules
    text = text.replace("Peppol BIS 3.0.21 (Mai 2026)", "Peppol BIS 3.1.0 (Dezember 2026)").replace(
        "Peppol Billing v3.0.21", "Peppol Billing v3.1.0")
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)
    os.rename(work, OUT)
    print("%s: %d Schematron step locations now run Peppol BIS 3.1.0" % (os.path.relpath(OUT, REPO), n))


if __name__ == "__main__":
    main()
