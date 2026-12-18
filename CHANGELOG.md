# Changelog

All notable changes to this project are documented here: the changes
since the last release in this file, each release in a file of its own
under [docs/changelog](docs/changelog) (moved there when it is released).
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and the project uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html).
Supported invoice standards are documented per release.

## [Unreleased]

### Breaking
- ZUGFeRD 2.6 / Factur-X 1.10 replaces ZUGFeRD 2.5 / Factur-X 1.09 as the written and checked release. The targets
  `TLandrixEInvoiceTargets.FacturX('1.10', ...)` and `ZUGFeRD('2.6', ...)` replace `('1.09', ...)` and `('2.5', ...)`;
  the old keys find no specification any more (`ZUGFeRD('2.0', ...)` to `('2.5', ...)` are refused). Documents of
  older releases are still read.
- The CII syntax model is generated from the Factur-X 1.10 EXTENDED schema:
  `TLandrixCIILineTradeAgreement.GrossPriceProductTradePrice` and `NetPriceProductTradePrice` are lists
  (`TLandrixCIITradePriceList`, at most 3 each, see the cardinality asserts) with the new `TLandrixCIITradePrice.TypeCode` (BT-X-617,
  BT-X-618); `TLandrixCIILineTradeSettlement.InvoiceReferencedDocument` is a list; new are
  `TLandrixCIILineTradeAgreement.EffectiveNetProductTradePrice` and `TLandrixCIITradeTax.GrandTotalAmount`. The
  mapping to `TLandrixInvoice` takes the price without type code and reports typed prices as not mapped.
- Peppol BIS Billing 3.1.0 (OpenPEPPOL, December 2026, mandatory from 2027-02-22) replaces 3.0.22 as the checked
  release (`ExactVersion` `3.1.0`); its EN 16931 rules are CEN 1.3.17 (`ers_CEN1317`). Changes of the rule check for
  Peppol: BR-IG-... and BR-IP-... instead of BR-AF-... and BR-AG-...; BR-CO-09 compares whole country codes, accepts
  SS and rejects EL (the list of 1.3.17 lacks it); the code lists BR-CL-... are those of the library (STN instead of
  STD, EAS 9960 instead of 0219 and 0220, ICD 0249 to 0251, VATEX-ES-..., all note subject codes; B stays);
  PEPPOL-COMMON-R040 requires 13 digits, R043 a first digit 0 or 1; R054, R055, R056-1, R056-2, R057 and DE-R-T02
  are errors; PEPPOL-EN16931-P0100 accepts 389; SE-R-006 also needs the buyer in Sweden; GR-R-001-5 is gone.
  Peppol 3.0.22 is not kept as a second rule set: until 2027-02-22, while 3.0.22 is still in force, the check
  already judges by 3.1.0 (for example a Greek VAT identifier with EL or an 0088 address that is no GLN is rejected).

### Added
- BR-FXEXT-27 of Factur-X 1.10 (EXTENDED) on the CII syntax model: the type code of a product characteristic must be
  a code of the list its `@listID` names (FACTUR-X, UNTDID 6313, 6063, 7143 or 7405; without `@listID` FACTUR-X or
  6313), judged as `normalize-space()` gives it (no inner white space). Extracted from the schematron with the code
  asserts (`tools/syntaxmodel/cii-codes.json`, `LandrixEInvoiceCIICodeRules`); `LandrixEInvoiceCheckCIICodeRule` takes
  the identifier. `tools/rulecheck/fx-code-oracle.py` adds type code mutants for it.
- Factur-X 1.10 cardinality asserts on the CII syntax model, generated from the schematron of the five profiles like
  the code asserts (`tools/syntaxmodel/cii-cards.json`, internal unit `LandrixEInvoiceCIICardinalityRules`): the 557
  FX-SCH-A asserts that require at most, exactly or at least n occurrences of a child or an attribute, and
  BR-FXEXT-13 and BR-FXEXT-14 (EXTENDED: at most one gross and one net price without type code). 396 of them can
  fail on the model (the others concern elements it holds once at most, that their own context condition
  requires or that are the only child of an optional object) and are checked with the conditions of the
  schematron (allowance or charge, document type code, VAT identifier scheme, VAT total currency), counting what the
  CII writer writes. Writing, `Check`, `LandrixEInvoiceCheckCII` and reading with `eio_CheckOnRead` run them (not
  with `eio_NoRuleCheck`). An upper bound is an `edk_RuleViolation`; a missing element or attribute the writer
  already reports (`edk_MissingElement`, from the Factur-X field table) gets the identifier in `RuleID` instead of a
  second entry, the others are rule violations of their own. Oracle: `tools/rulecheck/fx-card-oracle.py` (KoSIT on
  the CII examples and on mutants within the schema of each profile; `CIICodeProbe -cards`).
- XRechnung CII: the count rules among the CII syntax rules of EN 16931 (CII-SR-..., CEN validation artefacts 1.3.16,
  rule set `ers_CEN1316`) on the CII syntax model, in the same table and unit as the Factur-X cardinality asserts
  (source pinned in `tools/syntaxmodel/manifest.json`, entry `cen-cii`). 48 rules: the 52 `count()` asserts without
  CII-SR-462, -467, -468 and -470, which compare values (CII-SR-467 and -468 stay in the rule table). 19 of them can
  fail on the model, among them at most one contact of the seller and of the buyer (CII-SR-455, -456), one payment
  terms element with one description (CII-SR-452, -453), one tax point date (CII-SR-461), exactly one net
  price amount per line (CII-SR-439) and exactly one VAT element per line (CII-SR-454); some count over a path of two
  elements, some select referenced documents by their type code as written or with white space collapsed
  (CII-SR-457, -458, -474 to -476). The severity is the one the XRechnung configuration of KoSIT gives them:
  CII-SR-452 to -454, warnings of the schematron, are errors, CII-SR-475 and -476 information (`eds_Info`), the other
  warnings `eds_Warning`; in the Factur-X profiles the schematron's flags apply. Only an error takes the writer's entry
  over. The Factur-X profile schematrons contain six of them (CII-SR-469, -472 to -476), which apply there per profile;
  CII-SR-474 to -476 can fail on the model.
  This closes the gap for a CII syntax model you fill yourself and save as XRechnung (for example two payment terms
  elements). `LandrixEInvoiceCheckCIICardinality` and `LandrixEInvoiceCheckCIICardinalityRule` (internal) take the
  specification instead of the profile. `fx-card-oracle.py` adds a pass with the KoSIT XRechnung configuration.
- CII-SR-465 and -466 (the contacts of the seller, of the buyer must not have a person name and a department name,
  even in different contacts) on the CII syntax model, in the same table: for XRechnung CII as errors (the level the
  XRechnung configuration of KoSIT gives them; a warning in the EN 16931 schematron), for Factur-X BASIC WL, BASIC
  and EN16931 as errors (fatal in their schematrons). The mapping from `TLandrixInvoice` already wrote the department
  only without a person name; a syntax model you fill yourself or read from XML is now checked too. `fx-card-oracle.py` gains the
  mutation `pair`.
- PDF checker: BR-HYBRID-19 and BR-HYBRID-20 of Factur-X 1.10 on the other embedded files. BR-HYBRID-19: a format
  not in chapter 6.4 (PDF, TXT, GIF, TIFF, JPG, CSV, XML, JSON, XLS, XLSX, ODS), taken from the content, is a warning
  (PNG images, for example, also in the official ZUGFeRD 2.6 examples); a missing MIME type, or one that contradicts
  the content, is an error (PDFs of older ZUGFeRD packages with `application/octect-stream` now fail level 2).
  BR-HYBRID-20: an EDIFACT interchange not named `factur-xedifact.edi`, or a UBL invoice besides the CII invoice not
  named `factur-xubl.xml`, is a warning; such a UBL invoice is no longer a second invoice (BR-HYBRID-16), unless the
  primary invoice is no CII invoice or the file has an invoice name (in `/F` or `/UF`; then also EDIFACT is a second
  invoice). Factur-X 1.10 makes both fatal; the deviations and the format detection are described in
  [docs/rules.md](docs/rules.md).
- Factur-X 1.10 rules of the specification that no schematron checks, from BASIC to EXTENDED: BR-FX-02 (error: an
  item price base quantity BT-149 needs a unit, that of the invoiced quantity BT-130) and BR-FX-07 (information: a
  base quantity used as a divisor, in EXTENDED that of a line without status or with status DETAIL, is above zero),
  BR-FX-DE-04 (warning with seller and buyer in Germany: every line of an invoice other than a prepayment invoice 386
  has the delivery date BT-72, the invoicing period BG-14 or a line period BG-26, and without BT-72 at least the
  delivery country BT-80), BR-FX-DE-05 and BR-FX-DE-06 (section 5.3.3, no severity given there; warnings with seller
  and buyer in Germany, a missing buyer country counting as Germany since MINIMUM does not carry it: MINIMUM and
  BASIC WL use the type code 751, BASIC to EXTENDED do not; the official examples
  MINIMUM_Rechnung and BASIC-WL_Einfach use 380 and get the warning), and on the CII syntax model BR-FX-01 (the applied gross and net price and the effective
  net price of a line have all or none a base quantity, the same one) and the part of BR-FX-02 that compares their
  units (`LandrixEInvoiceCheckCIIPrices`, run with the Factur-X code asserts: writing or checking a CII model,
  reading with `eio_CheckOnRead`).
- `TLandrixEInvoiceSpec.RuleSet` (`TLandrixEInvoiceRuleSet`): the rule set a target is checked against
  (`ers_CEN1316` for XRechnung, `ers_CEN1317` for Peppol, `ers_FacturX110` for Factur-X). Factur-X 1.10 and
  CEN 1.3.17 name the IGIC and IPSI rules BR-IG-... and BR-IP-... (Factur-X also BR-FXEXT-IG-01, BR-FXEXT-IP-01)
  instead of BR-AF-... and BR-AG-...;
  `LandrixEInvoiceCheckRule` treats an identifier of another rule set as not applicable.
- Compat adapter: `ZUGFeRDEN16931Version_260` and `ZUGFeRDExtendedVersion_260`; the detection returns them.
  `ZUGFeRDEN16931Version_250` and `ZUGFeRDExtendedVersion_250` are deprecated and write ZUGFeRD 2.6.
- Factur-X EXTENDED writes the department of a contact (BT-41-0, BT-56-0) next to the person name: the EXTENDED
  schematron of Factur-X 1.10 no longer has CII-SR-465/466 (rule key `Party.ContactDepartmentWithName`).
- BR-FXEXT-CO-32 (Factur-X 1.10 EXTENDED, warning): the net amount of a DETAIL line equals quantity x (net price / base
  quantity) + charges - allowances, the difference rounded to the smallest currency unit at most 2 of them.
- `tools/kosit/make-bis-config.py`: builds a KoSIT validator configuration for Peppol BIS 3.1.0 (KoSIT publishes
  BIS only up to 3.0.21) by compiling the 3.1.0 Schematron with the ISO Schematron skeleton (new in
  `addons/java-tools/tools.json`); `kosit-oracle.py --corpus peppol` runs against it and needs no exceptions.
- `tools/rulecheck/fx-rule-oracle.py`: negative oracle for the native Factur-X rules; mutants of the ZUGFeRD 2.6
  examples and the local CII examples, KoSIT (ZUGFeRD 2.6 configuration) against `RuleCheckProbe -levels`.
- `tools/rulecheck/peppol-oracle.py --written`: the Peppol cardinality rules on what the library writes; the test
  `CheckPeppol.RuleCases` writes one document per rule with a row to `build/<toolchain>/cardinality/`, KoSIT (BIS
  3.1.0 configuration of `make-bis-config.py`) must report exactly the rules of the native check.

- Peppol BIS 3.1.0 rules (warnings): PEPPOL-COMMON-R058 (Luxembourg VAT number), R059 (Luxembourg register number,
  scheme 0240), R062 (Belgian VAT number), SK-R-001 to SK-R-007 (Slovakia: a corrected invoice 384 refers to the
  preceding invoice, street, city and post code of seller and buyer); `LandrixEInvoiceLuxembourgVATValid` and
  `LandrixEInvoiceLuxembourgMatriculeValid` in `LandrixEInvoiceIdentifiers`.
- Peppol BIS 3.1.0 inferred cardinality rules (errors): the 43 of PEPPOL-EN16931-R141 to R276 the writer can break
  (a party, postal address, VAT category, item, payee or tax representative without a required element, a preceding
  invoice reference without number and date, an invoice without type code or currency code; R141 to R208 for credit
  notes, type 381, R210 to R276 for invoices). The writer always meets the other 77. They fire next to the rule on the missing
  value (for example R212 next to BR-07).
- Example scenario `KontaktVerkaeuferOhneTelefonEmail` (`ScenarioSellerContactWithoutPhoneEmail`), as in
  XRechnung-for-Delphi: a seller contact (BG-6) with a name only, written for ZUGFeRD EN16931 and EXTENDED and for
  Peppol without empty telephone and e-mail elements; the business case examples write 137 files, Workbench offers
  the case.

### Changed
- LX-ID-05 (advisory) takes the kind of an identifier from its scheme: the identifiers of parties, the delivery
  location and the electronic addresses with scheme 0088 (GLN), 0160 (GTIN) or 0204 (Leitweg-ID), and a global
  identifier without scheme (counted as GLN), are ASCII identifiers; a character outside ASCII there (e.g. a
  fullwidth digit) gives a warning; so does an item identifier (BT-157) with scheme 0088 or 0204. Before, only the
  GTIN of a line was judged by its scheme.
- `TLandrixEInvoiceDiagnostic.RuleID` is also set on an `edk_MissingElement` of the CII writer when a Factur-X
  cardinality assert requires the element (e.g. FX-SCH-A-000030 for a buyer without name), after the rule check ran.
- PDF checker: the severities of the hybrid rules follow Factur-X 1.10 (annex 4.g). BR-HYBRID-16 (new, error): no, a
  second or an unreadable invoice XML (no embedded file stream, not decodable, empty, not well-formed), reported under
  BR-HYBRID-12 before. BR-HYBRID-12 (the embedding method: name tree, `/AF`, `/Type`, `/F`, `/UF`, MIME type) is a
  warning, no longer an error. BR-HYBRID-11 (`/AFRelationship`, also a missing one) and BR-HYBRID-14
  (`fx:DocumentFileName` and the name in `/F`, no longer also `/UF`) are errors, no longer warnings; PDFs of older
  ZUGFeRD packages with `/AFRelationship /Data` for BASIC, EN 16931 or EXTENDED between German parties now fail level 2.
  With seller and buyer in Germany, BR-FX-DE-03 makes BR-HYBRID-03 to -09 and -14 warnings (before only -03), also when
  the profile of the invoice is not known.
- PDF checker: a complementary UBL or EDIFACT representation (`factur-xubl.xml`, `factur-xedifact.edi`,
  Factur-X 1.10 chapter 6.4) is no longer taken for a second invoice, nor by
  `TLandrixEInvoicePdfExtractor.FindInvoiceIndex` for the invoice, unless it holds a CII invoice (in the checker, any
  invoice XML named `factur-xedifact.edi` besides no CII invoice is a second invoice; an invoice name in `/F` or `/UF`
  counts).
- Factur-X 1.10 rules: BR-CO-25 is a warning from BASIC WL to EXTENDED; BR-50 and BR-61 also apply when the account
  is missing (payment means 30 or 58); BR-CO-09 accepts the prefix SS and no longer AN (EL stays); the IGIC rate may
  be 0 (BR-IG-05 to -07); the VAT breakdown tolerance of BR-xx-08 is symmetric (a difference of 1.00 fails both
  ways); BR-FXEXT-xx-01 counts only lines without status or with status DETAIL.
- Factur-X 1.10 rules BR-FXEXT-CO-10 to -13: a total that differs from the sum by exactly the tolerance (0.01 per
  line, allowance or charge) is judged as the schematron judges it with xs:double sums: the total is compared with
  the nearest double of each sum, so it fails when that double lies on the other side of the sum (BT-106 1.24 for
  a line total of 1.23, whose double lies below 1.23, fails; 1.22 passes). Before, a difference equal to the
  tolerance always passed; it still does where the double sum is not certain to round to the cent sum (the number
  of amounts plus 2, times the sum of their magnitudes in cents, above 2^50, for example 10,000 lines of 120,000.00).
  A line whose status is held as text other than DETAIL (for example INFORMATION) is no longer summed for
  BR-FXEXT-CO-10 and -13 nor counted in the tolerance of -13 and -15, as it is written with that status.
- PDF check: the MIME type `application/xml` of the embedded invoice is accepted (Factur-X 1.10, 6.2); the warning
  LX-PDF-09 is retired. The XMP extension schema of an XRechnung PDF gives the XRechnung version as `fx:Version`
  (3.0).
- KoSIT pin: ZUGFeRD 2.6 configuration (`validation-configuration-zugferd-2.6-2027-01-04.zip`) in
  `addons/kosit/kosit.json` and `addons/java-tools/tools.json`; the native validation and the oracles use the
  Factur-X 1.10 Schematron. The Factur-X code asserts FX-SCH-A-... now number 375 (were 366).
- German country and currency names from Unicode CLDR 49.0.0 (was 47.0.0); the rendered names stay the same. CLDR
  now has the German names of the currencies XCG and ZWG, so `tools/codelists/names-de.json` no longer carries them.
- KoSIT module `bis` of `addons/kosit/install-kosit.ps1`: the rule files `CEN-EN16931-UBL.sch` and
  `PEPPOL-EN16931-UBL.sch` of Peppol BIS Billing 3.1.0 (no longer `en16931-ubl.xml` and `NOTICE.md`); map
  `CEN-EN16931-UBL.xslt` to `CEN-EN16931-UBL.sch` (docs/validation.md). KoSIT's Peppol BIS configuration is still
  3.0.21; where 3.1.0 differs, the native validation follows 3.1.0.
- LX-ID-06 leaves a GLN to PEPPOL-COMMON-R040 entirely when that rule was reported (it now checks the length
  too).
- Business case examples and the Workbench write the seller's Peppol address (scheme 0088) as a valid GLN
  (`4000001000012`).
- Oracle tools in `addons/java-tools/tools.json`: qpdf 12.4.3 (was 12.4.2) and Mustang 2.27.0 (was 2.26.0); the
  PDF oracle and the Mustang oracle give the same results. The Temurin runtime stays at 21.0.12.1: 21.0.13 has no
  Windows ARM64 build.
- Model documentation before the API freeze: the payment term fields hold one net term and up to three cash
  discount levels, which in Factur-X EXTENDED may come from several payment terms (what they cannot hold is
  reported; `TLandrixInvoicePaymentTermsType` gets no further members), `FinancialInstitutionBranch` is the
  payee's BIC (BT-86) also next to a direct debit, as the CII mapping has always read and written it (the comment
  called it the payer's BIC), and the seller and buyer identifier no longer promises to be written without a scheme
  for all time. `docs/reading.md` lists what the model does not hold.
- `tools/testdata/xr-compare.py` counts a line net price (BT-146) of 0 as absent before it sorts the lines when the
  source is Factur-X EXTENDED: its group lines may leave the price out (ZUGFeRD 2.6 example X03), the model holds 0;
  the other profiles require the price, so a lost 0 stays a difference there. The exceptions in
  `tests/data/xr-exceptions.txt` now cover the ZUGFeRD 2.6 examples, with the reasons of their 2.5.2 counterparts;
  the new example X22 has the known derived due date.

### Fixed
- UBL reader: each payment group is read only for its codes, as in CII: the card (BG-18) for 48, 54 and 55, the
  debited account (BT-91) for 49 and 59, the payee account (BG-17) for the other codes; another group is reported.
  A card next to a credit transfer (58) used to win over the account, so writing the invoice again put the card
  number where the IBAN belongs.
- UBL reader: a mandate reference (BT-89) is read only from a direct debit (49, 59), as the writer writes it only
  there; the mandate of another payment means is reported. Before, the mandate of a credit transfer listed before
  the direct debit was kept and the direct debit's own mandate reported, so writing the invoice again put the wrong
  reference on the direct debit.
- `tools/validate.ps1` and `tools/kosit/kosit-oracle.py` find the KoSIT reports of files with spaces in their names
  (the ZUGFeRD 2.6 examples and their outputs): the validator writes a space as `%20` in the report name, so these
  files were counted as "no report".

### Security
- KoSIT XRechnung visualization 2026-12-03 instead of 2026-01-31 (`addons/kosit/kosit.json`, `install-kosit.ps1`,
  `addons/java-tools/tools.json`): the new stylesheet links the external document (BT-124) only for `http` and
  `https` and no longer copies the reference, MIME code and file name of an attachment (BT-125) into the JavaScript
  of the page. The output filter of `LandrixEInvoiceKositVisualization` now accepts only that form
  (`downloadData('...')` with one plain argument); with a stylesheet of an older release the attachment links do
  nothing. Run `install-kosit.ps1` again. `viz-oracle.py` numbers the identifiers of `generate-id()` in the
  attachment links of the HTML page in order of occurrence (XSLT leaves their values to the processor) and finds no
  difference on the 103 documents, among them the two new test files of the release for script in BT-124 and
  BT-125. The new stylesheet no longer lets crafted values reach the filter, so the new test
  `Kosit.VisualizationFilter` feeds it hand-written pages through a test stylesheet of its own.

## Releases

- [0.9.0-beta.3](docs/changelog/0.9.0-beta.3.md) - 2026-12-15
- [0.9.0-beta.2](docs/changelog/0.9.0-beta.2.md) - 2026-11-17
- [0.9.0-beta.1](docs/changelog/0.9.0-beta.1.md) - 2026-11-13

[Unreleased]: https://github.com/LandrixSoftware/EInvoice-for-Pascal/compare/v0.9.0-beta.3...HEAD
