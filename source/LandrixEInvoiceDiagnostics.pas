{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ Diagnostics of readers and writers: what was skipped, duplicated, could
  not be converted or is missing, with the position in the document. Readers
  and writers add entries and continue; they never raise for these cases.

  DE: Meldungen von Lesern und Schreibern: was uebersprungen wurde, doppelt
  vorkam, nicht umgewandelt werden konnte oder fehlt, mit der Position im
  Dokument. Leser und Schreiber fuegen Eintraege hinzu und arbeiten weiter;
  in diesen Faellen loesen sie keine Ausnahme aus. }

{ API: stable. Covered by semantic versioning from release 1.0 on.
  DE: API: stabil. Ab Version 1.0 durch die semantische Versionierung
  abgedeckt. }

unit LandrixEInvoiceDiagnostics;

{$I LandrixEInvoice.inc}

interface

uses
  SysUtils,
  Classes,
  Contnrs,
  LandrixEInvoiceTypes;

type
  { Kind of a diagnostic.
    DE: Art einer Meldung. }
  TLandrixEInvoiceDiagnosticKind = (
    { An element the model does not know; it was skipped.
      DE: Ein Element, das das Modell nicht kennt; es wurde uebersprungen. }
    edk_UnknownElement,
    { A second occurrence of an element that may occur only once; the first
      one is kept, the others are skipped.
      DE: Ein zweites Vorkommen eines Elements, das nur einmal vorkommen
      darf; das erste gilt, die weiteren werden uebersprungen. }
    edk_DuplicateElement,
    { Text where only elements are allowed; it was ignored.
      DE: Text, wo nur Elemente erlaubt sind; er wurde ignoriert. }
    edk_UnexpectedText,
    { An attribute the model does not know; it was ignored.
      DE: Ein Attribut, das das Modell nicht kennt; es wurde ignoriert. }
    edk_UnknownAttribute,
    { A value that does not match its type (e.g. no decimal number); the
      text is kept as it was read.
      DE: Ein Wert, der nicht zu seinem Typ passt (z. B. keine Dezimalzahl);
      der Text bleibt wie gelesen erhalten. }
    edk_InvalidValue,
    { A required element or attribute is missing.
      DE: Ein Pflichtelement oder Pflichtattribut fehlt. }
    edk_MissingElement,
    { An extension block (UBL ext:UBLExtensions, e.g. a signature) that the
      model does not keep; it was skipped as a whole and is never written.
      DE: Ein Erweiterungsblock (UBL ext:UBLExtensions, z. B. eine Signatur),
      den das Modell nicht behaelt; er wurde als Ganzes uebersprungen und
      wird nie geschrieben. }
    edk_SkippedExtension,
    { Mapping: a text that is present could not be converted into the typed
      field of the invoice model (e.g. '19,00' as an amount, an invalid
      date); the field keeps its "not set" value. Also used when a value
      had to be rounded.
      DE: Abbildung: ein vorhandener Text liess sich nicht in das
      typisierte Feld des Rechnungsmodells umwandeln (z. B. '19,00' als
      Betrag, ein ungueltiges Datum); das Feld bleibt "nicht gesetzt". Auch
      wenn ein Wert gerundet werden musste. }
    edk_ConversionFailed,
    { Mapping: a code that the code list does not know; reading keeps it in
      the ...Other field next to the enumeration (the VAT point date code,
      BT-8, in its own text field). Also: an enumeration and its ...Other
      field are set to different codes (the enumeration is written), and a
      specification identifier (BT-24) the library does not know.
      DE: Abbildung: ein Code, den die Codeliste nicht kennt; das Lesen
      behaelt ihn im Feld ...Other neben der Aufzaehlung (den Code fuer das
      Steuerdatum, BT-8, in seinem Textfeld). Auch: eine Aufzaehlung und ihr
      Feld ...Other sind auf verschiedene Codes gesetzt (geschrieben wird
      die Aufzaehlung), und eine Spezifikationskennung (BT-24), die die
      Bibliothek nicht kennt. }
    edk_UnknownCode,
    { Mapping: content of the syntax model that the invoice model has no
      place for; it remains available in the syntax model only.
      DE: Abbildung: Inhalt des Syntaxmodells, fuer den das Rechnungsmodell
      keinen Platz hat; er bleibt nur im Syntaxmodell erhalten. }
    edk_NotMapped,
    { Mapping: content of the invoice model that the target specification
      does not allow; it was left out. Content it only discourages is
      written; the message says which of the two happened. In a CII syntax
      model passed for writing, content outside the Factur-X profile is an
      error and stays in the model.
      DE: Abbildung: Inhalt des Rechnungsmodells, den die
      Zielspezifikation nicht erlaubt; er wurde weggelassen. Inhalt, von
      dem sie nur abraet, wird geschrieben; die Meldung sagt, was davon
      zutrifft. In einem CII-Syntaxmodell, das zum Schreiben uebergeben
      wird, ist Inhalt ausserhalb des Factur-X-Profils ein Fehler und
      bleibt im Modell. }
    edk_NotAllowed,
    { Check: the invoice violates a business rule of the target (RuleID
      names it, e.g. BR-DE-15; LX-... for rules of this library).
      DE: Pruefung: die Rechnung verletzt eine Geschaeftsregel des Ziels
      (RuleID nennt sie, z. B. BR-DE-15; LX-... fuer Regeln dieser
      Bibliothek). }
    edk_RuleViolation
  );

  { How serious a diagnostic is. Errors mean that data was lost or the
    output is invalid.
    DE: Wie schwer eine Meldung wiegt. Fehler bedeuten, dass Daten verloren
    gingen oder die Ausgabe ungueltig ist. }
  TLandrixEInvoiceDiagnosticSeverity = (
    { Information only, nothing is lost. DE: Nur zur Information, nichts
      geht verloren. }
    eds_Info,
    { Something was skipped, ignored or adjusted.
      DE: Etwas wurde uebersprungen, ignoriert oder angepasst. }
    eds_Warning,
    { Data was lost or the output is invalid.
      DE: Daten gingen verloren oder die Ausgabe ist ungueltig. }
    eds_Error
  );

  { One diagnostic. Line, Column and Offset are 0 when there is no position
    (e.g. when writing); Line tells whether there is one, as Offset 0 is also
    the start of a document. The exception ELandrixEInvoiceFormatError uses
    Offset -1 for that.
    DE: Eine Meldung. Line, Column und Offset sind 0, wenn es keine Position
    gibt (z. B. beim Schreiben); ob es eine gibt, sagt Line, denn Offset 0
    ist auch der Anfang eines Dokuments. Die Ausnahme
    ELandrixEInvoiceFormatError verwendet dafuer Offset -1. }
  TLandrixEInvoiceDiagnostic = class(TObject)
  public
    { What happened (see TLandrixEInvoiceDiagnosticKind).
      DE: Was geschah (siehe TLandrixEInvoiceDiagnosticKind). }
    Kind: TLandrixEInvoiceDiagnosticKind;
    { Set from the kind (LandrixEInvoiceDiagnosticDefaultSeverity); may be
      changed by the code that adds the entry.
      DE: Wird aus der Art gesetzt (LandrixEInvoiceDiagnosticDefaultSeverity);
      der Code, der den Eintrag anlegt, darf sie aendern. }
    Severity: TLandrixEInvoiceDiagnosticSeverity;
    { Where. Reading, writing and the Factur-X code asserts: the element
      path, e.g. /rsm:CrossIndustryInvoice/rsm:ExchangedDocument/ram:ID. The
      rule check of the invoice model: the model path of the first place
      that violates the rule, e.g. InvoiceLines[0].LineAmount (indexes from
      0, sub lines as InvoiceLines[0].SubInvoiceLines[1]), '' when the rule
      names no single place. The PDF checker: the place in the PDF.
      DE: Wo. Lesen, Schreiben und die Factur-X-Code-Asserts: der
      Elementpfad, z. B. /rsm:CrossIndustryInvoice/rsm:ExchangedDocument/ram:ID.
      Die Regelpruefung des Rechnungsmodells: der Modellpfad der ersten
      Stelle, die die Regel verletzt, z. B. InvoiceLines[0].LineAmount
      (Indizes ab 0, Unterpositionen als
      InvoiceLines[0].SubInvoiceLines[1]), '', wenn die Regel keine
      einzelne Stelle nennt. Der PDF-Pruefer: der Ort im PDF. }
    Path: TLandrixEInvoiceString;
    { Line of the place in the read document, counted from 1; 0 without a position.
      DE: Zeile der Stelle im gelesenen Dokument, ab 1 gezaehlt; 0 ohne Position. }
    Line: Integer;
    { Column of the place in that line, counted from 1; 0 without a position.
      DE: Spalte der Stelle in dieser Zeile, ab 1 gezaehlt; 0 ohne Position. }
    Column: Integer;
    { Byte offset of the place from the start of the read document; 0 without a position.
      DE: Byte-Abstand der Stelle vom Anfang des gelesenen Dokuments; 0 ohne Position. }
    Offset: Int64;
    { English message. DE: Meldungstext (englisch). }
    Message: TLandrixEInvoiceString;
    { Identifier of the violated rule (edk_RuleViolation, e.g. BR-DE-15 or
      LX-CC-04; also an edk_MissingElement of the CII writer when a
      cardinality rule of Factur-X or of the EN 16931 CII rules requires
      the element, e.g. FX-SCH-A-000019 or CII-SR-014); '' otherwise. The LX-... identifiers of this
      library are stable; the others follow the rule set they come from.
      DE: Kennung der verletzten Regel (edk_RuleViolation, z. B. BR-DE-15
      oder LX-CC-04; auch ein edk_MissingElement des CII-Writers, wenn eine
      Kardinalitaetsregel von Factur-X oder der CII-Regeln der EN 16931
      das Element verlangt, z. B. FX-SCH-A-000019 oder CII-SR-014); sonst ''. Die Kennungen LX-... dieser Bibliothek
      sind stabil; die anderen folgen dem Regelwerk, aus dem sie stammen. }
    RuleID: TLandrixEInvoiceString;
    { Rule check and calculation of the invoice model: the business terms
      the entry is about, e.g. 'BT-106, BT-131'; '' otherwise.
      DE: Regelpruefung und Berechnung des Rechnungsmodells: die
      Geschaeftsbegriffe, um die es in dem Eintrag geht, z. B.
      'BT-106, BT-131'; sonst ''. }
    Terms: TLandrixEInvoiceString;
    { Rule check: the value the rule expects and the value found at Path,
      as text (decimal numbers with '.', dates as YYYY-MM-DD; Found as
      written, Expected as the rule computes it, possibly with more
      decimals; a rule that compares
      magnitudes, as BR-CO-17 does, gives both without sign); '' when the
      rule does not give them.
      DE: Regelpruefung: der Wert, den die Regel erwartet, und der Wert, der
      bei Path steht, als Text (Dezimalzahlen mit '.', Datumswerte als
      JJJJ-MM-TT; Found wie
      geschrieben, Expected wie die Regel ihn berechnet, unter Umstaenden
      mit mehr Nachkommastellen; eine Regel, die Betraege ohne Vorzeichen
      vergleicht, wie BR-CO-17, gibt beide ohne Vorzeichen an); '', wenn
      die Regel sie nicht angibt. }
    Expected: TLandrixEInvoiceString;
    { See Expected.
      DE: Siehe Expected. }
    Found: TLandrixEInvoiceString;
    { Rule check: how Expected was computed, in English for people (e.g.
      'sum of the line net amounts (BT-131) of 3 lines'); the wording may
      change in any release; '' when the rule does not give it.
      DE: Regelpruefung: wie Expected berechnet wurde, englisch fuer
      Menschen (z. B. 'sum of the line net amounts (BT-131) of 3 lines');
      der Wortlaut kann sich in jeder Version aendern; '', wenn die Regel
      ihn nicht angibt. }
    Calculation: TLandrixEInvoiceString;
    { Copies every field of ASource.
      DE: Uebernimmt jedes Feld von ASource. }
    procedure Assign(ASource: TLandrixEInvoiceDiagnostic);
  end;

  { List of diagnostics (owns its entries).
    DE: Liste von Meldungen (besitzt ihre Eintraege). }
  TLandrixEInvoiceDiagnostics = class(TObjectList)
  protected
    function GetItem(Index: TLandrixEInvoiceListIndex): TLandrixEInvoiceDiagnostic;
  public
    { The entry at Index (0-based); the list owns its entries.
      DE: Der Eintrag an Index (ab 0); die Liste besitzt ihre Eintraege. }
    property Items[Index: TLandrixEInvoiceListIndex]: TLandrixEInvoiceDiagnostic read GetItem; default;
    { Adds an entry and returns it. DE: Fuegt einen Eintrag hinzu und liefert
      ihn. }
    function AddDiagnostic(AKind: TLandrixEInvoiceDiagnosticKind;
      const APath: TLandrixEInvoiceString; ALine, AColumn: Integer; AOffset: Int64;
      const AMessage: TLandrixEInvoiceString): TLandrixEInvoiceDiagnostic;
    { Adds a copy of ASource (every field) and returns it.
      DE: Fuegt eine Kopie von ASource (jedes Feld) hinzu und liefert sie. }
    function AddCopy(ASource: TLandrixEInvoiceDiagnostic): TLandrixEInvoiceDiagnostic;
    { Number of entries of one kind. DE: Anzahl der Eintraege einer Art. }
    function CountOf(AKind: TLandrixEInvoiceDiagnosticKind): Integer;
    { True if an entry has the severity eds_Error.
      DE: True, wenn ein Eintrag die Schwere eds_Error hat. }
    function HasErrors: Boolean;
    { All entries, one per line: "line:column kind path: message", with
      " [rule]" after the kind when RuleID is set, the terms after the path
      (in parentheses when there is a path, else in its place) and
      " (expected ..., found ...)" after the message when one of them is
      set.
      DE: Alle Eintraege, einer je Zeile: "Zeile:Spalte Art Pfad: Text",
      mit " [Regel]" nach der Art, wenn RuleID gesetzt ist, den Begriffen
      nach dem Pfad (in Klammern, wenn es einen Pfad gibt, sonst an seiner
      Stelle) und " (expected ..., found ...)" nach dem Text, wenn eines
      davon gesetzt ist. }
    function ToText: TLandrixEInvoiceString;
  end;

{ Default severity of a kind: eds_Error for edk_MissingElement,
  edk_ConversionFailed and edk_RuleViolation (invalid output, lost value;
  a rule check sets the severity of its rule), eds_Info for
  edk_UnknownCode, eds_Warning otherwise. Content of an invoice a target
  does not allow (edk_NotAllowed) is a warning: it is left out, so one
  invoice can be written to several targets.
  DE: Standard-Schwere einer Art: eds_Error fuer edk_MissingElement,
  edk_ConversionFailed und edk_RuleViolation (ungueltige Ausgabe, verlorener
  Wert; eine Regelpruefung setzt die Schwere ihrer Regel), eds_Info fuer
  edk_UnknownCode, sonst eds_Warning. Inhalt einer Rechnung, den ein Ziel
  nicht erlaubt (edk_NotAllowed), ist eine Warnung: er wird weggelassen, so
  laesst sich eine Rechnung in mehrere Ziele schreiben. }
function LandrixEInvoiceDiagnosticDefaultSeverity(
  AKind: TLandrixEInvoiceDiagnosticKind): TLandrixEInvoiceDiagnosticSeverity;

{ Name of a kind for messages, e.g. 'UnknownElement'.
  DE: Name einer Art fuer Meldungen, z. B. 'UnknownElement'. }
function LandrixEInvoiceDiagnosticKindToStr(AKind: TLandrixEInvoiceDiagnosticKind): TLandrixEInvoiceString;

implementation

const
  KindNames: array[TLandrixEInvoiceDiagnosticKind] of TLandrixEInvoiceString = (
    'UnknownElement', 'DuplicateElement', 'UnexpectedText', 'UnknownAttribute',
    'InvalidValue', 'MissingElement', 'SkippedExtension', 'ConversionFailed',
    'UnknownCode', 'NotMapped', 'NotAllowed', 'RuleViolation');

  DefaultSeverities: array[TLandrixEInvoiceDiagnosticKind] of TLandrixEInvoiceDiagnosticSeverity = (
    eds_Warning, eds_Warning, eds_Warning, eds_Warning, eds_Warning, eds_Error, eds_Warning,
    eds_Error, eds_Info, eds_Warning, eds_Warning, eds_Error);

function LandrixEInvoiceDiagnosticDefaultSeverity(
  AKind: TLandrixEInvoiceDiagnosticKind): TLandrixEInvoiceDiagnosticSeverity;
begin
  Result := DefaultSeverities[AKind];
end;

function LandrixEInvoiceDiagnosticKindToStr(AKind: TLandrixEInvoiceDiagnosticKind): TLandrixEInvoiceString;
begin
  Result := KindNames[AKind];
end;

procedure TLandrixEInvoiceDiagnostic.Assign(ASource: TLandrixEInvoiceDiagnostic);
begin
  Kind := ASource.Kind;
  Severity := ASource.Severity;
  Path := ASource.Path;
  Line := ASource.Line;
  Column := ASource.Column;
  Offset := ASource.Offset;
  Message := ASource.Message;
  RuleID := ASource.RuleID;
  Terms := ASource.Terms;
  Expected := ASource.Expected;
  Found := ASource.Found;
  Calculation := ASource.Calculation;
end;

function TLandrixEInvoiceDiagnostics.GetItem(Index: TLandrixEInvoiceListIndex): TLandrixEInvoiceDiagnostic;
begin
  Result := TLandrixEInvoiceDiagnostic(inherited Items[Index]);
end;

function TLandrixEInvoiceDiagnostics.AddDiagnostic(AKind: TLandrixEInvoiceDiagnosticKind;
  const APath: TLandrixEInvoiceString; ALine, AColumn: Integer; AOffset: Int64;
  const AMessage: TLandrixEInvoiceString): TLandrixEInvoiceDiagnostic;
begin
  Result := TLandrixEInvoiceDiagnostic.Create;
  Result.Kind := AKind;
  Result.Severity := DefaultSeverities[AKind];
  Result.Path := APath;
  Result.Line := ALine;
  Result.Column := AColumn;
  Result.Offset := AOffset;
  Result.Message := AMessage;
  Add(Result);
end;

function TLandrixEInvoiceDiagnostics.AddCopy(ASource: TLandrixEInvoiceDiagnostic): TLandrixEInvoiceDiagnostic;
begin
  Result := TLandrixEInvoiceDiagnostic.Create;
  Result.Assign(ASource);
  Add(Result);
end;

function TLandrixEInvoiceDiagnostics.CountOf(AKind: TLandrixEInvoiceDiagnosticKind): Integer;
var
  I: TLandrixEInvoiceListIndex;
begin
  Result := 0;
  for I := 0 to Count - 1 do
    if Items[I].Kind = AKind then
      Inc(Result);
end;

function TLandrixEInvoiceDiagnostics.HasErrors: Boolean;
var
  I: TLandrixEInvoiceListIndex;
begin
  Result := True;
  for I := 0 to Count - 1 do
    if Items[I].Severity = eds_Error then
      Exit;
  Result := False;
end;

function TLandrixEInvoiceDiagnostics.ToText: TLandrixEInvoiceString;
var
  I: TLandrixEInvoiceListIndex;
  D: TLandrixEInvoiceDiagnostic;
  Where: TLandrixEInvoiceString;
begin
  Result := '';
  for I := 0 to Count - 1 do
  begin
    D := Items[I];
    Result := Result + TLandrixEInvoiceString(IntToStr(D.Line)) + ':' +
      TLandrixEInvoiceString(IntToStr(D.Column)) + ' ' + KindNames[D.Kind];
    if D.RuleID <> '' then
      Result := Result + ' [' + D.RuleID + ']';
    Where := D.Path;
    if D.Terms <> '' then
      if Where = '' then
        Where := D.Terms
      else
        Where := Where + ' (' + D.Terms + ')';
    Result := Result + ' ' + Where + ': ' + D.Message;
    if (D.Expected <> '') or (D.Found <> '') then
      Result := Result + ' (expected ' + D.Expected + ', found ' + D.Found + ')';
    Result := Result + #13#10;
  end;
end;

end.
