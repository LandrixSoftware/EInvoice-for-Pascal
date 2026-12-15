# Changelog

All notable changes to this project are documented here: the changes
since the last release in this file, each release in a file of its own
under [docs/changelog](docs/changelog) (moved there when it is released).
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and the project uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html).
Supported invoice standards are documented per release.

## [Unreleased]

### Changed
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
