# Reading

[Deutsch](de/reading.md)

```pascal
Doc := TLandrixEInvoice.LoadFromFile('invoice.xml');   // XML or PDF
try
  WriteLn(string(Doc.Invoice.InvoiceNumber));
finally
  Doc.Free;
end;
```

| Method | Input |
|---|---|
| `LoadFromFile(AFileName)` | A file: XML, or a PDF with an embedded invoice (detected by content). |
| `LoadFromStream(AStream)` | Same, from the current position of the stream to its end. |
| `LoadFromUtf8(ABytes)` | XML as UTF-8 bytes. Never a PDF. |
| `LoadFromText(AText)` | XML as decoded UTF-16 text. Never a PDF. |

All take an optional `AOptions: TLandrixEInvoiceOptions = []`. For reading:

| Option | Effect |
|---|---|
| `eio_InvoiceOnly` | Keep only `Invoice`; the syntax model is freed after mapping. |
| `eio_CheckOnRead` | Run the rule check of the detected specification and add its findings to `Diagnostics` (nothing when BT-24 is unknown). |
| `eio_NoPdf` | Treat the input as XML; never look for a PDF. |

## The document

`TLandrixEInvoiceDocument` owns everything it returns; free the document, not its parts.

| Property | Content |
|---|---|
| `Invoice` | The invoice as `TLandrixInvoice`. `DetachInvoice` hands it over to you. |
| `CII`, `UBLInvoice`, `UBLCreditNote` | The syntax model it was read from (one of them; `nil` with `eio_InvoiceOnly`). It keeps content the semantic model does not hold. |
| `Diagnostics` | What reading found: unknown elements, content the model does not hold, unknown codes. |
| `Info` | Root element, syntax, BT-24 and BT-23 as read, the specification, PDF details. |

Invoice and syntax model are independent copies: changing one does not change the other.

## What the model does not hold

A few cases of the syntaxes have no place in `TLandrixInvoice`. Reading reports what is left out in
`Diagnostics` (kind `edk_NotMapped`); the syntax model keeps it.

| Case | What happens |
|---|---|
| Several payment terms (Factur-X EXTENDED) | The payment term fields hold one net term and up to three cash discount levels, which may come from different terms. A further net term is reported, unless it holds only a due date and a text and the invoice has no due date yet: then it gives the due date (and its text, if the fields have none). A fourth discount level is reported. |
| Card and account, or two accounts, in one payment means | The group the payment means code selects is read: the card for 48, 54 and 55, the debited account for 49 and 59, the payee account for the other codes. The others are reported. In CII a BIC (BT-86) next to a direct debit is kept; in UBL it is part of the reported payee account. |
| A second, different direct debit mandate (BT-89) | EN 16931 allows one per invoice; the first one is read, another one is reported. |
| A further seller or buyer identifier | One identifier and one global identifier each; further ones are reported. |

Two cases are normalised without a report; the value is kept, only the element changes:

- A CII `ram:ID` with `schemeID` of the payee or the ship-to location is read as identifier with scheme and written
  back as `ram:GlobalID`.
- The payee account (BT-84) is one field, `FinancialAccount`, for `ram:IBANID` and `ram:ProprietaryID`. CII writes
  `ram:IBANID` when the value has the form of an IBAN, else `ram:ProprietaryID`.

## Which specification

The specification is decided by BT-24 (`cbc:CustomizationID`,
`ram:GuidelineSpecifiedDocumentContextParameter/ram:ID`), never by the content.
`Info.SpecFound` is True when the library knows the identifier; `Info.Spec` is the entry
then. An unknown identifier (e.g. XRechnung 2.x) is read anyway, with a warning, and
`Info.SpecFound` is False. Plain EN 16931 (`urn:cen.eu:en16931:2017`) is recognised in UBL as plain
EN 16931 (`est_EN16931`) and in CII as Factur-X EN 16931, whose identifier it is. The ZUGFeRD identifiers `urn:zugferd.de:2p0:...`
that Factur-X accepts are recognised.

## Peppol envelope (SBDH)

An invoice wrapped in a `StandardBusinessDocument` (the envelope of the Peppol network) is read like the invoice
alone, UBL and CII. `Info.RootName` and the paths in `Diagnostics` are those of the invoice; line and column count in
the file. The header (sender, receiver, process) is skipped, not checked and not reported.

The document validation takes the invoice out of the envelope as well ([Validating](validation.md)).

## Errors

An exception is raised only when there is no document:

| Exception | Cause |
|---|---|
| `ELandrixEInvoiceFormatError` | Not well-formed XML (with `Line`, `Column`, `Offset`), no invoice root, ZUGFeRD 1.0. |
| `ELandrixEInvoicePdfError` | A PDF without an embedded invoice, or one that cannot be read. |

A missing file raises the usual file exception of the RTL.

## Encoding

`LoadFromFile` and `LoadFromStream` follow the encoding declaration of the XML (UTF-8,
UTF-16, ISO-8859-1 and others). `LoadFromUtf8` and `LoadFromText` do not consult it: the bytes
are UTF-8, the text is already decoded.

On Delphi 6 to 2007, an `AnsiString` holding UTF-8 bytes belongs in `LoadFromUtf8`. Passed to
`LoadFromText`, it is converted through the system code page and non-ASCII characters are
garbled without a message.

## PDF

ZUGFeRD and Factur-X PDFs carry the invoice as an embedded file. `LoadFromFile` and
`LoadFromStream` detect a PDF by its content and read the embedded invoice; `Info.Source` is
`eso_Pdf`, `Info.PdfAttachmentName` the name of the embedded file and `Info.Pdf` the facts of
the extraction. All embedded files (attachments of the invoice too) are available through
`TLandrixEInvoicePdfExtractor` in unit `LandrixEInvoicePdf`; a file whose stream cannot be decoded
or that exceeds a limit is left out and counted in `Info.Pdf.SkippedAttachments`;
`Info.Pdf.Warning` names the first one (a limit of the walk through the file specifications
gives a warning without a count).

A PDF is recognised by `%PDF-` at the very start of the data, as `TLandrixEInvoicePdfExtractor.IsPdfStream`
tells. A file with bytes before the header is read as XML and raises `ELandrixEInvoiceFormatError`; the
document validation ([Validating](validation.md)) recognises such a file as a PDF and reports LX-PDF-13 when at
most 1,024 bytes stand before the header and the data does not begin like XML (`<` after optional byte order mark
and white space). A
later minor release may let `LoadFromFile` and `LoadFromStream` read such files too; `IsPdfFile` and
`IsPdfStream` keep looking at the first bytes only.
