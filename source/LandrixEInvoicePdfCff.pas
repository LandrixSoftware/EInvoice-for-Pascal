{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ A CFF font program (FontFile3 /Type1C or /CIDFontType0C, or the "CFF "
  table of an OpenType program) read as veraPDF reads it for the PDF/A font
  rules: header, Name, Top DICT, String and Global Subrs INDEX; then for a
  CID-keyed font (ROS in the Top DICT) CharStrings, charset, FDSelect and
  FDArray with the Private DICTs and local Subrs, otherwise Private DICT,
  local Subrs, CharStrings, encoding and charset; then the glyph widths
  from the Type 2 charstrings (for a subset font all of them while reading).
  A read past the end or an unknown charset or FDSelect format rejects the
  program; INDEX offsets that decrease and a predefined charset shorter
  than the glyphs stop veraPDF. A bad INDEX, number, operand count or
  string ID and a seek past the end are taken as a rejection or a stop
  (see LandrixEInvoicePdfFontProgram), as are the charstring cases taken
  as stops.

  DE: Ein CFF-Fontprogramm (FontFile3 /Type1C oder /CIDFontType0C oder die
  Tabelle "CFF " eines OpenType-Programms), gelesen wie veraPDF es fuer die
  PDF/A-Schriftregeln liest: Header, Name-, Top-DICT-, String- und
  Global-Subrs-INDEX; dann fuer eine CID-Schrift (ROS im Top DICT)
  CharStrings, Charset, FDSelect und FDArray mit den Private DICTs und
  lokalen Subrs, sonst Private DICT, lokale Subrs, CharStrings, Kodierung
  und Charset; dann die Glyphbreiten aus den Type-2-Charstrings (bei einer
  Teilmengen-Schrift alle schon beim Lesen). Ein Lesen ueber das Ende oder
  ein unbekanntes Charset- oder FDSelect-Format lehnt das Programm ab;
  fallende INDEX-Offsets und ein vordefiniertes Charset, das kuerzer ist
  als die Glyphen, lassen veraPDF abbrechen. Ein fehlerhafter INDEX, eine
  fehlerhafte Zahl, Operandenzahl oder String-ID und ein Seek ueber das
  Ende gelten als Ablehnung oder Abbruch (siehe
  LandrixEInvoicePdfFontProgram), ebenso die als Abbruch genommenen
  Charstring-Faelle. }

{ API: internal. May change in any release; use the facade LandrixEInvoice
  or the stable units instead.
  DE: API: intern. Kann sich in jeder Version aendern; stattdessen die
  Fassade LandrixEInvoice oder die stabilen Units verwenden. }

unit LandrixEInvoicePdfCff;

{$I LandrixEInvoice.inc}

interface

uses
  LandrixEInvoicePdfObjects, LandrixEInvoicePdfFontProgram;

type
  { An INDEX: the offsets (as 32-bit values) and where its data lie.
    DE: Ein INDEX: die Offsets (als 32-Bit-Werte) und wo seine Daten
    liegen. }
  TLandrixEInvoicePdfCffIndex = record
    Start: Int64;
    Count: Integer;
    OffSize: Integer;
    Offs: array of Int64;
    DataStart: Int64;
    DataLen: Int64;
  end;

  { A DICT or charstring number: an integer, or a real (single precision)
    with its integer part; Unsure: the real is not decided.
    DE: Eine DICT- oder Charstring-Zahl: eine Ganzzahl oder eine reelle Zahl
    (einfache Genauigkeit) mit ihrem ganzzahligen Teil; Unsure: die reelle
    Zahl ist nicht entschieden. }
  TLandrixEInvoicePdfCffNum = record
    IsInt: Boolean;
    Int: Int64;
    Real: Single;
    Unsure: Boolean;
  end;

  { The outcome of a glyph width: a value, not decided, or veraPDF stops.
    DE: Das Ergebnis einer Glyphbreite: ein Wert, nicht entschieden, oder
    veraPDF bricht ab. }
  TLandrixEInvoicePdfCffWidthKind = (pcw_Value, pcw_Undecided, pcw_Stops);

  { A CFF program as veraPDF reads it.
    DE: Ein CFF-Programm, wie veraPDF es liest. }
  TLandrixEInvoicePdfCffProgram = class(TLandrixEInvoicePdfFontProgram)
  private
    FData: TLandrixEInvoicePdfBytes;
    FSubset: Boolean;
    FView: Boolean;
    FIsCid: Boolean;
    FStack: array of TLandrixEInvoicePdfCffNum;
    FStackLen: Integer;
    FStrings: TLandrixEInvoicePdfCffIndex;
    FGSubrs: TLandrixEInvoicePdfCffIndex;
    FCharStrings: TLandrixEInvoicePdfCffIndex;
    FCharStringType: Integer;
    FCharsetOffset: Int64;
    FCsOffset: Int64;
    FPrivSize: Int64;
    FPrivOffset: Int64;
    FEncOffset: Int64;
    FFdArrayOffset: Int64;
    FFdSelectOffset: Int64;
    FSubrsOffset: Int64;
    FDefaultWidthX: Integer;
    FNominalWidthX: Integer;
    FRos: Boolean;
    { looking for ROS: the Encoding operator reads no operand }
    FScan: Boolean;
    FMatrix: array[0..5] of Single;
    FHasMatrix: Boolean;
    FMatrixUnsure: Boolean;
    { per font DICT (one for a font that is not CID-keyed) }
    FFdCount: Integer;
    FFdNominal: array of Integer;
    FFdDefault: array of Integer;
    FFdBias: array of Integer;
    FFdLocal: array of TLandrixEInvoicePdfCffIndex;
    FFdMatrix: array of array of Single;
    FFdIsDefault: array of Boolean;
    FFdUnsure: array of Boolean;
    FFdSelect: array of Integer;
    FHasFdSelect: Boolean;
    { the glyphs }
    FGlyphCount: Integer;
    FGidNames: array of AnsiString;
    { the glyph IDs with a name (0 to FNameCount - 1), the bytes of the names
      and the longest }
    FNameCount: Integer;
    FNameBytes: Int64;
    FMaxNameLen: Integer;
    { the glyph IDs ordered by name, then glyph ID (built on first use) }
    FSorted: array of Integer;
    FSortedDone: Boolean;
    FEncKind: Integer;
    FEncoding: array[0..255] of Integer;
    FCidGid: array of Integer;
    FDefaultCharset: Boolean;
    FWidths: array of Single;
    FWidthKinds: array of TLandrixEInvoicePdfCffWidthKind;
    FMayStop: Boolean;
    FMayOpen: Boolean;
    FWork: Int64;
    procedure Parse(R: TLandrixEInvoicePdfFontReader);
    procedure SeekTo(R: TLandrixEInvoicePdfFontReader; AOffset: Int64);
    function ReadIndex(R: TLandrixEInvoicePdfFontReader): TLandrixEInvoicePdfCffIndex;
    function IndexGet(const AIndex: TLandrixEInvoicePdfCffIndex; N: Integer;
      out ABytes: TLandrixEInvoicePdfBytes): Integer;
    procedure Charge(R: TLandrixEInvoicePdfFontReader; AAmount: Int64);
    function ReadNumber(R: TLandrixEInvoicePdfFontReader): TLandrixEInvoicePdfCffNum;
    procedure Push(const N: TLandrixEInvoicePdfCffNum);
    function Operand(R: TLandrixEInvoicePdfFontReader; AFromTop: Integer): TLandrixEInvoicePdfCffNum;
    function StringBySid(R: TLandrixEInvoicePdfFontReader; ASid: Int64): AnsiString;
    procedure TopDictUnit(R: TLandrixEInvoicePdfFontReader);
    procedure PrivateDictUnit(R: TLandrixEInvoicePdfFontReader);
    function ContainsRos(R: TLandrixEInvoicePdfFontReader; ABegin, AEnd: Int64): Boolean;
    function LocalSubrs(R: TLandrixEInvoicePdfFontReader; out ABias: Integer;
      out AIndex: TLandrixEInvoicePdfCffIndex): Boolean;
    procedure ParsePlain(R: TLandrixEInvoicePdfFontReader; ABegin, AEnd: Int64);
    procedure ParseCid(R: TLandrixEInvoicePdfFontReader; ABegin, AEnd: Int64);
    procedure ReadEncoding(R: TLandrixEInvoicePdfFontReader);
    procedure ReadPlainCharset(R: TLandrixEInvoicePdfFontReader);
    procedure ReadCidCharset(R: TLandrixEInvoicePdfFontReader);
    procedure ReadFdSelect(R: TLandrixEInvoicePdfFontReader);
    procedure ReadFontDicts(R: TLandrixEInvoicePdfFontReader);
    procedure SetCid(ACid, AGid: Integer);
    procedure ComputeWidths(R: TLandrixEInvoicePdfFontReader);
    function CharstringWidth(AGid: Integer; out AKind: Integer; out ANum: TLandrixEInvoicePdfCffNum): Boolean;
    function ActualWidth(AGid: Integer; AHasNum: Boolean; const ANum: TLandrixEInvoicePdfCffNum;
      var AKind: TLandrixEInvoicePdfCffWidthKind): Single;
    function GetCidCount: Integer;
    procedure SortNames;
  public
    { Reads AData (the decoded program); ASmall: it is shorter than
      LandrixEInvoicePdfFontMemoryLimit bytes; ASubset: the
      font name has a subset tag (veraPDF then computes every width while
      reading); AOpenType: AData is an OpenType program whose "CFF " table
      is read.
      DE: Liest AData (das dekodierte Programm); ASmall: es ist kuerzer als
      LandrixEInvoicePdfFontMemoryLimit Bytes;
      ASubset: der Schriftname hat ein Teilmengen-Kennzeichen (veraPDF
      berechnet dann alle Breiten schon beim Lesen); AOpenType: AData ist
      ein OpenType-Programm, dessen Tabelle "CFF " gelesen wird. }
    constructor Create(const AData: TLandrixEInvoicePdfBytes; ASmall, ASubset, AOpenType: Boolean);
    { The width of glyph AGid as veraPDF computes it (-1 for a glyph it has
      no width for), and whether it is decided or veraPDF stops on it.
      DE: Die Breite der Glyphe AGid, wie veraPDF sie berechnet (-1 fuer
      eine Glyphe ohne Breite), und ob sie entschieden ist oder veraPDF
      dabei abbricht. }
    function Width(AGid: Integer; out AKind: TLandrixEInvoicePdfCffWidthKind): Single;
    { CID-keyed (ROS in the Top DICT). DE: CID-basiert (ROS im Top DICT). }
    property IsCid: Boolean read FIsCid;
    { The number of charstrings. DE: Die Zahl der Charstrings. }
    property GlyphCount: Integer read FGlyphCount;
    { For a font without a subset tag: a glyph whose width makes veraPDF
      stop (MayStop) or is not decided (MayOpen) when it is shown.
      DE: Fuer eine Schrift ohne Teilmengen-Kennzeichen: eine Glyphe, deren
      Breite veraPDF abbrechen laesst (MayStop) oder nicht entschieden ist
      (MayOpen), wenn sie gezeigt wird. }
    property MayStop: Boolean read FMayStop;
    property MayOpen: Boolean read FMayOpen;
    { The work done (INDEX entries, glyph names, charstring bytes).
      DE: Die geleistete Arbeit (INDEX-Eintraege, Glyphnamen,
      Charstring-Bytes). }
    property Work: Int64 read FWork;
    property CidCount: Integer read GetCidCount;
    { For a font that is not CID-keyed: the glyph a name of the charset
      leads to (where several glyphs have the name, the last), -1 for a
      name the charset does not have.
      DE: Fuer eine nicht CID-basierte Schrift: die Glyphe, zu der ein Name
      des Charsets fuehrt (haben mehrere Glyphen den Namen, die letzte), -1
      fuer einen Namen, den das Charset nicht hat. }
    function GidOfName(const AName: AnsiString): Integer;
    { For a font that is not CID-keyed: the name the program's own encoding
      gives ACode (Standard or Expert by the predefined tables, else the
      charset name of the glyph the encoding gives), .notdef where it gives
      none.
      DE: Fuer eine nicht CID-basierte Schrift: der Name, den die eigene
      Kodierung des Programms ACode gibt (Standard oder Expert ueber die
      vordefinierten Tabellen, sonst der Charset-Name der Glyphe, die die
      Kodierung gibt), .notdef, wo sie keinen gibt. }
    function BuiltinName(ACode: Integer): AnsiString;
    { For a font that is not CID-keyed with an encoding of its own: the
      glyph ACode (0 to 255) leads to (one more than the encoding entry,
      also for a code the encoding leaves out); -1 for the Standard or
      Expert encoding or another code.
      DE: Fuer eine nicht CID-basierte Schrift mit eigener Kodierung: die
      Glyphe, zu der ACode (0 bis 255) fuehrt (eins mehr als der Eintrag
      der Kodierung, auch fuer einen Code, den die Kodierung auslaesst); -1
      fuer die Kodierung Standard oder Expert oder einen anderen Code. }
    function CodeGid(ACode: Integer): Integer;
    { For a CID-keyed font: the glyph of ACid in the charset, -1 none.
      DE: Fuer eine CID-basierte Schrift: die Glyphe von ACid im Charset,
      -1 keine. }
    function CidGid(ACid: Integer): Integer;
    { A CID-keyed font whose charset format is unknown: veraPDF then takes
      the CID as the glyph ID, and no CID other than 0 belongs to the font.
      DE: Eine CID-basierte Schrift mit unbekanntem Charset-Format: veraPDF
      nimmt dann die CID als Glyph-ID, und keine CID ausser 0 gehoert zur
      Schrift. }
    property CidsAsGlyphs: Boolean read FDefaultCharset;
    { The bytes of all charset names and the longest name (the cost of the
      name lookups).
      DE: Die Bytes aller Charset-Namen und der laengste Name (die Kosten
      der Namenssuche). }
    property NameBytes: Int64 read FNameBytes;
    property MaxNameLen: Integer read FMaxNameLen;
    { For a font that is not CID-keyed: compares the glyph names of the
      program with ANames (any order, repeats allowed) as 6.2.11.4.2-1 does:
      AHasExtra and AExtra a name of ANames that no glyph has, AHasMissing
      and AMissing a glyph name other than .notdef that ANames lacks. False
      (not decided) for a CID-keyed font, a glyph other than glyph 0 named
      .notdef and a charset whose names do not match the glyphs one to one.
      DE: Fuer eine nicht CID-basierte Schrift: vergleicht die Glyphnamen
      des Programms mit ANames (beliebige Reihenfolge, Wiederholungen
      erlaubt) wie 6.2.11.4.2-1: AHasExtra und AExtra ein Name aus ANames,
      den keine Glyphe hat, AHasMissing und AMissing ein Glyphname ausser
      .notdef, der in ANames fehlt. False (nicht entschieden) fuer eine
      CID-basierte Schrift, eine Glyphe ausser Glyphe 0 mit dem Namen
      .notdef und ein Charset, dessen Namen nicht eins zu eins zu den
      Glyphen passen. }
    function CompareNames(const ANames: array of AnsiString; out AHasMissing, AHasExtra: Boolean;
      out AMissing, AExtra: AnsiString): Boolean;
  end;

const
  { The work this reader does at most before it leaves a program undecided.
    DE: So viel Arbeit leistet dieser Leser hoechstens, bevor er ein
    Programm unentschieden laesst. }
  LandrixEInvoicePdfCffMaxWork = 4000000;

implementation

uses
  SysUtils, LandrixEInvoicePdfGlyphList;

const
  { an INDEX holds at most this many data bytes }
  MaxIndexData = 100000000;
  { charstrings with this many data bytes or more are read from the file }
  CharStringsMemoryLimit = 10240;
  { subroutine calls this deep are not followed (not decided) }
  MaxCallDepth = 64;
  { an INDEX element or charstring this large is not copied here }
  MaxElement = 16000000;
  { a DICT stack this deep is not followed }
  MaxDictStack = 65536;
  { a font matrix entry this large is not multiplied here }
  MaxMatrixValue = 1000000000000000000.0;
  { the bits of 0.001 as a single }
  DefaultScaleBits = $3A83126F;

type
  TBits = record
    case Integer of
      0: (S: Single);
      1: (C: Cardinal);
  end;

function Narrow32(N: Int64): Int64;
begin
  Result := N and $FFFFFFFF;
  if Result > $7FFFFFFF then
    Result := Result - $100000000;
end;

{ A + B with 64-bit wrap (the sums of DICT values). }
function AddWrap(A, B: Int64): Int64;
begin
  if (B > 0) and (A > High(Int64) - B) then
    Result := Low(Int64) + (A - (High(Int64) - B) - 1)
  else if (B < 0) and (A < Low(Int64) - B) then
    Result := High(Int64) - (Low(Int64) - B - A - 1)
  else
    Result := A + B;
end;

function IntNum(V: Int64): TLandrixEInvoicePdfCffNum;
begin
  Result.IsInt := True;
  Result.Int := V;
  Result.Real := V;
  Result.Unsure := False;
end;

{ A real; its integer part truncated toward zero. }
function RealNum(V: Single; AUnsure: Boolean): TLandrixEInvoicePdfCffNum;
begin
  Result.IsInt := False;
  Result.Real := V;
  Result.Unsure := AUnsure;
  if V >= 9223372036854775808.0 then
    Result.Int := High(Int64)
  else if V < -9223372036854775808.0 then
    Result.Int := Low(Int64)
  else
    Result.Int := Trunc(V);
end;

{ The single nearest to the decimal text AText (digits, '.', 'E', 'E-',
  '-' as the nibbles give them); False where the text is no number.
  AUnsure: the value lies so close to the middle of two singles
  that the rounding is not decided. }
function DecimalToSingle(const AText: AnsiString; out AValue: Single; out AUnsure: Boolean): Boolean;
var
  I, Digits, Frac, Exp10, ExpSign, ExpDigits: Integer;
  Neg, Dot, Any: Boolean;
  M, D, Mid: Double;
  B: TBits;
  Other: Single;
begin
  Result := False;
  AValue := 0;
  AUnsure := False;
  I := 1;
  Neg := False;
  if (I <= Length(AText)) and (AText[I] = '-') then
  begin
    Neg := True;
    Inc(I);
  end;
  M := 0;
  Digits := 0;
  Frac := 0;
  Dot := False;
  Any := False;
  while I <= Length(AText) do
  begin
    if (AText[I] >= '0') and (AText[I] <= '9') then
    begin
      Any := True;
      if (Digits > 0) or (AText[I] <> '0') then
      begin
        if Digits < 18 then
        begin
          M := M * 10 + (Ord(AText[I]) - Ord('0'));
          Inc(Digits);
          if Dot then
            Inc(Frac);
        end
        else
        begin
          { further digits are not exact here }
          AUnsure := True;
          if not Dot then
            Dec(Frac);
        end;
      end
      else if Dot then
        Inc(Frac);
    end
    else if (AText[I] = '.') and not Dot then
      Dot := True
    else
      Break;
    Inc(I);
  end;
  if not Any then
    Exit;
  Exp10 := 0;
  if I <= Length(AText) then
  begin
    if AText[I] <> 'E' then
      Exit;
    Inc(I);
    ExpSign := 1;
    if (I <= Length(AText)) and (AText[I] = '-') then
    begin
      ExpSign := -1;
      Inc(I);
    end;
    ExpDigits := 0;
    while (I <= Length(AText)) and (AText[I] >= '0') and (AText[I] <= '9') do
    begin
      if Exp10 < 100000 then
        Exp10 := Exp10 * 10 + (Ord(AText[I]) - Ord('0'));
      Inc(ExpDigits);
      Inc(I);
    end;
    if (ExpDigits = 0) or (I <= Length(AText)) then
      Exit;
    Exp10 := Exp10 * ExpSign;
  end;
  Result := True;
  Exp10 := Exp10 - Frac;
  if M = 0 then
  begin
    AValue := 0;
    if Neg then
      AValue := -AValue;
    Exit;
  end;
  if (Exp10 + Digits > 40) then
  begin
    { beyond the largest single: infinity }
    B.C := $7F800000;
    AValue := B.S;
    if Neg then
      AValue := -AValue;
    AUnsure := AUnsure or (Exp10 + Digits < 42);
    Exit;
  end;
  if Exp10 + Digits < -46 then
  begin
    AValue := 0;
    if Neg then
      AValue := -AValue;
    AUnsure := AUnsure or (Exp10 + Digits > -48);
    Exit;
  end;
  D := M;
  if (Exp10 > 22) or (Exp10 < -22) then
    AUnsure := True;
  while Exp10 > 0 do
  begin
    D := D * 10;
    Dec(Exp10);
  end;
  while Exp10 < 0 do
  begin
    D := D / 10;
    Inc(Exp10);
  end;
  { at or above the largest single plus half its last unit (2^103):
    infinity }
  B.C := $7F7FFFFF;
  Other := 1;
  for I := 1 to 103 do
    Other := Other * 2;
  Mid := B.S;
  Mid := Mid + Other;
  if D >= Mid then
  begin
    B.C := $7F800000;
    AValue := B.S;
    if Neg then
      AValue := -AValue;
    AUnsure := True;
    Exit;
  end;
  AValue := D;
  { the neighbour of AValue toward D and the middle between them }
  B.S := AValue;
  if (D > AValue) and (B.C >= $7F7FFFFF) then
  begin
    { next to the largest single: not decided here }
    AUnsure := True;
    if Neg then
      AValue := -AValue;
    Exit;
  end;
  if D > AValue then
    Inc(B.C)
  else if B.C > 0 then
    Dec(B.C);
  Other := B.S;
  Mid := Other;
  Mid := (Mid + AValue) / 2;
  if Abs(D - Mid) * 100000000000000 <= Abs(Mid) then
    AUnsure := True;
  { beyond the largest finite single }
  B.C := $7F7FFFFF;
  if Abs(D) > B.S then
    AUnsure := True;
  if Neg then
    AValue := -AValue;
end;

constructor TLandrixEInvoicePdfCffProgram.Create(const AData: TLandrixEInvoicePdfBytes;
  ASmall, ASubset, AOpenType: Boolean);
var
  R: TLandrixEInvoicePdfFontReader;
  Tables, I, J, K: Integer;
  Tag, Offset, Len, N, P: Int64;
  Sub: TLandrixEInvoicePdfBytes;

  function Raw(APos: Int64): Integer;
  begin
    { the table directory: a byte past the end reads as 255 }
    if APos < N then
      Result := AData[Integer(APos)]
    else
      Result := 255;
  end;

begin
  inherited Create;
  Sub := nil;
  FLoad := pfl_Accepted;
  FSubset := ASubset;
  FData := AData;
  if AOpenType then
  begin
    { the first "CFF " record of the table directory }
    N := Length(AData);
    Tables := Raw(4) * 256 + Raw(5);
    Offset := -1;
    Len := 0;
    P := 12;
    for I := 0 to Tables - 1 do
    begin
      Tag := 0;
      for J := 0 to 3 do
        Tag := Tag * 256 + Raw(P + J);
      if Tag = $43464620 then
      begin
        Offset := 0;
        Len := 0;
        for K := 8 to 11 do
          Offset := Offset * 256 + Raw(P + K);
        for K := 12 to 15 do
          Len := Len * 256 + Raw(P + K);
        Break;
      end;
      Inc(P, 16);
    end;
    if Offset < 0 then
    begin
      FLoad := pfl_Rejected;
      FReason := 'OpenType program without a CFF table';
      Exit;
    end;
    if ASmall then
    begin
      if (Offset <= 0) or (Offset >= N) or (Offset + Len > N) then
      begin
        FLoad := pfl_Rejected;
        FReason := 'CFF table outside the OpenType program';
        Exit;
      end;
      { seeks past the end of such a table: not decided }
      FView := True;
    end
    else
    begin
      if Offset > N then
      begin
        FLoad := pfl_Rejected;
        FReason := 'CFF table outside the OpenType program';
        Exit;
      end;
      if Len > N - Offset then
        Len := N - Offset;
    end;
    SetLength(Sub, Integer(Len));
    for I := 0 to Integer(Len) - 1 do
      Sub[I] := AData[Integer(Offset) + I];
    FData := Sub;
  end;
  R := TLandrixEInvoicePdfFontReader.Create(Self, FData, ASmall);
  try
    try
      Parse(R);
    except
      on ELandrixEInvoicePdfFontStop do
        ;
      on EMathError do
      begin
        { an overflow or invalid operation: not decided }
        FLoad := pfl_Undecided;
        FReason := 'floating-point arithmetic out of range';
      end;
    end;
  finally
    R.Free;
  end;
end;

procedure TLandrixEInvoicePdfCffProgram.SeekTo(R: TLandrixEInvoicePdfFontReader; AOffset: Int64);
begin
  if FView and (AOffset > R.Len) then
    R.Undecided('seek past the CFF table of an OpenType program');
  R.Seek(AOffset);
end;

function TLandrixEInvoicePdfCffProgram.ReadIndex(R: TLandrixEInvoicePdfFontReader): TLandrixEInvoicePdfCffIndex;
var
  I, K: Integer;
  V: Int64;
begin
  Result.Start := R.Pos;
  Result.Offs := nil;
  Result.OffSize := 0;
  Result.Count := R.ReadUShort;
  if Result.Count = 0 then
  begin
    Result.DataStart := R.Pos;
    Result.DataLen := 0;
    Exit;
  end;
  Result.OffSize := R.ReadByte;
  if (Result.OffSize < 1) or (Result.OffSize > 4) then
    R.Reject('bad INDEX offset size');
  SetLength(Result.Offs, Result.Count + 1);
  for I := 0 to Result.Count do
  begin
    V := 0;
    for K := 1 to Result.OffSize do
      V := V * 256 + R.ReadByte;
    Result.Offs[I] := Narrow32(V);
  end;
  Inc(FWork, Result.Count);
  if FWork > LandrixEInvoicePdfCffMaxWork then
    R.Undecided('CFF program too large');
  if Result.Offs[Result.Count] < 1 then
    R.Reject('bad INDEX data offset');
  Result.DataLen := Result.Offs[Result.Count] - 1;
  if Result.DataLen > MaxIndexData then
    R.Reject('INDEX data too large');
  if Result.DataLen > R.Len - R.Pos then
    R.Reject('INDEX data past the end');
  Result.DataStart := R.Pos;
  R.Skip(Result.DataLen);
end;

{ Element N of AIndex from the INDEX data: 0 the bytes (zero past the
  data), 1 an index error (taken as a read error where the element is
  read, else as a stop), 2 offsets that decrease (veraPDF stops), 3 an
  element too large to copy here (not decided). }
function TLandrixEInvoicePdfCffProgram.IndexGet(const AIndex: TLandrixEInvoicePdfCffIndex; N: Integer;
  out ABytes: TLandrixEInvoicePdfBytes): Integer;
var
  A, B, P: Int64;
  I: Integer;
begin
  ABytes := nil;
  if (N < 0) or (N >= AIndex.Count) or (AIndex.Offs[N] <= 0) or (AIndex.Offs[N + 1] <= 0) then
  begin
    Result := 1;
    Exit;
  end;
  A := AIndex.Offs[N];
  B := AIndex.Offs[N + 1];
  if A > B then
  begin
    Result := 2;
    Exit;
  end;
  if A - 1 > AIndex.DataLen then
  begin
    Result := 1;
    Exit;
  end;
  if B - A > MaxElement then
  begin
    Result := 3;
    Exit;
  end;
  Inc(FWork, B - A);
  if FWork > LandrixEInvoicePdfCffMaxWork then
  begin
    Result := 3;
    Exit;
  end;
  Result := 0;
  SetLength(ABytes, Integer(B - A));
  for I := 0 to Integer(B - A) - 1 do
  begin
    P := A - 1 + I;
    if P < AIndex.DataLen then
      ABytes[I] := FData[Integer(AIndex.DataStart + P)]
    else
      ABytes[I] := 0;
  end;
end;

function TLandrixEInvoicePdfCffProgram.ReadNumber(R: TLandrixEInvoicePdfFontReader): TLandrixEInvoicePdfCffNum;
var
  B, B1, Nib, I: Integer;
  V: Int64;
  Txt: AnsiString;
  F: Single;
  Unsure, Done: Boolean;
begin
  B := R.ReadByte;
  if B = 30 then
  begin
    Txt := '';
    Done := False;
    while not Done do
    begin
      B1 := R.ReadByte;
      if Length(Txt) > 1000 then
        R.Undecided('real number too long');
      for I := 0 to 1 do
      begin
        if I = 0 then
          Nib := B1 shr 4
        else
          Nib := B1 and 15;
        if Nib < 10 then
          Txt := Txt + AnsiChar(Ord('0') + Nib)
        else if Nib = 10 then
          Txt := Txt + '.'
        else if Nib = 11 then
          Txt := Txt + 'E'
        else if Nib = 12 then
          Txt := Txt + 'E-'
        else if Nib = 14 then
          Txt := Txt + '-'
        else
        begin
          Done := True;
          Break;
        end;
      end;
    end;
    if not DecimalToSingle(Txt, F, Unsure) then
      R.Reject('bad real number');
    Result := RealNum(F, Unsure);
    Exit;
  end;
  if (B >= 32) and (B <= 246) then
    V := Int64(B) - 139
  else if (B >= 247) and (B <= 250) then
    V := (Int64(B) - 247) * 256 + R.ReadByte + 108
  else if (B >= 251) and (B <= 254) then
    V := -(Int64(B) - 251) * 256 - R.ReadByte - 108
  else if B = 28 then
    { read unsigned here }
    V := R.ReadUShort
  else
  begin
    { 29 }
    V := R.ReadUShort;
    V := Narrow32(V * 65536 + R.ReadUShort);
  end;
  Result := IntNum(V);
end;

procedure TLandrixEInvoicePdfCffProgram.Charge(R: TLandrixEInvoicePdfFontReader; AAmount: Int64);
begin
  Inc(FWork, AAmount);
  if FWork > LandrixEInvoicePdfCffMaxWork then
    R.Undecided('CFF program too large');
end;

procedure TLandrixEInvoicePdfCffProgram.Push(const N: TLandrixEInvoicePdfCffNum);
begin
  if FStackLen >= MaxDictStack then
  begin
    FLoad := pfl_Undecided;
    FReason := 'DICT stack too deep';
    raise ELandrixEInvoicePdfFontStop.Create(FReason);
  end;
  if FStackLen >= Integer(Length(FStack)) then
    SetLength(FStack, 2 * FStackLen + 16);
  FStack[FStackLen] := N;
  Inc(FStackLen);
end;

{ The operand AFromTop places below the top (1 the top); too few reject. }
function TLandrixEInvoicePdfCffProgram.Operand(R: TLandrixEInvoicePdfFontReader;
  AFromTop: Integer): TLandrixEInvoicePdfCffNum;
begin
  if FStackLen < AFromTop then
    R.Reject('too few operands in a DICT');
  Result := FStack[FStackLen - AFromTop];
end;

function TLandrixEInvoicePdfCffProgram.StringBySid(R: TLandrixEInvoicePdfFontReader; ASid: Int64): AnsiString;
var
  Bytes: TLandrixEInvoicePdfBytes;
  I: Integer;
begin
  Result := '';
  if ASid < LandrixEInvoicePdfCffStdStrings then
  begin
    if ASid < 0 then
      R.Reject('bad string ID');
    Result := LandrixEInvoicePdfCffString(Integer(ASid));
    Exit;
  end;
  if ASid - LandrixEInvoicePdfCffStdStrings >= FStrings.Count then
    R.Reject('bad string ID');
  case IndexGet(FStrings, Integer(ASid - LandrixEInvoicePdfCffStdStrings), Bytes) of
    1:
      R.Reject('bad string ID');
    2:
      R.Throws('String INDEX offsets decrease');
    3:
      R.Undecided('string too large');
  end;
  SetLength(Result, Length(Bytes));
  for I := 0 to Integer(Length(Bytes)) - 1 do
    Result[I + 1] := AnsiChar(Bytes[I]);
end;

{ One unit of a Top DICT or font DICT: a number, or an operator. }
procedure TLandrixEInvoicePdfCffProgram.TopDictUnit(R: TLandrixEInvoicePdfFontReader);
var
  Next, B2, I: Integer;
  N: TLandrixEInvoicePdfCffNum;
begin
  Charge(R, 1);
  if R.Pos < R.Len then
    Next := R.Data[Integer(R.Pos)]
  else
    Next := -1;
  if ((Next >= 28) and (Next <= 30)) or ((Next >= 32) and (Next <= 254)) then
  begin
    Push(ReadNumber(R));
    Exit;
  end;
  R.ReadByte;
  if Next >= 22 then
    Exit;
  case Next of
    4:
      StringBySid(R, Narrow32(Operand(R, 1).Int));
    15:
      FCharsetOffset := Operand(R, 1).Int;
    17:
      FCsOffset := Operand(R, 1).Int;
    18:
      begin
        FPrivSize := Operand(R, 2).Int;
        FPrivOffset := Operand(R, 1).Int;
      end;
    16:
      if not FIsCid and not FScan then
        FEncOffset := Operand(R, 1).Int;
    12:
      begin
        B2 := R.ReadByte;
        case B2 of
          7:
            begin
              FMatrixUnsure := False;
              for I := 0 to 5 do
              begin
                N := Operand(R, 6 - I);
                FMatrix[I] := N.Real;
                FMatrixUnsure := FMatrixUnsure or N.Unsure;
              end;
              FHasMatrix := True;
            end;
          6:
            FCharStringType := Integer(Narrow32(Operand(R, 1).Int));
          30:
            FRos := True;
          36:
            if FIsCid then
              FFdArrayOffset := Operand(R, 1).Int;
          37:
            if FIsCid then
              FFdSelectOffset := Operand(R, 1).Int;
        end;
      end;
  end;
  FStackLen := 0;
end;

{ One unit of a Private DICT. }
procedure TLandrixEInvoicePdfCffProgram.PrivateDictUnit(R: TLandrixEInvoicePdfFontReader);
var
  Next: Integer;
begin
  Charge(R, 1);
  if R.Pos < R.Len then
    Next := R.Data[Integer(R.Pos)]
  else
    Next := -1;
  if ((Next >= 28) and (Next <= 30)) or ((Next >= 32) and (Next <= 254)) then
  begin
    Push(ReadNumber(R));
    Exit;
  end;
  R.ReadByte;
  if Next >= 22 then
    Exit;
  case Next of
    20:
      if FStackLen > 0 then
      begin
        FDefaultWidthX := Integer(Narrow32(FStack[FStackLen - 1].Int));
        if FStack[FStackLen - 1].Unsure then
          FMatrixUnsure := True;
        FStackLen := 0;
      end;
    21:
      if FStackLen > 0 then
      begin
        FNominalWidthX := Integer(Narrow32(FStack[FStackLen - 1].Int));
        if FStack[FStackLen - 1].Unsure then
          FMatrixUnsure := True;
        FStackLen := 0;
      end;
    19:
      if FStackLen > 0 then
      begin
        FSubrsOffset := AddWrap(FStack[FStackLen - 1].Int, FPrivOffset);
        FStackLen := 0;
      end;
  else
    FStackLen := 0;
  end;
end;

{ Whether the Top DICT has ROS, read from its start (a read error: no). }
function TLandrixEInvoicePdfCffProgram.ContainsRos(R: TLandrixEInvoicePdfFontReader; ABegin, AEnd: Int64): Boolean;
var
  SaveCs, SaveCharset, SavePrivSize, SavePrivOffset, SaveEnc: Int64;
  SaveType: Integer;
begin
  Result := False;
  SaveCs := FCsOffset;
  SaveCharset := FCharsetOffset;
  SavePrivSize := FPrivSize;
  SavePrivOffset := FPrivOffset;
  SaveEnc := FEncOffset;
  SaveType := FCharStringType;
  FRos := False;
  FStackLen := 0;
  FScan := True;
  try
    if ABegin < 0 then
      Exit;
    SeekTo(R, ABegin);
    while R.Pos < AEnd do
      TopDictUnit(R);
    Result := FRos;
  except
    on ELandrixEInvoicePdfFontStop do
      if FLoad = pfl_Rejected then
        { a read error: the font counts as not CID-keyed }
        FLoad := pfl_Accepted
      else
        raise;
  end;
  { values found while looking for ROS do not count }
  FScan := False;
  FCsOffset := SaveCs;
  FCharsetOffset := SaveCharset;
  FPrivSize := SavePrivSize;
  FPrivOffset := SavePrivOffset;
  FEncOffset := SaveEnc;
  FCharStringType := SaveType;
  FHasMatrix := False;
  FMatrixUnsure := False;
  FStackLen := 0;
end;

procedure TLandrixEInvoicePdfCffProgram.Parse(R: TLandrixEInvoicePdfFontReader);
var
  Hdr, B, Pos0: Integer;
  Top: TLandrixEInvoicePdfCffIndex;
  TopBytes: TLandrixEInvoicePdfBytes;
  TopBegin, TopEnd: Int64;
  Got: Integer;
begin
  FCharStringType := 2;
  FSubrsOffset := -1;
  R.ReadByte;
  R.ReadByte;
  Hdr := R.ReadByte;
  SeekTo(R, Hdr);
  ReadIndex(R);
  Top := ReadIndex(R);
  if Top.Count = 0 then
    R.Reject('empty Top DICT INDEX');
  FStrings := ReadIndex(R);
  FGSubrs := ReadIndex(R);
  TopBegin := Top.DataStart + Top.Offs[0] - 1;
  TopEnd := Top.DataStart + Top.Offs[1] - 1;
  { CID-keyed: ROS as the first operator, else anywhere in the Top DICT }
  Got := IndexGet(Top, 0, TopBytes);
  if Got = 2 then
    R.Throws('Top DICT INDEX offsets decrease');
  if Got = 3 then
    R.Undecided('Top DICT too large');
  FIsCid := False;
  if Got = 0 then
  begin
    Pos0 := -1;
    if Length(TopBytes) > 4 then
    begin
      B := TopBytes[4];
      if (B > 31) and (B < 247) then
        Pos0 := 5
      else if (B > 246) and (B < 255) then
        Pos0 := 6
      else if B = 28 then
        Pos0 := 7
      else if B = 29 then
        Pos0 := 9;
    end;
    if (Pos0 >= 0) and (Pos0 + 1 < Length(TopBytes)) and (TopBytes[Pos0] = 12) and (TopBytes[Pos0 + 1] = 30) then
      FIsCid := True;
  end;
  if not FIsCid then
    FIsCid := ContainsRos(R, TopBegin, TopEnd);
  FStackLen := 0;
  if FIsCid then
    ParseCid(R, TopBegin, TopEnd)
  else
    ParsePlain(R, TopBegin, TopEnd);
end;

{ The local Subrs at FSubrsOffset (if any) and their bias. }
function TLandrixEInvoicePdfCffProgram.LocalSubrs(R: TLandrixEInvoicePdfFontReader; out ABias: Integer;
  out AIndex: TLandrixEInvoicePdfCffIndex): Boolean;
var
  Save: Int64;
begin
  Result := False;
  ABias := 0;
  AIndex.Count := 0;
  AIndex.Offs := nil;
  if FSubrsOffset = -1 then
    Exit;
  Save := R.Pos;
  SeekTo(R, FSubrsOffset);
  AIndex := ReadIndex(R);
  SeekTo(R, Save);
  Result := True;
  if FCharStringType = 1 then
    ABias := 0
  else if AIndex.Count < 1240 then
    ABias := 107
  else if AIndex.Count < 33900 then
    ABias := 1131
  else
    ABias := 32768;
end;

procedure TLandrixEInvoicePdfCffProgram.ParsePlain(R: TLandrixEInvoicePdfFontReader; ABegin, AEnd: Int64);
var
  I: Integer;
begin
  FMatrix[0] := 0.001;
  FMatrix[1] := 0;
  FMatrix[2] := 0;
  FMatrix[3] := 0.001;
  FMatrix[4] := 0;
  FMatrix[5] := 0;
  SeekTo(R, ABegin);
  while R.Pos < AEnd do
    TopDictUnit(R);
  FStackLen := 0;
  SeekTo(R, FPrivOffset);
  while R.Pos < AddWrap(FPrivOffset, FPrivSize) do
    PrivateDictUnit(R);
  FFdCount := 1;
  SetLength(FFdNominal, 1);
  SetLength(FFdDefault, 1);
  SetLength(FFdBias, 1);
  SetLength(FFdLocal, 1);
  SetLength(FFdMatrix, 1, 6);
  SetLength(FFdIsDefault, 1);
  SetLength(FFdUnsure, 1);
  LocalSubrs(R, FFdBias[0], FFdLocal[0]);
  FFdNominal[0] := FNominalWidthX;
  FFdDefault[0] := FDefaultWidthX;
  for I := 0 to 5 do
  begin
    FFdMatrix[0][I] := FMatrix[I];
    if not (Abs(FMatrix[I]) <= MaxMatrixValue) then
      FMatrixUnsure := True;
  end;
  FFdUnsure[0] := FMatrixUnsure;
  SeekTo(R, FCsOffset);
  FCharStrings := ReadIndex(R);
  FGlyphCount := FCharStrings.Count;
  SeekTo(R, FEncOffset);
  ReadEncoding(R);
  SeekTo(R, FCharsetOffset);
  ReadPlainCharset(R);
  ComputeWidths(R);
end;

procedure TLandrixEInvoicePdfCffProgram.ReadEncoding(R: TLandrixEInvoicePdfFontReader);
var
  Format, Amount, I, J, First, NLeft, Ptr, Code: Integer;

  procedure Supplements;
  var
    K, NSups, C: Integer;
  begin
    NSups := R.ReadByte;
    for K := 0 to NSups - 1 do
    begin
      C := R.ReadByte;
      FEncoding[C] := R.ReadUShort;
    end;
  end;

begin
  for I := 0 to 255 do
    FEncoding[I] := 0;
  if FEncOffset = 0 then
  begin
    FEncKind := 0;
    Exit;
  end;
  if FEncOffset = 1 then
  begin
    FEncKind := 1;
    Exit;
  end;
  FEncKind := 2;
  Format := R.ReadByte;
  case Format of
    0, 128:
      begin
        Amount := R.ReadByte;
        for I := 0 to Amount - 1 do
        begin
          Code := R.ReadByte;
          FEncoding[Code] := I;
        end;
        if Format = 128 then
          Supplements;
      end;
    1, 129:
      begin
        Amount := R.ReadByte;
        Ptr := 0;
        for I := 0 to Amount - 1 do
        begin
          First := R.ReadByte;
          NLeft := R.ReadByte;
          for J := 0 to NLeft do
            if First + J < 256 then
            begin
              FEncoding[First + J] := Ptr;
              Inc(Ptr);
            end;
        end;
        if Format = 129 then
          Supplements;
      end;
  end;
end;

procedure TLandrixEInvoicePdfCffProgram.ReadPlainCharset(R: TLandrixEInvoicePdfFontReader);
var
  Format, I, Ptr, First, NLeft: Integer;
  Kind: TLandrixEInvoicePdfCffCharset;

  procedure SetName(AGid: Integer; const AName: AnsiString);
  begin
    if AGid >= Integer(Length(FGidNames)) then
      SetLength(FGidNames, 2 * AGid + 16);
    FGidNames[AGid] := AName;
    if AGid >= FNameCount then
      FNameCount := AGid + 1;
    Inc(FNameBytes, Length(AName));
    if Length(AName) > FMaxNameLen then
      FMaxNameLen := Length(AName);
    Inc(FWork);
    if FWork > LandrixEInvoicePdfCffMaxWork then
      R.Undecided('CFF program too large');
  end;

begin
  FGidNames := nil;
  FNameCount := 0;
  FNameBytes := 0;
  FMaxNameLen := 0;
  SetName(0, '.notdef');
  if (FCharsetOffset >= 0) and (FCharsetOffset <= 2) then
  begin
    Kind := TLandrixEInvoicePdfCffCharset(Integer(FCharsetOffset));
    if FGlyphCount > LandrixEInvoicePdfCffCharsetCount(Kind) then
      R.Throws('predefined charset shorter than the glyphs');
    for I := 0 to FGlyphCount - 1 do
      SetName(I, LandrixEInvoicePdfCffString(LandrixEInvoicePdfCffCharsetSid(Kind, I)));
    Exit;
  end;
  Format := R.ReadByte;
  case Format of
    0:
      for I := 1 to FGlyphCount - 1 do
        SetName(I, StringBySid(R, R.ReadUShort));
    1, 2:
      begin
        Ptr := 1;
        while Ptr < FGlyphCount do
        begin
          First := R.ReadUShort;
          if Format = 1 then
            NLeft := R.ReadByte
          else
            NLeft := R.ReadUShort;
          for I := 0 to NLeft do
          begin
            SetName(Ptr, StringBySid(R, Int64(First) + I));
            Inc(Ptr);
          end;
        end;
      end;
  else
    R.Reject('bad charset format');
  end;
end;

procedure TLandrixEInvoicePdfCffProgram.SetCid(ACid, AGid: Integer);
var
  I, Old: Integer;
begin
  if ACid >= Integer(Length(FCidGid)) then
  begin
    Old := Integer(Length(FCidGid));
    I := 2 * ACid + 16;
    if I > 131072 then
      I := 131072;
    SetLength(FCidGid, I);
    for I := Old to Integer(Length(FCidGid)) - 1 do
      FCidGid[I] := -1;
  end;
  FCidGid[ACid] := AGid;
end;

function TLandrixEInvoicePdfCffProgram.GetCidCount: Integer;
begin
  Result := Integer(Length(FCidGid));
end;

procedure TLandrixEInvoicePdfCffProgram.ReadCidCharset(R: TLandrixEInvoicePdfFontReader);
var
  Format, I, Ptr, First, NLeft: Integer;
begin
  FCidGid := nil;
  SetCid(0, 0);
  Format := R.ReadByte;
  case Format of
    0:
      for I := 1 to FGlyphCount - 1 do
        SetCid(R.ReadUShort, I);
    1, 2:
      begin
        Ptr := 1;
        while Ptr < FGlyphCount do
        begin
          First := R.ReadUShort;
          if Format = 1 then
            NLeft := R.ReadByte
          else
            NLeft := R.ReadUShort;
          if Ptr + NLeft >= FGlyphCount then
            NLeft := FGlyphCount - Ptr - 1;
          for I := 0 to NLeft do
          begin
            SetCid(First + I, Ptr);
            Inc(Ptr);
          end;
        end;
      end;
  else
    FDefaultCharset := True;
  end;
  Inc(FWork, FGlyphCount);
end;

procedure TLandrixEInvoicePdfCffProgram.ReadFdSelect(R: TLandrixEInvoicePdfFontReader);
var
  Format, I, J, Ranges, First, Fd, AfterLast: Integer;
begin
  Format := R.ReadByte;
  SetLength(FFdSelect, FGlyphCount);
  FHasFdSelect := True;
  for I := 0 to FGlyphCount - 1 do
    FFdSelect[I] := 0;
  if Format = 0 then
  begin
    for I := 0 to FGlyphCount - 1 do
      FFdSelect[I] := R.ReadByte;
  end
  else if Format = 3 then
  begin
    Ranges := R.ReadUShort;
    First := R.ReadUShort;
    for I := 0 to Ranges - 1 do
    begin
      Fd := R.ReadByte;
      AfterLast := R.ReadUShort;
      if AfterLast > First then
        Charge(R, Int64(AfterLast) - First);
      J := First;
      while (J < AfterLast) and (J < FGlyphCount) do
      begin
        FFdSelect[J] := Fd;
        Inc(J);
      end;
      First := AfterLast;
    end;
  end
  else
    R.Reject('bad FDSelect format');
end;

procedure TLandrixEInvoicePdfCffProgram.ReadFontDicts(R: TLandrixEInvoicePdfFontReader);
var
  Fds: TLandrixEInvoicePdfCffIndex;
  TopMatrix: array[0..5] of Single;
  HasTop, TopUnsure: Boolean;
  I, K: Integer;
  FromPos, ToPos, Save: Int64;
  A0, A1, A2, A3, A4, A5, B0, B1, B2, B3, B4, B5, T1, T2, T3: Single;
begin
  Fds := ReadIndex(R);
  FFdCount := Fds.Count;
  SetLength(FFdNominal, FFdCount);
  SetLength(FFdDefault, FFdCount);
  SetLength(FFdBias, FFdCount);
  SetLength(FFdLocal, FFdCount);
  SetLength(FFdMatrix, FFdCount, 6);
  SetLength(FFdIsDefault, FFdCount);
  SetLength(FFdUnsure, FFdCount);
  HasTop := FHasMatrix;
  TopUnsure := FMatrixUnsure;
  for K := 0 to 5 do
  begin
    TopMatrix[K] := FMatrix[K];
    if not (Abs(TopMatrix[K]) <= MaxMatrixValue) then
      TopUnsure := True;
  end;
  for I := 0 to FFdCount - 1 do
  begin
    FHasMatrix := False;
    FMatrixUnsure := False;
    { the font DICT: positions from the current FDArray offset }
    FromPos := AddWrap(Fds.Offs[I] + 2 + Int64(Fds.OffSize) * (Int64(Fds.Count) + 1), FFdArrayOffset);
    ToPos := AddWrap(Fds.Offs[I + 1] + 2 + Int64(Fds.OffSize) * (Int64(Fds.Count) + 1), FFdArrayOffset);
    FStackLen := 0;
    Save := R.Pos;
    SeekTo(R, FromPos);
    while R.Pos < ToPos do
      TopDictUnit(R);
    SeekTo(R, Save);
    { its Private DICT (or the last one given) }
    FStackLen := 0;
    FNominalWidthX := 0;
    FDefaultWidthX := 0;
    Save := R.Pos;
    SeekTo(R, FPrivOffset);
    while R.Pos < AddWrap(FPrivOffset, FPrivSize) do
      PrivateDictUnit(R);
    SeekTo(R, Save);
    FFdBias[I] := 0;
    FFdLocal[I].Count := 0;
    LocalSubrs(R, FFdBias[I], FFdLocal[I]);
    FFdNominal[I] := FNominalWidthX;
    FFdDefault[I] := FDefaultWidthX;
    if FHasMatrix then
      for K := 0 to 5 do
        if not (Abs(FMatrix[K]) <= MaxMatrixValue) then
          FMatrixUnsure := True;
    FFdUnsure[I] := FMatrixUnsure or (HasTop and TopUnsure);
    if FFdUnsure[I] then
    begin
      { values too large to multiply here: the widths are not decided }
      FFdMatrix[I][0] := 0.001;
      FFdMatrix[I][1] := 0;
      FFdMatrix[I][2] := 0;
      FFdMatrix[I][3] := 0.001;
      FFdMatrix[I][4] := 0;
      FFdMatrix[I][5] := 0;
    end
    else if HasTop and FHasMatrix then
    begin
      A0 := TopMatrix[0];
      A1 := TopMatrix[1];
      A2 := TopMatrix[2];
      A3 := TopMatrix[3];
      A4 := TopMatrix[4];
      A5 := TopMatrix[5];
      B0 := FMatrix[0];
      B1 := FMatrix[1];
      B2 := FMatrix[2];
      B3 := FMatrix[3];
      B4 := FMatrix[4];
      B5 := FMatrix[5];
      T1 := A0 * B0;
      T2 := A1 * B2;
      FFdMatrix[I][0] := T1 + T2;
      T1 := A0 * B1;
      T2 := A1 * B3;
      FFdMatrix[I][1] := T1 + T2;
      T1 := A2 * B0;
      T2 := A3 * B2;
      FFdMatrix[I][2] := T1 + T2;
      T1 := A2 * B1;
      T2 := A3 * B3;
      FFdMatrix[I][3] := T1 + T2;
      T1 := A4 * B0;
      T2 := A5 * B2;
      T3 := T1 + T2;
      FFdMatrix[I][4] := T3 + B4;
      T1 := A4 * B1;
      T2 := A5 * B3;
      T3 := T1 + T2;
      FFdMatrix[I][5] := T3 + B5;
    end
    else if HasTop then
      for K := 0 to 5 do
        FFdMatrix[I][K] := TopMatrix[K]
    else if FHasMatrix then
      for K := 0 to 5 do
        FFdMatrix[I][K] := FMatrix[K]
    else
    begin
      FFdMatrix[I][0] := 0.001;
      FFdMatrix[I][1] := 0;
      FFdMatrix[I][2] := 0;
      FFdMatrix[I][3] := 0.001;
      FFdMatrix[I][4] := 0;
      FFdMatrix[I][5] := 0;
    end;
  end;
end;

procedure TLandrixEInvoicePdfCffProgram.ParseCid(R: TLandrixEInvoicePdfFontReader; ABegin, AEnd: Int64);
begin
  SeekTo(R, ABegin);
  while R.Pos < AEnd do
    TopDictUnit(R);
  FStackLen := 0;
  SeekTo(R, FCsOffset);
  FCharStrings := ReadIndex(R);
  FGlyphCount := FCharStrings.Count;
  SeekTo(R, FCharsetOffset);
  ReadCidCharset(R);
  SeekTo(R, FFdSelectOffset);
  ReadFdSelect(R);
  SeekTo(R, FFdArrayOffset);
  ReadFontDicts(R);
  ComputeWidths(R);
end;

{ The width number of the Type 2 charstring of glyph AGid as veraPDF reads
  it: True with ANum where a first operator gives it; AKind 1 a read error
  (veraPDF then takes -1 as the number), 2 not decided, 3 veraPDF stops. }
function TLandrixEInvoicePdfCffProgram.CharstringWidth(AGid: Integer; out AKind: Integer;
  out ANum: TLandrixEInvoicePdfCffNum): Boolean;
var
  Streams: array of TLandrixEInvoicePdfBytes;
  SPos: array of Integer;
  Depth, Fd, B, B1, Op, Idx, Size, I, N: Integer;
  Stack: array of TLandrixEInvoicePdfCffNum;
  SLen: Integer;
  Bytes: TLandrixEInvoicePdfBytes;
  First, Last, Len, V: Int64;
  Local: TLandrixEInvoicePdfCffIndex;
  Bias, GBias: Integer;
  F: Single;
  Done, Got: Boolean;

  { the next byte of the streams (a stream at its end goes); -1 none }
  function NextByte: Integer;
  begin
    Result := -1;
    while Depth > 0 do
    begin
      if SPos[Depth - 1] < Length(Streams[Depth - 1]) then
      begin
        Result := Streams[Depth - 1][SPos[Depth - 1]];
        Inc(SPos[Depth - 1]);
        Inc(FWork);
        Exit;
      end;
      Dec(Depth);
    end;
  end;

  { a byte of a number: 0 where none is left }
  function MoreByte: Integer;
  begin
    Result := NextByte;
    if Result < 0 then
      Result := 0;
  end;

  procedure PushNum(const ANumber: TLandrixEInvoicePdfCffNum);
  begin
    if SLen >= Integer(Length(Stack)) then
      SetLength(Stack, 2 * SLen + 16);
    Stack[SLen] := ANumber;
    Inc(SLen);
  end;

  procedure Take(AOk: Boolean);
  begin
    if AOk then
    begin
      ANum := Stack[0];
      Got := True;
    end;
    Done := True;
  end;

begin
  Result := False;
  AKind := 0;
  ANum := IntNum(0);
  Done := False;
  Got := False;
  { the charstring bytes; a glyph beyond the charstrings has none }
  Bytes := nil;
  if (AGid >= 0) and (AGid < FCharStrings.Count) then
    if FCharStrings.DataLen < CharStringsMemoryLimit then
    begin
      case IndexGet(FCharStrings, AGid, Bytes) of
        1:
          begin
            AKind := 1;
            Exit;
          end;
        2:
          begin
            AKind := 3;
            Exit;
          end;
        3:
          begin
            AKind := 2;
            Exit;
          end;
      end;
    end
    else
    begin
      { read from the file, without offset checks }
      First := AddWrap(FCharStrings.DataStart - FCharStrings.Start + FCharStrings.Offs[AGid] - 1, FCsOffset);
      Last := AddWrap(FCharStrings.DataStart - FCharStrings.Start + FCharStrings.Offs[AGid + 1] - 1, FCsOffset);
      if First < 0 then
      begin
        AKind := 1;
        Exit;
      end;
      if First > Length(FData) then
      begin
        AKind := 3;
        Exit;
      end;
      Len := Narrow32(Last - First);
      if Len < 0 then
      begin
        AKind := 3;
        Exit;
      end;
      Inc(FWork, Len);
      if (Len > MaxElement) or (FWork > LandrixEInvoicePdfCffMaxWork) then
      begin
        AKind := 2;
        Exit;
      end;
      SetLength(Bytes, Integer(Len));
      for I := 0 to Integer(Len) - 1 do
        if First + I < Length(FData) then
          Bytes[I] := FData[Integer(First + I)]
        else
          Bytes[I] := 0;
    end;
  if FCharStringType <> 2 then
  begin
    { Type 1 charstrings: not decided; another type: a read error }
    if FCharStringType = 1 then
      AKind := 2
    else
      AKind := 1;
    Exit;
  end;
  Fd := 0;
  if FHasFdSelect and (AGid >= 0) and (AGid < Integer(Length(FFdSelect))) then
    Fd := FFdSelect[AGid];
  if (Fd < 0) or (Fd >= FFdCount) or (FHasFdSelect and ((AGid < 0) or (AGid >= Integer(Length(FFdSelect))))) then
  begin
    { a font DICT index beyond the tables is taken as a read error }
    AKind := 1;
    Exit;
  end;
  Local := FFdLocal[Fd];
  Bias := FFdBias[Fd];
  if FGSubrs.Count < 1240 then
    GBias := 107
  else if FGSubrs.Count < 33900 then
    GBias := 1131
  else
    GBias := 32768;
  Streams := nil;
  SPos := nil;
  SetLength(Streams, MaxCallDepth + 1);
  SetLength(SPos, MaxCallDepth + 1);
  Streams[0] := Bytes;
  SPos[0] := 0;
  Depth := 1;
  SLen := 0;
  Stack := nil;
  while not Done do
  begin
    if FWork > LandrixEInvoicePdfCffMaxWork then
    begin
      AKind := 2;
      Result := False;
      Exit;
    end;
    B := NextByte;
    if B < 0 then
      Break;
    if B > 31 then
    begin
      if B <= 246 then
        PushNum(IntNum(Int64(B) - 139))
      else if B <= 250 then
      begin
        B1 := MoreByte;
        PushNum(IntNum((Int64(B) - 247) * 256 + B1 + 108));
      end
      else if B <= 254 then
      begin
        B1 := MoreByte;
        PushNum(IntNum(-(Int64(B) - 251) * 256 - B1 - 108));
      end
      else
      begin
        { 16.16 fixed: the integer as a single over 65536 }
        V := 0;
        for I := 0 to 3 do
          V := V * 256 + MoreByte;
        V := Narrow32(V);
        F := V;
        F := F / 65536;
        PushNum(RealNum(F, False));
      end;
      Continue;
    end;
    Op := B;
    case Op of
      28:
        begin
          V := MoreByte;
          V := V * 256 + MoreByte;
          if V > 32767 then
            V := V - 65536;
          PushNum(IntNum(V));
        end;
      10, 29:
        if SLen > 0 then
        begin
          Dec(SLen);
          if Op = 10 then
          begin
            Size := Local.Count;
            Idx := Integer(Narrow32(Narrow32(Stack[SLen].Int) + Bias));
          end
          else
          begin
            Size := FGSubrs.Count;
            Idx := Integer(Narrow32(Narrow32(Stack[SLen].Int) + GBias));
          end;
          if ((Idx > 0) and (Size > Idx)) or ((Idx <= 0) and (Size > 0)) then
          begin
            if Op = 10 then
              N := IndexGet(Local, Idx, Bytes)
            else
              N := IndexGet(FGSubrs, Idx, Bytes);
            if N <> 0 then
            begin
              { an index error is taken as a read error, offsets that
                decrease as a stop }
              if N = 2 then
                AKind := 3
              else if N = 3 then
                AKind := 2
              else
                AKind := 1;
              Result := False;
              Exit;
            end;
            if Depth >= MaxCallDepth then
            begin
              AKind := 2;
              Result := False;
              Exit;
            end;
            Streams[Depth] := Bytes;
            SPos[Depth] := 0;
            Inc(Depth);
          end;
        end;
      11:
        ;
      1, 3, 18, 23, 19, 20:
        Take(SLen mod 2 = 1);
      4, 22:
        Take(SLen > 1);
      21:
        Take(SLen > 2);
      14:
        Take((SLen <> 0) and (SLen <> 4));
    else
      Done := True;
    end;
  end;
  Result := Got;
end;

{ The width of glyph AGid from its width number as veraPDF finishes it: the
  font DICT's defaultWidthX without one, else the number plus
  nominalWidthX, scaled by the font matrix where it is not the default; a
  glyph or font DICT index beyond the tables gives -1. }
function TLandrixEInvoicePdfCffProgram.ActualWidth(AGid: Integer; AHasNum: Boolean;
  const ANum: TLandrixEInvoicePdfCffNum; var AKind: TLandrixEInvoicePdfCffWidthKind): Single;
var
  Fd, K: Integer;
  Res, T, Nom, Thousand: Single;
  B: TBits;
  IsDefault: Boolean;
begin
  Result := -1;
  if FHasFdSelect then
  begin
    if (AGid < 0) or (AGid >= Integer(Length(FFdSelect))) then
      Exit;
    Fd := FFdSelect[AGid];
  end
  else
    Fd := 0;
  if (Fd < 0) or (Fd >= FFdCount) then
    Exit;
  if FFdUnsure[Fd] or ANum.Unsure then
  begin
    AKind := pcw_Undecided;
    Exit;
  end;
  if not AHasNum then
    Res := FFdDefault[Fd]
  else
  begin
    if ANum.IsInt then
      Res := ANum.Int
    else
      Res := ANum.Real;
    Nom := FFdNominal[Fd];
    Res := Res + Nom;
  end;
  IsDefault := True;
  for K := 0 to 5 do
  begin
    B.S := FFdMatrix[Fd][K];
    if ((K = 0) or (K = 3)) and (B.C <> DefaultScaleBits) or (K <> 0) and (K <> 3) and (B.C <> 0) then
      IsDefault := False;
  end;
  if not IsDefault then
  begin
    Thousand := 1000;
    T := FFdMatrix[Fd][0] * Thousand;
    Res := Res * T;
  end;
  Result := Res;
end;

procedure TLandrixEInvoicePdfCffProgram.ComputeWidths(R: TLandrixEInvoicePdfFontReader);
var
  I, Rest, Kind: Integer;
  Num: TLandrixEInvoicePdfCffNum;
  Has: Boolean;
  W: TLandrixEInvoicePdfCffWidthKind;
begin
  SetLength(FWidths, FGlyphCount);
  SetLength(FWidthKinds, FGlyphCount);
  for I := 0 to FGlyphCount - 1 do
  begin
    Has := CharstringWidth(I, Kind, Num);
    W := pcw_Value;
    if Kind = 1 then
    begin
      { a read error gives -1 as the width number }
      Num := RealNum(-1, False);
      Has := True;
    end
    else if Kind = 2 then
      W := pcw_Undecided
    else if Kind = 3 then
      W := pcw_Stops;
    FWidths[I] := 0;
    if W = pcw_Value then
      FWidths[I] := ActualWidth(I, Has, Num, W);
    FWidthKinds[I] := W;
    if W = pcw_Stops then
      if FSubset then
        R.Throws('a glyph width makes veraPDF stop')
      else
        FMayStop := True
    else if W = pcw_Undecided then
      if FSubset then
        R.Undecided('a glyph width is not decided')
      else
        FMayOpen := True;
    if FWork > LandrixEInvoicePdfCffMaxWork then
      if FSubset then
        R.Undecided('CFF charstrings too large')
      else
      begin
        FMayOpen := True;
        for Rest := I + 1 to FGlyphCount - 1 do
        begin
          FWidths[Rest] := 0;
          FWidthKinds[Rest] := pcw_Undecided;
        end;
        Break;
      end;
  end;
end;

{ The order of two names by their bytes: below 0, 0 or above 0. }
function CompareBytes(const A, B: AnsiString): Integer;
var
  I, N: Integer;
begin
  N := Length(A);
  if Length(B) < N then
    N := Length(B);
  for I := 1 to N do
    if A[I] <> B[I] then
    begin
      Result := Ord(A[I]) - Ord(B[I]);
      Exit;
    end;
  Result := Length(A) - Length(B);
end;

{ Orders the glyph IDs 0 to FNameCount - 1 by name (byte order), then by
  glyph ID (a merge sort, stable). }
procedure TLandrixEInvoicePdfCffProgram.SortNames;
var
  Tmp: array of Integer;
  Width, Lo, Mid, Hi, I, J, K: Integer;
begin
  FSortedDone := True;
  SetLength(FSorted, FNameCount);
  Tmp := nil;
  SetLength(Tmp, FNameCount);
  for I := 0 to FNameCount - 1 do
    FSorted[I] := I;
  Width := 1;
  while Width < FNameCount do
  begin
    Lo := 0;
    while Lo < FNameCount do
    begin
      Mid := Lo + Width;
      if Mid > FNameCount then
        Mid := FNameCount;
      Hi := Mid + Width;
      if Hi > FNameCount then
        Hi := FNameCount;
      I := Lo;
      J := Mid;
      K := Lo;
      while (I < Mid) or (J < Hi) do
      begin
        if (J >= Hi) or ((I < Mid) and (CompareBytes(FGidNames[FSorted[I]], FGidNames[FSorted[J]]) <= 0)) then
        begin
          Tmp[K] := FSorted[I];
          Inc(I);
        end
        else
        begin
          Tmp[K] := FSorted[J];
          Inc(J);
        end;
        Inc(K);
      end;
      Lo := Hi;
    end;
    for I := 0 to FNameCount - 1 do
      FSorted[I] := Tmp[I];
    Width := 2 * Width;
  end;
end;

function TLandrixEInvoicePdfCffProgram.GidOfName(const AName: AnsiString): Integer;
var
  Lo, Hi, Mid, C: Integer;
begin
  Result := -1;
  if FIsCid then
    Exit;
  if not FSortedDone then
    SortNames;
  { the last entry with the name: the highest glyph ID }
  Lo := 0;
  Hi := FNameCount - 1;
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    C := CompareBytes(FGidNames[FSorted[Mid]], AName);
    if C <= 0 then
    begin
      if C = 0 then
        Result := FSorted[Mid];
      Lo := Mid + 1;
    end
    else
      Hi := Mid - 1;
  end;
end;

function TLandrixEInvoicePdfCffProgram.CompareNames(const ANames: array of AnsiString; out AHasMissing,
  AHasExtra: Boolean; out AMissing, AExtra: AnsiString): Boolean;
var
  Sorted, Tmp: array of AnsiString;
  N, Width, Lo, Mid, Hi, I, J, K, G: Integer;

  function Listed(const AName: AnsiString): Boolean;
  var
    L, H, M, C: Integer;
  begin
    Result := False;
    L := 0;
    H := N - 1;
    while L <= H do
    begin
      M := (L + H) div 2;
      C := CompareBytes(Sorted[M], AName);
      if C = 0 then
      begin
        Result := True;
        Exit;
      end;
      if C < 0 then
        L := M + 1
      else
        H := M - 1;
    end;
  end;

begin
  Result := False;
  AHasMissing := False;
  AHasExtra := False;
  AMissing := '';
  AExtra := '';
  if FIsCid or (FNameCount <> FGlyphCount) then
    Exit;
  for G := 1 to FNameCount - 1 do
    if FGidNames[G] = '.notdef' then
      Exit;
  { ANames ordered by bytes (a merge sort) }
  N := Integer(Length(ANames));
  Sorted := nil;
  Tmp := nil;
  SetLength(Sorted, N);
  SetLength(Tmp, N);
  for I := 0 to N - 1 do
    Sorted[I] := ANames[I];
  Width := 1;
  while Width < N do
  begin
    Lo := 0;
    while Lo < N do
    begin
      Mid := Lo + Width;
      if Mid > N then
        Mid := N;
      Hi := Mid + Width;
      if Hi > N then
        Hi := N;
      I := Lo;
      J := Mid;
      K := Lo;
      while (I < Mid) or (J < Hi) do
      begin
        if (J >= Hi) or ((I < Mid) and (CompareBytes(Sorted[I], Sorted[J]) <= 0)) then
        begin
          Tmp[K] := Sorted[I];
          Inc(I);
        end
        else
        begin
          Tmp[K] := Sorted[J];
          Inc(J);
        end;
        Inc(K);
      end;
      Lo := Hi;
    end;
    for I := 0 to N - 1 do
      Sorted[I] := Tmp[I];
    Width := 2 * Width;
  end;
  for I := 0 to N - 1 do
    if GidOfName(Sorted[I]) < 0 then
    begin
      AHasExtra := True;
      AExtra := Sorted[I];
      Break;
    end;
  for G := 1 to FNameCount - 1 do
    if not Listed(FGidNames[G]) then
    begin
      AHasMissing := True;
      AMissing := FGidNames[G];
      Break;
    end;
  Result := True;
end;

function TLandrixEInvoicePdfCffProgram.BuiltinName(ACode: Integer): AnsiString;
var
  Gid: Integer;
begin
  Result := '.notdef';
  if (ACode < 0) or (ACode > 255) then
    Exit;
  case FEncKind of
    0:
      Result := LandrixEInvoicePdfCffString(LandrixEInvoicePdfCffEncodingSid(False, ACode));
    1:
      Result := LandrixEInvoicePdfCffString(LandrixEInvoicePdfCffEncodingSid(True, ACode));
  else
    begin
      Gid := FEncoding[ACode] + 1;
      if Gid < FNameCount then
        Result := FGidNames[Gid];
    end;
  end;
end;

function TLandrixEInvoicePdfCffProgram.CodeGid(ACode: Integer): Integer;
begin
  Result := -1;
  if (FEncKind = 2) and (ACode >= 0) and (ACode <= 255) then
    Result := FEncoding[ACode] + 1;
end;

function TLandrixEInvoicePdfCffProgram.CidGid(ACid: Integer): Integer;
begin
  Result := -1;
  if (ACid >= 0) and (ACid < Integer(Length(FCidGid))) then
    Result := FCidGid[ACid];
end;

function TLandrixEInvoicePdfCffProgram.Width(AGid: Integer; out AKind: TLandrixEInvoicePdfCffWidthKind): Single;
var
  None: TLandrixEInvoicePdfCffNum;
begin
  Result := -1;
  AKind := pcw_Value;
  if (AGid >= 0) and (AGid < Integer(Length(FWidthKinds))) then
  begin
    AKind := FWidthKinds[AGid];
    Result := FWidths[AGid];
  end
  else if not FSubset then
  begin
    { a glyph beyond the charstrings has no charstring: the default width }
    None := IntNum(0);
    Result := ActualWidth(AGid, False, None, AKind);
  end;
end;

end.
