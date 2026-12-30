#!/usr/bin/env python3
"""Generates the CII and UBL syntax models with their readers and writers
from tools/syntaxmodel/cii.json and ubl.json (written by extract-xsd.py):

  source/LandrixEInvoiceCII.pas         classes, value records, lists
  source/LandrixEInvoiceCIIReader.pas   LandrixEInvoiceReadCII
  source/LandrixEInvoiceCIIWriter.pas   LandrixEInvoiceWriteCII
  source/LandrixEInvoiceCIIProfiles.pas Factur-X profile per path, pruning
                                        (from cii-profiles.json)
  source/LandrixEInvoiceCIICodeRules.pas Factur-X code asserts on the model
                                        (from cii-codes.json)
  source/LandrixEInvoiceCIICardinalityRules.pas cardinality asserts of Factur-X
                                        and EN 16931 CII (CII-SR) on the model
                                        (from cii-cards.json)
  source/LandrixEInvoiceUBL.pas         the same for UBL Invoice and CreditNote
  source/LandrixEInvoiceUBLReader.pas   LandrixEInvoiceReadUBLInvoice/CreditNote
  source/LandrixEInvoiceUBLWriter.pas   LandrixEInvoiceWriteUBLInvoice/CreditNote

Mapping of schema types:
- element content           -> class TLandrixCII<Name>; children created on
                               first access (never nil), IsEmpty, Clear
- simple content, attributes -> record TLandrixCII<Name> (Value + attributes,
                               present if any field is not '')
- simple content, none       -> TLandrixEInvoiceString ('' = absent)
- one-child wrapper (DateTimeType ...) -> flattened to the record/string of
                               its only child
- repeated children          -> TLandrixCII<Name>List, repeated plain text
                               TLandrixEInvoiceStringList
All values are lexical text. Deterministic ASCII output with CRLF.

Usage:
  python tools/syntaxmodel/gen-syntaxmodel.py           write the units
  python tools/syntaxmodel/gen-syntaxmodel.py --check   exit 1 if they differ
"""

import io
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))

SYNTAXES = [
    {
        "syn": "CII",
        "json": "cii.json",
        "source": "tools/syntaxmodel/cii.json (Factur-X 1.10.0 EXTENDED schema)",
        "source_de": "tools/syntaxmodel/cii.json (Schema Factur-X 1.10.0 EXTENDED)",
        "what": "the CII invoice",
        "what_de": "die CII-Rechnung",
        # schema type -> Pascal name without prefix
        "type_renames": {"rsm:CrossIndustryInvoiceType": "Invoice"},
        # (schema type, element name) -> Pascal name of the child
        "name_overrides": {
            ("ram:ProductClassificationType", "ClassName"): "ClassificationName",  # TObject.ClassName
        },
        # root type -> (reader function, writer procedure, writer parameter)
        "entries": {"rsm:CrossIndustryInvoiceType": ("LandrixEInvoiceReadCII", "LandrixEInvoiceWriteCII",
                                                     "AInvoice")},
        "root_prefixed": True,
        # Factur-X profiles per path (tools/fieldmap/fieldmap.py --export)
        "profiles": "cii-profiles.json",
        # Factur-X code asserts (extract-xsd.py)
        "codes": "cii-codes.json",
        # Factur-X cardinality asserts (extract-xsd.py)
        "cards": "cii-cards.json",
        # (schema type, element name) written even when empty, like a required
        # child: optional since Factur-X 1.10, but required by the CII D16B schema
        # of XRechnung, which shares this writer
        "write_always": {
            ("ram:SupplyChainTradeTransactionType", "ApplicableHeaderTradeDelivery"),
            ("ram:SupplyChainTradeLineItemType", "SpecifiedLineTradeSettlement"),
        },
    },
    {
        "syn": "UBL",
        "json": "ubl.json",
        "source": "tools/syntaxmodel/ubl.json (UBL 2.1 schema, reduced to\n  tools/syntaxmodel/ubl-positive.json)",
        "source_de": "tools/syntaxmodel/ubl.json (Schema UBL 2.1, beschraenkt auf\n  tools/syntaxmodel/ubl-positive.json)",
        "what": "the UBL invoice and credit note",
        "what_de": "die UBL-Rechnung und -Gutschrift",
        "type_renames": {"udt:IdentifierType": "ID"},
        "name_overrides": {},
        "entries": {"inv:InvoiceType": ("LandrixEInvoiceReadUBLInvoice", "LandrixEInvoiceWriteUBLInvoice",
                                        "AInvoice"),
                    "cn:CreditNoteType": ("LandrixEInvoiceReadUBLCreditNote",
                                          "LandrixEInvoiceWriteUBLCreditNote", "ACreditNote")},
        "root_prefixed": False,
    },
]

# set per syntax by use_syntax()
CFG = SYNTAXES[0]
PREFIX = "TLandrixCII"
# identifiers a child must not use (methods of the classes, TObject members)
RESERVED_MEMBERS = {"create", "destroy", "free", "clear", "isempty", "classname",
                    "classtype", "classinfo", "classparent", "instancesize",
                    "dispatch", "fieldaddress", "inheritsfrom", "methodaddress",
                    "methodname", "newinstance", "freeinstance", "afterconstruction",
                    "beforedestruction", "defaulthandler", "safecallexception",
                    "getinterface", "getinterfaceentry", "getinterfacetable",
                    "initinstance", "cleanupinstance", "equals", "gethashcode",
                    "tostring", "count", "items", "add", "delete"}
PASCAL_KEYWORDS = {"and", "array", "as", "asm", "begin", "case", "class", "const",
                   "constructor", "destructor", "div", "do", "downto", "else", "end",
                   "except", "exports", "file", "finalization", "finally", "for",
                   "function", "goto", "if", "implementation", "in", "inherited",
                   "initialization", "inline", "interface", "is", "label", "library",
                   "mod", "nil", "not", "object", "of", "or", "out", "packed",
                   "procedure", "program", "property", "raise", "record", "repeat",
                   "resourcestring", "set", "shl", "shr", "string", "then",
                   "threadvar", "to", "try", "type", "unit", "until", "uses", "var",
                   "while", "with", "xor", "operator", "self", "result"}

HEADER_TEMPLATE = """{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ GENERATED by tools/syntaxmodel/gen-syntaxmodel.py from
  %(source)s - do not
  edit; change the generator and run it again.
  DE: ERZEUGT von tools/syntaxmodel/gen-syntaxmodel.py aus
  %(source_de)s - nicht von
  Hand aendern; den Generator aendern und erneut ausfuehren.
"""
HEADER = ""


def use_syntax(cfg):
    global CFG, PREFIX, HEADER
    CFG = cfg
    PREFIX = "TLandrix" + cfg["syn"]
    HEADER = HEADER_TEMPLATE % {"source": cfg["source"], "source_de": cfg["source_de"]}


def syn_text(text):
    """Syntax-specific names in the shared templates (written for CII)."""
    if CFG["syn"] == "CII":
        return text
    for a, b in (("TCIIReader", "TUBLReader"), ("TCIIWriter", "TUBLWriter"),
                 ("LandrixCIINamespace", "LandrixUBLNamespace"),
                 ("LandrixEInvoiceCII", "LandrixEInvoiceUBL"),
                 ("one CII document", "one UBL document")):
        text = text.replace(a, b)
    return text


def fail(msg):
    sys.stderr.write("gen-syntaxmodel: " + msg + "\n")
    sys.exit(2)


# --------------------------------------------------------------------------
# model analysis
# --------------------------------------------------------------------------

class Model(object):
    def __init__(self, data):
        self.ns = data["namespaces"]
        self.roots = data.get("roots") or [data["root"]]
        self.skip = data.get("skip", [])
        self.types = data["types"]
        self.kind = {}       # schema type -> class | record | string | wrapper
        self.pascal = {}     # schema type -> Pascal type name (class/record)
        self.wrapped = {}    # wrapper type -> (inner child, inner kind)
        self.lexical = {}    # simple schema type -> lexical base
        self.analyse()

    def type_name(self, schema_type):
        base = schema_type.split(":", 1)[1].split("/")[0]
        if base.endswith("Type"):
            base = base[:-4]
        base = CFG["type_renames"].get(schema_type, base)
        return PREFIX + base

    def analyse(self):
        for name, t in sorted(self.types.items()):
            if "/" in name:
                continue
            if t["kind"] == "simple":
                self.lexical[name] = t["base"]
                self.kind[name] = "record" if t["attributes"] else "string"
            elif self.is_wrapper(name, t):
                self.kind[name] = "wrapper"
            else:
                self.kind[name] = "class"
        for name, t in sorted(self.types.items()):
            if "/" in name:
                self.lexical[name] = t["base"]
        # wrappers: the inner child decides the representation
        for name in sorted(self.kind):
            if self.kind[name] != "wrapper":
                continue
            child = self.types[name]["children"][0]
            ct = child["type"]
            if ct.startswith("xs:"):
                if ct in ("xs:decimal", "xs:base64Binary", "xs:date", "xs:time", "xs:dateTime"):
                    fail("wrapper %s around %s not supported (no lexical check)" % (name, ct))
                self.wrapped[name] = (child, "string", {"xs:boolean": "boolean"}.get(ct, "string"))
            else:
                inner = self.types[ct]
                if inner["kind"] != "simple":
                    fail("wrapper %s with complex child" % name)
                self.wrapped[name] = (child, "record" if inner["attributes"] else "string",
                                      inner["base"])
        seen = {}
        for name, k in self.kind.items():
            if k == "class" or k == "record" or (k == "wrapper" and self.wrapped[name][1] == "record"):
                p = self.type_name(name)
                if p.lower() in seen:
                    fail("Pascal name %s for %s and %s" % (p, name, seen[p.lower()]))
                seen[p.lower()] = name
                self.pascal[name] = p
        for name in self.records():
            names = {"value"}
            for f, a, _ in self.record_fields(name):
                low = f.lower()
                if not re.match(r"^[A-Za-z_][A-Za-z0-9_]*$", f) or low in names or low in PASCAL_KEYWORDS:
                    fail("attribute %s of %s not usable as a field" % (a, name))
                names.add(low)
        for k in ("class", "record"):
            for t in self.repeated_types(k):
                lp = (self.pascal[t] + "List").lower()
                if lp in seen:
                    fail("list type %sList collides with %s" % (self.pascal[t], seen[lp]))
        for name, k in self.kind.items():
            if k != "class":
                continue
            for c in self.types[name]["children"]:
                ct = c["type"]
                if c["max"] != 1 and not ct.startswith("xs:") and self.kind.get(ct) == "wrapper" and \
                        self.wrapped[ct][1] == "string":
                    fail("repeated wrapper %s in %s not supported" % (c["name"], name))
            names = set()
            for c in self.types[name]["children"]:
                c["pname"] = CFG["name_overrides"].get((name, c["name"]), c["name"])
                low = c["pname"].lower()
                if low in names or low in RESERVED_MEMBERS or low in PASCAL_KEYWORDS:
                    fail("child name %s of %s not usable" % (c["pname"], name))
                names.add(low)

    @staticmethod
    def is_wrapper(name, t):
        if t["kind"] != "complex" or len(t["children"]) != 1:
            return False
        c = t["children"][0]
        return c["max"] == 1 and c["min"] == 1 and (
            c["type"].startswith("xs:") or "/" in c["type"])

    def child_kind(self, child):
        """class | record | string for a child slot (wrappers resolved)."""
        ct = child["type"]
        if ct.startswith("xs:"):
            return "string"
        k = self.kind[ct]
        if k == "wrapper":
            return self.wrapped[ct][1]
        return k

    def child_pascal(self, child):
        ct = child["type"]
        k = self.child_kind(child)
        if k == "string":
            return "TLandrixEInvoiceString"
        return self.pascal[ct]

    def record_fields(self, schema_type):
        """[(pascal field, xml attribute name, required)] of a record type."""
        if self.kind.get(schema_type) == "wrapper":
            schema_type = self.wrapped[schema_type][0]["type"]
        attrs = self.types[schema_type]["attributes"]
        return [(a["name"][0].upper() + a["name"][1:], a["name"], a["required"]) for a in attrs]

    def lexical_of(self, child):
        ct = child["type"]
        if ct.startswith("xs:"):
            return {"xs:boolean": "boolean", "xs:decimal": "decimal",
                    "xs:base64Binary": "base64"}.get(ct, "string")
        if self.kind[ct] == "wrapper":
            return self.wrapped[ct][2]
        return self.lexical[ct]

    def classes(self):
        return sorted((n for n, k in self.kind.items() if k == "class"),
                      key=lambda n: self.pascal[n])

    def records(self):
        out = {}
        for n, k in self.kind.items():
            if k == "record" or (k == "wrapper" and self.wrapped[n][1] == "record"):
                out[self.pascal[n]] = n
        return [out[p] for p in sorted(out)]

    def repeated_types(self, kind):
        out = set()
        for n in self.classes():
            for c in self.types[n]["children"]:
                if c["max"] != 1 and self.child_kind(c) == kind:
                    out.add(c["type"])
        return sorted(out, key=lambda n: self.pascal[n])

    def qname(self, child):
        return "%s:%s" % (child["ns"], child["name"])

    def uses_lexical(self, lexical):
        return any(self.lexical_of(c) == lexical for n in self.classes()
                   for c in self.types[n]["children"] if self.child_kind(c) != "class") or \
            any(self.lexical[n] == lexical for n in self.records() if n in self.lexical)

    def child_namespaces(self):
        """Prefixes used by elements below the roots (declared on the root)."""
        roots = set(r["ns"] for r in self.roots)
        used = set()
        for n in self.classes():
            for c in self.types[n]["children"]:
                used.add(c["ns"])
                if not c["type"].startswith("xs:") and self.kind.get(c["type"]) == "wrapper":
                    used.add(self.wrapped[c["type"]][0]["ns"])
        return sorted(p for p in used if p not in roots)


def doc(lines, indent):
    out = []
    for i, line in enumerate(lines):
        out.append(indent + ("{ " if i == 0 else "  ") + line)
    out[-1] += " }"
    return out


def cardinality(c):
    if c["max"] != 1:
        r = "repeated" if c["min"] == 0 else "repeated, at least %d" % c["min"]
        if c["max"] > 1:
            r += ", at most %s, not checked by the writer" % c["max"]
        return r
    return "required" if c["min"] >= 1 else "optional"


def cardinality_de(c):
    if c["max"] != 1:
        r = "wiederholbar" if c["min"] == 0 else "wiederholbar, mindestens %d" % c["min"]
        if c["max"] > 1:
            r += ", hoechstens %s, vom Writer nicht geprueft" % c["max"]
        return r
    return "Pflicht" if c["min"] >= 1 else "optional"


# --------------------------------------------------------------------------
# model unit
# --------------------------------------------------------------------------

def gen_model(m):
    L = []
    w = L.append
    w(HEADER + ('''
  %(syn)s syntax model: %(what)s as object tree, one class per schema
  type with element content.''' % {"syn": CFG["syn"], "what": CFG["what"]}) + """ All values are text exactly as in the XML
  (e.g. '100.00'); typed conversion belongs to the mapping. Children are
  created on first access and never nil; an element counts as present if it
  is not empty (IsEmpty). Values with attributes are records; a record is
  present if any of its fields is not ''. Text '' means absent.

""" + ('''  DE: %(syn)s-Syntaxmodell: %(what_de)s als Objektbaum, eine Klasse je
  Schematyp mit Elementinhalt.''' % {"syn": CFG["syn"], "what_de": CFG["what_de"]}) + """ Alle Werte sind Text genau wie im XML (z. B.
  '100.00'); die typisierte Umwandlung gehoert zur Abbildung. Unterobjekte
  werden beim ersten Zugriff angelegt und sind nie nil; ein Element gilt als
  vorhanden, wenn es nicht leer ist (IsEmpty). Werte mit Attributen sind
  Records; ein Record ist vorhanden, wenn eines seiner Felder nicht '' ist.
  Text '' bedeutet nicht vorhanden. }

{ API: stable. Covered by semantic versioning from release 1.0 on: how the
  model is built, as described above. Its single members follow the schema of
  the standard and may change with it in a minor release; the changelog
  names them.
  DE: API: stabil. Ab Version 1.0 durch die semantische Versionierung
  abgedeckt: der oben beschriebene Aufbau des Modells. Seine einzelnen Felder
  folgen dem Schema des Standards und koennen sich mit ihm in einer
  Nebenversion aendern; das Changelog nennt sie. }

unit LandrixEInvoice%(syn)s;

{$I LandrixEInvoice.inc}

interface

uses
  Classes,
  Contnrs,
  LandrixEInvoiceTypes;

const
  { Namespace URIs of %(syn)s. DE: Namensraum-URIs von %(syn)s. }""" % {"syn": CFG["syn"]})
    for prefix, uri in sorted(m.ns.items()):
        w("  Landrix%sNamespace%s = '%s'; // prefix %s. DE: Praefix %s." % (CFG["syn"], prefix.upper(), uri, prefix, prefix))
    w("")
    w("type")
    # records
    for n in m.records():
        p = m.pascal[n]
        fields = m.record_fields(n)
        src = n if m.kind[n] != "wrapper" else "%s (flattened %s)" % (n, m.wrapped[n][0]["name"])
        L.extend(doc(["Value of %s: Value is the element text, the other fields" % src,
                      "are its attributes.",
                      "DE: Wert von %s: Value ist der Elementtext, die" % src,
                      "uebrigen Felder sind seine Attribute."], "  "))
        w("  %s = record" % p)
        w("    Value: TLandrixEInvoiceString; // element text. DE: Elementtext.")
        for f, a, req in fields:
            w("    %s: TLandrixEInvoiceString; // %s%s" % (f, a, " (required)" if req else ""))
        w("  end;")
        w("")
    # forward declarations of classes
    for n in m.classes():
        w("  %s = class;" % m.pascal[n])
    w("")
    # record lists
    for n in m.repeated_types("record"):
        p = m.pascal[n]
        L.extend(doc(["List of %s values." % p, "DE: Liste von %s-Werten." % p], "  "))
        w("  %sList = class(TObject)" % p)
        w("  private")
        w("    FItems: array of %s;" % p)
        w("    FCount: TLandrixEInvoiceListIndex;")
        w("    function GetItem(Index: TLandrixEInvoiceListIndex): %s;" % p)
        w("    procedure SetItem(Index: TLandrixEInvoiceListIndex; const AValue: %s);" % p)
        w("  public")
        w("    { Appends AValue. DE: Haengt AValue an. }")
        w("    procedure Add(const AValue: %s);" % p)
        w("    { Removes the value at Index (0-based). DE: Entfernt den Wert an Index")
        w("      (ab 0). }")
        w("    procedure Delete(Index: TLandrixEInvoiceListIndex);")
        w("    { Removes every value. DE: Entfernt alle Werte. }")
        w("    procedure Clear;")
        w("    { The number of values. DE: Die Anzahl der Werte. }")
        w("    property Count: TLandrixEInvoiceListIndex read FCount;")
        w("    { The value at Index (0-based). DE: Der Wert an Index (ab 0). }")
        w("    property Items[Index: TLandrixEInvoiceListIndex]: %s read GetItem write SetItem; default;" % p)
        w("  end;")
        w("")
    # class lists
    for n in m.repeated_types("class"):
        p = m.pascal[n]
        L.extend(doc(["List of %s (owns its items)." % p, "DE: Liste von %s (besitzt ihre Eintraege)." % p], "  "))
        w("  %sList = class(TObjectList)" % p)
        w("  protected")
        w("    function GetItem(Index: TLandrixEInvoiceListIndex): %s;" % p)
        w("  public")
        w("    { Appends a new item and returns it. DE: Haengt einen neuen Eintrag an")
        w("      und liefert ihn. }")
        w("    function Add: %s;" % p)
        w("    { The item at Index (0-based). DE: Der Eintrag an Index (ab 0). }")
        w("    property Items[Index: TLandrixEInvoiceListIndex]: %s read GetItem; default;" % p)
        w("  end;")
        w("")
    # classes
    for n in m.classes():
        p = m.pascal[n]
        children = m.types[n]["children"]
        L.extend(doc(["%s type %s." % (CFG["syn"], n), "DE: %s-Typ %s." % (CFG["syn"], n)], "  "))
        w("  %s = class(TObject)" % p)
        objs = [c for c in children if m.child_kind(c) == "class" or c["max"] != 1]
        if objs:
            w("  private")
            for c in objs:
                w("    F%s: %s;" % (c["pname"], field_type(m, c)))
            for c in objs:
                w("    function Get%s: %s;" % (c["pname"], field_type(m, c)))
        w("  public")
        for c in children:
            if c in objs:
                continue
            L.extend(doc(["%s, %s." % (m.qname(c), cardinality(c)),
                          "DE: %s, %s." % (m.qname(c), cardinality_de(c))], "    "))
            w("    %s: %s;" % (c["pname"], field_type(m, c)))
        w("    destructor Destroy; override;")
        w("    { Removes all content; child objects are freed, references to them")
        w("      become invalid. DE: Entfernt allen Inhalt; Unterobjekte werden")
        w("      freigegeben, Verweise darauf werden ungueltig. }")
        w("    procedure Clear;")
        w("    { True if nothing is set. DE: True, wenn nichts gesetzt ist. }")
        w("    function IsEmpty: Boolean;")
        w("    { Adds the qualified names of the children that are set (e.g.")
        w("      'ram:Name') to AList, in schema order; used to report content that")
        w("      a mapping does not take over.")
        w("      DE: Fuegt die qualifizierten Namen der gesetzten Kinder (z. B.")
        w("      'ram:Name') in Schema-Reihenfolge an AList an; dient dazu, Inhalt")
        w("      zu melden, den eine Abbildung nicht uebernimmt. }")
        w("    procedure ListFilledChildren(AList: TLandrixEInvoiceStringList);")
        for c in objs:
            L.extend(doc(["%s, %s (created on first access)." % (m.qname(c), cardinality(c)),
                          "DE: %s, %s (beim ersten Zugriff angelegt)." % (m.qname(c), cardinality_de(c))], "    "))
            w("    property %s: %s read Get%s;" % (c["pname"], field_type(m, c), c["pname"]))
        w("  end;")
        w("")
    w("implementation")
    w("")
    w("uses")
    w("  LandrixEInvoiceLexical;")
    w("")
    # record helpers
    for n in m.records():
        p = m.pascal[n]
        w("function %sIsEmpty(const R: %s): Boolean;" % (p[len("TLandrix"):], p))
        w("begin")
        # blank text counts as absent; attributes keep a read element alive
        # (the syntax model writes back what it read)
        cond = ["LandrixEInvoiceIsBlank(R.Value)"] + ["(R.%s = '')" % f for f, _, _ in m.record_fields(n)]
        w("  Result := " + " and ".join(cond) + ";")
        w("end;")
        w("")
        w("procedure %sClear(var R: %s);" % (p[len("TLandrix"):], p))
        w("begin")
        w("  R.Value := '';")
        for f, _, _ in m.record_fields(n):
            w("  R.%s := '';" % f)
        w("end;")
        w("")
    for n in m.repeated_types("record"):
        p = m.pascal[n]
        lp = p + "List"
        w("""function %(lp)s.GetItem(Index: TLandrixEInvoiceListIndex): %(p)s;
begin
  if (Index < 0) or (Index >= FCount) then
    raise ELandrixEInvoiceError.Create('%(lp)s index out of range');
  Result := FItems[Index];
end;

procedure %(lp)s.SetItem(Index: TLandrixEInvoiceListIndex; const AValue: %(p)s);
begin
  if (Index < 0) or (Index >= FCount) then
    raise ELandrixEInvoiceError.Create('%(lp)s index out of range');
  FItems[Index] := AValue;
end;

procedure %(lp)s.Add(const AValue: %(p)s);
begin
  if FCount = Length(FItems) then
    SetLength(FItems, FCount * 2 + 4);
  FItems[FCount] := AValue;
  Inc(FCount);
end;

procedure %(lp)s.Delete(Index: TLandrixEInvoiceListIndex);
var
  I: TLandrixEInvoiceListIndex;
begin
  if (Index < 0) or (Index >= FCount) then
    raise ELandrixEInvoiceError.Create('%(lp)s index out of range');
  for I := Index to FCount - 2 do
    FItems[I] := FItems[I + 1];
  Dec(FCount);
  %(short)sClear(FItems[FCount]);
end;

procedure %(lp)s.Clear;
begin
  FItems := nil;
  FCount := 0;
end;
""" % {"lp": lp, "p": p, "short": p[len("TLandrix"):]})
    for n in m.repeated_types("class"):
        p = m.pascal[n]
        lp = p + "List"
        w("""function %(lp)s.GetItem(Index: TLandrixEInvoiceListIndex): %(p)s;
begin
  Result := %(p)s(inherited Items[Index]);
end;

function %(lp)s.Add: %(p)s;
begin
  Result := %(p)s.Create;
  inherited Add(Result);
end;
""" % {"lp": lp, "p": p})
    for n in m.classes():
        p = m.pascal[n]
        children = m.types[n]["children"]
        objs = [c for c in children if m.child_kind(c) == "class" or c["max"] != 1]
        w("{ %s }" % p)
        w("")
        for c in objs:
            ft = field_type(m, c)
            w("function %s.Get%s: %s;" % (p, c["pname"], ft))
            w("begin")
            w("  if F%s = nil then" % c["pname"])
            w("    F%s := %s.Create;" % (c["pname"], ft))
            w("  Result := F%s;" % c["pname"])
            w("end;")
            w("")
        w("destructor %s.Destroy;" % p)
        w("begin")
        for c in objs:
            w("  F%s.Free;" % c["pname"])
        w("  inherited;")
        w("end;")
        w("")
        w("procedure %s.Clear;" % p)
        w("begin")
        for c in children:
            k = m.child_kind(c)
            if c in objs:
                w("  F%s.Free;" % c["pname"])
                w("  F%s := nil;" % c["pname"])
            elif k == "record":
                w("  %sClear(%s);" % (m.pascal[c["type"]][len("TLandrix"):], c["pname"]))
            else:
                w("  %s := '';" % c["pname"])
        w("end;")
        w("")
        w("function %s.IsEmpty: Boolean;" % p)
        w("begin")
        conds = []
        for c in children:
            k = m.child_kind(c)
            if c["max"] != 1:
                conds.append("((F%s = nil) or (F%s.Count = 0))" % (c["pname"], c["pname"]))
            elif k == "class":
                conds.append("((F%s = nil) or F%s.IsEmpty)" % (c["pname"], c["pname"]))
            elif k == "record":
                conds.append("%sIsEmpty(%s)" % (m.pascal[c["type"]][len("TLandrix"):], c["pname"]))
            else:
                conds.append("LandrixEInvoiceIsBlank(%s)" % c["pname"])
        w("  Result := " + (" and\n    ".join(conds) if conds else "True") + ";")
        w("end;")
        w("")
        w("procedure %s.ListFilledChildren(AList: TLandrixEInvoiceStringList);" % p)
        w("begin")
        for c in children:
            k = m.child_kind(c)
            if c["max"] != 1:
                cond = "(F%s <> nil) and (F%s.Count > 0)" % (c["pname"], c["pname"])
            elif k == "class":
                cond = "(F%s <> nil) and not F%s.IsEmpty" % (c["pname"], c["pname"])
            elif k == "record":
                cond = "not %sIsEmpty(%s)" % (m.pascal[c["type"]][len("TLandrix"):], c["pname"])
            else:
                cond = "not LandrixEInvoiceIsBlank(%s)" % c["pname"]
            w("  if %s then" % cond)
            w("    AList.Add('%s');" % m.qname(c))
        w("end;")
        w("")
    w("end.")
    return L


def field_type(m, c):
    k = m.child_kind(c)
    if c["max"] != 1 and k == "string":
        return "TLandrixEInvoiceStringList"
    if c["max"] != 1:
        return m.pascal[c["type"]] + "List"
    if k == "string":
        return "TLandrixEInvoiceString"
    return m.pascal[c["type"]]


# --------------------------------------------------------------------------
# reader unit
# --------------------------------------------------------------------------

READER_RUNTIME = """type
  { Reads one CII document into the model; one method per schema type. }
  TCIIReader = class(TObject)
  private
    FReader: TLandrixXmlReader;
    FDiagnostics: TLandrixEInvoiceDiagnostics;
    procedure Report(AKind: TLandrixEInvoiceDiagnosticKind; const AMessage: TLandrixEInvoiceString);
    function IsElement(const ANamespace: TLandrixXmlUtf8; const ALocalName: TLandrixXmlUtf8): Boolean;
    procedure SkipUnknown;
    procedure SkipDuplicate;
    procedure CheckNoAttributes(AllowSchemaLocation: Boolean);
    function IsBlankText: Boolean;
    function AttributeValue(const ALocalName: TLandrixXmlUtf8;
      const AKnown: array of TLandrixXmlUtf8): TLandrixEInvoiceString;
    function ReadLeaf(const ALexical: string): TLandrixEInvoiceString;
    procedure CheckLexical(const AValue: TLandrixEInvoiceString; const ALexical: string);
%(decls)s
  public
    constructor Create(AReader: TLandrixXmlReader; ADiagnostics: TLandrixEInvoiceDiagnostics);
  end;

constructor TCIIReader.Create(AReader: TLandrixXmlReader; ADiagnostics: TLandrixEInvoiceDiagnostics);
begin
  inherited Create;
  FReader := AReader;
  FDiagnostics := ADiagnostics;
end;

procedure TCIIReader.Report(AKind: TLandrixEInvoiceDiagnosticKind; const AMessage: TLandrixEInvoiceString);
begin
  FDiagnostics.AddDiagnostic(AKind, FReader.ElementPathW, FReader.Line, FReader.Column,
    FReader.Offset, AMessage);
end;

function TCIIReader.IsElement(const ANamespace: TLandrixXmlUtf8; const ALocalName: TLandrixXmlUtf8): Boolean;
begin
  Result := LandrixXmlSpanEquals(FReader.LocalNameSpan, ALocalName) and
    LandrixXmlSpanEquals(FReader.NamespaceUriSpan, ANamespace);
end;

{ True if the current text or CDATA is whitespace only, also when written
  as character references (&#10;). }
function TCIIReader.IsBlankText: Boolean;
var
  V: TLandrixXmlUtf8;
  K: Integer;
begin
  Result := FReader.IsWhitespace;
  if Result then
    Exit;
  V := FReader.ValueUtf8;
  for K := 1 to Length(V) do
    if (V[K] <> #9) and (V[K] <> #10) and (V[K] <> #13) and (V[K] <> ' ') then
      Exit;
  Result := True;
end;

procedure TCIIReader.SkipUnknown;
begin
%(skipext)s  Report(edk_UnknownElement, 'unknown element ' + FReader.NamespaceUriW + ' ' +
    FReader.LocalNameW + ' skipped');
  FReader.Skip;
end;

procedure TCIIReader.SkipDuplicate;
begin
  Report(edk_DuplicateElement, 'element ' + FReader.LocalNameW +
    ' may occur only once; the first occurrence is kept');
  FReader.Skip;
end;

{ Namespace declarations are always allowed, xsi attributes only where
  AllowSchemaLocation is set (the root element); others are reported. }
procedure TCIIReader.CheckNoAttributes(AllowSchemaLocation: Boolean);
var
  I: Integer;
begin
  for I := 0 to FReader.AttributeCount - 1 do
  begin
    if FReader.IsNamespaceDeclaration(I) then
      Continue;
    if AllowSchemaLocation and LandrixXmlSpanEquals(FReader.AttributeNamespaceUriSpan(I),
      'http://www.w3.org/2001/XMLSchema-instance') then
      Continue;
    Report(edk_UnknownAttribute, 'unknown attribute ' +
      LandrixXmlUtf8ToWide(FReader.AttributeNameUtf8(I)) + ' ignored');
  end;
end;

{ Value of the unprefixed attribute ALocalName ('' if absent). Attributes
  that are not in AKnown and not namespace declarations are reported (only
  when ALocalName is the first entry of AKnown, so each is reported once). }
function TCIIReader.AttributeValue(const ALocalName: TLandrixXmlUtf8;
  const AKnown: array of TLandrixXmlUtf8): TLandrixEInvoiceString;
var
  I, J: Integer;
  Known: Boolean;
begin
  Result := '';
  for I := 0 to FReader.AttributeCount - 1 do
  begin
    if FReader.IsNamespaceDeclaration(I) then
      Continue;
    if (FReader.AttributeNamespaceUriSpan(I).Len = 0) and
       LandrixXmlSpanEquals(FReader.AttributeLocalNameSpan(I), ALocalName) then
    begin
      Result := FReader.AttributeValueW(I);
      Continue;
    end;
    if (Length(AKnown) = 0) or (AKnown[0] <> ALocalName) then
      Continue;
    Known := False;
    if FReader.AttributeNamespaceUriSpan(I).Len = 0 then
      for J := 0 to Integer(High(AKnown)) do
        if LandrixXmlSpanEquals(FReader.AttributeLocalNameSpan(I), AKnown[J]) then
          Known := True;
    if not Known then
      Report(edk_UnknownAttribute, 'unknown attribute ' +
        LandrixXmlUtf8ToWide(FReader.AttributeNameUtf8(I)) + ' ignored');
  end;
end;

function IsXmlSpace(C: WideChar): Boolean;
begin
  Result := (C = ' ') or (C = #9) or (C = #10) or (C = #13);
end;

function TrimXml(const S: TLandrixEInvoiceString): TLandrixEInvoiceString;
var
  First, Last: Integer;
begin
  First := 1;
  Last := Length(S);
  while (First <= Last) and IsXmlSpace(S[First]) do
    Inc(First);
  while (Last >= First) and IsXmlSpace(S[Last]) do
    Dec(Last);
  Result := Copy(S, First, Last - First + 1);
end;

function IsDecimal(const S: TLandrixEInvoiceString): Boolean;
var
  I, Digits: Integer;
  Dot: Boolean;
begin
  Result := False;
  I := 1;
  if (I <= Length(S)) and ((S[I] = '+') or (S[I] = '-')) then
    Inc(I);
  Digits := 0;
  Dot := False;
  while I <= Length(S) do
  begin
    if (S[I] >= '0') and (S[I] <= '9') then
      Inc(Digits)
    else if (S[I] = '.') and not Dot then
      Dot := True
    else
      Exit;
    Inc(I);
  end;
  Result := Digits > 0;
end;

%(datefunc)sfunction IsBase64(const S: TLandrixEInvoiceString): Boolean;
var
  U: TLandrixXmlUtf8;
  DecodedSize, BadOffset: Integer;
begin
  U := LandrixXmlWideToUtf8(S);
  Result := LandrixXmlValidateBase64Buf(PAnsiChar(U), Length(U), DecodedSize, BadOffset);
end;

procedure TCIIReader.CheckLexical(const AValue: TLandrixEInvoiceString; const ALexical: string);
var
  V: TLandrixEInvoiceString;
  Ok: Boolean;
begin
  if AValue = '' then
    Exit;
  Ok := True;
  V := TrimXml(AValue);
  if ALexical = 'decimal' then
    Ok := IsDecimal(V)
  else if ALexical = 'boolean' then
    Ok := (V = 'true') or (V = 'false') or (V = '1') or (V = '0')
  else if ALexical = 'base64' then
    Ok := IsBase64(AValue)%(datecheck)s;
  if not Ok then
    Report(edk_InvalidValue, 'value "' + AValue + '" is no valid ' +
      TLandrixEInvoiceString(ALexical) + '; kept as text');
end;

{ On a start element: returns its text (text and CDATA joined) and stops on
  its end element. Child elements are reported and skipped. }
function TCIIReader.ReadLeaf(const ALexical: string): TLandrixEInvoiceString;
begin
  Result := '';
  if FReader.IsEmptyElement then
  begin
    FReader.Read;
    Exit;
  end;
  while FReader.Read do
    case FReader.TokenType of
      xttEndElement:
        Break;
      xttStartElement:
        SkipUnknown;
      xttText, xttCData:
        Result := Result + FReader.ValueW;
    else
      ; { comments and processing instructions are skipped }
    end;
  CheckLexical(Result, ALexical);
end;
"""


LEXICAL_HELPERS = """function IsDigitRun(const S: TLandrixEInvoiceString; AFrom, ACount: Integer): Boolean;
var
  K: Integer;
begin
  Result := False;
  if AFrom + ACount - 1 > Length(S) then
    Exit;
  for K := AFrom to AFrom + ACount - 1 do
    if (S[K] < '0') or (S[K] > '9') then
      Exit;
  Result := True;
end;

function DigitsValue(const S: TLandrixEInvoiceString; AFrom, ACount: Integer): Integer;
var
  K: Integer;
begin
  Result := 0;
  for K := AFrom to AFrom + ACount - 1 do
    Result := Result * 10 + Ord(S[K]) - Ord('0');
end;

{ The optional time zone from position I on: empty, Z or +hh:mm / -hh:mm
  (at most 14:00). }
function IsXsdZone(const S: TLandrixEInvoiceString; I: Integer): Boolean;
var
  N: Integer;
begin
  N := Length(S);
  if I > N then
    Result := True
  else if S[I] = 'Z' then
    Result := I = N
  else
    Result := ((S[I] = '+') or (S[I] = '-')) and (N = I + 5) and IsDigitRun(S, I + 1, 2) and
      (S[I + 3] = ':') and IsDigitRun(S, I + 4, 2) and (DigitsValue(S, I + 4, 2) <= 59) and
      ((DigitsValue(S, I + 1, 2) < 14) or ((DigitsValue(S, I + 1, 2) = 14) and (DigitsValue(S, I + 4, 2) = 0)));
end;

"""


DATE_FUNC = """{ xsd:date: [-]YYYY-MM-DD (four or more year digits, no leading zero beyond
  four, year 0000 not allowed) with a day that exists (proleptic Gregorian,
  leap years) and an optional time zone. }
function IsXsdDate(const S: TLandrixEInvoiceString): Boolean;
var
  I, N, Y, M, D, K, A, Last: Integer;
  AllZero, Leap: Boolean;
begin
  Result := False;
  N := Length(S);
  I := 1;
  if (N > 0) and (S[1] = '-') then
    I := 2;
  Y := I;
  while (Y <= N) and (S[Y] >= '0') and (S[Y] <= '9') do
    Inc(Y);
  { Y is the position after the year }
  if (Y - I < 4) or ((Y - I > 4) and (S[I] = '0')) then
    Exit;
  if not ((Y <= N) and (S[Y] = '-') and IsDigitRun(S, Y + 1, 2) and (Y + 3 <= N) and (S[Y + 3] = '-') and
    IsDigitRun(S, Y + 4, 2)) then
    Exit;
  AllZero := True;
  for K := I to Y - 1 do
    if S[K] <> '0' then
      AllZero := False;
  if AllZero then
    Exit;
  { leap year from the last four digits of the year: divisible by 4 and
    not by 100 unless by 400; XSD 1.0 has no year 0000, so -0001 is the
    year before 0001 (astronomical 0) and leap }
  A := DigitsValue(S, Y - 4, 4);
  if I = 2 then
    A := (A + 399) mod 400
  else
    A := A mod 400;
  Leap := (A mod 4 = 0) and ((A mod 100 <> 0) or (A = 0));
  M := DigitsValue(S, Y + 1, 2);
  D := DigitsValue(S, Y + 4, 2);
  case M of
    1, 3, 5, 7, 8, 10, 12:
      Last := 31;
    4, 6, 9, 11:
      Last := 30;
    2:
      if Leap then
        Last := 29
      else
        Last := 28;
  else
    Exit;
  end;
  if (D < 1) or (D > Last) then
    Exit;
  Result := IsXsdZone(S, Y + 6);
end;

"""


TIME_FUNC = """{ xsd:time: hh:mm:ss with optional fraction (24:00:00 only with zeros, 60
  seconds for a leap second) and an optional time zone. }
function IsXsdTime(const S: TLandrixEInvoiceString): Boolean;
var
  I, N: Integer;
  Zero: Boolean;
begin
  Result := False;
  N := Length(S);
  if not (IsDigitRun(S, 1, 2) and (N >= 8) and (S[3] = ':') and IsDigitRun(S, 4, 2) and (S[6] = ':') and
    IsDigitRun(S, 7, 2)) then
    Exit;
  if (DigitsValue(S, 4, 2) > 59) or (DigitsValue(S, 7, 2) > 60) or (DigitsValue(S, 1, 2) > 24) then
    Exit;
  Zero := (DigitsValue(S, 4, 2) = 0) and (DigitsValue(S, 7, 2) = 0);
  I := 9;
  if (I <= N) and (S[I] = '.') then
  begin
    Inc(I);
    if not IsDigitRun(S, I, 1) then
      Exit;
    while (I <= N) and (S[I] >= '0') and (S[I] <= '9') do
    begin
      if S[I] <> '0' then
        Zero := False;
      Inc(I);
    end;
  end;
  if (DigitsValue(S, 1, 2) = 24) and not Zero then
    Exit;
  Result := IsXsdZone(S, I);
end;

"""


CII_READER_DECL = """{ Reads a CII invoice. AReader must be loaded and positioned before the root
  element (e.g. directly after LoadFromStream); it is read to the end of the
  document. Diagnostics are added to ADiagnostics (nil: discarded). Raises
  ELandrixEInvoiceError if the root element is not rsm:CrossIndustryInvoice,
  ELandrixXmlError for XML that is not well-formed. The caller frees the
  result.
  DE: Liest eine CII-Rechnung. AReader muss geladen sein und vor dem
  Wurzelelement stehen (z. B. direkt nach LoadFromStream); er wird bis zum
  Dokumentende gelesen. Meldungen kommen in ADiagnostics (nil: verworfen).
  Loest ELandrixEInvoiceError aus, wenn das Wurzelelement nicht
  rsm:CrossIndustryInvoice ist, ELandrixXmlError bei nicht wohlgeformtem
  XML. Der Aufrufer gibt das Ergebnis frei. }
function LandrixEInvoiceReadCII(AReader: TLandrixXmlReader;
  ADiagnostics: TLandrixEInvoiceDiagnostics): TLandrixCIIInvoice;

"""

MOVE_TO_ROOT_MULTI = """{ Moves to the root element and checks its name; raises otherwise. }
procedure MoveToRoot(AReader: TLandrixXmlReader; const ALocalName, ANamespace: TLandrixXmlUtf8);
begin
  while AReader.TokenType <> xttStartElement do
    if not AReader.Read then
      raise ELandrixEInvoiceError.Create('No root element');
  if not (LandrixXmlSpanEquals(AReader.LocalNameSpan, ALocalName) and
    LandrixXmlSpanEquals(AReader.NamespaceUriSpan, ANamespace)) then
    raise ELandrixEInvoiceError.Create('Root element ' + AReader.ElementPath +
      ' is not ' + LandrixXmlUtf8ToString(ALocalName) + ' in ' +
      LandrixXmlUtf8ToString(ANamespace));
end;
"""


def reader_entry_decl(m, r):
    fn = CFG["entries"][r["type"]][0]
    rp = m.pascal[r["type"]]
    if len(m.roots) == 1:
        return CII_READER_DECL[:-1]
    return """{ Reads a %(syn)s %(name)s (root element %(name)s in namespace
  %(uri)s).
  AReader must be loaded and positioned before the root element (e.g.
  directly after LoadFromStream); it is read to the end of the document.
  Diagnostics are added to ADiagnostics (nil: discarded). Raises
  ELandrixEInvoiceError if the root element is a different one,
  ELandrixXmlError for XML that is not well-formed. The caller frees the
  result.
  DE: Liest ein %(syn)s-Dokument %(name)s (Wurzelelement %(name)s im
  Namensraum
  %(uri)s).
  AReader muss geladen sein und vor dem Wurzelelement
  stehen (z. B. direkt nach LoadFromStream); er wird bis zum Dokumentende
  gelesen. Meldungen kommen in ADiagnostics (nil: verworfen). Loest
  ELandrixEInvoiceError aus, wenn das Wurzelelement ein anderes ist,
  ELandrixXmlError bei nicht wohlgeformtem XML. Der Aufrufer gibt das
  Ergebnis frei. }
function %(fn)s(AReader: TLandrixXmlReader;
  ADiagnostics: TLandrixEInvoiceDiagnostics): %(rp)s;
""" % {"syn": CFG["syn"], "name": r["name"], "uri": m.ns[r["ns"]], "fn": fn, "rp": rp}


def reader_entry_impl(m, r):
    fn = CFG["entries"][r["type"]][0]
    rp = m.pascal[r["type"]]
    return """function %(fn)s(AReader: TLandrixXmlReader;
  ADiagnostics: TLandrixEInvoiceDiagnostics): %(rp)s;
var
  Own: TLandrixEInvoiceDiagnostics;
  R: T%(syn)sReader;
begin
  MoveToRoot(AReader, '%(name)s', NS_%(ns)s);
  Own := nil;
  if ADiagnostics = nil then
  begin
    Own := TLandrixEInvoiceDiagnostics.Create;
    ADiagnostics := Own;
  end;
  try
    R := T%(syn)sReader.Create(AReader, ADiagnostics);
    try
      Result := %(rp)s.Create;
      try
        R.Read%(short)s(Result, True);
        { the rest (comments, processing instructions) must be well-formed too }
        while AReader.Read do
          ;
      except
        Result.Free;
        raise;
      end;
    finally
      R.Free;
    end;
  finally
    Own.Free;
  end;
end;
""" % {"fn": fn, "rp": rp, "syn": CFG["syn"], "name": r["name"], "ns": r["ns"].upper(),
       "short": rp[len(PREFIX):]}


def gen_reader(m):
    L = []
    w = L.append
    w(HEADER + """
  Reader of the %(syn)s syntax model on the LandrixXml pull reader: recursive
  descent with one method per schema type, children recognized by namespace
  URI and local name only (order does not matter). Unknown elements, second
  occurrences of single elements, unknown attributes, unexpected text and
  invalid values are reported in the diagnostics and skipped or kept as
  text; reading continues.

  DE: Leser des %(syn)s-Syntaxmodells auf dem Pull-Reader von LandrixXml:
  rekursiver Abstieg mit einer Methode je Schematyp, Unterelemente werden
  nur an Namensraum-URI und lokalem Namen erkannt (die Reihenfolge spielt
  keine Rolle). Unbekannte Elemente, weitere Vorkommen von Einzelelementen,
  unbekannte Attribute, unerwarteter Text und ungueltige Werte werden in den
  Meldungen festgehalten und uebersprungen bzw. als Text behalten; das Lesen
  geht weiter. }

{ API: internal. May change in any release; use the facade LandrixEInvoice
  or the stable units instead.
  DE: API: intern. Kann sich in jeder Version aendern; stattdessen die
  Fassade LandrixEInvoice oder die stabilen Units verwenden. }

unit LandrixEInvoice%(syn)sReader;

{$I LandrixEInvoice.inc}

interface

uses
  LandrixXmlReader,
  LandrixEInvoiceDiagnostics,
  LandrixEInvoice%(syn)s;
""" % {"syn": CFG["syn"]})
    for r in m.roots:
        w(reader_entry_decl(m, r))
    w("""implementation

uses
  LandrixXmlBase,
  LandrixEInvoiceTypes;

const""")
    for prefix, uri in sorted(m.ns.items()):
        w("  NS_%s = '%s';" % (prefix.upper(), uri))
    w("")
    decls = []
    for n in m.classes():
        decls.append("    procedure Read%s(AObject: %s; AIsRoot: Boolean);" % (m.pascal[n][len(PREFIX):], m.pascal[n]))
    for n in m.records():
        decls.append("    procedure Read%s(var AValue: %s);" % (m.pascal[n][len(PREFIX):], m.pascal[n]))
    wrappers_str = sorted((n for n in m.kind if m.kind[n] == "wrapper" and m.wrapped[n][1] == "string"))
    for n in wrappers_str:
        decls.append("    function ReadWrapped%s: TLandrixEInvoiceString;" % n.split(":")[1].replace("/", "_"))
    for t in m.repeated_types("record"):
        fields = "; ".join(["Value: ''"] + ["%s: ''" % f for f, _, _ in m.record_fields(t)])
        w("  Empty%s: %s = (%s);" % (m.pascal[t][len(PREFIX):], m.pascal[t], fields))
    w("")
    skipext = ""
    for sk in m.skip:
        skipext += ("  if IsElement(NS_%s, '%s') then\n"
                    "  begin\n"
                    "    Report(edk_SkippedExtension, 'extension block ' + FReader.LocalNameW +\n"
                    "      ' skipped (not kept, never written)');\n"
                    "    FReader.Skip;\n"
                    "    Exit;\n"
                    "  end;\n") % (sk["ns"].upper(), sk["name"])
    uses_date = m.uses_lexical("date") or m.uses_lexical("time")
    L.extend(syn_text(READER_RUNTIME % {
        "decls": "\n".join(decls),
        "skipext": skipext,
        "datefunc": (LEXICAL_HELPERS if uses_date else "") + (DATE_FUNC if m.uses_lexical("date") else "") +
                     (TIME_FUNC if m.uses_lexical("time") else ""),
        "datecheck": ("\n  else if ALexical = 'date' then\n    Ok := IsXsdDate(V)" if m.uses_lexical("date") else "") +
                     ("\n  else if ALexical = 'time' then\n    Ok := IsXsdTime(V)" if m.uses_lexical("time") else ""),
    }).split("\n"))
    # record readers
    for n in m.records():
        p = m.pascal[n]
        fields = m.record_fields(n)
        known = ", ".join("'%s'" % a for _, a, _ in fields)
        w("procedure TCIIReader.Read%s(var AValue: %s);" % (p[len(PREFIX):], p))
        if m.kind[n] == "wrapper":
            inner, _, lex = m.wrapped[n]
            w("var")
            w("  Seen: Boolean;")
            w("begin")
            w("  CheckNoAttributes(False);")
            w("  Seen := False;")
            w("  if FReader.IsEmptyElement then")
            w("  begin")
            w("    FReader.Read;")
            w("    Exit;")
            w("  end;")
            w("  while FReader.Read do")
            w("    case FReader.TokenType of")
            w("      xttEndElement:")
            w("        Break;")
            w("      xttStartElement:")
            w("        if IsElement(NS_%s, '%s') then" % (inner["ns"].upper(), inner["name"]))
            w("        begin")
            w("          if Seen then")
            w("            SkipDuplicate")
            w("          else")
            w("          begin")
            w("            Seen := True;")
            for f, a, _ in fields:
                w("            AValue.%s := AttributeValue('%s', [%s]);" % (f, a, known))
            w("            AValue.Value := ReadLeaf('%s');" % lex)
            w("          end;")
            w("        end")
            w("        else")
            w("          SkipUnknown;")
            w("      xttText, xttCData:")
            w("        if not IsBlankText then")
            w("          Report(edk_UnexpectedText, 'unexpected text ignored');")
            w("    else")
            w("      ; { comments and processing instructions are skipped }")
            w("    end;")
            w("end;")
        else:
            w("begin")
            for f, a, _ in fields:
                w("  AValue.%s := AttributeValue('%s', [%s]);" % (f, a, known))
            w("  AValue.Value := ReadLeaf('%s');" % m.lexical[n])
            w("end;")
        w("")
    for n in wrappers_str:
        inner, _, lex = m.wrapped[n]
        w("function TCIIReader.ReadWrapped%s: TLandrixEInvoiceString;" % n.split(":")[1].replace("/", "_"))
        w("var")
        w("  Seen: Boolean;")
        w("begin")
        w("  Result := '';")
        w("  CheckNoAttributes(False);")
        w("  Seen := False;")
        w("  if FReader.IsEmptyElement then")
        w("  begin")
        w("    FReader.Read;")
        w("    Exit;")
        w("  end;")
        w("  while FReader.Read do")
        w("    case FReader.TokenType of")
        w("      xttEndElement:")
        w("        Break;")
        w("      xttStartElement:")
        w("        if IsElement(NS_%s, '%s') then" % (inner["ns"].upper(), inner["name"]))
        w("        begin")
        w("          if Seen then")
        w("            SkipDuplicate")
        w("          else")
        w("          begin")
        w("            Seen := True;")
        w("            CheckNoAttributes(False);")
        w("            Result := ReadLeaf('%s');" % lex)
        w("          end;")
        w("        end")
        w("        else")
        w("          SkipUnknown;")
        w("      xttText, xttCData:")
        w("        if not IsBlankText then")
        w("          Report(edk_UnexpectedText, 'unexpected text ignored');")
        w("    else")
        w("      ; { comments and processing instructions are skipped }")
        w("    end;")
        w("end;")
        w("")
    # class readers
    for n in m.classes():
        p = m.pascal[n]
        children = m.types[n]["children"]
        singles = [c for c in children if c["max"] == 1]
        w("procedure TCIIReader.Read%s(AObject: %s; AIsRoot: Boolean);" % (p[len(PREFIX):], p))
        var_lines = []
        if singles:
            var_lines.append("  Seen: array[0..%d] of Boolean;" % max(len(children) - 1, 0))
            var_lines.append("  I: Integer;")
        for t in sorted(set(c["type"] for c in children if m.child_kind(c) == "record" and c["max"] != 1)):
            var_lines.append("  Rec%s: %s;" % (m.pascal[t][len(PREFIX):], m.pascal[t]))
        if var_lines:
            w("var")
            L.extend(var_lines)
        w("begin")
        if singles:
            w("  for I := Low(Seen) to High(Seen) do")
            w("    Seen[I] := False;")
        w("  CheckNoAttributes(AIsRoot);")
        w("  if FReader.IsEmptyElement then")
        w("  begin")
        w("    FReader.Read;")
        w("    Exit;")
        w("  end;")
        w("  while FReader.Read do")
        w("    case FReader.TokenType of")
        w("      xttEndElement:")
        w("        Break;")
        w("      xttStartElement:")
        first = True
        for i, c in enumerate(children):
            k = m.child_kind(c)
            ct = c["type"]
            cond = "IsElement(NS_%s, '%s')" % (c["ns"].upper(), c["name"])
            w("        %sif %s then" % ("" if first else "else ", cond))
            first = False
            w("        begin")
            if c["max"] == 1:
                w("          if Seen[%d] then" % i)
                w("            SkipDuplicate")
                w("          else")
                w("          begin")
                w("            Seen[%d] := True;" % i)
                ind = "            "
            else:
                ind = "          "
            if k == "class":
                if c["max"] == 1:
                    w(ind + "Read%s(AObject.%s, False);" % (m.pascal[ct][len(PREFIX):], c["pname"]))
                else:
                    w(ind + "Read%s(AObject.%s.Add, False);" % (m.pascal[ct][len(PREFIX):], c["pname"]))
            elif k == "record":
                if c["max"] == 1:
                    w(ind + "Read%s(AObject.%s);" % (m.pascal[ct][len(PREFIX):], c["pname"]))
                else:
                    rn = "Rec%s" % m.pascal[ct][len(PREFIX):]
                    w(ind + "%s := Empty%s;" % (rn, m.pascal[ct][len(PREFIX):]))
                    w(ind + "Read%s(%s);" % (m.pascal[ct][len(PREFIX):], rn))
                    w(ind + "AObject.%s.Add(%s);" % (c["pname"], rn))
            else:
                if not ct.startswith("xs:") and m.kind[ct] == "wrapper":
                    w(ind + "AObject.%s := ReadWrapped%s;" % (c["pname"], ct.split(":")[1].replace("/", "_")))
                elif c["max"] != 1:
                    w(ind + "CheckNoAttributes(False);")
                    w(ind + "AObject.%s.Add(ReadLeaf('%s'));" % (c["pname"], m.lexical_of(c)))
                else:
                    w(ind + "CheckNoAttributes(False);")
                    w(ind + "AObject.%s := ReadLeaf('%s');" % (c["pname"], m.lexical_of(c)))
            if c["max"] == 1:
                w("          end;")
            w("        end")
        if children:
            w("        else")
            w("          SkipUnknown;")
        else:
            w("        SkipUnknown;")
        w("      xttText, xttCData:")
        w("        if not IsBlankText then")
        w("          Report(edk_UnexpectedText, 'unexpected text ignored');")
        w("    else")
        w("      ; { comments and processing instructions are skipped }")
        w("    end;")
        w("end;")
        w("")
    if len(m.roots) == 1:
        root = m.roots[0]
        rp = m.pascal[root["type"]]
        w("""{ Moves to the root element and checks its name; raises otherwise. }
procedure MoveToRoot(AReader: TLandrixXmlReader);
begin
  while AReader.TokenType <> xttStartElement do
    if not AReader.Read then
      raise ELandrixEInvoiceError.Create('No root element');
  if not (LandrixXmlSpanEquals(AReader.LocalNameSpan, '%(name)s') and
    LandrixXmlSpanEquals(AReader.NamespaceUriSpan, NS_%(ns)s)) then
    raise ELandrixEInvoiceError.Create('Root element ' + AReader.ElementPath +
      ' is not %(ns_lower)s:%(name)s');
end;

function LandrixEInvoiceReadCII(AReader: TLandrixXmlReader;
  ADiagnostics: TLandrixEInvoiceDiagnostics): TLandrixCIIInvoice;
var
  Own: TLandrixEInvoiceDiagnostics;
  R: TCIIReader;
begin
  MoveToRoot(AReader);
  Own := nil;
  if ADiagnostics = nil then
  begin
    Own := TLandrixEInvoiceDiagnostics.Create;
    ADiagnostics := Own;
  end;
  try
    R := TCIIReader.Create(AReader, ADiagnostics);
    try
      Result := %(rp)s.Create;
      try
        R.Read%(short)s(Result, True);
        { the rest (comments, processing instructions) must be well-formed too }
        while AReader.Read do
          ;
      except
        Result.Free;
        raise;
      end;
    finally
      R.Free;
    end;
  finally
    Own.Free;
  end;
end;

end.""" % {"name": root["name"], "ns": root["ns"].upper(), "ns_lower": root["ns"], "rp": rp,
               "short": rp[len(PREFIX):]})
    else:
        w(MOVE_TO_ROOT_MULTI)
        for r in m.roots:
            w(reader_entry_impl(m, r))
        w("end.")
    return L


# --------------------------------------------------------------------------
# writer unit
# --------------------------------------------------------------------------

def profile_required(m):
    """Children and attributes the schema leaves optional but a Factur-X
    profile requires below their parent (cii-profiles.json, fourth column):
    ({(parent type, qname)}, {(record type, attribute)}). Empty for UBL."""
    elems, attrs = set(), set()
    if not CFG.get("profiles"):
        return elems, attrs
    data = json.load(io.open(os.path.join(HERE, CFG["profiles"]), encoding="utf-8"))
    root = m.roots[0]
    top = "/%s:%s" % (root["ns"], root["name"])
    for row in data["paths"]:
        path, here = row[0], row[3]
        if not here or not path.startswith(top + "/"):
            continue
        t = root["type"]
        segs = path[len(top) + 1:].split("/")
        for i, seg in enumerate(segs):
            last = i == len(segs) - 1
            if seg.startswith("@"):
                if last and t in m.pascal and m.kind.get(t) != "class":
                    for _, a, req in m.record_fields(t):
                        if a == seg[1:] and not req:
                            attrs.add((t, a))
                t = None
                break
            if m.kind.get(t) == "wrapper" and m.qname(m.wrapped[t][0]) == seg:
                continue
            if m.kind.get(t) != "class":
                t = None
                break
            child = None
            for c in m.types[t]["children"]:
                if m.qname(c) == seg:
                    child = c
            if child is None:
                t = None
                break
            if last and child["min"] == 0:
                elems.add((t, seg))
            t = child["type"]
    return elems, attrs


def writer_needs_path(m):
    """Schema types whose Write method uses APath: required children or
    attributes (by the schema or a Factur-X profile), or children whose
    methods need it."""
    memo = {}
    elems, attrs = profile_required(m)

    def needs(t):
        if t in memo:
            return memo[t]
        memo[t] = False
        if m.kind.get(t) == "class":
            r = False
            for c in m.types[t]["children"]:
                k = m.child_kind(c)
                # a required single object is always written, it reports nothing itself
                if (c["min"] >= 1 and not (k == "class" and c["max"] == 1)) or (t, m.qname(c)) in elems:
                    r = True
                elif k in ("class", "record") and needs(c["type"]):
                    r = True
        elif t in m.pascal:
            r = any(req or (t, a) in attrs for _, a, req in m.record_fields(t))
        else:
            r = False
        memo[t] = r
        return r
    return set(t for t in list(m.kind) if needs(t))


CII_WRITER_HEAD = """
  Writer of the CII syntax model on the LandrixXml streaming writer: schema
  order, only set values (text '' and empty optional objects are not
  written; required objects are written even when empty, which the schema
  allows when their type has no required content), the prefixes rsm, ram,
  qdt and udt declared once on the root element. Missing required values,
  elements and attributes are reported in the diagnostics, nothing is
  invented; checks per target specification belong to the caller.

  DE: Schreiber des CII-Syntaxmodells auf dem Streaming-Writer von
  LandrixXml: Schema-Reihenfolge, nur gesetzte Werte (Text '' und leere
  optionale Objekte werden nicht geschrieben; Pflichtobjekte auch leer, was
  das Schema erlaubt, wenn ihr Typ keinen Pflichtinhalt hat), die Praefixe
  rsm, ram, qdt und udt einmal am Wurzelelement deklariert. Fehlende
  Pflichtwerte, -elemente und -attribute werden in den Meldungen
  festgehalten, nichts wird erfunden; Pruefungen je Zielspezifikation
  gehoeren zum Aufrufer. }

"""

UBL_WRITER_HEAD = """
  Writer of the UBL syntax model on the LandrixXml streaming writer: schema
  order, only set values (text '' and empty optional objects are not
  written; required objects are written even when empty, which the schema
  allows when their type has no required content), the root element in its
  default namespace and the prefixes cac and cbc declared once on it.
  Missing required values, elements and attributes are reported in the
  diagnostics, nothing is invented; checks per target specification belong
  to the caller.

  DE: Schreiber des UBL-Syntaxmodells auf dem Streaming-Writer von
  LandrixXml: Schema-Reihenfolge, nur gesetzte Werte (Text '' und leere
  optionale Objekte werden nicht geschrieben; Pflichtobjekte auch leer, was
  das Schema erlaubt, wenn ihr Typ keinen Pflichtinhalt hat), das
  Wurzelelement in seinem Standard-Namensraum, die Praefixe cac und cbc
  einmal daran deklariert. Fehlende Pflichtwerte, -elemente und -attribute
  werden in den Meldungen festgehalten, nichts wird erfunden; Pruefungen je
  Zielspezifikation gehoeren zum Aufrufer. }

"""

CII_WRITER_DECL = """{ Writes AInvoice (not nil) as root element to AWriter (the writer writes
  the XML declaration itself; call AWriter.EndDocument afterwards).
  Diagnostics are added to ADiagnostics (nil: discarded). A missing
  required element or attribute is reported only if the Factur-X profile
  AProfile contains it (LandrixEInvoiceCIIAllowed); the default
  epr_Extended reports everything the EXTENDED schema requires.
  DE: Schreibt AInvoice (nicht nil) als Wurzelelement nach AWriter (die
  XML-Deklaration schreibt der Writer selbst; danach AWriter.EndDocument
  aufrufen). Meldungen kommen in ADiagnostics (nil: verworfen). Ein
  fehlendes Pflichtelement oder -attribut wird nur gemeldet, wenn das
  Factur-X-Profil AProfile es enthaelt (LandrixEInvoiceCIIAllowed); die
  Vorgabe epr_Extended meldet alles, was das EXTENDED-Schema verlangt. }
procedure LandrixEInvoiceWriteCII(AInvoice: TLandrixCIIInvoice; AWriter: TLandrixXmlWriter;
  ADiagnostics: TLandrixEInvoiceDiagnostics; AProfile: TLandrixEInvoiceProfile = epr_Extended);
"""


def writer_entry_decl(m, r):
    fn, wn, par = CFG["entries"][r["type"]]
    if len(m.roots) == 1:
        return CII_WRITER_DECL
    return """{ Writes %(par)s (not nil) as root element %(name)s to AWriter (the writer
  writes the XML declaration itself; call AWriter.EndDocument afterwards).
  Diagnostics are added to ADiagnostics (nil: discarded).
  DE: Schreibt %(par)s (nicht nil) als Wurzelelement %(name)s nach AWriter
  (die XML-Deklaration schreibt der Writer selbst; danach
  AWriter.EndDocument aufrufen). Meldungen kommen in ADiagnostics (nil:
  verworfen). }
procedure %(wn)s(%(par)s: %(rp)s; AWriter: TLandrixXmlWriter;
  ADiagnostics: TLandrixEInvoiceDiagnostics);
""" % {"par": par, "name": r["name"], "wn": wn, "rp": m.pascal[r["type"]]}


def writer_entry_impl(m, r, np, w):
    fn, wn, par = CFG["entries"][r["type"]]
    rp = m.pascal[r["type"]]
    syn = CFG["syn"]
    w("procedure %s(%s: %s; AWriter: TLandrixXmlWriter;" % (wn, par, rp))
    if CFG["syn"] == "CII":
        w("  ADiagnostics: TLandrixEInvoiceDiagnostics; AProfile: TLandrixEInvoiceProfile);")
    else:
        w("  ADiagnostics: TLandrixEInvoiceDiagnostics);")
    w("var")
    w("  Own: TLandrixEInvoiceDiagnostics;")
    w("  W: T%sWriter;" % syn)
    w("begin")
    w("  Own := nil;")
    w("  W := nil;")
    w("  try")
    w("    if ADiagnostics = nil then")
    w("    begin")
    w("      Own := TLandrixEInvoiceDiagnostics.Create;")
    w("      ADiagnostics := Own;")
    w("    end;")
    w("    W := T%sWriter.Create(AWriter, ADiagnostics%s);" % (syn, ", AProfile" if syn == "CII" else ""))
    if CFG["root_prefixed"]:
        w("    AWriter.StartElementNs(Landrix%sNamespace%s, '%s', '%s');" % (syn, r["ns"].upper(), r["ns"], r["name"]))
        path = "/%s:%s" % (r["ns"], r["name"])
    else:
        w("    AWriter.StartElementNs(Landrix%sNamespace%s, '', '%s');" % (syn, r["ns"].upper(), r["name"]))
        path = "/%s" % r["name"]
    for prefix in m.child_namespaces():
        w("    AWriter.DeclareNamespace('%s', Landrix%sNamespace%s);" % (prefix, syn, prefix.upper()))
    w("    W.Write%s(%s%s);" % (rp[len(PREFIX):], par, (", '%s'" % path) if r["type"] in np else ""))
    w("    AWriter.EndElement;")
    w("  finally")
    w("    W.Free;")
    w("    Own.Free;")
    w("  end;")
    w("end;")
    w("")


def gen_writer(m):
    L = []
    w = L.append
    np = writer_needs_path(m)
    elems, attrs = profile_required(m)
    cii = CFG["syn"] == "CII"
    w(HEADER + (CII_WRITER_HEAD if cii else UBL_WRITER_HEAD) + """{ API: internal. May change in any release; use the facade LandrixEInvoice
  or the stable units instead.
  DE: API: intern. Kann sich in jeder Version aendern; stattdessen die
  Fassade LandrixEInvoice oder die stabilen Units verwenden. }

unit LandrixEInvoice%(syn)sWriter;

{$I LandrixEInvoice.inc}

interface

uses
  LandrixXmlWriter,
%(types)s  LandrixEInvoiceDiagnostics,
  LandrixEInvoice%(syn)s;
""" % {"syn": CFG["syn"], "types": "  LandrixEInvoiceTypes," + chr(10) if cii else ""})
    for r in m.roots:
        w(writer_entry_decl(m, r))
    if cii:
        w("""implementation

uses
  LandrixXmlBase,
  LandrixEInvoiceLexical,
  LandrixEInvoiceCIIProfiles;

type
  TCIIWriter = class(TObject)
  private
    FWriter: TLandrixXmlWriter;
    FDiagnostics: TLandrixEInvoiceDiagnostics;
    FProfile: TLandrixEInvoiceProfile;
    procedure Missing(const APath: TLandrixEInvoiceString);
    procedure MissingInProfile(const APath: TLandrixEInvoiceString);""")
    else:
        w("""implementation

uses
  LandrixXmlBase,
  LandrixEInvoiceTypes,
  LandrixEInvoiceLexical;

type
  TCIIWriter = class(TObject)
  private
    FWriter: TLandrixXmlWriter;
    FDiagnostics: TLandrixEInvoiceDiagnostics;
    procedure Missing(const APath: TLandrixEInvoiceString);""")
    for n in m.classes():
        w("    procedure Write%s(AObject: %s%s);" % (m.pascal[n][len(PREFIX):], m.pascal[n],
                                                  "; const APath: TLandrixEInvoiceString" if n in np else ""))
    for n in m.records():
        w("    procedure Write%s(const AQName: TLandrixXmlUtf8; const AValue: %s%s);" % (
            m.pascal[n][len(PREFIX):], m.pascal[n], "; const APath: TLandrixEInvoiceString" if n in np else ""))
    if cii:
        w("""  public
    constructor Create(AWriter: TLandrixXmlWriter; ADiagnostics: TLandrixEInvoiceDiagnostics;
      AProfile: TLandrixEInvoiceProfile);
  end;

constructor TCIIWriter.Create(AWriter: TLandrixXmlWriter; ADiagnostics: TLandrixEInvoiceDiagnostics;
  AProfile: TLandrixEInvoiceProfile);
begin
  inherited Create;
  FWriter := AWriter;
  FDiagnostics := ADiagnostics;
  FProfile := AProfile;
end;

{ only what the target profile contains is reported }
procedure TCIIWriter.Missing(const APath: TLandrixEInvoiceString);
begin
  if LandrixEInvoiceCIIAllowed(APath, FProfile) then
    FDiagnostics.AddDiagnostic(edk_MissingElement, APath, 0, 0, 0, 'required element or attribute missing');
end;

{ optional in the schema, required by the Factur-X profile below its parent
  DE: im Schema optional, im Factur-X-Profil unter seinem Elternelement
  Pflicht }
procedure TCIIWriter.MissingInProfile(const APath: TLandrixEInvoiceString);
begin
  if LandrixEInvoiceCIIRequiredBelowParent(APath, FProfile) then
    FDiagnostics.AddDiagnostic(edk_MissingElement, APath, 0, 0, 0, 'element or attribute required by the ' +
      'profile missing');
end;
""")
    else:
        w("""  public
    constructor Create(AWriter: TLandrixXmlWriter; ADiagnostics: TLandrixEInvoiceDiagnostics);
  end;

constructor TCIIWriter.Create(AWriter: TLandrixXmlWriter; ADiagnostics: TLandrixEInvoiceDiagnostics);
begin
  inherited Create;
  FWriter := AWriter;
  FDiagnostics := ADiagnostics;
end;

procedure TCIIWriter.Missing(const APath: TLandrixEInvoiceString);
begin
  FDiagnostics.AddDiagnostic(edk_MissingElement, APath, 0, 0, 0, 'required element or attribute missing');
end;
""")
    for n in m.records():
        p = m.pascal[n]
        w("function %sIsEmpty(const R: %s): Boolean;" % (p[len("TLandrix"):], p))
        w("begin")
        # blank text counts as absent; attributes keep a read element alive
        # (the syntax model writes back what it read)
        cond = ["LandrixEInvoiceIsBlank(R.Value)"] + ["(R.%s = '')" % f for f, _, _ in m.record_fields(n)]
        w("  Result := " + " and ".join(cond) + ";")
        w("end;")
        w("")
    for n in m.records():
        p = m.pascal[n]
        fields = m.record_fields(n)
        w("procedure TCIIWriter.Write%s(const AQName: TLandrixXmlUtf8; const AValue: %s%s);" % (
            p[len(PREFIX):], p, "; const APath: TLandrixEInvoiceString" if n in np else ""))
        w("begin")
        if m.kind[n] == "wrapper":
            inner = m.wrapped[n][0]
            w("  FWriter.StartElement(AQName);")
            w("  FWriter.StartElement('%s:%s');" % (inner["ns"], inner["name"]))
            path_inner = "APath + '/%s:%s'" % (inner["ns"], inner["name"])
        else:
            w("  FWriter.StartElement(AQName);")
            path_inner = "APath"
        for f, a, req in fields:
            w("  if AValue.%s <> '' then" % f)
            w("    FWriter.AttributeW('%s', AValue.%s)" % (a, f))
            if req:
                w("  else")
                w("    Missing(%s + '/@%s')" % (path_inner, a))
            elif (n, a) in attrs:
                w("  else")
                w("    MissingInProfile(%s + '/@%s')" % (path_inner, a))
            w("  ;")
        w("  if not LandrixEInvoiceIsBlank(AValue.Value) then")
        w("    FWriter.TextW(AValue.Value);")
        if m.kind[n] == "wrapper":
            w("  FWriter.EndElement;")
        w("  FWriter.EndElement;")
        w("end;")
        w("")
    for n in m.classes():
        p = m.pascal[n]
        children = m.types[n]["children"]
        w("procedure TCIIWriter.Write%s(AObject: %s%s);" % (p[len(PREFIX):], p,
                                                          "; const APath: TLandrixEInvoiceString" if n in np else ""))
        needs_i = any(c["max"] != 1 for c in children)
        if needs_i:
            w("var")
            w("  I: TLandrixEInvoiceListIndex;")
        w("begin")
        for c in children:
            k = m.child_kind(c)
            ct = c["type"]
            q = m.qname(c)
            cpath = "APath + '/%s'" % q
            short = m.pascal[ct][len(PREFIX):] if ct in m.pascal else ""
            if k == "class":
                if c["max"] == 1 and (c["min"] >= 1 or (n, c["name"]) in CFG.get("write_always", ())):
                    # required: written even when empty (valid when the type has
                    # no required content; otherwise the method reports it)
                    w("  FWriter.StartElement('%s');" % q)
                    w("  Write%s(AObject.%s%s);" % (short, c["pname"], (", " + cpath) if ct in np else ""))
                    w("  FWriter.EndElement;")
                elif c["max"] == 1:
                    w("  if not AObject.%s.IsEmpty then" % c["pname"])
                    w("  begin")
                    w("    FWriter.StartElement('%s');" % q)
                    w("    Write%s(AObject.%s%s);" % (short, c["pname"], (", " + cpath) if ct in np else ""))
                    w("    FWriter.EndElement;")
                    w("  end")
                    if c["min"] >= 1:
                        w("  else")
                        w("    Missing(%s)" % cpath)
                    elif (n, q) in elems:
                        w("  else")
                        w("    MissingInProfile(%s)" % cpath)
                    w("  ;")
                else:
                    w("  for I := 0 to AObject.%s.Count - 1 do" % c["pname"])
                    w("  begin")
                    w("    FWriter.StartElement('%s');" % q)
                    w("    Write%s(AObject.%s[I]%s);" % (short, c["pname"], (", " + cpath) if ct in np else ""))
                    w("    FWriter.EndElement;")
                    w("  end;")
                    if c["min"] >= 1:
                        w("  if AObject.%s.Count = 0 then" % c["pname"])
                        w("    Missing(%s);" % cpath)
                    elif (n, q) in elems:
                        w("  if AObject.%s.Count = 0 then" % c["pname"])
                        w("    MissingInProfile(%s);" % cpath)
            elif k == "record":
                rshort = m.pascal[ct][len("TLandrix"):]
                if c["max"] == 1:
                    w("  if not %sIsEmpty(AObject.%s) then" % (rshort, c["pname"]))
                    w("    Write%s('%s', AObject.%s%s)" % (short, q, c["pname"], (", " + cpath) if ct in np else ""))
                    if c["min"] >= 1:
                        w("  else")
                        w("    Missing(%s)" % cpath)
                    elif (n, q) in elems:
                        w("  else")
                        w("    MissingInProfile(%s)" % cpath)
                    w("  ;")
                else:
                    w("  for I := 0 to AObject.%s.Count - 1 do" % c["pname"])
                    w("    Write%s('%s', AObject.%s[I]%s);" % (short, q, c["pname"], (", " + cpath) if ct in np else ""))
                    if c["min"] >= 1:
                        w("  if AObject.%s.Count = 0 then" % c["pname"])
                        w("    Missing(%s);" % cpath)
                    elif (n, q) in elems:
                        w("  if AObject.%s.Count = 0 then" % c["pname"])
                        w("    MissingInProfile(%s);" % cpath)
            elif c["max"] != 1:
                w("  for I := 0 to AObject.%s.Count - 1 do" % c["pname"])
                w("    FWriter.ElementW('%s', AObject.%s[I]);" % (q, c["pname"]))
                if c["min"] >= 1:
                    w("  if AObject.%s.Count = 0 then" % c["pname"])
                    w("    Missing(%s);" % cpath)
                elif (n, q) in elems:
                    w("  if AObject.%s.Count = 0 then" % c["pname"])
                    w("    MissingInProfile(%s);" % cpath)
            else:
                w("  if not LandrixEInvoiceIsBlank(AObject.%s) then" % c["pname"])
                if not ct.startswith("xs:") and m.kind[ct] == "wrapper":
                    inner = m.wrapped[ct][0]
                    w("  begin")
                    w("    FWriter.StartElement('%s');" % q)
                    w("    FWriter.ElementW('%s:%s', AObject.%s);" % (inner["ns"], inner["name"], c["pname"]))
                    w("    FWriter.EndElement;")
                    w("  end")
                else:
                    w("    FWriter.ElementW('%s', AObject.%s)" % (q, c["pname"]))
                if c["min"] >= 1:
                    w("  else")
                    w("    Missing(%s)" % cpath)
                elif (n, q) in elems:
                    w("  else")
                    w("    MissingInProfile(%s)" % cpath)
                w("  ;")
        w("end;")
        w("")
    for r in m.roots:
        writer_entry_impl(m, r, np, w)
    w("end.")
    return L


# --------------------------------------------------------------------------
# profile unit (CII only)
# --------------------------------------------------------------------------

PROFILE_ENUM = {"MINIMUM": "epr_Minimum", "BASIC WL": "epr_BasicWL", "BASIC": "epr_Basic",
                "EN16931": "epr_EN16931", "EXTENDED": "epr_Extended"}

PROFILES_HEAD = """{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ GENERATED by tools/syntaxmodel/gen-syntaxmodel.py from
  tools/syntaxmodel/cii-profiles.json (derived from the Factur-X 1.10.0
  field table by tools/fieldmap/fieldmap.py --export) and
  tools/syntaxmodel/cii.json - do not edit; change the generator and run it
  again.
  DE: ERZEUGT von tools/syntaxmodel/gen-syntaxmodel.py aus
  tools/syntaxmodel/cii-profiles.json (abgeleitet aus der
  Factur-X-1.10.0-Feldtabelle von tools/fieldmap/fieldmap.py --export) und
  tools/syntaxmodel/cii.json - nicht von Hand aendern; den Generator aendern
  und erneut ausfuehren.

  Factur-X profiles of the CII paths: the profiles nest (MINIMUM in BASIC WL
  in BASIC in EN16931 in EXTENDED), so a path is allowed in a profile if
  the lowest profile containing it is not higher. Paths are written without
  list index, e.g.
  '/rsm:CrossIndustryInvoice/rsm:ExchangedDocument/ram:Name', attributes as
  '.../@schemeID'. The EXTENDED schema decides for EXTENDED and for targets
  without a Factur-X profile.

  DE: Factur-X-Profile der CII-Pfade: die Profile sind geschachtelt (MINIMUM
  in BASIC WL in BASIC in EN16931 in EXTENDED), ein Pfad ist also in einem
  Profil erlaubt, wenn das niedrigste Profil, das ihn enthaelt, nicht hoeher
  ist. Pfade stehen ohne Listenindex, z. B.
  '/rsm:CrossIndustryInvoice/rsm:ExchangedDocument/ram:Name', Attribute als
  '.../@schemeID'. Fuer EXTENDED und fuer Ziele ohne Factur-X-Profil
  entscheidet das EXTENDED-Schema. }

{ API: internal. May change in any release; use the facade LandrixEInvoice
  or the stable units instead.
  DE: API: intern. Kann sich in jeder Version aendern; stattdessen die
  Fassade LandrixEInvoice oder die stabilen Units verwenden. }

unit LandrixEInvoiceCIIProfiles;

{$I LandrixEInvoice.inc}

interface

uses
  LandrixEInvoiceTypes,
  LandrixEInvoiceDiagnostics,
  LandrixEInvoiceCII;

{ Lowest Factur-X profile that contains APath; epr_None if the field table
  does not know the path (then only the EXTENDED schema allows it).
  DE: Niedrigstes Factur-X-Profil, das APath enthaelt; epr_None, wenn die
  Feldtabelle den Pfad nicht kennt (dann erlaubt ihn nur das
  EXTENDED-Schema). }
function LandrixEInvoiceCIIMinProfile(const APath: TLandrixEInvoiceString): TLandrixEInvoiceProfile;

{ True if APath is allowed in AProfile. For MINIMUM, BASIC WL, BASIC and
  EN16931 the field table decides (an unknown path is not allowed); for
  every other profile (EXTENDED, epr_None, epr_XRechnung) the result is
  True, the schema decides.
  DE: True, wenn APath in AProfile erlaubt ist. Fuer MINIMUM, BASIC WL, BASIC
  und EN16931 entscheidet die Feldtabelle (ein unbekannter Pfad ist nicht
  erlaubt); fuer alle anderen Profile (EXTENDED, epr_None, epr_XRechnung)
  ist das Ergebnis True, das Schema entscheidet. }
function LandrixEInvoiceCIIAllowed(const APath: TLandrixEInvoiceString;
  AProfile: TLandrixEInvoiceProfile): Boolean;

{ True if APath is required in the Factur-X profile AProfile over the whole
  ancestor chain (the path and every element above it have at least one
  occurrence in that profile); False for unknown paths and for profiles
  outside MINIMUM .. EXTENDED.
  DE: True, wenn APath im Factur-X-Profil AProfile ueber die ganze
  Ahnenkette Pflicht ist (der Pfad und jedes Element darueber kommen in dem
  Profil mindestens einmal vor); False fuer unbekannte Pfade und fuer
  Profile ausserhalb von MINIMUM .. EXTENDED. }
function LandrixEInvoiceCIIRequired(const APath: TLandrixEInvoiceString;
  AProfile: TLandrixEInvoiceProfile): Boolean;

{ True if APath is required in the Factur-X profile AProfile wherever its
  parent element exists (cardinality 1.. below the parent in the field
  table); False for unknown paths and for profiles outside MINIMUM ..
  EXTENDED. The CII writer reports such a path when it is missing.
  DE: True, wenn APath im Factur-X-Profil AProfile ueberall Pflicht ist, wo
  sein Elternelement existiert (Kardinalitaet 1.. unter dem Elternelement
  in der Feldtabelle); False fuer unbekannte Pfade und fuer Profile
  ausserhalb von MINIMUM .. EXTENDED. Der CII-Writer meldet einen solchen
  Pfad, wenn er fehlt. }
function LandrixEInvoiceCIIRequiredBelowParent(const APath: TLandrixEInvoiceString;
  AProfile: TLandrixEInvoiceProfile): Boolean;

{ Removes from AInvoice (not nil) everything the Factur-X profile AProfile
  does not contain, at the highest element that is not allowed, and reports
  each removed path once with the number of removed occurrences
  (edk_NotAllowed, warning) in ADiagnostics (nil: discarded). Totals are not
  recalculated. Returns the number of removed elements and attributes; 0 for
  profiles outside MINIMUM .. EN16931.
  DE: Entfernt aus AInvoice (nicht nil) alles, was das Factur-X-Profil
  AProfile nicht enthaelt, am hoechsten nicht erlaubten Element, und meldet
  jeden entfernten Pfad einmal mit der Anzahl entfernter Vorkommen
  (edk_NotAllowed, Warnung) in ADiagnostics (nil: verworfen). Summen werden
  nicht neu berechnet. Liefert die Anzahl entfernter Elemente und
  Attribute; 0 fuer Profile ausserhalb von MINIMUM .. EN16931. }
function LandrixEInvoicePruneCII(AInvoice: TLandrixCIIInvoice; AProfile: TLandrixEInvoiceProfile;
  ADiagnostics: TLandrixEInvoiceDiagnostics): Integer;

{ Reports what LandrixEInvoicePruneCII would remove from AInvoice (not nil)
  without changing it: each path at the highest element the Factur-X
  profile AProfile does not contain, once with the number of occurrences
  (edk_NotAllowed, error) in ADiagnostics (nil: discarded). Returns the
  number of occurrences; 0 for profiles outside MINIMUM .. EN16931.
  DE: Meldet, was LandrixEInvoicePruneCII aus AInvoice (nicht nil) entfernen
  wuerde, ohne es zu aendern: jeden Pfad am hoechsten Element, das das
  Factur-X-Profil AProfile nicht enthaelt, einmal mit der Anzahl der
  Vorkommen (edk_NotAllowed, Fehler) in ADiagnostics (nil: verworfen).
  Liefert die Anzahl der Vorkommen; 0 fuer Profile ausserhalb von MINIMUM ..
  EN16931. }
function LandrixEInvoiceCheckCIIProfile(AInvoice: TLandrixCIIInvoice; AProfile: TLandrixEInvoiceProfile;
  ADiagnostics: TLandrixEInvoiceDiagnostics): Integer;

implementation

uses
  SysUtils,
  LandrixEInvoiceLexical;

type
  TProfileSet = set of TLandrixEInvoiceProfile;

  TPathEntry = record
    Path: string;
    MinProfile: TLandrixEInvoiceProfile;
    Required: TProfileSet;
    RequiredBelowParent: TProfileSet;
  end;

"""

PROFILES_BODY = """
const
  CheckedProfiles = [epr_Minimum, epr_BasicWL, epr_Basic, epr_EN16931];

function ProfileName(AProfile: TLandrixEInvoiceProfile): string;
begin
  case AProfile of
    epr_Minimum: Result := 'MINIMUM';
    epr_BasicWL: Result := 'BASIC WL';
    epr_Basic: Result := 'BASIC';
    epr_EN16931: Result := 'EN16931';
  else
    Result := 'EXTENDED';
  end;
end;

{ ordinal comparison; the table is sorted by code point }
function ComparePath(const A: TLandrixEInvoiceString; const B: string): Integer;
var
  I, N: Integer;
begin
  N := Length(A);
  if Length(B) < N then
    N := Length(B);
  for I := 1 to N do
    if Ord(A[I]) <> Ord(B[I]) then
    begin
      Result := Ord(A[I]) - Ord(B[I]);
      Exit;
    end;
  Result := Length(A) - Length(B);
end;

function FindPath(const APath: TLandrixEInvoiceString): Integer;
var
  Lo, Hi, Mid, C: Integer;
begin
  Lo := Low(Paths);
  Hi := High(Paths);
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    C := ComparePath(APath, Paths[Mid].Path);
    if C = 0 then
    begin
      Result := Mid;
      Exit;
    end;
    if C < 0 then
      Hi := Mid - 1
    else
      Lo := Mid + 1;
  end;
  Result := -1;
end;

function LandrixEInvoiceCIIMinProfile(const APath: TLandrixEInvoiceString): TLandrixEInvoiceProfile;
var
  I: Integer;
begin
  I := FindPath(APath);
  if I < 0 then
    Result := epr_None
  else
    Result := Paths[I].MinProfile;
end;

function LandrixEInvoiceCIIAllowed(const APath: TLandrixEInvoiceString;
  AProfile: TLandrixEInvoiceProfile): Boolean;
var
  MinProfile: TLandrixEInvoiceProfile;
begin
  if not (AProfile in CheckedProfiles) then
  begin
    Result := True;
    Exit;
  end;
  MinProfile := LandrixEInvoiceCIIMinProfile(APath);
  Result := (MinProfile <> epr_None) and (MinProfile <= AProfile);
end;

function LandrixEInvoiceCIIRequired(const APath: TLandrixEInvoiceString;
  AProfile: TLandrixEInvoiceProfile): Boolean;
var
  I: Integer;
begin
  I := FindPath(APath);
  Result := (I >= 0) and (AProfile in Paths[I].Required);
end;

function LandrixEInvoiceCIIRequiredBelowParent(const APath: TLandrixEInvoiceString;
  AProfile: TLandrixEInvoiceProfile): Boolean;
var
  I: Integer;
begin
  I := FindPath(APath);
  Result := (I >= 0) and (AProfile in Paths[I].RequiredBelowParent);
end;

{ --- pruning ------------------------------------------------------------- }

type
  TCIIPruner = class(TObject)
  private
    FProfile: TLandrixEInvoiceProfile;
    FRemove: Boolean;
    FPaths: array of TLandrixEInvoiceString;
    FCounts: array of Integer;
    FTotal: Integer;
    function Keep(const APath: TLandrixEInvoiceString; ACount: Integer): Boolean;
"""


def gen_profiles(m, data):
    order = data["profiles"]
    if [PROFILE_ENUM.get(p) for p in order] != list(PROFILE_ENUM.values()):
        fail("cii-profiles.json: unexpected profile list %s" % order)
    rows = data["paths"]
    if [r[0] for r in rows] != sorted(r[0] for r in rows):
        fail("cii-profiles.json: paths not sorted")
    L = []
    w = L.append
    w(PROFILES_HEAD.rstrip("\n"))
    w("const")
    w("  Paths: array[0..%d] of TPathEntry = (" % (len(rows) - 1))
    for i, (path, low, req, here) in enumerate(rows):
        if len(path) > 250 or "'" in path:
            fail("path not usable as literal: %s" % path)
        w("    (Path: '%s';" % path)
        w("     MinProfile: %s; Required: [%s];" % (PROFILE_ENUM[low], ", ".join(PROFILE_ENUM[p] for p in req)))
        w("     RequiredBelowParent: [%s])%s" % (
            ", ".join(PROFILE_ENUM[p] for p in here), "," if i < len(rows) - 1 else ""))
    w("  );")
    w(PROFILES_BODY.rstrip("\n"))
    for n in m.classes():
        w("    procedure Prune%s(AObject: %s; const APath: TLandrixEInvoiceString);" % (
            m.pascal[n][len(PREFIX):], m.pascal[n]))
    w("""  end;

function TCIIPruner.Keep(const APath: TLandrixEInvoiceString; ACount: Integer): Boolean;
var
  I: Integer;
begin
  Result := LandrixEInvoiceCIIAllowed(APath, FProfile);
  if Result then
    Exit;
  Inc(FTotal, ACount);
  for I := 0 to Integer(Length(FPaths)) - 1 do
    if FPaths[I] = APath then
    begin
      Inc(FCounts[I], ACount);
      Exit;
    end;
  I := Integer(Length(FPaths));
  SetLength(FPaths, I + 1);
  SetLength(FCounts, I + 1);
  FPaths[I] := APath;
  FCounts[I] := ACount;
end;
""")
    single = set()
    with_fields = set()
    for n in m.classes():
        for c in m.types[n]["children"]:
            if m.child_kind(c) == "record":
                if c["max"] == 1:
                    single.add(c["type"])
                if m.record_fields(c["type"]):
                    with_fields.add(c["type"])
    for n in m.records():
        if n not in single:
            continue
        p = m.pascal[n]
        short = p[len("TLandrix"):]
        w("function %sIsEmpty(const R: %s): Boolean;" % (short, p))
        w("begin")
        # as in the model: blank text is absent, attributes keep the value
        cond = ["LandrixEInvoiceIsBlank(R.Value)"] + ["(R.%s = '')" % f for f, _, _ in m.record_fields(n)]
        w("  Result := " + " and ".join(cond) + ";")
        w("end;")
        w("")
        w("procedure %sClear(var R: %s);" % (short, p))
        w("begin")
        w("  R.Value := '';")
        for f, _, _ in m.record_fields(n):
            w("  R.%s := '';" % f)
        w("end;")
        w("")
    for n in m.records():
        if n not in with_fields:
            continue
        p = m.pascal[n]
        fields = m.record_fields(n)
        w("{ attributes of a kept %s value; True if one was removed }" % p)
        w("function Prune%sFields(APruner: TCIIPruner; var R: %s;" % (p[len(PREFIX):], p))
        w("  const APath: TLandrixEInvoiceString): Boolean;")
        w("begin")
        w("  Result := False;")
        inner = ""
        if m.kind[n] == "wrapper":
            inner = "/%s:%s" % (m.wrapped[n][0]["ns"], m.wrapped[n][0]["name"])
        for f, a, _ in fields:
            w("  if (R.%s <> '') and not APruner.Keep(APath + '%s/@%s', 1) and APruner.FRemove then" % (f, inner, a))
            w("  begin")
            w("    R.%s := '';" % f)
            w("    Result := True;")
            w("  end;")
        w("end;")
        w("")
    for n in m.classes():
        p = m.pascal[n]
        children = m.types[n]["children"]
        w("procedure TCIIPruner.Prune%s(AObject: %s; const APath: TLandrixEInvoiceString);" % (p[len(PREFIX):], p))
        loops = [c for c in children if c["max"] != 1 and (
            m.child_kind(c) == "class" or (m.child_kind(c) == "record" and c["type"] in with_fields))]
        if loops:
            w("var")
            w("  I: TLandrixEInvoiceListIndex;")
            for c in loops:
                if m.child_kind(c) == "record":
                    w("  R%s: %s;" % (c["pname"], m.pascal[c["type"]]))
        w("begin")
        for c in children:
            k = m.child_kind(c)
            pn = c["pname"]
            cpath = "APath + '/%s'" % m.qname(c)
            if k == "string" and c["max"] != 1:
                w("  if (AObject.%s.Count > 0) and not Keep(%s, Integer(AObject.%s.Count)) and FRemove then" % (pn, cpath, pn))
                w("    AObject.%s.Clear;" % pn)
            elif k == "string":
                w("  if not LandrixEInvoiceIsBlank(AObject.%s) and not Keep(%s, 1) and FRemove then" % (pn, cpath))
                w("    AObject.%s := '';" % pn)
            elif k == "record" and c["max"] == 1:
                short = m.pascal[c["type"]][len(PREFIX):]
                rshort = m.pascal[c["type"]][len("TLandrix"):]
                w("  if not %sIsEmpty(AObject.%s) then" % (rshort, pn))
                if c["type"] in with_fields:
                    w("    if Keep(%s, 1) then" % cpath)
                    w("      Prune%sFields(Self, AObject.%s, %s)" % (short, pn, cpath))
                    w("    else if FRemove then")
                    w("      %sClear(AObject.%s);" % (rshort, pn))
                else:
                    w("    if not Keep(%s, 1) and FRemove then" % cpath)
                    w("      %sClear(AObject.%s);" % (rshort, pn))
            elif k == "record" and c["type"] not in with_fields:
                w("  if (AObject.%s.Count > 0) and not Keep(%s, Integer(AObject.%s.Count)) and FRemove then" % (pn, cpath, pn))
                w("    AObject.%s.Clear;" % pn)
            elif k == "record":
                short = m.pascal[c["type"]][len(PREFIX):]
                w("  if AObject.%s.Count > 0 then" % pn)
                w("    if Keep(%s, Integer(AObject.%s.Count)) then" % (cpath, pn))
                w("      for I := 0 to AObject.%s.Count - 1 do" % pn)
                w("      begin")
                w("        R%s := AObject.%s[I];" % (pn, pn))
                w("        if Prune%sFields(Self, R%s, %s) then" % (short, pn, cpath))
                w("          AObject.%s[I] := R%s;" % (pn, pn))
                w("      end")
                w("    else if FRemove then")
                w("      AObject.%s.Clear;" % pn)
            elif c["max"] == 1:
                short = m.pascal[c["type"]][len(PREFIX):]
                w("  if not AObject.%s.IsEmpty then" % pn)
                w("    if Keep(%s, 1) then" % cpath)
                w("      Prune%s(AObject.%s, %s)" % (short, pn, cpath))
                w("    else if FRemove then")
                w("      AObject.%s.Clear;" % pn)
            else:
                short = m.pascal[c["type"]][len(PREFIX):]
                w("  if AObject.%s.Count > 0 then" % pn)
                w("    if Keep(%s, Integer(AObject.%s.Count)) then" % (cpath, pn))
                w("      for I := 0 to AObject.%s.Count - 1 do" % pn)
                w("        Prune%s(AObject.%s[I], %s)" % (short, pn, cpath))
                w("    else if FRemove then")
                w("      AObject.%s.Clear;" % pn)
        w("end;")
        w("")
    root = m.roots[0]
    path = "/%s:%s" % (root["ns"], root["name"])
    w("""{ Runs the pruner over AInvoice; ARemove = False only reports.
  DE: Laesst den Pruner ueber AInvoice laufen; ARemove = False meldet nur. }
function RunPruner(AInvoice: TLandrixCIIInvoice; AProfile: TLandrixEInvoiceProfile;
  ADiagnostics: TLandrixEInvoiceDiagnostics; ARemove: Boolean): Integer;
var
  Pruner: TCIIPruner;
  I: Integer;
  Suffix: string;
  Item: TLandrixEInvoiceDiagnostic;
begin
  Result := 0;
  if not (AProfile in CheckedProfiles) then
    Exit;
  if ARemove then
    Suffix := ' occurrence(s) left out: not in Factur-X profile '
  else
    Suffix := ' occurrence(s) not in Factur-X profile ';
  Pruner := TCIIPruner.Create;
  try
    Pruner.FProfile := AProfile;
    Pruner.FRemove := ARemove;
    Pruner.PruneInvoice(AInvoice, '%s');
    if ADiagnostics <> nil then
      for I := 0 to Integer(Length(Pruner.FPaths)) - 1 do
      begin
        Item := ADiagnostics.AddDiagnostic(edk_NotAllowed, Pruner.FPaths[I], 0, 0, 0,
          TLandrixEInvoiceString(IntToStr(Pruner.FCounts[I]) + Suffix + ProfileName(AProfile)));
        if ARemove then
          Item.Severity := eds_Warning
        else
          Item.Severity := eds_Error;
      end;
    Result := Pruner.FTotal;
  finally
    Pruner.Free;
  end;
end;

function LandrixEInvoicePruneCII(AInvoice: TLandrixCIIInvoice; AProfile: TLandrixEInvoiceProfile;
  ADiagnostics: TLandrixEInvoiceDiagnostics): Integer;
begin
  Result := RunPruner(AInvoice, AProfile, ADiagnostics, True);
end;

function LandrixEInvoiceCheckCIIProfile(AInvoice: TLandrixCIIInvoice; AProfile: TLandrixEInvoiceProfile;
  ADiagnostics: TLandrixEInvoiceDiagnostics): Integer;
begin
  Result := RunPruner(AInvoice, AProfile, ADiagnostics, False);
end;

end.""" % path)
    return L


# --------------------------------------------------------------------------
# code rule unit (CII only)
# --------------------------------------------------------------------------

# condition of cii-codes.json -> Pascal enum member; for the conditions on an
# ancestor element the slot of the checker and the child that fills it
CODE_CONDITION_ENUM = {
    "Allowance": "cc_Allowance", "Charge": "cc_Charge", "Document130": "cc_Document130",
    "Document50": "cc_Document50", "Document916": "cc_Document916", "NoListID": "cc_NoListID",
    "ListID5153": "cc_ListID5153", "InvoiceCurrency": "cc_InvoiceCurrency", "TaxCurrency": "cc_TaxCurrency",
    "NotInvoiceCurrency": "cc_NotInvoiceCurrency",
}
CODE_SLOTS = {
    "Allowance": ("FIndicator", "ChargeIndicator", "udt:Indicator"),
    "Charge": ("FIndicator", "ChargeIndicator", "udt:Indicator"),
    "Document130": ("FDocumentType", "TypeCode", None),
    "Document50": ("FDocumentType", "TypeCode", None),
    "Document916": ("FDocumentType", "TypeCode", None),
}

CODES_HEAD = """{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ GENERATED by tools/syntaxmodel/gen-syntaxmodel.py from
  tools/syntaxmodel/cii-codes.json (extracted from the Factur-X 1.10.0
  schematron and code data base of the five profiles by
  tools/syntaxmodel/extract-xsd.py; Apache-2.0, see THIRD-PARTY-NOTICES.md)
  and tools/syntaxmodel/cii.json - do not edit; change the generator and
  run it again.
  DE: ERZEUGT von tools/syntaxmodel/gen-syntaxmodel.py aus
  tools/syntaxmodel/cii-codes.json (von tools/syntaxmodel/extract-xsd.py
  aus dem Schematron und der Code-Datenbank von Factur-X 1.10.0 der fuenf
  Profile gewonnen; Apache-2.0, siehe THIRD-PARTY-NOTICES.md) und
  tools/syntaxmodel/cii.json - nicht von Hand aendern; den Generator
  aendern und erneut ausfuehren.

  The code checks of the Factur-X schematron (FX-SCH-A-..., %(rules)d
  asserts of the profiles MINIMUM to EXTENDED, each identifier belongs to
  one profile) on a CII syntax model as the writer writes it: an element
  value is checked when it is not blank, an attribute when it is not empty,
  both unchanged and case sensitive against the code list of the profile.
  The conditions of the schematron context (allowance or charge, document
  type code 130, 50 or 916, @listID, the VAT total in the invoice or VAT
  accounting currency) are evaluated as there, and as there a VAT total in
  a currency that is both is judged by the invoice currency rule only (the
  first matching rule of a pattern fires). BR-FXEXT-27 (EXTENDED) takes
  the code list of a product characteristic's type code from its @listID
  (FACTUR-X, UNTDID 6313, 6063, 7143 or 7405; without it FACTUR-X or 6313)
  and judges the value as normalize-space() gives it: no inner white space,
  an empty value fails. The cardinality asserts are in
  LandrixEInvoiceCIICardinalityRules.

  DE: Die Codepruefungen des Factur-X-Schematrons (FX-SCH-A-..., %(rules)d
  Asserts der Profile MINIMUM bis EXTENDED, jede Kennung gehoert zu einem
  Profil) auf einem CII-Syntaxmodell, wie der Writer es schreibt: ein
  Elementwert wird geprueft, wenn er nicht leer ist, ein Attribut, wenn es
  nicht leer ist, beide unveraendert und mit Unterscheidung von Gross- und
  Kleinschreibung gegen die Codeliste des Profils. Die Bedingungen des
  Schematron-Kontexts (Nachlass oder Zuschlag, Dokumentart 130, 50 oder
  916, @listID, der Steuerbetrag in Rechnungs- oder Steuerwaehrung) werden
  wie dort ausgewertet, und wie dort zaehlt fuer einen Steuerbetrag in einer
  Waehrung, die beides ist, nur die Regel der Rechnungswaehrung (es feuert
  die erste passende Regel eines Patterns). BR-FXEXT-27 (EXTENDED) nimmt
  die Codeliste des Typcodes eines Produktmerkmals aus seinem @listID
  (FACTUR-X, UNTDID 6313, 6063, 7143 oder 7405; ohne ihn FACTUR-X oder
  6313) und beurteilt den Wert, wie normalize-space() ihn liefert: kein
  innerer Leerraum, ein leerer Wert scheitert. Die Kardinalitaets-Asserts
  stehen in LandrixEInvoiceCIICardinalityRules. }

{ API: internal. May change in any release; use the facade LandrixEInvoice
  or the stable units instead.
  DE: API: intern. Kann sich in jeder Version aendern; stattdessen die
  Fassade LandrixEInvoice oder die stabilen Units verwenden. }

unit LandrixEInvoiceCIICodeRules;

{$I LandrixEInvoice.inc}

interface

uses
  LandrixEInvoiceTypes,
  LandrixEInvoiceDiagnostics,
  LandrixEInvoiceCII;

{ Checks the codes of AInvoice against the code asserts of the Factur-X
  profile AProfile and adds one edk_RuleViolation (severity eds_Error,
  RuleID the assert identifier, path the CII path of the value) per
  violation to ADiagnostics (nil: discarded). Returns the number of
  violations; 0 for a profile outside MINIMUM .. EXTENDED.
  DE: Prueft die Codes von AInvoice gegen die Code-Asserts des
  Factur-X-Profils AProfile und fuegt je Verstoss ein edk_RuleViolation
  (Schwere eds_Error, RuleID die Kennung des Asserts, Pfad der CII-Pfad des
  Werts) an ADiagnostics an (nil: verworfen). Liefert die Anzahl der
  Verstoesse; 0 fuer ein Profil ausserhalb von MINIMUM .. EXTENDED. }
function LandrixEInvoiceCheckCIICodes(AInvoice: TLandrixCIIInvoice; AProfile: TLandrixEInvoiceProfile;
  ADiagnostics: TLandrixEInvoiceDiagnostics): Integer;

{ Checks the one code assert ARuleID (e.g. 'FX-SCH-A-000555' or
  'BR-FXEXT-27'). True if it holds or belongs to another profile than
  AProfile; otherwise False and its violations in ADiagnostics (nil:
  discarded). An unknown identifier raises ELandrixEInvoiceError.
  DE: Prueft den einen Code-Assert ARuleID (z. B. 'FX-SCH-A-000555' oder
  'BR-FXEXT-27'). True, wenn er erfuellt ist oder zu einem anderen Profil
  als AProfile gehoert; sonst False und seine Verstoesse in ADiagnostics
  (nil: verworfen). Eine unbekannte Kennung loest ELandrixEInvoiceError
  aus. }
function LandrixEInvoiceCheckCIICodeRule(AInvoice: TLandrixCIIInvoice; AProfile: TLandrixEInvoiceProfile;
  const ARuleID: TLandrixEInvoiceString; ADiagnostics: TLandrixEInvoiceDiagnostics): Boolean;

implementation

uses
  LandrixEInvoiceLexical;

type
  TCodeCondition = (%(conditions)s);
  TCodeConditions = set of TCodeCondition;

  TCodeRule = record
    ID: string;
    Profile: TLandrixEInvoiceProfile;
    Conditions: TCodeConditions;
    List: Integer;
  end;

  { the rules of one value path: Rules[First..Last] }
  TCodeKey = record
    Key: string;
    First: Integer;
    Last: Integer;
  end;

  { one code list: Codes[First..First + Count - 1], sorted by code point }
  TCodeList = record
    First: Integer;
    Count: Integer;
  end;

  { a rule that takes the code list from @listID (BR-FXEXT-27): the code
    must be in the list of one of Choices[First..Last] whose ListID is the
    attribute ('': no attribute) }
  TListIDRule = record
    ID: string;
    Profiles: set of TLandrixEInvoiceProfile;
    Key: string;
    First: Integer;
    Last: Integer;
  end;

  TListIDChoice = record
    ListID: string;
    List: Integer;
  end;

"""

CODES_BODY = """
function ProfileName(AProfile: TLandrixEInvoiceProfile): string;
begin
  case AProfile of
    epr_Minimum: Result := 'MINIMUM';
    epr_BasicWL: Result := 'BASIC WL';
    epr_Basic: Result := 'BASIC';
    epr_EN16931: Result := 'EN16931';
  else
    Result := 'EXTENDED';
  end;
end;

{ ordinal comparison; the tables are sorted by code point }
function CompareCode(const A: TLandrixEInvoiceString; const B: string): Integer;
var
  I, N: Integer;
begin
  N := Length(A);
  if Length(B) < N then
    N := Length(B);
  for I := 1 to N do
    if Ord(A[I]) <> Ord(B[I]) then
    begin
      Result := Ord(A[I]) - Ord(B[I]);
      Exit;
    end;
  Result := Length(A) - Length(B);
end;

function FindKey(const AKey: TLandrixEInvoiceString): Integer;
var
  Lo, Hi, Mid, C: Integer;
begin
  Lo := Low(Keys);
  Hi := High(Keys);
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    C := CompareCode(AKey, Keys[Mid].Key);
    if C = 0 then
    begin
      Result := Mid;
      Exit;
    end;
    if C < 0 then
      Hi := Mid - 1
    else
      Lo := Mid + 1;
  end;
  Result := -1;
end;

function Listed(AList: Integer; const AValue: TLandrixEInvoiceString): Boolean;
var
  Lo, Hi, Mid, C: Integer;
begin
  Lo := Lists[AList].First;
  Hi := Lo + Lists[AList].Count - 1;
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    C := CompareCode(AValue, Codes[Mid]);
    if C = 0 then
    begin
      Result := True;
      Exit;
    end;
    if C < 0 then
      Hi := Mid - 1
    else
      Lo := Mid + 1;
  end;
  Result := False;
end;

{ white space inside a value normalize-space() has trimmed (blank, tab, CR,
  LF) }
function HasXmlSpace(const S: TLandrixEInvoiceString): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 1 to Length(S) do
    if (S[I] = ' ') or (S[I] = #9) or (S[I] = #10) or (S[I] = #13) then
      Exit;
  Result := False;
end;

type
  TCIICodeChecker = class(TObject)
  private
    FProfile: TLandrixEInvoiceProfile;
    FRuleID: TLandrixEInvoiceString;
    FDiagnostics: TLandrixEInvoiceDiagnostics;
    FCount: Integer;
    { the conditions of the schematron context: the charge indicator of the
      enclosing allowance or charge, the type code of the enclosing
      referenced document, the invoice and VAT accounting currency }
    FIndicator: TLandrixEInvoiceString;
    FDocumentType: TLandrixEInvoiceString;
    FInvoiceCurrency: TLandrixEInvoiceString;
    FTaxCurrency: TLandrixEInvoiceString;
    function Holds(AConditions: TCodeConditions; const AValue, AListID: TLandrixEInvoiceString): Boolean;
    procedure Value(const AKey, AValue, AListID: TLandrixEInvoiceString);
    procedure ListIDValue(const AKey, AValue, AListID: TLandrixEInvoiceString);
"""

CODES_TAIL = """
function RunChecker(AInvoice: TLandrixCIIInvoice; AProfile: TLandrixEInvoiceProfile;
  const ARuleID: TLandrixEInvoiceString; ADiagnostics: TLandrixEInvoiceDiagnostics): Integer;
var
  Checker: TCIICodeChecker;
begin
  Result := 0;
  if not (AProfile in [epr_Minimum, epr_BasicWL, epr_Basic, epr_EN16931, epr_Extended]) then
    Exit;
  Checker := TCIICodeChecker.Create;
  try
    Checker.FProfile := AProfile;
    Checker.FRuleID := ARuleID;
    Checker.FDiagnostics := ADiagnostics;
    Checker.FInvoiceCurrency := AInvoice.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.InvoiceCurrencyCode;
    Checker.FTaxCurrency := AInvoice.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.TaxCurrencyCode;
    Checker.CheckInvoice(AInvoice, '%(root)s');
    Result := Checker.FCount;
  finally
    Checker.Free;
  end;
end;

function LandrixEInvoiceCheckCIICodes(AInvoice: TLandrixCIIInvoice; AProfile: TLandrixEInvoiceProfile;
  ADiagnostics: TLandrixEInvoiceDiagnostics): Integer;
begin
  Result := RunChecker(AInvoice, AProfile, '', ADiagnostics);
end;

function LandrixEInvoiceCheckCIICodeRule(AInvoice: TLandrixCIIInvoice; AProfile: TLandrixEInvoiceProfile;
  const ARuleID: TLandrixEInvoiceString; ADiagnostics: TLandrixEInvoiceDiagnostics): Boolean;
var
  I: Integer;
begin
  I := Low(Rules);
  while (I <= High(Rules)) and (TLandrixEInvoiceString(Rules[I].ID) <> ARuleID) do
    Inc(I);
  if I > High(Rules) then
  begin
    I := Low(ListIDRules);
    while (I <= High(ListIDRules)) and (TLandrixEInvoiceString(ListIDRules[I].ID) <> ARuleID) do
      Inc(I);
    if I > High(ListIDRules) then
      raise ELandrixEInvoiceError.Create('LandrixEInvoiceCheckCIICodeRule: unknown rule ' + string(ARuleID));
  end;
  Result := RunChecker(AInvoice, AProfile, ARuleID, ADiagnostics) = 0;
end;

end."""


def pascal_literal(text):
    if any(ord(c) > 126 or ord(c) < 32 for c in text) or len(text) > 250:
        fail("not usable as literal: %r" % text)
    return "'" + text.replace("'", "''") + "'"


def gen_code_rules(m, data):
    order = data["profiles"]
    if [PROFILE_ENUM.get(p) for p in order] != list(PROFILE_ENUM.values()):
        fail("cii-codes.json: unexpected profile list %s" % order)
    rules = data["rules"]
    lists = data["lists"]
    listid_rules = data.get("listid_rules", [])
    keys = []
    for i, r in enumerate(rules):
        if not keys or keys[-1][0] != r[2]:
            keys.append([r[2], i, i])
        else:
            keys[-1][2] = i
    if [k[0] for k in keys] != sorted(set(k[0] for k in keys)):
        fail("cii-codes.json: rules not grouped and sorted by key")
    for codes in lists:
        if codes != sorted(set(codes)):
            fail("cii-codes.json: list not sorted")
    rule_keys = set(k[0] for k in keys)
    listid_keys = set()
    for rid, profiles, key, choices in listid_rules:
        if any(pr not in PROFILE_ENUM for pr in profiles) or not choices:
            fail("cii-codes.json: %s: unexpected profiles or choices" % rid)
        if any(li < 0 or li >= len(lists) for _, li in choices):
            fail("cii-codes.json: %s: unknown list" % rid)
        listid_keys.add(key)

    # every path of every class (the model has no recursion; guarded anyway)
    root = m.roots[0]
    root_path = "/%s:%s" % (root["ns"], root["name"])
    class_paths = {}
    path_type = {}

    def walk(t, path, stack):
        class_paths.setdefault(t, set()).add(path)
        path_type[path] = t
        for c in m.types[t]["children"]:
            if m.child_kind(c) == "class" and c["type"] not in stack:
                walk(c["type"], path + "/" + m.qname(c), stack + [c["type"]])

    walk(root["type"], root_path, [root["type"]])

    def inner(c):
        ct = c["type"]
        if not ct.startswith("xs:") and m.kind[ct] == "wrapper":
            w0 = m.wrapped[ct][0]
            return "/%s:%s" % (w0["ns"], w0["name"])
        return ""

    def leaf_keys(n, c):
        """[(suffix, field or None)] of the values of child c of class n"""
        k = m.child_kind(c)
        base = "/" + m.qname(c) + inner(c)
        out = [(base, None)]
        if k == "record":
            out += [(base + "/@" + a, f) for f, a, _ in m.record_fields(c["type"])]
        return out

    def wanted(n, suffix):
        return any(p + suffix in rule_keys or p + suffix in listid_keys for p in class_paths.get(n, ()))

    def wanted_listid(n, suffix):
        return any(p + suffix in listid_keys for p in class_paths.get(n, ()))

    # slots: the classes of the elements that carry an ancestor condition
    slot_classes = {}
    for r in rules:
        for cond, epath in r[3]:
            if cond not in CODE_CONDITION_ENUM:
                fail("cii-codes.json: unknown condition %s" % cond)
            if cond in CODE_SLOTS:
                t = path_type.get(epath)
                if t is None:
                    fail("cii-codes.json: %s is no class path" % epath)
                field, child, inner_name = CODE_SLOTS[cond]
                cs = [c for c in m.types[t]["children"] if c["name"] == child]
                if len(cs) != 1 or m.child_kind(cs[0]) != "string" or cs[0]["max"] != 1 or \
                        (inner(cs[0]) != ("/" + inner_name if inner_name else "")):
                    fail("cii-codes.json: %s has no single text child %s" % (epath, child))
                slot_classes.setdefault(t, {})[field] = cs[0]["pname"]

    # classes with a checked value in their subtree
    needed = set()
    changed = True
    while changed:
        changed = False
        for n in m.classes():
            if n in needed:
                continue
            for c in m.types[n]["children"]:
                k = m.child_kind(c)
                if (k == "class" and c["type"] in needed) or \
                        (k != "class" and any(wanted(n, s) for s, _ in leaf_keys(n, c))):
                    needed.add(n)
                    changed = True
                    break
    if root["type"] not in needed:
        fail("cii-codes.json: no rule reaches a value of the model")
    generated = set()

    L = []
    w = L.append
    names = sorted(CODE_CONDITION_ENUM.values())
    enum_lines = [""]
    for i, name in enumerate(names):
        item = name + (", " if i < len(names) - 1 else "")
        if len(enum_lines[-1]) + len(item) > 90:
            enum_lines[-1] = enum_lines[-1].rstrip()
            enum_lines.append("")
        enum_lines[-1] += item
    w((CODES_HEAD % {"rules": len(rules), "conditions": "\n    ".join(enum_lines)}).rstrip("\n"))
    w("const")
    w("  Rules: array[0..%d] of TCodeRule = (" % (len(rules) - 1))
    for i, (profile, rid, key, conds, li) in enumerate(rules):
        cs = sorted(set(CODE_CONDITION_ENUM[c] for c, _ in conds))
        w("    (ID: %s; Profile: %s; Conditions: [%s]; List: %d)%s" % (
            pascal_literal(rid), PROFILE_ENUM[profile], ", ".join(cs), li, "," if i < len(rules) - 1 else ""))
    w("  );")
    w("")
    w("  Keys: array[0..%d] of TCodeKey = (" % (len(keys) - 1))
    for i, (key, first, last) in enumerate(keys):
        w("    (Key: %s;" % pascal_literal(key))
        w("     First: %d; Last: %d)%s" % (first, last, "," if i < len(keys) - 1 else ""))
    w("  );")
    w("")
    w("  Lists: array[0..%d] of TCodeList = (" % (len(lists) - 1))
    first = 0
    for i, codes in enumerate(lists):
        w("    (First: %d; Count: %d)%s" % (first, len(codes), "," if i < len(lists) - 1 else ""))
        first += len(codes)
    w("  );")
    w("")
    choices = []
    w("  ListIDRules: array[0..%d] of TListIDRule = (" % (len(listid_rules) - 1))
    for i, (rid, profiles, key, cs) in enumerate(listid_rules):
        w("    (ID: %s; Profiles: [%s];" % (pascal_literal(rid), ", ".join(PROFILE_ENUM[pr] for pr in profiles)))
        w("     Key: %s;" % pascal_literal(key))
        w("     First: %d; Last: %d)%s" % (len(choices), len(choices) + len(cs) - 1,
                                         "," if i < len(listid_rules) - 1 else ""))
        choices += cs
    w("  );")
    w("")
    w("  Choices: array[0..%d] of TListIDChoice = (" % (len(choices) - 1))
    for i, (listid, li) in enumerate(choices):
        w("    (ListID: %s; List: %d)%s" % (pascal_literal(listid), li, "," if i < len(choices) - 1 else ""))
    w("  );")
    w("")
    w("  Codes: array[0..%d] of string = (" % (first - 1))
    flat = [c for codes in lists for c in codes]
    line = "   "
    for i, c in enumerate(flat):
        item = " " + pascal_literal(c) + ("," if i < len(flat) - 1 else "")
        if len(line) + len(item) > 110:
            w(line)
            line = "   "
        line += item
    w(line)
    w("  );")
    w(CODES_BODY.rstrip("\n"))
    for n in m.classes():
        if n in needed:
            w("    procedure Check%s(AObject: %s; const APath: TLandrixEInvoiceString);" % (
                m.pascal[n][len(PREFIX):], m.pascal[n]))
    w("""  end;

function TCIICodeChecker.Holds(AConditions: TCodeConditions; const AValue, AListID: TLandrixEInvoiceString): Boolean;
begin
  Result := False;
  if ((cc_Allowance in AConditions) and (FIndicator <> 'false')) or
     ((cc_Charge in AConditions) and (FIndicator <> 'true')) or
     ((cc_Document130 in AConditions) and (FDocumentType <> '130')) or
     ((cc_Document50 in AConditions) and (FDocumentType <> '50')) or
     ((cc_Document916 in AConditions) and (FDocumentType <> '916')) or
     ((cc_NoListID in AConditions) and (AListID <> '')) or
     ((cc_ListID5153 in AConditions) and (AListID <> '5153')) or
     ((cc_InvoiceCurrency in AConditions) and (LandrixEInvoiceIsBlank(FInvoiceCurrency) or
       (AValue <> FInvoiceCurrency))) or
     ((cc_TaxCurrency in AConditions) and (LandrixEInvoiceIsBlank(FTaxCurrency) or (AValue <> FTaxCurrency))) or
     ((cc_NotInvoiceCurrency in AConditions) and not LandrixEInvoiceIsBlank(FInvoiceCurrency) and
       (AValue = FInvoiceCurrency)) then
    Exit;
  Result := True;
end;

procedure TCIICodeChecker.Value(const AKey, AValue, AListID: TLandrixEInvoiceString);
var
  K, I: Integer;
  Item: TLandrixEInvoiceDiagnostic;
begin
  K := FindKey(AKey);
  if K < 0 then
    Exit;
  for I := Keys[K].First to Keys[K].Last do
  begin
    if (Rules[I].Profile <> FProfile) or ((FRuleID <> '') and (TLandrixEInvoiceString(Rules[I].ID) <> FRuleID)) or
       not Holds(Rules[I].Conditions, AValue, AListID) or Listed(Rules[I].List, AValue) then
      Continue;
    Inc(FCount);
    if FDiagnostics <> nil then
    begin
      Item := FDiagnostics.AddDiagnostic(edk_RuleViolation, AKey, 0, 0, 0, '''' + AValue +
        ''' is not in the code list of Factur-X ' + TLandrixEInvoiceString(ProfileName(FProfile)));
      Item.Severity := eds_Error;
      Item.RuleID := TLandrixEInvoiceString(Rules[I].ID);
    end;
  end;
end;

{ BR-FXEXT-27: the value as normalize-space() gives it must have no inner
  white space and be in the list @listID names (without @listID: FACTUR-X
  or UNTDID 6313); an empty value fails
  DE: BR-FXEXT-27: der Wert, wie normalize-space() ihn liefert, darf keinen
  inneren Leerraum haben und muss in der Liste stehen, die @listID nennt
  (ohne @listID: FACTUR-X oder UNTDID 6313); ein leerer Wert scheitert }
procedure TCIICodeChecker.ListIDValue(const AKey, AValue, AListID: TLandrixEInvoiceString);
var
  I, J: Integer;
  Code: TLandrixEInvoiceString;
  Ok: Boolean;
  Item: TLandrixEInvoiceDiagnostic;
  Text: TLandrixEInvoiceString;
begin
  Code := LandrixEInvoiceTrimXml(AValue);
  for I := Low(ListIDRules) to High(ListIDRules) do
  begin
    if (TLandrixEInvoiceString(ListIDRules[I].Key) <> AKey) or not (FProfile in ListIDRules[I].Profiles) or
       ((FRuleID <> '') and (TLandrixEInvoiceString(ListIDRules[I].ID) <> FRuleID)) then
      Continue;
    Ok := False;
    if not HasXmlSpace(Code) then
      for J := ListIDRules[I].First to ListIDRules[I].Last do
        if (TLandrixEInvoiceString(Choices[J].ListID) = AListID) and Listed(Choices[J].List, Code) then
        begin
          Ok := True;
          Break;
        end;
    if Ok then
      Continue;
    Inc(FCount);
    if FDiagnostics <> nil then
    begin
      if HasXmlSpace(Code) then
        Text := '''' + AValue + ''' contains white space'
      else if AListID = '' then
        Text := '''' + AValue + ''' without @listID is neither a FACTUR-X nor an UNTDID 6313 code'
      else
        Text := '''' + AValue + ''' is not a code of the list @listID ''' + AListID + ''' names';
      Item := FDiagnostics.AddDiagnostic(edk_RuleViolation, AKey, 0, 0, 0, Text + ' (Factur-X ' +
        TLandrixEInvoiceString(ProfileName(FProfile)) + ')');
      Item.Severity := eds_Error;
      Item.RuleID := TLandrixEInvoiceString(ListIDRules[I].ID);
    end;
  end;
end;
""")
    for n in m.classes():
        if n not in needed:
            continue
        p = m.pascal[n]
        lines = []
        loop = False
        for c in m.types[n]["children"]:
            k = m.child_kind(c)
            pn = c["pname"]
            if k == "class":
                if c["type"] not in needed:
                    continue
                short = m.pascal[c["type"]][len(PREFIX):]
                cpath = "APath + '/%s'" % m.qname(c)
                if c["max"] == 1:
                    lines.append("  if not AObject.%s.IsEmpty then" % pn)
                    lines.append("    Check%s(AObject.%s, %s);" % (short, pn, cpath))
                else:
                    loop = True
                    lines.append("  for I := 0 to AObject.%s.Count - 1 do" % pn)
                    lines.append("    Check%s(AObject.%s[I], %s);" % (short, pn, cpath))
                continue
            checks = []
            fields = [f for f, _, _ in m.record_fields(c["type"])] if k == "record" else []
            for suffix, field in leaf_keys(n, c):
                if not wanted(n, suffix):
                    continue
                generated.add((n, suffix))
                checks.append((suffix, field))
            if not checks:
                continue
            many = c["max"] != 1
            if many:
                loop = True
                ref = "AObject.%s[I]" % pn
            else:
                ref = "AObject.%s" % pn
            body = []
            for suffix, field in checks:
                key = "APath + %s" % pascal_literal(suffix)
                if field is None and wanted_listid(n, suffix):
                    # the element as the writer writes it: a value or an attribute
                    if k != "record" or "ListID" not in fields:
                        fail("cii-codes.json: %s has no @listID" % suffix)
                    empty = " and ".join(["LandrixEInvoiceIsBlank(%s.Value)" % ref] +
                                         ["(%s.%s = '')" % (ref, f) for f in fields])
                    body.append(("if not (%s) then" % empty,
                                 "ListIDValue(%s, %s.Value, %s.ListID);" % (key, ref, ref)))
                    if not any(p + suffix in rule_keys for p in class_paths.get(n, ())):
                        continue
                if k == "string":
                    body.append(("if not LandrixEInvoiceIsBlank(%s) then" % ref,
                                 "Value(%s, %s, '');" % (key, ref)))
                elif field is None:
                    listid = "%s.ListID" % ref if "ListID" in fields else "''"
                    body.append(("if not LandrixEInvoiceIsBlank(%s.Value) then" % ref,
                                 "Value(%s, %s.Value, %s);" % (key, ref, listid)))
                else:
                    body.append(("if %s.%s <> '' then" % (ref, field),
                                 "Value(%s, %s.%s, '');" % (key, ref, field)))
            indent = "  "
            if many:
                lines.append("  for I := 0 to AObject.%s.Count - 1 do" % pn)
                if len(body) > 1:
                    lines.append("  begin")
                indent = "    "
            for cond, call in body:
                lines.append(indent + cond)
                lines.append(indent + "  " + call)
            if many and len(body) > 1:
                lines.append("  end;")
        slots = slot_classes.get(n, {})
        w("procedure TCIICodeChecker.Check%s(AObject: %s; const APath: TLandrixEInvoiceString);" % (
            p[len(PREFIX):], p))
        decl = []
        if loop:
            decl.append("  I: TLandrixEInvoiceListIndex;")
        for field in sorted(slots):
            decl.append("  Saved%s: TLandrixEInvoiceString;" % field[1:])
        if decl:
            w("var")
            for d in decl:
                w(d)
        w("begin")
        for field in sorted(slots):
            w("  Saved%s := %s;" % (field[1:], field))
            w("  %s := AObject.%s;" % (field, slots[field]))
        for l in lines:
            w(l)
        for field in sorted(slots):
            w("  %s := Saved%s;" % (field, field[1:]))
        w("end;")
        w("")
    # a '//' context (parent/child): no other model path may end with it
    for rid, profiles, key, cs in listid_rules:
        parent, child = key.rsplit("/", 1)
        if path_type.get(parent) is None:
            fail("cii-codes.json: %s: %s is no class path" % (rid, parent))
        last = "/" + parent.rsplit("/", 1)[1]
        for cp, ct in path_type.items():
            if cp != parent and cp.endswith(last) and \
                    any(m.qname(c) == child for c in m.types[ct]["children"]):
                fail("cii-codes.json: %s: %s/%s matches the context too" % (rid, cp, child))
    missing = [k for k in rule_keys | listid_keys if not any(
        p + s == k for (n, s) in generated for p in class_paths.get(n, ()))]
    if missing:
        fail("cii-codes.json: no model value for %s" % ", ".join(sorted(missing)[:5]))
    w(CODES_TAIL % {"root": root_path})
    return L

# --------------------------------------------------------------------------
# cardinality rule unit (CII only)
# --------------------------------------------------------------------------

# context condition of cii-cards.json -> Pascal enum member, and the slot of
# the checker with the child of the element that fills it
CARD_CONDITION_ENUM = {
    "Allowance": "kc_Allowance", "Charge": "kc_Charge", "Document130": "kc_Document130",
    "Document50": "kc_Document50", "Document916": "kc_Document916", "SchemeVA": "kc_SchemeVA",
    "SchemeFC": "kc_SchemeFC",
}
CARD_SLOTS = {
    "Allowance": ("FIndicator", "ChargeIndicator"),
    "Charge": ("FIndicator", "ChargeIndicator"),
    "Document130": ("FDocumentType", "TypeCode"),
    "Document50": ("FDocumentType", "TypeCode"),
    "Document916": ("FDocumentType", "TypeCode"),
    "SchemeVA": ("FScheme", "ID"),
    "SchemeFC": ("FScheme", "ID"),
}
CARD_KIND_ENUM = {"max": "kk_Max", "exact": "kk_Exact", "min": "kk_Min", "attr": "kk_Attribute",
                  "notboth": "kk_NotBoth"}
# predicate on the counted child (the first step of a counted path) -> Pascal
# enum member
CARD_FILTER_ENUM = {
    None: "kf_None", "SchemeVA": "kf_SchemeVA", "SchemeFC": "kf_SchemeFC", "InvoiceCurrency": "kf_InvoiceCurrency",
    "TaxCurrency": "kf_TaxCurrency", "Allowance": "kf_Allowance", "NoTypeCode": "kf_NoTypeCode",
    "Document50": "kf_Document50", "Document130": "kf_Document130", "NormDocument130": "kf_NormDocument130",
    "NormDocument916": "kf_NormDocument916",
}
# the filters on the type code of a referenced document: the code as written
# or with white space collapsed (normalize-space)
CARD_DOCUMENT_FILTERS = {
    "Document50": ("50", False), "Document130": ("130", False),
    "NormDocument130": ("130", True), "NormDocument916": ("916", True),
}
# the rows of the CII-SR asserts of the CEN schematron (EN 16931 CII,
# rule set ers_CEN1316)
CARD_CEN = "CEN"
# schematron flag or XRechnung level (cen_levels of cii-cards.json) -> severity
CARD_SEVERITY = {"fatal": "eds_Error", "error": "eds_Error", "warning": "eds_Warning",
                 "information": "eds_Info"}

CARDS_HEAD = """{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ GENERATED by tools/syntaxmodel/gen-syntaxmodel.py from
  tools/syntaxmodel/cii-cards.json (extracted by
  tools/syntaxmodel/extract-xsd.py from the Factur-X 1.10.0 schematron of
  the five profiles, Apache-2.0, and from the EN 16931 CII schematron
  1.3.16 of CEN/TC 434, EUPL-1.2; see THIRD-PARTY-NOTICES.md) and
  tools/syntaxmodel/cii.json - do not edit; change the generator and run
  it again.
  DE: ERZEUGT von tools/syntaxmodel/gen-syntaxmodel.py aus
  tools/syntaxmodel/cii-cards.json (von tools/syntaxmodel/extract-xsd.py
  aus dem Schematron von Factur-X 1.10.0 der fuenf Profile, Apache-2.0,
  und aus dem EN-16931-CII-Schematron 1.3.16 von CEN/TC 434, EUPL-1.2,
  gewonnen; siehe THIRD-PARTY-NOTICES.md) und tools/syntaxmodel/cii.json
  - nicht von Hand aendern; den Generator aendern und erneut ausfuehren.

  The cardinality checks of the schematron on a CII syntax model as the
  writer writes it. Factur-X (rule set ers_FacturX110, per profile): the
  FX-SCH-A-... asserts (at most, exactly or at least n occurrences of a
  child, a required attribute), BR-FXEXT-13/-14 (at most one gross and one
  net price without type code) and the CII-SR count asserts the profile
  schematron contains. EN 16931 CII (rule set ers_CEN1316, the XRechnung
  CII target): the CII-SR count asserts of the CEN schematron (also of a
  path of two elements, e.g. at most one contact of the seller) and
  CII-SR-465/466 (not both a person name and a department name in the
  contacts of the seller, of the buyer; also in the Factur-X profiles
  whose schematron has them). Severity: Factur-X as the flag of the
  schematron (fatal: eds_Error, warning: eds_Warning); EN 16931 CII as the
  XRechnung configuration sets it (CII-SR-452, -453, -454, -465, -466
  eds_Error, CII-SR-475, -476 eds_Info, the others as flagged). The CII-SR
  asserts that compare values (CII-SR-462, -467, -468, -470) are not
  cardinality checks and not here. An element counts when the writer
  writes it (a text that is not blank, a record with a value or an
  attribute, an object that is not empty, every list entry; a required
  object always), an attribute when it is not empty. %(rules)d of the
  %(all)d asserts can fail on the model; the others always hold (an
  element the model holds once at most, a wrapper's inner element, an
  element its own context condition requires, the only child of an
  optional object). The conditions of the schematron context (allowance or
  charge, document type code 130, 50 or 916, VAT identifier scheme VA or
  FC) and of the counted child (the same, VAT total in the invoice or VAT
  accounting currency, price without type code, document type code as
  written or with white space collapsed) are evaluated as there. A missing
  element or attribute (a lower bound of an assert of severity eds_Error
  on a child) is usually reported by the CII writer already
  (edk_MissingElement): then that entry gets the assert identifier and no
  second entry is added.

  DE: Die Kardinalitaetspruefungen des Schematrons auf einem
  CII-Syntaxmodell, wie der Writer es schreibt. Factur-X (Regelwerk
  ers_FacturX110, je Profil): die Asserts FX-SCH-A-... (hoechstens, genau
  oder mindestens n Vorkommen eines Kindelements, ein Pflichtattribut),
  BR-FXEXT-13/-14 (hoechstens ein Brutto- und ein Nettopreis ohne Typcode)
  und die CII-SR-Zaehlregeln, die das Profil-Schematron enthaelt. EN 16931
  CII (Regelwerk ers_CEN1316, das Ziel XRechnung CII): die
  CII-SR-Zaehlregeln des CEN-Schematrons (auch ueber einen Pfad aus zwei
  Elementen, z. B. hoechstens ein Kontakt des Verkaeufers) und
  CII-SR-465/466 (nicht zugleich ein Personen- und ein Abteilungsname in
  den Kontakten des Verkaeufers, des Kaeufers; auch in den
  Factur-X-Profilen, deren Schematron sie hat). Schwere: Factur-X nach dem
  Kennzeichen des Schematrons (fatal: eds_Error, warning: eds_Warning); EN
  16931 CII so, wie die XRechnung-Konfiguration sie setzt (CII-SR-452,
  -453, -454, -465, -466 eds_Error, CII-SR-475, -476 eds_Info, die
  uebrigen nach Kennzeichen). Die CII-SR-Asserts, die Werte vergleichen
  (CII-SR-462, -467, -468, -470), sind keine Kardinalitaetspruefungen und
  nicht hier. Ein Element zaehlt, wenn der Writer es schreibt (ein Text,
  der nicht leer ist, ein Record mit Wert oder Attribut, ein Objekt, das
  nicht leer ist, jeder Listeneintrag; ein Pflichtobjekt immer), ein
  Attribut, wenn es nicht leer ist. %(rules)d der %(all)d Asserts koennen
  am Modell scheitern; die uebrigen gelten immer (ein Element, das das
  Modell hoechstens einmal haelt, das innere Element eines Wrappers, ein
  Element, das seine eigene Kontextbedingung voraussetzt, das einzige Kind
  eines optionalen Objekts). Die Bedingungen des Schematron-Kontexts
  (Nachlass oder Zuschlag, Dokumentart 130, 50 oder 916,
  Steuernummernschema VA oder FC) und des gezaehlten Kindelements
  (dieselben, Steuerbetrag in Rechnungs- oder Steuerwaehrung, Preis ohne
  Typcode, Dokumentart wie geschrieben oder mit zusammengefasstem
  Leerraum) werden wie dort ausgewertet. Ein fehlendes Element oder
  Attribut (eine Untergrenze eines Asserts der Schwere eds_Error auf einem
  Kindelement) meldet meist schon der CII-Writer (edk_MissingElement):
  dann bekommt dieser Eintrag die Kennung des Asserts, ein zweiter Eintrag
  entfaellt. }

{ API: internal. May change in any release; use the facade LandrixEInvoice
  or the stable units instead.
  DE: API: intern. Kann sich in jeder Version aendern; stattdessen die
  Fassade LandrixEInvoice oder die stabilen Units verwenden. }

unit LandrixEInvoiceCIICardinalityRules;

{$I LandrixEInvoice.inc}

interface

uses
  LandrixEInvoiceTypes,
  LandrixEInvoiceDiagnostics,
  LandrixEInvoiceSpecs,
  LandrixEInvoiceCII;

{ Checks AInvoice against the cardinality asserts of ASpec: Factur-X 1.10
  (ASpec.RuleSet ers_FacturX110) of the profile ASpec.Target.Profile, or
  the CII-SR count asserts of EN 16931 CII (ers_CEN1316). A lower bound of
  an assert of severity eds_Error on a child that fails sets the RuleID of
  the entry the CII writer added for the same element: the entries of
  ADiagnostics from index AWriterStart on that are an edk_MissingElement
  without RuleID are matched per path in document order (the writer
  reports a missing child for every element it writes, the check visits
  them in the same order); without such an entry, and for every other
  violation, it adds an edk_RuleViolation (severity as in the head of the
  unit; RuleID the assert identifier, path the CII path of the element or
  attribute). Pass ADiagnostics.Count as AWriterStart when the writer has
  not run. ADiagnostics nil: only counted. Returns the number of
  violations; 0 for another syntax, rule set or profile.
  DE: Prueft AInvoice gegen die Kardinalitaets-Asserts von ASpec: Factur-X
  1.10 (ASpec.RuleSet ers_FacturX110) des Profils ASpec.Target.Profile
  oder die CII-SR-Zaehlregeln von EN 16931 CII (ers_CEN1316). Eine
  verletzte Untergrenze eines Asserts der Schwere eds_Error auf einem
  Kindelement setzt die RuleID des Eintrags, den der CII-Writer fuer
  dasselbe Element angefuegt hat: die Eintraege von ADiagnostics ab Index
  AWriterStart, die ein edk_MissingElement ohne RuleID sind, werden je
  Pfad in Dokumentreihenfolge zugeordnet (der Writer meldet ein fehlendes
  Kind fuer jedes Element, das er schreibt, die Pruefung besucht sie in
  derselben Reihenfolge); ohne einen solchen Eintrag, und fuer jeden
  anderen Verstoss, fuegt sie ein edk_RuleViolation an (Schwere wie im
  Kopf der Unit; RuleID die Kennung des Asserts, Pfad der CII-Pfad des
  Elements oder Attributs). Ohne Writer-Lauf ADiagnostics.Count als
  AWriterStart uebergeben. ADiagnostics nil: nur gezaehlt. Liefert die
  Anzahl der Verstoesse; 0 fuer eine andere Syntax, ein anderes Regelwerk
  oder Profil. }
function LandrixEInvoiceCheckCIICardinality(AInvoice: TLandrixCIIInvoice; const ASpec: TLandrixEInvoiceSpec;
  ADiagnostics: TLandrixEInvoiceDiagnostics; AWriterStart: TLandrixEInvoiceListIndex): Integer;

{ Checks the one cardinality assert ARuleID (e.g. 'FX-SCH-A-000033' or
  'CII-SR-455'); every violation is a new edk_RuleViolation. True if it
  holds or does not belong to ASpec (an assert the model cannot break
  always holds); otherwise False and its violations in ADiagnostics (nil:
  discarded). An unknown identifier raises ELandrixEInvoiceError.
  DE: Prueft den einen Kardinalitaets-Assert ARuleID (z. B.
  'FX-SCH-A-000033' oder 'CII-SR-455'); jeder Verstoss ist ein neues
  edk_RuleViolation. True, wenn er erfuellt ist oder nicht zu ASpec
  gehoert (ein Assert, den das Modell nicht verletzen kann, ist immer
  erfuellt); sonst False und seine Verstoesse in ADiagnostics (nil:
  verworfen). Eine unbekannte Kennung loest ELandrixEInvoiceError aus. }
function LandrixEInvoiceCheckCIICardinalityRule(AInvoice: TLandrixCIIInvoice; const ASpec: TLandrixEInvoiceSpec;
  const ARuleID: TLandrixEInvoiceString; ADiagnostics: TLandrixEInvoiceDiagnostics): Boolean;

implementation

uses
  SysUtils,
  LandrixEInvoiceLexical;

type
  TCardCondition = (%(conditions)s);
  TCardConditions = set of TCardCondition;
  TCardKind = (kk_Max, kk_Exact, kk_Min, kk_Attribute, kk_NotBoth);
  TCardFilter = (%(filters)s);
  TProfileSet = set of TLandrixEInvoiceProfile;

  { CEN: a CII-SR assert of the EN 16931 CII schematron; Severity: its
    severity in Factur-X (the flag of the schematron), CENSeverity in
    XRechnung CII (the flag, or the level the XRechnung configuration sets
    instead)
    DE: CEN: ein CII-SR-Assert des EN-16931-CII-Schematrons; Severity:
    seine Schwere in Factur-X (das Kennzeichen des Schematrons),
    CENSeverity in XRechnung CII (das Kennzeichen oder die Stufe, die die
    XRechnung-Konfiguration stattdessen setzt) }
  TCardRule = record
    ID: string;
    Profiles: TProfileSet;
    CEN: Boolean;
    Severity: TLandrixEInvoiceDiagnosticSeverity;
    CENSeverity: TLandrixEInvoiceDiagnosticSeverity;
    Conditions: TCardConditions;
    Kind: TCardKind;
    Filter: TCardFilter;
    Limit: Integer;
  end;

  { the rules of one context, child and filter: Rules[First..Last] }
  TCardKey = record
    Key: string;
    First: Integer;
    Last: Integer;
  end;

"""

CARDS_BODY = """
function ProfileName(AProfile: TLandrixEInvoiceProfile): string;
begin
  case AProfile of
    epr_Minimum: Result := 'MINIMUM';
    epr_BasicWL: Result := 'BASIC WL';
    epr_Basic: Result := 'BASIC';
    epr_EN16931: Result := 'EN16931';
  else
    Result := 'EXTENDED';
  end;
end;

function FilterText(AFilter: TCardFilter): string;
begin
  case AFilter of
    kf_SchemeVA: Result := ' with ram:ID/@schemeID ''VA''';
    kf_SchemeFC: Result := ' with ram:ID/@schemeID ''FC''';
    kf_InvoiceCurrency: Result := ' in the invoice currency';
    kf_TaxCurrency: Result := ' in the VAT accounting currency';
    kf_Allowance: Result := ' as allowance';
    kf_NoTypeCode: Result := ' without ram:TypeCode';
    kf_Document50: Result := ' with ram:TypeCode ''50''';
    kf_Document130: Result := ' with ram:TypeCode ''130''';
    kf_NormDocument130: Result := ' with ram:TypeCode ''130'' (white space collapsed)';
    kf_NormDocument916: Result := ' with ram:TypeCode ''916'' (white space collapsed)';
  else
    Result := '';
  end;
end;

{ ordinal comparison; the table is sorted by code point }
function CompareKey(const A: TLandrixEInvoiceString; const B: string): Integer;
var
  I, N: Integer;
begin
  N := Length(A);
  if Length(B) < N then
    N := Length(B);
  for I := 1 to N do
    if Ord(A[I]) <> Ord(B[I]) then
    begin
      Result := Ord(A[I]) - Ord(B[I]);
      Exit;
    end;
  Result := Length(A) - Length(B);
end;

function FindKey(const AKey: TLandrixEInvoiceString): Integer;
var
  Lo, Hi, Mid, C: Integer;
begin
  Lo := Low(Keys);
  Hi := High(Keys);
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    C := CompareKey(AKey, Keys[Mid].Key);
    if C = 0 then
    begin
      Result := Mid;
      Exit;
    end;
    if C < 0 then
      Hi := Mid - 1
    else
      Lo := Mid + 1;
  end;
  Result := -1;
end;

type
  TCIICardChecker = class(TObject)
  private
    FProfile: TLandrixEInvoiceProfile;
    { the CII-SR asserts of EN 16931 CII instead of the Factur-X profile
      DE: die CII-SR-Asserts von EN 16931 CII statt des Factur-X-Profils }
    FCEN: Boolean;
    FRuleID: TLandrixEInvoiceString;
    FDiagnostics: TLandrixEInvoiceDiagnostics;
    FWriterStart: TLandrixEInvoiceListIndex;
    FCount: Integer;
    { the writer's edk_MissingElement entries without RuleID, sorted by path,
      then by index; FNext at the first entry of a path: the next one not
      yet matched }
    FMissing: array of TLandrixEInvoiceListIndex;
    FNext: array of TLandrixEInvoiceListIndex;
    { the conditions of the schematron context: the charge indicator of the
      enclosing allowance or charge, the type code of the enclosing
      referenced document, the identifier scheme of the enclosing tax
      registration; the invoice and VAT accounting currency }
    FIndicator: TLandrixEInvoiceString;
    FDocumentType: TLandrixEInvoiceString;
    FScheme: TLandrixEInvoiceString;
    FInvoiceCurrency: TLandrixEInvoiceString;
    FTaxCurrency: TLandrixEInvoiceString;
    function Holds(AConditions: TCardConditions): Boolean;
    function InCurrency(const ACurrencyID, ACurrency: TLandrixEInvoiceString): Boolean;
    function MissingPath(AIndex: TLandrixEInvoiceListIndex): TLandrixEInvoiceString;
    procedure SortMissing(ALow, AHigh: TLandrixEInvoiceListIndex; var ATemp: array of TLandrixEInvoiceListIndex);
    procedure CollectMissing;
    function TakeMissing(const APath: TLandrixEInvoiceString): TLandrixEInvoiceListIndex;
    procedure Report(ARule: Integer; const APath, AChild: TLandrixEInvoiceString; ACount: TLandrixEInvoiceListIndex;
      var AMissing: TLandrixEInvoiceListIndex);
    procedure Counted(const AContext, AChild, AFilter: TLandrixEInvoiceString; ACount: TLandrixEInvoiceListIndex;
      ATake: Boolean);
"""

CARDS_METHODS = """
function TCIICardChecker.Holds(AConditions: TCardConditions): Boolean;
begin
  Result := False;
  if ((kc_Allowance in AConditions) and (FIndicator <> 'false')) or
     ((kc_Charge in AConditions) and (FIndicator <> 'true')) or
     ((kc_Document130 in AConditions) and (FDocumentType <> '130')) or
     ((kc_Document50 in AConditions) and (FDocumentType <> '50')) or
     ((kc_Document916 in AConditions) and (FDocumentType <> '916')) or
     ((kc_SchemeVA in AConditions) and (FScheme <> 'VA')) or
     ((kc_SchemeFC in AConditions) and (FScheme <> 'FC')) then
    Exit;
  Result := True;
end;

{ @currencyID = the currency code element of the header settlement: the
  attribute is written and equals the element, which is written
  DE: @currencyID = das Waehrungscode-Element der Kopf-Abrechnung: das
  Attribut ist geschrieben und gleich dem Element, das geschrieben ist }
function TCIICardChecker.InCurrency(const ACurrencyID, ACurrency: TLandrixEInvoiceString): Boolean;
begin
  Result := (ACurrencyID <> '') and not LandrixEInvoiceIsBlank(ACurrency) and (ACurrencyID = ACurrency);
end;

function TCIICardChecker.MissingPath(AIndex: TLandrixEInvoiceListIndex): TLandrixEInvoiceString;
begin
  Result := FDiagnostics[FMissing[AIndex]].Path;
end;

{ stable merge sort by path (equal paths keep their index order) }
procedure TCIICardChecker.SortMissing(ALow, AHigh: TLandrixEInvoiceListIndex;
  var ATemp: array of TLandrixEInvoiceListIndex);
var
  Mid, I, J, K: TLandrixEInvoiceListIndex;
begin
  if ALow >= AHigh then
    Exit;
  Mid := (ALow + AHigh) div 2;
  SortMissing(ALow, Mid, ATemp);
  SortMissing(Mid + 1, AHigh, ATemp);
  I := ALow;
  J := Mid + 1;
  K := ALow;
  while (I <= Mid) and (J <= AHigh) do
  begin
    if MissingPath(J) < MissingPath(I) then
    begin
      ATemp[K] := FMissing[J];
      Inc(J);
    end
    else
    begin
      ATemp[K] := FMissing[I];
      Inc(I);
    end;
    Inc(K);
  end;
  while I <= Mid do
  begin
    ATemp[K] := FMissing[I];
    Inc(I);
    Inc(K);
  end;
  while J <= AHigh do
  begin
    ATemp[K] := FMissing[J];
    Inc(J);
    Inc(K);
  end;
  for K := ALow to AHigh do
    FMissing[K] := ATemp[K];
end;

procedure TCIICardChecker.CollectMissing;
var
  I, N: TLandrixEInvoiceListIndex;
  Item: TLandrixEInvoiceDiagnostic;
  Temp: array of TLandrixEInvoiceListIndex;
begin
  N := 0;
  Temp := nil;
  if (FDiagnostics <> nil) and (FDiagnostics.Count > FWriterStart) then
  begin
    SetLength(FMissing, FDiagnostics.Count - FWriterStart);
    for I := FWriterStart to FDiagnostics.Count - 1 do
    begin
      Item := FDiagnostics[I];
      if (Item.Kind = edk_MissingElement) and (Item.RuleID = '') then
      begin
        FMissing[N] := I;
        Inc(N);
      end;
    end;
  end;
  SetLength(FMissing, N);
  SetLength(Temp, N);
  SortMissing(0, N - 1, Temp);
  SetLength(FNext, N);
  for I := 0 to N - 1 do
    FNext[I] := I;
end;

{ the index of the next writer entry of APath not yet matched; -1 if none }
function TCIICardChecker.TakeMissing(const APath: TLandrixEInvoiceString): TLandrixEInvoiceListIndex;
var
  Lo, Hi, Mid, P: TLandrixEInvoiceListIndex;
begin
  Result := -1;
  Lo := 0;
  Hi := Length(FMissing);
  while Lo < Hi do
  begin
    Mid := (Lo + Hi) div 2;
    if MissingPath(Mid) < APath then
      Lo := Mid + 1
    else
      Hi := Mid;
  end;
  if (Lo >= Length(FMissing)) or (MissingPath(Lo) <> APath) then
    Exit;
  P := FNext[Lo];
  if (P < Length(FMissing)) and (MissingPath(P) = APath) then
  begin
    Result := FMissing[P];
    FNext[Lo] := P + 1;
  end;
end;

{ AMissing: the writer's entry for this element (-1: none); a lower bound
  takes it over instead of adding an entry of its own
  DE: AMissing: der Eintrag des Writers fuer dieses Element (-1: keiner);
  eine Untergrenze uebernimmt ihn, statt einen eigenen anzufuegen }
procedure TCIICardChecker.Report(ARule: Integer; const APath, AChild: TLandrixEInvoiceString;
  ACount: TLandrixEInvoiceListIndex; var AMissing: TLandrixEInvoiceListIndex);
var
  Item: TLandrixEInvoiceDiagnostic;
  Text, Source: TLandrixEInvoiceString;
  Severity: TLandrixEInvoiceDiagnosticSeverity;
  P: Integer;
begin
  Inc(FCount);
  if FDiagnostics = nil then
    Exit;
  if FCEN then
    Severity := Rules[ARule].CENSeverity
  else
    Severity := Rules[ARule].Severity;
  { only an error takes the writer's entry over; a warning or information
    keeps it for itself
    DE: nur ein Fehler uebernimmt den Eintrag des Writers; eine Warnung oder
    Information laesst ihn stehen }
  if (AMissing >= 0) and (Severity = eds_Error) then
  begin
    FDiagnostics[AMissing].RuleID := TLandrixEInvoiceString(Rules[ARule].ID);
    AMissing := -1;
    Exit;
  end;
  if FCEN then
    Source := 'EN 16931 (CII)'
  else
    Source := 'Factur-X ' + TLandrixEInvoiceString(ProfileName(FProfile));
  if Rules[ARule].Kind = kk_Attribute then
    Text := 'attribute missing; ' + Source + ' requires it'
  else if Rules[ARule].Kind = kk_NotBoth then
  begin
    P := Pos('|', AChild);
    Text := Copy(AChild, 1, P - 1) + ' and ' + Copy(AChild, P + 1, Length(AChild)) + ' both occur; ' + Source +
      ' allows only one of them';
  end
  else
  begin
    Text := 'occurs ' + TLandrixEInvoiceString(IntToStr(ACount)) + ' times' +
      TLandrixEInvoiceString(FilterText(Rules[ARule].Filter)) + '; ' + Source;
    case Rules[ARule].Kind of
      kk_Max: Text := Text + ' allows at most ';
      kk_Exact: Text := Text + ' requires exactly ';
    else
      Text := Text + ' requires at least ';
    end;
    Text := Text + TLandrixEInvoiceString(IntToStr(Rules[ARule].Limit));
  end;
  Item := FDiagnostics.AddDiagnostic(edk_RuleViolation, APath, 0, 0, 0, Text);
  Item.Severity := Severity;
  Item.RuleID := TLandrixEInvoiceString(Rules[ARule].ID);
end;

{ AChild: a child or a path of two (the key: context, blank, child and
  filter), for kk_NotBoth two paths of two with the same first step
  ('A/B|A/C', ACount 1 when both occur, reported at A); ATake: a child of
  AContext whose absence the writer reports
  DE: AChild: ein Kindelement oder ein Pfad aus zweien (der Schluessel:
  Kontext, Leerzeichen, Kind und Filter), fuer kk_NotBoth zwei Pfade aus
  zweien mit demselben ersten Schritt ('A/B|A/C', ACount 1, wenn beide
  vorkommen, gemeldet an A); ATake: ein Kindelement von AContext, dessen
  Fehlen der Writer meldet }
procedure TCIICardChecker.Counted(const AContext, AChild, AFilter: TLandrixEInvoiceString;
  ACount: TLandrixEInvoiceListIndex; ATake: Boolean);
var
  K, I: Integer;
  Path: TLandrixEInvoiceString;
  Missing, NoEntry: TLandrixEInvoiceListIndex;
begin
  if Pos('|', AChild) > 0 then
    Path := AContext + '/' + Copy(AChild, 1, Pos('/', AChild) - 1)
  else
    Path := AContext + '/' + AChild;
  K := FindKey(AContext + ' ' + AChild + AFilter);
  if K < 0 then
    Exit;
  { an absent child: the writer reported it for this element if it reports
    the path at all; taken whether a rule holds here or not, so the next
    element of the path gets the next entry
    DE: ein fehlendes Kind: der Writer hat es fuer dieses Element gemeldet,
    wenn er den Pfad ueberhaupt meldet; entnommen, ob hier eine Regel gilt
    oder nicht, damit das naechste Element des Pfads den naechsten Eintrag
    bekommt }
  Missing := -1;
  if ATake and (AFilter = '') and (ACount = 0) then
    Missing := TakeMissing(Path);
  NoEntry := -1;
  for I := Keys[K].First to Keys[K].Last do
  begin
    if (FCEN and not Rules[I].CEN) or (not FCEN and not (FProfile in Rules[I].Profiles)) or
       ((FRuleID <> '') and (TLandrixEInvoiceString(Rules[I].ID) <> FRuleID)) or
       not Holds(Rules[I].Conditions) then
      Continue;
    if (Rules[I].Kind = kk_NotBoth) and (ACount > 0) then
      Report(I, Path, AChild, ACount, NoEntry)
    else if (Rules[I].Kind in [kk_Max, kk_Exact]) and (ACount > Rules[I].Limit) then
      Report(I, Path, AChild, ACount, NoEntry)
    else if (Rules[I].Kind in [kk_Exact, kk_Min, kk_Attribute]) and (ACount < Rules[I].Limit) then
      Report(I, Path, AChild, ACount, Missing);
  end;
end;
"""

CARDS_TAIL = """
function RunChecker(AInvoice: TLandrixCIIInvoice; const ASpec: TLandrixEInvoiceSpec;
  const ARuleID: TLandrixEInvoiceString; ADiagnostics: TLandrixEInvoiceDiagnostics;
  AWriterStart: TLandrixEInvoiceListIndex): Integer;
var
  Checker: TCIICardChecker;
begin
  Result := 0;
  if (ASpec.Target.Syntax <> esy_CII) or not ((ASpec.RuleSet = ers_CEN1316) or
     ((ASpec.RuleSet = ers_FacturX110) and
      (ASpec.Target.Profile in [epr_Minimum, epr_BasicWL, epr_Basic, epr_EN16931, epr_Extended]))) then
    Exit;
  Checker := TCIICardChecker.Create;
  try
    Checker.FProfile := ASpec.Target.Profile;
    Checker.FCEN := ASpec.RuleSet = ers_CEN1316;
    Checker.FRuleID := ARuleID;
    Checker.FDiagnostics := ADiagnostics;
    Checker.FWriterStart := AWriterStart;
    Checker.CollectMissing;
    Checker.FInvoiceCurrency := AInvoice.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.InvoiceCurrencyCode;
    Checker.FTaxCurrency := AInvoice.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.TaxCurrencyCode;
    Checker.CheckInvoice(AInvoice, '%(root)s');
    Result := Checker.FCount;
  finally
    Checker.Free;
  end;
end;

function LandrixEInvoiceCheckCIICardinality(AInvoice: TLandrixCIIInvoice; const ASpec: TLandrixEInvoiceSpec;
  ADiagnostics: TLandrixEInvoiceDiagnostics; AWriterStart: TLandrixEInvoiceListIndex): Integer;
begin
  if AWriterStart < 0 then
    AWriterStart := 0;
  Result := RunChecker(AInvoice, ASpec, '', ADiagnostics, AWriterStart);
end;

function LandrixEInvoiceCheckCIICardinalityRule(AInvoice: TLandrixCIIInvoice; const ASpec: TLandrixEInvoiceSpec;
  const ARuleID: TLandrixEInvoiceString; ADiagnostics: TLandrixEInvoiceDiagnostics): Boolean;
var
  I: Integer;
  Start: TLandrixEInvoiceListIndex;
begin
  I := Low(Rules);
  while (I <= High(Rules)) and (TLandrixEInvoiceString(Rules[I].ID) <> ARuleID) do
    Inc(I);
  if I > High(Rules) then
  begin
    { an assert the model cannot break: it always holds
      DE: ein Assert, den das Modell nicht verletzen kann: immer erfuellt }
    for I := Low(MetIDs) to High(MetIDs) do
      if TLandrixEInvoiceString(MetIDs[I]) = ARuleID then
      begin
        Result := True;
        Exit;
      end;
    raise ELandrixEInvoiceError.Create('LandrixEInvoiceCheckCIICardinalityRule: unknown rule ' + string(ARuleID));
  end;
  Start := 0;
  if ADiagnostics <> nil then
    Start := ADiagnostics.Count;
  Result := RunChecker(AInvoice, ASpec, ARuleID, ADiagnostics, Start) = 0;
end;

end."""


def gen_card_rules(m, data):
    order = data["profiles"]
    if [PROFILE_ENUM.get(p) for p in order] != list(PROFILE_ENUM.values()):
        fail("cii-cards.json: unexpected profile list %s" % order)
    root = m.roots[0]
    root_path = "/%s:%s" % (root["ns"], root["name"])
    path_type = {}
    type_paths = {}

    def walk(t, path, stack):
        path_type[path] = t
        type_paths.setdefault(t, []).append(path)
        for c in m.types[t]["children"]:
            if m.child_kind(c) == "class" and c["type"] not in stack:
                walk(c["type"], path + "/" + m.qname(c), stack + [c["type"]])

    walk(root["type"], root_path, [root["type"]])
    write_always = CFG.get("write_always", ())

    def child_of(t, qname):
        cs = [c for c in m.types[t]["children"] if m.qname(c) == qname]
        return cs[0] if len(cs) == 1 else None

    def inner_name(c):
        ct = c["type"]
        if not ct.startswith("xs:") and m.kind[ct] == "wrapper":
            return m.qname(m.wrapped[ct][0])
        return None

    def always_written(t, c):
        return m.child_kind(c) == "class" and c["max"] == 1 and \
            (c["min"] >= 1 or (t, c["name"]) in write_always)

    # emissions per class type: (child name, part) with part ('count', filter),
    # ('path', filter, name of the second child) or ('attr', inner element or
    # None, attribute)
    emit = {}
    rules = []
    met = []
    key_items = {}
    cen_levels = data.get("cen_levels", {})
    for rid, level in cen_levels.items():
        if level not in CARD_SEVERITY or not any(r[0] == rid and CARD_CEN in r[1] for r in data["rules"]):
            fail("cii-cards.json: cen_levels: %s %s" % (rid, level))

    def filter_fits(filt, c):
        ct = c["type"]
        if filt in ("SchemeVA", "SchemeFC"):
            return m.child_kind(c) == "class" and any(
                x["name"] == "ID" and x["max"] == 1 and m.child_kind(x) == "record" and
                "SchemeID" in [f for f, _, _ in m.record_fields(x["type"])] for x in m.types[ct]["children"])
        if filt in ("InvoiceCurrency", "TaxCurrency"):
            return m.child_kind(c) == "record" and "CurrencyID" in [f for f, _, _ in m.record_fields(ct)]
        if filt == "Allowance":
            return m.child_kind(c) == "class" and any(
                x["name"] == "ChargeIndicator" and x["max"] == 1 and m.child_kind(x) == "string"
                for x in m.types[ct]["children"])
        if filt == "NoTypeCode" or filt in CARD_DOCUMENT_FILTERS:
            return m.child_kind(c) == "class" and any(
                x["name"] == "TypeCode" and x["max"] == 1 and m.child_kind(x) == "string"
                for x in m.types[ct]["children"])
        return False

    def expand(rid, context):
        """the model paths a '//' context selects"""
        if not context.startswith("//"):
            return [context]
        tail = context[1:]
        found = sorted(p for p in path_type if p.endswith(tail))
        if not found:
            fail("cii-cards.json: %s: no path of the model ends with %s" % (rid, tail))
        return found

    for rid, profiles, context0, conds, kind, child, filt, n, flag in data["rules"]:
        if any(p not in PROFILE_ENUM and p != CARD_CEN for p in profiles):
            fail("cii-cards.json: unknown profile in %s" % rid)
        if flag not in ("fatal", "warning") or (flag != "fatal" and not rid.startswith("CII-SR-")):
            fail("cii-cards.json: %s has the flag %s" % (rid, flag))
        if CARD_CEN in profiles and not rid.startswith("CII-SR-"):
            fail("cii-cards.json: %s is no CII-SR assert" % rid)
        if context0.startswith("//") and (conds or not rid.startswith("CII-SR-")):
            fail("cii-cards.json: %s: unsupported context %s" % (rid, context0))
        if kind == "notboth":
            # not both of two paths of two with the same first step (a list
            # or single class): one count, 1 when both occur
            pair = child.split("|")
            ps = [x.split("/") for x in pair]
            if not rid.startswith("CII-SR-") or len(pair) != 2 or [len(x) for x in ps] != [2, 2] or \
                    ps[0][0] != ps[1][0] or filt is not None or conds:
                fail("cii-cards.json: %s: unsupported pair %s" % (rid, child))
            for context in expand(rid, context0):
                t = path_type.get(context)
                if t is None:
                    fail("cii-cards.json: %s: context %s is no class" % (rid, context))
                c = child_of(t, ps[0][0])
                if c is None:
                    met.append(rid)
                    continue
                if m.child_kind(c) != "class":
                    fail("cii-cards.json: %s: %s is no class" % (rid, ps[0][0]))
                ca, cb = child_of(c["type"], ps[0][1]), child_of(c["type"], ps[1][1])
                if ca is None or cb is None:
                    # one of them is never written: never both
                    met.append(rid)
                    continue
                key = "%s %s" % (context, child)
                item = (c["name"], ("pair", ca["name"], cb["name"]))
                if key_items.setdefault(key, (t, item)) != (t, item):
                    fail("cii-cards.json: %s: the key %s has two counts" % (rid, key))
                rules.append([key, rid, profiles, [], kind, None, 1, [], context, flag])
                emit.setdefault(t, set()).add(item)
            continue
        steps = child.split("/")
        if len(steps) > 2 or (len(steps) == 2 and not rid.startswith("CII-SR-")):
            fail("cii-cards.json: %s counts the path %s" % (rid, child))
        for context in expand(rid, context0):
            t = path_type.get(context)
            if t is not None:
                # a class context: count a child or a path of two
                if kind == "attr":
                    fail("cii-cards.json: %s checks an attribute of the class %s" % (rid, context))
                c = child_of(t, steps[0])
                c2 = child_of(c["type"], steps[1]) if len(steps) == 2 and c is not None and \
                    m.child_kind(c) == "class" else None
                if c is not None and len(steps) == 2 and m.child_kind(c) != "class":
                    fail("cii-cards.json: %s counts %s below %s, which is no class" % (rid, child, steps[0]))
                if c is None or (len(steps) == 2 and c2 is None):
                    # an element the model does not have below the context:
                    # the writer never writes it, so an upper bound of a
                    # CII-SR assert always holds on the model (the D16B
                    # schema may still let a document repeat it)
                    if rid.startswith("CII-SR-") and kind == "max":
                        met.append(rid)
                        continue
                    fail("cii-cards.json: %s counts %s, not in the model below %s" % (rid, child, context))
                if len(steps) == 2:
                    many = c["max"] != 1 or c2["max"] != 1
                    present = always_written(t, c) and always_written(c["type"], c2) and filt is None
                    item = (c["name"], ("path", filt, c2["name"]))
                else:
                    many = c["max"] != 1
                    present = always_written(t, c) and filt is None
                    item = (c["name"], ("count", filt))
                upper = kind in ("max", "exact") and (many or n < 1)
                lower = kind in ("exact", "min") and n >= 1 and not (present and n <= 1)
                if len(steps) == 2 and lower and filt is not None:
                    fail("cii-cards.json: %s: a lower bound on a filtered path" % rid)
                key = "%s %s%s" % (context, child, "[%s]" % filt if filt else "")
                if filt is not None and not filter_fits(filt, c):
                    fail("cii-cards.json: %s: filter %s does not fit %s" % (rid, filt, key))
                owner = t
            else:
                parent, last = context.rsplit("/", 1)
                pt = path_type.get(parent)
                inner = None
                if pt is not None:
                    c = child_of(pt, last)
                else:
                    grand, mid = parent.rsplit("/", 1)
                    pt = path_type.get(grand)
                    c = child_of(pt, mid) if pt is not None else None
                    inner = last
                    if c is None or inner_name(c) != last:
                        fail("cii-cards.json: %s: context %s is not in the model" % (rid, context))
                if c is None or m.child_kind(c) != "record":
                    fail("cii-cards.json: %s: context %s is no record element" % (rid, context))
                if kind != "attr":
                    # a count below a record: only the wrapper's inner element,
                    # written with it exactly once
                    if inner is not None or child != inner_name(c) or filt is not None or \
                            not ((kind == "max" and n >= 1) or (kind in ("exact", "min") and n == 1)):
                        fail("cii-cards.json: %s: unsupported count %s below %s" % (rid, child, context))
                    met.append(rid)
                    continue
                if inner_name(c) is not None and inner is None:
                    fail("cii-cards.json: %s: attribute %s on the wrapper %s" % (rid, child, context))
                if child[1:] not in [a for _, a, _ in m.record_fields(c["type"])]:
                    fail("cii-cards.json: %s: %s has no attribute %s" % (rid, context, child))
                upper, lower = False, True
                item = (c["name"], ("attr", inner, child[1:]))
                key = "%s %s" % (context, child)
                owner = pt
            # the only child of an optional single object: the writer writes the
            # object only when it is not empty, that is with this child
            if t is not None and kind != "attr" and filt is None and n == 1 and len(steps) == 1 and \
                    len(m.types[t]["children"]) == 1 and context.count("/") > 1:
                pt_ = path_type.get(context.rsplit("/", 1)[0])
                pc_ = child_of(pt_, context.rsplit("/", 1)[1]) if pt_ is not None else None
                if pc_ is not None and pc_["max"] == 1 and not always_written(pt_, pc_):
                    lower = False
            # a context condition on the counted element itself: the element
            # holds a value, so the writer writes it (the scheme condition: the
            # identifier with @schemeID)
            for cond, epath in conds:
                slot = CARD_SLOTS.get(cond)
                if slot is not None and filt is None and (
                        (context == epath and child == "ram:" + slot[1]) or
                        (slot[0] == "FScheme" and context == epath + "/ram:ID" and child == "@schemeID")):
                    lower = False
            if not upper and not lower:
                met.append(rid)
                continue
            # the slots of the context conditions
            fields = set()
            for cond, epath in conds:
                if cond not in CARD_CONDITION_ENUM:
                    fail("cii-cards.json: unknown condition %s" % cond)
                field, slot_child = CARD_SLOTS[cond]
                if field in fields:
                    fail("cii-cards.json: %s has two conditions on %s" % (rid, field))
                fields.add(field)
                et = path_type.get(epath)
                if et is None or not (context == epath or context.startswith(epath + "/")):
                    fail("cii-cards.json: %s: %s is no class above the context" % (rid, epath))
            # one emission per key: the rules of a key judge the same count
            if key_items.setdefault(key, (owner, item)) != (owner, item):
                fail("cii-cards.json: %s: the key %s has two counts" % (rid, key))
            rules.append([key, rid, profiles, sorted(set(c for c, _ in conds)), kind, filt, n, conds, context, flag])
            emit.setdefault(owner, set()).add(item)

    # slot classes and their check
    slot_classes = {}
    for key, rid, profiles, cs, kind, filt, n, conds, _, _ in rules:
        for cond, epath in conds:
            field, slot_child = CARD_SLOTS[cond]
            t = path_type[epath]
            c = child_of(t, "ram:" + slot_child)
            if field == "FScheme":
                good = c is not None and c["max"] == 1 and m.child_kind(c) == "record" and \
                    "SchemeID" in [f for f, _, _ in m.record_fields(c["type"])]
                expr = "AObject.%s.SchemeID" % (c["pname"] if c else "")
            else:
                good = c is not None and c["max"] == 1 and m.child_kind(c) == "string"
                expr = "AObject.%s" % (c["pname"] if c else "")
            if not good:
                fail("cii-cards.json: %s has no single child %s" % (epath, slot_child))
            if slot_classes.setdefault(t, {}).setdefault(field, expr) != expr:
                fail("cii-cards.json: two slot children of %s" % t)
    # no class between a condition's element and the context may refill its slot
    for key, rid, profiles, cs, kind, filt, n, conds, _, _ in rules:
        for cond, epath in conds:
            field = CARD_SLOTS[cond][0]
            p = key
            while True:
                p = p.rsplit("/", 1)[0]
                if len(p) <= len(epath):
                    break
                if field in slot_classes.get(path_type.get(p), {}):
                    fail("cii-cards.json: %s: the slot %s is refilled below %s" % (rid, field, epath))
    # BR-FXEXT-13/-14 select every line item agreement ('//'); the model has
    # one path of its type
    for r in rules:
        if r[1].startswith("BR-") and len(type_paths.get(path_type.get(r[8]), [])) != 1:
            fail("cii-cards.json: %s: the type of %s occurs at several paths" % (r[1], r[8]))
    rules.sort(key=lambda r: (r[0], r[1]))
    ids = [(r[1], r[0]) for r in rules]
    if len(ids) != len(set(ids)):
        fail("cii-cards.json: an assert id occurs twice at a key")
    # an assert met at one path of a '//' context and not at another is no
    # always met assert
    met = sorted(set(met) - set(r[1] for r in rules))
    keys = []
    for i, r in enumerate(rules):
        if not keys or keys[-1][0] != r[0]:
            keys.append([r[0], i, i])
        else:
            keys[-1][2] = i

    # classes with an emission in their subtree
    needed = set(emit)
    changed = True
    while changed:
        changed = False
        for n_ in m.classes():
            if n_ not in needed and any(m.child_kind(c) == "class" and c["type"] in needed
                                        for c in m.types[n_]["children"]):
                needed.add(n_)
                changed = True
    if root["type"] not in needed:
        fail("cii-cards.json: no rule reaches the model")
    records_used = set()

    def count_expr(t, c, ref):
        """how often the writer writes the child c of the object ref of
        type t"""
        k = m.child_kind(c)
        pn = c["pname"]
        if c["max"] != 1:
            return "%s.%s.Count" % (ref, pn)
        if always_written(t, c):
            return "1"
        if k == "class":
            return "Ord(not %s.%s.IsEmpty)" % (ref, pn)
        if k == "record":
            records_used.add(c["type"])
            return "Ord(not %sIsEmpty(%s.%s))" % (m.pascal[c["type"]][len("TLandrix"):], ref, pn)
        return "Ord(not LandrixEInvoiceIsBlank(%s.%s))" % (ref, pn)

    def filter_cond(filt, ref):
        if filt in ("SchemeVA", "SchemeFC"):
            return "(%s.ID.SchemeID = '%s')" % (ref, filt[-2:])
        if filt == "InvoiceCurrency":
            return "InCurrency(%s.CurrencyID, FInvoiceCurrency)" % ref
        if filt == "TaxCurrency":
            return "InCurrency(%s.CurrencyID, FTaxCurrency)" % ref
        if filt == "Allowance":
            return "(%s.ChargeIndicator = 'false')" % ref
        if filt in CARD_DOCUMENT_FILTERS:
            code, norm = CARD_DOCUMENT_FILTERS[filt]
            if norm:
                return "(LandrixEInvoiceTrimXml(%s.TypeCode) = '%s')" % (ref, code)
            return "(%s.TypeCode = '%s')" % (ref, code)
        if filt == "NoTypeCode":
            return "LandrixEInvoiceIsBlank(%s.TypeCode)" % ref
        fail("cii-cards.json: unknown filter %s" % filt)

    L = []
    w = L.append

    def enum_text(names):
        lines = [""]
        for i, name in enumerate(names):
            item = name + (", " if i < len(names) - 1 else "")
            if len(lines[-1]) + len(item) > 90:
                lines[-1] = lines[-1].rstrip()
                lines.append("")
            lines[-1] += item
        return "\n    ".join(lines)

    w((CARDS_HEAD % {"rules": len(set(r[1] for r in rules)), "all": len(data["rules"]),
                     "conditions": enum_text(sorted(CARD_CONDITION_ENUM.values())),
                     "filters": enum_text([CARD_FILTER_ENUM[k] for k in CARD_FILTER_ENUM])}).rstrip("\n"))
    w("const")
    w("  Rules: array[0..%d] of TCardRule = (" % (len(rules) - 1))
    for i, (key, rid, profiles, cs, kind, filt, n, conds, _, flag) in enumerate(rules):
        sev = CARD_SEVERITY[flag]
        w("    (ID: %s; Profiles: [%s]; CEN: %s;" % (
            pascal_literal(rid), ", ".join(PROFILE_ENUM[p] for p in profiles if p != CARD_CEN),
            "True" if CARD_CEN in profiles else "False"))
        w("     Severity: %s; CENSeverity: %s;" % (sev, CARD_SEVERITY[cen_levels.get(rid, flag)]))
        w("     Conditions: [%s]; Kind: %s; Filter: %s; Limit: %d)%s" % (
            ", ".join(sorted(CARD_CONDITION_ENUM[c] for c in cs)), CARD_KIND_ENUM[kind], CARD_FILTER_ENUM[filt], n,
            "," if i < len(rules) - 1 else ""))
    w("  );")
    w("")
    w("  { the asserts the model cannot break (always met) }")
    w("  MetIDs: array[0..%d] of string = (" % (len(met) - 1))
    for i in range(0, len(met), 4):
        part = met[i:i + 4]
        w("    " + ", ".join(pascal_literal(x) for x in part) + ("," if i + 4 < len(met) else ""))
    w("  );")
    w("")
    w("  Keys: array[0..%d] of TCardKey = (" % (len(keys) - 1))
    for i, (key, first, last) in enumerate(keys):
        w("    (Key: %s;" % pascal_literal(key))
        w("     First: %d; Last: %d)%s" % (first, last, "," if i < len(keys) - 1 else ""))
    w("  );")
    w(CARDS_BODY.rstrip("\n"))
    for n_ in m.classes():
        if n_ in needed:
            w("    procedure Check%s(AObject: %s; const APath: TLandrixEInvoiceString);" % (
                m.pascal[n_][len(PREFIX):], m.pascal[n_]))
    w("  end;")

    body = []
    for n_ in m.classes():
        if n_ not in needed:
            continue
        p = m.pascal[n_]
        lines = []
        loop = False
        counter = False
        pair = False
        items = emit.get(n_, set())
        for c in m.types[n_]["children"]:
            k = m.child_kind(c)
            pn = c["pname"]
            q = m.qname(c)
            many = c["max"] != 1
            mine = sorted((part for name, part in items if name == c["name"]), key=repr)
            for part in mine:
                if part[0] == "count":
                    filt = part[1]
                    fl = pascal_literal("[%s]" % filt) if filt else "''"
                    if filt is None:
                        lines.append("  Counted(APath, '%s', '', %s, True);" % (q, count_expr(n_, c, "AObject")))
                        continue
                    ref = "AObject.%s[I]" % pn if many else "AObject.%s" % pn
                    cond = filter_cond(filt, ref)
                    counter = True
                    lines.append("  N := 0;")
                    if many:
                        loop = True
                        lines.append("  for I := 0 to AObject.%s.Count - 1 do" % pn)
                        lines.append("    if %s then" % cond)
                        lines.append("      Inc(N);")
                    else:
                        if k != "class" or always_written(n_, c):
                            fail("cii-cards.json: filter %s on the single child %s" % (filt, q))
                        lines.append("  if not AObject.%s.IsEmpty and %s then" % (pn, cond))
                        lines.append("    N := 1;")
                    lines.append("  Counted(APath, '%s', %s, N, True);" % (q, fl))
                elif part[0] == "pair":
                    # both second children in any of the first children
                    _, name_a, name_b = part
                    ca = [x for x in m.types[c["type"]]["children"] if x["name"] == name_a][0]
                    cb = [x for x in m.types[c["type"]]["children"] if x["name"] == name_b][0]
                    counter = True
                    pair = True
                    if many:
                        loop = True
                        ref = "AObject.%s[I]" % pn
                        lines.append("  N := 0;")
                        lines.append("  N2 := 0;")
                        lines.append("  for I := 0 to AObject.%s.Count - 1 do" % pn)
                        lines.append("  begin")
                        lines.append("    Inc(N, %s);" % count_expr(c["type"], ca, ref))
                        lines.append("    Inc(N2, %s);" % count_expr(c["type"], cb, ref))
                        lines.append("  end;")
                    else:
                        ref = "AObject.%s" % pn
                        lines.append("  N := %s;" % count_expr(c["type"], ca, ref))
                        lines.append("  N2 := %s;" % count_expr(c["type"], cb, ref))
                    lines.append("  Counted(APath, '%s/%s|%s/%s'," % (q, m.qname(ca), q, m.qname(cb)))
                    lines.append("    '', Ord((N > 0) and (N2 > 0)), False);")
                elif part[0] == "path":
                    # every second child in every first child (that meets the
                    # filter); the writer's entries are not taken
                    _, filt, name2 = part
                    c2 = [x for x in m.types[c["type"]]["children"] if x["name"] == name2][0]
                    fl = pascal_literal("[%s]" % filt) if filt else "''"
                    counter = True
                    if many:
                        loop = True
                        lines.append("  N := 0;")
                        ref = "AObject.%s[I]" % pn
                        lines.append("  for I := 0 to AObject.%s.Count - 1 do" % pn)
                        if filt is not None:
                            lines.append("    if %s then" % filter_cond(filt, ref))
                            lines.append("      Inc(N, %s);" % count_expr(c["type"], c2, ref))
                        else:
                            lines.append("    Inc(N, %s);" % count_expr(c["type"], c2, ref))
                    else:
                        ref = "AObject.%s" % pn
                        test = [] if always_written(n_, c) else ["not %s.IsEmpty" % ref]
                        if filt is not None:
                            test.append(filter_cond(filt, ref))
                        if test:
                            lines.append("  N := 0;")
                            lines.append("  if %s then" % " and ".join(test))
                            lines.append("    N := %s;" % count_expr(c["type"], c2, ref))
                        else:
                            lines.append("  N := %s;" % count_expr(c["type"], c2, ref))
                    lines.append("  Counted(APath, '%s/%s', %s, N, False);" % (q, m.qname(c2), fl))
                else:
                    _, inner, attr = part
                    ctx = "APath + '/%s%s'" % (q, "/" + inner if inner else "")
                    field = [f for f, a, _ in m.record_fields(c["type"])if a == attr][0]
                    rshort = m.pascal[c["type"]][len("TLandrix"):]
                    records_used.add(c["type"])
                    if many:
                        loop = True
                        lines.append("  for I := 0 to AObject.%s.Count - 1 do" % pn)
                        lines.append("    Counted(%s, '@%s', '', Ord(AObject.%s[I].%s <> ''), True);" % (
                            ctx, attr, pn, field))
                    else:
                        lines.append("  if not %sIsEmpty(AObject.%s) then" % (rshort, pn))
                        lines.append("    Counted(%s, '@%s', '', Ord(AObject.%s.%s <> ''), True);" % (
                            ctx, attr, pn, field))
            if k == "class" and c["type"] in needed:
                short = m.pascal[c["type"]][len(PREFIX):]
                cpath = "APath + '/%s'" % q
                if many:
                    loop = True
                    lines.append("  for I := 0 to AObject.%s.Count - 1 do" % pn)
                    lines.append("    Check%s(AObject.%s[I], %s);" % (short, pn, cpath))
                elif always_written(n_, c):
                    lines.append("  Check%s(AObject.%s, %s);" % (short, pn, cpath))
                else:
                    lines.append("  if not AObject.%s.IsEmpty then" % pn)
                    lines.append("    Check%s(AObject.%s, %s);" % (short, pn, cpath))
        slots = slot_classes.get(n_, {})
        body.append("procedure TCIICardChecker.Check%s(AObject: %s; const APath: TLandrixEInvoiceString);" % (
            p[len(PREFIX):], p))
        decl = []
        if loop:
            decl.append("  I: TLandrixEInvoiceListIndex;")
        if counter:
            decl.append("  N: TLandrixEInvoiceListIndex;")
        if pair:
            decl.append("  N2: TLandrixEInvoiceListIndex;")
        for field in sorted(slots):
            decl.append("  Saved%s: TLandrixEInvoiceString;" % field[1:])
        if decl:
            body.append("var")
            body.extend(decl)
        body.append("begin")
        for field in sorted(slots):
            body.append("  Saved%s := %s;" % (field[1:], field))
            body.append("  %s := %s;" % (field, slots[field]))
        body.extend(lines)
        for field in sorted(slots):
            body.append("  %s := Saved%s;" % (field, field[1:]))
        body.append("end;")
        body.append("")
    for t in sorted(records_used, key=lambda x: m.pascal[x]):
        pr = m.pascal[t]
        w("")
        w("function %sIsEmpty(const R: %s): Boolean;" % (pr[len("TLandrix"):], pr))
        w("begin")
        cond = ["LandrixEInvoiceIsBlank(R.Value)"] + ["(R.%s = '')" % f for f, _, _ in m.record_fields(t)]
        w("  Result := " + " and ".join(cond) + ";")
        w("end;")
    w(CARDS_METHODS.rstrip("\n"))
    w("")
    for l in body:
        w(l)
    w(CARDS_TAIL % {"root": root_path})
    return L

# --------------------------------------------------------------------------

def finish(lines):
    text = syn_text("\n".join(lines) + "\n")
    if any(ord(c) > 127 for c in text):
        fail("non-ASCII output")
    text = re.sub(r"\n +;\n", ";\n", text)
    return text.replace("\n", "\r\n").encode("ascii")


def main(argv):
    args = argv[1:]
    if any(a != "--check" for a in args):
        fail("unknown argument; usage: gen-syntaxmodel.py [--check]")
    check = "--check" in args
    outputs = {}
    counts = []
    for cfg in SYNTAXES:
        use_syntax(cfg)
        data = json.load(io.open(os.path.join(HERE, cfg["json"]), encoding="utf-8"))
        m = Model(data)
        base = "source/LandrixEInvoice" + cfg["syn"]
        outputs[base + ".pas"] = finish(gen_model(m))
        outputs[base + "Reader.pas"] = finish(gen_reader(m))
        outputs[base + "Writer.pas"] = finish(gen_writer(m))
        if cfg.get("profiles"):
            pdata = json.load(io.open(os.path.join(HERE, cfg["profiles"]), encoding="utf-8"))
            outputs[base + "Profiles.pas"] = finish(gen_profiles(m, pdata))
        if cfg.get("codes"):
            cdata = json.load(io.open(os.path.join(HERE, cfg["codes"]), encoding="utf-8"))
            outputs[base + "CodeRules.pas"] = finish(gen_code_rules(m, cdata))
        if cfg.get("cards"):
            kdata = json.load(io.open(os.path.join(HERE, cfg["cards"]), encoding="utf-8"))
            outputs[base + "CardinalityRules.pas"] = finish(gen_card_rules(m, kdata))
        counts.append("%s %d classes, %d records" % (cfg["syn"], len(m.classes()), len(m.records())))
    stale = []
    for rel, data_out in sorted(outputs.items()):
        path = os.path.join(ROOT, rel)
        if check:
            try:
                with open(path, "rb") as f:
                    current = f.read()
            except IOError:
                current = b""
            if current.replace(b"\r\n", b"\n") != data_out.replace(b"\r\n", b"\n"):
                stale.append(rel)
        else:
            with open(path, "wb") as f:
                f.write(data_out)
    orphans = []
    for name in sorted(os.listdir(os.path.join(ROOT, "source"))):
        rel = "source/" + name
        if name.endswith(".pas") and rel not in outputs:
            with io.open(os.path.join(ROOT, rel), encoding="utf-8", errors="replace") as f:
                if "GENERATED by tools/syntaxmodel/gen-syntaxmodel.py" in f.read():
                    orphans.append(rel)
    if orphans:
        sys.stderr.write("gen-syntaxmodel: generated units no syntax writes any more: %s\n" % ", ".join(orphans))
        return 1
    if check:
        if stale:
            sys.stderr.write("gen-syntaxmodel: not up to date: %s\n" % ", ".join(stale))
            return 1
        print("gen-syntaxmodel: up to date")
        return 0
    print("gen-syntaxmodel: wrote %d units (%s)" % (len(outputs), "; ".join(counts)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
