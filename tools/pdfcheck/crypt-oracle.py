#!/usr/bin/env python3
"""Runs the native PDF/A check and veraPDF on encrypted twins of the test PDFs.

The PDFs of the PDF/A unit tests (the -pdfa-dump folder of
tools/pdfcheck/test-oracle.py, build/test-oracle/pdfs) are encrypted with the
standard security handler and an empty user password, once with RC4 (/V 2,
/R 3, 128 bits) and once with AES-128 (/V 4, /R 4, /AESV2):

- every string inside an object becomes the encrypted hex string,
- the data of every stream (not of an xref stream) is encrypted; with AES its
  direct /Length is rewritten,
- every offset (xref entries, startxref, /Prev) is moved accordingly,
- /Encrypt and /ID come with an incremental update.

A PDF with /Encrypt or an xref stream is left out. The twin is a PDF of its
own (with AES a wrong /Length is repaired, for example), so its results need
not be those of the plain PDF: the script runs veraPDF 1.30.4 (PDF/A-3b) and
the probe (PdfCheckProbe -pdfa) on the same twins and reports

- a rule the native check fails that veraPDF does not fail,
- a fully implemented rule the native check passes that veraPDF fails,
- a twin veraPDF does not end normally on while the native check decides a
  rule other than 6.1.3-2 (/Encrypt in the trailer).

Known differences go to tools/pdfcheck/crypt-exceptions.txt (none so far;
test message<TAB>rc4|aes|*<TAB>rule or *<TAB>reason; an unused line of a
method that ran is an error). The end of line before endstream stays
unencrypted, also where /Length counts it.

Needs addons/java-tools/install-tools.ps1 (veraPDF), the test-oracle dump
(python tools/pdfcheck/test-oracle.py, or --dump here to run the test runner)
and the probe: ./tools/build.ps1 fpc322-win64 -Program tools/pdfcheck/PdfCheckProbe.dpr -NoRun

Usage: python tools/pdfcheck/crypt-oracle.py [--method rc4,aes] [--toolchain fpc322-win64] [--dump] [--jobs 2] [--keep]
Output in build/crypt-oracle/<method>/. Exit code 0 when there is no unexpected difference.
"""

import argparse
import bisect
import hashlib
import importlib.util
import json
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
WORK = os.path.join(REPO, "build", "crypt-oracle")
EXCEPTIONS = os.path.join(HERE, "crypt-exceptions.txt")


def load_test_oracle():
    spec = importlib.util.spec_from_file_location("test_oracle", os.path.join(HERE, "test-oracle.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


# --- encryption (ISO 32000-1, 7.6) --------------------------------------------

PAD = bytes.fromhex("28BF4E5E4E758A4164004E56FFFA01082E2E00B6D0683E802F0CA9FE6453697A")
FILE_ID = bytes.fromhex("31415926535897932384626433832795")
OWNER = b"owner"
P = -4


def rc4(key, data):
    s = list(range(256))
    j = 0
    for i in range(256):
        j = (j + s[i] + key[i % len(key)]) & 255
        s[i], s[j] = s[j], s[i]
    i = j = 0
    out = bytearray()
    for c in data:
        i = (i + 1) & 255
        j = (j + s[i]) & 255
        s[i], s[j] = s[j], s[i]
        out.append(c ^ s[(s[i] + s[j]) & 255])
    return bytes(out)


def owner_value():
    """Algorithm 3 (R 3 and 4): /O from the owner and the empty user password."""
    h = hashlib.md5((OWNER + PAD)[:32]).digest()
    for _ in range(50):
        h = hashlib.md5(h).digest()
    out = rc4(h, PAD)
    for i in range(1, 20):
        out = rc4(bytes(b ^ i for b in h), out)
    return out


def file_key(o_value):
    """Algorithm 2: the key of the empty user password (128 bits, metadata encrypted)."""
    h = hashlib.md5(PAD + o_value + (P & 0xFFFFFFFF).to_bytes(4, "little") + FILE_ID).digest()
    for _ in range(50):
        h = hashlib.md5(h).digest()
    return h


def user_value(key):
    """Algorithm 5: /U (16 bytes, then 16 bytes of padding)."""
    out = rc4(key, hashlib.md5(PAD + FILE_ID).digest())
    for i in range(1, 20):
        out = rc4(bytes(b ^ i for b in key), out)
    return out + bytes(16)


SBOX = []


def make_sbox():
    def mul(a, b):
        r = 0
        while b:
            if b & 1:
                r ^= a
            a = ((a << 1) ^ 0x11B) if a & 0x80 else a << 1
            b >>= 1
        return r
    inv = [0] * 256
    for a in range(1, 256):
        for b in range(1, 256):
            if mul(a, b) == 1:
                inv[a] = b
                break
    for a in range(256):
        x = inv[a]
        y = x
        for _ in range(4):
            x = ((x << 1) | (x >> 7)) & 0xFF
            y ^= x
        SBOX.append(y ^ 0x63)


def xtime(a):
    return ((a << 1) ^ 0x1B) & 0xFF if a & 0x80 else a << 1


def expand_key(key):
    w = [list(key[i:i + 4]) for i in range(0, 16, 4)]
    rcon = 1
    for i in range(4, 44):
        t = list(w[i - 1])
        if i % 4 == 0:
            t = [SBOX[b] for b in t[1:] + t[:1]]
            t[0] ^= rcon
            rcon = xtime(rcon)
        w.append([w[i - 4][k] ^ t[k] for k in range(4)])
    return w


def encrypt_block(w, block):
    s = [block[i] ^ w[i // 4][i % 4] for i in range(16)]
    for r in range(1, 11):
        s = [SBOX[b] for b in s]
        s = [s[(i + 4 * (i % 4)) % 16] for i in range(16)]
        if r < 10:
            m = []
            for c in range(4):
                a = s[4 * c:4 * c + 4]
                m += [xtime(a[0]) ^ xtime(a[1]) ^ a[1] ^ a[2] ^ a[3], a[0] ^ xtime(a[1]) ^ xtime(a[2]) ^ a[2] ^ a[3],
                      a[0] ^ a[1] ^ xtime(a[2]) ^ xtime(a[3]) ^ a[3], xtime(a[0]) ^ a[0] ^ a[1] ^ a[2] ^ xtime(a[3])]
            s = m
        s = [s[i] ^ w[4 * r + i // 4][i % 4] for i in range(16)]
    return bytes(s)


def aes_cbc(key, data, iv=bytes(range(16))):
    n = 16 - len(data) % 16
    data = data + bytes([n]) * n
    w = expand_key(key)
    prev = iv
    out = bytearray(iv)
    for i in range(0, len(data), 16):
        prev = encrypt_block(w, bytes(a ^ b for a, b in zip(data[i:i + 16], prev)))
        out += prev
    return bytes(out)


def object_key(key, num, gen, aes):
    """Algorithm 1: the low three bytes of the object number, two of the generation."""
    b = key + (num & 0xFFFFFF).to_bytes(3, "little") + (gen & 0xFFFF).to_bytes(2, "little")
    if aes:
        b += b"sAlT"
    return hashlib.md5(b).digest()[:16]


class Crypt:
    def __init__(self, method):
        self.method = method
        self.o = owner_value()
        self.key = file_key(self.o)
        self.u = user_value(self.key)

    def data(self, num, gen, data):
        if self.method == "aes":
            return aes_cbc(object_key(self.key, num, gen, True), data)
        return rc4(object_key(self.key, num, gen, False), data)

    def encrypt_dict(self):
        common = b" /O <" + self.o.hex().encode() + b"> /U <" + self.u.hex().encode() + b"> /P %d" % P
        if self.method == "aes":
            return (b"<< /Filter /Standard /V 4 /R 4 /Length 128 /CF << /StdCF << /CFM /AESV2 /Length 16 >> >>"
                    b" /StmF /StdCF /StrF /StdCF" + common + b" >>")
        return b"<< /Filter /Standard /V 2 /R 3 /Length 128" + common + b" >>"


def self_test():
    make_sbox()
    # FIPS-197, appendix C.1
    got = encrypt_block(expand_key(bytes(range(16))), bytes.fromhex("00112233445566778899aabbccddeeff"))
    assert got.hex() == "69c4e0d86a7b0430d8cdb78070b4c55a", "AES self test"
    # RFC 6229, key 0102030405, first output bytes
    assert rc4(bytes([1, 2, 3, 4, 5]), bytes(8)).hex() == "b2396305f03dc027", "RC4 self test"


# --- twins --------------------------------------------------------------------

OBJ = re.compile(rb"(?<![0-9])(\d+)[ \t\r\n\f\0]+(\d+)[ \t\r\n\f\0]+obj(?![A-Za-z0-9])")
WS = b" \t\r\n\f\0"
DELIM = WS + b"()<>[]{}/%"
ESCAPES = {0x6E: 10, 0x72: 13, 0x74: 9, 0x62: 8, 0x66: 12, 0x28: 0x28, 0x29: 0x29, 0x5C: 0x5C}


class Skip(Exception):
    pass


def literal_string(d, i):
    """d[i] is '('; the value and the end, or None."""
    out = bytearray()
    depth = 1
    i += 1
    n = len(d)
    while i < n:
        c = d[i]
        if c == 0x5C:
            i += 1
            if i >= n:
                return None
            c = d[i]
            if c in ESCAPES:
                out.append(ESCAPES[c])
                i += 1
            elif 0x30 <= c <= 0x37:
                v = 0
                k = 0
                while k < 3 and i < n and 0x30 <= d[i] <= 0x37:
                    v = v * 8 + d[i] - 0x30
                    i += 1
                    k += 1
                out.append(v & 255)
            elif c == 13:
                i += 1
                if i < n and d[i] == 10:
                    i += 1
            elif c == 10:
                i += 1
            else:
                out.append(c)
                i += 1
        elif c == 0x28:
            depth += 1
            out.append(c)
            i += 1
        elif c == 0x29:
            depth -= 1
            if depth == 0:
                return bytes(out), i + 1
            out.append(c)
            i += 1
        elif c == 13:
            out.append(10)
            i += 1
            if i < n and d[i] == 10:
                i += 1
        else:
            out.append(c)
            i += 1
    return None


def hex_string(d, i):
    j = d.find(b">", i + 1)
    if j < 0:
        return None
    body = bytes(c for c in d[i + 1:j] if c not in WS)
    if not re.fullmatch(rb"[0-9A-Fa-f]*", body):
        return None
    if len(body) % 2:
        body += b"0"
    return bytes.fromhex(body.decode()), j + 1


def scan_object(d, i, num, gen, crypt, reps):
    """From after 'obj' to 'endobj': replacements (start, end, bytes) for strings and stream data."""
    n = len(d)
    length = None
    while i < n:
        c = d[i]
        if c == 0x25:
            while i < n and d[i] not in (10, 13):
                i += 1
            continue
        if c == 0x28 or (c == 0x3C and d[i + 1:i + 2] != b"<"):
            r = literal_string(d, i) if c == 0x28 else hex_string(d, i)
            if r is None:
                raise Skip("string not read")
            reps.append((i, r[1], b"<" + crypt.data(num, gen, r[0]).hex().encode() + b">"))
            i = r[1]
            continue
        if c == 0x3C:
            i += 2
            continue
        if c == 0x2F:
            j = i + 1
            while j < n and d[j] not in DELIM:
                j += 1
            if d[i:j] == b"/Length":
                m = re.match(rb"[ \t\r\n\f\0]*(\d+)(?![0-9])(?![ \t\r\n\f\0]+\d+[ \t\r\n\f\0]+R)", d[j:j + 40])
                length = (j + m.start(1), j + m.end(1)) if m else None
            i = j
            continue
        if d.startswith(b"endobj", i):
            return i + 6
        if d.startswith(b"stream", i) and (i == 0 or d[i - 1] in DELIM) and d[i + 6:i + 7] in (b"\r", b"\n"):
            start = i + 8 if d[i + 6:i + 8] == b"\r\n" else i + 7
            end = d.find(b"endstream", start)
            if end < 0:
                raise Skip("no endstream")
            stop = end
            if d[stop - 1:stop] == b"\n":
                stop -= 1
            if d[stop - 1:stop] == b"\r":
                stop -= 1
            stop = max(stop, start)
            enc = crypt.data(num, gen, d[start:stop])
            reps.append((start, stop, enc))
            if len(enc) != stop - start:
                if length is None:
                    raise Skip("stream without a direct /Length")
                reps.append((length[0], length[1], str(len(enc)).encode()))
            i = end + 9
            continue
        i += 1
    raise Skip("no endobj")


def apply(d, reps):
    out = bytearray()
    pos = 0
    delta = 0
    shifts = []
    for s, e, new in sorted(reps):
        if s < pos:
            raise Skip("overlapping changes")
        out += d[pos:s]
        out += new
        pos = e
        delta += len(new) - (e - s)
        shifts.append((e, delta))
    out += d[pos:]
    keys = [s[0] for s in shifts]

    def move(p):
        k = bisect.bisect_right(keys, p) - 1
        return p + (shifts[k][1] if k >= 0 else 0)
    return bytes(out), move


def make_twin(d, crypt):
    if b"/Encrypt" in d:
        raise Skip("already encrypted")
    if re.search(rb"/Type[ \t\r\n]*/XRef", d):
        raise Skip("xref stream")
    reps = []
    pos = 0
    for m in OBJ.finditer(d):
        if m.start() >= pos:
            pos = scan_object(d, m.end(), int(m.group(1)), int(m.group(2)), crypt, reps)
    offsets = []
    for m in re.finditer(rb"(?<![A-Za-z])xref[ \t]*\r?\n", d):
        i = m.end()
        while True:
            h = re.match(rb"[ \t]*(\d+)[ \t]+(\d+)[ \t]*\r?\n", d[i:i + 40])
            if not h:
                break
            i += h.end()
            for _ in range(int(h.group(2))):
                e = re.match(rb"(\d{10}) (\d{5}) ([nf])", d[i:i + 20])
                if not e:
                    break
                if e.group(3) == b"n":
                    offsets.append((True, i, i + 10, int(e.group(1))))
                i += 20
    for m in re.finditer(rb"(?:startxref|/Prev)[ \t\r\n]+(\d+)", d):
        offsets.append((False, m.start(1), m.end(1), int(m.group(1))))
    extra = []
    for _ in range(10):
        out, move = apply(d, reps + extra)
        again = [(s, e, (b"%010d" % move(v)) if fixed else str(move(v)).encode())
                 for fixed, s, e, v in offsets if v <= len(d)]
        if again == extra:
            break
        extra = again
    out, move = apply(d, reps + extra)
    sx = out.rfind(b"startxref")
    m = re.match(rb"startxref[ \t\r\n]+(\d+)", out[sx:]) if sx >= 0 else None
    tr = out.rfind(b"trailer", 0, sx)
    if not m or tr < 0:
        raise Skip("no trailer")
    trailer = out[tr:sx]
    root = re.search(rb"/Root[ \t\r\n]*(\d+)[ \t\r\n]+(\d+)[ \t\r\n]+R", trailer)
    size = re.search(rb"/Size[ \t\r\n]*(\d+)", trailer)
    if not root or not size:
        raise Skip("no /Root or /Size")
    info = re.search(rb"/Info[ \t\r\n]*(\d+)[ \t\r\n]+(\d+)[ \t\r\n]+R", trailer)
    num = int(size.group(1))
    out = bytearray(out)
    if not out.endswith(b"\n"):
        out += b"\n"
    off = len(out)
    out += b"%d 0 obj\n" % num + crypt.encrypt_dict() + b"\nendobj\n"
    x = len(out)
    out += b"xref\n%d 1\n%010d 00000 n \n" % (num, off)
    out += b"trailer\n<< /Size %d /Root %s %s R" % (num + 1, root.group(1), root.group(2))
    if info:
        out += b" /Info %s %s R" % (info.group(1), info.group(2))
    out += b" /Encrypt %d 0 R /ID [<%s><%s>] /Prev %s >>\n" % (num, FILE_ID.hex().encode(), FILE_ID.hex().encode(),
                                                               m.group(1))
    out += b"startxref\n%d\n%%%%EOF\n" % x
    return bytes(out)


# --- native check -------------------------------------------------------------

def run_probe(toolchain, folder):
    exe = os.path.join(REPO, "build", toolchain, "PdfCheckProbe" + (".exe" if os.name == "nt" else ""))
    if not os.path.isfile(exe):
        sys.exit("%s missing: ./tools/build.ps1 %s -Program tools/pdfcheck/PdfCheckProbe.dpr -NoRun"
                 % (exe, toolchain))
    res = subprocess.run([exe, "-pdfa", folder], stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    full = set()
    out = {}
    cur = None
    for line in res.stdout.decode("utf-8", "replace").splitlines():
        parts = line.split("\t")
        if line.startswith("# pdfa-rule"):
            if parts[2] == "full":
                full.add(parts[1])
        elif not line.startswith(" ") and line.strip():
            cur = {"failed": set(), "open": set(), "seen": False}
            out[os.path.basename(parts[0])] = cur
        elif cur is not None and line.startswith("  pdfa\t"):
            cur["seen"] = True
        elif cur is not None and line.startswith("  pdfa-fail\t"):
            cur["failed"].add(parts[1])
        elif cur is not None and line.startswith("  pdfa-open\t"):
            cur["open"] = set(parts[1].split())
    for v in out.values():
        v["passed"] = (full - v["failed"] - v["open"]) if v["seen"] else set()
    return out


def load_exceptions():
    out = {}
    if os.path.isfile(EXCEPTIONS):
        for line in open(EXCEPTIONS, encoding="utf-8"):
            line = line.rstrip("\r\n")
            if line and not line.startswith("#"):
                parts = line.split("\t")
                if len(parts) < 4 or not parts[3].strip():
                    sys.exit("%s: needs message<TAB>method<TAB>rule<TAB>reason: %s" % (EXCEPTIONS, line))
                out[(parts[0], parts[1], parts[2])] = False
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--method", default="rc4,aes")
    ap.add_argument("--toolchain", default="fpc322-win64")
    ap.add_argument("--java")
    ap.add_argument("--jobs", type=int, default=2, help="veraPDF processes")
    ap.add_argument("--dump", action="store_true", help="run the test runner for the PDFs first")
    ap.add_argument("--keep", action="store_true", help="reuse the twins and veraPDF results")
    args = ap.parse_args()
    self_test()
    to = load_test_oracle()
    go = to.load_glyph_oracle()
    pdfs = os.path.join(REPO, "build", "test-oracle", "pdfs")
    if args.dump or not os.path.isfile(os.path.join(pdfs, "index.txt")):
        pdfs = to.run_tests(args.toolchain)
    cases = to.read_index(pdfs)
    exceptions = load_exceptions()
    problems = []
    total = 0
    for method in args.method.split(","):
        work = os.path.join(WORK, method)
        twins = os.path.join(work, "pdfs")
        results = os.path.join(work, "verapdf.json")
        crypt = Crypt(method)
        made = []
        if args.keep and os.path.isfile(results):
            made = [c["file"] for c in cases if os.path.isfile(os.path.join(twins, c["file"]))]
            with open(results, encoding="utf-8") as f:
                vera = dict((k, None if v is None else set(v)) for k, v in json.load(f).items())
        else:
            os.makedirs(twins, exist_ok=True)
            for name in os.listdir(twins):
                os.remove(os.path.join(twins, name))
            for c in cases:
                with open(os.path.join(pdfs, c["file"]), "rb") as f:
                    d = f.read()
                try:
                    t = make_twin(d, crypt)
                except Skip:
                    continue
                with open(os.path.join(twins, c["file"]), "wb") as f:
                    f.write(t)
                made.append(c["file"])
            jar = os.path.join(go.TOOLS, "verapdf", "bin", "cli-%s.jar" % go.VERSION)
            if not os.path.isfile(jar):
                sys.exit("veraPDF %s missing: run addons/java-tools/install-tools.ps1" % go.VERSION)
            to.WORK = work
            vera = to.run_verapdf(go.find_java(args.java), jar, [os.path.join(twins, f) for f in made], args.jobs)
            with open(results, "w", encoding="utf-8") as f:
                json.dump(dict((k, None if v is None else sorted(v)) for k, v in vera.items()), f, indent=0)
        native = run_probe(args.toolchain, twins)
        total += len(made)

        def note(case, rule, text):
            for key in ((case["message"], method, rule), (case["message"], "*", rule),
                        (case["message"], method, "*"), (case["message"], "*", "*")):
                if key in exceptions:
                    exceptions[key] = True
                    return
            problems.append("%s %s [%s] %s: %s" % (method, case["file"], case["message"], rule, text))

        by_file = dict((c["file"], c) for c in cases)
        for name in made:
            case = by_file[name]
            ours = native.get(name)
            if ours is None:
                note(case, "*", "the probe did not report the twin")
                continue
            failed = vera.get(name)
            if failed is None:
                decided = sorted(r for r in ours["failed"] | ours["passed"] if r != "6.1.3-2")
                if decided:
                    note(case, "*", "veraPDF does not end normally, the native check decides %s" % " ".join(decided[:5]))
                continue
            for rule in sorted(ours["failed"] - failed):
                note(case, rule, "native fails, veraPDF passes")
            for rule in sorted(ours["passed"] & failed):
                note(case, rule, "native passes, veraPDF fails")
        print("%s: %d twins of %d test PDFs" % (method, len(made), len(cases)))
    methods = set(args.method.split(","))
    for key, used in sorted(exceptions.items()):
        if not used and (key[1] == "*" or key[1] in methods):
            problems.append("unused exception: %s\t%s\t%s" % key)
    for p in problems:
        print(p)
    print("%d twin(s), %d difference(s)" % (total, len(problems)))
    sys.exit(1 if problems else 0)


if __name__ == "__main__":
    main()
