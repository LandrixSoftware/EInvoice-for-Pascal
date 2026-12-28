#!/usr/bin/env python3
"""Copies the official test material for the semantic sweep
and the KoSIT end-to-end run from the documentation
folder into tests/data/local/ (git-ignored; the material is never committed).

The committed manifest corpora.json names every file with its SHA-256, so a
run checks that the local copy is complete and unchanged; each corpus folder
also gets a MANIFEST.txt ("sha256  name" per line) that the test runner reads,
so a missing file fails the sweep instead of being skipped. Test runs on WSL
and the Mac see only the repository, therefore the files are copied, not read
from the documentation folder.

Corpora:
  kosit-xr302   KoSIT XRechnung 3.0.2 testsuite (bundle 2026-01-31), all
                instances: standard, extension, technical-cases
  zugferd26     ZUGFeRD 2.6 / Factur-X 1.10 examples of every profile
  zugferd252    ZUGFeRD 2.5.2 / Factur-X 1.09.2 examples (still read: invoices of the old release arrive)
  peppol        Peppol BIS Billing 3.1.0 examples (December 2026), invoices only
  peppol-national  the national examples of the same release (GR, NO)
  peppol-snippets  the snippets of the same release (complete documents, each
                showing one part of the syntax)
  cen           CEN/TC 434 validation-1.3.17 (EUPL 1.2): the UBL and CII
                examples and the test files (test/testfiles)
  kosit-suite   KoSIT XRechnung 3.0.2 testsuite 2026-08-31, the release that
                matches validator configuration 2026-08-31 in
                addons/java-tools/tools.json (tests/data/local/kosit/instances)
  kosit-rules   the Schematron rule files and their .sch sources from the
                LandrixXML submodule (external/landrix-xml/tests/data/
                schematron, checked there against the configuration's XSLT),
                with their NOTICE.md (tests/data/local/kosit/rules); the
                paths below that folder are kept
  kosit-peppol  the Peppol BIS Billing 3.1.0 schematron PEPPOL-EN16931-UBL.sch
                and CEN-EN16931-UBL.sch (EN 16931 rules 1.3.17), which the
                validator compiles when it loads (tests/data/local/kosit/peppol)
  verapdf       the veraPDF test corpus 1.30.4 (CC BY 4.0) for PDF/A-2 and
                PDF/A-3: PDF_A-2b, PDF_A-2u, PDF_A-3b and the TWG files for
                parts 2 and 3, paths kept (tests/data/local/verapdf); the
                oracle is tools/pdfcheck/verapdf-oracle.py

Usage:
  python tools/testdata/sync-local.py [--docs <folder>]            copy and verify
  python tools/testdata/sync-local.py [--docs <folder>] --update   rewrite corpora.json
The documentation folder defaults to ../landrix-einvoice-docs next to the
repository (see its INHALT.md): the maintainers' local, non-public collection
of specifications and test suites, which the oracle scripts read as well.
"""

import argparse
import fnmatch
import hashlib
import json
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
MANIFEST = os.path.join(HERE, "corpora.json")
LOCAL = os.path.join(REPO, "tests", "data", "local")

SOURCES = {
    "kosit-xr302": {
        "root": "XRechnung 3.0.2/xrechnung-3.0.2-bundle-2026-01-31/xrechnung-3.0.2-testsuite-2026-01-31/instances",
        "flatten": True,
        "exclude": [],
    },
    "zugferd26": {
        "root": "zugferd26-facturx1010/zugferd26de/Beispiele",
        "flatten": False,
        "exclude": [],
    },
    "zugferd252": {
        "root": "zugferd25-facturx1009-02/zugferd252de/Beispiele",
        "flatten": False,
        "exclude": [],
    },
    "peppol": {
        "root": "Peppol BIS Billing 3.1.0/peppol-bis-invoice-3-35f81dfd97a0/rules/examples",
        "flatten": False,
        "exclude": ["sales-order-example.xml"],
    },
    "peppol-national": {
        "root": "Peppol BIS Billing 3.1.0/peppol-bis-invoice-3-35f81dfd97a0/rules/national-examples",
        "flatten": False,
        "exclude": [],
    },
    "peppol-snippets": {
        "root": "Peppol BIS Billing 3.1.0/peppol-bis-invoice-3-35f81dfd97a0/rules/snippets",
        "flatten": False,
        "exclude": [],
    },
    "cen": {
        "root": "CEN EN16931 validation/validation-1.3.17-6e35e0a",
        "include": ["ubl/examples/*.xml", "cii/examples/*.xml", "test/testfiles/*.xml"],
        "flatten": False,
        "exclude": [],
    },
    "kosit-suite": {
        "root": "XRechnung 3.0.2/xrechnung-3.0.2-testsuite-2026-08-31/instances",
        "flatten": True,
        "exclude": [],
        "target": "kosit/instances",
    },
    "kosit-rules": {
        "root": "external/landrix-xml/tests/data/schematron",
        "base": "repo",
        "keep_paths": True,
        "include": ["NOTICE.md", "rules/*.xml", "sources/*.sch"],
        "exclude": [],
        "target": "kosit/rules",
    },
    "kosit-peppol": {
        "root": "Peppol BIS Billing 3.1.0",
        "include": ["CEN-EN16931-UBL.sch", "PEPPOL-EN16931-UBL.sch"],
        "flatten": False,
        "exclude": [],
        "target": "kosit/peppol",
    },
    "verapdf": {
        "root": "PDF-A/veraPDF-corpus-1.30.4",
        "keep_paths": True,
        "include": ["README.md", "PDF_A-2b/*.pdf", "PDF_A-2u/*.pdf", "PDF_A-3b/*.pdf",
                    "TWG test files/*-pdfa2-*.pdf", "TWG test files/*-pdfa3-*.pdf"],
        "exclude": [],
        "target": "verapdf",
    },
}


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def ascii_name(name):
    """Target names stay ASCII: the test runner reads MANIFEST.txt as 8-bit text."""
    for a, b in ((228, "ae"), (246, "oe"), (252, "ue"), (196, "Ae"), (214, "Oe"), (220, "Ue"), (223, "ss")):
        name = name.replace(chr(a), b)
    return "".join(c if ord(c) < 128 else "_" for c in name)


def collect(docs, spec):
    """{target name: source path} for every XML below the corpus root (or the
    files matching "include", relative paths with '*' also matching '/')."""
    base = REPO if spec.get("base") == "repo" else docs
    root = os.path.join(base, spec["root"])
    if not os.path.isdir(root):
        sys.exit("missing: %s" % root)
    out = {}
    for dirpath, _, files in os.walk(root):
        for name in files:
            rel = os.path.relpath(os.path.join(dirpath, name), root).replace(os.sep, "/")
            if "include" in spec:
                # case-insensitive everywhere (two CEN UBL examples end in .XML)
                if not any(fnmatch.fnmatchcase(rel.lower(), x.lower()) for x in spec["include"]):
                    continue
            elif not name.lower().endswith(".xml"):
                continue
            if any(fnmatch.fnmatch(name, x) for x in spec["exclude"]):
                continue
            if spec.get("keep_paths"):
                target = ascii_name(rel)
            else:
                target = ascii_name(rel.replace("/", "_") if spec["flatten"] else name)
                # the test runner lists *.xml, which is case-sensitive on Linux
                if target.lower().endswith(".xml"):
                    target = target[:-4] + ".xml"
            if target in out:
                sys.exit("duplicate target name %s" % target)
            out[target] = os.path.join(dirpath, name)
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--docs", default=os.path.join(os.path.dirname(REPO), "landrix-einvoice-docs"))
    ap.add_argument("--update", action="store_true", help="rewrite corpora.json from the documentation folder")
    args = ap.parse_args()

    if args.update:
        data = {}
        for corpus, spec in sorted(SOURCES.items()):
            files = collect(args.docs, spec)
            data[corpus] = {"root": spec["root"], "files": {n: sha256(p) for n, p in sorted(files.items())}}
        with open(MANIFEST, "w", encoding="utf-8", newline="\n") as f:
            json.dump(data, f, indent=1, sort_keys=True)
            f.write("\n")
        print("corpora.json: " + ", ".join("%s %d" % (c, len(d["files"])) for c, d in sorted(data.items())))
        return 0

    with open(MANIFEST, encoding="utf-8") as f:
        manifest = json.load(f)
    failed = 0
    for corpus in sorted(set(SOURCES) ^ set(manifest)):
        print("corpus %s is not in both SOURCES and corpora.json (run --update)" % corpus)
        failed += 1
    for corpus, entry in sorted(manifest.items()):
        if corpus not in SOURCES:
            continue
        files = collect(args.docs, SOURCES[corpus])
        dest = os.path.join(LOCAL, *SOURCES[corpus].get("target", "sweep/" + corpus).split("/"))
        # check every file first: a corpus that does not match keeps its old copy
        problems = 0
        for name, digest in sorted(entry["files"].items()):
            src = files.get(name)
            if src is None:
                print("missing in the documentation folder: %s/%s" % (corpus, name))
                problems += 1
            elif sha256(src) != digest:
                print("checksum differs: %s/%s" % (corpus, name))
                problems += 1
        extra = sorted(set(files) - set(entry["files"]))
        for name in extra:
            print("not in corpora.json (run --update): %s/%s" % (corpus, name))
            problems += 1
        if problems:
            print("%-12s not copied, the old copy is kept" % corpus)
            failed += problems
            continue
        if os.path.isdir(dest):
            shutil.rmtree(dest)
        os.makedirs(dest)
        lines = []
        for name, digest in sorted(entry["files"].items()):
            out = os.path.join(dest, *name.split("/"))
            os.makedirs(os.path.dirname(out), exist_ok=True)
            shutil.copyfile(files[name], out)
            lines.append("%s  %s\n" % (digest, name))
        with open(os.path.join(dest, "MANIFEST.txt"), "w", encoding="utf-8", newline="\n") as f:
            f.writelines(lines)
        print("%-12s %3d files -> %s" % (corpus, len(lines), os.path.relpath(dest, REPO)))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
