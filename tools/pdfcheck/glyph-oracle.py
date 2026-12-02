#!/usr/bin/env python3
"""Observes how veraPDF finds the glyphs of simple TrueType fonts, for the
observed entries of tools/fonts/encodings.json, and of fonts with a CFF
program.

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
- CFF: Type 1 fonts with a Type1C program and Type 0 fonts with a
  CIDFontType0C program (glyph 1 "a"), each with the set of the three glyph
  rules (6.2.11.4.1-2, 6.2.11.5-1, 6.2.11.8-1) that must fail: glyph names
  from the font's encoding or the program's own (Standard or a format 0
  encoding of the program), glyph widths, a name the charset lacks, CIDs of
  a CID-keyed charset and glyph IDs of a program that is not CID-keyed, a
  name twice in the charset, and
  the names of a Type 1 font without a program.
- CIDSet: Type 0 fonts over a subset CIDFont with a /CIDSet stream and a
  CIDFontType0C or TrueType program, with the rules that must fail
  (6.2.11.4.2-2 among them); a set of 16384 bytes and more, and a
  FlateDecode set of 2600 bytes with CID 20000 whose stream has more or
  fewer than 2048 bytes.
- A filter veraPDF does not know (/Filter /Foo): a CFF program and a
  /CIDSet are read undecoded, a /CIDToGIDMap (CID 1 to glyph 1) as empty;
  a TrueType program, read undecoded, lacks CID 5 as without the filter; a
  content stream showing a glyph the program lacks reads as empty.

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
import zlib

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


GLYPH_RULES = ("6.2.11.4.1-2", "6.2.11.5-1", "6.2.11.8-1", "6.2.11.4.2-2")
W500 = b"\xf8\x88\x0e"
W700 = b"\xf9\x50\x0e"
W600 = b"\xf8\xec\x0e"


def cff_index(items):
    if not items:
        return be16(0)
    out = be16(len(items)) + b"\x02"
    off = 1
    data = b""
    for it in items:
        out += be16(off)
        off += len(it)
        data += it
    return out + be16(off) + data


def cff29(v):
    return b"\x1d" + be32(v)


def cff(charstrings, ids, cid=False, encoding=None):
    """A CFF program: the charstrings, for glyphs 1 on the string IDs (cid
    False, charset format 0) or CIDs (cid True: ROS, one font DICT for all
    glyphs); encoding: the bytes of an encoding of the program's own (after
    all else)."""
    head = b"\x01\x00\x04\x04" + cff_index([b"A"])
    ros = b"\xf7\x00\xf7\x00\x8b\x0c\x1e" if cid else b""
    top_len = len(ros) + 12 + (14 if cid else 0) + (6 if encoding is not None else 0)
    base = len(head) + len(cff_index([bytes(top_len)])) + 4
    cs = cff_index(charstrings)
    charset = b"\x00" + b"".join(be16(i) for i in ids)
    fdsel = b"\x03" + be16(1) + be16(0) + b"\x00" + be16(len(charstrings))
    fdarr = cff_index([b""])
    cs_at = base
    charset_at = cs_at + len(cs)
    fdsel_at = charset_at + len(charset)
    fdarr_at = fdsel_at + len(fdsel)
    enc_at = fdarr_at + len(fdarr) if cid else fdsel_at
    top = ros + cff29(charset_at) + b"\x0f" + cff29(cs_at) + b"\x11"
    if cid:
        top += cff29(fdarr_at) + b"\x0c\x24" + cff29(fdsel_at) + b"\x0c\x25"
    if encoding is not None:
        top += cff29(enc_at) + b"\x10"
    assert len(top) == top_len
    out = head + cff_index([top]) + be16(0) + be16(0) + cs + charset
    if cid:
        out += fdsel + fdarr
    if encoding is not None:
        out += encoding
    return out


CONTENT_EXTRA = [b""]


def pdf_with(text, font_objs):
    """A one-page PDF showing text with font 5 0 R; font_objs are the
    objects 5, 6, ... (CONTENT_EXTRA[0]: more entries of the content
    stream's dictionary)"""
    content = b"BT /F1 12 Tf 10 10 Td " + text + b" Tj ET"
    objs = [
        b"<< /Type /Catalog /Pages 2 0 R >>",
        b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
        b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] /Resources << /Font << /F1 5 0 R >> >> "
        b"/Contents 4 0 R >>",
        b"<< /Length %d%s >>\nstream\n" % (len(content), CONTENT_EXTRA[0]) + content + b"\nendstream",
    ] + font_objs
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


DESC = (b"<< /Type /FontDescriptor /FontName /Probe /Flags 32 /FontBBox [0 0 1000 1000] /ItalicAngle 0 "
        b"/Ascent 800 /Descent -200 /CapHeight 700 /StemV 80%s >>")


def stream(data, extra):
    return b"<< /Length %d%s >>\nstream\n" % (len(data), extra) + data + b"\nendstream"


def type1(text, program, enc=b"", first=97, widths=b"500", extra=b""):
    """A simple Type 1 font with the Type1C program (none if None; extra:
    more entries of its stream dictionary)."""
    font = (b"<< /Type /Font /Subtype /Type1 /BaseFont /Probe " + enc +
            b" /FirstChar %d /LastChar %d /Widths [%s] /FontDescriptor 6 0 R >>" % (
                first, first + len(widths.split()) - 1, widths))
    if program is None:
        return pdf_with(text, [font, DESC % b""])
    return pdf_with(text, [font, DESC % b" /FontFile3 7 0 R", stream(program, b" /Subtype /Type1C" + extra)])


def type0(text, program, cidset=None, name=b"Probe", truetype=False, gidmap=None):
    """A Type 0 font, Identity-H over a CIDFontType0 font with the
    CIDFontType0C program (truetype: a CIDFontType2 font with the TrueType
    program), /DW 500; cidset: the bytes of a /CIDSet (none if None); gidmap:
    the bytes of a /CIDToGIDMap stream (else /Identity)."""
    extra = b"" if cidset is None else b" /CIDSet 9 0 R"
    if truetype:
        sub, desc, prog = b"CIDFontType2", DESC % (b" /FontFile2 7 0 R" + extra), stream(program, b"")
        sub += b" /CIDToGIDMap " + (b"/Identity" if gidmap is None else b"10 0 R")
    else:
        sub, desc, prog = b"CIDFontType0", DESC % (b" /FontFile3 7 0 R" + extra), stream(
            program, b" /Subtype /CIDFontType0C")
    objs = [b"<< /Type /Font /Subtype /Type0 /BaseFont /" + name + b" /Encoding /Identity-H /DescendantFonts "
            b"[8 0 R] >>", desc, prog,
            b"<< /Type /Font /Subtype /" + sub + b" /BaseFont /" + name + b" /CIDSystemInfo << /Registry (Adobe) "
            b"/Ordering (Identity) /Supplement 0 >> /FontDescriptor 6 0 R /DW 500 >>",
            stream(cidset if cidset is not None else b"", b"")]
    if gidmap is not None:
        objs.append(stream(gidmap, b""))
    return pdf_with(text, objs)


def with_filter(data, build):
    """build() with /Filter /Foo on the stream whose data are data."""
    orig = globals()["stream"]
    globals()["stream"] = lambda d, e: orig(d, e + (b" /Filter /Foo" if d == data else b""))
    try:
        return build()
    finally:
        globals()["stream"] = orig


def content_filter(build):
    """build() with /Filter /Foo on the content stream."""
    CONTENT_EXTRA[0] = b" /Filter /Foo"
    try:
        return build()
    finally:
        CONTENT_EXTRA[0] = b""


def flate_set(data, stored):
    """A Type 0 font with CIDs 0 and 20000 and the /CIDSet data under
    FlateDecode (stored: without compression)."""
    z = zlib.compressobj(0 if stored else 9)
    packed = z.compress(data) + z.flush()
    orig = globals()["stream"]

    def with_filter(d, e):
        return orig(d, e + (b" /Filter /FlateDecode" if d == packed else b""))
    globals()["stream"] = with_filter
    try:
        return type0(b"<4E20>", cff([W500, W500], [20000], cid=True), packed, b"ABCDEF+Probe")
    finally:
        globals()["stream"] = orig


def cff_cases():
    """{file name: (pdf bytes, set of glyph rules that must fail)}"""
    bits = bytearray(2600)
    bits[2500] = 0x80
    p = cff([W700, W500], [66])
    custom = cff([W700, W500], [66], encoding=b"\x00\x01\x62")
    cid = cff([W500, W500], [1], cid=True)
    return {
        "cff-std-present.pdf": (type1(b"(a)", p, widths=b"500"), set()),
        "cff-std-missing.pdf": (type1(b"(b)", p, first=98, widths=b"700"), {"6.2.11.4.1-2"}),
        "cff-width.pdf": (type1(b"(a)", p, widths=b"600"), {"6.2.11.5-1"}),
        "cff-duplicate-name.pdf": (type1(b"(a)", cff([W700, W500, W500, W600], [66, 67, 66]), widths=b"600"), set()),
        "cff-diff-name.pdf": (type1(b"(b)", p, b"/Encoding << /Differences [98 /a] >>", first=98), set()),
        "cff-diff-notdef.pdf": (type1(b"(a)", p, b"/Encoding << /Differences [97 /.notdef] >>", widths=b"700"),
                                {"6.2.11.8-1"}),
        "cff-name-lacking.pdf": (type1(b"(b)", p, b"/Encoding /WinAnsiEncoding", first=98, widths=b"700"),
                                 {"6.2.11.4.1-2"}),
        "cff-unknown-filter.pdf": (type1(b"(b)", p, first=98, widths=b"700", extra=b" /Filter /Foo"),
                                   {"6.2.11.4.1-2"}),
        "content-unknown-filter.pdf": (content_filter(lambda: type1(b"(b)", p, first=98, widths=b"700")), set()),
        "cff-own-encoding.pdf": (type1(b"(b)", custom, first=98), set()),
        "cff-own-unmapped.pdf": (type1(b"(c)", custom, first=99), set()),
        "t1-none-notdef.pdf": (type1(b"(a)", None, b"/Encoding << /Differences [97 /.notdef] >>"),
                               {"6.2.11.8-1"}),
        "t1-none-name.pdf": (type1(b"(a)", None, b"/Encoding /WinAnsiEncoding"), set()),
        "cid-present.pdf": (type0(b"<0001>", cid), set()),
        "cid-missing.pdf": (type0(b"<0002>", cid), {"6.2.11.4.1-2", "6.2.11.8-1"}),
        "cid-zero.pdf": (type0(b"<0000>", cid), {"6.2.11.8-1"}),
        "cid-plain-present.pdf": (type0(b"<0001>", cff([W500, W500], [66])), set()),
        "cid-plain-missing.pdf": (type0(b"<0005>", cff([W500, W500], [66])),
                                  {"6.2.11.4.1-2", "6.2.11.5-1", "6.2.11.8-1"}),
        "cid-plain-zero.pdf": (type0(b"<0000>", cff([W500, W500], [66])), set()),
        "cidset-ok.pdf": (type0(b"<0001>", cid, b"\x40", b"ABCDEF+Probe"), set()),
        "cidset-bit0.pdf": (type0(b"<0001>", cid, b"\xc0", b"ABCDEF+Probe"), set()),
        "cidset-lacks.pdf": (type0(b"<0001>", cid, b"\x00", b"ABCDEF+Probe"), {"6.2.11.4.2-2"}),
        "cidset-extra.pdf": (type0(b"<0001>", cid, b"\x60", b"ABCDEF+Probe"), {"6.2.11.4.2-2"}),
        "cidset-empty.pdf": (type0(b"<0001>", cid, b"", b"ABCDEF+Probe"), {"6.2.11.4.2-2"}),
        "cidset-long.pdf": (type0(b"<0001>", cid, b"\x40" + bytes(20000) + b"\xff", b"ABCDEF+Probe"), set()),
        "cidset-flate-stored.pdf": (flate_set(bytes(bits), True), {"6.2.11.4.2-2"}),
        "cidset-flate-packed.pdf": (flate_set(bytes(bits), False), set()),
        "cidset-unknown-filter.pdf": (with_filter(b"\x40", lambda: type0(b"<0001>", cid, b"\x40",
                                                                      b"ABCDEF+Probe")), set()),
        "gidmap-unknown-filter.pdf": (with_filter(b"\x00\x00\x00\x01", lambda: type0(
            b"<0001>", ttf([(3, 1)], fmt0({97: 1}), b""), b"\x40", b"ABCDEF+Probe", True, b"\x00\x00\x00\x01")),
            {"6.2.11.4.1-2", "6.2.11.4.2-2", "6.2.11.8-1"}),
        "tt-missing.pdf": (type0(b"<0005>", ttf([(3, 1)], fmt0({97: 1}), b""), None, b"Probe", True),
                           {"6.2.11.4.1-2", "6.2.11.8-1"}),
        "tt-unknown-filter.pdf": (with_filter(ttf([(3, 1)], fmt0({97: 1}), b""), lambda: type0(
            b"<0005>", ttf([(3, 1)], fmt0({97: 1}), b""), None, b"Probe", True)), {"6.2.11.4.1-2", "6.2.11.8-1"}),
        "cidset-notag.pdf": (type0(b"<0001>", cid, b"\x00"), set()),
        "cidset-plain.pdf": (type0(b"<0001>", cff([W500, W500], [66]), b"\x40", b"ABCDEF+Probe"),
                             {"6.2.11.4.2-2"}),
        "cidset-plain-zero.pdf": (type0(b"<0001>", cff([W500, W500], [66]), b"\x80", b"ABCDEF+Probe"), set()),
        "cidset-tt-ok.pdf": (type0(b"<0001>", ttf([(3, 1)], fmt0({97: 1}), b""), b"\x40", b"ABCDEF+Probe", True),
                             set()),
        "cidset-tt-lacks.pdf": (type0(b"<0001>", ttf([(3, 1)], fmt0({97: 1}), b""), b"\x00", b"ABCDEF+Probe",
                                      True), {"6.2.11.4.2-2"}),
        "cidset-tt-extra.pdf": (type0(b"<0001>", ttf([(3, 1)], fmt0({97: 1}), b""), b"\x60", b"ABCDEF+Probe",
                                      True), {"6.2.11.4.2-2"}),
        "cidset-tt-nomaxp.pdf": (type0(b"<0001>", ttf([(3, 1)], fmt0({97: 1}), b"").replace(b"maxp", b"zzzz"), b"\x40", b"ABCDEF+Probe", True), set()),
        "cidset-tt-nomaxp-extra.pdf": (type0(b"<0001>", ttf([(3, 1)], fmt0({97: 1}), b"").replace(b"maxp", b"zzzz"), b"\x60", b"ABCDEF+Probe", True),
                                       {"6.2.11.4.2-2"}),
        "cidset-tt-map.pdf": (type0(b"<0001>", ttf([(3, 1)], fmt0({97: 1}), b""), b"\x40", b"ABCDEF+Probe", True,
                                    b"\x00\x00\x00\x01\x00\x05"), set()),
        "cidset-tt-map-extra.pdf": (type0(b"<0001>", ttf([(3, 1)], fmt0({97: 1}), b""), b"\x60", b"ABCDEF+Probe",
                                          True, b"\x00\x00\x00\x01\x00\x05"), {"6.2.11.4.2-2"}),
    }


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
    more = cff_cases()
    paths = []
    for name, data in sorted([(n, c[0]) for n, c in all_cases.items()] + [(n, c[0]) for n, c in more.items()]):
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
    for name, (_, expect) in sorted(more.items()):
        found = set(GLYPH_RULES) & failed[name]
        ok = found == expect
        bad += not ok
        print("%-4s %-28s fails %s (expected %s)" % ("ok" if ok else "DIFF", name, " ".join(sorted(found)) or "-",
                                                    " ".join(sorted(expect)) or "-"))
    print("%d case(s), %d difference(s)" % (len(all_cases) + len(more), bad))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
