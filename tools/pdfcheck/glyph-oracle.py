#!/usr/bin/env python3
"""Observes how veraPDF finds the glyphs of simple TrueType fonts, for the
observed entries of tools/fonts/encodings.json.

The script writes small PDFs with one simple TrueType font, a two-glyph
TrueType program and the text "a" (or one other code), runs veraPDF 1.30.4
under PDF/A-3b and reads whether 6.2.11.4.1-2 (the glyph is present) or
6.2.11.5-1 (the widths agree) fail. Cases:

- post names: /Differences gives code 97 the name N; the program's cmap
  (3,1) maps nothing and glyph 1 has the standard post index I. The glyph is
  present exactly when veraPDF names standard index I as N. Each index
  where veraPDF reads a name other than Apple's standard order (the
  observed_mac_glyph_names of encodings.json) is tried with both names, a
  control index with Apple's name.
- Mac OS Roman: WinAnsiEncoding, a program with only a (1,0) cmap that
  maps code 219 to glyph 1; the Euro sign (code 128) and currency (164) are
  present exactly when veraPDF looks them up at 219.
- .notdef: a code whose name is .notdef, a (3,1) cmap that maps U+0000 to
  glyph 1 of another width; the widths agree exactly when veraPDF looks
  .notdef up as U+0000.

Exit code 0 when every observation matches encodings.json, 1 otherwise.
Needs addons/java-tools/install-tools.ps1 (veraPDF 1.30.4, Java runtime).

Usage: python tools/pdfcheck/glyph-oracle.py [--java <java>] [--keep]
PDFs and reports in build/glyph-oracle/.
"""

import argparse
import json
import os
import platform
import shutil
import struct
import subprocess
import sys
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
TOOLS = os.path.join(REPO, "addons", "java-tools")
WORK = os.path.join(REPO, "build", "glyph-oracle")
ENCODINGS = os.path.join(REPO, "tools", "fonts", "encodings.json")
VERSION = "1.30.4"
CONTROL_INDEX = 147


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


def be16(v):
    return struct.pack(">H", v & 0xFFFF)


def be32(v):
    return struct.pack(">I", v & 0xFFFFFFFF)


def fmt0(mapping):
    glyphs = bytearray(256)
    for code, gid in mapping.items():
        glyphs[code] = gid
    return be16(0) + be16(262) + be16(0) + bytes(glyphs)


def ttf(pairs, sub, post, widths=(500, 500)):
    """A two-glyph TrueType program (1000 units per em): the cmap subtable
    sub under each (platform, encoding) of pairs, the post table post (none
    if empty)."""
    cmap = be16(0) + be16(len(pairs))
    for pid, eid in pairs:
        cmap += be16(pid) + be16(eid) + be32(4 + 8 * len(pairs))
    cmap += sub
    tables = [(b"cmap", cmap), (b"head", bytes(18) + be16(1000) + bytes(34)),
              (b"hhea", bytes(34) + be16(2)),
              (b"hmtx", be16(widths[0]) + be16(0) + be16(widths[1]) + be16(0)),
              (b"maxp", be32(0x5000) + be16(2))]
    if post:
        tables.append((b"post", post))
    off = 12 + 16 * len(tables)
    head = be32(0x10000) + be16(len(tables)) + bytes(6)
    body = b""
    for tag, data in tables:
        head += tag + be32(0) + be32(off + len(body)) + be32(len(data))
        body += data
    return head + body


def post2(index1, names=b""):
    return be32(0x20000) + bytes(28) + be16(2) + be16(0) + be16(index1) + names


def pdf(font_extra, text, program, flags=32, first=97, widths="500 500"):
    """A one-page PDF showing text with a simple TrueType font."""
    content = b"BT /F1 12 Tf 10 10 Td " + text + b" Tj ET"
    objs = [
        b"<< /Type /Catalog /Pages 2 0 R >>",
        b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
        b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] /Resources << /Font << /F1 5 0 R >> >> "
        b"/Contents 4 0 R >>",
        b"<< /Length %d >>\nstream\n" % len(content) + content + b"\nendstream",
        b"<< /Type /Font /Subtype /TrueType /BaseFont /Probe " + font_extra +
        b" /FirstChar %d /LastChar %d /Widths [%s] /FontDescriptor 6 0 R >>" % (
            first, first + len(widths.split()) - 1, widths.encode("ascii")),
        b"<< /Type /FontDescriptor /FontName /Probe /Flags %d /FontBBox [0 0 1000 1000] /ItalicAngle 0 "
        b"/Ascent 800 /Descent -200 /CapHeight 700 /StemV 80 /FontFile2 7 0 R >>" % flags,
        b"<< /Length %d /Length1 %d >>\nstream\n" % (len(program), len(program)) + program + b"\nendstream",
    ]
    out = b"%PDF-1.7\n%\xe2\xe3\xcf\xd3\n"
    offsets = []
    for i, o in enumerate(objs, 1):
        offsets.append(len(out))
        out += b"%d 0 obj\n" % i + o + b"\nendobj\n"
    xref = len(out)
    out += b"xref\n0 %d\n0000000000 65535 f \n" % (len(objs) + 1)
    for o in offsets:
        out += b"%010d 00000 n \n" % o
    out += b"trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n" % (len(objs) + 1, xref)
    return out


def cases(doc):
    """{file name: (pdf bytes, rule, description)}"""
    out = {}
    std = doc["mac_glyph_names"]
    observed = dict((int(k), v) for k, v in doc["observed_mac_glyph_names"].items())
    for index in sorted(observed) + [CONTROL_INDEX]:
        names = [std[index]]
        if index in observed:
            names.append(observed[index])
        for name in names:
            if name == ".notdef":
                # a /Differences .notdef is replaced from StandardEncoding:
                # not observable this way
                continue
            enc = b"/Encoding << /BaseEncoding /WinAnsiEncoding /Differences [97 /" + name.encode("ascii") + b"] >>"
            out["post-%03d-%s.pdf" % (index, name)] = (
                pdf(enc, b"(a)", ttf([(3, 1)], fmt0({}), post2(index))), "6.2.11.4.1-2",
                ("post", index, name))
    prog = ttf([(1, 0)], fmt0({219: 1}), b"")
    out["macos-euro.pdf"] = (pdf(b"/Encoding /WinAnsiEncoding", b"<80>", prog, first=128, widths="500"),
                             "6.2.11.4.1-2", ("macos", 219, "Euro"))
    out["macos-currency.pdf"] = (pdf(b"/Encoding /WinAnsiEncoding", b"<A4>", prog, first=164, widths="500"),
                                 "6.2.11.4.1-2", ("macos", 219, "currency"))
    out["notdef-u0000.pdf"] = (pdf(b"/Encoding /WinAnsiEncoding", b"<01>",
                                   ttf([(3, 1)], fmt0({0: 1}), b"", widths=(500, 700)), first=1, widths="700"),
                               "6.2.11.5-1", ("notdef", 0, ".notdef"))
    return out


def run_verapdf(java, files):
    jar = os.path.join(TOOLS, "verapdf", "bin", "cli-%s.jar" % VERSION)
    if not os.path.isfile(jar):
        sys.exit("veraPDF %s missing: run addons/java-tools/install-tools.ps1" % VERSION)
    report = os.path.join(WORK, "report.xml")
    with open(report, "wb") as out:
        res = subprocess.run([java, "-jar", jar, "--format", "xml", "-f", "3b", "--maxfailuresdisplayed", "1"] +
                             files, stdout=out, stderr=subprocess.PIPE)
    if res.returncode not in (0, 1):
        sys.exit("veraPDF failed (exit %d): %s" % (res.returncode, res.stderr.decode("utf-8", "replace")[-2000:]))
    failed = {}
    for job in ET.parse(report).getroot().iter("job"):
        name = os.path.basename(job.findtext("item/name") or "")
        vr = job.find("validationReport")
        if vr is None or vr.get("jobEndStatus", "") != "normal":
            sys.exit("%s: veraPDF did not validate it" % name)
        failed[name] = set("%s-%s" % (r.get("clause"), r.get("testNumber"))
                           for r in vr.iter("rule") if r.get("status") == "failed")
    return failed


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--java")
    ap.add_argument("--keep", action="store_true", help="reuse build/glyph-oracle/report.xml")
    args = ap.parse_args()
    with open(ENCODINGS, encoding="utf-8") as f:
        doc = json.load(f)
    os.makedirs(WORK, exist_ok=True)
    all_cases = cases(doc)
    paths = []
    for name, (data, _, _) in sorted(all_cases.items()):
        path = os.path.join(WORK, name)
        with open(path, "wb") as f:
            f.write(data)
        paths.append(path)
    if args.keep and os.path.isfile(os.path.join(WORK, "report.xml")):
        failed = {}
        for job in ET.parse(os.path.join(WORK, "report.xml")).getroot().iter("job"):
            vr = job.find("validationReport")
            failed[os.path.basename(job.findtext("item/name") or "")] = set(
                "%s-%s" % (r.get("clause"), r.get("testNumber")) for r in vr.iter("rule")
                if r.get("status") == "failed")
    else:
        failed = run_verapdf(find_java(args.java), paths)
    std = doc["mac_glyph_names"]
    observed = dict((int(k), v) for k, v in doc["observed_mac_glyph_names"].items())
    bad = 0
    for name, (_, rule, (kind, index, glyph)) in sorted(all_cases.items()):
        found = rule not in failed[name]
        if kind == "post":
            expect = glyph == observed.get(index, std[index])
        elif kind == "macos":
            # encodings.json: veraPDF keeps currency at 219 and has no Euro there
            expect = glyph == "currency"
        else:
            expect = True
        ok = found == expect
        bad += not ok
        print("%-4s %-28s %s %s (expected %s)" % ("ok" if ok else "DIFF", name, rule,
                                                 "found" if found else "not found",
                                                 "found" if expect else "not found"))
    print("%d case(s), %d difference(s)" % (len(all_cases), bad))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
