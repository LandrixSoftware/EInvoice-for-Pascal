{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ Tests for LandrixEInvoiceKsef with the invented invoices in
  tests/data/ksef/. Ksef.Validate, Ksef.Html and Ksef.Local need the
  official files (addons/ksef/install-ksef.ps1) and are skipped without
  them; Ksef.Local also reads the invoices in tests/data/local/ksef/. The
  comparison with other engines is the job of tools/ksef/ksef-oracle.py. }

unit LandrixEInvoiceTestKsef;

{$I LandrixEInvoice.inc}

interface

procedure Register;

implementation

uses
  SysUtils,
  Classes,
  LandrixXmlBase,
  LandrixEInvoiceTypes,
  LandrixEInvoiceDiagnostics,
  LandrixEInvoiceKsef,
  LandrixEInvoiceTestFramework;

function DataFile(const AName: string): string;
begin
  Result := RepositoryRoot + 'tests' + PathDelim + 'data' + PathDelim + 'ksef' + PathDelim + AName;
end;

function Fa3Folder: string;
begin
  Result := RepositoryRoot + 'addons' + PathDelim + 'ksef' + PathDelim + 'fa3';
end;

function Installed: Boolean;
begin
  Result := FileExists(Fa3Folder + PathDelim + 'schemat.xsd');
  if not Result then
    Skip('no FA(3) schema (addons/ksef/install-ksef.ps1)');
end;

function LoadFile(const AName: string): TMemoryStream;
begin
  Result := TMemoryStream.Create;
  try
    Result.LoadFromFile(AName);
  except
    Result.Free;
    raise;
  end;
end;

function StreamOf(const AText: TLandrixXmlUtf8): TMemoryStream;
begin
  Result := TMemoryStream.Create;
  if AText <> '' then
    Result.WriteBuffer(PAnsiChar(AText)^, Length(AText));
  Result.Position := 0;
end;

function StreamText(AStream: TMemoryStream): TLandrixXmlUtf8;
begin
  Result := '';
  SetLength(Result, Integer(AStream.Size));
  if AStream.Size > 0 then
    Move(AStream.Memory^, PAnsiChar(Result)^, Integer(AStream.Size));
end;

function Contains(const AText, APart: TLandrixXmlUtf8): Boolean;
begin
  Result := Pos(APart, AText) > 0;
end;

{ The letter l with stroke (U+0142) as UTF-8 bytes. }
function SmallLStroke: TLandrixXmlUtf8;
begin
  Result := '  ';
  Result[1] := AnsiChar($C5);
  Result[2] := AnsiChar($82);
end;

procedure TestDetect;

  procedure Expect(AExpected: Boolean; const AText: TLandrixXmlUtf8; const AMsg: string);
  var
    S: TMemoryStream;
  begin
    S := StreamOf(AText);
    try
      Check(TLandrixEInvoiceKsefViewer.IsKsefInvoice(S) = AExpected, AMsg);
      CheckEqualsInt64(0, S.Position, AMsg + ': position');
    finally
      S.Free;
    end;
  end;

var
  S: TMemoryStream;
begin
  S := LoadFile(DataFile('fa3-valid.xml'));
  try
    Check(TLandrixEInvoiceKsefViewer.IsKsefInvoice(S), 'FA(3)');
    CheckEqualsInt64(0, S.Position, 'FA(3): position');
  finally
    S.Free;
  end;
  Expect(True, '<f:Faktura xmlns:f="http://crd.gov.pl/wzor/2025/06/25/13775/"/>', 'prefix');
  Expect(False, '<Faktura xmlns="http://crd.gov.pl/wzor/2023/06/29/12648/"/>', 'FA(2)');
  Expect(False, '<Invoice xmlns="urn:oasis:names:specification:ubl:schema:xsd:Invoice-2"/>', 'UBL');
  Expect(False, '%PDF-1.7', 'no XML');
  Expect(False, '', 'empty');
  Check(not TLandrixEInvoiceKsefViewer.IsKsefInvoice(nil), 'nil');
end;

{ What needs files says which one is missing. }
procedure TestMissing;
var
  V: TLandrixEInvoiceKsefViewer;
  S, Page: TMemoryStream;

  procedure Expect(const APart: string; AHtml: Boolean; const AMsg: string);
  begin
    S.Position := 0;
    try
      if AHtml then
        V.WriteHtml(S, Page)
      else
        V.Validate(S, nil);
    except
      on E: ELandrixEInvoiceError do
      begin
        Check(Pos(APart, E.Message) > 0, AMsg + ': ' + E.Message);
        Exit;
      end;
    end;
    FailNotRaised('ELandrixEInvoiceError (' + AMsg + ')');
  end;

begin
  V := TLandrixEInvoiceKsefViewer.Create;
  Page := TMemoryStream.Create;
  S := LoadFile(DataFile('fa3-valid.xml'));
  try
    Expect('no folder', False, 'schema without folder');
    Expect('no folder', True, 'page without folder');
    V.Folder := ExtractFilePath(DataFile(''));
    Expect('.xsd', False, 'schema missing');
    Expect('.xsl', True, 'stylesheet missing');
  finally
    S.Free;
    Page.Free;
    V.Free;
  end;
end;

procedure TestValidate;
var
  V: TLandrixEInvoiceKsefViewer;
  D: TLandrixEInvoiceDiagnostics;

  procedure Run(AStream: TMemoryStream; AExpected: Boolean; const AMsg: string);
  begin
    try
      D.Clear;
      Check(V.Validate(AStream, D) = AExpected, AMsg + ': ' + string(D.ToText));
      Check((D.Count = 0) = AExpected, AMsg + ': diagnostics');
    finally
      AStream.Free;
    end;
  end;

begin
  if not Installed then
    Exit;
  V := TLandrixEInvoiceKsefViewer.Create;
  D := TLandrixEInvoiceDiagnostics.Create;
  try
    V.Folder := Fa3Folder;
    Run(LoadFile(DataFile('fa3-valid.xml')), True, 'valid');
    { the buyer lacks GV (reported at its end tag), the date is not a date }
    Run(LoadFile(DataFile('fa3-invalid.xml')), False, 'invalid');
    CheckEqualsInvoiceStr('cvc-complex-type.2.4.b', D[0].RuleID, 'GV: code');
    CheckEquals(34, D[0].Line, 'GV: line');
    Check(D[0].Severity = eds_Error, 'severity');
    Check(Pos('Podmiot2', string(D[0].Path)) > 0, 'GV: path ' + string(D[0].Path));
    Check(Copy(string(D[1].RuleID), 1, 4) = 'cvc-', 'P_1: code');
    CheckEquals(37, D[1].Line, 'P_1: line');
    Run(StreamOf('<Invoice xmlns="urn:oasis:names:specification:ubl:schema:xsd:Invoice-2"/>'), False, 'UBL');
    CheckEqualsInvoiceStr('cvc-elt.1.a', D[0].RuleID, 'UBL: code');
    Run(StreamOf('<Faktura xmlns="http://crd.gov.pl/wzor/2025/06/25/13775/">'), False, 'not well-formed');
    CheckEqualsInvoiceStr('generic-error', D[D.Count - 1].RuleID, 'not well-formed: code');
  finally
    D.Free;
    V.Free;
  end;
end;

procedure TestHtml;
var
  V: TLandrixEInvoiceKsefViewer;
  S, Page: TMemoryStream;
  Text, Again: TLandrixXmlUtf8;
begin
  if not Installed then
    Exit;
  V := TLandrixEInvoiceKsefViewer.Create;
  Page := TMemoryStream.Create;
  try
    V.Folder := Fa3Folder;
    S := LoadFile(DataFile('fa3-valid.xml'));
    try
      V.WriteHtml(S, Page);
      Text := StreamText(Page);
      Check(Contains(Text, '<html'), 'HTML');
      Check(Contains(Text, 'TEST/2026/12/0001'), 'invoice number');
      { l with stroke: the page is UTF-8 }
      Check(Contains(Text, 'Us' + SmallLStroke + 'uga testowa'), 'item name');
      { text of the invoice stays text }
      Check(Contains(Text, '&lt;GmbH&gt;') and not Contains(Text, '<GmbH'), 'escaped');
      { the name of the country is looked up in the schema of the countries }
      Check(Contains(Text, 'NIEMCY'), 'country name');
      { the loaded stylesheet runs again }
      S.Position := 0;
      Page.Clear;
      V.WriteHtml(S, Page);
      Again := StreamText(Page);
      CheckEqualsUtf8(Text, Again, 'second run');
    finally
      S.Free;
    end;
    { no FA(3) invoice }
    S := StreamOf('<Invoice xmlns="urn:oasis:names:specification:ubl:schema:xsd:Invoice-2"/>');
    try
      try
        V.WriteHtml(S, Page);
        FailNotRaised('ELandrixEInvoiceError');
      except
        on E: ELandrixEInvoiceError do
          Check(Pos('no FA(3) invoice', E.Message) > 0, E.Message);
      end;
    finally
      S.Free;
    end;
  finally
    Page.Free;
    V.Free;
  end;
end;

{ Every local invoice gives a page; one with a control character that HTML
  does not allow (U+0080 to U+009F, a published sample has some) says so. }
procedure TestLocal;
var
  V: TLandrixEInvoiceKsefViewer;
  S, Page: TMemoryStream;
  Search: TSearchRec;
  Dir: string;
  Count: Integer;
begin
  if not Installed then
    Exit;
  Dir := RepositoryRoot + 'tests' + PathDelim + 'data' + PathDelim + 'local' + PathDelim + 'ksef' + PathDelim;
  Count := 0;
  V := TLandrixEInvoiceKsefViewer.Create;
  Page := TMemoryStream.Create;
  try
    V.Folder := Fa3Folder;
    if FindFirst(Dir + '*.xml', faAnyFile, Search) = 0 then
    try
      repeat
        S := LoadFile(Dir + Search.Name);
        try
          Page.Clear;
          try
            V.WriteHtml(S, Page);
            Check(Contains(StreamText(Page), '</html>'), Search.Name);
          except
            on E: ELandrixEInvoiceError do
              Check(Pos('SERE0014', E.Message) > 0, Search.Name + ': ' + E.Message);
          end;
          Inc(Count);
        finally
          S.Free;
        end;
      until FindNext(Search) <> 0;
    finally
      SysUtils.FindClose(Search);
    end;
  finally
    Page.Free;
    V.Free;
  end;
  if Count = 0 then
    Skip('no tests/data/local/ksef');
end;

procedure Register;
begin
  RegisterTest('Ksef.Detect', TestDetect);
  RegisterTest('Ksef.Missing', TestMissing);
  RegisterTest('Ksef.Validate', TestValidate);
  RegisterTest('Ksef.Html', TestHtml);
  RegisterTest('Ksef.Local', TestLocal);
end;

end.
