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
  /Encoding) for the PDF/A font rules (ISO 19005-2/-3, 6.2.11.3.3), as
  veraPDF reads them: the /WMode entry of the program. veraPDF takes the
  three tokens /WMode, a number and def anywhere in the program outside
  procedures and arrays (inside a dictionary, before begincmap, after
  endcmap, after stray closing brackets or bytes it does not read), the
  last of them wins, and a program without one has /WMode 0. Not decided:
  a /WMode name outside procedures and arrays not followed by an integer
  (or a real without fraction) and def, a value beyond 32 bits, a name
  with #, a string or hexadecimal string that is not closed, a
  hexadecimal string with other bytes than digits and white space,
  brackets of two kinds closing each other and a program with the usecmap
  operator.
  DE: Der Leser fuer eingebettete CMap-Programme (der Stream des /Encoding
  einer Type-0-Schrift) fuer die PDF/A-Schriftregeln (ISO 19005-2/-3,
  6.2.11.3.3), wie veraPDF sie liest: der /WMode-Eintrag des Programms.
  veraPDF nimmt die drei Token /WMode, eine Zahl und def irgendwo im
  Programm ausserhalb von Prozeduren und Arrays (in einem Dictionary, vor
  begincmap, nach endcmap, nach verirrten schliessenden Klammern oder
  Bytes, die es nicht liest), der letzte gewinnt, und ein Programm ohne
  ihn hat /WMode 0. Nicht entschieden: ein Name /WMode ausserhalb von
  Prozeduren und Arrays, dem keine ganze Zahl (oder reelle Zahl ohne
  Nachkommastellen) und def folgt, ein Wert jenseits von 32 Bit, ein Name
  mit #, ein String oder hexadezimaler String, der nicht geschlossen wird,
  ein hexadezimaler String mit anderen Bytes als Ziffern und Leerraum,
  Klammern zweier Arten, die einander schliessen, und ein Programm mit dem
  Operator usecmap. }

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
  { An embedded CMap program read from its decoded stream data.
    DE: Ein eingebettetes CMap-Programm, gelesen aus seinen dekodierten
    Stream-Daten. }
  TLandrixEInvoicePdfCMapProgram = class(TObject)
  private
    FWMode: Int64;
    FWModeKnown: Boolean;
    FUseCMap: Boolean;
    procedure Parse(const AData: TLandrixEInvoicePdfBytes);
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
  end;

implementation

type
  { a token: ctk_Name (/name), ctk_Int, ctk_Real, ctk_Word (any other
    regular token), ctk_Other (strings, dictionary brackets, stray closing
    brackets) }
  TCMapTokenKind = (ctk_None, ctk_Name, ctk_Int, ctk_Real, ctk_Word, ctk_Other);

function IsSpace(B: Byte): Boolean;
begin
  Result := B in [0, 9, 10, 12, 13, 32];
end;

function IsDelim(B: Byte): Boolean;
begin
  Result := B in [Ord('('), Ord(')'), Ord('<'), Ord('>'), Ord('['), Ord(']'), Ord('{'), Ord('}'), Ord('/'),
    Ord('%')];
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
  Parse(AData);
end;

procedure TLandrixEInvoicePdfCMapProgram.Parse(const AData: TLandrixEInvoicePdfBytes);
var
  Pos, Len, Start, Depth, Paren, State: Integer;
  B: Byte;
  Kind: TCMapTokenKind;
  Text, Openers: AnsiString;
  IntVal, Pending: Int64;
  RealVal: Double;
begin
  Len := Integer(Length(AData));
  Pos := 0;
  Depth := 0;
  Openers := '';
  { 0: nothing pending, 1: after /WMode, 2: after /WMode and its value }
  State := 0;
  Pending := 0;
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
        while (Pos < Len) and (AData[Pos] <> Ord('>')) do
        begin
          { a byte other than a hexadecimal digit or white space: not
            decided }
          if not (IsSpace(AData[Pos]) or (AData[Pos] in [Ord('0')..Ord('9'), Ord('A')..Ord('F'),
            Ord('a')..Ord('f')])) then
            FWModeKnown := False;
          Inc(Pos);
        end;
        if Pos >= Len then
        begin
          FWModeKnown := False;
          Exit;
        end;
        Inc(Pos);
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
          FWModeKnown := False;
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
end;

end.
