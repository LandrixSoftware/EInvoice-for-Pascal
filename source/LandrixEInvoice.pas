{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ The facade: read and write electronic invoices with one call.

  Writing resolves the target (an unknown target raises
  ELandrixEInvoiceTargetError before any file is opened), checks the
  business rules, maps the invoice to the syntax model and serialises it in
  memory. Only if no error remains is the result written; otherwise
  ELandrixEInvoiceWriteError carries the diagnostics and nothing is written.
  Options change this (TLandrixEInvoiceOption).

  Reading detects PDF by content, reads the syntax model, maps it to the
  invoice and returns a TLandrixEInvoiceDocument that owns both. It raises
  only when no document can be produced (ELandrixEInvoiceFormatError,
  ELandrixEInvoicePdfError); everything about the content is in the
  diagnostics of the document.

  DE: Die Fassade: elektronische Rechnungen mit einem Aufruf lesen und
  schreiben.

  Schreiben loest die Zielangabe auf (eine unbekannte Zielangabe loest
  ELandrixEInvoiceTargetError aus, bevor eine Datei geoeffnet wird), prueft
  die Geschaeftsregeln, bildet die Rechnung auf das Syntaxmodell ab und
  serialisiert es im Speicher. Nur wenn kein Fehler bleibt, wird das
  Ergebnis geschrieben; sonst traegt ELandrixEInvoiceWriteError die
  Meldungen und es wird nichts geschrieben. Optionen aendern das
  (TLandrixEInvoiceOption).

  Lesen erkennt PDF am Inhalt, liest das Syntaxmodell, bildet es auf die
  Rechnung ab und liefert ein TLandrixEInvoiceDocument, das beides besitzt.
  Es loest nur dann eine Ausnahme aus, wenn kein Dokument entstehen kann
  (ELandrixEInvoiceFormatError, ELandrixEInvoicePdfError); alles zum Inhalt
  steht in den Meldungen des Dokuments. }

{ API: stable. Covered by semantic versioning from release 1.0 on.
  DE: API: stabil. Ab Version 1.0 durch die semantische Versionierung
  abgedeckt. }

unit LandrixEInvoice;

{$I LandrixEInvoice.inc}

interface

uses
  Classes,
  LandrixXmlBase,
  LandrixEInvoiceTypes,
  LandrixEInvoiceDiagnostics,
  LandrixEInvoiceSpecs,
  LandrixEInvoiceInvoice,
  LandrixEInvoiceCII,
  LandrixEInvoiceUBL,
  LandrixEInvoicePdf;

type
  { Options of the facade; the default is the empty set.
    DE: Optionen der Fassade; Vorgabe ist die leere Menge. }
  TLandrixEInvoiceOption = (
    { Content the target does not allow or discourages (edk_NotAllowed) is an
      error, also where the mapping leaves it out.
      DE: Inhalt, den das Ziel nicht erlaubt oder von dem es abraet
      (edk_NotAllowed), ist ein Fehler, auch wo die Abbildung ihn weglaesst. }
    eio_Strict,
    { Writing and Check do not check the business rules (BR-..., BR-DE-...,
      Peppol rules) of the invoice model.
      DE: Schreiben und Check pruefen die Geschaeftsregeln (BR-...,
      BR-DE-..., Peppol-Regeln) des Rechnungsmodells nicht. }
    eio_NoRuleCheck,
    { Writing writes despite errors; ADiagnostics still receives them. A
      value that cannot be serialised at all still raises
      ELandrixEInvoiceWriteError. Check counts the errors as without it.
      DE: Schreiben schreibt trotz Fehlern; ADiagnostics erhaelt sie
      trotzdem. Ein Wert, der sich gar nicht serialisieren laesst, loest
      weiterhin ELandrixEInvoiceWriteError aus. Check zaehlt die Fehler wie
      ohne diese Option. }
    eio_WriteDespiteErrors,
    { Reading checks the business rules of the detected specification;
      nothing is checked when BT-24 is unknown (Info.SpecFound False).
      DE: Lesen prueft die Geschaeftsregeln der erkannten Spezifikation; bei
      unbekannter BT-24 (Info.SpecFound False) wird nichts geprueft. }
    eio_CheckOnRead,
    { Reading frees the syntax model after the mapping (CII, UBLInvoice and
      UBLCreditNote of the document are nil).
      DE: Lesen gibt das Syntaxmodell nach der Abbildung frei (CII,
      UBLInvoice und UBLCreditNote des Dokuments sind nil). }
    eio_InvoiceOnly,
    { Reading treats the input as XML and does not look for a PDF.
      DE: Lesen behandelt die Eingabe als XML und sucht kein PDF. }
    eio_NoPdf
  );
  { The options of reading, writing and checking. DE: Die Optionen fuer
    Lesen, Schreiben und Pruefen. }
  TLandrixEInvoiceOptions = set of TLandrixEInvoiceOption;

  { Where a read document came from. DE: Woher ein gelesenes Dokument kam. }
  TLandrixEInvoiceSource = (
    { An XML document. DE: Ein XML-Dokument. }
    eso_Xml,
    { A PDF with the invoice embedded. DE: Ein PDF mit eingebetteter
      Rechnung. }
    eso_Pdf);

  { What reading found out about a document. The specification is decided
    by the identifier BT-24, never by the content.
    DE: Was das Lesen ueber ein Dokument herausgefunden hat. Die
    Spezifikation entscheidet die Kennung BT-24, nie der Inhalt. }
  TLandrixEInvoiceDocumentInfo = record
    { XML, or a PDF with the invoice embedded. DE: XML oder ein PDF mit
      eingebetteter Rechnung. }
    Source: TLandrixEInvoiceSource;
    { Local name of the root element of the invoice: Invoice, CreditNote or
      CrossIndustryInvoice, also when it was read from an SBDH envelope.
      DE: Lokaler Name des Wurzelelements der Rechnung: Invoice, CreditNote
      oder CrossIndustryInvoice, auch wenn sie aus einem SBDH-Umschlag
      gelesen wurde. }
    RootName: TLandrixEInvoiceString;
    { The syntax of the root element, UBL or CII. DE: Die Syntax des
      Wurzelelements, UBL oder CII. }
    Syntax: TLandrixEInvoiceSyntax;
    { BT-24 as read ('' if absent).
      DE: BT-24 wie gelesen ('' wenn nicht vorhanden). }
    CustomizationID: TLandrixEInvoiceString;
    { BT-23 as read ('' if absent). DE: BT-23 wie gelesen ('' wenn nicht
      vorhanden). }
    ProfileID: TLandrixEInvoiceString;
    { True if the specification directory has an entry for RootName and
      CustomizationID; Spec is the empty entry otherwise. Spec.ExactVersion
      is the release the library is built for, not the release of the
      sender.
      DE: True, wenn das Spezifikationsverzeichnis einen Eintrag fuer
      RootName und CustomizationID hat; sonst ist Spec der leere Eintrag.
      Spec.ExactVersion ist der Stand, fuer den die Bibliothek gebaut ist,
      nicht der Stand des Absenders. }
    SpecFound: Boolean;
    { The directory entry of the specification (see SpecFound).
      DE: Der Verzeichniseintrag der Spezifikation (siehe SpecFound). }
    Spec: TLandrixEInvoiceSpec;
    { BT-24 is the identifier of the XRechnung extension.
      DE: BT-24 ist die Kennung der XRechnung-Extension. }
    UsesExtension: Boolean;
    { PDF only: the name of the embedded invoice; empty for XML.
      DE: Nur PDF: Name der eingebetteten Rechnung; leer bei XML. }
    PdfAttachmentName: TLandrixEInvoiceString;
    { PDF only: the facts of the extraction; empty for XML.
      DE: Nur PDF: die Angaben der Extraktion; leer bei XML. }
    Pdf: TLandrixEInvoicePdfExtractInfo;
  end;

  { A read document: the invoice, the syntax model it was read from (one of
    CII, UBLInvoice, UBLCreditNote; nil with eio_InvoiceOnly), the
    diagnostics and the info. The document owns all of them. Invoice and
    syntax model are independent: changing one does not change the other.
    DE: Ein gelesenes Dokument: die Rechnung, das Syntaxmodell, aus dem sie
    gelesen wurde (eines von CII, UBLInvoice, UBLCreditNote; nil mit
    eio_InvoiceOnly), die Meldungen und die Info. Das Dokument besitzt
    alles. Rechnung und Syntaxmodell sind unabhaengig: eine Aenderung am
    einen aendert das andere nicht. }
  TLandrixEInvoiceDocument = class(TObject)
  private
    FInvoice: TLandrixInvoice;
    FCII: TLandrixCIIInvoice;
    FUBLInvoice: TLandrixUBLInvoice;
    FUBLCreditNote: TLandrixUBLCreditNote;
    FDiagnostics: TLandrixEInvoiceDiagnostics;
    FInfo: TLandrixEInvoiceDocumentInfo;
  public
    { An empty document; reading creates and fills it. DE: Ein leeres
      Dokument; das Lesen legt es an und fuellt es. }
    constructor Create;
    destructor Destroy; override;
    { Returns the invoice and gives up its ownership; Invoice is nil
      afterwards.
      DE: Liefert die Rechnung und gibt den Besitz ab; Invoice ist danach
      nil. }
    function DetachInvoice: TLandrixInvoice;
    { Frees the syntax model (CII, UBLInvoice, UBLCreditNote become nil).
      DE: Gibt das Syntaxmodell frei (CII, UBLInvoice, UBLCreditNote werden
      nil). }
    procedure FreeSyntaxModel;
    { The invoice in the semantic model; nil after DetachInvoice.
      DE: Die Rechnung im semantischen Modell; nil nach DetachInvoice. }
    property Invoice: TLandrixInvoice read FInvoice;
    { The CII syntax model the invoice was read from; nil for UBL, with
      eio_InvoiceOnly and after FreeSyntaxModel.
      DE: Das CII-Syntaxmodell, aus dem die Rechnung gelesen wurde; nil bei
      UBL, mit eio_InvoiceOnly und nach FreeSyntaxModel. }
    property CII: TLandrixCIIInvoice read FCII;
    { The UBL syntax model of an Invoice root; nil otherwise, with
      eio_InvoiceOnly and after FreeSyntaxModel.
      DE: Das UBL-Syntaxmodell einer Invoice-Wurzel; sonst nil, mit
      eio_InvoiceOnly und nach FreeSyntaxModel. }
    property UBLInvoice: TLandrixUBLInvoice read FUBLInvoice;
    { The UBL syntax model of a CreditNote root; nil otherwise, with
      eio_InvoiceOnly and after FreeSyntaxModel.
      DE: Das UBL-Syntaxmodell einer CreditNote-Wurzel; sonst nil, mit
      eio_InvoiceOnly und nach FreeSyntaxModel. }
    property UBLCreditNote: TLandrixUBLCreditNote read FUBLCreditNote;
    { The diagnostics of reading (and of the rule check with
      eio_CheckOnRead). DE: Die Meldungen des Lesens (und der
      Regelpruefung mit eio_CheckOnRead). }
    property Diagnostics: TLandrixEInvoiceDiagnostics read FDiagnostics;
    { What reading found out about the document. DE: Was das Lesen ueber
      das Dokument herausgefunden hat. }
    property Info: TLandrixEInvoiceDocumentInfo read FInfo;
  end;

  { The target has no entry in the specification directory, cannot be
    written or does not match the syntax model.
    DE: Die Zielangabe hat keinen Eintrag im Spezifikationsverzeichnis,
    kann nicht geschrieben werden oder passt nicht zum Syntaxmodell. }
  ELandrixEInvoiceTargetError = class(ELandrixEInvoiceError);

  { The input is no readable invoice: not well-formed XML (Line, Column and
    Offset tell where; 0, 0, -1 if unknown), an unknown root element, ZUGFeRD
    1.
    DE: Die Eingabe ist keine lesbare Rechnung: kein wohlgeformtes XML (Line,
    Column und Offset sagen wo; 0, 0, -1 wenn unbekannt), ein unbekanntes
    Wurzelelement, ZUGFeRD 1. }
  ELandrixEInvoiceFormatError = class(ELandrixEInvoiceError)
  private
    FLine: Integer;
    FColumn: Integer;
    FOffset: Int64;
  public
    { The error at ALine, AColumn and AOffset (0, 0, -1 if unknown).
      DE: Der Fehler bei ALine, AColumn und AOffset (0, 0, -1 wenn
      unbekannt). }
    constructor CreateAt(const AMessage: string; ALine, AColumn: Integer; AOffset: Int64);
    { Line of the error; 0 if unknown. DE: Zeile des Fehlers; 0 wenn
      unbekannt. }
    property Line: Integer read FLine;
    { Column of the error; 0 if unknown. DE: Spalte des Fehlers; 0 wenn
      unbekannt. }
    property Column: Integer read FColumn;
    { Offset of the error in the input as the XML reader counts it; -1 if
      unknown. DE: Position des Fehlers in der Eingabe, wie der XML-Leser
      sie zaehlt; -1 wenn unbekannt. }
    property Offset: Int64 read FOffset;
  end;

  { The PDF could not be read or contains no invoice.
    DE: Das PDF liess sich nicht lesen oder enthaelt keine Rechnung. }
  ELandrixEInvoicePdfError = class(ELandrixEInvoiceError);

  { Writing was refused because of errors; Diagnostics holds the
    diagnostics of the operation (owned by the exception).
    DE: Das Schreiben wurde wegen Fehlern verweigert; Diagnostics enthaelt
    die Meldungen des Vorgangs (gehoert der Ausnahme). }
  ELandrixEInvoiceWriteError = class(ELandrixEInvoiceError)
  private
    FDiagnostics: TLandrixEInvoiceDiagnostics;
  public
    { Takes ownership of ADiagnostics. DE: Uebernimmt ADiagnostics. }
    constructor CreateWithDiagnostics(const AMessage: string; ADiagnostics: TLandrixEInvoiceDiagnostics);
    destructor Destroy; override;
    { The diagnostics with the errors that refused writing.
      DE: Die Meldungen mit den Fehlern, die das Schreiben verweigert haben. }
    property Diagnostics: TLandrixEInvoiceDiagnostics read FDiagnostics;
  end;

  { The facade. Every method is a class method. ADiagnostics (nil:
    discarded) receives the diagnostics of the operation; entries already
    in it stay.
    Exceptions: a model or stream that is nil raises ELandrixEInvoiceError;
    a file that cannot be opened raises EFOpenError (reading) or
    EFCreateError (writing) of Classes, a stream its own exceptions.
    DE: Die Fassade. Alle Methoden sind Klassenmethoden. ADiagnostics (nil:
    verworfen) erhaelt die Meldungen des Vorgangs; vorhandene Eintraege
    bleiben.
    Ausnahmen: ein Modell oder Stream nil loest ELandrixEInvoiceError aus;
    eine Datei, die sich nicht oeffnen laesst, EFOpenError (Lesen) oder
    EFCreateError (Schreiben) aus Classes, ein Stream seine eigenen
    Ausnahmen. }
  TLandrixEInvoice = class(TObject)
  public
    { Writes AInvoice for ATarget (see the unit description).
      DE: Schreibt AInvoice fuer ATarget (siehe Unit-Beschreibung). }
    class procedure SaveToFile(AInvoice: TLandrixInvoice; const AFileName: TLandrixEInvoiceString;
      const ATarget: TLandrixEInvoiceTarget; AOptions: TLandrixEInvoiceOptions = [];
      ADiagnostics: TLandrixEInvoiceDiagnostics = nil); overload;
    { As SaveToFile, into AStream from its current position.
      DE: Wie SaveToFile, in AStream ab seiner aktuellen Position. }
    class procedure SaveToStream(AInvoice: TLandrixInvoice; AStream: TStream;
      const ATarget: TLandrixEInvoiceTarget; AOptions: TLandrixEInvoiceOptions = [];
      ADiagnostics: TLandrixEInvoiceDiagnostics = nil); overload;
    { As SaveToFile, as UTF-8 bytes. DE: Wie SaveToFile, als UTF-8-Bytes. }
    class function SaveToUtf8(AInvoice: TLandrixInvoice; const ATarget: TLandrixEInvoiceTarget;
      AOptions: TLandrixEInvoiceOptions = []; ADiagnostics: TLandrixEInvoiceDiagnostics = nil): TLandrixEInvoiceUtf8;
      overload;
    { As SaveToUtf8, as text. The text keeps the declaration
      encoding="UTF-8": store it as UTF-8 (LandrixEInvoiceStringToUtf8, or
      SaveToFile/SaveToStream), never through a code page. On Delphi 6-2007
      the result is a WideString; assigning it to a string loses characters
      outside the system code page.
      DE: Wie SaveToUtf8, als Text. Der Text behaelt die Deklaration
      encoding="UTF-8": als UTF-8 speichern (LandrixEInvoiceStringToUtf8
      oder SaveToFile/SaveToStream), nie ueber eine Codepage. Unter Delphi
      6-2007 ist das Ergebnis ein WideString; die Zuweisung an einen string
      verliert Zeichen ausserhalb der System-Codepage. }
    class function SaveToText(AInvoice: TLandrixInvoice; const ATarget: TLandrixEInvoiceTarget;
      AOptions: TLandrixEInvoiceOptions = []; ADiagnostics: TLandrixEInvoiceDiagnostics = nil): TLandrixEInvoiceString;
      overload;

    { Writes a syntax model for ATarget. Checked are the content the
      Factur-X profile does not contain, the content the schema and the
      profile require, and that BT-24 of the model belongs to ATarget; for
      CII also rules on the number of elements, for the Factur-X profiles
      those on codes and, from BASIC on, on the base quantities of the
      prices too (eio_NoRuleCheck leaves these out). The
      other business rules need the invoice model and are not checked here.
      DE: Schreibt ein Syntaxmodell fuer ATarget. Geprueft werden Inhalt,
      den das Factur-X-Profil nicht enthaelt, der Inhalt, den Schema und
      Profil verlangen, und dass BT-24 des Modells zu ATarget gehoert; bei
      CII auch Regeln zur Anzahl der Elemente, bei den Factur-X-Profilen
      zudem die zu Codes und ab BASIC zu den Basismengen der Preise
      (eio_NoRuleCheck laesst sie weg). Die uebrigen
      Geschaeftsregeln brauchen das Rechnungsmodell und werden hier nicht
      geprueft. }
    class procedure SaveToFile(ACII: TLandrixCIIInvoice; const AFileName: TLandrixEInvoiceString;
      const ATarget: TLandrixEInvoiceTarget; AOptions: TLandrixEInvoiceOptions = [];
      ADiagnostics: TLandrixEInvoiceDiagnostics = nil); overload;
    class procedure SaveToFile(AUBL: TLandrixUBLInvoice; const AFileName: TLandrixEInvoiceString;
      const ATarget: TLandrixEInvoiceTarget; AOptions: TLandrixEInvoiceOptions = [];
      ADiagnostics: TLandrixEInvoiceDiagnostics = nil); overload;
    class procedure SaveToFile(AUBL: TLandrixUBLCreditNote; const AFileName: TLandrixEInvoiceString;
      const ATarget: TLandrixEInvoiceTarget; AOptions: TLandrixEInvoiceOptions = [];
      ADiagnostics: TLandrixEInvoiceDiagnostics = nil); overload;
    { As SaveToFile for a syntax model, into AStream from its current
      position. DE: Wie SaveToFile fuer ein Syntaxmodell, in AStream ab
      seiner aktuellen Position. }
    class procedure SaveToStream(ACII: TLandrixCIIInvoice; AStream: TStream;
      const ATarget: TLandrixEInvoiceTarget; AOptions: TLandrixEInvoiceOptions = [];
      ADiagnostics: TLandrixEInvoiceDiagnostics = nil); overload;
    class procedure SaveToStream(AUBL: TLandrixUBLInvoice; AStream: TStream;
      const ATarget: TLandrixEInvoiceTarget; AOptions: TLandrixEInvoiceOptions = [];
      ADiagnostics: TLandrixEInvoiceDiagnostics = nil); overload;
    class procedure SaveToStream(AUBL: TLandrixUBLCreditNote; AStream: TStream;
      const ATarget: TLandrixEInvoiceTarget; AOptions: TLandrixEInvoiceOptions = [];
      ADiagnostics: TLandrixEInvoiceDiagnostics = nil); overload;
    { As SaveToFile for a syntax model, as UTF-8 bytes. DE: Wie SaveToFile
      fuer ein Syntaxmodell, als UTF-8-Bytes. }
    class function SaveToUtf8(ACII: TLandrixCIIInvoice; const ATarget: TLandrixEInvoiceTarget;
      AOptions: TLandrixEInvoiceOptions = []; ADiagnostics: TLandrixEInvoiceDiagnostics = nil): TLandrixEInvoiceUtf8;
      overload;
    class function SaveToUtf8(AUBL: TLandrixUBLInvoice; const ATarget: TLandrixEInvoiceTarget;
      AOptions: TLandrixEInvoiceOptions = []; ADiagnostics: TLandrixEInvoiceDiagnostics = nil): TLandrixEInvoiceUtf8;
      overload;
    class function SaveToUtf8(AUBL: TLandrixUBLCreditNote; const ATarget: TLandrixEInvoiceTarget;
      AOptions: TLandrixEInvoiceOptions = []; ADiagnostics: TLandrixEInvoiceDiagnostics = nil): TLandrixEInvoiceUtf8;
      overload;
    { As SaveToUtf8 for a syntax model, as text (see SaveToText for the
      invoice model). DE: Wie SaveToUtf8 fuer ein Syntaxmodell, als Text
      (siehe SaveToText fuer das Rechnungsmodell). }
    class function SaveToText(ACII: TLandrixCIIInvoice; const ATarget: TLandrixEInvoiceTarget;
      AOptions: TLandrixEInvoiceOptions = []; ADiagnostics: TLandrixEInvoiceDiagnostics = nil): TLandrixEInvoiceString;
      overload;
    class function SaveToText(AUBL: TLandrixUBLInvoice; const ATarget: TLandrixEInvoiceTarget;
      AOptions: TLandrixEInvoiceOptions = []; ADiagnostics: TLandrixEInvoiceDiagnostics = nil): TLandrixEInvoiceString;
      overload;
    class function SaveToText(AUBL: TLandrixUBLCreditNote; const ATarget: TLandrixEInvoiceTarget;
      AOptions: TLandrixEInvoiceOptions = []; ADiagnostics: TLandrixEInvoiceDiagnostics = nil): TLandrixEInvoiceString;
      overload;

    { Maps AInvoice to the syntax model of ATarget for changes before
      writing; the content is not checked here, SaveTo* checks. The caller
      frees the result. Raises ELandrixEInvoiceTargetError as SaveTo* does,
      and ELandrixXmlError for a number too large to be written. SaveTo*
      writes an invoice with InvoiceTypeCode itc_CreditNote (BT-3 = 381) as
      UBL CreditNote (ToUBLCreditNote), every other one as Invoice
      (ToUBLInvoice); InvoiceTypeCodeOther is not looked at.
      DE: Bildet AInvoice auf das Syntaxmodell von ATarget ab, fuer
      Aenderungen vor dem Schreiben; der Inhalt wird hier nicht geprueft,
      SaveTo* prueft. Der Aufrufer gibt das Ergebnis frei. Loest wie SaveTo*
      ELandrixEInvoiceTargetError aus und ELandrixXmlError bei einer Zahl,
      die zum Schreiben zu gross ist. SaveTo* schreibt eine Rechnung mit
      InvoiceTypeCode itc_CreditNote (BT-3 = 381) als UBL-CreditNote
      (ToUBLCreditNote), jede andere als Invoice (ToUBLInvoice);
      InvoiceTypeCodeOther wird nicht betrachtet. }
    class function ToCII(AInvoice: TLandrixInvoice; const ATarget: TLandrixEInvoiceTarget;
      ADiagnostics: TLandrixEInvoiceDiagnostics = nil): TLandrixCIIInvoice;
    { As ToCII, for a UBL Invoice. DE: Wie ToCII, fuer eine UBL-Invoice. }
    class function ToUBLInvoice(AInvoice: TLandrixInvoice; const ATarget: TLandrixEInvoiceTarget;
      ADiagnostics: TLandrixEInvoiceDiagnostics = nil): TLandrixUBLInvoice;
    { As ToCII, for a UBL CreditNote. DE: Wie ToCII, fuer eine
      UBL-CreditNote. }
    class function ToUBLCreditNote(AInvoice: TLandrixInvoice; const ATarget: TLandrixEInvoiceTarget;
      ADiagnostics: TLandrixEInvoiceDiagnostics = nil): TLandrixUBLCreditNote;

    { Calculates BT-131 of every line: quantity x net price / base quantity
      (0 counts as 1), rounded to cents half away from zero, minus the line
      allowances, plus the line charges; a group (a line with sub lines)
      gets the sum of its DETAIL and GROUP sub lines. Overwrites the line
      amounts. Returns the number of errors (reasons in ADiagnostics); with
      errors AInvoice stays unchanged.
      DE: Berechnet BT-131 jeder Position: Menge x Nettopreis / Basismenge
      (0 gilt als 1), halb weg von null auf Cent gerundet, minus
      Positionsnachlaesse, plus Positionszuschlaege; eine Gruppe (Position
      mit Unterpositionen) erhaelt die Summe ihrer DETAIL- und
      GROUP-Unterpositionen. Ueberschreibt die Positionsbetraege. Liefert
      die Anzahl der Fehler (Gruende in ADiagnostics); bei Fehlern bleibt
      AInvoice unveraendert. }
    class function CalculateLineAmounts(AInvoice: TLandrixInvoice;
      ADiagnostics: TLandrixEInvoiceDiagnostics = nil): Integer;
    { Calculates the VAT breakdown (BG-23) and the document totals (BT-106
      to BT-110, BT-112, BT-115) from the line amounts as they are and the document
      allowances and charges: grouped by VAT category and rate, the tax of
      each group from its taxable amount, rounded once. Existing breakdowns
      keep their exemption reasons, missing ones are added, unused ones are
      removed (warning). BT-111 (tax currency), BT-113 (prepaid) and BT-114
      (rounding) stay as given; BT-115 includes third-party payments
      (BG-DEX-09). Overwrites what it calculates. Returns the number of
      errors (reasons in ADiagnostics); with errors AInvoice stays
      unchanged.
      DE: Berechnet die Steueraufschluesselung (BG-23) und die Belegsummen
      (BT-106 bis BT-110, BT-112, BT-115) aus den Positionsbetraegen, wie sie sind,
      und den Nachlaessen und Zuschlaegen der Dokumentebene: nach
      Umsatzsteuerkategorie und Satz gruppiert, die Steuer jeder Gruppe aus
      ihrer Bemessungsgrundlage, einmal gerundet. Vorhandene Eintraege
      behalten ihre Befreiungsgruende, fehlende kommen dazu, nicht benutzte
      werden entfernt (Warnung). BT-111 (Steuerwaehrung), BT-113
      (Vorauszahlung) und BT-114 (Rundung) bleiben wie gegeben; BT-115
      enthaelt Zahlungen Dritter (BG-DEX-09). Ueberschreibt, was sie
      berechnet. Liefert die Anzahl der Fehler (Gruende in ADiagnostics);
      bei Fehlern bleibt AInvoice unveraendert. }
    class function CalculateTotals(AInvoice: TLandrixInvoice;
      ADiagnostics: TLandrixEInvoiceDiagnostics = nil): Integer; overload;
    { CalculateTotals for the target the invoice will be written for: with
      Factur-X EXTENDED a breakdown per category, rate and exemption reason
      (text and code; BR-FXEXT-xx-08b), otherwise as above. Only the
      standard and the profile of ATarget count; it need not be in the
      specification directory.
      DE: CalculateTotals fuer das Ziel, fuer das die Rechnung geschrieben
      wird: bei Factur-X EXTENDED eine Aufschluesselung je Kategorie, Satz
      und Befreiungsgrund (Text und Code; BR-FXEXT-xx-08b), sonst wie oben.
      Nur Standard und Profil von ATarget zaehlen; das Ziel muss nicht im
      Spezifikationsverzeichnis stehen. }
    class function CalculateTotals(AInvoice: TLandrixInvoice; const ATarget: TLandrixEInvoiceTarget;
      ADiagnostics: TLandrixEInvoiceDiagnostics = nil): Integer; overload;

    { Runs the checks of SaveTo* without writing and returns the number of
      errors SaveTo* would refuse on. An unknown target raises
      ELandrixEInvoiceTargetError as with SaveTo*.
      DE: Fuehrt die Pruefungen von SaveTo* aus, ohne zu schreiben, und
      liefert die Anzahl der Fehler, bei denen SaveTo* verweigern wuerde.
      Eine unbekannte Zielangabe loest wie bei SaveTo*
      ELandrixEInvoiceTargetError aus. }
    class function Check(AInvoice: TLandrixInvoice; const ATarget: TLandrixEInvoiceTarget;
      AOptions: TLandrixEInvoiceOptions = []; ADiagnostics: TLandrixEInvoiceDiagnostics = nil): Integer; overload;
    class function Check(ACII: TLandrixCIIInvoice; const ATarget: TLandrixEInvoiceTarget;
      AOptions: TLandrixEInvoiceOptions = []; ADiagnostics: TLandrixEInvoiceDiagnostics = nil): Integer; overload;
    class function Check(AUBL: TLandrixUBLInvoice; const ATarget: TLandrixEInvoiceTarget;
      AOptions: TLandrixEInvoiceOptions = []; ADiagnostics: TLandrixEInvoiceDiagnostics = nil): Integer; overload;
    class function Check(AUBL: TLandrixUBLCreditNote; const ATarget: TLandrixEInvoiceTarget;
      AOptions: TLandrixEInvoiceOptions = []; ADiagnostics: TLandrixEInvoiceDiagnostics = nil): Integer; overload;

    { Reads an invoice (XML, or a PDF with an embedded invoice) and returns
      the document; the caller frees it. A stream is read from its current
      position to the end.
      DE: Liest eine Rechnung (XML oder ein PDF mit eingebetteter Rechnung)
      und liefert das Dokument; der Aufrufer gibt es frei. Ein Stream wird
      ab seiner aktuellen Position bis zum Ende gelesen. }
    class function LoadFromFile(const AFileName: TLandrixEInvoiceString;
      AOptions: TLandrixEInvoiceOptions = []): TLandrixEInvoiceDocument;
    { As LoadFromFile, from AStream (current position to the end).
      DE: Wie LoadFromFile, aus AStream (aktuelle Position bis zum Ende). }
    class function LoadFromStream(AStream: TStream;
      AOptions: TLandrixEInvoiceOptions = []): TLandrixEInvoiceDocument;
    { XML as UTF-8 bytes, never a PDF; the encoding declaration is not
      consulted (LoadFromStream follows it).
      DE: XML als UTF-8-Bytes, nie ein PDF; die Kodierungsangabe der
      Deklaration wird nicht beachtet (LoadFromStream folgt ihr). }
    class function LoadFromUtf8(const AXml: TLandrixEInvoiceUtf8;
      AOptions: TLandrixEInvoiceOptions = []): TLandrixEInvoiceDocument;
    { XML as decoded text, never a PDF; the encoding declaration is not
      consulted (LoadFromStream follows it). An unpaired surrogate raises
      ELandrixEInvoiceFormatError. On Delphi 6-2007 an AnsiString holding
      UTF-8 bytes belongs in LoadFromUtf8: passed here, it is converted
      through the system code page and characters are garbled without a
      message.
      DE: XML als dekodierter Text, nie ein PDF; die Kodierungsangabe der
      Deklaration wird nicht beachtet (LoadFromStream folgt ihr). Ein ungepaartes
      Surrogat loest ELandrixEInvoiceFormatError aus. Unter Delphi 6-2007
      gehoert ein AnsiString mit UTF-8-Bytes in LoadFromUtf8: hier
      uebergeben, wird er ueber die System-Codepage umgewandelt, und
      Zeichen werden ohne Meldung verfaelscht. }
    class function LoadFromText(const AXml: TLandrixEInvoiceString;
      AOptions: TLandrixEInvoiceOptions = []): TLandrixEInvoiceDocument;
  end;

implementation

uses
  SysUtils,
  LandrixXmlReader,
  LandrixXmlWriter,
  LandrixEInvoiceEnvelope,
  LandrixEInvoiceLexical,
  LandrixEInvoiceFiles,
  LandrixEInvoiceCalc,
  LandrixEInvoiceCheck,
  LandrixEInvoiceSubLines,
  LandrixEInvoiceCIIProfiles,
  LandrixEInvoiceCIICodeRules,
  LandrixEInvoiceCIICardinalityRules,
  LandrixEInvoiceCIIReader,
  LandrixEInvoiceCIIWriter,
  LandrixEInvoiceUBLReader,
  LandrixEInvoiceUBLWriter,
  LandrixEInvoiceMapCII,
  LandrixEInvoiceMapUBL;

type
  TModelKind = (mk_Invoice, mk_CII, mk_UBLInvoice, mk_UBLCreditNote);

{ --- exceptions ----------------------------------------------------------- }

constructor ELandrixEInvoiceFormatError.CreateAt(const AMessage: string; ALine, AColumn: Integer;
  AOffset: Int64);
begin
  inherited Create(AMessage);
  FLine := ALine;
  FColumn := AColumn;
  FOffset := AOffset;
end;

constructor ELandrixEInvoiceWriteError.CreateWithDiagnostics(const AMessage: string;
  ADiagnostics: TLandrixEInvoiceDiagnostics);
begin
  inherited Create(AMessage);
  FDiagnostics := ADiagnostics;
end;

destructor ELandrixEInvoiceWriteError.Destroy;
begin
  FDiagnostics.Free;
  inherited;
end;

{ --- TLandrixEInvoiceDocument --------------------------------------------- }

constructor TLandrixEInvoiceDocument.Create;
begin
  inherited Create;
  FInvoice := TLandrixInvoice.Create;
  FDiagnostics := TLandrixEInvoiceDiagnostics.Create;
end;

destructor TLandrixEInvoiceDocument.Destroy;
begin
  FreeSyntaxModel;
  FInvoice.Free;
  FDiagnostics.Free;
  inherited;
end;

function TLandrixEInvoiceDocument.DetachInvoice: TLandrixInvoice;
begin
  Result := FInvoice;
  FInvoice := nil;
end;

procedure TLandrixEInvoiceDocument.FreeSyntaxModel;
begin
  FreeAndNil(FCII);
  FreeAndNil(FUBLInvoice);
  FreeAndNil(FUBLCreditNote);
end;

{ --- helpers -------------------------------------------------------------- }

{ The entry of ATarget; raises ELandrixEInvoiceTargetError if there is none,
  it cannot be written or its syntax does not fit AKind.
  DE: Der Eintrag zu ATarget; loest ELandrixEInvoiceTargetError aus, wenn es
  keinen gibt, er nicht geschrieben werden kann oder seine Syntax nicht zu
  AKind passt. }
function WritableSpec(const ATarget: TLandrixEInvoiceTarget; AKind: TModelKind): TLandrixEInvoiceSpec;
begin
  if not LandrixEInvoiceFindSpec(ATarget, Result) then
    raise ELandrixEInvoiceTargetError.Create('No specification for the target ' +
      string(LandrixEInvoiceTargetToStr(ATarget)));
  if not Result.CanWrite then
    raise ELandrixEInvoiceTargetError.Create('The target ' + string(LandrixEInvoiceTargetToStr(ATarget)) +
      ' cannot be written');
  if ((AKind = mk_CII) and (Result.Target.Syntax <> esy_CII)) or
     ((AKind in [mk_UBLInvoice, mk_UBLCreditNote]) and (Result.Target.Syntax <> esy_UBL)) then
    raise ELandrixEInvoiceTargetError.Create('The syntax model does not match the target ' +
      string(LandrixEInvoiceTargetToStr(ATarget)));
end;

{ Strict mode: left-out or discouraged content from AStart on becomes an
  error. Returns the number of errors from AStart on.
  DE: Strenger Modus: weggelassener oder abgeratener Inhalt ab AStart wird
  ein Fehler. Liefert die Anzahl der Fehler ab AStart. }
function Finish(ADiagnostics: TLandrixEInvoiceDiagnostics; AStart: TLandrixEInvoiceListIndex;
  AOptions: TLandrixEInvoiceOptions): Integer;
var
  I: TLandrixEInvoiceListIndex;
begin
  Result := 0;
  for I := AStart to ADiagnostics.Count - 1 do
  begin
    if (eio_Strict in AOptions) and (ADiagnostics[I].Kind = edk_NotAllowed) then
      ADiagnostics[I].Severity := eds_Error;
    if ADiagnostics[I].Severity = eds_Error then
      Inc(Result);
  end;
end;

{ A copy of the entries of ASource from AStart on.
  DE: Eine Kopie der Eintraege von ASource ab AStart. }
function CopyDiagnostics(ASource: TLandrixEInvoiceDiagnostics;
  AStart: TLandrixEInvoiceListIndex): TLandrixEInvoiceDiagnostics;
var
  I: TLandrixEInvoiceListIndex;
begin
  Result := TLandrixEInvoiceDiagnostics.Create;
  for I := AStart to ASource.Count - 1 do
    Result.AddCopy(ASource[I]);
end;

{ True if S has an ASCII capital letter. }
function HasUpperAscii(const S: TLandrixEInvoiceString): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 1 to Length(S) do
    if (S[I] >= 'A') and (S[I] <= 'Z') then
      Exit;
  Result := False;
end;

{ BT-24 of a syntax model must be there (BR-01), belong to the entry it is
  written for and be written in small letters like every identifier the
  validators match (reading tolerates capitals and blanks around it, the
  validators compare exactly; Peppol trims, so blanks are a warning).
  AReportBlank is False where the writer reports a blank value itself.
  DE: BT-24 eines Syntaxmodells muss vorhanden sein (BR-01), zu dem Eintrag
  gehoeren, fuer den es geschrieben wird, und kleingeschrieben sein wie jede
  Kennung, die die Validatoren vergleichen (das Lesen duldet Grossbuchstaben
  und Leerraum darum, die Validatoren vergleichen genau; Peppol kuerzt
  Leerraum, daher dort nur eine Warnung). AReportBlank ist False, wo der
  Writer einen leeren Wert selbst meldet. }
procedure CheckCustomization(const ARootName, ACustomizationID, APath: TLandrixEInvoiceString;
  const ASpec: TLandrixEInvoiceSpec; AReportBlank: Boolean; ADiagnostics: TLandrixEInvoiceDiagnostics);
var
  Found: TLandrixEInvoiceSpec;
  Extension: Boolean;
begin
  if LandrixEInvoiceIsBlank(ACustomizationID) then
  begin
    if AReportBlank then
      ADiagnostics.AddDiagnostic(edk_MissingElement, APath, 0, 0, 0,
        'The specification identifier (BT-24) is missing (BR-01)').Severity := eds_Error;
    Exit;
  end;
  if not LandrixEInvoiceDetectSpec(ARootName, ACustomizationID, Found, Extension) then
    ADiagnostics.AddDiagnostic(edk_InvalidValue, APath, 0, 0, 0, 'Unknown specification identifier (BT-24) ''' +
      ACustomizationID + ''' for ' + LandrixEInvoiceTargetToStr(ASpec.Target)).Severity := eds_Error
  else if not LandrixEInvoiceSameTarget(Found.Target, ASpec.Target) then
    ADiagnostics.AddDiagnostic(edk_InvalidValue, APath, 0, 0, 0, 'BT-24 ''' + ACustomizationID +
      ''' belongs to ' + LandrixEInvoiceTargetToStr(Found.Target) + ', not to ' +
      LandrixEInvoiceTargetToStr(ASpec.Target)).Severity := eds_Error
  else if HasUpperAscii(ACustomizationID) then
    ADiagnostics.AddDiagnostic(edk_InvalidValue, APath, 0, 0, 0, 'BT-24 ''' + ACustomizationID +
      ''' must be written in small letters').Severity := eds_Error
  else if LandrixEInvoiceTrimXml(ACustomizationID) <> ACustomizationID then
    ADiagnostics.AddDiagnostic(edk_InvalidValue, APath, 0, 0, 0, 'BT-24 ''' + ACustomizationID +
      ''' has blanks around it').Severity := eds_Warning;
end;

const
  CIIRoot = '/rsm:CrossIndustryInvoice';
  CIICustomizationPath = CIIRoot +
    '/rsm:ExchangedDocumentContext/ram:GuidelineSpecifiedDocumentContextParameter/ram:ID';

{ Runs the checks for ASpec and serialises the model into memory (Check
  discards the bytes). A syntax model keeps its content; reading BT-24 may
  create its empty context objects.
  DE: Fuehrt die Pruefungen fuer ASpec aus und serialisiert das Modell in den
  Speicher (Check verwirft die Bytes). Ein Syntaxmodell behaelt seinen
  Inhalt; das Lesen von BT-24 kann seine leeren Kontextobjekte anlegen. }
function Build(AKind: TModelKind; AModel: TObject; const ASpec: TLandrixEInvoiceSpec;
  AOptions: TLandrixEInvoiceOptions; ADiagnostics: TLandrixEInvoiceDiagnostics): TLandrixEInvoiceUtf8;
var
  W: TLandrixXmlWriter;
  Invoice: TLandrixInvoice;
  CII: TLandrixCIIInvoice;
  UBLInvoice: TLandrixUBLInvoice;
  UBLCreditNote: TLandrixUBLCreditNote;
  Owned: TObject;
  Flat: TLandrixInvoice;
  Start: TLandrixEInvoiceListIndex;
begin
  Owned := nil;
  Flat := nil;
  W := TLandrixXmlWriter.Create;
  try
    W.Indent := True;
    case AKind of
      mk_Invoice:
        begin
          Invoice := TLandrixInvoice(AModel);
          { the flat copy for the mapping (sub lines the target does not
            write nested); reported once, here. The rule check makes its
            own from the caller's invoice. }
          Flat := LandrixEInvoiceFlattenSubLines(Invoice, ASpec, ADiagnostics);
          if Flat <> nil then
            Invoice := Flat;
          { the check gets the caller's invoice: it judges the flat copy
            itself, and model paths in its findings fit the caller's lines
            DE: die Pruefung erhaelt die Rechnung des Aufrufers: sie
            beurteilt die flache Kopie selbst, und Modellpfade in ihren
            Befunden passen zu den Positionen des Aufrufers }
          if not (eio_NoRuleCheck in AOptions) then
            LandrixEInvoiceCheckInvoice(TLandrixInvoice(AModel), ASpec, ADiagnostics);
          if ASpec.Target.Syntax = esy_CII then
          begin
            CII := LandrixEInvoiceInvoiceToCII(Invoice, ASpec, ADiagnostics);
            Owned := CII;
            { the Factur-X code asserts judge the mapped CII model }
            if not (eio_NoRuleCheck in AOptions) then
              LandrixEInvoiceCheckCIICodes(CII, ASpec.Target.Profile, ADiagnostics);
            Start := ADiagnostics.Count;
            LandrixEInvoiceWriteCII(CII, W, ADiagnostics, ASpec.Target.Profile);
            { the cardinality asserts (Factur-X, EN 16931 CII) after the
              writer: a missing element it reported gets the assert
              identifier
              DE: die Kardinalitaets-Asserts (Factur-X, EN 16931 CII) nach
              dem Writer: ein fehlendes Element, das er gemeldet hat,
              erhaelt die Kennung des Asserts }
            if not (eio_NoRuleCheck in AOptions) then
              LandrixEInvoiceCheckCIICardinality(CII, ASpec, ADiagnostics, Start);
          end
          else if LandrixEInvoiceUBLRootFor(Invoice, ASpec) = eur_CreditNote then
          begin
            UBLCreditNote := LandrixEInvoiceInvoiceToUBLCreditNote(Invoice, ASpec, ADiagnostics);
            Owned := UBLCreditNote;
            LandrixEInvoiceWriteUBLCreditNote(UBLCreditNote, W, ADiagnostics);
          end
          else
          begin
            UBLInvoice := LandrixEInvoiceInvoiceToUBLInvoice(Invoice, ASpec, ADiagnostics);
            Owned := UBLInvoice;
            LandrixEInvoiceWriteUBLInvoice(UBLInvoice, W, ADiagnostics);
          end;
        end;
      mk_CII:
        begin
          CII := TLandrixCIIInvoice(AModel);
          CheckCustomization('CrossIndustryInvoice',
            CII.ExchangedDocumentContext.GuidelineSpecifiedDocumentContextParameter.ID.Value,
            CIICustomizationPath, ASpec,
            CII.ExchangedDocumentContext.GuidelineSpecifiedDocumentContextParameter.ID.SchemeID <> '',
            ADiagnostics);
          LandrixEInvoiceCheckCIIProfile(CII, ASpec.Target.Profile, ADiagnostics);
          if not (eio_NoRuleCheck in AOptions) then
          begin
            LandrixEInvoiceCheckCIICodes(CII, ASpec.Target.Profile, ADiagnostics);
            LandrixEInvoiceCheckCIIPrices(CII, ASpec, ADiagnostics);
          end;
          Start := ADiagnostics.Count;
          LandrixEInvoiceWriteCII(CII, W, ADiagnostics, ASpec.Target.Profile);
          if not (eio_NoRuleCheck in AOptions) then
            LandrixEInvoiceCheckCIICardinality(CII, ASpec, ADiagnostics, Start);
        end;
      mk_UBLInvoice:
        begin
          UBLInvoice := TLandrixUBLInvoice(AModel);
          CheckCustomization('Invoice', UBLInvoice.CustomizationID.Value, '/Invoice/cbc:CustomizationID', ASpec,
            True, ADiagnostics);
          LandrixEInvoiceWriteUBLInvoice(UBLInvoice, W, ADiagnostics);
        end;
      mk_UBLCreditNote:
        begin
          UBLCreditNote := TLandrixUBLCreditNote(AModel);
          CheckCustomization('CreditNote', UBLCreditNote.CustomizationID.Value, '/CreditNote/cbc:CustomizationID',
            ASpec, True, ADiagnostics);
          LandrixEInvoiceWriteUBLCreditNote(UBLCreditNote, W, ADiagnostics);
        end;
    end;
    W.EndDocument;
    Result := W.AsUtf8;
  finally
    W.Free;
    Owned.Free;
    Flat.Free;
  end;
end;

{ Build; a value the writers cannot format (ELandrixXmlError, e.g. a number
  of 1e23 or more written without the rule check, which reports it) is an
  error finding instead of an exception: False, no bytes.
  DE: Build; ein Wert, den die Writer nicht formatieren koennen
  (ELandrixXmlError, z. B. eine Zahl ab 1e23 ohne Regelpruefung, die sie
  meldet), ist ein Fehlerbefund statt einer Ausnahme: False, keine Bytes. }
function TryBuild(AKind: TModelKind; AModel: TObject; const ASpec: TLandrixEInvoiceSpec;
  AOptions: TLandrixEInvoiceOptions; ADiagnostics: TLandrixEInvoiceDiagnostics; out ABytes: TLandrixEInvoiceUtf8): Boolean;
begin
  ABytes := '';
  try
    ABytes := Build(AKind, AModel, ASpec, AOptions, ADiagnostics);
    Result := True;
  except
    on E: ELandrixXmlError do
    begin
      ADiagnostics.AddDiagnostic(edk_ConversionFailed, '', 0, 0, 0, 'A value cannot be written: ' +
        TLandrixEInvoiceString(E.Message)).Severity := eds_Error;
      Result := False;
    end;
  end;
end;

{ The whole write path up to the bytes: resolve, check, build, refuse.
  DE: Der ganze Schreibweg bis zu den Bytes: aufloesen, pruefen, bauen,
  verweigern. }
function Produce(AKind: TModelKind; AModel: TObject; const ATarget: TLandrixEInvoiceTarget;
  AOptions: TLandrixEInvoiceOptions; ADiagnostics: TLandrixEInvoiceDiagnostics): TLandrixEInvoiceUtf8;
var
  Spec: TLandrixEInvoiceSpec;
  D, Own: TLandrixEInvoiceDiagnostics;
  Start: TLandrixEInvoiceListIndex;
  Errors: Integer;
  Built: Boolean;
begin
  if AModel = nil then
    raise ELandrixEInvoiceError.Create('TLandrixEInvoice: nothing to write (nil)');
  Spec := WritableSpec(ATarget, AKind);
  Own := nil;
  D := ADiagnostics;
  try
    if D = nil then
    begin
      Own := TLandrixEInvoiceDiagnostics.Create;
      D := Own;
    end;
    Start := D.Count;
    Built := TryBuild(AKind, AModel, Spec, AOptions, D, Result);
    Errors := Finish(D, Start, AOptions);
    if (Errors > 0) and (not Built or not (eio_WriteDespiteErrors in AOptions)) then
      raise ELandrixEInvoiceWriteError.CreateWithDiagnostics(IntToStr(Errors) + ' error(s), nothing written for ' +
        string(LandrixEInvoiceTargetToStr(ATarget)), CopyDiagnostics(D, Start));
  finally
    Own.Free;
  end;
end;

function RunCheck(AKind: TModelKind; AModel: TObject; const ATarget: TLandrixEInvoiceTarget;
  ADiagnostics: TLandrixEInvoiceDiagnostics; AOptions: TLandrixEInvoiceOptions): Integer;
var
  Spec: TLandrixEInvoiceSpec;
  D, Own: TLandrixEInvoiceDiagnostics;
  Start: TLandrixEInvoiceListIndex;
  Bytes: TLandrixEInvoiceUtf8;
begin
  if AModel = nil then
    raise ELandrixEInvoiceError.Create('TLandrixEInvoice: nothing to check (nil)');
  Spec := WritableSpec(ATarget, AKind);
  Own := nil;
  D := ADiagnostics;
  try
    if D = nil then
    begin
      Own := TLandrixEInvoiceDiagnostics.Create;
      D := Own;
    end;
    Start := D.Count;
    TryBuild(AKind, AModel, Spec, AOptions, D, Bytes);
    Result := Finish(D, Start, AOptions);
  finally
    Own.Free;
  end;
end;

procedure WriteBytes(AStream: TStream; const ABytes: TLandrixEInvoiceUtf8);
begin
  if AStream = nil then
    raise ELandrixEInvoiceError.Create('TLandrixEInvoice: no stream to write to (nil)');
  if ABytes <> '' then
    AStream.WriteBuffer(PAnsiChar(ABytes)^, Length(ABytes));
end;

procedure WriteFile(const AFileName: TLandrixEInvoiceString; const ABytes: TLandrixEInvoiceUtf8);
var
  S: TStream;
begin
  S := LandrixEInvoiceOpenFile(AFileName, efm_Create);
  try
    WriteBytes(S, ABytes);
  finally
    S.Free;
  end;
end;

{ --- reading -------------------------------------------------------------- }

function FormatErrorOf(E: ELandrixXmlError): ELandrixEInvoiceFormatError;
begin
  Result := ELandrixEInvoiceFormatError.CreateAt('Not well-formed XML: ' + E.Message, E.Line, E.Column, E.Offset);
end;

{ Reads the XML in AReader into ADocument. Only reading is translated into
  ELandrixEInvoiceFormatError; the mapping raises unchanged.
  DE: Liest das XML in AReader in ADocument. Nur das Lesen wird in
  ELandrixEInvoiceFormatError uebersetzt; die Abbildung loest unveraendert
  aus. }
procedure ReadXml(AReader: TLandrixXmlReader; ADocument: TLandrixEInvoiceDocument;
  AOptions: TLandrixEInvoiceOptions);
var
  Root, Path, Envelope: TLandrixEInvoiceString;
  D: TLandrixEInvoiceDiagnostics;
  I: TLandrixEInvoiceListIndex;
begin
  D := ADocument.FDiagnostics;
  Envelope := '';
  try
    while AReader.TokenType <> xttStartElement do
      if not AReader.Read then
        raise ELandrixEInvoiceFormatError.CreateAt('No root element', 0, 0, -1);
    if LandrixEInvoiceIsEnvelope(AReader) then
    begin
      Envelope := AReader.ElementPathW;
      if not LandrixEInvoiceEnterEnvelope(AReader) then
        raise ELandrixEInvoiceFormatError.CreateAt('The envelope (StandardBusinessDocument) holds no document',
          0, 0, -1);
    end;
    Root := LandrixEInvoiceUtf8ToString(AReader.LocalNameUtf8);
    if Root = 'Invoice' then
      ADocument.FUBLInvoice := LandrixEInvoiceReadUBLInvoice(AReader, D)
    else if Root = 'CreditNote' then
      ADocument.FUBLCreditNote := LandrixEInvoiceReadUBLCreditNote(AReader, D)
    else if Root = 'CrossIndustryInvoice' then
      ADocument.FCII := LandrixEInvoiceReadCII(AReader, D)
    else if Root = 'CrossIndustryDocument' then
      raise ELandrixEInvoiceFormatError.CreateAt('ZUGFeRD 1 (CrossIndustryDocument) is not supported', 0, 0, -1)
    else
      raise ELandrixEInvoiceFormatError.CreateAt('Unsupported invoice format (root element ' + AReader.ElementPath +
        ')', 0, 0, -1);
  except
    on E: ELandrixXmlError do
      raise FormatErrorOf(E);
    on E: ELandrixEInvoiceFormatError do
      raise;
    { the readers raise ELandrixEInvoiceError for a root in another
      namespace }
    on E: ELandrixEInvoiceError do
      raise ELandrixEInvoiceFormatError.CreateAt(E.Message, 0, 0, -1);
  end;
  { paths start at the invoice, with or without an envelope; line and column
    are those of the file
    DE: Pfade beginnen bei der Rechnung, mit und ohne Umschlag; Zeile und
    Spalte sind die der Datei }
  if Envelope <> '' then
    for I := 0 to D.Count - 1 do
      if Copy(D[I].Path, 1, Length(Envelope) + 1) = Envelope + '/' then
        D[I].Path := Copy(D[I].Path, Length(Envelope) + 1, MaxInt);
  if ADocument.FUBLInvoice <> nil then
  begin
    ADocument.FInfo.Syntax := esy_UBL;
    ADocument.FInfo.CustomizationID := ADocument.FUBLInvoice.CustomizationID.Value;
    ADocument.FInfo.ProfileID := ADocument.FUBLInvoice.ProfileID.Value;
    Path := '/Invoice/cbc:CustomizationID';
    LandrixEInvoiceUBLInvoiceToInvoice(ADocument.FUBLInvoice, ADocument.FInvoice, D);
  end
  else if ADocument.FUBLCreditNote <> nil then
  begin
    ADocument.FInfo.Syntax := esy_UBL;
    ADocument.FInfo.CustomizationID := ADocument.FUBLCreditNote.CustomizationID.Value;
    ADocument.FInfo.ProfileID := ADocument.FUBLCreditNote.ProfileID.Value;
    Path := '/CreditNote/cbc:CustomizationID';
    LandrixEInvoiceUBLCreditNoteToInvoice(ADocument.FUBLCreditNote, ADocument.FInvoice, D);
  end
  else
  begin
    ADocument.FInfo.Syntax := esy_CII;
    ADocument.FInfo.CustomizationID :=
      ADocument.FCII.ExchangedDocumentContext.GuidelineSpecifiedDocumentContextParameter.ID.Value;
    ADocument.FInfo.ProfileID :=
      ADocument.FCII.ExchangedDocumentContext.BusinessProcessSpecifiedDocumentContextParameter.ID.Value;
    Path := CIICustomizationPath;
    LandrixEInvoiceCIIToInvoice(ADocument.FCII, ADocument.FInvoice, D);
  end;
  ADocument.FInfo.RootName := Root;
  ADocument.FInfo.SpecFound := LandrixEInvoiceDetectSpec(Root, ADocument.FInfo.CustomizationID,
    ADocument.FInfo.Spec, ADocument.FInfo.UsesExtension);
  if not ADocument.FInfo.SpecFound then
    D.AddDiagnostic(edk_UnknownCode, Path, 0, 0, 0, 'Unknown specification identifier (BT-24) ''' +
      ADocument.FInfo.CustomizationID + '''; read without a specification, no rule check').Severity := eds_Warning
  else if eio_CheckOnRead in AOptions then
  begin
    LandrixEInvoiceCheckInvoice(ADocument.FInvoice, ADocument.FInfo.Spec, D);
    { the Factur-X code asserts, the base quantities of the prices
      (BR-FX-01, BR-FX-02) and the cardinality asserts (Factur-X, EN 16931
      CII), as writing runs them (without a writer run, a missing element is
      a rule violation)
      DE: die Factur-X-Code-Asserts, die Basismengen der Preise (BR-FX-01,
      BR-FX-02) und die Kardinalitaets-Asserts (Factur-X, EN 16931 CII),
      wie beim Schreiben (ohne Writer-Lauf ist ein fehlendes Element ein
      Regelverstoss) }
    if ADocument.FCII <> nil then
    begin
      LandrixEInvoiceCheckCIICodes(ADocument.FCII, ADocument.FInfo.Spec.Target.Profile, D);
      LandrixEInvoiceCheckCIIPrices(ADocument.FCII, ADocument.FInfo.Spec, D);
      LandrixEInvoiceCheckCIICardinality(ADocument.FCII, ADocument.FInfo.Spec, D, D.Count);
    end;
  end;
  if eio_InvoiceOnly in AOptions then
    ADocument.FreeSyntaxModel;
end;

procedure LoadXmlStream(AStream: TStream; ADocument: TLandrixEInvoiceDocument;
  AOptions: TLandrixEInvoiceOptions);
var
  R: TLandrixXmlReader;
begin
  R := TLandrixXmlReader.Create;
  try
    try
      R.LoadFromStream(AStream);
    except
      on E: ELandrixXmlError do
        raise FormatErrorOf(E);
    end;
    ReadXml(R, ADocument, AOptions);
  finally
    R.Free;
  end;
end;

{ --- TLandrixEInvoice ----------------------------------------------------- }

class procedure TLandrixEInvoice.SaveToFile(AInvoice: TLandrixInvoice; const AFileName: TLandrixEInvoiceString;
  const ATarget: TLandrixEInvoiceTarget; AOptions: TLandrixEInvoiceOptions;
  ADiagnostics: TLandrixEInvoiceDiagnostics);
begin
  WriteFile(AFileName, Produce(mk_Invoice, AInvoice, ATarget, AOptions, ADiagnostics));
end;

class procedure TLandrixEInvoice.SaveToStream(AInvoice: TLandrixInvoice; AStream: TStream;
  const ATarget: TLandrixEInvoiceTarget; AOptions: TLandrixEInvoiceOptions;
  ADiagnostics: TLandrixEInvoiceDiagnostics);
begin
  WriteBytes(AStream, Produce(mk_Invoice, AInvoice, ATarget, AOptions, ADiagnostics));
end;

class function TLandrixEInvoice.SaveToUtf8(AInvoice: TLandrixInvoice; const ATarget: TLandrixEInvoiceTarget;
  AOptions: TLandrixEInvoiceOptions; ADiagnostics: TLandrixEInvoiceDiagnostics): TLandrixEInvoiceUtf8;
begin
  Result := Produce(mk_Invoice, AInvoice, ATarget, AOptions, ADiagnostics);
end;

class function TLandrixEInvoice.SaveToText(AInvoice: TLandrixInvoice; const ATarget: TLandrixEInvoiceTarget;
  AOptions: TLandrixEInvoiceOptions; ADiagnostics: TLandrixEInvoiceDiagnostics): TLandrixEInvoiceString;
begin
  Result := LandrixEInvoiceUtf8ToString(Produce(mk_Invoice, AInvoice, ATarget, AOptions, ADiagnostics));
end;

class procedure TLandrixEInvoice.SaveToFile(ACII: TLandrixCIIInvoice; const AFileName: TLandrixEInvoiceString;
  const ATarget: TLandrixEInvoiceTarget; AOptions: TLandrixEInvoiceOptions;
  ADiagnostics: TLandrixEInvoiceDiagnostics);
begin
  WriteFile(AFileName, Produce(mk_CII, ACII, ATarget, AOptions, ADiagnostics));
end;

class procedure TLandrixEInvoice.SaveToFile(AUBL: TLandrixUBLInvoice; const AFileName: TLandrixEInvoiceString;
  const ATarget: TLandrixEInvoiceTarget; AOptions: TLandrixEInvoiceOptions;
  ADiagnostics: TLandrixEInvoiceDiagnostics);
begin
  WriteFile(AFileName, Produce(mk_UBLInvoice, AUBL, ATarget, AOptions, ADiagnostics));
end;

class procedure TLandrixEInvoice.SaveToFile(AUBL: TLandrixUBLCreditNote; const AFileName: TLandrixEInvoiceString;
  const ATarget: TLandrixEInvoiceTarget; AOptions: TLandrixEInvoiceOptions;
  ADiagnostics: TLandrixEInvoiceDiagnostics);
begin
  WriteFile(AFileName, Produce(mk_UBLCreditNote, AUBL, ATarget, AOptions, ADiagnostics));
end;

class procedure TLandrixEInvoice.SaveToStream(ACII: TLandrixCIIInvoice; AStream: TStream;
  const ATarget: TLandrixEInvoiceTarget; AOptions: TLandrixEInvoiceOptions;
  ADiagnostics: TLandrixEInvoiceDiagnostics);
begin
  WriteBytes(AStream, Produce(mk_CII, ACII, ATarget, AOptions, ADiagnostics));
end;

class procedure TLandrixEInvoice.SaveToStream(AUBL: TLandrixUBLInvoice; AStream: TStream;
  const ATarget: TLandrixEInvoiceTarget; AOptions: TLandrixEInvoiceOptions;
  ADiagnostics: TLandrixEInvoiceDiagnostics);
begin
  WriteBytes(AStream, Produce(mk_UBLInvoice, AUBL, ATarget, AOptions, ADiagnostics));
end;

class procedure TLandrixEInvoice.SaveToStream(AUBL: TLandrixUBLCreditNote; AStream: TStream;
  const ATarget: TLandrixEInvoiceTarget; AOptions: TLandrixEInvoiceOptions;
  ADiagnostics: TLandrixEInvoiceDiagnostics);
begin
  WriteBytes(AStream, Produce(mk_UBLCreditNote, AUBL, ATarget, AOptions, ADiagnostics));
end;

class function TLandrixEInvoice.SaveToUtf8(ACII: TLandrixCIIInvoice; const ATarget: TLandrixEInvoiceTarget;
  AOptions: TLandrixEInvoiceOptions; ADiagnostics: TLandrixEInvoiceDiagnostics): TLandrixEInvoiceUtf8;
begin
  Result := Produce(mk_CII, ACII, ATarget, AOptions, ADiagnostics);
end;

class function TLandrixEInvoice.SaveToUtf8(AUBL: TLandrixUBLInvoice; const ATarget: TLandrixEInvoiceTarget;
  AOptions: TLandrixEInvoiceOptions; ADiagnostics: TLandrixEInvoiceDiagnostics): TLandrixEInvoiceUtf8;
begin
  Result := Produce(mk_UBLInvoice, AUBL, ATarget, AOptions, ADiagnostics);
end;

class function TLandrixEInvoice.SaveToUtf8(AUBL: TLandrixUBLCreditNote; const ATarget: TLandrixEInvoiceTarget;
  AOptions: TLandrixEInvoiceOptions; ADiagnostics: TLandrixEInvoiceDiagnostics): TLandrixEInvoiceUtf8;
begin
  Result := Produce(mk_UBLCreditNote, AUBL, ATarget, AOptions, ADiagnostics);
end;

class function TLandrixEInvoice.SaveToText(ACII: TLandrixCIIInvoice; const ATarget: TLandrixEInvoiceTarget;
  AOptions: TLandrixEInvoiceOptions; ADiagnostics: TLandrixEInvoiceDiagnostics): TLandrixEInvoiceString;
begin
  Result := LandrixEInvoiceUtf8ToString(Produce(mk_CII, ACII, ATarget, AOptions, ADiagnostics));
end;

class function TLandrixEInvoice.SaveToText(AUBL: TLandrixUBLInvoice; const ATarget: TLandrixEInvoiceTarget;
  AOptions: TLandrixEInvoiceOptions; ADiagnostics: TLandrixEInvoiceDiagnostics): TLandrixEInvoiceString;
begin
  Result := LandrixEInvoiceUtf8ToString(Produce(mk_UBLInvoice, AUBL, ATarget, AOptions, ADiagnostics));
end;

class function TLandrixEInvoice.SaveToText(AUBL: TLandrixUBLCreditNote; const ATarget: TLandrixEInvoiceTarget;
  AOptions: TLandrixEInvoiceOptions; ADiagnostics: TLandrixEInvoiceDiagnostics): TLandrixEInvoiceString;
begin
  Result := LandrixEInvoiceUtf8ToString(Produce(mk_UBLCreditNote, AUBL, ATarget, AOptions, ADiagnostics));
end;

class function TLandrixEInvoice.ToCII(AInvoice: TLandrixInvoice; const ATarget: TLandrixEInvoiceTarget;
  ADiagnostics: TLandrixEInvoiceDiagnostics): TLandrixCIIInvoice;
begin
  if AInvoice = nil then
    raise ELandrixEInvoiceError.Create('TLandrixEInvoice: nothing to map (nil)');
  Result := LandrixEInvoiceInvoiceToCII(AInvoice, WritableSpec(ATarget, mk_CII), ADiagnostics);
end;

class function TLandrixEInvoice.ToUBLInvoice(AInvoice: TLandrixInvoice; const ATarget: TLandrixEInvoiceTarget;
  ADiagnostics: TLandrixEInvoiceDiagnostics): TLandrixUBLInvoice;
begin
  if AInvoice = nil then
    raise ELandrixEInvoiceError.Create('TLandrixEInvoice: nothing to map (nil)');
  Result := LandrixEInvoiceInvoiceToUBLInvoice(AInvoice, WritableSpec(ATarget, mk_UBLInvoice), ADiagnostics);
end;

class function TLandrixEInvoice.ToUBLCreditNote(AInvoice: TLandrixInvoice; const ATarget: TLandrixEInvoiceTarget;
  ADiagnostics: TLandrixEInvoiceDiagnostics): TLandrixUBLCreditNote;
begin
  if AInvoice = nil then
    raise ELandrixEInvoiceError.Create('TLandrixEInvoice: nothing to map (nil)');
  Result := LandrixEInvoiceInvoiceToUBLCreditNote(AInvoice, WritableSpec(ATarget, mk_UBLCreditNote), ADiagnostics);
end;

class function TLandrixEInvoice.CalculateLineAmounts(AInvoice: TLandrixInvoice;
  ADiagnostics: TLandrixEInvoiceDiagnostics): Integer;
begin
  if AInvoice = nil then
    raise ELandrixEInvoiceError.Create('TLandrixEInvoice: nothing to calculate (nil)');
  Result := LandrixEInvoiceCalculateLineAmounts(AInvoice, ADiagnostics);
end;

class function TLandrixEInvoice.CalculateTotals(AInvoice: TLandrixInvoice;
  ADiagnostics: TLandrixEInvoiceDiagnostics): Integer;
begin
  if AInvoice = nil then
    raise ELandrixEInvoiceError.Create('TLandrixEInvoice: nothing to calculate (nil)');
  Result := LandrixEInvoiceCalculateTotals(AInvoice, ADiagnostics);
end;

class function TLandrixEInvoice.CalculateTotals(AInvoice: TLandrixInvoice; const ATarget: TLandrixEInvoiceTarget;
  ADiagnostics: TLandrixEInvoiceDiagnostics): Integer;
begin
  if AInvoice = nil then
    raise ELandrixEInvoiceError.Create('TLandrixEInvoice: nothing to calculate (nil)');
  Result := LandrixEInvoiceCalculateTotalsByReason(AInvoice, ADiagnostics,
    (ATarget.Standard = est_FacturX) and (ATarget.Profile = epr_Extended));
end;

class function TLandrixEInvoice.Check(AInvoice: TLandrixInvoice; const ATarget: TLandrixEInvoiceTarget;
  AOptions: TLandrixEInvoiceOptions; ADiagnostics: TLandrixEInvoiceDiagnostics): Integer;
begin
  Result := RunCheck(mk_Invoice, AInvoice, ATarget, ADiagnostics, AOptions);
end;

class function TLandrixEInvoice.Check(ACII: TLandrixCIIInvoice; const ATarget: TLandrixEInvoiceTarget;
  AOptions: TLandrixEInvoiceOptions; ADiagnostics: TLandrixEInvoiceDiagnostics): Integer;
begin
  Result := RunCheck(mk_CII, ACII, ATarget, ADiagnostics, AOptions);
end;

class function TLandrixEInvoice.Check(AUBL: TLandrixUBLInvoice; const ATarget: TLandrixEInvoiceTarget;
  AOptions: TLandrixEInvoiceOptions; ADiagnostics: TLandrixEInvoiceDiagnostics): Integer;
begin
  Result := RunCheck(mk_UBLInvoice, AUBL, ATarget, ADiagnostics, AOptions);
end;

class function TLandrixEInvoice.Check(AUBL: TLandrixUBLCreditNote; const ATarget: TLandrixEInvoiceTarget;
  AOptions: TLandrixEInvoiceOptions; ADiagnostics: TLandrixEInvoiceDiagnostics): Integer;
begin
  Result := RunCheck(mk_UBLCreditNote, AUBL, ATarget, ADiagnostics, AOptions);
end;

class function TLandrixEInvoice.LoadFromFile(const AFileName: TLandrixEInvoiceString;
  AOptions: TLandrixEInvoiceOptions): TLandrixEInvoiceDocument;
var
  S: TStream;
begin
  S := LandrixEInvoiceOpenFile(AFileName, efm_Read);
  try
    Result := LoadFromStream(S, AOptions);
  finally
    S.Free;
  end;
end;

{ AStream if it can go back (the PDF test reads the start and returns);
  else its rest read into ACopy.
  DE: AStream, wenn er zurueckgehen kann (die PDF-Erkennung liest den
  Anfang und kehrt zurueck); sonst sein Rest, in ACopy gelesen. }
function SeekableStream(AStream: TStream; out ACopy: TMemoryStream): TStream;
var
  Buf: array of Byte;
  N: Integer;
  P: Int64;
begin
  ACopy := nil;
  Result := AStream;
  { a handle stream on a pipe answers -1 instead of raising; an input pipe
    accepts its own position but no seek to the end }
  try
    P := AStream.Position;
    if P >= 0 then
    begin
      AStream.Seek(0, soEnd);
      AStream.Position := P;
      if AStream.Position = P then
        Exit;
    end;
  except
    on Exception do
      ;
  end;
  Buf := nil;
  SetLength(Buf, 65536);
  ACopy := TMemoryStream.Create;
  try
    repeat
      N := Integer(AStream.Read(Buf[0], Integer(Length(Buf))));
      if N > 0 then
      begin
        { no invoice file is larger than the PDF limit }
        if ACopy.Size + N > LandrixEInvoicePdfMaxFileSize then
          raise ELandrixEInvoiceFormatError.CreateAt('Stream too large to read (more than ' +
            IntToStr(LandrixEInvoicePdfMaxFileSize) + ' bytes)', 0, 0, -1);
        ACopy.WriteBuffer(Buf[0], N);
      end;
    until N <= 0;
  except
    ACopy.Free;
    ACopy := nil;
    raise;
  end;
  ACopy.Position := 0;
  Result := ACopy;
end;

function LoadDocumentStream(AStream: TStream; AOptions: TLandrixEInvoiceOptions): TLandrixEInvoiceDocument;
var
  Xml: TMemoryStream;
  Name: TLandrixEInvoiceString;
  Info: TLandrixEInvoicePdfExtractInfo;
begin
  Result := TLandrixEInvoiceDocument.Create;
  try
    if not (eio_NoPdf in AOptions) and TLandrixEInvoicePdfExtractor.IsPdfStream(AStream) then
    begin
      Xml := TMemoryStream.Create;
      try
        if not TLandrixEInvoicePdfExtractor.ExtractInvoiceFromStream(AStream, Xml, Name, Info) then
        begin
          if Info.Error = '' then
            raise ELandrixEInvoicePdfError.Create('The PDF contains no invoice');
          raise ELandrixEInvoicePdfError.Create('PDF: ' + string(Info.Error));
        end;
        Result.FInfo.Source := eso_Pdf;
        Result.FInfo.PdfAttachmentName := Name;
        Result.FInfo.Pdf := Info;
        Xml.Position := 0;
        LoadXmlStream(Xml, Result, AOptions);
      finally
        Xml.Free;
      end;
    end
    else
      LoadXmlStream(AStream, Result, AOptions);
  except
    Result.Free;
    raise;
  end;
end;

class function TLandrixEInvoice.LoadFromStream(AStream: TStream;
  AOptions: TLandrixEInvoiceOptions): TLandrixEInvoiceDocument;
var
  Copied: TMemoryStream;
begin
  if AStream = nil then
    raise ELandrixEInvoiceError.Create('TLandrixEInvoice: nothing to read (nil)');
  { a stream that cannot seek is read into memory for the PDF test }
  Copied := nil;
  if not (eio_NoPdf in AOptions) then
    AStream := SeekableStream(AStream, Copied);
  try
    Result := LoadDocumentStream(AStream, AOptions);
  finally
    Copied.Free;
  end;
end;

class function TLandrixEInvoice.LoadFromUtf8(const AXml: TLandrixEInvoiceUtf8;
  AOptions: TLandrixEInvoiceOptions): TLandrixEInvoiceDocument;
var
  R: TLandrixXmlReader;
begin
  Result := TLandrixEInvoiceDocument.Create;
  try
    R := TLandrixXmlReader.Create;
    try
      try
        R.LoadFromUtf8(AXml);
      except
        on E: ELandrixXmlError do
          raise FormatErrorOf(E);
      end;
      ReadXml(R, Result, AOptions);
    finally
      R.Free;
    end;
  except
    Result.Free;
    raise;
  end;
end;

class function TLandrixEInvoice.LoadFromText(const AXml: TLandrixEInvoiceString;
  AOptions: TLandrixEInvoiceOptions): TLandrixEInvoiceDocument;
var
  Bytes: TLandrixEInvoiceUtf8;
begin
  try
    Bytes := LandrixEInvoiceStringToUtf8(AXml);
  except
    on E: ELandrixXmlError do
      raise FormatErrorOf(E);
  end;
  Result := LoadFromUtf8(Bytes, AOptions);
end;

end.
