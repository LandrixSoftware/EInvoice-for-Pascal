# Changelog

All notable changes to this project are documented here: the changes
since the last release in this file, each release in a file of its own
under [docs/changelog](docs/changelog) (moved there when it is released).
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and the project uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html).
Supported invoice standards are documented per release.

## [Unreleased]

### Changed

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
