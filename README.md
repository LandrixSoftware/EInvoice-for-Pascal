# EInvoice for Pascal

A unified electronic invoicing library for Delphi and Free Pascal supporting XRechnung,
ZUGFeRD / Factur-X, Peppol BIS Billing, UBL and CII.

> **Status:** beta, version 0.9.0-beta.7. Reading, writing and checking work for XRechnung 3.0,
> ZUGFeRD 2.6 / Factur-X 1.10, Peppol BIS Billing 3.1 and plain EN 16931 (UBL), and documents are validated against the
> KoSIT configurations without Java. The API may still change until 1.0; see the
> [CHANGELOG](CHANGELOG.md).

## Goals

- One library for reading and writing electronic invoices according to EN 16931:
  XRechnung (UBL and CII), ZUGFeRD / Factur-X (MINIMUM to EXTENDED), Peppol BIS Billing and
  plain EN 16931 without a CIUS (UBL).
  MINIMUM and BASIC WL carry no invoice lines; in Germany they do not count as e-invoices
  since 2025, in France they serve as booking aid. The library writes them on request and
  leaves the legal judgement to the application.
- One code base for **Delphi 6 through Delphi 13** and **Free Pascal 3.2.2+**
  (Windows, Linux, macOS).
- Three levels of access:
  - `TLandrixInvoice`: the semantic invoice model (business terms `BT-...` / `BG-...`),
    independent of the syntax. This is the model known as `TInvoice` from
    XRechnung-for-Delphi.
  - `TLandrixCII...`: the CII syntax model generated from the schema, with everything Factur-X
    EXTENDED has, for what the semantic model does not cover.
  - `TLandrixUBL...`: the UBL syntax model generated from the schema, with the elements of
    EN 16931, XRechnung and Peppol (an extensible positive list).
- Validation without Java: documents are checked against the official KoSIT configurations
  (XML schema and Schematron) natively, with the same verdict as the KoSIT validator (one
  documented Peppol exception, see the validation guide; an invoice in a Peppol SBDH envelope is taken out first); the
  KoSIT report and the KoSIT XRechnung visualization are made with the XSLT engine of LandrixXML,
  and invoices are shown as HTML or Markdown.
- Polish KSeF invoices, FA(3): checked against the official XML schema and shown as HTML with the official
  stylesheet of the Polish Ministry of Finance, without Java ([how to](docs/validation.md#polish-ksef-invoices-fa3)).
  They are not read into the invoice model and not written; see
  [Further formats on request](#further-formats-on-request).
- No dependency on MSXML or other XML libraries: XML is handled by
  [LandrixXML for Pascal](https://github.com/landrix/LandrixXML-for-Pascal),
  included as a Git submodule.

## Quick start

```pascal
uses
  LandrixEInvoiceTypes, LandrixEInvoiceSpecs, LandrixEInvoiceInvoice, LandrixEInvoice;

// write
TLandrixEInvoice.SaveToFile(Invoice, 'invoice.xml', TLandrixEInvoiceTargets.XRechnung('3.0', esy_UBL));

// read XML or a ZUGFeRD / Factur-X PDF
Doc := TLandrixEInvoice.LoadFromFile('invoice.pdf');
try
  WriteLn(string(Doc.Invoice.InvoiceNumber));
finally
  Doc.Free;
end;
```

Writing checks the business rules of the target and refuses an invalid invoice
(`ELandrixEInvoiceWriteError`, nothing written).

## What is checked

The rule check predicts what the official validator reports for the document the library
would write. Each family is compared with an official reference:

| Target | Rules | Compared with |
|---|---|---|
| all EN 16931 targets | BR-01 to BR-65 (except those the writers always meet, see [Checking](docs/checking.md)), BR-CO-..., the VAT category rules BR-S-... to BR-AG-... (Factur-X 1.10, Peppol BIS 3.1.0 and plain EN 16931: BR-IG-..., BR-IP-...) | KoSIT XRechnung test suite, CEN/TC 434 unit tests |
| XRechnung 3.0 | BR-DE-..., BR-DEX-09, the code lists BR-CL-01 to BR-CL-26 (with the extension BR-DEX-01, BR-DEX-04 to BR-DEX-08), the PEPPOL-EN16931 rules of its schematron; CII: the 48 count rules among the CII syntax rules CII-SR-... and CII-SR-465/466 | KoSIT XRechnung test suite (CII-SR: KoSIT validator on the CII examples and mutants) |
| ZUGFeRD 2.6 / Factur-X 1.10 | the EN 16931 rules per profile, BR-FXEXT-... (EXTENDED), the 375 code asserts and the 557 cardinality asserts FX-SCH-A-..., the CII-SR rules of its schematrons that the cardinality table holds (CII-SR-465, -466, -469, -472 to -476), BR-FXEXT-27 (code list by `@listID`); BR-FX-01, BR-FX-02, BR-FX-07 and BR-FX-DE-04 to BR-FX-DE-06 of the specification (no schematron) | KoSIT validator on the ZUGFeRD examples and mutants (the specification rules: tests only) |
| plain EN 16931 (UBL) | the EN 16931 rules of CEN 1.3.17, no CIUS rules | CEN/TC 434 unit tests 1.3.17 |
| Peppol BIS 3.1.0 | the whole Peppol schematron: PEPPOL-EN16931-..., PEPPOL-COMMON-... (identifier check digits), the national rules of DE, DK, GR, IS, IT, NL, NO, SE and SK | OpenPEPPOL unit tests |

In all about 380 rule identifiers, the 932 Factur-X code and cardinality asserts and 50 CII-SR rules. The check does not replace
schema validation; see [Checking](docs/checking.md) for the details and the known limits.

## Further formats on request

These are not implemented and not planned for a date. If you need one of them, please open an
[issue](https://github.com/LandrixSoftware/EInvoice-for-Pascal/issues) and say what for (receiving, writing,
which country); that decides what comes next. Please attach no real invoices.

- **Poland, KSeF FA(3)**, beyond checking and showing: reading into `TLandrixInvoice`; writing FA(3) and the
  connection to the KSeF API.
- **Formats based on EN 16931 or Peppol**, which fit the existing models: Croatia (CIUS-HR), Romania (RO e-Factura,
  CIUS-RO), the national rules of France, Peppol BIS Self-Billing, Peppol PINT (outside the EU).
- **National formats with an XML syntax of their own**, each needing its own reader or writer and mapping: Italy
  (FatturaPA), Spain (Facturae), Austria (ebInterface), Czechia (ISDOC), Finland (Finvoice), Hungary (NAV Online
  Számla).

## Documentation

- [Getting started](docs/getting-started.md) ([Deutsch](docs/de/getting-started.md)): setup,
  the three models, targets
- [Writing](docs/writing.md), [Reading](docs/reading.md), [Checking](docs/checking.md),
  [Rules of this library](docs/rules.md) (the own LX-... identifiers)
- [Validating and showing invoices](docs/validation.md): the KoSIT files, validation, reports
  (also the KoSIT report), HTML and Markdown, the KoSIT visualization, Polish KSeF invoices, what to ship
- [Moving from XRechnung-for-Delphi](docs/compat-xrechnung.md),
  [moving from ZUGFeRD-for-Delphi](docs/compat-zugferd.md)
- [Examples](examples/): console programs for Delphi (`.dpr`) and Lazarus (`.lpi`), including
  the 30 business cases of XRechnung-for-Delphi, and Workbench, a window (VCL and LCL) to create,
  open, check and show invoices
- API reference of the stable units: HTML built with PasDoc by `python tools/make-apidoc.py`
  (PasDoc from `addons/java-tools/install-tools.ps1`), English and German; from the next release
  on attached to each GitHub release as `EInvoice-for-Pascal-<version>-api.zip`

## Public API

The facade `TLandrixEInvoice` (unit `LandrixEInvoice`) reads and writes invoices with one call;
the stable units below are covered by semantic versioning from release 1.0 on. Every unit states
its level in a comment before its `unit` line (`API: stable` or `API: internal`), and
`tools/check-forbidden.py` checks that the interface of a stable unit uses no internal unit.

- **Stable:** `LandrixEInvoice` (facade, documents, exceptions), `LandrixEInvoiceTypes`,
  `LandrixEInvoiceInvoice`, `LandrixEInvoiceCodes`, `LandrixEInvoiceDiagnostics`,
  `LandrixEInvoiceSpecs`, `LandrixEInvoiceCII` and `LandrixEInvoiceUBL` (syntax models),
  `LandrixEInvoicePdf`, `LandrixEInvoiceCompatXRechnung`, `LandrixEInvoiceCompatXRechnungAdapter`,
  `LandrixEInvoiceCompatXRechnungPdf`.
- **Preview** (marked `API: internal`, documented in [Validating](docs/validation.md)): they stay a
  preview after 1.0, so names and signatures may change in a minor release; the changelog lists every
  such change. The XML validation report has its own format version. `LandrixEInvoiceValidator`, `LandrixEInvoiceValidation`,
  `LandrixEInvoiceValidationReport`, `LandrixEInvoiceValidationHtml`, `LandrixEInvoiceReportHtml`,
  `LandrixEInvoiceRenderHtml`, `LandrixEInvoiceRenderMarkdown`, `LandrixEInvoiceKositReportInput`,
  `LandrixEInvoiceKositReport`, `LandrixEInvoiceKositVisualization`, `LandrixEInvoiceKsef`, `LandrixEInvoiceAdvisory`.
- **Internal** (may change in any release): `LandrixEInvoiceMapCII`, `LandrixEInvoiceMapUBL`,
  `LandrixEInvoiceCheck`, `LandrixEInvoiceCheckPeppol`, `LandrixEInvoiceIdentifiers`,
  `LandrixEInvoiceCodeNames`, `LandrixEInvoiceRenderLabels`, `LandrixEInvoiceRender`,
  `LandrixEInvoiceRenderWalk`, `LandrixEInvoiceRules`, `LandrixEInvoiceCalc`, `LandrixEInvoiceSubLines`, `LandrixEInvoiceEnvelope`, `LandrixEInvoicePdfObjects`, `LandrixEInvoicePdfSyntax`, `LandrixEInvoicePdfARules`, `LandrixEInvoicePdfCheck`, `LandrixEInvoicePdfContent`, `LandrixEInvoicePdfFontProgram`, `LandrixEInvoicePdfTrueType`, `LandrixEInvoicePdfCff`, `LandrixEInvoicePdfType1`, `LandrixEInvoicePdfCMap`, `LandrixEInvoicePdfFontGlyphs`, `LandrixEInvoicePdfGlyphList`, `LandrixEInvoicePdfXmp`, `LandrixEInvoiceLexical`, `LandrixEInvoiceExact`, `LandrixEInvoiceFiles`, `LandrixEInvoiceVatRelevance`,
  `LandrixEInvoiceCIIProfiles`, `LandrixEInvoiceCIICodeRules`, `LandrixEInvoiceCIICardinalityRules`, and the
  readers and writers `LandrixEInvoiceCIIReader`, `LandrixEInvoiceCIIWriter`,
  `LandrixEInvoiceUBLReader`, `LandrixEInvoiceUBLWriter`. What they offer for reading, writing,
  checking and calculating is reachable through the facade.

What counts as compatible from 1.0 on (stable units): code written for one release compiles with every
later release of the same major version and keeps its meaning. Removing or renaming something,
changing a signature in another way than named below or changing the meaning of a value needs a major release. A minor
release may:

- **add** units, classes, methods (also new overloads and new last parameters with a default),
  properties, fields and enumeration values. Enumerations grow with the standards: code lists, diagnostic kinds, options, standards,
  syntaxes, profiles, sources and rule sets. Write a `case` on them with an `else` and do not store ordinal
  values. Closed are `TLandrixEInvoiceDiagnosticSeverity` and `TLandrixInvoicePaymentTermsType`. A code that a
  later code list drops keeps its member. In the XRechnung-for-Delphi adapter the ordinal values of
  `TXRechnungVersion` and the `cc...` constants stay as they are;
- **replace specification versions**: the library supports the current versions of the standards. A new XRechnung,
  Factur-X or Peppol version may replace the entry of the old one in the specification directory, together with its
  rule set (`ers_...`); the release notes say so. Pin the library release if you must keep writing an older version;
- **follow the schema in the syntax models** (`LandrixEInvoiceCII`, `LandrixEInvoiceUBL`): how they are built stays
  (values with attributes, lists, sub objects created on first access, `Clear`, `IsEmpty`), single members may
  come, go or change with the schema of the standard; the changelog names them. `TLandrixInvoice` is covered fully;
- **check more**: new or stricter rules may report or refuse an invoice that passed before.

Not covered are message texts, diagnostic paths and their number, the written XML byte for byte, the limits
`LandrixEInvoicePdfMax...`, and the memory layout: recompile your application with a new release. Rule identifiers
`LX-...` stay stable; all others follow their rule set. The classes of the model are not made to be derived from.
The conversion functions of `LandrixEInvoiceTypes`, `SetDataFromBase64` and the `To...` mappings of the facade raise
`ELandrixXmlError` of LandrixXML for a value they cannot convert; this class belongs to the promise as well.

`python tools/api/api-snapshot.py --check` compares the interface of the stable units (without the two syntax models) with the recorded one in
`tools/api/baseline/`.

## Getting the sources

```sh
git clone --recurse-submodules https://github.com/LandrixSoftware/EInvoice-for-Pascal.git
```

For an existing clone: `git submodule update --init`.

## Related projects

[XRechnung-for-Delphi](https://github.com/LandrixSoftware/XRechnung-for-Delphi) and
[ZUGFeRD-for-Delphi](https://github.com/LandrixSoftware/ZUGFeRD-for-Delphi) remain available
and maintained. EInvoice-for-Pascal combines their functionality in one library.

## License

EInvoice-for-Pascal is dual-licensed.

You may use the software under either:

- GNU General Public License version 3 or later; or
- the Landrix Software Commercial License.

The commercial license permits integration and distribution
as part of proprietary applications without the copyleft
requirements of the GPL. See [COMMERCIAL-LICENSE.md](COMMERCIAL-LICENSE.md).

Third-party components are listed in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).

## Contributing

Contributions are welcome. Please read [CONTRIBUTING.md](CONTRIBUTING.md) first; it explains
the licensing terms for contributions and the language rules that keep the code compatible
with Delphi 6. Security issues: see [SECURITY.md](SECURITY.md).
