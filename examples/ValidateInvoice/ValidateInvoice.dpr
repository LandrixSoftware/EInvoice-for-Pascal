{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ Example: validate an invoice document (XML or ZUGFeRD / Factur-X PDF)
  against the official KoSIT configurations without Java, write the
  validation report as XML and HTML (with the invoice after the findings),
  and show the invoice as HTML and Markdown.

  Usage: ValidateInvoice [file] [kosit-folder]
    file          default: xrechnung-ubl.xml
    kosit-folder  the folder addons/kosit/install-kosit.ps1 wrote; default:
                  a folder kosit next to the program, else addons/kosit in
                  the current folder or one of its parents

  Writes validation-report.xml, validation-report.html, invoice.html and
  invoice.md into the current folder. Without the KoSIT folder only the
  library's own checks run: an XML document gets no verdict (incomplete), a
  PDF can still be rejected for its embedding or metadata.

  The validation, report and rendering units used here are a preview
  (API: internal, see docs/validation.md): names may still change before
  1.0.

  Exit code 0 when the document is not rejected (accepted, or no verdict),
  1 when it is rejected or cannot be read. }

program ValidateInvoice;

{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF}
{$IFDEF MSWINDOWS}
  {$APPTYPE CONSOLE}
{$ENDIF}

uses
  {$IFDEF UNIX}
  cwstring,
  {$ENDIF}
  SysUtils,
  LandrixEInvoiceTypes,
  LandrixEInvoiceDiagnostics,
  LandrixEInvoice,
  LandrixEInvoiceValidator,
  LandrixEInvoiceValidation,
  LandrixEInvoiceValidationReport,
  LandrixEInvoiceValidationHtml,
  LandrixEInvoiceReportHtml,
  LandrixEInvoiceRenderHtml,
  LandrixEInvoiceRenderMarkdown;

const
  ConfigXRechnung = 'validator-configuration-xrechnung';
  ConfigPeppol = 'validator-configuration-bis';
  ConfigZUGFeRD = 'validator-configuration-zugferd';
  ConfigEN16931 = 'validator-configuration-en16931';
  { the Schematron source of the XSLT step of the EN 16931 configuration }
  EN16931Rules = 'resources/en16931/1.3.17/schematron/EN16931-UBL-validation-preprocessed.sch';

function HasConfigurations(const AFolder: string): Boolean;
begin
  Result := FileExists(AFolder + ConfigXRechnung + PathDelim + 'scenarios.xml') or
    FileExists(AFolder + ConfigPeppol + PathDelim + 'scenarios.xml') or
    FileExists(AFolder + ConfigZUGFeRD + PathDelim + 'scenarios.xml') or
    FileExists(AFolder + ConfigEN16931 + PathDelim + 'scenarios.xml');
end;

{ The KoSIT folder: kosit next to the program, else addons/kosit in the
  current folder or one of its parents ('' when there is none). }
function FindKositFolder: string;
var
  Dir, Parent: string;
  I: Integer;
begin
  Result := ExtractFilePath(ParamStr(0)) + 'kosit' + PathDelim;
  if HasConfigurations(Result) then
    Exit;
  Dir := ExcludeTrailingPathDelimiter(GetCurrentDir);
  for I := 1 to 8 do
  begin
    Result := Dir + PathDelim + 'addons' + PathDelim + 'kosit' + PathDelim;
    if HasConfigurations(Result) then
      Exit;
    Parent := ExcludeTrailingPathDelimiter(ExtractFilePath(Dir));
    if (Parent = '') or (Parent = Dir) then
      Break;
    Dir := Parent;
  end;
  Result := '';
end;

{ The XRechnung and Peppol BIS configurations: the Schematron steps are XSLT
  files, which the validation does not run; each is mapped to a rule file
  (a .sch file is compiled when it is loaded). The XRechnung rule files
  hold the same rules as the XSLT; the Peppol files are those of Peppol BIS
  Billing 3.1.0, newer than KoSIT's configuration (see docs/validation.md). }
procedure MapRules(V: TLandrixEInvoiceValidator; const ARules: string);
begin
  V.RuleFiles.Values['EN16931-UBL-validation.xsl'] := ARules + 'en16931-ubl.xml';
  V.RuleFiles.Values['EN16931-CII-validation.xsl'] := ARules + 'en16931-cii.xml';
  V.RuleFiles.Values['XRechnung-UBL-validation.xsl'] := ARules + 'xrechnung-ubl.xml';
  V.RuleFiles.Values['XRechnung-CII-validation.xsl'] := ARules + 'xrechnung-cii.xml';
  V.RuleFiles.Values['CEN-EN16931-UBL.xslt'] := ARules + 'CEN-EN16931-UBL.sch';
  V.RuleFiles.Values['PEPPOL-EN16931-UBL.xslt'] := ARules + 'PEPPOL-EN16931-UBL.sch';
end;

{ The ZUGFeRD configuration ships the Schematron sources of every profile. }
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

const
  VerdictNames: array[TLandrixEInvoiceVerdict] of string = ('accepted', 'rejected', 'incomplete');
  StatusNames: array[TLandrixEInvoicePartStatus] of string = ('not run', 'passed', 'failed', 'incomplete');
  PartNames: array[TLandrixEInvoiceValidationPart] of string = (
    'Reading', 'KoSIT', 'Rule check', 'PDF embedding', 'PDF metadata', 'PDF/A', 'Hints');
  SeverityNames: array[TLandrixEInvoiceDiagnosticSeverity] of string = ('info', 'warning', 'error');

{ Validates the document with every installed configuration; the one whose
  scenarios match the document runs. }
function Validate(const AFileName, AKosit: string; AResult: TLandrixEInvoiceDocumentValidation): TLandrixEInvoiceVerdict;
var
  XRechnung, Peppol, ZUGFeRD, EN16931: TLandrixEInvoiceValidator;
  Validator: TLandrixEInvoiceDocumentValidator;
begin
  XRechnung := TLandrixEInvoiceValidator.Create;
  Peppol := TLandrixEInvoiceValidator.Create;
  ZUGFeRD := TLandrixEInvoiceValidator.Create;
  EN16931 := TLandrixEInvoiceValidator.Create;
  Validator := TLandrixEInvoiceDocumentValidator.Create;
  try
    { register only what is installed: LoadConfiguration raises for a
      missing scenarios.xml }
    if AKosit <> '' then
    begin
      if FileExists(AKosit + ConfigXRechnung + PathDelim + 'scenarios.xml') then
      begin
        XRechnung.LoadConfiguration(AKosit + ConfigXRechnung + PathDelim + 'scenarios.xml');
        MapRules(XRechnung, AKosit + 'rules' + PathDelim);
        Validator.Options.AddConfiguration(XRechnung, eck_XRechnung);
      end;
      if FileExists(AKosit + ConfigPeppol + PathDelim + 'scenarios.xml') then
      begin
        Peppol.LoadConfiguration(AKosit + ConfigPeppol + PathDelim + 'scenarios.xml');
        MapRules(Peppol, AKosit + 'rules' + PathDelim);
        Validator.Options.AddConfiguration(Peppol, eck_PeppolBIS);
      end;
      if FileExists(AKosit + ConfigZUGFeRD + PathDelim + 'scenarios.xml') then
      begin
        ZUGFeRD.LoadConfiguration(AKosit + ConfigZUGFeRD + PathDelim + 'scenarios.xml');
        MapZUGFeRD(ZUGFeRD, AKosit + ConfigZUGFeRD + PathDelim);
        Validator.Options.AddConfiguration(ZUGFeRD, eck_ZUGFeRD);
      end;
      if FileExists(AKosit + ConfigEN16931 + PathDelim + 'scenarios.xml') then
      begin
        EN16931.LoadConfiguration(AKosit + ConfigEN16931 + PathDelim + 'scenarios.xml');
        EN16931.RuleFiles.Values['EN16931-UBL-validation.xslt'] := AKosit + ConfigEN16931 + PathDelim +
          StringReplace(EN16931Rules, '/', PathDelim, [rfReplaceAll]);
        Validator.Options.AddConfiguration(EN16931, eck_EN16931);
      end;
    end;
    { schemas and rules are loaded on first use: the first document takes a
      few seconds; keep the validators for the next ones in a real program }
    Result := Validator.ValidateFile(AFileName, AResult);
  finally
    { the validators belong to the caller: free them after the document
      validator they are registered with }
    Validator.Free;
    EN16931.Free;
    ZUGFeRD.Free;
    Peppol.Free;
    XRechnung.Free;
  end;
end;

procedure PrintResult(AResult: TLandrixEInvoiceDocumentValidation);
var
  Part: TLandrixEInvoiceValidationPart;
  I: Integer;
begin
  WriteLn('Verdict: ', VerdictNames[AResult.Verdict]);
  if AResult.ScenarioName <> '' then
    WriteLn('Scenario: ', string(AResult.ScenarioName));
  for Part := Low(TLandrixEInvoiceValidationPart) to High(TLandrixEInvoiceValidationPart) do
    if AResult.Status[Part] <> evr_NotRun then
      WriteLn('  ', PartNames[Part], ': ', StatusNames[AResult.Status[Part]]);
  { Findings marked predicted come from the library's own rule check: they
    predict what KoSIT reports and never change the verdict; some rules
    (e.g. of the Factur-X specification) no Schematron checks at all. }
  for I := 0 to AResult.FindingCount - 1 do
  begin
    Write('  ', SeverityNames[AResult[I].Severity]);
    if AResult[I].RuleID <> '' then
      Write(' ', string(AResult[I].RuleID));
    if AResult[I].Predicted then
      Write(' (rule check)');
    WriteLn(': ', string(AResult[I].Text));
  end;
end;

procedure WriteReports(AResult: TLandrixEInvoiceDocumentValidation; ADocument: TLandrixEInvoiceDocument;
  const ADocumentName: string);
var
  Xml: TLandrixEInvoiceValidationReportWriter;
  Html: TLandrixEInvoiceValidationHtmlWriter;
begin
  { XML in the library's own versioned format
    (schemas/landrix-einvoice-validation-report-2.xsd) }
  Xml := TLandrixEInvoiceValidationReportWriter.Create;
  try
    Xml.DocumentName := TLandrixEInvoiceString(ADocumentName);
    Xml.SaveToFile(AResult, 'validation-report.xml');
  finally
    Xml.Free;
  end;
  { one HTML page without scripts; ShowInvoice adds the invoice after the
    findings (the document read for the invoice files, so it is not read
    twice; nil: the page reads it from the validation result itself) }
  Html := TLandrixEInvoiceValidationHtmlWriter.Create;
  try
    Html.Language := eln_German;
    Html.DocumentName := TLandrixEInvoiceString(ADocumentName);
    Html.ShowInvoice := True;
    Html.SaveToFile(AResult, ADocument, 'validation-report.html');
  finally
    Html.Free;
  end;
  WriteLn('Written: validation-report.xml, validation-report.html');
end;

{ The invoice for display, read from the file through the facade (for a PDF
  with its origin: the PDF and the name of the attachment); nil when
  reading failed in the validation or raises now. }
function ReadInvoice(const AFileName: string; AResult: TLandrixEInvoiceDocumentValidation): TLandrixEInvoiceDocument;
begin
  Result := nil;
  if AResult.Status[evp_Read] = evr_Failed then
    Exit;
  try
    Result := TLandrixEInvoice.LoadFromFile(TLandrixEInvoiceString(AFileName));
  except
    on E: Exception do
      WriteLn('Invoice not read for display: ', E.Message);
  end;
end;

{ Shows the invoice: every field of the model, empty groups left out, with
  the messages of reading. }
procedure RenderInvoice(ADocument: TLandrixEInvoiceDocument; const AFileName: string);
var
  Html: TLandrixEInvoiceRenderHtmlWriter;
  Md: TLandrixEInvoiceRenderMarkdownWriter;
begin
  Html := TLandrixEInvoiceRenderHtmlWriter.Create;
  try
    Html.Language := eln_German;
    Html.ShowBusinessTerms := True;
    Html.DocumentName := TLandrixEInvoiceString(ExtractFileName(AFileName));
    Html.SaveToFile(ADocument, 'invoice.html');
  finally
    Html.Free;
  end;
  Md := TLandrixEInvoiceRenderMarkdownWriter.Create;
  try
    Md.Language := eln_English;
    Md.DocumentName := TLandrixEInvoiceString(ExtractFileName(AFileName));
    Md.SaveToFile(ADocument, 'invoice.md');
  finally
    Md.Free;
  end;
  WriteLn('Written: invoice.html, invoice.md');
end;

var
  FileName, Kosit: string;
  Res: TLandrixEInvoiceDocumentValidation;
  Doc: TLandrixEInvoiceDocument;
  Verdict: TLandrixEInvoiceVerdict;
begin
  FileName := 'xrechnung-ubl.xml';
  if ParamCount > 0 then
    FileName := ParamStr(1);
  if ParamCount > 1 then
    Kosit := IncludeTrailingPathDelimiter(ParamStr(2))
  else
    Kosit := FindKositFolder;
  if (Kosit <> '') and not HasConfigurations(Kosit) then
  begin
    WriteLn('No KoSIT configuration in ', Kosit);
    Kosit := '';
  end;
  if Kosit = '' then
    WriteLn('No KoSIT folder (run addons/kosit/install-kosit.ps1): only the library''s own checks run.')
  else
    WriteLn('KoSIT folder: ', Kosit);

  Res := TLandrixEInvoiceDocumentValidation.Create;
  try
    try
      Verdict := Validate(FileName, Kosit, Res);
      PrintResult(Res);
      Doc := ReadInvoice(FileName, Res);
      try
        WriteReports(Res, Doc, ExtractFileName(FileName));
        if Doc <> nil then
          RenderInvoice(Doc, FileName);
      finally
        Doc.Free;
      end;
      if (Verdict = ev_Rejected) or (Res.Status[evp_Read] = evr_Failed) then
        ExitCode := 1;
    except
      { ELandrixEInvoiceError: a problem of the setup (a rule file or schema
        missing); others: e.g. a file that cannot be written }
      on E: Exception do
      begin
        WriteLn('Not validated: ', E.Message);
        ExitCode := 1;
      end;
    end;
  finally
    Res.Free;
  end;
end.
