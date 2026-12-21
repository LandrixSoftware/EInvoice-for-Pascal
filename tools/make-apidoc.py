#!/usr/bin/env python3
"""Builds the API reference of the stable units with PasDoc.

The stable units are those whose comment before the unit line starts with
"{ API: stable." (README.md, section Public API). PasDoc writes HTML into
build/apidoc/html/; the script then

- puts the German part of every comment (the paragraph starting with "DE:",
  see CONTRIBUTING.md) into a paragraph of its own: the sources start it on a
  new line without a blank line, which PasDoc joins into one paragraph;
- gives an overload without a comment of its own the comment of the nearest
  overload of the same name before it ("As X: ..."), as the sources write one
  comment for a run of overloads, and does the same for a run of
  declarations under one comment whose names start alike (the fields of the
  cash discount levels, LandrixEInvoiceAmount and LandrixEInvoiceNoAmount);
- describes a constant that repeats a value of another unit
  ("itc_CommercialInvoice = LandrixEInvoiceCodes.itc_CommercialInvoice;", the
  compatibility units) by that value.
  Other members without a comment are listed: they need one in the source.

and packs build/apidoc/EInvoice-for-Pascal-<version>-api.zip (the version from
LandrixEInvoiceVersion) for the release page. The reference is not committed.

PasDoc comes from addons/java-tools/install-tools.ps1 (pinned in tools.json,
folder addons/java-tools/pasdoc/<os>-<arch>/), else from the PATH; --pasdoc
names another executable. The script checks its version against the pin.

Usage:
  python tools/make-apidoc.py [--pasdoc <exe>] [--out <dir>]
Exit code 0 when the reference was written; members still without a
description are listed (not an error).
"""

import argparse
import html
import io
import json
import os
import platform
import re
import shutil
import stat
import subprocess
import sys
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
SOURCE = os.path.join(REPO, "source")
TOOLS_JSON = os.path.join(REPO, "addons", "java-tools", "tools.json")

# PasDoc cannot evaluate CompilerVersion and assumes the condition true (the
# branch of Delphi 2009 and later, the right one for the reference).
IGNORED_WARNING = re.compile(r'Cannot evaluate this \$if / \$elseif condition, assuming that "CompilerVersion')


def current_platform():
    machine = platform.machine().lower()
    arch = "aarch64" if machine in ("arm64", "aarch64") else "x64"
    if sys.platform.startswith("win"):
        return "windows-" + arch
    if sys.platform == "darwin":
        return "macos-" + arch
    return "linux-" + arch


def pinned_version():
    with io.open(TOOLS_JSON, encoding="utf-8") as f:
        tools = json.load(f)["tools"]
    for entry in tools:
        if entry["name"] == "pasdoc":
            m = re.search(r"pasdoc-(\d+\.\d+\.\d+)-", entry["file"])
            if m:
                return m.group(1)
    sys.exit("make-apidoc: no pasdoc entry in tools.json")


def find_pasdoc(explicit):
    if explicit:
        return explicit
    exe = "pasdoc.exe" if sys.platform.startswith("win") else "pasdoc"
    bundled = os.path.join(REPO, "addons", "java-tools", "pasdoc", current_platform(), "bin", exe)
    if os.path.isfile(bundled):
        if not sys.platform.startswith("win") and not os.access(bundled, os.X_OK):
            # a zip unpacked by PowerShell (macOS) loses the executable bit
            os.chmod(bundled, os.stat(bundled).st_mode | stat.S_IXUSR)
        return bundled
    found = shutil.which("pasdoc")
    if found:
        return found
    sys.exit("make-apidoc: PasDoc not found; run addons/java-tools/install-tools.ps1 or pass --pasdoc")


def stable_units():
    units = []
    for name in sorted(os.listdir(SOURCE)):
        if not name.endswith(".pas"):
            continue
        with io.open(os.path.join(SOURCE, name), encoding="utf-8", errors="replace") as f:
            text = f.read()
        m = re.search(r"^\s*unit\s", text, re.M | re.I)
        if m and "{ API: stable." in text[:m.start()]:
            units.append(os.path.join("source", name))
    return units


def library_version():
    with io.open(os.path.join(SOURCE, "LandrixEInvoiceTypes.pas"), encoding="utf-8") as f:
        m = re.search(r"LandrixEInvoiceVersion\s*=\s*'([^']+)'", f.read())
    if not m:
        sys.exit("make-apidoc: LandrixEInvoiceVersion not found")
    return m.group(1)


# A declaration with its note after it, "  iicd_0002, // 0002 ..." or
# "  CurrencyID: TLandrixEInvoiceString; // currencyID (required)": PasDoc gives
# a plain // comment to the next item and takes no back comment after the last
# value of an enumeration. In the copy PasDoc reads, the note becomes a { }
# comment before the declaration, or the first paragraph of the declaration's
# own block when it has one; an @ in the note is doubled, PasDoc reads a single
# @ as a tag. A check-forbidden directive is no documentation and is dropped.
TRAILING_NOTE = re.compile(r"^(\s+)([^\s/{].*?) // (.*)$")
# A constant that repeats a value of another unit under the same or an old
# name, "  itc_CommercialInvoice = LandrixEInvoiceCodes.itc_CommercialInvoice;"
# (the compatibility units): the copy gives it a note that names the value.
ALIAS = re.compile(r"^(\s+)(\w+) = (\w+)\.(\w+);\s*$")
# The API level comment directly before the unit line; PasDoc would take it
# as the whole unit description, so the copy appends it to the description
# before it.
API_LEVEL = re.compile(r"\}(\s*)\{ (API: (?:stable|internal)\..*?)\}(\s*unit\s)", re.S)
# Two comment blocks in a row (only blank lines between them), such as a
# section comment before a type's own comment: PasDoc keeps only the second.
# The copy joins them, the declaration's own text first, then a marker
# paragraph and the section text.
ADJACENT_BLOCKS = re.compile(r"\{(?!\$)([^{}]*)\}[ \t]*\r?\n(?:[ \t]*\r?\n)*([ \t]*)\{(?!\$)([^{}]*)\}")
SECTION_MARK = "LXSECTIONMARK"
# A run of declarations under one comment, such as the fields of the three
# cash discount levels or the factories LandrixEInvoiceNo...: PasDoc gives the
# comment to the first only. In the copy every further declaration of the
# run (same indentation, no blank line, no comment of its own, a name that
# starts with the same three characters or more as the first one's) gets a
# marker that names the first; the page then shows the first one's
# description ("As X: ..."). A declaration after a comment that is not meant
# for it needs a comment of its own.
SHARED_MARK = "LXSHARED"
DECL = re.compile(r"^(\s*)(?:class\s+)?(?:(?:function|procedure|constructor|property)\s+)?([A-Za-z_]\w*)\s*[:=(;\[]")
NOT_DECL = {"end", "private", "protected", "public", "published", "type", "const", "var", "record", "class",
            "case", "strict", "uses", "interface", "unit"}


def mark_groups(lines, nl):
    out = []
    head = None
    head_indent = None
    pending = False
    in_comment = False
    for line in lines:
        stripped = line.strip()
        if in_comment:
            out.append(line)
            if "}" in line:
                in_comment = False
            continue
        if stripped.startswith("{") and not stripped.startswith("{$"):
            out.append(line)
            pending = True
            if "}" not in line:
                in_comment = True
            continue
        if stripped.startswith("{$"):
            out.append(line)
            continue
        if stripped == "":
            head = None
            pending = False
            out.append(line)
            continue
        m = DECL.match(line)
        indent = len(line) - len(line.lstrip())
        if m and m.group(2).lower() not in NOT_DECL:
            if pending:
                head, head_indent = m.group(2), indent
            elif head is not None and indent == head_indent and m.group(2) == head:
                pass  # an overload, see fill_overloads
            elif head is not None and indent == head_indent and \
                    len(os.path.commonprefix([head, m.group(2)])) >= 3:
                out.append("%s{ %s %s }" % (m.group(1), SHARED_MARK, head))
            elif head is not None and indent > head_indent:
                pass  # a parameter on a continuation line
            elif head is not None:
                head = None
            pending = False
            out.append(line)
            continue
        if head is not None and indent <= head_indent:
            head = None
        pending = False
        out.append(line)
    return out


def mark_notes(text):
    nl = "\r\n" if "\r\n" in text else "\n"
    text = API_LEVEL.sub(lambda m: nl + nl + "  " + m.group(2).rstrip() + "}" + m.group(3), text, 1)
    k = text.find(nl + "interface" + nl)
    if k < 0:
        return text
    head = text[:k]
    lines = text[k:].split(nl)
    out = []
    rest = []
    for i, line in enumerate(lines):
        if line.strip().lower() == "implementation":
            rest = lines[i:]
            break
        a = ALIAS.match(line)
        if a:
            line = "%s // same value as %s.%s. DE: derselbe Wert wie %s.%s." % (
                line.rstrip(), a.group(3), a.group(4), a.group(3), a.group(4))
        m = TRAILING_NOTE.match(line)
        if not m:
            out.append(line)
            continue
        indent, code, note = m.groups()
        if note.startswith("check-forbidden:"):
            out.append(indent + code)
            continue
        note = note.replace("@", "@@")
        j = -1
        if out and out[-1].rstrip().endswith("}"):
            j = len(out) - 1
            while j > 0 and not out[j].lstrip().startswith("{"):
                j -= 1
        if j >= 0 and not out[j].lstrip().startswith("{$"):
            c = out[j].index("{")
            out[j] = out[j][:c] + "{ " + note + nl + nl + out[j][:c] + "  " + out[j][c + 1:].lstrip()
        else:
            out.append(indent + "{ " + note + " }")
        out.append(indent + code)
    out = mark_groups(out, nl)
    interface, implementation = nl.join(out), nl.join(rest)

    def join(m):
        section, indent, own = m.group(1).strip(), m.group(2), m.group(3).strip()
        return "{ %s%s%s  %s%s%s  %s}" % (own, nl + nl, indent, SECTION_MARK, nl + nl, indent, section)

    while True:
        joined = ADJACENT_BLOCKS.sub(join, interface)
        if joined == interface:
            break
        interface = joined
    return head + interface + (nl + implementation if rest else "")


def prepare_sources(units, folder):
    """Copies the units into folder, notes after members moved for PasDoc;
    returns the copies' paths."""
    os.makedirs(folder, exist_ok=True)
    for name in os.listdir(folder):
        os.remove(os.path.join(folder, name))
    copies = []
    for unit in units:
        with io.open(os.path.join(REPO, unit), encoding="utf-8", newline="") as f:
            text = mark_notes(f.read())
        copy = os.path.join(folder, os.path.basename(unit))
        with io.open(copy, "w", encoding="utf-8", newline="") as f:
            f.write(text)
        copies.append(copy)
    return copies


# A paragraph; PasDoc often leaves it unclosed, so it also ends where the next
# block element or the list item or cell ends.
PARAGRAPH = re.compile(r"<p>((?:(?!<p[ >]|</p>|</li>|</td>|<h[1-6][ >]|<table|<div|<hr|<ul|<ol|<pre).)*)(?:</p>)?", re.S)

# An enumeration value whose one-paragraph description PasDoc writes
# without <p>.
ITEM = re.compile(r'(<span id="[^"]+">[^<]*</span>: )((?:(?!</li>|<p[ >]).)*?) DE: ((?:(?!</li>|<p[ >]).)*)(</li>)', re.S)

GERMAN = re.compile(r"\sDE: ")
GERMAN_P = '<p class="lang-de" lang="de">'
# A comment may hold several English and German pairs, so a paragraph after a
# German one counts as German only if it reads so.
GERMAN_WORDS = re.compile(r"\b(der|die|das|und|ist|nicht|wird|ein|eine|mit|fuer|auf|bei|sich|oder)\b", re.I)
ENGLISH_WORDS = re.compile(r"\b(the|and|is|not|of|to|a|an|with|for|on|or|it|are|be)\b", re.I)


def looks_german(text):
    return len(GERMAN_WORDS.findall(text)) > len(ENGLISH_WORDS.findall(text))


def split_german(page):
    """Marks the German text of a description: from ' DE: ' on, and the
    paragraphs that follow it directly; the section marker becomes a rule."""
    out = []
    count = 0
    pos = 0
    german = False
    for m in PARAGRAPH.finditer(page):
        gap = page[pos:m.start()]
        out.append(gap)
        body = m.group(1)
        text = body.rstrip()
        tail = body[len(text):]
        if text.strip() == SECTION_MARK:
            out.append('<hr class="section">' + tail)
            german = False
        elif text.startswith("DE: "):
            out.append(GERMAN_P + text + "</p>" + tail)
            german = True
            count += 1
        elif GERMAN.search(text):
            d = GERMAN.search(text)
            out.append("<p>%s</p>\n%s%s</p>%s" % (text[:d.start()], GERMAN_P, text[d.start() + 1:], tail))
            german = True
            count += 1
        elif german and gap.strip() == "" and pos > 0 and looks_german(text):
            out.append(GERMAN_P + text + "</p>" + tail)
            count += 1
        else:
            out.append(m.group(0))
            german = False
        pos = m.end()
    out.append(page[pos:])
    page = "".join(out)

    def repl_item(m):
        return '%s%s<p class="lang-de" lang="de">DE: %s</p>%s' % m.groups()

    page, n = ITEM.subn(repl_item, page)
    return page, count + n


DETAIL = re.compile(r'<table class="detail[^"]*">.*?</table>', re.S)
NAME = re.compile(r"<strong>(?:<a [^>]*>)?([^<]+)")
ANCHOR = re.compile(r'<span id="([^"]+)"></span>')
DESCRIPTION = re.compile(r'(<tr><td colspan="[12]">\n?)(.*?)(</td></tr>\s*</table>)', re.S)
NO_DESCRIPTION = '<p class="nodescription">This item has no description.</p>'


# An enumeration value without a description.
BARE_VALUE = re.compile(r'<li>\s*<span id="[^"]+">([^<]+)</span>\s*</li>')


SHARED = re.compile(SHARED_MARK + r" (\w+)")


def fill_shared(page):
    """Gives a declaration of a run the description of the run's first one."""
    described = {}
    for m in DETAIL.finditer(page):
        table = m.group(0)
        name_m = NAME.search(table)
        anchor_m = ANCHOR.search(table)
        desc_m = DESCRIPTION.search(table)
        if name_m and anchor_m and desc_m and SHARED_MARK not in desc_m.group(2) and \
                desc_m.group(2).strip() != NO_DESCRIPTION:
            described.setdefault(html.unescape(name_m.group(1)).strip(), (anchor_m.group(1), desc_m.group(2)))
    out = []
    pos = 0
    filled = 0
    for m in DETAIL.finditer(page):
        out.append(page[pos:m.start()])
        table = m.group(0)
        desc_m = DESCRIPTION.search(table)
        shared = SHARED.search(desc_m.group(2)) if desc_m else None
        if shared:
            src = described.get(shared.group(1))
            if src:
                ref = '<p class="shared">As <a href="#%s">%s</a>:</p>\n' % (src[0], html.escape(shared.group(1)))
                table = table[:desc_m.start(2)] + ref + src[1] + table[desc_m.end(2):]
                filled += 1
            else:
                table = table[:desc_m.start(2)] + NO_DESCRIPTION + table[desc_m.end(2):]
        out.append(table)
        pos = m.end()
    out.append(page[pos:])
    return "".join(out), filled


def fill_overloads(page):
    """Gives an overload without description the description of the nearest
    described overload of the same name before it."""
    out = []
    pos = 0
    described = []  # (name, anchor, description html)
    filled = 0
    missing = []
    for m in DETAIL.finditer(page):
        out.append(page[pos:m.start()])
        table = m.group(0)
        name_m = NAME.search(table)
        anchor_m = ANCHOR.search(table)
        desc_m = DESCRIPTION.search(table)
        name = html.unescape(name_m.group(1)).strip() if name_m else "?"
        if desc_m and desc_m.group(2).strip() == NO_DESCRIPTION:
            source = None
            for d in reversed(described):
                if d[0].lower() == name.lower():
                    source = d
                    break
            if source:
                ref = '<p class="shared">As <a href="#%s">%s</a>:</p>\n' % (source[1], html.escape(source[0]))
                table = table[:desc_m.start(2)] + ref + source[2] + table[desc_m.end(2):]
                filled += 1
            elif name.lower() != "destroy":  # a destructor needs no text
                missing.append(name)
        elif desc_m and anchor_m:
            described.append((name, anchor_m.group(1), desc_m.group(2)))
        out.append(table)
        pos = m.end()
    out.append(page[pos:])
    return "".join(out), filled, missing


EXTRA_CSS = """
/* make-apidoc.py: German paragraph and shared descriptions */
p.lang-de { color: #555; border-left: 3px solid #ddd; padding-left: 0.6em; }
p.shared { font-style: italic; margin-bottom: 0.2em; }
hr.section { border: 0; border-top: 1px dashed #ccc; margin: 0.8em 0; }
"""


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--pasdoc", help="PasDoc executable (default: addons/java-tools/pasdoc or PATH)")
    ap.add_argument("--out", default=os.path.join(REPO, "build", "apidoc"), help="output folder")
    args = ap.parse_args()

    pasdoc = find_pasdoc(args.pasdoc)
    pin = pinned_version()
    ver = subprocess.run([pasdoc, "--version"], capture_output=True, text=True, errors="replace")
    if pin not in (ver.stdout + ver.stderr):
        sys.exit("make-apidoc: PasDoc %s expected (tools.json), got: %s" % (pin, (ver.stdout + ver.stderr).strip()))

    units = stable_units()
    if not units:
        sys.exit("make-apidoc: no stable unit found")
    version = library_version()
    out_html = os.path.join(args.out, "html")
    os.makedirs(out_html, exist_ok=True)
    for name in os.listdir(out_html):
        path = os.path.join(out_html, name)
        if os.path.isdir(path):
            shutil.rmtree(path)
        else:
            os.remove(path)

    sources = prepare_sources(units, os.path.join(args.out, "src"))
    cmd = [pasdoc, "--format", "html", "--output", out_html,
           "--title", "EInvoice for Pascal %s" % version,
           "--include", "source", "--include", os.path.join("external", "landrix-xml", "source"),
           "--define", "MSWINDOWS", "--define", "UNICODE", "--define", "CONDITIONALEXPRESSIONS",
           "--visible-members", "public,published", "--auto-abstract", "--verbosity", "2"] + sources
    run = subprocess.run(cmd, cwd=REPO, capture_output=True, text=True, errors="replace")
    log = (run.stdout + run.stderr).splitlines()
    warnings = [l for l in log if l.startswith(("Warning", "Error")) and not IGNORED_WARNING.search(l)]
    for l in warnings:
        print("  " + l)
    if run.returncode != 0:
        print("\n".join(log[-20:]))
        sys.exit("make-apidoc: PasDoc failed (exit code %d)" % run.returncode)

    pages = german = filled = 0
    missing = []
    for name in sorted(os.listdir(out_html)):
        if not name.endswith(".html"):
            continue
        path = os.path.join(out_html, name)
        with io.open(path, encoding="utf-8", newline="") as f:
            page = f.read()
        page, g = split_german(page)
        page, fs = fill_shared(page)
        page, fl, miss = fill_overloads(page)
        fl += fs
        # the summaries (AllIdentifiers, the abstracts) keep the bare marker
        page = SHARED.sub(lambda m: "As %s." % m.group(1), page)
        with io.open(path, "w", encoding="utf-8", newline="") as f:
            f.write(page)
        pages += 1
        german += g
        filled += fl
        missing += ["%s: %s" % (name[:-5], m) for m in miss]
        missing += ["%s: %s" % (name[:-5], m) for m in BARE_VALUE.findall(page)]
    with io.open(os.path.join(out_html, "pasdoc.css"), "a", encoding="utf-8") as f:
        f.write(EXTRA_CSS)

    zip_path = os.path.join(args.out, "EInvoice-for-Pascal-%s-api.zip" % version)
    root = "EInvoice-for-Pascal-%s-api" % version
    with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED) as z:
        for name in sorted(os.listdir(out_html)):
            z.write(os.path.join(out_html, name), root + "/" + name)

    print("make-apidoc: %d units, %d pages, %d German paragraphs, %d shared descriptions, %d warning(s)"
          % (len(units), pages, german, filled, len(warnings)))
    if missing:
        print("members without description (%d):" % len(missing))
        for m in missing:
            print("  " + m)
    print("written: %s" % os.path.relpath(os.path.join(out_html, "index.html"), REPO))
    print("written: %s" % os.path.relpath(zip_path, REPO))


if __name__ == "__main__":
    main()
