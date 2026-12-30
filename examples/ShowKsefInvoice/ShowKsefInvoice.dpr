{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ Example: check a Polish KSeF invoice of the structure FA(3) against the
  official XML schema and show it as an HTML page (Polish) with the official
  stylesheet, without Java.

  Usage: ShowKsefInvoice <file.xml> [fa3-folder]
    fa3-folder  the folder addons/ksef/install-ksef.ps1 wrote; default:
                addons/ksef/fa3 in the current folder

  Writes ksef-invoice.html into the current folder. An invalid invoice is
  shown too, as far as the stylesheet can.

  LandrixEInvoiceKsef is a preview (API: internal, see docs/validation.md).

  Exit code 0 when the invoice is valid or the folder is not installed (a
  message says so), 1 when it is invalid, no FA(3) invoice, cannot be
  read or the page cannot be made. }

program ShowKsefInvoice;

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
  Classes,
  LandrixEInvoiceDiagnostics,
  LandrixEInvoiceKsef;

procedure Show(const AFileName, AFolder: string);
var
  Viewer: TLandrixEInvoiceKsefViewer;
  Diagnostics: TLandrixEInvoiceDiagnostics;
  Doc, Page: TFileStream;
begin
  Doc := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    if not TLandrixEInvoiceKsefViewer.IsKsefInvoice(Doc) then
    begin
      WriteLn(AFileName, ' is no KSeF invoice of the structure FA(3)');
      ExitCode := 1;
      Exit;
    end;
    { keep the object for the next invoices in a real program: it loads
      schema and stylesheet once }
    Viewer := TLandrixEInvoiceKsefViewer.Create;
    try
      Viewer.Folder := AFolder;
      Diagnostics := TLandrixEInvoiceDiagnostics.Create;
      try
        if Viewer.Validate(Doc, Diagnostics) then
          WriteLn('The invoice is valid against the FA(3) schema')
        else
        begin
          WriteLn('The invoice violates the FA(3) schema:');
          WriteLn(string(Diagnostics.ToText));
          ExitCode := 1;
        end;
      finally
        Diagnostics.Free;
      end;
      Doc.Position := 0;
      Page := TFileStream.Create('ksef-invoice.html', fmCreate);
      try
        Viewer.WriteHtml(Doc, Page);
      finally
        Page.Free;
      end;
      WriteLn('Written: ksef-invoice.html');
    finally
      Viewer.Free;
    end;
  finally
    Doc.Free;
  end;
end;

var
  Folder: string;
begin
  if ParamCount < 1 then
  begin
    WriteLn('usage: ShowKsefInvoice <file.xml> [fa3-folder]');
    ExitCode := 1;
    Exit;
  end;
  Folder := 'addons' + PathDelim + 'ksef' + PathDelim + 'fa3';
  if ParamCount > 1 then
    Folder := ParamStr(2);
  if not FileExists(IncludeTrailingPathDelimiter(Folder) + 'schemat.xsd') then
  begin
    WriteLn('No FA(3) schema in ', Folder, ' (run addons/ksef/install-ksef.ps1)');
    Exit;
  end;
  try
    Show(ParamStr(1), Folder);
  except
    on E: Exception do
    begin
      WriteLn('Not shown: ', E.Message);
      ExitCode := 1;
    end;
  end;
end.
