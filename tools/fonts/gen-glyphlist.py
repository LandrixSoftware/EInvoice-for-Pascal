#!/usr/bin/env python3
"""Generates source/LandrixEInvoicePdfGlyphList.pas: the glyph name tables
the PDF/A font rules need.

- The Adobe Glyph List (tools/fonts/src/agl/glyphlist.txt, committed
  byte-exact with its licence; SHA-256 in manifest.json): glyph name to the
  first Unicode value of its entry.
- The predefined data of CFF (standard strings, encodings, charsets), from
  tools/fonts/cff.json (transcribed from Adobe Technical Note #5176).
- The simple-font encodings StandardEncoding, MacRomanEncoding,
  WinAnsiEncoding and MacExpertEncoding, the Mac OS Roman encoding and the
  standard Macintosh glyph order of the TrueType 'post' table, from
  tools/fonts/encodings.json (transcribed from ISO 32000-1 Annex D and
  Table 115, and from the Apple TrueType Reference Manual).

Nothing is downloaded. The output is deterministic (ASCII, CRLF line endings).

Usage:
  python tools/fonts/gen-glyphlist.py           write the unit
  python tools/fonts/gen-glyphlist.py --check   exit 1 if the committed unit
                                                differs
"""

import hashlib
import io
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
OUTPUT = os.path.join(ROOT, "source", "LandrixEInvoicePdfGlyphList.pas")
MANIFEST = os.path.join(HERE, "manifest.json")
ENCODINGS = os.path.join(HERE, "encodings.json")
CFF = os.path.join(HERE, "cff.json")

NAME_RE = re.compile(r"^[A-Za-z0-9._]+$")


def fail(msg):
    sys.stderr.write("gen-glyphlist: " + msg + "\n")
    sys.exit(2)


def sha256(path):
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def load_sources():
    with io.open(MANIFEST, encoding="utf-8") as f:
        manifest = json.load(f)
    for name, src in sorted(manifest["sources"].items()):
        for file_name, digest in sorted(src["files"].items()):
            path = os.path.join(HERE, "src", name, file_name)
            if not os.path.isfile(path):
                fail("missing source " + path)
            if sha256(path) != digest:
                fail("checksum mismatch for " + path)
    return manifest


def read_agl():
    path = os.path.join(HERE, "src", "agl", "glyphlist.txt")
    with open(path, "rb") as f:
        text = f.read().decode("ascii")
    notice = []
    in_notice = False
    entries = {}
    for line in text.split("\n"):
        if line.startswith("#"):
            body = line[1:].strip()
            if body.startswith("Copyright"):
                in_notice = True
            if in_notice:
                notice.append(body)
            if "SUCH DAMAGE." in body:
                in_notice = False
            continue
        if not line.strip():
            continue
        name, codes = line.split(";")
        values = [int(c, 16) for c in codes.split()]
        if not NAME_RE.match(name) or not values or name in entries:
            fail("unexpected AGL line " + line)
        entries[name] = values[0]
    return entries, notice


def check_name(name):
    if not NAME_RE.match(name):
        fail("unexpected glyph name " + name)
    return name


def read_encodings():
    with io.open(ENCODINGS, encoding="utf-8") as f:
        doc = json.load(f)
    tables = []
    for key in ("standard", "macroman", "winansi", "macexpert"):
        table = doc[key]
        if len(table) != 256:
            fail(key + " needs 256 entries")
        tables.append([check_name(n) for n in table])
    macos = {}
    for code in range(256):
        name = tables[1][code]
        if name != ".notdef" and name not in macos:
            macos[name] = code
    for name, code in doc["macos_roman_changes"].items():
        for old in [n for n, c in macos.items() if c == code]:
            del macos[old]
        macos[check_name(name)] = code
    mac_names = [check_name(n) for n in doc["mac_glyph_names"]]
    if len(mac_names) != 258:
        fail("mac_glyph_names needs 258 entries")
    observed = list(mac_names)
    for index, name in doc["observed_mac_glyph_names"].items():
        observed[int(index)] = check_name(name)
    return tables, macos, mac_names, observed


def read_cff():
    with io.open(CFF, encoding="utf-8") as f:
        doc = json.load(f)
    strings = [check_name(n) for n in doc["standard_strings"]]
    if len(strings) != 391:
        fail("standard_strings needs 391 entries")
    for key in ("standard_encoding", "expert_encoding"):
        if len(doc[key]) != 256 or any(not 0 <= v < 391 for v in doc[key]):
            fail(key + " needs 256 SIDs")
    for key in ("isoadobe_charset", "expert_charset", "expert_subset_charset"):
        if any(not 0 < v < 391 for v in doc[key]):
            fail(key + " needs standard SIDs")
    return doc, strings


def pas_str(s):
    return "'" + s.replace("'", "''") + "'"


def wrap_items(items, indent="    ", width=118):
    lines = []
    cur = indent
    for i, item in enumerate(items):
        piece = item + (", " if i < len(items) - 1 else "")
        if len(cur) + len(piece.rstrip()) > width and cur.strip():
            lines.append(cur.rstrip())
            cur = indent
        cur += piece
    if cur.strip():
        lines.append(cur.rstrip())
    return lines


def ordinal_key(s):
    return s.encode("ascii")


def generate():
    manifest = load_sources()
    agl, notice = read_agl()
    tables, macos, mac_names, observed = read_encodings()
    cff, cff_strings = read_cff()
    agl_names = sorted(agl, key=ordinal_key)
    macos_names = sorted(macos, key=ordinal_key)
    title = manifest["sources"]["agl"]["title"]

    out = []
    w = out.append
    w("{")
    w("  EInvoice-for-Pascal")
    w("")
    w("  Copyright (C) 2026 Landrix Software GmbH & Co. KG")
    w("")
    w("  This file is dual-licensed under:")
    w("  - GNU GPL version 3 or later; or")
    w("  - the Landrix Software Commercial License.")
    w("")
    w("  See LICENSE and COMMERCIAL-LICENSE.md.")
    w("")
    w("  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial")
    w("")
    w("  The glyph names and Unicode values of the Adobe Glyph List in this")
    w("  file are taken from")
    w("  " + title + ",")
    w("  under the following notice:")
    w("")
    for line in notice:
        w(("  " + line).rstrip())
    w("}")
    w("")
    w("{ GENERATED by tools/fonts/gen-glyphlist.py - do not edit. Change")
    w("  tools/fonts/encodings.json or the sources in tools/fonts/src and run")
    w("  the generator again.")
    w("")
    w("  Glyph name tables for the PDF/A font rules: the Adobe Glyph List")
    w("  (name to the first Unicode value of its entry), the simple-font")
    w("  encodings of ISO 32000-1 Annex D, the Mac OS Roman encoding (Table")
    w("  115) and the standard Macintosh glyph order of the TrueType 'post'")
    w("  table (Apple TrueType Reference Manual), also as veraPDF 1.30.4 reads")
    w("  it (some standard glyphs under other names); the predefined strings,")
    w("  encodings and charsets of CFF (Adobe Technical Note #5176).")
    w("")
    w("  DE: ERZEUGT von tools/fonts/gen-glyphlist.py - nicht von Hand aendern.")
    w("  tools/fonts/encodings.json oder die Quellen in tools/fonts/src aendern")
    w("  und den Generator erneut ausfuehren.")
    w("")
    w("  Glyphnamen-Tabellen fuer die PDF/A-Schriftregeln: die Adobe Glyph List")
    w("  (Name auf den ersten Unicode-Wert seines Eintrags), die Kodierungen")
    w("  einfacher Schriften aus ISO 32000-1 Anhang D, die Mac-OS-Roman-")
    w("  Kodierung (Tabelle 115) und die Standard-Macintosh-Glyphenfolge der")
    w("  TrueType-Tabelle 'post' (Apple TrueType Reference Manual), auch so, wie")
    w("  veraPDF 1.30.4 sie liest (einige Standardglyphen unter anderen Namen);")
    w("  die vordefinierten Strings, Kodierungen und Charsets von CFF (Adobe")
    w("  Technical Note #5176). }")
    w("")
    w("{ API: internal. May change in any release; use the facade LandrixEInvoice")
    w("  or the stable units instead.")
    w("  DE: API: intern. Kann sich in jeder Version aendern; stattdessen die")
    w("  Fassade LandrixEInvoice oder die stabilen Units verwenden. }")
    w("")
    w("unit LandrixEInvoicePdfGlyphList;")
    w("")
    w("{$I LandrixEInvoice.inc}")
    w("")
    w("interface")
    w("")
    w("type")
    w("  { The predefined encodings of simple fonts (ISO 32000-1 Annex D).")
    w("    DE: Die vordefinierten Kodierungen einfacher Schriften (ISO 32000-1")
    w("    Anhang D). }")
    w("  TLandrixEInvoicePdfSimpleEncoding = (pse_Standard, pse_MacRoman, pse_WinAnsi, pse_MacExpert);")
    w("")
    w("const")
    w("  { The number of entries of the Adobe Glyph List.")
    w("    DE: Die Zahl der Eintraege der Adobe Glyph List. }")
    w("  LandrixEInvoicePdfAglCount = %d;" % len(agl_names))
    w("  { The number of standard Macintosh glyph names.")
    w("    DE: Die Zahl der Standard-Macintosh-Glyphnamen. }")
    w("  LandrixEInvoicePdfMacGlyphCount = %d;" % len(mac_names))
    w("")
    w("{ Whether the Adobe Glyph List has AName; ACode: the first Unicode value")
    w("  of its entry (else -1).")
    w("  DE: Ob die Adobe Glyph List AName enthaelt; ACode: der erste")
    w("  Unicode-Wert seines Eintrags (sonst -1). }")
    w("function LandrixEInvoicePdfAglCode(const AName: AnsiString; out ACode: Integer): Boolean;")
    w("")
    w("{ The glyph name of ACode (0 to 255) in AEncoding; .notdef for an unused")
    w("  code.")
    w("  DE: Der Glyphname von ACode (0 bis 255) in AEncoding; .notdef fuer einen")
    w("  unbenutzten Code. }")
    w("function LandrixEInvoicePdfEncodingName(AEncoding: TLandrixEInvoicePdfSimpleEncoding;")
    w("  ACode: Integer): AnsiString;")
    w("")
    w("{ Whether the Mac OS Roman encoding (MacRomanEncoding with the changes of")
    w("  ISO 32000-1 Table 115) has AName; ACode: its code (the lowest, else -1).")
    w("  DE: Ob die Mac-OS-Roman-Kodierung (MacRomanEncoding mit den Aenderungen")
    w("  aus ISO 32000-1 Tabelle 115) AName enthaelt; ACode: sein Code (der")
    w("  kleinste, sonst -1). }")
    w("function LandrixEInvoicePdfMacOsRomanCode(const AName: AnsiString; out ACode: Integer): Boolean;")
    w("")
    w("{ The standard Macintosh glyph name of AIndex (0 to 257) of the TrueType")
    w("  'post' table; AObserved: as veraPDF reads it.")
    w("  DE: Der Standard-Macintosh-Glyphname von AIndex (0 bis 257) der")
    w("  TrueType-Tabelle 'post'; AObserved: wie veraPDF ihn liest. }")
    w("function LandrixEInvoicePdfMacGlyphName(AIndex: Integer; AObserved: Boolean): AnsiString;")
    w("")
    w("type")
    w("  { The predefined charsets of CFF (Adobe Technical Note #5176, Appendix C).")
    w("    DE: Die vordefinierten Charsets von CFF (Adobe Technical Note #5176,")
    w("    Anhang C). }")
    w("  TLandrixEInvoicePdfCffCharset = (pcs_ISOAdobe, pcs_Expert, pcs_ExpertSubset);")
    w("")
    w("const")
    w("  { The number of standard strings of CFF (SID 0 to 390).")
    w("    DE: Die Zahl der Standard-Strings von CFF (SID 0 bis 390). }")
    w("  LandrixEInvoicePdfCffStdStrings = 391;")
    w("")
    w("{ The CFF standard string of ASid (0 to 390; '' otherwise).")
    w("  DE: Der CFF-Standard-String von ASid (0 bis 390; sonst ''). }")
    w("function LandrixEInvoicePdfCffString(ASid: Integer): AnsiString;")
    w("")
    w("{ The number of glyphs of a predefined CFF charset, .notdef included.")
    w("  DE: Die Zahl der Glyphen eines vordefinierten CFF-Charsets, mit .notdef. }")
    w("function LandrixEInvoicePdfCffCharsetCount(ACharset: TLandrixEInvoicePdfCffCharset): Integer;")
    w("")
    w("{ The SID of glyph AGid of a predefined CFF charset (0 for .notdef).")
    w("  DE: Die SID der Glyphe AGid eines vordefinierten CFF-Charsets (0 fuer")
    w("  .notdef). }")
    w("function LandrixEInvoicePdfCffCharsetSid(ACharset: TLandrixEInvoicePdfCffCharset; AGid: Integer): Integer;")
    w("")
    w("{ The SID of ACode (0 to 255) in the CFF Standard (AExpert False) or")
    w("  Expert encoding.")
    w("  DE: Die SID von ACode (0 bis 255) in der CFF-Kodierung Standard (AExpert")
    w("  False) oder Expert. }")
    w("function LandrixEInvoicePdfCffEncodingSid(AExpert: Boolean; ACode: Integer): Integer;")
    w("")
    w("implementation")
    w("")
    w("const")
    w("  AglNames: array[0..%d] of AnsiString = (" % (len(agl_names) - 1))
    lines = wrap_items([pas_str(n) for n in agl_names])
    lines[-1] += ");"
    out.extend(lines)
    w("  AglCodes: array[0..%d] of Integer = (" % (len(agl_names) - 1))
    lines = wrap_items(["$%04X" % agl[n] for n in agl_names])
    lines[-1] += ");"
    out.extend(lines)
    w("  EncodingNames: array[0..1023] of AnsiString = (")
    items = []
    for t in tables:
        items.extend(pas_str(n) for n in t)
    lines = wrap_items(items)
    lines[-1] += ");"
    out.extend(lines)
    w("  MacOsNames: array[0..%d] of AnsiString = (" % (len(macos_names) - 1))
    lines = wrap_items([pas_str(n) for n in macos_names])
    lines[-1] += ");"
    out.extend(lines)
    w("  MacOsCodes: array[0..%d] of Integer = (" % (len(macos_names) - 1))
    lines = wrap_items([str(macos[n]) for n in macos_names])
    lines[-1] += ");"
    out.extend(lines)
    w("  MacGlyphNames: array[0..%d] of AnsiString = (" % (len(mac_names) - 1))
    lines = wrap_items([pas_str(n) for n in mac_names])
    lines[-1] += ");"
    out.extend(lines)
    diff = [i for i in range(len(mac_names)) if mac_names[i] != observed[i]]
    w("  ObservedIndex: array[0..%d] of Integer = (" % (len(diff) - 1))
    lines = wrap_items([str(i) for i in diff])
    lines[-1] += ");"
    out.extend(lines)
    w("  ObservedNames: array[0..%d] of AnsiString = (" % (len(diff) - 1))
    lines = wrap_items([pas_str(observed[i]) for i in diff])
    lines[-1] += ");"
    out.extend(lines)
    w("  CffStrings: array[0..390] of AnsiString = (")
    lines = wrap_items([pas_str(n) for n in cff_strings])
    lines[-1] += ");"
    out.extend(lines)
    w("  CffEncodings: array[0..511] of Integer = (")
    lines = wrap_items([str(v) for v in cff["standard_encoding"] + cff["expert_encoding"]])
    lines[-1] += ");"
    out.extend(lines)
    charsets = [cff["isoadobe_charset"], cff["expert_charset"], cff["expert_subset_charset"]]
    starts = []
    flat = []
    for c in charsets:
        starts.append(len(flat))
        flat.extend([0] + c)
    w("  CffCharsetStart: array[0..3] of Integer = (%s);" % ", ".join(str(v) for v in starts + [len(flat)]))
    w("  CffCharsets: array[0..%d] of Integer = (" % (len(flat) - 1))
    lines = wrap_items([str(v) for v in flat])
    lines[-1] += ");"
    out.extend(lines)
    w("")
    w("{ The index of AName in the ordinally sorted ANames, -1 if absent. }")
    w("function FindName(const ANames: array of AnsiString; const AName: AnsiString): Integer;")
    w("var")
    w("  Lo, Hi, Mid: Integer;")
    w("begin")
    w("  Lo := 0;")
    w("  Hi := Integer(High(ANames));")
    w("  while Lo <= Hi do")
    w("  begin")
    w("    Mid := (Lo + Hi) div 2;")
    w("    if ANames[Mid] = AName then")
    w("    begin")
    w("      Result := Mid;")
    w("      Exit;")
    w("    end;")
    w("    if ANames[Mid] < AName then")
    w("      Lo := Mid + 1")
    w("    else")
    w("      Hi := Mid - 1;")
    w("  end;")
    w("  Result := -1;")
    w("end;")
    w("")
    w("function LandrixEInvoicePdfAglCode(const AName: AnsiString; out ACode: Integer): Boolean;")
    w("var")
    w("  I: Integer;")
    w("begin")
    w("  I := FindName(AglNames, AName);")
    w("  Result := I >= 0;")
    w("  if Result then")
    w("    ACode := AglCodes[I]")
    w("  else")
    w("    ACode := -1;")
    w("end;")
    w("")
    w("function LandrixEInvoicePdfEncodingName(AEncoding: TLandrixEInvoicePdfSimpleEncoding;")
    w("  ACode: Integer): AnsiString;")
    w("begin")
    w("  if (ACode < 0) or (ACode > 255) then")
    w("    Result := '.notdef'")
    w("  else")
    w("    Result := EncodingNames[Ord(AEncoding) * 256 + ACode];")
    w("end;")
    w("")
    w("function LandrixEInvoicePdfMacOsRomanCode(const AName: AnsiString; out ACode: Integer): Boolean;")
    w("var")
    w("  I: Integer;")
    w("begin")
    w("  I := FindName(MacOsNames, AName);")
    w("  Result := I >= 0;")
    w("  if Result then")
    w("    ACode := MacOsCodes[I]")
    w("  else")
    w("    ACode := -1;")
    w("end;")
    w("")
    w("function LandrixEInvoicePdfMacGlyphName(AIndex: Integer; AObserved: Boolean): AnsiString;")
    w("var")
    w("  I: Integer;")
    w("begin")
    w("  Result := '';")
    w("  if (AIndex < 0) or (AIndex >= LandrixEInvoicePdfMacGlyphCount) then")
    w("    Exit;")
    w("  Result := MacGlyphNames[AIndex];")
    w("  if AObserved then")
    w("    for I := 0 to Integer(High(ObservedIndex)) do")
    w("      if ObservedIndex[I] = AIndex then")
    w("        Result := ObservedNames[I];")
    w("end;")
    w("")
    w("function LandrixEInvoicePdfCffString(ASid: Integer): AnsiString;")
    w("begin")
    w("  if (ASid >= 0) and (ASid < LandrixEInvoicePdfCffStdStrings) then")
    w("    Result := CffStrings[ASid]")
    w("  else")
    w("    Result := '';")
    w("end;")
    w("")
    w("function LandrixEInvoicePdfCffCharsetCount(ACharset: TLandrixEInvoicePdfCffCharset): Integer;")
    w("begin")
    w("  Result := CffCharsetStart[Ord(ACharset) + 1] - CffCharsetStart[Ord(ACharset)];")
    w("end;")
    w("")
    w("function LandrixEInvoicePdfCffCharsetSid(ACharset: TLandrixEInvoicePdfCffCharset; AGid: Integer): Integer;")
    w("begin")
    w("  Result := 0;")
    w("  if (AGid >= 0) and (AGid < LandrixEInvoicePdfCffCharsetCount(ACharset)) then")
    w("    Result := CffCharsets[CffCharsetStart[Ord(ACharset)] + AGid];")
    w("end;")
    w("")
    w("function LandrixEInvoicePdfCffEncodingSid(AExpert: Boolean; ACode: Integer): Integer;")
    w("begin")
    w("  Result := 0;")
    w("  if (ACode >= 0) and (ACode <= 255) then")
    w("    Result := CffEncodings[Ord(AExpert) * 256 + ACode];")
    w("end;")
    w("")
    w("end.")
    return "\r\n".join(out) + "\r\n"


def main():
    check = "--check" in sys.argv[1:]
    text = generate()
    data = text.encode("ascii")
    if check:
        old = b""
        if os.path.isfile(OUTPUT):
            with open(OUTPUT, "rb") as f:
                old = f.read()
        if old != data:
            sys.stderr.write("gen-glyphlist: " + OUTPUT + " is out of date\n")
            sys.exit(1)
        print("gen-glyphlist: up to date")
        return
    with open(OUTPUT, "wb") as f:
        f.write(data)
    print("gen-glyphlist: wrote " + OUTPUT)


if __name__ == "__main__":
    main()
