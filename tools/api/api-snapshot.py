#!/usr/bin/env python3
"""Compares the public interface of the stable units with the recorded one.

From release 1.0 on, the stable units (README, section Public API) are
covered by semantic versioning. This script lists every public declaration of
their interface sections, one line per type, enumeration member, field,
method, property, constant and routine, and compares the list with the
committed one in tools/api/baseline/<unit>.txt.

Not compared: private sections, comments, the uses clause, what a property
reads or writes behind its name (only whether it can be read and written) and
the order of members, except the fields of a record (typed constants need it),
closed enumerations and TXRechnungVersion of the XRechnung-for-Delphi adapter
(their ordinal values are recorded). The generated syntax models
LandrixEInvoiceCII and LandrixEInvoiceUBL are left out: their members follow
the schema of the standard.

Usage:
  python tools/api/api-snapshot.py --check     exit 1 if something was removed,
                                               changed or added
  python tools/api/api-snapshot.py --update    record additions; stops at
                                               removed or changed declarations
  python tools/api/api-snapshot.py --update --breaking
                                               record these too: for a major
                                               release, before 1.0, or where
                                               the README allows it in a minor
                                               one (a new last parameter with a
                                               default, a replaced rule set)

A new member of a closed enumeration counts as changed, and so does another
condition ($IFDEF) around a declaration. The directive overload and the values of LandrixEInvoiceVersion and
LandrixEInvoicePdfMax... are not compared.
"""

import argparse
import io
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
BASELINE = os.path.join(HERE, "baseline")
# Enumerations whose ordinal values are promised too (stored by applications).
ORDINALS_FIXED = ("TXRechnungVersion",)
# Enumerations that get no further members: a new one is a breaking change.
CLOSED = ("TLandrixEInvoiceDiagnosticSeverity", "TLandrixInvoicePaymentTermsType")
# Constants whose value is not promised (prefixes of their names).
VALUE_FREE = ("LandrixEInvoiceVersion", "LandrixEInvoicePdfMax")
GENERATED_MODELS = ("LandrixEInvoiceCII", "LandrixEInvoiceUBL")

TOKEN = re.compile(r"""
    (?P<directive>\{\$[^}]*\})
  | (?P<comment>\{[^}]*\}|\(\*.*?\*\)|//[^\n]*)
  | (?P<string>(?:'(?:[^'\n]|'')*'|\#\$?[0-9A-Fa-f]+)+)
  | (?P<word>[A-Za-z_][A-Za-z0-9_]*)
  | (?P<number>\$[0-9A-Fa-f]+|\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)
  | (?P<symbol>\.\.|:=|<>|<=|>=|[-+*/=<>()\[\],;:.^@&])
  | (?P<space>\s+)
""", re.X | re.S)

ROUTINES = ("procedure", "function", "constructor", "destructor", "operator")
SECTIONS = ("type", "const", "var", "resourcestring", "threadvar")
VISIBILITY = ("private", "protected", "public", "published")
DIRECTIVES = ("overload", "virtual", "dynamic", "override", "abstract", "reintroduce", "stdcall", "cdecl", "inline",
              "static", "deprecated", "platform", "default")


class ApiError(Exception):
    pass


def tokens_of(text, unit):
    """The tokens of the interface section, with the conditional directives:
    a declaration is listed with the conditions it stands in."""
    result = []
    pos = 0
    while pos < len(text):
        m = TOKEN.match(text, pos)
        if not m:
            raise ApiError("%s: unexpected character %r" % (unit, text[pos:pos + 20]))
        pos = m.end()
        if m.lastgroup in ("comment", "space"):
            continue
        if m.lastgroup == "directive":
            if re.match(r"\{\$(IF|ELSE|END|IFEND)", m.group(), re.I):
                result.append(re.sub(r"\s+", " ", m.group()))
            continue
        result.append(m.group())
    return result


def join(tokens):
    """The tokens as text with uniform spacing."""
    out = ""
    for t in tokens:
        if out and not (t in ",;:)].^" or t == ".." or out[-1] in "([.^@" or (t in "([" and out[-1].isalnum())):
            out += " "
        out += t
    return out


class Parser:
    def __init__(self, unit, tokens):
        self.unit = unit
        self.t = tokens
        self.i = 0
        self.lines = []
        self.conditions = []

    def peek(self, ahead=0):
        return self.t[self.i + ahead] if self.i + ahead < len(self.t) else ""

    def low(self, ahead=0):
        return self.peek(ahead).lower()

    def next(self):
        if self.i >= len(self.t):
            raise ApiError("%s: unexpected end of the interface" % self.unit)
        self.i += 1
        return self.t[self.i - 1]

    def expect(self, what):
        t = self.next()
        if t.lower() != what:
            raise ApiError("%s: %r expected, %r found near %r" % (self.unit, what, t,
                           join(self.t[max(0, self.i - 12):self.i + 4])))

    def until_semicolon(self):
        """The tokens up to the next ';' outside brackets and nested records."""
        out = []
        depth = 0
        while True:
            t = self.next()
            if t == ";" and depth == 0:
                return out
            if t in "([" or t.lower() == "record":
                depth += 1
            elif t in ")]" or t.lower() == "end":
                depth -= 1
            out.append(t)

    def directives(self):
        out = []
        while self.low() in DIRECTIVES and self.peek(1) not in (":", ",", "="):
            directive = " ".join(self.until_semicolon())
            if directive.lower() != "overload":  # a further overload changes no call
                out.append(directive)
        return "".join("; " + d for d in out)

    def add(self, line):
        self.lines.append("".join("[%s] " % c for c in self.conditions) + line)

    def directive(self):
        """Follows a conditional directive between two declarations."""
        text = self.next()[2:-1].strip()
        word = text.split(" ")[0].upper()
        if word.startswith("IF") and word != "IFEND":
            self.conditions.append(text)
        elif word in ("ENDIF", "IFEND"):
            self.conditions.pop()
        elif word == "ELSE":
            self.conditions[-1] = "not (%s)" % self.conditions[-1]
        else:
            raise ApiError("%s: directive %s is not supported" % (self.unit, text))

    def names(self):
        out = [self.next()]
        while self.peek() == ",":
            self.next()
            out.append(self.next())
        return out

    def property_line(self):
        decl = self.until_semicolon()
        depth = 0
        for k, t in enumerate(decl):
            if t in "([":
                depth += 1
            elif t in ")]":
                depth -= 1
            elif depth == 0 and t.lower() in ("read", "write", "default", "stored", "index"):
                break
        else:
            k = len(decl)
        access = [t.lower() for t in decl[k:] if t.lower() in ("read", "write")]
        return join(decl[:k] + access) + self.directives()

    def body(self, name, is_class):
        """Members of a class or record up to its end."""
        visibility = "public"
        while True:
            word = self.low()
            if word.startswith("{$"):
                self.directive()
            elif word == "end":
                self.next()
                return
            elif word == "strict" and self.low(1) in ("private", "protected"):
                self.next()
            elif is_class and word in VISIBILITY and self.peek(1) not in (":", ","):
                visibility = self.next().lower()
            else:
                where = name + ("." if visibility in ("public", "published") else " %s." % visibility)
                is_static = ""
                if word == "class" and self.low(1) in ROUTINES + ("property", "var"):
                    is_static = self.next().lower() + " "
                    word = self.low()
                if word in ROUTINES:
                    self.next()
                    line = join(self.until_semicolon())
                    line = "%s%s%s %s" % (where, is_static, word, line) + self.directives()
                elif word == "property":
                    self.next()
                    line = "%s%sproperty %s" % (where, is_static, self.property_line())
                elif word == "case":
                    raise ApiError("%s: variant record %s is not supported" % (self.unit, name))
                else:
                    names = self.names()
                    self.expect(":")
                    kind = join(self.until_semicolon())
                    if visibility != "private":
                        for n in names:
                            self.add("%s%s: %s" % (where, n, kind))
                    continue
                if visibility != "private":
                    self.add(line)

    def type_declaration(self):
        name = self.next()
        self.expect("=")
        prefix = ""
        if self.low() == "packed":
            prefix = self.next().lower() + " "
        word = self.low()
        if word == "(":
            self.next()
            self.add("%s = enumeration" % name)
            ordinal = -1
            while True:
                ordinal += 1
                member = self.next()
                value = ""
                if self.peek() == "=":
                    self.next()
                    value = " = " + self.next()
                elif name in ORDINALS_FIXED + CLOSED:
                    value = " = %d" % ordinal
                self.add("%s.%s%s" % (name, member, value))
                t = self.next()
                if t == ")":
                    break
                if t != ",":
                    raise ApiError("%s: unexpected %r in %s" % (self.unit, t, name))
            self.expect(";")
        elif word == "record":
            self.next()
            self.add("%s = %srecord" % (name, prefix))
            self.body(name, False)
            self.expect(";")
        elif word in ("class", "object", "interface") and self.low(1) != "of":
            self.next()
            if self.peek() == ";":
                self.next()  # forward declaration
                return
            ancestor = ""
            if self.peek() == "(":
                start = self.i
                while self.next() != ")":
                    pass
                ancestor = join(self.t[start:self.i])
            self.add("%s = %s%s" % (name, word, ancestor))
            if self.peek() != ";":
                self.body(name, True)
            self.expect(";")
        else:
            self.add("%s = %s%s" % (name, prefix, join(self.until_semicolon())))

    def run(self):
        section = ""
        while self.i < len(self.t):
            word = self.low()
            if word.startswith("{$"):
                self.directive()
            elif word == "uses":
                self.next()
                self.until_semicolon()
            elif word in SECTIONS:
                section = word
                self.next()
            elif word in ROUTINES:
                self.next()
                self.add("%s %s" % (word, join(self.until_semicolon())) + self.directives())
            elif section == "type":
                self.type_declaration()
            elif section == "const" and self.peek().startswith(VALUE_FREE):
                self.add("const " + self.peek())
                self.until_semicolon()
            elif section:
                self.add("%s %s" % (section, join(self.until_semicolon())))
            else:
                raise ApiError("%s: unexpected %r" % (self.unit, self.peek()))
        return self.lines


def stable_units():
    names = []
    folder = os.path.join(ROOT, "source")
    for f in sorted(os.listdir(folder)):
        if f.endswith(".pas"):
            with io.open(os.path.join(folder, f), encoding="utf-8") as h:
                head = h.read()
            if re.search(r"\{ API: stable\b", head[:head.index("\nunit ")]) and f[:-4] not in GENERATED_MODELS:
                names.append(f[:-4])
    return names


def interface_of(unit):
    with io.open(os.path.join(ROOT, "source", unit + ".pas"), encoding="utf-8") as h:
        text = h.read()
    start = re.search(r"^interface\s*$", text, re.M).end()
    end = re.search(r"^implementation\s*$", text, re.M).start()
    return Parser(unit, tokens_of(text[start:end], unit)).run()


def counted(lines):
    """Multiset of the lines."""
    counts = {}
    for line in lines:
        counts[line] = counts.get(line, 0) + 1
    return counts


def missing_in(lines, other):
    rest = counted(other)
    out = []
    for line in lines:
        if rest.get(line, 0) > 0:
            rest[line] -= 1
        else:
            out.append(line)
    return out


def reordered_records(old, new):
    """Records whose common fields stand in another order than recorded."""
    out = []
    for line in new:
        m = re.match(r"(?:\[.*\] )?(\w+) = (?:packed )?record$", line)
        if m:
            start = m.group(1) + "."
            fields = [[x for x in lines if x.startswith(start) and " " in x and x.split(" ")[0].endswith(":")]
                      for lines in (old, new)]
            common = set(fields[0]) & set(fields[1])
            if [x for x in fields[0] if x in common] != [x for x in fields[1] if x in common]:
                out.append(m.group(1) + ": order of the fields")
    return out


def is_breaking(line):
    """True if even adding the line can break existing code."""
    return line.split(".")[0] in CLOSED


def main():
    parser = argparse.ArgumentParser(description="Compares the public interface of the stable units.")
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--check", action="store_true")
    mode.add_argument("--update", action="store_true")
    parser.add_argument("--breaking", action="store_true", help="with --update: record removed and changed lines too")
    args = parser.parse_args()

    units = stable_units()
    current = {}
    recorded = {}
    try:
        for unit in units:
            current[unit] = interface_of(unit)
    except ApiError as e:
        print("api-snapshot: %s" % e)
        return 2
    if os.path.isdir(BASELINE):
        for f in sorted(os.listdir(BASELINE)):
            if f.endswith(".txt"):
                with io.open(os.path.join(BASELINE, f), encoding="utf-8") as h:
                    recorded[f[:-4]] = h.read().splitlines()

    removed = added = 0
    for unit in sorted(set(units) | set(recorded)):
        gone = missing_in(recorded.get(unit, []), current.get(unit, []))
        new = missing_in(current.get(unit, []), recorded.get(unit, []))
        if unit in recorded:
            gone += [line for line in new if is_breaking(line)]
            new = [line for line in new if not is_breaking(line)]
            gone += reordered_records(recorded[unit], current.get(unit, []))
        removed += len(gone)
        added += len(new)
        if gone or (new and args.check):
            print(unit)
            for line in gone:
                print("  removed or changed: " + line)
            for line in new:
                print("  new:                " + line)

    total = sum(len(v) for v in current.values())
    if args.check:
        if removed or added:
            print("api-snapshot: %d removed or changed, %d new; see --update" % (removed, added))
            return 1
        print("api-snapshot: %d declarations of %d units, as recorded" % (total, len(units)))
        return 0
    if removed and not args.breaking:
        print("api-snapshot: %d removed or changed declarations; nothing written. Record them with --breaking if the "
              "README (What counts as compatible) allows them or for a major release" % removed)
        return 1
    if not os.path.isdir(BASELINE):
        os.makedirs(BASELINE)
    for unit in recorded:
        if unit not in current:
            os.remove(os.path.join(BASELINE, unit + ".txt"))
    for unit, lines in current.items():
        with io.open(os.path.join(BASELINE, unit + ".txt"), "w", encoding="utf-8", newline="\n") as h:
            h.write("\n".join(lines) + "\n")
    print("api-snapshot: recorded %d declarations of %d units (%d removed or changed, %d new)"
          % (total, len(units), removed, added))
    return 0


if __name__ == "__main__":
    sys.exit(main())
