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
  `TLandrixEInvoiceKositValidator`, the KoSIT part on its own, still judges the file as it is.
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

- `TLandrixEInvoiceUtf8` (unit `LandrixEInvoiceTypes`), the library's own name for UTF-8 bytes; the same type as
  `TLandrixXmlUtf8`.
- Correctly spelled names next to three misspelled or misleading ones, which stay: `TLandrixInvoiceNotes.NoteContentsAsText`
  (`NodeContentsAsText`), `iuc_flat_rate` (`iuc_flaterate`), `ipmc_None` (`ipmc_NotImplemented`).
- README: [what counts as compatible from release 1.0 on](README.md#public-api) in detail.
  `tools/api/api-snapshot.py` compares the public interface with the recorded one.

### Changed

- **Breaking:** the owned objects and lists of `TLandrixInvoice` and its parts are read-only properties instead of fields
  (`InvoiceLines`, `PaymentTypes`, `Attachments`, `AccountingSupplierParty`, `Address`, `Attachment.Data` ...).
  Reading and changing their content works as before; replacing the object itself no longer compiles. Use `Assign` or
  `Clear` and `Add...` instead.
- **Breaking:** file names are `TLandrixEInvoiceString` in `TLandrixEInvoicePdfExtractor` (`ExtractInvoiceFromFile`,
  `ExtractAllFromFile`, `IsPdfFile`), `TLandrixInvoiceAttachment.EmbedDataFromFile`,
  `TLandrixInvoiceAttachmentList.TryAddAttachmentByExtension` and `LandrixEInvoiceAttachmentTypeFromFilename`, so names outside the system
  code page work on Delphi 6 to 2007 and Free Pascal too.
- **Breaking (preview):** `TLandrixEInvoiceValidator` is now `TLandrixEInvoiceKositValidator`,
  `TLandrixEInvoiceValidationResult` is `TLandrixEInvoiceKositValidationResult`: they judge one KoSIT configuration.
  To validate any document, use `TLandrixEInvoiceDocumentValidator`, whose names stay.
- A model or stream that is `nil` raises `ELandrixEInvoiceError` in every method of `TLandrixEInvoice`, also in
  `LoadFromStream`, `SaveToStream`, `CalculateLineAmounts` and `CalculateTotals` (before: an access violation).
- Corrected comments and documentation: exceptions of the facade, what is checked for a syntax model, the account
  (`FinancialAccount`) and the mandate (`PaymentMandateID`), `edk_NotAllowed` and `edk_UnknownCode`.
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
