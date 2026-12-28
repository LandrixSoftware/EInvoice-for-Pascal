{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

program RuleCheckProbe;

{ Reads invoice files (CII, UBL invoice or credit note), detects their
  specification, maps them to TLandrixInvoice and runs
  LandrixEInvoiceCheckInvoice. Prints one line per file:
  "file<TAB>status<TAB>rule rule ..." with the status ok, detect (no
  specification found) or exception, and the RuleID of every
  edk_RuleViolation. Arguments are files or folders (every *.xml in it);
  -peppol checks every file against Peppol BIS Billing 3.1 instead of the
  detected specification (the OpenPEPPOL unit tests are fragments without
  cbc:CustomizationID). -cen checks every file against EN 16931 with the
  rules of 1.3.16 (the target XRechnung 3.0 in the syntax of the root
  element), -en16931 against plain EN 16931 with the rules of 1.3.17 (UBL
  only); both for the CEN unit tests, tools/rulecheck/cen-oracle.py.
  -levels appends "(w)" to the RuleID of a
  warning and leaves information out (tools/rulecheck/fx-rule-oracle.py).
  Used by tools/rulecheck/rule-oracle.py, tools/rulecheck/peppol-oracle.py,
  tools/rulecheck/cen-oracle.py and tools/rulecheck/fx-rule-oracle.py. }

{$I LandrixEInvoice.inc}
{$IFDEF MSWINDOWS}
  {$APPTYPE CONSOLE}
{$ENDIF}

uses
  SysUtils,
  Classes,
  LandrixXmlBase,
  LandrixXmlReader,
  LandrixEInvoiceTypes,
  LandrixEInvoiceDiagnostics,
  LandrixEInvoiceSpecs,
  LandrixEInvoiceInvoice,
  LandrixEInvoiceCII,
  LandrixEInvoiceCIIReader,
  LandrixEInvoiceMapCII,
  LandrixEInvoiceUBL,
  LandrixEInvoiceUBLReader,
  LandrixEInvoiceMapUBL,
  LandrixEInvoiceCheck;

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

function RootLocalName(const AXml: TLandrixXmlUtf8): string;
var
  R: TLandrixXmlReader;
begin
  Result := '';
  R := TLandrixXmlReader.Create;
  try
    R.LoadFromUtf8(AXml);
    while R.Read do
      if R.TokenType = xttStartElement then
      begin
        Result := R.LocalName;
        Exit;
      end;
  finally
    R.Free;
  end;
end;

{ Reads AXml (root ARoot) into AInvoice; returns BT-24. }
function ReadModel(const AXml: TLandrixXmlUtf8; const ARoot: string; AInvoice: TLandrixInvoice;
  D: TLandrixEInvoiceDiagnostics): TLandrixEInvoiceString;
var
  R: TLandrixXmlReader;
  CII: TLandrixCIIInvoice;
  UBLInvoice: TLandrixUBLInvoice;
  UBLCreditNote: TLandrixUBLCreditNote;
begin
  R := TLandrixXmlReader.Create;
  try
    R.LoadFromUtf8(AXml);
    if ARoot = 'CrossIndustryInvoice' then
    begin
      CII := LandrixEInvoiceReadCII(R, D);
      try
        LandrixEInvoiceCIIToInvoice(CII, AInvoice, D);
        Result := CII.ExchangedDocumentContext.GuidelineSpecifiedDocumentContextParameter.ID.Value;
      finally
        CII.Free;
      end;
    end
    else if ARoot = 'CreditNote' then
    begin
      UBLCreditNote := LandrixEInvoiceReadUBLCreditNote(R, D);
      try
        LandrixEInvoiceUBLCreditNoteToInvoice(UBLCreditNote, AInvoice, D);
        Result := UBLCreditNote.CustomizationID.Value;
      finally
        UBLCreditNote.Free;
      end;
    end
    else
    begin
      UBLInvoice := LandrixEInvoiceReadUBLInvoice(R, D);
      try
        LandrixEInvoiceUBLInvoiceToInvoice(UBLInvoice, AInvoice, D);
        Result := UBLInvoice.CustomizationID.Value;
      finally
        UBLInvoice.Free;
      end;
    end;
  finally
    R.Free;
  end;
end;

var
  ForcePeppol, ForceCen, ForceEN16931, Levels: Boolean;

procedure Probe(const AFileName: string);
var
  Xml: TLandrixXmlUtf8;
  Root, Rules: string;
  Invoice: TLandrixInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Spec: TLandrixEInvoiceSpec;
  Ext, Found: Boolean;
  CustomizationID: TLandrixEInvoiceString;
  I: TLandrixEInvoiceListIndex;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  Invoice := TLandrixInvoice.Create;
  try
    try
      Xml := LoadFile(AFileName);
      Root := RootLocalName(Xml);
      CustomizationID := ReadModel(Xml, Root, Invoice, D);
      if ForcePeppol then
      begin
        if not LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.PeppolBIS('3.0'), Spec) then
          raise Exception.Create('no Peppol BIS specification');
      end
      else if ForceCen then
      begin
        if Root = 'CrossIndustryInvoice' then
          Found := LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII), Spec)
        else
          Found := LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.XRechnung('3.0', esy_UBL), Spec);
        if not Found then
          raise Exception.Create('no XRechnung 3.0 specification');
      end
      else if ForceEN16931 then
      begin
        if not LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.EN16931('2017.0'), Spec) then
          raise Exception.Create('no EN 16931 specification');
      end
      else if not LandrixEInvoiceDetectSpec(TLandrixEInvoiceString(Root), CustomizationID, Spec, Ext) then
      begin
        WriteLn(ExtractFileName(AFileName), #9'detect'#9);
        Exit;
      end;
      D.Clear;
      LandrixEInvoiceCheckInvoice(Invoice, Spec, D);
      Rules := '';
      for I := 0 to D.Count - 1 do
        if D[I].Kind = edk_RuleViolation then
        begin
          if not Levels then
            Rules := Rules + ' ' + string(D[I].RuleID)
          else if D[I].Severity = eds_Error then
            Rules := Rules + ' ' + string(D[I].RuleID)
          else if D[I].Severity = eds_Warning then
            Rules := Rules + ' ' + string(D[I].RuleID) + '(w)';
        end;
      WriteLn(ExtractFileName(AFileName), #9'ok'#9, Trim(Rules));
    except
      on E: Exception do
        WriteLn(ExtractFileName(AFileName), #9'exception'#9, E.Message);
    end;
  finally
    Invoice.Free;
    D.Free;
  end;
end;

var
  I: Integer;
  SR: TSearchRec;
  Dir: string;
begin
  ForcePeppol := False;
  ForceCen := False;
  ForceEN16931 := False;
  Levels := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '-peppol' then
      ForcePeppol := True
    else if ParamStr(I) = '-cen' then
      ForceCen := True
    else if ParamStr(I) = '-en16931' then
      ForceEN16931 := True
    else if ParamStr(I) = '-levels' then
      Levels := True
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
