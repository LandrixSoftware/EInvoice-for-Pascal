{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ Compatibility with XRechnung-for-Delphi, third part (unit
  intf.XRechnungPdfExtract): the old names of the PDF extraction on top of
  LandrixEInvoicePdf. Existing code compiles after replacing
  intf.XRechnungPdfExtract by LandrixEInvoiceCompatXRechnungPdf.

  Differences to the old unit:
  - TXRechnungPdfAttachment.Data is a TMemoryStream owned by the attachment
    instead of TBytes; Size stays.
  - The limits XRechnungPdfMax... are true constants, not typed constants.
  - TXRechnungPdfExtractInfo has the additional fields SkippedAttachments
    and Warning: embedded files left out because a filter failed or a limit
    was reached.
  - Messages are English.
  - New in the Delphi 6 to 2007 version: the old unit needed Delphi 2009.

  DE: Kompatibilitaet mit XRechnung-for-Delphi, dritter Teil (Unit
  intf.XRechnungPdfExtract): die alten Namen der PDF-Extraktion auf Basis von
  LandrixEInvoicePdf. Bestehender Code kompiliert, wenn
  intf.XRechnungPdfExtract durch LandrixEInvoiceCompatXRechnungPdf ersetzt
  wird.

  Unterschiede zur alten Unit:
  - TXRechnungPdfAttachment.Data ist ein TMemoryStream, der dem Anhang
    gehoert, statt TBytes; Size bleibt.
  - Die Grenzen XRechnungPdfMax... sind echte Konstanten, keine typisierten.
  - TXRechnungPdfExtractInfo hat zusaetzlich SkippedAttachments und Warning:
    eingebettete Dateien, die wegen eines gescheiterten Filters oder einer
    erreichten Grenze ausgelassen wurden.
  - Meldungen sind englisch.
  - Neu fuer Delphi 6 bis 2007: die alte Unit brauchte Delphi 2009. }

{ API: stable. Covered by semantic versioning from release 1.0 on.
  DE: API: stabil. Ab Version 1.0 durch die semantische Versionierung
  abgedeckt. }

unit LandrixEInvoiceCompatXRechnungPdf;

{$I LandrixEInvoice.inc}

interface

uses
  SysUtils,
  Classes,
  LandrixEInvoicePdf,
  LandrixEInvoiceCompatXRechnungAdapter;

type
  { The byte type of the old out parameters: TBytes where the compiler has
    it. DE: Der Bytetyp der alten out-Parameter: TBytes, wo der Compiler ihn
    kennt. }
  {$IF Defined(FPC) or Defined(LANDRIXEINVOICE_UNICODE)}
  TXRechnungPdfBytes = TBytes; // check-forbidden: allow
  {$ELSE}
  TXRechnungPdfBytes = array of Byte;
  {$IFEND}

  TXRechnungPdfAttachmentKind = TLandrixEInvoicePdfAttachmentKind;
  TXRechnungPdfAttachment = TLandrixEInvoicePdfAttachment;
  TXRechnungPdfAttachmentList = TLandrixEInvoicePdfAttachmentList;
  TXRechnungPdfExtractInfo = TLandrixEInvoicePdfExtractInfo;

const
  { Old names of the values of TLandrixEInvoicePdfAttachmentKind.
    DE: Alte Namen der Werte von TLandrixEInvoicePdfAttachmentKind. }
  pakUnspecified = epa_Unspecified;
  pakInvoice = epa_Invoice;
  pakOtherXml = epa_OtherXml;
  pakOther = epa_Other;

  { Old names of the limits LandrixEInvoicePdfMax... of LandrixEInvoicePdf.
    DE: Alte Namen der Grenzen LandrixEInvoicePdfMax... von LandrixEInvoicePdf. }
  XRechnungPdfMaxStreamSize = LandrixEInvoicePdfMaxStreamSize;
  XRechnungPdfMaxDepth = LandrixEInvoicePdfMaxDepth;
  XRechnungPdfMaxTotalSize = LandrixEInvoicePdfMaxTotalSize;
  XRechnungPdfMaxAttachments = LandrixEInvoicePdfMaxAttachments;

type
  { The old entry points; see TLandrixEInvoicePdfExtractor.
    DE: Die alten Einstiege; siehe TLandrixEInvoicePdfExtractor. }
  TXRechnungPdfExtractor = class(TObject)
  public
    { TLandrixEInvoicePdfExtractor.ExtractInvoiceFromFile and ExtractInvoiceFromStream with the
      invoice as bytes in _Xml (nil on failure).
      DE: TLandrixEInvoicePdfExtractor.ExtractInvoiceFromFile und ExtractInvoiceFromStream mit der
      Rechnung als Bytes in _Xml (nil bei einem Fehler). }
    class function ExtractInvoiceFromFile(const _PdfFilename: TXRechnungString; out _Xml: TXRechnungPdfBytes;
      out _AttachmentName: TXRechnungString; out _Info: TXRechnungPdfExtractInfo): Boolean;
    class function ExtractInvoiceFromStream(_Stream: TStream; out _Xml: TXRechnungPdfBytes;
      out _AttachmentName: TXRechnungString; out _Info: TXRechnungPdfExtractInfo): Boolean;
    { TLandrixEInvoicePdfExtractor.ExtractAllFromFile and ExtractAllFromStream.
      DE: TLandrixEInvoicePdfExtractor.ExtractAllFromFile und ExtractAllFromStream. }
    class function ExtractAllFromFile(const _PdfFilename: TXRechnungString; _List: TXRechnungPdfAttachmentList;
      out _Info: TXRechnungPdfExtractInfo): Boolean;
    class function ExtractAllFromStream(_Stream: TStream; _List: TXRechnungPdfAttachmentList;
      out _Info: TXRechnungPdfExtractInfo): Boolean;
    { TLandrixEInvoicePdfExtractor.FindInvoiceIndex.
      DE: TLandrixEInvoicePdfExtractor.FindInvoiceIndex. }
    class function FindInvoiceIndex(_List: TXRechnungPdfAttachmentList): Integer;
    { TLandrixEInvoicePdfExtractor.IsPdfFile and IsPdfStream.
      DE: TLandrixEInvoicePdfExtractor.IsPdfFile und IsPdfStream. }
    class function IsPdfFile(const _PdfFilename: TXRechnungString): Boolean;
    class function IsPdfStream(_Stream: TStream): Boolean;
  end;

implementation

uses
  LandrixEInvoiceTypes,
  LandrixEInvoiceFiles;

{ The file opened for reading with a Unicode name (nil and the message in
  AInfo.Error when it is missing or not readable).
  DE: Die Datei zum Lesen geoeffnet, mit Unicode-Namen (nil und die Meldung
  in AInfo.Error, wenn sie fehlt oder nicht lesbar ist). }
function OpenPdf(const AFileName: TXRechnungString; out AInfo: TXRechnungPdfExtractInfo): TStream;
begin
  Result := nil;
  AInfo.UsedReconstruction := False;
  AInfo.XrefSections := 0;
  AInfo.Encrypted := False;
  AInfo.PdfVersion := '';
  AInfo.Error := '';
  AInfo.SkippedAttachments := 0;
  AInfo.Warning := '';
  if not LandrixEInvoiceFileExists(AFileName) then
  begin
    AInfo.Error := 'File not found: ' + TLandrixEInvoiceString(AFileName);
    Exit;
  end;
  try
    Result := LandrixEInvoiceOpenFile(AFileName, efm_Read);
  except
    on E: Exception do
      AInfo.Error := 'File not readable: ' + TLandrixEInvoiceString(E.Message);
  end;
end;

function StreamToBytes(AStream: TMemoryStream): TXRechnungPdfBytes;
begin
  Result := nil;
  SetLength(Result, Integer(AStream.Size));
  if AStream.Size > 0 then
    Move(AStream.Memory^, Result[0], Integer(AStream.Size));
end;

class function TXRechnungPdfExtractor.ExtractInvoiceFromStream(_Stream: TStream; out _Xml: TXRechnungPdfBytes;
  out _AttachmentName: TXRechnungString; out _Info: TXRechnungPdfExtractInfo): Boolean;
var
  Xml: TMemoryStream;
  Name: TLandrixEInvoiceString;
begin
  _Xml := nil;
  Xml := TMemoryStream.Create;
  try
    Result := TLandrixEInvoicePdfExtractor.ExtractInvoiceFromStream(_Stream, Xml, Name, _Info);
    _AttachmentName := TXRechnungString(Name);
    if Result then
      _Xml := StreamToBytes(Xml);
  finally
    Xml.Free;
  end;
end;

class function TXRechnungPdfExtractor.ExtractInvoiceFromFile(const _PdfFilename: TXRechnungString;
  out _Xml: TXRechnungPdfBytes; out _AttachmentName: TXRechnungString; out _Info: TXRechnungPdfExtractInfo): Boolean;
var
  Stream: TStream;
begin
  _Xml := nil;
  _AttachmentName := '';
  Result := False;
  Stream := OpenPdf(_PdfFilename, _Info);
  if Stream = nil then
    Exit;
  try
    Result := ExtractInvoiceFromStream(Stream, _Xml, _AttachmentName, _Info);
  finally
    Stream.Free;
  end;
end;

class function TXRechnungPdfExtractor.ExtractAllFromFile(const _PdfFilename: TXRechnungString;
  _List: TXRechnungPdfAttachmentList; out _Info: TXRechnungPdfExtractInfo): Boolean;
var
  Stream: TStream;
begin
  Result := False;
  Stream := OpenPdf(_PdfFilename, _Info);
  if Stream = nil then
    Exit;
  try
    Result := ExtractAllFromStream(Stream, _List, _Info);
  finally
    Stream.Free;
  end;
end;

class function TXRechnungPdfExtractor.ExtractAllFromStream(_Stream: TStream; _List: TXRechnungPdfAttachmentList;
  out _Info: TXRechnungPdfExtractInfo): Boolean;
begin
  Result := TLandrixEInvoicePdfExtractor.ExtractAllFromStream(_Stream, _List, _Info);
end;

class function TXRechnungPdfExtractor.FindInvoiceIndex(_List: TXRechnungPdfAttachmentList): Integer;
begin
  Result := Integer(TLandrixEInvoicePdfExtractor.FindInvoiceIndex(_List));
end;

class function TXRechnungPdfExtractor.IsPdfFile(const _PdfFilename: TXRechnungString): Boolean;
var
  Stream: TStream;
  Info: TXRechnungPdfExtractInfo;
begin
  Result := False;
  Stream := OpenPdf(_PdfFilename, Info);
  if Stream = nil then
    Exit;
  try
    try
      Result := TLandrixEInvoicePdfExtractor.IsPdfStream(Stream);
    except
      on Exception do
        Result := False;
    end;
  finally
    Stream.Free;
  end;
end;

class function TXRechnungPdfExtractor.IsPdfStream(_Stream: TStream): Boolean;
begin
  Result := TLandrixEInvoicePdfExtractor.IsPdfStream(_Stream);
end;

end.
