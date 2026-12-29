{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ The Standard Business Document (SBDH), the envelope an invoice travels in
  on the Peppol network: a header (sender, receiver, process) and the
  document. Reading steps over the header (LandrixEInvoice); the document
  validation takes the invoice out (LandrixEInvoiceValidation). The header is
  not checked.

  DE: Das Standard Business Document (SBDH), der Umschlag, in dem eine
  Rechnung im Peppol-Netz unterwegs ist: ein Kopf (Absender, Empfaenger,
  Prozess) und das Dokument. Das Lesen uebergeht den Kopf (LandrixEInvoice);
  die Dokumentvalidierung nimmt die Rechnung heraus
  (LandrixEInvoiceValidation). Der Kopf wird nicht geprueft. }

{ API: internal. May change in any release; use the facade LandrixEInvoice
  or the stable units instead.
  DE: API: intern. Kann sich in jeder Version aendern; stattdessen die
  Fassade LandrixEInvoice oder die stabilen Units verwenden. }

unit LandrixEInvoiceEnvelope;

{$I LandrixEInvoice.inc}

interface

uses
  Classes,
  LandrixXmlReader;

{ True if AReader stands on the start tag of an envelope.
  DE: True, wenn AReader auf dem Start-Tag eines Umschlags steht. }
function LandrixEInvoiceIsEnvelope(AReader: TLandrixXmlReader): Boolean;

{ From the start tag of the envelope to the start tag of the document in it;
  False (at the end of the input) if there is none.
  DE: Vom Start-Tag des Umschlags zum Start-Tag des Dokuments darin; False
  (am Ende der Eingabe), wenn es keines gibt. }
function LandrixEInvoiceEnterEnvelope(AReader: TLandrixXmlReader): Boolean;

{ The document in the envelope AData (read from its start) as UTF-8 bytes of
  its own, as written there; namespaces only the envelope declares, except
  that of the envelope itself, are declared on its root element. nil if AData is no envelope, holds no document
  or is not well-formed. The caller frees the result.
  DE: Das Dokument im Umschlag AData (von Anfang an gelesen) als eigene
  UTF-8-Bytes, wie es dort steht; Namensraeume, die nur der Umschlag
  deklariert, ausser seinem eigenen, werden am Wurzelelement des Dokuments
  deklariert. nil, wenn AData kein
  Umschlag ist, kein Dokument enthaelt oder nicht wohlgeformt ist. Der
  Aufrufer gibt das Ergebnis frei. }
function LandrixEInvoiceUnwrapEnvelope(AData: TMemoryStream): TMemoryStream;

implementation

uses
  LandrixXmlBase,
  LandrixXmlEncoding;

const
  EnvelopeNs = 'http://www.unece.org/cefact/namespaces/StandardBusinessDocumentHeader';

function IsEnvelopeElement(AReader: TLandrixXmlReader; const ALocalName: TLandrixXmlUtf8): Boolean;
begin
  Result := (AReader.LocalNameUtf8 = ALocalName) and (AReader.NamespaceUriUtf8 = EnvelopeNs);
end;

function LandrixEInvoiceIsEnvelope(AReader: TLandrixXmlReader): Boolean;
begin
  Result := (AReader.TokenType = xttStartElement) and IsEnvelopeElement(AReader, 'StandardBusinessDocument');
end;

function LandrixEInvoiceEnterEnvelope(AReader: TLandrixXmlReader): Boolean;
begin
  Result := True;
  while AReader.Read do
    if AReader.TokenType = xttStartElement then
    begin
      if not IsEnvelopeElement(AReader, 'StandardBusinessDocumentHeader') then
        Exit;
      AReader.Skip;
    end;
  Result := False;
end;

{ AValue as the content of an attribute in double quotes }
function EscapeAttribute(const AValue: TLandrixXmlUtf8): TLandrixXmlUtf8;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(AValue) do
    case AValue[I] of
      '&': Result := Result + '&amp;';
      '<': Result := Result + '&lt;';
      '"': Result := Result + '&quot;';
    else
      Result := Result + Copy(AValue, I, 1);
    end;
end;

function LandrixEInvoiceUnwrapEnvelope(AData: TMemoryStream): TMemoryStream;
var
  Input: TLandrixXmlInput;
  R: TLandrixXmlReader;
  Text, Declarations, Name: TLandrixXmlUtf8;
  Names, Values: array of TLandrixXmlUtf8;
  I, J, Count, Start, NameEnd, Stop: Integer;
begin
  Result := nil;
  Count := 0;
  Names := nil;
  Values := nil;
  R := nil;
  Input := TLandrixXmlInput.Create;
  try
    R := TLandrixXmlReader.Create;
    try
      { decoded first, so that offsets count in Text whatever the encoding }
      AData.Position := 0;
      Input.LoadFromStream(AData);
      SetString(Text, Input.Data, Input.Size);
      R.LoadFromUtf8(Text);
      while R.TokenType <> xttStartElement do
        if not R.Read then
          Exit;
      if not LandrixEInvoiceIsEnvelope(R) then
        Exit;
      SetLength(Names, R.AttributeCount);
      SetLength(Values, R.AttributeCount);
      for I := 0 to R.AttributeCount - 1 do
        if R.IsNamespaceDeclaration(I) and (R.AttributeValueUtf8(I) <> EnvelopeNs) then
        begin
          Names[Count] := R.AttributeNameUtf8(I);
          Values[Count] := R.AttributeValueUtf8(I);
          Inc(Count);
        end;
      if not LandrixEInvoiceEnterEnvelope(R) then
        Exit;
      Start := Integer(R.Offset);
      NameEnd := Start + 1 + Length(R.NameUtf8);
      Declarations := '';
      for I := 0 to Count - 1 do
      begin
        Name := Names[I];
        for J := 0 to R.AttributeCount - 1 do
          if R.AttributeNameUtf8(J) = Name then
            Name := '';
        if Name <> '' then
          Declarations := Declarations + ' ' + Name + '="' + EscapeAttribute(Values[I]) + '"';
      end;
      R.Skip;
      { the token after the end tag starts where the document ends }
      R.Read;
      Stop := Integer(R.Offset);
      while R.Read do
        ;
      Text := Copy(Text, Start + 1, NameEnd - Start) + Declarations + Copy(Text, NameEnd + 1, Stop - NameEnd);
    except
      { not well-formed: the caller judges the envelope itself }
      on ELandrixXmlError do
        Exit;
    end;
  finally
    R.Free;
    Input.Free;
    AData.Position := 0;
  end;
  Result := TMemoryStream.Create;
  try
    Result.WriteBuffer(PAnsiChar(Text)^, Length(Text));
    Result.Position := 0;
  except
    Result.Free;
    raise;
  end;
end;

end.
