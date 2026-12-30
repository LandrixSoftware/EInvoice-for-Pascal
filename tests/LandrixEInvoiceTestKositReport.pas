{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ Tests for the KoSIT original outputs: Kosit.Result checks what
  LandrixEInvoiceValidator keeps for the report input (steps, resources,
  scenario, hash, SVRL with KeepSvrl, the report stylesheet with and
  without a scenario), Kosit.ReportInput the writer of
  LandrixEInvoiceKositReportInput, Kosit.Report and Kosit.ReportValidation
  LandrixEInvoiceKositReport with the small configuration in
  tests/data/validator/ and its own test stylesheet report.xsl (not KoSIT
  material). Kosit.Visualization runs LandrixEInvoiceKositVisualization on
  an instance of the KoSIT test suite; it is skipped without the
  visualization (addons/kosit/install-kosit.ps1 or
  addons/java-tools/install-tools.ps1) or without tests/data/local/kosit/.
  Kosit.VisualizationFilter feeds the output filter hand-written pages
  through the test stylesheet viz-filter/xrechnung-html.xsl (not KoSIT
  material), independent of the installed visualization.
  The comparison with the KoSIT validator and Saxon is the job of
  tools/kosit/kosit-oracle.py (--report-input, --report). }

unit LandrixEInvoiceTestKositReport;

{$I LandrixEInvoice.inc}

interface

procedure Register;

implementation

uses
  SysUtils,
  Classes,
  LandrixXmlBase,
  LandrixEInvoiceTypes,
  LandrixEInvoiceReportHtml,
  LandrixEInvoiceValidator,
  LandrixEInvoiceValidation,
  LandrixEInvoiceKositReportInput,
  LandrixEInvoiceKositReport,
  LandrixEInvoiceKositVisualization,
  LandrixEInvoiceTestFramework;

function DataDir: string;
begin
  Result := RepositoryRoot + 'tests' + PathDelim + 'data' + PathDelim + 'validator' + PathDelim;
end;

function NewValidator(AKeepSvrl: Boolean): TLandrixEInvoiceKositValidator;
begin
  Result := TLandrixEInvoiceKositValidator.Create;
  try
    Result.LoadConfiguration(DataDir + 'scenarios.xml');
    Result.RuleFiles.Values['test.xsl'] := DataDir + 'test.sch';
    Result.KeepSvrl := AKeepSvrl;
  except
    Result.Free;
    raise;
  end;
end;

function Contains(const AText, APart: TLandrixXmlUtf8): Boolean;
begin
  Result := Pos(APart, AText) > 0;
end;

function StreamText(AStream: TMemoryStream): TLandrixXmlUtf8;
begin
  Result := '';
  SetLength(Result, Integer(AStream.Size));
  if AStream.Size > 0 then
    Move(AStream.Memory^, PAnsiChar(Result)^, Integer(AStream.Size));
end;

procedure TestResult;
var
  V: TLandrixEInvoiceKositValidator;
  R: TLandrixEInvoiceKositValidationResult;
begin
  V := NewValidator(False);
  R := TLandrixEInvoiceKositValidationResult.Create;
  try
    CheckEqualsStr(ExpandFileName(DataDir + 'report.xsl'), V.NoScenarioReportFile, 'noScenarioReport');
    CheckEqualsStr(ExpandFileName(DataDir + 'report.xsl'), V.Scenarios[0].ReportFile, 'createReport');
    Check(Contains(V.Scenarios[0].ScenarioXml, '<name>Test A</name>') or
      Contains(V.Scenarios[0].ScenarioXml, ':name>Test A</'), 'scenario XML');
    V.Validate(DataDir + 'doc-a-5.xml', R);
    CheckEquals(3, R.StepCount, 'steps');
    CheckEquals(Ord(evs_Wellformedness), Ord(R.Steps[0].Step), 'step 1');
    CheckEquals(Ord(evs_XmlSchema), Ord(R.Steps[1].Step), 'step 2');
    CheckEquals(Ord(evs_Schematron), Ord(R.Steps[2].Step), 'step 3');
    Check(Contains(R.Steps[1].ResourceXml, 'test.xsd'), 'schema resource');
    Check(Contains(R.Steps[2].ResourceXml, 'xsl/test.xsl'), 'Schematron resource');
    CheckEqualsUtf8('', R.Steps[2].Svrl, 'no SVRL without KeepSvrl');
    CheckEqualsStr('r2EoX9meaTbrD16F2MTgrIdxyeuXXQH54qLk6LMAfaI=', string(R.DocumentHash), 'hash');
    CheckEqualsStr(ExpandFileName(DataDir + 'doc-a-5.xml'), string(R.DocumentReference), 'reference');
    Check(Length(R.Timestamp) >= 19, 'timestamp');
    CheckEqualsUtf8(V.Scenarios[0].ScenarioXml, R.ScenarioXml, 'scenario of the result');
    CheckEqualsStr(V.Scenarios[0].ReportFile, R.ReportFile, 'report of the result');
    { no scenario: the report of noScenarioReport, one step }
    V.Validate(DataDir + 'doc-x-5.xml', R);
    CheckEquals(1, R.StepCount, 'steps without scenario');
    CheckEqualsUtf8('', R.ScenarioXml, 'no scenario');
    CheckEqualsStr(V.NoScenarioReportFile, R.ReportFile, 'noScenarioReport of the result');
    { KeepSvrl: the SVRL of the step, the message as written }
    V.KeepSvrl := True;
    V.Validate(DataDir + 'doc-a-150.xml', R);
    Check(Contains(R.Steps[2].Svrl, 'failed-assert'), 'SVRL failed-assert');
    Check(Contains(R.Steps[2].Svrl, 'v is below 100'), 'SVRL text');
    R.Clear;
    CheckEquals(0, R.StepCount, 'cleared');
  finally
    R.Free;
    V.Free;
  end;
end;

procedure TestReportInput;
var
  V: TLandrixEInvoiceKositValidator;
  R: TLandrixEInvoiceKositValidationResult;
  W: TLandrixEInvoiceKositReportInputWriter;
  S: TMemoryStream;
  Xml: TLandrixXmlUtf8;
  FileName: string;
  L: TStringList;
begin
  V := NewValidator(True);
  R := TLandrixEInvoiceKositValidationResult.Create;
  W := TLandrixEInvoiceKositReportInputWriter.Create;
  S := TMemoryStream.Create;
  try
    V.Validate(DataDir + 'doc-a-150.xml', R);
    W.EngineName := 'Test engine';
    W.WriteToStream(R, S);
    Xml := StreamText(S);
    Check(Contains(Xml, 'createReportInput'), 'root');
    Check(Contains(Xml, 'frameworkVersion="1.0.2"'), 'framework version');
    Check(Contains(Xml, 'Test engine'), 'engine');
    Check(Contains(Xml, 'validationResultsWellformedness'), 'well-formedness');
    Check(Contains(Xml, 'validationResultsXmlSchema'), 'XML schema');
    Check(Contains(Xml, 'validationResultsSchematron'), 'Schematron');
    Check(Contains(Xml, 'svrl:failed-assert'), 'SVRL');
    Check(not Contains(Xml, 'processingError'), 'no processing error');
    { not well-formed: a fatal syntax error, also as processing error }
    S.Clear;
    V.Validate(DataDir + 'doc-broken.xml', R);
    W.WriteToStream(R, S);
    Xml := StreamText(S);
    Check(Contains(Xml, 'SEVERITY_FATAL_ERROR'), 'fatal error');
    Check(Contains(Xml, 'processingError'), 'processing error');
    Check(not Contains(Xml, 'validationResultsXmlSchema'), 'no schema step');
    CheckEqualsStr('EEH1SVsOkKZQiAjfUmYrYgpR4AoyhNRjv74BFCojpBg=', string(R.DocumentHash), 'hash of the broken file');
    { without KeepSvrl the Schematron step cannot be written }
    V.KeepSvrl := False;
    V.Validate(DataDir + 'doc-a-5.xml', R);
    try
      W.WriteToStream(R, S);
      FailNotRaised('ELandrixEInvoiceError');
    except
      on ELandrixEInvoiceError do ;
    end;
    { a SaveToFile that fails leaves an existing file as it was }
    FileName := ChangeFileExt(ParamStr(0), '-report-input.xml');
    L := TStringList.Create;
    try
      L.Text := 'old';
      L.SaveToFile(FileName);
      try
        W.SaveToFile(R, FileName);
        FailNotRaised('ELandrixEInvoiceError');
      except
        on ELandrixEInvoiceError do ;
      end;
      L.LoadFromFile(FileName);
      CheckEqualsStr('old', Trim(L.Text), 'existing file kept');
    finally
      L.Free;
      DeleteTestFile(FileName);
    end;
  finally
    S.Free;
    W.Free;
    R.Free;
    V.Free;
  end;
end;

{ The report of a file with the test stylesheet; AHtml: the page. }
function ReportOf(V: TLandrixEInvoiceKositValidator; Reporter: TLandrixEInvoiceKositReporter; const AName: string;
  out AHtml: TLandrixXmlUtf8): Boolean;
var
  R: TLandrixEInvoiceKositValidationResult;
  Doc: TFileStream;
  Report: TLandrixEInvoiceKositReport;
  S: TMemoryStream;
begin
  R := TLandrixEInvoiceKositValidationResult.Create;
  try
    V.Validate(DataDir + AName, R);
    Doc := TFileStream.Create(DataDir + AName, fmOpenRead or fmShareDenyWrite);
    try
      Report := Reporter.CreateReport(R, Doc);
    finally
      Doc.Free;
    end;
    S := TMemoryStream.Create;
    try
      Check(Report.HasHtml, AName + ': HTML');
      Report.SaveHtmlToStream(S);
      AHtml := StreamText(S);
      Result := Report.Accepted;
      S.Clear;
      Report.SaveXmlToStream(S);
      Check(Contains(StreamText(S), 'rep:report'), AName + ': report XML');
    finally
      S.Free;
      Report.Free;
    end;
  finally
    R.Free;
  end;
end;

procedure TestReport;
var
  V, V2: TLandrixEInvoiceKositValidator;
  Reporter: TLandrixEInvoiceKositReporter;
  R: TLandrixEInvoiceKositValidationResult;
  Html: TLandrixXmlUtf8;
begin
  V := NewValidator(True);
  Reporter := TLandrixEInvoiceKositReporter.Create;
  try
    Check(ReportOf(V, Reporter, 'doc-a-5.xml', Html), 'doc-a-5 accepted');
    Check(Contains(Html, '>Test report</'), 'page title');
    Check(Contains(Html, 'class="root">doc</'), 'input-document passed');
    Check(Contains(Html, 'class="scenario">Test A</'), 'scenario on the page');
    Check(not ReportOf(V, Reporter, 'doc-a-150.xml', Html), 'doc-a-150 rejected (fatal)');
    Check(Contains(Html, 'class="assert">T-02</'), 'failed assert on the page');
    { no scenario: noScenarioReport }
    Check(not ReportOf(V, Reporter, 'doc-x-5.xml', Html), 'doc-x-5 rejected');
    Check(Contains(Html, 'class="scenario">none</'), 'no scenario on the page');
    { not well-formed: in:error-message as input-document }
    Check(not ReportOf(V, Reporter, 'doc-broken.xml', Html), 'broken rejected');
    Check(Contains(Html, 'class="root">error-message</'), 'error-message passed');
    { a Schematron step cut at its limit: no report (the report stylesheets
      would judge the kept results only) }
    V2 := NewValidator(True);
    try
      V2.RuleFiles.Values['test.xsl'] := DataDir + 'many.sch';
      Check(ReportOf(V2, Reporter, 'doc-a-5.xml', Html), 'many results accepted');
      V2.MaxSchematronResults := 1;
      R := TLandrixEInvoiceKositValidationResult.Create;
      try
        V2.Validate(DataDir + 'doc-a-5.xml', R);
        try
          Reporter.CreateReport(R, nil).Free;
          FailNotRaised('ELandrixEInvoiceError');
        except
          on ELandrixEInvoiceError do ;
        end;
      finally
        R.Free;
      end;
    finally
      V2.Free;
    end;
    V2 := NewValidator(True);
    try
      V2.RuleFiles.Values['test.xsl'] := DataDir + 'dynamic.sch';
      V2.MaxSchematronResults := 1;
      R := TLandrixEInvoiceKositValidationResult.Create;
      try
        V2.Validate(DataDir + 'doc-a-5.xml', R);
        try
          Reporter.CreateReport(R, nil).Free;
          FailNotRaised('ELandrixEInvoiceError');
        except
          on ELandrixEInvoiceError do ;
        end;
      finally
        R.Free;
      end;
    finally
      V2.Free;
    end;
    { without KeepSvrl: refused }
    V.KeepSvrl := False;
    R := TLandrixEInvoiceKositValidationResult.Create;
    try
      V.Validate(DataDir + 'doc-a-5.xml', R);
      try
        Reporter.CreateReport(R, nil).Free;
        FailNotRaised('ELandrixEInvoiceError');
      except
        on ELandrixEInvoiceError do ;
      end;
    finally
      R.Free;
    end;
  finally
    Reporter.Free;
    V.Free;
  end;
end;

procedure TestReportValidation;
var
  V: TLandrixEInvoiceKositValidator;
  DV: TLandrixEInvoiceDocumentValidator;
  DocResult: TLandrixEInvoiceDocumentValidation;
  Reporter: TLandrixEInvoiceKositReporter;
  Report: TLandrixEInvoiceKositReport;
  F: TFileStream;
  S: TMemoryStream;
begin
  V := NewValidator(True);
  DV := TLandrixEInvoiceDocumentValidator.Create;
  DocResult := TLandrixEInvoiceDocumentValidation.Create;
  Reporter := TLandrixEInvoiceKositReporter.Create;
  S := TMemoryStream.Create;
  try
    DV.Options.Configuration := V;
    DV.Options.ModelCheck := False;
    F := TFileStream.Create(DataDir + 'doc-a-5.xml', fmOpenRead or fmShareDenyWrite);
    try
      DV.ValidateStream(F, DocResult);
      CheckEqualsInt64(F.Size, DocResult.InvoiceXml.Size, 'InvoiceXml');
    finally
      F.Free;
    end;
    Check(DocResult.Kosit <> nil, 'Kosit kept');
    CheckEqualsStr('Test A', string(DocResult.Kosit.ScenarioName), 'Kosit scenario');
    CheckEqualsStr('', string(DocResult.Kosit.DocumentReference), 'no reference for a stream');
    CheckEqualsStr('r2EoX9meaTbrD16F2MTgrIdxyeuXXQH54qLk6LMAfaI=', string(DocResult.Kosit.DocumentHash), 'hash');
    Report := Reporter.CreateReport(DocResult);
    try
      Check(Report.Accepted, 'accepted');
      Report.SaveHtmlToStream(S);
      Check(Contains(StreamText(S), 'class="root">doc</'), 'the invoice XML passed');
    finally
      Report.Free;
    end;
    DocResult.Clear;
    Check(DocResult.Kosit = nil, 'cleared Kosit');
    Check(DocResult.InvoiceXml = nil, 'cleared InvoiceXml');
    try
      Reporter.CreateReport(DocResult).Free;
      FailNotRaised('ELandrixEInvoiceError');
    except
      on ELandrixEInvoiceError do ;
    end;
  finally
    S.Free;
    Reporter.Free;
    DocResult.Free;
    DV.Free;
    V.Free;
  end;
end;

function VisualizationFolder: string;
begin
  Result := RepositoryRoot + 'addons' + PathDelim + 'kosit' + PathDelim + 'xrechnung-visualization' + PathDelim +
    'xsl';
  if not FileExists(Result + PathDelim + 'xrechnung-html.xsl') then
    Result := RepositoryRoot + 'addons' + PathDelim + 'java-tools' + PathDelim + 'xrechnung-visualization' +
      PathDelim + 'xsl';
  if not FileExists(Result + PathDelim + 'xrechnung-html.xsl') then
    Result := '';
end;

{ A UBL invoice with one supporting document: reference, file name and
  external location as given. }
function UblWithAttachment(const ARef, AFileName, AUri, ADescription: TLandrixXmlUtf8): TMemoryStream;
var
  X: TLandrixXmlUtf8;
begin
  X := '<?xml version="1.0" encoding="UTF-8"?>' +
    '<Invoice xmlns="urn:oasis:names:specification:ubl:schema:xsd:Invoice-2" ' +
    'xmlns:cac="urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2" ' +
    'xmlns:cbc="urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2">' +
    '<cbc:CustomizationID>urn:cen.eu:en16931:2017#compliant#urn:xeinkauf.de:kosit:xrechnung_3.0</cbc:CustomizationID>' +
    '<cbc:ID>1</cbc:ID><cbc:IssueDate>2026-01-01</cbc:IssueDate><cbc:InvoiceTypeCode>380</cbc:InvoiceTypeCode>' +
    '<cbc:DocumentCurrencyCode>EUR</cbc:DocumentCurrencyCode>' +
    '<cac:AdditionalDocumentReference><cbc:ID>' + ARef + '</cbc:ID>' +
    '<cbc:DocumentDescription>' + ADescription + '</cbc:DocumentDescription><cac:Attachment>' +
    '<cbc:EmbeddedDocumentBinaryObject mimeCode="text/plain" filename="' + AFileName + '">QQ==' +
    '</cbc:EmbeddedDocumentBinaryObject><cac:ExternalReference><cbc:URI>' + AUri + '</cbc:URI>' +
    '</cac:ExternalReference></cac:Attachment></cac:AdditionalDocumentReference></Invoice>';
  Result := TMemoryStream.Create;
  Result.WriteBuffer(PAnsiChar(X)^, Length(X));
  Result.Position := 0;
end;

{ The page in lower case (ASCII letters only), byte for byte. }
function LowerPage(const AText: TLandrixXmlUtf8): AnsiString;
var
  I: Integer;
begin
  Result := '';
  SetLength(Result, Length(AText));
  for I := 1 to Length(AText) do
    if (AText[I] >= 'A') and (AText[I] <= 'Z') then
      Result[I] := AnsiChar(Ord(AText[I]) + 32)
    else
      Result[I] := AnsiChar(AText[I]);
end;

{ True if every onclick="..." of the page (the name in any case) is
  'return false', show(this) or exactly downloadData('...') with an argument free of
  quotes, backslashes and '&', and ADownloads of them are downloadData
  calls. }
function OnClicksSafe(const AText: TLandrixXmlUtf8; ADownloads: Integer): Boolean;
const
  Attr = 'onclick="';
  Head = 'downloadData(''';
var
  L: AnsiString;
  Value: TLandrixXmlUtf8;
  I, J, K, Downloads: Integer;
begin
  Result := False;
  L := LowerPage(AText);
  Downloads := 0;
  I := 1;
  while I + Length(Attr) <= Length(L) do
  begin
    if Copy(L, I, Length(Attr)) <> Attr then
    begin
      Inc(I);
      Continue;
    end;
    J := I + Length(Attr);
    K := J;
    while (K <= Length(L)) and (L[K] <> '"') do
      Inc(K);
    if K > Length(L) then
      Exit;
    Value := Copy(AText, J, K - J);
    if (Value <> 'return false') and (Value <> 'show(this)') and (Value <> 'show(this);') then
    begin
      if (Copy(Value, 1, Length(Head)) <> Head) or (Copy(Value, Length(Value) - 1, 2) <> ''')') or
        (Length(Value) < Length(Head) + 2) then
        Exit;
      for J := Length(Head) + 1 to Length(Value) - 2 do
        if (Value[J] = '''') or (Value[J] = '\') or (Value[J] = '&') then
          Exit;
      Inc(Downloads);
    end;
    I := K + 1;
  end;
  Result := Downloads = ADownloads;
end;

{ The test stylesheet in tests/data/validator/viz-filter copies the content
  of /page: the filter sees exactly the page ABody gives. }
function FilteredPage(AViz: TLandrixEInvoiceKositVisualizer; const ABody: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  Xr, S: TMemoryStream;
  X: TLandrixXmlUtf8;
begin
  X := '<?xml version="1.0" encoding="UTF-8"?><page>' + ABody + '</page>';
  Xr := TMemoryStream.Create;
  S := TMemoryStream.Create;
  try
    Xr.WriteBuffer(PAnsiChar(X)^, Length(X));
    Xr.Position := 0;
    AViz.WriteHtmlFromXr(Xr, S);
    Result := StreamText(S);
  finally
    S.Free;
    Xr.Free;
  end;
end;

{ The output filter on pages a KoSIT stylesheet could write if it passed
  values of the sender into a link or a download handler. }
procedure TestVisualizationFilter;
var
  Viz: TLandrixEInvoiceKositVisualizer;
  Page: TLandrixXmlUtf8;
begin
  Viz := TLandrixEInvoiceKositVisualizer.Create;
  try
    Viz.Folder := DataDir + 'viz-filter';
    Page := FilteredPage(Viz, '<a id="a" href="javascript:alert(1)">x</a>');
    Check(Contains(Page, 'id="a" href="#"'), 'javascript: link');
    Page := FilteredPage(Viz, '<a id="a" href="JavaScript:alert(1)">x</a>');
    Check(Contains(Page, 'id="a" href="#"'), 'JavaScript: link');
    Page := FilteredPage(Viz, '<a id="a" href="java&#10;script:alert(1)">x</a>');
    Check(Contains(Page, 'id="a" href="#"'), 'scheme with a line break');
    Page := FilteredPage(Viz, '<a id="a" href="ht&#10;tps://example.org/">x</a>');
    Check(not Contains(Page, 'id="a" href="#"') and Contains(Page, 'example.org'),
      'https with a line break kept');
    Page := FilteredPage(Viz, '<a id="a" href="data:text/html,x">x</a>');
    Check(Contains(Page, 'id="a" href="#"'), 'data: link');
    Page := FilteredPage(Viz, '<a id="a" href="https://example.org/a?b=c">x</a>');
    Check(Contains(Page, 'href="https://example.org/a?b=c"'), 'https link kept');
    Page := FilteredPage(Viz, '<a id="a" href="#download-x">x</a>');
    Check(Contains(Page, 'href="#download-x"'), 'fragment kept');
    Page := FilteredPage(Viz, '<a id="a" href="#d" onClick="downloadData(''x'', ''y'', ''z'')">x</a>');
    Check(Contains(Page, 'onClick="return false"'), 'three arguments');
    Page := FilteredPage(Viz, '<a id="a" href="#d" onClick="downloadData(''x'');alert(1)">x</a>');
    Check(Contains(Page, 'onClick="return false"'), 'code after the call');
    Page := FilteredPage(Viz, '<a id="a" href="#d" onClick="downloadData(''x\'')">x</a>');
    Check(Contains(Page, 'onClick="return false"'), 'backslash in the argument');
    Page := FilteredPage(Viz, '<a id="a" href="#d" onClick="downloadData(''download-x'')">x</a>');
    Check(Contains(Page, 'onClick="downloadData(''download-x'')"'), 'download handler kept');
    Check(OnClicksSafe(Page, 1), 'download handler counted');
    Page := FilteredPage(Viz, '<div onclick="show(this)">x</div>');
    Check(Contains(Page, 'onclick="show(this)"'), 'other handler kept');
    { an apostrophe in a text node does not hide the attribute after it }
    Page := FilteredPage(Viz, '<p>it''s href=''x</p><a id="a" href="javascript:alert(1)">x</a>');
    Check(Contains(Page, 'id="a" href="#"'), 'link after a text node');
    { a comment is copied unchanged }
    Page := FilteredPage(Viz, '<!-- <a href="javascript:c"> --><a id="a" href="javascript:alert(1)">x</a>');
    Check(Contains(Page, '<!-- <a href="javascript:c"> -->'), 'comment kept');
    Check(Contains(Page, 'id="a" href="#"'), 'link after a comment');
  finally
    Viz.Free;
  end;
end;

procedure TestVisualization;
var
  Viz: TLandrixEInvoiceKositVisualizer;
  Doc: TFileStream;
  S, Crafted: TMemoryStream;
  Text: TLandrixXmlUtf8;
begin
  if VisualizationFolder = '' then
  begin
    Skip('no XRechnung visualization (addons/kosit/install-kosit.ps1)');
    Exit;
  end;
  if not FileExists(RepositoryRoot + 'tests' + PathDelim + 'data' + PathDelim + 'local' + PathDelim + 'kosit' +
    PathDelim + 'instances' + PathDelim + 'standard_01.01a-INVOICE_ubl.xml') then
  begin
    Skip('no tests/data/local/kosit (tools/testdata/sync-local.py)');
    Exit;
  end;
  Viz := TLandrixEInvoiceKositVisualizer.Create;
  S := TMemoryStream.Create;
  try
    Viz.Folder := VisualizationFolder;
    Doc := TFileStream.Create(RepositoryRoot + 'tests' + PathDelim + 'data' + PathDelim + 'local' + PathDelim +
      'kosit' + PathDelim + 'instances' + PathDelim + 'standard_01.01a-INVOICE_ubl.xml', fmOpenRead or fmShareDenyWrite);
    try
      Viz.WriteXr(Doc, S);
      Text := StreamText(S);
      Check(Contains(Text, 'xr:invoice') or Contains(Text, ':Invoice'), 'XR');
      S.Clear;
      Doc.Position := 0;
      Viz.WriteHtml(Doc, S);
      Text := StreamText(S);
      Check(Contains(Text, '<html'), 'HTML');
      Check(Contains(Text, 'Rechnungsnummer') and not Contains(Text, 'Invoice number'), 'German page');
      S.Clear;
      Doc.Position := 0;
      Viz.Language := eln_English;
      Viz.WriteHtml(Doc, S);
      Text := StreamText(S);
      Check(Contains(Text, 'Invoice number') and not Contains(Text, 'Rechnungsnummer'), 'English page');
    finally
      Doc.Free;
    end;
    { values of the sender in active content: the script must not survive }
    Crafted := UblWithAttachment('ref-1', 'x'');alert(1);(''', 'javascript:alert(2)', 'text');
    try
      S.Clear;
      Viz.WriteHtml(Crafted, S);
      Text := StreamText(S);
      Check(not Contains(Text, 'href="javascript:'), 'no javascript: link');
      Check(OnClicksSafe(Text, 1), 'no script in onClick');
    finally
      Crafted.Free;
    end;
    { an apostrophe in a text node must not make the filter skip the
      attributes after it }
    Crafted := UblWithAttachment('x'', alert(1), ''', 'a.txt', 'javascript:alert(2)', 'blah href=''');
    try
      S.Clear;
      Viz.WriteHtml(Crafted, S);
      Text := StreamText(S);
      Check(not Contains(Text, 'href="javascript:'), 'text node: no javascript: link');
      Check(OnClicksSafe(Text, 1), 'text node: no script in onClick');
    finally
      Crafted.Free;
    end;
    Crafted := UblWithAttachment('ref-1', 'a.txt', 'https://example.org/a', 'text');
    try
      S.Clear;
      Viz.WriteHtml(Crafted, S);
      Text := StreamText(S);
      Check(Contains(Text, 'href="https://example.org/a"'), 'https link kept');
      Check(Contains(Text, 'downloadData('''), 'download link kept');
      Check(not Contains(Text, 'return false'), 'nothing neutralized');
      Check(OnClicksSafe(Text, 1), 'the download link is safe');
    finally
      Crafted.Free;
    end;
    { not an invoice }
    Doc := TFileStream.Create(DataDir + 'doc-a-5.xml', fmOpenRead or fmShareDenyWrite);
    try
      try
        Viz.WriteHtml(Doc, S);
        FailNotRaised('ELandrixEInvoiceError');
      except
        on ELandrixEInvoiceError do ;
      end;
    finally
      Doc.Free;
    end;
  finally
    S.Free;
    Viz.Free;
  end;
end;

procedure Register;
begin
  RegisterTest('Kosit.Result', TestResult);
  RegisterTest('Kosit.ReportInput', TestReportInput);
  RegisterTest('Kosit.Report', TestReport);
  RegisterTest('Kosit.ReportValidation', TestReportValidation);
  RegisterTest('Kosit.Visualization', TestVisualization);
  RegisterTest('Kosit.VisualizationFilter', TestVisualizationFilter);
end;

end.
