# Changelog

All notable changes to this project are documented here: the changes
since the last release in this file, each release in a file of its own
under [docs/changelog](docs/changelog) (moved there when it is released).
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and the project uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html).
Supported invoice standards are documented per release.

## [Unreleased]

### Added

- Target plain EN 16931 without a CIUS: `est_EN16931`, `TLandrixEInvoiceTargets.EN16931('2017.0')` (UBL only,
  `cbc:CustomizationID` `urn:cen.eu:en16931:2017`, rule set CEN 1.3.17, no default `cbc:ProfileID`). Such UBL
  documents are now detected, read, checked and written; before, they had no specification and were only read
  with an unknown identifier. The check applies the EN 16931 rules, the code list rules (BR-CL-21 and BR-CL-23 as
  errors) and the UBL rules UBL-SR-29, -47, -54, -55 and UBL-DT-06, -07; no XRechnung, Peppol or Factur-X rules.
  Sub lines are written flat, as for Peppol. The validation report names the standard `en16931` (an open
  enumeration, report version 2.3 unchanged). The sweep writes the 16 UBL examples of CEN as `*-ubl-en16931.xml`.
  The Workbench offers the target EN 16931 (UBL).
- Validation configuration for plain EN 16931 in UBL: `LandrixSoftware/validator-configuration-en16931` (CEN 1.3.17,
  the official CEN XSLT for the KoSIT validator and its Schematron source for the native check; UBL 2.1 Invoice and
  CreditNote with `urn:cen.eu:en16931:2017`), module `en16931` of `addons/kosit/install-kosit.ps1`. New
  configuration kind `eck_EN16931` (report token `en16931`); the precedence is ZUGFeRD, Peppol BIS, EN 16931,
  XRechnung, so a plain EN 16931 document goes to this configuration and no longer to the EN 16931 scenarios of
  the XRechnung configuration (CEN 1.3.16); without it registered, the XRechnung configuration still checks it,
  with a warning. `tools/validate.ps1`, the test `Validator.EN16931Outputs`, `examples/ValidateInvoice` and the
  Workbench use it; `tools/kosit/kosit-oracle.py --corpus en16931` compares the KoSIT validator with the native
  check on the CEN examples, mutants and the sweep outputs (also the report input and report), and
  `--corpus auto` includes the fourth configuration.
- Validation page with the invoice (preview API): `TLandrixEInvoiceValidationHtmlWriter.ShowInvoice` (default off;
  off, the page is byte for byte as before) adds the invoice after the findings, as `TLandrixEInvoiceRenderHtmlWriter`
  shows it, in the language of the page, with `ShowBusinessTerms` for the business terms. The writer reads the
  invoice from `InvoiceXml` (for a PDF the embedded invoice); new overloads of `WriteToStream` and `SaveToFile` take a
  document the caller has already read. Of the document section only what reading did not take over is shown; a
  short note replaces the invoice when there is none or it cannot be read. The CSS of the invoice is scoped to its
  section, its headings sit one level below the page. `examples/ValidateInvoice` passes the document it reads for
  `invoice.html` and `invoice.md` to the page; the Workbench shows the invoice on its validation page.
- Oracle for the EN 16931 rules against the unit tests of CEN/TC 434 (`validation-1.3.16` and
  `validation-1.3.17`): `tools/rulecheck/cen-oracle.py` checks the test fragments with `RuleCheckProbe` (new option
  `-cen`: EN 16931 with the rules of 1.3.16, target XRechnung 3.0; option `-en16931`: the UBL tests of 1.3.17
  through the target plain EN 16931, and a second run through the Peppol BIS 3.1 target) and compares the verdict
  of every rule a test names that the target checks: 1,028 of 1,140 fragments (1.3.16) and 1,019 of 1,131 (1.3.17,
  in each of its two runs), 175 rules each. The known differences, each with its reason, are in
  `tools/rulecheck/cen-exceptions.txt` (empty elements the model holds as absent, values the reader does not take
  over, defaults the writers add).
- Rule check UBL-DT-06 and UBL-DT-07 (XRechnung and Peppol, UBL): an attached document the UBL writer writes
  without MIME code or file name. The writer leaves an empty file name out, which the UBL schema allows and the
  EN 16931 schematron rejects; before, `Check` and `SaveTo*` did not report it (a missing MIME code only as a
  missing element of the writer). The other rules of the CEN unit tests the check has no row for are those the
  writers always meet; the header of `LandrixEInvoiceCheck` now also names UBL-DT-01, UBL-SR-12, UBL-SR-18,
  UBL-SR-42, UBL-SR-43 and UBL-SR-44.
- Sweep corpora (`tools/testdata/sync-local.py`, test `Sweep.Official`): `cen` (the UBL and CII examples and the
  test files of CEN/TC 434 `validation-1.3.17`, 63 files), `peppol-national` (the national examples of Peppol BIS
  3.1.0, 3 files) and `peppol-snippets` (its snippets, 16 files). A line of `tests/data/sweep-exceptions.txt` may
  use `*` in the file name, and the finding `invalid` marks a source `tools/validate.ps1` rejects with an error the
  check does not see. A source with a check error or such a mark goes, with its outputs, to `sweep-source-invalid/` and
  `sweep-invalid/` instead of `sweep-source/` and `sweep/` (`build.ps1 -Validate` runs `tools/validate.ps1` on
  `sweep/`, where a warning alone is no rejection, and compares both folders in the XR form). The file names of
  `sync-local.py` end in lower case `.xml` (two CEN UBL examples end in `.XML`). `tools/kosit/kosit-oracle.py --corpus
  peppol` and `--corpus zugferd` also run the new corpora (UBL files with the Peppol BIS customization, CII files);
  KoSIT rejects the CEN Peppol test files the check rejects for PEPPOL-COMMON-R040/-R049 and SE-R-013 for the same
  rules. `Calculate.SweepOracle` recalculates the new invoices too (exceptions in `tests/data/calc-exceptions.txt`).

### Changed

- BT-23 (`ProfileID`) of a new `TLandrixInvoice` (and of `TInvoice` of the XRechnung adapter) is empty: empty
  means the default of the target. XRechnung and Peppol BIS still write `urn:fdc:peppol.eu:2017:poacc:billing:01:1.0`;
  Factur-X / ZUGFeRD and plain EN 16931 write no business process unless the invoice sets one. Before, every new
  invoice carried the Peppol process and wrote it for every target, also into Factur-X documents. Read invoices keep
  what the document carries. The business case examples set BT-23 explicitly, so their files stay as before.
- Tax scheme of the seller's tax registration (BT-32) in UBL: new field
  `TLandrixInvoiceAccountingParty.VATCompanyNumberSchemeID` (no business term of its own; the binding asks only for a
  scheme other than VAT) and `WrittenVATCompanyNumberSchemeID`. The UBL reader keeps the scheme of the source (`FC`
  becomes empty), the UBL writer writes it, `FC` when empty; `VAT` there is reported and `FC` written. CII always
  writes `FC`. Before, the UBL writer always wrote `FC`, so a Norwegian Peppol invoice with "Foretaksregisteret" under
  the scheme `TAX` lost the scheme and broke NO-R-002 (warning, a rejection in the Peppol configuration without
  acceptMatch). The Peppol check NO-R-002 now holds for "Foretaksregisteret" with the scheme `TAX`; before, it failed
  for every Norwegian seller. The outputs of the Norwegian Peppol examples (`Norwegian-example-1.xml`, the snippet
  `price.xml`) pass `Validator.PeppolOutputs` without known rejection.
- Reading CII: a header `ram:AdditionalReferencedDocument` without `ram:TypeCode` is no longer an attachment without
  type code in `Invoice.Attachments`. EN 16931 binds these references only by type code (916 BG-24, 50 BT-17,
  130 BT-18), so such a reference has no business term; the reader reports it as not mapped and leaves it in the CII
  model. Before, the CII writer reported the missing `ram:TypeCode` (required by the Factur-X profiles EN16931 and
  EXTENDED, optional in the schema), and the UBL writer wrote it as an additional document reference (BG-24). The
  CEN examples carry e.g. a tender reference (BT-17 in their UBL counterpart) that way.
- LandrixXML 0.7.0 (`f1e75d2`, was 0.6.3): an XSLT 3.0 processor (0.6.4) and, in 0.7.0, more XPath 3.1 functions,
  HTML 4 output, more formats and encodings and much less time and memory for large documents. The library uses
  neither of the two names 0.7.0 removed. 0.7.0 also stops an XML Schema or Schematron step when the text it keeps
  (messages with their paths or locations) exceeds 64 KB times the limit of findings; the validator's message for a
  cut step (`Cut`) and `docs/validation.md` now name that limit as well. When the submodule is missing,
  `addons/kosit/install-kosit.ps1` fetches the rule files from tag `v0.7.0` (unchanged files, same SHA-256). The
  KoSIT (all corpora, report input and report) and visualization oracles show no difference.
- Oracle tool in `addons/java-tools/tools.json`: qpdf 12.4.4 (was 12.4.3); the PDF oracle gives the same results. The
  Temurin runtime stays at 21.0.12.1: 21.0.13 still has no Windows ARM64 build.

### Fixed

- Reading payment terms text (BT-20): a `#SKONTO#` line becomes a cash discount only when its `TAGE` (a whole number)
  and `PROZENT`, and a `BASISBETRAG` it has, can be read; a line with a missing or unreadable number (for example
  `#SKONTO#Tage=7#PROZENT=2.00#` or a decimal comma) stays text in `PaymentTermNetNote`. Before, the number became 0, so
  writing the invoice again produced a valid line with 0 days or 0 percent, or without its base amount, that the
  source did not say. Lenient forms
  with readable numbers (`PROZENT=2`) are still read.

## Releases

- [0.9.0-beta.5](docs/changelog/0.9.0-beta.5.md) - 2026-12-21
- [0.9.0-beta.4](docs/changelog/0.9.0-beta.4.md) - 2026-12-18
- [0.9.0-beta.3](docs/changelog/0.9.0-beta.3.md) - 2026-12-15
- [0.9.0-beta.2](docs/changelog/0.9.0-beta.2.md) - 2026-11-17
- [0.9.0-beta.1](docs/changelog/0.9.0-beta.1.md) - 2026-11-13

[Unreleased]: https://github.com/LandrixSoftware/EInvoice-for-Pascal/compare/v0.9.0-beta.5...HEAD
