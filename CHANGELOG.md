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
- Documentation: [Moving from ZUGFeRD-for-Delphi, field by field](docs/compat-zugferd-fields.md) (German:
  `docs/de/compat-zugferd-fields.md`): every property and method of `TZUGFeRDInvoiceDescriptor` and
  `TZUGFeRDTradeLineItem` that sets invoice content, with the business term and the field of `TLandrixInvoice`, or
  of the CII syntax model where `TLandrixInvoice` has none, and the properties without a counterpart. The guide
  `docs/compat-zugferd.md` links to it in place of the announcement.

## Releases

- [0.9.0-beta.6](docs/changelog/0.9.0-beta.6.md) - 2026-12-28
- [0.9.0-beta.5](docs/changelog/0.9.0-beta.5.md) - 2026-12-21
- [0.9.0-beta.4](docs/changelog/0.9.0-beta.4.md) - 2026-12-18
- [0.9.0-beta.3](docs/changelog/0.9.0-beta.3.md) - 2026-12-15
- [0.9.0-beta.2](docs/changelog/0.9.0-beta.2.md) - 2026-11-17
- [0.9.0-beta.1](docs/changelog/0.9.0-beta.1.md) - 2026-11-13

[Unreleased]: https://github.com/LandrixSoftware/EInvoice-for-Pascal/compare/v0.9.0-beta.6...HEAD
