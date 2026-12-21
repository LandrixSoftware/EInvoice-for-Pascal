# Changelog

All notable changes to this project are documented here: the changes
since the last release in this file, each release in a file of its own
under [docs/changelog](docs/changelog) (moved there when it is released).
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and the project uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html).
Supported invoice standards are documented per release.

## [Unreleased]

### Added

- Example `WriteZUGFeRD`: writes ZUGFeRD 2.6 / Factur-X 1.10 in the profiles EN 16931 and EXTENDED; the EN 16931
  profile leaves out the document name (BT-X-2) with a warning, and for EXTENDED the package quantity of a line
  (BT-X-47), which the semantic model does not hold, is set in the CII syntax model from `ToCII` after
  `Check` has checked the business rules on the semantic model.
- Example `ValidateInvoice`: validates an XML or PDF document with the installed KoSIT configurations without Java,
  writes the validation report as XML and HTML and shows the invoice as HTML and Markdown; without the KoSIT folder
  an XML document gets no verdict. It uses the preview units of `docs/validation.md`. `tools/build.ps1` builds and runs
  both examples with the others.
- `tools/make-apidoc.py` builds the API reference of the stable units as HTML with PasDoc 1.0.4 (pinned in
  `addons/java-tools/tools.json`, installed by `install-tools.ps1`) into `build/apidoc/`, the German paragraphs
  marked as such and an overload without a description showing the description of the one before it, and packs it
  as `EInvoice-for-Pascal-<version>-api.zip`; it lists the public members still without a description (destructors left out).
- Every public declaration of the stable units (destructors aside) has a description in the API reference: comments for the optional
  values, the list classes, constructors, enumeration values and the old names of the compatibility units; the
  generators of the code lists and the syntax models write comments for the conversion functions, the "not set"
  members, the record lists, the element text and the namespaces. `tools/make-apidoc.py` gives a declaration in a
  run under one comment that comment ("As X") and describes a constant that repeats a value of another unit by
  that value.
- VAT relevance of rule findings (a reading aid for German VAT law, no tax advice): every rule finding of a validation
  has `VatRelevance` (`evat_Format`, `evat_Potential`, `evat_Unrelated`, `evat_Unknown`; `evat_None` for reading, the
  validation itself and KoSIT messages with the code `generic-error` that are no format error) and for
  `evat_Potential` the sections of the UStG in `VatReferences`; `VatCount` counts them per severity, without counting
  a prediction of a rule KoSIT reported again. Format errors are a not well-formed invoice XML (KoSIT, not a read
  error or a parser limit), a schema error (`cvc-...`) and a PDF without an invoice that can be extracted
  (`InvoiceNotFound` of the PDF check result, set for BR-HYBRID-16: no embedded file, none is an invoice, no stream, a
  stream that cannot be decoded or an empty one) and the profile MINIMUM or BASIC WL between German parties (LX-DE-01,
  BR-HYBRID-DE-01/-02), which the BMF letter of 15 October 2025 does not count as an e-invoice. The rules are
  classified by the business terms they check against the table of mandatory VAT details of KoSIT and FeRD
  (25.07.2025): `tools/vat/ustg-table.json` (transcription with source and SHA-256), the reviewed decisions in
  `tools/vat/rules.json`, the generator `tools/vat/gen-vat-relevance.py` (`--check`; `--propose` matches the rule
  texts) writes the internal unit `LandrixEInvoiceVatRelevance` and `docs/vat-relevance.md`, which documents every
  rule of the EN 16931 and XRechnung schematron, of the model check (EN 16931, Peppol, Factur-X), the library's own
  rules, the Factur-X rules checked on the CII syntax model and the Peppol BIS 3.1.0 and Factur-X 1.10 schematron (3
  format, 748 can concern a mandatory detail, 2874 none found, 13 not classified). The rules outside the repository
  are classified by `tools/vat/external-rules.json`, which `tools/vat/extract-external.py` (`--check`) writes from the
  local Peppol and Factur-X files with their SHA-256: the BT and BG numbers of the rule text, the terms the Peppol
  syntax binding gives the element that names a rule, and for the Factur-X asserts `FX-SCH-A-...` the field table
  identifiers of the checked path, narrowed by the conditions of the assert; an assert on a Factur-X extension field
  and a Factur-X report `FX-SCH-R-...` (a part the profile does not use) count as no mandatory detail found. The XML
  report (format version 2.2) writes `vatRelevance` and `vatReferences` per finding and `vatMapping`, `vatFormat`,
  `vatPotential`, `vatUnrelated` and `vatUnknown` on `findings`; the HTML report shows a column and a section with the
  counts and the limits of the classification. The Workbench shows the class of each finding and the counts. KoSIT
  messages of the well-formedness step have `NotWellFormed`.
- Finding groups for invoice recipients (a reading aid; never changes the verdict or the severity): every rule finding
  has `Group`, the subject the rule checks: `efg_Tax` (VAT identifiers, categories, rates, exemption reasons, the VAT
  breakdown, other taxes), `efg_Amounts`, `efg_Payment`, `efg_Parties`, `efg_References`, `efg_Lines`, `efg_Form` (how
  the invoice is written: specification identifier, data types, code and syntax conventions, elements the format does
  not use, an XML that is not well-formed or not schema-valid), `efg_File` (PDF, PDF/A, XMP, the embedded invoice),
  `efg_Unknown`, and `efg_None` for a finding that is no rule finding; an open list. `efg_Tax` is a subject and
  independent of `VatRelevance`. `GroupCount(Group, Severity)` counts like `VatCount`. The group of every rule comes
  from reviewed decisions in `tools/vat/groups.json`: rule families (VAT category rules, PDF rules, elements outside
  the EN 16931 core, data type rules, the Factur-X reports), the business terms a rule names (the group most of them
  belong to), for a rule without terms the path it checks, and single decisions; `tools/vat/gen-vat-relevance.py`
  writes it into `LandrixEInvoiceVatRelevance` (`LandrixEInvoiceRuleGroup`) and documents every rule in
  `docs/finding-groups.md` (469 tax, 227 amounts, 122 payment, 567 parties, 195 references, 139 lines, 1889 form, 30
  file). `tools/vat/extract-external.py` also records the checked path of the Peppol and Factur-X rules without terms.
  The XML report (format version 2.3) writes `group` per finding and `groupMapping` on `findings`; the HTML report
  shows a column and a table of the findings per group with one sentence on each group; the Workbench shows the group
  of each finding and the counts.

### Changed

- PDF/A check: an XMP packet in 8-bit form that the XML reader can decode passes 6.6.2.1-5 (UTF-8) whatever encoding
  its XML declaration names, as veraPDF does (compared by `tools/pdfcheck/test-oracle.py`); before, only UTF-8 and
  ISO-8859-1 were decided and other names left the rule open. A packet the reader cannot decode (an encoding it does
  not know, bytes that do not fit the declared one) still leaves the rule open.
- Validation report: a finding of the rule check whose rule a specification states but no schematron checks
  (BR-FX-02, BR-FX-07, BR-FX-DE-04 to BR-FX-DE-06 of Factur-X 1.10) no longer reads as a prediction of
  KoSIT, which never reports it: the new `WithoutSchematron` of `TLandrixEInvoiceFinding` marks it (`Predicted`
  stays set, the counts are unchanged), the XML report writes `withoutSchematron="true"` (format version 2.1,
  schema `landrix-einvoice-validation-report-2.xsd` extended), the HTML report shows "specification, no
  schematron" with a note of its own and calls the part "Rule check" (was "Rule check (prediction)"), the
  Workbench shows the same label at the finding. `LandrixEInvoiceCheckRuleWithoutSchematron` (internal unit
  `LandrixEInvoiceCheck`) tells these identifiers.
- The rule check tells more rules' details: the VAT category rules BR-xx-08 (taxable amount: expected sum of the
  lines, charges and allowances of the category, and rate where the rule compares by rate, with their counts and the
  tolerance of the syntax) and BR-xx-09 (tax amount: expected amount from taxable amount and rate, or 0) set `Path`
  (`TaxAmountSubtotals[i]....`), `Expected`, `Found` and `Calculation` for the first wrong breakdown; BR-xx-10 sets
  the path (`TaxExemptionReasonCode` when only the code is given); PEPPOL-EN16931-R110 and R111 set the invoicing
  period start or end date as `Expected` and the line date as `Found` (`YYYY-MM-DD`). When BR-S-08 in UBL finds no
  line, allowance or charge with the category and rate of the breakdown, or BR-xx-08 of another category in UBL
  finds no invoice line, `Calculation` says so and `Expected` and `Found` stay empty.
- LandrixXML 0.6.3 (`453d0a6`, was 0.6.1): maps and arrays of XPath 3.1 in XPath, XSLT and Schematron, the json
  and adaptive output methods, XSLT 3.0 static variables and parameters, `xsl:map`; the library needs no change
  of its own code. `unparsed-text()`, which the XRechnung visualization uses for its CSS and scripts, now decodes
  as the XPath evaluator does; the visualization oracle shows the same pages as before. When the submodule is
  missing, `addons/kosit/install-kosit.ps1` fetches the rule files from tag `v0.6.3` (unchanged files, same
  SHA-256). The KoSIT (all corpora, report input and report) and visualization oracles show no difference.
- The preview units (`docs/validation.md`) stay a preview after 1.0: a minor release may change them, and the
  changelog lists every such change; the XML validation report keeps its own format version. The README says what
  counts as a compatible change of the stable API from 1.0 on (additions, new values of open lists such as
  diagnostic kinds and code lists; removing, renaming or changing a meaning needs a major release).
- `docs/reading.md` states the PDF contract: `LoadFromFile` and `LoadFromStream` read a PDF only when `%PDF-`
  stands at the start, as `IsPdfStream` decides; a file with bytes before it is read as XML and raises
  `ELandrixEInvoiceFormatError`, while the document validation recognizes it (LX-PDF-13) when at most 1,024 bytes stand before the header and
  the data does not begin like XML.
- The public declarations of the facade unit `LandrixEInvoice` that had no comment now have one, except the
  destructors.

- The rule source of the Peppol rules in writer messages is "Peppol BIS Billing 3.1" (was 3.0), as is the target
  name in the Workbench and the status line of the README; the rules are those of release 3.1.0.

- `tools/build.ps1` locks each `build/<toolchain>/` folder while it compiles, tests and runs the examples and the
  cross test there (`build.lock`, with process ID, program and start time). A second run that needs the same folder,
  also a probe built with `-Program`, waits up to 15 minutes, naming the run that took the lock, and then fails; a
  lock left by a crashed run is taken over with a warning. Test runs reserve the folders they read at the end (cross
  test, `-Validate`, x86 step) before they start, and workers of a parallel run inherit the lock of their folder, so
  two runs from one checkout no longer overwrite each other's units, runners or outputs while they use them.

### Fixed

- PDF reader: in a file with bytes before `%PDF-` whose cross-reference offsets count from `%PDF-` (the startxref
  offset misses the xref section but hits it when shifted by the header position), the whole chain (`/Prev`,
  `/XRefStm`, object offsets) is read shifted. Such a file no longer has its object table rebuilt by a scan
  (LX-PDF-02, parts incomplete); LX-PDF-13 and PDF/A 6.1.2-1 still report the bytes. Loading through the facade
  is unchanged (`docs/reading.md`).

## Releases

- [0.9.0-beta.4](docs/changelog/0.9.0-beta.4.md) - 2026-12-18
- [0.9.0-beta.3](docs/changelog/0.9.0-beta.3.md) - 2026-12-15
- [0.9.0-beta.2](docs/changelog/0.9.0-beta.2.md) - 2026-11-17
- [0.9.0-beta.1](docs/changelog/0.9.0-beta.1.md) - 2026-11-13

[Unreleased]: https://github.com/LandrixSoftware/EInvoice-for-Pascal/compare/v0.9.0-beta.4...HEAD
