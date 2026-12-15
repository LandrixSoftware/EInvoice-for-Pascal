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
  (`TLandrixCIITradePriceList`, at most 3 each, not checked) with the new `TLandrixCIITradePrice.TypeCode` (BT-X-617,
  BT-X-618); `TLandrixCIILineTradeSettlement.InvoiceReferencedDocument` is a list; new are
  `TLandrixCIILineTradeAgreement.EffectiveNetProductTradePrice` and `TLandrixCIITradeTax.GrandTotalAmount`. The
  mapping to `TLandrixInvoice` takes the price without type code and reports typed prices as not mapped.

### Added
- `TLandrixEInvoiceSpec.RuleSet` (`TLandrixEInvoiceRuleSet`): the rule set a target is checked against
  (`ers_CEN1316` for XRechnung and Peppol, `ers_FacturX110` for Factur-X). Factur-X 1.10 names the IGIC and IPSI
  rules BR-IG-... and BR-IP-... (BR-FXEXT-IG-01, BR-FXEXT-IP-01) instead of BR-AF-... and BR-AG-...;
  `LandrixEInvoiceCheckRule` treats an identifier of another rule set as not applicable.
- Compat adapter: `ZUGFeRDEN16931Version_260` and `ZUGFeRDExtendedVersion_260`; the detection returns them.
  `ZUGFeRDEN16931Version_250` and `ZUGFeRDExtendedVersion_250` are deprecated and write ZUGFeRD 2.6.
- Factur-X EXTENDED writes the department of a contact (BT-41-0, BT-56-0) next to the person name: the EXTENDED
  schematron of Factur-X 1.10 no longer has CII-SR-465/466 (rule key `Party.ContactDepartmentWithName`).
- BR-FXEXT-CO-32 (Factur-X 1.10 EXTENDED, warning): the net amount of a DETAIL line equals quantity x (net price / base
  quantity) + charges - allowances, the difference rounded to the smallest currency unit at most 2 of them.
- `tools/rulecheck/fx-rule-oracle.py`: negative oracle for the native Factur-X rules; mutants of the ZUGFeRD 2.6
  examples and the local CII examples, KoSIT (ZUGFeRD 2.6 configuration) against `RuleCheckProbe -levels`.

### Changed
- Factur-X 1.10 rules: BR-CO-25 is a warning from BASIC WL to EXTENDED; BR-50 and BR-61 also apply when the account
  is missing (payment means 30 or 58); BR-CO-09 accepts the prefix SS and no longer AN (EL stays); the IGIC rate may
  be 0 (BR-IG-05 to -07); the VAT breakdown tolerance of BR-xx-08 is symmetric (a difference of 1.00 fails both
  ways); BR-FXEXT-xx-01 counts only lines without status or with status DETAIL.
- PDF check: the MIME type `application/xml` of the embedded invoice is accepted (Factur-X 1.10, 6.2); the warning
  LX-PDF-09 is retired. The XMP extension schema of an XRechnung PDF gives the XRechnung version as `fx:Version`
  (3.0).
- KoSIT pin: ZUGFeRD 2.6 configuration (`validation-configuration-zugferd-2.6-2027-01-04.zip`) in
  `addons/kosit/kosit.json` and `addons/java-tools/tools.json`; the native validation and the oracles use the
  Factur-X 1.10 Schematron. The Factur-X code asserts FX-SCH-A-... now number 375 (were 366).
- German country and currency names from Unicode CLDR 49.0.0 (was 47.0.0); the rendered names stay the same. CLDR
  now has the German names of the currencies XCG and ZWG, so `tools/codelists/names-de.json` no longer carries them.
- Oracle tools in `addons/java-tools/tools.json`: qpdf 12.4.3 (was 12.4.2) and Mustang 2.27.0 (was 2.26.0); the
  PDF oracle and the Mustang oracle give the same results. The Temurin runtime stays at 21.0.12.1: 21.0.13 has no
  Windows ARM64 build.

## Releases

- [0.9.0-beta.3](docs/changelog/0.9.0-beta.3.md) - 2026-12-15
- [0.9.0-beta.2](docs/changelog/0.9.0-beta.2.md) - 2026-11-17
- [0.9.0-beta.1](docs/changelog/0.9.0-beta.1.md) - 2026-11-13

[Unreleased]: https://github.com/LandrixSoftware/EInvoice-for-Pascal/compare/v0.9.0-beta.3...HEAD
