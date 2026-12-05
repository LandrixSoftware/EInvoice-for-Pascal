{
  EInvoice-for-Pascal
  Copyright (C) 2026 Landrix Software GmbH & Co. KG
  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.
  See LICENSE and COMMERCIAL-LICENSE.md.
  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ The reader of Type 1 font programs (/FontFile, Adobe Type 1 Font Format)
  for the PDF/A font rules (ISO 19005-2/-3, 6.2.11), as veraPDF reads them:
  the clear text part up to eexec (/Encoding, /FontMatrix), the encrypted
  part after it (/lenIV, /Subrs, /CharStrings) and the width of every
  glyph, taken from hsbw or sbw at the start of its charstring. A program
  without the bytes "eexec" is rejected; anything else this reader does not
  model in the same way is not decided: the encrypted part in hexadecimal
  form, PFB segments, a layout other than the usual one, operators before
  the width other than numbers, callsubr, return, div and rmoveto.
  DE: Der Leser fuer Type-1-Fontprogramme (/FontFile, Adobe Type 1 Font
  Format) fuer die PDF/A-Schriftregeln (ISO 19005-2/-3, 6.2.11), wie
  veraPDF sie liest: der Klartextteil bis eexec (/Encoding, /FontMatrix),
  der verschluesselte Teil danach (/lenIV, /Subrs, /CharStrings) und die
  Breite jeder Glyphe, entnommen aus hsbw oder sbw am Anfang ihres
  Charstrings. Ein Programm ohne die Bytes "eexec" wird abgelehnt; alles
  andere, was dieser Leser nicht ebenso nachbildet, ist nicht entschieden:
  der verschluesselte Teil in hexadezimaler Form, PFB-Segmente, ein anderer
  als der uebliche Aufbau, Operatoren vor der Breite ausser Zahlen,
  callsubr, return, div und rmoveto. }

{ API: internal. May change in any release; use the facade LandrixEInvoice
  or the stable units instead.
  DE: API: intern. Kann sich in jeder Version aendern; stattdessen die
  Fassade LandrixEInvoice oder die stabilen Units verwenden. }
unit LandrixEInvoicePdfType1;

{$I LandrixEInvoice.inc}

interface

uses
  LandrixEInvoicePdfObjects, LandrixEInvoicePdfFontProgram;

type
  { The width of a glyph: ptw_Value a width, ptw_None endchar before a
    width or no glyph of the name (veraPDF then counts the glyph as
    missing), ptw_Unsure not decided.
    DE: Die Breite einer Glyphe: ptw_Value eine Breite, ptw_None endchar
    vor einer Breite oder keine Glyphe des Namens (veraPDF zaehlt die
    Glyphe dann als fehlend), ptw_Unsure nicht entschieden. }
  TLandrixEInvoicePdfType1WidthKind = (ptw_Value, ptw_None, ptw_Unsure);

  { A Type 1 font program read from its decoded stream data.
    DE: Ein Type-1-Fontprogramm, gelesen aus seinen dekodierten
    Stream-Daten. }
  TLandrixEInvoicePdfType1Program = class(TLandrixEInvoicePdfFontProgram)
  private
    FScale: Double;
    FEncKind: Integer;
    FEncNames: array[0..255] of AnsiString;
    FLenIV: Integer;
    FSubrs: array of TLandrixEInvoicePdfBytes;
    FSubrSet: array of Boolean;
    FNames: array of AnsiString;
    FStrings: array of TLandrixEInvoicePdfBytes;
    FWidths: array of Double;
    FKinds: array of TLandrixEInvoicePdfType1WidthKind;
    FCount: Integer;
    FSorted: array of Integer;
    FMaxNameLen: Integer;
    FNameBytes: Int64;
    FWork: Int64;
    procedure Stop(ALoad: TLandrixEInvoicePdfFontLoad; const AReason: string);
    procedure Parse(const AData: TLandrixEInvoicePdfBytes);
    procedure ParseClear(const AData: TLandrixEInvoicePdfBytes; out AStart: Integer);
    procedure ParsePrivate(const APriv: TLandrixEInvoicePdfBytes);
    procedure AddGlyph(const AName: AnsiString; const AString: TLandrixEInvoicePdfBytes);
    procedure ComputeWidth(AGlyph: Integer);
    procedure SortNames;
    function Find(const AName: AnsiString): Integer;
  public
    { Reads AData (the decoded program).
      DE: Liest AData (das dekodierte Programm). }
    constructor Create(const AData: TLandrixEInvoicePdfBytes);
    { The name the program's own /Encoding gives ACode (0 to 255): False
      for a program without /Encoding (no code has a name then).
      DE: Der Name, den das eigene /Encoding des Programms ACode (0 bis
      255) gibt: False fuer ein Programm ohne /Encoding (dann hat kein Code
      einen Namen). }
    function BuiltinName(ACode: Integer; out AName: AnsiString): Boolean;
    { The width of the glyph named AName (the last charstring of the name),
      scaled by the first element of /FontMatrix to a width per 1000 units
      of text space; AKind ptw_None for a name without a charstring.
      DE: Die Breite der Glyphe mit dem Namen AName (der letzte Charstring
      des Namens), skaliert mit dem ersten Element von /FontMatrix auf eine
      Breite je 1000 Einheiten des Textraums; AKind ptw_None fuer einen
      Namen ohne Charstring. }
    function Width(const AName: AnsiString; out AKind: TLandrixEInvoicePdfType1WidthKind): Double;
    { Compares the glyphs of the program that have a width with ANames as
      6.2.11.4.2-1 does (see TLandrixEInvoicePdfCffProgram.CompareNames).
      False (not decided) for a glyph whose width is not decided.
      DE: Vergleicht die Glyphen des Programms, die eine Breite haben, mit
      ANames wie 6.2.11.4.2-1 (siehe
      TLandrixEInvoicePdfCffProgram.CompareNames). False (nicht
      entschieden) fuer eine Glyphe, deren Breite nicht entschieden ist. }
    function CompareNames(const ANames: array of AnsiString; out AHasMissing, AHasExtra: Boolean;
      out AMissing, AExtra: AnsiString): Boolean;
    { The longest glyph name and the bytes of all of them (the cost of the
      name lookups); the work done (charstring bytes interpreted).
      DE: Der laengste Glyphname und die Bytes aller Namen (die Kosten der
      Namenssuche); die geleistete Arbeit (interpretierte
      Charstring-Bytes). }
    property MaxNameLen: Integer read FMaxNameLen;
    property NameBytes: Int64 read FNameBytes;
    property Work: Int64 read FWork;
  end;

const
  { The work this reader does at most before it leaves a program
    undecided.
    DE: So viel Arbeit leistet dieser Leser hoechstens, bevor er ein
    Programm unentschieden laesst. }
  LandrixEInvoicePdfType1MaxWork = 4000000;

implementation

uses
  SysUtils, LandrixEInvoicePdfGlyphList;

type
  { A token of PostScript text: ptk_Int, ptk_Real, ptk_Name (/name),
    ptk_Word (an executable name), ptk_Open and ptk_Close (brackets and curly brackets),
    ptk_Other (a string, << >> or anything else). }
  TType1TokenKind = (ptk_None, ptk_Int, ptk_Real, ptk_Name, ptk_Word, ptk_Open, ptk_Close, ptk_Other);

  { Tokens of PostScript text with a position: Next reads the next token
    (ptk_None at the end); a token this lexer does not read raises
    ELandrixEInvoicePdfFontStop through Fail. }
  TType1Lexer = class(TObject)
  private
    FData: TLandrixEInvoicePdfBytes;
    FLen: Integer;
    FOwner: TLandrixEInvoicePdfType1Program;
  public
    Pos: Integer;
    Kind: TType1TokenKind;
    Text: AnsiString;
    IntVal: Int64;
    RealVal: Double;
    { the first and the position after the token }
    TokenStart: Integer;
    TokenEnd: Integer;
    constructor Create(AOwner: TLandrixEInvoicePdfType1Program; const AData: TLandrixEInvoicePdfBytes;
      AStart: Integer);
    procedure Fail(const AReason: string);
    procedure Next;
  end;

function IsSpace(B: Byte): Boolean;
begin
  Result := B in [0, 9, 10, 12, 13, 32];
end;

function IsDelim(B: Byte): Boolean;
begin
  Result := B in [Ord('('), Ord(')'), Ord('<'), Ord('>'), Ord('['), Ord(']'), Ord('{'), Ord('}'), Ord('/'),
    Ord('%')];
end;

procedure TLandrixEInvoicePdfType1Program.Stop(ALoad: TLandrixEInvoicePdfFontLoad; const AReason: string);
begin
  FLoad := ALoad;
  FReason := AReason;
  raise ELandrixEInvoicePdfFontStop.Create(AReason);
end;

constructor TType1Lexer.Create(AOwner: TLandrixEInvoicePdfType1Program; const AData: TLandrixEInvoicePdfBytes;
  AStart: Integer);
begin
  inherited Create;
  FOwner := AOwner;
  FData := AData;
  FLen := Integer(Length(AData));
  Pos := AStart;
  Kind := ptk_None;
end;

procedure TType1Lexer.Fail(const AReason: string);
begin
  FOwner.Stop(pfl_Undecided, AReason);
end;

{ Reads a number token (Text holds its characters): an integer of at most
  18 digits with an optional sign, or a real with one point; anything else
  (-|, radix numbers, exponents) is a word, which no number check accepts. }
procedure ReadNumber(L: TType1Lexer);
var
  I, Digits, Points: Integer;
  Neg: Boolean;
  Frac, Scale: Double;
  C: AnsiChar;
begin
  Digits := 0;
  Points := 0;
  Neg := False;
  L.IntVal := 0;
  Frac := 0;
  Scale := 1;
  for I := 1 to Length(L.Text) do
  begin
    C := L.Text[I];
    if (I = 1) and ((C = '-') or (C = '+')) then
      Neg := C = '-'
    else if C = '.' then
      Inc(Points)
    else if (C >= '0') and (C <= '9') then
    begin
      Inc(Digits);
      if Digits > 18 then
      begin
        L.Kind := ptk_Word;
        Exit;
      end;
      if Points = 0 then
        L.IntVal := L.IntVal * 10 + (Int64(Ord(C)) - Ord('0'))
      else
      begin
        Scale := Scale / 10;
        Frac := Frac + (Ord(C) - Ord('0')) * Scale;
      end;
    end
    else
    begin
      L.Kind := ptk_Word;
      Exit;
    end;
  end;
  if (Digits = 0) or (Digits > 18) or (Points > 1) then
  begin
    L.Kind := ptk_Word;
    Exit;
  end;
  if Neg then
    L.IntVal := -L.IntVal;
  if Points = 0 then
    L.Kind := ptk_Int
  else
  begin
    L.Kind := ptk_Real;
    L.RealVal := Abs(L.IntVal) + Frac;
    if Neg then
      L.RealVal := -L.RealVal;
  end;
end;

procedure TType1Lexer.Next;
var
  Start, Depth: Integer;
  B: Byte;
begin
  Kind := ptk_None;
  Text := '';
  { white space and comments }
  while Pos < FLen do
  begin
    B := FData[Pos];
    if IsSpace(B) then
      Inc(Pos)
    else if B = Ord('%') then
    begin
      while (Pos < FLen) and not (FData[Pos] in [10, 13]) do
        Inc(Pos);
    end
    else
      Break;
  end;
  TokenStart := Pos;
  if Pos >= FLen then
  begin
    TokenEnd := Pos;
    Exit;
  end;
  B := FData[Pos];
  Start := Pos;
  if (B = Ord('[')) or (B = Ord('{')) then
  begin
    Kind := ptk_Open;
    Text := AnsiChar(B);
    Inc(Pos);
  end
  else if (B = Ord(']')) or (B = Ord('}')) then
  begin
    Kind := ptk_Close;
    Text := AnsiChar(B);
    Inc(Pos);
  end
  else if B = Ord('(') then
  begin
    { a string: nested parentheses, backslash escapes }
    Kind := ptk_Other;
    Depth := 0;
    while Pos < FLen do
    begin
      B := FData[Pos];
      Inc(Pos);
      if B = Ord('\') then
        Inc(Pos)
      else if B = Ord('(') then
        Inc(Depth)
      else if B = Ord(')') then
      begin
        Dec(Depth);
        if Depth = 0 then
          Break;
      end;
    end;
    if Depth <> 0 then
      Fail('Type 1 string not closed');
  end
  else if B = Ord('<') then
  begin
    { << or a hexadecimal string }
    Kind := ptk_Other;
    Inc(Pos);
    if (Pos < FLen) and (FData[Pos] = Ord('<')) then
      Inc(Pos)
    else
    begin
      while (Pos < FLen) and (FData[Pos] <> Ord('>')) do
        Inc(Pos);
      if Pos >= FLen then
        Fail('Type 1 string not closed');
      Inc(Pos);
    end;
  end
  else if B = Ord('>') then
  begin
    Kind := ptk_Other;
    Inc(Pos);
    if (Pos < FLen) and (FData[Pos] = Ord('>')) then
      Inc(Pos);
  end
  else if B = Ord(')') then
    Fail('Type 1 token not read')
  else
  begin
    if B = Ord('/') then
    begin
      Kind := ptk_Name;
      Inc(Pos);
      Start := Pos;
    end;
    while (Pos < FLen) and not IsSpace(FData[Pos]) and not IsDelim(FData[Pos]) do
      Inc(Pos);
    if Pos > Start then
      SetString(Text, PAnsiChar(@FData[Start]), Pos - Start);
    if Kind <> ptk_Name then
    begin
      if (Text <> '') and (Text[1] in ['0'..'9', '-', '+', '.']) then
        ReadNumber(Self)
      else
        Kind := ptk_Word;
    end;
  end;
  TokenEnd := Pos;
end;

constructor TLandrixEInvoicePdfType1Program.Create(const AData: TLandrixEInvoicePdfBytes);
begin
  inherited Create;
  FLoad := pfl_Accepted;
  FScale := 1;
  FEncKind := 0;
  FLenIV := 4;
  FCount := 0;
  try
    Parse(AData);
  except
    on ELandrixEInvoicePdfFontStop do
      ;
  end;
end;

procedure TLandrixEInvoicePdfType1Program.Parse(const AData: TLandrixEInvoicePdfBytes);
var
  Start, I, N: Integer;
  R: Word;
  Priv: TLandrixEInvoicePdfBytes;
  C: Byte;
begin
  ParseClear(AData, Start);
  { the encrypted part: eexec decryption, the first four bytes dropped }
  N := Integer(Length(AData)) - Start;
  if N = 0 then
    Stop(pfl_Rejected, 'Type 1 program without encrypted part');
  if N < 4 then
    Stop(pfl_Undecided, 'Type 1 encrypted part too short');
  Priv := nil;
  SetLength(Priv, N);
  R := 55665;
  for I := 0 to N - 1 do
  begin
    C := AData[Start + I];
    Priv[I] := Byte(C xor (R shr 8));
    R := Word((Int64(C) + R) * 52845 + 22719);
  end;
  ParsePrivate(Priv);
end;

{ The value of the decimal digits AText (at most 18). }
function DigitsOf(const AText: AnsiString): Int64;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to Length(AText) do
    Result := Result * 10 + (Int64(Ord(AText[I])) - Ord('0'));
end;

{ The clear text part up to the keyword eexec: /Encoding (StandardEncoding,
  or the usual array: 256 array, the loop that fills it with .notdef and
  dup code /name put entries), /FontMatrix (an array of six numbers;
  default 0.001); AStart: the first byte of the encrypted part, after the
  white space (space, tab, line feed, carriage return) that follows eexec. }
procedure TLandrixEInvoicePdfType1Program.ParseClear(const AData: TLandrixEInvoicePdfBytes; out AStart: Integer);
const
  Loop: array[0..10] of AnsiString = ('0', '1', '255', '{', '1', 'index', 'exch', '/.notdef', 'put', '}', 'for');
var
  L: TType1Lexer;
  I, J, N, EexecAt: Integer;
  HasEnc, HasMatrix: Boolean;
  M: array[0..5] of Double;
  Code: Int64;
  Found: Boolean;
  Sep: AnsiString;

  function TokenIs(const S: AnsiString): Boolean;
  begin
    if (S <> '') and (S[1] = '/') then
      Result := (L.Kind = ptk_Name) and (L.Text = Copy(S, 2, MaxInt))
    else if (S = '{') or (S = '[') then
      Result := (L.Kind = ptk_Open) and (L.Text = S)
    else if (S = '}') or (S = ']') then
      Result := (L.Kind = ptk_Close) and (L.Text = S)
    else if (S <> '') and (S[1] in ['0'..'9']) then
      Result := (L.Kind = ptk_Int) and (L.IntVal = DigitsOf(S))
    else
      Result := (L.Kind = ptk_Word) and (L.Text = S);
  end;

begin
  AStart := 0;
  { veraPDF rejects a program without the keyword }
  Found := False;
  EexecAt := -1;
  N := Integer(Length(AData));
  for I := 0 to N - 5 do
    if (AData[I] = Ord('e')) and (AData[I + 1] = Ord('e')) and (AData[I + 2] = Ord('x')) and
      (AData[I + 3] = Ord('e')) and (AData[I + 4] = Ord('c')) then
    begin
      Found := True;
      EexecAt := I;
      Break;
    end;
  if not Found then
    Stop(pfl_Rejected, 'Type 1 program without eexec');
  if (N > 0) and (AData[0] = $80) then
    Stop(pfl_Undecided, 'Type 1 program in PFB segments');
  HasEnc := False;
  HasMatrix := False;
  L := TType1Lexer.Create(Self, AData, 0);
  try
    while True do
    begin
      L.Next;
      if L.Kind = ptk_None then
        L.Fail('Type 1 program without eexec keyword');
      if (L.Kind = ptk_Word) and (L.Text = 'eexec') then
        Break;
      if L.Pos > EexecAt + 5 then
        L.Fail('Type 1 eexec inside another token');
      if (L.Kind = ptk_Name) and (L.Text = 'Encoding') then
      begin
        if HasEnc then
          L.Fail('Type 1 /Encoding twice');
        HasEnc := True;
        L.Next;
        if (L.Kind = ptk_Word) and (L.Text = 'StandardEncoding') then
          FEncKind := 1
        else if TokenIs('256') then
        begin
          FEncKind := 2;
          L.Next;
          if not TokenIs('array') then
            L.Fail('Type 1 /Encoding not read');
          for J := 0 to High(Loop) do
          begin
            L.Next;
            if not TokenIs(Loop[J]) then
              L.Fail('Type 1 /Encoding not read');
          end;
          for J := 0 to 255 do
            FEncNames[J] := '.notdef';
          while True do
          begin
            L.Next;
            if not TokenIs('dup') then
              Break;
            L.Next;
            if L.Kind <> ptk_Int then
              L.Fail('Type 1 /Encoding not read');
            Code := L.IntVal;
            L.Next;
            if (L.Kind <> ptk_Name) or (Code < 0) or (Code > 255) then
              L.Fail('Type 1 /Encoding not read');
            FEncNames[Integer(Code)] := L.Text;
            L.Next;
            if not TokenIs('put') then
              L.Fail('Type 1 /Encoding not read');
          end;
          if TokenIs('readonly') then
            L.Next;
          if not TokenIs('def') then
            L.Fail('Type 1 /Encoding not read');
        end
        else
          L.Fail('Type 1 /Encoding not read');
      end
      else if (L.Kind = ptk_Name) and (L.Text = 'FontMatrix') then
      begin
        if HasMatrix then
          L.Fail('Type 1 /FontMatrix twice');
        HasMatrix := True;
        L.Next;
        if not TokenIs('[') then
          L.Fail('Type 1 /FontMatrix not read');
        for J := 0 to 5 do
        begin
          L.Next;
          if L.Kind = ptk_Int then
            M[J] := L.IntVal
          else if L.Kind = ptk_Real then
            M[J] := L.RealVal
          else
            L.Fail('Type 1 /FontMatrix not read');
        end;
        L.Next;
        if not TokenIs(']') then
          L.Fail('Type 1 /FontMatrix not read');
        if Abs(M[0]) > 1000000 then
          L.Fail('Type 1 /FontMatrix not decided');
        FScale := M[0] * 1000;
      end;
    end;
    if L.TokenEnd <> EexecAt + 5 then
      L.Fail('Type 1 eexec inside another token');
    AStart := L.TokenEnd;
  finally
    L.Free;
  end;
  if not HasMatrix then
    FScale := 1;
  { the white space after eexec as veraPDF reads it: CR, LF, CR LF, two
    LF, one space or one tab; anything else is not decided }
  while (AStart < N) and (AData[AStart] in [0, 9, 10, 12, 13, 32]) and (AStart - (EexecAt + 5) < 3) do
    Inc(AStart);
  Sep := '';
  for I := EexecAt + 5 to AStart - 1 do
    Sep := Sep + AnsiChar(AData[I]);
  if not ((Sep = #13) or (Sep = #10) or (Sep = #13#10) or (Sep = #10#10) or (Sep = ' ') or (Sep = #9)) then
    Stop(pfl_Undecided, 'Type 1 white space after eexec not decided');
  { the hexadecimal form (four hexadecimal digits first): not decided }
  if AStart + 4 <= N then
  begin
    Found := True;
    for I := AStart to AStart + 3 do
      if not (AData[I] in [Ord('0')..Ord('9'), Ord('A')..Ord('F'), Ord('a')..Ord('f')]) then
        Found := False;
    if Found then
      Stop(pfl_Undecided, 'Type 1 encrypted part in hexadecimal form');
  end;
end;

{ The decrypted part (without its first four bytes): /lenIV, the /Subrs
  array (dup index length RD bytes NP) and the /CharStrings dictionary
  (/name length RD bytes ND), RD also -| and ND also |-; the reading ends
  at the end of /CharStrings. }
procedure TLandrixEInvoicePdfType1Program.ParsePrivate(const APriv: TLandrixEInvoicePdfBytes);
var
  L: TType1Lexer;
  Len: Int64;
  Count, Index: Int64;
  I, J: Integer;
  HasLenIV, HasSubrs, HasStrings, Done: Boolean;
  Name: AnsiString;
  Bin, Plain: TLandrixEInvoicePdfBytes;
  R: Word;
  C: Byte;

  { a binary section after "length RD": one space, then the bytes }
  procedure ReadBinary(ALen: Int64; out ABytes: TLandrixEInvoicePdfBytes);
  begin
    ABytes := nil;
    if (L.Pos >= Integer(Length(APriv))) or (APriv[L.Pos] <> 32) then
      L.Fail('Type 1 binary section not read');
    if (ALen < 0) or (ALen > Int64(Length(APriv)) - L.Pos - 1) then
      L.Fail('Type 1 binary section beyond the data');
    SetLength(ABytes, Integer(ALen));
    if ALen > 0 then
      Move(APriv[L.Pos + 1], ABytes[0], Integer(ALen));
    L.Pos := L.Pos + 1 + Integer(ALen);
  end;

  function IsRD: Boolean;
  begin
    Result := (L.Kind = ptk_Word) and ((L.Text = 'RD') or (L.Text = '-|'));
  end;

  { the end of an entry: NP, |, put or noaccess put (ASubr), ND, |-, def or
    noaccess def }
  procedure EntryEnd(ASubr: Boolean);
  begin
    L.Next;
    if L.Kind <> ptk_Word then
      L.Fail('Type 1 entry not read');
    if L.Text = 'noaccess' then
    begin
      L.Next;
      if (L.Kind <> ptk_Word) or not (((L.Text = 'put') and ASubr) or ((L.Text = 'def') and not ASubr)) then
        L.Fail('Type 1 entry not read');
    end
    else if ASubr and not ((L.Text = 'NP') or (L.Text = '|') or (L.Text = 'put')) then
      L.Fail('Type 1 entry not read')
    else if not ASubr and not ((L.Text = 'ND') or (L.Text = '|-') or (L.Text = 'def')) then
      L.Fail('Type 1 entry not read');
  end;

begin
  HasLenIV := False;
  HasSubrs := False;
  HasStrings := False;
  Done := False;
  L := TType1Lexer.Create(Self, APriv, 4);
  try
    while not Done do
    begin
      L.Next;
      case L.Kind of
        ptk_None:
          L.Fail('Type 1 /CharStrings not found');
        ptk_Int:
          begin
            { a binary section elsewhere: skip it }
            Len := L.IntVal;
            L.Next;
            if IsRD then
              ReadBinary(Len, Bin)
            else
              L.Pos := L.TokenStart;
          end;
        ptk_Name:
          if L.Text = 'lenIV' then
          begin
            if HasLenIV then
              L.Fail('Type 1 /lenIV twice');
            HasLenIV := True;
            L.Next;
            if (L.Kind <> ptk_Int) or (L.IntVal < 0) or (L.IntVal > 255) then
              L.Fail('Type 1 /lenIV not decided');
            FLenIV := Integer(L.IntVal);
          end
          else if L.Text = 'Subrs' then
          begin
            if HasSubrs or HasStrings then
              L.Fail('Type 1 /Subrs not read');
            HasSubrs := True;
            L.Next;
            if (L.Kind <> ptk_Int) or (L.IntVal < 0) or (L.IntVal > 65536) then
              L.Fail('Type 1 /Subrs not read');
            Count := L.IntVal;
            L.Next;
            if (L.Kind <> ptk_Word) or (L.Text <> 'array') then
              L.Fail('Type 1 /Subrs not read');
            SetLength(FSubrs, Integer(Count));
            SetLength(FSubrSet, Integer(Count));
            for I := 0 to Integer(Count) - 1 do
              FSubrSet[I] := False;
            while True do
            begin
              L.Next;
              if (L.Kind <> ptk_Word) or (L.Text <> 'dup') then
                Break;
              L.Next;
              if (L.Kind <> ptk_Int) or (L.IntVal < 0) or (L.IntVal >= Count) then
                L.Fail('Type 1 /Subrs entry not read');
              Index := L.IntVal;
              L.Next;
              if L.Kind <> ptk_Int then
                L.Fail('Type 1 /Subrs entry not read');
              Len := L.IntVal;
              L.Next;
              if not IsRD then
                L.Fail('Type 1 /Subrs entry not read');
              ReadBinary(Len, Bin);
              FSubrs[Integer(Index)] := Bin;
              FSubrSet[Integer(Index)] := True;
              EntryEnd(True);
            end;
            { the token after the entries (ND, readonly def, ...) is read
              again by the loop }
            L.Pos := L.TokenStart;
          end
          else if L.Text = 'CharStrings' then
          begin
            if HasStrings then
              L.Fail('Type 1 /CharStrings twice');
            HasStrings := True;
            L.Next;
            if (L.Kind <> ptk_Int) or (L.IntVal < 0) then
              L.Fail('Type 1 /CharStrings not read');
            L.Next;
            if (L.Kind <> ptk_Word) or (L.Text <> 'dict') then
              L.Fail('Type 1 /CharStrings not read');
            L.Next;
            if (L.Kind <> ptk_Word) or (L.Text <> 'dup') then
              L.Fail('Type 1 /CharStrings not read');
            L.Next;
            if (L.Kind <> ptk_Word) or (L.Text <> 'begin') then
              L.Fail('Type 1 /CharStrings not read');
            while True do
            begin
              L.Next;
              if (L.Kind = ptk_Word) and (L.Text = 'end') then
                Break;
              if L.Kind <> ptk_Name then
                L.Fail('Type 1 /CharStrings entry not read');
              Name := L.Text;
              L.Next;
              if L.Kind <> ptk_Int then
                L.Fail('Type 1 /CharStrings entry not read');
              Len := L.IntVal;
              L.Next;
              if not IsRD then
                L.Fail('Type 1 /CharStrings entry not read');
              ReadBinary(Len, Bin);
              AddGlyph(Name, Bin);
              EntryEnd(False);
            end;
            Done := True;
          end;
      end;
    end;
  finally
    L.Free;
  end;
  { decrypt the subroutines and charstrings, then the widths }
  for J := 0 to Integer(Length(FSubrs)) - 1 do
    if FSubrSet[J] then
    begin
      Bin := FSubrs[J];
      if Length(Bin) < FLenIV then
      begin
        FSubrSet[J] := False;
        Continue;
      end;
      Plain := nil;
      SetLength(Plain, Integer(Length(Bin)) - FLenIV);
      R := 4330;
      for I := 0 to Integer(Length(Bin)) - 1 do
      begin
        C := Bin[I];
        if I >= FLenIV then
          Plain[I - FLenIV] := Byte(C xor (R shr 8));
        R := Word((Int64(C) + R) * 52845 + 22719);
      end;
      FSubrs[J] := Plain;
    end;
  SetLength(FWidths, FCount);
  SetLength(FKinds, FCount);
  for J := 0 to FCount - 1 do
    ComputeWidth(J);
  SortNames;
end;

procedure TLandrixEInvoicePdfType1Program.AddGlyph(const AName: AnsiString; const AString: TLandrixEInvoicePdfBytes);
begin
  if FCount >= Integer(Length(FNames)) then
  begin
    SetLength(FNames, 2 * FCount + 16);
    SetLength(FStrings, 2 * FCount + 16);
  end;
  FNames[FCount] := AName;
  FStrings[FCount] := AString;
  Inc(FCount);
  Inc(FNameBytes, Length(AName));
  if Length(AName) > FMaxNameLen then
    FMaxNameLen := Length(AName);
  Inc(FWork, 1 + Int64(Length(AName)));
  if FWork > LandrixEInvoicePdfType1MaxWork then
    Stop(pfl_Undecided, 'Type 1 program too large');
end;

{ The width of glyph AGlyph: its charstring decrypted (lenIV bytes dropped)
  and run up to hsbw or sbw with numbers, callsubr, return, div and
  rmoveto; endchar or a charstring that ends before is no width; any other
  operator is not decided. }
procedure TLandrixEInvoicePdfType1Program.ComputeWidth(AGlyph: Integer);
const
  MaxStack = 48;
  MaxDepth = 10;
  { a value beyond this (after div) or a width beyond it: not decided }
  MaxValue = 1000000000;
var
  Stack: array[0..MaxStack - 1] of Double;
  N: Integer;
  Plain: TLandrixEInvoicePdfBytes;
  Bin: TLandrixEInvoicePdfBytes;
  I: Integer;
  R: Word;
  C: Byte;
  Kind: TLandrixEInvoicePdfType1WidthKind;
  W: Double;

  function Push(V: Double): Boolean;
  begin
    Result := N < MaxStack;
    if Result then
    begin
      Stack[N] := V;
      Inc(N);
    end;
  end;

  { runs ACode; True when the run ends (Kind set: a width, no width or not
    decided), False after return }
  function Run(const ACode: TLandrixEInvoicePdfBytes; ADepth: Integer): Boolean;
  var
    P, Len, B, B1, Op: Integer;
    V: Int64;
    Idx: Integer;
  begin
    Result := True;
    P := 0;
    Len := Integer(Length(ACode));
    while P < Len do
    begin
      Inc(FWork);
      if FWork > LandrixEInvoicePdfType1MaxWork then
      begin
        Kind := ptw_Unsure;
        Exit;
      end;
      B := ACode[P];
      Inc(P);
      if B >= 32 then
      begin
        if B <= 246 then
          V := Int64(B) - 139
        else if B <= 250 then
        begin
          if P >= Len then
          begin
            Kind := ptw_Unsure;
            Exit;
          end;
          B1 := ACode[P];
          Inc(P);
          V := (Int64(B) - 247) * 256 + B1 + 108;
        end
        else if B <= 254 then
        begin
          if P >= Len then
          begin
            Kind := ptw_Unsure;
            Exit;
          end;
          B1 := ACode[P];
          Inc(P);
          V := -(Int64(B) - 251) * 256 - B1 - 108;
        end
        else
        begin
          if P + 4 > Len then
          begin
            Kind := ptw_Unsure;
            Exit;
          end;
          V := (Int64(ACode[P]) shl 24) or (Int64(ACode[P + 1]) shl 16) or (Int64(ACode[P + 2]) shl 8) or
            Int64(ACode[P + 3]);
          if V >= $80000000 then
            V := V - $100000000;
          Inc(P, 4);
        end;
        if not Push(V) then
          Exit;
        Continue;
      end;
      Op := B;
      if Op = 12 then
      begin
        if P >= Len then
        begin
          Kind := ptw_Unsure;
          Exit;
        end;
        Op := 32 + ACode[P];
        Inc(P);
      end;
      case Op of
        13:
          { hsbw: sbx wx }
          begin
            if N <> 2 then
              Kind := ptw_Unsure
            else
            begin
              Kind := ptw_Value;
              W := Stack[N - 1];
            end;
            Exit;
          end;
        32 + 7:
          { sbw: sbx sby wx wy }
          begin
            if N <> 4 then
              Kind := ptw_Unsure
            else
            begin
              Kind := ptw_Value;
              W := Stack[N - 2];
            end;
            Exit;
          end;
        14:
          begin
            Kind := ptw_None;
            Exit;
          end;
        10:
          begin
            if (N < 1) or (ADepth >= MaxDepth) or (Stack[N - 1] < 0) or (Stack[N - 1] >= Length(FSubrs)) or
              (Stack[N - 1] <> Int(Stack[N - 1])) then
            begin
              Kind := ptw_Unsure;
              Exit;
            end;
            Idx := Integer(Round(Stack[N - 1]));
            Dec(N);
            if (Idx < 0) or (Idx >= Length(FSubrs)) or not FSubrSet[Idx] then
            begin
              Kind := ptw_Unsure;
              Exit;
            end;
            if Run(FSubrs[Idx], ADepth + 1) then
              Exit;
          end;
        11:
          begin
            if ADepth = 0 then
              Kind := ptw_Unsure;
            Result := ADepth = 0;
            Exit;
          end;
        32 + 12:
          { div }
          begin
            if (N < 2) or (Stack[N - 1] = 0) then
            begin
              Kind := ptw_Unsure;
              Exit;
            end;
            if (Abs(Stack[N - 2]) > MaxValue) or (Abs(Stack[N - 1]) < 1 / MaxValue) then
            begin
              Kind := ptw_Unsure;
              Exit;
            end;
            Stack[N - 2] := Stack[N - 2] / Stack[N - 1];
            Dec(N);
          end;
        21:
          { rmoveto before the width: takes its two operands }
          begin
            if N <> 2 then
            begin
              Kind := ptw_Unsure;
              Exit;
            end;
            N := 0;
          end;
      else
        Kind := ptw_Unsure;
        Exit;
      end;
    end;
    { the end of the code without return or a width }
    Kind := ptw_Unsure;
  end;

begin
  FKinds[AGlyph] := ptw_Unsure;
  FWidths[AGlyph] := 0;
  Bin := FStrings[AGlyph];
  if Length(Bin) < FLenIV then
    Exit;
  Plain := nil;
  SetLength(Plain, Integer(Length(Bin)) - FLenIV);
  R := 4330;
  for I := 0 to Integer(Length(Bin)) - 1 do
  begin
    C := Bin[I];
    if I >= FLenIV then
      Plain[I - FLenIV] := Byte(C xor (R shr 8));
    R := Word((Int64(C) + R) * 52845 + 22719);
  end;
  Inc(FWork, Length(Bin));
  N := 0;
  W := 0;
  Kind := ptw_Unsure;
  Run(Plain, 0);
  if (Kind = ptw_Value) and ((Abs(W) > MaxValue) or (Abs(FScale) > MaxValue)) then
    Kind := ptw_Unsure;
  FKinds[AGlyph] := Kind;
  if Kind = ptw_Value then
    FWidths[AGlyph] := W * FScale;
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

{ Orders the glyphs by name, then by index (a merge sort, stable). }
procedure TLandrixEInvoicePdfType1Program.SortNames;
var
  Tmp: array of Integer;
  Step, Lo, Mid, Hi, I, J, K: Integer;
begin
  SetLength(FSorted, FCount);
  Tmp := nil;
  SetLength(Tmp, FCount);
  for I := 0 to FCount - 1 do
    FSorted[I] := I;
  Step := 1;
  while Step < FCount do
  begin
    Lo := 0;
    while Lo < FCount do
    begin
      Mid := Lo + Step;
      if Mid > FCount then
        Mid := FCount;
      Hi := Mid + Step;
      if Hi > FCount then
        Hi := FCount;
      I := Lo;
      J := Mid;
      K := Lo;
      while (I < Mid) or (J < Hi) do
      begin
        if (J >= Hi) or ((I < Mid) and (CompareBytes(FNames[FSorted[I]], FNames[FSorted[J]]) <= 0)) then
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
    for I := 0 to FCount - 1 do
      FSorted[I] := Tmp[I];
    Step := 2 * Step;
  end;
end;

{ The last glyph named AName, -1 none. }
function TLandrixEInvoicePdfType1Program.Find(const AName: AnsiString): Integer;
var
  Lo, Hi, Mid, C: Integer;
begin
  Result := -1;
  Lo := 0;
  Hi := FCount - 1;
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    C := CompareBytes(FNames[FSorted[Mid]], AName);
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

function TLandrixEInvoicePdfType1Program.BuiltinName(ACode: Integer; out AName: AnsiString): Boolean;
begin
  AName := '';
  Result := False;
  if (ACode < 0) or (ACode > 255) then
    Exit;
  case FEncKind of
    1:
      begin
        AName := LandrixEInvoicePdfEncodingName(pse_Standard, ACode);
        Result := True;
      end;
    2:
      begin
        AName := FEncNames[ACode];
        Result := True;
      end;
  end;
end;

function TLandrixEInvoicePdfType1Program.Width(const AName: AnsiString;
  out AKind: TLandrixEInvoicePdfType1WidthKind): Double;
var
  G: Integer;
begin
  Result := 0;
  G := Find(AName);
  if G < 0 then
  begin
    AKind := ptw_None;
    Exit;
  end;
  AKind := FKinds[G];
  Result := FWidths[G];
end;

function TLandrixEInvoicePdfType1Program.CompareNames(const ANames: array of AnsiString; out AHasMissing,
  AHasExtra: Boolean; out AMissing, AExtra: AnsiString): Boolean;
var
  Sorted, Tmp: array of AnsiString;
  N, Step, Lo, Mid, Hi, I, J, K, G: Integer;
  Kind: TLandrixEInvoicePdfType1WidthKind;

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
  { the glyphs: the last charstring of each name }
  for G := 0 to FCount - 1 do
    if (Find(FNames[G]) = G) and (FKinds[G] = ptw_Unsure) then
      Exit;
  N := Integer(Length(ANames));
  Sorted := nil;
  Tmp := nil;
  SetLength(Sorted, N);
  SetLength(Tmp, N);
  for I := 0 to N - 1 do
    Sorted[I] := ANames[I];
  Step := 1;
  while Step < N do
  begin
    Lo := 0;
    while Lo < N do
    begin
      Mid := Lo + Step;
      if Mid > N then
        Mid := N;
      Hi := Mid + Step;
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
    Step := 2 * Step;
  end;
  for I := 0 to N - 1 do
  begin
    Self.Width(Sorted[I], Kind);
    if (Kind <> ptw_Value) and (Sorted[I] <> '.notdef') then
    begin
      AHasExtra := True;
      AExtra := Sorted[I];
      Break;
    end;
  end;
  for G := 0 to FCount - 1 do
    if (Find(FNames[G]) = G) and (FKinds[G] = ptw_Value) and (FNames[G] <> '.notdef') and
      not Listed(FNames[G]) then
    begin
      AHasMissing := True;
      AMissing := FNames[G];
      Break;
    end;
  Result := True;
end;

end.
