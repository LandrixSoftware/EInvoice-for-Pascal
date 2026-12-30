# Changelog

All notable changes to this project are documented here: the changes
since the last release in this file, each release in a file of its own
under [docs/changelog](docs/changelog) (moved there when it is released).
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and the project uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html).
Supported invoice standards are documented per release.

## [Unreleased]

### Added

- `TLandrixEInvoice.LoadFrom...` reads an invoice wrapped in a `StandardBusinessDocument` (SBDH), the envelope of the
  Peppol network, UBL and CII. The header is skipped; root name and diagnostic paths are those of the invoice. Before,
  such a file raised `ELandrixEInvoiceFormatError`.
- `TLandrixEInvoiceDocumentValidator` takes the invoice out of such an envelope and validates it like the invoice alone:
  verdict, `InvoiceXml` and the lines of the findings are those of the invoice, `DocumentSha256` is that of the file.
  `TLandrixEInvoiceValidator`, the KoSIT part on its own, still judges the file as it is.
- `TLandrixEInvoiceDocumentValidator.CreateFromKositFolder` (preview) registers every KoSIT configuration of the folder
  `addons/kosit/install-kosit.ps1` wrote, in one call; mapping rule files by hand is no longer needed. A damaged
  installation (missing schema or rule file) raises `ELandrixEInvoiceError`. The script now writes
  `landrix-einvoice-config.xml` into each configuration; run it once more for a folder installed earlier, if you want to
  use the constructor. `Options.Configurations` lists the registered configurations. The examples ValidateInvoice and
  Workbench use it. Existing code with `Options.AddConfiguration` works as before.
- Polish KSeF invoices of the structure FA(3): the preview unit `LandrixEInvoiceKsef` (`TLandrixEInvoiceKsefViewer`)
  validates them against the official XML schema and shows them as an HTML page (Polish) with the official stylesheet,
  without Java. `addons/ksef/install-ksef.ps1` downloads schema and stylesheet; example `ShowKsefInvoice`. FA(3) is not
  read into `TLandrixInvoice` and not written. See
  [Validating and showing invoices](docs/validation.md#polish-ksef-invoices-fa3).
- README: [formats that could be added on request](README.md#further-formats-on-request), by GitHub issue.
- Documentation: [Moving from ZUGFeRD-for-Delphi, field by field](docs/compat-zugferd-fields.md) (German:
  `docs/de/compat-zugferd-fields.md`): every property and method of `TZUGFeRDInvoiceDescriptor` and
  `TZUGFeRDTradeLineItem` that sets invoice content, with the business term and the field of `TLandrixInvoice`, or
  of the CII syntax model where `TLandrixInvoice` has none, and the properties without a counterpart. The guide
  `docs/compat-zugferd.md` links to it in place of the announcement.

### Changed

- The finding for a document no registered configuration takes says so plainly: "No registered configuration supports
  this document (none has exactly one scenario that matches it)". Verdict and report format are unchanged.
- LandrixXML 0.8.0 (`a05ec00`, was 0.7.0): fallback and automatic namespace declarations for documents that lack
  them, the XPath namespace axis and namespace nodes, `lang` on `xsl:sort`, and fixes in the XSLT processor. The
  library uses none of the new options and no API it uses changed. When the submodule is missing,
  `addons/kosit/install-kosit.ps1` fetches the rule files from tag `v0.8.0` (unchanged files, same SHA-256).

## Releases

- [0.9.0-beta.6](docs/changelog/0.9.0-beta.6.md) - 2026-12-28
- [0.9.0-beta.5](docs/changelog/0.9.0-beta.5.md) - 2026-12-21
- [0.9.0-beta.4](docs/changelog/0.9.0-beta.4.md) - 2026-12-18
- [0.9.0-beta.3](docs/changelog/0.9.0-beta.3.md) - 2026-12-15
- [0.9.0-beta.2](docs/changelog/0.9.0-beta.2.md) - 2026-11-17
- [0.9.0-beta.1](docs/changelog/0.9.0-beta.1.md) - 2026-11-13

[Unreleased]: https://github.com/LandrixSoftware/EInvoice-for-Pascal/compare/v0.9.0-beta.6...HEAD
