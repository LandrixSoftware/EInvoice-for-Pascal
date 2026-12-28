# Java tools

For applications: the native KoSIT check of the library needs no Java; its files come from
[addons/kosit](../kosit/README.md) ([docs/validation.md](../../docs/validation.md)). The tools here
serve the repository's own test scripts.

Java-based tools around EInvoice-for-Pascal, qpdf for the PDF oracle, commonmark.js for the Markdown oracle and PasDoc for the API reference. Only the scripts and the manifest are in the
repository; the tools themselves are downloaded into this folder (git-ignored).

```powershell
./addons/java-tools/install-tools.ps1                  # tools + Java runtime of this machine
./addons/java-tools/install-tools.ps1 -Platform all    # Java runtimes of all platforms
./addons/java-tools/install-tools.ps1 -NoJre           # use an installed Java runtime
```

Requires PowerShell 7 (Windows, Linux, macOS). On Windows the Linux and macOS JREs are skipped
(their archives contain symbolic links the Windows `tar` cannot create); install them on their own
platform, into the same folder if it is shared.

| Folder | Content |
|---|---|
| `validator/` | KoSIT validator (standalone JAR) |
| `mustang/` | Mustang CLI 2.27.0 (JAR) for `tools/pdfcheck/mustang-oracle.py` |
| `validator-configuration-xrechnung/` | KoSIT configuration for XRechnung 3.0.2 |
| `validator-configuration-bis/` | KoSIT configuration for Peppol BIS Billing 3.0 (3.0.21); `tools/kosit/make-bis-config.py` builds a 3.1.0 variant from it |
| `iso-schematron/` | ISO Schematron skeleton for XSLT 2 (`svrl/iso_svrl_for_xslt2.xsl`, `skeleton/iso_schematron_skeleton_for_saxon.xsl`; MIT license), compiles the Peppol BIS 3.1.0 Schematron for `tools/kosit/make-bis-config.py` |
| `validator-configuration-zugferd/` | configuration for ZUGFeRD 2.6 / Factur-X 1.10 |
| `validator-configuration-en16931/` | configuration for plain EN 16931 in UBL (CEN 1.3.17) |
| `xrechnung-visualization/` | KoSIT XRechnung visualization 2026-12-03; its `xsl/*-xr.xsl` turn UBL and CII into the syntax-neutral XR form (`tools/testdata/xr-compare.py`) |
| `jre/<os>-<arch>/` | Eclipse Temurin 21 JRE: `windows-x64`, `windows-aarch64`, `linux-x64`, `linux-aarch64`, `macos-aarch64` |
| `qpdf/<os>-<arch>/` | qpdf 12.4.4 (`bin/qpdf.exe`), `windows-x64` and `windows-aarch64` for `tools/pdfcheck/pdf-oracle.py`; on Linux and macOS the oracle uses `qpdf` from the `PATH` (the release archives unpack there without the executable bit) |
| `commonmark/` | commonmark.js 0.31.2 (the CommonMark reference implementation, BSD license, one bundled file) for `tools/render/md-oracle.py`, run with Node.js |
| `verapdf/` | veraPDF 1.30.4, command line only (`bin/cli-1.30.4.jar`; GPLv3+ or MPLv2+), the PDF/A reference for `tools/pdfcheck/verapdf-oracle.py`; the script runs its IzPack installer unattended with the Java runtime above |
| `pasdoc/<os>-<arch>/` | PasDoc 1.0.4 (`bin/pasdoc`, GPL-2.0-or-later) for `tools/make-apidoc.py`; `windows-aarch64` uses the x64 build (emulated); on Windows the Linux archives are skipped like the JREs |
| `download/` | downloaded files (cache) |

`tools.json` pins every download by URL and SHA-256; the script refuses a file with another
checksum. To update a tool, change `url`, `file` and `sha256` of its entry together and run the
script again (an entry is reinstalled when its checksum changes, or with `-Force`).

## Validation

`tools/validate.ps1` checks invoice files with these tools; `tools/build.ps1 -Validate` runs it
on the scenario output of the test run. The configuration is chosen by file name
(`-ubl-30x`, `-cii-30x`: XRechnung; `-ubl-en16931`: EN 16931; `-ubl-peppol`: Peppol BIS; `-ciiEN16931-25`,
`-ciiextended-25`: ZUGFeRD). A file passes when the assessment in its report accepts it
(`rep:accept`; for XRechnung, EN 16931 and ZUGFeRD the scenarios' `acceptMatch`, for Peppol BIS the report
stylesheet, which rejects only error-level messages); warnings are listed.

Two pitfalls of the validator 1.6.3 the script works around:

- The validator checks whether a document is piped through standard input. On Windows it fails
  when standard input is the null device (non-interactive shells), so the script passes an empty
  file; on Linux and macOS any redirected input counts as a piped document, so Java inherits the
  standard input of PowerShell there.
- With several configurations in one call, no scenario matches the ZUGFeRD EN16931 files; the
  script calls the validator once per configuration.
