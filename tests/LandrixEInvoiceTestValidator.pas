{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ Tests for LandrixEInvoiceValidator. Validator.Scenarios,
  Validator.Configuration and Validator.WithoutAcceptMatch use the small
  configurations in tests/data/validator/ (scenario choice, customLevel,
  fallback, the steps, the refused configurations and the verdict of a
  scenario without acceptMatch); Validator.Stream checks that ValidateStream
  gives what Validate gives on the file. Validator.KositSuite runs the KoSIT
  XRechnung test suite 2026-08-31 with the configuration of
  addons/java-tools and compares the result with tests/data/kosit-expected.txt,
  which tools/kosit/kosit-oracle.py --update writes after the KoSIT
  validator agreed; it is skipped without tests/data/local/kosit/ (see
  tools/testdata/sync-local.py) or without the configuration.
  Validator.Outputs, registered last (RegisterLast), checks every XRechnung
  file the run wrote (*-ubl-30x.xml and *-cii-30x.xml in cross/, cases/ and
  sweep/ next to the program) with that configuration: each must be
  accepted. Validator.EN16931Outputs, registered last too, does the same for
  the plain EN 16931 files (*-ubl-en16931.xml) with the EN 16931 1.3.17
  configuration of addons/java-tools (its own Schematron source mapped to
  the XSLT step); skipped without it. Validator.PeppolOutputs does the same for
  the Peppol BIS files (*-peppol.xml) with the Peppol BIS configuration of
  addons/java-tools and the Peppol schematron of tests/data/local/kosit/peppol.
  Validator.ZugferdOutputs, registered last as well, checks the ZUGFeRD
  files (*-cii*-25.xml) with the ZUGFeRD 2.6 configuration of
  addons/java-tools, whose Schematron sources are compiled (ZugferdRuleMap,
  paths below its Schema/factur-x-1.10 folder); skipped without that configuration.
  Validation.Xml checks LandrixEInvoiceValidation with the small configuration
  (verdict from KoSIT, reading, the predicted findings of the own rule check
  on a generated XRechnung; without a configuration no verdict);
  Validation.KositSuite runs it over the KoSIT test
  suite (same verdict and KoSIT findings as the engine, every instance read
  and checked), skipped like Validator.KositSuite. }

unit LandrixEInvoiceTestValidator;

{$I LandrixEInvoice.inc}

interface

procedure Register;
{ Validator.Outputs; register it after the tests that write the outputs. }
procedure RegisterLast;

implementation

uses
  SysUtils,
  Classes,
  LandrixXmlBase,
  LandrixEInvoiceTypes,
  LandrixEInvoiceCodes,
  LandrixEInvoiceDiagnostics,
  LandrixEInvoiceSpecs,
  LandrixEInvoiceInvoice,
  LandrixEInvoice,
  LandrixEInvoiceValidator,
  LandrixEInvoiceValidation,
  LandrixEInvoiceValidationReport,
  LandrixEInvoiceValidationHtml,
  LandrixEInvoiceReportHtml,
  LandrixEInvoicePdfObjects,
  LandrixEInvoicePdfCheck,
  LandrixEInvoiceAdvisory,
  LandrixEInvoiceVatRelevance,
  LandrixEInvoiceTestFramework,
  LandrixEInvoiceTestCheck,
  LandrixEInvoiceTestPdf,
  LandrixEInvoiceTestValidationReport;

function DataDir: string;
begin
  Result := RepositoryRoot + 'tests' + PathDelim + 'data' + PathDelim + 'validator' + PathDelim;
end;

function NewValidator: TLandrixEInvoiceKositValidator;
begin
  Result := TLandrixEInvoiceKositValidator.Create;
  try
    Result.LoadConfiguration(DataDir + 'scenarios.xml');
    Result.RuleFiles.Values['test.xsl'] := DataDir + 'test.sch';
  except
    Result.Free;
    raise;
  end;
end;

{ the codes with their effective level, e.g. 'T-02:warning' }
function Codes(R: TLandrixEInvoiceKositValidationResult): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to R.MessageCount - 1 do
  begin
    if Result <> '' then
      Result := Result + ' ';
    Result := Result + string(R[I].Code) + ':' + string(LandrixEInvoiceValidationLevelText(R[I].EffectiveLevel));
  end;
end;

procedure CheckDoc(V: TLandrixEInvoiceKositValidator; const AName, AScenario: string; AMatches: Integer;
  AAccepted: Boolean; const ACodes: string);
var
  R: TLandrixEInvoiceKositValidationResult;
begin
  R := TLandrixEInvoiceKositValidationResult.Create;
  try
    CheckEquals(Ord(AAccepted), Ord(V.Validate(DataDir + AName, R)), AName + ': verdict');
    CheckEquals(Ord(AAccepted), Ord(R.Accepted), AName + ': Accepted');
    CheckEqualsStr(AScenario, string(R.ScenarioName), AName + ': scenario');
    CheckEquals(AMatches, R.MatchCount, AName + ': matches');
    CheckEqualsStr(ACodes, Codes(R), AName + ': messages');
  finally
    R.Free;
  end;
end;

procedure TestScenarios;
var
  V: TLandrixEInvoiceKositValidator;
  R: TLandrixEInvoiceKositValidationResult;
begin
  V := NewValidator;
  try
    CheckEqualsStr('Test configuration', string(V.Name), 'configuration name');
    CheckEquals(2, V.ScenarioCount, 'scenarios');
    CheckEquals(1, V.Scenarios[0].SchematronCount, 'Schematron steps of Test A');
    CheckDoc(V, 'doc-a-5.xml', 'Test A', 1, True, '');
    CheckDoc(V, 'doc-a-7.xml', 'Test A', 1, True, 'T-03:information');
    CheckDoc(V, 'doc-a-150.xml', 'Test A', 1, True, 'T-02:warning');
    CheckDoc(V, 'doc-a-13.xml', 'Test A', 1, False, 'T-04:error');
    CheckDoc(V, 'doc-a-0.xml', 'Test A', 1, False, 'T-01:error');
    CheckDoc(V, 'doc-a-42.xml', 'Test A', 1, False, 'UNSPECIFIC:error');
    CheckDoc(V, 'doc-f-5.xml', 'Test fallback', 1, False, '');
    { both scenarios match: none is chosen, as KoSIT does }
    CheckDoc(V, 'doc-b-5.xml', '', 2, False, '');
    CheckDoc(V, 'doc-x-5.xml', '', 0, False, '');
    CheckDoc(V, 'doc-broken.xml', '', 0, False, 'generic-error:error');
    R := TLandrixEInvoiceKositValidationResult.Create;
    try
      V.Validate(DataDir + 'doc-a-150.xml', R);
      CheckEquals(1, R.MessageCount, 'one message');
      CheckEquals(Ord(evl_Error), Ord(R[0].Level), 'fatal is error');
      CheckEquals(Ord(evs_Schematron), Ord(R[0].Step), 'Schematron step');
      CheckEquals(1, R[0].StepIndex, 'first step');
      CheckEqualsStr('fatal', string(R[0].Flag), 'flag');
      CheckEqualsStr('/Q{urn:landrix:test:validator}doc[1]', string(R[0].Location), 'location');
      CheckEqualsStr('v is below 100', string(R[0].Text), 'text');
      { an XML schema error stops before the Schematron steps }
      V.Validate(DataDir + 'doc-a-abc.xml', R);
      Check(not R.Accepted, 'abc rejected');
      Check(not R.XmlSchemaValid, 'abc not schema-valid');
      Check(R.MessageCount > 0, 'abc schema messages');
      CheckEquals(Ord(evs_XmlSchema), Ord(R[0].Step), 'abc schema step');
      CheckEqualsStr('cvc-datatype-valid.1.2.1', string(R[0].Code), 'abc code');
      CheckEquals(2, R[0].Line, 'abc line');
    finally
      R.Free;
    end;
  finally
    V.Free;
  end;
end;

procedure TestWithoutAcceptMatch;
var
  V: TLandrixEInvoiceKositValidator;
begin
  V := TLandrixEInvoiceKositValidator.Create;
  try
    V.LoadConfiguration(DataDir + 'scenarios-no-accept.xml');
    V.RuleFiles.Values['test.xsl'] := DataDir + 'test.sch';
    CheckDoc(V, 'doc-a-5.xml', 'Test N', 1, True, '');
    { a successful report is no failed assert }
    CheckDoc(V, 'doc-a-7.xml', 'Test N', 1, True, 'T-03:information');
    { as KoSIT without acceptMatch: any failed assert rejects, whatever its
      level and customLevel }
    CheckDoc(V, 'doc-a-150.xml', 'Test N', 1, False, 'T-02:warning');
    CheckDoc(V, 'doc-a-13.xml', 'Test N', 1, False, 'T-04:warning');
    CheckDoc(V, 'doc-a-abc.xml', 'Test N', 1, False, 'cvc-datatype-valid.1.2.1:error cvc-type.3.1.3:error');
    CheckDoc(V, 'doc-x-5.xml', '', 0, False, '');
  finally
    V.Free;
  end;
end;

procedure TestConfiguration;
var
  V: TLandrixEInvoiceKositValidator;
  R: TLandrixEInvoiceKositValidationResult;
begin
  V := TLandrixEInvoiceKositValidator.Create;
  try
    try
      V.LoadConfiguration(DataDir + 'scenarios-other-accept.xml');
      FailNotRaised('ELandrixEInvoiceError');
    except
      on ELandrixEInvoiceError do ;
    end;
    CheckEquals(0, V.ScenarioCount, 'no scenario after a refused configuration');
    V.LoadConfiguration(DataDir + 'scenarios.xml');
    R := TLandrixEInvoiceKositValidationResult.Create;
    try
      try
        V.Validate(DataDir + 'doc-a-5.xml', R);
        FailNotRaised('ELandrixEInvoiceError');
      except
        on ELandrixEInvoiceError do ;
      end;
    finally
      R.Free;
    end;
  finally
    V.Free;
  end;
end;

{ --- KoSIT test suite ------------------------------------------------------ }

const
  KositRuleMap: array[0..3, 0..1] of string = (
    ('EN16931-UBL-validation.xsl', 'en16931-ubl.xml'),
    ('EN16931-CII-validation.xsl', 'en16931-cii.xml'),
    ('XRechnung-UBL-validation.xsl', 'xrechnung-ubl.xml'),
    ('XRechnung-CII-validation.xsl', 'xrechnung-cii.xml'));
  StepNames: array[TLandrixEInvoiceValidationStep] of string = ('wf', 'xsd', 'sch');

function Ascii(const S: TLandrixEInvoiceString): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do
    if (Ord(S[I]) >= 32) and (Ord(S[I]) < 127) then
      Result := Result + Char(Ord(S[I]))
    else
      Result := Result + '?';
end;

{ the lines tools/kosit/ValidatorProbe.dpr prints for one file }
procedure AddResultLines(Lines: TStrings; const AName: string; R: TLandrixEInvoiceKositValidationResult);
var
  I: Integer;
  M: TLandrixEInvoiceValidationMessage;
  Step: string;
begin
  Lines.Add('## ' + AName);
  if R.ScenarioName = '' then
  begin
    Lines.Add('scenario none');
    Lines.Add('xsd skipped');
  end
  else
  begin
    Lines.Add('scenario ' + Ascii(R.ScenarioName) + ' (matches ' + IntToStr(R.MatchCount) + ')');
    if R.XmlSchemaValid then
      Lines.Add('xsd valid')
    else
      Lines.Add('xsd invalid');
  end;
  for I := 0 to R.MessageCount - 1 do
  begin
    M := R[I];
    Step := StepNames[M.Step];
    if M.Step = evs_Schematron then
      Step := Step + IntToStr(M.StepIndex);
    Lines.Add('msg ' + Step + ' ' + Ascii(M.Code) + ' ' + Ascii(LandrixEInvoiceValidationLevelText(M.Level)) + ' ' +
      Ascii(LandrixEInvoiceValidationLevelText(M.EffectiveLevel)) + ' ' + IntToStr(M.Line) + ':' +
      IntToStr(M.Column) + ' ' + Ascii(M.Location));
  end;
  if R.ProcessingError <> '' then
    Lines.Add('processing-error ' + Ascii(R.ProcessingError));
  if R.Accepted then
    Lines.Add('accepted')
  else
    Lines.Add('rejected');
end;

{ S without loss: characters outside printable ASCII as #hex }
function Lossless(const S: TLandrixEInvoiceString): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do
    if (Ord(S[I]) >= 32) and (Ord(S[I]) < 127) and (S[I] <> '#') then
      Result := Result + Char(Ord(S[I]))
    else
      Result := Result + '#' + IntToHex(Ord(S[I]), 4);
end;

{ the message texts, one line each, for comparisons beyond AddResultLines }
procedure AddTexts(Lines: TStrings; R: TLandrixEInvoiceKositValidationResult);
var
  I: Integer;
begin
  for I := 0 to R.MessageCount - 1 do
    Lines.Add('text ' + Lossless(R[I].Text));
end;

{ ValidateStream on the file AFileName behind the bytes 'junk', read from the
  position after them }
function ValidateFromStream(V: TLandrixEInvoiceKositValidator; const AFileName: string;
  R: TLandrixEInvoiceKositValidationResult): Boolean;
var
  S: TMemoryStream;
  F: TFileStream;
begin
  S := TMemoryStream.Create;
  try
    S.WriteBuffer(PAnsiChar(AnsiString('junk'))^, 4);
    F := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
    try
      S.CopyFrom(F, 0);
    finally
      F.Free;
    end;
    S.Position := 4;
    Result := V.ValidateStream(S, R);
  finally
    S.Free;
  end;
end;

{ ValidateStream gives exactly what Validate gives: scenario, schema result,
  every message with its position, verdict. }
procedure TestStream;
const
  Docs: array[0..10] of string = ('doc-a-0.xml', 'doc-a-13.xml', 'doc-a-150.xml', 'doc-a-42.xml', 'doc-a-5.xml',
    'doc-a-7.xml', 'doc-a-abc.xml', 'doc-b-5.xml', 'doc-broken.xml', 'doc-f-5.xml', 'doc-x-5.xml');
var
  V: TLandrixEInvoiceKositValidator;
  R: TLandrixEInvoiceKositValidationResult;
  FromFile, FromStream: TStringList;
  S: TMemoryStream;
  I: Integer;
begin
  V := NewValidator;
  R := TLandrixEInvoiceKositValidationResult.Create;
  FromFile := TStringList.Create;
  FromStream := TStringList.Create;
  try
    for I := Low(Docs) to High(Docs) do
    begin
      FromFile.Clear;
      FromStream.Clear;
      V.Validate(DataDir + Docs[I], R);
      AddResultLines(FromFile, Docs[I], R);
      AddTexts(FromFile, R);
      ValidateFromStream(V, DataDir + Docs[I], R);
      AddResultLines(FromStream, Docs[I], R);
      AddTexts(FromStream, R);
      CheckEqualsStr(FromFile.Text, FromStream.Text, Docs[I] + ': stream as file');
    end;
    { an empty stream and no stream: not well-formed, no exception }
    S := TMemoryStream.Create;
    try
      Check(not V.ValidateStream(S, R), 'empty stream rejected');
      CheckEquals(1, R.MessageCount, 'empty stream: one message');
      Check((R.MessageCount = 1) and (R[0].Step = evs_Wellformedness), 'empty stream: well-formedness');
    finally
      S.Free;
    end;
    { a stream at its end holds nothing more, however much is before }
    S := TMemoryStream.Create;
    try
      S.LoadFromFile(DataDir + 'doc-a-5.xml');
      S.Position := S.Size;
      Check(not V.ValidateStream(S, R), 'stream at its end rejected');
      Check((R.MessageCount = 1) and (R[0].Step = evs_Wellformedness), 'stream at its end: well-formedness');
    finally
      S.Free;
    end;
    Check(not V.ValidateStream(nil, R), 'no stream rejected');
    Check((R.MessageCount = 1) and (R[0].Step = evs_Wellformedness), 'no stream: well-formedness');
    { a file that cannot be read: not well-formed, no exception }
    Check(not V.Validate(DataDir + 'no-such-file.xml', R), 'missing file rejected');
    Check((R.MessageCount = 1) and (R[0].Step = evs_Wellformedness), 'missing file: well-formedness');
  finally
    FromStream.Free;
    FromFile.Free;
    R.Free;
    V.Free;
  end;
end;

{ the file names of MANIFEST.txt ("sha256  name" per line), sorted }
function ManifestNames(const AFile: string): TStringList;
var
  Raw: TStringList;
  I, P: Integer;
begin
  Result := TStringList.Create;
  Raw := TStringList.Create;
  try
    Raw.LoadFromFile(AFile);
    for I := 0 to Raw.Count - 1 do
    begin
      P := Pos('  ', Raw[I]);
      if P > 0 then
        Result.Add(Copy(Raw[I], P + 2, MaxInt));
    end;
  finally
    Raw.Free;
  end;
  Result.Sort;
end;

function KositLocal: string;
begin
  Result := RepositoryRoot + 'tests' + PathDelim + 'data' + PathDelim + 'local' + PathDelim + 'kosit' + PathDelim;
end;

function KositConfig: string;
begin
  Result := RepositoryRoot + 'addons' + PathDelim + 'java-tools' + PathDelim + 'validator-configuration-xrechnung' +
    PathDelim + 'scenarios.xml';
end;

{ the XRechnung configuration with the rule files of tests/data/local/kosit;
  nil if either is missing }
function NewKositValidator: TLandrixEInvoiceKositValidator;
var
  I: Integer;
begin
  Result := nil;
  if not FileExists(KositConfig) or
     not FileExists(KositLocal + 'rules' + PathDelim + 'rules' + PathDelim + KositRuleMap[0, 1]) then
    Exit;
  Result := TLandrixEInvoiceKositValidator.Create;
  try
    Result.LoadConfiguration(KositConfig);
    for I := Low(KositRuleMap) to High(KositRuleMap) do
      Result.RuleFiles.Values[KositRuleMap[I, 0]] := KositLocal + 'rules' + PathDelim + 'rules' + PathDelim +
        KositRuleMap[I, 1];
  except
    Result.Free;
    raise;
  end;
end;

procedure TestKositSuite;
var
  Local, Expected: string;
  V: TLandrixEInvoiceKositValidator;
  R: TLandrixEInvoiceKositValidationResult;
  Names, Actual, Reference, FromStream, FileFull: TStringList;
  I, Accepted: Integer;
begin
  Local := KositLocal;
  Expected := RepositoryRoot + 'tests' + PathDelim + 'data' + PathDelim + 'kosit-expected.txt';
  V := nil;
  if FileExists(Local + 'instances' + PathDelim + 'MANIFEST.txt') then
    V := NewKositValidator;
  if V = nil then
  begin
    Skip('no KoSIT test suite or configuration (tools/testdata/sync-local.py, addons/java-tools)');
    Exit;
  end;
  R := TLandrixEInvoiceKositValidationResult.Create;
  Names := ManifestNames(Local + 'instances' + PathDelim + 'MANIFEST.txt');
  Actual := TStringList.Create;
  Reference := TStringList.Create;
  FromStream := TStringList.Create;
  FileFull := TStringList.Create;
  try
    Accepted := 0;
    for I := 0 to Names.Count - 1 do
    begin
      if V.Validate(Local + 'instances' + PathDelim + Names[I], R) then
        Inc(Accepted);
      AddResultLines(Actual, Names[I], R);
      AddResultLines(FileFull, Names[I], R);
      AddTexts(FileFull, R);
      ValidateFromStream(V, Local + 'instances' + PathDelim + Names[I], R);
      AddResultLines(FromStream, Names[I], R);
      AddTexts(FromStream, R);
    end;
    CheckEqualsStr(FileFull.Text, FromStream.Text, 'ValidateStream gives the same results');
    CheckEquals(86, Names.Count, 'instances');
    CheckEquals(Names.Count, Accepted, 'every instance accepted');
    Reference.LoadFromFile(Expected);
    CheckEquals(Reference.Count, Actual.Count, 'lines of ' + Expected);
    for I := 0 to Reference.Count - 1 do
      if I < Actual.Count then
        CheckEqualsStr(Reference[I], Actual[I], 'line ' + IntToStr(I + 1));
  finally
    FileFull.Free;
    FromStream.Free;
    Reference.Free;
    Actual.Free;
    Names.Free;
    R.Free;
    V.Free;
  end;
end;

function PeppolConfig: string;
begin
  Result := RepositoryRoot + 'addons' + PathDelim + 'java-tools' + PathDelim + 'validator-configuration-bis' +
    PathDelim + 'scenarios.xml';
end;

{ the Peppol BIS configuration with the rules of Peppol BIS Billing 3.1.0:
  CEN-EN16931-UBL.sch (EN 16931 rules 1.3.17) and PEPPOL-EN16931-UBL.sch,
  compiled when loaded; nil if a file is missing }
function NewPeppolValidator: TLandrixEInvoiceKositValidator;
var
  En16931, Peppol: string;
begin
  Result := nil;
  En16931 := KositLocal + 'peppol' + PathDelim + 'CEN-EN16931-UBL.sch';
  Peppol := KositLocal + 'peppol' + PathDelim + 'PEPPOL-EN16931-UBL.sch';
  if not FileExists(PeppolConfig) or not FileExists(En16931) or not FileExists(Peppol) then
    Exit;
  Result := TLandrixEInvoiceKositValidator.Create;
  try
    Result.LoadConfiguration(PeppolConfig);
    Result.RuleFiles.Values['CEN-EN16931-UBL.xslt'] := En16931;
    Result.RuleFiles.Values['PEPPOL-EN16931-UBL.xslt'] := Peppol;
  except
    Result.Free;
    raise;
  end;
end;

{ the codes of the messages with effective level error }
function ErrorCodes(R: TLandrixEInvoiceKositValidationResult): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to R.MessageCount - 1 do
    if R[I].EffectiveLevel = evl_Error then
      Result := Result + ' ' + Ascii(R[I].Code);
  if R.ScenarioName = '' then
    Result := Result + ' (no scenario)'
  else if not R.XmlSchemaValid then
    Result := Result + ' (XML schema)';
  if R.ProcessingError <> '' then
    Result := Result + ' ' + Ascii(R.ProcessingError);
end;

{ the outputs of this run matching APatterns in cross/, cases/ and sweep/
  next to the program must be accepted, those named in AKnown
  (folder/name) rejected; V is freed }
procedure CheckOutputs(V: TLandrixEInvoiceKositValidator; const APatterns, AKnown: array of string;
  const AWhat: string);
const
  Folders: array[0..2] of string = ('cross', 'cases', 'sweep');
var
  R: TLandrixEInvoiceKositValidationResult;
  SR: TSearchRec;
  Dir, Name: string;
  I, J, K, Files: Integer;
  Known: Boolean;
begin
  R := TLandrixEInvoiceKositValidationResult.Create;
  try
    Files := 0;
    for I := Low(Folders) to High(Folders) do
    begin
      Dir := ExtractFilePath(ParamStr(0)) + Folders[I] + PathDelim;
      for K := 0 to Integer(High(APatterns)) do
        if FindFirst(Dir + APatterns[K], faAnyFile, SR) = 0 then
          try
            repeat
              Inc(Files);
              Name := Folders[I] + '/' + SR.Name;
              Known := False;
              for J := 0 to Integer(High(AKnown)) do
                if AKnown[J] = Name then
                  Known := True;
              if Known then
                Check(not V.Validate(Dir + SR.Name, R), Name + ': known rejection, now accepted')
              else
                Check(V.Validate(Dir + SR.Name, R), Name + ':' + ErrorCodes(R));
            until FindNext(SR) <> 0;
          finally
            FindClose(SR);
          end;
    end;
    if Files = 0 then
      Skip('no ' + AWhat + ' output of this run');
  finally
    R.Free;
    V.Free;
  end;
end;

procedure TestOutputs;
var
  V: TLandrixEInvoiceKositValidator;
begin
  V := NewKositValidator;
  if V = nil then
    Skip('no KoSIT configuration or rule files (addons/java-tools, tools/testdata/sync-local.py)')
  else
    { no known rejection ('' names no file) }
    CheckOutputs(V, ['*-ubl-30x.xml', '*-cii-30x.xml'], [''], 'XRechnung');
end;

{ the EN 16931 configuration with its own Schematron source; nil if the
  configuration or the source is missing }
function NewEN16931Validator: TLandrixEInvoiceKositValidator;
var
  Dir, Sch: string;
begin
  Result := nil;
  Dir := RepositoryRoot + 'addons' + PathDelim + 'java-tools' + PathDelim + 'validator-configuration-en16931' +
    PathDelim;
  Sch := Dir + 'resources' + PathDelim + 'en16931' + PathDelim + '1.3.17' + PathDelim + 'schematron' + PathDelim +
    'EN16931-UBL-validation-preprocessed.sch';
  if not FileExists(Dir + 'scenarios.xml') or not FileExists(Sch) then
    Exit;
  Result := TLandrixEInvoiceKositValidator.Create;
  try
    Result.LoadConfiguration(Dir + 'scenarios.xml');
    Result.RuleFiles.Values['EN16931-UBL-validation.xslt'] := Sch;
  except
    Result.Free;
    raise;
  end;
end;

procedure TestEN16931Outputs;
var
  V: TLandrixEInvoiceKositValidator;
begin
  V := NewEN16931Validator;
  if V = nil then
    Skip('no EN 16931 1.3.17 configuration (addons/java-tools)')
  else
    { no known rejection ('' names no file) }
    CheckOutputs(V, ['*-ubl-en16931.xml'], [''], 'EN 16931');
end;

const
  { the Schematron step of each profile (a wrapper XSLT of the configuration
    importing the profile's XSLT) and the source of that XSLT }
  ZugferdRuleMap: array[0..4, 0..1] of string = (
    ('Factur-X-1.10_MINIMUM.xslt', '0_Factur-X_1.10.0_MINIMUM/FACTUR-X_MINIMUM.sch'),
    ('Factur-X-1.10_BASICWL.xslt', '1_Factur-X_1.10.0_BASICWL/FACTUR-X_BASIC-WL.sch'),
    ('Factur-X-1.10_BASIC.xslt', '2_Factur-X_1.10.0_BASIC/FACTUR-X_BASIC.sch'),
    ('Factur-X-1.10_EN16931.xslt', '3_Factur-X_1.10.0_EN16931/FACTUR-X_EN16931.sch'),
    ('Factur-X-1.10_EXTENDED.xslt', '4_Factur-X_1.10.0_EXTENDED/FACTUR-X_EXTENDED.sch'));

{ the ZUGFeRD configuration with its own Schematron sources; nil if the
  configuration or a source is missing (e.g. another version installed) }
function NewZugferdValidator: TLandrixEInvoiceKositValidator;
var
  Dir, Schema: string;
  I: Integer;
begin
  Result := nil;
  Dir := RepositoryRoot + 'addons' + PathDelim + 'java-tools' + PathDelim + 'validator-configuration-zugferd' +
    PathDelim;
  Schema := Dir + 'Schema' + PathDelim + 'factur-x-1.10' + PathDelim;
  if not FileExists(Dir + 'scenarios.xml') then
    Exit;
  for I := Low(ZugferdRuleMap) to High(ZugferdRuleMap) do
    if not FileExists(Schema + StringReplace(ZugferdRuleMap[I, 1], '/', PathDelim, [rfReplaceAll])) then
      Exit;
  Result := TLandrixEInvoiceKositValidator.Create;
  try
    Result.LoadConfiguration(Dir + 'scenarios.xml');
    for I := Low(ZugferdRuleMap) to High(ZugferdRuleMap) do
      Result.RuleFiles.Values[ZugferdRuleMap[I, 0]] := Schema +
        StringReplace(ZugferdRuleMap[I, 1], '/', PathDelim, [rfReplaceAll]);
  except
    Result.Free;
    raise;
  end;
end;

procedure TestZugferdOutputs;
var
  V: TLandrixEInvoiceKositValidator;
begin
  V := NewZugferdValidator;
  if V = nil then
    Skip('no ZUGFeRD 2.6 configuration (addons/java-tools)')
  else
    { no known rejection ('' names no file) }
    CheckOutputs(V, ['*-cii*-25.xml'], [''], 'ZUGFeRD');
end;

procedure TestPeppolOutputs;
var
  V: TLandrixEInvoiceKositValidator;
begin
  V := NewPeppolValidator;
  if V = nil then
    Skip('no Peppol BIS configuration or rule files (addons/java-tools, tools/testdata/sync-local.py)')
  else
    { no known rejection ('' names no file) }
    CheckOutputs(V, ['*-peppol.xml'], [''], 'Peppol BIS');
end;

{ --- LandrixEInvoiceValidation ------------------------------------------- }

function NewDocumentValidator(V: TLandrixEInvoiceKositValidator): TLandrixEInvoiceDocumentValidator;
begin
  Result := TLandrixEInvoiceDocumentValidator.Create;
  Result.Options.Configuration := V;
end;

{ the findings as "part:rule:severity[:predicted]", separated by spaces }
function Findings(R: TLandrixEInvoiceDocumentValidation): string;
const
  PartText: array[TLandrixEInvoiceValidationPart] of string = ('read', 'kosit', 'model', 'pdf', 'xmp', 'pdfa',
    'hint');
  SeverityText: array[TLandrixEInvoiceDiagnosticSeverity] of string = ('info', 'warning', 'error');
var
  I: Integer;
begin
  Result := '';
  for I := 0 to R.FindingCount - 1 do
  begin
    if Result <> '' then
      Result := Result + ' ';
    Result := Result + PartText[R[I].Part] + ':' + string(R[I].RuleID) + ':' + SeverityText[R[I].Severity];
    if R[I].Predicted then
      Result := Result + ':predicted';
  end;
end;

procedure CheckStatus(R: TLandrixEInvoiceDocumentValidation; ARead, AKosit, AModel: TLandrixEInvoicePartStatus;
  const AName: string);
begin
  CheckEquals(Ord(ARead), Ord(R.Status[evp_Read]), AName + ': read status');
  CheckEquals(Ord(AKosit), Ord(R.Status[evp_KoSIT]), AName + ': KoSIT status');
  CheckEquals(Ord(AModel), Ord(R.Status[evp_ModelCheck]), AName + ': model check status');
  CheckValidationReport(R, AName);
end;

{ a complete invoice for ATarget as bytes; without a buyer reference an
  XRechnung breaks BR-DE-15 (written despite the error) }
function InvoiceBytes(const ATarget: TLandrixEInvoiceTarget; AWithBuyerReference: Boolean): AnsiString;
var
  Invoice: TLandrixInvoice;
  Xml: TLandrixXmlUtf8;
begin
  Invoice := TLandrixInvoice.Create;
  try
    FillComplete(Invoice);
    if not AWithBuyerReference then
      Invoice.BuyerReference := '';
    { MINIMUM and BASIC WL between German parties: 751 (BR-FX-DE-05) }
    if ATarget.Profile in [epr_Minimum, epr_BasicWL] then
      Invoice.InvoiceTypeCode := itc_751;
    Xml := TLandrixEInvoice.SaveToUtf8(Invoice, ATarget, [eio_WriteDespiteErrors]);
  finally
    Invoice.Free;
  end;
  Result := '';
  SetLength(Result, Length(Xml));
  if Length(Xml) > 0 then
    Move(PAnsiChar(Xml)^, PAnsiChar(Result)^, Length(Xml));
end;

{ a Factur-X MINIMUM invoice between German parties with type code 380:
  BR-FX-DE-05, a rule of the specification that no schematron checks }
function SpecRuleBytes: AnsiString;
var
  Invoice: TLandrixInvoice;
  Xml: TLandrixXmlUtf8;
begin
  Invoice := TLandrixInvoice.Create;
  try
    FillComplete(Invoice);
    Invoice.InvoiceTypeCode := itc_CommercialInvoice;
    Xml := TLandrixEInvoice.SaveToUtf8(Invoice, TLandrixEInvoiceTargets.FacturX('1.10', epr_Minimum),
      [eio_WriteDespiteErrors]);
  finally
    Invoice.Free;
  end;
  Result := '';
  SetLength(Result, Length(Xml));
  if Length(Xml) > 0 then
    Move(PAnsiChar(Xml)^, PAnsiChar(Result)^, Length(Xml));
end;

function BytesStream(const ABytes: AnsiString): TMemoryStream;
begin
  Result := TMemoryStream.Create;
  if ABytes <> '' then
    Result.WriteBuffer(PAnsiChar(ABytes)^, Length(ABytes));
  Result.Position := 0;
end;

{ an XRechnung UBL invoice whose sum of line net amounts (BT-106) is 99 instead of 100 (BR-CO-10) }
function WrongTotalStream: TMemoryStream;
var
  Invoice: TLandrixInvoice;
  Xml: TLandrixXmlUtf8;
begin
  Invoice := TLandrixInvoice.Create;
  try
    FillComplete(Invoice);
    Invoice.LineAmount := 99;
    Xml := TLandrixEInvoice.SaveToUtf8(Invoice, TLandrixEInvoiceTargets.XRechnung('3.0', esy_UBL),
      [eio_WriteDespiteErrors]);
  finally
    Invoice.Free;
  end;
  Result := TMemoryStream.Create;
  if Length(Xml) > 0 then
    Result.WriteBuffer(PAnsiChar(Xml)^, Length(Xml));
  Result.Position := 0;
end;

{ an XRechnung UBL invoice as a stream }
function InvoiceStream(AWithBuyerReference: Boolean): TMemoryStream;
begin
  Result := BytesStream(InvoiceBytes(TLandrixEInvoiceTargets.XRechnung('3.0', esy_UBL), AWithBuyerReference));
end;

{ an XRechnung CII invoice in a hybrid PDF as xrechnung.xml }
function XRechnungPdf(AWithBuyerReference, AWithXmp: Boolean): AnsiString;
begin
  Result := BuildHybridPdf('xrechnung.xml', InvoiceBytes(TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII),
    AWithBuyerReference), TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII), AWithXmp);
end;

{ APdfA: the status of PDF/A (level 1); without a violation it is
  incomplete, as not every PDF/A rule is implemented }
procedure CheckPdfStatus(R: TLandrixEInvoiceDocumentValidation; AEmbedding, AMetadata,
  APdfA: TLandrixEInvoicePartStatus; const AName: string);
begin
  CheckEquals(Ord(AEmbedding), Ord(R.Status[evp_PdfEmbedding]), AName + ': embedding status');
  CheckEquals(Ord(AMetadata), Ord(R.Status[evp_PdfMetadata]), AName + ': metadata status');
  CheckEquals(Ord(APdfA), Ord(R.Status[evp_PdfA]), AName + ': PDF/A status');
  CheckValidationReport(R, AName);
end;

{ validates the bytes APdf }
function ValidateBytes(DV: TLandrixEInvoiceDocumentValidator; const APdf: AnsiString;
  R: TLandrixEInvoiceDocumentValidation): TLandrixEInvoiceVerdict;
var
  S: TMemoryStream;
begin
  S := BytesStream(APdf);
  try
    Result := DV.ValidateStream(S, R);
  finally
    S.Free;
  end;
end;

{ AStream's bytes with every AOld replaced by ANew }
procedure ReplaceBytes(AStream: TMemoryStream; const AOld, ANew: AnsiString);
var
  S, Rest: AnsiString;
  P, N: Integer;
begin
  N := Integer(AStream.Size);
  Rest := '';
  SetLength(Rest, N);
  if N > 0 then
    Move(AStream.Memory^, PAnsiChar(Rest)^, N);
  S := '';
  P := Pos(AOld, Rest);
  while P > 0 do
  begin
    S := S + Copy(Rest, 1, P - 1) + ANew;
    Delete(Rest, 1, P - 1 + Length(AOld));
    P := Pos(AOld, Rest);
  end;
  S := S + Rest;
  AStream.Clear;
  AStream.WriteBuffer(PAnsiChar(S)^, Length(S));
  AStream.Position := 0;
end;

{ MaxSchematronResults: a cut step is reported and never accepted. }
procedure TestSchematronLimit;
var
  V: TLandrixEInvoiceKositValidator;
  R: TLandrixEInvoiceKositValidationResult;
  DV: TLandrixEInvoiceDocumentValidator;
  DR: TLandrixEInvoiceDocumentValidation;
begin
  V := TLandrixEInvoiceKositValidator.Create;
  R := TLandrixEInvoiceKositValidationResult.Create;
  try
    V.LoadConfiguration(DataDir + 'scenarios.xml');
    V.RuleFiles.Values['test.xsl'] := DataDir + 'many.sch';
    CheckEquals(10000, V.MaxSchematronResults, 'default limit');
    CheckDoc(V, 'doc-a-5.xml', 'Test A', 1, True, 'M-01:information M-02:information');
    V.MaxSchematronResults := 1;
    Check(not V.Validate(DataDir + 'doc-a-5.xml', R), 'a cut step is not accepted');
    CheckEquals(2, R.MessageCount, 'the kept result and the cut');
    CheckEqualsStr('M-01', string(R[0].Code), 'kept result');
    CheckEqualsStr('generic-error', string(R[1].Code), 'cut message code');
    CheckEquals(Ord(evl_Error), Ord(R[1].EffectiveLevel), 'cut message level');
    CheckEquals(Ord(evs_Schematron), Ord(R[1].Step), 'cut message step');
    Check(R.Cut and R.SchematronCut, 'the result says it was cut');
    V.MaxSchematronResults := 2;
    Check(V.Validate(DataDir + 'doc-a-5.xml', R), 'exactly at the limit');
    V.MaxSchematronResults := 0;
    Check(V.Validate(DataDir + 'doc-a-5.xml', R), 'no limit');
    CheckEquals(2, R.MessageCount, 'no limit: both results');
    Check(not R.Cut, 'no limit: not cut');
    { the document validation: rejected, the KoSIT part incomplete }
    V.MaxSchematronResults := 1;
    DV := NewDocumentValidator(V);
    DR := TLandrixEInvoiceDocumentValidation.Create;
    try
      CheckEquals(Ord(ev_Rejected), Ord(DV.ValidateFile(DataDir + 'doc-a-5.xml', DR)), 'cut: rejected');
      CheckEquals(Ord(evr_Incomplete), Ord(DR.Status[evp_KoSIT]), 'cut: KoSIT part incomplete');
    finally
      DR.Free;
      DV.Free;
    end;
  finally
    R.Free;
    V.Free;
  end;
  V := TLandrixEInvoiceKositValidator.Create;
  R := TLandrixEInvoiceKositValidationResult.Create;
  try
    V.LoadConfiguration(DataDir + 'scenarios-no-accept.xml');
    V.RuleFiles.Values['test.xsl'] := DataDir + 'many.sch';
    V.MaxSchematronResults := 1;
    Check(not V.Validate(DataDir + 'doc-a-5.xml', R), 'a cut step is not accepted without acceptMatch');
  finally
    R.Free;
    V.Free;
  end;
  { a dynamic error right after the last kept result: a processing error
    that says why }
  V := TLandrixEInvoiceKositValidator.Create;
  R := TLandrixEInvoiceKositValidationResult.Create;
  try
    V.LoadConfiguration(DataDir + 'scenarios.xml');
    V.RuleFiles.Values['test.xsl'] := DataDir + 'dynamic.sch';
    Check(not V.Validate(DataDir + 'doc-a-5.xml', R), 'a dynamic error rejects');
    Check(R.ProcessingError <> '', 'a dynamic error is a processing error');
    V.MaxSchematronResults := 1;
    Check(not V.Validate(DataDir + 'doc-a-5.xml', R), 'a dynamic error at the limit rejects');
    Check(Pos('result limit (1)', string(R.ProcessingError)) > 0,
      'the processing error names the limit: ' + string(R.ProcessingError));
    Check(R.Cut and R.SchematronCut, 'a dynamic error at the limit is a cut');
  finally
    R.Free;
    V.Free;
  end;
end;

{ The verdict is KoSIT's; reading and the own rule check add findings. }
procedure TestDocumentXml;
var
  V: TLandrixEInvoiceKositValidator;
  DV: TLandrixEInvoiceDocumentValidator;
  R: TLandrixEInvoiceDocumentValidation;
  S, F: TMemoryStream;
  FromFile: string;
  I: Integer;
  Found: Boolean;
begin
  V := NewValidator;
  DV := NewDocumentValidator(V);
  R := TLandrixEInvoiceDocumentValidation.Create;
  try
    CheckEquals(Ord(ev_Incomplete), Ord(R.Verdict), 'a new result is incomplete');
    { accepted by the test configuration, but no invoice: reading fails,
      no rule check, the verdict stays }
    CheckEquals(Ord(ev_Accepted), Ord(DV.ValidateFile(DataDir + 'doc-a-5.xml', R)), 'doc-a-5 verdict');
    CheckEqualsStr('Test A', string(R.ScenarioName), 'doc-a-5 scenario');
    CheckStatus(R, evr_Failed, evr_Passed, evr_NotRun, 'doc-a-5');
    CheckEqualsStr('read::error', Findings(R), 'doc-a-5 findings');
    CheckEqualsStr('', string(R.Info.RootName), 'doc-a-5 no info');
    CheckEquals(Ord(ev_Accepted), Ord(DV.ValidateFile(DataDir + 'doc-a-7.xml', R)), 'doc-a-7 verdict');
    CheckEqualsStr('kosit:T-03:info read::error', Findings(R), 'doc-a-7 findings');
    CheckEquals(Ord(ev_Rejected), Ord(DV.ValidateFile(DataDir + 'doc-a-13.xml', R)), 'doc-a-13 verdict');
    CheckStatus(R, evr_Failed, evr_Failed, evr_NotRun, 'doc-a-13');
    CheckEqualsStr('kosit:T-04:error read::error', Findings(R), 'doc-a-13 findings');
    CheckEqualsStr('v is not 13', string(R[0].Text), 'doc-a-13 text');
    Check(not R[0].Predicted, 'a KoSIT finding is no prediction');
    { file and stream give the same }
    FromFile := Findings(R);
    S := TMemoryStream.Create;
    try
      S.LoadFromFile(DataDir + 'doc-a-13.xml');
      CheckEquals(Ord(ev_Rejected), Ord(DV.ValidateStream(S, R)), 'doc-a-13 stream verdict');
      CheckEqualsStr(FromFile, Findings(R), 'doc-a-13 stream findings');
    finally
      S.Free;
    end;
    { the result's own XML validated into the same result }
    R.InvoiceXml.Position := 0;
    CheckEquals(Ord(ev_Rejected), Ord(DV.ValidateStream(R.InvoiceXml, R)), 'doc-a-13 own stream verdict');
    CheckEqualsStr(FromFile, Findings(R), 'doc-a-13 own stream findings');
    { not well-formed: KoSIT says so, reading does not run }
    CheckEquals(Ord(ev_Rejected), Ord(DV.ValidateFile(DataDir + 'doc-broken.xml', R)), 'broken verdict');
    CheckStatus(R, evr_NotRun, evr_Failed, evr_NotRun, 'broken');
    CheckEqualsStr('kosit:generic-error:error', Findings(R), 'broken findings');
    Check(R[0].Line > 0, 'broken line');
    CheckEquals(Ord(ev_Rejected), Ord(DV.ValidateStream(nil, R)), 'no stream verdict');
    CheckStatus(R, evr_NotRun, evr_Failed, evr_NotRun, 'no stream');
    S := TMemoryStream.Create;
    try
      CheckEquals(Ord(ev_Rejected), Ord(DV.ValidateStream(S, R)), 'empty stream verdict');
      CheckStatus(R, evr_NotRun, evr_Failed, evr_NotRun, 'empty stream');
      CheckEqualsStr('kosit:generic-error:error', Findings(R), 'empty stream findings');
      { read from the position on: what is before does not count }
      S.WriteBuffer(PAnsiChar(AnsiString('junk'))^, 4);
      S.Position := S.Size;
      CheckEquals(Ord(ev_Rejected), Ord(DV.ValidateStream(S, R)), 'stream at its end verdict');
      CheckStatus(R, evr_NotRun, evr_Failed, evr_NotRun, 'stream at its end');
      F := TMemoryStream.Create;
      try
        F.LoadFromFile(DataDir + 'doc-a-13.xml');
        S.CopyFrom(F, 0);
      finally
        F.Free;
      end;
      S.Position := 4;
      DV.ValidateStream(S, R);
      CheckEqualsStr(FromFile, Findings(R), 'stream from its position');
      Check(S.Position = S.Size, 'stream read to its end');
    finally
      S.Free;
    end;

    { a valid XRechnung no scenario of the test configuration matches:
      rejected, read, the rule check finds nothing }
    S := InvoiceStream(True);
    try
      CheckEquals(Ord(ev_Rejected), Ord(DV.ValidateStream(S, R)), 'invoice verdict');
      CheckEqualsStr('', string(R.ScenarioName), 'invoice scenario');
      CheckStatus(R, evr_Passed, evr_Failed, evr_Passed, 'invoice');
      { KoSIT has no message for it; the validation adds one }
      CheckEqualsStr('kosit::error', Findings(R), 'invoice findings');
      CheckEqualsStr('No scenario of the configuration matches the document', string(R[0].Text),
        'invoice no scenario');
      Check(R.Info.SpecFound, 'invoice specification found');
      CheckEquals(Ord(esy_UBL), Ord(R.Info.Syntax), 'invoice syntax');
      { without the rule check }
      DV.Options.ModelCheck := False;
      S.Position := 0;
      DV.ValidateStream(S, R);
      CheckStatus(R, evr_Passed, evr_Failed, evr_NotRun, 'invoice without rule check');
      DV.Options.ModelCheck := True;
    finally
      S.Free;
    end;
    { BR-DE-15 broken: a predicted finding, the verdict is still KoSIT's }
    S := InvoiceStream(False);
    try
      CheckEquals(Ord(ev_Rejected), Ord(DV.ValidateStream(S, R)), 'BR-DE-15 verdict');
      CheckStatus(R, evr_Passed, evr_Failed, evr_Failed, 'BR-DE-15');
      CheckEqualsStr('kosit::error model:BR-DE-15:error:predicted', Findings(R), 'BR-DE-15 findings');
    finally
      S.Free;
    end;
    { a VAT rate of 1e24 is read, but no writer can write it: the rule
      check reports it as an error of its own (no prediction of a KoSIT
      rule), the verdict stays }
    S := InvoiceStream(True);
    try
      ReplaceBytes(S, 'Percent>19', 'Percent>1000000000000000000000000');
      CheckEquals(Ord(ev_Rejected), Ord(DV.ValidateStream(S, R)), 'huge rate verdict');
      CheckEquals(Ord(evr_Failed), Ord(R.Status[evp_ModelCheck]), 'huge rate: rule check failed');
      Found := False;
      for I := 0 to R.FindingCount - 1 do
        if (R[I].Part = evp_ModelCheck) and (R[I].RuleID = '') and (R[I].Severity = eds_Error) and
           (Pos('cannot be written', string(R[I].Text)) > 0) then
        begin
          Found := True;
          Check(not R[I].Predicted, 'huge rate: no prediction');
        end;
      Check(Found, 'huge rate: reported by the rule check: ' + Findings(R));
    finally
      S.Free;
    end;
  finally
    R.Free;
    DV.Free;
    V.Free;
  end;
  { a scenario without a name is chosen like any other: no finding for it }
  V := TLandrixEInvoiceKositValidator.Create;
  DV := NewDocumentValidator(V);
  R := TLandrixEInvoiceDocumentValidation.Create;
  try
    V.LoadConfiguration(DataDir + 'scenarios-unnamed.xml');
    V.RuleFiles.Values['test.xsl'] := DataDir + 'test.sch';
    CheckEquals(Ord(ev_Accepted), Ord(DV.ValidateFile(DataDir + 'doc-a-5.xml', R)), 'unnamed verdict');
    CheckEqualsStr('', string(R.ScenarioName), 'unnamed scenario');
    CheckEqualsStr('read::error', Findings(R), 'unnamed findings');
  finally
    R.Free;
    DV.Free;
    V.Free;
  end;
  { no configuration: no verdict; reading and the rule check run }
  DV := TLandrixEInvoiceDocumentValidator.Create;
  R := TLandrixEInvoiceDocumentValidation.Create;
  try
    S := InvoiceStream(True);
    try
      CheckEquals(Ord(ev_Incomplete), Ord(DV.ValidateStream(S, R)), 'no KoSIT: invoice verdict');
      CheckStatus(R, evr_Passed, evr_NotRun, evr_Passed, 'no KoSIT: invoice');
      CheckEqualsStr('', Findings(R), 'no KoSIT: invoice findings');
      CheckEqualsStr('', string(R.ScenarioName), 'no KoSIT: no scenario');
      Check(R.Info.SpecFound, 'no KoSIT: specification found');
      Check(S.Position = S.Size, 'no KoSIT: stream read to its end');
      DV.Options.ModelCheck := False;
      S.Position := 0;
      DV.ValidateStream(S, R);
      CheckStatus(R, evr_Passed, evr_NotRun, evr_NotRun, 'no KoSIT: invoice without rule check');
      DV.Options.ModelCheck := True;
    finally
      S.Free;
    end;
    S := InvoiceStream(False);
    try
      CheckEquals(Ord(ev_Incomplete), Ord(DV.ValidateStream(S, R)), 'no KoSIT: BR-DE-15 verdict');
      CheckStatus(R, evr_Passed, evr_NotRun, evr_Failed, 'no KoSIT: BR-DE-15');
      CheckEqualsStr('model:BR-DE-15:error:predicted', Findings(R), 'no KoSIT: BR-DE-15 findings');
    finally
      S.Free;
    end;
    { an invoice that is not well-formed: reading says where, no rule check }
    S := InvoiceStream(True);
    try
      ReplaceBytes(S, '</Invoice>', '</Invoce>');
      CheckEquals(Ord(ev_Incomplete), Ord(DV.ValidateStream(S, R)), 'no KoSIT: broken invoice verdict');
      CheckStatus(R, evr_Failed, evr_NotRun, evr_NotRun, 'no KoSIT: broken invoice');
      CheckEqualsStr('read::error', Findings(R), 'no KoSIT: broken invoice findings');
      Check(R[0].Line > 0, 'no KoSIT: broken invoice line');
    finally
      S.Free;
    end;
    { not well-formed with an unknown root: the root is reported first }
    CheckEquals(Ord(ev_Incomplete), Ord(DV.ValidateFile(DataDir + 'doc-broken.xml', R)), 'no KoSIT: broken verdict');
    CheckStatus(R, evr_Failed, evr_NotRun, evr_NotRun, 'no KoSIT: broken');
    CheckEqualsStr('read::error', Findings(R), 'no KoSIT: broken findings');
    { well-formed, but no invoice }
    CheckEquals(Ord(ev_Incomplete), Ord(DV.ValidateFile(DataDir + 'doc-a-5.xml', R)), 'no KoSIT: doc-a-5 verdict');
    CheckStatus(R, evr_Failed, evr_NotRun, evr_NotRun, 'no KoSIT: doc-a-5');
    CheckEqualsStr('read::error', Findings(R), 'no KoSIT: doc-a-5 findings');
    CheckEquals(Ord(ev_Incomplete), Ord(DV.ValidateStream(nil, R)), 'no KoSIT: no stream verdict');
    CheckStatus(R, evr_Failed, evr_NotRun, evr_NotRun, 'no KoSIT: no stream');
    CheckEqualsStr('read::error', Findings(R), 'no KoSIT: no stream findings');
    S := TMemoryStream.Create;
    try
      CheckEquals(Ord(ev_Incomplete), Ord(DV.ValidateStream(S, R)), 'no KoSIT: empty stream verdict');
      CheckStatus(R, evr_Failed, evr_NotRun, evr_NotRun, 'no KoSIT: empty stream');
      CheckEqualsStr('read::error', Findings(R), 'no KoSIT: empty stream findings');
    finally
      S.Free;
    end;
  finally
    R.Free;
    DV.Free;
  end;
end;

{ A hybrid PDF: levels 2 and 3 decide with KoSIT; their findings come first. }
procedure TestDocumentPdf;
var
  V: TLandrixEInvoiceKositValidator;
  DV: TLandrixEInvoiceDocumentValidator;
  R: TLandrixEInvoiceDocumentValidation;
  Doc: AnsiString;
  S: TMemoryStream;
begin
  DV := TLandrixEInvoiceDocumentValidator.Create;
  R := TLandrixEInvoiceDocumentValidation.Create;
  V := nil;
  try
    { without KoSIT: levels 2 and 3 pass, so no verdict }
    CheckEquals(Ord(ev_Incomplete), Ord(ValidateBytes(DV, XRechnungPdf(True, True), R)), 'good PDF verdict');
    CheckPdfStatus(R, evr_Passed, evr_Passed, evr_Incomplete, 'good PDF');
    CheckStatus(R, evr_Passed, evr_NotRun, evr_Passed, 'good PDF');
    CheckEqualsStr('', Findings(R), 'good PDF findings');
    Check(R.Pdf <> nil, 'good PDF: PDF result');
    if R.Pdf <> nil then
    begin
      CheckEquals(Ord(ehk_XRechnung), Ord(R.Pdf.HybridKind), 'good PDF: hybrid kind');
      Check(R.Pdf.FactsChecked, 'good PDF: facts checked');
    end;
    CheckEquals(Ord(eso_Pdf), Ord(R.Info.Source), 'good PDF: source');
    CheckEqualsStr('xrechnung.xml', string(R.Info.PdfAttachmentName), 'good PDF: attachment name');
    Check(R.Info.SpecFound, 'good PDF: specification found');
    { the rule check of the embedded invoice predicts, never decides }
    CheckEquals(Ord(ev_Incomplete), Ord(ValidateBytes(DV, XRechnungPdf(False, True), R)), 'BR-DE-15 PDF verdict');
    CheckEqualsStr('model:BR-DE-15:error:predicted', Findings(R), 'BR-DE-15 PDF findings');
    { no XMP: level 3 fails, rejected without KoSIT; PDF/A 6.6.2.1-1 fails
      as well (shown, not part of the verdict) }
    CheckEquals(Ord(ev_Rejected), Ord(ValidateBytes(DV, XRechnungPdf(True, False), R)), 'no XMP verdict');
    CheckPdfStatus(R, evr_Passed, evr_Failed, evr_Failed, 'no XMP');
    CheckEqualsStr('xmp:LX-PDF-11:error pdfa:PDFA-6.6.2.1-1:error', Findings(R), 'no XMP findings');
    { an XRechnung named factur-x.xml: the second pass fails level 2 }
    Doc := BuildHybridPdf('factur-x.xml', InvoiceBytes(TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII), True),
      TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII), True);
    CheckEquals(Ord(ev_Rejected), Ord(ValidateBytes(DV, Doc, R)), 'wrong name verdict');
    CheckEquals(Ord(evr_Failed), Ord(R.Status[evp_PdfEmbedding]), 'wrong name: embedding failed');
    Check(Pos('pdf:BR-HYBRID-13:error', Findings(R)) = 1, 'wrong name findings: ' + Findings(R));
    { well-formed, but no invoice: no facts, so level 2 is incomplete }
    S := TMemoryStream.Create;
    try
      S.LoadFromFile(DataDir + 'doc-a-5.xml');
      SetLength(Doc, Integer(S.Size));
      Move(S.Memory^, PAnsiChar(Doc)^, Integer(S.Size));
    finally
      S.Free;
    end;
    CheckEquals(Ord(ev_Incomplete), Ord(ValidateBytes(DV, BuildHybridPdf('factur-x.xml', Doc,
      TLandrixEInvoiceTargets.FacturX('1.10', epr_EN16931), True), R)), 'no invoice verdict');
    CheckPdfStatus(R, evr_Incomplete, evr_Passed, evr_Incomplete, 'no invoice');
    CheckStatus(R, evr_Failed, evr_NotRun, evr_NotRun, 'no invoice');
    CheckEqualsStr('read::error', Findings(R), 'no invoice findings');
    { bytes before %PDF-: still a PDF (LX-PDF-13), PDF/A 6.1.2-1 shown; the
      offsets of the table count from %PDF-, the reader shifts them (no
      LX-PDF-02) }
    CheckEquals(Ord(ev_Incomplete), Ord(ValidateBytes(DV, 'MIME junk'#13#10 + XRechnungPdf(True, True), R)),
      'preamble verdict');
    Check(R.Pdf <> nil, 'preamble: PDF result');
    CheckEqualsStr('pdf:LX-PDF-13:warning pdfa:PDFA-6.1.2-1:error', Findings(R),
      'preamble findings');
    { the window: 1024 bytes before %PDF- still a PDF, 1025 not }
    ValidateBytes(DV, StringOfChar(AnsiChar('x'), 1024) + XRechnungPdf(True, True), R);
    Check(R.Pdf <> nil, '1024 bytes before: PDF result');
    Check(Pos('pdf:LX-PDF-13:warning', Findings(R)) = 1, '1024 bytes before: ' + Findings(R));
    ValidateBytes(DV, StringOfChar(AnsiChar('x'), 1025) + XRechnungPdf(True, True), R);
    Check(R.Pdf = nil, '1025 bytes before: XML');
    { a preamble before a PDF that cannot be read: LX-PDF-13 still }
    ValidateBytes(DV, 'junk%PDF-1.7'#10'junk', R);
    CheckEqualsStr('pdf:LX-PDF-13:warning pdf:LX-PDF-01:error', Findings(R), 'preamble, broken PDF findings');
    { XML that names %PDF- early stays XML, also in UTF-16 }
    ValidateBytes(DV, '<?xml version="1.0"?><!-- %PDF-1.7 --><a/>', R);
    Check(R.Pdf = nil, 'XML naming %PDF-: no PDF result');
    ValidateBytes(DV, #$FF#$FE'<'#0'!'#0'-'#0'-'#0'%PDF-'#0, R);
    Check(R.Pdf = nil, 'UTF-16 XML with %PDF- bytes: no PDF result');
    { a PDF that cannot be read: rejected, nothing else runs }
    CheckEquals(Ord(ev_Rejected), Ord(ValidateBytes(DV, '%PDF-1.7'#10'junk', R)), 'broken PDF verdict');
    CheckPdfStatus(R, evr_Failed, evr_NotRun, evr_NotRun, 'broken PDF');
    CheckStatus(R, evr_NotRun, evr_NotRun, evr_NotRun, 'broken PDF');
    CheckEqualsStr('pdf:LX-PDF-01:error', Findings(R), 'broken PDF findings');
    { XML again: no PDF result }
    ValidateBytes(DV, InvoiceBytes(TLandrixEInvoiceTargets.XRechnung('3.0', esy_UBL), True), R);
    Check(R.Pdf = nil, 'XML: no PDF result');
    CheckEquals(Ord(evr_NotRun), Ord(R.Status[evp_PdfEmbedding]), 'XML: no embedding');
    { SHA-256 of the validated bytes (FIPS 180-4 example "abc"); for XML the
      invoice is the document }
    ValidateBytes(DV, 'abc', R);
    CheckEqualsStr('ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad', string(R.DocumentSha256),
      'document SHA-256');
    CheckEqualsStr(string(R.DocumentSha256), string(R.InvoiceSha256), 'XML: invoice SHA-256');
    DV.ValidateStream(nil, R);
    CheckEqualsStr('', string(R.DocumentSha256), 'no stream: no SHA-256');
    CheckEqualsStr('', string(R.InvoiceSha256), 'no stream: no invoice SHA-256');
    { from the position of the stream; at its end the hash of no bytes }
    S := TMemoryStream.Create;
    try
      S.WriteBuffer(PAnsiChar(AnsiString('junkabc'))^, 7);
      S.Position := 4;
      DV.ValidateStream(S, R);
      CheckEqualsStr('ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad', string(R.DocumentSha256),
        'SHA-256 from the position');
      DV.ValidateStream(S, R);
      CheckEqualsStr('e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855', string(R.DocumentSha256),
        'SHA-256 at the end');
    finally
      S.Free;
    end;

    { with the test configuration: KoSIT finds no scenario, the PDF findings
      come first }
    V := NewValidator;
    DV.Options.Configuration := V;
    CheckEquals(Ord(ev_Rejected), Ord(ValidateBytes(DV, XRechnungPdf(True, True), R)), 'KoSIT PDF verdict');
    CheckPdfStatus(R, evr_Passed, evr_Passed, evr_Incomplete, 'KoSIT PDF');
    CheckStatus(R, evr_Passed, evr_Failed, evr_Passed, 'KoSIT PDF');
    CheckEqualsStr('kosit::error', Findings(R), 'KoSIT PDF findings');
    CheckEquals(Ord(ev_Rejected), Ord(ValidateBytes(DV, XRechnungPdf(False, False), R)), 'KoSIT no XMP verdict');
    CheckEqualsStr('xmp:LX-PDF-11:error pdfa:PDFA-6.6.2.1-1:error kosit::error model:BR-DE-15:error:predicted',
      Findings(R),
      'KoSIT no XMP findings');
  finally
    R.Free;
    DV.Free;
    V.Free;
  end;
end;

{ A hybrid PDF with the KoSIT XRechnung configuration: accepted. }
procedure TestDocumentPdfKosit;
var
  V: TLandrixEInvoiceKositValidator;
  DV: TLandrixEInvoiceDocumentValidator;
  R: TLandrixEInvoiceDocumentValidation;
begin
  V := NewKositValidator;
  if V = nil then
  begin
    Skip('no KoSIT configuration (addons/java-tools)');
    Exit;
  end;
  DV := NewDocumentValidator(V);
  R := TLandrixEInvoiceDocumentValidation.Create;
  try
    CheckEquals(Ord(ev_Accepted), Ord(ValidateBytes(DV, XRechnungPdf(True, True), R)), 'verdict: ' + Findings(R));
    CheckPdfStatus(R, evr_Passed, evr_Passed, evr_Incomplete, 'accepted PDF');
    CheckStatus(R, evr_Passed, evr_Passed, evr_Passed, 'accepted PDF');
    Check(R.ScenarioName <> '', 'accepted PDF: scenario');
    { BR-DE-15: KoSIT rejects, the rule check predicted it }
    CheckEquals(Ord(ev_Rejected), Ord(ValidateBytes(DV, XRechnungPdf(False, True), R)), 'BR-DE-15 verdict');
    Check(Pos('kosit:BR-DE-15:error', Findings(R)) = 1, 'BR-DE-15 findings: ' + Findings(R));
  finally
    R.Free;
    DV.Free;
    V.Free;
  end;
end;

{ A configuration of the test data with RuleFiles for test.xsl. }
function LoadTestConfiguration(const AFile: string): TLandrixEInvoiceKositValidator;
begin
  Result := TLandrixEInvoiceKositValidator.Create;
  try
    Result.LoadConfiguration(DataDir + AFile);
    Result.RuleFiles.Values['test.xsl'] := DataDir + 'test.sch';
  except
    Result.Free;
    raise;
  end;
end;

procedure CheckChoice(R: TLandrixEInvoiceDocumentValidation; AChoice: TLandrixEInvoiceConfigurationChoice;
  AKind: TLandrixEInvoiceConfigurationKind; ACandidates: Integer; const AConfiguration, AName: string);
begin
  CheckEquals(Ord(AChoice), Ord(R.ConfigurationChoice), AName + ': choice');
  CheckEquals(Ord(AKind), Ord(R.ConfigurationKind), AName + ': kind');
  CheckEquals(ACandidates, R.CandidateCount, AName + ': candidates');
  CheckEqualsStr(AConfiguration, string(R.ConfigurationName), AName + ': configuration');
  CheckValidationReport(R, AName);
end;

{ An SBDH envelope: the invoice in it is validated like the invoice alone,
  down to the lines of the findings. }
procedure TestDocumentEnvelope;
const
  Ns = 'http://www.unece.org/cefact/namespaces/StandardBusinessDocumentHeader';
  Header = '<sh:StandardBusinessDocumentHeader>' + #10 + '<sh:HeaderVersion>1.0</sh:HeaderVersion>' + #10 +
    '</sh:StandardBusinessDocumentHeader>' + #10;
var
  V: TLandrixEInvoiceKositValidator;
  DV: TLandrixEInvoiceDocumentValidator;
  Plain, Wrapped: TLandrixEInvoiceDocumentValidation;
  Xml, Inner: AnsiString;
  I, P: Integer;

  function XmlOf(R: TLandrixEInvoiceDocumentValidation): AnsiString;
  begin
    SetString(Result, PAnsiChar(R.InvoiceXml.Memory), Integer(R.InvoiceXml.Size));
  end;

begin
  V := LoadTestConfiguration('scenarios.xml');
  DV := NewDocumentValidator(V);
  Plain := TLandrixEInvoiceDocumentValidation.Create;
  Wrapped := TLandrixEInvoiceDocumentValidation.Create;
  try
    { an XRechnung that breaks BR-DE-15, without its XML declaration }
    Xml := InvoiceBytes(TLandrixEInvoiceTargets.XRechnung('3.0', esy_UBL), False);
    P := Pos(AnsiString('?>'), Xml);
    Delete(Xml, 1, P + 1);
    while (Xml <> '') and (Xml[1] <> '<') do
      Delete(Xml, 1, 1);
    while Xml[Length(Xml)] <> '>' do
      Delete(Xml, Length(Xml), 1);
    ValidateBytes(DV, Xml, Plain);
    CheckEquals(Ord(ValidateBytes(DV, '<?xml version="1.0" encoding="UTF-8"?>' + #10 +
      '<sh:StandardBusinessDocument xmlns:sh="' + Ns + '">' + #10 + Header + Xml + #10 +
      '</sh:StandardBusinessDocument>', Wrapped)), Ord(Plain.Verdict), 'verdict');
    Check(XmlOf(Wrapped) = Xml, 'the invoice as it stands in the envelope');
    Check(Wrapped.InvoiceSha256 = Plain.InvoiceSha256, 'hash of the invoice');
    Check(Wrapped.DocumentSha256 <> Plain.DocumentSha256, 'hash of the file');
    CheckEqualsStr(string(Plain.ScenarioName), string(Wrapped.ScenarioName), 'scenario');
    Check(Pos('model:BR-DE-15', Findings(Wrapped)) > 0, 'rule check: ' + Findings(Wrapped));
    CheckEqualsStr(Findings(Plain), Findings(Wrapped), 'findings');
    for I := 0 to Plain.FindingCount - 1 do
    begin
      Check(Plain[I].Location = Wrapped[I].Location, 'location of ' + string(Plain[I].RuleID));
      CheckEquals(Plain[I].Line, Wrapped[I].Line, 'line of ' + string(Plain[I].RuleID));
    end;
    CheckValidationReport(Wrapped, 'envelope');

    { documents of the test configuration: the scenario matches the root in
      the envelope }
    DV.ValidateFile(DataDir + 'doc-a-5.xml', Plain);
    Inner := XmlOf(Plain);
    P := Pos(AnsiString('?>'), Inner);
    if P > 0 then
      Delete(Inner, 1, P + 1);
    CheckEquals(Ord(ev_Accepted), Ord(ValidateBytes(DV, '<sh:StandardBusinessDocument xmlns:sh="' + Ns + '">' +
      Header + Inner + '</sh:StandardBusinessDocument>', Wrapped)), 'accepted: ' + Findings(Wrapped));
    CheckEqualsStr(string(Plain.ScenarioName), string(Wrapped.ScenarioName), 'scenario of the test configuration');

    { a schema error on line 2 of the document: the same line and column in
      the envelope }
    Xml := '<doc xmlns="urn:landrix:test:validator" kind="a">' + #10 + '  <v>abc</v></doc>';
    ValidateBytes(DV, Xml, Plain);
    ValidateBytes(DV, '<sh:StandardBusinessDocument xmlns:sh="' + Ns + '">' + #10 + Header + Xml +
      '</sh:StandardBusinessDocument>', Wrapped);
    CheckEqualsStr(Findings(Plain), Findings(Wrapped), 'schema error');
    CheckEquals(2, Plain[0].Line, 'schema error: line');
    CheckEquals(2, Wrapped[0].Line, 'schema error in the envelope: line');
    CheckEquals(Plain[0].Column, Wrapped[0].Column, 'schema error in the envelope: column');

    { prefixes only the envelope declares move to the invoice }
    ValidateBytes(DV, '<StandardBusinessDocument xmlns="' + Ns + '" xmlns:u="urn:u" xmlns:c="urn:c&amp;d">' +
      '<StandardBusinessDocumentHeader/><u:Invoice xmlns:c="urn:own" a="1"><c:ID/></u:Invoice>' +
      '</StandardBusinessDocument>', Wrapped);
    Check(XmlOf(Wrapped) = '<u:Invoice xmlns:u="urn:u" xmlns:c="urn:own" a="1"><c:ID/></u:Invoice>',
      'namespaces of the envelope');

    { an envelope that is not well-formed is judged itself }
    Inner := '<sh:StandardBusinessDocument xmlns:sh="' + Ns + '">' + Header + Xml;
    CheckEquals(Ord(ev_Rejected), Ord(ValidateBytes(DV, Inner, Wrapped)), 'not well-formed');
    CheckEquals(Ord(efs_Wellformedness), Ord(Wrapped[0].Step), 'not well-formed: step');
    Check(XmlOf(Wrapped) = Inner, 'not well-formed: the file');
  finally
    Wrapped.Free;
    Plain.Free;
    DV.Free;
    V.Free;
  end;
end;

{ The configuration chosen per document among registered ones: the one
  with exactly one matching scenario, by precedence among several (also
  against the order of registration), no candidate as KoSIT without a
  scenario, a document that is not well-formed without a choice,
  Options.Configuration first; the reports name the choice; a warning when
  the kind does not fit the specification read. Test configurations: V
  (scenarios.xml) matches kind a and f once and b twice, U
  (scenarios-unnamed.xml) a and b once, Any (scenarios-any.xml) every
  document. }
procedure TestConfigurationChoice;
var
  V, U, AnyCfg: TLandrixEInvoiceKositValidator;
  DV: TLandrixEInvoiceDocumentValidator;
  R: TLandrixEInvoiceDocumentValidation;
  S: TMemoryStream;
  Xml: TLandrixXmlUtf8;
  Html: TLandrixXmlUtf8;
  I, Warning: Integer;
begin
  V := LoadTestConfiguration('scenarios.xml');
  U := LoadTestConfiguration('scenarios-unnamed.xml');
  AnyCfg := LoadTestConfiguration('scenarios-any.xml');
  DV := TLandrixEInvoiceDocumentValidator.Create;
  R := TLandrixEInvoiceDocumentValidation.Create;
  try
    CheckEquals(0, DV.Options.ConfigurationCount, 'none registered');
    DV.Options.AddConfiguration(V, eck_XRechnung);
    DV.Options.AddConfiguration(U, eck_ZUGFeRD);
    CheckEquals(2, DV.Options.ConfigurationCount, 'two registered');
    CheckEquals(-1, V.CountMatches(nil), 'CountMatches without stream');
    { a: both match once, ZUGFeRD before XRechnung }
    CheckEquals(Ord(ev_Accepted), Ord(DV.ValidateFile(DataDir + 'doc-a-5.xml', R)), 'precedence verdict');
    CheckChoice(R, ecc_Precedence, eck_ZUGFeRD, 2, string(U.Name), 'precedence');
    Xml := ReportUtf8(R, '');
    Check(Pos(TLandrixXmlUtf8('configurationChoice="precedence" configurationKind="zugferd" candidates="2"'),
      Xml) > 0, 'precedence in the report');
    Html := HtmlUtf8(R, '', eln_English);
    Check(Pos(TLandrixXmlUtf8('automatically, by precedence among 2 matching configurations (ZUGFeRD)'), Html) > 0,
      'precedence on the page');
    Html := HtmlUtf8(R, '', eln_German);
    Check(Pos(TLandrixXmlUtf8('automatisch, nach Vorrang unter 2 passenden Konfigurationen (ZUGFeRD)'), Html) > 0,
      'precedence on the German page');
    { the order of registration does not decide between kinds }
    DV.Options.ClearConfigurations;
    CheckEquals(0, DV.Options.ConfigurationCount, 'cleared');
    DV.Options.AddConfiguration(U, eck_ZUGFeRD);
    DV.Options.AddConfiguration(V, eck_XRechnung);
    DV.ValidateFile(DataDir + 'doc-a-5.xml', R);
    CheckChoice(R, ecc_Precedence, eck_ZUGFeRD, 2, string(U.Name), 'precedence, other order');
    { f: only V matches }
    DV.ValidateFile(DataDir + 'doc-f-5.xml', R);
    CheckChoice(R, ecc_OnlyMatch, eck_XRechnung, 1, string(V.Name), 'only match');
    CheckEqualsStr('Test fallback', string(R.ScenarioName), 'only match: scenario');
    { b: two scenarios of V match, V is no candidate }
    DV.ValidateFile(DataDir + 'doc-b-5.xml', R);
    CheckChoice(R, ecc_OnlyMatch, eck_ZUGFeRD, 1, string(U.Name), 'two scenarios are no candidate');
    { x: none matches, rejected as KoSIT without a scenario }
    CheckEquals(Ord(ev_Rejected), Ord(DV.ValidateFile(DataDir + 'doc-x-5.xml', R)), 'no match verdict');
    CheckChoice(R, ecc_NoMatch, eck_Other, 0, '', 'no match');
    CheckEquals(Ord(evr_Failed), Ord(R.Status[evp_KoSIT]), 'no match: KoSIT failed');
    CheckEqualsStr('kosit::error', Copy(Findings(R), 1, 12), 'no match: finding');
    Html := HtmlUtf8(R, '', eln_English);
    Check(Pos(TLandrixXmlUtf8('no registered configuration has exactly one matching scenario'), Html) > 0,
      'no match on the page');
    { not well-formed: the first registered configuration reports it }
    CheckEquals(Ord(ev_Rejected), Ord(DV.ValidateFile(DataDir + 'doc-broken.xml', R)), 'broken verdict');
    CheckChoice(R, ecc_None, eck_Other, 0, '', 'broken');
    CheckEquals(Ord(efs_Wellformedness), Ord(R[0].Step), 'broken: well-formedness');
    { the same kind twice: the order of registration }
    DV.Options.ClearConfigurations;
    DV.Options.AddConfiguration(V, eck_Other);
    DV.Options.AddConfiguration(U, eck_Other);
    DV.ValidateFile(DataDir + 'doc-a-5.xml', R);
    CheckChoice(R, ecc_Precedence, eck_Other, 2, string(V.Name), 'same kind: first registered');
    { Options.Configuration wins }
    DV.Options.Configuration := U;
    DV.ValidateFile(DataDir + 'doc-f-5.xml', R);
    CheckChoice(R, ecc_Fixed, eck_Other, 0, string(U.Name), 'fixed');
    Xml := ReportUtf8(R, '');
    Check(Pos(TLandrixXmlUtf8('configurationChoice="fixed"'), Xml) > 0, 'fixed in the report');
    Check(Pos(TLandrixXmlUtf8('candidates'), Xml) = 0, 'fixed: no candidates in the report');
    DV.Options.Configuration := nil;
    { the kind does not fit the specification read: a warning after the
      KoSIT findings }
    DV.Options.ClearConfigurations;
    DV.Options.AddConfiguration(AnyCfg, eck_ZUGFeRD);
    S := InvoiceStream(True);
    try
      DV.ValidateStream(S, R);
    finally
      S.Free;
    end;
    CheckChoice(R, ecc_OnlyMatch, eck_ZUGFeRD, 1, string(AnyCfg.Name), 'kind warning');
    Warning := -1;
    for I := 0 to R.FindingCount - 1 do
      if (R[I].Part = evp_KoSIT) and (R[I].Severity = eds_Warning) and
         (Pos('no XRechnung configuration is registered', string(R[I].Text)) > 0) then
        Warning := I;
    Check(Warning >= 0, 'kind warning: ' + Findings(R));
    for I := 0 to Warning - 1 do
      Check(R[I].Part = evp_KoSIT, 'kind warning after the KoSIT findings');
    DV.Options.AddConfiguration(V, eck_XRechnung);
    S := InvoiceStream(True);
    try
      DV.ValidateStream(S, R);
    finally
      S.Free;
    end;
    Warning := -1;
    for I := 0 to R.FindingCount - 1 do
      if Pos('the XRechnung configuration has not exactly one matching scenario', string(R[I].Text)) > 0 then
        Warning := I;
    Check(Warning >= 0, 'kind warning, XRechnung registered: ' + Findings(R));
    { the expected kind matched too but lost on precedence }
    DV.Options.ClearConfigurations;
    DV.Options.AddConfiguration(AnyCfg, eck_XRechnung);
    DV.Options.AddConfiguration(AnyCfg, eck_ZUGFeRD);
    S := InvoiceStream(True);
    try
      DV.ValidateStream(S, R);
    finally
      S.Free;
    end;
    CheckChoice(R, ecc_Precedence, eck_ZUGFeRD, 2, string(AnyCfg.Name), 'lost on precedence');
    Warning := -1;
    for I := 0 to R.FindingCount - 1 do
      if Pos('the XRechnung configuration matched too, the precedence chose ZUGFeRD', string(R[I].Text)) > 0 then
        Warning := I;
    Check(Warning >= 0, 'lost on precedence: warning ' + Findings(R));
    { a configuration of kind other gets no warning }
    DV.Options.ClearConfigurations;
    DV.Options.AddConfiguration(AnyCfg, eck_Other);
    S := InvoiceStream(True);
    try
      DV.ValidateStream(S, R);
    finally
      S.Free;
    end;
    CheckChoice(R, ecc_OnlyMatch, eck_Other, 1, string(AnyCfg.Name), 'kind other');
    for I := 0 to R.FindingCount - 1 do
      Check(not ((R[I].Part = evp_KoSIT) and (R[I].Severity = eds_Warning) and
        (Pos('configuration ran', string(R[I].Text)) > 0)), 'kind other: no warning');
    { Peppol BIS before XRechnung }
    DV.Options.ClearConfigurations;
    DV.Options.AddConfiguration(V, eck_XRechnung);
    DV.Options.AddConfiguration(U, eck_PeppolBIS);
    DV.ValidateFile(DataDir + 'doc-a-5.xml', R);
    CheckChoice(R, ecc_Precedence, eck_PeppolBIS, 2, string(U.Name), 'Peppol before XRechnung');
    { EN 16931 after Peppol BIS and before XRechnung }
    DV.Options.ClearConfigurations;
    DV.Options.AddConfiguration(V, eck_XRechnung);
    DV.Options.AddConfiguration(U, eck_EN16931);
    DV.ValidateFile(DataDir + 'doc-a-5.xml', R);
    CheckChoice(R, ecc_Precedence, eck_EN16931, 2, string(U.Name), 'EN 16931 before XRechnung');
    DV.Options.ClearConfigurations;
    DV.Options.AddConfiguration(V, eck_EN16931);
    DV.Options.AddConfiguration(U, eck_PeppolBIS);
    DV.ValidateFile(DataDir + 'doc-a-5.xml', R);
    CheckChoice(R, ecc_Precedence, eck_PeppolBIS, 2, string(U.Name), 'Peppol before EN 16931');
    { b matches V twice; registered twice it is still no candidate }
    DV.Options.ClearConfigurations;
    DV.Options.AddConfiguration(V, eck_XRechnung);
    DV.Options.AddConfiguration(V, eck_ZUGFeRD);
    CheckEquals(Ord(ev_Rejected), Ord(DV.ValidateFile(DataDir + 'doc-b-5.xml', R)), 'several everywhere: verdict');
    CheckChoice(R, ecc_NoMatch, eck_Other, 0, '', 'several everywhere');
    { the same configuration twice counts twice }
    DV.ValidateFile(DataDir + 'doc-a-5.xml', R);
    CheckChoice(R, ecc_Precedence, eck_ZUGFeRD, 2, string(V.Name), 'registered twice');
    { no stream: the first registered configuration reports it, no choice }
    CheckEquals(Ord(ev_Rejected), Ord(DV.ValidateStream(nil, R)), 'nil stream: verdict');
    CheckChoice(R, ecc_None, eck_Other, 0, '', 'nil stream');
    CheckEquals(Ord(efs_Wellformedness), Ord(R[0].Step), 'nil stream: well-formedness');
    { a stream read from a position after a prefix: the position is kept for
      the run }
    DV.Options.ClearConfigurations;
    DV.Options.AddConfiguration(V, eck_XRechnung);
    S := BytesStream(AnsiString('prefix<?xml version="1.0" encoding="UTF-8"?>' +
      '<doc xmlns="urn:landrix:test:validator" kind="f"><v>5</v></doc>'));
    try
      S.Position := 6;
      DV.ValidateStream(S, R);
    finally
      S.Free;
    end;
    CheckChoice(R, ecc_OnlyMatch, eck_XRechnung, 1, string(V.Name), 'position 6');
    CheckEqualsStr('Test fallback', string(R.ScenarioName), 'position 6: scenario');
    { a PDF: the embedded invoice chooses }
    DV.Options.ClearConfigurations;
    DV.Options.AddConfiguration(AnyCfg, eck_ZUGFeRD);
    S := BytesStream(XRechnungPdf(True, True));
    try
      DV.ValidateStream(S, R);
    finally
      S.Free;
    end;
    CheckChoice(R, ecc_OnlyMatch, eck_ZUGFeRD, 1, string(AnyCfg.Name), 'PDF');
    Check(R.Status[evp_KoSIT] <> evr_NotRun, 'PDF: KoSIT ran');
    { a PDF without a candidate: rejected }
    DV.Options.ClearConfigurations;
    DV.Options.AddConfiguration(V, eck_XRechnung);
    S := BytesStream(XRechnungPdf(True, True));
    try
      CheckEquals(Ord(ev_Rejected), Ord(DV.ValidateStream(S, R)), 'PDF no match: verdict');
    finally
      S.Free;
    end;
    CheckChoice(R, ecc_NoMatch, eck_Other, 0, '', 'PDF no match');
    CheckEquals(Ord(evr_Failed), Ord(R.Status[evp_KoSIT]), 'PDF no match: KoSIT failed');
    { the matching does not move the stream for the run }
    DV.Options.ClearConfigurations;
    DV.Options.AddConfiguration(V, eck_XRechnung);
    S := BytesStream(AnsiString('<?xml version="1.0" encoding="UTF-8"?>' +
      '<doc xmlns="urn:landrix:test:validator" kind="f"><v>5</v></doc>'));
    try
      S.Position := 0;
      DV.ValidateStream(S, R);
    finally
      S.Free;
    end;
    CheckChoice(R, ecc_OnlyMatch, eck_XRechnung, 1, string(V.Name), 'stream');
    { the PDF with a configuration given by the caller: its verdict as
      before }
    DV.Options.Configuration := AnyCfg;
    S := BytesStream(XRechnungPdf(True, True));
    try
      DV.ValidateStream(S, R);
    finally
      S.Free;
    end;
    CheckChoice(R, ecc_Fixed, eck_Other, 0, string(AnyCfg.Name), 'PDF fixed');
    DV.Options.Configuration := nil;
  finally
    R.Free;
    DV.Free;
    AnyCfg.Free;
    U.Free;
    V.Free;
  end;
end;

{ The page count of a PDF (/Count of the page tree), -1 if it cannot be
  read. }
function PdfPageCount(const AFileName: string): Integer;
var
  M: TMemoryStream;
  Doc: TLandrixEInvoicePdfDocument;
  Pages, Count: TLandrixEInvoicePdfObject;
  Err: string;
begin
  Result := -1;
  M := TMemoryStream.Create;
  Doc := TLandrixEInvoicePdfDocument.Create;
  try
    M.LoadFromFile(AFileName);
    if not Doc.Load(M, Err) or (Doc.Catalog = nil) then
      Exit;
    Pages := Doc.DGet(Doc.Catalog, 'Pages');
    if Pages = nil then
      Exit;
    Count := Doc.DGet(Pages, 'Count');
    if (Count <> nil) and (Count.Kind = pok_Num) then
      Result := Integer(Count.AsInt);
  finally
    Doc.Free;
    M.Free;
  end;
end;

{ Over the local PDF corpus without KoSIT: the PDF findings are those of
  the PDF checker, each in a part that ran; rejected exactly when level 2
  or 3 failed (PDF/A, level 1, does not count), never accepted. PDFs with
  more than MaxCorpusPages pages (the specifications in the sample
  packages, no invoices) are left out: their PDF/A check took most of this
  test's time, and PdfA.VeraPdf runs it on them. }
procedure TestDocumentPdfCorpus;
const
  MaxCorpusPages = 50;
var
  Dir: string;
  SR: TSearchRec;
  DV: TLandrixEInvoiceDocumentValidator;
  R: TLandrixEInvoiceDocumentValidation;
  I, PdfFindings, Files, Rejected, Incomplete, Large: Integer;
  Failed: Boolean;
begin
  Dir := RepositoryRoot + 'tests' + PathDelim + 'data' + PathDelim + 'local' + PathDelim + 'pdf' + PathDelim;
  if not FileExists(Dir + 'index.txt') then
  begin
    Skip('no local PDF corpus in ' + Dir);
    Exit;
  end;
  DV := TLandrixEInvoiceDocumentValidator.Create;
  R := TLandrixEInvoiceDocumentValidation.Create;
  Files := 0;
  Rejected := 0;
  Incomplete := 0;
  Large := 0;
  try
    if FindFirst(Dir + '*.pdf', faAnyFile, SR) = 0 then
      try
        repeat
          Inc(Files);
          if PdfPageCount(Dir + SR.Name) > MaxCorpusPages then
          begin
            Inc(Large);
            Continue;
          end;
          DV.ValidateFile(Dir + SR.Name, R);
          Check(R.Pdf <> nil, SR.Name + ': PDF result');
          if R.Pdf = nil then
            Continue;
          PdfFindings := 0;
          for I := 0 to R.FindingCount - 1 do
          begin
            Check(R.Status[R[I].Part] <> evr_NotRun, SR.Name + ': finding ' + string(R[I].RuleID) + ' in a part that ran');
            if R[I].Part in [evp_PdfEmbedding, evp_PdfMetadata, evp_PdfA] then
              Inc(PdfFindings);
          end;
          CheckEquals(Integer(R.Pdf.Diagnostics.Count), PdfFindings, SR.Name + ': PDF findings');
          Failed := (R.Status[evp_PdfEmbedding] = evr_Failed) or (R.Status[evp_PdfMetadata] = evr_Failed);
          Check(R.Verdict <> ev_Accepted, SR.Name + ': not accepted without KoSIT');
          CheckEquals(Ord(Failed), Ord(R.Verdict = ev_Rejected), SR.Name + ': rejected exactly on a failed level');
          CheckValidationReport(R, SR.Name);
          if R.Verdict = ev_Rejected then
            Inc(Rejected)
          else
            Inc(Incomplete);
        until FindNext(SR) <> 0;
      finally
        FindClose(SR);
      end;
  finally
    R.Free;
    DV.Free;
  end;
  CheckEquals(528, Files, 'PDFs of the corpus');
  CheckEquals(41, Large, 'PDFs of the corpus with more than ' + IntToStr(MaxCorpusPages) + ' pages');
  WriteLn('  PDF corpus: ', Files, ' files, ', Large, ' left out (more than ', MaxCorpusPages, ' pages), ',
    Rejected, ' rejected, ', Incomplete, ' incomplete');
end;

{ Over the KoSIT test suite: the verdict and the KoSIT findings are those of
  the engine; every instance is read and checked. }
procedure TestDocumentKositSuite;
var
  Local: string;
  V: TLandrixEInvoiceKositValidator;
  DV: TLandrixEInvoiceDocumentValidator;
  K: TLandrixEInvoiceKositValidationResult;
  R: TLandrixEInvoiceDocumentValidation;
  Msg: TLandrixEInvoiceValidationMessage;
  Names: TStringList;
  I, J, KositFindings, Checked: Integer;
begin
  Local := KositLocal;
  V := nil;
  if FileExists(Local + 'instances' + PathDelim + 'MANIFEST.txt') then
    V := NewKositValidator;
  if V = nil then
  begin
    Skip('no KoSIT test suite or configuration (tools/testdata/sync-local.py, addons/java-tools)');
    Exit;
  end;
  DV := NewDocumentValidator(V);
  K := TLandrixEInvoiceKositValidationResult.Create;
  R := TLandrixEInvoiceDocumentValidation.Create;
  Names := ManifestNames(Local + 'instances' + PathDelim + 'MANIFEST.txt');
  try
    Checked := 0;
    for I := 0 to Names.Count - 1 do
    begin
      V.Validate(Local + 'instances' + PathDelim + Names[I], K);
      DV.ValidateFile(Local + 'instances' + PathDelim + Names[I], R);
      CheckEquals(Ord(K.Accepted), Ord(R.Verdict = ev_Accepted), Names[I] + ': verdict');
      CheckEquals(Ord(ev_Accepted), Ord(R.Verdict), Names[I] + ': accepted');
      CheckEqualsStr(string(K.ScenarioName), string(R.ScenarioName), Names[I] + ': scenario');
      { the KoSIT findings are the engine's messages, in order, in full }
      KositFindings := 0;
      for J := 0 to R.FindingCount - 1 do
        if R[J].Part = evp_KoSIT then
        begin
          if KositFindings < K.MessageCount then
          begin
            Msg := K[KositFindings];
            CheckEqualsStr(string(Msg.Code), string(R[J].RuleID), Names[I] + ': KoSIT code');
            CheckEquals(Ord(Msg.EffectiveLevel), Ord(R[J].Severity), Names[I] + ': KoSIT level');
            CheckEqualsStr(Lossless(Msg.Location), Lossless(R[J].Location), Names[I] + ': KoSIT location');
            CheckEquals(Msg.Line, R[J].Line, Names[I] + ': KoSIT line');
            CheckEquals(Msg.Column, R[J].Column, Names[I] + ': KoSIT column');
            CheckEqualsStr(Lossless(Msg.Text), Lossless(R[J].Text), Names[I] + ': KoSIT text');
            Check(not R[J].Predicted, Names[I] + ': KoSIT no prediction');
          end;
          Inc(KositFindings);
        end;
      CheckEquals(K.MessageCount, KositFindings, Names[I] + ': KoSIT findings');
      CheckValidationReport(R, Names[I]);
      CheckEquals(Ord(evr_Passed), Ord(R.Status[evp_Read]), Names[I] + ': read');
      { the rule check runs when reading knows the specification (BT-24)
        and not otherwise }
      if R.Info.SpecFound then
      begin
        Inc(Checked);
        Check(R.Status[evp_ModelCheck] in [evr_Passed, evr_Failed], Names[I] + ': rule check ran');
      end
      else
        CheckEquals(Ord(evr_NotRun), Ord(R.Status[evp_ModelCheck]), Names[I] + ': no rule check');
    end;
    CheckEquals(86, Names.Count, 'instances');
    Check(Checked > 80, 'most instances checked');
  finally
    Names.Free;
    R.Free;
    K.Free;
    DV.Free;
    V.Free;
  end;
end;

function IntUtf8(AValue: Integer): TLandrixXmlUtf8;
begin
  Result := LandrixEInvoiceStringToUtf8(TLandrixEInvoiceString(IntToStr(AValue)));
end;

{ S with every AOld replaced by ANew }
function ReplaceUtf8(const S, AOld, ANew: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  Rest: TLandrixXmlUtf8;
  P: Integer;
begin
  Result := '';
  Rest := S;
  P := Pos(AOld, Rest);
  while P > 0 do
  begin
    Result := Result + Copy(Rest, 1, P - 1) + ANew;
    Delete(Rest, 1, P - 1 + Length(AOld));
    P := Pos(AOld, Rest);
  end;
  Result := Result + Rest;
end;

{ The XML report: byte-stable (golden files), written at the stream
  position, the same into a file; configuration name, scenario and KoSIT
  step. CheckStatus and the corpus tests check every other report against
  the schema. }
procedure TestDocumentReport;
var
  V: TLandrixEInvoiceKositValidator;
  DV: TLandrixEInvoiceDocumentValidator;
  R: TLandrixEInvoiceDocumentValidation;
  W: TLandrixEInvoiceValidationReportWriter;
  S: TMemoryStream;
  Xml: TLandrixXmlUtf8;
  Written: AnsiString;
  FileName: string;
  Raised, Found: Boolean;
  I: Integer;
  Inv: TLandrixEInvoiceDocument;
begin
  DV := TLandrixEInvoiceDocumentValidator.Create;
  R := TLandrixEInvoiceDocumentValidation.Create;
  W := TLandrixEInvoiceValidationReportWriter.Create;
  V := nil;
  try
    CheckValidationReport(R, 'new result');
    Check(Pos(TLandrixXmlUtf8('<p class="note">The validation holds no invoice to show.</p>'),
      HtmlInvoiceUtf8(R, '', eln_English, nil, False)) > 0, 'new result: no invoice to show');
    { XML without KoSIT, BR-DE-15 predicted }
    S := InvoiceStream(False);
    try
      DV.ValidateStream(S, R);
    finally
      S.Free;
    end;
    CheckGoldenReport(ReportUtf8(R, 'invoice.xml'), 'xml-no-kosit.xml');
    CheckGoldenReport(HtmlUtf8(R, 'invoice.xml', eln_English), 'xml-no-kosit.html');
    CheckGoldenReport(HtmlInvoiceUtf8(R, 'invoice.xml', eln_English, nil, True), 'xml-no-kosit-invoice.html');
    { a character XML does not allow in the passed invoice: the footer says
      so }
    R.InvoiceXml.Position := 0;
    Inv := TLandrixEInvoice.LoadFromStream(R.InvoiceXml, [eio_NoPdf, eio_InvoiceOnly]);
    try
      R.InvoiceXml.Position := 0;
      Inv.Invoice.BuyerReference := 'a'#1'b';
      Check(Pos(TLandrixXmlUtf8('<footer><p class="note">Characters that XML does not allow'),
        HtmlInvoiceUtf8(R, '', eln_English, Inv, False)) > 0, 'sanitized invoice: note in the footer');
      Check(Pos(TLandrixXmlUtf8('<footer><p class="note">'), HtmlInvoiceUtf8(R, '', eln_English, nil, False)) = 0,
        'invoice as read: no note in the footer');
    finally
      Inv.Free;
    end;
    { the details of a calculation rule in both reports }
    S := WrongTotalStream;
    try
      DV.ValidateStream(S, R);
    finally
      S.Free;
    end;
    CheckValidationReport(R, 'rule details');
    Xml := ReportUtf8(R, 'invoice.xml');
    Check(Pos(TLandrixXmlUtf8('rule="BR-CO-10" severity="error" predicted="true" terms="BT-106, BT-131" ' +
      'expected="100.00" found="99.00" calculation="sum of the invoice line net amounts (BT-131) of 1 line" ' +
      'vatRelevance="potential" vatReferences="14(4) Nr. 7" group="amounts">'), Xml) > 0,
      'BR-CO-10 details in the XML report: ' + LandrixXmlUtf8ToString(Xml));
    Check(Pos(TLandrixXmlUtf8('<location>LineAmount</location>'), Xml) > 0, 'BR-CO-10 model path as location');
    Check(Pos(TLandrixXmlUtf8('<td class="loc">LineAmount (BT-106, BT-131)</td>'), HtmlUtf8(R, 'invoice.xml',
      eln_English)) > 0, 'BR-CO-10 path and terms in the HTML report');
    Check(Pos(TLandrixXmlUtf8('<br/>Expected: 100.00, found: 99.00<br/>Calculation: sum of the invoice line net ' +
      'amounts (BT-131) of 1 line</td>'), HtmlUtf8(R, 'invoice.xml', eln_English)) > 0,
      'BR-CO-10 details in the HTML report');
    { a rule no schematron checks: predicted and marked without schematron }
    ValidateBytes(DV, SpecRuleBytes, R);
    CheckValidationReport(R, 'without schematron');
    Found := False;
    for I := 0 to R.FindingCount - 1 do
    begin
      Check(R[I].WithoutSchematron = (R[I].RuleID = 'BR-FX-DE-05'), 'without schematron: ' + string(R[I].RuleID));
      if R[I].RuleID = 'BR-FX-DE-05' then
      begin
        Found := True;
        Check(R[I].Predicted, 'BR-FX-DE-05 predicted');
      end;
    end;
    Check(Found, 'BR-FX-DE-05 reported');
    Xml := ReportUtf8(R, 'invoice.xml');
    Check(Pos(TLandrixXmlUtf8('rule="BR-FX-DE-05" severity="warning" predicted="true" withoutSchematron="true"'),
      Xml) > 0, 'BR-FX-DE-05 in the XML report: ' + LandrixXmlUtf8ToString(Xml));
    Xml := HtmlUtf8(R, 'invoice.xml', eln_English);
    Check(Pos(TLandrixXmlUtf8('warning (specification, no schematron)'), Xml) > 0,
      'BR-FX-DE-05 label in the HTML report');
    Check(Pos(TLandrixXmlUtf8('<p class="note">Specification, no schematron:'), Xml) > 0,
      'BR-FX-DE-05 note in the HTML report');
    Check(Pos(TLandrixXmlUtf8('<p class="note">Predicted:'), Xml) = 0,
      'no prediction note with only rules without schematron');
    Check(Pos(TLandrixXmlUtf8('Warnung (Spezifikation, ohne Schematron)'), HtmlUtf8(R, 'invoice.xml', eln_German)) > 0,
      'BR-FX-DE-05 label in the German HTML report');
    { a PDF without XMP: level 3 fails, line and column in the XMP packet }
    ValidateBytes(DV, XRechnungPdf(False, False), R);
    CheckGoldenReport(ReportUtf8(R, 'invoice.pdf'), 'pdf-no-xmp.xml');
    CheckGoldenReport(HtmlUtf8(R, 'invoice.pdf', eln_German), 'pdf-no-xmp.html');
    CheckGoldenReport(HtmlInvoiceUtf8(R, 'invoice.pdf', eln_German, nil, False), 'pdf-no-xmp-invoice.html');
    { an embedded invoice that is not well-formed: BR-HYBRID-16 counts its
      line in the invoice }
    ValidateBytes(DV, BuildHybridPdf('xrechnung.xml', '<a>'#10'<b></a>', TLandrixEInvoiceTargets.XRechnung('3.0',
      esy_CII), True), R);
    Xml := ReportUtf8(R, '');
    Check(Pos(TLandrixXmlUtf8('rule="BR-HYBRID-16" severity="error" line="2" column="') +
      IntUtf8(R[0].Column) + TLandrixXmlUtf8('" positionIn="invoice"'), Xml) > 0,
      'BR-HYBRID-16 line in the invoice: ' + Findings(R));
    CheckValidationReport(R, 'BR-HYBRID-16');
    Check(Pos(TLandrixXmlUtf8('<p class="note">The invoice could not be read for display; see the findings.</p>'),
      HtmlInvoiceUtf8(R, '', eln_English, nil, False)) > 0, 'BR-HYBRID-16: invoice not readable');
    { damaged XMP: LX-PDF-11 counts its line in the XMP packet }
    S := BytesStream(XRechnungPdf(True, True));
    try
      ReplaceBytes(S, '</rdf:RDF></x:xmpmeta>', '</rdf:RDX></x:xmpmeta>');
      DV.ValidateStream(S, R);
    finally
      S.Free;
    end;
    Xml := ReportUtf8(R, '');
    CheckEqualsStr('xmp:LX-PDF-11:error', Findings(R), 'damaged XMP findings');
    Check(R[0].Line > 0, 'damaged XMP line');
    Check(Pos(TLandrixXmlUtf8('rule="LX-PDF-11" severity="error" line="') + IntUtf8(R[0].Line) +
      TLandrixXmlUtf8('" column="') + IntUtf8(R[0].Column) + TLandrixXmlUtf8('" positionIn="xmp"'),
      Xml) > 0, 'LX-PDF-11 line in the XMP packet');
    CheckValidationReport(R, 'damaged XMP');
    { at the stream position; the same into a file }
    Xml := ReportUtf8(R, 'invoice.pdf');
    S := BytesStream('junk');
    try
      S.Position := 4;
      W.DocumentName := 'invoice.pdf';
      W.WriteToStream(R, S);
      CheckEquals(4 + Length(Xml), Integer(S.Size), 'report written at the position');
      Written := '';
      SetLength(Written, Integer(S.Size) - 4);
      Move((PAnsiChar(S.Memory) + 4)^, PAnsiChar(Written)^, Length(Written));
      Check(Written = AnsiString(Xml), 'report bytes in the stream');
      FileName := ExtractFilePath(ParamStr(0)) + 'validation-report-test.xml';
      W.SaveToFile(R, FileName);
      S.LoadFromFile(FileName);
      DeleteTestFile(FileName);
      CheckEquals(Length(Xml), Integer(S.Size), 'report file size');
      Written := '';
      SetLength(Written, Integer(S.Size));
      Move(S.Memory^, PAnsiChar(Written)^, Length(Written));
      Check(Written = AnsiString(Xml), 'report file bytes');
      { no result: an exception, nothing written }
      S.Clear;
      Raised := False;
      try
        W.WriteToStream(nil, S);
      except
        on ELandrixEInvoiceError do
          Raised := True;
      end;
      Check(Raised, 'no result raises');
      CheckEquals(0, Integer(S.Size), 'no result: nothing written');
    finally
      S.Free;
    end;
    { with the test configuration: its name, the scenario, the KoSIT step }
    V := NewValidator;
    DV.Options.Configuration := V;
    DV.ValidateFile(DataDir + 'doc-a-13.xml', R);
    CheckEqualsStr('Test configuration', string(R.ConfigurationName), 'configuration name');
    CheckEquals(Ord(efs_Schematron), Ord(R[0].Step), 'doc-a-13: Schematron step');
    CheckEquals(Ord(efs_None), Ord(R[1].Step), 'doc-a-13: reading has no step');
    Xml := ReportUtf8(R, '');
    Check(Pos(TLandrixXmlUtf8('configuration="Test configuration" scenario="Test A"'), Xml) > 0,
      'report: configuration and scenario');
    Check(Pos(TLandrixXmlUtf8('step="schematron"'), Xml) > 0, 'report: Schematron step');
    CheckStatus(R, evr_Failed, evr_Failed, evr_NotRun, 'doc-a-13');
    DV.ValidateFile(DataDir + 'doc-broken.xml', R);
    CheckEquals(Ord(efs_Wellformedness), Ord(R[0].Step), 'broken: well-formedness step');
    CheckStatus(R, evr_NotRun, evr_Failed, evr_NotRun, 'broken');
    ValidateBytes(DV, InvoiceBytes(TLandrixEInvoiceTargets.XRechnung('3.0', esy_UBL), True), R);
    CheckEquals(Ord(efs_None), Ord(R[0].Step), 'no scenario: no step');
    CheckEqualsStr('', string(R.ScenarioName), 'no scenario: name');
    CheckEqualsStr('Test configuration', string(R.ConfigurationName), 'no scenario: configuration name');
    DV.Options.Configuration := nil;
    DV.ValidateFile(DataDir + 'doc-a-5.xml', R);
    CheckEqualsStr('', string(R.ConfigurationName), 'no KoSIT: no configuration name');
    CheckStatus(R, evr_Failed, evr_NotRun, evr_NotRun, 'no KoSIT');
  finally
    W.Free;
    R.Free;
    DV.Free;
    V.Free;
  end;
end;

{ The HTML page: written at the stream position, the same into a file, no
  result raises; text from outside is escaped. CheckStatus and the corpus
  tests read every other page back (CheckValidationHtml). }
procedure TestDocumentHtml;
var
  DV: TLandrixEInvoiceDocumentValidator;
  R: TLandrixEInvoiceDocumentValidation;
  W: TLandrixEInvoiceValidationHtmlWriter;
  S: TMemoryStream;
  Html: TLandrixXmlUtf8;
  Written: AnsiString;
  FileName: string;
  Raised: Boolean;
begin
  DV := TLandrixEInvoiceDocumentValidator.Create;
  R := TLandrixEInvoiceDocumentValidation.Create;
  W := TLandrixEInvoiceValidationHtmlWriter.Create;
  try
    CheckEquals(Ord(eln_English), Ord(W.Language), 'English by default');
    CheckValidationHtml(R, eln_English, 'new result');
    Html := HtmlUtf8(R, '', eln_English);
    Check(Pos(TLandrixXmlUtf8('<p>No findings.</p>'), Html) > 0, 'no findings');
    Check(Pos(TLandrixXmlUtf8('<p class="document">'), Html) = 0, 'no document name');
    ValidateBytes(DV, XRechnungPdf(False, False), R);
    Html := HtmlUtf8(R, 'invoice.pdf', eln_German);
    S := BytesStream('junk');
    try
      S.Position := 4;
      W.DocumentName := 'invoice.pdf';
      W.Language := eln_German;
      W.WriteToStream(R, S);
      CheckEquals(4 + Length(Html), Integer(S.Size), 'page written at the position');
      Written := '';
      SetLength(Written, Integer(S.Size) - 4);
      Move((PAnsiChar(S.Memory) + 4)^, PAnsiChar(Written)^, Length(Written));
      Check(Written = AnsiString(Html), 'page bytes in the stream');
      FileName := ExtractFilePath(ParamStr(0)) + 'validation-report-test.html';
      W.SaveToFile(R, FileName);
      S.LoadFromFile(FileName);
      DeleteTestFile(FileName);
      CheckEquals(Length(Html), Integer(S.Size), 'page file size');
      Written := '';
      SetLength(Written, Integer(S.Size));
      Move(S.Memory^, PAnsiChar(Written)^, Length(Written));
      Check(Written = AnsiString(Html), 'page file bytes');
      S.Clear;
      Raised := False;
      try
        W.WriteToStream(nil, S);
      except
        on ELandrixEInvoiceError do
          Raised := True;
      end;
      Check(Raised, 'no result raises');
      CheckEquals(0, Integer(S.Size), 'no result: nothing written');
    finally
      S.Free;
    end;
    { the PDF without XMP: level 3 and PDF/A 6.6.2.1-1; a CR stays a CR }
    Html := HtmlUtf8(R, 'a'#13#10'b', eln_English);
    Check(Pos(TLandrixXmlUtf8('<p class="counts">2 errors, 0 warnings, 0 infos, 1 predicted, 0 advisory</p>'), Html) > 0,
      'error count');
    Check(Pos(TLandrixXmlUtf8('<p class="document">a&#13;'#10'b</p>'), Html) > 0, 'CR as a reference');
    { markup in a name is text }
    Html := HtmlUtf8(R, '<b>a & "c"</b>', eln_English);
    Check(Pos(TLandrixXmlUtf8('<title>Validation report: &lt;b&gt;a &amp; &quot;c&quot;&lt;/b&gt;</title>'), Html) > 0,
      'name escaped in the title');
    Check(Pos(TLandrixXmlUtf8('<p class="document">&lt;b&gt;a &amp; &quot;c&quot;&lt;/b&gt;</p>'), Html) > 0,
      'name escaped');
  finally
    W.Free;
    R.Free;
    DV.Free;
  end;
end;

{ Characters XML does not allow, here in the names of a PDF, become U+FFFD;
  the report stays valid and says so. }
procedure TestDocumentReportSanitize;
var
  DV: TLandrixEInvoiceDocumentValidator;
  R: TLandrixEInvoiceDocumentValidation;
  Invoice: AnsiString;
  Xml, Fffd: TLandrixXmlUtf8;
  Target: TLandrixEInvoiceTarget;
begin
  Fffd := Utf8Bytes([$EF, $BF, $BD]);
  DV := TLandrixEInvoiceDocumentValidator.Create;
  R := TLandrixEInvoiceDocumentValidation.Create;
  try
    Target := TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII);
    Invoice := InvoiceBytes(Target, True);
    { a control character in a PDFDocEncoding name }
    ValidateBytes(DV, BuildHybridPdf('x'#1'.xml', Invoice, Target, True), R);
    Check((R.Pdf <> nil) and (Pos(WideChar(1), R.Pdf.InvoiceFileName) > 0), 'control character read');
    Xml := ReportUtf8(R, 'a'#11'b.pdf');
    CheckEqualsStr('', ReportSchemaErrors(Xml), 'control character: report valid');
    Check(Pos(TLandrixXmlUtf8('name="a') + Fffd + TLandrixXmlUtf8('b.pdf"'), Xml) > 0, 'document name sanitized');
    Check(Pos(TLandrixXmlUtf8('invoiceFileName="x') + Fffd + TLandrixXmlUtf8('.xml"'), Xml) > 0,
      'file name sanitized');
    Check(Pos(TLandrixXmlUtf8('sanitized="true"'), Xml) > 0, 'marked sanitized');
    Xml := HtmlUtf8(R, 'a'#11'b.pdf', eln_English);
    Check(Pos(TLandrixXmlUtf8('<p class="document">a') + Fffd + TLandrixXmlUtf8('b.pdf</p>'), Xml) > 0,
      'HTML: document name sanitized');
    Check(Pos(TLandrixXmlUtf8('replaced by U+FFFD.'), Xml) > 0, 'HTML: says so');
    Xml := HtmlUtf8(R, 'a.pdf', eln_German);
    Check(Pos(TLandrixXmlUtf8('x') + Fffd + TLandrixXmlUtf8('.xml'), Xml) > 0, 'HTML: file name sanitized');
    Check(Pos(TLandrixXmlUtf8('durch U+FFFD ersetzt.'), Xml) > 0, 'HTML: says so in German');
    CheckValidationReport(R, 'control character');
    { UTF-16: U+FFFE and a high surrogate without its partner }
    ValidateBytes(DV, BuildHybridPdf(Bytes([$FE, $FF, $FF, $FE, $D8, $00, $00, Ord('.'), $00, Ord('x'), $00, Ord('m'),
      $00, Ord('l')]), Invoice, Target, True), R);
    Xml := ReportUtf8(R, '');
    CheckEqualsStr('', ReportSchemaErrors(Xml), 'UTF-16: report valid');
    Check((R.Pdf <> nil) and (Pos(WideChar($D800), R.Pdf.InvoiceFileName) > 0), 'UTF-16: lone surrogate read');
    Check(Pos(TLandrixXmlUtf8('invoiceFileName="') + Fffd + Fffd + TLandrixXmlUtf8('.xml"'), Xml) > 0,
      'UTF-16: file name sanitized');
    CheckValidationReport(R, 'UTF-16');
  finally
    R.Free;
    DV.Free;
  end;
end;

{ ReplaceUtf8, and AOld must be in S. }
function Mutated(const S, AOld, ANew: TLandrixXmlUtf8): TLandrixXmlUtf8;
begin
  Check(Pos(AOld, S) > 0, 'schema test: "' + LandrixXmlUtf8ToString(AOld) + '" not in the report');
  Result := ReplaceUtf8(S, AOld, ANew);
end;

{ The schema: a minor version may add attributes and trailing elements; the
  closed enumerations, the major version and the six parts are fixed, the
  classifying enumerations are open; several documents and recipients are
  valid. }
procedure TestReportSchema;
var
  R: TLandrixEInvoiceDocumentValidation;
  Xml, Doc2, Vat: TLandrixXmlUtf8;
begin
  R := TLandrixEInvoiceDocumentValidation.Create;
  try
    Xml := ReportUtf8(R, '');
  finally
    R.Free;
  end;
  CheckEqualsStr('', ReportSchemaErrors(Xml), 'new result valid');
  { the VAT counters (2.2): three counts each; the class is an open
    enumeration. The tests below work on the findings without them. }
  Vat := ' vatMapping="' + LandrixEInvoiceVatMappingVersion + '" vatFormat="0 0 0" vatPotential="0 0 0" ' +
    'vatUnrelated="0 0 0" vatUnknown="0 0 0" groupMapping="' + LandrixEInvoiceGroupMappingVersion + '"/>';
  Check(ReportSchemaErrors(Mutated(Xml, 'vatFormat="0 0 0"', 'vatFormat="0 0"')) <> '', 'two VAT counts invalid');
  Check(ReportSchemaErrors(Mutated(Xml, 'vatFormat="0 0 0"', 'vatFormat="0 x 0"')) <> '', 'VAT count x invalid');
  CheckEqualsStr('', ReportSchemaErrors(Mutated(Xml, Vat, '/>')), 'findings without VAT counters valid');
  Xml := Mutated(Xml, Vat, '/>');
  CheckEqualsStr('', ReportSchemaErrors(Mutated(Xml, '<findings errors="0" warnings="0" infos="0" predicted="0" advisory="0"/>',
    '<findings errors="1" warnings="0" infos="0" predicted="0" advisory="0"><finding part="kosit" severity="error" ' +
    'vatRelevance="legal" vatReferences="x"><text>t</text></finding></findings>')), 'unknown VAT relevance valid');
  Check(ReportSchemaErrors(Mutated(Xml, '<findings errors="0" warnings="0" infos="0" predicted="0" advisory="0"/>',
    '<findings errors="1" warnings="0" infos="0" predicted="0" advisory="0"><finding part="kosit" severity="error" ' +
    'vatRelevance=""><text>t</text></finding></findings>')) <> '', 'empty VAT relevance invalid');
  { the group (2.3) is an open enumeration too }
  CheckEqualsStr('', ReportSchemaErrors(Mutated(Xml, '<findings errors="0" warnings="0" infos="0" predicted="0" advisory="0"/>',
    '<findings errors="1" warnings="0" infos="0" predicted="0" advisory="0"><finding part="kosit" severity="error" ' +
    'group="authority"><text>t</text></finding></findings>')), 'unknown group valid');
  Check(ReportSchemaErrors(Mutated(Xml, '<findings errors="0" warnings="0" infos="0" predicted="0" advisory="0"/>',
    '<findings errors="1" warnings="0" infos="0" predicted="0" advisory="0"><finding part="kosit" severity="error" ' +
    'group=""><text>t</text></finding></findings>')) <> '', 'empty group invalid');
  CheckEqualsStr('', ReportSchemaErrors(Mutated(Xml, '2" version="2.3"', '2" version="2.4" future="x"')),
    'minor version with a new attribute');
  CheckEqualsStr('', ReportSchemaErrors(Mutated(Xml, '</validationReport>',
    '<future xmlns="urn:example:future"/></validationReport>')), 'minor version with a new element');
  CheckEqualsStr('', ReportSchemaErrors(Mutated(Xml, '</parts>', '<future xmlns="urn:example:future"/></parts>')),
    'minor version with a new element in parts');
  CheckEqualsStr('', ReportSchemaErrors(Mutated(Xml, 'predicted="0" advisory="0"/>',
    'predicted="0" advisory="0"><future xmlns="urn:example:future"/></findings>')), 'minor version with a new element in findings');
  Check(ReportSchemaErrors(Mutated(Xml, '</parts>', '</parts><verdict>accepted</verdict>')) <> '',
    'second verdict invalid');
  Check(ReportSchemaErrors(Mutated(Xml, '<verdict>', '<future xmlns="urn:example:future"/><verdict>')) <> '',
    'foreign element before the verdict invalid');
  Check(ReportSchemaErrors(Mutated(Xml, '<part name="kosit"', '<part name="read"')) <> '',
    'a part twice invalid');
  Check(ReportSchemaErrors(Mutated(Xml, '2" version="2.3"', '2" version="3.0"')) <> '', 'major version 3 invalid');
  Check(ReportSchemaErrors(Mutated(Xml, '2" version="2.3"', '2" version="1.1"')) <> '', 'version 1 invalid');
  { the classifying enumerations are open, the others closed }
  CheckEqualsStr('', ReportSchemaErrors(Mutated(Xml, '<part name="kosit" status="notRun"/>',
    '<part name="kosit" status="notRun" configurationChoice="byDate" configurationKind="einvoiceX"/>')),
    'unknown configuration choice and kind valid');
  CheckEqualsStr('', ReportSchemaErrors(Mutated(Xml, '<verdict>', '<specification standard="nlcius" ' +
    'syntax="ubl" profile="custom"/><verdict>')), 'unknown standard and profile valid');
  CheckEqualsStr('', ReportSchemaErrors(Mutated(Xml, '<findings', '<pdf hybridKind="orderX" ' +
    'factsChecked="false"/><findings')), 'unknown hybrid kind valid');
  Check(ReportSchemaErrors(Mutated(Xml, '<verdict>', '<specification standard="xrechnung" ' +
    'syntax="edifact"/><verdict>')) <> '', 'unknown syntax invalid');
  Check(ReportSchemaErrors(Mutated(Xml, '<part name="kosit" status="notRun"/>',
    '<part name="kosit" status="notRun" configurationChoice=""/>')) <> '', 'empty configuration choice invalid');
  { several documents; a recipient with its finding }
  CheckEqualsStr('', ReportSchemaErrors(Mutated(Xml, '</document>', '</document>' +
    Copy(Xml, Pos(TLandrixXmlUtf8('<document'), Xml), Pos(TLandrixXmlUtf8('</document>'), Xml) + 11 -
    Pos(TLandrixXmlUtf8('<document'), Xml)))), 'two documents valid');
  CheckEqualsStr('', ReportSchemaErrors(Mutated(Xml, '<findings errors="0" warnings="0" infos="0" predicted="0" advisory="0"/>',
    '<recipient name="authority" status="failed"/><findings errors="1" warnings="0" infos="0" predicted="0" advisory="0">' +
    '<finding recipient="authority" rule="X-1" severity="error"><text>t</text></finding></findings>')),
    'recipient valid');
  Check(ReportSchemaErrors(Mutated(Xml, '<findings errors="0" warnings="0" infos="0" predicted="0" advisory="0"/>',
    '<recipient name="authority" status="failed"/><findings errors="1" warnings="0" infos="0" predicted="0" advisory="0">' +
    '<finding recipient="portal" rule="X-1" severity="error"><text>t</text></finding></findings>')) <> '',
    'unknown recipient invalid');
  Check(ReportSchemaErrors(Mutated(Xml, '<findings errors="0" warnings="0" infos="0" predicted="0" advisory="0"/>',
    '<recipient name="a" status="failed"/><recipient name="a" status="passed"/>' +
    '<findings errors="0" warnings="0" infos="0" predicted="0" advisory="0"/>')) <> '', 'a recipient twice invalid');
  { part and recipient together: XSD 1.0 (cvc-identity-constraint.3) and
    .NET reject it, the field of the key findingSource selects two nodes.
    Xerces takes the attributes of one element from a union as one value
    (the first branch), and LandrixXml follows Xerces on purpose: valid }
  CheckEqualsStr('', ReportSchemaErrors(Mutated(Xml, '<findings errors="0" warnings="0" infos="0" predicted="0" advisory="0"/>',
    '<recipient name="authority" status="failed"/><findings errors="1" warnings="0" infos="0" predicted="0" advisory="0">' +
    '<finding part="kosit" recipient="authority" rule="X-1" severity="error"><text>t</text></finding></findings>')),
    'part and recipient together valid as in Xerces');
  Check(ReportSchemaErrors(Mutated(Xml, '<findings errors="0" warnings="0" infos="0" predicted="0" advisory="0"/>',
    '<findings errors="1" warnings="0" infos="0" predicted="0" advisory="0"><finding severity="error"><text>t</text></finding>' +
    '</findings>')) <> '', 'neither part nor recipient invalid');
  Check(ReportSchemaErrors(Mutated(Xml, '<findings errors="0" warnings="0" infos="0" predicted="0" advisory="0"/>',
    '<recipient name=" " status="failed"/><findings errors="1" warnings="0" infos="0" predicted="0" advisory="0">' +
    '<finding recipient=" " severity="error"><text>t</text></finding></findings>')) <> '', 'blank recipient invalid');
  { the recipients belong to their document }
  Doc2 := Mutated(Xml, '<findings errors="0" warnings="0" infos="0" predicted="0" advisory="0"/>',
    '<recipient name="a" status="failed"/><findings errors="1" warnings="0" infos="0" predicted="0" advisory="0">' +
    '<finding recipient="a" severity="error"><text>t</text></finding></findings>');
  Doc2 := Copy(Doc2, Pos(TLandrixXmlUtf8('<document'), Doc2), Pos(TLandrixXmlUtf8('</document>'), Doc2) + 11 -
    Pos(TLandrixXmlUtf8('<document'), Doc2));
  CheckEqualsStr('', ReportSchemaErrors(Mutated(Xml, '</document>', '</document>' + Doc2)),
    'two documents with recipients valid');
  Check(ReportSchemaErrors(Mutated(Xml, '</document>', '</document>' +
    Mutated(Doc2, '<recipient name="a" status="failed"/>', ''))) <> '', 'recipient of another document invalid');
  Check(ReportSchemaErrors(Mutated(Xml, '2" version="2.3"', '2" version="2.01"')) <> '', 'version 2.01 invalid');
  Check(ReportSchemaErrors(Mutated(Xml, '<verdict>incomplete</verdict>', '<verdict>maybe</verdict>')) <> '',
    'unknown verdict invalid');
  Check(ReportSchemaErrors(Mutated(Xml, '<part name="read" status="notRun"/>', '')) <> '',
    'six parts invalid');
  Check(ReportSchemaErrors(Mutated(Xml, 'status="notRun"', 'status="skipped"')) <> '', 'unknown status invalid');
end;

{ an invoice for ATarget whose invoice number has a right-to-left override
  (LX-ID-01) }
function AdvisoryBytes(const ATarget: TLandrixEInvoiceTarget): AnsiString;
var
  Invoice: TLandrixInvoice;
  Xml: TLandrixXmlUtf8;
begin
  Invoice := TLandrixInvoice.Create;
  try
    FillComplete(Invoice);
    Invoice.InvoiceNumber := Invoice.InvoiceNumber + TLandrixEInvoiceString(Wide([$202E])) + '7';
    Xml := TLandrixEInvoice.SaveToUtf8(Invoice, ATarget, [eio_WriteDespiteErrors]);
  finally
    Invoice.Free;
  end;
  Result := '';
  SetLength(Result, Length(Xml));
  if Length(Xml) > 0 then
    Move(PAnsiChar(Xml)^, PAnsiChar(Result)^, Length(Xml));
end;

type
  { advisory checks that add a hint (as an error, which the validation
    lowers to a warning) and then stop }
  TStoppingValidator = class(TLandrixEInvoiceDocumentValidator)
  protected
    procedure Advise(AInvoice: TLandrixInvoice; const ATarget: TLandrixEInvoiceTarget; AReported: TStrings;
      ADiagnostics: TLandrixEInvoiceDiagnostics); override;
  end;

{$IFDEF FPC}
  {$PUSH}
  {$WARN 5024 OFF}
{$ENDIF}
procedure TStoppingValidator.Advise(AInvoice: TLandrixInvoice; const ATarget: TLandrixEInvoiceTarget;
  AReported: TStrings; ADiagnostics: TLandrixEInvoiceDiagnostics);
begin
  ADiagnostics.AddDiagnostic(edk_RuleViolation, 'InvoiceNumber', 0, 0, 0, 'before the stop').Severity := eds_Error;
  raise Exception.Create('advisory stopped');
end;
{$IFDEF FPC}
  {$POP}
  { FPC 3.3.1 loses this setting of LandrixEInvoice.inc at $POP }
  {$IFNDEF VER3_2_2}
    {$IFNDEF VER3_2_3}
      {$WARN 6060 OFF}
    {$ENDIF}
  {$ENDIF}
{$ENDIF}

{ The VAT relevance: anchors of the mapping (docs/vat-relevance.md) and
  where the validator marks format errors. }
procedure TestVatRelevance;

  procedure CheckRule(const ARuleID: string; AClass: TLandrixEInvoiceVatRuleClass; const ARefs: string);
  var
    Refs: TLandrixEInvoiceString;
  begin
    CheckEquals(Ord(AClass), Ord(LandrixEInvoiceVatRuleClass(TLandrixEInvoiceString(ARuleID), Refs)),
      ARuleID + ' class');
    CheckEqualsStr(ARefs, string(Refs), ARuleID + ' references');
  end;

  procedure CheckGroup(const ARuleID: string; AGroup: TLandrixEInvoiceRuleGroup);
  begin
    CheckEquals(Ord(AGroup), Ord(LandrixEInvoiceRuleGroup(TLandrixEInvoiceString(ARuleID))), ARuleID + ' group');
  end;

  function HasVat(R: TLandrixEInvoiceDocumentValidation; APart: TLandrixEInvoiceValidationPart;
    ARelevance: TLandrixEInvoiceVatRelevance): Boolean;
  var
    I: Integer;
  begin
    Result := False;
    for I := 0 to R.FindingCount - 1 do
      if (R[I].Part = APart) and (R[I].VatRelevance = ARelevance) then
        Result := True;
  end;

var
  V: TLandrixEInvoiceKositValidator;
  DV: TLandrixEInvoiceDocumentValidator;
  R: TLandrixEInvoiceDocumentValidation;
  I: Integer;
begin
  { the mapping: BT-10 is routing information (BMF letter of 15.10.2025,
    Rn. 35a), BR-CO-25 asks for a due date or payment terms, the VAT
    breakdown concerns Nr. 7 and Nr. 8 }
  CheckRule('BR-DE-15', evrc_Unrelated, '');
  CheckRule('BR-CO-25', evrc_Unrelated, '');
  CheckRule('BR-CO-14', evrc_Potential, '14(4) Nr. 8');
  CheckRule('BR-CO-17', evrc_Potential, '14(4) Nr. 7; 14(4) Nr. 8');
  CheckRule('BR-S-09', evrc_Potential, '14(4) Nr. 7; 14(4) Nr. 8');
  CheckRule('BR-DE-TMP-32', evrc_Potential, '14(4) Nr. 6');
  CheckRule('BR-CO-16', evrc_Potential, '14(4) Nr. 7; 14(5) S. 2');
  CheckRule('BR-02', evrc_Potential, '14(4) Nr. 4');
  { IGIC and IPSI under their new names, the EXTENDED form of BR-xx-01 }
  CheckRule('BR-IG-08', evrc_Potential, '14(4) Nr. 7; 14(4) Nr. 8');
  CheckRule('BR-FXEXT-S-01', evrc_Potential, '14(4) Nr. 8');
  { an element outside the core, the PDF container, unknown identifiers }
  CheckRule('UBL-CR-001', evrc_Unrelated, '');
  CheckRule('PDFA-6.1.2-1', evrc_Unrelated, '');
  CheckRule('LX-PDF-11', evrc_Unrelated, '');
  CheckRule('BR-HYBRID-16', evrc_Unknown, '');
  { rules outside the repository (external-rules.json): Peppol 3.1.0 with
    its EN 16931 1.3.17 rules, the Factur-X asserts by the checked path, an
    extension field, a Factur-X report }
  CheckRule('UBL-SR-57', evrc_Potential, '14(4) Nr. 1');
  CheckRule('PEPPOL-EN16931-R141', evrc_Potential, '14(4) Nr. 1; 14a(1) S. 3; 14a(3) S. 1, 2; 14a(7)');
  CheckRule('FX-SCH-A-000030', evrc_Potential, '14(4) Nr. 1');
  CheckRule('FX-SCH-A-000632', evrc_Unrelated, '');
  CheckRule('FX-SCH-R-001559', evrc_Unrelated, '');
  { MINIMUM or BASIC WL between German parties: no permitted e-invoice }
  CheckRule('LX-DE-01', evrc_Format, '');
  CheckRule('BR-HYBRID-DE-01', evrc_Format, '');
  CheckRule('BR-HYBRID-DE-02', evrc_Format, '');
  CheckRule('cvc-datatype-valid.1.2.1', evrc_Unknown, '');
  CheckRule('T-04', evrc_Unknown, '');
  CheckRule('', evrc_Unknown, '');
  CheckRule('PDFA-', evrc_Unknown, '');
  { the finding groups (docs/finding-groups.md): by the terms a rule names
    (the majority), by family, by the path it checks, by decision }
  CheckGroup('BR-06', ergr_Parties);
  CheckGroup('BR-CO-10', ergr_Amounts);
  CheckGroup('BR-CO-14', ergr_Tax);
  CheckGroup('BR-CO-25', ergr_Payment);
  CheckGroup('BR-CL-16', ergr_Payment);
  CheckGroup('BR-DE-15', ergr_References);
  CheckGroup('BR-16', ergr_Lines);
  CheckGroup('BR-S-08', ergr_Tax);
  CheckGroup('UBL-CR-001', ergr_Form);
  CheckGroup('CII-SR-003', ergr_Form);
  CheckGroup('FX-SCH-A-000030', ergr_Parties);
  CheckGroup('FX-SCH-R-001559', ergr_Form);
  CheckGroup('BR-HYBRID-16', ergr_File);
  CheckGroup('PDFA-6.1.2-1', ergr_File);
  CheckGroup('LX-DE-01', ergr_Form);
  CheckGroup('LX-PL-02', ergr_Payment);
  CheckGroup('T-04', ergr_Unknown);
  CheckGroup('', ergr_Unknown);
  CheckGroup('PDFA-', ergr_Unknown);
  V := NewValidator;
  DV := NewDocumentValidator(V);
  R := TLandrixEInvoiceDocumentValidation.Create;
  try
    { not well-formed and not schema-valid: format errors }
    DV.ValidateFile(DataDir + 'doc-broken.xml', R);
    CheckEqualsStr('kosit:generic-error:error', Findings(R), 'broken findings');
    CheckEquals(Ord(evat_Format), Ord(R[0].VatRelevance), 'broken: format');
    CheckEquals(1, R.VatCount(evat_Format, eds_Error), 'broken: one format error');
    CheckEquals(Ord(efg_Form), Ord(R[0].Group), 'broken: group form');
    CheckEquals(1, R.GroupCount(efg_Form, eds_Error), 'broken: one form error');
    DV.ValidateFile(DataDir + 'doc-a-abc.xml', R);
    Check(R.FindingCount > 0, 'abc findings');
    for I := 0 to R.FindingCount - 1 do
      if R[I].Step = efs_XmlSchema then
      begin
        CheckEquals(Ord(evat_Format), Ord(R[I].VatRelevance), 'abc: schema error ' + IntToStr(I) + ' format');
        CheckEquals(Ord(efg_Form), Ord(R[I].Group), 'abc: schema error ' + IntToStr(I) + ' group');
      end;
    CheckValidationReport(R, 'abc');
    { a rule the mapping does not know; reading is no rule finding }
    DV.ValidateFile(DataDir + 'doc-a-13.xml', R);
    CheckEqualsStr('kosit:T-04:error read::error', Findings(R), 'doc-a-13 findings');
    CheckEquals(Ord(evat_Unknown), Ord(R[0].VatRelevance), 'T-04 unknown');
    CheckEquals(Ord(evat_None), Ord(R[1].VatRelevance), 'reading: no class');
    CheckEquals(Ord(efg_Unknown), Ord(R[0].Group), 'T-04 group unknown');
    CheckEquals(Ord(efg_None), Ord(R[1].Group), 'reading: no group');
    CheckEquals(1, R.VatCount(evat_Unknown, eds_Error), 'doc-a-13: one unknown error');
  finally
    R.Free;
    DV.Free;
    V.Free;
  end;
  DV := TLandrixEInvoiceDocumentValidator.Create;
  R := TLandrixEInvoiceDocumentValidation.Create;
  try
    { the predicted BR-DE-15 of an embedded invoice: unrelated }
    ValidateBytes(DV, XRechnungPdf(False, True), R);
    CheckEqualsStr('model:BR-DE-15:error:predicted', Findings(R), 'BR-DE-15 PDF findings');
    CheckEquals(Ord(evat_Unrelated), Ord(R[0].VatRelevance), 'BR-DE-15 unrelated');
    CheckEquals(1, R.VatCount(evat_Unrelated, eds_Error), 'BR-DE-15 counted without KoSIT');
    { the invoice was extracted, the XMP is missing: no format error }
    ValidateBytes(DV, XRechnungPdf(True, False), R);
    CheckEqualsStr('xmp:LX-PDF-11:error pdfa:PDFA-6.6.2.1-1:error', Findings(R), 'no XMP findings');
    Check(not HasVat(R, evp_PdfMetadata, evat_Format) and not HasVat(R, evp_PdfA, evat_Format), 'no XMP: no format');
    CheckEquals(2, R.VatCount(evat_Unrelated, eds_Error), 'no XMP: two unrelated errors');
    { an empty embedded invoice: nothing to extract, a format error }
    ValidateBytes(DV, BuildHybridPdf('xrechnung.xml', '', TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII), True), R);
    Check(Pos('pdf:BR-HYBRID-16:error', Findings(R)) = 1, 'empty invoice findings: ' + Findings(R));
    CheckEquals(Ord(evat_Format), Ord(R[0].VatRelevance), 'empty invoice: format');
    CheckValidationReport(R, 'empty invoice');
    { an embedded invoice that is not well-formed was extracted: BR-HYBRID-16
      is not classified (reading reports it as well, without a class) }
    ValidateBytes(DV, BuildHybridPdf('xrechnung.xml', '<a>'#10'<b></a>', TLandrixEInvoiceTargets.XRechnung('3.0',
      esy_CII), True), R);
    Check(Pos('pdf:BR-HYBRID-16:error', Findings(R)) = 1, 'broken invoice findings: ' + Findings(R));
    CheckEquals(Ord(evat_Unknown), Ord(R[0].VatRelevance), 'broken invoice: BR-HYBRID-16 unknown');
  finally
    R.Free;
    DV.Free;
  end;
end;

{ The advisory checks: a hint in the part evp_Advisory, counted apart; the
  verdict stays the same without them and when they stop, for each of the
  three verdicts (XML without KoSIT: incomplete, a hybrid PDF with the
  KoSIT XRechnung configuration: accepted, skipped without it, a PDF
  without XMP: rejected). }
procedure TestDocumentAdvisory;
var
  DV, Off: TLandrixEInvoiceDocumentValidator;
  Stop: TStoppingValidator;
  R: TLandrixEInvoiceDocumentValidation;
  Cfg: TLandrixEInvoiceKositValidator;
  Docs: array[0..2] of AnsiString;
  Expected: array[0..2] of TLandrixEInvoiceVerdict;
  Verdict: TLandrixEInvoiceVerdict;
  I, J, Hints: Integer;
  What: string;
  Xml: TLandrixXmlUtf8;
begin
  Docs[0] := AdvisoryBytes(TLandrixEInvoiceTargets.XRechnung('3.0', esy_UBL));
  Docs[1] := BuildHybridPdf('xrechnung.xml', AdvisoryBytes(TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII)),
    TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII), True);
  Docs[2] := BuildHybridPdf('xrechnung.xml', AdvisoryBytes(TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII)),
    TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII), False);
  Cfg := NewKositValidator;
  DV := TLandrixEInvoiceDocumentValidator.Create;
  Off := TLandrixEInvoiceDocumentValidator.Create;
  Stop := TStoppingValidator.Create;
  R := TLandrixEInvoiceDocumentValidation.Create;
  try
    Check(DV.Options.Advisory = LandrixEInvoiceAdvisoryTechnical, 'technical families by default');
    { German tax law on request: BASIC WL between German parties as XML gets
      LX-DE-01, as hybrid PDF BR-HYBRID-DE-02 says it and LX-DE-01 stays out }
    Off.Options.Advisory := [eaf_German];
    ValidateBytes(Off, InvoiceBytes(TLandrixEInvoiceTargets.FacturX('1.10', epr_BasicWL), True), R);
    CheckEqualsStr('hint:LX-DE-01:warning', Findings(R), 'LX-DE-01 for XML: ' + Findings(R));
    CheckEquals(Ord(evat_Format), Ord(R[0].VatRelevance), 'LX-DE-01: format');
    CheckEquals(1, R.VatCount(evat_Format, eds_Warning), 'LX-DE-01: one format warning');
    ValidateBytes(Off, BuildHybridPdf('factur-x.xml', InvoiceBytes(TLandrixEInvoiceTargets.FacturX('1.10',
      epr_BasicWL), True), TLandrixEInvoiceTargets.FacturX('1.10', epr_BasicWL), True), R);
    Check(Pos('BR-HYBRID-DE-02', Findings(R)) > 0, 'BR-HYBRID-DE-02 for the PDF: ' + Findings(R));
    for J := 0 to R.FindingCount - 1 do
      if R[J].RuleID = 'BR-HYBRID-DE-02' then
        CheckEquals(Ord(evat_Format), Ord(R[J].VatRelevance), 'BR-HYBRID-DE-02: format');
    Check(Pos('LX-DE-01', Findings(R)) = 0, 'no LX-DE-01 for the PDF: ' + Findings(R));
    Off.Options.Advisory := [];
    Expected[0] := ev_Incomplete;
    Expected[1] := ev_Accepted;
    Expected[2] := ev_Rejected;
    for I := 0 to 2 do
    begin
      What := 'advisory ' + IntToStr(I);
      if (I = 1) and (Cfg = nil) then
      begin
        Skip('advisory: no KoSIT configuration (addons/java-tools), accepted case left out');
        Continue;
      end;
      if I = 1 then
      begin
        DV.Options.Configuration := Cfg;
        Off.Options.Configuration := Cfg;
        Stop.Options.Configuration := Cfg;
      end
      else
      begin
        DV.Options.Configuration := nil;
        Off.Options.Configuration := nil;
        Stop.Options.Configuration := nil;
      end;
      { with the checks: one hint, LX-ID-01 on the invoice number }
      Verdict := ValidateBytes(DV, Docs[I], R);
      CheckEquals(Ord(Expected[I]), Ord(Verdict), What + ': verdict ' + Findings(R));
      What := What + ' (verdict ' + IntToStr(Ord(Verdict)) + ')';
      CheckEquals(Ord(evr_Passed), Ord(R.Status[evp_Advisory]), What + ': advisory passed');
      Hints := 0;
      for J := 0 to R.FindingCount - 1 do
        if R[J].Part = evp_Advisory then
        begin
          Inc(Hints);
          CheckEqualsStr('LX-ID-01', string(R[J].RuleID), What + ': rule');
          CheckEqualsStr('InvoiceNumber', string(R[J].Location), What + ': path');
          CheckEqualsStr('BT-1', string(R[J].Terms), What + ': terms');
          Check(not R[J].Predicted, What + ': not predicted');
          Check(R[J].Found <> '', What + ': found');
        end;
      CheckEquals(1, Hints, What + ': one hint: ' + Findings(R));
      CheckValidationReport(R, What);
      Xml := ReportUtf8(R, '');
      Check(Pos(TLandrixXmlUtf8('" advisory="1"'), Xml) > 0, What + ': advisory counted apart');
      Check(Pos(TLandrixXmlUtf8('<part name="advisory" status="passed"/>'), Xml) > 0, What + ': part in the report');
      { without the checks }
      CheckEquals(Ord(Verdict), Ord(ValidateBytes(Off, Docs[I], R)), What + ': same verdict without');
      CheckEquals(Ord(evr_NotRun), Ord(R.Status[evp_Advisory]), What + ': not run without');
      for J := 0 to R.FindingCount - 1 do
        Check(R[J].Part <> evp_Advisory, What + ': no hint without');
      CheckValidationReport(R, What + ' without');
      { checks that stop: incomplete, a warning, the hint before the stop
        kept as a warning }
      CheckEquals(Ord(Verdict), Ord(ValidateBytes(Stop, Docs[I], R)), What + ': same verdict when stopped');
      CheckEquals(Ord(evr_Incomplete), Ord(R.Status[evp_Advisory]), What + ': incomplete when stopped');
      Hints := 0;
      for J := 0 to R.FindingCount - 1 do
        if R[J].Part = evp_Advisory then
        begin
          Inc(Hints);
          CheckEquals(Ord(eds_Warning), Ord(R[J].Severity), What + ': stop: warning');
        end;
      CheckEquals(2, Hints, What + ': stop: hint and failure: ' + Findings(R));
      CheckEqualsStr('before the stop', string(R[R.FindingCount - 2].Text), What + ': stop: hint kept');
      Check(Pos('advisory stopped', string(R[R.FindingCount - 1].Text)) > 0, What + ': stop: last finding');
      CheckValidationReport(R, What + ' stopped');
    end;
  finally
    R.Free;
    Stop.Free;
    Off.Free;
    DV.Free;
    Cfg.Free;
  end;
end;

{ CreateFromKositFolder: the configurations as their descriptions say; a
  damaged installation raises and names what is wrong. }
procedure TestKositFolder;
var
  Base: string;
  DV: TLandrixEInvoiceDocumentValidator;
  R: TLandrixEInvoiceDocumentValidation;

  procedure Refused(const AFolder, APart: string);
  var
    Raised: Boolean;
    V: TLandrixEInvoiceDocumentValidator;
  begin
    Raised := False;
    V := nil;
    try
      V := TLandrixEInvoiceDocumentValidator.CreateFromKositFolder(AFolder);
    except
      on E: ELandrixEInvoiceError do
      begin
        Raised := True;
        Check(Pos(APart, E.Message) > 0, AFolder + ': message: ' + E.Message);
      end;
    end;
    V.Free;
    Check(Raised, AFolder + ': raises');
  end;

begin
  Base := RepositoryRoot + 'tests' + PathDelim + 'data' + PathDelim + 'kosit-folder' + PathDelim;
  R := TLandrixEInvoiceDocumentValidation.Create;
  try
    { without a trailing delimiter }
    DV := TLandrixEInvoiceDocumentValidator.CreateFromKositFolder(Base + 'good', True);
    try
      CheckEquals(2, DV.Options.ConfigurationCount, 'configurations');
      CheckEqualsStr('Test configuration', string(DV.Options.Configurations[0].Name), 'XRechnung first');
      Check(DV.Options.Configurations[0].KeepSvrl and DV.Options.Configurations[1].KeepSvrl, 'KeepSvrl');
      DV.ValidateFile(DataDir + 'doc-a-5.xml', R);
      CheckEquals(Ord(eck_ZUGFeRD), Ord(R.ConfigurationKind), 'kind of the description, by precedence');
      CheckEquals(2, R.CandidateCount, 'both match');
      DV.ValidateFile(DataDir + 'doc-x-5.xml', R);
      CheckEquals(Ord(ecc_NoMatch), Ord(R.ConfigurationChoice), 'not supported');
      Check(R.FindingCount > 0, 'not supported: a finding');
      Check(Pos('No registered configuration supports this document', string(R[0].Text)) = 1,
        'not supported: ' + string(R[0].Text));
    finally
      DV.Free;
    end;
    DV := TLandrixEInvoiceDocumentValidator.CreateFromKositFolder(Base + 'good');
    try
      Check(not DV.Options.Configurations[0].KeepSvrl, 'KeepSvrl off by default');
    finally
      DV.Free;
    end;
  finally
    R.Free;
  end;
  Refused('', 'no folder given');
  Refused(Base + 'absent', 'no configuration in');
  Refused(Base + 'good' + PathDelim + 'other', 'no configuration in');
  Refused(Base + 'no-description', 'no landrix-einvoice-config.xml in');
  Refused(Base + 'one-damaged', 'no landrix-einvoice-config.xml in');
  Refused(Base + 'not-well-formed', 'landrix-einvoice-config.xml: ');
  Refused(Base + 'unknown-format', 'format 2');
  Refused(Base + 'unknown-kind', 'unknown kind Unknown');
  Refused(Base + 'step-not-mapped', 'names no rule file for test.xsl');
  Refused(Base + 'missing-scenarios', 'scenarios.xml: ');
  Refused(Base + 'missing-rules', 'absent.sch');
  Refused(Base + 'missing-schema', 'absent.xsd');
end;

{ The folder addons/kosit/install-kosit.ps1 wrote, all modules. }
procedure TestKositFolderInstalled;
const
  Modules: array[0..3] of string = ('bis', 'en16931', 'xrechnung', 'zugferd');
var
  Folder, Doc: string;
  DV: TLandrixEInvoiceDocumentValidator;
  R: TLandrixEInvoiceDocumentValidation;
  I: Integer;
begin
  Folder := RepositoryRoot + 'addons' + PathDelim + 'kosit' + PathDelim;
  Doc := KositLocal + 'instances' + PathDelim + 'standard_01.01a-INVOICE_ubl.xml';
  for I := Low(Modules) to High(Modules) do
    if not FileExists(Folder + 'validator-configuration-' + Modules[I] + PathDelim +
       'landrix-einvoice-config.xml') then
    begin
      Skip('not every KoSIT module installed (addons/kosit/install-kosit.ps1)');
      Exit;
    end;
  if not FileExists(Doc) then
  begin
    Skip('no KoSIT test suite (tools/testdata/sync-local.py)');
    Exit;
  end;
  R := nil;
  DV := TLandrixEInvoiceDocumentValidator.CreateFromKositFolder(Folder);
  try
    R := TLandrixEInvoiceDocumentValidation.Create;
    CheckEquals(4, DV.Options.ConfigurationCount, 'configurations');
    CheckEquals(Ord(ev_Accepted), Ord(DV.ValidateFile(Doc, R)), 'accepted: ' + Findings(R));
    CheckEquals(Ord(eck_XRechnung), Ord(R.ConfigurationKind), 'XRechnung');
  finally
    DV.Free;
    R.Free;
  end;
end;

procedure Register;
begin
  RegisterTest('Validator.Scenarios', TestScenarios);
  RegisterTest('Validator.Configuration', TestConfiguration);
  RegisterTest('Validator.Stream', TestStream);
  RegisterTest('Validator.WithoutAcceptMatch', TestWithoutAcceptMatch);
  RegisterTest('Validator.SchematronLimit', TestSchematronLimit);
  RegisterTest('Validator.KositSuite', TestKositSuite);
  RegisterTest('Validation.Xml', TestDocumentXml);
  RegisterTest('Validation.Envelope', TestDocumentEnvelope);
  RegisterTest('Validation.Pdf', TestDocumentPdf);
  RegisterTest('Validation.PdfCorpus', TestDocumentPdfCorpus);
  RegisterTest('Validation.KositSuite', TestDocumentKositSuite);
  RegisterTest('Validation.PdfKosit', TestDocumentPdfKosit);
  RegisterTest('Validation.ConfigurationChoice', TestConfigurationChoice);
  RegisterTest('Validation.KositFolder', TestKositFolder);
  RegisterTest('Validation.KositFolderInstalled', TestKositFolderInstalled);
  RegisterTest('Validation.Report', TestDocumentReport);
  RegisterTest('Validation.ReportSanitize', TestDocumentReportSanitize);
  RegisterTest('Validation.ReportSchema', TestReportSchema);
  RegisterTest('Validation.Html', TestDocumentHtml);
  RegisterTest('Validation.Advisory', TestDocumentAdvisory);
  RegisterTest('Validation.VatRelevance', TestVatRelevance);
end;

procedure RegisterLast;
begin
  RegisterTest('Validator.Outputs', TestOutputs);
  RegisterTest('Validator.EN16931Outputs', TestEN16931Outputs);
  RegisterTest('Validator.PeppolOutputs', TestPeppolOutputs);
  RegisterTest('Validator.ZugferdOutputs', TestZugferdOutputs);
end;

end.
