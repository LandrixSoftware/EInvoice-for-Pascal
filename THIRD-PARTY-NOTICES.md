# Third-party notices

## LandrixXML for Pascal

EInvoice-for-Pascal uses LandrixXML for Pascal by Landrix Software,
included as a Git submodule in `external/landrix-xml`.

Original project:
https://github.com/landrix/LandrixXML-for-Pascal

Licensed under the MIT License.
See [LICENSES/MIT.txt](LICENSES/MIT.txt).

LandrixXML contains material derived from third-party works, listed in its own
[THIRD-PARTY-NOTICES.md](external/landrix-xml/THIRD-PARTY-NOTICES.md): tables from the Unicode
Character Database (Copyright (c) 1991-2022 Unicode, Inc., Unicode License V3,
`external/landrix-xml/LICENSES/Unicode-3.0.txt`), the character classes of XML 1.0 (Fourth
Edition) (Copyright (c) 2006 W3C (MIT, ERCIM, Keio), W3C Document License), case mapping tables
computed with SaxonJ-HE 12.9 (no Saxon code), and in its XML Schema
units the error codes, messages and identity constraint matching of Apache Xerces-J 2.12.2
(Copyright 1999-2022 The Apache Software Foundation, Apache License 2.0, see
[LICENSES/Apache-2.0.txt](LICENSES/Apache-2.0.txt); the Xerces NOTICE text is reproduced in the
LandrixXML notices).

## Code lists

The code lists in `tools/codelists/src/` and the code tables generated from them in
`source/LandrixEInvoiceCodes.pas` are taken from the EN 16931 code list values published by
the European Commission (Registry of supporting artefacts to implement EN 16931,
https://ec.europa.eu/digital-building-blocks/sites/display/DIGITAL/Registry+of+supporting+artefacts+to+implement+EN16931).
Source: European Commission. Reuse of Commission documents is governed by Commission
Decision 2011/833/EU. The lists contain codes maintained by UN/CEFACT (UNTDID, UN/ECE
Recommendations 20 and 21), ISO (ISO 3166-1, ISO 4217, ISO/IEC 6523) and other bodies;
versions and checksums are recorded in `tools/codelists/manifest.json`.

## Unicode CLDR

The German country and currency names in `source/LandrixEInvoiceCodeNames.pas` are generated
from Unicode CLDR 49.0.0 (cldr-json, `main/de/territories.json` and `main/de/currencies.json`),
committed byte-exact in `tools/codelists/src/cldr-49/` with checksums in
`tools/codelists/manifest.json`. Copyright (c) 2001-2026 Unicode, Inc. Licensed under the Unicode
License V3, see [LICENSES/Unicode-3.0.txt](LICENSES/Unicode-3.0.txt).

## Adobe Glyph List

The glyph names and Unicode values in `source/LandrixEInvoicePdfGlyphList.pas` are generated from the Adobe
Glyph List 2.0 (`glyphlist.txt` of https://github.com/adobe-type-tools/agl-aglfn, commit 4036a9ca80a6), committed
byte-exact with its licence in `tools/fonts/src/agl/` (checksums in `tools/fonts/manifest.json`).
Copyright 2002-2019 Adobe. Licensed under the BSD 3-Clause License, see
[tools/fonts/src/agl/LICENSE.md](tools/fonts/src/agl/LICENSE.md); the notice is reproduced in the generated unit.
The encoding tables of the same unit are transcribed from ISO 32000-1:2008, Annex D and Table 115, and the
standard Macintosh glyph names from the Apple TrueType Reference Manual ('post' table), in
`tools/fonts/encodings.json`; the predefined CFF strings, encodings and charsets from Adobe Technical Note #5176,
The Compact Font Format Specification, Appendices A to C, in `tools/fonts/cff.json`.

## Factur-X / ZUGFeRD schema

`tools/syntaxmodel/cii.json` and the units generated from it
(`source/LandrixEInvoiceCII.pas`, `LandrixEInvoiceCIIReader.pas`, `LandrixEInvoiceCIIWriter.pas`)
describe the structure (element names, namespaces, order, cardinality, attributes) of the
Factur-X 1.10.0 / ZUGFeRD 2.6 EXTENDED XML schema, which is based on the UN/CEFACT Cross
Industry Invoice. Factur-X is published by FNFE-MPE (France) and ZUGFeRD by FeRD (Germany).
The schema files themselves are not part of this repository: `tools/syntaxmodel/extract-xsd.py`
downloads them from the release package validation-configuration-zugferd 2.6
(https://github.com/LandrixSoftware/validator-configuration-zugferd, Apache License 2.0 for the
validator configuration) and verifies them against the SHA-256 checksums in
`tools/syntaxmodel/manifest.json`. The schema files in that package are the ones published
with the ZUGFeRD 2.6 / Factur-X 1.10.0 release (https://www.ferd-net.de/standards/zugferd,
https://fnfe-mpe.org/factur-x/), under the terms of their publishers.

`tools/syntaxmodel/cii-profiles.json` and the unit generated from it
(`source/LandrixEInvoiceCIIProfiles.pas`) record for each CII path the lowest Factur-X profile
that contains it and the profiles in which it is required. They are derived by
`tools/fieldmap/fieldmap.py --export` from the Factur-X 1.10.0 field table published with the
same release (file `1_FACTUR-X 1.10.0 - EN FR.xlsx`; SHA-256 in `tools/fieldmap/manifest.json`).
The table itself is not part of this repository.

`tools/syntaxmodel/cii-codes.json` and the unit generated from it
(`source/LandrixEInvoiceCIICodeRules.pas`) contain the code checks of the Factur-X 1.10.0
schematron of the five profiles (assert identifiers FX-SCH-A-..., their context paths and the
code lists of the code data bases `FACTUR-X_<profile>_codedb.xml`, and the code lists of
BR-FXEXT-27 from the schematron itself);
`tools/syntaxmodel/cii-cards.json` and the unit generated from it
(`source/LandrixEInvoiceCIICardinalityRules.pas`) contain its cardinality checks (assert
identifiers, context paths, conditions and limits). They are extracted by
`tools/syntaxmodel/extract-xsd.py` from the same release package validation-configuration-zugferd
2.6, which is licensed under the Apache License 2.0; the Factur-X 1.10.0 specification
(`0_FACTUR-X 1.10.0 DE.pdf`, disclaimer in the introduction) places the document under the same licence.
See [LICENSES/Apache-2.0.txt](LICENSES/Apache-2.0.txt). The schematron and
code data base files themselves are not part of this repository; their checksums are in
`tools/syntaxmodel/manifest.json`.

## EN 16931 CII validation artefacts

`tools/syntaxmodel/cii-cards.json` and the unit generated from it
(`source/LandrixEInvoiceCIICardinalityRules.pas`) also contain the count rules among the CII syntax
rules of EN 16931 (assert identifiers CII-SR-..., context paths, counted elements, limits and
severity), as the EN 16931 CII validation artefacts 1.3.16 of CEN/TC 434 implement them
(https://github.com/ConnectingEurope/eInvoicing-EN16931, release validation-1.3.16, file
`schematron/preprocessed/EN16931-CII-validation-preprocessed.sch`), published under the European
Union Public Licence (EUPL) version 1.2. They are extracted by `tools/syntaxmodel/extract-xsd.py`;
the messages are the library's own. The artefacts themselves are not part of this repository;
their checksums are in `tools/syntaxmodel/manifest.json`.

What is taken over are facts of the standard: the rule identifiers of EN 16931, the element paths
of the UN/CEFACT CII D16B syntax its CII binding uses (as the rule contexts name them, with the
conditions some rules attach to them, such as a document type code), and how often an element may
occur: at most or exactly n times, or not together with a second element. Each row keeps
the severity flag of the artefacts; where a Factur-X schematron has the same rule, a merged row
keeps the Factur-X flag, and the levels of the XRechnung configuration are a separate hand-written
table in `tools/syntaxmodel/extract-xsd.py`. The generated data contains no text, schematron or
XSLT code of the artefacts; the extraction script names a few assert expressions literally only
to recognise them and replace them with its own form. The rows are selected and ordered by the
library's own rules, and the library checks them with its own code. The project therefore treats
the data as facts of the standard, not as a work under the EUPL, and names the artefacts here as
their source.

## OASIS UBL 2.1 schema and EN 16931 UBL rules

`tools/syntaxmodel/ubl.json` and the units generated from it (`source/LandrixEInvoiceUBL.pas`,
`LandrixEInvoiceUBLReader.pas`, `LandrixEInvoiceUBLWriter.pas`) describe the structure of the
OASIS Universal Business Language (UBL) 2.1 Invoice and CreditNote schema, reduced to the positive
list `tools/syntaxmodel/ubl-positive.json`. UBL 2.1 is an OASIS Standard
(https://docs.oasis-open.org/ubl/UBL-2.1.html). The list was derived with the EN 16931 UBL
syntax rules (UBL-CR) of the CEN validation artefacts. The schema and rule files are not part of
this repository: `tools/syntaxmodel/extract-xsd.py` downloads them from the KoSIT validator
configuration XRechnung 3.0.2 (https://github.com/itplr-kosit/validator-configuration-xrechnung,
release v2026-08-31) and verifies them against the SHA-256 checksums in
`tools/syntaxmodel/manifest.json`. The files remain under the terms of their publishers.

## Validation configurations and rule files (not part of this repository)

The native KoSIT check reads configuration and rule files that `addons/kosit/install-kosit.ps1`
downloads (or copies from the LandrixXML submodule): the KoSIT validator configurations for
XRechnung and Peppol BIS Billing (Apache License 2.0), the ZUGFeRD / Factur-X configuration
(Apache License 2.0; schemas and Schematron under the terms of FeRD and FNFE-MPE), the configuration for plain
EN 16931 (https://github.com/LandrixSoftware/validator-configuration-en16931, Apache License 2.0; the CEN
validation artefacts in it EUPL-1.2), the EN 16931 and
XRechnung rule files compiled by LandrixXML (EUPL-1.2 and Apache License 2.0; see their
`NOTICE.md`), the Peppol Schematron of OpenPEPPOL and the KoSIT XRechnung visualization
(https://github.com/itplr-kosit/xrechnung-visualization, Apache License 2.0), whose stylesheets
`LandrixEInvoiceKositVisualization` runs. An application that ships these files ships
them under the terms of their publishers; see [docs/validation.md](docs/validation.md#what-to-ship).

## KSeF FA(3) schema and stylesheet (not part of this repository)

`LandrixEInvoiceKsef` reads the XML schema and the HTML stylesheet of the Polish e-invoice structure FA(3) with the
type definitions and templates they import, published by the Polish Ministry of Finance in the central repository of
electronic document templates (https://crd.gov.pl/wzor/2025/06/25/13775/). `addons/ksef/install-ksef.ps1` downloads
them; checksums are in `addons/ksef/ksef.json`. The files name no licence; they remain under the terms of their
publisher. The invoices in `tests/data/ksef/` are invented for the tests of this library.
