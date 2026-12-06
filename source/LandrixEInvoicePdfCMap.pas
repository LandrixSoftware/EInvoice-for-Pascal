{
  EInvoice-for-Pascal
  Copyright (C) 2026 Landrix Software GmbH & Co. KG
  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.
  See LICENSE and COMMERCIAL-LICENSE.md.
  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ The reader of embedded CMap programs (the stream of a Type 0 font's
  /Encoding) for the PDF/A font rules (ISO 19005-2/-3, 6.1.13 and
  6.2.11.3.3), as veraPDF reads them.

  /WMode: veraPDF takes the three tokens /WMode, a number and def anywhere
  in the program outside procedures and arrays (inside a dictionary, before
  begincmap, after endcmap, after stray closing brackets or bytes it does
  not read), the last of them wins, and a program without one has /WMode
  0. Not decided: a /WMode name outside procedures and arrays not followed
  by an integer (or a real without fraction) and def, a value beyond 32
  bits, a name with #.

  Codes and CIDs: veraPDF reads the blocks begincodespacerange,
  begincidrange, begincidchar and beginnotdefrange outside procedures and
  arrays, each with exactly the number of entries the integer before it
  gives (the end keyword is not needed). A source code is compared as a
  number, whatever its length; the last cidrange or cidchar entry that
  holds a code gives its CID, the first notdefrange entry that holds it
  only where none does, and a code without any has CID 0. veraPDF splits a string into codes by the
  codespace ranges in their order: the first range whose first byte
  matches decides, giving the code of its length when every byte lies
  between the bytes of its bounds and code 0 of that length otherwise; with
  no such range the code is 0 and as long as the first range; bytes beyond
  the string count as FF; without codespace ranges every byte is code 0.
  Not decided: codespace ranges whose lengths
  decrease, an entry that is not of hexadecimal strings of one to four
  bytes (bounds of a codespace range of one length) and integers of 32
  bits, a block without an integer before it or not complete, a block of
  bfchar or bfrange, a code or CID beyond 31 bits.

  Not decided for both: a string or hexadecimal string that is not closed,
  a hexadecimal string with other bytes than digits and white space,
  brackets of two kinds closing each other and a program with the usecmap
  operator (UseCMap).
  DE: Der Leser fuer eingebettete CMap-Programme (der Stream des /Encoding
  einer Type-0-Schrift) fuer die PDF/A-Schriftregeln (ISO 19005-2/-3, 6.1.13
  und 6.2.11.3.3), wie veraPDF sie liest.

  /WMode: veraPDF nimmt die drei Token /WMode, eine Zahl und def irgendwo im
  Programm ausserhalb von Prozeduren und Arrays (in einem Dictionary, vor
  begincmap, nach endcmap, nach verirrten schliessenden Klammern oder
  Bytes, die es nicht liest), der letzte gewinnt, und ein Programm ohne ihn
  hat /WMode 0. Nicht entschieden: ein Name /WMode ausserhalb von
  Prozeduren und Arrays, dem keine ganze Zahl (oder reelle Zahl ohne
  Nachkommastellen) und def folgt, ein Wert jenseits von 32 Bit, ein Name
  mit #.

  Codes und CIDs: veraPDF liest die Bloecke begincodespacerange,
  begincidrange, begincidchar und beginnotdefrange ausserhalb von
  Prozeduren und Arrays, jeweils mit genau so vielen Eintraegen, wie die
  ganze Zahl davor angibt (das Ende-Schluesselwort ist nicht noetig). Ein
  Quellcode wird als Zahl verglichen, gleich welcher Laenge; der letzte
  cidrange- oder cidchar-Eintrag, der einen Code enthaelt, gibt seine CID,
  der erste notdefrange-Eintrag, der ihn enthaelt, nur, wo keiner das tut,
  und ein Code ohne Eintrag hat CID 0. veraPDF teilt einen String nach den
  Codespace-Bereichen in ihrer Reihenfolge in Codes: der erste Bereich,
  dessen erstes Byte passt, entscheidet; er gibt den Code seiner Laenge,
  wenn jedes Byte zwischen den Bytes seiner Grenzen liegt, sonst Code 0
  dieser Laenge; ohne einen solchen Bereich ist der Code 0 und so lang wie
  der erste Bereich; Bytes hinter dem String zaehlen als FF; ohne
  Codespace-Bereiche ist jedes Byte Code 0. Nicht
  entschieden: Codespace-Bereiche mit fallender Laenge, ein Eintrag, der
  nicht aus hexadezimalen Strings von einem bis vier Bytes (Grenzen eines
  Codespace-Bereichs von einer Laenge) und ganzen Zahlen von 32 Bit
  besteht, ein Block ohne ganze Zahl davor oder unvollstaendig, ein Block
  bfchar oder bfrange, ein Code oder eine CID jenseits von 31 Bit.

  Fuer beides nicht entschieden: ein String oder hexadezimaler String, der
  nicht geschlossen wird, ein hexadezimaler String mit anderen Bytes als
  Ziffern und Leerraum, Klammern zweier Arten, die einander schliessen, und
  ein Programm mit dem Operator usecmap (UseCMap). }

{ API: internal. May change in any release; use the facade LandrixEInvoice
  or the stable units instead.
  DE: API: intern. Kann sich in jeder Version aendern; stattdessen die
  Fassade LandrixEInvoice oder die stabilen Units verwenden. }
unit LandrixEInvoicePdfCMap;

{$I LandrixEInvoice.inc}

interface

uses
  LandrixEInvoicePdfObjects;

type
  { The bytes of a codespace bound (one to four).
    DE: Die Bytes einer Codespace-Grenze (eins bis vier). }
  TLandrixEInvoicePdfCMapCode = array[0..3] of Byte;

  { An embedded CMap program read from its decoded stream data.
    DE: Ein eingebettetes CMap-Programm, gelesen aus seinen dekodierten
    Stream-Daten. }
  TLandrixEInvoicePdfCMapProgram = class(TObject)
  private
    FWMode: Int64;
    FWModeKnown: Boolean;
    FUseCMap: Boolean;
    FMapKnown: Boolean;
    FSpaceLen: array of Integer;
    FSpaceLo: array of TLandrixEInvoicePdfCMapCode;
    FSpaceHi: array of TLandrixEInvoicePdfCMapCode;
    FSpaceCount: Integer;
    FCidLo, FCidHi, FCidStart: array of Int64;
    FCidCount: Integer;
    FNdLo, FNdHi, FNdCid: array of Int64;
    FNdCount: Integer;
    FMaxCid: Int64;
    FHasCid: Boolean;
    FTable: array of Integer;
    FTableBuilt: Boolean;
    FTableTried: Boolean;
    FWork: Int64;
    procedure Parse(const AData: TLandrixEInvoicePdfBytes);
    procedure AddSpace(ALen: Integer; const ALo, AHi: TLandrixEInvoicePdfCMapCode);
    procedure AddCid(ALo, AHi, AStart: Int64);
    procedure AddNotdef(ALo, AHi, ACid: Int64);
  public
    { Reads AData (the decoded program).
      DE: Liest AData (das dekodierte Programm). }
    constructor Create(const AData: TLandrixEInvoicePdfBytes);
    { The /WMode of the program as veraPDF reads it (0 without one); only
      with WModeKnown.
      DE: Der /WMode des Programms, wie veraPDF ihn liest (0 ohne ihn); nur
      mit WModeKnown. }
    property WMode: Int64 read FWMode;
    property WModeKnown: Boolean read FWModeKnown;
    { True for a program with the usecmap operator.
      DE: True fuer ein Programm mit dem Operator usecmap. }
    property UseCMap: Boolean read FUseCMap;
    { The codespace ranges and the CID entries are read as veraPDF reads
      them (MaxCid, CidOf).
      DE: Die Codespace-Bereiche und die CID-Eintraege sind gelesen, wie
      veraPDF sie liest (MaxCid, CidOf). }
    property MapKnown: Boolean read FMapKnown;
    { MapKnown, and veraPDF's split of strings into codes is decided
      (NextCode): the lengths of the codespace ranges do not decrease.
      DE: MapKnown, und veraPDFs Teilung von Strings in Codes ist
      entschieden (NextCode): die Laengen der Codespace-Bereiche fallen
      nicht. }
    function SplitKnown: Boolean;
    { The next code of the string AData (ALen bytes) from APos, which moves
      past it (SplitKnown); AKnown False for a code beyond 31 bits.
      DE: Der naechste Code des Strings AData (ALen Bytes) ab APos, das
      dahinter rueckt (SplitKnown); AKnown False fuer einen Code jenseits
      von 31 Bit. }
    procedure NextCode(const AData: TLandrixEInvoicePdfBytes; ALen: Integer; var APos: Integer; out ACode: Int64;
      out AKnown: Boolean);
    { The CID of ACode (MapKnown); adds the work to Work.
      DE: Die CID von ACode (MapKnown); zaehlt die Arbeit zu Work. }
    function CidOf(ACode: Int64): Int64;
    { Builds the lookup table of the codes 0 to 65535 (CidOf works without
      it); adds the work to Work.
      DE: Baut die Nachschlagetabelle der Codes 0 bis 65535 (CidOf geht
      auch ohne); zaehlt die Arbeit zu Work. }
    procedure Prepare;
    { The highest CID of the cidchar entries and of the last CIDs of the
      cidrange entries (its first CID plus the high bound minus the low
      bound); only with HasCid and MapKnown.
      DE: Die hoechste CID der cidchar-Eintraege und der letzten CIDs der
      cidrange-Eintraege (ihre erste CID plus obere minus untere Grenze);
      nur mit HasCid und MapKnown. }
    property MaxCid: Int64 read FMaxCid;
    { True when the program has a cidchar or cidrange entry (MaxCid).
      DE: True, wenn das Programm einen cidchar- oder cidrange-Eintrag hat
      (MaxCid). }
    property HasCid: Boolean read FHasCid;
    { The work done by NextCode, CidOf and Prepare (ranges and entries
      looked at).
      DE: Die von NextCode, CidOf und Prepare geleistete Arbeit
      (betrachtete Bereiche und Eintraege). }
    property Work: Int64 read FWork;
  end;

implementation

const
  { codes and CIDs fit into 31 bits }
  MaxCode31 = 2147483647;
  { the entries above which CidOf uses a table for codes up to 65535 }
  TableFrom = 64;
  { the most table entries Prepare writes }
  MaxTableWork = 16000000;

type
  { a token: ctk_Name (/name), ctk_Int, ctk_Real, ctk_Word (any other
    regular token), ctk_Hex (a hexadecimal string), ctk_Other (strings,
    dictionary brackets, stray closing brackets, procedures and arrays) }
  TCMapTokenKind = (ctk_None, ctk_Name, ctk_Int, ctk_Real, ctk_Word, ctk_Hex, ctk_Other);

  { a block of entries: none, codespace, cidrange, cidchar, notdefrange }
  TCMapBlock = (cbk_None, cbk_Space, cbk_CidRange, cbk_CidChar, cbk_NotdefRange);

  { a hexadecimal string: its bytes (the first four), their number and
    whether it is valid (an even number of digits, only digits and white
    space) }
  THexToken = record
    Bytes: TLandrixEInvoicePdfCMapCode;
    Len: Integer;
    Valid: Boolean;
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

function HexDigit(B: Byte): Integer;
begin
  if (B >= Ord('0')) and (B <= Ord('9')) then
    Result := B - Ord('0')
  else if (B >= Ord('A')) and (B <= Ord('F')) then
    Result := B - Ord('A') + 10
  else if (B >= Ord('a')) and (B <= Ord('f')) then
    Result := B - Ord('a') + 10
  else
    Result := -1;
end;

function HasHash(const AText: AnsiString): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to Length(AText) do
    if AText[I] = '#' then
    begin
      Result := True;
      Exit;
    end;
end;

{ The number of the bytes of H (one to four, ALen of them). }
function HexValue(const H: THexToken): Int64;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to H.Len - 1 do
    Result := Result * 256 + H.Bytes[I];
end;

{ The value of the number token AText: AKind ctk_Int (AInt) or ctk_Real
  (AReal), ctk_Word for anything else. A real counts as integral only in
  the form digits, point, zeros (1.0); any other real and an integer above
  11 digits get AReal 0.5 (with a fraction: not decided). }
procedure NumberOf(const AText: AnsiString; out AKind: TCMapTokenKind; out AInt: Int64; out AReal: Double);
var
  I, IntDigits, FracDigits, Points: Integer;
  Neg, Big, FracZero: Boolean;
  C: AnsiChar;
begin
  AKind := ctk_Word;
  AInt := 0;
  AReal := 0;
  IntDigits := 0;
  FracDigits := 0;
  Points := 0;
  Neg := False;
  Big := False;
  FracZero := True;
  for I := 1 to Length(AText) do
  begin
    C := AText[I];
    if (I = 1) and ((C = '-') or (C = '+')) then
      Neg := C = '-'
    else if C = '.' then
      Inc(Points)
    else if (C >= '0') and (C <= '9') then
    begin
      if Points = 0 then
      begin
        Inc(IntDigits);
        if AInt > 100000000000 then
          Big := True
        else
          AInt := AInt * 10 + (Int64(Ord(C)) - Ord('0'));
      end
      else
      begin
        Inc(FracDigits);
        if C <> '0' then
          FracZero := False;
      end;
    end
    else
      Exit;
  end;
  if (IntDigits + FracDigits = 0) or (Points > 1) then
    Exit;
  if Neg then
    AInt := -AInt;
  if (Points = 0) and not Big then
    AKind := ctk_Int
  else
  begin
    AKind := ctk_Real;
    if not Big and (IntDigits > 0) and (FracDigits > 0) and FracZero then
      AReal := AInt
    else
      AReal := 0.5;
  end;
end;

constructor TLandrixEInvoicePdfCMapProgram.Create(const AData: TLandrixEInvoicePdfBytes);
begin
  inherited Create;
  FWMode := 0;
  FWModeKnown := True;
  FUseCMap := False;
  FMapKnown := True;
  FSpaceCount := 0;
  FCidCount := 0;
  FNdCount := 0;
  FMaxCid := 0;
  FHasCid := False;
  FTableBuilt := False;
  FTableTried := False;
  FWork := 0;
  Parse(AData);
end;

procedure TLandrixEInvoicePdfCMapProgram.AddSpace(ALen: Integer; const ALo, AHi: TLandrixEInvoicePdfCMapCode);
begin
  if FSpaceCount >= Integer(Length(FSpaceLen)) then
  begin
    SetLength(FSpaceLen, 2 * FSpaceCount + 4);
    SetLength(FSpaceLo, 2 * FSpaceCount + 4);
    SetLength(FSpaceHi, 2 * FSpaceCount + 4);
  end;
  FSpaceLen[FSpaceCount] := ALen;
  FSpaceLo[FSpaceCount] := ALo;
  FSpaceHi[FSpaceCount] := AHi;
  Inc(FSpaceCount);
end;

procedure TLandrixEInvoicePdfCMapProgram.AddCid(ALo, AHi, AStart: Int64);
var
  Last: Int64;
begin
  Last := AStart + (AHi - ALo);
  if (Last < -MaxCode31) or (Last > MaxCode31) then
  begin
    FMapKnown := False;
    Exit;
  end;
  if not FHasCid or (Last > FMaxCid) then
    FMaxCid := Last;
  FHasCid := True;
  if FCidCount >= Integer(Length(FCidLo)) then
  begin
    SetLength(FCidLo, 2 * FCidCount + 16);
    SetLength(FCidHi, 2 * FCidCount + 16);
    SetLength(FCidStart, 2 * FCidCount + 16);
  end;
  FCidLo[FCidCount] := ALo;
  FCidHi[FCidCount] := AHi;
  FCidStart[FCidCount] := AStart;
  Inc(FCidCount);
end;

procedure TLandrixEInvoicePdfCMapProgram.AddNotdef(ALo, AHi, ACid: Int64);
begin
  if FNdCount >= Integer(Length(FNdLo)) then
  begin
    SetLength(FNdLo, 2 * FNdCount + 4);
    SetLength(FNdHi, 2 * FNdCount + 4);
    SetLength(FNdCid, 2 * FNdCount + 4);
  end;
  FNdLo[FNdCount] := ALo;
  FNdHi[FNdCount] := AHi;
  FNdCid[FNdCount] := ACid;
  Inc(FNdCount);
end;

procedure TLandrixEInvoicePdfCMapProgram.Parse(const AData: TLandrixEInvoicePdfBytes);
var
  Pos, Len, Start, Depth, Paren, State, Digits, D, Field: Integer;
  B: Byte;
  Kind, PrevKind: TCMapTokenKind;
  Text, Openers: AnsiString;
  IntVal, Pending, PrevInt, Left: Int64;
  RealVal: Double;
  Hex: THexToken;
  Block: TCMapBlock;
  F0, F1: THexToken;
  Ok: Boolean;
begin
  Len := Integer(Length(AData));
  Pos := 0;
  Depth := 0;
  Openers := '';
  { 0: nothing pending, 1: after /WMode, 2: after /WMode and its value }
  State := 0;
  Pending := 0;
  PrevKind := ctk_None;
  PrevInt := 0;
  Block := cbk_None;
  Left := 0;
  Field := 0;
  F0.Len := 0;
  F1.Len := 0;
  Hex.Len := 0;
  Hex.Valid := False;
  while True do
  begin
    { white space and comments }
    while Pos < Len do
    begin
      B := AData[Pos];
      if IsSpace(B) then
        Inc(Pos)
      else if B = Ord('%') then
      begin
        while (Pos < Len) and not (AData[Pos] in [10, 13]) do
          Inc(Pos);
      end
      else
        Break;
    end;
    if Pos >= Len then
      Break;
    B := AData[Pos];
    Kind := ctk_Other;
    Text := '';
    IntVal := 0;
    RealVal := 0;
    if B = Ord('(') then
    begin
      Paren := 0;
      while Pos < Len do
      begin
        B := AData[Pos];
        Inc(Pos);
        if B = Ord('\') then
          Inc(Pos)
        else if B = Ord('(') then
          Inc(Paren)
        else if B = Ord(')') then
        begin
          Dec(Paren);
          if Paren = 0 then
            Break;
        end;
      end;
      if Paren <> 0 then
      begin
        FWModeKnown := False;
        FMapKnown := False;
        Exit;
      end;
    end
    else if B = Ord('<') then
    begin
      Inc(Pos);
      if (Pos < Len) and (AData[Pos] = Ord('<')) then
        Inc(Pos)
      else
      begin
        Kind := ctk_Hex;
        Hex.Len := 0;
        Hex.Valid := True;
        Digits := 0;
        while (Pos < Len) and (AData[Pos] <> Ord('>')) do
        begin
          D := HexDigit(AData[Pos]);
          if D >= 0 then
          begin
            if Digits div 2 < 4 then
            begin
              if Digits mod 2 = 0 then
                Hex.Bytes[Digits div 2] := Byte(D * 16)
              else
                Hex.Bytes[Digits div 2] := Byte(Hex.Bytes[Digits div 2] + D);
            end;
            Inc(Digits);
          end
          else if not IsSpace(AData[Pos]) then
          begin
            { a byte other than a hexadecimal digit or white space: not
              decided }
            FWModeKnown := False;
            FMapKnown := False;
          end;
          Inc(Pos);
        end;
        if Pos >= Len then
        begin
          FWModeKnown := False;
          FMapKnown := False;
          Exit;
        end;
        Inc(Pos);
        if (Digits mod 2 <> 0) or (Digits = 0) or (Digits > 8) then
          Hex.Valid := False
        else
          Hex.Len := Digits div 2;
      end;
    end
    else if B = Ord('>') then
    begin
      Inc(Pos);
      if (Pos < Len) and (AData[Pos] = Ord('>')) then
        Inc(Pos);
    end
    else if (B = Ord('[')) or (B = Ord('{')) then
    begin
      Inc(Pos);
      Inc(Depth);
      Openers := Openers + AnsiChar(B);
    end
    else if (B = Ord(']')) or (B = Ord('}')) then
    begin
      Inc(Pos);
      if Depth > 0 then
      begin
        { a closing bracket of the other kind: not decided }
        if ((B = Ord(']')) and (Openers[Depth] <> '[')) or ((B = Ord('}')) and (Openers[Depth] <> '{')) then
        begin
          FWModeKnown := False;
          FMapKnown := False;
        end;
        Dec(Depth);
        SetLength(Openers, Depth);
      end;
    end
    else if B = Ord(')') then
      Inc(Pos)
    else
    begin
      if B = Ord('/') then
      begin
        Kind := ctk_Name;
        Inc(Pos);
      end;
      Start := Pos;
      while (Pos < Len) and not IsSpace(AData[Pos]) and not IsDelim(AData[Pos]) do
        Inc(Pos);
      if Pos > Start then
        SetString(Text, PAnsiChar(@AData[Start]), Pos - Start);
      if Kind <> ctk_Name then
        NumberOf(Text, Kind, IntVal, RealVal);
    end;
    if (Kind = ctk_Word) and (Text = 'usecmap') then
      FUseCMap := True;
    { the entries of a block: hexadecimal strings, integers of 32 bits }
    if Block <> cbk_None then
    begin
      Ok := False;
      if (Kind = ctk_Hex) and Hex.Valid and ((Field = 0) or ((Field = 1) and (Block <> cbk_CidChar))) then
      begin
        Ok := True;
        if Field = 0 then
          F0 := Hex
        else
          F1 := Hex;
        Inc(Field);
        if (Block = cbk_Space) and (Field = 2) then
        begin
          if F0.Len <> F1.Len then
            Ok := False
          else
            AddSpace(F0.Len, F0.Bytes, F1.Bytes);
          Field := 0;
        end;
      end
      else if (Kind = ctk_Int) and (IntVal >= -MaxCode31) and (IntVal <= MaxCode31) and
        (((Field = 1) and (Block = cbk_CidChar)) or ((Field = 2) and (Block in [cbk_CidRange, cbk_NotdefRange]))) then
      begin
        Ok := True;
        if (HexValue(F0) > MaxCode31) or ((Block <> cbk_CidChar) and (HexValue(F1) > MaxCode31)) then
          Ok := False
        else if Block = cbk_CidChar then
          AddCid(HexValue(F0), HexValue(F0), IntVal)
        else if Block = cbk_CidRange then
          AddCid(HexValue(F0), HexValue(F1), IntVal)
        else
          AddNotdef(HexValue(F0), HexValue(F1), IntVal);
        Field := 0;
      end;
      if not Ok then
      begin
        FMapKnown := False;
        Block := cbk_None;
      end
      else if Field = 0 then
      begin
        Dec(Left);
        if Left = 0 then
          Block := cbk_None;
      end;
    end
    else if (Kind = ctk_Word) and (Depth = 0) and ((Text = 'begincodespacerange') or (Text = 'begincidrange') or
      (Text = 'begincidchar') or (Text = 'beginnotdefrange')) then
    begin
      if (PrevKind <> ctk_Int) or (PrevInt < 0) or (PrevInt > Len) then
        FMapKnown := False
      else if PrevInt > 0 then
      begin
        if Text = 'begincodespacerange' then
          Block := cbk_Space
        else if Text = 'begincidrange' then
          Block := cbk_CidRange
        else if Text = 'begincidchar' then
          Block := cbk_CidChar
        else
          Block := cbk_NotdefRange;
        Left := PrevInt;
        Field := 0;
      end;
    end
    else if (Kind = ctk_Word) and (Depth = 0) and ((Text = 'beginbfchar') or (Text = 'beginbfrange')) then
      FMapKnown := False;
    PrevKind := Kind;
    PrevInt := IntVal;
    { the pattern /WMode number def }
    case State of
      1:
        begin
          State := 0;
          if Kind = ctk_Int then
          begin
            if (IntVal < -2147483647) or (IntVal > 2147483647) then
              FWModeKnown := False;
            Pending := IntVal;
            State := 2;
          end
          else if (Kind = ctk_Real) and (RealVal = Int(RealVal)) and (Abs(RealVal) < 2147483647) then
          begin
            Pending := Round(RealVal);
            State := 2;
          end
          else
            FWModeKnown := False;
        end;
      2:
        begin
          State := 0;
          if (Kind = ctk_Word) and (Text = 'def') then
            FWMode := Pending
          else
            FWModeKnown := False;
        end;
    end;
    if (Kind = ctk_Name) and (Depth = 0) and (State = 0) then
    begin
      if Text = 'WMode' then
        State := 1
      else if HasHash(Text) then
        { a name with # might be /WMode }
        FWModeKnown := False;
    end;
  end;
  { a /WMode at the end without its value and def }
  if State <> 0 then
    FWModeKnown := False;
  { a block not complete }
  if Block <> cbk_None then
    FMapKnown := False;
end;

function TLandrixEInvoicePdfCMapProgram.SplitKnown: Boolean;
var
  I: Integer;
begin
  Result := FMapKnown;
  for I := 1 to FSpaceCount - 1 do
    if FSpaceLen[I] < FSpaceLen[I - 1] then
      Result := False;
end;

procedure TLandrixEInvoicePdfCMapProgram.NextCode(const AData: TLandrixEInvoicePdfBytes; ALen: Integer;
  var APos: Integer; out ACode: Int64; out AKnown: Boolean);
var
  I, J: Integer;
  B: Byte;
  Match: Boolean;
begin
  ACode := 0;
  AKnown := True;
  if FSpaceCount = 0 then
  begin
    { every code is 0 }
    Inc(APos);
    Exit;
  end;
  for I := 0 to FSpaceCount - 1 do
  begin
    Inc(FWork);
    if APos < ALen then
      B := AData[APos]
    else
      B := $FF;
    if (B >= FSpaceLo[I][0]) and (B <= FSpaceHi[I][0]) then
    begin
      Match := True;
      for J := 0 to FSpaceLen[I] - 1 do
      begin
        if APos + J < ALen then
          B := AData[APos + J]
        else
          B := $FF;
        if (B < FSpaceLo[I][J]) or (B > FSpaceHi[I][J]) then
          Match := False;
        ACode := ACode * 256 + B;
      end;
      if not Match then
        ACode := 0
      else if ACode > MaxCode31 then
        AKnown := False;
      Inc(APos, FSpaceLen[I]);
      Exit;
    end;
  end;
  Inc(APos, FSpaceLen[0]);
end;

procedure TLandrixEInvoicePdfCMapProgram.Prepare;
var
  I: Integer;
  C, Lo, Hi, Total: Int64;
begin
  if FTableTried or (FCidCount + FNdCount <= TableFrom) then
    Exit;
  FTableTried := True;
  { no table for too many entries (CidOf then looks at the entries) }
  Total := 65536;
  for I := 0 to FNdCount - 1 do
    if (FNdLo[I] <= 65535) and (FNdHi[I] >= FNdLo[I]) then
      if FNdHi[I] > 65535 then
        Total := Total + 65536 - FNdLo[I]
      else
        Total := Total + FNdHi[I] - FNdLo[I] + 1;
  for I := 0 to FCidCount - 1 do
    if (FCidLo[I] <= 65535) and (FCidHi[I] >= FCidLo[I]) then
      if FCidHi[I] > 65535 then
        Total := Total + 65536 - FCidLo[I]
      else
        Total := Total + FCidHi[I] - FCidLo[I] + 1;
  Inc(FWork, Int64(FNdCount) + FCidCount);
  if Total > MaxTableWork then
    Exit;
  Inc(FWork, Total);
  FTableBuilt := True;
  SetLength(FTable, 65536);
  for I := 0 to 65535 do
    FTable[I] := 0;
  { notdefrange entries first (the first of them wins): a cidrange or
    cidchar entry wins over them }
  for I := FNdCount - 1 downto 0 do
  begin
    Lo := FNdLo[I];
    Hi := FNdHi[I];
    if Hi > 65535 then
      Hi := 65535;
    C := Lo;
    while C <= Hi do
    begin
      FTable[Integer(C)] := Integer(FNdCid[I]);
      Inc(C);
    end;
  end;
  for I := 0 to FCidCount - 1 do
  begin
    Lo := FCidLo[I];
    Hi := FCidHi[I];
    if Hi > 65535 then
      Hi := 65535;
    C := Lo;
    while C <= Hi do
    begin
      FTable[Integer(C)] := Integer(FCidStart[I] + (C - FCidLo[I]));
      Inc(C);
    end;
  end;
end;

function TLandrixEInvoicePdfCMapProgram.CidOf(ACode: Int64): Int64;
var
  I: Integer;
begin
  if FTableBuilt and (ACode >= 0) and (ACode <= 65535) then
  begin
    Inc(FWork);
    Result := FTable[Integer(ACode)];
    Exit;
  end;
  for I := FCidCount - 1 downto 0 do
  begin
    Inc(FWork);
    if (ACode >= FCidLo[I]) and (ACode <= FCidHi[I]) then
    begin
      Result := FCidStart[I] + (ACode - FCidLo[I]);
      Exit;
    end;
  end;
  for I := 0 to FNdCount - 1 do
  begin
    Inc(FWork);
    if (ACode >= FNdLo[I]) and (ACode <= FNdHi[I]) then
    begin
      Result := FNdCid[I];
      Exit;
    end;
  end;
  Result := 0;
end;

end.
