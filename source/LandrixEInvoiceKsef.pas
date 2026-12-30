{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ Polish KSeF invoices of the structure FA(3) (root element Faktura in the
  namespace http://crd.gov.pl/wzor/2025/06/25/13775/): checks one against
  the official XML schema and shows it as an HTML page with the official
  stylesheet of the Polish Ministry of Finance, in Polish. FA(3) is a format
  of its own, neither UBL nor CII: the invoice is not read into
  TLandrixInvoice, not written and not exchanged with KSeF.
  Schema and stylesheet are not part of this library; they come from the
  folder that addons/ksef/install-ksef.ps1 fills. They refer to each other
  by http addresses; these are mapped to the files of that folder, nothing
  is loaded from the network.
  DE: Polnische KSeF-Rechnungen der Struktur FA(3) (Wurzelelement Faktura im
  Namensraum http://crd.gov.pl/wzor/2025/06/25/13775/): prueft eine Rechnung
  gegen das amtliche XML-Schema und zeigt sie mit dem amtlichen Stylesheet
  des polnischen Finanzministeriums als HTML-Seite, auf Polnisch. FA(3) ist
  ein eigenes Format, weder UBL noch CII: die Rechnung wird nicht in
  TLandrixInvoice gelesen, nicht geschrieben und nicht mit KSeF ausgetauscht.
  Schema und Stylesheet gehoeren nicht zu dieser Bibliothek; sie kommen aus
  dem Ordner, den addons/ksef/install-ksef.ps1 fuellt. Sie verweisen mit
  http-Adressen aufeinander; diese werden auf die Dateien des Ordners
  abgebildet, aus dem Netz wird nichts geladen. }

{ API: internal. Preview, documented in docs/validation.md: may change in
  a minor release, also after 1.0; the changelog lists every such change.
  DE: API: intern. Vorschau, beschrieben in docs/validation.md: kann sich in
  einer Minor-Version aendern, auch nach 1.0; das Changelog nennt jede
  solche Aenderung. }

unit LandrixEInvoiceKsef;

{$I LandrixEInvoice.inc}

interface

uses
  Classes,
  LandrixEInvoiceTypes,
  LandrixEInvoiceDiagnostics;

type
  { Checks and shows KSeF FA(3) invoices. Schema and stylesheet are loaded
    on first use and kept, so use one object for many invoices. One object
    per thread.
    DE: Prueft und zeigt KSeF-FA(3)-Rechnungen. Schema und Stylesheet werden
    bei der ersten Verwendung geladen und behalten, darum ein Objekt fuer
    viele Rechnungen verwenden. Ein Objekt je Thread. }
  TLandrixEInvoiceKsefViewer = class(TObject)
  private
    FFolder: string;
    FSchema: TObject;
    FStylesheet: TObject;
    FResolver: TObject;
    procedure SetFolder(const AValue: string);
    function FileOf(const AName: string): string;
    function Schema: TObject;
    function Stylesheet: TObject;
  public
    destructor Destroy; override;
    { True if the document (read from its position, which is restored) has
      the root element of an FA(3) invoice; False also for a document that
      is not well-formed up to there. Needs no folder.
      DE: True, wenn das Dokument (gelesen ab seiner Position, die
      wiederhergestellt wird) das Wurzelelement einer FA(3)-Rechnung hat;
      False auch fuer ein Dokument, das bis dorthin nicht wohlgeformt ist.
      Braucht keinen Ordner. }
    class function IsKsefInvoice(ADocument: TStream): Boolean;
    { Validates the document (read from its position to the end) against the
      FA(3) schema and returns True if it is valid. ADiagnostics (may be
      nil) gets one error per violation: RuleID is the code of the schema
      error (cvc-...), or generic-error for a document that is not
      well-formed and for the note that a list of more than 10000 errors was
      cut; Path, Line and Column are the place. A document of another format
      is invalid (cvc-elt.1.a). The schema checks how amounts are written,
      not whether they add up, and not the rules KSeF applies when it accepts an invoice. Raises
      ELandrixEInvoiceError when the schema files are missing or do not
      load.
      DE: Prueft das Dokument (gelesen ab seiner Position bis zum Ende)
      gegen das FA(3)-Schema und liefert True, wenn es gueltig ist.
      ADiagnostics (darf nil sein) erhaelt je Verstoss einen Fehler: RuleID
      ist der Code des Schemafehlers (cvc-...) oder generic-error fuer ein
      nicht wohlgeformtes Dokument und fuer den Hinweis, dass eine Liste mit
      mehr als 10000 Fehlern gekuerzt wurde; Path, Line und Column nennen
      die Stelle. Ein Dokument eines anderen Formats ist ungueltig
      (cvc-elt.1.a). Das Schema prueft die Schreibweise der Betraege, nicht
      ob sie aufgehen, und nicht die Regeln, die KSeF bei der Annahme
      anwendet. Loest ELandrixEInvoiceError aus, wenn
      die Schemadateien fehlen oder sich nicht laden lassen. }
    function Validate(ADocument: TStream; ADiagnostics: TLandrixEInvoiceDiagnostics): Boolean;
    { Writes the HTML page of the invoice (read from its position to the
      end) to AOutput, UTF-8, as the official stylesheet makes it. Does not
      validate: an invalid invoice is shown as far as the stylesheet can.
      Raises ELandrixEInvoiceError when the document is not well-formed or
      no FA(3) invoice, when a text shown has a control character HTML does
      not allow (U+0080 to U+009F), or when the stylesheet files are missing
      or fail; AOutput may then hold an unfinished page.
      DE: Schreibt die HTML-Seite der Rechnung (gelesen ab ihrer Position
      bis zum Ende) nach AOutput, UTF-8, wie das amtliche Stylesheet sie
      erzeugt. Prueft nicht: eine ungueltige Rechnung wird gezeigt, soweit
      das Stylesheet es kann. Loest ELandrixEInvoiceError aus, wenn das
      Dokument nicht wohlgeformt oder keine FA(3)-Rechnung ist, wenn ein
      gezeigter Text ein in HTML nicht erlaubtes Steuerzeichen (U+0080 bis
      U+009F) enthaelt oder wenn Dateien des Stylesheets fehlen oder
      scheitern; AOutput kann dann eine unfertige Seite enthalten. }
    procedure WriteHtml(ADocument, AOutput: TStream);
    { The folder with the official files (fa3 of addons/ksef); changing it
      drops the loaded schema and stylesheet.
      DE: Der Ordner mit den amtlichen Dateien (fa3 von addons/ksef); eine
      Aenderung verwirft das geladene Schema und Stylesheet. }
    property Folder: string read FFolder write SetFolder;
  end;

implementation

uses
  SysUtils,
  LandrixXmlBase,
  LandrixXmlReader,
  LandrixXmlXsdSchema,
  LandrixXmlXsdSchemaLoader,
  LandrixXmlXsdValidator,
  LandrixXmlXPathTree,
  LandrixXmlXslt;

const
  Fa3Namespace = 'http://crd.gov.pl/wzor/2025/06/25/13775/';
  SchemaName = 'schemat.xsd';
  StylesheetName = 'styl.xsl';
  { what the two refer to, and where they say it is }
  TypesUri = 'http://crd.gov.pl/xml/schematy/dziedzinowe/mf/2022/01/05/eD/DefinicjeTypy/';
  StructuresName = 'StrukturyDanych_v10-0E.xsd';
  ElementaryName = 'ElementarneTypyDanych_v10-0E.xsd';
  { also read by the stylesheet: the names of the countries }
  CountriesName = 'KodyKrajow_v10-0E.xsd';
  TemplatesUri = 'http://crd.gov.pl/xml/schematy/dziedzinowe/mf/2022/01/07/eD/DefinicjeSzablony/';
  TemplatesName = 'WspolneSzablonyWizualizacji_v12-0E.xsl';
  { a crafted document can produce an error per element }
  MaxSchemaErrors = 10000;

procedure Fail(const AMsg: string);
begin
  raise ELandrixEInvoiceError.Create('KSeF: ' + AMsg);
end;

{ The bytes from the stream's position to the end. }
function ReadRest(AStream: TStream): TMemoryStream;
var
  Count: Int64;
begin
  if AStream = nil then
    Fail('no document');
  Count := AStream.Size - AStream.Position;
  if Count > MaxInt then
    Fail('the document is larger than 2 GB');
  Result := TMemoryStream.Create;
  try
    { CopyFrom with 0 copies the whole stream: only when bytes are left }
    if Count > 0 then
      Result.CopyFrom(AStream, Count);
  except
    Result.Free;
    raise;
  end;
end;

destructor TLandrixEInvoiceKsefViewer.Destroy;
begin
  SetFolder('');
  inherited Destroy;
end;

procedure TLandrixEInvoiceKsefViewer.SetFolder(const AValue: string);
begin
  FreeAndNil(FSchema);
  FreeAndNil(FStylesheet);
  FreeAndNil(FResolver);
  FFolder := AValue;
end;

function TLandrixEInvoiceKsefViewer.FileOf(const AName: string): string;
begin
  if FFolder = '' then
    Fail('no folder');
  { absolute: a file name relative to the current folder must not be taken
    as relative to the schema document that refers to it }
  Result := ExpandFileName(IncludeTrailingPathDelimiter(FFolder) + AName);
  if not FileExists(Result) then
    Fail('missing ' + Result + ' (addons/ksef/install-ksef.ps1)');
end;

function TLandrixEInvoiceKsefViewer.Schema: TObject;
var
  Resolver: TLandrixXmlXsdResolver;
  FileName: string;
begin
  if FSchema = nil then
  begin
    Resolver := TLandrixXmlXsdResolver.Create;
    try
      Resolver.AddLocation(TypesUri + StructuresName, FileOf(StructuresName));
      Resolver.AddLocation(TypesUri + ElementaryName, FileOf(ElementaryName));
      Resolver.AddLocation(TypesUri + CountriesName, FileOf(CountriesName));
      FileName := FileOf(SchemaName);
      try
        FSchema := LandrixXmlXsdLoadSchema(FileName, Resolver);
      except
        { also a file that cannot be opened }
        on E: Exception do
          Fail('schema ' + SchemaName + ': ' + E.Message);
      end;
    finally
      Resolver.Free;
    end;
  end;
  Result := FSchema;
end;

function TLandrixEInvoiceKsefViewer.Stylesheet: TObject;
var
  Resolver: TLandrixXmlXsltResolver;
  Sheet: TLandrixXmlXsltStylesheet;
  FileName: string;
begin
  if FStylesheet = nil then
  begin
    { kept: the transformation reads the country names through it }
    FreeAndNil(FResolver);
    Resolver := TLandrixXmlXsltResolver.Create;
    FResolver := Resolver;
    Resolver.AddFile(TemplatesUri + TemplatesName, FileOf(TemplatesName));
    Resolver.AddFile(TypesUri + CountriesName, FileOf(CountriesName));
    FileName := FileOf(StylesheetName);
    Sheet := TLandrixXmlXsltStylesheet.Create;
    try
      Sheet.LoadFromFile(FileName, Resolver);
    except
      { also a file that cannot be opened }
      on E: Exception do
      begin
        Sheet.Free;
        Fail('stylesheet ' + StylesheetName + ': ' + E.Message);
      end;
    end;
    FStylesheet := Sheet;
  end;
  Result := FStylesheet;
end;

class function TLandrixEInvoiceKsefViewer.IsKsefInvoice(ADocument: TStream): Boolean;
var
  Data: TMemoryStream;
  Reader: TLandrixXmlReader;
  Start: Int64;
begin
  Result := False;
  if ADocument = nil then
    Exit;
  Start := ADocument.Position;
  try
    Data := ReadRest(ADocument);
    try
      Reader := TLandrixXmlReader.Create;
      try
        try
          Reader.LoadFromBuffer(Data.Memory^, Integer(Data.Size));
          while Reader.Read do
            if Reader.TokenType = xttStartElement then
            begin
              Result := (Reader.LocalNameUtf8 = 'Faktura') and (Reader.NamespaceUriUtf8 = Fa3Namespace);
              Break;
            end;
        except
          on ELandrixXmlError do
            Result := False;
        end;
      finally
        Reader.Free;
      end;
    finally
      Data.Free;
    end;
  finally
    ADocument.Position := Start;
  end;
end;

procedure AddError(ADiagnostics: TLandrixEInvoiceDiagnostics; const ACode, AText: string; const APath: TLandrixXmlUtf8;
  ALine, AColumn: Integer);
begin
  if ADiagnostics <> nil then
    ADiagnostics.AddDiagnostic(edk_RuleViolation, LandrixEInvoiceUtf8ToString(APath), ALine, AColumn, 0,
      TLandrixEInvoiceString(AText)).RuleID := TLandrixEInvoiceString(ACode);
end;

function TLandrixEInvoiceKsefViewer.Validate(ADocument: TStream; ADiagnostics: TLandrixEInvoiceDiagnostics): Boolean;
var
  Data: TMemoryStream;
  Reader: TLandrixXmlReader;
  Validator: TLandrixXmlXsdValidator;
  I: Integer;
begin
  Data := ReadRest(ADocument);
  try
    Validator := TLandrixXmlXsdValidator.Create(TLandrixXmlXsdSchemaSet(Schema));
    try
      Validator.MaxErrors := MaxSchemaErrors;
      Reader := TLandrixXmlReader.Create;
      try
        try
          Reader.LoadFromBuffer(Data.Memory^, Integer(Data.Size));
          Result := Validator.ValidateReader(Reader);
        except
          on E: ELandrixXmlError do
          begin
            AddError(ADiagnostics, 'generic-error', 'The document is not well-formed: ' + E.Message, '',
              E.Line, E.Column);
            Result := False;
            Exit;
          end;
        end;
      finally
        Reader.Free;
      end;
      for I := 0 to Validator.ErrorCount - 1 do
        AddError(ADiagnostics, Validator.Errors[I].Code, Validator.Errors[I].Message, Validator.Errors[I].Path,
          Validator.Errors[I].Line, Validator.Errors[I].Column);
      if Validator.Truncated then
        AddError(ADiagnostics, 'generic-error', 'more than ' + IntToStr(MaxSchemaErrors) +
          ' schema errors, or more message and path text than they may take; the rest is not listed', '', 0, 0);
    finally
      Validator.Free;
    end;
  finally
    Data.Free;
  end;
end;

procedure TLandrixEInvoiceKsefViewer.WriteHtml(ADocument, AOutput: TStream);
var
  Data: TMemoryStream;
  Reader: TLandrixXmlReader;
  Tree: TLandrixXmlXPathTree;
  Transformer: TLandrixXmlXsltTransformer;
begin
  Data := nil;
  Tree := TLandrixXmlXPathTree.Create;
  try
    Data := ReadRest(ADocument);
    Reader := TLandrixXmlReader.Create;
    try
      try
        Reader.LoadFromBuffer(Data.Memory^, Integer(Data.Size));
        Tree.LoadFromReader(Reader);
      except
        on E: ELandrixXmlError do
          Fail('the document is not well-formed: ' + E.Message);
      end;
    finally
      Reader.Free;
    end;
    if (Tree.DocumentElement < 0) or (Tree.LocalNameUtf8(Tree.DocumentElement) <> 'Faktura') or
       (Tree.NamespaceUriUtf8(Tree.DocumentElement) <> Fa3Namespace) then
      Fail('the document is no FA(3) invoice');
    Transformer := TLandrixXmlXsltTransformer.Create(TLandrixXmlXsltStylesheet(Stylesheet));
    try
      Transformer.Resolver := TLandrixXmlXsltResolver(FResolver);
      try
        Transformer.Transform(Tree, AOutput);
      except
        on E: ELandrixXmlError do
          Fail(E.Message);
      end;
    finally
      Transformer.Free;
    end;
  finally
    Tree.Free;
    Data.Free;
  end;
end;

end.
