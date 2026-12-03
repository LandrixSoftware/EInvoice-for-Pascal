{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ The glyphs of a font as veraPDF judges them for the PDF/A glyph rules
  (ISO 19005-2/-3, 6.2.11.4.1-2, 6.2.11.5-1, 6.2.11.8-1): whether a code has
  a glyph in the font program, its width in the program and in the font
  dictionary. For now a Type 0 font whose CMap is Identity-H or Identity-V
  over a CIDFontType2 font with a TrueType program: the CID is the code, the
  glyph its /CIDToGIDMap entry (the identity without one), present for a CID
  other than 0 below the number of glyphs; the program width is the
  horizontal advance scaled to 1000 units per em; the dictionary width comes
  from /W, else /DW (1000 without). And a simple TrueType font: see
  TLandrixEInvoicePdfSimpleGlyphs.

  DE: Die Glyphen einer Schrift, wie veraPDF sie fuer die PDF/A-Glyphregeln
  (ISO 19005-2/-3, 6.2.11.4.1-2, 6.2.11.5-1, 6.2.11.8-1) beurteilt: ob ein
  Code eine Glyphe im Fontprogramm hat, ihre Breite im Programm und im
  Schrift-Dictionary. Vorerst eine Type-0-Schrift mit der CMap Identity-H
  oder Identity-V ueber einer CIDFontType2-Schrift mit TrueType-Programm:
  die CID ist der Code, die Glyphe ihr /CIDToGIDMap-Eintrag (ohne einen die
  Identitaet), vorhanden fuer eine CID ausser 0 unter der Zahl der Glyphen;
  die Programmbreite ist der horizontale Vorschub, auf 1000 Einheiten je em
  skaliert; die Dictionary-Breite kommt aus /W, sonst /DW (ohne 1000). Und
  eine einfache TrueType-Schrift: siehe TLandrixEInvoicePdfSimpleGlyphs. }

{ API: internal. May change in any release; use the facade LandrixEInvoice
  or the stable units instead.
  DE: API: intern. Kann sich in jeder Version aendern; stattdessen die
  Fassade LandrixEInvoice oder die stabilen Units verwenden. }

unit LandrixEInvoicePdfFontGlyphs;

{$I LandrixEInvoice.inc}

interface

uses
  LandrixEInvoicePdfTrueType, LandrixEInvoicePdfGlyphList, LandrixEInvoicePdfCff;

type
  { The glyphs of an Identity CMap over a CIDFontType2 TrueType program or a
    CFF program (CreateCff). The widths of /W are entered with AddRange (the first range for a CID
    wins) and AddSingle (a later single width replaces an earlier one, and
    single widths win over ranges); too much work makes Unsure True.
    DE: Die Glyphen einer Identity-CMap ueber einem CIDFontType2-
    TrueType-Programm oder einem CFF-Programm (CreateCff). Die Breiten aus /W werden mit AddRange (der erste
    Bereich fuer eine CID gilt) und AddSingle (eine spaetere Einzelbreite
    ersetzt eine fruehere, Einzelbreiten gehen Bereichen vor) eingetragen;
    zu viel Arbeit setzt Unsure. }
  TLandrixEInvoicePdfCidGlyphs = class(TObject)
  private
    FProgram: TLandrixEInvoicePdfTrueTypeProgram;
    FCff: TLandrixEInvoicePdfCffProgram;
    FIdentity: Boolean;
    FGids: array of Integer;
    FDefault: Double;
    FSingle: array of Double;
    FSingleSet: array of Boolean;
    FRange: array of Double;
    FRangeSet: array of Boolean;
    FWork: Int64;
    FUnsure: Boolean;
    function GidOf(ACid: Integer): Integer;
    procedure Grow(ACid: Integer);
  public
    { AProgram is not owned; AGids the /CIDToGIDMap stream values (ignored
      with AIdentity); ADefault the width without a /W entry.
      DE: AProgram gehoert nicht dazu; AGids die Werte des
      /CIDToGIDMap-Streams (bei AIdentity ignoriert); ADefault die Breite
      ohne /W-Eintrag. }
    constructor Create(AProgram: TLandrixEInvoicePdfTrueTypeProgram; AIdentity: Boolean;
      const AGids: array of Integer; ADefault: Double);
    { Over the CFF program AProgram (not owned): a CID-keyed program has a
      glyph for a CID of its charset other than 0, with the width of that
      glyph; another program has the glyphs 1 to its last charstring as
      CIDs, CID 0 where its own encoding gives code 0 a name of the
      charset, each with the width of the glyph of the same ID. Where the
      program has no width, ADefault.
      DE: Ueber dem CFF-Programm AProgram (gehoert nicht dazu): ein
      CID-basiertes Programm hat eine Glyphe fuer eine CID seines Charsets
      ausser 0, mit der Breite dieser Glyphe; ein anderes Programm hat die
      Glyphen 1 bis zum letzten Charstring als CIDs, CID 0, wo seine eigene
      Kodierung Code 0 einen Namen des Charsets gibt, jeweils mit der
      Breite der Glyphe derselben ID. Wo das Programm keine Breite hat,
      ADefault. }
    constructor CreateCff(AProgram: TLandrixEInvoicePdfCffProgram; ADefault: Double);
    procedure AddRange(AFrom, ATo: Int64; AWidth: Double);
    procedure AddSingle(ACid: Int64; AWidth: Double);
    { Whether the code has a glyph in the program (CID 0 has none).
      DE: Ob der Code eine Glyphe im Programm hat (CID 0 hat keine). }
    function Present(ACode: Integer): Boolean;
    { The width of the code in the program and in the dictionary.
      DE: Die Breite des Codes im Programm und im Dictionary. }
    function ProgramWidth(ACode: Integer): Double;
    { ProgramWidth; AUnsure: not decided (a CFF width).
      DE: ProgramWidth; AUnsure: nicht entschieden (eine CFF-Breite). }
    function ProgramWidthOf(ACode: Integer; out AUnsure: Boolean): Double;
    function DictWidth(ACode: Integer): Double;
    property Unsure: Boolean read FUnsure;
    { The entries of the width tables (their memory) and the work done.
      DE: Die Eintraege der Breitentabellen (ihr Speicher) und die
      geleistete Arbeit. }
    function TableSize: Integer;
    property Work: Int64 read FWork;
  end;

  { The glyph name of each code of a simple font.
    DE: Der Glyphname jedes Codes einer einfachen Schrift. }
  TLandrixEInvoicePdfGlyphNames = array[0..255] of AnsiString;

  { The glyphs of a simple TrueType font in its (parsed) program, as
    veraPDF finds them.
    With AByName (a non-symbolic font with /Encoding; ANames are the glyph
    names veraPDF takes for its codes from the program): the name of the code is
    looked up in the (3,1) cmap subtable by the Unicode value of the Adobe
    Glyph List (veraPDF also maps .notdef to 0), then in the (1,0) subtable
    by its Mac OS Roman code, then in the post table; the glyph is present
    for a name other than .notdef with a glyph ID above 0 below the number of
    glyphs. The width is the width of that glyph (glyph 0 where no subtable
    or post entry gives one; 0 without a cmap table; a cmap table without
    subtables is not decided).
    Otherwise (symbolic, or no /Encoding): a (3,0) subtable maps the code
    plus the high byte of its first code (0, F0, F1 or F2; another high byte
    maps nothing), else the (1,0) subtable maps the code; the glyph is
    present if that subtable has the code with a glyph ID other than 0. The
    width is the width of that glyph; without a glyph from (3,0) and without
    (1,0), of the glyph the first subtable mapping the code gives.
    veraPDF keeps currency at Mac OS Roman code 219 (no Euro) and reads some
    standard names of the post table differently (observed with
    tools/pdfcheck/glyph-oracle.py, as is the lookup of .notdef as 0): a
    result that depends on it is not decided, as is a post lookup of a name
    with bytes outside printable ASCII.
    DE: Die Glyphen einer einfachen TrueType-Schrift in ihrem (geparsten)
    Programm, wie veraPDF sie findet.
    Mit AByName (eine nicht symbolische Schrift mit /Encoding; ANames sind
    die Glyphnamen, die veraPDF fuer ihre Codes aus dem Programm nimmt): der
    Name des Codes wird
    in der cmap-Subtabelle (3,1) ueber den Unicode-Wert der Adobe Glyph List
    gesucht (veraPDF bildet auch .notdef auf 0 ab), dann in der Subtabelle
    (1,0) ueber seinen Mac-OS-Roman-Code, dann in der post-Tabelle; die
    Glyphe ist vorhanden fuer einen Namen ausser .notdef mit einer Glyph-ID
    ueber 0 unter der Zahl der Glyphen. Die Breite ist die Breite dieser
    Glyphe (Glyphe 0, wo keine Subtabelle und kein post-Eintrag eine
    liefert; 0 ohne cmap-Tabelle; eine cmap-Tabelle ohne Subtabellen ist
    nicht entschieden).
    Sonst (symbolisch oder ohne /Encoding): eine Subtabelle (3,0) bildet den
    Code plus das hohe Byte ihres ersten Codes ab (0, F0, F1 oder F2; ein
    anderes hohes Byte bildet nichts ab), sonst die Subtabelle (1,0) den
    Code; die Glyphe ist vorhanden, wenn diese Subtabelle den Code mit einer
    Glyph-ID ausser 0 hat. Die Breite ist die Breite dieser Glyphe; ohne
    Glyphe aus (3,0) und ohne (1,0) die der Glyphe, die die erste
    Subtabelle mit dem Code liefert (eine cmap-Tabelle ohne Subtabellen ist
    nicht entschieden).
    veraPDF behaelt currency auf Mac-OS-Roman-Code 219 (kein Euro) und liest
    einige Standardnamen der post-Tabelle anders (beobachtet mit
    tools/pdfcheck/glyph-oracle.py, ebenso die Suche von .notdef als 0): ein
    Ergebnis, das davon abhaengt, ist nicht entschieden, ebenso eine
    post-Suche nach einem Namen mit Bytes ausserhalb von druckbarem ASCII. }
  TLandrixEInvoicePdfSimpleGlyphs = class(TObject)
  private
    FProgram: TLandrixEInvoicePdfTrueTypeProgram;
    FByName: Boolean;
    FNames: TLandrixEInvoicePdfGlyphNames;
    function GidOfName(const AName: AnsiString; AObserved: Boolean; var AUnsure: Boolean): Integer;
    function FirstGid(ACode: Integer): Integer;
    function Gid30(ACode: Integer; out AHas: Boolean): Integer;
    function PresentAs(ACode: Integer; AObserved: Boolean; var AUnsure: Boolean): Boolean;
    function WidthAs(ACode: Integer; AObserved: Boolean; var AUnsure: Boolean): Double;
  public
    { AProgram is not owned; AByName: look glyphs up by the names ANames.
      DE: AProgram gehoert nicht dazu; AByName: Glyphen ueber die Namen
      ANames suchen. }
    constructor Create(AProgram: TLandrixEInvoicePdfTrueTypeProgram; AByName: Boolean;
      const ANames: TLandrixEInvoicePdfGlyphNames);
    { Whether the code (0 to 255) has a glyph; AUnsure: not decided.
      DE: Ob der Code (0 bis 255) eine Glyphe hat; AUnsure: nicht
      entschieden. }
    function Present(ACode: Integer; out AUnsure: Boolean): Boolean;
    { The width of the code (0 to 255) in the program; AUnsure: not decided.
      DE: Die Breite des Codes (0 bis 255) im Programm; AUnsure: nicht
      entschieden. }
    function ProgramWidth(ACode: Integer; out AUnsure: Boolean): Double;
  end;

{ The width of glyph AGid of AProgram: its horizontal advance scaled to 1000
  units per em (the last advance for a glyph beyond the metrics but below the
  number of glyphs, else the first; 0 without metrics; MaxInt for 0 units
  per em).
  DE: Die Breite der Glyphe AGid von AProgram: ihr horizontaler Vorschub,
  auf 1000 Einheiten je em skaliert (fuer eine Glyphe hinter den Metriken,
  aber unter der Zahl der Glyphen der letzte Vorschub, sonst der erste; 0
  ohne Metriken; MaxInt bei 0 Einheiten je em). }
function LandrixEInvoicePdfGlyphWidth(AProgram: TLandrixEInvoicePdfTrueTypeProgram; AGid: Integer): Double;

const
  { Codes of an Identity CMap: two bytes each, so 0 to 65535.
    DE: Codes einer Identity-CMap: je zwei Bytes, also 0 bis 65535. }
  LandrixEInvoicePdfCidCodes = 65536;
  { The /W entries this unit enters at most before it is unsure.
    DE: So viele /W-Eintraege traegt diese Unit hoechstens ein, bevor sie
    unsicher ist. }
  LandrixEInvoicePdfCidMaxWork = 4000000;

implementation

constructor TLandrixEInvoicePdfCidGlyphs.Create(AProgram: TLandrixEInvoicePdfTrueTypeProgram; AIdentity: Boolean;
  const AGids: array of Integer; ADefault: Double);
var
  I: Integer;
begin
  inherited Create;
  FProgram := AProgram;
  FIdentity := AIdentity;
  FDefault := ADefault;
  FGids := nil;
  if not AIdentity then
  begin
    SetLength(FGids, Length(AGids));
    for I := 0 to Integer(High(AGids)) do
      FGids[I] := AGids[I];
  end;
  FSingle := nil;
  FSingleSet := nil;
  FRange := nil;
  FRangeSet := nil;
end;

constructor TLandrixEInvoicePdfCidGlyphs.CreateCff(AProgram: TLandrixEInvoicePdfCffProgram; ADefault: Double);
begin
  inherited Create;
  FCff := AProgram;
  FIdentity := True;
  FDefault := ADefault;
end;

{ The width tables reach up to ACid (they grow with the highest CID of /W,
  at least doubling). }
procedure TLandrixEInvoicePdfCidGlyphs.Grow(ACid: Integer);
var
  I, Old, N: Integer;
begin
  Old := Integer(Length(FSingle));
  if ACid < Old then
    Exit;
  N := 2 * Old;
  if N < 256 then
    N := 256;
  if N < ACid + 1 then
    N := ACid + 1;
  if N > LandrixEInvoicePdfCidCodes then
    N := LandrixEInvoicePdfCidCodes;
  SetLength(FSingle, N);
  SetLength(FSingleSet, N);
  SetLength(FRange, N);
  SetLength(FRangeSet, N);
  for I := Old to N - 1 do
  begin
    FSingleSet[I] := False;
    FRangeSet[I] := False;
  end;
end;

procedure TLandrixEInvoicePdfCidGlyphs.AddRange(AFrom, ATo: Int64; AWidth: Double);
var
  I: Integer;
begin
  if AFrom < 0 then
    AFrom := 0;
  if ATo > LandrixEInvoicePdfCidCodes - 1 then
    ATo := LandrixEInvoicePdfCidCodes - 1;
  if ATo < AFrom then
    Exit;
  FWork := FWork + (ATo - AFrom + 1);
  if FWork > LandrixEInvoicePdfCidMaxWork then
  begin
    FUnsure := True;
    Exit;
  end;
  Grow(Integer(ATo));
  for I := Integer(AFrom) to Integer(ATo) do
    if not FRangeSet[I] then
    begin
      FRange[I] := AWidth;
      FRangeSet[I] := True;
    end;
end;

procedure TLandrixEInvoicePdfCidGlyphs.AddSingle(ACid: Int64; AWidth: Double);
begin
  Inc(FWork);
  if FWork > LandrixEInvoicePdfCidMaxWork then
  begin
    FUnsure := True;
    Exit;
  end;
  if (ACid < 0) or (ACid >= LandrixEInvoicePdfCidCodes) then
    Exit;
  Grow(Integer(ACid));
  FSingle[Integer(ACid)] := AWidth;
  FSingleSet[Integer(ACid)] := True;
end;

function TLandrixEInvoicePdfCidGlyphs.GidOf(ACid: Integer): Integer;
begin
  if FIdentity then
    Result := ACid
  else if ACid < Integer(Length(FGids)) then
    Result := FGids[ACid]
  else
    Result := 0;
end;

function TLandrixEInvoicePdfCidGlyphs.Present(ACode: Integer): Boolean;
begin
  Result := False;
  if FCff <> nil then
  begin
    if FCff.IsCid then
      Result := FCff.CidGid(ACode) > 0
    else if ACode <> 0 then
      Result := ACode < FCff.GlyphCount
    else
      Result := FCff.GidOfName(FCff.BuiltinName(0)) >= 0;
    Exit;
  end;
  if (ACode = 0) or (not FIdentity and (ACode >= Integer(Length(FGids)))) then
    Exit;
  Result := GidOf(ACode) < FProgram.NumGlyphs;
end;

function LandrixEInvoicePdfGlyphWidth(AProgram: TLandrixEInvoicePdfTrueTypeProgram; AGid: Integer): Double;
var
  Gid, N: Integer;
  Scale: Single;
  W: Single;
begin
  Gid := AGid;
  N := AProgram.AdvanceCount;
  if N = 0 then
  begin
    Result := 0;
    Exit;
  end;
  if (Gid < 0) or (Gid >= N) then
    if (Gid >= 0) and (Gid < AProgram.NumGlyphs) then
      Gid := N - 1
    else
      Gid := 0;
  if AProgram.UnitsPerEm = 0 then
  begin
    { an infinite scale: no width that compares }
    Result := MaxInt;
    Exit;
  end;
  Scale := 1000 / AProgram.UnitsPerEm;
  W := AProgram.Advance(Gid) * Scale;
  Result := W;
end;

function TLandrixEInvoicePdfCidGlyphs.ProgramWidth(ACode: Integer): Double;
var
  U: Boolean;
begin
  if FCff <> nil then
    Result := ProgramWidthOf(ACode, U)
  else
    Result := LandrixEInvoicePdfGlyphWidth(FProgram, GidOf(ACode));
end;

function TLandrixEInvoicePdfCidGlyphs.ProgramWidthOf(ACode: Integer; out AUnsure: Boolean): Double;
var
  Gid: Integer;
  K: TLandrixEInvoicePdfCffWidthKind;
  W: Single;
begin
  AUnsure := False;
  if FCff = nil then
  begin
    Result := ProgramWidth(ACode);
    Exit;
  end;
  if FCff.IsCid and not FCff.CidsAsGlyphs then
    Gid := FCff.CidGid(ACode)
  else
    Gid := ACode;
  W := -1;
  if Gid >= 0 then
  begin
    W := FCff.Width(Gid, K);
    if K <> pcw_Value then
    begin
      AUnsure := True;
      Result := 0;
      Exit;
    end;
  end;
  if W = -1 then
    Result := FDefault
  else
    Result := W;
end;

function TLandrixEInvoicePdfCidGlyphs.TableSize: Integer;
begin
  Result := Integer(Length(FSingle)) + Integer(Length(FGids));
end;

function TLandrixEInvoicePdfCidGlyphs.DictWidth(ACode: Integer): Double;
begin
  if (ACode < Integer(Length(FSingle))) and FSingleSet[ACode] then
    Result := FSingle[ACode]
  else if (ACode < Integer(Length(FRange))) and FRangeSet[ACode] then
    Result := FRange[ACode]
  else
    Result := FDefault;
end;

constructor TLandrixEInvoicePdfSimpleGlyphs.Create(AProgram: TLandrixEInvoicePdfTrueTypeProgram; AByName: Boolean;
  const ANames: TLandrixEInvoicePdfGlyphNames);
var
  I: Integer;
begin
  inherited Create;
  FProgram := AProgram;
  FByName := AByName;
  for I := 0 to 255 do
    FNames[I] := ANames[I];
end;

{ Printable ASCII only (veraPDF's reading of other bytes is not decided). }
function IsAsciiName(const AName: AnsiString): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to Length(AName) do
    if (Ord(AName[I]) < $21) or (Ord(AName[I]) > $7E) then
      Exit;
  Result := True;
end;

function TLandrixEInvoicePdfSimpleGlyphs.GidOfName(const AName: AnsiString; AObserved: Boolean;
  var AUnsure: Boolean): Integer;
var
  Idx, Code: Integer;
  Has, Found: Boolean;
begin
  Result := 0;
  Idx := FProgram.CmapIndex(3, 1);
  if Idx >= 0 then
  begin
    if AName = '.notdef' then
      Code := 0
    else if not LandrixEInvoicePdfAglCode(AName, Code) then
      Code := -1;
    if Code >= 0 then
      Result := FProgram.GlyphOf(Idx, Code, Has);
  end;
  if Result = 0 then
  begin
    Idx := FProgram.CmapIndex(1, 0);
    if Idx >= 0 then
    begin
      { veraPDF keeps currency at 219 and has no Euro there }
      Code := -1;
      if AObserved and (AName = 'Euro') then
        Found := False
      else if AObserved and (AName = 'currency') then
      begin
        Found := True;
        Code := 219;
      end
      else
        Found := LandrixEInvoicePdfMacOsRomanCode(AName, Code);
      if Found then
      begin
        { this glyph ID counts, also 0 (then the post table) }
        Result := FProgram.GlyphOf(Idx, Code, Has);
      end;
    end;
  end;
  if Result = 0 then
  begin
    if not IsAsciiName(AName) then
      AUnsure := True;
    Result := FProgram.PostGid(AName, AObserved, Found);
  end;
end;

function TLandrixEInvoicePdfSimpleGlyphs.FirstGid(ACode: Integer): Integer;
var
  I: Integer;
  Has: Boolean;
begin
  for I := 0 to FProgram.CmapCount - 1 do
  begin
    Result := FProgram.GlyphOf(I, ACode, Has);
    if Has then
      Exit;
  end;
  Result := 0;
end;

function TLandrixEInvoicePdfSimpleGlyphs.Gid30(ACode: Integer; out AHas: Boolean): Integer;
var
  Idx, HighByte: Integer;
begin
  Result := 0;
  AHas := False;
  Idx := FProgram.CmapIndex(3, 0);
  if Idx < 0 then
    Exit;
  HighByte := FProgram.SampleCode(Idx) and $FF00;
  if (HighByte = 0) or (HighByte = $F000) or (HighByte = $F100) or (HighByte = $F200) then
    Result := FProgram.GlyphOf(Idx, HighByte + ACode, AHas);
end;

function TLandrixEInvoicePdfSimpleGlyphs.PresentAs(ACode: Integer; AObserved: Boolean;
  var AUnsure: Boolean): Boolean;
var
  Gid, Idx: Integer;
  Has: Boolean;
begin
  if FByName then
  begin
    Result := False;
    if FNames[ACode] = '.notdef' then
      Exit;
    Gid := GidOfName(FNames[ACode], AObserved, AUnsure);
    Result := (Gid > 0) and (Gid < FProgram.NumGlyphs);
    Exit;
  end;
  if FProgram.CmapIndex(3, 0) >= 0 then
  begin
    Gid := Gid30(ACode, Has);
    Result := Has and (Gid <> 0);
    Exit;
  end;
  Idx := FProgram.CmapIndex(1, 0);
  Gid := FProgram.GlyphOf(Idx, ACode, Has);
  Result := (Idx >= 0) and Has and (Gid <> 0);
end;

function TLandrixEInvoicePdfSimpleGlyphs.WidthAs(ACode: Integer; AObserved: Boolean;
  var AUnsure: Boolean): Double;
var
  Gid, Idx: Integer;
  Has, Found: Boolean;
begin
  if FByName then
  begin
    Gid := GidOfName(FNames[ACode], AObserved, AUnsure);
    FProgram.PostGid(FNames[ACode], AObserved, Found);
    if (FProgram.CmapCount <> 0) or Found then
      Result := LandrixEInvoicePdfGlyphWidth(FProgram, Gid)
    else if not FProgram.HasCmap then
      Result := 0
    else
    begin
      { a cmap table without subtables: not decided }
      AUnsure := True;
      Result := LandrixEInvoicePdfGlyphWidth(FProgram, FirstGid(ACode));
    end;
    Exit;
  end;
  Gid := Gid30(ACode, Has);
  if Gid <> 0 then
  begin
    Result := LandrixEInvoicePdfGlyphWidth(FProgram, Gid);
    Exit;
  end;
  Idx := FProgram.CmapIndex(1, 0);
  if Idx >= 0 then
    Result := LandrixEInvoicePdfGlyphWidth(FProgram, FProgram.GlyphOf(Idx, ACode, Has))
  else if not FProgram.HasCmap then
    Result := 0
  else
  begin
    { a cmap table without subtables: not decided }
    if FProgram.CmapCount = 0 then
      AUnsure := True;
    Result := LandrixEInvoicePdfGlyphWidth(FProgram, FirstGid(ACode));
  end;
end;

function TLandrixEInvoicePdfSimpleGlyphs.Present(ACode: Integer; out AUnsure: Boolean): Boolean;
begin
  AUnsure := False;
  Result := PresentAs(ACode, False, AUnsure);
  if PresentAs(ACode, True, AUnsure) <> Result then
    AUnsure := True;
end;

function TLandrixEInvoicePdfSimpleGlyphs.ProgramWidth(ACode: Integer; out AUnsure: Boolean): Double;
begin
  AUnsure := False;
  Result := WidthAs(ACode, False, AUnsure);
  if WidthAs(ACode, True, AUnsure) <> Result then
    AUnsure := True;
end;

end.
