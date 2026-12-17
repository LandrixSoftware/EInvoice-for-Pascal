{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

program CIICodeProbe;

{ Reads CII invoice files into the CII syntax model and runs
  LandrixEInvoiceCheckCIICodes for each Factur-X profile (MINIMUM to
  EXTENDED; the assert identifiers belong to one profile each). Prints one
  line per file: "file<TAB>status<TAB>rule rule ..." with the status ok or
  exception (also for another root element), and the RuleID of every
  violation. Arguments are files or folders (every *.xml in it). Used by
  tools/rulecheck/fx-code-oracle.py.
  With -cards (before the files): for each Factur-X profile and for
  XRechnung CII (the CII-SR count asserts of EN 16931) the CII writer and
  then LandrixEInvoiceCheckCIICardinality, as LandrixEInvoiceCheckCII runs
  them; prints "PROFILE:rule:level" for every diagnostic with a
  cardinality identifier (the identifiers are shared by the profiles;
  PROFILE is MINIMUM, BASICWL, BASIC, EN16931, EXTENDED or CEN; level is
  error, warning or information; once per diagnostic);
  an exception of the writer or the check gives the status
  check-exception. Used by tools/rulecheck/fx-card-oracle.py. }

{$I LandrixEInvoice.inc}

{$IFDEF MSWINDOWS}
  {$APPTYPE CONSOLE}
{$ENDIF}

uses
  SysUtils,
  Classes,
  LandrixXmlBase,
  LandrixXmlReader,
  LandrixXmlWriter,
  LandrixEInvoiceTypes,
  LandrixEInvoiceDiagnostics,
  LandrixEInvoiceSpecs,
  LandrixEInvoiceCII,
  LandrixEInvoiceCIIReader,
  LandrixEInvoiceCIIWriter,
  LandrixEInvoiceCIICodeRules,
  LandrixEInvoiceCIICardinalityRules;

const
  Profiles: array[0..4] of TLandrixEInvoiceProfile = (epr_Minimum, epr_BasicWL, epr_Basic, epr_EN16931,
    epr_Extended);
  ProfileTokens: array[0..5] of string = ('MINIMUM', 'BASICWL', 'BASIC', 'EN16931', 'EXTENDED', 'CEN');

var
  Cards: Boolean;

{ the CII specification of Factur-X profile I (0..4) or, for 5, of XRechnung
  CII (rule set ers_CEN1316) }
function SpecOf(I: Integer): TLandrixEInvoiceSpec;
var
  K: Integer;
begin
  for K := 0 to LandrixEInvoiceSpecCount - 1 do
  begin
    Result := LandrixEInvoiceSpec(K);
    if Result.Target.Syntax <> esy_CII then
      Continue;
    if (I = 5) and (Result.RuleSet = ers_CEN1316) then
      Exit;
    if (I < 5) and (Result.RuleSet = ers_FacturX110) and (Result.Target.Profile = Profiles[I]) then
      Exit;
  end;
  raise Exception.Create('no specification for ' + ProfileTokens[I]);
end;

const
  LevelTokens: array[TLandrixEInvoiceDiagnosticSeverity] of string = ('information', 'warning', 'error');

{ the cardinality identifiers of AInvoice in profile I, as
  "PROFILE:rule:level" }
function CardRules(CII: TLandrixCIIInvoice; I: Integer): string;
var
  W: TLandrixXmlWriter;
  D: TLandrixEInvoiceDiagnostics;
  J: TLandrixEInvoiceListIndex;
  ID: string;
  Spec: TLandrixEInvoiceSpec;
begin
  Result := '';
  Spec := SpecOf(I);
  D := TLandrixEInvoiceDiagnostics.Create;
  W := TLandrixXmlWriter.Create;
  try
    LandrixEInvoiceWriteCII(CII, W, D, Spec.Target.Profile);
    LandrixEInvoiceCheckCIICardinality(CII, Spec, D, 0);
    for J := 0 to D.Count - 1 do
    begin
      ID := string(D[J].RuleID);
      if (Copy(ID, 1, 9) = 'FX-SCH-A-') or (Copy(ID, 1, 7) = 'CII-SR-') or (ID = 'BR-FXEXT-13') or
         (ID = 'BR-FXEXT-14') then
        Result := Result + ' ' + ProfileTokens[I] + ':' + ID + ':' + LevelTokens[D[J].Severity];
    end;
  finally
    W.Free;
    D.Free;
  end;
end;

function LoadFile(const AFileName: string): TLandrixXmlUtf8;
var
  S: TFileStream;
begin
  Result := '';
  S := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Result, Integer(S.Size));
    if S.Size > 0 then
      S.ReadBuffer(PAnsiChar(Result)^, Integer(S.Size));
  finally
    S.Free;
  end;
end;

procedure Probe(const AFileName: string);
var
  R: TLandrixXmlReader;
  CII: TLandrixCIIInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Rules: string;
  I: Integer;
  J: TLandrixEInvoiceListIndex;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  R := TLandrixXmlReader.Create;
  try
    try
      R.LoadFromUtf8(LoadFile(AFileName));
      CII := LandrixEInvoiceReadCII(R, D);
      try
        D.Clear;
        Rules := '';
        if Cards then
          { an exception of the writer or the check is no unreadable input }
          try
            for I := Low(ProfileTokens) to High(ProfileTokens) do
              Rules := Rules + CardRules(CII, I);
          except
            on E: Exception do
            begin
              WriteLn(ExtractFileName(AFileName), #9'check-exception'#9, E.Message);
              Exit;
            end;
          end
        else
        begin
          for I := Low(Profiles) to High(Profiles) do
            LandrixEInvoiceCheckCIICodes(CII, Profiles[I], D);
          for J := 0 to D.Count - 1 do
            if D[J].Kind = edk_RuleViolation then
              Rules := Rules + ' ' + string(D[J].RuleID);
        end;
        WriteLn(ExtractFileName(AFileName), #9'ok'#9, Trim(Rules));
      finally
        CII.Free;
      end;
    except
      on E: Exception do
        WriteLn(ExtractFileName(AFileName), #9'exception'#9, E.Message);
    end;
  finally
    R.Free;
    D.Free;
  end;
end;

var
  I: Integer;
  SR: TSearchRec;
  Dir: string;
begin
  Cards := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '-cards' then
      Cards := True
    else if DirectoryExists(ParamStr(I)) then
    begin
      Dir := IncludeTrailingPathDelimiter(ParamStr(I));
      if FindFirst(Dir + '*.xml', faAnyFile, SR) = 0 then
      begin
        repeat
          Probe(Dir + SR.Name);
        until FindNext(SR) <> 0;
        FindClose(SR);
      end;
    end
    else
      Probe(ParamStr(I));
end.
