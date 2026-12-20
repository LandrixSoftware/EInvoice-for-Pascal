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

### Changed

- The rule source of the Peppol rules in writer messages is "Peppol BIS Billing 3.1" (was 3.0), as is the target
  name in the Workbench and the status line of the README; the rules are those of release 3.1.0.

- `tools/build.ps1` locks each `build/<toolchain>/` folder while it compiles, tests and runs the examples and the
  cross test there (`build.lock`, with process ID, program and start time). A second run that needs the same folder,
  also a probe built with `-Program`, waits up to 15 minutes, naming the run that took the lock, and then fails; a
  lock left by a crashed run is taken over with a warning. Test runs reserve the folders they read at the end (cross
  test, `-Validate`, x86 step) before they start, and workers of a parallel run inherit the lock of their folder, so
  two runs from one checkout no longer overwrite each other's units, runners or outputs while they use them.

## Releases

- [0.9.0-beta.4](docs/changelog/0.9.0-beta.4.md) - 2026-12-18
- [0.9.0-beta.3](docs/changelog/0.9.0-beta.3.md) - 2026-12-15
- [0.9.0-beta.2](docs/changelog/0.9.0-beta.2.md) - 2026-11-17
- [0.9.0-beta.1](docs/changelog/0.9.0-beta.1.md) - 2026-11-13

[Unreleased]: https://github.com/LandrixSoftware/EInvoice-for-Pascal/compare/v0.9.0-beta.4...HEAD
