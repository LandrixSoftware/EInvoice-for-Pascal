{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ Probe for tools/ksef/ksef-oracle.py: checks FA(3) invoices with
  LandrixEInvoiceKsef and writes their HTML pages.

    KsefProbe <fa3-folder> <input-folder> <output-folder>

  Every *.xml of the input folder gives one line on the console:
  name TAB valid|invalid TAB page|<message>, then one line per schema error:
  TAB line TAB code TAB message. }

program KsefProbe;

{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF}
{$IFDEF MSWINDOWS}
  {$APPTYPE CONSOLE}
{$ENDIF}

uses
  SysUtils,
  Classes,
  LandrixEInvoiceDiagnostics,
  LandrixEInvoiceKsef;

var
  Viewer: TLandrixEInvoiceKsefViewer;

procedure Run(const AFileName, AHtmlName: string);
var
  Doc, Page: TFileStream;
  D: TLandrixEInvoiceDiagnostics;
  Verdict, Shown: string;
  I: Integer;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  Doc := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    if Viewer.Validate(Doc, D) then
      Verdict := 'valid'
    else
      Verdict := 'invalid';
    Shown := 'page';
    Doc.Position := 0;
    Page := TFileStream.Create(AHtmlName, fmCreate);
    try
      try
        Viewer.WriteHtml(Doc, Page);
      except
        on E: Exception do
          Shown := E.Message;
      end;
    finally
      Page.Free;
    end;
    if Shown <> 'page' then
      DeleteFile(AHtmlName);
    WriteLn(ExtractFileName(AFileName), #9, Verdict, #9, Shown);
    for I := 0 to D.Count - 1 do
      WriteLn(#9, D[I].Line, #9, string(D[I].RuleID), #9, string(D[I].Message));
  finally
    Doc.Free;
    D.Free;
  end;
end;

var
  Search: TSearchRec;
  Input, Output: string;
begin
  if ParamCount <> 3 then
  begin
    WriteLn('usage: KsefProbe <fa3-folder> <input-folder> <output-folder>');
    Halt(2);
  end;
  Input := IncludeTrailingPathDelimiter(ParamStr(2));
  Output := IncludeTrailingPathDelimiter(ParamStr(3));
  Viewer := TLandrixEInvoiceKsefViewer.Create;
  try
    Viewer.Folder := ParamStr(1);
    if FindFirst(Input + '*.xml', faAnyFile, Search) = 0 then
    try
      repeat
        Run(Input + Search.Name, Output + ChangeFileExt(Search.Name, '.html'));
      until FindNext(Search) <> 0;
    finally
      FindClose(Search);
    end;
  finally
    Viewer.Free;
  end;
end.
