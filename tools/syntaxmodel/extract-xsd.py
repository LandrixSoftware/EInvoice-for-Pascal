#!/usr/bin/env python3
"""Downloads the Factur-X EXTENDED schema and the UBL 2.1 schema (not part
of the repository), verifies the checksums of manifest.json and writes the
reduced descriptions cii.json, cii-codes.json and ubl.json: namespaces, the root
element(s) and, per schema type, either its element children (name,
namespace, type, minOccurs, maxOccurs) or its simple content (lexical base
and attributes).

CII: only the XSD subset used by the Factur-X schema is supported
(sequence, choice with one branch, element with type or anonymous
complexType, simpleContent extension with attributes, simpleType
restriction); anything else stops the extraction.

CII codes: the code checks of the Factur-X schematron of the five profiles
(asserts "string-length($v)=0 or document('..._codedb.xml')/codedb/cl[@id=N]
/enumeration[@value=$v]") with their context path, the checked value and the
code list, written to cii-codes.json. Only the context predicates listed in
CODE_CONDITIONS are supported, and an assert that uses the codedb in any other
form stops the extraction.
BR-FXEXT-27, which takes the code list from @listID (lists written out in its
test), goes to listid_rules of the same file; a test of another form stops the
extraction.

CII cardinality: the count and required attribute asserts of the same Factur-X
schematron (FX-SCH-A-..., BR-FXEXT-13/-14) and the CII-SR count asserts of the
Factur-X and of the EN 16931 CII schematron (CEN validation artefacts 1.3.16,
entry cen-cii of the manifest), written to cii-cards.json; CARD_SR_REWRITE
turns CII-SR asserts of another form into counts (CII-SR-465/466, "not both a
person and a department name", into the kind notboth: two paths of two steps,
written child "A|B"), CARD_SR_SKIP names those that compare values; any other
test stops the extraction.

UBL: only the children named in the positive list ubl-positive.json are
kept (type -> child elements); order, cardinality and types come from the
XSD. cbc elements are folded into their unqualified data type (udt); the
attribute types of the manifest keep all attributes of their CCTS core
component type (restrictions in udt override them, e.g. a required
currencyID), the other data types are plain text. ext:UBLExtensions is never
kept. Entries that are not children of their type, missing required
children and listed aggregate types without an entry stop the extraction.

Usage:
  python tools/syntaxmodel/extract-xsd.py            download (if needed) and extract
  python tools/syntaxmodel/extract-xsd.py --check    exit 1 if a JSON file differs
  python tools/syntaxmodel/extract-xsd.py --report   compare ubl-positive.json with the
                                                     EN 16931 UBL binding (report only)
"""

import hashlib
import html
import io
import json
import os
import re
import sys
import urllib.request
import xml.etree.ElementTree as ET
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
DOWNLOAD = os.path.join(HERE, "download")
XS = "{http://www.w3.org/2001/XMLSchema}"

BUILTIN = {
    "xs:decimal": "decimal",
    "xs:token": "token",
    "xs:string": "string",
    "xs:base64Binary": "base64",
    "xs:boolean": "boolean",
}


def fail(msg):
    sys.stderr.write("extract-xsd: " + msg + "\n")
    sys.exit(2)


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def load_files(entry):
    os.makedirs(DOWNLOAD, exist_ok=True)
    zip_path = os.path.join(DOWNLOAD, os.path.basename(entry["url"].split("?")[0]))
    if not os.path.exists(zip_path):
        sys.stderr.write("extract-xsd: downloading %s\n" % entry["url"])
        with urllib.request.urlopen(entry["url"]) as r:
            data = r.read()
        with open(zip_path, "wb") as f:
            f.write(data)
    with open(zip_path, "rb") as f:
        data = f.read()
    if sha256(data) != entry["zip_sha256"]:
        fail("checksum mismatch for %s" % zip_path)
    files = {}
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        for name, digest in entry["files"].items():
            content = z.read(entry["folder"] + name)
            if sha256(content) != digest:
                fail("checksum mismatch for %s" % name)
            files[name] = content
    return files


def once(node):
    """True if a compositor occurs exactly once (minOccurs and maxOccurs 1)."""
    return node.get("maxOccurs", "1") != "unbounded" and int(node.get("minOccurs", "1")) == 1 and \
        int(node.get("maxOccurs", "1")) == 1


class Schema(object):
    def __init__(self, files, main):
        self.files = files
        self.prefix_of = {}       # namespace URI -> prefix used in the schema
        self.types = {}           # "prefix:Name" -> description
        self.root = None
        self.load(main)

    def qname(self, text, nsmap):
        prefix, _, local = text.rpartition(":")
        if prefix == "xs":
            return "xs:" + local
        uri = nsmap.get(prefix)
        if uri is None:
            fail("unknown prefix in %r" % text)
        return self.prefix_of[uri] + ":" + local

    def load(self, name):
        data = self.files[name]
        nsmap = dict(ev[1] for ev in ET.iterparse(io.BytesIO(data), events=["start-ns"]))
        root = ET.fromstring(data)
        tns = root.get("targetNamespace")
        if root.get("elementFormDefault") != "qualified":
            fail("%s: elementFormDefault must be qualified" % name)
        for prefix, uri in nsmap.items():
            if uri == tns:
                self.prefix_of[uri] = prefix
        prefix = self.prefix_of[tns]
        for child in root:
            tag = child.tag
            if tag == XS + "import":
                uri = child.get("namespace")
                for p, u in nsmap.items():
                    if u == uri:
                        self.prefix_of[uri] = p
                if child.get("schemaLocation") not in self.files:
                    fail("missing import %s" % child.get("schemaLocation"))
        for child in root:
            if child.tag == XS + "import":
                if not any(t.startswith(self.prefix_of[child.get("namespace")] + ":") for t in self.types):
                    self.load(child.get("schemaLocation"))
        for child in root:
            tag = child.tag
            if tag == XS + "import":
                continue
            elif tag == XS + "element":
                self.root = {"name": child.get("name"), "ns": prefix,
                             "type": self.qname(child.get("type"), nsmap)}
            elif tag == XS + "complexType":
                self.types[prefix + ":" + child.get("name")] = self.complex_type(
                    child, nsmap, prefix, prefix + ":" + child.get("name"))
            elif tag == XS + "simpleType":
                restriction = child.find(XS + "restriction")
                # Length facets (Factur-X 1.10: unitCode 1..3) are accepted and
                # dropped: the model does not check facets, schema validation does.
                if restriction is None or any(
                        f.tag not in (XS + "length", XS + "minLength", XS + "maxLength")
                        for f in restriction):
                    fail("unsupported simpleType %s" % child.get("name"))
                self.types[prefix + ":" + child.get("name")] = {
                    "kind": "restriction", "base": self.qname(restriction.get("base"), nsmap)}
            else:
                fail("unsupported top-level %s" % tag)

    def complex_type(self, node, nsmap, prefix, path):
        items = list(node)
        if len(items) != 1:
            fail("%s: expected one content model" % path)
        model = items[0]
        if model.tag in (XS + "sequence", XS + "choice"):
            if model.tag == XS + "choice" and len(list(model)) != 1:
                fail("%s: choice with more than one branch" % path)
            if not once(model):
                fail("%s: occurrence on %s not supported" % (path, model.tag))
            children = []
            for el in model:
                if el.tag != XS + "element":
                    fail("%s: unsupported particle %s" % (path, el.tag))
                child = {"name": el.get("name"), "ns": prefix,
                         "min": int(el.get("minOccurs", "1")),
                         "max": -1 if el.get("maxOccurs") == "unbounded" else int(el.get("maxOccurs", "1"))}
                if el.get("type"):
                    child["type"] = self.qname(el.get("type"), nsmap)
                else:
                    anon = el.find(XS + "complexType")
                    if anon is None:
                        fail("%s/%s: element without type" % (path, el.get("name")))
                    anon_name = path + "/" + el.get("name")
                    self.types[anon_name] = self.complex_type(anon, nsmap, prefix, anon_name)
                    child["type"] = anon_name
                children.append(child)
            return {"kind": "complex", "children": children}
        if model.tag == XS + "simpleContent":
            ext = model.find(XS + "extension")
            if ext is None or len(list(model)) != 1:
                fail("%s: unsupported simpleContent" % path)
            attributes = []
            for a in ext:
                if a.tag != XS + "attribute":
                    fail("%s: unsupported %s" % (path, a.tag))
                if a.get("use") not in (None, "optional", "required") or a.get("fixed") is not None:
                    fail("%s/@%s: use or fixed not supported" % (path, a.get("name")))
                attributes.append({"name": a.get("name"),
                                   "required": a.get("use") == "required",
                                   "default": a.get("default")})
            return {"kind": "simple", "base": self.qname(ext.get("base"), nsmap),
                    "attributes": attributes}
        fail("%s: unsupported content model %s" % (path, model.tag))

    def lexical_base(self, name):
        seen = set()
        while name not in BUILTIN:
            if name in seen or name not in self.types:
                fail("cannot resolve base %s" % name)
            seen.add(name)
            name = self.types[name]["base"]
        return BUILTIN[name]

    def describe(self):
        uris = {p: u for u, p in self.prefix_of.items()}
        types = {}
        for name, t in sorted(self.types.items()):
            if t["kind"] == "restriction":
                continue  # folded into the simple types that use it
            if t["kind"] == "simple":
                types[name] = {"kind": "simple", "base": self.lexical_base(t["base"]),
                               "attributes": t["attributes"]}
            else:
                for c in t["children"]:
                    if c["type"].startswith("xs:"):
                        if c["type"] not in BUILTIN:
                            fail("unsupported built-in %s" % c["type"])
                    elif c["type"] not in self.types:
                        fail("unknown type %s" % c["type"])
                types[name] = t
        return {"namespaces": dict(sorted(uris.items())), "root": self.root, "types": types}


UBL_BUILTIN = {
    "xsd:decimal": "decimal",
    "xsd:string": "string",
    "xsd:normalizedString": "string",
    "xsd:base64Binary": "base64",
    "xsd:boolean": "boolean",
    "xsd:date": "date",
    "xsd:time": "time",
    "xsd:dateTime": "dateTime",
}


class UblSchema(object):
    """UBL 2.1 Invoice and CreditNote, reduced to a positive list."""

    def __init__(self, files, entry, positive):
        self.files = files
        self.prefix_of = entry["prefixes"]          # namespace URI -> prefix
        self.attribute_types = set(entry["attribute_types"])
        self.positive = positive["types"]
        self.elements = {}    # "cbc:Note" -> type qname
        self.complex = {}     # "cac:PartyType" -> [(element qname, min, max)]
        self.simple = {}      # "udt:TextType" -> (kind, base qname, {attribute: required})
        self.roots = []
        self.loaded = set()
        for name in entry["main"]:
            self.load(name)

    def qname(self, text, nsmap):
        prefix, _, local = text.rpartition(":")
        uri = nsmap.get(prefix)
        if uri == "http://www.w3.org/2001/XMLSchema":
            return "xsd:" + local
        if uri not in self.prefix_of:
            fail("unknown namespace of %r" % text)
        return self.prefix_of[uri] + ":" + local

    def load(self, name):
        if name in self.loaded:
            return
        self.loaded.add(name)
        data = self.files[name]
        nsmap = dict(ev[1] for ev in ET.iterparse(io.BytesIO(data), events=["start-ns"]))
        root = ET.fromstring(data)
        tns = root.get("targetNamespace")
        prefix = self.prefix_of[tns]
        nsmap[""] = nsmap.get("", tns)
        for child in root:
            if child.tag == XS + "import":
                uri = child.get("namespace")
                if self.prefix_of.get(uri) == "ext":
                    continue  # extensions are never kept
                target = os.path.normpath(os.path.join(os.path.dirname(name),
                                                       child.get("schemaLocation"))).replace(os.sep, "/")
                if target not in self.files:
                    fail("missing import %s" % target)
                self.load(target)
        for child in root:
            tag = child.tag
            if tag in (XS + "import", XS + "annotation"):
                continue
            if tag == XS + "element":
                qn = prefix + ":" + child.get("name")
                self.elements[qn] = self.qname(child.get("type"), nsmap)
                if name in self.roots_files():
                    self.roots.append({"name": child.get("name"), "ns": prefix,
                                       "type": self.elements[qn]})
            elif tag == XS + "complexType":
                self.complex_type(prefix + ":" + child.get("name"), child, nsmap)
            else:
                fail("%s: unsupported top-level %s" % (name, tag))

    def roots_files(self):
        return [n for n in self.files if "/maindoc/" in n]

    def complex_type(self, qn, node, nsmap):
        items = [c for c in node if c.tag != XS + "annotation"]
        if len(items) != 1:
            fail("%s: expected one content model" % qn)
        model = items[0]
        if model.tag == XS + "sequence":
            if not once(model):
                fail("%s: occurrence on the sequence not supported" % qn)
            children = []
            for el in model:
                if el.tag == XS + "annotation":
                    continue
                if el.tag != XS + "element" or not el.get("ref"):
                    fail("%s: unsupported particle" % qn)
                mx = el.get("maxOccurs", "1")
                children.append((self.qname(el.get("ref"), nsmap), int(el.get("minOccurs", "1")),
                                 -1 if mx == "unbounded" else int(mx)))
            self.complex[qn] = children
            return
        if model.tag != XS + "simpleContent":
            fail("%s: unsupported content model" % qn)
        derivation = [c for c in model if c.tag != XS + "annotation"]
        if len(derivation) != 1 or derivation[0].tag not in (XS + "extension", XS + "restriction"):
            fail("%s: unsupported simpleContent" % qn)
        d = derivation[0]
        attributes = {}
        for a in d:
            if a.tag == XS + "annotation":
                continue
            if a.tag != XS + "attribute":
                fail("%s: unsupported %s" % (qn, a.tag))
            if a.get("use") not in (None, "optional", "required") or a.get("fixed") is not None:
                fail("%s/@%s: use or fixed not supported" % (qn, a.get("name")))
            attributes[a.get("name")] = a.get("use") == "required"
        kind = "extension" if d.tag == XS + "extension" else "restriction"
        self.simple[qn] = (kind, self.qname(d.get("base"), nsmap), attributes)

    def resolve_simple(self, qn):
        """(udt type, lexical base, [attributes]) of a cbc element type."""
        kind, base, attrs = self.simple[qn]
        if qn.startswith("cbc:"):
            if attrs or kind != "extension" or not base.startswith("udt:"):
                fail("%s: cbc type is not a plain extension of a udt type" % qn)
            return self.resolve_simple(base)
        # walk udt -> ccts -> built-in, collecting attributes (nearest wins)
        chain = []
        t = qn
        while t not in UBL_BUILTIN:
            if t not in self.simple:
                fail("cannot resolve %s" % t)
            chain.append(self.simple[t])
            t = self.simple[t][1]
        merged = []
        seen = {}
        for _, _, a in reversed(chain):
            for name, req in a.items():
                if name in seen:
                    merged[seen[name]]["required"] = req
                else:
                    seen[name] = len(merged)
                    merged.append({"name": name, "required": req, "default": None})
        if qn not in self.attribute_types:
            merged = []
        return qn, UBL_BUILTIN[t], merged

    def describe(self):
        types = {}
        listed = self.positive
        for t in [r["type"] for r in self.roots]:
            if t not in listed:
                fail("root type %s not in the positive list" % t)
        for t, wanted in sorted(listed.items()):
            if t not in self.complex:
                fail("positive list: unknown aggregate type %s" % t)
            xsd_children = [c for c in self.complex[t] if not c[0].startswith("ext:")]
            names = [c[0] for c in xsd_children]
            for w in wanted:
                if w not in names:
                    fail("positive list: %s is no child of %s" % (w, t))
            children = []
            for el, mn, mx in xsd_children:
                if el not in wanted:
                    if mn >= 1:
                        fail("positive list: required child %s of %s missing" % (el, t))
                    continue
                et = self.elements[el]
                if el.startswith("cac:"):
                    if et not in listed:
                        fail("positive list: type %s of %s/%s has no entry" % (et, t, el))
                    ctype = et
                else:
                    ctype, base, attrs = self.resolve_simple(et)
                    types[ctype] = {"kind": "simple", "base": base, "attributes": attrs}
                ns, _, local = el.partition(":")
                children.append({"name": local, "ns": ns, "type": ctype, "min": mn, "max": mx})
            types[t] = {"kind": "complex", "children": children}
        uris = {p: u for u, p in self.prefix_of.items() if p in ("inv", "cn", "cac", "cbc", "ext")}
        roots = [r for r in self.roots if r["type"] in listed]
        return {"namespaces": dict(sorted(uris.items())), "roots": roots,
                "skip": [{"ns": "ext", "name": "UBLExtensions"}],
                "types": dict(sorted(types.items()))}

    def en16931_report(self, rules_xsl):
        """Children allowed by the EN 16931 UBL binding (XSD minus the
        UBL-CR rules) compared with the positive list. Report only."""
        forbidden, anywhere = set(), set()
        for m in re.finditer(r'<xsl:if test="([^"]*)">\s*<svrl:failed-assert[^>]*?id="UBL-CR-\d+"',
                             rules_xsl, re.S):
            t = html.unescape(m.group(1))
            mm = re.fullmatch(r"not\(not\((.+)\)\)", t)
            if not mm or re.search(r"[@\[ ]", mm.group(1)):
                continue
            alts = [mm.group(1)]
            while any("(" in a for a in alts):
                nxt = []
                for a in alts:
                    g = re.search(r"\(([^()]*)\)", a)
                    if not g:
                        nxt.append(a)
                        continue
                    nxt.extend(a[:g.start()] + o + a[g.end():] for o in g.group(1).split("|"))
                alts = nxt
            for a in alts:
                (anywhere if a.startswith("//") else forbidden).add(a.lstrip("/"))

        def blocked(rel):
            return rel in forbidden or any(rel == a or rel.endswith("/" + a) for a in anywhere)

        allowed = {}

        def walk(t, rel, stack):
            for el, _, _ in self.complex.get(t, []):
                if el.startswith("ext:"):
                    continue
                r = rel + "/" + el if rel else el
                if blocked(r):
                    continue
                allowed.setdefault(t, set()).add(el)
                et = self.elements[el]
                if el.startswith("cac:") and et in self.complex and et not in stack:
                    walk(et, r, stack + [et])

        for r in self.roots:
            walk(r["type"], "", [r["type"]])
        missing = [(t, c) for t in sorted(allowed) for c in sorted(allowed[t])
                   if c not in self.positive.get(t, [])]
        extra = [(t, c) for t in sorted(self.positive) for c in self.positive[t]
                 if c not in allowed.get(t, set())]
        return missing, extra


CII_ROOT = "/rsm:CrossIndustryInvoice"
HEADER_SETTLEMENT = "/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/"
# context predicate -> condition name (gen-syntaxmodel.py knows the same names)
CODE_CONDITIONS = {
    '[ram:ChargeIndicator/udt:Indicator="false"]': "Allowance",
    '[ram:ChargeIndicator/udt:Indicator="true"]': "Charge",
    '[ram:TypeCode="130"]': "Document130",
    '[ram:TypeCode="50"]': "Document50",
    '[ram:TypeCode="916"]': "Document916",
    '[not (@listID)]': "NoListID",
    '[@listID="5153"]': "ListID5153",
    '[@currencyID=../../ram:InvoiceCurrencyCode]': "InvoiceCurrency",
    '[@currencyID=../../ram:TaxCurrencyCode]': "TaxCurrency",
    '[@currencyID=' + HEADER_SETTLEMENT + 'ram:InvoiceCurrencyCode]': "InvoiceCurrency",
    '[@currencyID=' + HEADER_SETTLEMENT + 'ram:TaxCurrencyCode]': "TaxCurrency",
}
# predicates of other rules that can precede a code rule in its pattern
OTHER_CONDITIONS = {
    '[ not(@currencyID=../../ram:InvoiceCurrencyCode) and  not(@currencyID=../../ram:TaxCurrencyCode)]':
        "OtherCurrency",
    '[ not(@currencyID=' + HEADER_SETTLEMENT + 'ram:InvoiceCurrencyCode) and  not(@currencyID=' +
    HEADER_SETTLEMENT + 'ram:TaxCurrencyCode)]': "OtherCurrency",
    '[ not(not (@listID)) and  not(@listID="5153")]': "OtherListID",
    '[ not(@listID="5153") and  not(not (@listID))]': "OtherListID",
}
# conditions on the same element that exclude each other
EXCLUSIVE = [{"Allowance", "Charge"}, {"Document130", "Document50", "Document916"},
             {"NoListID", "ListID5153", "OtherListID"}, {"OtherCurrency", "InvoiceCurrency"},
             {"OtherCurrency", "TaxCurrency"}]
SCH = "{http://purl.oclc.org/dsdl/schematron}"


def parse_context(context, known):
    """(path without predicates, [[condition, element path]]) of a rule
    context; the condition is None for a predicate outside known."""
    conditions = []
    path = ""
    rest = context
    while rest:
        mp = re.match(r"([^\[]*)(\[[^\]]*\])?", rest)
        if mp.end() == 0:
            fail("unsupported context %s" % context)
        path += mp.group(1)
        if mp.group(2):
            conditions.append([known.get(mp.group(2)), path])
        rest = rest[mp.end():]
    return path, conditions


def exclusive(a, b):
    """True if no node meets both condition lists."""
    for na, pa in a:
        for nb, pb in b:
            if pa == pb and na != nb and any(na in g and nb in g for g in EXCLUSIVE):
                return True
    return False


# business rules of the Factur-X schematron that check a code against the list
# its @listID names, with their relative context and the one CII path it selects
# (gen-syntaxmodel.py checks that the model has no other)
LISTID_BUSINESS = {
    "BR-FXEXT-27": ("//ram:ApplicableProductCharacteristic/ram:TypeCode",
                    CII_ROOT + "/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem/"
                    "ram:SpecifiedTradeProduct/ram:ApplicableProductCharacteristic/ram:TypeCode"),
}


def parse_listid_test(stem, aid, test):
    """[[listID ('' = none), codes]] of a test "not(contains(normalize-space(.),
    ' ')) and ((cond and contains(' codes ', concat(' ', normalize-space(.),
    ' '))) or ...)" where cond is "(not(@listID) or @listID = 'X')" or
    "@listID = 'X'"; anything else stops the extraction."""
    # the lists before white space is collapsed: codes separated by single blanks
    for raw in re.findall(r"contains\('([^']*)'", test):
        if raw != " " and not re.fullmatch(r" [^\s]+( [^\s]+)* ", raw):
            fail("%s: %s: a list is not single-spaced" % (stem, aid))
    t = re.sub(r"\s+", " ", test).strip()
    head = "not(contains(normalize-space(.), ' ')) and ( "
    if not t.startswith(head) or not t.endswith(" )"):
        fail("%s: unsupported test of %s" % (stem, aid))
    body = t[len(head):-2]
    alt_re = re.compile(r"\((\(not\(@listID\) or @listID = '([\w-]+)'\)|@listID = '([\w-]+)') and "
                        r"contains\(' ([^']*) ', concat\(' ', normalize-space\(\.\), ' '\)\)\)")
    choices = []
    pos = 0
    while True:
        mm = alt_re.match(body, pos)
        if not mm:
            fail("%s: unsupported alternative in %s at %d" % (stem, aid, pos))
        listid = mm.group(2) or mm.group(3)
        codes = mm.group(4).split(" ")
        if any(not c for c in codes) or " ".join(codes) != mm.group(4):
            fail("%s: %s: the list of %s is not single-spaced" % (stem, aid, listid))
        if any(any(ord(ch) > 126 or ord(ch) < 33 for ch in c) for c in codes):
            fail("%s: %s: a code of %s outside printable ASCII" % (stem, aid, listid))
        if mm.group(2):
            choices.append(["", sorted(set(codes))])
        choices.append([listid, sorted(set(codes))])
        pos = mm.end()
        if pos == len(body):
            break
        if not body.startswith(" or ", pos):
            fail("%s: unsupported test of %s at %d" % (stem, aid, pos))
        pos += 4
    return choices


def extract_codes(files, entry):
    """{profiles, lists, rules}: rules [profile, assert id, key, [[condition,
    element path]], list index] sorted by key, profile and id; the key is the
    CII path of the value without predicates and list index ('.../@attr' for
    an attribute), the element path that of the element carrying the
    predicate; lists de-duplicated by content, codes sorted.
    Schematron fires only the first rule of a pattern that matches a node:
    an earlier rule with the same path must exclude the code rule by its
    conditions; the only shadowing supported is the VAT total in the invoice
    currency before the one in the VAT accounting currency, which adds the
    condition NotInvoiceCurrency."""
    lists = []
    list_index = {}
    rules = []
    listid_rules = {}
    test_re = re.compile(r"string-length\(\$(\w+)\)=0 or document\('([^']+)'\)/codedb/cl\[@id=(\d+)\]"
                         r"/enumeration\[@value=\$(\w+)\]")
    known = dict(CODE_CONDITIONS)
    known.update(OTHER_CONDITIONS)
    for profile, stem in entry["profiles"].items():
        sch = ET.fromstring(files[stem + ".sch"])
        db = ET.fromstring(files[stem + "_codedb.xml"])
        codedb = {}
        for cl in db:
            values = [e.get("value") for e in cl]
            if cl.tag != "cl" or any(e.tag != "enumeration" for e in cl) or any(v is None for v in values):
                fail("%s_codedb.xml: unexpected structure" % stem)
            codedb[cl.get("id")] = sorted(set(values))
        for pattern in sch.iter(SCH + "pattern"):
            earlier = []
            for rule in pattern.findall(SCH + "rule"):
                context = rule.get("context")
                path, conditions = parse_context(context, known)
                lets = dict((l.get("name"), l.get("value")) for l in rule.findall(SCH + "let"))
                for a in rule.findall(SCH + "assert"):
                    test = a.get("test")
                    if a.get("id") in LISTID_BUSINESS:
                        aid = a.get("id")
                        if context != LISTID_BUSINESS[aid][0]:
                            fail("%s: assert %s has the context %s" % (stem, aid, context))
                        if pattern.findall(SCH + "rule")[0] is not rule:
                            fail("%s: assert %s is not in the first rule of its pattern" % (stem, aid))
                        if a.get("flag") != "fatal":
                            fail("%s: assert %s has flag %s" % (stem, aid, a.get("flag")))
                        # the lists get their index after those of the code asserts
                        row = [aid, [profile], LISTID_BUSINESS[aid][1], parse_listid_test(stem, aid, test)]
                        prev = listid_rules.get(aid)
                        if prev is None:
                            listid_rules[aid] = row
                        elif prev[2:] != row[2:]:
                            fail("assert %s differs between profiles" % aid)
                        else:
                            prev[1].append(profile)
                        continue
                    if "codedb" not in test:
                        continue
                    mm = test_re.fullmatch(test)
                    if not mm or mm.group(1) != mm.group(4) or mm.group(1) not in lets:
                        fail("%s: unsupported code assert %s" % (stem, a.get("id")))
                    if not mm.group(2).endswith(stem.split("/")[1] + "_codedb.xml"):
                        fail("%s: assert %s uses another codedb" % (stem, a.get("id")))
                    if a.get("flag") not in (None, "fatal"):
                        fail("%s: code assert %s has flag %s" % (stem, a.get("id"), a.get("flag")))
                    value = lets[mm.group(1)]
                    if value != "." and not re.fullmatch(r"@\w+", value):
                        fail("%s: assert %s checks %s" % (stem, a.get("id"), value))
                    if not path.startswith(CII_ROOT + "/") or re.search(r"[^\w:/.-]", path):
                        fail("%s: unsupported context %s" % (stem, context))
                    if any(c[0] not in CODE_CONDITIONS.values() for c in conditions):
                        fail("%s: unsupported predicate in %s" % (stem, context))
                    checked = [list(c) for c in conditions]
                    for e_path, e_conditions in earlier:
                        # a relative or '//' context can select the same node
                        if not e_path.startswith(CII_ROOT + "/") and \
                                ("/" + path).endswith("/" + e_path.lstrip("/")):
                            fail("%s: assert %s may be shadowed by the rule %s" % (stem, a.get("id"), e_path))
                        if e_path != path or exclusive(e_conditions, conditions):
                            continue
                        names = [c[0] for c in e_conditions]
                        if names == ["InvoiceCurrency"] and [c[0] for c in conditions] == ["TaxCurrency"]:
                            checked.append(["NotInvoiceCurrency", e_conditions[0][1]])
                            continue
                        fail("%s: assert %s is shadowed by the rule %s" % (stem, a.get("id"), e_path))
                    key = path if value == "." else path + "/" + value
                    codes = codedb.get(mm.group(3))
                    if codes is None:
                        fail("%s: assert %s uses unknown list %s" % (stem, a.get("id"), mm.group(3)))
                    if any(not c or any(ord(ch) > 126 or ord(ch) < 33 for ch in c) for c in codes):
                        fail("%s: list %s has a code outside printable ASCII" % (stem, mm.group(3)))
                    t = tuple(codes)
                    if t not in list_index:
                        list_index[t] = len(lists)
                        lists.append(codes)
                    rules.append([profile, a.get("id"), key, sorted(checked), list_index[t]])
                earlier.append((path, conditions))
    order = list(entry["profiles"])
    rules.sort(key=lambda r: (r[2], order.index(r[0]), r[1]))
    ids = [r[1] for r in rules]
    if len(ids) != len(set(ids)):
        fail("an assert id occurs twice")
    if sorted(listid_rules) != sorted(LISTID_BUSINESS):
        fail("not found: %s" % ", ".join(sorted(set(LISTID_BUSINESS) - set(listid_rules))))
    for row in listid_rules.values():
        for choice in row[3]:
            t = tuple(choice[1])
            if t not in list_index:
                list_index[t] = len(lists)
                lists.append(choice[1])
            choice[1] = list_index[t]
    return {"source": entry["title"], "profiles": order, "lists": lists, "rules": rules,
            "listid_rules": [listid_rules[k] for k in sorted(listid_rules)]}


# context and count predicates of the cardinality asserts -> condition name
# (gen-syntaxmodel.py knows the same names); the code conditions are reused
CARD_CONDITIONS = {
    '[ram:ChargeIndicator/udt:Indicator="false"]': "Allowance",
    '[ram:ChargeIndicator/udt:Indicator="true"]': "Charge",
    '[ram:TypeCode="130"]': "Document130",
    '[ram:TypeCode="50"]': "Document50",
    '[ram:TypeCode="916"]': "Document916",
    '[ram:ID/@schemeID="VA"]': "SchemeVA",
    '[ram:ID/@schemeID="FC"]': "SchemeFC",
    '[@currencyID=../../ram:InvoiceCurrencyCode]': "InvoiceCurrency",
    '[@currencyID=../../ram:TaxCurrencyCode]': "TaxCurrency",
    '[@currencyID=' + HEADER_SETTLEMENT + 'ram:InvoiceCurrencyCode]': "InvoiceCurrency",
    '[@currencyID=' + HEADER_SETTLEMENT + 'ram:TaxCurrencyCode]': "TaxCurrency",
}
# predicates of rules without cardinality asserts that share a pattern with them
CARD_OTHER_CONDITIONS = {
    '[ not(ram:ChargeIndicator/udt:Indicator="false") and  not(ram:ChargeIndicator/udt:Indicator="true")]':
        "OtherIndicator",
    '[ not(ram:ID/@schemeID="VA") and  not(ram:ID/@schemeID="FC")]': "OtherScheme",
    '[ not(ram:TypeCode="916") and  not(ram:TypeCode="50") and  not(ram:TypeCode="130")]': "OtherDocument",
}
CARD_EXCLUSIVE = EXCLUSIVE + [{"Allowance", "Charge", "OtherIndicator"},
                              {"Document130", "Document50", "Document916", "OtherDocument"},
                              {"SchemeVA", "SchemeFC", "OtherScheme"}]
CARD_TESTS = {"<=": "max", "le": "max", "=": "exact", ">=": "min"}
# predicates only on the counted child (the first step of a counted path);
# the type code of a referenced document as written (=) or with white space
# collapsed (normalize-space)
CARD_CHILD_CONDITIONS = {
    '[not(ram:TypeCode)]': "NoTypeCode",
    "[ram:TypeCode='50']": "Document50",
    "[ram:TypeCode='130']": "Document130",
    "[normalize-space(ram:TypeCode) = '130']": "NormDocument130",
    "[normalize-space(ram:TypeCode) = '916']": "NormDocument916",
}
# the business rules of the Factur-X schematron that are cardinality asserts,
# with their relative context and the one CII path it selects (gen-syntaxmodel.py
# checks that the model has no other)
CARD_BUSINESS = {
    "BR-FXEXT-13": ("//ram:IncludedSupplyChainTradeLineItem/ram:SpecifiedLineTradeAgreement",
                    CII_ROOT + "/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem/"
                    "ram:SpecifiedLineTradeAgreement"),
    "BR-FXEXT-14": ("//ram:IncludedSupplyChainTradeLineItem/ram:SpecifiedLineTradeAgreement",
                    CII_ROOT + "/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem/"
                    "ram:SpecifiedLineTradeAgreement"),
}
# CII-SR count asserts of another form, rewritten to a count below a context:
# id -> (test, context relative to the rule context or '//...', count test)
CARD_SR_REWRITE = {
    # "no country of origin or one identifier in it": at most and at least one
    # identifier in every country of origin
    "CII-SR-090": ("not (ram:OriginTradeCountry) or (count(ram:OriginTradeCountry/ram:ID) =1)",
                   "ram:OriginTradeCountry", "count(ram:ID) = 1"),
    # from the root: every header settlement (gen-syntaxmodel.py expands
    # '//' to the paths of the model)
    "CII-SR-469": ("count(//ram:ApplicableHeaderTradeSettlement/ram:PaymentReference) <= 1",
                   "//ram:ApplicableHeaderTradeSettlement", "count(ram:PaymentReference) <= 1"),
    # "no person name and department name in the contacts of the seller (the
    # buyer)": the same in the party (kind notboth: not both paths occur);
    # without the party neither occurs
    "CII-SR-465": ("not(ram:SellerTradeParty/ram:DefinedTradeContact/ram:PersonName and "
                   "ram:SellerTradeParty/ram:DefinedTradeContact/ram:DepartmentName)", "ram:SellerTradeParty",
                   "not(ram:DefinedTradeContact/ram:PersonName and ram:DefinedTradeContact/ram:DepartmentName)"),
    "CII-SR-466": ("not(ram:BuyerTradeParty/ram:DefinedTradeContact/ram:PersonName and "
                   "ram:BuyerTradeParty/ram:DefinedTradeContact/ram:DepartmentName)", "ram:BuyerTradeParty",
                   "not(ram:DefinedTradeContact/ram:PersonName and ram:DefinedTradeContact/ram:DepartmentName)"),
}
# CII-SR asserts with count() that are no cardinality check, with the reason
CARD_SR_SKIP = {
    "CII-SR-462": "compares the values of every VAT due date type code (distinct-values)",
    "CII-SR-467": "compares the payment means type codes; BR rule table (LandrixEInvoiceCheck)",
    "CII-SR-468": "compares the payment means texts; BR rule table (LandrixEInvoiceCheck)",
    "CII-SR-470": "a payment means of type 30 or 58 without an account: a value rule",
}
CEN = "CEN"
# the severity the XRechnung CII scenarios of the KoSIT XRechnung configuration
# 3.0.2 (standard, extension, CVD) give CII-SR asserts instead of their flag
# (customLevel); fx-card-oracle.py compares it with the levels in the KoSIT
# reports
CEN_XRECHNUNG_LEVELS = {
    "CII-SR-452": "error",
    "CII-SR-453": "error",
    "CII-SR-454": "error",
    "CII-SR-465": "error",
    "CII-SR-466": "error",
    "CII-SR-475": "information",
    "CII-SR-476": "information",
}


def card_exclusive(a, b):
    """True if no node meets both condition lists."""
    for na, pa in a:
        for nb, pb in b:
            if pa == pb and na != nb and any(na in g and nb in g for g in CARD_EXCLUSIVE):
                return True
    return False


def card_overlap(e, a):
    """True if the contexts e and a (absolute, '//...' or relative) can
    select the same node, predicates ignored; a relative context matches
    like '//' before it."""
    # predicates are dropped: the check may only report more overlaps
    e, a = re.sub(r"\[[^\]]*\]", "", e), re.sub(r"\[[^\]]*\]", "", a)
    e = e if e.startswith("/") else "//" + e
    a = a if a.startswith("/") else "//" + a
    er, ar = e.startswith("//"), a.startswith("//")
    es, as_ = e[1:] if er else e, a[1:] if ar else a
    if er and ar:
        return es.endswith(as_) or as_.endswith(es)
    if er:
        return as_.endswith(es)
    if ar:
        return es.endswith(as_)
    return e == a


def card_rows(sch, stem, label, by_id, sr_only):
    """Adds the cardinality asserts of one schematron to by_id (see
    extract_cards); sr_only: only the CII-SR asserts."""
    known = dict(CARD_CONDITIONS)
    known.update(CARD_OTHER_CONDITIONS)
    step = r"(?:ram|udt|qdt):\w+"
    notboth_re = re.compile(r"not\((%s)/(%s) and (%s)/(%s)\)" % (step, step, step, step))
    test_re = re.compile(r"(\(\s*)?count\((%s)(\[[^\]]*\])?(/%s)?\)\s*(<=|=|>=| le )\s*(\d+)(?(1)\s*\))" % (step, step))
    for pattern in sch.iter(SCH + "pattern"):
        earlier = []
        for rule in pattern.findall(SCH + "rule"):
            context = rule.get("context")
            if context.startswith("/"):
                path, conditions = parse_context(context, known)
            else:
                path, conditions = context, []
            for a in rule.findall(SCH + "assert"):
                aid = a.get("id") or ""
                apath = path
                test = re.sub(r"\s+", " ", a.get("test")).strip()
                severity = a.get("flag")
                if aid.startswith("CII-SR-"):
                    # a rewritten assert must keep its test in every source
                    # (checked before the count filter, so it cannot vanish)
                    if aid in CARD_SR_REWRITE:
                        old, sub, test = CARD_SR_REWRITE[aid]
                        if re.sub(r"\s+", " ", a.get("test")).strip() != old:
                            fail("%s: assert %s has another test" % (stem, aid))
                        apath = sub if sub.startswith("//") else path + "/" + sub
                    elif "count(" not in test or aid in CARD_SR_SKIP:
                        continue
                    if severity not in ("fatal", "warning"):
                        fail("%s: assert %s has flag %s" % (stem, aid, severity))
                elif sr_only:
                    continue
                elif aid in CARD_BUSINESS:
                    if context != CARD_BUSINESS[aid][0]:
                        fail("%s: assert %s has the context %s" % (stem, aid, context))
                    apath = CARD_BUSINESS[aid][1]
                elif not aid.startswith("FX-SCH-A-") or "codedb" in test:
                    continue
                if not aid.startswith("CII-SR-") and severity != "fatal":
                    fail("%s: cardinality assert %s has flag %s" % (stem, aid, severity))
                mm = test_re.fullmatch(test)
                nb = notboth_re.fullmatch(test) if aid.startswith("CII-SR-") else None
                if nb:
                    if nb.group(1) != nb.group(3):
                        fail("%s: assert %s pairs two paths of different first steps" % (stem, aid))
                    kind, child, child_cond, n = "notboth", "%s/%s|%s/%s" % nb.groups(), None, 1
                elif mm:
                    kind, n = CARD_TESTS[mm.group(5).strip()], int(mm.group(6))
                    child = mm.group(2) + (mm.group(4) or "")
                    child_cond = None
                    if mm.group(3):
                        child_cond = CARD_CONDITIONS.get(mm.group(3), CARD_CHILD_CONDITIONS.get(mm.group(3)))
                        if child_cond is None:
                            fail("%s: unsupported predicate in assert %s" % (stem, aid))
                        # ../../ reaches the header settlement only from the header summation
                        if "../.." in mm.group(3) and \
                                apath != HEADER_SETTLEMENT + "ram:SpecifiedTradeSettlementHeaderMonetarySummation":
                            fail("%s: assert %s compares with ../.. below %s" % (stem, aid, apath))
                    if mm.group(4) and not aid.startswith("CII-SR-"):
                        fail("%s: assert %s counts a path" % (stem, aid))
                elif re.fullmatch(r"@\w+", test) and not aid.startswith("CII-SR-"):
                    kind, child, child_cond, n = "attr", test, None, 1
                else:
                    fail("%s: unsupported assert %s: %s" % (stem, aid, test))
                if not (apath.startswith(CII_ROOT + "/") or apath.startswith("//")) or \
                        re.search(r"[^\w:/.-]", apath):
                    fail("%s: unsupported context %s" % (stem, context))
                if any(c[0] not in CARD_CONDITIONS.values() for c in conditions):
                    fail("%s: unsupported predicate in %s" % (stem, context))
                if apath.startswith("//") and conditions:
                    fail("%s: assert %s: a '//' context with a predicate" % (stem, aid))
                for e_path, e_conditions in earlier:
                    if card_overlap(e_path, path) and \
                            (e_path != path or not card_exclusive(e_conditions, conditions)):
                        fail("%s: assert %s may be shadowed by the rule %s" % (stem, aid, e_path))
                row = [aid, None, apath, sorted([list(c) for c in conditions]), kind, child, child_cond, n,
                       severity]
                prev = by_id.get(aid)
                if prev is None:
                    row[1] = [label]
                    by_id[aid] = row
                elif prev[2:8] != row[2:8] or (prev[8] != row[8] and not (
                        label == CEN and aid in CEN_XRECHNUNG_LEVELS)):
                    # another flag in CEN only where the XRechnung level
                    # replaces it (the row keeps the Factur-X flag)
                    fail("assert %s differs between %s and %s" % (aid, prev[1][0], label))
                else:
                    prev[1].append(label)
            earlier.append((path, conditions))


def extract_cards(files, entry, cen_files, cen_entry):
    """{profiles, rules}: the cardinality asserts of the Factur-X schematron
    (FX-SCH-A-... with count(child)<=n, =n, >=n or a required attribute),
    the business rules of CARD_BUSINESS and the CII-SR count asserts of
    the Factur-X and of the CEN schematron (label CEN; also in Factur-X
    with the same content).
    rules [assert id, [profiles], context, [[condition, element path]],
    kind, child, child condition, n, flag] sorted by context, child and id;
    the context is the CII path without predicates ('//' and a path: every
    node of the model it selects), the child a qualified name, a path of
    two (CII-SR only) or '@' and an attribute name, the child condition the
    name of the predicate on the counted child or the first step of its
    path (None without one), the flag fatal or warning (cen_levels: the
    severity XRechnung gives some CII-SR asserts instead); an identifier that
    occurs in several profiles has the same content in each. As for the
    code asserts, a rule shadowed by an earlier rule of its pattern stops
    the extraction unless their conditions exclude each other."""
    by_id = {}
    order = list(entry["profiles"])
    for profile, stem in entry["profiles"].items():
        card_rows(ET.fromstring(files[stem + ".sch"]), stem, profile, by_id, False)
    card_rows(ET.fromstring(cen_files[cen_entry["schematron"]]), cen_entry["schematron"], CEN, by_id, True)
    missing = sorted(set(CARD_SR_REWRITE) - set(by_id))
    if missing:
        fail("not found: %s" % ", ".join(missing))
    rules = sorted(by_id.values(), key=lambda r: (r[2], r[5], r[0]))
    for r in rules:
        r[1].sort(key=(order + [CEN]).index)
    unknown = sorted(set(CEN_XRECHNUNG_LEVELS) - set(r[0] for r in rules if CEN in r[1]))
    if unknown:
        fail("CEN_XRECHNUNG_LEVELS: no CEN rule %s" % ", ".join(unknown))
    return {"source": entry["title"] + "; " + cen_entry["title"], "profiles": order, "rules": rules,
            "cen_levels": dict(sorted(CEN_XRECHNUNG_LEVELS.items()))}


def load_positive(entry):
    return json.load(io.open(os.path.join(HERE, entry["positive_list"]), encoding="utf-8"))


def write_or_check(entry, data, check):
    text = json.dumps(data, indent=1, sort_keys=False) + "\n"
    out = os.path.join(HERE, entry["output"])
    if check:
        current = io.open(out, encoding="utf-8").read() if os.path.exists(out) else ""
        if current.replace("\r\n", "\n") != text:
            sys.stderr.write("extract-xsd: %s is not up to date\n" % out)
            return 1
        print("extract-xsd: %s up to date" % entry["output"])
        return 0
    io.open(out, "w", encoding="utf-8", newline="\n").write(text)
    if "types" in data:
        print("extract-xsd: wrote %s (%d types)" % (out, len(data["types"])))
    else:
        print("extract-xsd: wrote %s (%d rules%s)" % (out, len(data["rules"]),
                                                      ", %d lists" % len(data["lists"]) if "lists" in data else ""))
    return 0


def main(argv):
    args = argv[1:]
    if any(a not in ("--check", "--report") for a in args) or len(args) > 1:
        fail("unknown argument; usage: extract-xsd.py [--check | --report]")
    check = "--check" in args
    manifest = json.load(io.open(os.path.join(HERE, "manifest.json"), encoding="utf-8"))
    ubl_entry = manifest["ubl"]
    ubl_files = load_files(ubl_entry)
    ubl = UblSchema(ubl_files, ubl_entry, load_positive(ubl_entry))
    if "--report" in args:
        rules = ubl_files[ubl_entry["en16931_rules"]].decode("utf-8")
        missing, extra = ubl.en16931_report(rules)
        print("EN 16931 children missing from the positive list: %d" % len(missing))
        for t, c in missing:
            print("  %s %s" % (t, c))
        print("positive list entries outside the EN 16931 binding: %d" % len(extra))
        for t, c in extra:
            print("  %s %s" % (t, c))
        return 0
    cii_entry = manifest["cii"]
    result = write_or_check(cii_entry, Schema(load_files(cii_entry), cii_entry["main"]).describe(), check)
    codes_entry = manifest["cii-codes"]
    codes_files = load_files(codes_entry)
    result = write_or_check(codes_entry, extract_codes(codes_files, codes_entry), check) or result
    cards_entry = dict(codes_entry, output=codes_entry["cards_output"])
    cen_entry = manifest["cen-cii"]
    result = write_or_check(cards_entry, extract_cards(codes_files, codes_entry, load_files(cen_entry), cen_entry),
                            check) or result
    return write_or_check(ubl_entry, ubl.describe(), check) or result


if __name__ == "__main__":
    sys.exit(main(sys.argv))
