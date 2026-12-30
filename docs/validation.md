# Validating and showing invoices

[Deutsch](de/validation.md)

The library checks an invoice in two ways, without Java:

| | What | Unit | Status |
|---|---|---|---|
| Rule check | the business rules on the model, before writing | `TLandrixEInvoice.Check` ([Checking](checking.md)) | stable |
| Document validation | an XML or PDF document as it is, against the official KoSIT configurations (XML schema, Schematron) plus the PDF embedding | `TLandrixEInvoiceDocumentValidator` | preview |

Document validation gives the same verdict as the KoSIT validator (Java), checked against its
reports in the repository's tests. It needs the configuration files and rule files described
below; they are not part of the library. For an invoice in an SBDH envelope the verdict is that of the invoice in it, not
of the file.

One known exception: the Peppol rule files (`CEN-EN16931-UBL.sch` with the EN 16931 rules 1.3.17 and
`PEPPOL-EN16931-UBL.sch`) are those of Peppol BIS Billing 3.1.0 (OpenPEPPOL, December 2026,
mandatory from 2027-02-22), while KoSIT's Peppol BIS configuration is still 3.0.21. Where the rules
of 3.1.0 differ from 3.0.21 (new and stricter rules, other code lists), the verdict follows 3.1.0, not
the KoSIT validator with its configuration. With the 3.1.0 rules in its configuration instead, the KoSIT
validator gives the same verdicts and reports (checked in the repository's tests). This lasts until KoSIT
publishes a newer configuration.

> **Preview.** Document validation, the reports and the invoice rendering live in units marked
> `API: internal` (`LandrixEInvoiceValidator`, `LandrixEInvoiceValidation`,
> `LandrixEInvoiceValidationReport`, `LandrixEInvoiceValidationHtml`, `LandrixEInvoiceReportHtml`,
> `LandrixEInvoiceRenderHtml`, `LandrixEInvoiceRenderMarkdown`, `LandrixEInvoiceKositReportInput`,
> `LandrixEInvoiceKositReport`, `LandrixEInvoiceKositVisualization`, `LandrixEInvoiceKsef`, `LandrixEInvoiceAdvisory`). They work and are tested, but they
> stay a preview after 1.0: names and signatures may change in a minor release, and the changelog lists every such
> change. The XML report format has its own version (see [The result](#the-result)). [examples/ValidateInvoice](../examples/ValidateInvoice/ValidateInvoice.dpr) validates a document,
> writes the reports and shows the invoice; [examples/Workbench](../examples/Workbench/WorkbenchMain.pas) uses most of them.

## Getting the KoSIT files

```powershell
./addons/kosit/install-kosit.ps1                          # XRechnung, Peppol BIS, ZUGFeRD, EN 16931, visualization
./addons/kosit/install-kosit.ps1 -Modules xrechnung       # only what you need
./addons/kosit/install-kosit.ps1 -Target C:\MyApp\kosit   # straight into your application
```

The script (Windows PowerShell 5.1 or PowerShell 7 on Windows, Linux, macOS) downloads every file
from its publisher, verifies its SHA-256 (pinned in
[addons/kosit/kosit.json](../addons/kosit/kosit.json)) and writes one folder:

| Folder | Content | Module |
|---|---|---|
| `validator-configuration-xrechnung/` | KoSIT configuration XRechnung 3.0.2, release 2026-08-31 | `xrechnung` |
| `validator-configuration-bis/` | KoSIT configuration Peppol BIS Billing 3.0.21 | `bis` |
| `validator-configuration-zugferd/` | ZUGFeRD 2.6 / Factur-X 1.10 configuration, 2027-01-04, with its Schematron sources | `zugferd` |
| `validator-configuration-en16931/` | configuration for plain EN 16931 in UBL (CEN 1.3.17, LandrixSoftware, 2026-12-28), with its Schematron source | `en16931` |
| `rules/en16931-ubl.xml`, `en16931-cii.xml`, `xrechnung-ubl.xml`, `xrechnung-cii.xml` | the EN 16931 and XRechnung Schematron, compiled by LandrixXML (copied from the submodule or downloaded from the LandrixXML release) | `xrechnung` |
| `rules/CEN-EN16931-UBL.sch`, `PEPPOL-EN16931-UBL.sch` | the Schematron of Peppol BIS Billing 3.1.0 (OpenPEPPOL, December 2026; EN 16931 rules 1.3.17 and the Peppol rules), compiled by the library when it loads them | `bis` |
| `rules/NOTICE.md` | sources and licences of the four LandrixXML rule files (the notice of the LandrixXML folder they come from; its other sections do not apply here) | `xrechnung` |
| `xrechnung-visualization/` | the KoSIT XRechnung visualization, release 2026-12-03; its `xsl/` folder is used ([Showing the invoice](#showing-the-invoice)) | `visualization` |

Why rule files: the KoSIT configurations contain the Schematron as XSLT, which the validation does
not run (the XSLT engine serves the KoSIT report, the KoSIT visualization and the page of a KSeF invoice only). Each XSLT step of a configuration is mapped to a rule file with the same rules (see
below); the ZUGFeRD and EN 16931 configurations ship the Schematron sources themselves, which the
library compiles when it loads them.

Without PowerShell: download the five archives and the two Peppol files from the URLs in
`kosit.json`, unpack each archive into its folder and copy the four rule files and `NOTICE.md`
from `external/landrix-xml/tests/data/schematron/` (rule files under `rules/`) into `rules/`.

## Validating

```pascal
uses
  SysUtils, LandrixEInvoiceDiagnostics, LandrixEInvoiceValidator, LandrixEInvoiceValidation;

{ the XRechnung and Peppol BIS configurations: XSLT step -> rule file }
procedure MapRules(V: TLandrixEInvoiceValidator; const ARules: string);
begin
  V.RuleFiles.Values['EN16931-UBL-validation.xsl'] := ARules + 'en16931-ubl.xml';
  V.RuleFiles.Values['EN16931-CII-validation.xsl'] := ARules + 'en16931-cii.xml';
  V.RuleFiles.Values['XRechnung-UBL-validation.xsl'] := ARules + 'xrechnung-ubl.xml';
  V.RuleFiles.Values['XRechnung-CII-validation.xsl'] := ARules + 'xrechnung-cii.xml';
  V.RuleFiles.Values['CEN-EN16931-UBL.xslt'] := ARules + 'CEN-EN16931-UBL.sch';
  V.RuleFiles.Values['PEPPOL-EN16931-UBL.xslt'] := ARules + 'PEPPOL-EN16931-UBL.sch';
end;

{ the ZUGFeRD configuration: Schema/Factur-X-1.10_<profile>.xslt -> the .sch of that profile }
procedure MapZUGFeRD(V: TLandrixEInvoiceValidator; const AConfig: string);
const
  Profiles: array[0..4, 0..1] of string = (
    ('MINIMUM', '0_Factur-X_1.10.0_MINIMUM/FACTUR-X_MINIMUM.sch'),
    ('BASICWL', '1_Factur-X_1.10.0_BASICWL/FACTUR-X_BASIC-WL.sch'),
    ('BASIC', '2_Factur-X_1.10.0_BASIC/FACTUR-X_BASIC.sch'),
    ('EN16931', '3_Factur-X_1.10.0_EN16931/FACTUR-X_EN16931.sch'),
    ('EXTENDED', '4_Factur-X_1.10.0_EXTENDED/FACTUR-X_EXTENDED.sch'));
var
  I: Integer;
begin
  for I := 0 to 4 do
    V.RuleFiles.Values['Factur-X-1.10_' + Profiles[I, 0] + '.xslt'] :=
      AConfig + 'Schema/factur-x-1.10/' + Profiles[I, 1];
end;

var
  Kosit: string;
  XRechnung, Peppol, ZUGFeRD, EN16931: TLandrixEInvoiceValidator;
  Validator: TLandrixEInvoiceDocumentValidator;
  Res: TLandrixEInvoiceDocumentValidation;
  I: Integer;
begin
  Kosit := 'C:/MyApp/kosit/';                  { the folder install-kosit.ps1 wrote }
  XRechnung := TLandrixEInvoiceValidator.Create;
  Peppol := TLandrixEInvoiceValidator.Create;
  ZUGFeRD := TLandrixEInvoiceValidator.Create;
  EN16931 := TLandrixEInvoiceValidator.Create;
  Validator := TLandrixEInvoiceDocumentValidator.Create;
  Res := TLandrixEInvoiceDocumentValidation.Create;
  try
    XRechnung.LoadConfiguration(Kosit + 'validator-configuration-xrechnung/scenarios.xml');
    MapRules(XRechnung, Kosit + 'rules/');
    Peppol.LoadConfiguration(Kosit + 'validator-configuration-bis/scenarios.xml');
    MapRules(Peppol, Kosit + 'rules/');
    ZUGFeRD.LoadConfiguration(Kosit + 'validator-configuration-zugferd/scenarios.xml');
    MapZUGFeRD(ZUGFeRD, Kosit + 'validator-configuration-zugferd/');
    EN16931.LoadConfiguration(Kosit + 'validator-configuration-en16931/scenarios.xml');
    EN16931.RuleFiles.Values['EN16931-UBL-validation.xslt'] := Kosit +
      'validator-configuration-en16931/resources/en16931/1.3.17/schematron/EN16931-UBL-validation-preprocessed.sch';

    { the configuration whose scenarios match the document runs }
    Validator.Options.AddConfiguration(XRechnung, eck_XRechnung);
    Validator.Options.AddConfiguration(Peppol, eck_PeppolBIS);
    Validator.Options.AddConfiguration(ZUGFeRD, eck_ZUGFeRD);
    Validator.Options.AddConfiguration(EN16931, eck_EN16931);

    case Validator.ValidateFile('invoice.xml', Res) of    { XML or ZUGFeRD / Factur-X PDF }
      ev_Accepted: WriteLn('accepted (', string(Res.ScenarioName), ')');
      ev_Rejected: WriteLn('rejected');                   { also: no registered configuration matches }
      ev_Incomplete: WriteLn('no verdict (no configuration, or the embedding or XMP check is incomplete)');
    end;
    for I := 0 to Res.FindingCount - 1 do
      if not Res[I].Predicted then
        WriteLn(string(Res[I].RuleID), ': ', string(Res[I].Text));
  finally
    Res.Free;
    Validator.Free;
    EN16931.Free;
    ZUGFeRD.Free;
    Peppol.Free;
    XRechnung.Free;
  end;
end.
```

- `LoadConfiguration` reads `scenarios.xml` and resolves the XML schemas against its folder.
  `RuleFiles` maps the file name of an XSLT step (without folder) to a rule file; a value ending
  in `.sch` is compiled from ISO Schematron when it is loaded (the Factur-X `.sch` files need
  their `*_codedb.xml` next to them, as the configuration ships them). Fill `RuleFiles` before
  the first validation.
- Schemas and rules are loaded on first use and kept: the first document of a configuration
  takes a few seconds, the next ones milliseconds. Keep the validators for the lifetime of your
  application.
- Threads: the validators are not thread-safe. Because schemas and rules are loaded on first use,
  two threads that validate with the same `TLandrixEInvoiceValidator` (directly or through a
  document validator it is registered with) may load and store the same file at the same time.
  Give each thread its own validators and its own `TLandrixEInvoiceDocumentValidator`, or let
  one thread at a time validate (for example behind a lock). Each document in progress needs its
  own result object and its own stream; a result is cleared when the next validation into it
  starts. Parallel validation has not been tested yet.
- A step keeps at most 10,000 XML Schema errors and 10,000 Schematron findings (the latter can be changed:
  `TLandrixEInvoiceValidator.MaxSchematronResults`, 0 = no limit), so that a crafted document cannot make the list
  of findings grow without bound; the text kept is bounded too: messages and their paths or locations together at
  most 64 KB times the limit, the first finding always kept (with `KeepSvrl` the SVRL still grows with the
  document). Beyond the limit the result gets an error message saying so; a cut Schematron step has not checked the
  rest of its rules, so the document is never accepted, and the KoSIT report refuses such a result. The KoSIT
  validator lists everything; real invoices stay far below these numbers.
- An invoice in a `StandardBusinessDocument` (SBDH, the envelope of the Peppol network) is taken out and validated like
  the invoice alone; the header is not checked. The lines of the findings count in `InvoiceXml`, the invoice without
  the envelope. This is done by `TLandrixEInvoiceDocumentValidator`; a `TLandrixEInvoiceValidator` used on its own
  judges the file as it is.
- A missing rule file or a schema that does not load raises `ELandrixEInvoiceError`: a problem of
  the setup, not of the document. A configuration this library cannot run (another
  `acceptMatch`, a scenario without a match expression or with several XML schema resources) is
  refused by `LoadConfiguration`.
- The validators belong to you: free them after the document validator, never while they are
  registered.
- Choice: a configuration is a candidate when exactly one of its scenarios matches the document
  (with two or more it is skipped); among several candidates ZUGFeRD wins over Peppol BIS, Peppol
  BIS over EN 16931, EN 16931 over XRechnung (a Factur-X EN 16931 CII document matches both ZUGFeRD and
  XRechnung; plain EN 16931 in UBL, `est_EN16931`, matches the EN 16931 configuration with the CEN rules 1.3.17
  and the EN 16931 scenarios of the XRechnung configuration with 1.3.16). Without an EN 16931 configuration the
  XRechnung configuration checks it, with a warning that no EN 16931 configuration is registered. A
  document no registered configuration takes is rejected, as the KoSIT validator rejects a document
  without scenario (`Res.ConfigurationChoice = ecc_NoMatch`). `Options.Configuration := XRechnung`
  forces one configuration. `Res.ConfigurationChoice` and `Res.CandidateCount` tell how it was
  chosen.
- The sample writes paths with `/`, which Windows accepts too; on Linux and macOS the names are
  case-sensitive, as the script writes them.
- Register only the configurations you installed: `LoadConfiguration` raises for a missing
  `scenarios.xml`.
- `ValidateStream` takes the bytes from a stream, for example an invoice from a database.

## The result

| `Res.Verdict` | Meaning |
|---|---|
| `ev_Accepted` | the KoSIT run accepts the document (for a PDF also the embedding and the XMP metadata) |
| `ev_Rejected` | the KoSIT run rejects it (also XML that is not well-formed), or no registered configuration takes it, or a PDF fails the embedding or metadata check |
| `ev_Incomplete` | no configuration is registered (for a PDF: also when the embedding or metadata check, levels 2 and 3, could not be completed): there is no verdict, even if the rule check finds nothing |

- `Res.Status[Part]` per part: `evp_Read` (reading through the facade), `evp_KoSIT`,
  `evp_ModelCheck` (the library's own rules), `evp_PdfEmbedding` and `evp_PdfMetadata` (PDF
  levels 2 and 3), `evp_PdfA` (PDF/A-3b, level 1: so far the rules of clauses 6.1 (file structure), 6.2
  (graphics in part: not yet fonts, JPEG 2000 images, overprint, Separation consistency, the
  blending colour space of transparency groups and implicit resources), 6.3 to 6.5 (annotations, forms,
  actions), 6.6 (XMP metadata: packets, properties, extension schemas, PDF/A
  identification) and 6.8 to 6.11 (embedded
  files, optional content, presentations, requirements);
  `evr_Failed` on a violation, otherwise `evr_Incomplete`, as not every PDF/A rule is implemented;
  it does not count for the verdict), `evp_Advisory` (the library's own hints, see below).
- Advisory checks (`Options.Advisory`, a set of families; default `LandrixEInvoiceAdvisoryTechnical`,
  `[]` turns them off): hints on the invoice as read that no standard demands, rules LX-... (so far
  LX-ID-01 to LX-ID-10: invisible and deceptive characters, and identifiers by their scheme such as GLN,
  GTIN and Leitweg-ID; LX-PL-01 to LX-PL-05: dates and payment; on request with `eaf_German`, LX-DE-01:
  MINIMUM or BASIC WL between German parties; see [Rules of this library](rules.md)).
  What the rule check of the same validation reported is not repeated.
  They are infos or warnings, never errors, never count for the verdict and are counted apart
  (`advisory` in the XML report). `evp_Advisory` is `evr_Passed` when they ran, `evr_Incomplete`
  when they stopped (with a warning), never `evr_Failed`. Legal and context-dependent families
  (German tax law, recipients) will only run on request.
- `Res.Findings[I]`: `RuleID`, `Severity`, `Text`, `Location`, `Line`, `Column`, `Part`, and for
  the rule check `Terms`, `Expected`, `Found` and `Calculation` (see [Checking](checking.md);
  `Location` is then the model path, often empty). Findings of
  the library's own rule check (`evp_ModelCheck`) are marked `Predicted`: they predict what KoSIT
  reports and never change the verdict. `WithoutSchematron` additionally marks the rules that a
  specification states but no schematron checks (BR-FX-02, BR-FX-07, BR-FX-DE-04 to
  BR-FX-DE-06 of Factur-X 1.10): KoSIT never reports them. Hints (`evp_Advisory`) are not predictions; they carry the
  model path in `Location`, `Terms` and the masked value in `Found`. PDF findings have the identifiers BR-HYBRID-... (ZUGFeRD), LX-PDF-...
  (own checks, see [Rules of this library](rules.md)) and PDFA-<clause>-<test> (PDF/A, numbered as in veraPDF, e.g. PDFA-6.1.7.1-1).
- Peppol BIS: the configuration has no `acceptMatch`, so every failed assert rejects, a warning
  too. This is how the KoSIT validator decides; its HTML report shows the assessment of its
  stylesheet instead, which rejects on errors only (the repository's `tools/validate.ps1` uses
  that assessment).

### VAT relevance

Each rule finding carries `VatRelevance` and, for `evat_Potential`, the sections of the UStG it can
concern in `VatReferences` (e.g. `14(4) Nr. 7; 14(4) Nr. 8`). It is a reading aid for German VAT
law and **no tax advice**. The BMF letter of 15 October 2025 (Rn. 6a, 35a) tells format errors from
business rule errors and counts a business rule error only when it concerns a mandatory VAT detail;
KoSIT and FeRD map those details to the business terms of EN 16931. The mapping of every rule is
documented in [VAT relevance of rule findings](vat-relevance.md).

| `VatRelevance` | Meaning |
|---|---|
| `evat_Format` | the invoice XML is not well-formed or not schema-valid (KoSIT steps; not a file that cannot be read, is too large or exceeds a parser limit), or the PDF holds no invoice that can be extracted (BR-HYBRID-16: no embedded file, none is an invoice, the stream cannot be decoded or is empty), or a rule whose condition means that the document is no permitted e-invoice (profile MINIMUM or BASIC WL between German parties: LX-DE-01, BR-HYBRID-DE-01/-02; BMF letter of 15 October 2025) |
| `evat_Potential` | the rule can concern a mandatory VAT detail (sections 14(4), 14(5), 14a, 22c UStG) |
| `evat_Unrelated` | no mandatory VAT detail found among the business terms the rule checks |
| `evat_Unknown` | not classified; this does not mean harmless |
| `evat_None` | no rule finding (reading, a finding of the validation itself, a KoSIT message with the code `generic-error` that is no format error: a file that cannot be read, a parser limit, the note that the list was cut) |

`Res.VatCount(Relevance, Severity)` counts them; a prediction of a rule that KoSIT reported is not
counted again. All severities are counted, the verdict does not change, and there is no statement
about the invoice as a whole: whether it is correct, entitles to input tax deduction or must be
accepted is not decided here. A wrong rate or amount that breaks no rule is not found. Without a
KoSIT configuration an XML document gets no class for a technical format error (reading does not tell a syntax error from
other causes); the same holds for a PDF whose embedded invoice XML is not well-formed (its BR-HYBRID-16
finding stays `evat_Unknown`, the KoSIT step marks the format error). The XML report has the attributes `vatRelevance` and `vatReferences` per finding and
the counters on `findings` (see below); the HTML report shows a column and the note on the limits.

### Finding groups

Each rule finding also carries `Group`: the subject the rule checks, a reading aid for the recipient
(which part of the invoice needs attention). It never changes the verdict or the severity. The group
of every rule is documented in [Finding groups](finding-groups.md).

| `Group` | Subject |
|---|---|
| `efg_Tax` | VAT identifiers, VAT categories, rates, exemption reasons, the VAT breakdown and other taxes |
| `efg_Amounts` | prices, quantities, allowances, charges, totals and how they add up |
| `efg_Payment` | means of payment, accounts, mandates, payment terms, due date |
| `efg_Parties` | seller, buyer, payee, tax representative, delivery party |
| `efg_References` | invoice number, dates, type code, notes, references to other documents, delivery and invoicing period, attachments |
| `efg_Lines` | invoice lines and items |
| `efg_Form` | how the invoice is written: specification identifier, data types, code and syntax conventions, elements the format does not use; also an XML that is not well-formed or not schema-valid (KoSIT steps) |
| `efg_File` | the file: PDF, PDF/A, XMP, the embedded invoice |
| `efg_Unknown` | a rule without a decision |
| `efg_None` | no rule finding (the same findings as `evat_None`) |

`efg_Tax` is a subject and independent of `VatRelevance`: BR-CO-10 (sum of the line net amounts) is
in `efg_Amounts` and can concern a mandatory VAT detail. The list is open: use `case` with `else`.
`Res.GroupCount(Group, Severity)` counts like `VatCount`. The XML report has `group` per finding and
`groupMapping` on `findings`; the HTML report shows a column and a table of the findings per group with
one sentence on each group.

Reports:

```pascal
uses LandrixEInvoiceReportHtml, LandrixEInvoiceValidationReport, LandrixEInvoiceValidationHtml;

with TLandrixEInvoiceValidationReportWriter.Create do      { XML, own versioned format }
try
  DocumentName := 'invoice.xml';
  SaveToFile(Res, 'report.xml');
finally
  Free;
end;
with TLandrixEInvoiceValidationHtmlWriter.Create do        { one HTML file, no scripts }
try
  Language := eln_German;
  DocumentName := 'invoice.xml';
  ShowInvoice := True;                                     { optional: the invoice after the findings }
  SaveToFile(Res, 'report.html');                          { or SaveToFile(Res, Doc, ...) with a read document }
finally
  Free;
end;
```

With `ShowInvoice` (default off; off, the page is the same as before) the HTML page shows the invoice after
the findings, as [Showing the invoice](#showing-the-invoice) does, in the language of the page and, with
`ShowBusinessTerms`, with the business terms. The page reads the invoice from `InvoiceXml` itself (for a PDF the
embedded invoice); a caller that has already read the document passes it to the overload of `WriteToStream` or
`SaveToFile` instead. Of the reading messages it shows only what reading did not take over; the origin of the
document is in the page already. Without an invoice, or when it cannot be read, the section says so.

The XML report follows `schemas/landrix-einvoice-validation-report-2.xsd` (format version 2.3,
namespace `urn:landrix:einvoice:validation-report:2`). Below the root element is one `document`
with the verdict, the parts, the PDF facts and the findings (the schema allows several for a later
report on several documents). A finding has its path in `location` (XPath, element path, model path
of the rule check or place in the PDF) and the details of the rule check in the attributes `terms`,
`expected`, `found` and `calculation`; `predicted` marks a finding of the rule check and
`withoutSchematron` (new in 2.1) one whose rule no schematron checks. New in 2.2: `vatRelevance`
(`format`, `potential`, `unrelated`, `unknown`; absent for a finding that is no rule finding) and
`vatReferences` per finding, and on `findings` the mapping version `vatMapping` and per class the
errors, warnings and infos (`vatFormat="1 0 0"`, `vatPotential`, `vatUnrelated`, `vatUnknown`).
New in 2.3: `group` per finding (`tax`, `amounts`, `payment`, `parties`, `references`, `lines`, `form`,
`file`, `unknown`; absent for a finding that is no rule finding) and `groupMapping` on `findings`.
Verdict, status, severity and part are closed lists: a new
value is a new major version. Standard, profile, hybrid kind, the configuration choice and kind and
the VAT relevance and the group are open: treat a value you do not know as "other". `document/@sha256` is the SHA-256 of the bytes
that were validated (the whole file, or the stream from its position), `pdf/@invoiceSha256` that of
the embedded invoice as decoded from the PDF (the same values: `DocumentSha256` and `InvoiceSha256`
of the result). Version 1 (`schemas/landrix-einvoice-validation-report-1.xsd`) is no longer written.

The KoSIT report: the report the KoSIT validator writes, made the same way. The report input
(`LandrixEInvoiceKositReportInput`: engine, time, document hash, the chosen scenario, the steps,
the SVRL of every Schematron step) is transformed with the report stylesheet of the configuration
(`xrechnung-report.xsl` and the like), which also embeds an HTML page in it. The XSLT engine is the
one of LandrixXML; a program links it only when it uses `LandrixEInvoiceKositReport`,
`LandrixEInvoiceKositVisualization` or `LandrixEInvoiceKsef`. The configurations must keep the SVRL:

```pascal
uses LandrixEInvoiceKositReport;

XRechnung.KeepSvrl := True;          { before validating; also for the others }
...
Reporter := TLandrixEInvoiceKositReporter.Create;   { keeps the compiled stylesheets }
try
  Report := Reporter.CreateReport(Res);              { the KoSIT run of Res }
  try
    Report.SaveXmlToFile('kosit-report.xml');        { rep:report }
    if Report.HasHtml then
      Report.SaveHtmlToFile('kosit-report.html');    { the page in it }
  finally
    Report.Free;
  end;
finally
  Reporter.Free;
end;
```

- The report and its page are those of the KoSIT validator, checked against it byte for byte in
  the repository's tests, except what differs by nature: the engine name, the time, the document
  reference, the wording of well-formedness and XML schema messages (the KoSIT validator shows
  Xerces' texts in the language of the system) and the form of Schematron locations of the
  Peppol BIS and ZUGFeRD configurations (`/Q{namespace}name[1]`, as the XRechnung configuration
  writes them). Until KoSIT updates its Peppol BIS configuration, the text of a failed
  PEPPOL-EN16931-P0112 differs as well (see the Peppol exception at the top).
- `Report.Accepted` is the assessment of the report stylesheet. For Peppol BIS it can recommend to
  accept a document with only warnings, which the validator rejects (see above). For a scenario
  with `acceptMatch` the verdict of `Validate` follows the assessment of KoSIT's default report
  stylesheet (`customLevel`, then errors); with a report stylesheet of your own, `Report.Accepted`
  is the one that counts there.
- `TLandrixEInvoiceValidator.Validate` gives the lower-level result; `CreateReport(Result,
  DocumentStream)` takes it with the document.

## Showing the invoice

`TLandrixEInvoiceRenderHtmlWriter` writes an invoice as one HTML page, `TLandrixEInvoiceRenderMarkdownWriter`
as CommonMark text (for logs, tickets, mails). Both show every field of the model, empty groups
left out, in English or German, optionally with the business terms (BT-...). They take the
`TLandrixInvoice` or the read `TLandrixEInvoiceDocument` (then with the reading messages).
A value EN 16931 requires that the invoice lacks (invoice number, seller name, at least one line or
VAT breakdown, the VAT category of a document level allowance or charge, ...) is shown as "not
given" (HTML class `missing`), so an incomplete invoice does not look complete; a read Factur-X
document is held to its profile (MINIMUM and BASIC WL need no lines). Amounts are not marked: the
model does not tell 0 from missing. This is no check: the validation names the rules.

```pascal
uses LandrixEInvoiceReportHtml, LandrixEInvoiceRenderHtml, LandrixEInvoiceRenderMarkdown;

Html := TLandrixEInvoiceRenderHtmlWriter.Create;
try
  Html.Language := eln_German;
  Html.ShowBusinessTerms := True;
  Html.SaveToFile(Doc, 'invoice.html');      { or Html.WriteToString(Invoice) }
finally
  Html.Free;
end;
```

The KoSIT XRechnung visualization is available too, run with the XSLT engine of LandrixXML
(module `visualization` of the installer): a UBL invoice, UBL credit note or CII invoice becomes
the XR form and an HTML page, the same as with Saxon, byte for byte.

```pascal
uses LandrixEInvoiceReportHtml, LandrixEInvoiceKositVisualization;

Viz := TLandrixEInvoiceKositVisualizer.Create;
try
  Viz.Folder := 'kosit/xrechnung-visualization/xsl';
  Viz.Language := eln_English;                        { default German }
  Viz.WriteHtml(InvoiceStream, PageStream);           { or WriteXr, WriteHtmlFromXr }
finally
  Viz.Free;
end;
```

It shows the XML as it is (also what the model does not hold); the rendering above shows the
model with every field and works without files. A PDF of the invoice is not produced (the
visualization makes it with Apache FOP).

The visualization page is active content: it carries JavaScript (opening an attachment) and links
whose targets come from the invoice. The stylesheet of the pinned release (2026-12-03) links the
external document (BT-124) only for `http` and `https` and passes only a generated identifier to
the script; MIME code and file name of an attachment are plain attributes. The visualizer also
filters its output as a second line of defence: a link with a scheme other than `http`, `https`,
`mailto` or `ftp` becomes `#`, and an attachment link whose script call is not exactly
`downloadData('...')` with a plain argument does nothing (with the stylesheet of an older release,
which passes reference, MIME code and file name to the script, the attachment links therefore do
nothing: install the pinned release). A regular invoice keeps the page unchanged. Show the page in
a browser or web view anyway as content from outside: in a sandbox or with a Content Security
Policy, not in the origin of your own application. The rendering above writes no script at all.

## Polish KSeF invoices, FA(3)

Invoices from Poland come as FA(3), the structure of the national system KSeF (root element `Faktura`). It is a format
of its own, neither UBL nor CII, so `TLandrixEInvoice` and the document validation above do not take it.
`LandrixEInvoiceKsef` does two things with such a file, without Java: it validates it against the official XML
schema and shows it as an HTML page with the official stylesheet, both of the Polish Ministry of Finance. The page is in
Polish. `./addons/ksef/install-ksef.ps1` downloads the files (pinned by SHA-256) to `addons/ksef/fa3/`, or with
`-Target` elsewhere; the library opens no network connection.

```pascal
uses LandrixEInvoiceDiagnostics, LandrixEInvoiceKsef;

Viewer := TLandrixEInvoiceKsefViewer.Create;
try
  Viewer.Folder := 'ksef/fa3';
  if TLandrixEInvoiceKsefViewer.IsKsefInvoice(InvoiceStream) then
  begin
    if not Viewer.Validate(InvoiceStream, Diagnostics) then
      WriteLn(string(Diagnostics.ToText));
    InvoiceStream.Position := 0;                      { Validate read to the end }
    Viewer.WriteHtml(InvoiceStream, PageStream);
  end;
finally
  Viewer.Free;
end;
```

- The diagnostics carry the code of the schema error (`cvc-...`) in `RuleID`, with path, line and column. A valid
  file is not necessarily an accepted invoice: the schema checks how amounts are written, not whether they add up, and whether KSeF accepted the invoice
  is not in the file.
- `WriteHtml` does not validate: an invalid invoice is shown too, as far as the stylesheet can. A text with a control
  character HTML does not allow (U+0080 to U+009F) raises `ELandrixEInvoiceError`.
- The older structure FA(2) is not supported (`IsKsefInvoice` returns False).
- The pinned stylesheet writes no script and at most one fixed link (to the KSeF site of the ministry); show the page as content
  from outside all the same.

`tools/ksef/ksef-oracle.py` compares verdict and error lines with xmllint and the page with Saxon, byte for byte.
[examples/ShowKsefInvoice](../examples/ShowKsefInvoice/ShowKsefInvoice.dpr) is a complete program. Reading FA(3) into
the invoice model and writing it do not exist; if you need them, see
[Further formats on request](../README.md#further-formats-on-request).

## What to ship

| Feature | Needs at run time |
|---|---|
| Reading, writing, rule check, calculation, PDF extraction, PDF check, reports, rendering | nothing: everything is compiled into the program (code lists and rule tables are Pascal units); no DLL, no MSXML, no Java, no data files |
| Document validation with KoSIT, the KoSIT report | the folder of `install-kosit.ps1` (only the modules you use; the `.installed` markers may be left out), at a path your program passes to `LoadConfiguration` |
| KoSIT visualization | `xrechnung-visualization/` of that folder (module `visualization`; the program uses `xsl/`) |
| Polish KSeF invoices | the folder `fa3/` of `addons/ksef/install-ksef.ps1` |

On Unix, programs add `cwstring` to their uses clause as usual; the library itself does not need
it.

Licences to ship with an application:

- this library under the GPL-3.0-or-later or the Landrix Software Commercial License (see
  [README](../README.md#license)), with [THIRD-PARTY-NOTICES.md](../THIRD-PARTY-NOTICES.md), the texts in
  [LICENSES/](../LICENSES/) and the notices of LandrixXML
  (`external/landrix-xml/THIRD-PARTY-NOTICES.md`);
- when you ship the KoSIT folder, the terms of its contents, which the commercial licence does
  not cover: the KoSIT configurations and the XRechnung Schematron (Apache-2.0, KoSIT), the EN 16931
  validation artefacts and the rule files compiled from them (EUPL-1.2, CEN/TC 434; see
  `rules/NOTICE.md`), the KoSIT XRechnung visualization (Apache-2.0, KoSIT), the ZUGFeRD configuration (Apache-2.0; its schemas and Schematron under the
  terms of FeRD and FNFE-MPE), the EN 16931 configuration (Apache-2.0; the CEN artefacts in it EUPL-1.2), the Peppol Schematron (OpenPEPPOL; the file carries only a CEN
  reproduction notice and no licence grant: check OpenPEPPOL's terms before you redistribute it), the UBL schemas (OASIS) and the
  CII schemas (UN/CEFACT);
- the KSeF schema and stylesheet (Polish Ministry of Finance): the files name no licence; check the publisher's terms before you
  redistribute them, or let `install-ksef.ps1` download them at the installation.
