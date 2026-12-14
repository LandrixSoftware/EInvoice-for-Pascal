# Changelog

All notable changes to this project are documented here: the changes
since the last release in this file, each release in a file of its own
under [docs/changelog](docs/changelog) (moved there when it is released).
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and the project uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html).
Supported invoice standards are documented per release.

## [Unreleased]

### Added
- The PDF reader decrypts AES-128 (`/V 4`, `/CFM /AESV2`, `/R 4`) with an empty user password, as it already did
  RC4: attachments, strings and streams, also through a `/Crypt` filter. AES-256 (`/AESV3`) and a real user password
  are still reported. `LandrixEInvoicePdfAes128Decrypt` (internal unit `LandrixEInvoicePdfObjects`) decrypts one
  string or stream; tested against FIPS-197, NIST SP 800-38A and two files qpdf encrypted. Corpus:
  `6-1-3-t02-fail-a` of the veraPDF test suite (AES-128) now gives veraPDF's failures exactly (6.1.3-2 and, from the
  decrypted XMP, 6.6.4-2); the content rules stay open for encrypted documents.
- `tools/pdfcheck/crypt-oracle.py`: runs the native PDF/A check and veraPDF on encrypted twins of the PDF/A test
  PDFs (RC4 128 bits and AES-128, empty user password; strings and streams encrypted, offsets moved) and reports
  every rule the two decide differently; 3,301 twins, no difference.
- Example scenario `LieferortOhneSchema` (`ScenarioDeliveryLocationWithoutScheme`), as in XRechnung-for-Delphi: a
  delivery location identifier (BT-71) without scheme, written in UBL without `schemeID` and in CII as `ram:ID`;
  the business case examples write 134 files, Workbench offers the case.
- Example scenarios `Menge-Einzelpreis-Nachkommastellen` (`ScenarioQuantityPriceDecimals`: quantity and unit prices
  with up to nine decimals, written as given) and `Zahlungsempfaenger` (`ScenarioPayee`: a payee other than the seller,
  BG-10 with GLN and register number), as in XRechnung-for-Delphi; the business case examples write 129 files,
  Workbench offers both cases. `LandrixEInvoiceCompatXRechnung` gains `TInvoicePayeeParty` (`TLandrixInvoiceParty`).
- Example scenario `Metallzuschlag` (`ScenarioMetalSurcharge`), as in XRechnung-for-Delphi: raw material surcharges of
  electrical and plumbing trades (copper cable and pipe, brass valves, silver brazing alloy): the base price holds the
  raw material at the base quotation, the difference to the daily quotation is a line charge (BG-28) with the reason
  as text only, since UNTDID 7161 has no code for it; weight, daily and base quotation are item attributes (BG-32)
  named with the Datanorm raw material code; a discount on the base price only is a line allowance. Written for all
  five targets; the business case examples write 119 files, Workbench offers the case.
- Example scenario `UnterpositionenMehrstufig` (`ScenarioSubLinesThreeLevels`), as in XRechnung-for-Delphi: sub lines
  over three levels (line, module, module part) with a negative difference line, written for XRechnung UBL, ZUGFeRD
  EXTENDED and Peppol (flat there); the business case examples now write 114 files, Workbench offers the case. A test
  reads three levels back from UBL and CII and checks that a parent line keeps only its own values.
- `tools/upstream-check.py`: reports upstream releases newer than the pinned versions (CEN EN 16931
  artefacts, KoSIT configurations, Schematron, visualization and validator, Peppol BIS, the ZUGFeRD
  configuration, Mustang, veraPDF, qpdf, the JRE, commonmark.js, Unicode CLDR, LandrixXML) through the
  `gh` CLI, and two files that pin different versions of one download; it changes nothing. Exit code 1
  when something is newer or inconsistent, 2 when a pin or release cannot be read.
- The document validation takes a file with up to 1024 bytes before `%PDF-` as a PDF, as PDF readers do
  (unless it starts like XML), and reports the bytes as LX-PDF-13 (warning, `pdfEmbedding`), also for a
  PDF/A-4 claim and when the PDF cannot be read; before, such a file went the XML way. `IsPdfStream`
  is unchanged, so `TLandrixEInvoice.LoadFromStream` and the Workbench still read such a file as XML.
- Advisory checks: internal unit `LandrixEInvoiceAdvisory` (`LandrixEInvoiceAdvise`, families
  `TLandrixEInvoiceAdvisoryFamilies`, default `LandrixEInvoiceAdvisoryTechnical`). The document
  validation runs them on the invoice as read (`Options.Advisory`) and shows their hints in the new
  part `evp_Advisory`: infos and warnings only, never part of the verdict, `evr_Incomplete` (with a
  warning) when they stop, never `evr_Failed`. The XML report counts them apart (`findings/@advisory`,
  part `advisory`), the HTML report and the Workbench show them. First family `eaf_Identifiers`:
  LX-ID-01 to LX-ID-05 report bidirectional control and invisible characters and spaces other than
  U+0020 in identifiers (bidirectional control and invisible characters in names and texts only as an
  info), C1 control characters in every field, and characters outside ASCII in identifiers whose
  scheme is ASCII (VAT identifiers, country and currency codes, GTIN, BIC, SEPA creditor identifier,
  the mandate reference of a SEPA direct debit, an IBAN), with the model path, the code point and the
  value masked as `<U+XXXX>`; surrogate pairs count as one character. LX-ID-06 to LX-ID-10 check
  identifiers by their scheme: GLN (0088, 13 digits and GS1 check digit; for Peppol BIS no second
  report of PEPPOL-COMMON-R040), GTIN (0160 at BT-157 and the GTIN field: 8, 12, 13 or 14 digits and
  check digit), a GTIN for a party or a GLN for an item, the Leitweg-ID (0204, format specification
  2.0.2 with MOD 97-10 check digits, also BT-10 when it looks like one) and a buyer reference that
  differs from the buyer's Leitweg-ID. Expected and found check digits are in `Expected` and `Found`.
  `LandrixEInvoiceIdentifiers` has the new building blocks `LandrixEInvoiceGS1CheckDigit` and
  `LandrixEInvoiceLeitwegIDProblem`. A second family `eaf_Plausibility` (LX-PL-01 to LX-PL-05,
  on by default) reports a due date before the invoice date, an IBAN with wrong form, country code or check digits
  (`LandrixEInvoiceIBANCheckDigits`; no length per country, the IBAN registry of SWIFT may not be copied for
  profit), a BIC of wrong form, an account holder who is not the seller
  without a payee (info) and a SEPA direct debit without mandate reference, creditor identifier or
  debited account. A third family `eaf_German` (LX-DE, legal, only on request) reports MINIMUM or
  BASIC WL between German parties also for plain XML (LX-DE-01: no permitted e-invoice format
  according to the BMF). `LandrixEInvoiceAdvise` takes the rule identifiers the rule check reported and
  does not repeat them.
- `docs/rules.md` (and the German `docs/de/rules.md`) lists the library's own rule identifiers
  (LX-CC-01 to LX-CC-12, LX-PDF-01 to LX-PDF-13, LX-ID-01 to LX-ID-10, LX-PL-01 to LX-PL-05, LX-DE-01) with severity, scope and the version they came
  with, and how they are kept stable; `tools/check-forbidden.py` fails when the sources and the
  lists disagree. The warning that the PDF/A check stopped has its own identifier LX-PDF-12 instead
  of LX-PDF-01 (a broader condition gets a new number).
- Rule details: `TLandrixEInvoiceDiagnostic` has new fields `Terms`, `Expected`, `Found` and
  `Calculation` and the methods `Assign` and `AddCopy` (the facade and the XRechnung adapter copy
  every field). The calculation rules BR-CO-10 to BR-CO-17, BR-FXEXT-CO-10 to BR-FXEXT-CO-13,
  BR-FXEXT-CO-15, BR-FXEXT-CO-16, BR-DEX-09 and PEPPOL-EN16931-R040, R046 and R120 report the
  expected and the found value, how
  the expected value came about and the model path of the first wrong place (e.g.
  `InvoiceLines[0].LineAmount`); R041, R042, R110, R111, R121 and R130 report the path. The
  validation findings carry the same fields, the XML report writes them (see report version 2), the
  HTML report and the Workbench show them. The rule check through the facade judges the caller's invoice, so its paths fit the
  caller's invoice; paths into lines the target writes flat are left out. Numbers and dates that
  cannot be written count only where they are written (not in group lines or INFORMATION lines
  the flat copy leaves out), also for direct calls of the check.
- PDF/A oracle (preparation of the native PDF/A-3b check, level 1 of the PDF checker):
  `addons/java-tools/install-tools.ps1` installs the veraPDF 1.30.4 command line (its IzPack
  installer unattended, the command line pack only), `tools/testdata/sync-local.py` the veraPDF
  test corpus 1.30.4 for PDF/A-2 and -3 (corpus `verapdf`, 1,072 PDFs, CC BY 4.0), and
  `tools/pdfcheck/verapdf-oracle.py` checks the corpus against veraPDF under each file's own
  profile and writes `tests/data/verapdf-expected.txt`: the PDF/A-3b result of every corpus file
  and invoice PDF, the target of the native check.
- Raw PDF syntax facts for the native PDF/A check (step 2, `API: internal`): the PDF object
  layer reports, when a receiver is set before `Load`, what the parser sees (numbers, strings,
  names, streams with the end their `/Length` gives, the envelope `n g obj ... endobj` of every
  object, every xref section with its trailer, every break of the xref chain and every piece of
  malformed syntax it recovers from). `LandrixEInvoicePdfSyntax` collects them for every object
  in use, also unreferenced ones, plus header line and the bytes after `%%EOF`; whatever could
  not be observed marks the facts incomplete. Normal reading is unchanged.
  `tools/pdfcheck/PdfCheckProbe.dpr -syntax` prints a summary per file (1,599 of the 1,600
  corpus and invoice PDFs complete; the rules follow in step 3).
- Native PDF/A-3b check, level 1 of the PDF checker (`API: internal`): `LandrixEInvoicePdfARules` checks
  the rules of clause 6.1 (file structure) on the raw syntax facts, numbered as in the veraPDF profile
  (finding IDs `PDFA-6.1.2-1` etc.). A registry states per rule whether it is fully implemented (header,
  trailer, `%%EOF`, xref, stream length and line ends, external streams, filters, object envelopes,
  permissions, object count, page boundaries), partial (hexadecimal strings and the limits of numbers,
  strings and names: content streams are not read yet) or not yet implemented. `TLandrixEInvoicePdfChecker`
  runs it as level 1 (`epl_PdfA`) after levels 2 and 3, not for a PDF/A-4 claim (its rules are not
  implemented): a violation gives `eps_Failed`, otherwise `eps_Incomplete`, never `eps_Passed`. The document validator shows the findings and
  status under `evp_PdfA`; PDF/A does not count for the verdict. `PdfCheckProbe -pdfa` prints the failed
  rules; the test `PdfA.VeraPdf` compares the rules with `tests/data/verapdf-expected.txt` over the local
  corpora (1,600 PDFs: no rule fails that veraPDF passes, no fully implemented rule passes that veraPDF
  fails; accepted differences in `tests/data/pdfa-exceptions.txt`, none so far). The corpus has no
  veraPDF failure of 6.1.3-3, 6.1.7.2-1, 6.1.13-2 and 6.1.13-7; the first three are covered by
  `PdfA.Violations` only. The validator's test PDFs now carry a binary comment and `/ID`.
- PDF/A level 1, stage B: the rules of clauses 6.3 (annotations: types, flags, appearances), 6.4
  (interactive forms: no actions on widgets and fields, NeedAppearances, XFA, NeedsRendering) and 6.5
  (actions: permitted types and named actions, no additional actions on catalog and pages), found where
  veraPDF finds them (the `/Annots` of the pages; `/A`, the named `/AA` events, a dictionary
  `/OpenAction`, outline items and `/Next` chains; the AcroForm fields). The signature rules 6.4.3 are not
  implemented yet. Tests `PdfA.Interactive` and `PdfA.Interactive2` (every rule and the details of
  veraPDF's reading); `PdfA.VeraPdf` agrees with veraPDF on all 1,600 PDFs.
- PDF/A level 1, rest of stage A: the rules of clauses 6.8 (embedded files: MIME type, `/F` and `/UF`,
  `/AFRelationship`, associated files), 6.9 (optional content configurations: name, unique names, `/Order`
  lists every group, no `/AS`), 6.10 (no `/AlternatePresentations`, no `/PresSteps`) and 6.11 (no
  `/Requirements`), read as veraPDF reads them: file specifications are the `/Type /Filespec` dictionaries
  of all objects and the values of the EmbeddedFiles name tree; a file specification counts as associated
  only when it is indirect and named in an `/AF` array. 6.8-2 to 6.8-4 stay partial until content streams
  are read; a missing association is reported only when no `/AF` array and no `/Properties` array names
  the file specification. Test `PdfA.Files`; `PdfA.VeraPdf` still agrees with veraPDF on all 1,600 PDFs.
- PDF/A level 1, stage C, first part: an XMP reader of its own (internal unit `LandrixEInvoicePdfXmp`) that reads
  a packet as the RDF grammar of the XMP Specification (2005) and veraPDF's parser do (xpacket header, encoding,
  original prefixes, simple values, structures, arrays, qualifiers, qualified values) and calls a packet invalid
  only for forms that parser rejects; whatever it cannot decide leaves the rules incomplete. With it the rules of
  6.6.2.1 (catalog metadata stream, no bytes and encoding in the xpacket header, valid packet, UTF-8; for the
  catalog's packet and every metadata stream another dictionary names) and 6.6.4 (pdfaid present, part 3,
  conformance A, B or U, the prefix pdfaid). The validator's PDF without XMP now also shows PDFA-6.6.2.1-1.
  Test `PdfA.Metadata`; `PdfA.VeraPdf` still agrees with veraPDF on all 1,600 PDFs.
- PDF/A level 1, stage C, second part: the extension schema rules 6.6.2.3.2 and 6.6.2.3.3 (the
  `pdfaExtension:schemas` container a Bag, every schema, property, value type and field with its required fields,
  the prefixes as written, Seq where required, no foreign fields, category external or internal, value types known),
  on the catalog's packet and every further one, read as veraPDF reads them: `rdf:Alt` counts as Seq, "URI" means
  any simple value, a structure or array where a value is read counts as '', a value type is known if it is built in
  or defined by the schema of the same namespace URI (type names simplified as veraPDF does: case, "Closed Choice
  of", "Bag", "Seq"); a further packet takes the types of the main packet's schema with the same URI, a schema of
  its own all built-in types. Where veraPDF's reading is not established (characters beyond ASCII or line ends in a
  type name, limits) the rule stays incomplete. Test `PdfA.Extension`; `PdfA.VeraPdf` still agrees with veraPDF on
  all 1,600 PDFs, all corpus failures of these rules found.
- PDF/A level 1, stage C, last part: rule 6.6.2.3.1 (every XMP property predefined or defined by an extension
  schema; its value of the defined type), with the predefined schemas and value types built from the XMP
  Specification (2005), chapter 4, and PDF Association TechNote 0010 (A020): 277 properties in 14 namespaces (with
  pdfaid) and 20 structured types. Read as veraPDF reads them: top-level properties of every packet; the definition
  of this packet, then of the main packet, then the predefined one; simple types by their lexical form (Boolean,
  Integer, Real, Date, MIMEType, GPSCoordinate; the text types any simple value), Lang Alt, bag/seq/alt arrays item
  by item, structures field by field (missing fields allowed); choice vocabularies and ranges unchecked. Where
  veraPDF reads less strictly than the specification (xmp:Rating and the Colorant fields A and B as Real, XPath, the
  time fields of Marker) or a property occurs in several packets with different answers, the rule stays incomplete
  rather than failed. With this stage all 33 rules of clause 6.6 are checked. Test `PdfA.Properties`; `PdfA.VeraPdf`
  still agrees with veraPDF on all 1,600 PDFs, all 305 corpus failures of 6.6.2.3.1 found.
- PDF/A level 1, content streams (internal unit `LandrixEInvoicePdfContent`): the content streams veraPDF reads (page
  `/Contents`, also as an array; form XObjects called with `Do`; tiling patterns selected with `scn`/`SCN`; all glyph
  procedures of a Type 3 font that shows text; the normal, down and rollover appearances of annotations) are
  tokenized as veraPDF does, and the operands each operator passes on (a table of all 71 operators: `w` its last
  operand, `cm` all numbers, `TJ` its array, inline dictionaries with keys and values, ...) count for 6.1.6-1/-2
  and 6.1.13-1 to -5. New: 6.1.10-1 (inline image filters), 6.1.13-8 (`q` nested at most 28 levels per stream),
  file specifications inside inline dictionaries and the association through `/AF /Name BDC` (6.8-2 to -4); a
  file specification named only in a `/Properties` array is no longer counted as associated. These rules are now
  fully implemented. A stream veraPDF might read differently (Flate data that is not a clean zlib stream, other
  filters, encryption, a number on a limit, a stream reached in several contexts with different results) leaves
  the rule incomplete. 6.1.13-3 now measures strings as veraPDF does (UTF-16 code units of the bytes decoded as
  UTF-8), also in objects. `PdfCheckProbe -pdfa` also prints the fully implemented rules that stayed undecided
  (`pdfa-open`). Resources, colour spaces (defaults, aliases, one-element arrays, pattern spaces), fonts, the start
  state of forms, tiling patterns and Type 3 glyphs and the page tree (pages counted through `/Count`, resources
  inherited from the actual parent) follow veraPDF; a broken page tree, a catalog not reached from `/Root` or a limit
  leaves the content rules incomplete, and so does a tiling pattern veraPDF reads without `scn` (where a colour space
  is expected), an uncoloured tiling pattern or a pattern space with an underlying space (veraPDF then changes the
  start state of the stream's tiling patterns). The object parser now reads dictionaries as veraPDF does (a repeated key
  replaces the value in place, null removes the entry, also against an older trailer), checks generations in object
  headers and along reference chains, keeps integer tokens exact and takes no exponent, `Inf` or `NaN` as a number.
  For 6.8-4 an `/AF` entry names the object at the end of its reference chain, and owners count as veraPDF builds
  them (annotations, XObjects, fonts, structure elements). Tests `PdfA.Content` to `PdfA.Content9`; `PdfA.VeraPdf`
  still agrees with veraPDF on all 1,600 PDFs, and the seven corpus failures in content streams it missed before are
  found.
- PDF/A level 1, stage D, first part: the graphics rules 6.2.2-1 (operators ISO 32000-1 does not define, also between
  `BX` and `EX`), 6.2.5-1 to -6 (`/TR`, `/TR2`, `/HTP` of an ExtGState; halftone type, `/HalftoneName` and
  `/TransferFunction` per colorant, Type 5 halftones included), 6.2.6-1 (rendering intents of `ri`, of an ExtGState
  `/RI` and of an image `/Intent`), 6.2.8-1 to -5 (`/Alternates`, `/OPI`, `/Interpolate` and `BitsPerComponent` of
  images, inline images, their `/Mask` and `/SMask` streams and alternates), 6.2.9-1 to -3 (form XObjects with `/OPI`,
  `/PS`, `/Subtype2 /PS` or `/Ref`, PostScript XObjects) and 6.2.10-1 (blend modes; of an array its first name), all
  fully implemented. They judge the objects veraPDF builds from the content it reads: the ExtGState a `gs` selects, the
  XObject a `Do` calls (also an image dictionary that is no stream), every annotation appearance stream as a form
  whatever its `/Subtype` (an `/AP` that is a stream gives none, also for the earlier content rules); unused resources
  are not judged. A halftone veraPDF may meet first under another colorant leaves 6.2.5-6 incomplete; an alternate
  dictionary without an image stream anywhere in the file (veraPDF throws on it) leaves every content rule incomplete,
  and so does a content stream with a name ending in an unfinished `#` escape or with an ASCII85 string `<~...~>`. The
  content lexer now ends an inline image at `EI` before another `EI` and reads a real `/L` by its integer part.
  Test `PdfA.Graphics`; `PdfA.VeraPdf` agrees with veraPDF on all 1,600 PDFs and finds all 36 corpus failures of these
  rules.
- PDF/A level 1, stage D, second part (output intents): 6.2.3-1 (the `/DestOutputProfile` of every catalog output
  intent is a printer or monitor profile for RGB, CMYK or Gray below ICC version 5, judged from the header bytes
  veraPDF reads, not from `/N`), 6.2.3-2 (all indirect `/DestOutputProfile` references are the same object) and
  6.2.3-3 (no `/DestOutputProfileRef` in a PDF/X output intent), all fully implemented. References lead only to the
  object in use with their generation. The profile header is decided only where veraPDF certainly reads the same
  bytes (no filter or `FlateDecode` alone, intact zlib data, no decode parameters, an integer `/Length`, at least 20
  unfiltered bytes, not encrypted, no external file); otherwise 6.2.3-1 is incomplete, and so are the three rules
  for a reference chain too long to follow. The colour space of the PDF/A output profile is kept for the colour
  rules that follow. Test `PdfA.OutputIntents`; 4 of the 5 corpus failures of these rules are found, the fifth (a
  damaged profile stream) stays incomplete.
- PDF/A level 1, stage D, third part (colour spaces in content): 6.2.4.3-2, -3 and -4 (DeviceRGB, DeviceCMYK and
  DeviceGray only with an output intent that allows them; an output intent colour space that cannot be read leaves
  them incomplete), 6.2.4.2-1 (ICC input profiles: input, display, output or colour space profile for RGB, CMYK,
  Gray or Lab below version 5), 6.1.13-9 (at most 32 DeviceN colourants) and 6.2.4.4-1 (every DeviceN colourant
  is in `/Colorants` or a process component), all fully implemented. The content walk keeps the fill and stroke
  colour space and the text rendering mode and follows the links veraPDF makes: colour, painting and text operators,
  `sh`, images (stencil masks with the fill space, also after `d1`), inline images, page, form and appearance
  groups, Indexed bases, Separation and DeviceN alternates, process spaces and colourants, with `/Default*` spaces
  and aliases resolved as veraPDF does. Objects veraPDF validates once by identity (indirect images, shadings,
  colour space arrays, groups) count as certain only when every context they are reached in agrees; routes not
  modelled (soft masks, alternate images, shading patterns, JPEG 2000, 3D annotations) leave the findings
  uncertain. Test `PdfA.Colour`; no false positives in the corpus, 210 of 213 expected failures found, the other three
  stay incomplete.
- PDF/A level 1, stage D, fourth part (overprint and Separation spaces): 6.2.4.2-2 (an ICCBased CMYK space is
  not painted with overprint on and an overprint mode other than 0) and 6.2.4.4-2 (Separation spaces of one
  colourant name have the same alternate space and tint transform), both fully implemented. The content walk keeps
  `/OP`, `/op` and `/OPM` of the graphics state as veraPDF reads them and gives them only to the colour space a paint
  or text operator links directly. Separations are compared document-wide as veraPDF compares their objects; a
  conflict is certain only between two Separations certainly used. Where veraPDF itself stops with an exception
  (a Separation whose alternate space it cannot build, a reference to no object in a compared value, an alternate
  image without its image), no rule of the document is decided. Test `PdfA.Colour2`; all 10 corpus failures of
  these rules are found, no false positives.
- PDF/A level 1, stage D, fifth part (inherited resources, page transparency, JPEG 2000): 6.2.2-2 (a content
  stream takes its named resources from its own Resources dictionary), 6.2.10-2 (without a PDF/A output intent, a
  page with transparency has a /Group with /CS) and 6.2.8.3-1 to -5 (JPEG 2000 data: 1, 3 or 4 colour channels, the
  colour specifications, METH, no CIEJab, the bit depth), all fully implemented. The content walk notes which
  resources a form, pattern, Type 3 glyph or appearance without its own entry takes from the page (and every
  resource of a page that inherits its resources), and finds transparency as veraPDF does: soft masks, blend modes
  and alphas of the graphics state at each painting operator, images with a soft mask, transparency groups, tiling
  patterns and the Type 3 glyphs a text operator shows. The JPEG 2000 boxes are read from the stored stream bytes as
  veraPDF reads them; an image whose data make veraPDF stop leaves every rule incomplete. Tests `PdfA.Resources`,
  `PdfA.Transparency` and `PdfA.Jpeg2000`; all 48 corpus failures of these rules are found, no false positives.
- PDF/A level 1, stage E, first part (font dictionaries): 6.2.11.2-1 to -7 (/Type /Font, the subtype, a
  /BaseFont name, /FirstChar, /LastChar and /Widths of simple fonts other than the standard 14, the subtype of the
  font program), 6.2.11.3.1-1 (the CMap of a Type 0 font is an Identity CMap or matches the CIDSystemInfo of its
  CIDFont), 6.2.11.3.2-1 (an embedded CIDFontType2 font has /CIDToGIDMap), 6.2.11.3.3-1 and -3 (CMaps and the CMaps
  of /UseCMap are predefined or embedded), 6.2.11.4.1-1 (fonts for visible text are embedded) and 6.2.11.6-2/-3 (the
  encoding of TrueType fonts), checked on the fonts the text operators show, as veraPDF does. Whether veraPDF
  accepts an embedded font program is not decided yet, so these rules stay incomplete where the result depends on
  it (6.2.11.3.2-1, 6.2.11.4.1-1, TrueType /Differences). Text without a font, and a Type 0 font veraPDF cannot
  build (no /Encoding, a /UseCMap loop), leave every rule incomplete, since veraPDF stops on them. The rules of the
  font programs themselves (6.2.11.3.3-2, 6.2.11.4.1-2, 6.2.11.4.2, 6.2.11.5, 6.2.11.6-1/-4, 6.2.11.8) are
  registered as not checked. Test `PdfA.Fonts`; 41 of the 46 corpus failures of the checked rules are found (the
  rest stay incomplete), no false positives.
- PDF/A level 1, stage E, second part (TrueType font programs): new internal units `LandrixEInvoicePdfFontProgram`
  (load states accepted, rejected, veraPDF stops, not decided; bounded reading) and `LandrixEInvoicePdfTrueType`
  (the table directory, head, hhea, hmtx, cmap with formats 0, 4 and 6, maxp and post, read as veraPDF reads them).
  The /FontFile2 program of TrueType fonts and CIDFontType2 fonts now decides whether veraPDF takes the font as
  embedded (6.2.11.4.1-1), 6.2.11.3.2-1 and the cmap condition of /Differences (6.2.11.6-2); a non-symbolic
  TrueType font whose /Encoding is neither MacRomanEncoding, WinAnsiEncoding nor a dictionary counts as not
  embedded, as in veraPDF. 6.2.11.6-1 and -4 (cmap subtables of TrueType programs) are checked. A seek past the end
  of a program of 10240 bytes or more, /Differences codes below -1 and a CIDFontType2 program without a /BaseFont
  name make veraPDF stop and leave every rule incomplete; fonts that share a program with different encodings leave
  the content rules incomplete. 44 of the 46 corpus failures of the checked font rules are found, no false
  positives.
- PDF/A level 1, stage E, third part (glyphs of CID fonts): new internal unit `LandrixEInvoicePdfFontGlyphs`.
  6.2.11.4.1-2 (a glyph shown is in the font program), 6.2.11.5-1 (its widths in the dictionary and the program
  differ by at most 1) and 6.2.11.8-1 (no .notdef glyph) are checked on every code a text operator shows. They are
  decided for a Type 0 font with Identity-H or Identity-V over a CIDFontType2 font whose TrueType program veraPDF
  parses (/CIDToGIDMap, /W, /DW). A missing glyph or a width difference is certain when the font is shown in one
  content stream under one resource name, since veraPDF judges glyphs met with another font object of the same
  font as not parsed; a .notdef glyph is certain in any case. Other fonts leave these rules incomplete where they
  show text. A /W group that starts with no number makes veraPDF stop when it reads a glyph width.
- PDF/A level 1, stage E, fourth part (glyphs of simple TrueType fonts): the glyph rules 6.2.11.4.1-2, 6.2.11.5-1 and
  6.2.11.8-1 are decided for TrueType fonts with a /FontFile2 program, and 6.2.11.6-2 checks that every glyph name of
  /Differences is in the Adobe Glyph List. The glyph name of a code comes from the font's encoding or, where it has
  none, from the names veraPDF takes from the parsed program (the encoding's base table, else StandardEncoding,
  with /Differences); presence and the program width come from
  the (3,1) cmap by the Unicode value of the Adobe Glyph List, the (1,0) cmap by the Mac OS Roman code or the post
  table (symbolic fonts: the (3,0) or (1,0) cmap by the code); the dictionary width from /Widths, else
  /MissingWidth. New internal unit `LandrixEInvoicePdfGlyphList`, generated by `tools/fonts/gen-glyphlist.py`
  (`--check`) from the Adobe Glyph List (committed byte-exact in `tools/fonts/src/agl/`, BSD-3-Clause, see
  THIRD-PARTY-NOTICES.md) and `tools/fonts/encodings.json` (the encodings of ISO 32000-1 Annex D and Table 115, the
  standard Macintosh glyph names of the TrueType 'post' table). Where veraPDF reads these tables differently (the
  Euro sign and currency in Mac OS Roman, some standard post names; observed with the new
  `tools/pdfcheck/glyph-oracle.py`, which writes small PDFs, runs veraPDF on them and compares with
  `encodings.json`), a result that depends on it stays incomplete.
  A /FirstChar or /LastChar that is neither a number nor a string makes veraPDF stop when it reads a glyph width.
  Fonts sharing a program with different glyph names (also one with and one without /Encoding) leave the content
  rules incomplete, as do fonts sharing a program veraPDF does not take as parsed only because of their encoding. 6.2.11.5-1: 6 of
  the 14 corpus failures are found, 6.2.11.6-2 all 4, 6.2.11.8-1 4 of 9 (the rest are Type 1 and CFF fonts), no
  false positives.
- PDF/A level 1, stage E, fifth part (CFF font programs): new internal unit `LandrixEInvoicePdfCff` reads
  /FontFile3 programs of Type 1 fonts (/Type1C) and CIDFonts (/CIDFontType0C), and the "CFF " table of /OpenType
  programs, as veraPDF reads them (INDEX structures, Top DICT, Private DICTs, charsets, encodings, FDSelect, FDArray,
  and the glyph widths of the Type 2 charstrings, which veraPDF computes while reading a subset font). Whether
  veraPDF takes such a font as embedded (6.2.11.4.1-1) is now decided; programs that make veraPDF stop (INDEX offsets
  that decrease, a seek past the end of a large program, a predefined charset shorter than the glyphs, charstrings
  it cannot read) leave every rule incomplete. The predefined CFF strings, encodings and charsets are generated into
  `LandrixEInvoicePdfGlyphList` from `tools/fonts/cff.json`, transcribed from Adobe Technical Note #5176. Every CFF
  program of the corpus is decided, no false positives.
- PDF/A level 1, stage E, sixth part (glyphs of Type 1 and CFF fonts): the glyph name of a Type 1 font comes from
  the encoding of its dictionary alone (MacRomanEncoding, MacExpertEncoding or WinAnsiEncoding by name or as
  /BaseEncoding, with /Differences), with or without a program, so 6.2.11.8-1 is decided for every Type 1 font except
  a standard 14 font with no or an empty descriptor and an /Encoding that is null, points to nothing or has a
  /Differences number that is not an integer. With a CFF program veraPDF parses, 6.2.11.4.1-2 and 6.2.11.5-1 are decided
  too: a name is looked up in the charset, a code without a name through the program's own encoding (Standard,
  Expert or its own; a code its own encoding leaves out leads to glyph 1), the width of a name the charset lacks is
  that of glyph 0, and a glyph without a width in the program takes /MissingWidth. Type 0 fonts with an Identity
  CMap over a CFF program: a CID-keyed program has the CIDs of its charset other than 0 (CID 0 is .notdef), a
  program that is not CID-keyed takes the CIDs as glyph IDs (CID 0 where its encoding gives code 0 a name of the
  charset); a glyph without a width takes /DW. `tools/pdfcheck/glyph-oracle.py` gains 17 CFF and Type 1 cases that
  confirm this with veraPDF. Corpus: 6.2.11.4.1-2 4 of 6 failures found (was 1), 6.2.11.5-1 13 of 14 (was 6),
  6.2.11.8-1 7 of 9 (was 4); the rest are embedded CMaps and a Type 3 font. No false positives.
- PDF/A level 1, stage E, seventh part (CIDSet): 6.2.11.4.2-2 is decided for the CIDFonts of Type 0 fonts whose name
  carries a subset tag and whose CFF or TrueType program veraPDF parses. The /CIDSet must have the bit of every CID of
  the program other than 0 and no other bit than 0: the CIDs of the charset of a CID-keyed CFF program (none for one
  that is not CID-keyed); for a TrueType program with an Identity /CIDToGIDMap the CIDs up to the number of horizontal
  metrics must be set and a set CID must be below the number of glyphs (of maxp, else the number of metrics), with a
  /CIDToGIDMap stream the CIDs mapped to such a glyph. veraPDF takes at most the first 16384 bytes of the set and may
  cut a FlateDecode set short whose stream is above 2048 bytes; such a set, one that decodes to more than 2048 bytes
  and one with another filter stay open.
  `tools/pdfcheck/glyph-oracle.py` gains 18 cases for it. Corpus: all 8 failures found, no false positives.
- PDF/A level 1, stage E, eighth part (CharSet of CFF programs): 6.2.11.4.2-1 is decided for Type 1 and MMType1 fonts
  that a text operator shows (also an empty string or invisible text), whose `/BaseFont` starts with a subset tag (six
  letters A to Z and `+`; `/FontName` does not count) and whose `/FontFile3 /Type1C` program veraPDF parses. A
  `/CharSet` string must name exactly the glyphs of the program: a name the program lacks or a glyph name other than
  `.notdef` it lacks fails; order and repeats do not count. The string is read as veraPDF reads it: PDF names apart by
  white space and comments, up to the first token that is no name, `#` not decoded. Not decided: a name with `#`, a
  token after the names that starts with `(`, `<`, `>` or `[` and an OpenType program (Type 1 programs: see the
  ninth part). A `/CharSet` that is no string, a font without a program and a program veraPDF does not parse are
  not checked. Compared by the test oracle (1196 test PDFs); corpus: all 6 failures found, no false positives.
- PDF/A level 1, stage E, ninth part (Type 1 programs): the new internal unit `LandrixEInvoicePdfType1` reads Type 1
  font programs (`/FontFile`) as veraPDF does, so 6.2.11.4.1-1, 6.2.11.4.1-2, 6.2.11.5-1, 6.2.11.8-1 and 6.2.11.4.2-1
  are decided for simple `/Type1` fonts with such a program. A program without the bytes `eexec` or with nothing
  after it is not parsed; `/Length1` to `/Length3` do not count. The clear text part gives `/Encoding`
  (`StandardEncoding` or the usual array) and `/FontMatrix` (only its first element scales the widths; default
  0.001); the encrypted part `/lenIV`, `/Subrs` and `/CharStrings` (`RD`/`-|`, `ND`/`|-`). The width of a glyph comes
  from `hsbw` or `sbw` at the start of its charstring (numbers, `callsubr`, `return`, `div` and `rmoveto` before it);
  a glyph whose charstring ends before a width counts as missing and is not part of the program for `/CharSet`; of
  two glyphs of one name the last counts. A code takes the name of the font's encoding, else of the program's own
  encoding (none without one); a missing glyph takes `/MissingWidth`, else 0, a code the program's encoding maps to
  `.notdef` the width of `.notdef`. Not decided: the encrypted part in hexadecimal form, PFB segments, white space
  after `eexec` other than CR, LF, CR LF, two LF, a space or a tab, a layout other than the usual one, a negative
  `/lenIV`, other operators before the width (such as `callothersubr`), `MMType1` fonts, a `/FontFile` next to
  `/FontFile2` or `/FontFile3` and standard 14 names. Compared by the test oracle (1268 test PDFs, no differences).
- PDF/A level 1, stage E, tenth part (WMode of embedded CMaps): the new internal unit `LandrixEInvoicePdfCMap` reads
  embedded CMap programs (the stream of a Type 0 font's `/Encoding`) as veraPDF does, and 6.2.11.3.3-2 is decided for
  Type 0 fonts that a text operator shows (also an empty string): the `/WMode` of the CMap dictionary (0 without
  one) must equal the one of the program. veraPDF takes the tokens `/WMode`, a number and `def` anywhere in the
  program outside procedures and arrays (also inside a dictionary, before `begincmap`, after `endcmap`, after stray
  closing brackets), the last one wins, `1.0` counts as 1, and a program without one (or one it cannot read) has 0.
  Not decided: a `/WMode` not followed by an integer and `def`, a real with a fraction or a value beyond 32 bits (in
  the dictionary or the program), a string or name as the dictionary's value, a name with `#`, a string that is not
  closed, `/UseCMap` or the `usecmap` operator and filters other than FlateDecode. Compared by the test oracle
  (1324 test PDFs, no differences); corpus: both failures found, no false positives.
- PDF/A level 1, stage E, eleventh part (codes and CIDs of embedded CMaps): `LandrixEInvoicePdfCMap` also reads the
  codespace ranges and the `cidrange`, `cidchar` and `notdefrange` entries of an embedded CMap as veraPDF does, so
  the glyph rules 6.2.11.4.1-2, 6.2.11.5-1 and 6.2.11.8-1 are decided for Type 0 fonts with an embedded CMap (before
  only for Identity-H/-V), and 6.1.13-10 (no CID above 65535) is now checked. veraPDF reads the blocks outside
  procedures and arrays with exactly the number of entries their count gives; it compares a source code as a number
  whatever its length; the last `cidrange` or `cidchar` entry that holds a code gives its CID, the first
  `notdefrange` entry only where none does, and a code without entry has CID 0 (a code other than 0 on CID 0 fails
  presence and `.notdef`). It splits a string by the codespace ranges in their order: the first range whose first
  byte matches decides, giving its code when every byte lies between the bytes of the bounds and code 0 of that
  length otherwise; a first byte of no range gives code 0 as long as the first range; bytes beyond the string count
  as FF. A CID outside 0 to 65535 has no glyph (its widths stay open). 6.1.13-10 fails for a CMap of a shown Type 0
  font whose `cidchar` CIDs or last `cidrange` CIDs (first CID plus high minus low bound) go above 65535, whether a
  code uses them or not; `notdefrange` entries and `/W` do not count. Not decided: codespace ranges shorter than one
  before them, codespace bounds of two lengths, entries other than hexadecimal strings of one to four bytes and
  integers of 32 bits, a block without count or not complete, `bfchar`/`bfrange` blocks, codes beyond 31 bits, the
  `usecmap` operator and `/UseCMap` (for 6.1.13-10 only below the limit). Compared by the test oracle (1561 test
  PDFs, no differences); corpus: all three 6.1.13-10 failures and the glyph failures of both Type 0 fonts with an
  embedded CMap found, no false positives.
- PDF/A level 1, content streams with damaged or partial filter data: veraPDF reads them, so the content rules are
  now decided for them too. A last ASCII85 group of two to four characters gives one byte less than it has
  characters, a single last character gives nothing. A last FlateDecode without a decode parameter dictionary that ends early gives
  the bytes decoded up to there, and a check value of fewer than four bytes is not needed. Still not decided: a
  wrong check value, other errors in the data, a padded last group above 32 bits, and the same cases in font
  programs, `/CIDSet` and `/CIDToGIDMap`.
  Corpus: one ZUGFeRD sample PDF whose first page has a cut-short content stream now gives veraPDF's failures
  exactly.
- PDF/A level 1, the colour space name of an inline image: veraPDF takes a device name (also abbreviated) as that
  device or the `/Default*` entry of the stream's own resources, without looking at a resource entry named like the
  device, and looks any other name up in the stream's resources, then the page's. The colour rules are now decided
  for such images in page content (before, a name the resources changed left them open); inline images in a form
  with its own resources stay open. Corpus: `6-2-4-3-t01-fail-l` of the veraPDF test suite now fails 6.2.4.3-2 as
  veraPDF does.
- PDF/A level 1, ICC profiles with damaged FlateDecode data: where veraPDF reads no byte at all (fewer than two bytes,
  a zlib header that is not valid, also with white space before it, or data that end before the first byte), the
  profile has no header, so an output profile fails 6.2.3-1 and leaves no output colour space (DeviceRGB then fails
  6.2.4.3-2), and an ICCBased space fails 6.2.4.2-1. Other damaged data stay open. Corpus: `6-2-3-t01-fail-b` of the
  veraPDF test suite now gives veraPDF's failures exactly.
- PDF/A level 1, the glyphs of Type 3 fonts (6.2.11.4.1-2, 6.2.11.5-1, 6.2.11.8-1) are now decided. The code's name
  comes from `/WinAnsiEncoding` or `/MacRomanEncoding` (as the encoding or its `/BaseEncoding`) and `/Differences`;
  other encodings (also one that refers to nothing) give no name. A glyph is present when its name is a key of
  `/CharProcs` with a stream; a direct `null` counts as missing, any other value makes veraPDF stop. The glyph width
  is the first operand of `d0` (two operands) or `d1` (six operands) when that operator comes first in the glyph
  description, otherwise 0 (also for a `d0` width that is no number); it is compared as it stands with the
  `/Widths` entry (outside `/FirstChar`..`/LastChar` the descriptor's `/MissingWidth`, else 0), whatever the
  `/FontMatrix`, and may differ by up to 1. The name `.notdef` fails 6.2.11.8-1, also in text rendering mode 3,
  where presence and width are not checked. A font without `/Encoding` stays open.
- `tools/pdfcheck/test-oracle.py`: runs veraPDF on the PDF of every PDF/A unit test (the test runner writes them with
  `-pdfa-dump=<folder>`) and compares every rule the native check decides, its prediction that veraPDF stops, and
  every test that says veraPDF stops, with veraPDF itself (627 test PDFs, ~5 minutes; known conservative differences
  with reasons in `tools/pdfcheck/test-exceptions.txt`). Fixed with it: an object whose header has no readable
  generation no longer fails 6.1.9-1 (veraPDF does not take it); veraPDF stops (every rule stays open) on a page tree
  whose root is no dictionary, has no /Count or /Count 0 (its low 32 bits), on a node whose /Count is above its pages,
  on a kid that is no page or node (no object, no /Type, another type) or one of its ancestors, on a filter array with
  an entry that is no name, on a group colour space [/Pattern base], on a Type 3 glyph that shows text in its own
  font and on a number with a letter (as 1e0) in an object; it reads on with a negative /Count or one below the
  pages, with a single Separation without a buildable alternate and with text without a font (which has no font
  to check; before, these left every rule open). The PDF/A unit tests now build documents with a page, since
  veraPDF does not validate one whose page tree has none.
- The test oracle also compares the PDF/A unit tests that check a document directly (not through one rule), 684
  test PDFs in all. Fixed with it: 6.1.12-2 is judged on the signature values of the form's signature fields (with
  /DocMDP in /Perms, also a direct value), no longer on the signatures of /Perms, as veraPDF does; a field's type is
  its own /FT name or the one up its /Parent chain (an /FT that is no name counts as none), not the type of the field
  the walk came from; a field tree with a loop is read once per field, so 6.1.12-2 is decided there. veraPDF stops
  (every rule stays open) on a signature field value that is an indirect dictionary whose /ByteRange is no array of
  at least four numbers, on a /Parent loop without /FT, on a loop in the EmbeddedFiles name tree (not in other name
  trees; that tree now has a walk budget of its own) and on an optional content /Order array that holds itself. A
  hexadecimal string above 65535 bytes is measured whole for 6.1.13-3 (only a literal one is cut short by veraPDF),
  so its length is decided. New tests show how veraPDF reads content streams and string lengths.
- PDF/A level 1: a further metadata packet (of a page, an image ...) is not judged when veraPDF rejects the catalog's
  packet, as veraPDF does (before, 6.6.2.1-2 to -5 stayed open). New unit tests, compared with veraPDF by the test
  oracle (777 test PDFs): pdfaid:part with a sign or leading zeros, metadata streams without /Type or /Subtype, the
  xpacket header attributes, the RDF forms veraPDF rejects, dates in XMP, extension schemas (the last of one
  namespace counts, choice and array types, type names in other case), configuration names compared after
  decoding, where associated files are registered, /Requirements, /ID and a catalog whose /Pages is missing.
- PDF/A level 1: veraPDF stops (every rule stays open) on a content stream with operands before BI when the first
  of them is no dictionary, and on an array operand of cm, m, l, c, v, y, re, Tm or d1 with an item that is no
  number; before, the rules outside the content streams were decided there. New unit tests, compared with veraPDF by
  the test oracle (806 test PDFs): where an operator ends, operands before BI, array operands, which entry of a form's
  resources counts, CalCMYK, JPEG 2000 data after FlateDecode and /N of an ICC profile.
- PDF/A level 1: more unit tests compared with veraPDF by the test oracle (822 test PDFs): fonts (a /W group or a
  JPEG 2000 profile length veraPDF throws on, /CharSet of a subset over a CID-keyed CFF program, .notdef in
  /Differences, widths given as strings or names, a /BaseFont of only +, a CFF program without a /BaseFont, a font
  descriptor that is no dictionary, a Type 0 font without /Type and /BaseFont, registry and ordering as names) and
  JPEG 2000 boxes (no colour specification, a box length of all ones, two header boxes, an image header cut short).
- PDF/A level 1: an indirect Separation colour space without an alternate space that `cs` or `CS` selects under
  another name or in other resources than before leaves the content rules incomplete; veraPDF stops on it (before,
  the checker decided them). New unit tests, compared with veraPDF by the test oracle (843 test PDFs): JPEG 2000
  images that are no stream or that veraPDF throws on without drawing them, a pattern as the colour space of an
  image or a group, output profiles (a colour space field of zero bytes, an indirect `/Length`), and how two
  Separations of one name are compared (references inside arrays, function streams, two pages).
- PDF/A level 1: more unit tests compared with veraPDF by the test oracle (861 test PDFs): integers above 2^53 and
  object header generations beyond 32 bits, CFF programs (unknown charset and FDSelect formats, a charstring without
  an operator, a font matrix, a font DICT index beyond the FDArray) and TrueType programs (without hhea, hmtx or head, cmap formats 4, 6 and 12, a post
  2.5 offset outside the standard names, widths without a usable cmap subtable). A TrueType font whose cmap table has
  no subtables leaves its widths open.
- PDF/A level 1: more XMP unit tests compared with veraPDF by the test oracle (897 test PDFs): value types
  (Boolean, Real, Integer with a sign, MIMEType, AgentName, ProperName, URL, RenditionClass, Rational, GPSCoordinate,
  Lang Alt), a closed choice of text, type names (`bag`, `seq` and `alt` alone, empty, with spaces around), Bag, Seq and
  Alt forms, the first of two properties of one name, and dates (empty and malformed).
- PDF/A level 1: XMP white space and encodings compared with veraPDF by the test oracle (918 test PDFs): the
  white space skipped between XMP elements (tab, U+1680, U+2000, U+2006, U+200A, U+2028, U+2029, U+205F, U+3000),
  the characters there that make a packet invalid (U+0085, U+00A0, U+2007, U+200B, U+202F, U+FEFF), UTF-8 with a
  byte order mark, XML declarations naming UTF-8 or ISO-8859-1, and UTF-16BE.
- PDF/A level 1: an XMP packet whose first bytes show it is not UTF-8 (a UTF-16 or UTF-32 byte order mark, a zero
  byte, `<` and a zero byte) fails 6.6.2.1-5 even where the native reader cannot read it (before: not decided), and
  a packet with a document type declaration is invalid (before: not decided), as veraPDF judges them.
- PDF/A level 1: the filters of content streams (pages, form XObjects, patterns, Type 3 glyphs, appearances) read as
  veraPDF reads them, compared by the test oracle (1020 test PDFs; before: not decided): a filter without a decoder
  there (the short forms `AHx`, `A85`, `LZW`, `RL`, `CCF` on a stream, CCITTFaxDecode, JBIG2Decode, JPXDecode, an
  unknown name) gives no data as the last filter and passes the bytes on before another one; `/Crypt` without
  `/Name` or with `/Identity` passes the bytes on; a `/DecodeParms` whose count differs from the number of filters
  gives no data; a number or null as `/DecodeParms` and a dictionary without `/Predictor` (or with 1) change
  nothing. A `/Filter` that is neither a name nor an array names no filter: the stream is read as stored, and
  6.1.7.2-1 no longer fails for it. With a `/DecodeParms` that is not null, 6.1.7.2-1 (and the stop on an entry
  that is no name) looks only at the first entry of a filter array, as in veraPDF; a reference to null counts as
  given. The parameters of `/Crypt` for 6.1.7.2-1: with one filter a direct dictionary or the first entry of a
  direct array, with several filters the array entry (the array also through a reference); only a direct
  dictionary counts.
- PDF/A level 1: the filters of font programs, `/CIDSet` and `/CIDToGIDMap` read as veraPDF reads them, and the
  stream decoders ASCIIHexDecode, ASCII85Decode, LZWDecode, RunLengthDecode and the PNG and TIFF predictors for
  them and for content streams, compared by the test oracle (1144 test PDFs; before: not decided for every chain but a
  single FlateDecode or a single unknown filter, and for these decoders everywhere). A font program or `/CIDSet`: a
  filter without a decoder there (the short forms, CCITTFaxDecode, JBIG2Decode, DCTDecode, JPXDecode, an unknown
  name) and `/Crypt` of any name pass the bytes on wherever they stand; decode parameters that do not fit the filters
  (another count, an entry that is neither a dictionary nor null) leave the stored bytes. A content stream or
  `/CIDToGIDMap`: such parameters give no data, and `/Crypt` with a `/Name` other than `/Identity` is a filter without
  a decoder (no data as the last filter). Another kind of `/DecodeParms` stays not decided. A `/Predictor` that is no
  number or an integer from 0 to 9 other than 2 counts as none, 2 is the TIFF predictor (decided for 8 bits and one
  row), 10 and above the PNG predictors (row types 0 to 4, an average row only first); `/EarlyChange` 0 of LZWDecode
  counts, any other value as 1. ASCIIHexDecode and ASCII85Decode skip white space and end at `>` or `~` or with the
  data. A `/CIDSet` filters only pass on is read whole, also above 2048 bytes. A `/CIDToGIDMap` with RunLengthDecode
  or a predictor other than 1 stays not decided, and so do an odd number of hexadecimal digits, a partial ASCII85
  group or one above 32 bits, a run cut short, an LZW code beyond the table, a full LZW table, LZW data that end
  without 257 in a code cut short, a PNG row type above 4 or an average row after the first, a predictor row cut
  short, the TIFF predictor on more than one row or other than 8 bits, a real number as a predictor entry and
  `/Colors` outside 1 to 32. A filter chain whose decoders give more than the stream size limit in all stays not
  decided too.
- PDF/A level 1, stage E: a TrueType or CFF font program or a /CIDSet with a filter veraPDF does not know (as its only
  filter) is read undecoded, as veraPDF reads it (before, it counted as empty, so such a program was taken as
  rejected); a content stream or /CIDToGIDMap with such a filter as its last filter reads as empty (chains: see the
  filter entries above). `tools/pdfcheck/glyph-oracle.py` shows these readings (6 cases).

### Changed
- PDF/A check (level 1): the content streams are read faster (token objects reused, numbers and common operators
  read without building strings); the PDF/A part takes about a quarter less time on long documents, with the same
  results.
- The invoice rendering (HTML and Markdown) shows a value EN 16931 requires that the invoice lacks as "not given"
  ("nicht angegeben"; HTML class `missing`) instead of leaving it out, so an incomplete invoice no longer looks
  complete: BT-1, BT-2, BT-3, BT-5, BT-27, BT-40, BT-44, BT-55, at least one line (with ID, item name and, on the top
  level, unit and VAT category) and one VAT breakdown (with its category), the VAT category of a document level
  allowance or charge, and the required value of a note, preceding invoice, payment means, attachment, item
  attribute and classification. A read Factur-X document is held to its profile (MINIMUM: no lines, VAT breakdown or
  buyer country; BASIC WL: no lines; EXTENDED: no unit or category of a line). A VAT rate of 0 without category is no
  longer shown (it read as a zero rate), nor a rate of 0 for category O of a line level allowance or charge, as on
  the line itself (BR-O-05). Test `Render.Missing`; the official examples of the local corpus show no
  mark.
- LandrixXML 0.6.1 (`f3b8437`, was 0.5.0). 0.5.1: fixes of a complete review (many for very large or hostile
  input), XML Schema pattern character classes as in Xerces (the validator of the KoSIT tools), the XSLT prefixes
  `xs` and `fn` bound only where a stylesheet declares them, and a result limit for Schematron. 0.6.0 and 0.6.1: more
  of XPath 3.0/3.1 in the profile `xppSaxon` (EQNames, math functions, `analyze-string`, `parse-xml`, function items
  and higher-order functions), faster positional filters; the library uses none of the renamed or
  extended units, so nothing changes here. `addons/kosit/install-kosit.ps1` fetches the rule files from tag `v0.6.1`
  (unchanged files, same SHA-256). The KoSIT (all corpora, report input and report), visualization, rule, Peppol,
  Factur-X code, PDF and PDF/A oracles show no difference. Reading numbers on 32-bit x86 no longer changes the process-wide
  FPU control word, so the note on threads in `docs/validation.md` drops it.
- Validator: a Schematron step keeps at most `MaxSchematronResults` results (new property of
  `TLandrixEInvoiceValidator`, default 10,000, 0 = no limit, as `MaxErrors` of the XML Schema step); beyond it
  the result gets an error message (`generic-error`; a dynamic error after the limit is a processing error
  instead, and the new `TLandrixEInvoiceValidationResult.Cut` tells both), the document is never accepted, also without
  `acceptMatch` and whatever `customLevel` says; the KoSIT report refuses such a result
  (`ELandrixEInvoiceError`), since the report stylesheets would judge the kept results only. New
  `TLandrixEInvoiceValidationMessage.Cut` marks such messages (also the XML Schema one); the document validation
  reports the KoSIT part of a cut result as incomplete. Before, LandrixXML had no such limit. The KoSIT oracle masks
  only the check time of the report page, also with one-digit day, month or hour.
- `tools/build.ps1`: new set `dev` (before every commit: FPC 3.2.2 Win32/Win64 and Linux with checks, Delphi 6,
  Delphi 13 Win32/Win64). The local toolchains build and run in parallel (`-Jobs`, child processes, output in
  `build/<toolchain>/worker.log`). The new toolchain `x86` (in `dev` and `all`) runs the test runners of the Windows
  toolchains of the call at the same time on a real x86 machine over SSH, in a work tree kept there and brought up to
  date by a manifest; the outputs the cross test and `-Validate` need come back. Without the machine they run locally
  with a warning. The Linux toolchains work in a copy of the tree in the WSL file system (`rsync`, one per checkout)
  instead of on `/mnt/d`. Toolchain names are case-insensitive.
- Code lists: EN 16931 code list values version 18 of the European Commission (valid from 2026-11-15)
  instead of version 17. New members: electronic address scheme 9960, ICD 0249 to 0251 and the 18
  Spanish exemption reasons `VATEX-ES-*`. The rule check keeps judging them as the validators of
  today do (CEN 1.3.16, which does not list them) until they move to CEN 1.3.17.
- CII writer (from `TLandrixInvoice`): what CEN 1.3.17 will reject is still written, with an info: a
  second payment card (CII-SR-495) or a second debited account (CII-SR-496) in the CII as written. An
  attachment without MIME code or file name (CII-DT-105, CII-DT-106) was already reported as missing.
- Diagnostics: the business terms of a rule violation (and of the values the rule check and the
  calculation cannot write or judge) are in the new field `Terms`, no longer in `Path`. For the
  rule check `Path` is now the model path of the violation, or empty; reading and writing keep
  the element path. `ToText` shows the terms where the path stood, so its output is unchanged
  for entries without a path.
- Validation report version 2.0 (internal unit `LandrixEInvoiceValidationReport`): namespace
  `urn:landrix:einvoice:validation-report:2`, schema `schemas/landrix-einvoice-validation-report-2.xsd`;
  version 1 is no longer written (its schema stays in the repository). Verdict, parts, PDF facts and
  findings are below `document` (one is written; the schema allows several). A finding has its path
  in `location` for every part and the business terms of the rule check in the attribute `terms`
  (version 1.0 had the terms in `location`). Standard, profile, hybrid kind and the configuration
  choice and kind are open lists (a consumer treats an unknown value as "other"); verdict, status,
  severity and part stay closed. The element `recipient` and the attribute `finding/@recipient` are
  reserved for recipient profiles and not written yet. `document/@sha256` and `pdf/@invoiceSha256`
  hold the SHA-256 of the validated bytes and of the embedded invoice (`DocumentSha256`,
  `InvoiceSha256` of `TLandrixEInvoiceDocumentValidation`).
- Commercial license: a German version, which prevails; the price is 950 EUR per company; one commercial
  license covers EInvoice-for-Pascal and XRechnung-for-Delphi together.
- Peppol rules: the Peppol Schematron 3.0.22 (OpenPEPPOL October 2026 hotfix, RFC-607) replaces 3.0.21.
  PEPPOL-EN16931-P0112 now also restricts the invoice type code 389 to German parties, and allows 384
  between two Slovak parties as well (Slovakia by the VAT identifier prefix, for the seller also that of
  the tax representative, else the postal country). The pin in `addons/kosit/kosit.json` and the
  OpenPEPPOL unit tests of `tools/rulecheck/peppol-oracle.py` follow; the KoSIT configuration Peppol BIS
  stays at 3.0.21 until KoSIT publishes a newer one, so for 384 between Slovak parties whose postal
  addresses are not both in Germany the native validation accepts what the KoSIT validator rejects (documented in the validation guide; the oracle
  lists the differences in `tools/kosit/kosit-exceptions.txt`). `kosit-oracle.py` no longer reports
  exceptions for `--report` differences as unused when it runs without `--report`, and a report
  difference carries the digests of both masked reports, so an exception covers exactly that pair.
- Validation guide: the validators are not thread-safe (schemas and rules load on first use); give
  each thread its own validators and result objects, or let one thread at a time validate; the
  remaining 32-bit x86 effect on the FPU control word is described there.

### Fixed
- PDF reader, `/EncryptMetadata false` (`/V 4`): the catalog's metadata stream is read as it stands, as ISO 32000-1
  says; before, it was decrypted like every other stream, so its XMP became unreadable (RC4 and AES-128). Other
  streams, also a page's metadata, are still decrypted. `MetadataInClear` of the document tells when this happens;
  PDF/A level 1 then leaves the rules of 6.6 open. Tested with files qpdf wrote with `--cleartext-metadata`.
- PDF reader, crypt filters (`/V 4`): each filter decrypts with its own method. A stream's `/Crypt` filter may now
  name RC4 or AES-128 whatever `/StmF` says, also under `/Identity`, and `/StmF` and `/StrF` may name different
  filters; before, such a stream failed as "unsupported crypt filter" and such a document was refused. Without a
  key length in the filter the key has 128 bits (before: `/Length` of `/Encrypt`, else 40). Tested with files whose
  values qpdf reads.
- PDF/A level 1, encrypted documents: content streams, images and output profiles are read decrypted, so the
  content rules (6.1.6, 6.1.10, 6.1.13 in content, 6.2.x) are decided as for an unencrypted document; before,
  they all stayed open, and a stream veraPDF stops on went unnoticed, so the check decided rules where veraPDF
  reports nothing. With AES-128 only unfiltered or FlateDecode content is read; a font program, `/CIDSet`,
  `/CIDToGIDMap`, another filter, a `/Crypt` filter, damaged AES data and streams and strings encrypted
  differently leave every rule open, as veraPDF may stop there. The reader tells the stored length
  (`StreamStoredLength`), damaged AES data (`StreamDecryptFailed`) and the kind of encryption
  (`EncryptedUniformly`, `EncryptedStreamsAes`).
- PDF/A level 1, 6.1.7.1-1: an empty stream in an encrypted document is no longer decided (it passed before).
- CII reading: of several net payment terms (Factur-X EXTENDED), a later one with nothing but a due date and a
  description no longer gets lost when the first has no due date; its date becomes BT-9, its description is taken when
  the first has none and reported when it differs. Before, the whole term was reported as further payment term and
  BT-9 stayed empty. A later term with more (a partial payment amount, a mandate reference) or with `#SKONTO#` text is
  still reported as a whole.
- Compiler warnings and hints on Free Pascal 3.3.1 and Delphi 13 macOS ARM64: `LandrixEInvoice.inc` switches off FPC
  warning 6060 (case statement without all values; FPC 3.3.1 also reports it for RTL code inlined at `SetLength`), one
  unreachable `else` is gone, and a stream read count is converted explicitly (W1072, `LongInt` is 64 bits there); no
  change in behaviour.
- Compiler hints and warnings on FPC 3.2.2 i386 (Int64 subtraction, signed with unsigned) and Delphi 13 Win32/Win64
  (W1072 for NativeInt lengths and counts, W1057 to W1060 for string casts, now byte-wise ASCII conversions); no
  change in behaviour.
- Reading CII: the due date of a cash discount term whose own period (basis date plus days) ends on another date is the
  net due date BT-9 when no net term gives one, as ZUGFeRD EXTENDED invoices write it (`#SKONTO#` term with
  `DueDateDateTime`); it was dropped silently. Further differing dates are reported.
- Reading CII: a cash discount term with structured discount terms whose text also holds `#SKONTO#` lines (e.g.
  2 % after 10 and after 20 days, structured only for one of them) takes over the structured levels; one of the first three text lines
  whose days and percentage match none of them was lost silently and is now reported.
- Example scenarios `LieferungEUohneMehrwertsteuer` (document allowance in category K with exemption reason and
  code, line exemption reason code) and `Paragr13b` (line exemption reason code), as in XRechnung-for-Delphi;
  ZUGFeRD EXTENDED counts lines and allowances to BT-116 only with matching reason and code (BR-FXEXT-xx-08rev).

## Releases

- [0.9.0-beta.2](docs/changelog/0.9.0-beta.2.md) - 2026-11-17
- [0.9.0-beta.1](docs/changelog/0.9.0-beta.1.md) - 2026-11-13

[Unreleased]: https://github.com/LandrixSoftware/EInvoice-for-Pascal/compare/v0.9.0-beta.2...HEAD
