{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ The object layer of the PDF reader: lexer, stream filters (own inflate,
  LZW, ASCII85, ASCIIHex, RunLength, predictors), the standard security
  handler with RC4 and AES-128, the objects and the document with its xref chain. Used
  by LandrixEInvoicePdf (extraction) and, later, the PDF checks; no rendering, no
  writing, no general PDF API. The limits below protect against hostile
  input (decompression bombs, cycles); they equal the public limits of
  LandrixEInvoicePdf (tested).

  DE: Die Objektschicht des PDF-Lesers: Lexer, Stromfilter (eigener
  Inflate, LZW, ASCII85, ASCIIHex, RunLength, Praediktoren), der
  Standard-Security-Handler mit RC4 und AES-128, die Objekte und das Dokument mit seiner
  xref-Kette. Genutzt von LandrixEInvoicePdf (Extraktion) und spaeter den
  PDF-Pruefungen; kein Rendering, kein Schreiben, keine allgemeine PDF-API.
  Die Grenzen unten schuetzen vor feindlichen Eingaben
  (Dekompressionsbomben, Zyklen); sie entsprechen den oeffentlichen Grenzen
  von LandrixEInvoicePdf (getestet). }

{ API: internal. May change in any release; use the facade LandrixEInvoice
  or the stable units instead.
  DE: API: intern. Kann sich in jeder Version aendern; stattdessen die
  Fassade LandrixEInvoice oder die stabilen Units verwenden. }

unit LandrixEInvoicePdfObjects;

{$I LandrixEInvoice.inc}

interface

uses
  Classes,
  Contnrs,
  LandrixEInvoiceTypes;

const
  { Limit for one decoded stream. DE: Grenze fuer einen dekodierten Stream. }
  LandrixEInvoicePdfObjectMaxStreamSize = 64 * 1024 * 1024;
  { Maximum nesting depth in the object graph.
    DE: Hoechste Verschachtelungstiefe im Objektgraph. }
  LandrixEInvoicePdfObjectMaxDepth = 64;
  { Largest PDF file that is read. DE: Groesste PDF-Datei, die gelesen
    wird. }
  LandrixEInvoicePdfObjectMaxFileSize = 512 * 1024 * 1024;

type
  { Raw bytes. DE: Rohe Bytes. }
  TLandrixEInvoicePdfBytes = array of Byte;

  { Kind of a PDF object; pok_Ref is an indirect reference.
    DE: Art eines PDF-Objekts; pok_Ref ist eine indirekte Referenz. }
  TLandrixEInvoicePdfObjectKind = (pok_Null, pok_Bool, pok_Num, pok_Str, pok_Name, pok_Arr, pok_Dict, pok_Stream, pok_Ref);

  { A PDF object. All instances belong to the document (owned list).
    Destroy frees only the own containers, never the children: they are
    shared references in the graph.
    DE: Ein PDF-Objekt. Alle Instanzen gehoeren dem Dokument (besitzende
    Liste). Destroy gibt nur die eigenen Behaelter frei, nie die Kinder: sie
    sind geteilte Referenzen im Graph. }
  TLandrixEInvoicePdfObject = class(TObject)
  public
    Kind: TLandrixEInvoicePdfObjectKind;
    BoolVal: Boolean;
    NumVal: Double;
    { An integer token within Int64, exactly (veraPDF keeps it as a 64-bit
      integer; a Double loses the low bits above 2^53).
      DE: Ein ganzzahliges Token innerhalb von Int64, exakt (veraPDF behaelt
      es als 64-Bit-Ganzzahl; ein Double verliert oberhalb von 2^53 die
      unteren Bits). }
    NumInt: Int64;
    NumExact: Boolean;
    StrVal: TLandrixEInvoicePdfBytes;
    NameVal: AnsiString;
    { The items of an array. DE: Die Elemente eines Arrays. }
    Items: TObjectList;
    { The keys of a dictionary (or stream dictionary) and, in the same order,
      their values.
      DE: Die Schluessel eines Dictionarys (oder Stream-Dictionarys) und, in
      derselben Reihenfolge, ihre Werte. }
    DKeys: array of AnsiString;
    DVals: TObjectList;
    { Keys whose last value was null: veraPDF removes them; here an older
      trailer does not supply them again.
      DE: Schluessel, deren letzter Wert null war: veraPDF entfernt sie;
      hier liefert ein aelterer Trailer sie nicht wieder. }
    DRemoved: array of AnsiString;
    { Offset of the raw stream data in the file (after the keyword stream).
      DE: Position der rohen Streamdaten in der Datei (nach dem Schluesselwort
      stream). }
    StreamPos: Integer;
    { Object and generation number a pok_Ref points to.
      DE: Objekt- und Generationsnummer, auf die ein pok_Ref zeigt. }
    RefNum: Integer;
    RefGen: Integer;
    { Object and generation number of the indirect definition this object
      comes from; they form the object key of encrypted files (ISO 32000-1,
      7.6.2, algorithm 1). OwnerNum = -1: do not decrypt, e.g. objects from
      an object stream whose container was decrypted as a whole.
      DE: Objekt- und Generationsnummer der indirekten Definition, aus der
      dieses Objekt stammt; sie bilden den Objektschluessel verschluesselter
      Dateien (ISO 32000-1, 7.6.2, Algorithmus 1). OwnerNum = -1: nicht
      entschluesseln, z. B. Objekte aus einem Objekt-Stream, dessen Behaelter
      als Ganzes entschluesselt wurde. }
    OwnerNum: Integer;
    OwnerGen: Integer;
    { Streams that are never encrypted (xref streams).
      DE: Streams, die nie verschluesselt sind (xref-Streams). }
    NoDecrypt: Boolean;
    { The position in the document's list of parsed objects: unique per
      document, a key that needs no address.
      DE: Die Position in der Liste der geparsten Objekte des Dokuments:
      eindeutig je Dokument, ein Schluessel ohne Adresse. }
    Serial: Integer;
    { False when the header "n g obj" of the indirect definition had no
      readable generation (such an object is not decided).
      DE: False, wenn der Kopf "n g obj" der indirekten Definition keine
      lesbare Generation hatte (ein solches Objekt ist nicht entschieden). }
    HeaderGenBad: Boolean;
    constructor Create(AKind: TLandrixEInvoicePdfObjectKind);
    destructor Destroy; override;
    function AsInt: Int64;
    function IsDictLike: Boolean;
    { The value of AKey without resolving indirect references; nil if absent.
      DE: Der Wert zu AKey ohne Aufloesen indirekter Referenzen; nil, wenn
      er fehlt. }
    function RawGet(const AKey: AnsiString): TLandrixEInvoicePdfObject;
    procedure AddEntry(const AKey: AnsiString; AValue: TLandrixEInvoicePdfObject);
    { Whether AKey was removed by a null value.
      DE: Ob AKey durch den Wert null entfernt wurde. }
    function WasRemoved(const AKey: AnsiString): Boolean;
    function ArrCount: Integer;
    function ArrItem(AIndex: Integer): TLandrixEInvoicePdfObject;
  end;

  { Where parsed syntax comes from: the bytes of the file or the decoded
    data of an object stream.
    DE: Woher geparste Syntax stammt: aus den Bytes der Datei oder den
    dekodierten Daten eines Objekt-Streams. }
  TLandrixEInvoicePdfSyntaxSource = (pss_File, pss_ObjectStream);

  { The line end at a position: none, CR, LF or CR LF.
    DE: Das Zeilenende an einer Stelle: keines, CR, LF oder CR LF. }
  TLandrixEInvoicePdfEol = (peo_None, peo_CR, peo_LF, peo_CRLF);

  { The envelope "n g obj ... endobj" of an indirect object read from the
    file, as written (ISO 19005-2, 6.1.9).
    DE: Die Huelle "n g obj ... endobj" eines indirekten Objekts aus der
    Datei, so wie sie geschrieben ist (ISO 19005-2, 6.1.9). }
  TLandrixEInvoicePdfEnvelope = record
    Num: Integer;
    Gen: Integer;
    { Position of the object number in the file. DE: Position der
      Objektnummer in der Datei. }
    Offset: Integer;
    { The line end right before the object number. DE: Das Zeilenende
      direkt vor der Objektnummer. }
    EolBefore: TLandrixEInvoicePdfEol;
    { White-space characters between number and generation and between
      generation and obj.
      DE: Leerraumzeichen zwischen Nummer und Generation und zwischen
      Generation und obj. }
    SpacesNumGen: Integer;
    SpacesGenObj: Integer;
    { The line end right after obj. DE: Das Zeilenende direkt nach obj. }
    ObjEol: TLandrixEInvoicePdfEol;
    { Position of endobj after the object, -1 if it does not follow; the
      line ends right before and right after it.
      DE: Position von endobj nach dem Objekt, -1, wenn es nicht folgt; die
      Zeilenenden direkt davor und danach. }
    EndobjPos: Integer;
    EndobjEolBefore: TLandrixEInvoicePdfEol;
    EndobjEolAfter: TLandrixEInvoicePdfEol;
  end;

  { The syntax of one section of the xref chain.
    DE: Die Syntax eines Abschnitts der xref-Kette. }
  TLandrixEInvoicePdfXrefSection = record
    { Position of the keyword xref or of the xref stream object.
      DE: Position des Schluesselworts xref oder des xref-Stream-Objekts. }
    Offset: Integer;
    { An xref stream instead of a table. DE: Ein xref-Stream statt einer
      Tabelle. }
    IsStream: Boolean;
    { Table: the line end right after the keyword xref, and whether the
      first subsection header follows right after that line end.
      DE: Tabelle: das Zeilenende direkt nach dem Schluesselwort xref und ob
      der erste Unterabschnittskopf direkt nach diesem Zeilenende folgt. }
    KeywordEol: TLandrixEInvoicePdfEol;
    HeaderAfterEol: Boolean;
    { The trailer dictionary (table) or the stream (xref stream); nil if
      there is none.
      DE: Das Trailer-Dictionary (Tabelle) oder der Stream (xref-Stream);
      nil, wenn es keines gibt. }
    Trailer: TLandrixEInvoicePdfObject;
  end;

  { Receiver of the raw syntax the parser sees, for the PDF/A file structure
    checks; normal reading does not use it. The lexer and the document call
    it while they parse when TLandrixEInvoicePdfDocument.Syntax is set before
    Load. Tokens come between BeginObject and EndObject of the indirect
    object they belong to; positions are in the file (pss_File) or in the
    decoded object stream (pss_ObjectStream). The trailer dictionary of a
    classic xref table comes as object number -1. An xref stream object is
    reported once, while the chain is read, and not again when it is loaded
    as an entry of the table.
    DE: Empfaenger der rohen Syntax, die der Parser sieht, fuer die
    PDF/A-Pruefung der Dateistruktur; das normale Lesen nutzt ihn nicht.
    Lexer und Dokument rufen ihn beim Parsen auf, wenn
    TLandrixEInvoicePdfDocument.Syntax vor Load gesetzt ist. Token kommen
    zwischen BeginObject und EndObject des indirekten Objekts, zu dem sie
    gehoeren; Positionen in der Datei (pss_File) oder im dekodierten
    Objekt-Stream (pss_ObjectStream). Das Trailer-Dictionary einer
    klassischen xref-Tabelle kommt als Objektnummer -1. Ein
    xref-Stream-Objekt wird einmal gemeldet, beim Lesen der Kette, und nicht
    noch einmal, wenn es als Eintrag der Tabelle geladen wird. }
  TLandrixEInvoicePdfSyntaxSink = class(TObject)
  public
    { veraPDF may stop on the document: a number with a letter, as 1e0,
      in an object.
      DE: veraPDF kann an dem Dokument abbrechen: eine Zahl mit einem
      Buchstaben wie 1e0 in einem Objekt. }
    MayStop: Boolean;
    { An indirect object starts or ends. DE: Ein indirektes Objekt beginnt
      oder endet. }
    procedure BeginObject(ANum, AGen: Integer; ASource: TLandrixEInvoicePdfSyntaxSource); virtual; abstract;
    procedure EndObject; virtual; abstract;
    { A number that is not part of a reference "n g R"; AIsInteger: written
      without a decimal point.
      DE: Eine Zahl, die nicht Teil einer Referenz "n g R" ist; AIsInteger:
      ohne Dezimalpunkt geschrieben. }
    procedure NumberToken(APos: Integer; AIsInteger: Boolean; AValue: Double); virtual; abstract;
    { A string: its length as veraPDF measures it (UTF-16 code units of the
      bytes decoded as UTF-8, see LandrixEInvoicePdfStringLength) as a
      range ALengthLo..ALengthHi; for a hexadecimal string also the number
      of characters other than white space (hex digits or not) and whether
      other characters than hex digits and white space occur.
      DE: Ein String: seine Laenge, wie veraPDF sie misst
      (UTF-16-Codeeinheiten der als UTF-8 dekodierten Bytes, siehe
      LandrixEInvoicePdfStringLength) als Bereich ALengthLo..ALengthHi;
      bei einem hexadezimalen String auch die Anzahl der Zeichen ausser
      Leerraum (Hex-Ziffern oder nicht) und ob andere Zeichen als
      Hex-Ziffern und Leerraum vorkommen. }
    procedure StringToken(APos, ALengthLo, ALengthHi: Integer; AHex: Boolean; AHexChars: Integer;
      AHexInvalid: Boolean); virtual; abstract;
    { A name (also a dictionary key): the bytes after the slash as written
      and after expanding #xx; ABadEscape: a # not followed by two hex
      digits.
      DE: Ein Name (auch ein Dictionary-Schluessel): die Bytes nach dem
      Schraegstrich wie geschrieben und nach dem Aufloesen von #xx;
      ABadEscape: ein #, dem keine zwei Hex-Ziffern folgen. }
    procedure NameToken(APos, ARawLength, ALength: Integer; ABadEscape: Boolean); virtual; abstract;
    { A stream: the keyword stream at AKeywordPos and the line end after it,
      the start of the data, the first endstream after it (-1 if none) and
      the line end right before that endstream (none if it would reach
      back into the keyword line). StreamEndByLength may correct the end
      afterwards.
      DE: Ein Stream: das Schluesselwort stream an AKeywordPos und das
      Zeilenende danach, der Beginn der Daten, das erste endstream danach
      (-1, wenn keines) und das Zeilenende direkt vor diesem endstream
      (keines, wenn es in die Zeile des Schluesselworts zurueckreichte).
      StreamEndByLength kann das Ende danach berichtigen. }
    procedure StreamToken(AStream: TLandrixEInvoicePdfObject; AKeywordPos: Integer; AKeywordEol: TLandrixEInvoicePdfEol;
      ADataStart, AEndstreamPos: Integer; AEndstreamEol: TLandrixEInvoicePdfEol); virtual; abstract;
    { The envelope of an object read from the file (not for objects of an
      object stream).
      DE: Die Huelle eines Objekts aus der Datei (nicht fuer Objekte eines
      Objekt-Streams). }
    procedure ObjectEnvelope(const AEnvelope: TLandrixEInvoicePdfEnvelope); virtual; abstract;
    { A section of the xref chain, newest first.
      DE: Ein Abschnitt der xref-Kette, der neueste zuerst. }
    procedure XrefSection(const ASection: TLandrixEInvoicePdfXrefSection); virtual; abstract;
    { The xref chain could not be followed to its end (cycle, unreadable
      section, offset outside the file, no startxref).
      DE: Die xref-Kette liess sich nicht bis zum Ende verfolgen (Zyklus,
      unlesbarer Abschnitt, Position ausserhalb der Datei, kein
      startxref). }
    procedure ChainProblem(const AText: string); virtual; abstract;
    { The parser met malformed syntax and went on (a token skipped, an
      array, dictionary or string left open, a malformed number, a stream
      without endstream) or hit a limit (nesting, array size): the facts
      around APos are incomplete.
      DE: Der Parser stiess auf fehlerhafte Syntax und machte weiter (ein
      Token uebersprungen, ein Array, Dictionary oder String nicht
      geschlossen, eine fehlerhafte Zahl, ein Stream ohne endstream) oder
      erreichte eine Grenze (Verschachtelung, Arraygroesse): die Tatsachen um
      APos sind unvollstaendig. }
    procedure Unobserved(APos: Integer; const AText: string); virtual; abstract;
    { The data of the stream AStream, reported last by StreamToken, end
      where its /Length says: endstream follows there (after white space)
      at AEndstreamPos, AEndstreamEol is the line end right before it (as in
      the file, also when /Length counts it to the data). Without this call the end is the first endstream after the data,
      which may lie inside the data.
      DE: Die Daten des Streams AStream, zuletzt von StreamToken gemeldet,
      enden dort, wo sein /Length es sagt: dort folgt (nach Leerraum)
      endstream an AEndstreamPos, AEndstreamEol ist das Zeilenende direkt
      davor (wie in der Datei, auch wenn /Length es zu den Daten zaehlt). Ohne diesen Aufruf ist das Ende das erste endstream
      nach den Daten, das auch in den Daten liegen kann. }
    procedure StreamEndByLength(AStream: TLandrixEInvoicePdfObject; AEndstreamPos: Integer;
      AEndstreamEol: TLandrixEInvoicePdfEol); virtual; abstract;
    { The tokens from AFrom to before ATo of the current object belong to a
      dictionary value that a later entry with the same key replaced (the
      dictionary keeps the last one, as veraPDF does).
      DE: Die Token von AFrom bis vor ATo des aktuellen Objekts gehoeren zu
      einem Dictionary-Wert, den ein spaeterer Eintrag mit demselben
      Schluessel ersetzt hat (das Dictionary behaelt den letzten, wie
      veraPDF). }
    procedure Replaced(AFrom, ATo: Integer); virtual; abstract;
  end;

  { Tokenizer and parser of PDF objects over a byte buffer; new objects go
    to AOwned.
    DE: Zerleger und Parser fuer PDF-Objekte ueber einem Bytepuffer; neue
    Objekte kommen in AOwned. }
  TLandrixEInvoicePdfLexer = class(TObject)
  private
    FBuf: TLandrixEInvoicePdfBytes;
    FPos: Integer;
    FOwned: TObjectList;
    FSink: TLandrixEInvoicePdfSyntaxSink;
    { sorted positions of 'endstream' in FBuf, built on first use; shared
      with the document for the file buffer (FOwnsEnds False) }
    FEnds: TObject;
    FOwnsEnds: Boolean;
    function NextEndstream(AFrom: Integer): Integer;
    function NewObj(AKind: TLandrixEInvoicePdfObjectKind): TLandrixEInvoicePdfObject;
    function ParseLiteralString: TLandrixEInvoicePdfObject;
    function ParseHexString: TLandrixEInvoicePdfObject;
    function ParseName: TLandrixEInvoicePdfObject;
    function ParseArray(ADepth: Integer): TLandrixEInvoicePdfObject;
    function ParseDict(ADepth: Integer): TLandrixEInvoicePdfObject;
  public
    constructor Create(const ABuf: TLandrixEInvoicePdfBytes; AOwned: TObjectList);
    destructor Destroy; override;
    procedure SkipWhite;
    { A regular token (number, keyword) without interpretation.
      DE: Ein regulaeres Token (Zahl, Schluesselwort) ohne Deutung. }
    function ReadToken: AnsiString;
    { ReadToken for an object header (number, generation, obj): at most
      4096 bytes of white space and comments and 32 bytes of token, else ''.
      An xref offset pointing into a huge run then costs little.
      DE: ReadToken fuer einen Objektkopf (Nummer, Generation, obj):
      hoechstens 4096 Byte Leerraum und Kommentare und 32 Byte Token, sonst
      ''. Ein xref-Offset mitten in einen riesigen Lauf kostet dann wenig. }
    function ReadHeadToken: AnsiString;
    function ParseObject(ADepth: Integer): TLandrixEInvoicePdfObject;
    property Pos: Integer read FPos write FPos;
    { Receiver of the raw syntax, nil = none. DE: Empfaenger der rohen
      Syntax, nil = keiner. }
    property Sink: TLandrixEInvoicePdfSyntaxSink read FSink write FSink;
  end;

  { Kind of an xref entry. DE: Art eines xref-Eintrags. }
  TLandrixEInvoicePdfXrefKind = (pxk_Free, pxk_Normal, pxk_Compressed);

  { One entry of the object table. DE: Ein Eintrag der Objekttabelle. }
  TLandrixEInvoicePdfXrefEntry = record
    Known: Boolean;
    Kind: TLandrixEInvoicePdfXrefKind;
    { pxk_Normal: offset of the object in the file and its generation.
      DE: pxk_Normal: Position des Objekts in der Datei und seine Generation. }
    Offset: Int64;
    Gen: Integer;
    { pxk_Compressed: number of the object stream and index in it.
      DE: pxk_Compressed: Nummer des Objekt-Streams und Index darin. }
    StmNum: Integer;
    StmIdx: Integer;
  end;

  { A loaded PDF: the object table from the xref chain (rebuilt by a scan
    if the chain is unusable, see Reconstructed), lazy object access with
    decryption, stream data with the filters.
    DE: Ein geladenes PDF: die Objekttabelle aus der xref-Kette (per Scan
    neu aufgebaut, wenn die Kette unbrauchbar ist, siehe Reconstructed),
    Objektzugriff bei Bedarf mit Entschluesselung, Streamdaten mit den
    Filtern. }
  TLandrixEInvoicePdfDocument = class(TObject)
  private
    FBuf: TLandrixEInvoicePdfBytes;
    FXref: array of TLandrixEInvoicePdfXrefEntry;
    FCache: array of TLandrixEInvoicePdfObject;
    { the xref section that set each entry, see SetEntry }
    FEntrySection: array of Integer;
    FCurSection: Integer;
    FLoading: array of Boolean;
    FObjStmDone: array of Boolean;
    FOwned: TObjectList;
    FRootRef: TLandrixEInvoicePdfObject;
    FEncryptRef: TLandrixEInvoicePdfObject;
    FInfoRef: TLandrixEInvoicePdfObject;
    FRootGone: Boolean;
    FEncryptGone: Boolean;
    FInfoGone: Boolean;
    FIdFirst: TLandrixEInvoicePdfBytes;
    FHeaderPos: Integer;
    { added to every offset of the xref chain: FHeaderPos when the offsets
      count from %PDF- instead of the start of the file, else 0
      DE: wird zu jedem Offset der xref-Kette addiert: FHeaderPos, wenn die
      Offsets ab %PDF- statt ab Dateianfang zaehlen, sonst 0 }
    FOffsetShift: Integer;
    FXrefSections: Integer;
    FReconstructed: Boolean;
    { set only while a hybrid /XRefStm is read, see SetEntry }
    FAllowFreeOverride: Boolean;
    FEncrypted: Boolean;
    FCryptReady: Boolean;
    FCryptDone: Boolean;
    FCryptError: string;
    FCryptKey: TLandrixEInvoicePdfBytes;
    FCryptStreams: Boolean;
    FCryptStrings: Boolean;
    { the method of /StmF and /StrF: AES-128 or RC4 }
    FCryptStmAes: Boolean;
    FCryptStrAes: Boolean;
    { /EncryptMetadata false (from /V 4 and /R 4 on); FMetaClearNum is the
      object of the catalog's /Metadata stream (-1 without one), -2 until
      the catalog could be read, -3 while it is looked up }
    FCryptMetaClear: Boolean;
    FMetaClearNum: Integer;
    FEncryptNum: Integer;
    FStreamError: string;
    FSyntax: TLandrixEInvoicePdfSyntaxSink;
    FLoadSyntax: TLandrixEInvoicePdfSyntaxSink;
    FDropReported: Boolean;
    { offsets of the xref stream objects already reported to FSyntax }
    FSyntaxSeen: array of Integer;
    { set by ParseXrefStream when the data end before the last entry or
      /Index is malformed }
    FXrefShort: Boolean;
    FXrefBadIndex: Boolean;
    { set by ParseXrefStream for a type 2 entry whose fields are out of range }
    FXrefBadEntry: Boolean;
    { 'endstream' positions of FBuf, see NewFileLexer }
    FEnds: TObject;
    FDecodedBytes: Int64;
    FStreamTooBig: Boolean;
    FStreamStored: Integer;
    FStreamDecryptFailed: Boolean;
    function NewFileLexer: TLandrixEInvoicePdfLexer;
    function NextEndstream(AFrom: Integer): Integer;
    function MaxPlausibleObjNum: Integer;
    function SyntaxSeen(AOfs: Integer): Boolean;
    procedure SettleStreamEnd(AObj: TLandrixEInvoicePdfObject; ALex: TLandrixEInvoicePdfLexer; ADirectOnly: Boolean);
    function ParseChainObject(ALex: TLandrixEInvoicePdfLexer; AOfs: Integer): TLandrixEInvoicePdfObject;
    procedure NoteEnvelope(ANum, AGen, AOffset, AObjEnd: Integer; ALex: TLandrixEInvoicePdfLexer);
    procedure EnsureSize(ANum: Integer);
    procedure SetEntry(ANum: Integer; AKind: TLandrixEInvoicePdfXrefKind; AOfs: Int64; AGen, AStmNum, AStmIdx: Integer);
    procedure NoteTrailer(ADict: TLandrixEInvoicePdfObject);
    procedure ParseXrefChain(AStartOfs: Int64);
    function SectionAt(AOfs: Int64): Boolean;
    function ParseClassicXref(ALex: TLandrixEInvoicePdfLexer; out ATrailer: TLandrixEInvoicePdfObject): Boolean;
    function ParseXrefStream(AObj: TLandrixEInvoicePdfObject): Boolean;
    procedure Reconstruct;
    procedure LoadObjStm(AStmNum: Integer);
    procedure SetupEncryption;
    function ObjectKey(ANum, AGen: Integer; AAes: Boolean): TLandrixEInvoicePdfBytes;
    function DecryptBytes(var AData: TLandrixEInvoicePdfBytes; ANum, AGen: Integer; AAes: Boolean): Boolean;
    function ClearMetaNum: Integer;
    { Tags the subtree with object and generation number and decrypts its
      strings. }
    procedure TagAndDecrypt(AObj: TLandrixEInvoicePdfObject; ANum, AGen, ADepth: Integer);
  public
    constructor Create;
    destructor Destroy; override;
    { Reads AStream from its position to the end; False with AError if the
      PDF cannot be read.
      DE: Liest AStream ab seiner Position bis zum Ende; False mit AError,
      wenn das PDF nicht lesbar ist. }
    function Load(AStream: TStream; out AError: string): Boolean;
    { The indirect object ANum; nil if it is unknown or free. Resolve
      follows a reference and returns any other object unchanged.
      DE: Das indirekte Objekt ANum; nil, wenn es unbekannt oder frei ist.
      Resolve folgt einer Referenz und liefert jedes andere Objekt
      unveraendert. }
    function GetObject(ANum: Integer): TLandrixEInvoicePdfObject;
    function Resolve(AObj: TLandrixEInvoicePdfObject): TLandrixEInvoicePdfObject;
    { Dictionary access with resolution of indirect references.
      DE: Zugriff auf ein Dictionary mit Aufloesen indirekter Referenzen. }
    function DGet(ADict: TLandrixEInvoicePdfObject; const AKey: AnsiString): TLandrixEInvoicePdfObject;
    { The decoded data of a stream; False with StreamError if the data cannot
      be decoded.
      DE: Die dekodierten Daten eines Streams; False mit StreamError, wenn
      sie nicht dekodiert werden koennen. }
    function GetStreamData(AObj: TLandrixEInvoicePdfObject; out AData: TLandrixEInvoicePdfBytes): Boolean;
    { The raw data of a stream (decrypted, no filter applied); False with
      StreamError if it cannot be found.
      DE: Die rohen Daten eines Streams (entschluesselt, ohne Filter); False
      mit StreamError, wenn sie sich nicht finden lassen. }
    function GetStreamRaw(AObj: TLandrixEInvoicePdfObject; out AData: TLandrixEInvoicePdfBytes): Boolean;
    { Bytes produced by the stream filters of GetStreamData so far, an
      attempt that exceeds the stream limit counted with the limit; lets a
      caller bound the decoding work over many streams.
      DE: Von den Stream-Filtern in GetStreamData bisher erzeugte Bytes, ein
      Versuch ueber der Stream-Grenze zaehlt mit der Grenze; damit kann ein
      Aufrufer die Dekodierarbeit ueber viele Streams begrenzen. }
    property DecodedBytes: Int64 read FDecodedBytes;
    { The last GetStreamData failed because the decoded data would exceed
      LandrixEInvoicePdfObjectMaxStreamSize (a limit, not damaged data).
      DE: Der letzte GetStreamData-Aufruf scheiterte, weil die dekodierten
      Daten LandrixEInvoicePdfObjectMaxStreamSize ueberschritten haetten
      (eine Grenze, keine beschaedigten Daten). }
    property StreamTooBig: Boolean read FStreamTooBig;
    { The number of bytes the last successful GetStreamRaw took from the file
      (before decryption).
      DE: Die Zahl der Bytes, die der letzte erfolgreiche GetStreamRaw-Aufruf
      aus der Datei nahm (vor dem Entschluesseln). }
    property StreamStoredLength: Integer read FStreamStored;
    { The last successful GetStreamRaw decrypted AES-128 data that were
      damaged (no whole block after the initialization vector, a length that
      is no multiple of 16 or a wrong padding); its data are what the whole
      blocks give.
      DE: Der letzte erfolgreiche GetStreamRaw-Aufruf entschluesselte
      beschaedigte AES-128-Daten (kein ganzer Block nach dem
      Initialisierungsvektor, eine Laenge, die kein Vielfaches von 16 ist,
      oder ein falsches Padding); seine Daten sind, was die ganzen Bloecke
      ergeben. }
    property StreamDecryptFailed: Boolean read FStreamDecryptFailed;
    { The document catalog (/Root of the trailer); nil if it is missing.
      DE: Der Dokumentkatalog (/Root des Trailers); nil, wenn er fehlt. }
    function Catalog: TLandrixEInvoicePdfObject;
    { The trailer's /Root entry as written (a reference, unresolved).
      DE: Der /Root-Eintrag des Trailers wie geschrieben (eine Referenz,
      nicht aufgeloest). }
    function RootRef: TLandrixEInvoicePdfObject;
    { The document information dictionary (/Info of the newest trailer that
      has one); nil if there is none.
      DE: Das Dokumentinformations-Dictionary (/Info des neuesten Trailers,
      der eines hat); nil, wenn es keines gibt. }
    function Info: TLandrixEInvoicePdfObject;
    { The metadata stream of the catalog (/Metadata, XMP); nil if there is
      none.
      DE: Der Metadaten-Stream des Katalogs (/Metadata, XMP); nil, wenn es
      keinen gibt. }
    function Metadata: TLandrixEInvoicePdfObject;
    { /Version of the catalog (from PDF 1.4 on it takes precedence over the
      header when it is later), '' if absent.
      DE: /Version des Katalogs (ab PDF 1.4 geht sie dem Kopf vor, wenn sie
      spaeter ist), '', wenn sie fehlt. }
    function CatalogVersion: AnsiString;
    property XrefSections: Integer read FXrefSections;
    property Reconstructed: Boolean read FReconstructed;
    property Encrypted: Boolean read FEncrypted;
    property CryptError: string read FCryptError;
    { True when the document is decrypted and streams and strings are
      encrypted alike: both with RC4 or both with AES-128, neither left to
      /Identity.
      DE: True, wenn das Dokument entschluesselt wird und Streams und Strings
      gleich verschluesselt sind: beide mit RC4 oder beide mit AES-128,
      keiner bei /Identity belassen. }
    function EncryptedUniformly: Boolean;
    { True when the document is decrypted and its streams with AES-128.
      DE: True, wenn das Dokument entschluesselt wird und seine Streams mit
      AES-128. }
    function EncryptedStreamsAes: Boolean;
    { True when the document is decrypted and /EncryptMetadata false left
      the catalog's /Metadata stream unencrypted (ISO 32000-1, 7.6.3): its
      data are read as they stand.
      DE: True, wenn das Dokument entschluesselt wird und /EncryptMetadata
      false den /Metadata-Stream des Katalogs unverschluesselt liess
      (ISO 32000-1, 7.6.3): seine Daten werden gelesen, wie sie stehen. }
    function MetadataInClear: Boolean;
    property StreamError: string read FStreamError;
    { Position of %PDF- and the whole file.
      DE: Position von %PDF- und die ganze Datei. }
    property HeaderPos: Integer read FHeaderPos;
    { Receiver of the raw syntax; set it before Load, the document does not
      own it. nil (default): normal reading.
      DE: Empfaenger der rohen Syntax; vor Load setzen, das Dokument besitzt
      ihn nicht. nil (Vorgabe): normales Lesen. }
    property Syntax: TLandrixEInvoicePdfSyntaxSink read FSyntax write FSyntax;
    { The receiver of the raw syntax that was set while Load ran (nil if
      none, or once an object was read with another or no receiver); only
      for comparison, it may have been freed since.
      DE: Der Empfaenger der rohen Syntax, der gesetzt war, waehrend Load
      lief (nil, wenn keiner, oder sobald ein Objekt mit einem anderen oder
      ohne Empfaenger gelesen wurde); nur zum Vergleich, er kann inzwischen
      freigegeben sein. }
    property LoadSyntax: TLandrixEInvoicePdfSyntaxSink read FLoadSyntax;
    { The object table: its size and an entry (for a number outside it
      Known = False, Kind = pxk_Free, StmNum and StmIdx -1).
      DE: Die Objekttabelle: ihre Groesse und ein Eintrag (fuer eine Nummer
      ausserhalb Known = False, Kind = pxk_Free, StmNum und StmIdx -1). }
    function XrefCount: Integer;
    function XrefEntry(ANum: Integer): TLandrixEInvoicePdfXrefEntry;
    property Buf: TLandrixEInvoicePdfBytes read FBuf;
  end;

{ A PDF text string: UTF-16BE (or LE) with byte order mark, UTF-8 with byte
  order mark (PDF 2.0), else PDFDocEncoding. Zero characters end UTF-16
  text and are dropped from PDFDocEncoding.
  DE: Ein PDF-Textstring: UTF-16BE (oder LE) mit Byte-Order-Mark, UTF-8 mit
  Byte-Order-Mark (PDF 2.0), sonst PDFDocEncoding. Nullzeichen beenden
  UTF-16-Text und entfallen bei PDFDocEncoding. }
function LandrixEInvoicePdfTextToString(const ABytes: TLandrixEInvoicePdfBytes): TLandrixEInvoiceString;

{ The UTF-16 code unit of one byte in PDFDocEncoding (ISO 32000-1, annex D);
  bytes the table leaves undefined map to themselves.
  DE: Die UTF-16-Codeeinheit eines Bytes in PDFDocEncoding (ISO 32000-1,
  Anhang D); Bytes, die die Tabelle offen laesst, bilden auf sich selbst ab. }
function LandrixEInvoicePdfDocChar(AByte: Byte): Word;

{ Local name of the XML root element, '' if the data is not XML; works on
  the bytes, so no XML parser runs (and no external entity is resolved).
  DE: Lokalname des XML-Wurzelelements, '', wenn die Daten kein XML sind;
  arbeitet auf den Bytes, also laeuft kein XML-Parser (und keine externe
  Entitaet wird aufgeloest). }
function LandrixEInvoicePdfDetectXmlRoot(const AData: TLandrixEInvoicePdfBytes): TLandrixEInvoiceString;

{ As LandrixEInvoicePdfDetectXmlRoot, with the namespace URI of the root
  element in ANamespace ('' if the start tag declares none for its prefix).
  DE: Wie LandrixEInvoicePdfDetectXmlRoot, mit der Namensraum-URI des
  Wurzelelements in ANamespace ('', wenn das Start-Tag fuer sein Praefix
  keinen deklariert). }
function LandrixEInvoicePdfDetectXmlRootNs(const AData: TLandrixEInvoicePdfBytes;
  out ANamespace: TLandrixEInvoiceString): TLandrixEInvoiceString;

{ Whether local name and namespace are the root of an invoice: CII
  (CrossIndustryInvoice, D16B namespace), ZUGFeRD 1.0
  (CrossIndustryDocument) or UBL (Invoice-2, CreditNote-2). An element
  of the same name in another namespace is other XML.
  DE: Ob Lokalname und Namensraum die Wurzel einer Rechnung sind: CII
  (CrossIndustryInvoice, Namensraum D16B), ZUGFeRD 1.0
  (CrossIndustryDocument) oder UBL (Invoice-2, CreditNote-2). Ein
  gleichnamiges Element in einem anderen Namensraum ist anderes XML. }
function LandrixEInvoicePdfIsInvoiceRoot(const ALocal, ANamespace: TLandrixEInvoiceString): Boolean;

{ ALen bytes from APos as AnsiString, byte by byte.
  DE: ALen Bytes ab APos als AnsiString, Byte fuer Byte. }
function LandrixEInvoicePdfBytesToAnsi(const ABuf: TLandrixEInvoicePdfBytes; APos, ALen: Integer): AnsiString;

{ Inflates a zlib stream without any tolerance: a valid header, every block
  up to the last one, the Adler-32 check value after it and an output within
  LandrixEInvoicePdfObjectMaxStreamSize; False otherwise. Data after the
  check value is ignored.
  DE: Entpackt einen zlib-Strom ohne jede Toleranz: ein gueltiger Kopf,
  jeder Block bis zum letzten, die Adler-32-Pruefsumme danach und eine
  Ausgabe innerhalb von LandrixEInvoicePdfObjectMaxStreamSize; sonst False.
  Daten nach der Pruefsumme werden nicht beachtet. }
function LandrixEInvoicePdfInflateStrict(const ASrc: TLandrixEInvoicePdfBytes; out ADst: TLandrixEInvoicePdfBytes): Boolean;

{ Inflates a zlib stream the way veraPDF reads a content stream: a valid
  header is needed; data that ends early gives the bytes decoded up to
  there, a check value of fewer than four bytes is not needed; a wrong check
  value, any other error in the data and an output beyond
  LandrixEInvoicePdfObjectMaxStreamSize give False. Data after the check
  value is ignored.
  DE: Entpackt einen zlib-Strom so, wie veraPDF einen Content-Stream liest:
  ein gueltiger Kopf ist noetig; Daten, die vorzeitig enden, geben die bis
  dahin dekodierten Bytes, eine Pruefsumme mit weniger als vier Bytes ist
  nicht noetig; eine falsche Pruefsumme, jeder andere Fehler in den Daten
  und eine Ausgabe ueber LandrixEInvoicePdfObjectMaxStreamSize geben False.
  Daten nach der Pruefsumme werden nicht beachtet. }
function LandrixEInvoicePdfInflateContent(const ASrc: TLandrixEInvoicePdfBytes; out ADst: TLandrixEInvoicePdfBytes): Boolean;

{ True when veraPDF reads no byte at all from these FlateDecode data: fewer
  than two bytes, a zlib header that is not valid (compression method other
  than 8, window above 32 KiB, a preset dictionary, a wrong check of the
  header, also white space before it) or data that end before the first
  byte is decoded. False otherwise (also for other errors in the data).
  DE: True, wenn veraPDF aus diesen FlateDecode-Daten gar kein Byte liest:
  weniger als zwei Bytes, ein ungueltiger zlib-Kopf (Kompressionsmethode
  nicht 8, Fenster ueber 32 KiB, ein vorgegebenes Woerterbuch, eine falsche
  Pruefung des Kopfes, auch Leerraum davor) oder Daten, die enden, bevor das
  erste Byte dekodiert ist. Sonst False (auch bei anderen Fehlern in den
  Daten). }
function LandrixEInvoicePdfInflateNothing(const ASrc: TLandrixEInvoicePdfBytes): Boolean;

{ Decrypts data of the AESV2 crypt filter (ISO 32000-1, 7.6.2) with the
  16-byte key AKey: the first 16 bytes are the initialization vector, the
  rest AES-128 in CBC mode with PKCS#5 padding. False for a key of another
  length, data without a block after the vector, a length that is no
  multiple of 16 or a padding that is not valid; ADst then holds what the
  whole blocks give (the padding kept), nil without a block.
  DE: Entschluesselt Daten des Crypt-Filters AESV2 (ISO 32000-1, 7.6.2)
  mit dem 16-Byte-Schluessel AKey: die ersten 16 Bytes sind der
  Initialisierungsvektor, der Rest AES-128 im CBC-Modus mit PKCS#5-
  Auffuellung. False bei einem Schluessel anderer Laenge, Daten ohne Block
  nach dem Vektor, einer Laenge, die kein Vielfaches von 16 ist, oder einer
  ungueltigen Auffuellung; ADst haelt dann, was die ganzen Bloecke geben
  (mit Auffuellung), nil ohne Block. }
function LandrixEInvoicePdfAes128Decrypt(const AKey, ASrc: TLandrixEInvoicePdfBytes;
  out ADst: TLandrixEInvoicePdfBytes): Boolean;

{ The length veraPDF gives a string with these bytes (ISO 19005-2, 6.1.13,
  as veraPDF measures it): veraPDF decodes the bytes as UTF-8 and counts
  UTF-16 code units. Malformed bytes and a literal string (ALiteral) of
  more than 65535 bytes are not decided. The result is a range ALo..AHi
  that covers these uncertainties; ACrLf pairs of CR LF in the
  bytes may count as one LF.
  DE: Die Laenge, die veraPDF einem String mit diesen Bytes gibt (ISO
  19005-2, 6.1.13, wie veraPDF sie misst): veraPDF dekodiert die Bytes als
  UTF-8 und zaehlt UTF-16-Codeeinheiten. Fehlerhafte Bytes und ein
  Literal-String (ALiteral) von mehr als 65535 Bytes sind nicht
  entschieden. Das Ergebnis ist ein Bereich
  ALo..AHi, der diese Unsicherheiten abdeckt; ACrLf Paare CR LF in den
  Bytes koennen als ein LF zaehlen. }
procedure LandrixEInvoicePdfStringLength(const ABytes: TLandrixEInvoicePdfBytes; ACrLf: Integer;
  ALiteral: Boolean; out ALo, AHi: Integer);

type
  { The way a file specification is reached: the name tree /Names
    /EmbeddedFiles of the catalog or its /AF array (PDF/A-3).
    DE: Der Weg zu einer Dateispezifikation: der Namensbaum /Names
    /EmbeddedFiles des Katalogs oder sein Array /AF (PDF/A-3). }
  TLandrixEInvoicePdfFileSpecRoute = (efr_NameTree, efr_AF);
  TLandrixEInvoicePdfFileSpecRoutes = set of TLandrixEInvoicePdfFileSpecRoute;

  { One file specification of the catalog as found, also when it is
    damaged; values are taken as written (#xx escapes of names decoded, no
    case or alias normalisation). The objects belong to the document.
    DE: Eine Dateispezifikation des Katalogs wie vorgefunden, auch wenn sie
    beschaedigt ist; Werte wie geschrieben (#xx-Escapes in Namen
    dekodiert, keine Normalisierung von Gross-/Kleinschreibung oder
    Aliassen). Die Objekte gehoeren dem Dokument. }
  TLandrixEInvoicePdfFileSpec = class(TObject)
  public
    { The file specification dictionary; its object and generation number,
      -1 for a direct object.
      DE: Das Dictionary der Dateispezifikation; seine Objekt- und
      Generationsnummer, -1 bei einem direkten Objekt. }
    Spec: TLandrixEInvoicePdfObject;
    SpecNum: Integer;
    SpecGen: Integer;
    Routes: TLandrixEInvoicePdfFileSpecRoutes;
    { First place in the name tree (e.g.
      /Root/Names/EmbeddedFiles/Kids[0]/Names[1]), its key and how often the
      name tree lists this file specification.
      DE: Erste Stelle im Namensbaum (z. B.
      /Root/Names/EmbeddedFiles/Kids[0]/Names[1]), ihr Schluessel und wie
      oft der Namensbaum diese Dateispezifikation nennt. }
    NameTreePath: TLandrixEInvoiceString;
    NameTreeKey: TLandrixEInvoiceString;
    NameTreeCount: Integer;
    { First index in /AF, -1 if not listed there.
      DE: Erster Index in /AF, -1, wenn dort nicht genannt. }
    AFIndex: Integer;
    { /Type, /F, /UF, /AFRelationship, /Desc; Has... tells whether present.
      DE: /Type, /F, /UF, /AFRelationship, /Desc; Has... sagt, ob vorhanden. }
    TypeName: AnsiString;
    HasF: Boolean;
    FileNameF: TLandrixEInvoiceString;
    HasUF: Boolean;
    FileNameUF: TLandrixEInvoiceString;
    HasRelationship: Boolean;
    Relationship: AnsiString;
    Description: TLandrixEInvoiceString;
    { /EF has /F and /UF that lead to an object (a reference to nothing
      counts as absent). DE: /EF hat /F und /UF, die zu einem Objekt fuehren
      (ein Verweis ins Leere gilt als fehlend). }
    HasEmbeddedF: Boolean;
    HasEmbeddedUF: Boolean;
    { The embedded file stream (/EF /F, else /UF, else /DOS), nil if there
      is none; its object and generation number, -1 for a direct object.
      DE: Der eingebettete Dateistream (/EF /F, sonst /UF, sonst /DOS), nil,
      wenn es keinen gibt; seine Objekt- und Generationsnummer, -1 bei einem
      direkten Objekt. }
    Stream: TLandrixEInvoicePdfObject;
    StreamNum: Integer;
    StreamGen: Integer;
    { /Type and /Subtype of the stream (e.g. EmbeddedFile, text/xml).
      DE: /Type und /Subtype des Streams (z. B. EmbeddedFile, text/xml). }
    StreamType: AnsiString;
    Subtype: AnsiString;
    { /Params of the stream: /Size (-1 if absent) and /ModDate.
      DE: /Params des Streams: /Size (-1, wenn sie fehlt) und /ModDate. }
    HasParams: Boolean;
    ParamsSize: Int64;
    HasModDate: Boolean;
    ModDate: TLandrixEInvoiceString;
    { Index of an earlier file specification with the same stream, -1 if
      none. DE: Index einer frueheren Dateispezifikation mit demselben
      Stream, -1, wenn keine. }
    DuplicateOf: Integer;
    constructor Create;
    { /UF if present and not empty, else /F.
      DE: /UF, wenn vorhanden und nicht leer, sonst /F. }
    function FileName: TLandrixEInvoiceString;
  end;

  { Collects the file specifications of a document: the name tree first,
    in its order, then those only listed in /AF; at most 10000 occurrences,
    100000 name tree nodes and the nesting depth of the object layer are
    read (see LimitReached). Structural problems of the name tree (keys not
    sorted or no strings, wrong /Limits, a node with both or none of /Names
    and /Kids) are noted, not repaired; after 1000 lines one closing line
    stands for the rest.
    DE: Sammelt die Dateispezifikationen eines Dokuments: zuerst den
    Namensbaum in seiner Reihenfolge, dann die nur in /AF genannten.
    Gelesen werden hoechstens 10000 Vorkommen, 100000 Knoten des
    Namensbaums und die Verschachtelungstiefe der Objektschicht (siehe
    LimitReached). Strukturfehler des Namensbaums (Schluessel nicht
    sortiert oder keine Strings, falsche /Limits, ein Knoten mit beiden oder
    keinem von /Names und /Kids) werden notiert, nicht repariert; nach 1000
    Zeilen steht eine Schlusszeile fuer den Rest. }
  TLandrixEInvoicePdfCollector = class(TObject)
  private
    FDoc: TLandrixEInvoicePdfDocument;
    FItems: TObjectList;
    FNameTreeIssues: TStringList;
    FNodeCount: Integer;
    FPreviousKey: TLandrixEInvoicePdfBytes;
    FHasPreviousKey: Boolean;
    FHasNameTree: Boolean;
    FHasAF: Boolean;
    FOccurrences: Integer;
    FLimitReached: Boolean;
    function GetCount: Integer;
    function GetItem(AIndex: Integer): TLandrixEInvoicePdfFileSpec;
    procedure Issue(const APath, AText: TLandrixEInvoiceString);
    procedure AddOccurrence(AValue: TLandrixEInvoicePdfObject; ARoute: TLandrixEInvoicePdfFileSpecRoute;
      const APath: TLandrixEInvoiceString; AIndex: Integer; const AKey: TLandrixEInvoiceString);
    procedure WalkNameTree(ANode: TLandrixEInvoicePdfObject; const APath: TLandrixEInvoiceString;
      ADepth: Integer; ARoot: Boolean; out ALeast, AGreatest: TLandrixEInvoicePdfBytes; out AHasKeys: Boolean);
  public
    constructor Create(ADoc: TLandrixEInvoicePdfDocument);
    destructor Destroy; override;
    { Collects anew; items and issues of an earlier call are cleared.
      DE: Sammelt neu; Eintraege und Probleme eines frueheren Aufrufs werden
      geleert. }
    procedure Collect;
    property Count: Integer read GetCount;
    property Items[AIndex: Integer]: TLandrixEInvoicePdfFileSpec read GetItem; default;
    { One line per problem: path, colon, text.
      DE: Eine Zeile je Problem: Pfad, Doppelpunkt, Text. }
    property NameTreeIssues: TStringList read FNameTreeIssues;
    { A limit was reached: not every file specification was read.
      DE: Eine Grenze wurde erreicht: nicht jede Dateispezifikation wurde
      gelesen. }
    property LimitReached: Boolean read FLimitReached;
    { The catalog has /Names /EmbeddedFiles, an /AF array.
      DE: Der Katalog hat /Names /EmbeddedFiles, ein Array /AF. }
    property HasNameTree: Boolean read FHasNameTree;
    property HasAF: Boolean read FHasAF;
  end;

implementation

uses
  SysUtils,
  LandrixXmlBase;

type

  { Growable byte buffer. }
  TPdfByteBuilder = record
    Data: TLandrixEInvoicePdfBytes;
    Len: Integer;
  end;

  EPdfInflate = class(Exception);

{ ASCII bytes as native string, without code page conversion. }
function AsciiToNative(const S: AnsiString): string;
var
  I: Integer;
begin
  Result := '';
  SetLength(Result, Length(S));
  for I := 1 to Length(S) do
    Result[I] := Char(Ord(S[I]));
end;

{ Decimal digits of V as ASCII bytes, without a code page conversion. }
function IntToAscii(V: Integer): AnsiString;
var
  S: string;
  I: Integer;
begin
  S := IntToStr(V);
  Result := '';
  SetLength(Result, Length(S));
  for I := 1 to Length(S) do
    Result[I] := AnsiChar(Ord(S[I]));
end;

function MinInt(A, B: Integer): Integer;
begin
  if A < B then
    Result := A
  else
    Result := B;
end;

{ Val of a number token, the same on every compiler. A token of the PDF
  number form ([sign] digits [. digits]) goes to Val without leading zeros
  and with at most 40 significant decimals (FPC refuses tokens over 255
  characters, Delphi 6 overflows on thousands of decimals); a fraction
  with more than 100 leading zeros goes as mantissa and exponent, one with
  400 or more is zero (below Double). More than 308 integer digits (beyond
  Double) and an exponent (PDF has none) are no number. Any other token
  goes to Val as it is.
  DE: Val eines Zahl-Tokens, auf jedem Compiler gleich. Ein Token der
  PDF-Zahlform geht ohne fuehrende Nullen und mit hoechstens 40
  signifikanten Nachkommastellen an Val; ein Bruch mit mehr als 100
  fuehrenden Nullen geht als Mantisse und Exponent, einer mit 400 oder
  mehr ist null. Mehr als 308 Vorkommastellen und ein Exponent sind keine
  Zahl. Jedes andere Token geht unveraendert an Val. }
procedure PdfVal(const ATok: AnsiString; out AValue: Double; out ACode: Integer);
var
  I, IntFrom, IntTo, FracFrom, FracTo, Zeros: Integer;
  Sign, Norm: AnsiString;
begin
  AValue := 0;
  for I := 1 to Length(ATok) do
    if (ATok[I] = 'e') or (ATok[I] = 'E') then
    begin
      ACode := 1;
      Exit;
    end;
  I := 1;
  Sign := '';
  if (I <= Length(ATok)) and ((ATok[I] = '+') or (ATok[I] = '-')) then
  begin
    Sign := Copy(ATok, 1, 1);
    Inc(I);
  end;
  while (I <= Length(ATok)) and (ATok[I] = '0') do
    Inc(I);
  IntFrom := I;
  while (I <= Length(ATok)) and (ATok[I] >= '0') and (ATok[I] <= '9') do
    Inc(I);
  IntTo := I;
  FracFrom := I;
  FracTo := I;
  if (I <= Length(ATok)) and (ATok[I] = '.') then
  begin
    Inc(I);
    FracFrom := I;
    while (I <= Length(ATok)) and (ATok[I] >= '0') and (ATok[I] <= '9') do
      Inc(I);
    FracTo := I;
  end;
  if (I <= Length(ATok)) or (Length(ATok) = Length(Sign)) or (ATok = Sign + '.') then
  begin
    { not of the number form: as before }
    Val(AsciiToNative(ATok), AValue, ACode);
    Exit;
  end;
  if IntTo - IntFrom > 308 then
  begin
    ACode := 1;
    Exit;
  end;
  Zeros := 0;
  if IntTo = IntFrom then
    while (FracFrom + Zeros < FracTo) and (ATok[FracFrom + Zeros] = '0') do
      Inc(Zeros);
  if FracFrom + Zeros = FracTo then
    Zeros := 0;
  if Zeros >= 400 then
  begin
    ACode := 0;
    Exit;
  end;
  if FracTo - FracFrom > Zeros + 40 then
    FracTo := FracFrom + Zeros + 40;
  if Zeros > 100 then
  begin
    Norm := Sign + '0.' + Copy(ATok, FracFrom + Zeros, FracTo - FracFrom - Zeros) + 'E-' +
      IntToAscii(Zeros);
    Val(AsciiToNative(Norm), AValue, ACode);
    Exit;
  end;
  Norm := Sign + Copy(ATok, IntFrom, IntTo - IntFrom);
  if IntTo = IntFrom then
    Norm := Norm + '0';
  if FracTo > FracFrom then
    Norm := Norm + '.' + Copy(ATok, FracFrom, FracTo - FracFrom);
  Val(AsciiToNative(Norm), AValue, ACode);
end;

{ Integer value of a token that Val reads as a number; False for other
  tokens and for values outside Integer. }
function TokenToInt(const ATok: AnsiString; out AValue: Integer): Boolean;
var
  D: Double;
  Code: Integer;
begin
  AValue := 0;
  Result := False;
  if ATok = '' then
    Exit;
  PdfVal(ATok, D, Code);
  if Code <> 0 then
    Exit;
  if (D > 2147483647.0) or (D < -2147483647.0) then
    Exit;
  AValue := Integer(Trunc(D));
  Result := True;
end;

{ The exact value of an integer token (optional sign, digits only) within
  Int64. }
function PdfIntText(const S: AnsiString; out AValue: Int64): Boolean;
var
  I: Integer;
  Neg: Boolean;
  D: Int64;
begin
  AValue := 0;
  Result := False;
  I := 1;
  Neg := False;
  if (Length(S) > 0) and ((S[1] = '+') or (S[1] = '-')) then
  begin
    Neg := S[1] = '-';
    Inc(I);
  end;
  if I > Length(S) then
    Exit;
  while I <= Length(S) do
  begin
    if (S[I] < '0') or (S[I] > '9') then
      Exit;
    D := Int64(Ord(S[I])) - Ord('0');
    if AValue > (High(Int64) - D) div 10 then
      Exit;
    AValue := AValue * 10 + D;
    Inc(I);
  end;
  if Neg then
    AValue := -AValue;
  Result := True;
end;

{ The generation of an object header as veraPDF reads it: an integer token
  narrowed to its low 32 bits; False for anything else (a real
  number, a word). }
function HeaderGenOf(const ATok: AnsiString; out AValue: Integer): Boolean;
var
  V: Int64;
begin
  AValue := 0;
  Result := PdfIntText(ATok, V);
  if not Result then
    Exit;
  V := V and $FFFFFFFF;
  if V >= $80000000 then
    V := V - $100000000;
  AValue := Integer(V);
end;

{ A letter: Val reads exponents (and FPC's Val Inf and NaN) as numbers,
  veraPDF does not. }
function HasNonNumberLetter(const S: AnsiString): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to Length(S) do
    if ((S[I] >= 'A') and (S[I] <= 'Z')) or ((S[I] >= 'a') and (S[I] <= 'z')) then
    begin
      Result := True;
      Exit;
    end;
end;

{ Like TokenToInt, for offsets. }
function TokenToInt64(const ATok: AnsiString; out AValue: Int64): Boolean;
var
  D: Double;
  Code: Integer;
begin
  AValue := 0;
  Result := False;
  if ATok = '' then
    Exit;
  PdfVal(ATok, D, Code);
  if Code <> 0 then
    Exit;
  if (D > 1.0e18) or (D < -1.0e18) then
    Exit;
  AValue := Trunc(D);
  Result := True;
end;

procedure BuilderGrow(var B: TPdfByteBuilder; ANeed: Integer);
var
  NewCap: Int64;
begin
  if Int64(B.Len) + ANeed <= Length(B.Data) then
    Exit;
  NewCap := Int64(Length(B.Data)) * 2;
  if NewCap < 4096 then
    NewCap := 4096;
  if NewCap < Int64(B.Len) + ANeed then
    NewCap := Int64(B.Len) + ANeed;
  { Callers stop at LandrixEInvoicePdfObjectMaxStreamSize; the cap keeps the
    doubling from overflowing Integer on the way there. }
  if NewCap > MaxInt then
    raise EOutOfMemory.Create('PDF stream buffer too large');
  SetLength(B.Data, Integer(NewCap));
end;

procedure BuilderAdd(var B: TPdfByteBuilder; const ASource: TLandrixEInvoicePdfBytes; AStart, ACount: Integer);
begin
  if ACount <= 0 then
    Exit;
  BuilderGrow(B, ACount);
  Move(ASource[AStart], B.Data[B.Len], ACount);
  Inc(B.Len, ACount);
end;

procedure BuilderAddByte(var B: TPdfByteBuilder; AValue: Byte);
begin
  BuilderGrow(B, 1);
  B.Data[B.Len] := AValue;
  Inc(B.Len);
end;

function BuilderDone(var B: TPdfByteBuilder): TLandrixEInvoicePdfBytes;
begin
  SetLength(B.Data, B.Len);
  Result := B.Data;
  B.Data := nil;
  B.Len := 0;
end;

//==============================================================================
// Byte helpers
//==============================================================================

function IsPdfWhite(B: Byte): Boolean;
begin
  Result := (B = 0) or (B = 9) or (B = 10) or (B = 12) or (B = 13) or (B = 32);
end;

function IsPdfDelim(B: Byte): Boolean;
begin
  case B of
    40, 41, 60, 62, 91, 93, 123, 125, 47, 37: Result := True; // ( ) < > [ ] { } / %
  else
    Result := False;
  end;
end;

function IsPdfRegular(B: Byte): Boolean;
begin
  Result := not IsPdfWhite(B) and not IsPdfDelim(B);
end;

{ True if ABuf holds AText at APos. }
function MatchAt(const ABuf: TLandrixEInvoicePdfBytes; APos: Integer; const AText: AnsiString): Boolean;
var
  I: Integer;
begin
  Result := False;
  if APos < 0 then
    Exit;
  if APos + Length(AText) > Length(ABuf) then
    Exit;
  for I := 1 to Length(AText) do
    if ABuf[APos + I - 1] <> Byte(AText[I]) then
      Exit;
  Result := True;
end;

{ First position of AText at or after AFrom; -1 if none. }
function IndexOfBytes(const ABuf: TLandrixEInvoicePdfBytes; const AText: AnsiString; AFrom: Integer): Integer;
var
  I, Last: Integer;
  First: Byte;
begin
  Result := -1;
  if AText = '' then
    Exit;
  Last := Integer(Length(ABuf)) - Length(AText);
  if AFrom < 0 then
    AFrom := 0;
  First := Byte(AText[1]);
  for I := AFrom to Last do
    if (ABuf[I] = First) and MatchAt(ABuf, I, AText) then
    begin
      Result := I;
      Exit;
    end;
end;

{ Last position of AText at or before AFrom; -1 if none. }
function LastIndexOfBytes(const ABuf: TLandrixEInvoicePdfBytes; const AText: AnsiString; AFrom: Integer): Integer;
var
  I: Integer;
begin
  Result := -1;
  if AText = '' then
    Exit;
  if AFrom > Length(ABuf) - Length(AText) then
    AFrom := Integer(Length(ABuf)) - Length(AText);
  for I := AFrom downto 0 do
    if MatchAt(ABuf, I, AText) then
    begin
      Result := I;
      Exit;
    end;
end;

function LandrixEInvoicePdfBytesToAnsi(const ABuf: TLandrixEInvoicePdfBytes; APos, ALen: Integer): AnsiString;
var
  I: Integer;
begin
  Result := '';
  if APos < 0 then
    APos := 0;
  if APos + ALen > Length(ABuf) then
    ALen := Integer(Length(ABuf)) - APos;
  if ALen <= 0 then
    Exit;
  SetLength(Result, ALen);
  for I := 0 to ALen - 1 do
    Result[I + 1] := AnsiChar(ABuf[APos + I]);
end;

{ ASCII text (PDF names, root elements) as invoice string, byte by byte. }
function AnsiToText(const S: AnsiString): TLandrixEInvoiceString;
var
  I: Integer;
begin
  Result := '';
  SetLength(Result, Length(S));
  for I := 1 to Length(S) do
    Result[I] := WideChar(Ord(S[I]));
end;

{ The line end that starts at APos. }
function EolAt(const ABuf: TLandrixEInvoicePdfBytes; APos: Integer): TLandrixEInvoicePdfEol;
begin
  Result := peo_None;
  if (APos < 0) or (APos >= Length(ABuf)) then
    Exit;
  if ABuf[APos] = 13 then
  begin
    if (APos + 1 < Length(ABuf)) and (ABuf[APos + 1] = 10) then
      Result := peo_CRLF
    else
      Result := peo_CR;
  end
  else if ABuf[APos] = 10 then
    Result := peo_LF;
end;

{ The line end that ends right before APos. }
function EolEndingAt(const ABuf: TLandrixEInvoicePdfBytes; APos: Integer): TLandrixEInvoicePdfEol;
begin
  Result := peo_None;
  if (APos < 1) or (APos > Length(ABuf)) then
    Exit;
  if ABuf[APos - 1] = 10 then
  begin
    if (APos >= 2) and (ABuf[APos - 2] = 13) then
      Result := peo_CRLF
    else
      Result := peo_LF;
  end
  else if ABuf[APos - 1] = 13 then
    Result := peo_CR;
end;

{ The line end right before the endstream at AEndPos that does not reach
  back before ALowest (the first byte after the data or after the keyword
  line). }
function EolBeforeEndstream(const ABuf: TLandrixEInvoicePdfBytes; AEndPos, ALowest: Integer): TLandrixEInvoicePdfEol;
begin
  Result := EolEndingAt(ABuf, AEndPos);
  if AEndPos - 1 < ALowest then
    Result := peo_None
  else if (Result = peo_CRLF) and (AEndPos - 2 < ALowest) then
    Result := peo_LF;
end;

{ A number as PDF writes it: optional sign, digits with at most one point,
  at least one digit (Val also takes hexadecimal and exponents). }
function IsPdfNumberText(const S: AnsiString): Boolean;
var
  I, Digits: Integer;
  Dot: Boolean;
begin
  Result := False;
  I := 1;
  if (Length(S) > 0) and ((S[1] = '+') or (S[1] = '-')) then
    Inc(I);
  Digits := 0;
  Dot := False;
  while I <= Length(S) do
  begin
    if (S[I] >= '0') and (S[I] <= '9') then
      Inc(Digits)
    else if (S[I] = '.') and not Dot then
      Dot := True
    else
      Exit;
    Inc(I);
  end;
  Result := Digits > 0;
end;

{ Only the digits 0 to 9, at least one. }
function IsPdfDigits(const S: AnsiString): Boolean;
var
  I: Integer;
begin
  Result := Length(S) > 0;
  for I := 1 to Length(S) do
    if (S[I] < '0') or (S[I] > '9') then
    begin
      Result := False;
      Exit;
    end;
end;

function HexVal(B: Byte): Integer;
begin
  case B of
    48..57: Result := B - 48;
    65..70: Result := B - 55;
    97..102: Result := B - 87;
  else
    Result := -1;
  end;
end;

//==============================================================================
// Inflate (RFC 1950 and 1951)
//==============================================================================

type
  TPdfCodeLengths = array[0..319] of Integer;

  TPdfHuffman = record
    Count: array[0..15] of Integer;
    Symbol: array[0..319] of Integer;
  end;

  TPdfInflater = class(TObject)
  private
    FSrc: TLandrixEInvoicePdfBytes;
    FPos: Integer;
    FBitBuf: Cardinal;
    FBitCnt: Integer;
    FOut: TLandrixEInvoicePdfBytes;
    FOutLen: Integer;
    FLimit: Integer;
    FTooBig: Boolean;
    FEnd: Integer;
    FEndOfData: Boolean;
    FBadHeader: Boolean;
    function Bits(N: Integer): Integer;
    procedure Grow(ANeed: Integer);
    function Decode(const H: TPdfHuffman): Integer;
    procedure Stored;
    procedure Codes(const ALenCode, ADistCode: TPdfHuffman);
    procedure FixedBlock;
    procedure DynamicBlock;
  public
    { Decodes ASrc from AStart. Returns the bytes decoded until the end of
      the last block or until the first error; AComplete tells which.
      ATooBig: the output would exceed ALimit (nothing is returned then). }
    function Run(const ASrc: TLandrixEInvoicePdfBytes; AStart: Integer; ARaw: Boolean; ALimit: Integer;
      out AOutput: TLandrixEInvoicePdfBytes; out AComplete, ATooBig: Boolean): Boolean;
    { After a complete run: the position right after the deflate data, -1
      otherwise. }
    property EndPos: Integer read FEnd;
    { After an incomplete run: the data ended before the last block did (no
      other error). }
    property EndOfData: Boolean read FEndOfData;
    { After a run that is not raw: fewer than two bytes or a zlib header that
      is not valid. }
    property BadHeader: Boolean read FBadHeader;
  end;

const
  PdfLenBase: array[0..28] of Integer = (3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31,
    35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258);
  PdfLenExtra: array[0..28] of Integer = (0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2,
    3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0);
  PdfDistBase: array[0..29] of Integer = (1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193,
    257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577);
  PdfDistExtra: array[0..29] of Integer = (0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6,
    7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13);
  PdfCodeLengthOrder: array[0..18] of Integer = (16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13,
    2, 14, 1, 15);

{ Canonical Huffman code from code lengths ALengths[AFirst..AFirst+ACount-1].
  Returns 0 for a complete code, > 0 for an incomplete one, < 0 for an
  over-subscribed one. }
function BuildHuffman(out H: TPdfHuffman; const ALengths: TPdfCodeLengths; AFirst, ACount: Integer): Integer;
var
  Len, Sym, Left: Integer;
  Offs: array[0..15] of Integer;
begin
  for Len := 0 to 15 do
    H.Count[Len] := 0;
  for Sym := 0 to ACount - 1 do
    Inc(H.Count[ALengths[AFirst + Sym]]);
  if H.Count[0] = ACount then
  begin
    Result := 0;
    Exit;
  end;
  Left := 1;
  for Len := 1 to 15 do
  begin
    Left := Left shl 1;
    Dec(Left, H.Count[Len]);
    if Left < 0 then
    begin
      Result := Left;
      Exit;
    end;
  end;
  Offs[0] := 0;
  Offs[1] := 0;
  for Len := 1 to 14 do
    Offs[Len + 1] := Offs[Len] + H.Count[Len];
  for Sym := 0 to ACount - 1 do
    if ALengths[AFirst + Sym] <> 0 then
    begin
      H.Symbol[Offs[ALengths[AFirst + Sym]]] := Sym;
      Inc(Offs[ALengths[AFirst + Sym]]);
    end;
  Result := Left;
end;

function TPdfInflater.Bits(N: Integer): Integer;
var
  V: Cardinal;
begin
  V := FBitBuf;
  while FBitCnt < N do
  begin
    if FPos >= Length(FSrc) then
    begin
      FEndOfData := True;
      raise EPdfInflate.Create('unexpected end of data');
    end;
    V := V or (Cardinal(FSrc[FPos]) shl FBitCnt);
    Inc(FPos);
    Inc(FBitCnt, 8);
  end;
  FBitBuf := V shr N;
  Dec(FBitCnt, N);
  Result := Integer(V and ((Cardinal(1) shl N) - 1));
end;

procedure TPdfInflater.Grow(ANeed: Integer);
var
  NewCap: Integer;
begin
  if FOutLen + ANeed <= Length(FOut) then
    Exit;
  if FOutLen + ANeed > FLimit then
  begin
    FTooBig := True;
    raise EPdfInflate.Create('size limit exceeded');
  end;
  NewCap := Integer(Length(FOut)) * 2;
  if NewCap < 65536 then
    NewCap := 65536;
  if NewCap < FOutLen + ANeed then
    NewCap := FOutLen + ANeed;
  if NewCap > FLimit then
    NewCap := FLimit;
  SetLength(FOut, NewCap);
end;

function TPdfInflater.Decode(const H: TPdfHuffman): Integer;
var
  Code, First, Count, Index, Len: Integer;
begin
  Code := 0;
  First := 0;
  Index := 0;
  for Len := 1 to 15 do
  begin
    Code := Code or Bits(1);
    Count := H.Count[Len];
    if Code - Count < First then
    begin
      Result := H.Symbol[Index + (Code - First)];
      Exit;
    end;
    Inc(Index, Count);
    Inc(First, Count);
    First := First shl 1;
    Code := Code shl 1;
  end;
  raise EPdfInflate.Create('invalid Huffman code');
end;

procedure TPdfInflater.Stored;
var
  Len, NLen, Avail: Integer;
begin
  FBitBuf := 0;
  FBitCnt := 0;
  if FPos + 4 > Length(FSrc) then
  begin
    FEndOfData := True;
    raise EPdfInflate.Create('unexpected end of data');
  end;
  Len := FSrc[FPos] or (FSrc[FPos + 1] shl 8);
  NLen := FSrc[FPos + 2] or (FSrc[FPos + 3] shl 8);
  Inc(FPos, 4);
  if Len <> (not NLen) and $FFFF then
    raise EPdfInflate.Create('invalid stored block length');
  Avail := Integer(Length(FSrc)) - FPos;
  if Avail > Len then
    Avail := Len;
  Grow(Avail);
  if Avail > 0 then
    Move(FSrc[FPos], FOut[FOutLen], Avail);
  Inc(FOutLen, Avail);
  Inc(FPos, Avail);
  if Avail < Len then
  begin
    FEndOfData := True;
    raise EPdfInflate.Create('unexpected end of data');
  end;
end;

procedure TPdfInflater.Codes(const ALenCode, ADistCode: TPdfHuffman);
var
  Sym, DistSym, Len, Dist, I: Integer;
begin
  repeat
    Sym := Decode(ALenCode);
    if Sym < 256 then
    begin
      Grow(1);
      FOut[FOutLen] := Byte(Sym);
      Inc(FOutLen);
    end
    else if Sym > 256 then
    begin
      Dec(Sym, 257);
      if Sym >= 29 then
        raise EPdfInflate.Create('invalid length symbol');
      Len := PdfLenBase[Sym] + Bits(PdfLenExtra[Sym]);
      DistSym := Decode(ADistCode);
      if DistSym >= 30 then
        raise EPdfInflate.Create('invalid distance symbol');
      Dist := PdfDistBase[DistSym] + Bits(PdfDistExtra[DistSym]);
      if Dist > FOutLen then
        raise EPdfInflate.Create('distance too far back');
      Grow(Len);
      for I := 1 to Len do
      begin
        FOut[FOutLen] := FOut[FOutLen - Dist];
        Inc(FOutLen);
      end;
      Sym := 0;
    end;
  until Sym = 256;
end;

procedure TPdfInflater.FixedBlock;
var
  Lengths: TPdfCodeLengths;
  LenCode, DistCode: TPdfHuffman;
  I: Integer;
begin
  for I := 0 to 143 do
    Lengths[I] := 8;
  for I := 144 to 255 do
    Lengths[I] := 9;
  for I := 256 to 279 do
    Lengths[I] := 7;
  for I := 280 to 287 do
    Lengths[I] := 8;
  BuildHuffman(LenCode, Lengths, 0, 288);
  for I := 0 to 29 do
    Lengths[I] := 5;
  BuildHuffman(DistCode, Lengths, 0, 30);
  Codes(LenCode, DistCode);
end;

procedure TPdfInflater.DynamicBlock;
var
  Lengths: TPdfCodeLengths;
  LenCode, DistCode: TPdfHuffman;
  NLen, NDist, NCode, I, Sym, Len, Err: Integer;
begin
  NLen := Bits(5) + 257;
  NDist := Bits(5) + 1;
  NCode := Bits(4) + 4;
  if (NLen > 286) or (NDist > 30) then
    raise EPdfInflate.Create('invalid code counts');
  for I := 0 to 18 do
    Lengths[I] := 0;
  for I := 0 to NCode - 1 do
    Lengths[PdfCodeLengthOrder[I]] := Bits(3);
  if BuildHuffman(LenCode, Lengths, 0, 19) <> 0 then
    raise EPdfInflate.Create('invalid code length code');
  I := 0;
  while I < NLen + NDist do
  begin
    Sym := Decode(LenCode);
    if Sym < 16 then
    begin
      Lengths[I] := Sym;
      Inc(I);
    end
    else
    begin
      Len := 0;
      if Sym = 16 then
      begin
        if I = 0 then
          raise EPdfInflate.Create('repeat without length');
        Len := Lengths[I - 1];
        Sym := 3 + Bits(2);
      end
      else if Sym = 17 then
        Sym := 3 + Bits(3)
      else
        Sym := 11 + Bits(7);
      if I + Sym > NLen + NDist then
        raise EPdfInflate.Create('too many code lengths');
      while Sym > 0 do
      begin
        Lengths[I] := Len;
        Inc(I);
        Dec(Sym);
      end;
    end;
  end;
  if Lengths[256] = 0 then
    raise EPdfInflate.Create('no end-of-block code');
  { An incomplete code is allowed only for a single code of length 1. }
  Err := BuildHuffman(LenCode, Lengths, 0, NLen);
  if (Err < 0) or ((Err > 0) and (NLen <> LenCode.Count[0] + LenCode.Count[1])) then
    raise EPdfInflate.Create('invalid literal/length code');
  Err := BuildHuffman(DistCode, Lengths, NLen, NDist);
  if (Err < 0) or ((Err > 0) and (NDist <> DistCode.Count[0] + DistCode.Count[1])) then
    raise EPdfInflate.Create('invalid distance code');
  Codes(LenCode, DistCode);
end;

function TPdfInflater.Run(const ASrc: TLandrixEInvoicePdfBytes; AStart: Integer; ARaw: Boolean; ALimit: Integer;
  out AOutput: TLandrixEInvoicePdfBytes; out AComplete, ATooBig: Boolean): Boolean;
var
  Cmf, Flg, Last: Integer;
begin
  FSrc := ASrc;
  FPos := AStart;
  FBitBuf := 0;
  FBitCnt := 0;
  FOut := nil;
  FOutLen := 0;
  FLimit := ALimit;
  FTooBig := False;
  FEnd := -1;
  FEndOfData := False;
  FBadHeader := False;
  AComplete := False;
  try
    if not ARaw then
    begin
      if FPos + 2 > Length(FSrc) then
      begin
        FBadHeader := True;
        raise EPdfInflate.Create('no zlib header');
      end;
      Cmf := FSrc[FPos];
      Flg := FSrc[FPos + 1];
      if ((Cmf and $0F) <> 8) or ((Cmf shr 4) > 7) or (((Cmf shl 8) + Flg) mod 31 <> 0) or
        ((Flg and $20) <> 0) then
      begin
        FBadHeader := True;
        raise EPdfInflate.Create('invalid zlib header');
      end;
      Inc(FPos, 2);
    end;
    repeat
      Last := Bits(1);
      case Bits(2) of
        0: Stored;
        1: FixedBlock;
        2: DynamicBlock;
      else
        raise EPdfInflate.Create('invalid block type');
      end;
    until Last = 1;
    AComplete := True;
    { the bit reader never holds a whole byte ahead }
    FEnd := FPos;
  except
    on EPdfInflate do
      ;
  end;
  ATooBig := FTooBig;
  if FTooBig then
    FOutLen := 0;
  SetLength(FOut, FOutLen);
  AOutput := FOut;
  FOut := nil;
  FSrc := nil;
  Result := not FTooBig and (AComplete or (FOutLen > 0));
end;

//==============================================================================
// Stream filters
//==============================================================================

{ FlateDecode. Tolerances (decision 1.7): output that ends early because
  the data is truncated or damaged is kept as decoded so far, as long as it
  is not empty; streams without zlib header (raw deflate) and with leading
  white space are accepted. An output above the size limit fails, it is
  never cut.
  DE: FlateDecode. Toleranzen (Entscheidung 1.7): Eine Ausgabe, die wegen
  abgeschnittener oder beschaedigter Daten vorzeitig endet, wird bis dahin
  uebernommen, sofern sie nicht leer ist; Stroeme ohne zlib-Kopf (rohes
  Deflate) und mit fuehrendem Leerraum werden angenommen. Eine Ausgabe ueber
  der Groessengrenze scheitert, sie wird nie abgeschnitten. }
function FilterFlate(const ASrc: TLandrixEInvoicePdfBytes; out ADst: TLandrixEInvoicePdfBytes; out ATooBig: Boolean): Boolean;
var
  Inflater: TPdfInflater;
  Complete: Boolean;
  Start: Integer;
begin
  ADst := nil;
  ATooBig := False;
  Inflater := TPdfInflater.Create;
  try
    Start := 0;
    while True do
    begin
      Result := Inflater.Run(ASrc, Start, False, LandrixEInvoicePdfObjectMaxStreamSize, ADst, Complete, ATooBig);
      if Result or ATooBig then
        Exit;
      Result := Inflater.Run(ASrc, Start, True, LandrixEInvoicePdfObjectMaxStreamSize, ADst, Complete, ATooBig);
      if Result or ATooBig then
        Exit;
      if Start > 0 then
        Exit;
      while (Start < Length(ASrc)) and IsPdfWhite(ASrc[Start]) do
        Inc(Start);
      if (Start = 0) or (Start >= Length(ASrc)) then
        Exit;
    end;
  finally
    Inflater.Free;
  end;
end;

{ AShort: data that ends early and a check value of fewer than four bytes
  are accepted (LandrixEInvoicePdfInflateContent).
  DE: AShort: Daten, die vorzeitig enden, und eine Pruefsumme mit weniger
  als vier Bytes werden angenommen (LandrixEInvoicePdfInflateContent). }
function InflateZlib(const ASrc: TLandrixEInvoicePdfBytes; AShort: Boolean; out ADst: TLandrixEInvoicePdfBytes): Boolean;
var
  Inflater: TPdfInflater;
  Complete, TooBig, Ended: Boolean;
  I, E: Integer;
  A, B: Cardinal;
begin
  Result := False;
  Inflater := TPdfInflater.Create;
  try
    Inflater.Run(ASrc, 0, False, LandrixEInvoicePdfObjectMaxStreamSize, ADst, Complete, TooBig);
    Ended := Inflater.EndOfData;
    E := Inflater.EndPos;
  finally
    Inflater.Free;
  end;
  if TooBig then
    Exit;
  if not Complete then
  begin
    { a missing header is no end of data }
    Result := AShort and Ended;
    Exit;
  end;
  if E < 0 then
    Exit;
  if E + 4 > Length(ASrc) then
  begin
    Result := AShort;
    Exit;
  end;
  A := 1;
  B := 0;
  for I := 0 to Integer(Length(ADst)) - 1 do
  begin
    A := (A + ADst[I]) mod 65521;
    B := (B + A) mod 65521;
  end;
  Result := ((B shr 8) and $FF = ASrc[E]) and (B and $FF = ASrc[E + 1]) and ((A shr 8) and $FF = ASrc[E + 2]) and
    (A and $FF = ASrc[E + 3]);
end;

function LandrixEInvoicePdfInflateStrict(const ASrc: TLandrixEInvoicePdfBytes; out ADst: TLandrixEInvoicePdfBytes): Boolean;
begin
  Result := InflateZlib(ASrc, False, ADst);
end;

function LandrixEInvoicePdfInflateContent(const ASrc: TLandrixEInvoicePdfBytes; out ADst: TLandrixEInvoicePdfBytes): Boolean;
begin
  Result := InflateZlib(ASrc, True, ADst);
end;

function LandrixEInvoicePdfInflateNothing(const ASrc: TLandrixEInvoicePdfBytes): Boolean;
var
  Inflater: TPdfInflater;
  Dst: TLandrixEInvoicePdfBytes;
  Complete, TooBig: Boolean;
begin
  Inflater := TPdfInflater.Create;
  try
    Inflater.Run(ASrc, 0, False, LandrixEInvoicePdfObjectMaxStreamSize, Dst, Complete, TooBig);
    Result := Inflater.BadHeader or (not Complete and Inflater.EndOfData and (Length(Dst) = 0));
  finally
    Inflater.Free;
  end;
end;

{ UTF-16 code units of the first ACount bytes decoded as UTF-8 the way
  veraPDF does it: a well-formed sequence gives one unit (two above U+FFFF); a run of
  malformed bytes gives at least one replacement character per four bytes
  (ALo) and at most one per byte (AHi); the count is not decided. }
procedure Utf8Units(const ABytes: TLandrixEInvoicePdfBytes; ACount: Integer; out ALo, AHi: Integer);
var
  I, J, Need, Run: Integer;
  C, Lo2, Hi2, X: Byte;
  Ok: Boolean;
begin
  ALo := 0;
  AHi := 0;
  Run := 0;
  I := 0;
  while I < ACount do
  begin
    C := ABytes[I];
    Need := 0;
    Lo2 := $80;
    Hi2 := $BF;
    if C < $80 then
      Need := -1
    else if (C >= $C2) and (C <= $DF) then
      Need := 1
    else if C = $E0 then
    begin
      Need := 2;
      Lo2 := $A0;
    end
    else if ((C >= $E1) and (C <= $EC)) or (C = $EE) or (C = $EF) then
      Need := 2
    else if C = $ED then
    begin
      Need := 2;
      Hi2 := $9F;
    end
    else if C = $F0 then
    begin
      Need := 3;
      Lo2 := $90;
    end
    else if (C >= $F1) and (C <= $F3) then
      Need := 3
    else if C = $F4 then
    begin
      Need := 3;
      Hi2 := $8F;
    end;
    if Need < 0 then
    begin
      { ASCII ends a malformed run }
      Inc(ALo, (Run + 3) div 4);
      Run := 0;
      Inc(ALo);
      Inc(AHi);
      Inc(I);
      Continue;
    end;
    if Need = 0 then
    begin
      { a byte that cannot start a sequence }
      Inc(Run);
      Inc(AHi);
      Inc(I);
      Continue;
    end;
    J := 1;
    while (J <= Need) and (I + J < ACount) do
    begin
      X := ABytes[I + J];
      if J = 1 then
        Ok := (X >= Lo2) and (X <= Hi2)
      else
        Ok := (X >= $80) and (X <= $BF);
      if not Ok then
        Break;
      Inc(J);
    end;
    if J > Need then
    begin
      Inc(ALo, (Run + 3) div 4);
      Run := 0;
      if Need = 3 then
      begin
        Inc(ALo, 2);
        Inc(AHi, 2);
      end
      else
      begin
        Inc(ALo);
        Inc(AHi);
      end;
      Inc(I, Need + 1);
    end
    else
    begin
      Inc(Run, J);
      Inc(AHi, J);
      Inc(I, J);
    end;
  end;
  Inc(ALo, (Run + 3) div 4);
end;

procedure LandrixEInvoicePdfStringLength(const ABytes: TLandrixEInvoicePdfBytes; ACrLf: Integer;
  ALiteral: Boolean; out ALo, AHi: Integer);
var
  N, Lo, Hi: Integer;
begin
  N := Integer(Length(ABytes));
  Utf8Units(ABytes, N, ALo, AHi);
  if ALiteral and (N > 65535) then
  begin
    { a literal string may be kept only up to 65535 or 65536 bytes }
    Utf8Units(ABytes, 65535, Lo, Hi);
    if Lo < ALo then
      ALo := Lo;
    Utf8Units(ABytes, 65536, Lo, Hi);
    if Hi > AHi then
      AHi := Hi;
  end;
  Dec(ALo, ACrLf);
  if ALo < 0 then
    ALo := 0;
end;

function FilterASCIIHex(const ASrc: TLandrixEInvoicePdfBytes; out ADst: TLandrixEInvoicePdfBytes): Boolean;
var
  I, N, Hi, V: Integer;
begin
  ADst := nil;
  SetLength(ADst, (Length(ASrc) div 2) + 1);
  N := 0;
  Hi := -1;
  for I := 0 to Integer(Length(ASrc)) - 1 do
  begin
    if ASrc[I] = Ord('>') then
      Break;
    V := HexVal(ASrc[I]);
    if V < 0 then
      Continue;
    if Hi < 0 then
      Hi := V
    else
    begin
      ADst[N] := Byte((Hi shl 4) or V);
      Inc(N);
      Hi := -1;
    end;
  end;
  if Hi >= 0 then
  begin
    ADst[N] := Byte(Hi shl 4);
    Inc(N);
  end;
  SetLength(ADst, N);
  Result := True;
end;

procedure PutTuple(var B: TPdfByteBuilder; ATuple: Int64; ACount: Integer);
var
  I: Integer;
begin
  for I := 0 to ACount - 1 do
    BuilderAddByte(B, Byte((ATuple shr (24 - 8 * I)) and $FF));
end;

function FilterASCII85(const ASrc: TLandrixEInvoicePdfBytes; out ADst: TLandrixEInvoicePdfBytes; out ATooBig: Boolean): Boolean;
var
  I, Cnt, K: Integer;
  Tuple: Int64;
  B: Byte;
  Output: TPdfByteBuilder;
begin
  Result := False;
  ATooBig := False;
  ADst := nil;
  Output.Data := nil;
  Output.Len := 0;
  I := 0;
  if (Length(ASrc) >= 2) and (ASrc[0] = Ord('<')) and (ASrc[1] = Ord('~')) then
    I := 2;
  Tuple := 0;
  Cnt := 0;
  while I < Length(ASrc) do
  begin
    B := ASrc[I];
    Inc(I);
    if IsPdfWhite(B) then
      Continue;
    if B = Ord('~') then
      Break;
    if B = Ord('z') then
    begin
      if Cnt <> 0 then
        Exit;
      PutTuple(Output, 0, 4);
      if Output.Len > LandrixEInvoicePdfObjectMaxStreamSize then
      begin
        ATooBig := True;
        Exit;
      end;
      Continue;
    end;
    if (B < Ord('!')) or (B > Ord('u')) then
      Continue;
    Tuple := Tuple * 85 + (Int64(B) - Ord('!'));
    Inc(Cnt);
    if Cnt = 5 then
    begin
      { A group above 2^32 - 1 is invalid. }
      if Tuple > $FFFFFFFF then
        Exit;
      PutTuple(Output, Tuple, 4);
      Tuple := 0;
      Cnt := 0;
    end;
    if Output.Len > LandrixEInvoicePdfObjectMaxStreamSize then
    begin
      ATooBig := True;
      Exit;
    end;
  end;
  if Cnt > 1 then
  begin
    for K := Cnt to 4 do
      Tuple := Tuple * 85 + 84;
    if Tuple > $FFFFFFFF then
      Exit;
    PutTuple(Output, Tuple, Cnt - 1);
    if Output.Len > LandrixEInvoicePdfObjectMaxStreamSize then
    begin
      ATooBig := True;
      Exit;
    end;
  end;
  ADst := BuilderDone(Output);
  Result := True;
end;

function FilterRunLength(const ASrc: TLandrixEInvoicePdfBytes; out ADst: TLandrixEInvoicePdfBytes; out ATooBig: Boolean): Boolean;
var
  I, J, Len: Integer;
  B: Byte;
  Output: TPdfByteBuilder;
begin
  Result := False;
  ATooBig := False;
  ADst := nil;
  Output.Data := nil;
  Output.Len := 0;
  I := 0;
  while I < Length(ASrc) do
  begin
    Len := ASrc[I];
    Inc(I);
    if Len = 128 then
      Break;
    if Len < 128 then
    begin
      if I + Len + 1 > Length(ASrc) then
        Len := Integer(Length(ASrc)) - I - 1;
      if Len < 0 then
        Break;
      BuilderAdd(Output, ASrc, I, Len + 1);
      Inc(I, Len + 1);
    end
    else
    begin
      if I >= Length(ASrc) then
        Break;
      B := ASrc[I];
      Inc(I);
      for J := 0 to 256 - Len do
        BuilderAddByte(Output, B);
    end;
    if Output.Len > LandrixEInvoicePdfObjectMaxStreamSize then
    begin
      ATooBig := True;
      Exit;
    end;
  end;
  ADst := BuilderDone(Output);
  Result := True;
end;

type
  TPdfLzwEntry = record
    Prev: Integer;
    Ch: Byte;
    Len: Integer;
  end;

  TPdfLzwDict = array[0..4095] of TPdfLzwEntry;

{ Byte sequence of ACode, built backwards. }
function LzwExpand(const ADict: TPdfLzwDict; ANext, ACode: Integer; out ASeq: TLandrixEInvoicePdfBytes): Boolean;
var
  N, P: Integer;
begin
  Result := False;
  ASeq := nil;
  if (ACode < 0) or (ACode >= ANext) or (ADict[ACode].Len <= 0) then
    Exit;
  N := ADict[ACode].Len;
  SetLength(ASeq, N);
  P := ACode;
  while (N > 0) and (P >= 0) do
  begin
    Dec(N);
    ASeq[N] := ADict[P].Ch;
    P := ADict[P].Prev;
  end;
  Result := True;
end;

{ LZW as in the PDF specification; EarlyChange 1 is the normal case. }
function FilterLZW(const ASrc: TLandrixEInvoicePdfBytes; AEarlyChange: Integer; out ADst: TLandrixEInvoicePdfBytes;
  out ATooBig: Boolean): Boolean;
var
  Dict: TPdfLzwDict;
  Next, CodeLen, PrevCode, Code, K, D, SrcPos, BitCnt: Integer;
  BitBuf: Cardinal;
  Seq: TLandrixEInvoicePdfBytes;
  Output: TPdfByteBuilder;
begin
  Result := False;
  ATooBig := False;
  ADst := nil;
  Output.Data := nil;
  Output.Len := 0;
  for D := 0 to 4095 do
  begin
    Dict[D].Prev := -1;
    Dict[D].Ch := Byte(D and $FF);
    if D < 256 then
      Dict[D].Len := 1
    else
      Dict[D].Len := 0;
  end;
  Next := 258;
  CodeLen := 9;
  PrevCode := -1;
  BitBuf := 0;
  BitCnt := 0;
  SrcPos := 0;
  while True do
  begin
    while (BitCnt < CodeLen) and (SrcPos < Length(ASrc)) do
    begin
      BitBuf := ((BitBuf and $00FFFFFF) shl 8) or ASrc[SrcPos];
      Inc(SrcPos);
      Inc(BitCnt, 8);
    end;
    if BitCnt < CodeLen then
      Break;
    Code := Integer((BitBuf shr (BitCnt - CodeLen)) and ((Cardinal(1) shl CodeLen) - 1));
    Dec(BitCnt, CodeLen);
    if Code = 256 then
    begin
      Next := 258;
      CodeLen := 9;
      PrevCode := -1;
      Continue;
    end;
    if Code = 257 then
      Break;
    if PrevCode < 0 then
    begin
      if not LzwExpand(Dict, Next, Code, Seq) then
        Break;
      BuilderAdd(Output, Seq, 0, Integer(Length(Seq)));
      PrevCode := Code;
    end
    else
    begin
      if Code < Next then
      begin
        if not LzwExpand(Dict, Next, Code, Seq) then
          Break;
      end
      else if Code > Next then
        { A code beyond the next free entry is damaged data. }
        Break
      else
      begin
        { KwKwK case }
        if not LzwExpand(Dict, Next, PrevCode, Seq) then
          Break;
        K := Integer(Length(Seq));
        SetLength(Seq, K + 1);
        Seq[K] := Seq[0];
      end;
      if Next < 4096 then
      begin
        Dict[Next].Prev := PrevCode;
        Dict[Next].Ch := Seq[0];
        Dict[Next].Len := Dict[PrevCode].Len + 1;
        Inc(Next);
      end;
      BuilderAdd(Output, Seq, 0, Integer(Length(Seq)));
      PrevCode := Code;
    end;
    if Output.Len > LandrixEInvoicePdfObjectMaxStreamSize then
    begin
      ATooBig := True;
      Exit;
    end;
    if (Next + AEarlyChange >= 512) and (CodeLen = 9) then
      CodeLen := 10
    else if (Next + AEarlyChange >= 1024) and (CodeLen = 10) then
      CodeLen := 11
    else if (Next + AEarlyChange >= 2048) and (CodeLen = 11) then
      CodeLen := 12;
  end;
  if Output.Len > 0 then
  begin
    ADst := BuilderDone(Output);
    Result := True;
  end;
end;

{ PNG and TIFF predictors after /DecodeParms. The parameters come from the
  file: they are checked in Int64 against the data length, so a value such
  as /Columns 200000000 cannot request huge row buffers. }
function ApplyPredictor(const ASrc: TLandrixEInvoicePdfBytes; APredictor, AColors, ABpc, AColumns: Integer;
  out ADst: TLandrixEInvoicePdfBytes): Boolean;
var
  Bpp, RowLen, Rows, R, I, Ft, A, B, C, P, Pa, Pb, Pc: Integer;
  RowLen64: Int64;
  Prior, Cur: TLandrixEInvoicePdfBytes;
  Output: TPdfByteBuilder;
begin
  Result := False;
  ADst := nil;
  if APredictor < 2 then
  begin
    ADst := ASrc;
    Result := True;
    Exit;
  end;
  { 2 is TIFF, 10 to 15 are PNG; anything else is no predictor of ISO
    32000-1, Table 8, and must not pass as PNG }
  if (APredictor > 2) and (APredictor < 10) then
    Exit;
  if (AColors <= 0) or (ABpc <= 0) or (AColumns <= 0) then
    Exit;
  if (AColors > 32) or (ABpc > 32) or (AColumns > LandrixEInvoicePdfObjectMaxStreamSize) then
    Exit;
  RowLen64 := ((Int64(AColors) * ABpc * AColumns) + 7) div 8;
  if (RowLen64 <= 0) or (RowLen64 > Length(ASrc)) then
    Exit;
  Bpp := (AColors * ABpc) div 8;
  if Bpp < 1 then
    Bpp := 1;
  RowLen := Integer(RowLen64);

  if APredictor = 2 then
  begin
    { TIFF predictor, only the common 8-bit case; other depths fail
      instead of passing undecoded bytes on }
    if ABpc <> 8 then
      Exit;
    ADst := Copy(ASrc, 0, Length(ASrc));
    Rows := Integer(Length(ADst)) div RowLen;
    for R := 0 to Rows - 1 do
      for I := Bpp to RowLen - 1 do
        ADst[R * RowLen + I] := Byte((ADst[R * RowLen + I] + ADst[R * RowLen + I - Bpp]) and $FF);
    Result := True;
    Exit;
  end;

  { PNG predictors: every row starts with a filter type byte }
  Prior := nil;
  Cur := nil;
  SetLength(Prior, RowLen);
  SetLength(Cur, RowLen);
  FillChar(Prior[0], RowLen, 0);
  Output.Data := nil;
  Output.Len := 0;
  I := 0;
  while I + 1 <= Length(ASrc) - 1 do
  begin
    Ft := ASrc[I];
    Inc(I);
    if I + RowLen > Length(ASrc) then
      Break;
    Move(ASrc[I], Cur[0], RowLen);
    Inc(I, RowLen);
    case Ft of
      0: ;
      1:
        for R := Bpp to RowLen - 1 do
          Cur[R] := Byte((Cur[R] + Cur[R - Bpp]) and $FF);
      2:
        for R := 0 to RowLen - 1 do
          Cur[R] := Byte((Cur[R] + Prior[R]) and $FF);
      3:
        for R := 0 to RowLen - 1 do
        begin
          if R >= Bpp then
            A := Cur[R - Bpp]
          else
            A := 0;
          Cur[R] := Byte((Cur[R] + ((A + Prior[R]) div 2)) and $FF);
        end;
      4:
        for R := 0 to RowLen - 1 do
        begin
          if R >= Bpp then
            A := Cur[R - Bpp]
          else
            A := 0;
          B := Prior[R];
          if R >= Bpp then
            C := Prior[R - Bpp]
          else
            C := 0;
          P := A + B - C;
          Pa := Abs(P - A);
          Pb := Abs(P - B);
          Pc := Abs(P - C);
          if (Pa <= Pb) and (Pa <= Pc) then
            Cur[R] := Byte((Cur[R] + A) and $FF)
          else if Pb <= Pc then
            Cur[R] := Byte((Cur[R] + B) and $FF)
          else
            Cur[R] := Byte((Cur[R] + C) and $FF);
        end;
    else
      Break;
    end;
    BuilderAdd(Output, Cur, 0, RowLen);
    Move(Cur[0], Prior[0], RowLen);
  end;
  ADst := BuilderDone(Output);
  Result := True;
end;

//==============================================================================
// MD5 and RC4 for the standard security handler
//
// Both only recompute the key that older PDF files prescribe; neither
// protects data here.
//==============================================================================

{ MD5 computes modulo 2^32. }
{$IFOPT Q+}{$DEFINE LANDRIXEINVOICE_PDF_RESTORE_Q}{$Q-}{$ENDIF}
{$IFOPT R+}{$DEFINE LANDRIXEINVOICE_PDF_RESTORE_R}{$R-}{$ENDIF}

type
  TPdfMd5Context = record
    State: array[0..3] of Cardinal;
    Buffer: array[0..63] of Byte;
    BufLen: Integer;
    TotalBytes: Int64;
  end;

const
  PdfMd5K: array[0..63] of Cardinal = (
    $D76AA478, $E8C7B756, $242070DB, $C1BDCEEE,
    $F57C0FAF, $4787C62A, $A8304613, $FD469501,
    $698098D8, $8B44F7AF, $FFFF5BB1, $895CD7BE,
    $6B901122, $FD987193, $A679438E, $49B40821,
    $F61E2562, $C040B340, $265E5A51, $E9B6C7AA,
    $D62F105D, $02441453, $D8A1E681, $E7D3FBC8,
    $21E1CDE6, $C33707D6, $F4D50D87, $455A14ED,
    $A9E3E905, $FCEFA3F8, $676F02D9, $8D2A4C8A,
    $FFFA3942, $8771F681, $6D9D6122, $FDE5380C,
    $A4BEEA44, $4BDECFA9, $F6BB4B60, $BEBFBC70,
    $289B7EC6, $EAA127FA, $D4EF3085, $04881D05,
    $D9D4D039, $E6DB99E5, $1FA27CF8, $C4AC5665,
    $F4292244, $432AFF97, $AB9423A7, $FC93A039,
    $655B59C3, $8F0CCC92, $FFEFF47D, $85845DD1,
    $6FA87E4F, $FE2CE6E0, $A3014314, $4E0811A1,
    $F7537E82, $BD3AF235, $2AD7D2BB, $EB86D391);

  { Padding string of ISO 32000-1, 7.6.3.3; an empty user password is
    exactly these 32 bytes.
    DE: Fuellzeichenfolge aus ISO 32000-1, 7.6.3.3; ein leeres
    Benutzerpasswort besteht genau aus diesen 32 Bytes. }
  PdfPasswordPad: array[0..31] of Byte = (
    $28, $BF, $4E, $5E, $4E, $75, $8A, $41, $64, $00, $4E, $56, $FF, $FA, $01, $08,
    $2E, $2E, $00, $B6, $D0, $68, $3E, $80, $2F, $0C, $A9, $FE, $64, $53, $69, $7A);

  PdfMd5S: array[0..63] of Byte = (
    7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
    5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
    4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
    6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21);

procedure PdfMd5Transform(var AState: array of Cardinal; const ABlock: array of Byte; AOfs: Integer);
var
  M: array[0..15] of Cardinal;
  A, B, C, D, F, Tmp: Cardinal;
  I, G, S: Integer;
begin
  for I := 0 to 15 do
    M[I] := Cardinal(ABlock[AOfs + I * 4]) or
      (Cardinal(ABlock[AOfs + I * 4 + 1]) shl 8) or
      (Cardinal(ABlock[AOfs + I * 4 + 2]) shl 16) or
      (Cardinal(ABlock[AOfs + I * 4 + 3]) shl 24);
  A := AState[0];
  B := AState[1];
  C := AState[2];
  D := AState[3];
  for I := 0 to 63 do
  begin
    if I < 16 then
    begin
      F := (B and C) or ((not B) and D);
      G := I;
    end
    else if I < 32 then
    begin
      F := (D and B) or ((not D) and C);
      G := (5 * I + 1) and 15;
    end
    else if I < 48 then
    begin
      F := B xor C xor D;
      G := (3 * I + 5) and 15;
    end
    else
    begin
      F := C xor (B or (not D));
      G := (7 * I) and 15;
    end;
    Tmp := D;
    D := C;
    C := B;
    F := F + A + PdfMd5K[I] + M[G];
    S := PdfMd5S[I];
    B := B + ((F shl S) or (F shr (32 - S)));
    A := Tmp;
  end;
  AState[0] := AState[0] + A;
  AState[1] := AState[1] + B;
  AState[2] := AState[2] + C;
  AState[3] := AState[3] + D;
end;

procedure PdfMd5Init(out ACtx: TPdfMd5Context);
begin
  ACtx.State[0] := $67452301;
  ACtx.State[1] := $EFCDAB89;
  ACtx.State[2] := $98BADCFE;
  ACtx.State[3] := $10325476;
  ACtx.BufLen := 0;
  ACtx.TotalBytes := 0;
end;

procedure PdfMd5Update(var ACtx: TPdfMd5Context; const AData: TLandrixEInvoicePdfBytes; AOfs, ALen: Integer);
var
  Take, Pos: Integer;
begin
  if ALen <= 0 then
    Exit;
  if AOfs < 0 then
    Exit;
  if AOfs + ALen > Length(AData) then
    Exit;
  Inc(ACtx.TotalBytes, ALen);
  Pos := AOfs;
  if ACtx.BufLen > 0 then
  begin
    Take := 64 - ACtx.BufLen;
    if Take > ALen then
      Take := ALen;
    Move(AData[Pos], ACtx.Buffer[ACtx.BufLen], Take);
    Inc(ACtx.BufLen, Take);
    Inc(Pos, Take);
    Dec(ALen, Take);
    if ACtx.BufLen = 64 then
    begin
      PdfMd5Transform(ACtx.State, ACtx.Buffer, 0);
      ACtx.BufLen := 0;
    end;
  end;
  while ALen >= 64 do
  begin
    PdfMd5Transform(ACtx.State, AData, Pos);
    Inc(Pos, 64);
    Dec(ALen, 64);
  end;
  if ALen > 0 then
  begin
    Move(AData[Pos], ACtx.Buffer[0], ALen);
    ACtx.BufLen := ALen;
  end;
end;

procedure PdfMd5Final(var ACtx: TPdfMd5Context; out ADigest: TLandrixEInvoicePdfBytes);
var
  BitLen: Int64;
  PadLen, I: Integer;
  Tail: TLandrixEInvoicePdfBytes;
begin
  ADigest := nil;
  Tail := nil;
  BitLen := ACtx.TotalBytes * 8;
  PadLen := 56 - (ACtx.BufLen mod 64);
  if PadLen <= 0 then
    Inc(PadLen, 64);
  SetLength(Tail, PadLen + 8);
  FillChar(Tail[0], Length(Tail), 0);
  Tail[0] := $80;
  for I := 0 to 7 do
    Tail[PadLen + I] := Byte((BitLen shr (8 * I)) and $FF);
  PdfMd5Update(ACtx, Tail, 0, Integer(Length(Tail)));
  SetLength(ADigest, 16);
  for I := 0 to 3 do
  begin
    ADigest[I * 4] := Byte(ACtx.State[I] and $FF);
    ADigest[I * 4 + 1] := Byte((ACtx.State[I] shr 8) and $FF);
    ADigest[I * 4 + 2] := Byte((ACtx.State[I] shr 16) and $FF);
    ADigest[I * 4 + 3] := Byte((ACtx.State[I] shr 24) and $FF);
  end;
end;

function PdfMd5(const AData: TLandrixEInvoicePdfBytes; ALen: Integer): TLandrixEInvoicePdfBytes;
var
  Ctx: TPdfMd5Context;
begin
  Result := nil;
  if (ALen < 0) or (ALen > Length(AData)) then
    ALen := Integer(Length(AData));
  PdfMd5Init(Ctx);
  PdfMd5Update(Ctx, AData, 0, ALen);
  PdfMd5Final(Ctx, Result);
end;

{ RC4 is symmetric: the same routine encrypts and decrypts. }
procedure PdfRc4(const AKey, ASrc: TLandrixEInvoicePdfBytes; out ADst: TLandrixEInvoicePdfBytes);
var
  S: array[0..255] of Byte;
  I, J, K, KeyLen: Integer;
  T: Byte;
begin
  ADst := nil;
  SetLength(ADst, Length(ASrc));
  KeyLen := Integer(Length(AKey));
  if (KeyLen = 0) or (Length(ASrc) = 0) then
  begin
    if Length(ASrc) > 0 then
      Move(ASrc[0], ADst[0], Length(ASrc));
    Exit;
  end;
  for I := 0 to 255 do
    S[I] := Byte(I);
  J := 0;
  for I := 0 to 255 do
  begin
    J := (J + S[I] + AKey[I mod KeyLen]) and $FF;
    T := S[I];
    S[I] := S[J];
    S[J] := T;
  end;
  I := 0;
  J := 0;
  for K := 0 to Integer(Length(ASrc)) - 1 do
  begin
    I := (I + 1) and $FF;
    J := (J + S[I]) and $FF;
    T := S[I];
    S[I] := S[J];
    S[J] := T;
    ADst[K] := ASrc[K] xor S[(Integer(S[I]) + Integer(S[J])) and $FF];
  end;
end;

// AES-128 decryption for the AESV2 crypt filter (FIPS-197)

const
  PdfAesSBox: array[0..255] of Byte = (
    $63, $7C, $77, $7B, $F2, $6B, $6F, $C5, $30, $01, $67, $2B, $FE, $D7, $AB, $76,
    $CA, $82, $C9, $7D, $FA, $59, $47, $F0, $AD, $D4, $A2, $AF, $9C, $A4, $72, $C0,
    $B7, $FD, $93, $26, $36, $3F, $F7, $CC, $34, $A5, $E5, $F1, $71, $D8, $31, $15,
    $04, $C7, $23, $C3, $18, $96, $05, $9A, $07, $12, $80, $E2, $EB, $27, $B2, $75,
    $09, $83, $2C, $1A, $1B, $6E, $5A, $A0, $52, $3B, $D6, $B3, $29, $E3, $2F, $84,
    $53, $D1, $00, $ED, $20, $FC, $B1, $5B, $6A, $CB, $BE, $39, $4A, $4C, $58, $CF,
    $D0, $EF, $AA, $FB, $43, $4D, $33, $85, $45, $F9, $02, $7F, $50, $3C, $9F, $A8,
    $51, $A3, $40, $8F, $92, $9D, $38, $F5, $BC, $B6, $DA, $21, $10, $FF, $F3, $D2,
    $CD, $0C, $13, $EC, $5F, $97, $44, $17, $C4, $A7, $7E, $3D, $64, $5D, $19, $73,
    $60, $81, $4F, $DC, $22, $2A, $90, $88, $46, $EE, $B8, $14, $DE, $5E, $0B, $DB,
    $E0, $32, $3A, $0A, $49, $06, $24, $5C, $C2, $D3, $AC, $62, $91, $95, $E4, $79,
    $E7, $C8, $37, $6D, $8D, $D5, $4E, $A9, $6C, $56, $F4, $EA, $65, $7A, $AE, $08,
    $BA, $78, $25, $2E, $1C, $A6, $B4, $C6, $E8, $DD, $74, $1F, $4B, $BD, $8B, $8A,
    $70, $3E, $B5, $66, $48, $03, $F6, $0E, $61, $35, $57, $B9, $86, $C1, $1D, $9E,
    $E1, $F8, $98, $11, $69, $D9, $8E, $94, $9B, $1E, $87, $E9, $CE, $55, $28, $DF,
    $8C, $A1, $89, $0D, $BF, $E6, $42, $68, $41, $99, $2D, $0F, $B0, $54, $BB, $16);
  PdfAesInvSBox: array[0..255] of Byte = (
    $52, $09, $6A, $D5, $30, $36, $A5, $38, $BF, $40, $A3, $9E, $81, $F3, $D7, $FB,
    $7C, $E3, $39, $82, $9B, $2F, $FF, $87, $34, $8E, $43, $44, $C4, $DE, $E9, $CB,
    $54, $7B, $94, $32, $A6, $C2, $23, $3D, $EE, $4C, $95, $0B, $42, $FA, $C3, $4E,
    $08, $2E, $A1, $66, $28, $D9, $24, $B2, $76, $5B, $A2, $49, $6D, $8B, $D1, $25,
    $72, $F8, $F6, $64, $86, $68, $98, $16, $D4, $A4, $5C, $CC, $5D, $65, $B6, $92,
    $6C, $70, $48, $50, $FD, $ED, $B9, $DA, $5E, $15, $46, $57, $A7, $8D, $9D, $84,
    $90, $D8, $AB, $00, $8C, $BC, $D3, $0A, $F7, $E4, $58, $05, $B8, $B3, $45, $06,
    $D0, $2C, $1E, $8F, $CA, $3F, $0F, $02, $C1, $AF, $BD, $03, $01, $13, $8A, $6B,
    $3A, $91, $11, $41, $4F, $67, $DC, $EA, $97, $F2, $CF, $CE, $F0, $B4, $E6, $73,
    $96, $AC, $74, $22, $E7, $AD, $35, $85, $E2, $F9, $37, $E8, $1C, $75, $DF, $6E,
    $47, $F1, $1A, $71, $1D, $29, $C5, $89, $6F, $B7, $62, $0E, $AA, $18, $BE, $1B,
    $FC, $56, $3E, $4B, $C6, $D2, $79, $20, $9A, $DB, $C0, $FE, $78, $CD, $5A, $F4,
    $1F, $DD, $A8, $33, $88, $07, $C7, $31, $B1, $12, $10, $59, $27, $80, $EC, $5F,
    $60, $51, $7F, $A9, $19, $B5, $4A, $0D, $2D, $E5, $7A, $9F, $93, $C9, $9C, $EF,
    $A0, $E0, $3B, $4D, $AE, $2A, $F5, $B0, $C8, $EB, $BB, $3C, $83, $53, $99, $61,
    $17, $2B, $04, $7E, $BA, $77, $D6, $26, $E1, $69, $14, $63, $55, $21, $0C, $7D);
type
  TPdfAesBlock = array[0..15] of Byte;
  TPdfAesRoundKeys = array[0..175] of Byte;

function PdfAesXTime(B: Byte): Byte;
begin
  if (B and $80) <> 0 then
    Result := Byte(((B shl 1) xor $1B) and $FF)
  else
    Result := Byte((B shl 1) and $FF);
end;

{ The eleven round keys of a 16-byte key. }
procedure PdfAesExpandKey(const AKey: TLandrixEInvoicePdfBytes; out ARk: TPdfAesRoundKeys);
var
  I, J: Integer;
  T: array[0..3] of Byte;
  X, Rcon: Byte;
begin
  for I := 0 to 15 do
    ARk[I] := AKey[I];
  Rcon := 1;
  I := 16;
  while I < 176 do
  begin
    for J := 0 to 3 do
      T[J] := ARk[I - 4 + J];
    if (I mod 16) = 0 then
    begin
      X := T[0];
      T[0] := Byte(PdfAesSBox[T[1]] xor Rcon);
      T[1] := PdfAesSBox[T[2]];
      T[2] := PdfAesSBox[T[3]];
      T[3] := PdfAesSBox[X];
      Rcon := PdfAesXTime(Rcon);
    end;
    for J := 0 to 3 do
      ARk[I + J] := Byte(ARk[I - 16 + J] xor T[J]);
    Inc(I, 4);
  end;
end;

{ The inverse cipher on one block; the state holds the bytes column by
  column, as they stand in the data. }
procedure PdfAesDecryptBlock(const ARk: TPdfAesRoundKeys; var S: TPdfAesBlock);
var
  Round, R, C, I: Integer;
  T: TPdfAesBlock;
  A: array[0..3] of Byte;
  A2, A4, A8: array[0..3] of Byte;
begin
  for I := 0 to 15 do
    S[I] := Byte(S[I] xor ARk[160 + I]);
  for Round := 9 downto 0 do
  begin
    { inverse ShiftRows and SubBytes, then the round key }
    for C := 0 to 3 do
      for R := 0 to 3 do
        T[R + 4 * ((C + R) mod 4)] := PdfAesInvSBox[S[R + 4 * C]];
    for I := 0 to 15 do
      S[I] := Byte(T[I] xor ARk[16 * Round + I]);
    if Round > 0 then
      { inverse MixColumns: the factors 14, 11, 13 and 9 from 2, 4 and 8 }
      for C := 0 to 3 do
      begin
        for R := 0 to 3 do
        begin
          A[R] := S[4 * C + R];
          A2[R] := PdfAesXTime(A[R]);
          A4[R] := PdfAesXTime(A2[R]);
          A8[R] := PdfAesXTime(A4[R]);
        end;
        for R := 0 to 3 do
          S[4 * C + R] := Byte(
            (A8[R] xor A4[R] xor A2[R]) xor
            (A8[(R + 1) mod 4] xor A2[(R + 1) mod 4] xor A[(R + 1) mod 4]) xor
            (A8[(R + 2) mod 4] xor A4[(R + 2) mod 4] xor A[(R + 2) mod 4]) xor
            (A8[(R + 3) mod 4] xor A[(R + 3) mod 4]));
      end;
  end;
end;

function LandrixEInvoicePdfAes128Decrypt(const AKey, ASrc: TLandrixEInvoicePdfBytes;
  out ADst: TLandrixEInvoicePdfBytes): Boolean;
var
  Rk: TPdfAesRoundKeys;
  Prev, B, C: TPdfAesBlock;
  N, K, I, Pad: Integer;
begin
  ADst := nil;
  Result := False;
  if Length(AKey) <> 16 then
    Exit;
  N := Integer(Length(ASrc) div 16) - 1;
  if N < 1 then
    Exit;
  PdfAesExpandKey(AKey, Rk);
  SetLength(ADst, N * 16);
  for I := 0 to 15 do
    Prev[I] := ASrc[I];
  for K := 0 to N - 1 do
  begin
    for I := 0 to 15 do
    begin
      C[I] := ASrc[16 + 16 * K + I];
      B[I] := C[I];
    end;
    PdfAesDecryptBlock(Rk, B);
    for I := 0 to 15 do
      ADst[16 * K + I] := Byte(B[I] xor Prev[I]);
    Prev := C;
  end;
  Result := (Length(ASrc) mod 16) = 0;
  { the padding: 1 to 16 bytes, each the count }
  Pad := ADst[N * 16 - 1];
  if (Pad < 1) or (Pad > 16) then
  begin
    Result := False;
    Exit;
  end;
  for I := N * 16 - Pad to N * 16 - 1 do
    if ADst[I] <> Pad then
    begin
      Result := False;
      Exit;
    end;
  SetLength(ADst, N * 16 - Pad);
end;

{$IFDEF LANDRIXEINVOICE_PDF_RESTORE_Q}{$Q+}{$UNDEF LANDRIXEINVOICE_PDF_RESTORE_Q}{$ENDIF}
{$IFDEF LANDRIXEINVOICE_PDF_RESTORE_R}{$R+}{$UNDEF LANDRIXEINVOICE_PDF_RESTORE_R}{$ENDIF}

//==============================================================================
// Object model
//==============================================================================

constructor TLandrixEInvoicePdfObject.Create(AKind: TLandrixEInvoicePdfObjectKind);
begin
  inherited Create;
  Kind := AKind;
  StreamPos := -1;
  RefNum := -1;
  RefGen := 0;
  OwnerNum := -1;
  OwnerGen := 0;
  NoDecrypt := False;
  if AKind = pok_Arr then
    Items := TObjectList.Create(False);
  if (AKind = pok_Dict) or (AKind = pok_Stream) then
    DVals := TObjectList.Create(False);
end;

destructor TLandrixEInvoicePdfObject.Destroy;
begin
  Items.Free;
  DVals.Free;
  inherited Destroy;
end;

function TLandrixEInvoicePdfObject.AsInt: Int64;
begin
  if (Kind = pok_Num) and (NumVal <= 1.0e18) and (NumVal >= -1.0e18) then
    Result := Trunc(NumVal)
  else
    Result := 0;
end;

function TLandrixEInvoicePdfObject.IsDictLike: Boolean;
begin
  Result := (Kind = pok_Dict) or (Kind = pok_Stream);
end;

{ PDF names are case-sensitive; the first entry of a key wins. }
function TLandrixEInvoicePdfObject.RawGet(const AKey: AnsiString): TLandrixEInvoicePdfObject;
var
  I: TLandrixEInvoiceListIndex;
begin
  Result := nil;
  if not IsDictLike then
    Exit;
  { a repeated key: the last value counts, as in veraPDF and PDFBox }
  for I := DVals.Count - 1 downto 0 do
    if DKeys[I] = AKey then
    begin
      Result := TLandrixEInvoicePdfObject(DVals[I]);
      Exit;
    end;
end;

function TLandrixEInvoicePdfObject.WasRemoved(const AKey: AnsiString): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to Integer(Length(DRemoved)) - 1 do
    if DRemoved[I] = AKey then
    begin
      Result := True;
      Exit;
    end;
end;

procedure TLandrixEInvoicePdfObject.AddEntry(const AKey: AnsiString; AValue: TLandrixEInvoicePdfObject);
begin
  if DVals.Count >= Length(DKeys) then
    SetLength(DKeys, 2 * Length(DKeys) + 8);
  DKeys[DVals.Count] := AKey;
  DVals.Add(AValue);
end;

function TLandrixEInvoicePdfObject.ArrCount: Integer;
begin
  if Kind = pok_Arr then
    Result := Integer(Items.Count)
  else
    Result := 0;
end;

function TLandrixEInvoicePdfObject.ArrItem(AIndex: Integer): TLandrixEInvoicePdfObject;
begin
  if (Kind = pok_Arr) and (AIndex >= 0) and (AIndex < Items.Count) then
    Result := TLandrixEInvoicePdfObject(Items[AIndex])
  else
    Result := nil;
end;

//==============================================================================
// Lexer and object parser
//==============================================================================

type
  { Every position of 'endstream' in a buffer, found by one pass. Searching
    the next endstream for each stream keyword would cost a pass to the end
    of the file per object when the keyword is missing (quadratic). }
  TPdfEndstreamIndex = class(TObject)
  private
    FPos: array of Integer;
    FCount: Integer;
  public
    constructor Create(const ABuf: TLandrixEInvoicePdfBytes);
    { first position at or after AFrom; -1 if none }
    function NextFrom(AFrom: Integer): Integer;
  end;

constructor TPdfEndstreamIndex.Create(const ABuf: TLandrixEInvoicePdfBytes);
var
  P: Integer;
begin
  inherited Create;
  FCount := 0;
  P := IndexOfBytes(ABuf, 'endstream', 0);
  while P >= 0 do
  begin
    if FCount = Length(FPos) then
    begin
      if FCount < 16 then
        SetLength(FPos, 16)
      else
        SetLength(FPos, FCount * 2);
    end;
    FPos[FCount] := P;
    Inc(FCount);
    P := IndexOfBytes(ABuf, 'endstream', P + 9);
  end;
end;

function TPdfEndstreamIndex.NextFrom(AFrom: Integer): Integer;
var
  Lo, Hi, Mid: Integer;
begin
  Lo := 0;
  Hi := FCount;
  while Lo < Hi do
  begin
    Mid := (Lo + Hi) div 2;
    if FPos[Mid] < AFrom then
      Lo := Mid + 1
    else
      Hi := Mid;
  end;
  if Lo < FCount then
    Result := FPos[Lo]
  else
    Result := -1;
end;

constructor TLandrixEInvoicePdfLexer.Create(const ABuf: TLandrixEInvoicePdfBytes; AOwned: TObjectList);
begin
  inherited Create;
  FBuf := ABuf;
  FOwned := AOwned;
  FPos := 0;
end;

destructor TLandrixEInvoicePdfLexer.Destroy;
begin
  if FOwnsEnds then
    FEnds.Free;
  inherited Destroy;
end;

function TLandrixEInvoicePdfLexer.NextEndstream(AFrom: Integer): Integer;
begin
  if FEnds = nil then
  begin
    FEnds := TPdfEndstreamIndex.Create(FBuf);
    FOwnsEnds := True;
  end;
  Result := TPdfEndstreamIndex(FEnds).NextFrom(AFrom);
end;

function TLandrixEInvoicePdfLexer.NewObj(AKind: TLandrixEInvoicePdfObjectKind): TLandrixEInvoicePdfObject;
begin
  Result := TLandrixEInvoicePdfObject.Create(AKind);
  Result.Serial := Integer(FOwned.Count);
  FOwned.Add(Result);
end;

procedure TLandrixEInvoicePdfLexer.SkipWhite;
begin
  while FPos < Length(FBuf) do
  begin
    if IsPdfWhite(FBuf[FPos]) then
      Inc(FPos)
    else if FBuf[FPos] = Ord('%') then
    begin
      while (FPos < Length(FBuf)) and (FBuf[FPos] <> 10) and (FBuf[FPos] <> 13) do
        Inc(FPos);
    end
    else
      Break;
  end;
end;

function TLandrixEInvoicePdfLexer.ReadToken: AnsiString;
var
  Start: Integer;
begin
  SkipWhite;
  Start := FPos;
  while (FPos < Length(FBuf)) and IsPdfRegular(FBuf[FPos]) do
    Inc(FPos);
  if FPos = Start then
  begin
    { a single delimiter }
    if FPos < Length(FBuf) then
    begin
      Result := AnsiChar(FBuf[FPos]);
      Inc(FPos);
    end
    else
      Result := '';
    Exit;
  end;
  Result := LandrixEInvoicePdfBytesToAnsi(FBuf, Start, FPos - Start);
end;

function TLandrixEInvoicePdfLexer.ReadHeadToken: AnsiString;
var
  Start, Stop: Integer;
begin
  Result := '';
  Stop := FPos + 4096;
  while (FPos < Length(FBuf)) and (FPos < Stop) do
  begin
    if IsPdfWhite(FBuf[FPos]) then
      Inc(FPos)
    else if FBuf[FPos] = Ord('%') then
    begin
      while (FPos < Length(FBuf)) and (FPos < Stop) and (FBuf[FPos] <> 10) and (FBuf[FPos] <> 13) do
        Inc(FPos);
    end
    else
      Break;
  end;
  if FPos >= Stop then
    Exit;
  Start := FPos;
  while (FPos < Length(FBuf)) and IsPdfRegular(FBuf[FPos]) do
  begin
    if FPos - Start >= 32 then
      Exit;
    Inc(FPos);
  end;
  if FPos = Start then
  begin
    if FPos < Length(FBuf) then
    begin
      Result := AnsiChar(FBuf[FPos]);
      Inc(FPos);
    end;
    Exit;
  end;
  Result := LandrixEInvoicePdfBytesToAnsi(FBuf, Start, FPos - Start);
end;

function TLandrixEInvoicePdfLexer.ParseLiteralString: TLandrixEInvoicePdfObject;
var
  Depth, Oct, K, Start, CrLf, Lo, Hi: Integer;
  B: Byte;
  Output: TPdfByteBuilder;
  Closed: Boolean;
begin
  Result := NewObj(pok_Str);
  Output.Data := nil;
  Output.Len := 0;
  Start := FPos;
  Inc(FPos);
  Depth := 1;
  CrLf := 0;
  Closed := False;
  while FPos < Length(FBuf) do
  begin
    B := FBuf[FPos];
    Inc(FPos);
    if B = Ord('\') then
    begin
      if FPos >= Length(FBuf) then
        Break;
      B := FBuf[FPos];
      Inc(FPos);
      case B of
        Ord('n'): B := 10;
        Ord('r'): B := 13;
        Ord('t'): B := 9;
        Ord('b'): B := 8;
        Ord('f'): B := 12;
        10: Continue;
        13:
          begin
            if (FPos < Length(FBuf)) and (FBuf[FPos] = 10) then
              Inc(FPos);
            Continue;
          end;
        48..55:
          begin
            Oct := B - 48;
            K := 1;
            while (K < 3) and (FPos < Length(FBuf)) and (FBuf[FPos] >= 48) and (FBuf[FPos] <= 55) do
            begin
              Oct := Oct * 8 + (FBuf[FPos] - 48);
              Inc(FPos);
              Inc(K);
            end;
            B := Byte(Oct and $FF);
          end;
      end;
      BuilderAddByte(Output, B);
      Continue;
    end;
    { an unescaped CR LF in the string stands for one LF (ISO 32000-1,
      7.3.4.2); the bytes are kept, the reported length counts one }
    if (B = 13) and (FPos < Length(FBuf)) and (FBuf[FPos] = 10) then
      Inc(CrLf);
    if B = Ord('(') then
      Inc(Depth)
    else if B = Ord(')') then
    begin
      Dec(Depth);
      if Depth = 0 then
      begin
        Closed := True;
        Break;
      end;
    end;
    BuilderAddByte(Output, B);
  end;
  Result.StrVal := BuilderDone(Output);
  if FSink <> nil then
  begin
    LandrixEInvoicePdfStringLength(Result.StrVal, CrLf, True, Lo, Hi);
    FSink.StringToken(Start, Lo, Hi, False, 0, False);
    if not Closed then
      FSink.Unobserved(Start, 'string not closed');
  end;
end;

function TLandrixEInvoicePdfLexer.ParseHexString: TLandrixEInvoicePdfObject;
var
  Hi, V, Start, Digits, Lo, LenHi: Integer;
  Invalid, Closed: Boolean;
  Output: TPdfByteBuilder;
begin
  Result := NewObj(pok_Str);
  Output.Data := nil;
  Output.Len := 0;
  Start := FPos;
  Digits := 0;
  Invalid := False;
  Closed := False;
  Inc(FPos);
  Hi := -1;
  while FPos < Length(FBuf) do
  begin
    if FBuf[FPos] = Ord('>') then
    begin
      Inc(FPos);
      Closed := True;
      Break;
    end;
    V := HexVal(FBuf[FPos]);
    Inc(FPos);
    if V < 0 then
    begin
      if not IsPdfWhite(FBuf[FPos - 1]) then
      begin
        Invalid := True;
        Inc(Digits);
      end;
      Continue;
    end;
    Inc(Digits);
    if Hi < 0 then
      Hi := V
    else
    begin
      BuilderAddByte(Output, Byte((Hi shl 4) or V));
      Hi := -1;
    end;
  end;
  if Hi >= 0 then
    BuilderAddByte(Output, Byte(Hi shl 4));
  Result.StrVal := BuilderDone(Output);
  if FSink <> nil then
  begin
    LandrixEInvoicePdfStringLength(Result.StrVal, 0, False, Lo, LenHi);
    FSink.StringToken(Start, Lo, LenHi, True, Digits, Invalid);
    if not Closed then
      FSink.Unobserved(Start, 'hexadecimal string not closed');
  end;
end;

function TLandrixEInvoicePdfLexer.ParseName: TLandrixEInvoicePdfObject;
var
  Start, I, V1, V2, N: Integer;
  S: AnsiString;
  BadEscape: Boolean;
begin
  BadEscape := False;
  Result := NewObj(pok_Name);
  Inc(FPos);
  Start := FPos;
  while (FPos < Length(FBuf)) and IsPdfRegular(FBuf[FPos]) do
    Inc(FPos);
  { resolve #xx escapes }
  S := '';
  SetLength(S, FPos - Start);
  N := 0;
  I := Start;
  while I < FPos do
  begin
    if (FBuf[I] = Ord('#')) and (I + 2 < FPos) then
    begin
      V1 := HexVal(FBuf[I + 1]);
      V2 := HexVal(FBuf[I + 2]);
      if (V1 >= 0) and (V2 >= 0) then
      begin
        Inc(N);
        S[N] := AnsiChar((V1 shl 4) or V2);
        Inc(I, 3);
        Continue;
      end;
    end;
    if FBuf[I] = Ord('#') then
      BadEscape := True;
    Inc(N);
    S[N] := AnsiChar(FBuf[I]);
    Inc(I);
  end;
  SetLength(S, N);
  Result.NameVal := S;
  if FSink <> nil then
    FSink.NameToken(Start - 1, FPos - Start, N, BadEscape);
end;

function TLandrixEInvoicePdfLexer.ParseArray(ADepth: Integer): TLandrixEInvoicePdfObject;
var
  O: TLandrixEInvoicePdfObject;
begin
  Result := NewObj(pok_Arr);
  Inc(FPos);
  while True do
  begin
    SkipWhite;
    if FPos >= Length(FBuf) then
      Break;
    if FBuf[FPos] = Ord(']') then
    begin
      Inc(FPos);
      Exit;
    end;
    O := ParseObject(ADepth + 1);
    if O = nil then
      Break;
    Result.Items.Add(O);
    if Result.Items.Count > 200000 then
    begin
      if FSink <> nil then
        FSink.Unobserved(FPos, 'array longer than 200000 items');
      Exit;
    end;
  end;
  if FSink <> nil then
    FSink.Unobserved(FPos, 'array not closed');
end;

{ A key's slot in the open-addressing table of ParseDict. }
function DictKeyHash(const AKey: AnsiString; AMask: Integer): Integer;
var
  I, H1, H2: Integer;
begin
  { two 20-bit hashes (no overflow) combined to 31 bits }
  H1 := Length(AKey) and $FFFFF;
  H2 := H1;
  for I := 1 to Length(AKey) do
  begin
    H1 := ((H1 * 31) + Ord(AKey[I])) and $FFFFF;
    H2 := ((H2 * 37) + Ord(AKey[I])) and $FFFFF;
  end;
  Result := ((H1 shl 11) xor H2) and AMask;
end;

{ A dictionary as veraPDF's parser builds it: a repeated key replaces the
  value in place (the earlier value does not count), a value null removes
  the entry (its key and value do not count); the sink learns the ranges
  that do not count through Replaced. }
function TLandrixEInvoicePdfLexer.ParseDict(ADepth: Integer): TLandrixEInvoicePdfObject;
var
  KeyObj, ValObj: TLandrixEInvoicePdfObject;
  Save, KeywordPos, KeyStart, N, I, H, Q, Mask, Used: Integer;
  KeywordEol: TLandrixEInvoicePdfEol;
  Keys: array of AnsiString;
  Vals: array of TLandrixEInvoicePdfObject;
  Starts, Ends: array of Integer;
  Dead: array of Boolean;
  Slots: array of Integer;

  { the slot of AKey: holding the index + 1 of its latest entry (live or
    removed; every key keeps its slot), or 0 where it would go }
  function FindSlot(const AKey: AnsiString): Integer;
  begin
    Result := DictKeyHash(AKey, Mask);
    while (Slots[Result] <> 0) and (Keys[Slots[Result] - 1] <> AKey) do
      Result := (Result + 1) and Mask;
  end;

  { a table of twice the size: every key once }
  procedure Grow;
  var
    Old: array of Integer;
    J: Integer;
  begin
    { a copy: Delphi treats each array of Integer declaration as its own type }
    Old := nil;
    SetLength(Old, Mask + 1);
    for J := 0 to Mask do
      Old[J] := Slots[J];
    Mask := 2 * Mask + 1;
    Slots := nil;
    SetLength(Slots, Mask + 1);
    for J := 0 to Mask do
      Slots[J] := 0;
    for J := 0 to Integer(Length(Old)) - 1 do
      if Old[J] <> 0 then
        Slots[FindSlot(Keys[Old[J] - 1])] := Old[J];
  end;

begin
  Result := NewObj(pok_Dict);
  Keys := nil;
  Vals := nil;
  Starts := nil;
  Ends := nil;
  Dead := nil;
  Slots := nil;
  N := 0;
  Used := 0;
  Mask := 15;
  SetLength(Slots, Mask + 1);
  for I := 0 to Mask do
    Slots[I] := 0;
  Inc(FPos, 2);
  while True do
  begin
    SkipWhite;
    if FPos >= Length(FBuf) then
    begin
      if FSink <> nil then
        FSink.Unobserved(FPos, 'dictionary not closed');
      Break;
    end;
    if MatchAt(FBuf, FPos, '>>') then
    begin
      Inc(FPos, 2);
      Break;
    end;
    if FBuf[FPos] <> Ord('/') then
    begin
      { unexpected token: skip it so that parsing goes on }
      Save := FPos;
      if FSink <> nil then
        FSink.Unobserved(FPos, 'unexpected token in a dictionary');
      ReadToken;
      if FPos = Save then
        Inc(FPos);
      Continue;
    end;
    KeyStart := FPos;
    KeyObj := ParseName;
    ValObj := ParseObject(ADepth + 1);
    if ValObj = nil then
    begin
      if FSink <> nil then
        FSink.Unobserved(FPos, 'dictionary value missing');
      Break;
    end;
    H := FindSlot(KeyObj.NameVal);
    if (Slots[H] <> 0) and not Dead[Slots[H] - 1] then
    begin
      { the key again: the new value takes the place of the old one; null
        removes the entry }
      I := Slots[H] - 1;
      if FSink <> nil then
        FSink.Replaced(Starts[I], Ends[I]);
      Vals[I] := ValObj;
      Starts[I] := KeyStart;
      Ends[I] := FPos;
      Dead[I] := ValObj.Kind = pok_Null;
      if Dead[I] and (FSink <> nil) then
        FSink.Replaced(KeyStart, FPos);
    end
    else if (Slots[H] <> 0) and (ValObj.Kind = pok_Null) then
    begin
      { null again for a removed key }
      if FSink <> nil then
        FSink.Replaced(KeyStart, FPos);
    end
    else
    begin
      { a new entry at the end (a removed key that comes back too) }
      if N >= Length(Keys) then
      begin
        SetLength(Keys, 2 * N + 8);
        SetLength(Vals, 2 * N + 8);
        SetLength(Starts, 2 * N + 8);
        SetLength(Ends, 2 * N + 8);
        SetLength(Dead, 2 * N + 8);
      end;
      I := N;
      Keys[I] := KeyObj.NameVal;
      Vals[I] := ValObj;
      Starts[I] := KeyStart;
      Ends[I] := FPos;
      Dead[I] := ValObj.Kind = pok_Null;
      Inc(N);
      if Slots[H] = 0 then
      begin
        Slots[H] := I + 1;
        Inc(Used);
        if 2 * Used > Mask then
          Grow;
      end
      else
        Slots[H] := I + 1;
      if Dead[I] and (FSink <> nil) then
        FSink.Replaced(KeyStart, FPos);
    end;
  end;
  for I := 0 to N - 1 do
    if not Dead[I] then
      Result.AddEntry(Keys[I], Vals[I]);
  { the keys whose last value was null }
  Q := 0;
  for H := 0 to Mask do
    if (Slots[H] <> 0) and Dead[Slots[H] - 1] then
      Inc(Q);
  if Q > 0 then
  begin
    SetLength(Result.DRemoved, Q);
    Q := 0;
    for H := 0 to Mask do
      if (Slots[H] <> 0) and Dead[Slots[H] - 1] then
      begin
        Result.DRemoved[Q] := Keys[Slots[H] - 1];
        Inc(Q);
      end;
  end;

  { a following stream turns the dictionary into a stream object }
  Save := FPos;
  SkipWhite;
  if MatchAt(FBuf, FPos, 'stream') then
  begin
    KeywordPos := FPos;
    Inc(FPos, 6);
    KeywordEol := EolAt(FBuf, FPos);
    if (FPos < Length(FBuf)) and (FBuf[FPos] = 13) then
      Inc(FPos);
    if (FPos < Length(FBuf)) and (FBuf[FPos] = 10) then
      Inc(FPos);
    Result.Kind := pok_Stream;
    Result.StreamPos := FPos;
    { the length is decided by the document (/Length may be indirect) }
    Save := NextEndstream(FPos);
    if FSink <> nil then
    begin
      if Save >= 0 then
        FSink.StreamToken(Result, KeywordPos, KeywordEol, FPos, Save, EolBeforeEndstream(FBuf, Save, FPos))
      else
      begin
        FSink.StreamToken(Result, KeywordPos, KeywordEol, FPos, -1, peo_None);
        FSink.Unobserved(KeywordPos, 'stream without endstream');
      end;
    end;
    if Save >= 0 then
      FPos := Save + 9
    else
      FPos := Integer(Length(FBuf));
  end
  else
    FPos := Save;
end;

function TLandrixEInvoicePdfLexer.ParseObject(ADepth: Integer): TLandrixEInvoicePdfObject;
var
  B: Byte;
  Tok, NumTok: AnsiString;
  Save, SavePos, Code: Integer;
  D, D2: Double;
begin
  Result := nil;
  if ADepth > LandrixEInvoicePdfObjectMaxDepth then
  begin
    if FSink <> nil then
      FSink.Unobserved(FPos, 'nesting deeper than ' + IntToStr(LandrixEInvoicePdfObjectMaxDepth));
    Exit;
  end;
  SkipWhite;
  if FPos >= Length(FBuf) then
    Exit;

  B := FBuf[FPos];
  case B of
    Ord('/'):
      begin
        Result := ParseName;
        Exit;
      end;
    Ord('('):
      begin
        Result := ParseLiteralString;
        Exit;
      end;
    Ord('['):
      begin
        Result := ParseArray(ADepth);
        Exit;
      end;
    Ord(']'), Ord('>'), Ord(')'):
      Exit;
    Ord('<'):
      begin
        if MatchAt(FBuf, FPos, '<<') then
          Result := ParseDict(ADepth)
        else
          Result := ParseHexString;
        Exit;
      end;
    Ord('{'), Ord('}'):
      begin
        Inc(FPos);
        Exit;
      end;
  end;

  { an unknown token (endobj, stream) is given back unconsumed }
  SavePos := FPos;
  Tok := ReadToken;
  if Tok = '' then
    Exit;
  if Tok = 'true' then
  begin
    Result := NewObj(pok_Bool);
    Result.BoolVal := True;
    Exit;
  end;
  if Tok = 'false' then
  begin
    Result := NewObj(pok_Bool);
    Result.BoolVal := False;
    Exit;
  end;
  if Tok = 'null' then
  begin
    Result := NewObj(pok_Null);
    Exit;
  end;

  if HasNonNumberLetter(Tok) then
  begin
    { veraPDF reads no exponent: a token that starts like a number is malformed }
    if (FSink <> nil) and (Tok[1] in ['0'..'9', '+', '-', '.']) then
    begin
      FSink.Unobserved(SavePos, 'malformed number');
      FSink.MayStop := True;
    end;
    FPos := SavePos;
    Exit;
  end;
  PdfVal(Tok, D, Code);
  if Code <> 0 then
  begin
    FPos := SavePos;
    Exit;
  end;
  Result := NewObj(pok_Num);
  Result.NumVal := D;
  Result.NumExact := PdfIntText(Tok, Result.NumInt);
  NumTok := Tok;
  if (FSink <> nil) and not IsPdfNumberText(Tok) then
    FSink.Unobserved(SavePos, 'malformed number');

  { a number may start an indirect reference "n g R" }
  if (Frac(D) = 0) and (D >= 0) and (D < 2147483647.0) then
  begin
    Save := FPos;
    SkipWhite;
    Tok := ReadToken;
    PdfVal(Tok, D2, Code);
    if (Code = 0) and (Frac(D2) = 0) and (D2 >= 0) and (D2 < 65536) then
    begin
      SkipWhite;
      if (FPos < Length(FBuf)) and (FBuf[FPos] = Ord('R')) and
        ((FPos + 1 >= Length(FBuf)) or not IsPdfRegular(FBuf[FPos + 1])) then
      begin
        Inc(FPos);
        if (FSink <> nil) and not (IsPdfDigits(NumTok) and IsPdfDigits(Tok)) then
          FSink.Unobserved(SavePos, 'malformed reference');
        Result.Kind := pok_Ref;
        Result.RefNum := Integer(Trunc(D));
        Result.RefGen := Integer(Trunc(D2));
        Exit;
      end;
    end;
    FPos := Save;
  end;
  if FSink <> nil then
    FSink.NumberToken(SavePos, IsPdfDigits(NumTok) or
      ((Length(NumTok) > 1) and ((NumTok[1] = '+') or (NumTok[1] = '-')) and IsPdfDigits(Copy(NumTok, 2, MaxInt))), D);
end;

//==============================================================================
// Document: xref resolution, object access, stream data
//==============================================================================

constructor TLandrixEInvoicePdfDocument.Create;
begin
  inherited Create;
  FOwned := TObjectList.Create(True);
  FCryptStreams := True;
  FCryptStrings := True;
  FEncryptNum := -1;
  FMetaClearNum := -2;
  FHeaderPos := -1;
end;

destructor TLandrixEInvoicePdfDocument.Destroy;
begin
  FEnds.Free;
  FOwned.Free;
  inherited Destroy;
end;

function TLandrixEInvoicePdfDocument.NextEndstream(AFrom: Integer): Integer;
begin
  if FEnds = nil then
    FEnds := TPdfEndstreamIndex.Create(FBuf);
  Result := TPdfEndstreamIndex(FEnds).NextFrom(AFrom);
end;

{ A lexer over the file buffer that shares the document's endstream index. }
function TLandrixEInvoicePdfDocument.NewFileLexer: TLandrixEInvoicePdfLexer;
begin
  Result := TLandrixEInvoicePdfLexer.Create(FBuf, FOwned);
  if FEnds = nil then
    FEnds := TPdfEndstreamIndex.Create(FBuf);
  Result.FEnds := FEnds;
end;

procedure TLandrixEInvoicePdfDocument.EnsureSize(ANum: Integer);
var
  Old, I: Integer;
begin
  if ANum < Length(FXref) then
    Exit;
  Old := Integer(Length(FXref));
  SetLength(FXref, ANum + 1);
  SetLength(FCache, ANum + 1);
  SetLength(FEntrySection, ANum + 1);
  SetLength(FLoading, ANum + 1);
  SetLength(FObjStmDone, ANum + 1);
  for I := Old to ANum do
  begin
    FXref[I].Known := False;
    FEntrySection[I] := -1;
    FCache[I] := nil;
    FLoading[I] := False;
    FObjStmDone[I] := False;
  end;
end;

{ Every object needs room in the file: an xref subsection such as
  "8388608 1" in a 2 KB file is fake and would only force huge tables.
  DE: Jedes Objekt braucht Platz in der Datei: Eine xref-Subsection wie
  "8388608 1" in einer 2-KB-Datei ist unecht und wuerde nur riesige
  Tabellen erzwingen. }
function TLandrixEInvoicePdfDocument.MaxPlausibleObjNum: Integer;
var
  Limit: Int64;
begin
  Limit := (Int64(Length(FBuf)) div 2) + 1024;
  if Limit > 8388608 then
    Limit := 8388608;
  Result := Integer(Limit);
end;

{ The xref chain is read from the newest to the oldest section, and an entry
  is taken only for an object number not seen yet: so the current version of
  an object wins. One exception: in a hybrid file (ISO 32000-1, 7.5.8.4) the
  classic table of the same update lists every object inside an object
  stream as free; the real entry comes from the /XRefStm stream. While
  exactly that stream is read, an entry may replace a free placeholder of
  the classic table of the same update, and only from free to used, so an
  older section never revives an object that a newer one freed.
  DE: Die xref-Kette wird vom neuesten zum aeltesten Abschnitt gelesen, und
  ein Eintrag wird nur fuer eine noch unbekannte Objektnummer uebernommen:
  So gewinnt die aktuelle Fassung eines Objekts. Eine Ausnahme: In einer
  hybriden Datei (ISO 32000-1, 7.5.8.4) fuehrt die klassische Tabelle
  desselben Updates jedes Objekt in einem Object Stream als frei; den echten
  Eintrag liefert der /XRefStm-Strom. Nur waehrend genau dieser Strom
  gelesen wird, darf ein Eintrag einen freien Platzhalter der klassischen
  Tabelle desselben Updates ersetzen, und nur von frei auf belegt, damit ein aelterer Abschnitt kein Objekt wiederbelebt,
  das ein neuerer freigegeben hat. }
procedure TLandrixEInvoicePdfDocument.SetEntry(ANum: Integer; AKind: TLandrixEInvoicePdfXrefKind; AOfs: Int64; AGen, AStmNum, AStmIdx: Integer);
begin
  if (ANum < 0) or (ANum > MaxPlausibleObjNum) then
  begin
    if (FSyntax <> nil) and not FDropReported then
    begin
      FDropReported := True;
      FSyntax.ChainProblem('xref entry for object ' + IntToStr(ANum) + ' outside the plausible object numbers');
    end;
    Exit;
  end;
  EnsureSize(ANum);
  if FXref[ANum].Known then
    if not (FAllowFreeOverride and (FXref[ANum].Kind = pxk_Free) and (AKind <> pxk_Free) and
      (FEntrySection[ANum] = FCurSection)) then
      Exit;
  FEntrySection[ANum] := FCurSection;
  FXref[ANum].Known := True;
  FXref[ANum].Kind := AKind;
  if AKind = pxk_Normal then
    FXref[ANum].Offset := AOfs + FOffsetShift
  else
    FXref[ANum].Offset := AOfs;
  FXref[ANum].Gen := AGen;
  FXref[ANum].StmNum := AStmNum;
  FXref[ANum].StmIdx := AStmIdx;
end;

{ /Root, /Encrypt and /ID[0] (key derivation, ISO 32000-1, 7.6.3.3,
  algorithm 2 step e) come from the first trailer seen, the newest. }
procedure TLandrixEInvoicePdfDocument.NoteTrailer(ADict: TLandrixEInvoicePdfObject);
var
  O, IdObj: TLandrixEInvoicePdfObject;
begin
  if (ADict = nil) or not ADict.IsDictLike then
    Exit;
  { the newest trailer first; a key removed there by null stays removed }
  if (FRootRef = nil) and not FRootGone then
  begin
    FRootRef := ADict.RawGet('Root');
    FRootGone := ADict.WasRemoved('Root');
  end;
  if (FEncryptRef = nil) and not FEncryptGone then
  begin
    FEncryptRef := ADict.RawGet('Encrypt');
    FEncryptGone := ADict.WasRemoved('Encrypt');
  end;
  if (FInfoRef = nil) and not FInfoGone then
  begin
    FInfoRef := ADict.RawGet('Info');
    FInfoGone := ADict.WasRemoved('Info');
  end;
  if Length(FIdFirst) = 0 then
  begin
    IdObj := ADict.RawGet('ID');
    if (IdObj <> nil) and (IdObj.Kind = pok_Arr) and (IdObj.ArrCount > 0) then
    begin
      O := IdObj.ArrItem(0);
      if (O <> nil) and (O.Kind = pok_Str) and (Length(O.StrVal) > 0) then
        FIdFirst := Copy(O.StrVal, 0, Length(O.StrVal));
    end;
  end;
end;

function TLandrixEInvoicePdfDocument.ParseClassicXref(ALex: TLandrixEInvoicePdfLexer; out ATrailer: TLandrixEInvoicePdfObject): Boolean;
var
  Tok: AnsiString;
  StartNum, Cnt, I, Gen, Save: Integer;
  Ofs: Int64;
begin
  Result := False;
  ATrailer := nil;
  { ALex stands behind the keyword xref }
  while True do
  begin
    ALex.SkipWhite;
    Save := ALex.Pos;
    Tok := ALex.ReadToken;
    if Tok = '' then
      Exit;
    if Tok = 'trailer' then
    begin
      ATrailer := ALex.ParseObject(0);
      Result := True;
      Exit;
    end;
    { subsection header: start count }
    if not TokenToInt(Tok, StartNum) then
    begin
      ALex.Pos := Save;
      Result := True; // table ends without trailer
      Exit;
    end;
    if not TokenToInt(ALex.ReadToken, Cnt) then
      Exit;
    if (Cnt < 0) or (Cnt > 8388608) then
      Exit;
    for I := 0 to Cnt - 1 do
    begin
      if not TokenToInt64(ALex.ReadToken, Ofs) then
        Exit;
      if not TokenToInt(ALex.ReadToken, Gen) then
        Exit;
      Tok := ALex.ReadToken;
      if Tok = 'n' then
        SetEntry(StartNum + I, pxk_Normal, Ofs, Gen, -1, -1)
      else if Tok = 'f' then
        SetEntry(StartNum + I, pxk_Free, 0, Gen, -1, -1)
      else
        Exit;
    end;
  end;
end;

function TLandrixEInvoicePdfDocument.ParseXrefStream(AObj: TLandrixEInvoicePdfObject): Boolean;
var
  Data: TLandrixEInvoicePdfBytes;
  WObj, IdxObj, SizeObj, O: TLandrixEInvoicePdfObject;
  W: array[0..2] of Integer;
  F: array[0..2] of Int64;
  IdxPairs: array of Integer;
  I, J, K, RowLen, Pos, Entry, StartNum, Cnt, SizeVal: Integer;
begin
  Result := False;
  IdxPairs := nil;
  FXrefShort := False;
  FXrefBadIndex := False;
  FXrefBadEntry := False;
  if (AObj = nil) or (AObj.Kind <> pok_Stream) then
    Exit;
  { an xref stream is never encrypted (ISO 32000-1, 7.5.8.2) }
  AObj.NoDecrypt := True;
  if not GetStreamData(AObj, Data) then
    Exit;

  WObj := DGet(AObj, 'W');
  if (WObj = nil) or (WObj.Kind <> pok_Arr) or (WObj.ArrCount < 3) then
    Exit;
  for I := 0 to 2 do
  begin
    O := Resolve(WObj.ArrItem(I));
    if (O = nil) or (O.Kind <> pok_Num) then
      Exit;
    if (O.AsInt < 0) or (O.AsInt > 8) then
      Exit;
    W[I] := Integer(O.AsInt);
  end;
  RowLen := W[0] + W[1] + W[2];
  if RowLen <= 0 then
    Exit;

  SizeObj := DGet(AObj, 'Size');
  if (SizeObj <> nil) and (SizeObj.Kind = pok_Num) and (SizeObj.AsInt >= 0) and (SizeObj.AsInt <= 8388608) then
    SizeVal := Integer(SizeObj.AsInt)
  else
    SizeVal := Integer(Length(Data)) div RowLen;

  IdxObj := DGet(AObj, 'Index');
  if (AObj.RawGet('Index') <> nil) and ((IdxObj = nil) or (IdxObj.Kind <> pok_Arr) or (IdxObj.ArrCount < 2) or
    Odd(IdxObj.ArrCount)) then
    FXrefBadIndex := True;
  if (IdxObj <> nil) and (IdxObj.Kind = pok_Arr) and (IdxObj.ArrCount >= 2) then
  begin
    SetLength(IdxPairs, IdxObj.ArrCount);
    for I := 0 to IdxObj.ArrCount - 1 do
    begin
      O := Resolve(IdxObj.ArrItem(I));
      if (O = nil) or (O.Kind <> pok_Num) or (O.AsInt < -1) or (O.AsInt > 8388608) then
        Exit;
      IdxPairs[I] := Integer(O.AsInt);
    end;
  end
  else
  begin
    SetLength(IdxPairs, 2);
    IdxPairs[0] := 0;
    IdxPairs[1] := SizeVal;
  end;

  Pos := 0;
  K := 0;
  while K + 1 < Length(IdxPairs) do
  begin
    StartNum := IdxPairs[K];
    Cnt := IdxPairs[K + 1];
    Inc(K, 2);
    if (Cnt < 0) or (Cnt > 8388608) then
      Exit;
    for Entry := 0 to Cnt - 1 do
    begin
      if Pos + RowLen > Length(Data) then
      begin
        FXrefShort := True;
        Result := True; // tolerate an early end
        Exit;
      end;
      for I := 0 to 2 do
      begin
        F[I] := 0;
        for J := 0 to W[I] - 1 do
        begin
          F[I] := ((F[I] and $00FFFFFFFFFFFFFF) shl 8) or Data[Pos];
          Inc(Pos);
        end;
      end;
      { a missing first field means type 1 }
      if W[0] = 0 then
        F[0] := 1;
      if F[0] = 0 then
        SetEntry(StartNum + Entry, pxk_Free, 0, Integer(F[2] and $7FFFFFFF), -1, -1)
      else if F[0] = 1 then
        SetEntry(StartNum + Entry, pxk_Normal, F[1], Integer(F[2] and $7FFFFFFF), -1, -1)
      else if F[0] = 2 then
      begin
        { a container number or index out of range names no object stream;
          masking it could alias a real one (ISO 32000-1, Table 18) }
        if (F[1] < 0) or (F[1] > MaxPlausibleObjNum) or (F[2] < 0) or (F[2] > MaxInt) then
        begin
          FXrefBadEntry := True;
          SetEntry(StartNum + Entry, pxk_Compressed, 0, 0, -1, -1);
        end
        else
          SetEntry(StartNum + Entry, pxk_Compressed, 0, 0, Integer(F[1]), Integer(F[2]));
      end;
    end;
  end;
  Result := True;
end;

procedure TLandrixEInvoicePdfDocument.ParseXrefChain(AStartOfs: Int64);
var
  Ofs: Int64;
  Visited: array of Int64;
  StmVisited: array of Integer;
  I, KeywordEnd, StmOfs: Integer;
  Seen, StmOk, TableOk: Boolean;
  Lex: TLandrixEInvoicePdfLexer;
  Trailer, Obj, PrevObj, StmObj: TLandrixEInvoicePdfObject;
  Section: TLandrixEInvoicePdfXrefSection;
  Problem: string;
begin
  Visited := nil;
  StmVisited := nil;
  Problem := '';
  Ofs := AStartOfs;
  while (Ofs > 0) and (Ofs < Length(FBuf)) do
  begin
    Seen := False;
    for I := 0 to Integer(Length(Visited)) - 1 do
      if Visited[I] = Ofs then
      begin
        Seen := True;
        Break;
      end;
    if Seen then
    begin
      Problem := 'cycle in the /Prev chain at offset ' + IntToStr(Ofs);
      Break;
    end;
    if Length(Visited) > 1024 then
    begin
      Problem := 'more than 1024 xref sections';
      Break;
    end;
    SetLength(Visited, Length(Visited) + 1);
    Visited[Integer(Length(Visited)) - 1] := Ofs;

    Lex := NewFileLexer;
    try
      Lex.Pos := Integer(Ofs);
      Lex.SkipWhite;
      Trailer := nil;
      if MatchAt(FBuf, Lex.Pos, 'xref') then
      begin
        Lex.Pos := Lex.Pos + 4;
        KeywordEnd := Lex.Pos;
        { the trailer is reported as object -1 }
        if FSyntax <> nil then
        begin
          Lex.Sink := FSyntax;
          FSyntax.BeginObject(-1, 0, pss_File);
        end;
        try
          FCurSection := FXrefSections;
          TableOk := ParseClassicXref(Lex, Trailer);
        finally
          if FSyntax <> nil then
          begin
            FSyntax.EndObject;
            Lex.Sink := nil;
          end;
        end;
        if not TableOk then
        begin
          Problem := 'xref table at offset ' + IntToStr(KeywordEnd - 4) + ' not readable';
          Break;
        end;
        Inc(FXrefSections);
        NoteTrailer(Trailer);
        if (FSyntax <> nil) and ((Trailer = nil) or not Trailer.IsDictLike) then
          FSyntax.ChainProblem('xref table at offset ' + IntToStr(KeywordEnd - 4) + ' without trailer dictionary');
        if FSyntax <> nil then
        begin
          Section.Offset := KeywordEnd - 4;
          Section.IsStream := False;
          Section.KeywordEol := EolAt(FBuf, KeywordEnd);
          I := KeywordEnd;
          case Section.KeywordEol of
            peo_None: ;
            peo_CR, peo_LF: Inc(I);
            peo_CRLF: Inc(I, 2);
          end;
          Section.HeaderAfterEol := (Section.KeywordEol <> peo_None) and (I < Length(FBuf)) and
            (FBuf[I] >= Ord('0')) and (FBuf[I] <= Ord('9'));
          Section.Trailer := Trailer;
          FSyntax.XrefSection(Section);
        end;
        { hybrid file: an additional xref stream for the same update }
        if (Trailer <> nil) and Trailer.IsDictLike then
        begin
          Obj := Trailer.RawGet('XRefStm');
          if (Obj <> nil) and (Obj.Kind = pok_Num) and (Obj.AsInt > 0) and (Obj.AsInt + FOffsetShift < Length(FBuf)) then
          begin
            { a damaged /XRefStm only loses the override, the classic
              table just read stays }
            StmOk := False;
            StmOfs := Integer(Obj.AsInt + FOffsetShift);
            StmObj := nil;
            { many trailers may name the same stream: read it once (its
              entries are merged already; decoding it again is only work) }
            Seen := False;
            for I := 0 to Integer(Length(StmVisited)) - 1 do
              if StmVisited[I] = StmOfs then
              begin
                Seen := True;
                Break;
              end;
            if not Seen then
            begin
              SetLength(StmVisited, Length(StmVisited) + 1);
              StmVisited[Integer(Length(StmVisited)) - 1] := StmOfs;
              try
                StmObj := ParseChainObject(Lex, StmOfs);
                if (StmObj <> nil) and (StmObj.Kind = pok_Stream) then
                begin
                  FAllowFreeOverride := True;
                  try
                    StmOk := ParseXrefStream(StmObj);
                  finally
                    FAllowFreeOverride := False;
                  end;
                end;
              except
                on EOutOfMemory do
                  raise;
                on Exception do
                  StmOk := False;
              end;
              if FSyntax <> nil then
              begin
                if not StmOk then
                  FSyntax.ChainProblem('damaged /XRefStm at offset ' + IntToStr(StmOfs))
                else
                begin
                  if FXrefShort then
                    FSyntax.ChainProblem('xref stream at offset ' + IntToStr(StmOfs) + ' ends before its last entry');
                  if FXrefBadIndex then
                    FSyntax.ChainProblem('xref stream at offset ' + IntToStr(StmOfs) + ' with a malformed /Index');
                  if FXrefBadEntry then
                    FSyntax.ChainProblem('xref stream at offset ' + IntToStr(StmOfs) +
                      ' with an object stream entry out of range');
                  Section.Offset := StmOfs;
                  Section.IsStream := True;
                  Section.KeywordEol := peo_None;
                  Section.HeaderAfterEol := False;
                  Section.Trailer := StmObj;
                  FSyntax.XrefSection(Section);
                end;
              end;
            end;
          end
          else if (Obj <> nil) and (FSyntax <> nil) then
            FSyntax.ChainProblem('unusable /XRefStm in the trailer at offset ' + IntToStr(KeywordEnd - 4));
        end;
      end
      else
      begin
        { xref stream: "N G obj << ... >> stream" }
        KeywordEnd := Lex.Pos;
        Problem := 'no xref section at offset ' + IntToStr(KeywordEnd);
        Obj := ParseChainObject(Lex, KeywordEnd);
        if (Obj = nil) or (Obj.Kind <> pok_Stream) then
          Break;
        FCurSection := FXrefSections;
        if not ParseXrefStream(Obj) then
          Break;
        Problem := '';
        if FXrefShort and (FSyntax <> nil) then
          FSyntax.ChainProblem('xref stream at offset ' + IntToStr(KeywordEnd) + ' ends before its last entry');
        if FXrefBadIndex and (FSyntax <> nil) then
          FSyntax.ChainProblem('xref stream at offset ' + IntToStr(KeywordEnd) + ' with a malformed /Index');
        if FXrefBadEntry and (FSyntax <> nil) then
          FSyntax.ChainProblem('xref stream at offset ' + IntToStr(KeywordEnd) + ' with an object stream entry out of range');
        Inc(FXrefSections);
        NoteTrailer(Obj);
        Trailer := Obj;
        if FSyntax <> nil then
        begin
          Section.Offset := KeywordEnd;
          Section.IsStream := True;
          Section.KeywordEol := peo_None;
          Section.HeaderAfterEol := False;
          Section.Trailer := Obj;
          FSyntax.XrefSection(Section);
        end;
      end;

      Ofs := 0;
      if (Trailer <> nil) and Trailer.IsDictLike then
      begin
        PrevObj := Trailer.RawGet('Prev');
        if (PrevObj <> nil) and (PrevObj.Kind = pok_Num) then
          Ofs := PrevObj.AsInt;
        if Ofs <> 0 then
          Inc(Ofs, FOffsetShift);
        if (PrevObj <> nil) and (FSyntax <> nil) and
          ((PrevObj.Kind <> pok_Num) or (Frac(PrevObj.NumVal) <> 0) or (PrevObj.AsInt = 0)) then
          FSyntax.ChainProblem('unusable /Prev in the xref section at offset ' + IntToStr(Visited[High(Visited)]));
      end;
    finally
      Lex.Free;
    end;
  end;
  if (Problem = '') and (Ofs <> 0) then
    Problem := 'xref offset ' + IntToStr(Ofs) + ' outside the file';
  if (Problem <> '') and (FSyntax <> nil) then
    FSyntax.ChainProblem(Problem);
end;

{ True if an xref table or an object ("N G obj", an xref stream) starts
  at AOfs, after white space.
  DE: True, wenn bei AOfs nach Leerraum eine xref-Tabelle oder ein Objekt
  ("N G obj", ein xref-Stream) beginnt. }
function TLandrixEInvoicePdfDocument.SectionAt(AOfs: Int64): Boolean;
var
  Lex: TLandrixEInvoicePdfLexer;
begin
  Result := False;
  if (AOfs <= 0) or (AOfs >= Length(FBuf)) then
    Exit;
  Lex := NewFileLexer;
  try
    Lex.Pos := Integer(AOfs);
    Lex.SkipWhite;
    if MatchAt(FBuf, Lex.Pos, 'xref') then
      Result := True
    else
      Result := IsPdfDigits(Lex.ReadHeadToken) and IsPdfDigits(Lex.ReadHeadToken) and (Lex.ReadHeadToken = 'obj');
  finally
    Lex.Free;
  end;
end;

{ Fallback: rebuild the object table by scanning for "N G obj". The last
  definition wins, which follows the order in the file but gives no
  protection against replaced versions.
  DE: Notpfad: Objekttabelle per Scan ueber "N G obj" rekonstruieren. Die
  letzte Definition gewinnt; das folgt der Reihenfolge in der Datei, schuetzt
  aber nicht vor ersetzten Fassungen. }
procedure TLandrixEInvoicePdfDocument.Reconstruct;
var
  I, J, K, NumStart, Num, Gen, TrailerPos, Tries, Hits, Cap: Integer;
  Lex: TLandrixEInvoicePdfLexer;
  TrailerObj: TLandrixEInvoicePdfObject;
  HitNum, HitGen, HitOfs: array of Integer;
begin
  FReconstructed := True;
  { object numbers may change: look the metadata stream up again }
  FMetaClearNum := -2;
  { first collect, then size the table by the number of hits: one text
    '8388608 0 obj' must not force a table of millions of entries }
  Hits := 0;
  HitNum := nil;
  HitGen := nil;
  HitOfs := nil;
  I := 0;
  while I < Length(FBuf) - 3 do
  begin
    if (FBuf[I] = Ord('o')) and MatchAt(FBuf, I, 'obj') and
      ((I + 3 >= Length(FBuf)) or not IsPdfRegular(FBuf[I + 3])) then
    begin
      { backwards: generation, then object number }
      J := I - 1;
      while (J >= 0) and IsPdfWhite(FBuf[J]) do
        Dec(J);
      K := J;
      while (K >= 0) and (FBuf[K] >= 48) and (FBuf[K] <= 57) do
        Dec(K);
      if (K = J) or not TokenToInt(LandrixEInvoicePdfBytesToAnsi(FBuf, K + 1, J - K), Gen) then
      begin
        Inc(I);
        Continue;
      end;
      J := K;
      while (J >= 0) and IsPdfWhite(FBuf[J]) do
        Dec(J);
      K := J;
      while (K >= 0) and (FBuf[K] >= 48) and (FBuf[K] <= 57) do
        Dec(K);
      if (K = J) or not TokenToInt(LandrixEInvoicePdfBytesToAnsi(FBuf, K + 1, J - K), Num) then
      begin
        Inc(I);
        Continue;
      end;
      NumStart := K + 1;
      if (Num >= 0) and (Num <= MaxPlausibleObjNum) then
      begin
        if Hits = Length(HitNum) then
        begin
          SetLength(HitNum, 2 * Hits + 64);
          SetLength(HitGen, 2 * Hits + 64);
          SetLength(HitOfs, 2 * Hits + 64);
        end;
        HitNum[Hits] := Num;
        HitGen[Hits] := Gen;
        HitOfs[Hits] := NumStart;
        Inc(Hits);
      end;
      Inc(I, 3);
      Continue;
    end;
    Inc(I);
  end;
  { numbers may be sparse after updates, but not beyond 16 per object found }
  Cap := 16 * Hits;
  if Cap < 65536 then
    Cap := 65536;
  for I := 0 to Hits - 1 do
  begin
    Num := HitNum[I];
    if Num > Cap then
      Continue;
    EnsureSize(Num);
    FXref[Num].Known := True;
    FXref[Num].Kind := pxk_Normal;
    FXref[Num].Offset := HitOfs[I];
    FXref[Num].Gen := HitGen[I];
    FCache[Num] := nil;
  end;

  { look for a trailer if /Root is still missing; each attempt may parse to
    the end of the file, so only the last 64 trailers are tried (a damaged
    file of repeated 'trailer<<' would otherwise cost quadratic time) }
  if FRootRef = nil then
  begin
    TrailerPos := LastIndexOfBytes(FBuf, 'trailer', Integer(Length(FBuf)));
    Tries := 0;
    while (TrailerPos >= 0) and (Tries < 64) do
    begin
      Inc(Tries);
      Lex := NewFileLexer;
      try
        Lex.Pos := TrailerPos + 7;
        TrailerObj := Lex.ParseObject(0);
        NoteTrailer(TrailerObj);
      finally
        Lex.Free;
      end;
      if FRootRef <> nil then
        Break;
      if TrailerPos = 0 then
        Break;
      TrailerPos := LastIndexOfBytes(FBuf, 'trailer', TrailerPos - 1);
    end;
  end;
end;

procedure TLandrixEInvoicePdfDocument.LoadObjStm(AStmNum: Integer);
var
  Stm, NObj, FirstObj, Parsed: TLandrixEInvoicePdfObject;
  Data: TLandrixEInvoicePdfBytes;
  N, First, I, Num, Ofs: Integer;
  HdrLex, ObjLex: TLandrixEInvoicePdfLexer;
  Nums, Offs: array of Integer;
  Limit: Integer;
  Ascending: Boolean;
begin
  if (AStmNum < 0) or (AStmNum >= Length(FObjStmDone)) then
    Exit;
  if FObjStmDone[AStmNum] then
    Exit;
  FObjStmDone[AStmNum] := True;
  { an object stream is never itself compressed (ISO 32000-1, 7.5.7); a
    chain of compressed containers would recurse without bound }
  if (AStmNum >= Length(FXref)) or not FXref[AStmNum].Known or (FXref[AStmNum].Kind <> pxk_Normal) then
    Exit;

  Stm := GetObject(AStmNum);
  if (Stm = nil) or (Stm.Kind <> pok_Stream) then
    Exit;
  if not GetStreamData(Stm, Data) then
    Exit;
  NObj := DGet(Stm, 'N');
  FirstObj := DGet(Stm, 'First');
  if (NObj = nil) or (FirstObj = nil) then
    Exit;
  if (NObj.AsInt <= 0) or (NObj.AsInt > 100000) or (FirstObj.AsInt < 0) or (FirstObj.AsInt > Length(Data)) then
    Exit;
  N := Integer(NObj.AsInt);
  First := Integer(FirstObj.AsInt);

  Nums := nil;
  Offs := nil;
  SetLength(Nums, N);
  SetLength(Offs, N);
  HdrLex := TLandrixEInvoicePdfLexer.Create(Data, FOwned);
  try
    for I := 0 to N - 1 do
    begin
      if not TokenToInt(HdrLex.ReadToken, Nums[I]) then
        Exit;
      if not TokenToInt(HdrLex.ReadToken, Offs[I]) then
        Exit;
    end;
  finally
    HdrLex.Free;
  end;

  { the offsets rise (ISO 32000-1, 7.5.7); only then the next offset bounds
    a member }
  Ascending := True;
  for I := 1 to N - 1 do
    if Offs[I] <= Offs[I - 1] then
      Ascending := False;
  if not Ascending and (FSyntax <> nil) then
    FSyntax.Unobserved(First, 'object stream ' + IntToStr(AStmNum) + ' with member offsets not ascending');

  ObjLex := TLandrixEInvoicePdfLexer.Create(Data, FOwned);
  try
    ObjLex.Sink := FSyntax;
    for I := 0 to N - 1 do
    begin
      Num := Nums[I];
      if (Offs[I] < 0) or (Offs[I] >= Length(Data) - First) then
        Continue;
      Ofs := First + Offs[I];
      if (Num < 0) or (Num >= Length(FXref)) then
        Continue;
      { only where the xref expects this object, at this index (the third
        field of a type 2 entry); otherwise the stream is manipulated }
      if not FXref[Num].Known then
        Continue;
      if FXref[Num].Kind <> pxk_Compressed then
        Continue;
      if FXref[Num].StmNum <> AStmNum then
        Continue;
      if FXref[Num].StmIdx <> I then
        Continue;
      if FCache[Num] <> nil then
        Continue;
      if FSyntax <> FLoadSyntax then
        FLoadSyntax := nil;
      ObjLex.Pos := Ofs;
      if FSyntax <> nil then
        FSyntax.BeginObject(Num, 0, pss_ObjectStream);
      try
        Parsed := ObjLex.ParseObject(0);
        if FSyntax <> nil then
        begin
          { the member ends where the next one starts }
          Limit := Integer(Length(Data));
          if Ascending and (I + 1 < N) and (Offs[I + 1] < Length(Data) - First) then
            Limit := First + Offs[I + 1];
          if ObjLex.Pos > Limit then
            FSyntax.Unobserved(Ofs, 'object reaches into the next object of the stream')
          else
          begin
            ObjLex.SkipWhite;
            if ObjLex.Pos < Limit then
              FSyntax.Unobserved(ObjLex.Pos, 'bytes after the object in the stream');
          end;
        end;
      finally
        if FSyntax <> nil then
          FSyntax.EndObject;
      end;
      { objects of an object stream keep OwnerNum = -1: the container was
        decrypted as a whole, a second pass would encrypt them again }
      if Parsed <> nil then
        FCache[Num] := Parsed;
    end;
  finally
    ObjLex.Free;
  end;
end;

{ Standard security handler (ISO 32000-1, 7.6.3): RC4 (/V 1, 2, and 4 with
  /CFM /V2; /R 2 to 4) and AES-128 (/V 4 with /CFM /AESV2, /R 4) with an
  empty user password, the usual case of a file that carries only a
  permissions password. A real user password and AES-256 (/CFM /AESV3) are
  reported, not guessed.
  DE: Standard-Security-Handler (ISO 32000-1, 7.6.3): RC4 (/V 1, 2 und 4
  mit /CFM /V2; /R 2 bis 4) und AES-128 (/V 4 mit /CFM /AESV2, /R 4) mit
  leerem Benutzerpasswort, der uebliche Fall einer Datei, die nur ein
  Berechtigungspasswort traegt. Ein echtes Benutzerpasswort und AES-256
  (/CFM /AESV3) werden gemeldet, nicht geraten. }
{ /V, /R and /Length of the security handler; a value beyond any version or
  key length becomes -1 (unsupported) instead of being cut to 32 bits, where
  2^32 + 128 would read as 128. }
function SmallCryptInt(AValue: Int64): Integer;
begin
  if (AValue < 0) or (AValue > 65535) then
    Result := -1
  else
    Result := Integer(AValue);
end;

procedure TLandrixEInvoicePdfDocument.SetupEncryption;
var
  Enc, O, CfDict, CfEntry: TLandrixEInvoicePdfObject;
  V, R, LenBits, KeyLen, I, J, N: Integer;
  EncryptMetadata, Ok, GotLen: Boolean;
  FilterName, CfmName, StrCfm, Cfm, StmF, StrF, CfName: AnsiString;
  OVal, UVal, Digest, Tmp, Key2, X, Padded: TLandrixEInvoicePdfBytes;
  Ctx: TPdfMd5Context;
  P32: Cardinal;
begin
  Digest := nil;
  OVal := nil;
  UVal := nil;
  Padded := nil;
  Tmp := nil;
  Key2 := nil;
  if FCryptDone then
    Exit;
  { nothing to do without /Encrypt; after a reconstruction it is tried again }
  if FEncryptRef = nil then
    Exit;
  FCryptDone := True;
  FEncrypted := True;
  FCryptError := '';
  { the /Encrypt dictionary itself is not encrypted }
  if FEncryptRef.Kind = pok_Ref then
    FEncryptNum := FEncryptRef.RefNum;

  Enc := Resolve(FEncryptRef);
  if (Enc = nil) or not Enc.IsDictLike then
  begin
    FCryptError := 'PDF is encrypted and the /Encrypt dictionary is missing';
    { a reconstruction may still find it: allow the second call }
    FCryptDone := False;
    Exit;
  end;

  FilterName := '';
  O := DGet(Enc, 'Filter');
  if (O <> nil) and (O.Kind = pok_Name) then
    FilterName := O.NameVal;
  if FilterName <> 'Standard' then
  begin
    if FilterName = '' then
      FCryptError := 'PDF is encrypted with an unknown security handler'
    else
      FCryptError := 'PDF is encrypted; security handler /' + AsciiToNative(FilterName) + ' is not supported';
    Exit;
  end;

  V := 0;
  R := 0;
  O := DGet(Enc, 'V');
  if (O <> nil) and (O.Kind = pok_Num) then
    V := SmallCryptInt(O.AsInt);
  O := DGet(Enc, 'R');
  if (O <> nil) and (O.Kind = pok_Num) then
    R := SmallCryptInt(O.AsInt);
  LenBits := 40;
  O := DGet(Enc, 'Length');
  if (O <> nil) and (O.Kind = pok_Num) then
    LenBits := SmallCryptInt(O.AsInt);

  { from /V 4 on, named crypt filters say how streams and strings are
    handled, each on its own; /Identity leaves that part unencrypted. The
    key length comes from the stream filter, else from the string filter,
    128 bits without one (/Length of /Encrypt counts for /V 2 and 3 only;
    a stream's own /Crypt filter needs the key too) }
  CfmName := 'V2';
  StrCfm := 'V2';
  if V >= 4 then
  begin
    LenBits := 128;
    GotLen := False;
    StmF := 'Identity';
    StrF := 'Identity';
    O := DGet(Enc, 'StmF');
    if (O <> nil) and (O.Kind = pok_Name) then
      StmF := O.NameVal;
    O := DGet(Enc, 'StrF');
    if (O <> nil) and (O.Kind = pok_Name) then
      StrF := O.NameVal;
    for I := 0 to 1 do
    begin
      if I = 0 then
        CfName := StmF
      else
        CfName := StrF;
      Cfm := 'None';
      if CfName <> 'Identity' then
      begin
        CfEntry := nil;
        CfDict := DGet(Enc, 'CF');
        if (CfDict <> nil) and CfDict.IsDictLike then
          CfEntry := DGet(CfDict, CfName);
        if (CfEntry = nil) or not CfEntry.IsDictLike then
        begin
          FCryptError := 'PDF is encrypted; crypt filter /' + AsciiToNative(CfName) + ' is not defined';
          Exit;
        end;
        Cfm := '';
        O := DGet(CfEntry, 'CFM');
        if (O <> nil) and (O.Kind = pok_Name) then
          Cfm := O.NameVal;
        { /Length of a crypt filter is mostly in bytes, in /Encrypt in bits;
          practice varies, so decide by size }
        O := DGet(CfEntry, 'Length');
        if (O <> nil) and (O.Kind = pok_Num) and not GotLen then
        begin
          GotLen := True;
          N := SmallCryptInt(O.AsInt);
          if (N > 0) and (N <= 40) then
            LenBits := N * 8
          else
            LenBits := N;
        end;
      end;
      if I = 0 then
        CfmName := Cfm
      else
        StrCfm := Cfm;
    end;
  end;

  for I := 0 to 1 do
  begin
    if I = 0 then
      Cfm := CfmName
    else
      Cfm := StrCfm;
    if (Cfm <> 'None') and (Cfm <> 'V2') and (Cfm <> 'AESV2') then
    begin
      if Cfm = 'AESV3' then
        FCryptError := 'PDF is AES-256 encrypted (AESV3); only RC4 and AES-128 are supported'
      else if Cfm = '' then
        FCryptError := 'PDF is encrypted with an unknown method'
      else
        FCryptError := 'PDF is encrypted (method ' + AsciiToNative(Cfm) + '); only RC4 and AES-128 are supported';
      Exit;
    end;
  end;
  FCryptStreams := CfmName <> 'None';
  FCryptStrings := StrCfm <> 'None';
  FCryptStmAes := CfmName = 'AESV2';
  FCryptStrAes := StrCfm = 'AESV2';
  { AES-128 always has a 16-byte key }
  if FCryptStmAes or FCryptStrAes then
    LenBits := 128;

  if (R < 2) or (R > 4) then
  begin
    FCryptError := 'PDF is encrypted; revision ' + IntToStr(R) + ' is not supported';
    Exit;
  end;
  { /V 1 is always 40 bits }
  if V = 1 then
    LenBits := 40;
  if (LenBits < 40) or (LenBits > 128) or ((LenBits mod 8) <> 0) then
  begin
    FCryptError := 'PDF is encrypted with an implausible key length (' + IntToStr(LenBits) + ' bits)';
    Exit;
  end;
  KeyLen := LenBits div 8;

  O := DGet(Enc, 'O');
  if (O = nil) or (O.Kind <> pok_Str) or (Length(O.StrVal) < 32) then
  begin
    FCryptError := 'PDF is encrypted; /O is missing or too short';
    Exit;
  end;
  OVal := O.StrVal;
  O := DGet(Enc, 'U');
  if (O = nil) or (O.Kind <> pok_Str) or (Length(O.StrVal) < 32) then
  begin
    FCryptError := 'PDF is encrypted; /U is missing or too short';
    Exit;
  end;
  UVal := O.StrVal;

  { /P is a signed 32-bit number, also written unsigned; both give the same
    bits after masking }
  P32 := 0;
  O := DGet(Enc, 'P');
  if (O <> nil) and (O.Kind = pok_Num) then
    P32 := Cardinal(O.AsInt and $FFFFFFFF);
  EncryptMetadata := True;
  O := DGet(Enc, 'EncryptMetadata');
  if (O <> nil) and (O.Kind = pok_Bool) then
    EncryptMetadata := O.BoolVal;

  { algorithm 2: key from the empty password }
  SetLength(Padded, 32);
  for I := 0 to 31 do
    Padded[I] := PdfPasswordPad[I];
  PdfMd5Init(Ctx);
  PdfMd5Update(Ctx, Padded, 0, 32);
  PdfMd5Update(Ctx, OVal, 0, 32);
  SetLength(Tmp, 4);
  for I := 0 to 3 do
    Tmp[I] := Byte((P32 shr (8 * I)) and $FF);
  PdfMd5Update(Ctx, Tmp, 0, 4);
  if Length(FIdFirst) > 0 then
    PdfMd5Update(Ctx, FIdFirst, 0, Integer(Length(FIdFirst)));
  if (R >= 4) and not EncryptMetadata then
  begin
    for I := 0 to 3 do
      Tmp[I] := $FF;
    PdfMd5Update(Ctx, Tmp, 0, 4);
  end;
  PdfMd5Final(Ctx, Digest);
  if R >= 3 then
    for I := 1 to 50 do
      Digest := PdfMd5(Digest, KeyLen);
  SetLength(FCryptKey, KeyLen);
  Move(Digest[0], FCryptKey[0], KeyLen);

  { algorithm 6: does the empty user password match /U? }
  if R = 2 then
  begin
    { algorithm 4 }
    PdfRc4(FCryptKey, Padded, X);
    Ok := Length(X) >= 32;
    if Ok then
      for I := 0 to 31 do
        if X[I] <> UVal[I] then
        begin
          Ok := False;
          Break;
        end;
  end
  else
  begin
    { algorithm 5; only the first 16 bytes count, the rest is padding }
    PdfMd5Init(Ctx);
    PdfMd5Update(Ctx, Padded, 0, 32);
    if Length(FIdFirst) > 0 then
      PdfMd5Update(Ctx, FIdFirst, 0, Integer(Length(FIdFirst)));
    PdfMd5Final(Ctx, Digest);
    PdfRc4(FCryptKey, Digest, X);
    SetLength(Key2, KeyLen);
    for I := 1 to 19 do
    begin
      for J := 0 to KeyLen - 1 do
        Key2[J] := Byte(FCryptKey[J] xor Byte(I));
      PdfRc4(Key2, X, Tmp);
      X := Tmp;
    end;
    Ok := Length(X) >= 16;
    if Ok then
      for I := 0 to 15 do
        if X[I] <> UVal[I] then
        begin
          Ok := False;
          Break;
        end;
  end;
  if not Ok then
  begin
    FCryptKey := nil;
    FCryptError := 'PDF is protected by a user password; attachments cannot be read';
    Exit;
  end;
  { the document-level metadata stream stays in clear (ISO 32000-1, 7.6.3,
    /EncryptMetadata, which counts from /V 4 on) }
  FCryptMetaClear := (V >= 4) and (R >= 4) and not EncryptMetadata;
  FMetaClearNum := -2;
  FCryptReady := True;
end;

{ The object number of the catalog's /Metadata stream, -1 without one or
  while the catalog cannot be read yet (it may be loading: a stream read
  for an object stream on the way to the catalog asks too). Kept once the
  catalog was read. }
function TLandrixEInvoicePdfDocument.ClearMetaNum: Integer;
var
  Cat, Raw: TLandrixEInvoicePdfObject;
  Num: Integer;
begin
  if FMetaClearNum = -2 then
  begin
    FMetaClearNum := -3;
    Num := -2;
    try
      Cat := Catalog;
      if Cat <> nil then
      begin
        Num := -1;
        Raw := Cat.RawGet('Metadata');
        if (Raw <> nil) and (Raw.Kind = pok_Ref) then
          Num := Raw.RefNum;
      end;
    finally
      FMetaClearNum := Num;
    end;
  end;
  if FMetaClearNum < 0 then
    Result := -1
  else
    Result := FMetaClearNum;
end;

function TLandrixEInvoicePdfDocument.MetadataInClear: Boolean;
var
  M: TLandrixEInvoicePdfObject;
begin
  Result := False;
  if not (FCryptReady and FCryptStreams and FCryptMetaClear) or (ClearMetaNum < 0) then
    Exit;
  M := Metadata;
  Result := (M <> nil) and (M.Kind = pok_Stream);
end;

{ Object key (ISO 32000-1, 7.6.2, algorithm 1): file key, object and
  generation number (for AES-128 followed by "sAlT"), through MD5. }
function TLandrixEInvoicePdfDocument.ObjectKey(ANum, AGen: Integer; AAes: Boolean): TLandrixEInvoicePdfBytes;
var
  Buf, Digest: TLandrixEInvoicePdfBytes;
  N, KeyLen: Integer;
begin
  Result := nil;
  Digest := nil;
  Buf := nil;
  KeyLen := Integer(Length(FCryptKey));
  if KeyLen = 0 then
    Exit;
  if AAes then
    SetLength(Buf, KeyLen + 9)
  else
    SetLength(Buf, KeyLen + 5);
  Move(FCryptKey[0], Buf[0], KeyLen);
  Buf[KeyLen] := Byte(ANum and $FF);
  Buf[KeyLen + 1] := Byte((ANum shr 8) and $FF);
  Buf[KeyLen + 2] := Byte((ANum shr 16) and $FF);
  Buf[KeyLen + 3] := Byte(AGen and $FF);
  Buf[KeyLen + 4] := Byte((AGen shr 8) and $FF);
  if AAes then
  begin
    Buf[KeyLen + 5] := $73;
    Buf[KeyLen + 6] := $41;
    Buf[KeyLen + 7] := $6C;
    Buf[KeyLen + 8] := $54;
  end;
  Digest := PdfMd5(Buf, Integer(Length(Buf)));
  N := KeyLen + 5;
  if N > 16 then
    N := 16;
  SetLength(Result, N);
  Move(Digest[0], Result[0], N);
end;

{ False only for damaged AES data, which keep what their whole blocks
  give; empty data stay empty. }
function TLandrixEInvoicePdfDocument.DecryptBytes(var AData: TLandrixEInvoicePdfBytes; ANum, AGen: Integer;
  AAes: Boolean): Boolean;
var
  Key, Dst: TLandrixEInvoicePdfBytes;
begin
  Result := True;
  Key := nil;
  if not FCryptReady then
    Exit;
  if ANum < 0 then
    Exit;
  if Length(AData) = 0 then
    Exit;
  Key := ObjectKey(ANum, AGen, AAes);
  if Length(Key) = 0 then
    Exit;
  if AAes then
    Result := LandrixEInvoicePdfAes128Decrypt(Key, AData, Dst)
  else
    PdfRc4(Key, AData, Dst);
  AData := Dst;
end;

function TLandrixEInvoicePdfDocument.EncryptedUniformly: Boolean;
begin
  Result := FCryptReady and FCryptStreams and FCryptStrings and (FCryptStmAes = FCryptStrAes);
end;

function TLandrixEInvoicePdfDocument.EncryptedStreamsAes: Boolean;
begin
  Result := FCryptReady and FCryptStreams and FCryptStmAes;
end;

procedure TLandrixEInvoicePdfDocument.TagAndDecrypt(AObj: TLandrixEInvoicePdfObject; ANum, AGen, ADepth: Integer);
var
  I: Integer;
  J: TLandrixEInvoiceListIndex;
begin
  if AObj = nil then
    Exit;
  if ADepth > LandrixEInvoicePdfObjectMaxDepth then
    Exit;
  { already done: a second pass would encrypt the strings again }
  if AObj.OwnerNum >= 0 then
    Exit;
  AObj.OwnerNum := ANum;
  AObj.OwnerGen := AGen;
  case AObj.Kind of
    pok_Str:
      if FCryptReady and FCryptStrings and (ANum >= 0) and (ANum <> FEncryptNum) then
        DecryptBytes(AObj.StrVal, ANum, AGen, FCryptStrAes);
    pok_Arr:
      for I := 0 to AObj.ArrCount - 1 do
        TagAndDecrypt(AObj.ArrItem(I), ANum, AGen, ADepth + 1);
    pok_Dict, pok_Stream:
      for J := 0 to AObj.DVals.Count - 1 do
        TagAndDecrypt(TLandrixEInvoicePdfObject(AObj.DVals[J]), ANum, AGen, ADepth + 1);
  else
    ;
  end;
end;

function TLandrixEInvoicePdfDocument.GetObject(ANum: Integer): TLandrixEInvoicePdfObject;
var
  Lex: TLandrixEInvoicePdfLexer;
  GotNum, GotGen, ObjEnd: Integer;
  GenBad: Boolean;
  Observed: Boolean;
  NumTok, GenTok: AnsiString;
begin
  Result := nil;
  if (ANum < 0) or (ANum >= Length(FXref)) then
    Exit;
  if not FXref[ANum].Known then
    Exit;
  if FCache[ANum] <> nil then
  begin
    Result := FCache[ANum];
    Exit;
  end;
  if FLoading[ANum] then
    Exit; // cycle
  FLoading[ANum] := True;
  try
    case FXref[ANum].Kind of
      pxk_Free:
        ;
      pxk_Compressed:
        begin
          LoadObjStm(FXref[ANum].StmNum);
          Result := FCache[ANum];
        end;
      pxk_Normal:
        begin
          if (FXref[ANum].Offset < 0) or (FXref[ANum].Offset >= Length(FBuf)) then
            Exit;
          if FSyntax <> FLoadSyntax then
            FLoadSyntax := nil;
          Lex := NewFileLexer;
          try
            Lex.Pos := Integer(FXref[ANum].Offset);
            { an xref stream object was reported while the chain was read }
            Observed := (FSyntax <> nil) and not SyntaxSeen(Lex.Pos);
            if Observed then
            begin
              Lex.Sink := FSyntax;
              FSyntax.BeginObject(ANum, FXref[ANum].Gen, pss_File);
            end;
            try
              { the object number must match, else the xref points elsewhere }
              NumTok := Lex.ReadHeadToken;
              if not TokenToInt(NumTok, GotNum) or (GotNum <> ANum) then
                Exit;
              GenTok := Lex.ReadHeadToken;
              GenBad := not HeaderGenOf(GenTok, GotGen);
              if GenBad then
                GotGen := FXref[ANum].Gen;
              if Observed and not (IsPdfDigits(NumTok) and IsPdfDigits(GenTok)) then
                FSyntax.Unobserved(Integer(FXref[ANum].Offset), 'malformed object or generation number');
              if Lex.ReadHeadToken <> 'obj' then
                Exit;
              ObjEnd := Lex.Pos;
              Result := Lex.ParseObject(0);
              FCache[ANum] := Result;
              if Result <> nil then
                Result.HeaderGenBad := GenBad;
              if Result <> nil then
                TagAndDecrypt(Result, ANum, GotGen, 0);
              if Observed and (Result <> nil) then
              begin
                SettleStreamEnd(Result, Lex, False);
                { an object whose header has no readable generation: its
                  envelope is not judged }
                if not GenBad then
                  NoteEnvelope(ANum, GotGen, Integer(FXref[ANum].Offset), ObjEnd, Lex);
              end;
            finally
              if Observed then
                FSyntax.EndObject;
            end;
          finally
            Lex.Free;
          end;
        end;
    end;
  finally
    FLoading[ANum] := False;
  end;
end;

{ The envelope as written: white space around the numbers, the line ends
  around obj and endobj (ALex stands behind the object). }
procedure TLandrixEInvoicePdfDocument.NoteEnvelope(ANum, AGen, AOffset, AObjEnd: Integer; ALex: TLandrixEInvoicePdfLexer);
var
  E: TLandrixEInvoicePdfEnvelope;
  P: Integer;
begin
  E.Num := ANum;
  E.Gen := AGen;
  { the offset may point at white space before the number }
  P := AOffset;
  while (P < Length(FBuf)) and IsPdfWhite(FBuf[P]) do
    Inc(P);
  E.Offset := P;
  E.EolBefore := EolEndingAt(FBuf, P);
  if (P < Length(FBuf)) and (FBuf[P] = Ord('%')) then
    FSyntax.Unobserved(P, 'comment before the object number');
  while (P < Length(FBuf)) and (FBuf[P] >= Ord('0')) and (FBuf[P] <= Ord('9')) do
    Inc(P);
  E.SpacesNumGen := 0;
  while (P < Length(FBuf)) and IsPdfWhite(FBuf[P]) do
  begin
    Inc(E.SpacesNumGen);
    Inc(P);
  end;
  if (P < Length(FBuf)) and (FBuf[P] = Ord('%')) then
    FSyntax.Unobserved(P, 'comment in the object header');
  while (P < Length(FBuf)) and (FBuf[P] >= Ord('0')) and (FBuf[P] <= Ord('9')) do
    Inc(P);
  E.SpacesGenObj := 0;
  while (P < Length(FBuf)) and IsPdfWhite(FBuf[P]) do
  begin
    Inc(E.SpacesGenObj);
    Inc(P);
  end;
  if (P < Length(FBuf)) and (FBuf[P] = Ord('%')) then
    FSyntax.Unobserved(P, 'comment in the object header');
  E.ObjEol := EolAt(FBuf, AObjEnd);
  E.EndobjPos := -1;
  E.EndobjEolBefore := peo_None;
  E.EndobjEolAfter := peo_None;
  ALex.SkipWhite;
  if MatchAt(FBuf, ALex.Pos, 'endobj') and
    ((ALex.Pos + 6 >= Length(FBuf)) or not IsPdfRegular(FBuf[ALex.Pos + 6])) then
  begin
    E.EndobjPos := ALex.Pos;
    E.EndobjEolBefore := EolEndingAt(FBuf, ALex.Pos);
    E.EndobjEolAfter := EolAt(FBuf, ALex.Pos + 6);
  end;
  FSyntax.ObjectEnvelope(E);
end;

{ Whether the object at AOfs (white space before it skipped) was reported
  while the chain was read. }
function TLandrixEInvoicePdfDocument.SyntaxSeen(AOfs: Integer): Boolean;
var
  I, P: Integer;
begin
  Result := False;
  P := AOfs;
  while (P >= 0) and (P < Length(FBuf)) and IsPdfWhite(FBuf[P]) do
    Inc(P);
  for I := 0 to Integer(Length(FSyntaxSeen)) - 1 do
    if FSyntaxSeen[I] = P then
    begin
      Result := True;
      Exit;
    end;
end;

{ With a syntax receiver: when endstream follows (after white space) where
  the /Length of the stream AObj ends its data, that is the end, reported to
  the receiver, and ALex moves behind it; the first endstream after the data
  that the lexer took may lie inside the data. ADirectOnly: an indirect
  /Length is not resolved (while the chain is read the table is not
  complete; an xref stream has a direct /Length). }
procedure TLandrixEInvoicePdfDocument.SettleStreamEnd(AObj: TLandrixEInvoicePdfObject; ALex: TLandrixEInvoicePdfLexer;
  ADirectOnly: Boolean);
var
  LenObj: TLandrixEInvoicePdfObject;
  Len: Int64;
  DataEnd, E: Integer;
begin
  if (FSyntax = nil) or (AObj = nil) or (AObj.Kind <> pok_Stream) or (AObj.StreamPos < 0) then
    Exit;
  if ADirectOnly then
    LenObj := AObj.RawGet('Length')
  else
    LenObj := DGet(AObj, 'Length');
  if (LenObj = nil) or (LenObj.Kind <> pok_Num) or (Frac(LenObj.NumVal) <> 0) then
    Exit;
  Len := LenObj.AsInt;
  if (Len < 0) or (Len > Int64(Length(FBuf)) - AObj.StreamPos) then
    Exit;
  DataEnd := AObj.StreamPos + Integer(Len);
  E := DataEnd;
  while (E < Length(FBuf)) and IsPdfWhite(FBuf[E]) do
    Inc(E);
  if not MatchAt(FBuf, E, 'endstream') then
    Exit;
  ALex.Pos := E + 9;
  FSyntax.StreamEndByLength(AObj, E, EolBeforeEndstream(FBuf, E, AObj.StreamPos));
end;

{ The indirect object at AOfs read while the xref chain is followed (an
  xref stream); with a syntax receiver its tokens, stream and envelope are
  reported here and its offset is remembered, so that GetObject does not
  report it again. nil if "n g obj" is missing. }
function TLandrixEInvoicePdfDocument.ParseChainObject(ALex: TLandrixEInvoicePdfLexer; AOfs: Integer): TLandrixEInvoicePdfObject;
var
  NumTok, GenTok: AnsiString;
  N, G, ObjEnd, E: Integer;
  Observed: Boolean;
begin
  Result := nil;
  N := 0;
  G := 0;
  ALex.Pos := AOfs;
  ALex.SkipWhite;
  NumTok := ALex.ReadHeadToken;
  GenTok := ALex.ReadHeadToken;
  if ALex.ReadHeadToken <> 'obj' then
    Exit;
  ObjEnd := ALex.Pos;
  Observed := (FSyntax <> nil) and not SyntaxSeen(AOfs);
  if Observed and not (IsPdfDigits(NumTok) and IsPdfDigits(GenTok) and TokenToInt(NumTok, N) and
    TokenToInt(GenTok, G)) then
  begin
    FSyntax.ChainProblem('xref stream at offset ' + IntToStr(AOfs) + ' without object and generation number');
    Observed := False;
  end;
  if Observed then
  begin
    ALex.Sink := FSyntax;
    FSyntax.BeginObject(N, G, pss_File);
  end;
  try
    Result := ALex.ParseObject(0);
    if Observed and (Result <> nil) then
    begin
      SettleStreamEnd(Result, ALex, True);
      NoteEnvelope(N, G, AOfs, ObjEnd, ALex);
      SetLength(FSyntaxSeen, Length(FSyntaxSeen) + 1);
      { the position of the object number, as SyntaxSeen compares }
      E := AOfs;
      while (E < Length(FBuf)) and IsPdfWhite(FBuf[E]) do
        Inc(E);
      FSyntaxSeen[High(FSyntaxSeen)] := E;
    end;
  finally
    if Observed then
    begin
      FSyntax.EndObject;
      ALex.Sink := nil;
    end;
  end;
end;

function TLandrixEInvoicePdfDocument.XrefCount: Integer;
begin
  Result := Integer(Length(FXref));
end;

function TLandrixEInvoicePdfDocument.XrefEntry(ANum: Integer): TLandrixEInvoicePdfXrefEntry;
begin
  if (ANum >= 0) and (ANum < Length(FXref)) then
    Result := FXref[ANum]
  else
  begin
    Result.Known := False;
    Result.Kind := pxk_Free;
    Result.Offset := 0;
    Result.Gen := 0;
    Result.StmNum := -1;
    Result.StmIdx := -1;
  end;
end;

function TLandrixEInvoicePdfDocument.Resolve(AObj: TLandrixEInvoicePdfObject): TLandrixEInvoicePdfObject;
var
  Depth, Num, Gen: Integer;
begin
  Result := AObj;
  Depth := 0;
  while (Result <> nil) and (Result.Kind = pok_Ref) do
  begin
    Inc(Depth);
    if Depth > 32 then
    begin
      Result := nil;
      Exit;
    end;
    Num := Result.RefNum;
    Gen := Result.RefGen;
    { a reference to another generation than the current one is undefined
      and so null (ISO 32000-1, 7.3.10), as in LandrixEInvoicePdfResolveRef }
    if (Num >= 0) and (Num < Length(FXref)) and FXref[Num].Known and (FXref[Num].Kind <> pxk_Free) and
      (FXref[Num].Gen <> Gen) then
    begin
      Result := nil;
      Exit;
    end;
    Result := GetObject(Num);
    if (Result <> nil) and (Result.OwnerNum = Num) and (Result.OwnerGen <> Gen) and not Result.HeaderGenBad then
    begin
      Result := nil;
      Exit;
    end;
  end;
end;

function TLandrixEInvoicePdfDocument.DGet(ADict: TLandrixEInvoicePdfObject; const AKey: AnsiString): TLandrixEInvoicePdfObject;
begin
  Result := nil;
  if ADict = nil then
    Exit;
  Result := Resolve(ADict.RawGet(AKey));
end;

function TLandrixEInvoicePdfDocument.RootRef: TLandrixEInvoicePdfObject;
begin
  Result := FRootRef;
end;

function TLandrixEInvoicePdfDocument.Catalog: TLandrixEInvoicePdfObject;
begin
  Result := Resolve(FRootRef);
  if (Result <> nil) and not Result.IsDictLike then
    Result := nil;
end;

function TLandrixEInvoicePdfDocument.Info: TLandrixEInvoicePdfObject;
begin
  Result := Resolve(FInfoRef);
  if (Result <> nil) and not Result.IsDictLike then
    Result := nil;
end;

function TLandrixEInvoicePdfDocument.Metadata: TLandrixEInvoicePdfObject;
var
  Cat: TLandrixEInvoicePdfObject;
begin
  Result := nil;
  Cat := Catalog;
  if Cat <> nil then
    Result := DGet(Cat, 'Metadata');
  if (Result <> nil) and (Result.Kind <> pok_Stream) then
    Result := nil;
end;

function TLandrixEInvoicePdfDocument.CatalogVersion: AnsiString;
var
  Cat, O: TLandrixEInvoicePdfObject;
begin
  Result := '';
  Cat := Catalog;
  if Cat = nil then
    Exit;
  O := DGet(Cat, 'Version');
  if (O <> nil) and (O.Kind = pok_Name) then
    Result := O.NameVal;
end;

{ Whether the stream lists a /Crypt filter (it must be the first one). }
function HasCryptFilter(AObj: TLandrixEInvoicePdfObject): Boolean;
var
  F: TLandrixEInvoicePdfObject;
begin
  Result := False;
  F := AObj.RawGet('Filter');
  if F = nil then
    Exit;
  if (F.Kind = pok_Arr) and (F.ArrCount > 0) then
    F := F.ArrItem(0);
  Result := (F <> nil) and (F.Kind = pok_Name) and (F.NameVal = 'Crypt');
end;

function TLandrixEInvoicePdfDocument.GetStreamRaw(AObj: TLandrixEInvoicePdfObject; out AData: TLandrixEInvoicePdfBytes): Boolean;
var
  LenObj: TLandrixEInvoicePdfObject;
  RawLen, EndPos, I: Integer;
  RawLen64: Int64;
begin
  Result := False;
  AData := nil;
  FStreamError := 'no stream';
  if (AObj = nil) or (AObj.Kind <> pok_Stream) then
    Exit;
  if (AObj.StreamPos < 0) or (AObj.StreamPos > Length(FBuf)) then
    Exit;

  { length from /Length, else by searching endstream; checked in Int64 so
    that a manipulated /Length near MaxInt cannot overflow }
  RawLen64 := -1;
  LenObj := DGet(AObj, 'Length');
  if (LenObj <> nil) and (LenObj.Kind = pok_Num) then
    RawLen64 := LenObj.AsInt;
  if (RawLen64 < 0) or (RawLen64 > Int64(Length(FBuf)) - AObj.StreamPos) then
    RawLen := -1
  else
  begin
    RawLen := Integer(RawLen64);
    { plausibility: endstream must follow the data }
    I := AObj.StreamPos + RawLen;
    while (I < Length(FBuf)) and IsPdfWhite(FBuf[I]) do
      Inc(I);
    if not MatchAt(FBuf, I, 'endstream') then
      RawLen := -1;
  end;
  if RawLen < 0 then
  begin
    EndPos := NextEndstream(AObj.StreamPos);
    if EndPos < 0 then
    begin
      FStreamError := 'stream without end';
      Exit;
    end;
    RawLen := EndPos - AObj.StreamPos;
    { the final end of line does not belong to the data }
    if (RawLen > 0) and (FBuf[AObj.StreamPos + RawLen - 1] = 10) then
      Dec(RawLen);
    if (RawLen > 0) and (FBuf[AObj.StreamPos + RawLen - 1] = 13) then
      Dec(RawLen);
  end;
  AData := Copy(FBuf, AObj.StreamPos, RawLen);
  FStreamStored := RawLen;
  FStreamDecryptFailed := False;

  { with the standard security handler the raw data is encrypted; not for
    xref streams, the /Encrypt dictionary, objects of an object stream and
    the catalog's metadata stream under /EncryptMetadata false;
    a stream with its own /Crypt filter is handled there (ISO 32000-1,
    7.6.5), see GetStreamData }
  if FCryptReady and FCryptStreams and not AObj.NoDecrypt and
    (AObj.OwnerNum >= 0) and (AObj.OwnerNum <> FEncryptNum) and not HasCryptFilter(AObj) and
    not (FCryptMetaClear and (AObj.OwnerNum = ClearMetaNum)) then
    FStreamDecryptFailed := not DecryptBytes(AData, AObj.OwnerNum, AObj.OwnerGen, FCryptStmAes);
  FStreamError := '';
  Result := True;
end;

function TLandrixEInvoicePdfDocument.GetStreamData(AObj: TLandrixEInvoicePdfObject; out AData: TLandrixEInvoicePdfBytes): Boolean;
var
  FilterObj, ParmObj, F, P, O: TLandrixEInvoicePdfObject;
  I, NFilters, Pred, Colors, Bpc, Cols, Early: Integer;
  Raw, Decoded: TLandrixEInvoicePdfBytes;
  FName, CfmName: AnsiString;
  Ok, TooBig: Boolean;
begin
  Result := False;
  AData := nil;
  FStreamTooBig := False;
  if not GetStreamRaw(AObj, Raw) then
    Exit;

  FilterObj := DGet(AObj, 'Filter');
  ParmObj := DGet(AObj, 'DecodeParms');
  if ParmObj = nil then
    ParmObj := DGet(AObj, 'DP');
  if FilterObj = nil then
  begin
    AData := Raw;
    FStreamError := '';
    Result := True;
    Exit;
  end;
  FStreamError := '';
  if FilterObj.Kind = pok_Name then
    NFilters := 1
  else if FilterObj.Kind = pok_Arr then
    NFilters := FilterObj.ArrCount
  else
  begin
    FStreamError := 'invalid /Filter';
    Exit;
  end;

  for I := 0 to NFilters - 1 do
  begin
    if FilterObj.Kind = pok_Name then
      F := FilterObj
    else
      F := Resolve(FilterObj.ArrItem(I));
    if (F = nil) or (F.Kind <> pok_Name) then
    begin
      FStreamError := 'invalid /Filter';
      Exit;
    end;
    FName := F.NameVal;
    if (ParmObj <> nil) and (ParmObj.Kind = pok_Arr) then
      P := Resolve(ParmObj.ArrItem(I))
    else if (ParmObj <> nil) and ParmObj.IsDictLike and (I = 0) then
      P := ParmObj
    else
      P := nil;

    TooBig := False;
    if (FName = 'FlateDecode') or (FName = 'Fl') then
      Ok := FilterFlate(Raw, Decoded, TooBig)
    else if (FName = 'LZWDecode') or (FName = 'LZW') then
    begin
      Early := 1;
      if (P <> nil) and P.IsDictLike then
      begin
        O := DGet(P, 'EarlyChange');
        if (O <> nil) and (O.Kind = pok_Num) and (O.AsInt >= 0) and (O.AsInt <= 1) then
          Early := Integer(O.AsInt);
      end;
      Ok := FilterLZW(Raw, Early, Decoded, TooBig);
    end
    else if (FName = 'ASCIIHexDecode') or (FName = 'AHx') then
      Ok := FilterASCIIHex(Raw, Decoded)
    else if (FName = 'ASCII85Decode') or (FName = 'A85') then
      Ok := FilterASCII85(Raw, Decoded, TooBig)
    else if (FName = 'RunLengthDecode') or (FName = 'RL') then
      Ok := FilterRunLength(Raw, Decoded, TooBig)
    else if FName = 'Crypt' then
    begin
      { /Name of the parameters, Identity by default, passes the data
        through; another name is a crypt filter of /CF in /Encrypt: its
        /CFM /None (the default, ISO 32000-1, Table 25) passes the data
        through too, /V2 (RC4) or /AESV2 (with a 16-byte key) decrypts with
        the document key when the handler is ready, whatever method /StmF
        names (see SetupEncryption); anything else is not supported }
      Decoded := Raw;
      Ok := True;
      O := nil;
      if (P <> nil) and P.IsDictLike then
        O := DGet(P, 'Name');
      if (O <> nil) and ((O.Kind <> pok_Name) or (O.NameVal <> 'Identity')) then
      begin
        CfmName := '';
        if O.Kind = pok_Name then
        begin
          F := DGet(DGet(Resolve(FEncryptRef), 'CF'), O.NameVal);
          if (F <> nil) and F.IsDictLike then
          begin
            CfmName := 'None';
            F := DGet(F, 'CFM');
            if (F <> nil) and (F.Kind = pok_Name) then
              CfmName := F.NameVal;
          end;
        end;
        if CfmName = 'None' then
          // plain data
        else if ((CfmName = 'V2') or ((CfmName = 'AESV2') and (Length(FCryptKey) = 16))) and FCryptReady and
          not AObj.NoDecrypt and (AObj.OwnerNum >= 0) and (AObj.OwnerNum <> FEncryptNum) then
        begin
          Decoded := Copy(Raw, 0, Length(Raw));
          DecryptBytes(Decoded, AObj.OwnerNum, AObj.OwnerGen, CfmName = 'AESV2');
        end
        else
        begin
          FStreamError := 'unsupported crypt filter';
          Ok := False;
        end;
      end;
    end
    else
    begin
      { DCTDecode, JPXDecode etc.: no invoice XML }
      FStreamError := 'unsupported filter /' + AsciiToNative(FName);
      Ok := False;
    end;
    { decoding work, also of attempts that fail; see DecodedBytes }
    FStreamTooBig := TooBig;
    if TooBig then
      FDecodedBytes := FDecodedBytes + LandrixEInvoicePdfObjectMaxStreamSize
    else if Ok then
      FDecodedBytes := FDecodedBytes + Length(Decoded);
    if not Ok then
    begin
      if FStreamError <> '' then
        // already set
      else if TooBig then
        FStreamError := 'decoded stream exceeds ' + IntToStr(LandrixEInvoicePdfObjectMaxStreamSize) + ' bytes'
      else
        FStreamError := 'filter /' + AsciiToNative(FName) + ' failed';
      Exit;
    end;
    Raw := Decoded;

    { predictor after this filter }
    if (P <> nil) and P.IsDictLike then
    begin
      Pred := 1;
      Colors := 1;
      Bpc := 8;
      Cols := 1;
      O := DGet(P, 'Predictor');
      if (O <> nil) and (O.Kind = pok_Num) and (O.AsInt >= 0) and (O.AsInt <= 15) then
        Pred := Integer(O.AsInt);
      if Pred > 1 then
      begin
        O := DGet(P, 'Colors');
        if (O <> nil) and (O.Kind = pok_Num) and (O.AsInt >= -1) and (O.AsInt <= 1024) then
          Colors := Integer(O.AsInt);
        O := DGet(P, 'BitsPerComponent');
        if (O <> nil) and (O.Kind = pok_Num) and (O.AsInt >= -1) and (O.AsInt <= 1024) then
          Bpc := Integer(O.AsInt);
        O := DGet(P, 'Columns');
        if (O <> nil) and (O.Kind = pok_Num) and (O.AsInt >= -1) and (O.AsInt <= MaxInt) then
          Cols := Integer(O.AsInt);
        if not ApplyPredictor(Raw, Pred, Colors, Bpc, Cols, Decoded) then
        begin
          FStreamError := 'predictor ' + IntToStr(Pred) + ' failed';
          Exit;
        end;
        Raw := Decoded;
      end;
    end;
  end;
  AData := Raw;
  FStreamError := '';
  Result := True;
end;

function TLandrixEInvoicePdfDocument.Load(AStream: TStream; out AError: string): Boolean;
var
  Size: Int64;
  I, SxPos, Last: Integer;
  StartOfs: Int64;
  Lex: TLandrixEInvoicePdfLexer;
  Obj, TypeObj: TLandrixEInvoicePdfObject;
begin
  Result := False;
  AError := '';
  FLoadSyntax := FSyntax;
  Size := AStream.Size - AStream.Position;
  if Size <= 0 then
  begin
    AError := 'Empty stream';
    Exit;
  end;
  if Size > LandrixEInvoicePdfObjectMaxFileSize then
  begin
    AError := 'File too large';
    Exit;
  end;
  FreeAndNil(FEnds);
  SetLength(FBuf, Integer(Size));
  AStream.ReadBuffer(FBuf[0], Integer(Size));

  { %PDF- may stand within the first 1024 bytes }
  Last := MinInt(1024, Integer(Length(FBuf)) - 5);
  for I := 0 to Last do
    if MatchAt(FBuf, I, '%PDF-') then
    begin
      FHeaderPos := I;
      Break;
    end;
  if FHeaderPos < 0 then
  begin
    AError := 'Not a PDF file (%PDF- missing)';
    Exit;
  end;

  { follow the /Prev chain from the last startxref }
  StartOfs := 0;
  SxPos := LastIndexOfBytes(FBuf, 'startxref', Integer(Length(FBuf)));
  if SxPos >= 0 then
  begin
    Lex := NewFileLexer;
    try
      Lex.Pos := SxPos + 9;
      if not TokenToInt64(Lex.ReadToken, StartOfs) then
        StartOfs := 0;
    finally
      Lex.Free;
    end;
  end;
  { bytes before %PDF-: the offsets of the file may count from %PDF-
    (ISO 32000-1, 7.5.4 counts them from the start of the file); then the
    whole chain is read shifted by the header position
    DE: Bytes vor %PDF-: die Offsets der Datei koennen ab %PDF- zaehlen
    (ISO 32000-1, 7.5.4 zaehlt sie ab Dateianfang); dann wird die ganze
    Kette um die Kopfposition verschoben gelesen }
  FOffsetShift := 0;
  if (StartOfs > 0) and (FHeaderPos > 0) and not SectionAt(StartOfs) and SectionAt(StartOfs + FHeaderPos) then
  begin
    FOffsetShift := FHeaderPos;
    Inc(StartOfs, FOffsetShift);
  end;
  if StartOfs > 0 then
    try
      ParseXrefChain(StartOfs);
    except
      on EOutOfMemory do
        raise;
      on E: Exception do
      begin
        FRootRef := nil;
        if FSyntax <> nil then
          FSyntax.ChainProblem('xref chain not readable: ' + E.Message);
      end;
    end
  else if FSyntax <> nil then
    FSyntax.ChainProblem('no usable startxref');

  { encryption before the first catalog access: resolving it may load object
    streams, which cannot be unpacked without the key }
  SetupEncryption;

  { no usable catalog: rebuild the object table }
  if Catalog = nil then
  begin
    try
      Reconstruct;
    except
      on EOutOfMemory do
        raise;
      on E: Exception do
      begin
        AError := 'PDF structure not readable: ' + E.Message;
        Exit;
      end;
    end;
    { the reconstruction may have found the trailer and so the /Encrypt }
    SetupEncryption;
    if Catalog = nil then
    begin
      { last attempt: any object with /Type /Catalog }
      for I := 0 to Integer(Length(FXref)) - 1 do
      begin
        if not FXref[I].Known then
          Continue;
        try
          Obj := GetObject(I);
          if (Obj = nil) or not Obj.IsDictLike then
            Continue;
          TypeObj := DGet(Obj, 'Type');
          if (TypeObj <> nil) and (TypeObj.Kind = pok_Name) and (TypeObj.NameVal = 'Catalog') then
          begin
            FRootRef := Obj;
            Break;
          end;
        except
          on EOutOfMemory do
            raise;
          on Exception do
            ; // skip a damaged object
        end;
      end;
    end;
    if Catalog = nil then
    begin
      AError := 'No PDF catalog found';
      Exit;
    end;
  end;
  Result := True;
end;

//==============================================================================
// Text strings, XML detection
//==============================================================================

const
  { PDFDocEncoding (ISO 32000-1, annex D) where it differs from Latin-1:
    $18..$1F and $80..$A0. }
  PdfDocLow: array[$18..$1F] of Word = ($02D8, $02C7, $02C6, $02D9, $02DD, $02DB, $02DA, $02DC);
  PdfDocHigh: array[$80..$A0] of Word = (
    $2022, $2020, $2021, $2026, $2014, $2013, $0192, $2044, $2039, $203A, $2212, $2030,
    $201E, $201C, $201D, $2018, $2019, $201A, $2122, $FB01, $FB02, $0141, $0152, $0160,
    $0178, $017D, $0131, $0142, $0153, $0161, $017E, $009F, $20AC);

function LandrixEInvoicePdfDocChar(AByte: Byte): Word;
begin
  case AByte of
    $18..$1F: Result := PdfDocLow[AByte];
    $80..$A0: Result := PdfDocHigh[AByte];
  else
    Result := AByte;
  end;
end;

{ A PDF text string: UTF-16BE (or LE) with byte order mark, UTF-8 with byte
  order mark (PDF 2.0), else PDFDocEncoding. Zero characters end UTF-16
  text and are dropped from PDFDocEncoding.
  DE: Ein PDF-Textstring: UTF-16BE (oder LE) mit Byte-Order-Mark, UTF-8 mit
  Byte-Order-Mark (PDF 2.0), sonst PDFDocEncoding. Nullzeichen beenden
  UTF-16-Text und entfallen bei PDFDocEncoding. }
function LandrixEInvoicePdfTextToString(const ABytes: TLandrixEInvoicePdfBytes): TLandrixEInvoiceString;
var
  I, N, Count: Integer;
  W: Word;
  Utf8: TLandrixXmlUtf8;
begin
  Result := '';
  N := Integer(Length(ABytes));
  if (N >= 2) and (((ABytes[0] = $FE) and (ABytes[1] = $FF)) or ((ABytes[0] = $FF) and (ABytes[1] = $FE))) then
  begin
    SetLength(Result, (N - 2) div 2);
    Count := 0;
    I := 2;
    while I + 1 < N do
    begin
      if ABytes[0] = $FE then
        W := Word((ABytes[I] shl 8) or ABytes[I + 1])
      else
        W := Word((ABytes[I + 1] shl 8) or ABytes[I]);
      Inc(I, 2);
      if W = 0 then
        Break;
      Inc(Count);
      Result[Count] := WideChar(W);
    end;
    SetLength(Result, Count);
    Exit;
  end;
  if (N >= 3) and (ABytes[0] = $EF) and (ABytes[1] = $BB) and (ABytes[2] = $BF) then
  begin
    Utf8 := '';
    SetLength(Utf8, N - 3);
    for I := 3 to N - 1 do
      Utf8[I - 2] := AnsiChar(ABytes[I]);
    try
      Result := LandrixEInvoiceUtf8ToString(Utf8);
      Exit;
    except
      on EOutOfMemory do
        raise;
      on Exception do
        Result := '';
    end;
  end;
  SetLength(Result, N);
  Count := 0;
  for I := 0 to N - 1 do
  begin
    if ABytes[I] = 0 then
      Continue;
    W := LandrixEInvoicePdfDocChar(ABytes[I]);
    Inc(Count);
    Result[Count] := WideChar(W);
  end;
  SetLength(Result, Count);
end;

function LandrixEInvoicePdfDetectXmlRoot(const AData: TLandrixEInvoicePdfBytes): TLandrixEInvoiceString;
var
  Ns: TLandrixEInvoiceString;
begin
  Result := LandrixEInvoicePdfDetectXmlRootNs(AData, Ns);
end;

function LandrixEInvoicePdfIsInvoiceRoot(const ALocal, ANamespace: TLandrixEInvoiceString): Boolean;
begin
  Result := ((ALocal = 'CrossIndustryInvoice') and
    (ANamespace = 'urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100')) or
    ((ALocal = 'CrossIndustryDocument') and (ANamespace = 'urn:ferd:CrossIndustryDocument:invoice:1p0')) or
    ((ALocal = 'Invoice') and (ANamespace = 'urn:oasis:names:specification:ubl:schema:xsd:Invoice-2')) or
    ((ALocal = 'CreditNote') and (ANamespace = 'urn:oasis:names:specification:ubl:schema:xsd:CreditNote-2'));
end;

{ An attribute value with the predefined entities and character references
  replaced; a character outside ASCII becomes '?' (the invoice namespaces
  are ASCII). }
function DecodeXmlValue(const S: AnsiString): AnsiString;
var
  I, J, N, Code: Integer;
  Ent: AnsiString;
begin
  Result := '';
  SetLength(Result, Length(S));
  N := 0;
  I := 1;
  while I <= Length(S) do
  begin
    Code := -1;
    J := I;
    if S[I] = '&' then
    begin
      J := I + 1;
      while (J <= Length(S)) and (S[J] <> ';') and (J - I < 12) do
        Inc(J);
      if (J <= Length(S)) and (S[J] = ';') then
      begin
        Ent := Copy(S, I + 1, J - I - 1);
        if Ent = 'amp' then
          Code := Ord('&')
        else if Ent = 'lt' then
          Code := Ord('<')
        else if Ent = 'gt' then
          Code := Ord('>')
        else if Ent = 'quot' then
          Code := Ord('"')
        else if Ent = 'apos' then
          Code := Ord('''')
        else if (Length(Ent) > 2) and (Ent[1] = '#') and (Ent[2] = 'x') then
          Code := StrToIntDef('$' + AsciiToNative(Copy(Ent, 3, MaxInt)), -1)
        else if (Length(Ent) > 1) and (Ent[1] = '#') then
          Code := StrToIntDef(AsciiToNative(Copy(Ent, 2, MaxInt)), -1);
      end;
    end;
    Inc(N);
    if Code < 0 then
    begin
      Result[N] := S[I];
      Inc(I);
    end
    else
    begin
      if Code < 128 then
        Result[N] := AnsiChar(Code)
      else
        Result[N] := '?';
      I := J + 1;
    end;
  end;
  SetLength(Result, N);
end;

{ The namespace declared for APrefix in the start tag from APos (behind the
  element name) to its '>'; '' if none. }
function RootNamespace(const AData: TLandrixEInvoicePdfBytes; APos: Integer; const APrefix: AnsiString): AnsiString;
var
  I, NameStart, ValStart, Stop: Integer;
  Quote: Byte;
  Name: AnsiString;
begin
  Result := '';
  I := APos;
  Stop := MinInt(Integer(Length(AData)), APos + 65536);
  while I < Stop do
  begin
    while (I < Stop) and IsPdfWhite(AData[I]) do
      Inc(I);
    if (I >= Stop) or (AData[I] = Ord('>')) or (AData[I] = Ord('/')) then
      Exit;
    NameStart := I;
    while (I < Stop) and not IsPdfWhite(AData[I]) and (AData[I] <> Ord('=')) and (AData[I] <> Ord('>')) do
      Inc(I);
    Name := LandrixEInvoicePdfBytesToAnsi(AData, NameStart, I - NameStart);
    while (I < Stop) and IsPdfWhite(AData[I]) do
      Inc(I);
    if (I >= Stop) or (AData[I] <> Ord('=')) then
      Exit;
    Inc(I);
    while (I < Stop) and IsPdfWhite(AData[I]) do
      Inc(I);
    if (I >= Stop) or ((AData[I] <> Ord('"')) and (AData[I] <> Ord(''''))) then
      Exit;
    Quote := AData[I];
    Inc(I);
    ValStart := I;
    while (I < Stop) and (AData[I] <> Quote) do
      Inc(I);
    if I >= Stop then
      Exit;
    if ((APrefix = '') and (Name = 'xmlns')) or ((APrefix <> '') and (Name = 'xmlns:' + APrefix)) then
    begin
      Result := DecodeXmlValue(LandrixEInvoicePdfBytesToAnsi(AData, ValStart, I - ValStart));
      Exit;
    end;
    Inc(I);
  end;
end;

{ Local name of the XML root element, '' if the data is not XML. Works on
  the bytes, so no XML parser runs (and no external entity is resolved). }
function LandrixEInvoicePdfDetectXmlRootNs(const AData: TLandrixEInvoicePdfBytes;
  out ANamespace: TLandrixEInvoiceString): TLandrixEInvoiceString;
var
  I, Limit, Start, P: Integer;
  S, Prefix: AnsiString;
begin
  Result := '';
  ANamespace := '';
  Limit := MinInt(Integer(Length(AData)), 65536);
  I := 0;
  if (Limit >= 3) and (AData[0] = $EF) and (AData[1] = $BB) and (AData[2] = $BF) then
    I := 3;
  while I < Limit do
  begin
    while (I < Limit) and IsPdfWhite(AData[I]) do
      Inc(I);
    if I >= Limit then
      Exit;
    if AData[I] <> Ord('<') then
      Exit;
    if MatchAt(AData, I, '<?') then
    begin
      P := IndexOfBytes(AData, '?>', I);
      if (P < 0) or (P >= Limit) then
        Exit;
      I := P + 2;
      Continue;
    end;
    if MatchAt(AData, I, '<!--') then
    begin
      P := IndexOfBytes(AData, '-->', I);
      if P < 0 then
        Exit;
      I := P + 3;
      { comments may be longer than the limit }
      if I > Limit then
        Limit := MinInt(Integer(Length(AData)), I + 4096);
      Continue;
    end;
    if MatchAt(AData, I, '<!') then
    begin
      { DOCTYPE: up to the closing > outside an internal subset }
      Inc(I, 2);
      while I < Length(AData) do
      begin
        if AData[I] = Ord('[') then
        begin
          P := IndexOfBytes(AData, ']', I);
          if P < 0 then
            Exit;
          I := P + 1;
          Continue;
        end;
        if AData[I] = Ord('>') then
        begin
          Inc(I);
          Break;
        end;
        Inc(I);
      end;
      if I > Limit then
        Limit := MinInt(Integer(Length(AData)), I + 4096);
      Continue;
    end;
    { root element }
    Inc(I);
    Start := I;
    while (I < Length(AData)) and (AData[I] <> 32) and (AData[I] <> 9) and (AData[I] <> 10) and
      (AData[I] <> 13) and (AData[I] <> Ord('>')) and (AData[I] <> Ord('/')) do
      Inc(I);
    { drop the namespace prefix }
    P := I - 1;
    while (P >= Start) and (AData[P] <> Ord(':')) do
      Dec(P);
    Prefix := '';
    if P >= Start then
    begin
      Prefix := LandrixEInvoicePdfBytesToAnsi(AData, Start, P - Start);
      Start := P + 1;
    end;
    S := LandrixEInvoicePdfBytesToAnsi(AData, Start, I - Start);
    Result := AnsiToText(S);
    ANamespace := AnsiToText(RootNamespace(AData, I, Prefix));
    Exit;
  end;
end;

//==============================================================================
// File specifications
//==============================================================================

constructor TLandrixEInvoicePdfFileSpec.Create;
begin
  inherited Create;
  SpecNum := -1;
  SpecGen := -1;
  AFIndex := -1;
  StreamNum := -1;
  StreamGen := -1;
  ParamsSize := -1;
  DuplicateOf := -1;
end;

function TLandrixEInvoicePdfFileSpec.FileName: TLandrixEInvoiceString;
begin
  if FileNameUF <> '' then
    Result := FileNameUF
  else
    Result := FileNameF;
end;

const
  { occurrences of file specifications read by the collector }
  MaxOccurrences = 10000;

function SameBytes(const A, B: TLandrixEInvoicePdfBytes): Boolean;
var
  I: Integer;
begin
  Result := Length(A) = Length(B);
  if Result then
    for I := 0 to Integer(Length(A)) - 1 do
      if A[I] <> B[I] then
      begin
        Result := False;
        Exit;
      end;
end;

{ <0, 0, >0 as A sorts before, equal to or after B (bytes, ISO 32000-1,
  7.9.6: keys in lexical order). }
function CompareBytes(const A, B: TLandrixEInvoicePdfBytes): Integer;
var
  I, N: Integer;
begin
  N := Integer(Length(A));
  if Integer(Length(B)) < N then
    N := Integer(Length(B));
  for I := 0 to N - 1 do
    if A[I] <> B[I] then
    begin
      Result := Integer(A[I]) - Integer(B[I]);
      Exit;
    end;
  Result := Integer(Length(A)) - Integer(Length(B));
end;

constructor TLandrixEInvoicePdfCollector.Create(ADoc: TLandrixEInvoicePdfDocument);
begin
  inherited Create;
  FDoc := ADoc;
  FItems := TObjectList.Create(True);
  FNameTreeIssues := TStringList.Create;
end;

destructor TLandrixEInvoicePdfCollector.Destroy;
begin
  FNameTreeIssues.Free;
  FItems.Free;
  inherited Destroy;
end;

function TLandrixEInvoicePdfCollector.GetCount: Integer;
begin
  Result := Integer(FItems.Count);
end;

function TLandrixEInvoicePdfCollector.GetItem(AIndex: Integer): TLandrixEInvoicePdfFileSpec;
begin
  Result := TLandrixEInvoicePdfFileSpec(FItems[AIndex]);
end;

procedure TLandrixEInvoicePdfCollector.Issue(const APath, AText: TLandrixEInvoiceString);
begin
  { a hostile tree can produce an issue per entry and visit }
  if FNameTreeIssues.Count < 1000 then
    FNameTreeIssues.Add(string(APath + ': ' + AText))
  else if FNameTreeIssues.Count = 1000 then
    FNameTreeIssues.Add(string(APath + ': further problems not listed'));
end;

procedure TLandrixEInvoicePdfCollector.AddOccurrence(AValue: TLandrixEInvoicePdfObject;
  ARoute: TLandrixEInvoicePdfFileSpecRoute; const APath: TLandrixEInvoiceString; AIndex: Integer;
  const AKey: TLandrixEInvoiceString);
var
  Spec, Ef, Raw, O, Params: TLandrixEInvoicePdfObject;
  Item: TLandrixEInvoicePdfFileSpec;
  I: TLandrixEInvoiceListIndex;
begin
  { the lookups below are linear: bound the work for hostile files }
  Inc(FOccurrences);
  if FOccurrences > MaxOccurrences then
  begin
    FLimitReached := True;
    Exit;
  end;
  Spec := FDoc.Resolve(AValue);
  if (Spec = nil) or not Spec.IsDictLike then
    Exit;
  { the same file specification again: one more way to it }
  for I := 0 to FItems.Count - 1 do
    if TLandrixEInvoicePdfFileSpec(FItems[I]).Spec = Spec then
    begin
      Item := TLandrixEInvoicePdfFileSpec(FItems[I]);
      if ARoute = efr_NameTree then
      begin
        if not (efr_NameTree in Item.Routes) then
        begin
          Item.NameTreePath := APath;
          Item.NameTreeKey := AKey;
        end;
        Inc(Item.NameTreeCount);
      end
      else if Item.AFIndex < 0 then
        Item.AFIndex := AIndex;
      Include(Item.Routes, ARoute);
      Exit;
    end;
  Item := TLandrixEInvoicePdfFileSpec.Create;
  FItems.Add(Item);
  Item.Spec := Spec;
  if (AValue <> nil) and (AValue.Kind = pok_Ref) then
  begin
    Item.SpecNum := AValue.RefNum;
    Item.SpecGen := AValue.RefGen;
  end;
  Item.Routes := [ARoute];
  if ARoute = efr_NameTree then
  begin
    Item.NameTreePath := APath;
    Item.NameTreeKey := AKey;
    Item.NameTreeCount := 1;
  end
  else
    Item.AFIndex := AIndex;
  O := FDoc.DGet(Spec, 'Type');
  if (O <> nil) and (O.Kind = pok_Name) then
    Item.TypeName := O.NameVal;
  O := FDoc.DGet(Spec, 'F');
  if (O <> nil) and (O.Kind = pok_Str) then
  begin
    Item.HasF := True;
    Item.FileNameF := LandrixEInvoicePdfTextToString(O.StrVal);
  end;
  O := FDoc.DGet(Spec, 'UF');
  if (O <> nil) and (O.Kind = pok_Str) then
  begin
    Item.HasUF := True;
    Item.FileNameUF := LandrixEInvoicePdfTextToString(O.StrVal);
  end;
  O := FDoc.DGet(Spec, 'AFRelationship');
  if (O <> nil) and (O.Kind = pok_Name) then
  begin
    Item.HasRelationship := True;
    Item.Relationship := O.NameVal;
  end;
  O := FDoc.DGet(Spec, 'Desc');
  if (O <> nil) and (O.Kind = pok_Str) then
    Item.Description := LandrixEInvoicePdfTextToString(O.StrVal);
  Ef := FDoc.DGet(Spec, 'EF');
  if (Ef = nil) or not Ef.IsDictLike then
    Exit;
  { /F is the normal case, /UF the Unicode variant of the same stream; a
    key whose reference leads nowhere or to null counts as absent }
  O := FDoc.Resolve(Ef.RawGet('F'));
  Item.HasEmbeddedF := (O <> nil) and (O.Kind <> pok_Null);
  O := FDoc.Resolve(Ef.RawGet('UF'));
  Item.HasEmbeddedUF := (O <> nil) and (O.Kind <> pok_Null);
  Raw := Ef.RawGet('F');
  O := FDoc.Resolve(Raw);
  if (O = nil) or (O.Kind = pok_Null) then
  begin
    Raw := Ef.RawGet('UF');
    O := FDoc.Resolve(Raw);
  end;
  if (O = nil) or (O.Kind = pok_Null) then
  begin
    Raw := Ef.RawGet('DOS');
    O := FDoc.Resolve(Raw);
  end;
  if (O = nil) or (O.Kind <> pok_Stream) then
    Exit;
  Item.Stream := O;
  if Raw.Kind = pok_Ref then
  begin
    Item.StreamNum := Raw.RefNum;
    Item.StreamGen := Raw.RefGen;
  end;
  for I := 0 to FItems.Count - 2 do
    if TLandrixEInvoicePdfFileSpec(FItems[I]).Stream = O then
    begin
      Item.DuplicateOf := Integer(I);
      Break;
    end;
  O := FDoc.DGet(Item.Stream, 'Type');
  if (O <> nil) and (O.Kind = pok_Name) then
    Item.StreamType := O.NameVal;
  O := FDoc.DGet(Item.Stream, 'Subtype');
  if (O <> nil) and (O.Kind = pok_Name) then
    Item.Subtype := O.NameVal;
  Params := FDoc.DGet(Item.Stream, 'Params');
  if (Params <> nil) and Params.IsDictLike then
  begin
    Item.HasParams := True;
    O := FDoc.DGet(Params, 'Size');
    if (O <> nil) and (O.Kind = pok_Num) then
      Item.ParamsSize := O.AsInt;
    O := FDoc.DGet(Params, 'ModDate');
    if (O <> nil) and (O.Kind = pok_Str) then
    begin
      Item.HasModDate := True;
      Item.ModDate := LandrixEInvoicePdfTextToString(O.StrVal);
    end;
  end;
end;

{ A node of the name tree (ISO 32000-1, 7.9.6): the root has /Kids or
  /Names, an intermediate node /Kids, a leaf /Names; every node but the
  root has /Limits with the least and the greatest key below it; keys are
  strings in ascending lexical order across the whole tree. }
procedure TLandrixEInvoicePdfCollector.WalkNameTree(ANode: TLandrixEInvoicePdfObject;
  const APath: TLandrixEInvoiceString; ADepth: Integer; ARoot: Boolean; out ALeast,
  AGreatest: TLandrixEInvoicePdfBytes; out AHasKeys: Boolean);
var
  NamesArr, KidsArr, Key, Limits, Lo, Hi: TLandrixEInvoicePdfObject;
  KidLeast, KidGreatest: TLandrixEInvoicePdfBytes;
  KidHasKeys: Boolean;
  I: Integer;
begin
  ALeast := nil;
  AGreatest := nil;
  AHasKeys := False;
  { every visit counts, also of a shared node or a non-dictionary, so a
    /Kids array of many references to one node cannot multiply the work }
  Inc(FNodeCount);
  if FNodeCount > 100000 then
  begin
    FLimitReached := True;
    Exit;
  end;
  if (ANode = nil) or not ANode.IsDictLike then
  begin
    Issue(APath, 'node is no dictionary');
    Exit;
  end;
  if ADepth > LandrixEInvoicePdfObjectMaxDepth then
  begin
    FLimitReached := True;
    Exit;
  end;
  NamesArr := FDoc.DGet(ANode, 'Names');
  KidsArr := FDoc.DGet(ANode, 'Kids');
  if (NamesArr <> nil) and (KidsArr <> nil) then
    Issue(APath, 'node has both /Names and /Kids')
  else if (NamesArr = nil) and (KidsArr = nil) then
    Issue(APath, 'node has neither /Names nor /Kids');
  { leaf: /Names [(key) spec (key) spec ...] }
  if (NamesArr <> nil) and (NamesArr.Kind = pok_Arr) then
  begin
    if Odd(NamesArr.ArrCount) then
      Issue(APath + '/Names', 'odd number of entries');
    I := 0;
    while (I + 1 < NamesArr.ArrCount) and not FLimitReached do
    begin
      Key := FDoc.Resolve(NamesArr.ArrItem(I));
      if (Key = nil) or (Key.Kind <> pok_Str) then
        Issue(APath + '/Names[' + TLandrixEInvoiceString(IntToStr(I)) + ']', 'key is no string')
      else
      begin
        if FHasPreviousKey and (CompareBytes(FPreviousKey, Key.StrVal) >= 0) then
          Issue(APath + '/Names[' + TLandrixEInvoiceString(IntToStr(I)) + ']',
            'key not in ascending lexical order (unsorted or twice)');
        FPreviousKey := Key.StrVal;
        FHasPreviousKey := True;
        if not AHasKeys or (CompareBytes(Key.StrVal, ALeast) < 0) then
          ALeast := Key.StrVal;
        if not AHasKeys or (CompareBytes(Key.StrVal, AGreatest) > 0) then
          AGreatest := Key.StrVal;
        AHasKeys := True;
      end;
      if (Key <> nil) and (Key.Kind = pok_Str) then
        AddOccurrence(NamesArr.ArrItem(I + 1), efr_NameTree,
          APath + '/Names[' + TLandrixEInvoiceString(IntToStr(I + 1)) + ']', I + 1,
          LandrixEInvoicePdfTextToString(Key.StrVal))
      else
        AddOccurrence(NamesArr.ArrItem(I + 1), efr_NameTree,
          APath + '/Names[' + TLandrixEInvoiceString(IntToStr(I + 1)) + ']', I + 1, '');
      Inc(I, 2);
    end;
  end
  else if NamesArr <> nil then
    Issue(APath + '/Names', 'is no array');
  { inner node: /Kids [node node ...] }
  if (KidsArr <> nil) and (KidsArr.Kind = pok_Arr) then
  begin
    for I := 0 to KidsArr.ArrCount - 1 do
    begin
      if FLimitReached then
        Break;
      WalkNameTree(FDoc.Resolve(KidsArr.ArrItem(I)), APath + '/Kids[' + TLandrixEInvoiceString(IntToStr(I)) + ']',
        ADepth + 1, False, KidLeast, KidGreatest, KidHasKeys);
      if KidHasKeys then
      begin
        if not AHasKeys or (CompareBytes(KidLeast, ALeast) < 0) then
          ALeast := KidLeast;
        if not AHasKeys or (CompareBytes(KidGreatest, AGreatest) > 0) then
          AGreatest := KidGreatest;
        AHasKeys := True;
      end;
    end;
  end
  else if KidsArr <> nil then
    Issue(APath + '/Kids', 'is no array');
  Limits := FDoc.DGet(ANode, 'Limits');
  if ARoot then
    Exit;
  if (Limits = nil) or (Limits.Kind <> pok_Arr) or (Limits.ArrCount <> 2) then
    Issue(APath, 'no /Limits with two keys')
  else
  begin
    Lo := FDoc.Resolve(Limits.ArrItem(0));
    Hi := FDoc.Resolve(Limits.ArrItem(1));
    if (Lo = nil) or (Lo.Kind <> pok_Str) or (Hi = nil) or (Hi.Kind <> pok_Str) then
      Issue(APath + '/Limits', 'keys are no strings')
    else if AHasKeys and (not SameBytes(Lo.StrVal, ALeast) or not SameBytes(Hi.StrVal, AGreatest)) then
      Issue(APath + '/Limits', 'do not match the least and the greatest key');
  end;
end;

procedure TLandrixEInvoicePdfCollector.Collect;
var
  Cat, Names, Ef, Af: TLandrixEInvoicePdfObject;
  Least, Greatest: TLandrixEInvoicePdfBytes;
  HasKeys: Boolean;
  I: Integer;
begin
  FItems.Clear;
  FOccurrences := 0;
  FLimitReached := False;
  FNameTreeIssues.Clear;
  FNodeCount := 0;
  FPreviousKey := nil;
  FHasPreviousKey := False;
  FHasNameTree := False;
  FHasAF := False;
  Cat := FDoc.Catalog;
  if Cat = nil then
    Exit;
  Names := FDoc.DGet(Cat, 'Names');
  if (Names <> nil) and Names.IsDictLike then
  begin
    Ef := FDoc.DGet(Names, 'EmbeddedFiles');
    if (Ef <> nil) and Ef.IsDictLike then
    begin
      FHasNameTree := True;
      WalkNameTree(Ef, '/Root/Names/EmbeddedFiles', 0, True, Least, Greatest, HasKeys);
    end;
  end;
  Af := FDoc.DGet(Cat, 'AF');
  if (Af <> nil) and (Af.Kind = pok_Arr) then
  begin
    FHasAF := True;
    for I := 0 to Af.ArrCount - 1 do
      AddOccurrence(Af.ArrItem(I), efr_AF, '/Root/AF[' + TLandrixEInvoiceString(IntToStr(I)) + ']', I, '');
  end;
end;

end.
