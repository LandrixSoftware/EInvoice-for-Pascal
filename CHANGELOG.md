# Changelog

All notable changes to this project are documented here: the changes
since the last release in this file, each release in a file of its own
under [docs/changelog](docs/changelog) (moved there when it is released).
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and the project uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html).
Supported invoice standards are documented per release.

## [Unreleased]

### Changed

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
