# Rules of this library

[Deutsch](de/rules.md)

Most findings carry the identifier of an official rule (BR-..., PEPPOL-..., FX-SCH-A-...,
BR-HYBRID-..., PDF/A clauses). Where the standards have no rule, this library uses its own
identifiers, all starting with `LX-`. This page lists every one of them.

## How the identifiers work

- An identifier is `LX-<family>-<number>`, the number has two digits.
- Identifier and meaning are stable. Text and severity may change in a release.
- A number is never reused or renumbered. A retired rule stays in this list with
  "retired in <version>" at the end of the column Since and keeps its number reserved.
- A rule whose condition becomes broader gets a new number.
- The prefix says nothing about the verdict: where a finding appears decides that (see
  [Validating](validation.md)). LX-PDF errors count for the verdict of a hybrid PDF, LX-CC rules run
  only when asked for, LX-ID, LX-PL and LX-DE hints never count.
- `python tools/check-forbidden.py` (without arguments) fails when an identifier of the source is
  missing here or in the German list, when a list names an identifier the source does not have
  (unless it is marked retired), or when an identifier appears twice in a list.

Families: `LX-CC` (checks of XRechnung-for-Delphi), `LX-PDF` (hybrid PDF), `LX-ID` (identifiers,
check digits and characters), `LX-PL` (plausibility of dates and payment), `LX-DE` (German tax
law). Reserved for planned checks: `LX-AR` (arithmetic where no official rule exists), `LX-AT`
(attachments).

## LX-CC: checks of XRechnung-for-Delphi

The checks of `TXRechnungInvoiceAdapter.ConsistencyCheck` (number = old error code). They are
policies of that library, not published rules: `TLandrixEInvoice.Check` and writing do not run
them; `LandrixEInvoiceCheckRule` and the compatibility layer ask them one by one. Severity: error.

| Identifier | Terms | Applies to | Finding | Since |
|---|---|---|---|---|
| LX-CC-01 | BG-16 | all but Factur-X EN 16931 | no payment instructions (payment means) | 0.9.0-beta.1 |
| LX-CC-02 | BT-3 | XRechnung | invoice type code 84, 261, 383, 386 or 457 | 0.9.0-beta.1 |
| LX-CC-03 | BG-3 | all | more preceding invoice references than the target allows | 0.9.0-beta.1 |
| LX-CC-04 | BG-19 | all | more than one SEPA direct debit (payment means 59) | 0.9.0-beta.1 |
| LX-CC-05 | BG-18 | all | more than one credit card (payment means 54) | 0.9.0-beta.1 |
| LX-CC-06 | BT-31, BT-30 | all | seller without VAT identifier and legal registration identifier | 0.9.0-beta.1 |
| LX-CC-07 | BT-31, BT-32 | all | seller without VAT identifier and tax registration identifier | 0.9.0-beta.1 |
| LX-CC-08 | BG-DEX-09 | all | third-party payments the target does not allow | 0.9.0-beta.1 |
| LX-CC-09 | BT-34, BT-49 | all | electronic address with scheme EM under Peppol, or without scheme where the default EM does not apply | 0.9.0-beta.1 |
| LX-CC-10 | BG-25 | all | delivery note or delivery date per line the target does not allow | 0.9.0-beta.1 |
| LX-CC-11 | BG-DEX-01 | all | an INFORMATION line on the top level or a DETAIL line with sub lines outside Factur-X EXTENDED | 0.9.0-beta.1 |
| LX-CC-12 | BG-DEX-01 | Factur-X EXTENDED | amount of a GROUP line differs from the sum of its DETAIL and GROUP sub lines (BR-FXEXT-08) | 0.9.0-beta.1 |

## LX-PDF: hybrid PDF (ZUGFeRD / Factur-X)

Findings of the PDF checker for what the BR-HYBRID rules do not name. Where they appear in a
validation:

- `pdfEmbedding`: LX-PDF-01 to LX-PDF-07, LX-PDF-10, LX-PDF-13, and LX-PDF-08 for a limit outside
  the XMP metadata;
- `pdfMetadata`: LX-PDF-11, and LX-PDF-08 for a limit in the XMP metadata;
- `pdfA`: LX-PDF-12; this part does not count for the verdict.

An error fails its part and so rejects the PDF. LX-PDF-02, LX-PDF-03 and LX-PDF-08 mean that not
everything was checked: they leave the parts they affect incomplete (LX-PDF-02 and LX-PDF-03 also
`pdfMetadata`, although they are reported under `pdfEmbedding`), and so the verdict, unless an
error rejects the PDF anyway.

| Identifier | Severity | Finding | Since |
|---|---|---|---|
| LX-PDF-01 | error | the PDF cannot be read or decrypted | 0.9.0-beta.1 |
| LX-PDF-02 | warning | the object table was rebuilt by a scan | 0.9.0-beta.1 |
| LX-PDF-03 | info or warning | ZUGFeRD 1.0 or 2.0: recognised, not checked (warning when the invoice cannot be extracted; when a decoding limit stopped it, LX-PDF-08 instead) | 0.9.0-beta.1 |
| LX-PDF-04 | warning | the stream of the embedded invoice has no `/Params /ModDate` | 0.9.0-beta.1 |
| LX-PDF-05 | warning | `/Params /Size` differs from the decoded length | 0.9.0-beta.1 |
| LX-PDF-06 | warning | the invoice XML is not encoded in UTF-8 | 0.9.0-beta.1 |
| LX-PDF-07 | error | another embedded file without `/AFRelationship` or not in the `/AF` of the catalog or of a page (ISO 19005-3, 6.8; `/AF` of annotations, form fields, structure elements and XObjects is not searched yet) | 0.9.0-beta.1 |
| LX-PDF-08 | warning | a limit was reached; not everything was checked | 0.9.0-beta.1 |
| LX-PDF-09 | warning | the MIME type of the invoice is `application/xml`, not `text/xml` (Factur-X 1.10 allows both) | 0.9.0-beta.1, retired in 0.9.0-beta.4 |
| LX-PDF-10 | error | the embedded invoice is UBL, not a CII invoice of a ZUGFeRD profile | 0.9.0-beta.1 |
| LX-PDF-11 | error | the XMP metadata is missing, cannot be decoded, is not well-formed or has no `rdf:RDF` with `rdf:Description` | 0.9.0-beta.1 |
| LX-PDF-12 | warning | the PDF/A check stopped before it was complete | 0.9.0-beta.3 |
| LX-PDF-13 | warning | the file has bytes before `%PDF-` (at most 1024, which PDF readers accept; ISO 32000-2, 7.5.2 wants the header first); also for a PDF/A-4 claim, which the PDF/A check does not cover, and when the PDF cannot be read | 0.9.0-beta.3 |

### Severities that differ from Factur-X 1.10

Factur-X 1.10 makes BR-HYBRID-19 and BR-HYBRID-20 fatal. The checker reports them under their
identifiers in `pdfEmbedding`, but:

- BR-HYBRID-19 (other embedded files): a format that is not one of chapter 6.4 (PDF, TXT, GIF,
  TIFF, JPG, CSV, XML, JSON, XLS, XLSX, ODS) is a **warning**; PDFs with such attachments, PNG
  images for example, are common in practice, including the official ZUGFeRD 2.6 examples. A
  missing MIME type (`/Subtype`), or one that contradicts the content, is an **error**. Each
  stream is checked once; the invoice itself is checked by BR-HYBRID-12.

  The format is taken from the content, not from the file name, in this order: XML (a root
  element); text, if the type is a text type (so a CSV line `GIF89a;...` stays text); the
  signatures of GIF, TIFF (also BigTIFF), JPEG and PNG, an OLE container, a zip container (ODS if
  its first entry is `mimetype`, stored, without extra field, with exactly the ODS type, its size in the header or after the data; XLSX if
  its central directory, or without one its chain of local headers, has an entry
  `xl/workbook.xml`); PDF (`%PDF-` within the first 1024 bytes; for text content only at the start,
  unless the type is `application/pdf`); text (no control characters other than TAB, LF, FF, CR
  and SUB in the first 64 KB, or a UTF-16 byte order mark; JSON if it starts with `{` or `[`).
  Anything else is not recognised. The type is compared in lower case without parameters and outer blanks or
  tabs.

  The type names a format: `application/pdf`, `image/gif`, `image/tiff`, `image/jpeg`,
  `image/png` (also the aliases `application/x-pdf`, `image/tif`, `image/x-tiff`, `image/jpg`,
  `image/pjpeg`, `image/x-png`), `application/vnd.ms-excel` (XLS),
  `application/vnd.openxmlformats-officedocument.spreadsheetml.sheet` (XLSX),
  `application/vnd.oasis.opendocument.spreadsheet` (ODS), a text type (`text/*`,
  `application/xml`, `application/json`, `application/csv`, `application/edifact`, `*+xml`,
  `*+json`), or another format. Only a sure contradiction is an error: content with a PDF, GIF,
  TIFF, JPEG or PNG signature declared as anything but its format; one of these five formats
  declared for content without its signature; text declared as XLS, XLSX or ODS; an OLE
  container declared as PDF, an image, ODS or text; a zip container declared as PDF, an image,
  XLS or text, an XLSX one also as ODS and an ODS one as XLSX. Where the content alone does not
  decide, the type does: an OLE container is XLS with the XLS type (or an encrypted XLSX with the
  XLSX type), a zip container is XLSX or ODS only as detected above and with that type, text is
  TXT, CSV, XML or JSON (or a complementary EDIFACT representation) with `text/plain`, `text/csv`,
  `application/csv`, `text/xml`, `application/xml`, `application/json` or `application/edifact`.
  An XLSX or ODS without a type gets only the missing-type error. Everything else gets the format
  warning: other formats (PNG, other zip containers, content not
  recognised) and text with another type (`text/html`, `image/svg+xml`,
  `application/octet-stream`). For a container, text or content not recognised, a contradicting
  type gives the error alone.
- BR-HYBRID-20 (complementary representations): a UBL invoice besides the CII invoice, or an
  EDIFACT interchange (text that starts with `UNB`, the data element separator, a syntax
  identifier `UNO` plus a letter and the component separator; the separators of a service string
  advice `UNA` before it, else `+` and `:`), named otherwise than `factur-xubl.xml` or
  `factur-xedifact.edi` (in `/F` or `/UF`, any case) is a **warning**, not a second invoice
  (BR-HYBRID-16), as an unrelated UBL document cannot be told apart. A second invoice stays a
  second invoice: an invoice XML or EDIFACT interchange with an invoice name (`factur-x.xml`,
  `xrechnung.xml`, `zugferd-invoice.xml`) in `/F` or `/UF`, a UBL invoice besides a primary file
  that is no CII invoice (unless it is named `factur-xubl.xml` in `/F` and `/UF`), a CII invoice
  under a complementary name, and any invoice XML named `factur-xedifact.edi` besides no CII
  invoice. Under a complementary name only a CII invoice can be the primary invoice; a UBL invoice
  named so alone leaves the PDF without one (BR-HYBRID-16).

BR-HYBRID-17, -18, -21 and -22 of Factur-X 1.10 are not checked: they need a human judgement (the
PDF shows all invoice data, contradicts no attachment, is text-based, and every attachment can be
told apart by its function; the official ZUGFeRD 2.6 examples attach files whose function only the
file name tells).

## LX-ID: identifiers and characters (advisory)

Hints of the advisory checks (family `eaf_Identifiers`, on by default): characters (LX-ID-01 to
LX-ID-05) and identifiers by their scheme (LX-ID-06 to LX-ID-10). They appear in the part
`advisory` of a validation, which never counts for the verdict, and are at most warnings. The
finding names the model path, the first character as `U+XXXX` with its position (counted in characters) and how many there
are; `found` shows the value with the characters masked as `<U+XXXX>`. The value is never changed.

Identifier fields are identifiers, codes, references, postal codes, telephone numbers, e-mail
addresses and file names; text fields are names and free texts (also the remittance information,
BT-83). ASCII identifiers: VAT identifiers (BT-31, BT-48, BT-63), country and currency codes, the
item identifier (BT-157) with scheme 0160 (GTIN), 0088 or 0204, the SEPA creditor identifier (BT-90), the payment service provider
(BT-86), the mandate reference (BT-89) of a SEPA direct debit (59), the account (BT-84, BT-91) of
a SEPA payment (58, 59) or one that starts like an IBAN, and the identifiers of parties, the delivery
location and the electronic addresses with scheme 0088 (GLN), 0160 (GTIN) or 0204 (Leitweg-ID); a
global identifier without scheme (BT-29, BT-46) counts as GLN, as the writers write it.

| Identifier | Severity | Finding | Since |
|---|---|---|---|
| LX-ID-01 | warning | a bidirectional control character (U+061C, U+200E, U+200F, U+202A to U+202E, U+2066 to U+2069) in an identifier field | 0.9.0-beta.3 |
| LX-ID-02 | warning | an invisible character (e.g. U+200B to U+200D, U+2060, U+FEFF, U+00AD, variation selectors, tag characters) or a space other than U+0020 (e.g. U+00A0, U+2000 to U+200A, U+3000) in an identifier field | 0.9.0-beta.3 |
| LX-ID-03 | warning | a C1 control character (U+0080 to U+009F) in any text field, usually a wrong character encoding | 0.9.0-beta.3 |
| LX-ID-04 | info | a bidirectional control or invisible character in a name or free text, where it can be legitimate | 0.9.0-beta.3 |
| LX-ID-05 | warning | another character outside ASCII in an ASCII identifier, e.g. a Cyrillic letter that looks like a Latin one | 0.9.0-beta.3 |
| LX-ID-06 | warning | a GLN (scheme 0088; a global identifier without scheme counts as one) of a party, location or electronic address that is not 13 digits or has a wrong GS1 check digit (not for Peppol BIS where the rule check of the same run reported PEPPOL-COMMON-R040, which checks both since 3.1.0) | 0.9.0-beta.3 |
| LX-ID-07 | warning | a GTIN (BT-157 with scheme 0160, or the GTIN field of a line without BT-157) that is not 8, 12, 13 or 14 digits or has a wrong GS1 check digit | 0.9.0-beta.3 |
| LX-ID-08 | warning | a GTIN (scheme 0160) for a party, location or address, or a GLN (scheme 0088) for a trade item | 0.9.0-beta.3 |
| LX-ID-09 | warning (BT-10 outside XRechnung: info) | a Leitweg-ID (scheme 0204) that does not follow the format specification 2.0.2 (form, coarse address of 2, 3, 5, 8, 9 or 12 digits starting with 01 to 16 or 99, check digits MOD 97-10), also as item identifier, or a buyer reference (BT-10) that looks like a Leitweg-ID (a coarse address of 8 or more digits, or 99... with a fine address) but has wrong check digits | 0.9.0-beta.3 |
| LX-ID-10 | info | the buyer reference (BT-10) and the electronic address of the buyer (BT-49, scheme 0204) are different valid Leitweg-IDs; the Peppol ID need not be the Leitweg-ID (`expected`: BT-49, `found`: BT-10) | 0.9.0-beta.3 |

## LX-PL: plausibility of dates and payment (advisory)

Hints of the advisory checks (family `eaf_Plausibility`, on by default), in the part `advisory`
like LX-ID. What the rule check of the same validation reported is not repeated (the rule in
brackets).

| Identifier | Severity | Finding | Since |
|---|---|---|---|
| LX-PL-01 | warning | the due date (BT-9) is before the invoice date (BT-2); not for a credit note (type code 81, 83, 261, 262, 296, 308, 381, 396, 420, 458, 502, 503, 532, also as other code), a negative total or an invoice paid in advance (BT-113 above 0 and BT-115 at most 0); `expected` the invoice date, `found` the due date | 0.9.0-beta.3 |
| LX-PL-02 | warning | the account (BT-84, BT-91) of a SEPA payment (58, 59), or one that starts like an IBAN, is no IBAN: not two capital letters, two check digits and 1 to 30 letters or digits, small letters, a country code that is no ISO 3166 country (XK allowed), or check digits other than MOD 97-10 gives (`expected` the right ones; the length per country is not checked, the complete table is the IBAN registry of SWIFT, which may not be copied for profit); not for an account BR-DE-19, BR-DE-20, DE-R-019 or DE-R-020 reported | 0.9.0-beta.3 |
| LX-PL-03 | warning | the payment service provider (BT-86) consists of letters and digits with at least one letter but is no BIC: not eight or eleven characters of the form of ISO 9362 (prefix of four letters or digits, country code, location, optional branch) in capital letters, or a country code that is no ISO 3166 country (XK allowed, XI not); national bank codes, clearing identifiers such as SE:BANKGIRO and Indian IFSC are left alone | 0.9.0-beta.3 |
| LX-PL-04 | info | the account holder (BT-85) of a credit transfer (30, 58) is not the seller (BT-27, BT-28; neither name contains the other, compared in capital letters with umlauts as AE, OE, UE and sharp s as SS; no hint when a name has characters outside Latin-1) and no payee (BG-10: name, identifier or legal registration) is named | 0.9.0-beta.3 |
| LX-PL-05 | warning | a SEPA direct debit (59) without mandate reference (BT-89), creditor identifier (BT-90; in UBL also as payee identifier or seller global identifier with scheme SEPA) or debited account (BT-91); also with the payment means code as other text; not after BR-DE-25-a or DE-R-025-1 (mandate, account; for CII also the creditor), BR-DE-30, BR-DE-31, DE-R-030, DE-R-031, PEPPOL-EN16931-R061 | 0.9.0-beta.3 |

## LX-DE: German tax law (advisory)

Hints of the advisory checks (family `eaf_German`, legal, only on request: not in
`LandrixEInvoiceAdvisoryTechnical`), in the part `advisory`. They advise; whether a document is an
invoice in the sense of the VAT act is not said.

| Identifier | Severity | Finding | Since |
|---|---|---|---|
| LX-DE-01 | warning | seller and buyer are in Germany (BT-40, BT-55) and the profile (BT-24) is MINIMUM or BASIC WL, which is no permitted e-invoice format according to the BMF (letter of 15 October 2025); also for plain XML; not for a hybrid PDF where BR-HYBRID-DE-01 or BR-HYBRID-DE-02 reported it | 0.9.0-beta.3 |
