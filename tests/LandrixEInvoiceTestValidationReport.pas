{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ Checks for the validation report (LandrixEInvoiceValidationReport): every
  report is valid against schemas/landrix-einvoice-validation-report-2.xsd
  and, read back, shows the verdict, the statuses and the findings of the
  result. The tests themselves are in LandrixEInvoiceTestValidator, which
  calls CheckValidationReport after its validations. }

unit LandrixEInvoiceTestValidationReport;

{$I LandrixEInvoice.inc}

interface

uses
  LandrixXmlBase,
  LandrixEInvoiceTypes,
  LandrixEInvoiceValidation,
  LandrixEInvoice,
  LandrixEInvoiceReportHtml;

{ The HTML page of AResult with ADocumentName in ALanguage as UTF-8. }
function HtmlUtf8(AResult: TLandrixEInvoiceDocumentValidation; const ADocumentName: TLandrixEInvoiceString;
  ALanguage: TLandrixEInvoiceReportLanguage): TLandrixXmlUtf8;
{ Writes the HTML page of AResult in ALanguage and reads it back as XML:
  verdict, statuses and one row per finding (predicted, severity, rule,
  location, text) as in AResult; no script and nothing loaded from
  elsewhere. }
procedure CheckValidationHtml(AResult: TLandrixEInvoiceDocumentValidation; ALanguage: TLandrixEInvoiceReportLanguage;
  const AName: string);
{ The HTML page of AResult with the invoice (ShowInvoice; ADocument nil:
  read from InvoiceXml) as UTF-8. }
function HtmlInvoiceUtf8(AResult: TLandrixEInvoiceDocumentValidation; const ADocumentName: TLandrixEInvoiceString;
  ALanguage: TLandrixEInvoiceReportLanguage; ADocument: TLandrixEInvoiceDocument;
  AShowBusinessTerms: Boolean): TLandrixXmlUtf8;
{ The page with the invoice in English: one invoice section, the same
  marked fields (data-field, data-bt, value) as the invoice page of the
  same document, headings below the page, no origin facts, no script; a
  note when InvoiceXml is missing or not readable; the same bytes when the
  caller passes the document; no invoice CSS without ShowInvoice. }
procedure CheckValidationHtmlInvoice(AResult: TLandrixEInvoiceDocumentValidation; const AName: string);

{ The report of AResult with ADocumentName as UTF-8. }
function ReportUtf8(AResult: TLandrixEInvoiceDocumentValidation;
  const ADocumentName: TLandrixEInvoiceString): TLandrixXmlUtf8;
{ The schema errors of AXml, '' if it is valid. }
function ReportSchemaErrors(const AXml: TLandrixXmlUtf8): string;
{ Writes the report of AResult, checks it against the schema and reads it
  back: verdict, statuses, findings (part, rule, severity, step, predicted,
  line, location, text) and counts as in AResult; the same for the HTML
  page in both languages (CheckValidationHtml). }
procedure CheckValidationReport(AResult: TLandrixEInvoiceDocumentValidation; const AName: string);
{ AXml equals the golden report AFile in tests/data/validation-report/ (with
  @VERSION@ for the library version); on a difference the report is written
  to reports/ next to the test program. Also for HTML pages. }
procedure CheckGoldenReport(const AXml: TLandrixXmlUtf8; const AFile: string);
{ The same for the golden file AFile in tests/data/<AFolder>/. }
procedure CheckGoldenFile(const AXml: TLandrixXmlUtf8; const AFolder, AFile: string);

implementation

uses
  SysUtils,
  Classes,
  LandrixXmlReader,
  LandrixXmlDom,
  LandrixXmlXsdSchema,
  LandrixXmlXsdSchemaLoader,
  LandrixXmlXsdValidator,
  LandrixEInvoiceDiagnostics,
  LandrixEInvoiceValidationReport,
  LandrixEInvoiceRenderHtml,
  LandrixEInvoiceValidationHtml,
  LandrixEInvoiceVatRelevance,
  LandrixEInvoiceTestFramework;

const
  HtmlNs = 'http://www.w3.org/1999/xhtml';
  VerdictClassTokens: array[TLandrixEInvoiceVerdict] of string = ('verdict v-accepted', 'verdict v-rejected',
    'verdict v-incomplete');
  ChoiceTokens: array[TLandrixEInvoiceConfigurationChoice] of string = ('', 'fixed', 'onlyMatch', 'precedence',
    'noMatch');
  KindTokens: array[TLandrixEInvoiceConfigurationKind] of string = ('other', 'xrechnung', 'zugferd', 'peppolBIS',
    'en16931');
  StatusClassTokens: array[TLandrixEInvoicePartStatus] of string = ('s-notrun', 's-passed', 's-failed',
    's-incomplete');
  SeverityClassTokens: array[TLandrixEInvoiceDiagnosticSeverity] of string = ('sev-info', 'sev-warning',
    'sev-error');

const
  ReportNs = 'urn:landrix:einvoice:validation-report:2';
  { the tokens of the format, written down independently of the writer }
  VerdictTokens: array[TLandrixEInvoiceVerdict] of string = ('accepted', 'rejected', 'incomplete');
  PartTokens: array[TLandrixEInvoiceValidationPart] of string = ('read', 'kosit', 'modelCheck', 'pdfEmbedding',
    'pdfMetadata', 'pdfA', 'advisory');
  StatusTokens: array[TLandrixEInvoicePartStatus] of string = ('notRun', 'passed', 'failed', 'incomplete');
  SeverityTokens: array[TLandrixEInvoiceDiagnosticSeverity] of string = ('info', 'warning', 'error');
  StepTokens: array[TLandrixEInvoiceFindingStep] of string = ('', 'wellformedness', 'xmlSchema', 'schematron');
  VatTokens: array[TLandrixEInvoiceVatRelevance] of string = ('', 'format', 'potential', 'unrelated', 'unknown');
  GroupTokens: array[TLandrixEInvoiceFindingGroup] of string = ('', 'tax', 'amounts', 'payment', 'parties',
    'references', 'lines', 'form', 'file', 'unknown');
  VatCountAttrs: array[TLandrixEInvoiceVatRelevance] of TLandrixXmlUtf8 = ('', 'vatFormat', 'vatPotential',
    'vatUnrelated', 'vatUnknown');
  SourceTokens: array[TLandrixEInvoiceSource] of string = ('xml', 'pdf');

var
  Schema: TLandrixXmlXsdSchemaSet = nil;

function ReportSchema: TLandrixXmlXsdSchemaSet;
begin
  if Schema = nil then
    Schema := LandrixXmlXsdLoadSchema(RepositoryRoot + 'schemas' + PathDelim +
      'landrix-einvoice-validation-report-2.xsd');
  Result := Schema;
end;

function ReportUtf8(AResult: TLandrixEInvoiceDocumentValidation;
  const ADocumentName: TLandrixEInvoiceString): TLandrixXmlUtf8;
var
  W: TLandrixEInvoiceValidationReportWriter;
  S: TMemoryStream;
begin
  W := TLandrixEInvoiceValidationReportWriter.Create;
  S := TMemoryStream.Create;
  try
    W.DocumentName := ADocumentName;
    W.WriteToStream(AResult, S);
    Result := '';
    SetLength(Result, Integer(S.Size));
    if S.Size > 0 then
      Move(S.Memory^, PAnsiChar(Result)^, Integer(S.Size));
  finally
    S.Free;
    W.Free;
  end;
end;

function ReportSchemaErrors(const AXml: TLandrixXmlUtf8): string;
var
  V: TLandrixXmlXsdValidator;
  Reader: TLandrixXmlReader;
  I: Integer;
begin
  Result := '';
  V := TLandrixXmlXsdValidator.Create(ReportSchema);
  Reader := TLandrixXmlReader.Create;
  try
    Reader.LoadFromBuffer(PAnsiChar(AXml)^, Length(AXml));
    V.ValidateReader(Reader);
    for I := 0 to V.ErrorCount - 1 do
      Result := Result + IntToStr(V.Errors[I].Line) + ':' + V.Errors[I].Code + ' ' + V.Errors[I].Message + '; ';
  finally
    Reader.Free;
    V.Free;
  end;
end;

{ the child element ALocal of AParent, nil if there is none }
function ChildElement(AParent: TLandrixXmlNode; const ALocal: string): TLandrixXmlNode;
begin
  Result := AParent.FirstChildElement;
  while (Result <> nil) and (Result.LocalName <> ALocal) do
    Result := Result.NextSiblingElement;
end;

function Attr(ANode: TLandrixXmlNode; const ALocal: TLandrixXmlUtf8): string;
begin
  if ANode.HasAttribute('', ALocal) then
    Result := ANode.AttributeValue('', ALocal)
  else
    Result := '';
end;

function AttrW(ANode: TLandrixXmlNode; const ALocal: TLandrixXmlUtf8): TLandrixEInvoiceString;
begin
  if ANode.HasAttribute('', ALocal) then
    Result := ANode.AttributeValueW('', ALocal)
  else
    Result := '';
end;

{ The VAT counters of the report, counted here again: a rule finding
  counts unless it is a prediction of a rule KoSIT reported. }
procedure CheckVatCounts(N: TLandrixXmlNode; AResult: TLandrixEInvoiceDocumentValidation; const AName: string);
var
  Counts: array[TLandrixEInvoiceVatRelevance, TLandrixEInvoiceDiagnosticSeverity] of Integer;
  V: TLandrixEInvoiceVatRelevance;
  S: TLandrixEInvoiceDiagnosticSeverity;
  I, J: Integer;
  Counted: Boolean;
begin
  for V := Low(TLandrixEInvoiceVatRelevance) to High(TLandrixEInvoiceVatRelevance) do
    for S := Low(TLandrixEInvoiceDiagnosticSeverity) to High(TLandrixEInvoiceDiagnosticSeverity) do
      Counts[V, S] := 0;
  for I := 0 to AResult.FindingCount - 1 do
  begin
    Counted := AResult[I].VatRelevance <> evat_None;
    if Counted and AResult[I].Predicted and not AResult[I].WithoutSchematron then
      for J := 0 to AResult.FindingCount - 1 do
        if (AResult[J].Part = evp_KoSIT) and (AResult[J].RuleID = AResult[I].RuleID) then
          Counted := False;
    Check(Counted = AResult.VatCounted(I), AName + ': VAT counted ' + IntToStr(I));
    if Counted then
      Inc(Counts[AResult[I].VatRelevance, AResult[I].Severity]);
  end;
  CheckEqualsStr(LandrixEInvoiceVatMappingVersion, Attr(N, 'vatMapping'), AName + ': VAT mapping');
  CheckEqualsStr(LandrixEInvoiceGroupMappingVersion, Attr(N, 'groupMapping'), AName + ': group mapping');
  for V := evat_Format to evat_Unknown do
  begin
    CheckEqualsStr(IntToStr(Counts[V, eds_Error]) + ' ' + IntToStr(Counts[V, eds_Warning]) + ' ' +
      IntToStr(Counts[V, eds_Info]), Attr(N, VatCountAttrs[V]),
      AName + ': VAT counts ' + VatTokens[V]);
    for S := Low(TLandrixEInvoiceDiagnosticSeverity) to High(TLandrixEInvoiceDiagnosticSeverity) do
      CheckEquals(Counts[V, S], AResult.VatCount(V, S), AName + ': VatCount ' + VatTokens[V]);
  end;
end;

procedure CheckFindings(N: TLandrixXmlNode; AResult: TLandrixEInvoiceDocumentValidation; const AName: string);
var
  F: TLandrixXmlNode;
  I, Predicted, Advisory: Integer;
  Counts: array[TLandrixEInvoiceDiagnosticSeverity] of Integer;
  S: TLandrixEInvoiceDiagnosticSeverity;
  Finding: TLandrixEInvoiceFinding;
  Sanitized: Boolean;
  What: string;
  Location: TLandrixXmlNode;
begin
  for S := Low(TLandrixEInvoiceDiagnosticSeverity) to High(TLandrixEInvoiceDiagnosticSeverity) do
    Counts[S] := 0;
  Predicted := 0;
  Advisory := 0;
  F := N.FirstChildElement;
  I := 0;
  while F <> nil do
  begin
    What := AName + ': finding ' + IntToStr(I);
    if I < AResult.FindingCount then
    begin
      Finding := AResult[I];
      if Finding.Predicted then
        Inc(Predicted)
      else if Finding.Part = evp_Advisory then
        Inc(Advisory)
      else
        Inc(Counts[Finding.Severity]);
      Check((Finding.Part <> evp_Advisory) or (Finding.Severity <> eds_Error), What + ' hint not an error');
      Sanitized := Attr(F, 'sanitized') = 'true';
      CheckEqualsStr(PartTokens[Finding.Part], Attr(F, 'part'), What + ' part');
      CheckEqualsStr(SeverityTokens[Finding.Severity], Attr(F, 'severity'), What + ' severity');
      CheckEqualsStr(StepTokens[Finding.Step], Attr(F, 'step'), What + ' step');
      Check(Finding.Predicted = (Attr(F, 'predicted') = 'true'), What + ' predicted');
      Check(Finding.WithoutSchematron = (Attr(F, 'withoutSchematron') = 'true'), What + ' without schematron');
      if Finding.Line > 0 then
        CheckEqualsStr(IntToStr(Finding.Line), Attr(F, 'line'), What + ' line')
      else
        CheckEqualsStr('', Attr(F, 'line'), What + ' no line');
      Location := ChildElement(F, 'location');
      if not Sanitized then
      begin
        Check(AttrW(F, 'rule') = Finding.RuleID, What + ' rule');
        Check(ChildElement(F, 'text').TextW = Finding.Text, What + ' text');
        if Finding.Location = '' then
          Check(Location = nil, What + ' no location')
        else
          Check((Location <> nil) and (Location.TextW = Finding.Location), What + ' location');
        Check(AttrW(F, 'terms') = Finding.Terms, What + ' terms');
        Check(AttrW(F, 'expected') = Finding.Expected, What + ' expected');
        Check(AttrW(F, 'found') = Finding.Found, What + ' found');
        Check(AttrW(F, 'calculation') = Finding.Calculation, What + ' calculation');
        Check(AttrW(F, 'vatReferences') = Finding.VatReferences, What + ' VAT references');
      end;
      CheckEqualsStr(VatTokens[Finding.VatRelevance], Attr(F, 'vatRelevance'), What + ' VAT relevance');
      CheckEqualsStr(GroupTokens[Finding.Group], Attr(F, 'group'), What + ' group');
      { the same findings have neither a VAT relevance nor a group; a format
        error of the KoSIT steps is in form, an unknown rule never in a group }
      Check((Finding.Group = efg_None) = (Finding.VatRelevance = evat_None), What + ' group and VAT relevance');
      Check(not (Finding.Step in [efs_Wellformedness, efs_XmlSchema]) or (Finding.Group in [efg_None, efg_Form,
        efg_Unknown]), What + ' group of a KoSIT format step');
      { a rule finding has a class; format only from the KoSIT steps
        well-formedness and XML schema, BR-HYBRID-16 or the rules of the
        format class; references only for potential }
      Check((Finding.VatRelevance = evat_None) = ((Finding.Part = evp_Read) or (Finding.RuleID = '') or
        ((Finding.Part = evp_KoSIT) and (Finding.RuleID = 'generic-error') and
         (Finding.VatRelevance <> evat_Format))),
        What + ' VAT relevance of a rule finding');
      Check((Finding.VatRelevance <> evat_Format) or (Finding.Step in [efs_Wellformedness, efs_XmlSchema]) or
        (Finding.RuleID = 'BR-HYBRID-16') or (Finding.RuleID = 'LX-DE-01') or
        (Finding.RuleID = 'BR-HYBRID-DE-01') or (Finding.RuleID = 'BR-HYBRID-DE-02'), What + ' VAT format');
      Check((Finding.VatReferences <> '') = (Finding.VatRelevance = evat_Potential), What + ' VAT references');
    end;
    Inc(I);
    F := F.NextSiblingElement;
  end;
  CheckEquals(AResult.FindingCount, I, AName + ': findings');
  CheckEqualsStr(IntToStr(Counts[eds_Error]), Attr(N, 'errors'), AName + ': errors');
  CheckEqualsStr(IntToStr(Counts[eds_Warning]), Attr(N, 'warnings'), AName + ': warnings');
  CheckEqualsStr(IntToStr(Counts[eds_Info]), Attr(N, 'infos'), AName + ': infos');
  CheckEqualsStr(IntToStr(Predicted), Attr(N, 'predicted'), AName + ': predicted');
  CheckEqualsStr(IntToStr(Advisory), Attr(N, 'advisory'), AName + ': advisory');
  CheckVatCounts(N, AResult, AName);
end;

function HtmlUtf8(AResult: TLandrixEInvoiceDocumentValidation; const ADocumentName: TLandrixEInvoiceString;
  ALanguage: TLandrixEInvoiceReportLanguage): TLandrixXmlUtf8;
var
  W: TLandrixEInvoiceValidationHtmlWriter;
  S: TMemoryStream;
begin
  W := TLandrixEInvoiceValidationHtmlWriter.Create;
  S := TMemoryStream.Create;
  try
    W.DocumentName := ADocumentName;
    W.Language := ALanguage;
    W.WriteToStream(AResult, S);
    Result := '';
    SetLength(Result, Integer(S.Size));
    if S.Size > 0 then
      Move(S.Memory^, PAnsiChar(Result)^, Integer(S.Size));
  finally
    S.Free;
    W.Free;
  end;
end;

{ the first element ALocal below AParent (depth first) whose class is
  AClass ('' for any), nil if there is none }
function FindElement(AParent: TLandrixXmlNode; const ALocal, AClass: string): TLandrixXmlNode;
var
  N: TLandrixXmlNode;
begin
  Result := nil;
  N := AParent.FirstChildElement;
  while (N <> nil) and (Result = nil) do
  begin
    if (N.LocalName = ALocal) and ((AClass = '') or (Attr(N, 'class') = AClass)) then
      Result := N
    else
      Result := FindElement(N, ALocal, AClass);
    N := N.NextSiblingElement;
  end;
end;

{ the I-th child element ALocal of AParent (from 0), nil if there is none }
function NthChild(AParent: TLandrixXmlNode; const ALocal: string; I: Integer): TLandrixXmlNode;
begin
  Result := AParent.FirstChildElement;
  while Result <> nil do
  begin
    if Result.LocalName = ALocal then
    begin
      if I = 0 then
        Exit;
      Dec(I);
    end;
    Result := Result.NextSiblingElement;
  end;
end;

procedure CheckValidationHtml(AResult: TLandrixEInvoiceDocumentValidation; ALanguage: TLandrixEInvoiceReportLanguage;
  const AName: string);
var
  Html: TLandrixXmlUtf8;
  Doc: TLandrixXmlDocument;
  Root, N, Body, Row, Cell: TLandrixXmlNode;
  P: TLandrixEInvoiceValidationPart;
  I: Integer;
  What: string;
  Finding: TLandrixEInvoiceFinding;
  Sanitized: Boolean;
  Shown, Wanted: TLandrixEInvoiceString;
begin
  Html := HtmlUtf8(AResult, '', ALanguage);
  What := AName + ' (HTML ' + IntToStr(Ord(ALanguage)) + ')';
  Check(Pos(TLandrixXmlUtf8('<script'), Html) = 0, What + ': no script');
  Check(Pos(TLandrixXmlUtf8(' src='), Html) = 0, What + ': nothing loaded');
  Check(Pos(TLandrixXmlUtf8(' href='), Html) = 0, What + ': no links');
  Check(Pos(TLandrixXmlUtf8('url('), Html) = 0, What + ': no CSS resources');
  Doc := TLandrixXmlDocument.Create;
  try
    Doc.LoadFromUtf8(Html);
    Root := Doc.Root;
    CheckEqualsStr(HtmlNs, Root.NamespaceUri, What + ': XHTML namespace');
    N := FindElement(Root, 'p', VerdictClassTokens[AResult.Verdict]);
    Check(N <> nil, What + ': verdict');
    N := FindElement(Root, 'table', 'parts');
    Check(N <> nil, What + ': parts');
    if N <> nil then
    begin
      Body := FindElement(N, 'tbody', '');
      Check(Body <> nil, What + ': parts body');
      if Body <> nil then
      begin
        for P := Low(TLandrixEInvoiceValidationPart) to High(TLandrixEInvoiceValidationPart) do
        begin
          Row := NthChild(Body, 'tr', Ord(P));
          Cell := nil;
          if Row <> nil then
            Cell := NthChild(Row, 'td', 1);
          Check(Cell <> nil, What + ': part row ' + IntToStr(Ord(P)));
          if Cell <> nil then
            CheckEqualsStr(StatusClassTokens[AResult.Status[P]], Attr(Cell, 'class'),
              What + ': status ' + IntToStr(Ord(P)));
        end;
        Check(NthChild(Body, 'tr', 7) = nil, What + ': seven parts');
      end;
    end;
    Check((FindElement(Root, 'h2', '') <> nil), What + ': sections');
    N := FindElement(Root, 'table', 'findings');
    Check((N <> nil) = (AResult.FindingCount > 0), What + ': findings table');
    if N <> nil then
      Body := FindElement(N, 'tbody', '')
    else
      Body := nil;
    Check((N = nil) or (Body <> nil), What + ': findings body');
    if Body <> nil then
    begin
      Sanitized := Pos(TLandrixXmlUtf8('<footer><p class="note">'), Html) > 0;
      for I := 0 to AResult.FindingCount - 1 do
      begin
        Row := NthChild(Body, 'tr', I);
        Check((Row <> nil) and (NthChild(Row, 'td', 6) <> nil), What + ': finding row ' + IntToStr(I));
        if (Row = nil) or (NthChild(Row, 'td', 6) = nil) then
          Break;
        Finding := AResult[I];
        Check(Finding.Predicted = (Attr(Row, 'class') = 'predicted'), What + ': predicted ' + IntToStr(I));
        Check((Finding.Part = evp_Advisory) = (Attr(Row, 'class') = 'advisory'), What + ': advisory ' + IntToStr(I));
        CheckEqualsStr(SeverityClassTokens[Finding.Severity], Attr(NthChild(Row, 'td', 1), 'class'),
          What + ': severity ' + IntToStr(I));
        if Finding.VatRelevance = evat_None then
          CheckEqualsStr('', Attr(NthChild(Row, 'td', 7), 'class'), What + ': no VAT class ' + IntToStr(I))
        else
          CheckEqualsStr('vat-' + VatTokens[Finding.VatRelevance], Attr(NthChild(Row, 'td', 7), 'class'),
            What + ': VAT class ' + IntToStr(I));
        Check((NthChild(Row, 'td', 3).TextW = '') = (Finding.Group = efg_None), What + ': group ' + IntToStr(I));
        if not Sanitized then
        begin
          Cell := NthChild(Row, 'td', 2);
          Check(Cell.TextW = Finding.RuleID, What + ': rule ' + IntToStr(I));
          Cell := NthChild(Row, 'td', 5);
          Shown := Cell.TextW;
          Wanted := Finding.Location;
          if Finding.Terms <> '' then
            if Wanted = '' then
              Wanted := Finding.Terms
            else
              Wanted := Wanted + ' (' + Finding.Terms + ')';
          Check(Shown = Wanted, What + ': location ' + IntToStr(I) + ' "' + string(Shown) + '" <> "' +
            string(Wanted) + '"');
          Cell := NthChild(Row, 'td', 6);
          { the details of the rule check follow the text
            DE: die Einzelheiten der Regelpruefung folgen dem Text }
          if (Finding.Expected = '') and (Finding.Found = '') and (Finding.Calculation = '') then
            Check(Cell.TextW = Finding.Text, What + ': text ' + IntToStr(I))
          else
            Check(Copy(Cell.TextW, 1, Length(Finding.Text)) = Finding.Text, What + ': text ' + IntToStr(I));
        end;
      end;
      Check(NthChild(Body, 'tr', AResult.FindingCount) = nil, What + ': one row per finding');
    end;
  finally
    Doc.Free;
  end;
end;

function StreamUtf8(S: TMemoryStream): TLandrixXmlUtf8;
begin
  Result := '';
  SetLength(Result, Integer(S.Size));
  if S.Size > 0 then
    Move(S.Memory^, PAnsiChar(Result)^, Integer(S.Size));
end;

function HtmlInvoiceUtf8(AResult: TLandrixEInvoiceDocumentValidation; const ADocumentName: TLandrixEInvoiceString;
  ALanguage: TLandrixEInvoiceReportLanguage; ADocument: TLandrixEInvoiceDocument;
  AShowBusinessTerms: Boolean): TLandrixXmlUtf8;
var
  W: TLandrixEInvoiceValidationHtmlWriter;
  S: TMemoryStream;
begin
  W := TLandrixEInvoiceValidationHtmlWriter.Create;
  S := TMemoryStream.Create;
  try
    W.DocumentName := ADocumentName;
    W.Language := ALanguage;
    W.ShowInvoice := True;
    W.ShowBusinessTerms := AShowBusinessTerms;
    W.WriteToStream(AResult, ADocument, S);
    Result := StreamUtf8(S);
  finally
    S.Free;
    W.Free;
  end;
end;

{ path|term|value of every element below ANode with data-field, in
  document order (the value only for dd, td and span) }
function FieldMarks(ANode: TLandrixXmlNode): TLandrixEInvoiceString;
var
  N: TLandrixXmlNode;
  L: string;
begin
  Result := '';
  N := ANode.FirstChildElement;
  while N <> nil do
  begin
    if N.HasAttribute('', 'data-field') then
    begin
      Result := Result + AttrW(N, 'data-field') + '|' + AttrW(N, 'data-bt');
      L := N.LocalName;
      if (L = 'dd') or (L = 'td') or (L = 'span') then
        Result := Result + '|' + N.TextW;
      Result := Result + #10;
    end;
    Result := Result + FieldMarks(N);
    N := N.NextSiblingElement;
  end;
end;

function LastPos(const ASub, S: TLandrixXmlUtf8): Integer;
var
  P: Integer;
begin
  Result := 0;
  P := Pos(ASub, S);
  while P > 0 do
  begin
    Result := Result + P;
    P := Pos(ASub, Copy(S, Result + 1, MaxInt));
  end;
end;

{ the last child element of ANode, ANode itself if it has none }
function LastChild(ANode: TLandrixXmlNode): TLandrixXmlNode;
var
  N: TLandrixXmlNode;
begin
  Result := ANode;
  N := ANode.FirstChildElement;
  while N <> nil do
  begin
    Result := N;
    N := N.NextSiblingElement;
  end;
end;

function SectionOf(AParent: TLandrixXmlNode; const AKey: string): TLandrixXmlNode;
var
  N: TLandrixXmlNode;
begin
  Result := nil;
  N := AParent.FirstChildElement;
  while (N <> nil) and (Result = nil) do
  begin
    if (N.LocalName = 'section') and (Attr(N, 'data-section') = AKey) then
      Result := N
    else
      Result := SectionOf(N, AKey);
    N := N.NextSiblingElement;
  end;
end;

procedure CheckValidationHtmlInvoice(AResult: TLandrixEInvoiceDocumentValidation; const AName: string);
var
  Html, Plain, Given: TLandrixXmlUtf8;
  Page, Alone: TLandrixXmlDocument;
  Section, N: TLandrixXmlNode;
  Inv: TLandrixEInvoiceDocument;
  R: TLandrixEInvoiceRenderHtmlWriter;
  S: TMemoryStream;
  What: string;
begin
  What := AName + ' (HTML with invoice)';
  Plain := HtmlUtf8(AResult, '', eln_English);
  Check(Pos(TLandrixXmlUtf8('.invoice'), Plain) = 0, What + ': no invoice CSS without ShowInvoice');
  Html := HtmlInvoiceUtf8(AResult, '', eln_English, nil, False);
  Check(Pos(TLandrixXmlUtf8('<script'), Html) = 0, What + ': no script');
  Check(Pos(TLandrixXmlUtf8(' src='), Html) = 0, What + ': nothing loaded');
  Check(Pos(TLandrixXmlUtf8(' href='), Html) = 0, What + ': no links');
  Check(Pos(TLandrixXmlUtf8('url('), Html) = 0, What + ': no CSS resources');
  Inv := nil;
  if AResult.InvoiceXml <> nil then
  begin
    AResult.InvoiceXml.Position := 0;
    try
      Inv := TLandrixEInvoice.LoadFromStream(AResult.InvoiceXml, [eio_NoPdf, eio_InvoiceOnly]);
    except
      on Exception do
        Inv := nil;
    end;
    AResult.InvoiceXml.Position := 0;
  end;
  Page := TLandrixXmlDocument.Create;
  Alone := nil;
  try
    Page.LoadFromUtf8(Html);
    Section := FindElement(Page.Root, 'section', 'invoice');
    Check(Section <> nil, What + ': invoice section');
    if Section = nil then
      Exit;
    Check(Pos(TLandrixXmlUtf8('<section class="invoice">'), Html) =
      LastPos(TLandrixXmlUtf8('<section class="invoice">'), Html), What + ': one invoice section');
    Check((Section.NextSiblingElement <> nil) and (Section.NextSiblingElement.LocalName = 'footer'),
      What + ': the footer follows the invoice');
    N := Section.FirstChildElement;
    Check((N <> nil) and (N.LocalName = 'h2'), What + ': h2 first');
    Check(FindElement(Section, 'h1', '') = nil, What + ': no h1 in the section');
    if Inv = nil then
    begin
      Check(FindElement(Section, 'p', 'note') <> nil, What + ': note without invoice');
      CheckEqualsStr('', string(FieldMarks(Section)), What + ': no fields without invoice');
      Exit;
    end;
    Check(FieldMarks(Section) <> '', What + ': fields shown');
    R := TLandrixEInvoiceRenderHtmlWriter.Create;
    S := TMemoryStream.Create;
    try
      R.Language := eln_English;
      R.WriteToStream(Inv, S);
      Alone := TLandrixXmlDocument.Create;
      Alone.LoadFromUtf8(StreamUtf8(S));
    finally
      S.Free;
      R.Free;
    end;
    Check(FieldMarks(Section) = FieldMarks(Alone.Root), What + ': the same fields as the invoice page');
    N := SectionOf(Section, 'document');
    Check((N <> nil) and (FindElement(N, 'dl', '') = nil), What + ': reading section without origin facts');
    { what reading did not take over: the same table (or sentence) as on
      the invoice page, its last element }
    if (N <> nil) and (SectionOf(Alone.Root, 'document') <> nil) then
      Check(LastChild(N).TextW = LastChild(SectionOf(Alone.Root, 'document')).TextW,
        What + ': the same reading messages as the invoice page');
    Given := HtmlInvoiceUtf8(AResult, '', eln_English, Inv, False);
    Check(Given = Html, What + ': the same page with the document passed');
  finally
    Alone.Free;
    Page.Free;
    Inv.Free;
  end;
end;

procedure CheckValidationReport(AResult: TLandrixEInvoiceDocumentValidation; const AName: string);
var
  Xml: TLandrixXmlUtf8;
  Errors: string;
  Doc: TLandrixXmlDocument;
  Root, Document, N, Part: TLandrixXmlNode;
  P: TLandrixEInvoiceValidationPart;
begin
  Xml := ReportUtf8(AResult, '');
  Errors := ReportSchemaErrors(Xml);
  CheckEqualsStr('', Errors, AName + ': report valid against the schema');
  Doc := TLandrixXmlDocument.Create;
  try
    Doc.LoadFromUtf8(Xml);
    Root := Doc.Root;
    CheckEqualsStr(ReportNs, Root.NamespaceUri, AName + ': report namespace');
    CheckEqualsStr('2.3', Attr(Root, 'version'), AName + ': report version');
    Document := ChildElement(Root, 'document');
    Check((Document <> nil) and (Attr(Document, 'source') = SourceTokens[AResult.Info.Source]),
      AName + ': report source');
    Check((Document <> nil) and (Document.NextSiblingElement = nil), AName + ': one document');
    if Document = nil then
      Exit;
    N := ChildElement(Document, 'verdict');
    Check((N <> nil) and (N.Text = VerdictTokens[AResult.Verdict]), AName + ': report verdict');
    N := ChildElement(Document, 'parts');
    if N <> nil then
    begin
      Part := N.FirstChildElement;
      for P := Low(TLandrixEInvoiceValidationPart) to High(TLandrixEInvoiceValidationPart) do
        if Part <> nil then
        begin
          CheckEqualsStr(PartTokens[P], Attr(Part, 'name'), AName + ': report part');
          CheckEqualsStr(StatusTokens[AResult.Status[P]], Attr(Part, 'status'), AName + ': status ' + PartTokens[P]);
          if P = evp_KoSIT then
          begin
            CheckEqualsStr(ChoiceTokens[AResult.ConfigurationChoice], Attr(Part, 'configurationChoice'),
              AName + ': report configuration choice');
            if AResult.ConfigurationChoice in [ecc_OnlyMatch, ecc_Precedence] then
              CheckEqualsStr(KindTokens[AResult.ConfigurationKind], Attr(Part, 'configurationKind'),
                AName + ': report configuration kind')
            else
              CheckEqualsStr('', Attr(Part, 'configurationKind'), AName + ': no configuration kind');
            if AResult.ConfigurationChoice in [ecc_OnlyMatch, ecc_Precedence, ecc_NoMatch] then
              CheckEqualsStr(IntToStr(AResult.CandidateCount), Attr(Part, 'candidates'), AName + ': report candidates')
            else
              CheckEqualsStr('', Attr(Part, 'candidates'), AName + ': no candidates');
          end;
          Part := Part.NextSiblingElement;
        end;
    end;
    Check((ChildElement(Document, 'pdf') <> nil) = (AResult.Pdf <> nil), AName + ': report pdf');
    Check(ChildElement(Document, 'recipient') = nil, AName + ': no recipient written');
    N := ChildElement(Document, 'findings');
    Check(N <> nil, AName + ': report findings');
    if N <> nil then
      CheckFindings(N, AResult, AName);
  finally
    Doc.Free;
  end;
  CheckValidationHtml(AResult, eln_English, AName);
  CheckValidationHtml(AResult, eln_German, AName);
  CheckValidationHtmlInvoice(AResult, AName);
end;

function ReadFileBytes(const AFileName: string): AnsiString;
var
  F: TFileStream;
begin
  Result := '';
  F := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Result, Integer(F.Size));
    if F.Size > 0 then
      F.ReadBuffer(PAnsiChar(Result)^, Integer(F.Size));
  finally
    F.Free;
  end;
end;

procedure WriteFileBytes(const AFileName: string; const ABytes: AnsiString);
var
  F: TFileStream;
begin
  F := TFileStream.Create(AFileName, fmCreate);
  try
    if ABytes <> '' then
      F.WriteBuffer(PAnsiChar(ABytes)^, Length(ABytes));
  finally
    F.Free;
  end;
end;

procedure CheckGoldenReport(const AXml: TLandrixXmlUtf8; const AFile: string);
begin
  CheckGoldenFile(AXml, 'validation-report', AFile);
end;

procedure CheckGoldenFile(const AXml: TLandrixXmlUtf8; const AFolder, AFile: string);
var
  Golden, OutDir: string;
  Expected, Actual: AnsiString;
  P: Integer;
begin
  Golden := RepositoryRoot + 'tests' + PathDelim + 'data' + PathDelim + AFolder + PathDelim + AFile;
  Actual := '';
  SetLength(Actual, Length(AXml));
  if AXml <> '' then
    Move(PAnsiChar(AXml)^, PAnsiChar(Actual)^, Length(AXml));
  Expected := '';
  if FileExists(Golden) then
    Expected := ReadFileBytes(Golden);
  P := Pos(AnsiString('@VERSION@'), Expected);
  if P > 0 then
    Expected := Copy(Expected, 1, P - 1) + AnsiString(LandrixEInvoiceVersion) + Copy(Expected, P + 9, MaxInt);
  if Expected <> Actual then
  begin
    OutDir := ExtractFilePath(ParamStr(0)) + 'reports' + PathDelim;
    ForceDirectories(OutDir);
    WriteFileBytes(OutDir + AFile, Actual);
    Fail('report differs from ' + Golden + ', written to ' + OutDir + AFile);
  end;
end;

initialization

finalization
  Schema.Free;

end.
