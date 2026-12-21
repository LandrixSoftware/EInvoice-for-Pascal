{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ Tests for the raw syntax facts of LandrixEInvoicePdfSyntax (the input of
  the PDF/A file structure checks): small PDFs written byte by byte here,
  one that follows the PDF/A syntax rules and ones that break them, a broken
  xref chain, a /Prev cycle, a file with an object stream and an xref
  stream, stream ends by /Length, an xref offset on white space, trailer
  tokens, a hybrid file, syntax the parser recovers from and misuse of
  Inspect. PdfA.* checks the rules of LandrixEInvoicePdfARules: a
  clean file, one with a violation of every implemented rule, and
  PdfA.VeraPdf compares the rules with the veraPDF results in
  tests/data/verapdf-expected.txt over the local corpora (tests/data/local/pdf
  and tests/data/local/verapdf; skipped without them): no rule may fail that
  veraPDF passes, and no rule may pass (a full rule on complete facts) that
  veraPDF fails. PdfA.Limits: a cycle of form fields ends at the node budget
  and leaves its rule incomplete. PdfA.Interactive: annotations, forms and
  actions (6.3 to 6.5) with the details of veraPDF's reading. PdfA.Files:
  embedded files, optional content, alternate presentations and requirements
  (6.8 to 6.11). PdfA.Metadata: the XMP packets (6.6.2.1, 6.6.4); PdfA.XmpReader:
  the XMP reader's valid, rejected and undecided forms; PdfA.Extension: the
  extension schemas (6.6.2.3.2, 6.6.2.3.3); PdfA.Properties: the XMP
  properties and their value types (6.6.2.3.1); PdfA.Content: the content
  streams (operands, q nesting, inline images, file specifications). Accepted
  differences are listed in
  tests/data/pdfa-exceptions.txt (path, rule, reason). }

unit LandrixEInvoiceTestPdfSyntax;

{$I LandrixEInvoice.inc}

interface

procedure Register;

implementation

uses
  SysUtils,
  Classes,
  LandrixEInvoiceTypes,
  LandrixEInvoicePdfObjects,
  LandrixEInvoicePdfSyntax,
  LandrixEInvoicePdfARules,
  LandrixEInvoicePdfXmp,
  LandrixEInvoiceTestFramework;

const
  LF = #10;
  CR = #13;
  { a font resource for content that shows text (veraPDF throws on text without a font) }
  F0Res = '/Font << /F0 << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> >>';

function IntToAnsi(V: Integer): AnsiString;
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

function Pad(V, AWidth: Integer): AnsiString;
begin
  Result := IntToAnsi(V);
  while Length(Result) < AWidth do
    Result := '0' + Result;
end;

{ Position (0-based) of ASub in AText from AFrom (1-based), -1 if absent. }
function RawPos(const ASub, AText: AnsiString; AFrom: Integer): Integer;
var
  I, J: Integer;
  Ok: Boolean;
begin
  Result := -1;
  for I := AFrom to Length(AText) - Length(ASub) + 1 do
  begin
    Ok := True;
    for J := 1 to Length(ASub) do
      if AText[I + J - 1] <> ASub[J] then
      begin
        Ok := False;
        Break;
      end;
    if Ok then
    begin
      Result := I - 1;
      Exit;
    end;
  end;
end;

{ A PDF with a classic xref table: AHeader, the objects as written (each
  starts with its object number), "xref" + AXrefTail, one subsection over
  objects 0 to the highest number (missing numbers free), the trailer with
  ATrailerExtra ("@XREF@" stands for the offset of the table), startxref and
  %%EOF + ATail. }
function BuildPdf(const AHeader: AnsiString; const AObjects: array of AnsiString; const AXrefTail,
  ATrailerExtra, ATail: AnsiString): AnsiString;
var
  Offsets: array of Integer;
  I, Num, MaxNum, XrefPos: Integer;
  S, Trailer: AnsiString;
begin
  Result := AHeader;
  MaxNum := 0;
  Offsets := nil;
  for I := 0 to Integer(Length(AObjects)) - 1 do
  begin
    S := AObjects[I];
    Num := 0;
    while (Length(S) > 0) and (S[1] >= '0') and (S[1] <= '9') do
    begin
      Num := Num * 10 + Ord(S[1]) - Ord('0');
      Delete(S, 1, 1);
    end;
    if Num >= Length(Offsets) then
      SetLength(Offsets, Num + 1);
    Offsets[Num] := Length(Result);
    if Num > MaxNum then
      MaxNum := Num;
    Result := Result + AObjects[I];
  end;
  XrefPos := Length(Result);
  Result := Result + 'xref' + AXrefTail + '0 ' + IntToAnsi(MaxNum + 1) + LF;
  for I := 0 to MaxNum do
    if (I < Length(Offsets)) and (Offsets[I] > 0) then
      Result := Result + Pad(Offsets[I], 10) + ' 00000 n' + CR + LF
    else
      Result := Result + '0000000000 65535 f' + CR + LF;
  Trailer := ATrailerExtra;
  I := RawPos('@XREF@', Trailer, 1);
  if I >= 0 then
    Trailer := Copy(Trailer, 1, I) + IntToAnsi(XrefPos) + Copy(Trailer, I + 7, MaxInt);
  Result := Result + 'trailer' + LF + '<< /Size ' + IntToAnsi(MaxNum + 1) + ' /Root 1 0 R' + Trailer + ' >>' + LF +
    'startxref' + LF + IntToAnsi(XrefPos) + LF + '%%EOF' + ATail;
end;

const
  GoodHeader = '%PDF-1.7' + LF + '%' + #$E2#$E3#$CF#$D3 + LF;
  Catalog = '1 0 obj' + LF + '<< /Type /Catalog /Pages 2 0 R >>' + LF + 'endobj' + LF;
  { a page tree with one page (object 90): veraPDF does not validate a
    document whose page tree has no page }
  Pages = '2 0 obj' + LF + '<< /Type /Pages /Kids [90 0 R] /Count 1 >>' + LF + 'endobj' + LF;
  PageObj = '90 0 obj' + LF + '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] >>' + LF + 'endobj' + LF;
  FileId = ' /ID [<0102030405060708090A0B0C0D0E0F10><0102030405060708090A0B0C0D0E0F10>]';

{ Loads APdf with AFacts as receiver and inspects it; the caller frees the
  document (the facts point into it). }
function LoadWithFacts(const APdf: AnsiString; AFacts: TLandrixEInvoicePdfSyntaxFacts): TLandrixEInvoicePdfDocument;
var
  M: TMemoryStream;
  Err: string;
begin
  Result := TLandrixEInvoicePdfDocument.Create;
  M := TMemoryStream.Create;
  try
    try
      if Length(APdf) > 0 then
        M.WriteBuffer(APdf[1], Length(APdf));
      M.Position := 0;
      Result.Syntax := AFacts;
      Check(Result.Load(M, Err), 'Load: ' + Err);
      AFacts.Inspect(Result);
    except
      Result.Free;
      raise;
    end;
  finally
    M.Free;
  end;
end;

function FindStream(AFacts: TLandrixEInvoicePdfSyntaxFacts; ANum: Integer; out AStream: TLandrixEInvoicePdfStreamFact): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to AFacts.StreamCount - 1 do
    if AFacts.Streams[I].ObjNum = ANum then
    begin
      AStream := AFacts.Streams[I];
      Result := True;
      Exit;
    end;
end;

function FindEnvelope(AFacts: TLandrixEInvoicePdfSyntaxFacts; ANum: Integer; out AEnv: TLandrixEInvoicePdfEnvelope): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to AFacts.EnvelopeCount - 1 do
    if AFacts.Envelopes[I].Num = ANum then
    begin
      AEnv := AFacts.Envelopes[I];
      Result := True;
      Exit;
    end;
end;

{ The tokens of object ANum as text: kind and details, in order. }
function TokensOf(AFacts: TLandrixEInvoicePdfSyntaxFacts; ANum: Integer): string;
const
  Kinds: array[TLandrixEInvoicePdfTokenKind] of string = ('int', 'real', 'str', 'hex', 'name');
var
  I: Integer;
  T: TLandrixEInvoicePdfTokenFact;
begin
  Result := '';
  for I := 0 to AFacts.TokenCount - 1 do
  begin
    T := AFacts.Tokens[I];
    if T.ObjNum <> ANum then
      Continue;
    if Result <> '' then
      Result := Result + ' ';
    Result := Result + Kinds[T.Kind];
    case T.Kind of
      ptk_Integer, ptk_Real:
        Result := Result + ':' + FloatToStr(T.Value);
      ptk_String:
        Result := Result + ':' + IntToStr(T.Length);
      ptk_HexString:
        begin
          Result := Result + ':' + IntToStr(T.HexChars);
          if T.HexInvalid then
            Result := Result + '!';
        end;
      ptk_Name:
        begin
          Result := Result + ':' + IntToStr(T.RawLength) + '/' + IntToStr(T.Length);
          if T.BadEscape then
            Result := Result + '!';
        end;
    end;
  end;
end;

procedure TestFacts;
var
  Pdf: AnsiString;
  Facts: TLandrixEInvoicePdfSyntaxFacts;
  Doc: TLandrixEInvoicePdfDocument;
  Env: TLandrixEInvoicePdfEnvelope;
  St: TLandrixEInvoicePdfStreamFact;
  I: Integer;
begin
  Pdf := BuildPdf(GoodHeader, [Catalog, Pages, PageObj,
    '3 0 obj' + LF + '<< /Length 5 >>' + LF + 'stream' + LF + 'hello' + LF + 'endstream' + LF + 'endobj' + LF,
    '4 0 obj' + LF + '[ 1 -2 3.5 (abc) <4142> /N#41me ]' + LF + 'endobj' + LF], LF, FileId, LF);
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Check(Facts.Complete, 'complete: ' + Facts.Problems.Text);
      CheckEquals(0, Facts.HeaderOffset, 'header offset');
      CheckEqualsBytes('%PDF-1.7', Facts.HeaderLine, 'header line');
      CheckEquals(Ord(peo_LF), Ord(Facts.HeaderEol), 'header line end');
      CheckEqualsBytes(#$E2#$E3#$CF#$D3, Facts.CommentBytes, 'comment bytes');
      CheckEquals(1, Facts.PostEofSize, 'bytes after %%EOF');
      Check(Facts.PostEofSingleEol, 'one line end after %%EOF');
      CheckEquals(5, Facts.InUseCount, 'objects in use');
      CheckEquals(5, Facts.EnvelopeCount, 'envelopes, also of the unreferenced objects');
      for I := 1 to 4 do
      begin
        Check(FindEnvelope(Facts, I, Env), 'envelope ' + IntToStr(I));
        CheckEquals(Ord(peo_LF), Ord(Env.EolBefore), 'line end before object ' + IntToStr(I));
        CheckEquals(1, Env.SpacesNumGen, 'one space after the number ' + IntToStr(I));
        CheckEquals(1, Env.SpacesGenObj, 'one space after the generation ' + IntToStr(I));
        CheckEquals(Ord(peo_LF), Ord(Env.ObjEol), 'line end after obj ' + IntToStr(I));
        Check(Env.EndobjPos > 0, 'endobj ' + IntToStr(I));
        CheckEquals(Ord(peo_LF), Ord(Env.EndobjEolBefore), 'line end before endobj ' + IntToStr(I));
        CheckEquals(Ord(peo_LF), Ord(Env.EndobjEolAfter), 'line end after endobj ' + IntToStr(I));
      end;
      CheckEquals(1, Facts.SectionCount, 'xref sections');
      Check(not Facts.Sections[0].IsStream, 'a table');
      CheckEquals(Ord(peo_LF), Ord(Facts.Sections[0].KeywordEol), 'line end after xref');
      Check(Facts.Sections[0].HeaderAfterEol, 'subsection header after the line end');
      Check(Facts.Sections[0].Trailer <> nil, 'trailer');
      Check(Facts.Sections[0].Trailer.RawGet('ID') <> nil, 'trailer /ID');
      CheckEquals(1, Facts.StreamCount, 'streams');
      St := Facts.Streams[0];
      CheckEquals(3, St.ObjNum, 'stream object');
      CheckEquals(Ord(peo_LF), Ord(St.KeywordEol), 'line end after stream');
      CheckEquals(RawPos('hello', Pdf, 1), St.DataStart, 'data start');
      CheckEquals(RawPos('endstream', Pdf, 1), St.EndstreamPos, 'endstream');
      CheckEquals(Ord(peo_LF), Ord(St.EndstreamEol), 'line end before endstream');
      CheckEquals(5, St.EndstreamPos - 1 - St.DataStart, 'real length = /Length');
      CheckEqualsStr('int:1 int:-2 real:' + FloatToStr(3.5) + ' str:3 hex:4 name:6/4', TokensOf(Facts, 4),
        'tokens of object 4');
      CheckEqualsStr('name:4/4 name:7/7 name:5/5', TokensOf(Facts, 1), 'references are no integers');
    finally
      Doc.Free;
    end;
  finally
    Facts.Free;
  end;
end;

procedure TestViolations;
var
  Pdf: AnsiString;
  Facts: TLandrixEInvoicePdfSyntaxFacts;
  Doc: TLandrixEInvoicePdfDocument;
  Env: TLandrixEInvoicePdfEnvelope;
  St: TLandrixEInvoicePdfStreamFact;
begin
  Pdf := BuildPdf('%PDF-1.7' + CR + LF + '%abcd' + CR + LF, [Catalog,
    '2  0 obj <<' + LF + '/Type /Pages /Kids [] /Count 0 >> endobj ' + LF,
    '3 0 obj' + LF + '<< /Length 4 >>' + LF + 'stream' + CR + 'data endstream' + LF + 'endobj' + LF,
    '4 0 obj' + LF + '[ 2147483648 <41G> <414> /A#4 ]' + LF + 'endobj' + LF], ' ' + LF, FileId,
    LF + LF + 'garbage');
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Check(Facts.Complete, 'complete: ' + Facts.Problems.Text);
      CheckEquals(Ord(peo_CRLF), Ord(Facts.HeaderEol), 'header line end');
      CheckEqualsBytes('abcd', Facts.CommentBytes, 'comment bytes');
      CheckEquals(9, Facts.PostEofSize, 'bytes after %%EOF');
      Check(not Facts.PostEofSingleEol, 'more than one line end after %%EOF');
      Check(FindEnvelope(Facts, 2, Env), 'envelope 2');
      CheckEquals(2, Env.SpacesNumGen, 'two spaces after the number');
      CheckEquals(Ord(peo_None), Ord(Env.ObjEol), 'no line end after obj');
      CheckEquals(Ord(peo_None), Ord(Env.EndobjEolBefore), 'no line end before endobj');
      CheckEquals(Ord(peo_None), Ord(Env.EndobjEolAfter), 'a space after endobj');
      St := Facts.Streams[0];
      CheckEquals(Ord(peo_CR), Ord(St.KeywordEol), 'CR alone after stream');
      CheckEquals(Ord(peo_None), Ord(St.EndstreamEol), 'no line end before endstream');
      CheckEqualsStr('int:2147483648 hex:3! hex:3 name:3/3!', TokensOf(Facts, 4), 'tokens of object 4');
      CheckEquals(Ord(peo_None), Ord(Facts.Sections[0].KeywordEol), 'a space after xref');
      Check(not Facts.Sections[0].HeaderAfterEol, 'subsection header not right after a line end');
    finally
      Doc.Free;
    end;
  finally
    Facts.Free;
  end;
end;

procedure TestChain;
var
  Pdf: AnsiString;
  Facts: TLandrixEInvoicePdfSyntaxFacts;
  Doc: TLandrixEInvoicePdfDocument;
  P: Integer;
begin
  { startxref points behind the end of the file: the table is rebuilt }
  Pdf := BuildPdf(GoodHeader, [Catalog, Pages, PageObj], LF, FileId, LF);
  P := RawPos('startxref' + LF, Pdf, 1);
  Pdf := Copy(Pdf, 1, P + 10) + '99999999' + LF + '%%EOF' + LF;
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Check(not Facts.Complete, 'not complete');
      Check(Facts.Problems.Count >= 2, 'problems: ' + Facts.Problems.Text);
      Check(Pos('rebuilt', Facts.Problems.Text) > 0, 'rebuilt table: ' + Facts.Problems.Text);
      Check(Pos('outside the file', Facts.Problems.Text) > 0, 'offset outside: ' + Facts.Problems.Text);
    finally
      Doc.Free;
    end;
  finally
    Facts.Free;
  end;

  { /Prev points to the table itself }
  Pdf := BuildPdf(GoodHeader, [Catalog, Pages, PageObj], LF, FileId + ' /Prev @XREF@', LF);
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Check(not Facts.Complete, 'cycle: not complete');
      Check(Pos('cycle', Facts.Problems.Text) > 0, 'cycle: ' + Facts.Problems.Text);
      CheckEquals(1, Facts.SectionCount, 'cycle: one section');
    finally
      Doc.Free;
    end;
  finally
    Facts.Free;
  end;
end;

function Row(AType, AField2, AField3: Integer): AnsiString;
begin
  Result := AnsiChar(AType) + AnsiChar((AField2 shr 24) and $FF) + AnsiChar((AField2 shr 16) and $FF) +
    AnsiChar((AField2 shr 8) and $FF) + AnsiChar(AField2 and $FF) + AnsiChar((AField3 shr 8) and $FF) +
    AnsiChar(AField3 and $FF);
end;

{ Objects 1, 2, an object stream 5 (/N AN, /First AFirst, data AStmData)
  holding object 6 and, with AObj8, object 8, and the xref stream 7 (eight
  rows, nine with AObj8; /Size ASize). }
function BuildObjStmPdf(ASize, AN, AFirst: Integer; const AStmData: AnsiString; AObj8: Boolean): AnsiString;
var
  Pdf, Rows: AnsiString;
  Ofs1, Ofs2, Ofs5, Ofs7: Integer;
begin
  Pdf := GoodHeader;
  Ofs1 := Length(Pdf);
  Pdf := Pdf + Catalog;
  Ofs2 := Length(Pdf);
  Pdf := Pdf + Pages;
  Ofs5 := Length(Pdf);
  Pdf := Pdf + '5 0 obj' + LF + '<< /Type /ObjStm /N ' + IntToAnsi(AN) + ' /First ' + IntToAnsi(AFirst) + ' /Length ' +
    IntToAnsi(Length(AStmData)) + ' >>' + LF + 'stream' + LF + AStmData + LF + 'endstream' + LF + 'endobj' + LF;
  Ofs7 := Length(Pdf);
  Rows := Row(0, 0, 65535) + Row(1, Ofs1, 0) + Row(1, Ofs2, 0) + Row(0, 0, 0) + Row(0, 0, 0) + Row(1, Ofs5, 0) +
    Row(2, 5, 0) + Row(1, Ofs7, 0);
  if AObj8 then
    Rows := Rows + Row(2, 5, 1);
  Result := Pdf + '7 0 obj' + LF + '<< /Type /XRef /Size ' + IntToAnsi(ASize) + ' /W [1 4 2] /Root 1 0 R' + FileId +
    ' /Length ' + IntToAnsi(Length(Rows)) + ' >>' + LF + 'stream' + LF + Rows + LF + 'endstream' + LF + 'endobj' + LF +
    'startxref' + LF + IntToAnsi(Ofs7) + LF + '%%EOF' + LF;
end;

procedure TestObjectStream;
var
  Facts: TLandrixEInvoicePdfSyntaxFacts;
  Doc: TLandrixEInvoicePdfDocument;
  I: Integer;
  T: TLandrixEInvoicePdfTokenFact;
  Seen: Integer;
  Env: TLandrixEInvoicePdfEnvelope;
begin
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  try
    Doc := LoadWithFacts(BuildObjStmPdf(8, 1, 4, '6 0 [7 8.5]', False), Facts);
    try
      Check(Facts.Complete, 'complete: ' + Facts.Problems.Text);
      CheckEquals(5, Facts.InUseCount, 'objects in use');
      CheckEquals(1, Facts.SectionCount, 'xref sections');
      Check(Facts.Sections[0].IsStream, 'an xref stream');
      Seen := 0;
      for I := 0 to Facts.TokenCount - 1 do
      begin
        T := Facts.Tokens[I];
        if T.ObjNum <> 6 then
          Continue;
        Inc(Seen);
        Check(T.Source = pss_ObjectStream, 'object 6 comes from the object stream');
      end;
      CheckEquals(2, Seen, 'tokens of object 6');
      Check(not FindEnvelope(Facts, 6, Env), 'no envelope for an object of an object stream');
      Check(FindEnvelope(Facts, 5, Env), 'envelope of the object stream');
      Check(FindEnvelope(Facts, 7, Env), 'envelope of the xref stream');
      CheckEquals(2, Facts.StreamCount, 'object stream and xref stream, the latter once');
      CheckEquals(4, Facts.EnvelopeCount, 'envelopes 1, 2, 5 and 7, each once');
    finally
      Doc.Free;
    end;
  finally
    Facts.Free;
  end;

  { /Size 9 with eight rows: the stream ends before its last entry }
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  try
    Doc := LoadWithFacts(BuildObjStmPdf(9, 1, 4, '6 0 [7 8.5]', False), Facts);
    try
      Check(not Facts.Complete, 'short xref stream: not complete');
      Check(Pos('ends before its last entry', Facts.Problems.Text) > 0, 'short: ' + Facts.Problems.Text);
    finally
      Doc.Free;
    end;
  finally
    Facts.Free;
  end;

  { object 6 is read across the start of object 8 }
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  try
    Doc := LoadWithFacts(BuildObjStmPdf(9, 2, 8, '6 0 8 3 [1 2]', True), Facts);
    try
      Check(not Facts.Complete, 'overrun: not complete');
      Check(Pos('object 6 (object stream): object reaches into the next object', Facts.Problems.Text) > 0,
        'overrun: ' + Facts.Problems.Text);
    finally
      Doc.Free;
    end;
  finally
    Facts.Free;
  end;

  { offsets not ascending }
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  try
    Doc := LoadWithFacts(BuildObjStmPdf(9, 2, 8, '6 3 8 0 [1 2]', True), Facts);
    try
      Check(Pos('member offsets not ascending', Facts.Problems.Text) > 0, 'descending: ' + Facts.Problems.Text);
    finally
      Doc.Free;
    end;
  finally
    Facts.Free;
  end;

  { bytes left after the only object }
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  try
    Doc := LoadWithFacts(BuildObjStmPdf(8, 1, 4, '6 0 7 8', False), Facts);
    try
      Check(Pos('object 6 (object stream): bytes after the object', Facts.Problems.Text) > 0,
        'left over: ' + Facts.Problems.Text);
    finally
      Doc.Free;
    end;
  finally
    Facts.Free;
  end;
end;

procedure TestStreamEnds;
var
  Pdf: AnsiString;
  Facts: TLandrixEInvoicePdfSyntaxFacts;
  Doc: TLandrixEInvoicePdfDocument;
  Env: TLandrixEInvoicePdfEnvelope;
  St: TLandrixEInvoicePdfStreamFact;
begin
  { 3: endstream inside the data, direct /Length; 4: the same with an
    indirect /Length; 6: a wrong /Length; 7: an empty stream }
  Pdf := BuildPdf(GoodHeader, [Catalog, Pages, PageObj,
    '3 0 obj' + LF + '<< /Length 15 >>' + LF + 'stream' + LF + 'a endstream b c' + LF + 'endstream' + LF + 'endobj' + LF,
    '4 0 obj' + LF + '<< /Length 5 0 R >>' + LF + 'stream' + LF + '(endstream)' + LF + 'endstream' + LF + 'endobj' + LF,
    '5 0 obj' + LF + '11' + LF + 'endobj' + LF,
    '6 0 obj' + LF + '<< /Length 2 >>' + LF + 'stream' + LF + 'hello' + LF + 'endstream' + LF + 'endobj' + LF,
    '7 0 obj' + LF + '<< /Length 0 >>' + LF + 'stream' + LF + 'endstream' + LF + 'endobj' + LF], LF, FileId, LF);
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Check(Facts.Complete, 'complete: ' + Facts.Problems.Text);
      Check(FindStream(Facts, 3, St), 'stream 3');
      Check(St.LengthEnd, 'stream 3 ends by /Length');
      CheckEquals(RawPos('c' + LF + 'endstream', Pdf, 1) + 2, St.EndstreamPos, 'stream 3 endstream');
      CheckEquals(Ord(peo_LF), Ord(St.EndstreamEol), 'stream 3 line end');
      Check(FindEnvelope(Facts, 3, Env) and (Env.EndobjPos > 0), 'endobj of object 3');
      Check(FindStream(Facts, 4, St), 'stream 4');
      Check(St.LengthEnd, 'stream 4 ends by the indirect /Length');
      CheckEquals(RawPos(')' + LF + 'endstream', Pdf, 1) + 2, St.EndstreamPos, 'stream 4 endstream');
      Check(FindEnvelope(Facts, 4, Env) and (Env.EndobjPos > 0), 'endobj of object 4');
      Check(FindEnvelope(Facts, 5, Env), 'envelope of the length object');
      Check(FindStream(Facts, 6, St), 'stream 6');
      Check(not St.LengthEnd, 'stream 6: /Length does not end the data');
      CheckEquals(RawPos('hello' + LF + 'endstream', Pdf, 1) + 6, St.EndstreamPos, 'stream 6 endstream');
      Check(FindStream(Facts, 7, St), 'stream 7');
      Check(St.LengthEnd, 'stream 7 ends by /Length');
      CheckEquals(St.DataStart, St.EndstreamPos, 'stream 7 is empty');
      CheckEquals(Ord(peo_None), Ord(St.EndstreamEol), 'stream 7: the keyword line end is not the one before endstream');
    finally
      Doc.Free;
    end;
  finally
    Facts.Free;
  end;
end;

procedure TestEnvelopeOffset;
var
  Pdf: AnsiString;
  Facts: TLandrixEInvoicePdfSyntaxFacts;
  Doc: TLandrixEInvoicePdfDocument;
  Env: TLandrixEInvoicePdfEnvelope;
  P, I: Integer;
begin
  { the xref entry of object 2 points at the line end before it }
  Pdf := BuildPdf(GoodHeader, [Catalog, Pages, PageObj], LF, FileId, LF);
  P := RawPos('2 0 obj', Pdf, 1);
  I := RawPos(Pad(P, 10) + ' 00000 n', Pdf, 1);
  Check(I > 0, 'xref entry of object 2');
  Pdf := Copy(Pdf, 1, I) + Pad(P - 1, 10) + Copy(Pdf, I + 11, MaxInt);
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Check(Facts.Complete, 'complete: ' + Facts.Problems.Text);
      Check(FindEnvelope(Facts, 2, Env), 'envelope 2');
      CheckEquals(P, Env.Offset, 'offset of the object number');
      CheckEquals(Ord(peo_LF), Ord(Env.EolBefore), 'line end before the number');
      CheckEquals(1, Env.SpacesNumGen, 'one space after the number');
      CheckEquals(1, Env.SpacesGenObj, 'one space after the generation');
    finally
      Doc.Free;
    end;
  finally
    Facts.Free;
  end;
end;

procedure TestTrailerAndStrings;
var
  Pdf: AnsiString;
  Facts: TLandrixEInvoicePdfSyntaxFacts;
  Doc: TLandrixEInvoicePdfDocument;
begin
  Pdf := BuildPdf(GoodHeader, [Catalog, Pages, PageObj,
    '3 0 obj' + LF + '[ (a' + CR + LF + 'b) (c\' + CR + LF + 'd) ]' + LF + 'endobj' + LF], LF, ' /ID [<0><0102>]', LF);
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Check(Facts.Complete, 'complete: ' + Facts.Problems.Text);
      CheckEqualsStr('str:3 str:2', TokensOf(Facts, 3), 'CR LF in a string counts once, an escaped one not at all');
      CheckEqualsStr('name:4/4 int:91 name:4/4 name:2/2 hex:1 hex:4', TokensOf(Facts, -1), 'trailer tokens');
    finally
      Doc.Free;
    end;
  finally
    Facts.Free;
  end;
end;

procedure TestHybrid;
var
  Pdf, Stm: AnsiString;
  Facts: TLandrixEInvoicePdfSyntaxFacts;
  Doc: TLandrixEInvoicePdfDocument;
  Env: TLandrixEInvoicePdfEnvelope;
  St: TLandrixEInvoicePdfStreamFact;
begin
  { an xref stream without rows that only /XRefStm names }
  Stm := '9 0 obj' + LF + '<< /Type /XRef /Size 3 /W [1 4 2] /Index [0 0] /Length 0 >>' + LF + 'stream' + LF +
    'endstream' + LF + 'endobj' + LF;
  Pdf := BuildPdf(GoodHeader + Stm, [Catalog, Pages, PageObj], LF, FileId + ' /XRefStm ' + IntToAnsi(Length(GoodHeader)), LF);
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Check(Facts.Complete, 'complete: ' + Facts.Problems.Text);
      CheckEquals(2, Facts.SectionCount, 'table and xref stream');
      Check(Facts.Sections[1].IsStream, 'second section is the stream');
      CheckEquals(Length(GoodHeader), Facts.Sections[1].Offset, 'offset of the xref stream');
      Check(FindEnvelope(Facts, 9, Env), 'envelope of the xref stream');
      Check(FindStream(Facts, 9, St), 'stream of the xref stream');
    finally
      Doc.Free;
    end;
  finally
    Facts.Free;
  end;

  Pdf := BuildPdf(GoodHeader, [Catalog, Pages, PageObj], LF, FileId + ' /XRefStm 99999999', LF);
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Check(not Facts.Complete, '/XRefStm outside: not complete');
      Check(Pos('unusable /XRefStm', Facts.Problems.Text) > 0, '/XRefStm: ' + Facts.Problems.Text);
    finally
      Doc.Free;
    end;
  finally
    Facts.Free;
  end;

  Pdf := BuildPdf(GoodHeader, [Catalog, Pages, PageObj], LF, FileId + ' /Prev /Foo', LF);
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Check(not Facts.Complete, '/Prev name: not complete');
      Check(Pos('unusable /Prev', Facts.Problems.Text) > 0, '/Prev: ' + Facts.Problems.Text);
    finally
      Doc.Free;
    end;
  finally
    Facts.Free;
  end;
end;

procedure TestRecovery;
var
  Pdf: AnsiString;
  Facts: TLandrixEInvoicePdfSyntaxFacts;
  Doc: TLandrixEInvoicePdfDocument;
begin
  Pdf := BuildPdf(GoodHeader, [Catalog, Pages, PageObj, '3 0 obj' + LF + '[ 1e5 ]' + LF + 'endobj' + LF,
    '4 0 obj' + LF + '[ 1 2' + LF + 'endobj' + LF, '5 0 obj' + LF + '<< /A >>' + LF + 'endobj' + LF,
    '6 0 obj' + LF + '[ 1 0.0 R ]' + LF + 'endobj' + LF, '7 0.0 obj' + LF + 'null' + LF + 'endobj' + LF,
    '8 0 %c' + LF + 'obj' + LF + 'null' + LF + 'endobj' + LF], LF, FileId, LF);
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Check(not Facts.Complete, 'not complete');
      Check(Pos('object 3: malformed number', Facts.Problems.Text) > 0, 'number: ' + Facts.Problems.Text);
      Check(Pos('object 4: array not closed', Facts.Problems.Text) > 0, 'array: ' + Facts.Problems.Text);
      Check(Pos('object 5: dictionary value missing', Facts.Problems.Text) > 0, 'dictionary: ' + Facts.Problems.Text);
      Check(Pos('object 6: malformed reference', Facts.Problems.Text) > 0, 'reference: ' + Facts.Problems.Text);
      Check(Pos('object 7: malformed object or generation number', Facts.Problems.Text) > 0,
        'generation: ' + Facts.Problems.Text);
      Check(Pos('object 8: comment in the object header', Facts.Problems.Text) > 0, 'comment: ' + Facts.Problems.Text);
    finally
      Doc.Free;
    end;
  finally
    Facts.Free;
  end;
end;

procedure TestInspectMisuse;
var
  Pdf: AnsiString;
  Facts, Other: TLandrixEInvoicePdfSyntaxFacts;
  Doc: TLandrixEInvoicePdfDocument;
  M: TMemoryStream;
  Err: string;
begin
  Pdf := BuildPdf(GoodHeader, [Catalog, Pages, PageObj], LF, FileId, LF);
  { the receiver set only after Load }
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  try
    Doc := TLandrixEInvoicePdfDocument.Create;
    try
      M := TMemoryStream.Create;
      try
        M.WriteBuffer(Pdf[1], Length(Pdf));
        M.Position := 0;
        Check(Doc.Load(M, Err), 'Load: ' + Err);
      finally
        M.Free;
      end;
      Doc.Syntax := Facts;
      Facts.Inspect(Doc);
      Check(not Facts.Complete, 'set after Load: not complete');
      Check(Pos('not the receiver', Facts.Problems.Text) > 0, 'after Load: ' + Facts.Problems.Text);
    finally
      Doc.Free;
    end;
  finally
    Facts.Free;
  end;

  { Inspect twice }
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Check(Facts.Complete, 'first Inspect: ' + Facts.Problems.Text);
      Facts.Inspect(Doc);
      Check(not Facts.Complete, 'second Inspect: not complete');
      Check(Pos('twice', Facts.Problems.Text) > 0, 'twice: ' + Facts.Problems.Text);
    finally
      Doc.Free;
    end;
  finally
    Facts.Free;
  end;

  { loaded with one receiver, inspected by another }
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Other := TLandrixEInvoicePdfSyntaxFacts.Create;
      try
        Doc.Syntax := Other;
        Other.Inspect(Doc);
        Check(not Other.Complete, 'other receiver: not complete');
        Check(Pos('not the receiver', Other.Problems.Text) > 0, 'other: ' + Other.Problems.Text);
      finally
        Doc.Syntax := Facts;
        Other.Free;
      end;
    finally
      Doc.Free;
    end;
  finally
    Facts.Free;
  end;

  { receiver taken away while an unreferenced object is read }
  Pdf := BuildPdf(GoodHeader, [Catalog, Pages, PageObj, '3 0 obj' + LF + '[ 1 ]' + LF + 'endobj' + LF], LF, FileId, LF);
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  try
    Doc := TLandrixEInvoicePdfDocument.Create;
    try
      M := TMemoryStream.Create;
      try
        M.WriteBuffer(Pdf[1], Length(Pdf));
        M.Position := 0;
        Doc.Syntax := Facts;
        Check(Doc.Load(M, Err), 'Load: ' + Err);
      finally
        M.Free;
      end;
      Doc.Syntax := nil;
      Check(Doc.GetObject(3) <> nil, 'object 3 without receiver');
      Doc.Syntax := Facts;
      Facts.Inspect(Doc);
      Check(not Facts.Complete, 'detached: not complete');
      Check(Pos('not the receiver', Facts.Problems.Text) > 0, 'detached: ' + Facts.Problems.Text);
    finally
      Doc.Free;
    end;
  finally
    Facts.Free;
  end;
end;

{ The numbers of the failed rules, separated by spaces. }
function FailedRules(ARules: TLandrixEInvoicePdfARuleCheck): string;
var
  R: TLandrixEInvoicePdfARule;
begin
  Result := '';
  for R := Low(TLandrixEInvoicePdfARule) to High(TLandrixEInvoicePdfARule) do
    if ARules.RuleResult(R).Outcome = pro_Failed then
    begin
      if Result <> '' then
        Result := Result + ' ';
      Result := Result + LandrixEInvoicePdfARuleNumber(R);
    end;
end;

{ ACount copies of S. }
function RepeatedText(const S: AnsiString; ACount: Integer): AnsiString;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to ACount do
    Result := Result + S;
end;

function Repeated(C: AnsiChar; ACount: Integer): AnsiString;
var
  I: Integer;
begin
  Result := '';
  SetLength(Result, ACount);
  for I := 1 to ACount do
    Result[I] := C;
end;

{ A metadata stream object ANum with the XMP AXml. }
function MetaObj(ANum: Integer; const AXml: AnsiString): AnsiString;
begin
  Result := IntToAnsi(ANum) + ' 0 obj' + LF + '<< /Type /Metadata /Subtype /XML /Length ' +
    IntToAnsi(Length(AXml)) + ' >>' + LF + 'stream' + LF + AXml + LF + 'endstream' + LF + 'endobj' + LF;
end;

const
  XmpHead = '<?xpacket begin='''' id=''W5M0MpCehiHzreSzNTczkc9d''?>' + LF +
    '<x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">' + LF;
  XmpTail = '</rdf:RDF></x:xmpmeta>' + LF + '<?xpacket end=''w''?>';
  XmpPdfA3B = '<rdf:Description rdf:about="" xmlns:pdfaid="http://www.aiim.org/pdfa/ns/id/">' +
    '<pdfaid:part>3</pdfaid:part><pdfaid:conformance>B</pdfaid:conformance></rdf:Description>' + LF;
  ExtNs = 'xmlns:pdfaExtension="http://www.aiim.org/pdfa/ns/extension/" ' +
    'xmlns:pdfaSchema="http://www.aiim.org/pdfa/ns/schema#" xmlns:pdfaProperty="http://www.aiim.org/pdfa/ns/property#" ' +
    'xmlns:pdfaType="http://www.aiim.org/pdfa/ns/type#" xmlns:pdfaField="http://www.aiim.org/pdfa/ns/field#"';
  { a value type MyType with one field of type Bag Text }
  ExtMyType = '<pdfaSchema:valueType><rdf:Seq><rdf:li rdf:parseType="Resource"><pdfaType:type>MyType</pdfaType:type>' +
    '<pdfaType:namespaceURI>urn:my#t</pdfaType:namespaceURI><pdfaType:prefix>t</pdfaType:prefix>' +
    '<pdfaType:description>d</pdfaType:description><pdfaType:field><rdf:Seq><rdf:li rdf:parseType="Resource">' +
    '<pdfaField:name>f</pdfaField:name><pdfaField:valueType>Bag Text</pdfaField:valueType>' +
    '<pdfaField:description>d</pdfaField:description></rdf:li></rdf:Seq></pdfaType:field></rdf:li></rdf:Seq>' +
    '</pdfaSchema:valueType>';

{ A complete extension property AName of the type AType. }
function ExtProp(const AName, AType: AnsiString): AnsiString;
begin
  Result := '<rdf:li rdf:parseType="Resource"><pdfaProperty:name>' + AName + '</pdfaProperty:name>' +
    '<pdfaProperty:valueType>' + AType + '</pdfaProperty:valueType><pdfaProperty:category>external' +
    '</pdfaProperty:category><pdfaProperty:description>d</pdfaProperty:description></rdf:li>';
end;

{ A complete extension schema for the namespace AUri with the properties
  AProps and the value types ATypes (a pdfaSchema:valueType or ''). }
function ExtSchema(const AUri, AProps, ATypes: AnsiString): AnsiString;
begin
  Result := '<rdf:li rdf:parseType="Resource"><pdfaSchema:schema>S</pdfaSchema:schema><pdfaSchema:namespaceURI>' +
    AUri + '</pdfaSchema:namespaceURI><pdfaSchema:prefix>p</pdfaSchema:prefix><pdfaSchema:property><rdf:Seq>' +
    AProps + '</rdf:Seq></pdfaSchema:property>' + ATypes + '</rdf:li>';
end;

{ An rdf:Description with the extension schemas ASchemas. }
function ExtDesc(const ASchemas: AnsiString): AnsiString;
begin
  Result := '<rdf:Description rdf:about="" ' + ExtNs + '><pdfaExtension:schemas><rdf:Bag>' + ASchemas +
    '</rdf:Bag></pdfaExtension:schemas></rdf:Description>' + LF;
end;

{ Writes APdf and the outcome of every rule of ARules to the -pdfa-dump
  folder (no rule asserted), so that tools/pdfcheck/test-oracle.py compares
  the rules the native check decides there with veraPDF. }
procedure DumpChecked(const APdf: AnsiString; const AMessage: string; ARules: TLandrixEInvoicePdfARuleCheck); forward;

procedure TestPdfAClean;
var
  Pdf: AnsiString;
  Facts: TLandrixEInvoicePdfSyntaxFacts;
  Doc: TLandrixEInvoicePdfDocument;
  Rules: TLandrixEInvoicePdfARuleCheck;
  R: TLandrixEInvoicePdfARule;
  Res: TLandrixEInvoicePdfARuleResult;
begin
  Pdf := BuildPdf(GoodHeader, ['1 0 obj' + LF + '<< /Type /Catalog /Pages 2 0 R /Metadata 20 0 R >>' + LF + 'endobj' + LF,
    Pages, PageObj,
    '3 0 obj' + LF + '<< /Length 5 /Filter /Crypt >>' + LF + 'stream' + CR + LF + 'hello' + CR + LF + 'endstream' + LF +
    'endobj' + LF,
    MetaObj(20, XmpHead + XmpPdfA3B + ExtDesc(ExtSchema('urn:my', ExtProp('a', 'MyType') +
      ExtProp('b', 'Closed Choice of Integer'), ExtMyType)) + XmpTail),
    MetaObj(21, XmpHead + '<rdf:Description rdf:about="" xmlns:dc="http://purl.org/dc/elements/1.1/" ' +
      'dc:format="application/pdf"/>' + LF + XmpTail),
    '22 0 obj' + LF + '<< /Metadata 21 0 R >>' + LF + 'endobj' + LF], LF, FileId, LF);
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  Rules := TLandrixEInvoicePdfARuleCheck.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Rules.Check(Doc, Facts);
      DumpChecked(Pdf, 'TestPdfAClean 1', Rules);
      CheckEqualsStr('', FailedRules(Rules), 'failed rules');
      for R := Low(TLandrixEInvoicePdfARule) to High(TLandrixEInvoicePdfARule) do
      begin
        Res := Rules.RuleResult(R);
        case LandrixEInvoicePdfARuleCoverage(R) of
          prc_Full:
            Check(Res.Outcome = pro_Passed, LandrixEInvoicePdfARuleId(R) + ' passed');
          prc_Partial:
            Check(Res.Outcome = pro_Incomplete, LandrixEInvoicePdfARuleId(R) + ' incomplete');
          prc_None:
            Check(Res.Outcome = pro_NotChecked, LandrixEInvoicePdfARuleId(R) + ' not checked');
        end;
      end;
      CheckEqualsStr('PDFA-6.1.7.1-1', LandrixEInvoicePdfARuleId(par_6_1_7_1_1), 'rule ID');
      Check(not Rules.AnyFailed, 'nothing failed');
    finally
      Doc.Free;
    end;
  finally
    Rules.Free;
    Facts.Free;
  end;
end;

procedure TestPdfAViolations;
var
  Pdf: AnsiString;
  Facts: TLandrixEInvoicePdfSyntaxFacts;
  Doc: TLandrixEInvoicePdfDocument;
  Rules: TLandrixEInvoicePdfARuleCheck;
  Res: TLandrixEInvoicePdfARuleResult;
begin
  { header %PDF-1.8 without binary comment; 1: /Perms with another key and
    DocMDP, whose signature 9 has a digest in a reference (not judged:
    veraPDF reads the signature values of fields only); 2/5: a page with
    a 2 x 2 CropBox; 3: CR after stream, wrong /Length, /F, LZWDecode; 4:
    numbers, strings and names beyond the limits; object 6: two spaces
    after its number; 7: Crypt without parameters and a CR that /Length
    counts to the data (both allowed); 8: Crypt with another filter than
    Identity; xref followed by a space, no /ID, bytes after %%EOF. Not
    here: 6.1.3-2 (/Encrypt, the corpus has a case) and 6.1.13-7 (more than
    8388607 objects) }
  Pdf := BuildPdf('%PDF-1.8' + LF + '%abcd' + LF, [
    '1 0 obj' + LF + '<< /Type /Catalog /Pages 2 0 R /Perms << /DocMDP 9 0 R /Foo 1 >> >>' + LF + 'endobj' + LF,
    '2 0 obj' + LF + '<< /Type /Pages /Kids [5 0 R] /Count 1 /MediaBox [0 0 612 792] >>' + LF + 'endobj' + LF,
    '3 0 obj' + LF + '<< /Length 9 /F (x) /Filter /LZWDecode >>' + LF + 'stream' + CR + 'data' + LF + 'endstream' + LF +
      'endobj' + LF,
    '4 0 obj' + LF + '[ 2147483648 <414> <4G> 0.' + Repeated('0', 40) + '1 4' + Repeated('0', 39) + '.0 /' +
      Repeated('A', 128) + ' (' + Repeated('a', 32768) + ') ]' + LF + 'endobj' + LF,
    '5 0 obj' + LF + '<< /Type /Page /Parent 2 0 R /CropBox [0 0 2 2] >>' + LF + 'endobj' + LF,
    '6  0 obj' + LF + '<< >>' + LF + 'endobj' + LF,
    '7 0 obj' + LF + '<< /Length 4 /Filter /Crypt >>' + LF + 'stream' + LF + 'abc' + CR + LF + 'endstream' + LF + 'endobj' + LF,
    '8 0 obj' + LF + '<< /Length 4 /Filter /Crypt /DecodeParms << /Name /Std >> >>' + LF + 'stream' +
      LF + 'abcd' + LF + 'endstream' + LF + 'endobj' + LF,
    '9 0 obj' + LF + '<< /Type /Sig /Reference [ << /Type /SigRef /DigestMethod /MD5 >> ] >>' + LF + 'endobj' + LF],
    ' ' + LF, '', LF + 'junk');
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  Rules := TLandrixEInvoicePdfARuleCheck.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Check(Facts.Complete, 'complete: ' + Facts.Problems.Text);
      Rules.Check(Doc, Facts);
      DumpChecked(Pdf, 'TestPdfAViolations 1', Rules);
      CheckEqualsStr('6.1.2-1 6.1.2-2 6.1.3-1 6.1.3-3 6.1.4-2 6.1.6-1 6.1.6-2 6.1.7.1-1 6.1.7.1-2 6.1.7.1-3 6.1.7.2-1 6.1.9-1 ' +
        '6.1.12-1 6.1.13-1 6.1.13-2 6.1.13-3 6.1.13-4 6.1.13-5 6.1.13-11 6.6.2.1-1', FailedRules(Rules),
        'failed rules');
      Res := Rules.RuleResult(par_6_1_7_2_1);
      CheckEquals(2, Res.Failures, 'LZWDecode and Crypt with Std');
      CheckEquals(3, Res.ObjNum, 'first filter violation in object 3');
      Res := Rules.RuleResult(par_6_1_7_1_1);
      CheckEquals(1, Res.Failures, 'only stream 3 has a wrong /Length');
      Res := Rules.RuleResult(par_6_1_9_1);
      CheckEquals(6, Res.ObjNum, 'envelope of object 6');
      Res := Rules.RuleResult(par_6_1_6_1);
      CheckEquals(4, Res.ObjNum, 'odd hex string in object 4');
      Check(Rules.AnyFailed, 'failed');
    finally
      Doc.Free;
    end;
  finally
    Rules.Free;
    Facts.Free;
  end;
end;

{ Rule numbers of a line "rule rule ..."; '' for none. }
function HasRule(const AList, ARule: string): Boolean;
begin
  Result := Pos(' ' + ARule + ' ', ' ' + AList + ' ') > 0;
end;

procedure TestPdfALimits;
var
  Pdf: AnsiString;
  Facts: TLandrixEInvoicePdfSyntaxFacts;
  Doc: TLandrixEInvoicePdfDocument;
  Rules: TLandrixEInvoicePdfARuleCheck;
begin
  { field 10 lists itself twice as its kid: a walk that does not remember
    the fields it read would take about 2^64 steps }
  Pdf := BuildPdf(GoodHeader, [
    '1 0 obj' + LF + '<< /Type /Catalog /Pages 2 0 R /Perms << /DocMDP 9 0 R >> /AcroForm << /Fields [10 0 R] >> >>' +
      LF + 'endobj' + LF, Pages, PageObj,
    '9 0 obj' + LF + '<< /Type /Sig >>' + LF + 'endobj' + LF,
    '10 0 obj' + LF + '<< /FT /Sig /Kids [10 0 R 10 0 R] >>' + LF + 'endobj' + LF], LF, FileId, LF);
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  Rules := TLandrixEInvoicePdfARuleCheck.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Rules.Check(Doc, Facts);
      DumpChecked(Pdf, 'TestPdfALimits 1', Rules);
      CheckEqualsStr('6.6.2.1-1', FailedRules(Rules), 'failed rules');
      Check(Rules.RuleResult(par_6_1_12_2).Outcome = pro_Passed, '6.1.12-2 passed: a field loop ends');
      Check(Rules.RuleResult(par_6_1_12_1).Outcome = pro_Passed, '6.1.12-1 passed');
    finally
      Doc.Free;
    end;
  finally
    Rules.Free;
    Facts.Free;
  end;
end;

procedure TestPdfAInteractive;
const
  Empty = 'stream' + #10 + #10 + 'endstream';
var
  Pdf: AnsiString;
  Facts: TLandrixEInvoicePdfSyntaxFacts;
  Doc: TLandrixEInvoicePdfDocument;
  Rules: TLandrixEInvoicePdfARuleCheck;
  Res: TLandrixEInvoicePdfARuleResult;
begin
  { catalog: NeedAppearances true (6.4.1-3), NeedsRendering false (allowed),
    a JavaScript /OpenAction (6.5.1-1); page 3 with /AA (6.5.2-2);
    4: Link with /F 4.9 (read as 4) whose URI action chains a named action
    Print (6.5.1-2); 5: Square with /F 6, Hidden (6.3.2-2); 6: Text whose N
    appearance is a subdictionary (6.3.3-4); 7: widget of the button field
    20 (/FT inherited over /Parent) with an N stream (6.3.3-3); 8: Popup
    without /F and appearance (allowed); 9: Ink with an empty rectangle and
    no appearance (allowed); 10: Circle; widget 7 has /AA null (counts as
    absent); 20: field with /AA (6.4.1-2), its kid 7 has /AA null and no /T
    (no field), its kid 21 has /AA and no /T (no field either) }
  Pdf := BuildPdf(GoodHeader, [
    '1 0 obj' + LF + '<< /Type /Catalog /Pages 2 0 R /AcroForm << /Fields [20 0 R] /NeedAppearances true >> ' +
      '/NeedsRendering false /OpenAction << /S /JavaScript /JS (x) >> >>' + LF + 'endobj' + LF,
    '2 0 obj' + LF + '<< /Type /Pages /Kids [3 0 R] /Count 1 >>' + LF + 'endobj' + LF,
    '3 0 obj' + LF + '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Annots [4 0 R 5 0 R 6 0 R 7 0 R 8 0 R ' +
      '9 0 R 10 0 R] /AA << /O << /S /GoTo /D [3 0 R /Fit] >> >> >>' + LF + 'endobj' + LF,
    '4 0 obj' + LF + '<< /Type /Annot /Subtype /Link /F 4.9 /Rect [0 0 10 10] /A << /S /URI /URI (x) ' +
      '/Next [ << /S /Named /N /Print >> ] >> >>' + LF + 'endobj' + LF,
    '5 0 obj' + LF + '<< /Type /Annot /Subtype /Square /F 6 /Rect [0 0 10 10] /AP << /N 13 0 R >> >>' + LF +
      'endobj' + LF,
    '6 0 obj' + LF + '<< /Type /Annot /Subtype /Text /F 4 /Rect [0 0 10 10] /AP << /N << /On 13 0 R >> >> >>' + LF +
      'endobj' + LF,
    '7 0 obj' + LF + '<< /Type /Annot /Subtype /Widget /F 4 /AA null /Parent 20 0 R /Rect [0 0 10 10] ' +
      '/AP << /N 13 0 R >> >>' + LF + 'endobj' + LF,
    '8 0 obj' + LF + '<< /Type /Annot /Subtype /Popup /Rect [0 0 10 10] >>' + LF + 'endobj' + LF,
    '9 0 obj' + LF + '<< /Type /Annot /Subtype /Ink /F 4 /Rect [10 10 10 10] >>' + LF + 'endobj' + LF,
    '10 0 obj' + LF + '<< /Type /Annot /Subtype /Circle /F 4 /Rect [0 0 10 10] /AP << /N 13 0 R >> >>' + LF +
      'endobj' + LF,
    '13 0 obj' + LF + '<< /Length 0 >>' + LF + Empty + LF + 'endobj' + LF,
    '20 0 obj' + LF + '<< /FT /Btn /T (f) /Kids [7 0 R 21 0 R] /AA << /K << /S /GoTo /D [3 0 R /Fit] >> >> >>' + LF +
      'endobj' + LF,
    '21 0 obj' + LF + '<< /AA << /K << /S /GoTo /D [3 0 R /Fit] >> >> >>' + LF + 'endobj' + LF], LF, FileId, LF);
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  Rules := TLandrixEInvoicePdfARuleCheck.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Check(Facts.Complete, 'complete: ' + Facts.Problems.Text);
      Rules.Check(Doc, Facts);
      DumpChecked(Pdf, 'TestPdfAInteractive 1', Rules);
      CheckEqualsStr('6.3.2-2 6.3.3-3 6.3.3-4 6.4.1-2 6.4.1-3 6.5.1-1 6.5.1-2 6.5.2-2 6.6.2.1-1', FailedRules(Rules),
        'failed rules');
      Res := Rules.RuleResult(par_6_3_2_2);
      CheckEquals(5, Res.ObjNum, 'flags of object 5');
      Res := Rules.RuleResult(par_6_3_3_3);
      CheckEquals(7, Res.ObjNum, 'button widget 7');
      Res := Rules.RuleResult(par_6_5_1_2);
      CheckEquals(4, Res.ObjNum, 'named action in the chain of object 4');
      Check(Rules.RuleResult(par_6_3_2_1).Outcome = pro_Passed, '6.3.2-1 passed (Popup, /F 4.9)');
      Check(Rules.RuleResult(par_6_3_3_1).Outcome = pro_Passed, '6.3.3-1 passed (Link, Popup, empty rectangle)');
      Check(Rules.RuleResult(par_6_4_2_2).Outcome = pro_Passed, '6.4.2-2 passed (NeedsRendering false)');
      Check(Rules.RuleResult(par_6_4_1_1).Outcome = pro_Passed, '6.4.1-1 passed (/AA null of widget 7 is absent)');
      CheckEquals(1, Rules.RuleResult(par_6_4_1_2).Failures, '6.4.1-2 only for field 20, not for kids without /T');
      Check(Rules.RuleResult(par_6_4_3_1).Outcome = pro_NotChecked, '6.4.3-1 not checked');
    finally
      Doc.Free;
    end;
  finally
    Rules.Free;
    Facts.Free;
  end;
end;

procedure TestPdfAInteractive2;
var
  Pdf: AnsiString;
  Facts: TLandrixEInvoicePdfSyntaxFacts;
  Doc: TLandrixEInvoicePdfDocument;
  Rules: TLandrixEInvoicePdfARuleCheck;
begin
  { catalog: /AA with a JavaScript action under WC (6.5.2-1, 6.5.1-1),
    NeedsRendering true (6.4.2-2), /XFA (6.4.2-1), an outline item whose
    action is Launch with a /Next dictionary chaining a named action Quit
    (6.5.1-1, 6.5.1-2); 4: Movie (6.3.1-1); 5: Square without appearance
    (6.3.3-1); 6: Text whose /AP has N and D (6.3.3-2); 7: widget with /A
    (6.4.1-1); 8: Link whose /A is a stream, which is no action }
  Pdf := BuildPdf(GoodHeader, [
    '1 0 obj' + LF + '<< /Type /Catalog /Pages 2 0 R /NeedsRendering true /AcroForm << /Fields [] /XFA 9 0 R >> ' +
      '/AA << /WC << /S /JavaScript /JS (x) >> >> /Outlines 10 0 R >>' + LF + 'endobj' + LF,
    '2 0 obj' + LF + '<< /Type /Pages /Kids [3 0 R] /Count 1 >>' + LF + 'endobj' + LF,
    '3 0 obj' + LF + '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Annots [4 0 R 5 0 R 6 0 R 7 0 R 8 0 R] >>' +
      LF + 'endobj' + LF,
    '4 0 obj' + LF + '<< /Type /Annot /Subtype /Movie /F 4 /Rect [0 0 10 10] /AP << /N 13 0 R >> >>' + LF + 'endobj' +
      LF,
    '5 0 obj' + LF + '<< /Type /Annot /Subtype /Square /F 4 /Rect [0 0 10 10] >>' + LF + 'endobj' + LF,
    '6 0 obj' + LF + '<< /Type /Annot /Subtype /Text /F 4 /Rect [0 0 10 10] /AP << /N 13 0 R /D 13 0 R >> >>' + LF +
      'endobj' + LF,
    '7 0 obj' + LF + '<< /Type /Annot /Subtype /Widget /FT /Tx /F 4 /Rect [0 0 10 10] /A << /S /URI /URI (x) >> ' +
      '/AP << /N 13 0 R >> >>' + LF + 'endobj' + LF,
    '8 0 obj' + LF + '<< /Type /Annot /Subtype /Link /F 4 /Rect [0 0 10 10] /A 14 0 R >>' + LF + 'endobj' + LF,
    '9 0 obj' + LF + '<< /Length 0 >>' + LF + 'stream' + LF + LF + 'endstream' + LF + 'endobj' + LF,
    '10 0 obj' + LF + '<< /Type /Outlines /First 11 0 R /Last 11 0 R /Count 1 >>' + LF + 'endobj' + LF,
    '11 0 obj' + LF + '<< /Title (a) /Parent 10 0 R /A << /S /Launch /F (x) /Next << /S /Named /N /Quit >> >> >>' +
      LF + 'endobj' + LF,
    '13 0 obj' + LF + '<< /Length 0 >>' + LF + 'stream' + LF + LF + 'endstream' + LF + 'endobj' + LF,
    '14 0 obj' + LF + '<< /S /JavaScript /JS (x) /Length 0 >>' + LF + 'stream' + LF + LF + 'endstream' + LF + 'endobj' +
      LF], LF, FileId, LF);
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  Rules := TLandrixEInvoicePdfARuleCheck.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Check(Facts.Complete, 'complete: ' + Facts.Problems.Text);
      Rules.Check(Doc, Facts);
      DumpChecked(Pdf, 'TestPdfAInteractive2 1', Rules);
      CheckEqualsStr('6.3.1-1 6.3.3-1 6.3.3-2 6.4.1-1 6.4.2-1 6.4.2-2 6.5.1-1 6.5.1-2 6.5.2-1 6.6.2.1-1',
        FailedRules(Rules),
        'failed rules');
      CheckEquals(2, Rules.RuleResult(par_6_5_1_1).Failures, 'JavaScript under WC and Launch in the outline only');
      CheckEquals(11, Rules.RuleResult(par_6_5_1_2).ObjNum, 'named action Quit in the /Next of outline item 11');
    finally
      Doc.Free;
    end;
  finally
    Rules.Free;
    Facts.Free;
  end;
end;

procedure TestPdfAFiles;
var
  Pdf: AnsiString;
  Facts: TLandrixEInvoicePdfSyntaxFacts;
  Doc: TLandrixEInvoicePdfDocument;
  Rules: TLandrixEInvoicePdfARuleCheck;
begin
  { catalog: /Requirements [] (6.11-1); /AlternatePresentations in the name
    dictionary (6.10-1); configurations: /D "cfg" whose /Order misses group
    21 (6.9-3), "cfg" again in UTF-16 with /AS (6.9-2, 6.9-4), an empty name
    (6.9-1); page 3 with /PresSteps (6.10-2) and a direct file specification
    (6.8-4); 10: associated file specification, fine; 11: name tree value
    without /Type, no /UF and /AFRelationship, in no /AF array (6.8-2, 6.8-3,
    6.8-4), its stream 13 under F and UF has /Subtype /text (6.8-1 twice) }
  Pdf := BuildPdf(GoodHeader, [
    '1 0 obj' + LF + '<< /Type /Catalog /Pages 2 0 R /AF [10 0 R] /Requirements [] /Names << /EmbeddedFiles << ' +
      '/Names [(a) 10 0 R (b) 11 0 R] >> /AlternatePresentations << >> >> /OCProperties << /OCGs [20 0 R 21 0 R] ' +
      '/D << /Name (cfg) /Order [20 0 R] >> /Configs [<< /Name <FEFF006300660067> /AS [] >> << /Name () >>] >> >>' + LF +
      'endobj' + LF,
    '2 0 obj' + LF + '<< /Type /Pages /Kids [3 0 R] /Count 1 >>' + LF + 'endobj' + LF,
    '3 0 obj' + LF + '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /PresSteps << >> ' +
      '/X << /Type /Filespec /F (c) /UF (c) /AFRelationship /Data >> >>' + LF + 'endobj' + LF,
    '10 0 obj' + LF + '<< /Type /Filespec /F (a.xml) /UF (a.xml) /AFRelationship /Data /EF << /F 12 0 R >> >>' + LF +
      'endobj' + LF,
    '11 0 obj' + LF + '<< /F (b) /EF << /F 13 0 R /UF 13 0 R >> >>' + LF + 'endobj' + LF,
    '12 0 obj' + LF + '<< /Type /EmbeddedFile /Subtype /application#2Fxml /Length 0 >>' + LF + 'stream' + LF + LF +
      'endstream' + LF + 'endobj' + LF,
    '13 0 obj' + LF + '<< /Type /EmbeddedFile /Subtype /text /Length 0 >>' + LF + 'stream' + LF + LF + 'endstream' + LF +
      'endobj' + LF,
    '20 0 obj' + LF + '<< /Type /OCG /Name (g1) >>' + LF + 'endobj' + LF,
    '21 0 obj' + LF + '<< /Type /OCG /Name (g2) >>' + LF + 'endobj' + LF], LF, FileId, LF);
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  Rules := TLandrixEInvoicePdfARuleCheck.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Check(Facts.Complete, 'complete: ' + Facts.Problems.Text);
      Rules.Check(Doc, Facts);
      DumpChecked(Pdf, 'TestPdfAFiles 1', Rules);
      CheckEqualsStr('6.6.2.1-1 6.8-1 6.8-2 6.8-3 6.8-4 6.9-1 6.9-2 6.9-3 6.9-4 6.10-1 6.10-2 6.11-1', FailedRules(Rules),
        'failed rules');
      CheckEquals(2, Rules.RuleResult(par_6_8_1).Failures, 'stream 13 under F and UF');
      CheckEquals(11, Rules.RuleResult(par_6_8_1).ObjNum, 'file specification 11');
      CheckEquals(1, Rules.RuleResult(par_6_8_3).Failures, 'only file specification 11 lacks /AFRelationship');
      CheckEquals(2, Rules.RuleResult(par_6_8_4).Failures, 'file specification 11 and the direct one');
      CheckEquals(1, Rules.RuleResult(par_6_9_2).Failures, '/D never fails, its UTF-16 twin does');
      CheckEquals(3, Rules.RuleResult(par_6_10_2).ObjNum, 'page 3');
    finally
      Doc.Free;
    end;
  finally
    Rules.Free;
    Facts.Free;
  end;

  { the same rules met: an /Order with a label and a nested array, /AS null,
    /Requirements without /S, /PresSteps null; file specification 11 is
    named in a /Properties array that /AF /MC0 BDC in the page's content
    uses, so it is associated }
  Pdf := BuildPdf(GoodHeader, [
    '1 0 obj' + LF + '<< /Type /Catalog /Pages 2 0 R /AF [10 0 R] /Requirements << >> /Names << /EmbeddedFiles << ' +
      '/Names [(a) 10 0 R] >> >> /OCProperties << /OCGs [20 0 R] /D << /Name (cfg) /Order [(label) [20 0 R]] >> ' +
      '/Configs [<< /Name (other) /AS null >>] >> >>' + LF + 'endobj' + LF,
    '2 0 obj' + LF + '<< /Type /Pages /Kids [3 0 R] /Count 1 >>' + LF + 'endobj' + LF,
    '3 0 obj' + LF + '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /PresSteps null ' +
      '/Resources << /Properties << /MC0 [11 0 R] >> >> /Contents 4 0 R >>' + LF + 'endobj' + LF,
    '4 0 obj' + LF + '<< /Length 16 >>' + LF + 'stream' + LF + '/AF /MC0 BDC EMC' + LF + 'endstream' + LF + 'endobj' +
      LF,
    '10 0 obj' + LF + '<< /Type /Filespec /F (a.xml) /UF (a.xml) /AFRelationship /Data /EF << /F 12 0 R /UF 12 0 R >> >>' +
      LF + 'endobj' + LF,
    '11 0 obj' + LF + '<< /Type /Filespec /F (m) /UF (m) /AFRelationship /Data >>' + LF + 'endobj' + LF,
    '12 0 obj' + LF + '<< /Type /EmbeddedFile /Subtype /application#2Fxml /Length 0 >>' + LF + 'stream' + LF + LF +
      'endstream' + LF + 'endobj' + LF,
    '20 0 obj' + LF + '<< /Type /OCG /Name (g1) >>' + LF + 'endobj' + LF], LF, FileId, LF);
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  Rules := TLandrixEInvoicePdfARuleCheck.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Check(Facts.Complete, 'complete: ' + Facts.Problems.Text);
      Rules.Check(Doc, Facts);
      DumpChecked(Pdf, 'TestPdfAFiles 2', Rules);
      CheckEqualsStr('6.6.2.1-1', FailedRules(Rules), 'failed rules');
      Check(Rules.RuleResult(par_6_8_1).Outcome = pro_Passed, '6.8-1 passed');
      Check(Rules.RuleResult(par_6_8_4).Outcome = pro_Passed, '6.8-4 passed (/AF /MC0 BDC)');
      Check(Rules.RuleResult(par_6_9_3).Outcome = pro_Passed, '6.9-3 passed (label, nested array)');
      Check(Rules.RuleResult(par_6_9_4).Outcome = pro_Passed, '6.9-4 passed (/AS null)');
      Check(Rules.RuleResult(par_6_10_2).Outcome = pro_Passed, '6.10-2 passed (/PresSteps null)');
      Check(Rules.RuleResult(par_6_11_1).Outcome = pro_Passed, '6.11-1 passed (no /S)');
    finally
      Doc.Free;
    end;
  finally
    Rules.Free;
    Facts.Free;
  end;

  { limits and decoding: the EmbeddedFiles name tree 5 lists node 6 twice
    (no loop: veraPDF reads it twice); /D's /Order 30 lists array 31 twice (no loop); group 20 has no
    name, and an /Order entry without a string name removes nothing (6.9-3
    once, in the first of /Configs); <FEFFD8000041> is a high surrogate
    without its low one, which veraPDF decodes with the next unit as one U+FFFD,
    equal to <FEFFFFFD> (6.9-2) }
  Pdf := BuildPdf(GoodHeader, [
    '1 0 obj' + LF + '<< /Type /Catalog /Pages 2 0 R /Names << /EmbeddedFiles 5 0 R >> /OCProperties << ' +
      '/OCGs [20 0 R] /D << /Name (cfg) /Order 30 0 R >> /Configs [<< /Name <FEFFD8000041> /Order [20 0 R] >> ' +
      '<< /Name <FEFFFFFD> >>] >> >>' + LF + 'endobj' + LF,
    '2 0 obj' + LF + '<< /Type /Pages /Kids [3 0 R] /Count 1 >>' + LF + 'endobj' + LF,
    '3 0 obj' + LF + '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] >>' + LF + 'endobj' + LF,
    '5 0 obj' + LF + '<< /Kids [6 0 R 6 0 R] >>' + LF + 'endobj' + LF,
    '6 0 obj' + LF + '<< /Names [(a) 10 0 R] /Limits [(a) (a)] >>' + LF + 'endobj' + LF,
    '10 0 obj' + LF + '<< /Type /Filespec /F (a) /UF (a) /AFRelationship /Data >>' + LF + 'endobj' + LF,
    '20 0 obj' + LF + '<< /Type /OCG >>' + LF + 'endobj' + LF,
    '30 0 obj' + LF + '[31 0 R 31 0 R]' + LF + 'endobj' + LF,
    '31 0 obj' + LF + '[(label)]' + LF + 'endobj' + LF], LF, FileId, LF);
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  Rules := TLandrixEInvoicePdfARuleCheck.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Check(Facts.Complete, 'complete: ' + Facts.Problems.Text);
      Rules.Check(Doc, Facts);
      DumpChecked(Pdf, 'TestPdfAFiles 3', Rules);
      CheckEqualsStr('6.6.2.1-1 6.8-4 6.9-2 6.9-3', FailedRules(Rules), 'failed rules');
    finally
      Doc.Free;
    end;
  finally
    Rules.Free;
    Facts.Free;
  end;
end;

{ AText as UTF-16LE with byte order mark (ASCII only). }
function Utf16Le(const AText: AnsiString): AnsiString;
var
  I: Integer;
begin
  Result := AnsiChar(255) + AnsiChar(254);
  for I := 1 to Length(AText) do
    Result := Result + AText[I] + AnsiChar(0);
end;

procedure TestPdfAMetadata;
var
  Pdf: AnsiString;
  Facts: TLandrixEInvoicePdfSyntaxFacts;
  Doc: TLandrixEInvoicePdfDocument;
  Rules: TLandrixEInvoicePdfARuleCheck;
begin
  { main packet 20: a header with bytes and encoding (6.6.2.1-2/-3);
    pdfaid:part "+03" (veraPDF reads 3) under the prefix foo (6.6.4-4) in an
    attribute; conformance as rdf:Alt (6.6.4-3); further packet 21, named
    by the page, with dc:format twice (rejected: 6.6.2.1-4/-5) }
  Pdf := BuildPdf(GoodHeader, [
    '1 0 obj' + LF + '<< /Type /Catalog /Pages 2 0 R /Metadata 20 0 R >>' + LF + 'endobj' + LF,
    '2 0 obj' + LF + '<< /Type /Pages /Kids [3 0 R] /Count 1 >>' + LF + 'endobj' + LF,
    '3 0 obj' + LF + '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Metadata 21 0 R >>' + LF + 'endobj' + LF,
    MetaObj(20, '<?xpacket begin='''' bytes=''10'' encoding="UTF-8"?>' + LF +
      '<x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">' + LF +
      '<rdf:Description rdf:about="" xmlns:foo="http://www.aiim.org/pdfa/ns/id/" foo:part="+03"/>' + LF +
      '<rdf:Description rdf:about="" xmlns:pdfaid="http://www.aiim.org/pdfa/ns/id/"><pdfaid:conformance><rdf:Alt>' +
      '<rdf:li xml:lang="x-default">B</rdf:li></rdf:Alt></pdfaid:conformance><pdfaid:amd>2005</pdfaid:amd>' +
      '</rdf:Description>' + LF + XmpTail),
    MetaObj(21, XmpHead + '<rdf:Description rdf:about="" xmlns:dc="http://purl.org/dc/elements/1.1/">' +
      '<dc:format>a</dc:format></rdf:Description><rdf:Description rdf:about="" ' +
      'xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:format>a</dc:format></rdf:Description>' + LF + XmpTail)],
    LF, FileId, LF);
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  Rules := TLandrixEInvoicePdfARuleCheck.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Check(Facts.Complete, 'complete: ' + Facts.Problems.Text);
      Rules.Check(Doc, Facts);
      DumpChecked(Pdf, 'TestPdfAMetadata 1', Rules);
      CheckEqualsStr('6.6.2.1-2 6.6.2.1-3 6.6.2.1-4 6.6.2.1-5 6.6.2.3.1-2 6.6.4-3 6.6.4-4', FailedRules(Rules),
        'failed rules');
      CheckEquals(20, Rules.RuleResult(par_6_6_2_1_2).ObjNum, 'header of the main packet');
      CheckEquals(21, Rules.RuleResult(par_6_6_2_1_4).ObjNum, 'duplicate property in the further packet');
      Check(Rules.RuleResult(par_6_6_4_2).Outcome = pro_Passed, '6.6.4-2 passed (+03)');
      Check(Rules.RuleResult(par_6_6_4_6).Outcome = pro_Passed, '6.6.4-6 passed (pdfaid:amd)');
    finally
      Doc.Free;
    end;
  finally
    Rules.Free;
    Facts.Free;
  end;

  { main packet without rdf:RDF: valid, but no encoding and no
    identification (6.6.2.1-5, 6.6.4-1); further packet 21 in UTF-16LE
    (6.6.2.1-5), named by an unreferenced dictionary }
  Pdf := BuildPdf(GoodHeader, [
    '1 0 obj' + LF + '<< /Type /Catalog /Pages 2 0 R /Metadata 20 0 R >>' + LF + 'endobj' + LF, Pages, PageObj,
    MetaObj(20, '<?xpacket begin='''' bytes=''1''?><foo/>'),
    MetaObj(21, Utf16Le(XmpHead + XmpPdfA3B + XmpTail)),
    '22 0 obj' + LF + '<< /Metadata 21 0 R >>' + LF + 'endobj' + LF], LF, FileId, LF);
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  Rules := TLandrixEInvoicePdfARuleCheck.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Check(Facts.Complete, 'complete: ' + Facts.Problems.Text);
      Rules.Check(Doc, Facts);
      DumpChecked(Pdf, 'TestPdfAMetadata 2', Rules);
      CheckEqualsStr('6.6.2.1-5 6.6.4-1', FailedRules(Rules), 'failed rules');
      CheckEquals(2, Rules.RuleResult(par_6_6_2_1_5).Failures, 'no RDF and UTF-16LE');
      Check(Rules.RuleResult(par_6_6_2_1_2).Outcome = pro_Passed, '6.6.2.1-2 passed (no RDF, no header)');
    finally
      Doc.Free;
    end;
  finally
    Rules.Free;
    Facts.Free;
  end;

  { the catalog's metadata stream has the wrong /Subtype (6.6.2.1-1): the
    further packet is then not judged, and the main one not read }
  Pdf := BuildPdf(GoodHeader, [
    '1 0 obj' + LF + '<< /Type /Catalog /Pages 2 0 R /Metadata 20 0 R >>' + LF + 'endobj' + LF, Pages, PageObj,
    '20 0 obj' + LF + '<< /Type /Metadata /Subtype /Foo /Length 0 >>' + LF + 'stream' + LF + LF + 'endstream' + LF +
      'endobj' + LF,
    MetaObj(21, '<?xpacket begin='''' bytes=''1'' id=''W5M0MpCehiHzreSzNTczkc9d''?>' + LF +
      '<x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">' + LF +
      XmpTail),
    '22 0 obj' + LF + '<< /Metadata 21 0 R >>' + LF + 'endobj' + LF], LF, FileId, LF);
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  Rules := TLandrixEInvoicePdfARuleCheck.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Check(Facts.Complete, 'complete: ' + Facts.Problems.Text);
      Rules.Check(Doc, Facts);
      DumpChecked(Pdf, 'TestPdfAMetadata 3', Rules);
      CheckEqualsStr('6.6.2.1-1', FailedRules(Rules), 'failed rules');
      Check(Rules.RuleResult(par_6_6_2_1_2).Outcome = pro_Incomplete, '6.6.2.1-2 incomplete');
      Check(Rules.RuleResult(par_6_6_4_1).Outcome = pro_Passed, '6.6.4-1 not judged without a main packet');
    finally
      Doc.Free;
    end;
  finally
    Rules.Free;
    Facts.Free;
  end;
end;

procedure TestPdfAExtension;
var
  Pdf: AnsiString;
  Facts: TLandrixEInvoicePdfSyntaxFacts;
  Doc: TLandrixEInvoicePdfDocument;
  Rules: TLandrixEInvoicePdfARuleCheck;
  R: TLandrixEInvoicePdfARule;
begin
  { every extension schema rule fails once: the container a Seq under the
    prefix ext; schema 1 with s:schema, no prefix, a foreign field, the
    properties in a Bag (property a: category External, no description;
    b: name a structure; c: Dimensions, known to a schema with an entry;
    d: an unknown type), value type MyType with a field under f:name of
    type Nope and without description, and a value type with nothing but a
    Bag of fields; schema 2 without namespace URI, valueType a text;
    schema 3 complete with an empty rdf:Alt of properties }
  Pdf := BuildPdf(GoodHeader, [
    '1 0 obj' + LF + '<< /Type /Catalog /Pages 2 0 R /Metadata 20 0 R >>' + LF + 'endobj' + LF, Pages, PageObj,
    MetaObj(20, XmpHead + XmpPdfA3B + '<rdf:Description rdf:about="" ' + ExtNs +
      ' xmlns:ext="http://www.aiim.org/pdfa/ns/extension/" xmlns:s="http://www.aiim.org/pdfa/ns/schema#"' +
      ' xmlns:f="http://www.aiim.org/pdfa/ns/field#"><ext:schemas><rdf:Seq>' +
      '<rdf:li rdf:parseType="Resource"><s:schema>S</s:schema><pdfaSchema:namespaceURI>urn:my' +
      '</pdfaSchema:namespaceURI><pdfaSchema:extra>x</pdfaSchema:extra><pdfaSchema:property><rdf:Bag>' +
      '<rdf:li rdf:parseType="Resource"><pdfaProperty:name>a</pdfaProperty:name><pdfaProperty:valueType>' +
      'Closed Choice of Integer</pdfaProperty:valueType><pdfaProperty:category>External</pdfaProperty:category>' +
      '</rdf:li>' +
      '<rdf:li rdf:parseType="Resource"><pdfaProperty:name rdf:parseType="Resource"><pdfaProperty:x>1' +
      '</pdfaProperty:x></pdfaProperty:name><pdfaProperty:valueType>MyType</pdfaProperty:valueType>' +
      '<pdfaProperty:category>internal</pdfaProperty:category><pdfaProperty:description>d' +
      '</pdfaProperty:description></rdf:li>' +
      ExtProp('c', 'Dimensions') + ExtProp('d', 'Unknown Thing') + '</rdf:Bag></pdfaSchema:property>' +
      '<pdfaSchema:valueType><rdf:Seq><rdf:li rdf:parseType="Resource"><pdfaType:type>MyType</pdfaType:type>' +
      '<pdfaType:namespaceURI>urn:my#t</pdfaType:namespaceURI><pdfaType:prefix>t</pdfaType:prefix>' +
      '<pdfaType:description>d</pdfaType:description><pdfaType:field><rdf:Seq><rdf:li rdf:parseType="Resource">' +
      '<pdfaField:name>f</pdfaField:name><pdfaField:valueType>Bag Text</pdfaField:valueType>' +
      '<pdfaField:description>d</pdfaField:description></rdf:li><rdf:li rdf:parseType="Resource">' +
      '<f:name>g</f:name><pdfaField:valueType>Nope</pdfaField:valueType></rdf:li></rdf:Seq></pdfaType:field>' +
      '</rdf:li><rdf:li rdf:parseType="Resource"><pdfaType:field><rdf:Bag/></pdfaType:field></rdf:li></rdf:Seq>' +
      '</pdfaSchema:valueType></rdf:li>' +
      '<rdf:li rdf:parseType="Resource"><pdfaSchema:schema>S</pdfaSchema:schema><pdfaSchema:prefix>q' +
      '</pdfaSchema:prefix><pdfaSchema:valueType>none</pdfaSchema:valueType></rdf:li>' +
      '<rdf:li rdf:parseType="Resource"><pdfaSchema:schema>S</pdfaSchema:schema><pdfaSchema:namespaceURI>urn:z' +
      '</pdfaSchema:namespaceURI><pdfaSchema:prefix>z</pdfaSchema:prefix><pdfaSchema:property><rdf:Alt/>' +
      '</pdfaSchema:property></rdf:li>' +
      '</rdf:Seq></ext:schemas></rdf:Description>' + LF + XmpTail)], LF, FileId, LF);
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  Rules := TLandrixEInvoicePdfARuleCheck.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Check(Facts.Complete, 'complete: ' + Facts.Problems.Text);
      Rules.Check(Doc, Facts);
      DumpChecked(Pdf, 'TestPdfAExtension 1', Rules);
      CheckEqualsStr('6.6.2.3.2-1 6.6.2.3.3-1 6.6.2.3.3-2 6.6.2.3.3-3 6.6.2.3.3-4 6.6.2.3.3-5 6.6.2.3.3-6 ' +
        '6.6.2.3.3-7 6.6.2.3.3-8 6.6.2.3.3-9 6.6.2.3.3-10 6.6.2.3.3-11 6.6.2.3.3-12 6.6.2.3.3-13 6.6.2.3.3-14 ' +
        '6.6.2.3.3-15 6.6.2.3.3-16 6.6.2.3.3-17 6.6.2.3.3-18', FailedRules(Rules), 'failed rules');
      for R := par_6_6_2_3_2_1 to par_6_6_2_3_3_18 do
        CheckEquals(1, Rules.RuleResult(R).Failures, LandrixEInvoicePdfARuleId(R) + ' fails once: ' +
          Rules.RuleResult(R).Detail);
      CheckEquals(20, Rules.RuleResult(par_6_6_2_3_3_8).ObjNum, 'in the main packet');
    finally
      Doc.Free;
    end;
  finally
    Rules.Free;
    Facts.Free;
  end;

  { a further packet: schema urn:my knows MyType from the main packet;
    urn:x, which the main packet does not define, starts from all built-in
    types (Dimensions) }
  Pdf := BuildPdf(GoodHeader, [
    '1 0 obj' + LF + '<< /Type /Catalog /Pages 2 0 R /Metadata 20 0 R >>' + LF + 'endobj' + LF,
    '2 0 obj' + LF + '<< /Type /Pages /Kids [3 0 R] /Count 1 >>' + LF + 'endobj' + LF,
    '3 0 obj' + LF + '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Metadata 21 0 R >>' + LF + 'endobj' + LF,
    MetaObj(20, XmpHead + XmpPdfA3B + ExtDesc(ExtSchema('urn:my', ExtProp('a', 'Text'), ExtMyType)) + XmpTail),
    MetaObj(21, XmpHead + ExtDesc(ExtSchema('urn:my', ExtProp('b', 'MyType'), '') +
      ExtSchema('urn:x', ExtProp('c', 'Dimensions'), '')) + XmpTail)], LF, FileId, LF);
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  Rules := TLandrixEInvoicePdfARuleCheck.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Check(Facts.Complete, 'complete: ' + Facts.Problems.Text);
      Rules.Check(Doc, Facts);
      DumpChecked(Pdf, 'TestPdfAExtension 2', Rules);
      CheckEqualsStr('', FailedRules(Rules), 'failed rules');
      Check(Rules.RuleResult(par_6_6_2_3_3_8).Outcome = pro_Passed, '6.6.2.3.3-8 passed');
      Check(Rules.RuleResult(par_6_6_2_3_3_17).Outcome = pro_Passed, '6.6.2.3.3-17 passed');
    finally
      Doc.Free;
    end;
  finally
    Rules.Free;
    Facts.Free;
  end;
end;

{ A stream object with the data AData and more dictionary entries ADict. }
function StreamObj(ANum: Integer; const AData, ADict: AnsiString): AnsiString;
begin
  Result := IntToAnsi(ANum) + ' 0 obj' + LF + '<< /Length ' + IntToAnsi(Length(AData)) + ADict + ' >>' + LF + 'stream' +
    LF + AData + LF + 'endstream' + LF + 'endobj' + LF;
end;

{ A one-page document: more catalog entries ACatalog, the page's content
  AContent (stream 4 with the dictionary entries AContentDict), more page
  entries APage, the resources ARes and further objects AExtra (numbers from
  10 on). }
function CatalogPdf(const ACatalog, AContent, AContentDict, APage, ARes: AnsiString;
  const AExtra: array of AnsiString): AnsiString;
var
  Objs: array of AnsiString;
  I: Integer;
begin
  Objs := nil;
  SetLength(Objs, 4);
  Objs[0] := '1 0 obj' + LF + '<< /Type /Catalog /Pages 2 0 R ' + ACatalog + ' >>' + LF + 'endobj' + LF;
  Objs[1] := '2 0 obj' + LF + '<< /Type /Pages /Kids [3 0 R] /Count 1 >>' + LF + 'endobj' + LF;
  Objs[2] := '3 0 obj' + LF + '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R ' + APage +
    ' /Resources << ' + ARes + ' >> >>' + LF + 'endobj' + LF;
  Objs[3] := StreamObj(4, AContent, AContentDict);
  for I := 0 to Integer(High(AExtra)) do
    if AExtra[I] <> '' then
    begin
      SetLength(Objs, Length(Objs) + 1);
      Objs[High(Objs)] := AExtra[I];
    end;
  Result := BuildPdf(GoodHeader, Objs, LF, FileId, LF);
end;

{ CatalogPdf without more catalog entries. }
function ContentPdf(const AContent, AContentDict, APage, ARes: AnsiString; const AExtra: array of AnsiString): AnsiString;
begin
  Result := CatalogPdf('', AContent, AContentDict, APage, ARes, AExtra);
end;

function OutcomeText(AOutcome: TLandrixEInvoicePdfARuleOutcome): string;
const
  Names: array[TLandrixEInvoicePdfARuleOutcome] of string = ('not checked', 'passed', 'failed', 'incomplete');
begin
  Result := Names[AOutcome];
end;

var
  DumpDir: string = '';
  DumpRead: Boolean = False;
  DumpCount: Integer = 0;

{ The folder of -pdfa-dump=<folder> (tools/pdfcheck/test-oracle.py): every
  CheckOutcome writes its PDF there and a line to index.txt with the rule,
  the expected outcome, the message and the outcome of every rule. }
function PdfADumpDir: string;
var
  I: Integer;
begin
  if not DumpRead then
  begin
    DumpRead := True;
    for I := 1 to ParamCount do
      if Copy(ParamStr(I), 1, 11) = '-pdfa-dump=' then
      begin
        DumpDir := IncludeTrailingPathDelimiter(Copy(ParamStr(I), 12, MaxInt));
        ForceDirectories(DumpDir);
      end;
  end;
  Result := DumpDir;
end;

procedure DumpLine(const APdf: AnsiString; const ARule, AExpected, AMessage: string;
  ARules: TLandrixEInvoicePdfARuleCheck);
const
  Letters: array[TLandrixEInvoicePdfARuleOutcome] of string = ('n', 'p', 'f', 'i');
var
  Name, Line: string;
  F: TFileStream;
  Idx: TextFile;
  R: TLandrixEInvoicePdfARule;
begin
  Inc(DumpCount);
  Name := Format('%.5d.pdf', [DumpCount]);
  F := TFileStream.Create(PdfADumpDir + Name, fmCreate);
  try
    if Length(APdf) > 0 then
      F.WriteBuffer(APdf[1], Length(APdf));
  finally
    F.Free;
  end;
  Line := Name + #9 + ARule + #9 + AExpected + #9 +
    StringReplace(AMessage, #9, ' ', [rfReplaceAll]) + #9;
  for R := Low(TLandrixEInvoicePdfARule) to High(TLandrixEInvoicePdfARule) do
    Line := Line + LandrixEInvoicePdfARuleNumber(R) + '=' + Letters[ARules.RuleResult(R).Outcome] + ' ';
  if ARules.VeraMayStop then
    Line := Line + #9 + 'stop'
  else
    Line := Line + #9 + '-';
  AssignFile(Idx, PdfADumpDir + 'index.txt');
  if FileExists(PdfADumpDir + 'index.txt') then
    Append(Idx)
  else
    Rewrite(Idx);
  try
    WriteLn(Idx, Line);
  finally
    CloseFile(Idx);
  end;
end;

procedure DumpCase(const APdf: AnsiString; ARule: TLandrixEInvoicePdfARule;
  AExpected: TLandrixEInvoicePdfARuleOutcome; const AMessage: string; ARules: TLandrixEInvoicePdfARuleCheck);
begin
  DumpLine(APdf, LandrixEInvoicePdfARuleNumber(ARule), OutcomeText(AExpected), AMessage, ARules);
end;

procedure DumpChecked(const APdf: AnsiString; const AMessage: string; ARules: TLandrixEInvoicePdfARuleCheck);
begin
  if PdfADumpDir <> '' then
    DumpLine(APdf, '*', '-', AMessage, ARules);
end;

function OutcomeOfDump(const APdf: AnsiString; ARule: TLandrixEInvoicePdfARule;
  AExpected: TLandrixEInvoicePdfARuleOutcome; const AMessage: string; ADump: Boolean): TLandrixEInvoicePdfARuleOutcome;
var
  Facts: TLandrixEInvoicePdfSyntaxFacts;
  Doc: TLandrixEInvoicePdfDocument;
  Rules: TLandrixEInvoicePdfARuleCheck;
begin
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  Rules := TLandrixEInvoicePdfARuleCheck.Create;
  try
    Doc := LoadWithFacts(APdf, Facts);
    try
      Rules.Check(Doc, Facts);
      Result := Rules.RuleResult(ARule).Outcome;
      if ADump then
        DumpCase(APdf, ARule, AExpected, AMessage, Rules);
    finally
      Doc.Free;
    end;
  finally
    Rules.Free;
    Facts.Free;
  end;
end;

procedure CheckOutcome(const APdf: AnsiString; ARule: TLandrixEInvoicePdfARule;
  AExpected: TLandrixEInvoicePdfARuleOutcome; const AMessage: string);
begin
  CheckEqualsStr(OutcomeText(AExpected), OutcomeText(OutcomeOfDump(APdf, ARule, AExpected, AMessage,
    PdfADumpDir <> '')), AMessage);
end;

function Saves(ACount: Integer): AnsiString;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to ACount do
    Result := Result + 'q ';
end;

function Bytes3(ACount: Integer; A, B, C: AnsiChar): AnsiString;
var
  I: Integer;
begin
  Result := '';
  SetLength(Result, 3 * ACount);
  for I := 0 to ACount - 1 do
  begin
    Result[3 * I + 1] := A;
    Result[3 * I + 2] := B;
    Result[3 * I + 3] := C;
  end;
end;

function Bytes2(ACount: Integer; A, B: AnsiChar): AnsiString;
var
  I: Integer;
begin
  Result := '';
  SetLength(Result, 2 * ACount);
  for I := 0 to ACount - 1 do
  begin
    Result[2 * I + 1] := A;
    Result[2 * I + 2] := B;
  end;
end;

{ The content streams as veraPDF reads them: only the operands an operator
  passes on count, q nests per stream, inline image filters, the streams
  that are reached (forms with Do, patterns with scn, Type 3 glyphs with a
  text show, appearances), what makes a stream unread or not decided, file
  specifications in inline dictionaries and /AF /Name BDC. }
procedure TestPdfAContent;
const
  NoExtra: array[0..0] of AnsiString = ('');
var
  Form, Glyph, Pat: AnsiString;
begin
  { operands: w checks its last operand only }
  CheckOutcome(ContentPdf('2147483648 w', '', '', '', NoExtra), par_6_1_13_1, pro_Failed, 'w 2147483648');
  CheckOutcome(ContentPdf('2147483648 1 w', '', '', '', NoExtra), par_6_1_13_1, pro_Passed, 'w takes the last operand');
  CheckOutcome(ContentPdf('1 2147483648 Td', '', '', '', NoExtra), par_6_1_13_1, pro_Failed, 'Td vertical offset');
  CheckOutcome(ContentPdf('[1 2147483648] 0 d', '', '', '', NoExtra), par_6_1_13_1, pro_Failed, 'd dash array');
  CheckOutcome(ContentPdf('2147483648 0 0 RG', '', '', '', NoExtra), par_6_1_13_1, pro_Failed, 'RG colour values');
  CheckOutcome(ContentPdf('0 0 d1 2147483648 0 0 RG', '', '', '', NoExtra), par_6_1_13_1, pro_Passed,
    'colour operators off after d1');
  CheckOutcome(ContentPdf('- w', '', '', '', NoExtra), par_6_1_13_1, pro_Failed, '"-" is the smallest integer');
  CheckOutcome(ContentPdf('. w', '', '', '', NoExtra), par_6_1_13_2, pro_Failed, '"." is the largest real');
  CheckOutcome(ContentPdf('340400000000000000000000000000000000000.0 w', '', '', '', NoExtra), par_6_1_13_2,
    pro_Failed, 'real above the limit');
  CheckOutcome(ContentPdf('340300000000000000000000000000000000000.0 w', '', '', '', NoExtra), par_6_1_13_2,
    pro_Incomplete, 'real on the limit');
  CheckOutcome(ContentPdf('0.00000000000000000000000000000000000000001 w', '', '', '', NoExtra), par_6_1_13_5,
    pro_Failed, 'real too close to zero');
  CheckOutcome(ContentPdf('/F0 1 Tf <A Z 3> Tj', '', '', F0Res, NoExtra), par_6_1_6_1, pro_Failed, 'hex count 3');
  CheckOutcome(ContentPdf('/F0 1 Tf <A Z 3> Tj', '', '', F0Res, NoExtra), par_6_1_6_2, pro_Failed, 'hex Z');
  CheckOutcome(ContentPdf('<A Z 3> 1 w', '', '', '', NoExtra), par_6_1_6_2, pro_Passed, 'a hex string w drops');
  CheckOutcome(ContentPdf('/' + Repeated('n', 128) + ' BMC EMC', '', '', '', NoExtra), par_6_1_13_4, pro_Failed,
    'tag name of 128 bytes');
  CheckOutcome(ContentPdf('/F0 1 Tf (' + Repeated('a', 32768) + ') Tj', '', '', F0Res, NoExtra),
    par_6_1_13_3, pro_Failed,
    '32768 characters');
  CheckOutcome(ContentPdf('/F0 1 Tf (' + Bytes2(16384, AnsiChar($C3), AnsiChar($A9)) + ') Tj', '', '', F0Res, NoExtra),
    par_6_1_13_3, pro_Passed, '32768 bytes of 16384 characters');
  { q nesting: 29 saves fail; a form starts its own stack }
  CheckOutcome(ContentPdf(Saves(29), '', '', '', NoExtra), par_6_1_13_8, pro_Failed, '29 saves');
  CheckOutcome(ContentPdf(Saves(28) + 'Q ' + Saves(1), '', '', '', NoExtra), par_6_1_13_8, pro_Passed, '28 saves');
  Form := StreamObj(10, Saves(2), ' /Type /XObject /Subtype /Form /BBox [0 0 1 1]');
  CheckOutcome(ContentPdf(Saves(27) + '/X1 Do', '', '', '/XObject << /X1 10 0 R >>', [Form]), par_6_1_13_8,
    pro_Passed, '27 saves and a form with 2');
  Form := StreamObj(10, Saves(29), ' /Type /XObject /Subtype /Form /BBox [0 0 1 1]');
  CheckOutcome(ContentPdf('/X1 Do', '', '', '/XObject << /X1 10 0 R >>', [Form]), par_6_1_13_8, pro_Failed,
    'a form with 29 saves');
  CheckOutcome(ContentPdf('', '', '', '/XObject << /X1 10 0 R >>', [Form]), par_6_1_13_8, pro_Passed, 'an unused form');
  { tiling pattern selected with scn; Type 3 glyphs once text is shown;
    appearances of annotations }
  Pat := StreamObj(10, Saves(29), ' /PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 1 1] /XStep 1 /YStep 1 ' +
    '/Resources << >>');
  CheckOutcome(ContentPdf('/Pattern cs /P1 scn', '', '', '/Pattern << /P1 10 0 R >>', [Pat]), par_6_1_13_8,
    pro_Failed, 'a pattern selected');
  CheckOutcome(ContentPdf('', '', '', '/Pattern << /P1 10 0 R >>', [Pat]), par_6_1_13_8, pro_Passed,
    'a pattern not selected');
  Glyph := StreamObj(11, '0 0 d0 ' + Saves(29), '');
  CheckOutcome(ContentPdf('BT /F1 1 Tf ET', '', '', '/Font << /F1 10 0 R >>',
    ['10 0 obj' + LF + '<< /Type /Font /Subtype /Type3 /CharProcs << /a 11 0 R >> /FontBBox [0 0 1 1] ' +
    '/FontMatrix [1 0 0 1 0 0] /FirstChar 0 /LastChar 0 /Widths [1] >>' + LF + 'endobj' + LF, Glyph]), par_6_1_13_8,
    pro_Passed, 'a Type 3 font selected only');
  CheckOutcome(ContentPdf('BT /F1 1 Tf () Tj ET', '', '', '/Font << /F1 10 0 R >>',
    ['10 0 obj' + LF + '<< /Type /Font /Subtype /Type3 /CharProcs << /a 11 0 R >> /FontBBox [0 0 1 1] ' +
    '/FontMatrix [1 0 0 1 0 0] /FirstChar 0 /LastChar 0 /Widths [1] >>' + LF + 'endobj' + LF, Glyph]), par_6_1_13_8,
    pro_Failed, 'a Type 3 font showing text');
  CheckOutcome(ContentPdf('', '', '/Annots [10 0 R]', '',
    ['10 0 obj' + LF + '<< /Type /Annot /Subtype /Square /Rect [0 0 1 1] /F 4 /AP << /N 11 0 R /D << /Off 12 0 R >> >> >>' +
    LF + 'endobj' + LF, StreamObj(11, '', ''), StreamObj(12, Saves(29), '')]), par_6_1_13_8, pro_Failed,
    'a down appearance in a state dictionary');
  { inline images }
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS /G /BPC 8 /F /LZW ID x EI', '', '', '', NoExtra), par_6_1_10_1, pro_Failed,
    'inline image with LZW');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS /G /BPC 8 /F [/LZW 7] ID x EI', '', '', '', NoExtra), par_6_1_10_1,
    pro_Passed, 'a filter array with a number has no filters');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS /G /BPC 8 /F /AHx ID 78> EI', '', '', '', NoExtra), par_6_1_10_1,
    pro_Passed, 'ASCIIHex abbreviated');
  CheckOutcome(ContentPdf('0 0 d1 BI /W 1 /H 1 /BPC 1 /F /LZW ID x EI', '', '', '', NoExtra), par_6_1_10_1,
    pro_Passed, 'colour operators off: the image is not read');
  CheckOutcome(ContentPdf('0 0 d1 BI /W 1 /H 1 /BPC 1 /IM true /F /LZW ID x EI', '', '', '', NoExtra), par_6_1_10_1,
    pro_Failed, 'an image mask is read');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS /G /BPC 8 ID xEI EIx EI 2147483648 w', '', '', '', NoExtra), par_6_1_13_1,
    pro_Failed, 'EI only before white space and a known operator');
  { what veraPDF does not read }
  CheckOutcome(ContentPdf('2147483648 w [1 2', '', '', '', NoExtra), par_6_1_13_1, pro_Passed,
    'an unclosed array drops the stream');
  CheckOutcome(ContentPdf('2147483648 w ] 2147483648 w', '', '', '', NoExtra), par_6_1_13_1, pro_Failed,
    'a stray ] keeps what came before');
  CheckOutcome(ContentPdf('2147483648 w', ' /Filter /Foo', '', '', NoExtra), par_6_1_13_1, pro_Passed,
    'an unknown filter gives no data');
  CheckOutcome(ContentPdf('2147483648 w', ' /Filter /ASCIIHexDecode', '', '', NoExtra), par_6_1_13_1,
    pro_Incomplete, 'ASCIIHexDecode data with other characters: not decided');
  CheckOutcome(ContentPdf('2147483648 w', ' /Filter /FlateDecode', '', '', NoExtra), par_6_1_13_1, pro_Incomplete,
    'damaged Flate data: not decided');
  { file specifications in inline dictionaries: not the outer one }
  CheckOutcome(ContentPdf('/Span << /X << /Type /Filespec /EF << >> >> >> BDC EMC', '', '', '', NoExtra), par_6_8_2,
    pro_Failed, 'nested file specification without /F and /UF');
  CheckOutcome(ContentPdf('/Span << /X << /Type /Filespec /EF << >> >> >> BDC EMC', '', '', '', NoExtra), par_6_8_4,
    pro_Failed, 'nested file specification is direct');
  CheckOutcome(ContentPdf('/Span << /Type /Filespec /EF << >> >> BDC EMC', '', '', '', NoExtra), par_6_8_3, pro_Passed,
    'the outer dictionary is no file specification');
  { /AF /Name BDC associates, DP does not }
  CheckOutcome(ContentPdf('/AF /MC0 BDC EMC', '', '', '/Properties << /MC0 [10 0 R] >>',
    ['10 0 obj' + LF + '<< /Type /Filespec /F (m) /UF (m) /AFRelationship /Data >>' + LF + 'endobj' + LF]), par_6_8_4,
    pro_Passed, '/AF /MC0 BDC');
  CheckOutcome(ContentPdf('/AF /MC0 DP', '', '', '/Properties << /MC0 [10 0 R] >>',
    ['10 0 obj' + LF + '<< /Type /Filespec /F (m) /UF (m) /AFRelationship /Data >>' + LF + 'endobj' + LF]), par_6_8_4,
    pro_Failed, '/AF /MC0 DP');
  CheckOutcome(ContentPdf('/AF /MC0 BDC EMC', ' /Filter /ASCIIHexDecode', '', '/Properties << /MC0 [10 0 R] >>',
    ['10 0 obj' + LF + '<< /Type /Filespec /F (m) /UF (m) /AFRelationship /Data >>' + LF + 'endobj' + LF]), par_6_8_4,
    pro_Incomplete, 'a stream not read may associate');
  CheckOutcome(ContentPdf('', '', '/X << /AF [10 0 R] >>', '',
    ['10 0 obj' + LF + '<< /Type /Filespec /F (m) /UF (m) /AFRelationship /Data >>' + LF + 'endobj' + LF]), par_6_8_4,
    pro_Failed, 'the /AF of an arbitrary dictionary does not associate');
  CheckOutcome(ContentPdf('', '', '/AF [10 0 R]', '',
    ['10 0 obj' + LF + '<< /Type /Filespec /F (m) /UF (m) /AFRelationship /Data >>' + LF + 'endobj' + LF]), par_6_8_4,
    pro_Passed, 'the /AF of a page associates');
  CheckOutcome(ContentPdf('', '', '', '/XObject << /I 11 0 R >>',
    ['10 0 obj' + LF + '<< /Type /Filespec /F (m) /UF (m) /AFRelationship /Data >>' + LF + 'endobj' + LF,
    StreamObj(11, 'x', ' /Type /XObject /Subtype /Image /Width 1 /Height 1 /ColorSpace /DeviceGray ' +
    '/BitsPerComponent 8 /AF [10 0 R]')]), par_6_8_4, pro_Passed, 'the /AF of an unused image XObject associates');
  CheckOutcome(ContentPdf('', '', '/AF [10 1 R]', '',
    ['10 0 obj' + LF + '<< /Type /Filespec /F (m) /UF (m) /AFRelationship /Data >>' + LF + 'endobj' + LF]), par_6_8_4,
    pro_Failed, 'a reference with another generation does not associate');
end;

function ObjText(ANum: Integer; const ABody: AnsiString): AnsiString;
begin
  Result := IntToAnsi(ANum) + ' 0 obj' + LF + ABody + LF + 'endobj' + LF;
end;

{ A document whose pages object is APages (object 2) with the page APage
  (object 3) and further objects AExtra. }
function PagesPdf(const APages, APage: AnsiString; const AExtra: array of AnsiString): AnsiString;
var
  Objs: array of AnsiString;
  I: Integer;
begin
  Objs := nil;
  SetLength(Objs, 3);
  Objs[0] := ObjText(1, '<< /Type /Catalog /Pages 2 0 R >>');
  Objs[1] := ObjText(2, APages);
  Objs[2] := ObjText(3, APage);
  for I := 0 to Integer(High(AExtra)) do
  begin
    SetLength(Objs, Length(Objs) + 1);
    Objs[High(Objs)] := AExtra[I];
  end;
  Result := BuildPdf(GoodHeader, Objs, LF, FileId, LF);
end;

{ Review cases of the PDF/A rules as veraPDF 1.30.4 reads them: an empty
  Crypt parameter dictionary, dangling references in /PresSteps and
  /AlternatePresentations, a stream in /Annots, /F as a string, a fifth
  /Rect entry, boxes read by their first four entries, a /Count that does
  not match, a kid without /Type, a stale action generation, a duplicate
  name of an embedded file and a large appearance dictionary. }
{ 6.1.12-2 and the signature fields: veraPDF judges the signature values of
  the fields (not the signatures of /Perms) and stops on some /ByteRange
  values. }
procedure TestPdfASignatures;
const
  DocMdp = '/Perms << /DocMDP 10 0 R >> ';
  Form = '/AcroForm << /Fields [11 0 R] >>';
  Digest = '/Reference [ << /Type /SigRef /TransformMethod /DocMDP /DigestMethod /MD5 >> ]';
  Range = '/ByteRange [0 10 20 10] /Contents <00> ';
  Field = '<< /FT /Sig /T (s) /V 10 0 R >>';
begin
  CheckOutcome(CatalogPdf('/Perms << /DocMDP 10 0 R >>', '', '', '', '', [ObjText(10, '<< /Type /Sig ' + Range + Digest +
    ' >>')]), par_6_1_12_2, pro_Passed, 'the signatures of /Perms are not judged');
  CheckOutcome(CatalogPdf(DocMdp + Form, '', '', '', '', [ObjText(10, '<< /Type /Sig ' + Range + Digest + ' >>'),
    ObjText(11, Field)]), par_6_1_12_2, pro_Failed, 'a signature field value with /DigestMethod');
  CheckOutcome(CatalogPdf(Form, '', '', '', '', [ObjText(10, '<< /Type /Sig ' + Range + Digest + ' >>'),
    ObjText(11, Field)]), par_6_1_12_2, pro_Passed, 'without /DocMDP the signature values are not judged');
  CheckOutcome(CatalogPdf(DocMdp + Form, '', '', '', '', [ObjText(10, '<< /Type /Sig ' + Range +
    '/Reference [ 12 0 R ] >>'), ObjText(11, '<< /FT /Sig /T (p) /Kids [13 0 R] >>'),
    ObjText(12, '<< /DigestLocation [1 2] >>'), ObjText(13, '<< /T (c) /Parent 11 0 R /V 10 0 R >>')]),
    par_6_1_12_2, pro_Failed, 'a signature value of a kid that inherits /FT /Sig');
  CheckOutcome(CatalogPdf(DocMdp + '/AcroForm << /Fields [<< /FT /Sig /T (s) /V << /Type /Sig ' + Digest + ' >> >>] >>',
    '', '', '', '', [ObjText(10, '<< /Type /Sig >>')]), par_6_1_12_2, pro_Failed,
    'a direct signature value without /ByteRange is judged');
  CheckOutcome(CatalogPdf(Form, '', '', '', '', [ObjText(10, '<< /Type /Sig /Contents <00> >>'), ObjText(11, Field)]),
    par_6_1_12_2, pro_Incomplete, 'a signature value without /ByteRange makes veraPDF stop');
  CheckOutcome(CatalogPdf(Form, '', '', '', '', [ObjText(10, '<< /Type /Sig /ByteRange [0 10 20] >>'),
    ObjText(11, Field)]), par_6_1_12_2, pro_Incomplete, 'a /ByteRange of three numbers makes veraPDF stop');
  CheckOutcome(CatalogPdf(Form, '', '', '', '', [ObjText(10, '<< /Type /Sig /ByteRange [0 /a 20 10] >>'),
    ObjText(11, Field)]), par_6_1_12_2, pro_Incomplete, 'a /ByteRange with a name makes veraPDF stop');
  CheckOutcome(CatalogPdf(Form, '', '', '', '', [ObjText(10, '<< /Type /Sig /ByteRange 5 >>'),
    ObjText(11, Field)]), par_6_1_12_2, pro_Incomplete, 'a /ByteRange that is no array makes veraPDF stop');
  CheckOutcome(CatalogPdf('/AcroForm << /Fields [11 0 R] >>', '', '', '', '', [ObjText(10, '<< /Type /Sig /ByteRange ' +
    '[0 10 20 10 30 5] >>'), ObjText(11, '<< /FT /Sig /T (p) /Kids [12 0 R] >>'),
    ObjText(12, '<< /T (c) /Parent 11 0 R /V 13 0 R >>'), ObjText(13, '<< /Type /Sig /ByteRange [0 10.5 -20 10] >>')]),
    par_6_1_12_2, pro_Passed, 'a /ByteRange of six numbers or of reals is read');
  CheckOutcome(CatalogPdf(Form, '', '', '', '', [StreamObj(10, 'x', ''), ObjText(11, Field)]), par_6_1_12_2, pro_Passed,
    'a signature value that is a stream is read');
  CheckOutcome(CatalogPdf('/AcroForm << /Fields [<< /FT /Sig /T (s) /V << /Type /Sig >> >>] >>', '', '', '', '', []),
    par_6_1_12_2, pro_Passed, 'a direct signature value without /ByteRange is read');
  CheckOutcome(CatalogPdf('', '', '', '/Annots [11 0 R]', '', [ObjText(10, '<< /Type /Sig >>'), ObjText(11,
    '<< /Type /Annot /Subtype /Widget /F 4 /Rect [0 0 0 0] /FT /Sig /T (s) /V 10 0 R >>')]), par_6_1_12_2, pro_Passed,
    'a signature widget outside /AcroForm is not read as a field');
  { the field type comes from the /Parent chain, not from the walk }
  CheckOutcome(CatalogPdf('/AcroForm << /Fields [11 0 R] >>', '', '', '', '', [ObjText(10, '<< /Type /Sig >>'),
    ObjText(11, '<< /FT /Sig /T (a) /Kids [12 0 R] >>'), ObjText(12, '<< /T (c) /V 10 0 R >>')]), par_6_1_12_2,
    pro_Passed, 'a kid without /Parent has no field type');
  CheckOutcome(CatalogPdf('/AcroForm << /Fields [11 0 R] >>', '', '', '', '', [ObjText(10, '<< /Type /Sig >>'),
    ObjText(11, '<< /FT /Tx /T (a) /Kids [12 0 R] >>'), ObjText(13, '<< /FT /Sig /T (b) >>'),
    ObjText(12, '<< /T (c) /V 10 0 R /Parent 13 0 R >>')]), par_6_1_12_2, pro_Incomplete,
    'a signature type from /Parent outside the walk makes veraPDF stop');
  CheckOutcome(CatalogPdf('/AcroForm << /Fields [11 0 R] >>', '', '', '', '', [ObjText(10, '<< /Type /Sig >>'),
    ObjText(11, '<< /FT /Sig /T (a) /Kids [12 0 R] >>'), ObjText(13, '<< /FT /Tx /T (b) >>'),
    ObjText(12, '<< /T (c) /V 10 0 R /Parent 13 0 R >>')]), par_6_1_12_2, pro_Passed,
    'a kid whose /Parent is a text field is no signature field');
  CheckOutcome(CatalogPdf('/AcroForm << /Fields [11 0 R] >>', '', '', '', '', [ObjText(10, '<< /Type /Sig >>'),
    ObjText(11, '<< /T (a) /V 10 0 R /Parent << /FT /Sig >> >>')]), par_6_1_12_2, pro_Incomplete,
    'a direct /Parent with /FT /Sig makes veraPDF stop');
  CheckOutcome(CatalogPdf('/AcroForm << /Fields [11 0 R] >>', '', '', '', '', [ObjText(10, '<< /Type /Sig >>'),
    ObjText(11, '<< /T (a) /V 10 0 R /Parent 12 0 R >>'), ObjText(12, '<< /T (b) /Parent 11 0 R >>')]),
    par_6_1_12_2, pro_Incomplete, 'a /Parent loop without /FT makes veraPDF stop');
  CheckOutcome(CatalogPdf('/AcroForm << /Fields [11 0 R] >>', '', '', '', '', [ObjText(10, '<< /Type /Sig >>'),
    ObjText(11, '<< /T (a) /FT (Sig) /V 10 0 R /Parent 12 0 R >>'), ObjText(12, '<< /FT /Sig >>')]), par_6_1_12_2,
    pro_Passed, 'a field type that is a string counts as none, also for /Parent');
end;

{ Loops in name trees: veraPDF stops on one in the EmbeddedFiles tree only. }
procedure TestPdfANameTrees;
begin
  CheckOutcome(CatalogPdf('/Names << /EmbeddedFiles 10 0 R >>', '', '', '', '', [ObjText(10, '<< /Kids [10 0 R] >>')]),
    par_6_8_1, pro_Incomplete, 'an EmbeddedFiles node among its own kids makes veraPDF stop');
  CheckOutcome(CatalogPdf('/Names << /EmbeddedFiles 10 0 R >>', '', '', '', '', [ObjText(10, '<< /Kids [11 0 R] >>'),
    ObjText(11, '<< /Kids [10 0 R] /Limits [(a) (z)] >>')]), par_6_8_1, pro_Incomplete,
    'an EmbeddedFiles node below itself makes veraPDF stop');
  CheckOutcome(CatalogPdf('/Names << /Dests 10 0 R /JavaScript 10 0 R /AP 10 0 R >>', '', '', '', '',
    [ObjText(10, '<< /Kids [10 0 R] >>')]), par_6_1_12_1, pro_Passed, 'a loop in another name tree is read');
end;

{ veraPDF stops on an /Order array of optional content that holds itself. }
procedure TestPdfAOrderLoops;
begin
  CheckOutcome(CatalogPdf('/OCProperties << /OCGs [10 0 R] /D << /Name (cfg) /Order 11 0 R >> >>', '', '', '', '',
    [ObjText(10, '<< /Type /OCG /Name (g) >>'), ObjText(11, '[11 0 R]')]), par_6_9_3, pro_Incomplete,
    'an /Order array among its own entries makes veraPDF stop');
  CheckOutcome(CatalogPdf('/OCProperties << /D << /Name (cfg) /Order [12 0 R] >> >>', '', '', '', '',
    [ObjText(11, '[(a) 12 0 R]'), ObjText(12, '[[11 0 R]]')]), par_6_9_1, pro_Incomplete,
    'an /Order array below itself without /OCGs makes veraPDF stop');
  CheckOutcome(CatalogPdf('/OCProperties << /OCGs [10 0 R] /Configs [<< /Name (c) /Order 11 0 R >>] >>', '', '', '',
    '', [ObjText(10, '<< /Type /OCG /Name (g) >>'), ObjText(11, '[10 0 R 11 0 R]')]), par_6_9_3, pro_Incomplete,
    'an /Order loop in /Configs makes veraPDF stop');
  CheckOutcome(CatalogPdf('/OCProperties << /OCGs [10 0 R] /D << /Name (cfg) /Order [11 0 R 11 0 R [11 0 R]] >> >>',
    '', '', '', '', [ObjText(10, '<< /Type /OCG /Name (g) >>'), ObjText(11, '[10 0 R]')]), par_6_9_3, pro_Passed,
    'an /Order array listed twice is read');
end;

{ How veraPDF reads content streams: what it drops and what it keeps. }
procedure TestPdfAContentParse;
const
  Form = ' /Type /XObject /Subtype /Form /BBox [0 0 1 1]';
  Sh = '<< /ShadingType 2 /ColorSpace /DeviceGray /Coords [0 0 1 1] /Function << /FunctionType 2 /Domain [0 1] ' +
    '/C0 [0] /C1 [1] /N 1 >> >>';
begin
  CheckOutcome(ContentPdf('2147483648 w', ' /Filter /DCTDecode', '', '', []), par_6_1_13_1, pro_Passed,
    'a DCTDecode content stream gives no data');
  CheckOutcome(ContentPdf('2147483648 w', ' /Filter /Fl', '', '', []), par_6_1_13_1, pro_Passed,
    'the abbreviation /Fl does not decode a stream');
  CheckOutcome(ContentPdf('2147483648 w /Span << /K 1 BDC', '', '', '', []), par_6_1_13_1, pro_Incomplete,
    'an unclosed dictionary at the end is not decided');
  CheckOutcome(ContentPdf('1 w ] 2147483648 w', '', '', '', []), par_6_1_13_1, pro_Passed,
    'a stray ] ends the stream');
  CheckOutcome(ContentPdf('[1 0 R] 0 d 2147483648 w', '', '', '', []), par_6_1_13_1, pro_Incomplete,
    'a reference in an array is not decided');
  CheckOutcome(ContentPdf('[q] 0 d 2147483648 w', '', '', '', []), par_6_1_13_1, pro_Incomplete,
    'an operator in an array is not decided');
  CheckOutcome(ContentPdf('Ix 2147483648 w', '', '', '', []), par_6_1_13_1, pro_Incomplete,
    'a token starting with I is not decided');
  CheckOutcome(ContentPdf('[(a) 2147483648] 0 d', '', '', '', []), par_6_1_13_1, pro_Failed,
    'an integer after a string in an array');
  { where an operator ends }
  CheckOutcome(ContentPdf('2147483648 w> 1 w', '', '', '', []), par_6_1_13_1, pro_Passed, '> belongs to the operator');
  CheckOutcome(ContentPdf('2147483648 w%x' + LF + '1 w', '', '', '', []), par_6_1_13_1, pro_Passed,
    '% belongs to the operator');
  CheckOutcome(ContentPdf('2147483648 w[] 0 d', '', '', '', []), par_6_1_13_1, pro_Failed, '[ ends the operator');
  CheckOutcome(ContentPdf('2147483648 w<20> Tj', '', '', '', []), par_6_1_13_1, pro_Failed, '< ends the operator');
  CheckOutcome(ContentPdf('2147483648 w(a) Tj', '', '', '', []), par_6_1_13_1, pro_Failed, '( ends the operator');
  CheckOutcome(ContentPdf('2147483648 w/a 1 Tf', '', '', '', []), par_6_1_13_1, pro_Failed, '/ ends the operator');
  CheckOutcome(ContentPdf('2147483648 w1 w', '', '', '', []), par_6_1_13_1, pro_Failed, 'a digit ends the operator');
  CheckOutcome(ContentPdf('1 q2147483648 w', '', '', '', []), par_6_1_13_1, pro_Failed,
    'a digit ends an operator starting with q');
  CheckOutcome(ContentPdf('1 n2147483648 w', '', '', '', []), par_6_1_13_1, pro_Passed,
    'digits belong to a token starting with n');
  { operands before BI }
  CheckOutcome(ContentPdf('1 BI /W 1 /H 1 /CS /G /BPC 8 ID x EI', '', '', '', []), par_6_1_12_1, pro_Incomplete,
    'a number before BI makes veraPDF stop');
  CheckOutcome(ContentPdf('(a) BI /W 1 /H 1 /CS /G /BPC 8 ID x EI', '', '', '', []), par_6_1_12_1, pro_Incomplete,
    'a string before BI makes veraPDF stop');
  CheckOutcome(ContentPdf('1 << /A 1 >> BI /W 1 /H 1 /CS /G /BPC 8 ID x EI', '', '', '', []), par_6_1_12_1,
    pro_Incomplete, 'a number and a dictionary before BI make veraPDF stop');
  CheckOutcome(ContentPdf('<< /A 1 >> 1 BI /W 1 /H 1 /CS /G /BPC 8 ID x EI', '', '', '', []), par_6_1_12_1,
    pro_Passed, 'a dictionary first before BI');
  { array operands of cm m l c v y re Tm d1 }
  CheckOutcome(ContentPdf('1 0 0 1 0 [(a) 2147483648] cm', '', '', '', []), par_6_1_12_1, pro_Incomplete,
    'a string in an array operand of cm makes veraPDF stop');
  CheckOutcome(ContentPdf('[null] 0 1 1 re', '', '', '', []), par_6_1_12_1, pro_Incomplete,
    'null in an array operand of re makes veraPDF stop');
  CheckOutcome(ContentPdf('1 0 0 1 0 [2147483648] cm', '', '', '', []), par_6_1_13_1, pro_Failed,
    'a number in an array operand of cm');
  CheckOutcome(ContentPdf('[(a)] 0 d0', '', '', '', []), par_6_1_12_1, pro_Passed, 'an array operand of d0');
  CheckOutcome(ContentPdf('[(a)] w', '', '', '', []), par_6_1_12_1, pro_Passed, 'an array operand of w');
  { which entry of the form's resources counts }
  CheckOutcome(ContentPdf('/Fm Do', '', '', '/XObject << /Fm 10 0 R >> /Font << /F1 11 0 R >>',
    [StreamObj(10, 'BT /F1 12 Tf (a) Tj ET', Form + ' /Resources << /Font << /F1 12 0 R >> >>'),
    ObjText(11, '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>'),
    ObjText(12, '<< /Type /Font /Subtype /Foo /BaseFont /Courier >>')]), par_6_2_2_2, pro_Failed,
    'a font of an unknown subtype is no font');
  CheckOutcome(ContentPdf('/Fm Do', '', '', '/XObject << /Fm 10 0 R >> /Font << /F1 11 0 R >>',
    [StreamObj(10, 'BT /F1 12 Tf (a) Tj ET', Form + ' /Resources << /Font << /F1 12 0 R >> >>'),
    ObjText(11, '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>'),
    ObjText(12, '<< /Type /Font /Subtype /MMType1 /BaseFont /Courier >>')]), par_6_2_2_2, pro_Passed,
    'an MMType1 font');
  CheckOutcome(ContentPdf('/Fm Do', '', '', '/XObject << /Fm 10 0 R >> /ExtGState << /G << /CA 1 >> >>',
    [StreamObj(10, '/G gs', Form + ' /Resources << /ExtGState << /G 5 >> >>')]), par_6_2_2_2, pro_Passed,
    'any ExtGState entry counts');
  CheckOutcome(ContentPdf('/Fm Do', '', '', '/XObject << /Fm 10 0 R >> /Shading << /S ' + Sh + ' >>',
    [StreamObj(10, '/S sh', Form + ' /Resources << /Shading << /S 5 >> >>')]), par_6_2_2_2, pro_Passed,
    'any Shading entry counts');
  CheckOutcome(ContentPdf('/Fm Do', '', '', '/XObject << /Fm 10 0 R >> /Pattern << /P << /PatternType 2 /Shading ' +
    Sh + ' >> >>', [StreamObj(10, '/Pattern cs /P scn 0 0 1 1 re f', Form + ' /Resources << /Pattern << /P 5 >> >>')]),
    par_6_2_2_2, pro_Failed, 'a pattern entry that is no pattern');
  CheckOutcome(ContentPdf('/Fm Do', '', '', '/XObject << /Fm 10 0 R >> /Pattern << /P << /PatternType 2 /Shading ' +
    Sh + ' >> >>', [StreamObj(10, '/Pattern cs /P scn 0 0 1 1 re f', Form +
    ' /Resources << /Pattern << /P [/Pattern /DeviceRGB] >> >>')]), par_6_2_2_2, pro_Passed,
    'a pattern colour space as a pattern entry');
  { CalCMYK }
  CheckOutcome(ContentPdf('/CS cs 0 0 0 1 sc 0 0 1 1 re f', '', '', '/ColorSpace << /CS [/CalCMYK << >>] >>', []),
    par_6_2_4_3_3, pro_Failed, 'CalCMYK is DeviceCMYK');
  CheckOutcome(ContentPdf('/F Do', '', '', '/XObject << /F 10 0 R >>', [StreamObj(10, '/F Do 2147483648 w',
    ' /Type /XObject /Subtype /Form /BBox [0 0 1 1] /Resources << /XObject << /F 10 0 R >> >>')]), par_6_1_13_1,
    pro_Failed, 'a form that draws itself');
  { string lengths: UTF-16 code units of the bytes read as UTF-8; a literal
    string keeps only about its first 65535 bytes }
  CheckOutcome(CatalogPdf('', '', '', '', '', [ObjText(10, '(' + RepeatedText(#$F0#$9F#$98#$80, 16400) + ')')]),
    par_6_1_13_3, pro_Incomplete, '16400 characters of two code units each in a literal string');
  CheckOutcome(CatalogPdf('', '', '', '', '', [ObjText(10, '(' + RepeatedText(#$F0#$9F#$98#$80, 8200) + ')')]),
    par_6_1_13_3, pro_Passed, '8200 characters of two code units each');
  CheckOutcome(CatalogPdf('', '', '', '', '', [ObjText(10, '(' + RepeatedText(#$E4#$B8#$80, 33000) + ')')]),
    par_6_1_13_3, pro_Incomplete, 'where a literal string of 99000 bytes is cut short is not decided');
  CheckOutcome(CatalogPdf('', '', '', '', '', [ObjText(10, '<' + RepeatedText('E4B880', 33000) + '>')]),
    par_6_1_13_3, pro_Failed, 'a hexadecimal string of 99000 bytes is not cut short');
  CheckOutcome(CatalogPdf('', '', '', '', '', [ObjText(10, '<' + RepeatedText('F09F9880', 16400) + '>')]),
    par_6_1_13_3, pro_Failed, '16400 characters of two code units each');
  CheckOutcome(ContentPdf('<' + RepeatedText('E4B880', 33000) + '> Tj', '', '', '', []), par_6_1_13_3, pro_Failed,
    'a hexadecimal string of 99000 bytes in a content stream');
end;

{ The metadata packet with pdfaid:part APart. }
function PartXmp(const APart: AnsiString): AnsiString;
begin
  Result := XmpHead + '<rdf:Description rdf:about="" xmlns:pdfaid="http://www.aiim.org/pdfa/ns/id/">' +
    '<pdfaid:part>' + APart + '</pdfaid:part><pdfaid:conformance>B</pdfaid:conformance></rdf:Description>' + LF +
    XmpTail;
end;

{ The metadata packet of part 3 with AAttr in its xpacket header. }
function HeadXmp(const AAttr: AnsiString): AnsiString;
begin
  Result := '<?xpacket begin="" id="W5M0MpCehiHzreSzNTczkc9d" ' + AAttr + '?>' + LF +
    '<x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">' + LF +
    XmpPdfA3B + XmpTail;
end;

{ A packet with bytes in its xpacket header, the pdfaid description and ABody in rdf:RDF. }
function RdfXmp(const ABody: AnsiString): AnsiString;
begin
  Result := '<?xpacket begin="" id="W5M0MpCehiHzreSzNTczkc9d" bytes="1"?>' +
    '<x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">' +
    XmpPdfA3B + ABody + XmpTail;
end;

{ The RDF forms veraPDF rejects: a rejected packet fails 6.6.2.1-4 and has
  no xpacket header (6.6.2.1-2 passes although the header has bytes). }
procedure TestPdfARdfForms;
const
  Ns = 'xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:xmp="http://ns.adobe.com/xap/1.0/"';
  D = '<rdf:Description rdf:about="" ' + Ns + '>';
  E = '</rdf:Description>';

  procedure Rejected(const ABody: AnsiString; const AMessage: string);
  begin
    CheckOutcome(CatalogPdf('/Metadata 20 0 R', '', '', '', '', [MetaObj(20, RdfXmp(ABody))]),
      par_6_6_2_1_4, pro_Failed, AMessage);
  end;

begin
  CheckOutcome(CatalogPdf('/Metadata 20 0 R', '', '', '', '', [MetaObj(20, RdfXmp(D +
    '<xmp:CreatorTool>a</xmp:CreatorTool>' + E))]), par_6_6_2_1_2, pro_Failed, 'an accepted packet with bytes');
  Rejected('hello', 'text where a node element belongs');
  Rejected('<rdf:li>a</rdf:li>', 'rdf:li as a node element');
  Rejected('<dc:thing rdf:about="" ' + Ns + '/>', 'a typed node at the top');
  Rejected('<rdf:Description rdf:about="" rdf:ID="a" ' + Ns + '/>', 'rdf:about with rdf:ID');
  Rejected('<rdf:Description rdf:about="" rdf:li="a" ' + Ns + '/>', 'rdf:li as an attribute of a node element');
  Rejected(D + 'text' + E, 'text where a property element belongs');
  Rejected(D + '<rdf:Description>a</rdf:Description>' + E, 'rdf:Description as a property element');
  Rejected(D + '<xmp:CreatorTool rdf:parseType="Literal">a</xmp:CreatorTool>' + E, 'rdf:parseType Literal');
  Rejected(D + '<xmp:CreatorTool rdf:resource="x">a</xmp:CreatorTool>' + E, 'content with rdf:resource');
  Rejected(D + '<xmp:CreatorTool rdf:resource="x" rdf:nodeID="n"/>' + E, 'rdf:resource with rdf:nodeID');
  Rejected(D + '<xmp:CreatorTool rdf:about="x"/>' + E, 'rdf:about on an empty property element');
  Rejected(D + '<xmp:CreatorTool rdf:about="x">a</xmp:CreatorTool>' + E, 'rdf:about on a literal property element');
  Rejected(D + '<xmp:CreatorTool><rdf:Bag/><rdf:Bag/></xmp:CreatorTool>' + E,
    'two elements in a resource property element');
  Rejected(D + '<CreatorTool>a</CreatorTool>' + E, 'a property without a namespace');
  Rejected(D + '<xmp:CreatorTool>a</xmp:CreatorTool><xmp:CreatorTool>b</xmp:CreatorTool>' + E, 'a property twice');
  Rejected(D + '<rdf:li>a</rdf:li>' + E, 'rdf:li outside an array');
  Rejected(D + '<rdf:value>a</rdf:value>' + E, 'rdf:value outside a qualified value');
  Rejected(D + '<xmp:CreatorTool><thing/></xmp:CreatorTool>' + E, 'a typed node without a namespace');
end;

{ The ASCII text A as a string. }
function AsciiStr(const A: AnsiString): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(A) do
    Result := Result + Char(Ord(A[I]));
end;

{ Dates as veraPDF reads them in xmp:CreateDate (6.6.2.3.1-2). }
procedure TestPdfAXmpDates;

  procedure Date(const AValue: AnsiString; AExpected: TLandrixEInvoicePdfARuleOutcome);
  begin
    CheckOutcome(CatalogPdf('/Metadata 20 0 R', '', '', '', '', [MetaObj(20, XmpHead + XmpPdfA3B +
      '<rdf:Description rdf:about="" xmlns:xmp="http://ns.adobe.com/xap/1.0/"><xmp:CreateDate>' + AValue +
      '</xmp:CreateDate></rdf:Description>' + LF + XmpTail)]), par_6_6_2_3_1_2, AExpected, 'the date ' + AsciiStr(AValue));
  end;

begin
  Date('2020', pro_Passed);
  Date('2020-01', pro_Passed);
  Date('2020-01-01', pro_Passed);
  Date('2020-01-01T10', pro_Passed);
  Date('2020-01-01T10:00', pro_Passed);
  Date('2020-01-01T10:00+01', pro_Passed);
  Date('2020-01-01T10:00+01:00', pro_Passed);
  Date('2020-01-01T10:00:00Z', pro_Passed);
  Date('2020-01-01T10:00:00.123Z', pro_Passed);
  Date('2020-1-1', pro_Passed);
  Date('20200101', pro_Passed);
  Date('2020-13-01', pro_Passed);
  Date('2020-02-30', pro_Passed);
  Date('2020-01-01T25:00', pro_Passed);
  Date('2020-01-01T10:00:61', pro_Passed);
  Date(' 2020', pro_Failed);
  Date('2020-01-01T10:00Z', pro_Passed);
  Date('-2020', pro_Passed);
  Date('2020-01-01t10:00', pro_Failed);
  Date('2020-01-01T10:00:00,5Z', pro_Failed);
  Date('x', pro_Failed);
  Date('', pro_Passed);
  Date('2020-', pro_Failed);
  Date('2020-01-01T', pro_Failed);
  Date('2020T10:00', pro_Failed);
  Date('2020-01-01T10:00.5', pro_Failed);
  Date('2020-01-01x', pro_Failed);
end;

{ Extension schemas and property values as veraPDF reads them. }
procedure TestPdfAXmpSchemas;

  { a packet with the extension schemas ASchemas and the properties ABody of the namespace urn:my# (prefix p) }
  function Pdf(const ASchemas, ABody: AnsiString): AnsiString;
  begin
    Result := CatalogPdf('/Metadata 20 0 R', '', '', '', '', [MetaObj(20, XmpHead + XmpPdfA3B + ExtDesc(ASchemas) +
      '<rdf:Description rdf:about="" xmlns:p="urn:my#">' + ABody + '</rdf:Description>' + LF + XmpTail)]);
  end;

  { the value AValue of an extension property of the type AType }
  procedure V(const AType, AValue: AnsiString; AExpected: TLandrixEInvoicePdfARuleOutcome; const AMessage: string);
  begin
    CheckOutcome(Pdf(ExtSchema('urn:my#', ExtProp('a', AType), ''), '<p:a>' + AValue + '</p:a>'), par_6_6_2_3_1_2,
      AExpected, AMessage);
  end;

begin
  CheckOutcome(Pdf(ExtSchema('urn:my#', ExtProp('a', 'Integer'), '') + ExtSchema('urn:my#', ExtProp('b', 'Integer'), ''),
    '<p:a>1</p:a>'), par_6_6_2_3_1_1, pro_Failed, 'of two schemas of one namespace only the last counts');
  CheckOutcome(Pdf(ExtSchema('urn:my#', ExtProp('a', 'Integer'), '') + ExtSchema('urn:my#', ExtProp('b', 'Integer'), ''),
    '<p:b>1</p:b>'), par_6_6_2_3_1_1, pro_Passed, 'a property of the last schema of a namespace');
  CheckOutcome(Pdf(ExtSchema('urn:my#', ExtProp('a', 'Closed Choice of Integer'), ''), '<p:a>x</p:a>'),
    par_6_6_2_3_1_2, pro_Failed, 'a closed choice of integer is an integer');
  CheckOutcome(Pdf(ExtSchema('urn:my#', ExtProp('a', 'Open Choice of Integer'), ''), '<p:a>5</p:a>'),
    par_6_6_2_3_1_2, pro_Passed, 'an open choice of integer takes an integer');
  CheckOutcome(Pdf(ExtSchema('urn:my#', ExtProp('a', 'Seq Date'), ''), '<p:a><rdf:Seq><rdf:li>x</rdf:li></rdf:Seq></p:a>'),
    par_6_6_2_3_1_2, pro_Failed, 'a Seq Date item that is no date');
  CheckOutcome(Pdf(ExtSchema('urn:my#', ExtProp('a', 'seq Date'), ''),
    '<p:a><rdf:Seq><rdf:li>2020</rdf:li></rdf:Seq></p:a>'), par_6_6_2_3_1_2, pro_Passed, 'seq in lower case');
  CheckOutcome(Pdf(ExtSchema('urn:my#', ExtProp('a', 'bag Text'), ''), '<p:a>x</p:a>'), par_6_6_2_3_1_2, pro_Failed,
    'a simple value for a bag');
  CheckOutcome(Pdf(ExtSchema('urn:my#', ExtProp('a', 'INTEGER'), ''), '<p:a>x</p:a>'), par_6_6_2_3_1_2, pro_Failed,
    'a type name in upper case');
  CheckOutcome(Pdf(ExtSchema('urn:my#', ExtProp('a', 'Any'), ''), '<p:a rdf:parseType="Resource"><p:b>1</p:b></p:a>'),
    par_6_6_2_3_3_8, pro_Failed, 'Any is no value type of an extension property');
  CheckOutcome(Pdf(ExtSchema('urn:my#', ExtProp('a', 'XPath'), ''), '<p:a>((</p:a>'), par_6_6_2_3_1_2, pro_Incomplete,
    'an XPath value is not decided');
  CheckOutcome(Pdf(ExtSchema('urn:my#', ExtProp('a', 'Text'), ''), '<p:a rdf:parseType="Resource"><p:b>1</p:b></p:a>'),
    par_6_6_2_3_1_2, pro_Failed, 'a structure for a text');
  CheckOutcome(Pdf(ExtSchema('urn:my#', ExtProp('a', 'URI'), ''), '<p:a>a b c</p:a>'), par_6_6_2_3_1_2, pro_Passed,
    'a URI with spaces');
  CheckOutcome(CatalogPdf('/Metadata 20 0 R', '', '', '', '', [MetaObj(20, XmpHead + XmpPdfA3B +
    '<rdf:Description rdf:about="" ' + ExtNs + '><pdfaExtension:schemas><rdf:Seq>' +
    ExtSchema('urn:my#', ExtProp('a', 'Integer'), '') + '</rdf:Seq></pdfaExtension:schemas></rdf:Description>' + LF +
    XmpTail)]), par_6_6_2_3_3_1, pro_Failed, 'the schemas in a Seq');
  CheckOutcome(Pdf('<rdf:li rdf:parseType="Resource"><pdfaSchema:schema>S</pdfaSchema:schema><pdfaSchema:namespaceURI>' +
    '<rdf:Seq><rdf:li>urn:my#</rdf:li></rdf:Seq></pdfaSchema:namespaceURI><pdfaSchema:prefix>p</pdfaSchema:prefix>' +
    '<pdfaSchema:property><rdf:Seq>' + ExtProp('a', 'Integer') + '</rdf:Seq></pdfaSchema:property></rdf:li>',
    '<p:a>1</p:a>'), par_6_6_2_3_3_3, pro_Failed, 'a namespace URI that is an array');
  CheckOutcome(CatalogPdf('/Metadata 20 0 R', '', '', '', '', [MetaObj(20, '<?xpacket begin="" ' +
    'id="W5M0MpCehiHzreSzNTczkc9d"?><x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF ' +
    'xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#" foo="x">' + XmpPdfA3B + XmpTail)]), par_6_6_2_1_5,
    pro_Passed, 'an attribute of rdf:RDF');
  CheckOutcome(CatalogPdf('/Metadata 20 0 R', '', '', '', '', [MetaObj(20, XmpHead + XmpPdfA3B +
    '<rdf:Description rdf:about="">' + #$C2#$A0 + '</rdf:Description>' + XmpTail)]), par_6_6_2_1_5, pro_Failed,
    'a no-break space between elements');
  { a further packet (here of the page) is judged only with a valid main packet }
  CheckOutcome(CatalogPdf('/Metadata 20 0 R', '', '', '/Metadata 21 0 R', '', [MetaObj(20, XmpHead + XmpPdfA3B + XmpTail),
    MetaObj(21, HeadXmp('bytes="1"'))]), par_6_6_2_1_2, pro_Failed, 'a further packet with bytes');
  CheckOutcome(CatalogPdf('/Metadata 20 0 R', '', '', '/Metadata 21 0 R', '', [MetaObj(20, RdfXmp('hello')),
    MetaObj(21, HeadXmp('bytes="1"'))]), par_6_6_2_1_2, pro_Passed,
    'a further packet with bytes is not judged with a rejected main packet');
  CheckOutcome(CatalogPdf('/Metadata 20 0 R', '', '', '/Metadata 20 0 R', '', [MetaObj(20, HeadXmp('bytes="1"'))]),
    par_6_6_2_1_2, pro_Failed, 'the main packet as a further packet');
  { the basic types }
  V('Boolean', 'True', pro_Passed, 'a Boolean True');
  V('Boolean', 'true', pro_Failed, 'a Boolean true');
  V('Real', '-1.5', pro_Passed, 'a Real');
  V('Real', 'x', pro_Failed, 'a Real that is no number');
  V('Integer', '+5', pro_Passed, 'an Integer with a sign');
  V('Integer', '+-5', pro_Failed, 'an Integer with two signs');
  V('MIMEType', 'text/plain', pro_Passed, 'a MIMEType');
  V('MIMEType', 'text', pro_Failed, 'a MIMEType without a subtype');
  V('AgentName', 'x', pro_Passed, 'an AgentName');
  V('ProperName', 'x', pro_Passed, 'a ProperName');
  V('URL', 'x', pro_Passed, 'a URL');
  V('RenditionClass', 'x', pro_Passed, 'a RenditionClass');
  V('Rational', '1/2', pro_Passed, 'a Rational');
  V('GPSCoordinate', '10,20.5N', pro_Passed, 'a GPSCoordinate');
  V('GPSCoordinate', 'x', pro_Failed, 'a GPSCoordinate that is none');
  V('Lang Alt', '<rdf:Alt><rdf:li xml:lang="x-default">a</rdf:li></rdf:Alt>', pro_Passed, 'a Lang Alt');
  { type names and array forms }
  V('Closed Choice of Text', 'anything', pro_Passed, 'a closed choice of text takes any text');
  V('bag', 'x', pro_Failed, 'bag alone takes no simple value');
  V('bag', '<rdf:Bag><rdf:li>x</rdf:li></rdf:Bag>', pro_Passed, 'bag alone is a bag of text');
  V('seq', '<rdf:Seq><rdf:li>x</rdf:li></rdf:Seq>', pro_Passed, 'seq alone is a seq of text');
  V('alt', '<rdf:Alt><rdf:li>x</rdf:li></rdf:Alt>', pro_Passed, 'alt alone is an alt of text');
  V('', 'x', pro_Passed, 'an empty type name is text');
  V(' Integer ', '5', pro_Passed, 'a type name with spaces around');
  V('Bag Integer', '<rdf:Bag><rdf:li>1</rdf:li></rdf:Bag>', pro_Passed, 'a Bag Integer');
  V('Alt Text', '<rdf:Alt><rdf:li>a</rdf:li></rdf:Alt>', pro_Passed, 'an Alt Text');
  V('Bag Integer', '<rdf:Seq><rdf:li>1</rdf:li></rdf:Seq>', pro_Failed, 'a Seq for a Bag');
  V('Bag Closed Choice of Integer', '<rdf:Bag><rdf:li>1</rdf:li></rdf:Bag>', pro_Passed,
    'a bag of a closed choice of integer');
  V('Bag Closed Choice of Integer', '<rdf:Bag><rdf:li>x</rdf:li></rdf:Bag>', pro_Failed,
    'a bag of a closed choice of integer with an item that is no integer');
  { of two properties of one name the first counts }
  CheckOutcome(Pdf(ExtSchema('urn:my#', ExtProp('a', 'Text') + ExtProp('a', 'Integer'), ''), '<p:a>x</p:a>'),
    par_6_6_2_3_1_2, pro_Passed, 'of two properties of one name the first counts');
  CheckOutcome(Pdf(ExtSchema('urn:my#', ExtProp('a', 'Integer') + ExtProp('a', 'Text'), ''), '<p:a>x</p:a>'),
    par_6_6_2_3_1_2, pro_Failed, 'of two properties of one name not the second');
end;

{ Catalog entries and objects as veraPDF reads them. }
procedure TestPdfACatalogEntries;
const
  CatalogObj = '1 0 obj' + LF + '<< /Type /Catalog /Pages 2 0 R >>' + LF + 'endobj' + LF;
  Fs = '<< /Type /Filespec /F (a) /UF (a) /AFRelationship /Data >>';
  Img = ' /Type /XObject /Subtype /Image /Width 1 /Height 1 /ColorSpace /DeviceGray /BitsPerComponent 8';
begin
  { pdfaid:part: an optional sign and digits }
  CheckOutcome(CatalogPdf('/Metadata 20 0 R', '', '', '', '', [MetaObj(20, PartXmp('03'))]), par_6_6_4_2, pro_Passed,
    'pdfaid:part 03 is part 3');
  CheckOutcome(CatalogPdf('/Metadata 20 0 R', '', '', '', '', [MetaObj(20, PartXmp('+3'))]), par_6_6_4_2, pro_Passed,
    'pdfaid:part +3 is part 3');
  CheckOutcome(CatalogPdf('/Metadata 20 0 R', '', '', '', '', [MetaObj(20, PartXmp(' 3'))]), par_6_6_4_2, pro_Failed,
    'pdfaid:part with a space is no part');
  CheckOutcome(CatalogPdf('/Metadata 20 0 R', '', '', '', '', [MetaObj(20, PartXmp('3x'))]), par_6_6_4_2, pro_Failed,
    'pdfaid:part 3x is no part');
  { the metadata stream needs /Type /Metadata and /Subtype /XML }
  CheckOutcome(CatalogPdf('/Metadata 20 0 R', '', '', '', '', [StreamObj(20, XmpHead + XmpPdfA3B + XmpTail,
    ' /Subtype /XML')]), par_6_6_2_1_1, pro_Failed, 'a metadata stream without /Type');
  CheckOutcome(CatalogPdf('/Metadata 20 0 R', '', '', '', '', [StreamObj(20, XmpHead + XmpPdfA3B + XmpTail,
    ' /Type /Metadata')]), par_6_6_2_1_1, pro_Failed, 'a metadata stream without /Subtype');
  { a direct null counts as no entry }
  CheckOutcome(CatalogPdf('', '', '', '/Annots [10 0 R]', '', [ObjText(10, '<< /Type /Annot /Subtype /Text ' +
    '/Rect [0 0 1 1] /F null >>')]), par_6_3_2_1, pro_Failed, 'an annotation with /F null has no flags');
  { /Requirements: an array or a dictionary with a name /S }
  CheckOutcome(CatalogPdf('/Requirements []', '', '', '', '', []), par_6_11_1, pro_Failed, '/Requirements as an array');
  CheckOutcome(CatalogPdf('/Requirements << /S /Foo >>', '', '', '', '', []), par_6_11_1, pro_Failed,
    '/Requirements as a dictionary with /S');
  CheckOutcome(CatalogPdf('/Requirements << /Foo 1 >>', '', '', '', '', []), par_6_11_1, pro_Passed,
    '/Requirements as a dictionary without /S');
  CheckOutcome(CatalogPdf('/Requirements (x)', '', '', '', '', []), par_6_11_1, pro_Passed, '/Requirements as a string');
  { /Order names groups by their names }
  CheckOutcome(CatalogPdf('/OCProperties << /OCGs [10 0 R] /D << /Name (cfg) /Order [11 0 R] >> >>', '', '', '', '',
    [ObjText(10, '<< /Type /OCG /Name (A) >>'), ObjText(11, '<< /Type /OCG /Name (A) >>')]), par_6_9_3, pro_Passed,
    '/Order with another group of the same name');
  { the associated files of a soft mask are not reached }
  CheckOutcome(ContentPdf('/Im Do', '', '', '/XObject << /Im 10 0 R >>', [StreamObj(10, 'x', Img + ' /SMask 11 0 R'),
    StreamObj(11, 'x', Img + ' /AF [12 0 R]'), ObjText(12, Fs)]), par_6_8_4, pro_Failed,
    'the /AF of a soft mask associates nothing');
  { the catalog and the page tree }
  CheckOutcome(BuildPdf(GoodHeader, ['1 0 obj' + LF + '<< /Type /Catalog /Pages 7 0 R >>' + LF + 'endobj' + LF, Pages,
    PageObj], LF, FileId, LF), par_6_1_12_1, pro_Incomplete, 'a catalog whose /Pages is no object makes veraPDF stop');
  { /ID: the bytes of all its strings together }
  CheckOutcome(BuildPdf(GoodHeader, [CatalogObj, Pages, PageObj], LF, ' /ID [<> <00>]', LF), par_6_1_3_1, pro_Passed,
    'an /ID with one empty string');
  CheckOutcome(BuildPdf(GoodHeader, [CatalogObj, Pages, PageObj], LF, ' /ID [<> <>]', LF), par_6_1_3_1, pro_Failed,
    'an /ID of two empty strings');
  CheckOutcome(BuildPdf(GoodHeader, [CatalogObj, Pages, PageObj], LF, ' /ID [(a)]', LF), par_6_1_3_1, pro_Passed,
    'an /ID of one string');
  CheckOutcome(BuildPdf(GoodHeader, [CatalogObj, Pages, PageObj], LF, ' /ID [1 2]', LF), par_6_1_3_1, pro_Failed,
    'an /ID of numbers');
  CheckOutcome(BuildPdf(GoodHeader, [CatalogObj, Pages, PageObj], LF, ' /ID []', LF), par_6_1_3_1, pro_Failed,
    'an empty /ID');
  { configuration names compared after decoding: UTF-16BE, UTF-8 after its byte order mark, else PDFDocEncoding }
  CheckOutcome(CatalogPdf('/OCProperties << /OCGs [10 0 R] /D << /Name <FEFF0061> /Order [10 0 R] >> /Configs [' +
    '<< /Name (a) /Order [10 0 R] >>] >>', '', '', '', '', [ObjText(10, '<< /Type /OCG /Name (g) >>')]), par_6_9_2,
    pro_Failed, 'a UTF-16 name equal to a PDFDocEncoding one');
  CheckOutcome(CatalogPdf('/OCProperties << /OCGs [10 0 R] /D << /Name <EFBBBF61> /Order [10 0 R] >> /Configs [' +
    '<< /Name (a) /Order [10 0 R] >>] >>', '', '', '', '', [ObjText(10, '<< /Type /OCG /Name (g) >>')]), par_6_9_2,
    pro_Failed, 'a UTF-8 name equal to a PDFDocEncoding one');
  CheckOutcome(CatalogPdf('/OCProperties << /OCGs [10 0 R] /D << /Name <80> /Order [10 0 R] >> /Configs [' +
    '<< /Name <FEFF2022> /Order [10 0 R] >>] >>', '', '', '', '', [ObjText(10, '<< /Type /OCG /Name (g) >>')]),
    par_6_9_2, pro_Failed, 'the PDFDocEncoding bullet equal to U+2022');
  CheckOutcome(CatalogPdf('/OCProperties << /OCGs [10 0 R] /D << /Name <FEFFD800> /Order [10 0 R] >> /Configs [' +
    '<< /Name <FEFFFFFD> /Order [10 0 R] >>] >>', '', '', '', '', [ObjText(10, '<< /Type /OCG /Name (g) >>')]),
    par_6_9_2, pro_Failed, 'a lone high surrogate equal to U+FFFD');
  { where associated files are registered }
  CheckOutcome(CatalogPdf('/AF [10 0 R]', '', '', '', '', [ObjText(10, Fs)]), par_6_8_4, pro_Passed,
    'the /AF of the catalog');
  CheckOutcome(CatalogPdf('', '', '', '/Annots [11 0 R]', '', [ObjText(10, Fs), ObjText(11, '<< /Type /Annot ' +
    '/Subtype /Text /F 4 /Rect [0 0 1 1] /AF [10 0 R] >>')]), par_6_8_4, pro_Passed, 'the /AF of an annotation');
  CheckOutcome(CatalogPdf('', '', '', '/Annots [11 0 R]', '', [ObjText(10, Fs), ObjText(11, '<< /Type /Annot ' +
    '/Subtype /Square /F 4 /Rect [0 0 1 1] /AP << /N 12 0 R >> >>'), StreamObj(12, '', ' /Type /XObject ' +
    '/Subtype /Form /BBox [0 0 1 1] /AF [10 0 R]')]), par_6_8_4, pro_Passed, 'the /AF of an appearance stream');
  CheckOutcome(CatalogPdf('/StructTreeRoot 11 0 R /MarkInfo << /Marked true >>', '', '', '', '', [ObjText(10, Fs),
    ObjText(11, '<< /Type /StructTreeRoot /K [12 0 R] >>'), ObjText(12, '<< /Type /StructElem /S /P /P 11 0 R ' +
    '/AF [10 0 R] >>')]), par_6_8_4, pro_Passed, 'the /AF of a structure element');
  CheckOutcome(CatalogPdf('', '', '', '', '', [ObjText(10, '<< /Type /Filespec /AFRelationship /Data >>')]),
    par_6_8_4, pro_Failed, 'a file specification nothing refers to');
  { the xpacket header: name, optional white space, =, a quoted value, anywhere and case-sensitive }
  CheckOutcome(CatalogPdf('/Metadata 20 0 R', '', '', '', '', [MetaObj(20, HeadXmp('bytes = "1"'))]),
    par_6_6_2_1_2, pro_Failed, 'bytes with spaces around =');
  CheckOutcome(CatalogPdf('/Metadata 20 0 R', '', '', '', '', [MetaObj(20, HeadXmp('bytes' + LF + '=' + LF +
    '''1'''))]), par_6_6_2_1_2, pro_Failed, 'bytes with line ends and a single-quoted value');
  CheckOutcome(CatalogPdf('/Metadata 20 0 R', '', '', '', '', [MetaObj(20, HeadXmp('xbytes="1"'))]),
    par_6_6_2_1_2, pro_Failed, 'bytes as the end of another name');
  CheckOutcome(CatalogPdf('/Metadata 20 0 R', '', '', '', '', [MetaObj(20, HeadXmp('Bytes="1"'))]),
    par_6_6_2_1_2, pro_Passed, 'Bytes in other case');
  CheckOutcome(CatalogPdf('/Metadata 20 0 R', '', '', '', '', [MetaObj(20, HeadXmp('bytes=1'))]),
    par_6_6_2_1_2, pro_Passed, 'bytes without quotes');
  CheckOutcome(CatalogPdf('/Metadata 20 0 R', '', '', '', '', [MetaObj(20, '<?xpacket begin="" ' +
    'id="W5M0MpCehiHzreSzNTczkc9d" bytes="1"?><x:xmpmeta><rdf:RDF')]), par_6_6_2_1_2, pro_Incomplete,
    'a packet cut short is not decided');
end;

procedure TestPdfAReview;
const
  Annot = '<< /Type /Annot /Subtype /Text /Rect [0 0 10 10] /AP << /N 11 0 R >>';
var
  Ap: AnsiString;
  I: Integer;
begin
  CheckOutcome(ContentPdf('', ' /Filter /Crypt /DecodeParms << >>', '', '', []), par_6_1_7_2_1, pro_Failed,
    'Crypt with an empty parameter dictionary');
  CheckOutcome(ContentPdf('', ' /Filter /Crypt /DecodeParms << /Name /Identity >>', '', '', []), par_6_1_7_2_1,
    pro_Passed, 'Crypt Identity');
  CheckOutcome(ContentPdf('', '', '/PresSteps 99 0 R', '', []), par_6_10_2, pro_Failed,
    '/PresSteps to no object');
  CheckOutcome(ContentPdf('', '', '/PresSteps 10 0 R', '', [ObjText(10, 'null')]), par_6_10_2, pro_Passed,
    '/PresSteps to a null object');
  CheckOutcome(CatalogPdf('/Names << /AlternatePresentations 99 0 R >>', '', '', '', '', []), par_6_10_1, pro_Failed,
    '/AlternatePresentations to no object');
  CheckOutcome(ContentPdf('', '', '/Annots [10 0 R]', '',
    [StreamObj(10, '', ' /Type /XObject /Subtype /Form /BBox [0 0 1 1]')]), par_6_3_1_1, pro_Passed,
    'a stream in /Annots is no annotation');
  CheckOutcome(ContentPdf('', '', '/Annots [10 0 R]', '', [ObjText(10, Annot + ' /F (abcd) >>'),
    StreamObj(11, '', ' /BBox [0 0 1 1]')]), par_6_3_2_1, pro_Passed, '/F (abcd) is 4');
  CheckOutcome(ContentPdf('', '', '/Annots [10 0 R]', '', [ObjText(10, Annot + ' /F (abcd) >>'),
    StreamObj(11, '', ' /BBox [0 0 1 1]')]), par_6_3_2_2, pro_Passed, '/F (abcd) is Print');
  CheckOutcome(ContentPdf('', '', '/Annots [10 0 R]', '',
    [ObjText(10, '<< /Type /Annot /Subtype /Text /Rect [0 0 0 0 (a)] /F 4 >>')]), par_6_3_3_1, pro_Passed,
    'a fifth /Rect entry that is a string');
  CheckOutcome(ContentPdf('', '', '/Annots [10 0 R]', '',
    [ObjText(10, '<< /Type /Annot /Subtype /Text /Rect [0 0 (a) 0] /F 4 >>')]), par_6_3_3_1, pro_Failed,
    'a string in /Rect counts its length: (a) is 1 wide');
  CheckOutcome(ContentPdf('', '', '/Annots [10 0 R]', '',
    [ObjText(10, '<< /Type /Annot /Subtype /Text /Rect [0 0 0 0 ()] /F 4 >>')]), par_6_3_3_1, pro_Passed,
    'an empty string in /Rect is 0');
  CheckOutcome(ContentPdf('', '', '/Annots [10 0 R]', '',
    [ObjText(10, '<< /Type /Annot /Subtype /Text /Rect [0 0 0 0 /Bad] /F 4 >>')]), par_6_3_3_1, pro_Failed,
    'a name in /Rect makes it no rectangle');
  CheckOutcome(ContentPdf('', '', '/CropBox [0 0 2]', '', []), par_6_1_13_11, pro_Failed,
    'a box of three entries');
  CheckOutcome(ContentPdf('', '', '/CropBox [0 0 612 792 (a)]', '', []), par_6_1_13_11, pro_Passed,
    'a fifth box entry is not read');
  CheckOutcome(ContentPdf('', '', '/CropBox [0 0 612 /Foo]', '', []), par_6_1_13_11, pro_Failed,
    'a box entry that is no number is 0');
  CheckOutcome(ContentPdf('', '', '/CropBox [10 0 R 0 11 100]', '', [ObjText(10, '10')]), par_6_1_13_11, pro_Passed,
    'a reference in a box is 0');
  CheckOutcome(ContentPdf('', ' /Filter /Crypt /DecodeParms 10 0 R', '', '', [ObjText(10, '<< >>')]), par_6_1_7_2_1,
    pro_Passed, 'an indirect Crypt parameter dictionary is none');
  CheckOutcome(ContentPdf('', ' /Filter [/Crypt] /DecodeParms << >>', '', '', []), par_6_1_7_2_1, pro_Failed,
    'one filter in an array with a direct parameter dictionary');

  { the page tree: veraPDF stops on /Count 0 }
  CheckOutcome(PagesPdf('<< /Type /Pages /Kids [3 0 R] /Count 0 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Annots [10 0 R] >>',
    [ObjText(10, Annot + ' >>'), StreamObj(11, '', ' /BBox [0 0 1 1]')]), par_6_3_2_1, pro_Incomplete,
    '/Count 0 makes veraPDF stop');
  CheckOutcome(PagesPdf('<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Annots [10 0 R] >>',
    [ObjText(10, Annot + ' >>'), StreamObj(11, '', ' /BBox [0 0 1 1]')]), par_6_3_2_1, pro_Failed,
    '/Count 1');
  CheckOutcome(PagesPdf('<< /Type /Pages /Kids [3 0 R] /Count 1 >>', '<< /Parent 2 0 R /MediaBox [0 0 2 2] >>', []),
    par_6_1_13_11, pro_Incomplete, 'a kid without /Type makes veraPDF stop');
  CheckOutcome(PagesPdf('<< /Type /Pages /Kids [3 0 R] /Count 1 >>', '<< /Type /Foo /Parent 2 0 R ' +
    '/MediaBox [0 0 612 792] >>', []), par_6_6_2_1_1, pro_Incomplete, 'a kid of another type makes veraPDF stop');
  CheckOutcome(PagesPdf('<< /Type /Pages /Kids [3 0 R] >>', '<< /Type /Page /Parent 2 0 R ' +
    '/MediaBox [0 0 612 792] >>', []), par_6_6_2_1_1, pro_Incomplete, 'a root without /Count makes veraPDF stop');
  CheckOutcome(PagesPdf('<< /Type /Pages /Kids [3 0 R] /Count 2 >>', '<< /Type /Page /Parent 2 0 R ' +
    '/MediaBox [0 0 612 792] >>', []), par_6_6_2_1_1, pro_Incomplete,
    'a /Count above the pages makes veraPDF stop');
  CheckOutcome(PagesPdf('<< /Type /Pages /Kids [3 0 R 9 0 R] /Count 1 >>', '<< /Type /Page /Parent 2 0 R ' +
    '/MediaBox [0 0 612 792] >>', []), par_6_6_2_1_1, pro_Incomplete,
    'a kid that is no object makes veraPDF stop');
  CheckOutcome(PagesPdf('<< /Type /Pages /Kids [3 0 R 2 0 R] /Count 1 >>', '<< /Type /Page /Parent 2 0 R ' +
    '/MediaBox [0 0 612 792] >>', []), par_6_6_2_1_1, pro_Incomplete,
    'a node among its own kids makes veraPDF stop');
  CheckOutcome(PagesPdf('<< /Type /Pages /Kids [3 0 R] /Count -1 >>', '<< /Type /Page /Parent 2 0 R ' +
    '/MediaBox [0 0 612 792] >>', []), par_6_6_2_1_1, pro_Failed, 'with a negative /Count veraPDF reads on');
  CheckOutcome(PagesPdf('<< /Type /Pages /Kids [3 0 R] /Count -4294967296 >>', '<< /Type /Page /Parent 2 0 R ' +
    '/MediaBox [0 0 612 792] >>', []), par_6_6_2_1_1, pro_Incomplete,
    'a /Count whose low 32 bits are 0 makes veraPDF stop');
  CheckOutcome(PagesPdf('<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 3 >>', '<< /Type /Page /Parent 2 0 R ' +
    '/MediaBox [0 0 612 792] >>', [ObjText(4, '<< /Type /Pages /Parent 2 0 R /Kids [5 0 R] /Count 2 >>'),
    ObjText(5, '<< /Type /Page /Parent 4 0 R /MediaBox [0 0 612 792] >>')]), par_6_6_2_1_1, pro_Incomplete,
    'a node /Count above its pages makes veraPDF stop');

  { an action whose object header carries another generation is no action
    veraPDF reads }
  CheckOutcome(CatalogPdf('/OpenAction 10 0 R', '', '', '', '',
    ['10 1 obj' + LF + '<< /S /Named /N /Print >>' + LF + 'endobj' + LF]), par_6_5_1_2, pro_Passed,
    'stale generation');
  CheckOutcome(CatalogPdf('/OpenAction 10 0 R', '', '', '', '', [ObjText(10, '<< /S /Named /N /Print >>')]),
    par_6_5_1_2, pro_Failed, 'named action Print');

  { of two values of one name the last counts }
  CheckOutcome(CatalogPdf('/Names << /EmbeddedFiles << /Names [(a) 10 0 R (a) 11 0 R] >> >> /AF [11 0 R]', '', '',
    '', '', [ObjText(10, '<< /F (a) /EF << /F 12 0 R >> >>'),
    ObjText(11, '<< /Type /Filespec /F (a) /UF (a) /AFRelationship /Data /EF << /F 12 0 R >> >>'),
    StreamObj(12, 'x', ' /Type /EmbeddedFile /Subtype /text#2Fxml')]), par_6_8_3, pro_Passed,
    'the superseded file specification is not judged');
  CheckOutcome(CatalogPdf('/Names << /EmbeddedFiles << /Names [(a) 11 0 R (a) 10 0 R] >> >> /AF [11 0 R]', '', '',
    '', '', [ObjText(10, '<< /F (a) /EF << /F 12 0 R >> >>'),
    ObjText(11, '<< /Type /Filespec /F (a) /UF (a) /AFRelationship /Data /EF << /F 12 0 R >> >>'),
    StreamObj(12, 'x', ' /Type /EmbeddedFile /Subtype /text#2Fxml')]), par_6_8_3, pro_Failed,
    'the last value of a name is judged');
  CheckOutcome(CatalogPdf('/Names << /EmbeddedFiles << /Names [(a) 10 0 R <FEFF0061> 11 0 R] >> >> /AF [11 0 R]',
    '', '', '', '', [ObjText(10, '<< /F (a) /EF << /F 12 0 R >> >>'),
    ObjText(11, '<< /Type /Filespec /F (a) /UF (a) /AFRelationship /Data /EF << /F 12 0 R >> >>'),
    StreamObj(12, 'x', ' /Type /EmbeddedFile /Subtype /text#2Fxml')]), par_6_8_3, pro_Passed,
    'names compared as text');
  CheckOutcome(CatalogPdf('/Names << /EmbeddedFiles << /Names [(a) 10 0 R (a)] >> >>', '', '', '', '',
    [ObjText(10, '<< /F (a) /EF << /F 12 0 R >> >>'),
    StreamObj(12, 'x', ' /Type /EmbeddedFile /Subtype /text#2Fxml')]), par_6_8_3, pro_Passed,
    'a last key without a value replaces the earlier one');

  { a large appearance dictionary is not read key by key }
  Ap := '';
  for I := 1 to 100 do
    Ap := Ap + '/K' + IntToAnsi(I) + ' 11 0 R ';
  CheckOutcome(ContentPdf('', '', '/Annots [10 0 R]', '',
    [ObjText(10, '<< /Type /Annot /Subtype /Text /F 4 /Rect [0 0 10 10] /AP << ' + Ap + '>> >>'),
    StreamObj(11, '', ' /BBox [0 0 1 1]')]), par_6_3_3_2, pro_Incomplete, '100 appearance keys');
end;

{ Rounds 60 and 61 of the reviews: B tokens, ExtGState streams, default
  spaces of forms, named device spaces, one-element arrays, generations on
  every hop, the tree parent's resources, /AF visits, repeated keys in
  resources, large dictionaries, page tree types and integer keys. }
procedure TestPdfAContent4;
const
  NoExtra: array[0..0] of AnsiString = ('');
var
  Pat, Glyph, Font, Spec, Form29, Img, Pdf, Keys: AnsiString;
  I: Integer;
begin
  Spec := ObjText(10, '<< /Type /Filespec /F (m) /UF (m) /AFRelationship /Data >>');
  Form29 := StreamObj(13, Saves(29), ' /Type /XObject /Subtype /Form /BBox [0 0 1 1]');
  Img := ObjText(12, '<< /Type /XObject /Subtype /Image /AF [10 0 R] >>');
  CheckOutcome(ContentPdf('B2147483648 w', '', '', '', NoExtra), par_6_1_13_1, pro_Passed,
    'a token starting with B is one operator');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS /G /BPC 8 ID x EI BX1 2147483648 w EI', '', '', '', NoExtra),
    par_6_1_13_1, pro_Passed, 'BX1 after EI rejects that EI');
  Glyph := StreamObj(11, '0 0 d0 ' + Saves(29), '');
  Font := ObjText(10, '<< /Type /Font /Subtype /Type3 /CharProcs << /a 11 0 R >> /FontBBox [0 0 1 1] ' +
    '/FontMatrix [1 0 0 1 0 0] /FirstChar 0 /LastChar 0 /Widths [1] >>');
  CheckOutcome(ContentPdf('BT /G gs () Tj ET', '', '', '/ExtGState << /G 12 0 R >>',
    [Font, Glyph, StreamObj(12, 'x', ' /Font [10 0 R 1]')]), par_6_1_13_8, pro_Failed, 'an ExtGState stream');
  Pat := StreamObj(10, Saves(29), ' /PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 1 1] /XStep 1 /YStep 1 ' +
    '/Resources << >>');
  CheckOutcome(ContentPdf('/F Do', '', '', '/ColorSpace << /DefaultGray /Pattern >> /Pattern << /P1 10 0 R >> ' +
    '/XObject << /F 12 0 R >>', [Pat, StreamObj(12, '/P1 scn', ' /Type /XObject /Subtype /Form /BBox [0 0 1 1]')]),
    par_6_1_13_8, pro_Failed, 'a form inherits the initial pattern space');
  CheckOutcome(ContentPdf('/F Do', '', '', '/ColorSpace << /DefaultGray /Pattern >> /Pattern << /P1 10 0 R >> ' +
    '/XObject << /F 12 0 R >>', [Pat, StreamObj(12, '0 g /P1 scn', ' /Type /XObject /Subtype /Form /BBox [0 0 1 1]')]),
    par_6_1_13_8, pro_Passed, 'g in a form without resources has no default');
  CheckOutcome(ContentPdf('/C cs /P1 scn', '', '', '/ColorSpace << /C /DeviceGray /DefaultGray /Pattern >> ' +
    '/Pattern << /P1 10 0 R >>', [Pat]), par_6_1_13_8, pro_Failed, 'a named device space has its default');
  CheckOutcome(ContentPdf('/F Do', '', '', '/ColorSpace << /C /Pattern >> /Pattern << /P1 10 0 R >> ' +
    '/XObject << /F 12 0 R >>', [Pat, StreamObj(12, '/C cs /P1 scn', ' /Type /XObject /Subtype /Form /BBox [0 0 1 1] ' +
    '/Resources << /ColorSpace << /C [/CalGray] >> >>')]), par_6_1_13_8, pro_Failed,
    '[/CalGray] gives no space: the page''s counts');
  CheckOutcome(ContentPdf('/F Do', '', '', '/XObject 12 0 R', [ObjText(12, '14 1 R'), ObjText(14, '<< /F 13 0 R >>'),
    Form29]), par_6_1_13_8, pro_Passed, 'the generation of a second hop');
  { resources come from the parent in the tree, not from /Parent }
  Pdf := BuildPdf(GoodHeader, [
    ObjText(1, '<< /Type /Catalog /Pages 2 0 R >>'),
    ObjText(2, '<< /Type /Pages /Kids [3 0 R] /Count 1 /Resources << /XObject << /I 12 0 R >> >> >>'),
    ObjText(3, '<< /Type /Page /Parent 4 0 R /MediaBox [0 0 612 792] >>'),
    ObjText(4, '<< /Type /Pages /Kids [] /Count 0 >>'), Spec, Img], LF, FileId, LF);
  CheckOutcome(Pdf, par_6_8_4, pro_Passed, 'resources of the tree parent');
  CheckOutcome(ContentPdf('', '', '', '/XObject << /A 12 1 R /B 12 0 R >>', [Spec, Img]), par_6_8_4, pro_Passed,
    'a stale reference does not hide the object');
  CheckOutcome(ContentPdf('', '', '', '/XObject << /I 12 0 R /I null >>', [Spec, Img]), par_6_8_4, pro_Failed,
    'an XObject entry removed by null');
  Keys := '';
  for I := 1 to 1001 do
    Keys := Keys + '/K' + IntToAnsi(I) + ' 0 ';
  CheckOutcome(ContentPdf('', '', '/X << ' + Keys + '/Z 2147483648 /Z 0 >>', '', NoExtra), par_6_1_13_1, pro_Passed,
    'a replaced value in a large dictionary');
  { a /Pages node without /Kids is no page }
  Pdf := BuildPdf(GoodHeader, [
    ObjText(1, '<< /Type /Catalog /Pages 2 0 R >>'),
    ObjText(2, '<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 1 >>'),
    ObjText(3, '<< /Type /Pages /Parent 2 0 R /Count 0 /Contents 7 0 R >>'),
    ObjText(4, '<< /Type /Pages /Parent 2 0 R /Kids [5 0 R] /Count 1 >>'),
    ObjText(5, '<< /Type /Page /Parent 4 0 R /MediaBox [0 0 612 792] >>'),
    StreamObj(7, '2147483648 w', '')], LF, FileId, LF);
  CheckOutcome(Pdf, par_6_1_13_1, pro_Passed, 'a /Pages node without /Kids');
  { /Count read as veraPDF reads an integer }
  Pdf := BuildPdf(GoodHeader, [
    ObjText(1, '<< /Type /Catalog /Pages 2 0 R >>'),
    ObjText(2, '<< /Type /Pages /Kids [4 0 R] /Count 2 >>'),
    ObjText(4, '<< /Type /Pages /Parent 2 0 R /Kids [5 0 R 6 0 R] /Count 2.9 >>'),
    ObjText(5, '<< /Type /Page /Parent 4 0 R /MediaBox [0 0 612 792] >>'),
    ObjText(6, '<< /Type /Page /Parent 4 0 R /MediaBox [0 0 612 792] /Contents 7 0 R >>'),
    StreamObj(7, '2147483648 w', '')], LF, FileId, LF);
  CheckOutcome(Pdf, par_6_1_13_1, pro_Failed, '/Count 2.9 counts 2');
  CheckOutcome(ContentPdf('', '', '', '/Pattern << /P 14 0 R >>', [Spec, Img,
    ObjText(14, '<< /PatternType (x) /Resources << /XObject << /I 12 0 R >> >> >>')]), par_6_8_4, pro_Passed,
    'a pattern type (x) is 1');
end;

{ Round 61 of the reviews: a null at the growth of a dictionary, colour
  space names through the resources, defaults where the name was found,
  one-element pattern arrays, narrowing to 32 bits, the page tree root,
  pages beyond /Count, a missing /Count of an empty node. }
procedure TestPdfAContent5;
var
  Pat, Spec, Form29, Pdf: AnsiString;
begin
  Spec := ObjText(10, '<< /Type /Filespec /F (m) /UF (m) /AFRelationship /Data >>');
  Form29 := StreamObj(13, Saves(29), ' /Type /XObject /Subtype /Form /BBox [0 0 1 1]');
  CheckOutcome(ContentPdf('/Z Do', '', '', '/XObject << /A 0 /B 0 /C 0 /D 0 /E 0 /F 0 /G 0 /Z null /Z 13 0 R >>',
    [Form29]), par_6_1_13_8, pro_Failed, 'a key again after null at the growth of the table');
  CheckOutcome(ContentPdf('/Z Do', '', '', '/XObject << /A 0 /B 0 /C 0 /D 0 /E 0 /F 0 /G 0 /Z null /C 13 0 R ' +
    '/C null /Z 13 0 R >>', [Form29]), par_6_1_13_8, pro_Failed, 'tombstones and the table');
  Pat := StreamObj(11, Saves(29), ' /PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 1 1] /XStep 1 /YStep 1 ' +
    '/Resources << >>');
  CheckOutcome(ContentPdf('/F Do', '', '', '/ColorSpace << /C /DeviceGray /DefaultGray /Pattern >> ' +
    '/Pattern << /P1 11 0 R >> /XObject << /F 12 0 R >>', [Pat, StreamObj(12, '/C cs /P1 scn',
    ' /Type /XObject /Subtype /Form /BBox [0 0 1 1]')]), par_6_1_13_8, pro_Failed,
    'the default of the resources the name was found in');
  CheckOutcome(ContentPdf('0 g /P1 scn', '', '', '/ColorSpace << /DeviceGray /Pattern >> /Pattern << /P1 11 0 R >>',
    [Pat]), par_6_1_13_8, pro_Failed, 'g looks up /DeviceGray in the resources');
  CheckOutcome(ContentPdf('/Pattern cs /P1 scn', '', '', '/ColorSpace << /Pattern /DeviceRGB >> ' +
    '/Pattern << /P1 11 0 R >>', [Pat]), par_6_1_13_8, pro_Passed, 'a resource named /Pattern');
  CheckOutcome(ContentPdf('/Pattern cs /P1 scn', '', '', '/ColorSpace << /DefaultGray /Alias /Alias /Pattern >> ' +
    '/Pattern << /P1 11 0 R >>', [Pat]), par_6_1_13_8, pro_Failed, 'an alias');
  CheckOutcome(ContentPdf('/P1 scn', '', '', '/ColorSpace << /DefaultGray /Alias /Alias /Pattern >> ' +
    '/Pattern << /P1 11 0 R >>', [Pat]), par_6_1_13_8, pro_Failed, 'a default through an alias');
  CheckOutcome(ContentPdf('/Pattern cs /P1 scn', '', '', '/Pattern << /P1 [11 0 R] >>', [Pat]), par_6_1_13_8,
    pro_Failed, 'a one-element pattern array');
  CheckOutcome(ContentPdf('/Pattern cs /P1 scn', '', '', '/Pattern << /P1 11 0 R >>',
    [StreamObj(11, Saves(29), ' /PatternType 4294967297 /PaintType 1 /TilingType 1 /BBox [0 0 1 1] /XStep 1 ' +
    '/YStep 1 /Resources << >>')]), par_6_1_13_8, pro_Failed, 'the pattern type as an int');
  { the root is a node whatever its /Type }
  Pdf := BuildPdf(GoodHeader, [
    ObjText(1, '<< /Type /Catalog /Pages 2 0 R >>'),
    ObjText(2, '<< /Type /Page /Kids [3 0 R] /Count 1 >>'),
    ObjText(3, '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 7 0 R >>'),
    StreamObj(7, '2147483648 w', '')], LF, FileId, LF);
  CheckOutcome(Pdf, par_6_1_13_1, pro_Failed, 'a root with /Type /Page');
  { a page beyond /Count may be no page for veraPDF }
  Pdf := BuildPdf(GoodHeader, [
    ObjText(1, '<< /Type /Catalog /Pages 2 0 R >>'),
    ObjText(2, '<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 1 >>'),
    ObjText(3, '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] >>'),
    ObjText(4, '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /AF [10 0 R] >>'), Spec], LF, FileId, LF);
  CheckOutcome(Pdf, par_6_8_4, pro_Incomplete, 'an association beyond /Count');
  { an empty node without /Count counts 0 }
  Pdf := BuildPdf(GoodHeader, [
    ObjText(1, '<< /Type /Catalog /Pages 2 0 R >>'),
    ObjText(2, '<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 1 >>'),
    ObjText(3, '<< /Type /Pages /Parent 2 0 R /Kids [] >>'),
    ObjText(4, '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 7 0 R >>'),
    StreamObj(7, '2147483648 w', '')], LF, FileId, LF);
  CheckOutcome(Pdf, par_6_1_13_1, pro_Failed, 'an empty node without /Count');
end;

{ The limits against hostile content: q beyond the kept levels still
  counts, a dictionary operand with too many keys leaves the stream
  undecided. }
procedure TestPdfAContent10;
const
  NoExtra: array[0..0] of AnsiString = ('');
var
  Keys: AnsiString;
  I: Integer;
begin
  CheckOutcome(ContentPdf(Saves(1001), '', '', '', NoExtra), par_6_1_13_8, pro_Failed, '1001 saves');
  CheckOutcome(ContentPdf(Saves(1001) + 'Q ', '', '', '', NoExtra), par_6_1_13_8, pro_Incomplete,
    'a Q back from beyond the kept levels');
  Keys := '';
  for I := 1 to 100 do
    Keys := Keys + '/K' + IntToAnsi(I) + ' 0 ';
  CheckOutcome(ContentPdf('/Span << ' + Keys + '>> BDC EMC 2147483648 w', '', '', '', NoExtra), par_6_1_13_1,
    pro_Failed, '100 keys');
  CheckOutcome(ContentPdf('/Span << ' + Keys + '/K0 0 >> BDC EMC 2147483648 w', '', '', '', NoExtra), par_6_1_13_1,
    pro_Incomplete, '101 keys: not decided');
end;

{ Round 65 of the reviews: uncoloured tiling patterns, tiling patterns in
  colour space positions, a pattern resource with an underlying space. }
procedure TestPdfAContent9;
var
  Pat, P1: AnsiString;
begin
  Pat := StreamObj(11, Saves(29), ' /PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 1 1] /XStep 1 /YStep 1 ' +
    '/Resources << >>');
  CheckOutcome(ContentPdf('/Pattern cs /PU scn /PC scn', '', '', '/Pattern << /PU 12 0 R /PC 13 0 R >>',
    [StreamObj(12, 'q Q', ' /PatternType 1 /PaintType 2 /TilingType 1 /BBox [0 0 1 1] /XStep 1 /YStep 1'),
    StreamObj(13, '99999999999 g', ' /PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 1 1] /XStep 1 /YStep 1')]),
    par_6_1_13_1, pro_Incomplete, 'an uncoloured pattern turns colour off for all');
  CheckOutcome(ContentPdf('/CS1 cs', '', '', '/ColorSpace << /CS1 11 0 R >>', [Pat]), par_6_1_13_8, pro_Incomplete,
    'a tiling pattern as a colour space');
  P1 := StreamObj(12, '/P2 scn', ' /PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 1 1] /XStep 1 /YStep 1 ' +
    '/Resources << >>');
  CheckOutcome(ContentPdf('/Pattern cs /PA scn /P1 scn', '', '', '/ColorSpace << /DefaultGray /Pattern >> ' +
    '/Pattern << /PA [/Pattern /DeviceRGB] /P1 12 0 R /P2 11 0 R >>', [Pat, P1]), par_6_1_13_8, pro_Incomplete,
    'a pattern resource with an underlying space');
  CheckOutcome(ContentPdf('/Pattern cs /P1 scn', '', '', '/Pattern << /P1 11 0 R >>', [Pat]), par_6_1_13_8,
    pro_Failed, 'a tiling pattern only as a pattern');
end;

{ Stage D1 of 6.2: undefined operators, graphics states, halftones,
  rendering intents, images, masks, forms, PostScript XObjects and blend
  modes, on the objects veraPDF builds from the content it reads. }
procedure TestPdfAGraphics;
const
  NoExtra: array[0..0] of AnsiString = ('');
var
  Ht1, Img, Form, Annot: AnsiString;
begin
  { 6.2.2-1 }
  CheckOutcome(ContentPdf('q Unknown Q', '', '', '', NoExtra), par_6_2_2_1, pro_Failed, 'an undefined operator');
  CheckOutcome(ContentPdf('BX Unknown EX', '', '', '', NoExtra), par_6_2_2_1, pro_Failed, 'BX does not excuse it');
  CheckOutcome(ContentPdf('true false null q Q', '', '', '', NoExtra), par_6_2_2_1, pro_Passed,
    'true, false and null are operands');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS /G /BPC 8 ID x EI EI Q', '', '', '', NoExtra), par_6_2_2_1, pro_Failed,
    'EI before EI ends the image, the second is undefined');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS /G /BPC 8 /L 11.0 ID xEI /Bad ri EI Q', '', '', '', NoExtra),
    par_6_2_6_1, pro_Passed, 'an inline /L 11.0 counts as 11');
  CheckOutcome(ContentPdf('/F Do', '', '', '/XObject << /F 10 0 R >>',
    [StreamObj(10, 'Unknown', ' /Type /XObject /Subtype /Form /BBox [0 0 1 1]')]), par_6_2_2_1, pro_Failed,
    'an undefined operator in a form');
  CheckOutcome(ContentPdf('q Q', '', '', '', [StreamObj(10, 'Unknown', '')]), par_6_2_2_1, pro_Passed,
    'a stream nothing reaches');

  { 6.2.5-1 to -3 }
  CheckOutcome(ContentPdf('/G gs', '', '', '/ExtGState << /G << /TR 10 0 R >> >>', [ObjText(10, 'null')]),
    par_6_2_5_1, pro_Failed, '/TR referring to null is there');
  CheckOutcome(ContentPdf('q Q', '', '', '/ExtGState << /G << /TR /Identity >> >>', NoExtra), par_6_2_5_1,
    pro_Passed, 'an ExtGState no gs selects');
  CheckOutcome(ContentPdf('/G gs', '', '', '/ExtGState << /G << /TR null >> >>', NoExtra), par_6_2_5_1, pro_Passed,
    'a direct null is no key');
  CheckOutcome(ContentPdf('/G gs', '', '', '/ExtGState << /G << /TR2 /Default >> >>', NoExtra), par_6_2_5_2,
    pro_Passed, '/TR2 /Default');
  CheckOutcome(ContentPdf('/G gs', '', '', '/ExtGState << /G << /TR2 (Default) >> >>', NoExtra), par_6_2_5_2,
    pro_Failed, '/TR2 as a string');
  CheckOutcome(ContentPdf('/G gs', '', '', '/ExtGState << /G << /HTP [0 1] >> >>', NoExtra), par_6_2_5_3, pro_Failed,
    '/HTP');

  { 6.2.5-4 to -6 }
  CheckOutcome(ContentPdf('/G gs', '', '', '/ExtGState << /G << /HT /Default >> >>', NoExtra), par_6_2_5_4,
    pro_Passed, '/HT /Default');
  CheckOutcome(ContentPdf('/G gs', '', '', '/ExtGState << /G << /HT /Bogus >> >>', NoExtra), par_6_2_5_4, pro_Failed,
    'a halftone name has no type');
  CheckOutcome(ContentPdf('/G gs', '', '', '/ExtGState << /G << /HT /Bogus >> >>', NoExtra), par_6_2_5_5, pro_Failed,
    'a halftone name is its name');
  CheckOutcome(ContentPdf('/G gs', '', '', '/ExtGState << /G << /HT << /HalftoneType 1.9 >> >> >>', NoExtra),
    par_6_2_5_4, pro_Passed, 'HalftoneType 1.9 reads as 1');
  CheckOutcome(ContentPdf('/G gs', '', '', '/ExtGState << /G << /HT << /HalftoneType 6 >> >> >>', NoExtra),
    par_6_2_5_4, pro_Failed, 'HalftoneType 6');
  CheckOutcome(ContentPdf('/G gs', '', '', '/ExtGState << /G << /HT << /HalftoneType 1 /HalftoneName /N >> >> >>',
    NoExtra), par_6_2_5_5, pro_Passed, 'a /HalftoneName name is none');
  CheckOutcome(ContentPdf('/G gs', '', '', '/ExtGState << /G << /HT << /HalftoneType 1 /HalftoneName () >> >> >>',
    NoExtra), par_6_2_5_5, pro_Failed, 'an empty /HalftoneName string');
  CheckOutcome(ContentPdf('/G gs', '', '', '/ExtGState << /G << /HT << /HalftoneType 1 /TransferFunction /Identity ' +
    '>> >> >>', NoExtra), par_6_2_5_6, pro_Failed, 'a transfer function at the top level');
  CheckOutcome(ContentPdf('/G gs', '', '', '/ExtGState << /G << /HT << /HalftoneType 1 /TransferFunction () >> >> >>',
    NoExtra), par_6_2_5_6, pro_Failed, 'an empty transfer function is one');
  CheckOutcome(ContentPdf('/G gs', '', '', '/ExtGState << /G << /HT << /HalftoneType 5 /Default << /HalftoneType 1 ' +
    '/TransferFunction /Identity >> /Cyan << /HalftoneType 1 >> /Spot << /HalftoneType 1 /TransferFunction /Identity ' +
    '>> >> >> >>', NoExtra), par_6_2_5_6, pro_Passed, 'Type 5 with the colorants as required');
  CheckOutcome(ContentPdf('/G gs', '', '', '/ExtGState << /G << /HT << /HalftoneType 5 /Red << /HalftoneType 1 >> ' +
    '>> >> >>', NoExtra), par_6_2_5_6, pro_Failed, 'a spot colorant without transfer function');
  Ht1 := ObjText(10, '<< /HalftoneType 1 >>');
  CheckOutcome(ContentPdf('/G gs', '', '', '/ExtGState << /G << /HT << /HalftoneType 5 /Spot 10 0 R >> >> >>', [Ht1]),
    par_6_2_5_6, pro_Failed, 'an indirect halftone met only as a spot colorant');
  CheckOutcome(ContentPdf('/G gs', '', '', '/ExtGState << /G << /HT << /HalftoneType 5 /Default 10 0 R /Spot 10 0 R ' +
    '>> >> >>', [Ht1]), par_6_2_5_6, pro_Incomplete, 'veraPDF checks a shared halftone once');
  CheckOutcome(ContentPdf('/G gs', '', '', '/ExtGState << /G << /HT << /HalftoneType 5 /Spot 10 0 R >> >> >>',
    [Ht1, ObjText(11, '<< /HT 10 0 R >>')]), par_6_2_5_6, pro_Incomplete, 'the same halftone at the top level');

  { 6.2.6-1 }
  CheckOutcome(ContentPdf('/Custom ri', '', '', '', NoExtra), par_6_2_6_1, pro_Failed, 'ri /Custom');
  CheckOutcome(ContentPdf('/Perceptual ri', '', '', '', NoExtra), par_6_2_6_1, pro_Passed, 'ri /Perceptual');
  CheckOutcome(ContentPdf('/Bad# ri', '', '', '', NoExtra), par_6_2_6_1, pro_Incomplete,
    'veraPDF reads a name ending in # past its end');
  CheckOutcome(ContentPdf('0 0 0 0 1 1 d1 /Custom ri', '', '', '', NoExtra), par_6_2_6_1, pro_Passed,
    'ri after d1 is not built');
  CheckOutcome(ContentPdf('0 0 0 0 1 1 d1 /G gs', '', '', '/ExtGState << /G << /RI /Custom >> >>', NoExtra),
    par_6_2_6_1, pro_Failed, 'an ExtGState /RI after d1');
  CheckOutcome(ContentPdf('/G gs', '', '', '/ExtGState << /G << /RI (Custom) >> >>', NoExtra), par_6_2_6_1,
    pro_Passed, 'a string /RI is no intent');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS /G /BPC 8 /Intent /Custom ID x EI', '', '', '', NoExtra), par_6_2_6_1,
    pro_Failed, 'an inline image intent');

  { 6.2.10-1 }
  CheckOutcome(ContentPdf('/G gs', '', '', '/ExtGState << /G << /BM /Custom >> >>', NoExtra), par_6_2_10_1,
    pro_Failed, '/BM /Custom');
  CheckOutcome(ContentPdf('/G gs', '', '', '/ExtGState << /G << /BM [27 /Normal /Foo] >> >>', NoExtra),
    par_6_2_10_1, pro_Passed, 'the first name of an array counts');
  CheckOutcome(ContentPdf('/G gs', '', '', '/ExtGState << /G << /BM [27 /Foo /Normal] >> >>', NoExtra),
    par_6_2_10_1, pro_Failed, 'the first name of an array fails');

  { 6.2.8 }
  Img := ' /Type /XObject /Subtype /Image /Width 1 /Height 1 /ColorSpace /DeviceGray /BitsPerComponent 8';
  CheckOutcome(ContentPdf('/I Do', '', '', '/XObject << /I 10 0 R >>', [StreamObj(10, 'x', Img +
    ' /Alternates []')]), par_6_2_8_1, pro_Failed, '/Alternates');
  CheckOutcome(ContentPdf('/I Do', '', '', '/XObject << /I 10 0 R >>', [StreamObj(10, 'x', Img + ' /OPI 11 0 R')]),
    par_6_2_8_2, pro_Failed, '/OPI');
  CheckOutcome(ContentPdf('/I Do', '', '', '/XObject << /I << /Subtype /Image /Interpolate true >> >>', NoExtra),
    par_6_2_8_3, pro_Failed, 'an image dictionary that is no stream');
  CheckOutcome(ContentPdf('q Q', '', '', '/XObject << /I 10 0 R >>', [StreamObj(10, 'x', Img +
    ' /Interpolate true')]), par_6_2_8_3, pro_Passed, 'an image no Do uses');
  CheckOutcome(ContentPdf('/I Do', '', '', '/XObject << /I 10 0 R >>', [StreamObj(10, 'x',
    ' /Subtype /Image /Width 1 /Height 1 /ImageMask true /BitsPerComponent 3')]), par_6_2_8_4, pro_Failed,
    '/ImageMask true is no image mask for the rule');
  CheckOutcome(ContentPdf('/I Do', '', '', '/XObject << /I 10 0 R >>', [StreamObj(10, 'x', Img + ' /Mask 11 0 R'),
    StreamObj(11, 'x', ' /Subtype /Image /Width 1 /Height 1 /BitsPerComponent 8')]), par_6_2_8_5, pro_Failed,
    'a /Mask stream is an image mask');
  CheckOutcome(ContentPdf('/I Do', '', '', '/XObject << /I 10 0 R >>', [StreamObj(10, 'x', Img + ' /Mask 11 0 R'),
    StreamObj(11, 'x', ' /Subtype /Image /Width 1 /Height 1 /BitsPerComponent 3')]), par_6_2_8_4, pro_Passed,
    'an image mask is exempt from 6.2.8-4');
  CheckOutcome(ContentPdf('/I Do', '', '', '/XObject << /I 10 0 R >>', [StreamObj(10, 'x', Img + ' /SMask 11 0 R'),
    StreamObj(11, 'x', ' /Subtype /Image /Width 1 /Height 1 /BitsPerComponent 3')]), par_6_2_8_4, pro_Failed,
    'a soft mask is an image');
  CheckOutcome(ContentPdf('/I Do', '', '', '/XObject << /I 10 0 R >>', [StreamObj(10, 'x', Img +
    ' /BitsPerComponent (123)')]), par_6_2_8_4, pro_Failed, 'a string counts its bytes');
  CheckOutcome(ContentPdf('/I Do', '', '', '/XObject << /I 10 0 R >>', [StreamObj(10, 'x', Img +
    ' /Alternates [<< /Image 11 0 R >>]'), StreamObj(11, 'x', ' /Subtype /Image /Interpolate true')]), par_6_2_8_3,
    pro_Failed, 'an alternate image');
  CheckOutcome(ContentPdf('/I Do', '', '', '/XObject << /I 10 0 R >>', [StreamObj(10, 'x', Img +
    ' /Alternates [<< /DefaultForPrinting true >>]')]), par_6_2_8_3, pro_Incomplete,
    'an alternate without an image makes veraPDF throw');
  CheckOutcome(ContentPdf('/Custom ri', '', '', '', [StreamObj(10, 'x', Img + ' /Alternates [<< >>]')]), par_6_2_6_1,
    pro_Incomplete, 'an image not drawn with such an alternate leaves the content rules open');
  CheckOutcome(ContentPdf('/I Do', '', '', '/XObject << /I 10 0 R >>', [StreamObj(10, 'x', Img +
    ' /Alternates [<< >>]')]), par_6_2_8_1, pro_Incomplete, 'veraPDF throws and reports no /Alternates');
  CheckOutcome(ContentPdf('/I Do', '', '', '/XObject << /I 10 0 R >>', [StreamObj(10, 'x', Img +
    ' /Alternates [11 0 R]'), StreamObj(11, 'x', ' /Image 12 0 R')]), par_6_2_8_1, pro_Failed,
    'a stream in /Alternates is skipped');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS /G /BPC (123) ID x EI', '', '', '', NoExtra), par_6_2_8_4, pro_Failed,
    'an inline /BPC string of three bytes');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS /G /BPC (12345678) ID x EI', '', '', '', NoExtra), par_6_2_8_4,
    pro_Passed, 'an inline /BPC string of eight bytes');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS /G /BPC <~z~> ID x EI', '', '', '', NoExtra), par_6_2_8_4,
    pro_Incomplete, 'veraPDF decodes an ASCII85 string');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS /G /BPC 8 /I false /Interpolate true ID x EI', '', '', '', NoExtra),
    par_6_2_8_3, pro_Passed, '/I comes first');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS /G /BPC 3 ID x EI', '', '', '', NoExtra), par_6_2_8_4, pro_Failed,
    'an inline image with BPC 3');
  CheckOutcome(ContentPdf('0 0 0 0 1 1 d1 BI /W 1 /H 1 /CS /G /BPC 3 ID x EI', '', '', '', NoExtra), par_6_2_8_4,
    pro_Passed, 'no inline image after d1');
  CheckOutcome(ContentPdf('0 0 0 0 1 1 d1 BI /W 1 /H 1 /IM true /BPC 3 ID x EI', '', '', '', NoExtra), par_6_2_8_4,
    pro_Failed, 'an inline image mask after d1');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS /G /BPC 8 /Subtype /PS ID x EI', '', '', '', NoExtra), par_6_2_9_3,
    pro_Passed, 'an inline image has no subtype for veraPDF');

  { 6.2.9 }
  Form := ' /Type /XObject /Subtype /Form /BBox [0 0 1 1]';
  CheckOutcome(ContentPdf('/F Do', '', '', '/XObject << /F 10 0 R >>', [StreamObj(10, '', Form + ' /Subtype2 /PS')]),
    par_6_2_9_1, pro_Failed, '/Subtype2 /PS');
  CheckOutcome(ContentPdf('/F Do', '', '', '/XObject << /F 10 0 R >>', [StreamObj(10, '', Form + ' /Subtype2 (PS)')]),
    par_6_2_9_1, pro_Passed, '/Subtype2 as a string');
  CheckOutcome(ContentPdf('/F Do', '', '', '/XObject << /F 10 0 R >>', [StreamObj(10, '', Form + ' /PS 11 0 R')]),
    par_6_2_9_1, pro_Failed, '/PS');
  CheckOutcome(ContentPdf('/F Do', '', '', '/XObject << /F 10 0 R >>', [StreamObj(10, '', Form +
    ' /Ref << /F (x) /Page 0 >>')]), par_6_2_9_2, pro_Failed, 'a reference XObject');
  CheckOutcome(ContentPdf('/P Do', '', '', '/XObject << /P 10 0 R >>', [StreamObj(10, 'x',
    ' /Type /XObject /Subtype /PS')]), par_6_2_9_3, pro_Failed, 'a PostScript XObject');
  CheckOutcome(ContentPdf('q Q', '', '', '/XObject << /P 10 0 R >>', [StreamObj(10, 'x',
    ' /Type /XObject /Subtype /PS')]), par_6_2_9_3, pro_Passed, 'a PostScript XObject no Do uses');
  Annot := ObjText(10, '<< /Type /Annot /Subtype /Square /Rect [0 0 1 1] /F 4 /AP << /N 11 0 R >> >>');
  CheckOutcome(ContentPdf('', '', '/Annots [10 0 R]', '', [Annot, StreamObj(11, '', ' /Subtype /PS /Ref 12 0 R')]),
    par_6_2_9_3, pro_Failed, 'an appearance stream is a form, whatever its /Subtype');
  CheckOutcome(ContentPdf('', '', '/Annots [10 0 R]', '', [Annot, StreamObj(11, '', ' /Subtype /PS /Ref 12 0 R')]),
    par_6_2_9_2, pro_Failed, 'an appearance stream with /Ref');
  CheckOutcome(ContentPdf('', '', '/Annots [10 0 R]', '', [ObjText(10, '<< /Type /Annot /Subtype /Square ' +
    '/Rect [0 0 1 1] /F 4 /AP 12 0 R >>'), StreamObj(11, 'Unknown', ' /Subtype /Form /Ref 13 0 R'),
    StreamObj(12, '', ' /N 11 0 R')]), par_6_2_9_2, pro_Passed, 'an /AP that is a stream has no appearances');
end;

{ 128 bytes of an ICC profile header: the major version AMajor (byte 8), the
  device class AClass (bytes 12 to 15), the colour space ASpace (bytes 16 to
  19) and the signature acsp. }
function IccHead(const AClass, ASpace: AnsiString; AMajor: Integer): AnsiString;
var
  I: Integer;
begin
  Result := '';
  SetLength(Result, 128);
  for I := 1 to 128 do
    Result[I] := #0;
  Result[9] := AnsiChar(AMajor);
  for I := 1 to 4 do
  begin
    Result[12 + I] := AClass[I];
    Result[16 + I] := ASpace[I];
    Result[36 + I] := AnsiString('acsp')[I];
  end;
end;

{ AData as a zlib stream of one stored block; with ABreak the last byte of
  the Adler-32 check value is wrong. }
function ZlibStored(const AData: AnsiString; ABreak: Boolean): AnsiString;
var
  A, B: Cardinal;
  I, N: Integer;
begin
  N := Length(AData);
  A := 1;
  B := 0;
  for I := 1 to N do
  begin
    A := (A + Ord(AData[I])) mod 65521;
    B := (B + A) mod 65521;
  end;
  if ABreak then
    A := A xor 1;
  Result := AnsiString(#$78#$01#$01);
  Result := Result + AnsiChar(N and $FF);
  Result := Result + AnsiChar(N shr 8);
  Result := Result + AnsiChar((not N) and $FF);
  Result := Result + AnsiChar(((not N) shr 8) and $FF);
  Result := Result + AData;
  Result := Result + AnsiChar(B shr 8);
  Result := Result + AnsiChar(B and $FF);
  Result := Result + AnsiChar(A shr 8);
  Result := Result + AnsiChar(A and $FF);
end;

{ The filters of a content stream as veraPDF reads them: the content
  1 0 0 rg ... fails 6.2.4.3-2 (DeviceRGB without an output intent) where it
  is read and passes where the stream gives no data. }
procedure TestPdfAContentFilters;
const
  C = '1 0 0 rg 0 0 10 10 re f';
  NoExtra: array[0..0] of AnsiString = ('');
var
  Z, ZZ: AnsiString;

  procedure T(const AData, ADict: AnsiString; AExpected: TLandrixEInvoicePdfARuleOutcome; const AMessage: string);
  begin
    CheckOutcome(ContentPdf(AData, ADict, '', '', NoExtra), par_6_2_4_3_2, AExpected, AMessage);
  end;

  { 6.1.7.2-1 on a stream the catalog names, with the dictionary entries ADict }
  procedure U(const ADict: AnsiString; AExpected: TLandrixEInvoicePdfARuleOutcome; const AMessage: string);
  begin
    CheckOutcome(CatalogPdf('/Foo 11 0 R', '', '', '', '', [StreamObj(10, 'x', ADict),
      '11 0 obj' + LF + '<< /A 10 0 R >>' + LF + 'endobj' + LF]), par_6_1_7_2_1, AExpected, AMessage);
  end;

  procedure F(const AData, ADict: AnsiString; AExpected: TLandrixEInvoicePdfARuleOutcome; const AMessage: string);
  begin
    CheckOutcome(ContentPdf('/X0 Do', '', '', '/XObject << /X0 10 0 R >>',
      [StreamObj(10, AData, ' /Type /XObject /Subtype /Form /BBox [0 0 10 10]' + ADict)]), par_6_2_4_3_2, AExpected,
      AMessage);
  end;

begin
  Z := ZlibStored(C, False);
  ZZ := ZlibStored(Z, False);
  T(C, '', pro_Failed, 'content without a filter is read');
  T(Z, ' /Filter /FlateDecode', pro_Failed, 'FlateDecode content is read');
  { filters without a decoder here: no data as the last filter }
  T(C, ' /Filter /AHx', pro_Passed, 'the short form AHx on a stream gives no data');
  T(C, ' /Filter /A85', pro_Passed, 'the short form A85 on a stream gives no data');
  T(C, ' /Filter /LZW', pro_Passed, 'the short form LZW on a stream gives no data');
  T(C, ' /Filter /RL', pro_Passed, 'the short form RL on a stream gives no data');
  T(C, ' /Filter /CCF', pro_Passed, 'the short form CCF on a stream gives no data');
  T(C, ' /Filter /CCITTFaxDecode', pro_Passed, 'CCITTFaxDecode content gives no data');
  T(C, ' /Filter /JBIG2Decode', pro_Passed, 'JBIG2Decode content gives no data');
  T(C, ' /Filter /JPXDecode', pro_Passed, 'JPXDecode content gives no data');
  T(Z, ' /Filter [/FlateDecode /JPXDecode]', pro_Passed, 'JPXDecode as the last filter gives no data');
  T(Z, ' /Filter [/FlateDecode /Foo]', pro_Passed, 'an unknown last filter gives no data');
  { before another filter they pass the bytes on }
  T(Z, ' /Filter [/Foo /FlateDecode]', pro_Failed, 'an unknown filter before FlateDecode passes the bytes on');
  T(Z, ' /Filter [/JPXDecode /FlateDecode]', pro_Failed, 'JPXDecode before FlateDecode passes the bytes on');
  T(Z, ' /Filter [/DCTDecode /FlateDecode]', pro_Failed, 'DCTDecode before FlateDecode passes the bytes on');
  T(Z, ' /Filter [/Foo /FlateDecode] /DecodeParms [<< /Predictor 12 >> null]', pro_Failed,
    'decode parameters of an unknown filter');
  T(Z, ' /Filter [/AHx /FlateDecode]', pro_Failed, 'the short form AHx before FlateDecode passes the bytes on');
  T(Z, ' /Filter [/CCF /FlateDecode]', pro_Failed, 'the short form CCF before FlateDecode passes the bytes on');
  T(Z, ' /Filter [/CCITTFaxDecode /FlateDecode]', pro_Failed, 'CCITTFaxDecode before FlateDecode passes the bytes on');
  T(Z, ' /Filter [/JBIG2Decode /FlateDecode]', pro_Failed, 'JBIG2Decode before FlateDecode passes the bytes on');
  T(C, ' /Filter /DCTDecode', pro_Passed, 'DCTDecode content gives no data');
  T(C, ' /Filter /Foo /DecodeParms << /Predictor 12 >>', pro_Passed,
    'an unknown last filter with decode parameters gives no data');
  T(Z, ' /Filter [/FlateDecode /Foo] /DecodeParms [null << /X 1 >>]', pro_Passed,
    'an unknown last filter after FlateDecode with decode parameters gives no data');
  { Crypt without a name or with Identity }
  T(C, ' /Filter /Crypt', pro_Failed, 'Crypt without decode parameters passes the bytes on');
  T(C, ' /Filter /Crypt /DecodeParms << /Name /Identity >>', pro_Failed, 'Crypt with Identity');
  T(C, ' /Filter [/Crypt] /DecodeParms [<< /Name /Identity >>]', pro_Failed, 'Crypt with Identity in arrays');
  T(C, ' /Filter /Crypt /DecodeParms << /Type /CryptFilterDecodeParms >>', pro_Failed, 'Crypt without /Name');
  T(C, ' /Filter [/Crypt /Crypt]', pro_Failed, 'two Crypt filters');
  CheckOutcome(ContentPdf(C, ' /Filter /Crypt /DecodeParms << /Name 10 0 R >>', '', '',
    ['10 0 obj' + LF + '/Identity' + LF + 'endobj' + LF]), par_6_2_4_3_2, pro_Failed, 'Crypt with an indirect Identity');
  T(Z, ' /Filter [/Crypt /FlateDecode]', pro_Failed, 'Crypt before FlateDecode');
  T(Z, ' /Filter [/FlateDecode /Crypt]', pro_Failed, 'Crypt after FlateDecode');
  { a /Filter that names no filter }
  T(C, ' /Filter []', pro_Failed, 'an empty filter array');
  T(C, ' /Filter 5', pro_Failed, 'a number as /Filter');
  T(C, ' /Filter (FlateDecode)', pro_Failed, 'a string as /Filter');
  T(C, ' /Filter true', pro_Failed, 'a boolean as /Filter');
  T(C, ' /Filter << /A 1 >>', pro_Failed, 'a dictionary as /Filter');
  CheckOutcome(ContentPdf(C, ' /Filter 5', '', '', NoExtra), par_6_1_7_2_1, pro_Passed, 'a number as /Filter names no filter');
  CheckOutcome(ContentPdf(C, ' /Filter (FlateDecode)', '', '', NoExtra), par_6_1_7_2_1, pro_Passed,
    'a string as /Filter names no filter');
  T(C, ' /DecodeParms [null null]', pro_Failed, 'decode parameters without a filter');
  T(C, ' /Filter [] /DecodeParms << >>', pro_Failed, 'decode parameters with an empty filter array');
  { decode parameters }
  T(Z, ' /Filter /FlateDecode /DecodeParms << >>', pro_Failed, 'empty decode parameters');
  T(Z, ' /Filter /FlateDecode /DecodeParms << /Predictor 1 /Columns 5 /Colors 3 >>', pro_Failed, 'predictor 1');
  T(Z, ' /Filter /FlateDecode /DecodeParms null', pro_Failed, 'null decode parameters');
  T(Z, ' /Filter /FlateDecode /DecodeParms 5', pro_Failed, 'a number as decode parameters');
  T(ZZ, ' /Filter [/FlateDecode /FlateDecode] /DecodeParms 5', pro_Failed,
    'a number as decode parameters of two filters');
  T(Z, ' /Filter /FlateDecode /DecodeParms [null]', pro_Failed, 'one null decode parameter for a filter name');
  T(Z, ' /Filter /FlateDecode /DecodeParms [<< >>]', pro_Failed, 'one empty decode parameter for a filter name');
  T(Z, ' /Filter /FlateDecode /DecodeParms [null null]', pro_Passed, 'two decode parameters for one filter: no data');
  T(Z, ' /Filter [/FlateDecode] /DecodeParms []', pro_Passed, 'no decode parameters for one filter: no data');
  T(ZZ, ' /Filter [/FlateDecode /FlateDecode] /DecodeParms [null]', pro_Passed,
    'one decode parameter for two filters: no data');
  T(ZZ, ' /Filter [/FlateDecode /FlateDecode] /DecodeParms << >>', pro_Passed,
    'a dictionary of decode parameters for two filters: no data');
  T(Z, ' /Filter [/FlateDecode] /DecodeParms << >>', pro_Failed, 'a dictionary of decode parameters for one filter');
  T(ZlibStored(ZZ, False), ' /Filter [/FlateDecode /FlateDecode /FlateDecode] /DecodeParms << >>', pro_Passed,
    'a dictionary of decode parameters for three filters: no data');
  T(ZlibStored(ZZ, False), ' /Filter [/FlateDecode /FlateDecode /FlateDecode] /DecodeParms [null null]', pro_Passed,
    'two decode parameters for three filters: no data');
  T(ZlibStored(ZZ, False), ' /Filter [/FlateDecode /FlateDecode /FlateDecode] /DecodeParms [null null null]',
    pro_Failed, 'three decode parameters for three filters');
  { indirect decode parameters count like direct ones }
  CheckOutcome(ContentPdf(ZZ, ' /Filter [/FlateDecode /FlateDecode] /DecodeParms 10 0 R', '', '',
    ['10 0 obj' + LF + '<< >>' + LF + 'endobj' + LF]), par_6_2_4_3_2, pro_Passed,
    'an indirect dictionary of decode parameters for two filters: no data');
  CheckOutcome(ContentPdf(Z, ' /Filter /FlateDecode /DecodeParms 10 0 R', '', '',
    ['10 0 obj' + LF + '<< >>' + LF + 'endobj' + LF]), par_6_2_4_3_2, pro_Failed,
    'an indirect dictionary of decode parameters for one filter');
  CheckOutcome(ContentPdf(Z, ' /Filter /FlateDecode /DecodeParms 10 0 R', '', '',
    ['10 0 obj' + LF + '[null null]' + LF + 'endobj' + LF]), par_6_2_4_3_2, pro_Passed,
    'an indirect array of two decode parameters for one filter: no data');
  CheckOutcome(ContentPdf(Z, ' /Filter [/FlateDecode] /DecodeParms [10 0 R]', '', '',
    ['10 0 obj' + LF + '<< >>' + LF + 'endobj' + LF]), par_6_2_4_3_2, pro_Failed, 'an indirect decode parameter');
  CheckOutcome(ContentPdf(Z, ' /Filter 10 0 R', '', '', ['10 0 obj' + LF + '[/FlateDecode]' + LF + 'endobj' + LF]),
    par_6_2_4_3_2, pro_Failed, 'an indirect filter array');
  CheckOutcome(ContentPdf(C, ' /Filter 10 0 R', '', '', ['10 0 obj' + LF + '<< /A 1 >>' + LF + 'endobj' + LF]),
    par_6_2_4_3_2, pro_Failed, 'an indirect dictionary as /Filter');
  { a form XObject is read the same way }
  F(C, '', pro_Failed, 'a form XObject without a filter');
  F(Z, ' /Filter [/Foo /FlateDecode]', pro_Failed, 'a form XObject with an unknown filter before FlateDecode');
  F(C, ' /Filter /Foo', pro_Passed, 'a form XObject with an unknown filter');
  F(Z, ' /Filter /FlateDecode /DecodeParms [null null]', pro_Passed,
    'a form XObject with two decode parameters for one filter');
  { a tiling pattern and an appearance stream too }
  CheckOutcome(ContentPdf('/Pattern cs /P0 scn 0 0 10 10 re f', '', '', '/Pattern << /P0 10 0 R >>',
    [StreamObj(10, Z, ' /PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 10 10] /XStep 10 /YStep 10 ' +
    '/Resources << >> /Filter [/Foo /FlateDecode]')]), par_6_2_4_3_2, pro_Failed,
    'a pattern with an unknown filter before FlateDecode');
  CheckOutcome(ContentPdf('/Pattern cs /P0 scn 0 0 10 10 re f', '', '', '/Pattern << /P0 10 0 R >>',
    [StreamObj(10, C, ' /PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 10 10] /XStep 10 /YStep 10 ' +
    '/Resources << >> /Filter /Foo')]), par_6_2_4_3_2, pro_Passed, 'a pattern with an unknown filter');
  CheckOutcome(ContentPdf('', '', '/Annots [11 0 R]', '',
    [StreamObj(10, Z, ' /Type /XObject /Subtype /Form /BBox [0 0 10 10] /Filter [/Foo /FlateDecode]'),
    '11 0 obj' + LF + '<< /Type /Annot /Subtype /Square /Rect [0 0 10 10] /F 4 /AP << /N 10 0 R >> >>' + LF +
    'endobj' + LF]), par_6_2_4_3_2, pro_Failed, 'an appearance with an unknown filter before FlateDecode');
  CheckOutcome(ContentPdf('', '', '/Annots [11 0 R]', '',
    [StreamObj(10, C, ' /Type /XObject /Subtype /Form /BBox [0 0 10 10] /Filter /Foo'),
    '11 0 obj' + LF + '<< /Type /Annot /Subtype /Square /Rect [0 0 10 10] /F 4 /AP << /N 10 0 R >> >>' + LF +
    'endobj' + LF]), par_6_2_4_3_2, pro_Passed, 'an appearance with an unknown filter');
  { 6.1.7.2-1 on other streams: a /Filter that is no name or array names no filter }
  CheckOutcome(ContentPdf('q 10 0 0 10 0 0 cm /I0 Do Q', '', '', '/XObject << /I0 10 0 R >>',
    [StreamObj(10, AnsiChar(255), ' /Type /XObject /Subtype /Image /Width 1 /Height 1 /BitsPerComponent 8 ' +
    '/ColorSpace /DeviceGray /Filter true')]), par_6_1_7_2_1, pro_Passed, 'an image with a boolean as /Filter');
  CheckOutcome(CatalogPdf('/Foo 11 0 R', '', '', '', '', [StreamObj(10, 'x', ' /Filter << /A 1 >>'),
    '11 0 obj' + LF + '<< /A 10 0 R >>' + LF + 'endobj' + LF]), par_6_1_7_2_1, pro_Passed,
    'a stream with a dictionary as /Filter');
  { with /DecodeParms only the first filter of an array counts for 6.1.7.2-1 }
  U(' /Filter [/FlateDecode /Foo]', pro_Failed, 'an unknown second filter');
  U(' /Filter [/FlateDecode /Foo] /DecodeParms null', pro_Failed, 'an unknown second filter, null decode parameters');
  U(' /Filter [/FlateDecode /Foo] /DecodeParms [null null]', pro_Passed,
    'an unknown second filter with decode parameters');
  U(' /Filter [/FlateDecode /Foo] /DecodeParms 5', pro_Passed, 'an unknown second filter with a number as decode parameters');
  U(' /Filter [/FlateDecode /Foo] /DecodeParms []', pro_Passed, 'an unknown second filter with an empty parameter array');
  U(' /Filter [/Foo /FlateDecode] /DecodeParms [null null]', pro_Failed, 'an unknown first filter with decode parameters');
  U(' /Filter [/FlateDecode /Foo] /DecodeParms << >>', pro_Passed,
    'an unknown second filter with a dictionary as decode parameters');
  CheckOutcome(CatalogPdf('/Foo 11 0 R', '', '', '', '', [StreamObj(10, 'x', ' /Filter [/FlateDecode /Foo] ' +
    '/DecodeParms 12 0 R'), '11 0 obj' + LF + '<< /A 10 0 R >>' + LF + 'endobj' + LF,
    '12 0 obj' + LF + 'null' + LF + 'endobj' + LF]), par_6_1_7_2_1, pro_Passed,
    'an unknown second filter with a reference to null as decode parameters');
  U(' /Filter [/Crypt /FlateDecode] /DecodeParms [<< /Name /Std >> null]', pro_Failed,
    'a first Crypt filter with Std in a parameter array');
  U(' /Filter [/Crypt /FlateDecode] /DecodeParms [<< /Name /Identity >> null]', pro_Passed,
    'a first Crypt filter with Identity in a parameter array');
  U(' /Filter [/Crypt] /DecodeParms [<< /Name /Std >>]', pro_Failed, 'one Crypt filter with Std in a parameter array');
  U(' /Filter /Crypt /DecodeParms [<< /Name /Std >>]', pro_Failed, 'a Crypt name with Std in a parameter array');
  U(' /Filter [/Crypt] /DecodeParms << /Name /Std >>', pro_Failed, 'one Crypt filter with a Std dictionary');
  U(' /Filter [/Crypt /FlateDecode] /DecodeParms << /Name /Std >>', pro_Passed,
    'a Std dictionary for two filters is not looked at');
  CheckOutcome(CatalogPdf('/Foo 11 0 R', '', '', '', '', [StreamObj(10, 'x', ' /Filter /Crypt /DecodeParms 12 0 R'),
    '11 0 obj' + LF + '<< /A 10 0 R >>' + LF + 'endobj' + LF, '12 0 obj' + LF + '<< /Name /Std >>' + LF + 'endobj' + LF]),
    par_6_1_7_2_1, pro_Passed, 'an indirect Std dictionary for a Crypt name is not looked at');
  CheckOutcome(CatalogPdf('/Foo 11 0 R', '', '', '', '', [StreamObj(10, 'x', ' /Filter [/Crypt] /DecodeParms [12 0 R]'),
    '11 0 obj' + LF + '<< /A 10 0 R >>' + LF + 'endobj' + LF, '12 0 obj' + LF + '<< /Name /Std >>' + LF + 'endobj' + LF]),
    par_6_1_7_2_1, pro_Passed, 'an indirect Std entry for one Crypt filter is not looked at');
  CheckOutcome(CatalogPdf('/Foo 11 0 R', '', '', '', '', [StreamObj(10, 'x',
    ' /Filter [/Crypt /FlateDecode] /DecodeParms [12 0 R null]'), '11 0 obj' + LF + '<< /A 10 0 R >>' + LF + 'endobj' +
    LF, '12 0 obj' + LF + '<< /Name /Std >>' + LF + 'endobj' + LF]), par_6_1_7_2_1, pro_Passed,
    'an indirect Std entry for two filters is not looked at');
  CheckOutcome(CatalogPdf('/Foo 11 0 R', '', '', '', '', [StreamObj(10, 'x',
    ' /Filter [/Crypt /FlateDecode] /DecodeParms 12 0 R'), '11 0 obj' + LF + '<< /A 10 0 R >>' + LF + 'endobj' + LF,
    '12 0 obj' + LF + '[<< /Name /Std >> null]' + LF + 'endobj' + LF]), par_6_1_7_2_1, pro_Failed,
    'an indirect parameter array for two filters is read');
  CheckOutcome(CatalogPdf('/Foo 11 0 R', '', '', '', '', [StreamObj(10, 'x', ' /Filter [/Crypt] /DecodeParms 12 0 R'),
    '11 0 obj' + LF + '<< /A 10 0 R >>' + LF + 'endobj' + LF,
    '12 0 obj' + LF + '[<< /Name /Std >> null]' + LF + 'endobj' + LF]), par_6_1_7_2_1, pro_Passed,
    'an indirect parameter array for one Crypt filter is not looked at');
  U(' /Filter [/FlateDecode 5]', pro_Incomplete, 'a second filter that is no name makes veraPDF stop');
  U(' /Filter [/FlateDecode 5] /DecodeParms [null null]', pro_Passed,
    'a second filter that is no name with decode parameters');
  U(' /Filter [5 /FlateDecode] /DecodeParms [null null]', pro_Incomplete,
    'a first filter that is no name with decode parameters makes veraPDF stop');
end;

{ 6.2.3: output intents and their profiles. }
procedure TestPdfAOutputIntents;
const
  NoExtra: array[0..0] of AnsiString = ('');
var
  Rgb, Cmyk, Bad, ZOk: AnsiString;
  Chain: array of AnsiString;
  I: Integer;
begin
  Bad := StreamObj(10, IccHead('scnr', 'RGB ', 4), ' /N 3');
  Rgb := StreamObj(10, IccHead('mntr', 'RGB ', 4), ' /N 3');
  ZOk := ZlibStored(IccHead('mntr', 'RGB ', 4), False);
  Cmyk := StreamObj(11, IccHead('prtr', 'CMYK', 2), ' /N 4');
  CheckOutcome(ContentPdf('', '', '', '', NoExtra), par_6_2_3_1, pro_Passed, 'no output intents');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '', [Rgb]),
    par_6_2_3_1, pro_Passed, 'a monitor RGB profile');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 11 0 R >>]', '', '', '', '', [Cmyk]),
    par_6_2_3_1, pro_Passed, 'a printer CMYK profile');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, IccHead('scnr', 'RGB ', 4), ' /N 3')]), par_6_2_3_1, pro_Failed, 'an input profile');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, IccHead('mntr', 'Lab ', 4), ' /N 3')]), par_6_2_3_1, pro_Failed, 'a Lab profile');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, IccHead('mntr', 'RGB ', 5), ' /N 3')]), par_6_2_3_1, pro_Failed, 'ICC version 5');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, Copy(IccHead('mntr', 'RGB ', 4), 1, 19), ' /N 3')]), par_6_2_3_1, pro_Incomplete,
    'a short unfiltered header: a stale /Length may cut it');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, ZlibStored(Copy(IccHead('mntr', 'RGB ', 4), 1, 19), False), ' /N 3 /Filter /FlateDecode')]),
    par_6_2_3_1, pro_Failed, 'a header too short for the colour space');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, IccHead('scnr', 'RGB ', 4), ' /N 3 /Filter [null]')]), par_6_2_3_1, pro_Incomplete,
    'a filter array with null');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    ['10 0 obj' + LF + '<< /Length (12345678901234567890123456789012345678901234567890123456789012345678901234' +
    '5678901234567890123456789012345678901234567890123456) /N 3 >>' + LF + 'stream' + LF +
    IccHead('scnr', 'RGB ', 4) + LF + 'endstream' + LF + 'endobj' + LF]), par_6_2_3_1, pro_Incomplete,
    'a /Length that is a string');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, Copy(IccHead('mntr', 'RGB ', 4), 1, 20), ' /N 4')]), par_6_2_3_1, pro_Passed,
    'only the header fields count, not /N');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /Custom /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, IccHead('abst', 'RGB ', 4), ' /N 3')]), par_6_2_3_1, pro_Failed, 'any intent type is checked');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, '00', ' /N 3 /Filter /ASCIIHexDecode')]), par_6_2_3_1, pro_Incomplete,
    'a filter veraPDF may read differently');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [ObjText(10, '42')]), par_6_2_3_1, pro_Passed, 'a profile that is no stream is no profile');
  { 6.2.3-2 }
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >> ' +
    '<< /S /GTS_PDFX /DestOutputProfile 10 0 R >>]', '', '', '', '', [Rgb]), par_6_2_3_2, pro_Passed,
    'the same profile');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >> ' +
    '<< /S /GTS_PDFX /DestOutputProfile 11 0 R >>]', '', '', '', '', [Rgb, Cmyk]), par_6_2_3_2, pro_Failed,
    'two profiles');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >> ' +
    '<< /S /GTS_PDFX /DestOutputProfile 10 0 R >> << /S /Custom /DestOutputProfile 99 0 R >>]', '', '', '', '',
    [Rgb]), par_6_2_3_2, pro_Failed, 'a reference to a missing object counts');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >> ' +
    '<< /S /GTS_PDFX /DestOutputProfile 42 >>]', '', '', '', '', [Rgb]), par_6_2_3_2, pro_Passed,
    'a direct value does not count');
  { 6.2.3-3 }
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFX /DestOutputProfileRef << >> >>]', '', '', '', '',
    NoExtra), par_6_2_3_3, pro_Failed, 'a PDF/X intent with /DestOutputProfileRef');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFX /DestOutputProfileRef null >>]', '', '', '', '',
    NoExtra), par_6_2_3_3, pro_Passed, 'a direct null is no entry');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFX /DestOutputProfileRef 12 0 R >>]', '', '', '', '',
    [ObjText(12, 'null')]), par_6_2_3_3, pro_Failed, 'a reference to null is an entry');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfileRef << >> >>]', '', '', '', '',
    NoExtra), par_6_2_3_3, pro_Passed, 'only PDF/X intents');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S (GTS_PDFX) /DestOutputProfileRef << >> >>]', '', '', '', '',
    NoExtra), par_6_2_3_3, pro_Passed, 'a string /S is no PDF/X intent');
  { references to another generation lead to null }
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 1 R >>]', '', '', '', '', [Bad]),
    par_6_2_3_1, pro_Passed, 'a profile reference of another generation');
  CheckOutcome(CatalogPdf('/OutputIntents [12 1 R]', '', '', '', '',
    [ObjText(12, '<< /S /GTS_PDFX /DestOutputProfileRef true >>')]), par_6_2_3_3, pro_Passed,
    'an intent reference of another generation');
  { the bytes veraPDF reads }
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, ZlibStored(IccHead('scnr', 'RGB ', 4), False), ' /N 3 /Filter /FlateDecode')]), par_6_2_3_1,
    pro_Failed, 'a FlateDecode profile is read');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, ZlibStored(IccHead('mntr', 'RGB ', 4), False), ' /N 3 /Filter [/FlateDecode]')]), par_6_2_3_1,
    pro_Passed, 'a filter array of one FlateDecode');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, ZlibStored(IccHead('mntr', 'RGB ', 4), True), ' /N 3 /Filter /FlateDecode')]), par_6_2_3_1,
    pro_Incomplete, 'a damaged check value');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, #$72#$77 + Copy(ZOk, 3, MaxInt), ' /N 3 /Filter /FlateDecode')]), par_6_2_3_1, pro_Failed,
    'a zlib header with another compression method gives no bytes');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, #$78#$02 + Copy(ZOk, 3, MaxInt), ' /N 3 /Filter /FlateDecode')]), par_6_2_3_1, pro_Failed,
    'a zlib header with a wrong check gives no bytes');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, #$78#$20 + Copy(ZOk, 3, MaxInt), ' /N 3 /Filter /FlateDecode')]), par_6_2_3_1, pro_Failed,
    'a zlib header with a preset dictionary gives no bytes');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, #$88#$1C + Copy(ZOk, 3, MaxInt), ' /N 3 /Filter /FlateDecode')]), par_6_2_3_1, pro_Failed,
    'a zlib header with a window above 32 KiB gives no bytes');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, #10 + ZOk, ' /N 3 /Filter /FlateDecode')]), par_6_2_3_1, pro_Failed,
    'white space before the zlib header gives no bytes');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, '', ' /N 3 /Filter /FlateDecode')]), par_6_2_3_1, pro_Failed,
    'empty FlateDecode data give no bytes');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, #$78, ' /N 3 /Filter /FlateDecode')]), par_6_2_3_1, pro_Failed,
    'one byte of FlateDecode data gives no bytes');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, #$78#$01, ' /N 3 /Filter /FlateDecode')]), par_6_2_3_1, pro_Failed,
    'a zlib header alone gives no bytes');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, Copy(ZOk, 1, 5), ' /N 3 /Filter /FlateDecode')]), par_6_2_3_1, pro_Failed,
    'FlateDecode data that end before the first byte give no bytes');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, Copy(ZOk, 1, 7), ' /N 3 /Filter /FlateDecode')]), par_6_2_3_1, pro_Failed,
    'FlateDecode data that end after the length of a stored block give no bytes');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, AnsiString(#$78#$01#$00#$00#$00#$FF#$FF), ' /N 3 /Filter /FlateDecode')]), par_6_2_3_1, pro_Failed,
    'FlateDecode data that end after an empty block give no bytes');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, Copy(ZOk, 1, 7 + 30), ' /N 3 /Filter /FlateDecode')]), par_6_2_3_1, pro_Incomplete,
    'FlateDecode data that end after some bytes: not decided');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, #$78#$01#$07, ' /N 3 /Filter /FlateDecode')]), par_6_2_3_1, pro_Incomplete,
    'an invalid block right after the zlib header: not decided');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '1 0 0 rg', '', '', '',
    [StreamObj(10, #$72#$77 + Copy(ZOk, 3, MaxInt), ' /N 3 /Filter /FlateDecode')]), par_6_2_4_3_2, pro_Failed,
    'an output profile of no bytes does not allow DeviceRGB');
  CheckOutcome(ContentPdf('/CS0 cs 0 0 0 sc 0 0 1 1 re f', '', '', '/ColorSpace << /CS0 [/ICCBased 10 0 R] >>',
    [StreamObj(10, #$78#$02 + Copy(ZOk, 3, MaxInt), ' /N 3 /Filter /FlateDecode')]), par_6_2_4_2_1, pro_Failed,
    'an ICCBased profile of no bytes');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, ZlibStored(IccHead('mntr', 'RGB ', 4), False), ' /N 3 /Filter /FlateDecode ' +
    '/DecodeParms << /Predictor 2 /Columns 20 >>')]), par_6_2_3_1, pro_Incomplete, 'a predictor');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, ZlibStored(IccHead('mntr', 'RGB ', 4), False), ' /N 3 /Filter /FlateDecode ' +
    '/DP << /Predictor 2 /Columns 20 >>')]), par_6_2_3_1, pro_Incomplete, 'a /DP entry veraPDF ignores');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, IccHead('scnr', 'RGB ', 4), ' /N 3 /F (profile.icc)')]), par_6_2_3_1, pro_Incomplete,
    'an external file');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    [StreamObj(10, ZlibStored(IccHead('mntr', 'RGB ', 4), False), ' /N 3 /Filter 12 1 R'),
    ObjText(12, '/FlateDecode')]), par_6_2_3_1, pro_Incomplete, 'a filter reference of another generation');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '',
    ['10 0 obj' + LF + '<< /Length 12 1 R /N 3 >>' + LF + 'stream' + LF + IccHead('mntr', 'RGB ', 4) + LF +
    'endstream' + LF + 'endobj' + LF, ObjText(12, '19')]), par_6_2_3_1, pro_Incomplete,
    'a length reference of another generation');
  { a chain of 40 references: veraPDF follows it }
  Chain := nil;
  SetLength(Chain, 41);
  for I := 0 to 39 do
    Chain[I] := ObjText(10 + I, IntToAnsi(11 + I) + ' 0 R');
  Chain[40] := StreamObj(50, IccHead('scnr', 'RGB ', 4), ' /N 3');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', '', '', '', '', Chain),
    par_6_2_3_1, pro_Incomplete, 'a reference chain too long to follow');
end;

{ 6.2.4.2-2 and 6.2.4.4-2: overprint with ICCBased CMYK, Separation
  consistency. }
procedure TestPdfAColour2;
const
  NoExtra: array[0..0] of AnsiString = ('');
  Cs0 = '/ColorSpace << /CS0 [/ICCBased 11 0 R] >>';
  Fn = '<< /FunctionType 2 /Domain [0 1] /C0 [0 0 0 0] /C1 [1 1 1 1] /N 1 >>';
var
  Cmyk: AnsiString;
begin
  Cmyk := StreamObj(11, IccHead('prtr', 'CMYK', 2), ' /N 4');
  { overprint }
  CheckOutcome(ContentPdf('/GS1 gs /CS0 CS 1 1 1 1 SCN 0 0 10 10 re S', '', '',
    Cs0 + ' /ExtGState << /GS1 << /OP true /OPM 1 >> >>', [Cmyk]), par_6_2_4_2_2, pro_Failed,
    'stroking with overprint and OPM 1');
  CheckOutcome(ContentPdf('/GS1 gs /CS0 cs 1 1 1 1 scn 0 0 10 10 re f', '', '',
    Cs0 + ' /ExtGState << /GS1 << /OP true /OPM 1 >> >>', [Cmyk]), par_6_2_4_2_2, pro_Failed,
    'filling takes /OP without /op');
  CheckOutcome(ContentPdf('/GS1 gs /CS0 cs 1 1 1 1 scn 0 0 10 10 re f', '', '',
    Cs0 + ' /ExtGState << /GS1 << /OP true /op false /OPM 1 >> >>', [Cmyk]), par_6_2_4_2_2, pro_Passed,
    '/op false for filling');
  CheckOutcome(ContentPdf('/GS1 gs /CS0 cs 1 1 1 1 scn 0 0 10 10 re f', '', '',
    Cs0 + ' /ExtGState << /GS1 << /OP true /OPM 0 >> >>', [Cmyk]), par_6_2_4_2_2, pro_Passed, 'OPM 0');
  CheckOutcome(ContentPdf('/GS1 gs /CS0 cs 1 1 1 1 scn', '', '',
    Cs0 + ' /ExtGState << /GS1 << /OP true /OPM 1 >> >>', [Cmyk]), par_6_2_4_2_2, pro_Passed,
    'selecting the space paints nothing');
  CheckOutcome(ContentPdf('q /GS1 gs Q /CS0 cs 1 1 1 1 scn 0 0 10 10 re f', '', '',
    Cs0 + ' /ExtGState << /GS1 << /OP true /OPM 1 >> >>', [Cmyk]), par_6_2_4_2_2, pro_Passed, 'Q restores');
  CheckOutcome(ContentPdf('/GS1 gs /CS0 cs 1 1 1 1 scn 0 0 10 10 re f', '', '',
    Cs0 + ' /ExtGState << /GS1 << /OP true /OPM (x) >> >>', [Cmyk]), par_6_2_4_2_2, pro_Incomplete,
    'a string OPM is not decided');
  CheckOutcome(ContentPdf('/GS1 gs /CS0 CS 1 1 1 1 SCN 0 0 10 10 re S', '', '',
    Cs0 + ' /ExtGState << /GS1 << /OP true /OPM 1 >> >>', [StreamObj(11, IccHead('prtr', 'CMYK', 2), '')]),
    par_6_2_4_2_2, pro_Passed, 'a profile without /N is no CMYK space');
  CheckOutcome(ContentPdf('/GS1 gs /CS0 CS 1 1 1 1 SCN 0 0 10 10 re S', '', '',
    Cs0 + ' /ExtGState << /GS1 << /OP true /OPM 1 >> >>', [StreamObj(11, IccHead('prtr', 'CMYK', 2), ' /N 4.0')]),
    par_6_2_4_2_2, pro_Failed, '/N 4.0 is a CMYK space');
  CheckOutcome(ContentPdf('/GS1 gs /CS0 CS 1 1 1 1 SCN 0 0 10 10 re S', '', '',
    Cs0 + ' /ExtGState << /GS1 << /OP true /OPM 1 >> >>', [StreamObj(11, IccHead('prtr', 'CMYK', 2), ' /N 12 0 R')]),
    par_6_2_4_2_2, pro_Passed, '/N referring to no object');
  CheckOutcome(ContentPdf('/GS1 gs /CS1 cs 0 scn 0 0 10 10 re f', '', '',
    '/ColorSpace << /CS1 [/Indexed [/ICCBased 11 0 R] 0 <00000000>] >> /ExtGState << /GS1 << /OP true /OPM 1 >> >>',
    [Cmyk]), par_6_2_4_2_2, pro_Passed, 'a nested CMYK space carries no overprint');
  CheckOutcome(ContentPdf('/GS1 gs /CS0 cs /Fm1 Do', '', '',
    Cs0 + ' /ExtGState << /GS1 << /OP true /OPM 1 >> >> /XObject << /Fm1 12 0 R >>',
    [Cmyk, StreamObj(12, '0 0 1 1 re f', ' /Type /XObject /Subtype /Form /BBox [0 0 1 1]')]), par_6_2_4_2_2,
    pro_Failed, 'a form inherits the overprint state');
  CheckOutcome(ContentPdf('/GS1 gs /CS0 cs 1 1 1 1 scn BT /F0 1 Tf (a) Tj ET', '', '',
    Cs0 + ' /ExtGState << /GS1 << /op true /OPM 1 >> >> ' + F0Res, [Cmyk]), par_6_2_4_2_2, pro_Failed, 'filled text');
  { Separation consistency }
  CheckOutcome(ContentPdf('/A cs /B cs', '', '',
    '/ColorSpace << /A [/Separation /Spot /DeviceCMYK 13 0 R] /B [/Separation /Spot /DeviceRGB 13 0 R] >>',
    [ObjText(13, Fn)]), par_6_2_4_4_2, pro_Failed, 'another alternate space');
  CheckOutcome(ContentPdf('/A cs /B cs', '', '',
    '/ColorSpace << /A [/Separation /Spot /DeviceCMYK 13 0 R] /B [/Separation /Spot /DeviceCMYK 13 0 R] >>',
    [ObjText(13, Fn)]), par_6_2_4_4_2, pro_Passed, 'the same alternate and tint transform');
  CheckOutcome(ContentPdf('/A cs /B cs', '', '',
    '/ColorSpace << /A [/Separation /Spot /DeviceCMYK 13 0 R] /B [/Separation /Spot /DeviceCMYK 14 0 R] >>',
    [ObjText(13, Fn), ObjText(14, Fn)]), par_6_2_4_4_2, pro_Passed, 'equal tint transforms in two objects');
  CheckOutcome(ContentPdf('/A cs /B cs', '', '',
    '/ColorSpace << /A [/Separation /Spot /DeviceCMYK 13 0 R] /B [/Separation /Spot /DeviceCMYK 14 0 R] >>',
    [ObjText(13, Fn), ObjText(14, '<< /FunctionType 2 /Domain [0 1] /C0 [0 0 0 0] /C1 [1 0 1 1] /N 1 >>')]),
    par_6_2_4_4_2, pro_Failed, 'different tint transforms');
  CheckOutcome(ContentPdf('/A cs /B cs', '', '',
    '/ColorSpace << /A [/Separation /Spot /DeviceCMYK 13 0 R] /B [/Separation /Spot /DeviceCMYK ' + Fn + '] >>',
    [ObjText(13, Fn)]), par_6_2_4_4_2, pro_Failed, 'a direct tint transform against a reference');
  CheckOutcome(ContentPdf('/A cs /B cs', '', '',
    '/ColorSpace << /A [/Separation /Spot /DeviceCMYK 13 0 R] /B [/Separation /Other /DeviceRGB 13 0 R] >>',
    [ObjText(13, Fn)]), par_6_2_4_4_2, pro_Passed, 'different colourant names');
  CheckOutcome(ContentPdf('/A cs /B cs', '', '',
    '/ColorSpace << /A [/Separation /Spot /DeviceCMYK 13 0 R] /B [/Separation /Spot /Missing 13 0 R] >>',
    [ObjText(13, Fn)]), par_6_2_4_4_2, pro_Incomplete, 'an alternate not built: veraPDF throws');
  CheckOutcome(ContentPdf('/A cs', '', '',
    '/ColorSpace << /A [/Separation /Spot /DeviceCMYK 13 0 R] /B [/Separation /Spot /DeviceRGB 13 0 R] >>',
    [ObjText(13, Fn)]), par_6_2_4_4_2, pro_Passed, 'a Separation not used is not compared');
  { a single Separation without a buildable alternate: veraPDF reads on }
  CheckOutcome(ContentPdf('/A cs xyz', '', '', '/ColorSpace << /A [/Separation /Spot /Missing 13 0 R] >>',
    [ObjText(13, Fn)]), par_6_2_2_1, pro_Failed, 'a single Separation without its alternate: veraPDF reads on');
  CheckOutcome(ContentPdf('/GS1 gs /CS0 cs 1 1 1 1 scn 0 0 10 10 re f', '', '',
    Cs0 + ' /ExtGState << /GS1 << /OP true /OPM 9151314442816847872.0 >> >>', [Cmyk]), par_6_2_4_2_2, pro_Incomplete,
    'a real overprint mode beyond 2^31 is not decided');
  CheckOutcome(ContentPdf('/GS1 gs /CS0 cs 1 1 1 1 scn 0 0 10 10 re f', '', '',
    Cs0 + ' /ExtGState << /GS1 << /OP true /OPM 0.7 >> >>', [Cmyk]), par_6_2_4_2_2, pro_Passed,
    'a real overprint mode truncates toward zero');
  CheckOutcome(ContentPdf('/GS1 gs /CS0 cs 1 1 1 1 scn 0 0 10 10 re f', '', '',
    Cs0 + ' /ExtGState << /GS1 << /OP true /OPM 4294967296 >> >>', [Cmyk]), par_6_2_4_2_2, pro_Passed,
    'an integer overprint mode keeps its low 32 bits');
  CheckOutcome(ContentPdf('/GS1 gs /CS0 cs 1 1 1 1 scn 0 0 10 10 re f', '', '',
    Cs0 + ' /ExtGState << /GS1 << /OP true /OPM 9007199254740993 >> >>', [Cmyk]), par_6_2_4_2_2, pro_Failed,
    'an overprint mode above 2^53 keeps its low bits exactly');
  CheckOutcome(ContentPdf('/A cs /B cs', '', '',
    '/ColorSpace << /A [/Separation /Spot /DeviceCMYK << /FunctionType 2 /Domain [0 1] /C0 [0] /C1 [1] /N 1 ' +
    '/Note (A) >>] /B [/Separation /Spot /DeviceCMYK << /FunctionType 2 /Domain [0 1] /C0 [0] /C1 [1] /N 1 ' +
    '/Note <41> >>] >>', NoExtra), par_6_2_4_4_2, pro_Incomplete, 'strings with the same bytes written otherwise');
end;

{ 6.2.2-2: named resources a content stream takes from the page's
  resources (forms, glyphs and patterns without their own entry, a page that
  inherits its resources). }
procedure TestPdfAResources;
const
  Form = ' /Type /XObject /Subtype /Form /BBox [0 0 1 1]';
  Font = '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>';
  Inherit = '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R >>';
  Pages = '<< /Type /Pages /Kids [3 0 R] /Count 1 /Resources << ';
  Fn = '<< /FunctionType 2 /Domain [0 1] /C0 [0] /C1 [1] /N 1 >>';
begin
  CheckOutcome(ContentPdf('BT /F1 12 Tf ET', '', '', '/Font << /F1 10 0 R >>', [ObjText(10, Font)]), par_6_2_2_2,
    pro_Passed, 'the page''s own font');
  CheckOutcome(ContentPdf('/Fm1 Do', '', '', '/XObject << /Fm1 12 0 R >> /Font << /F1 10 0 R >>',
    [ObjText(10, Font), StreamObj(12, 'BT /F1 12 Tf ET', Form)]), par_6_2_2_2, pro_Failed,
    'a form without resources takes the page''s font');
  CheckOutcome(ContentPdf('/Fm1 Do', '', '', '/XObject << /Fm1 12 0 R >>',
    [ObjText(10, Font), StreamObj(12, 'BT /F1 12 Tf ET', Form + ' /Resources << /Font << /F1 10 0 R >> >>')]),
    par_6_2_2_2, pro_Passed, 'a form with its own font');
  CheckOutcome(ContentPdf('/Fm1 Do', '', '', '/XObject << /Fm1 12 0 R >> /Font << /F1 10 0 R >>',
    [ObjText(10, Font), StreamObj(12, 'BT /F1 12 Tf ET', Form + ' /Resources << /Font << /F2 10 0 R >> >>')]),
    par_6_2_2_2, pro_Failed, 'a form whose resources lack the name');
  CheckOutcome(ContentPdf('/Fm1 Do', '', '', '/XObject << /Fm1 12 0 R >>',
    [StreamObj(12, '0 0 1 rg /Pattern cs 0 0 1 1 re f', Form)]), par_6_2_2_2, pro_Passed,
    'device colour and /Pattern in a form without resources');
  CheckOutcome(ContentPdf('/Fm1 Do', '', '', '/XObject << /Fm1 12 0 R >> /ColorSpace << /CS0 [/CalGray << ' +
    '/WhitePoint [1 1 1] >>] >>', [StreamObj(12, '/CS0 cs', Form)]), par_6_2_2_2, pro_Failed,
    'a form takes the page''s colour space');
  CheckOutcome(ContentPdf('/Fm1 Do', '', '', '/XObject << /Fm1 12 0 R >> /ColorSpace << /CS0 /DeviceRGB >>',
    [StreamObj(12, '/CS0 cs', Form)]), par_6_2_2_2, pro_Passed,
    'a page colour space that is a device space is not marked');
  CheckOutcome(ContentPdf('/Fm1 Do', '', '', '/XObject << /Fm1 12 0 R >> /ExtGState << /GS1 << /CA 1 >> >>',
    [StreamObj(12, '/GS1 gs', Form)]), par_6_2_2_2, pro_Failed, 'a form takes the page''s graphics state');
  CheckOutcome(ContentPdf('/Fm1 Do', '', '', '/XObject << /Fm1 12 0 R >> /Properties << /P0 << /Type /OCG >> >>',
    [StreamObj(12, '/OC /P0 BDC EMC', Form)]), par_6_2_2_2, pro_Failed, 'a form takes the page''s properties');
  CheckOutcome(ContentPdf('/Fm1 Do', '', '', '/XObject << /Fm1 12 0 R >> /ColorSpace << /CS0 [/CalGray << ' +
    '/WhitePoint [1 1 1] >>] >>', [StreamObj(12, '/Im1 Do', Form + ' /Resources << /XObject << /Im1 13 0 R >> >>'),
    StreamObj(13, #0, ' /Type /XObject /Subtype /Image /Width 1 /Height 1 /BitsPerComponent 8 /ColorSpace /CS0')]),
    par_6_2_2_2, pro_Incomplete, 'an image''s named colour space is looked up when the image is validated');
  CheckOutcome(PagesPdf(Pages + '/Font << /F1 10 0 R >> >> >>', Inherit,
    [StreamObj(4, 'BT /F1 12 Tf ET', ''), ObjText(10, Font)]), par_6_2_2_2, pro_Failed,
    'a page that inherits its resources');
  CheckOutcome(PagesPdf(Pages + '/Font << /F1 10 0 R >> >> >>', Inherit,
    [StreamObj(4, '0 0 1 rg 0 0 10 10 re f', ''), ObjText(10, Font)]), par_6_2_2_2, pro_Passed,
    'an inheriting page that uses no named resource');
  CheckOutcome(PagesPdf(Pages + '>> >>', Inherit, [StreamObj(4, '/Pattern cs', '')]), par_6_2_2_2, pro_Failed,
    'an inheriting page selects /Pattern');
  CheckOutcome(ContentPdf('BT /T3 1 Tf (a) Tj ET', '', '', '/Font << /T3 10 0 R >> /ExtGState << /GS1 << /CA 1 >> >>',
    [ObjText(10, '<< /Type /Font /Subtype /Type3 /FontBBox [0 0 1 1] /FontMatrix [1 0 0 1 0 0] /CharProcs << ' +
    '/a 11 0 R >> /Encoding << /Differences [97 /a] >> /FirstChar 97 /LastChar 97 /Widths [1] >>'),
    StreamObj(11, '1 0 d0 /GS1 gs', '')]), par_6_2_2_2, pro_Failed, 'a glyph takes the page''s graphics state');
  CheckOutcome(ContentPdf('/A cs', '', '', '/ColorSpace << /A [/Separation /Spot /DeviceCMYK 13 0 R] >>',
    [ObjText(13, Fn)]), par_6_2_2_2, pro_Passed, 'nested names are no resource lookup');
  CheckOutcome(PagesPdf('<< /Type /Pages /Kids [3 0 R] /Count 1 >>', Inherit, [StreamObj(4, '/Pattern cs', '')]),
    par_6_2_2_2, pro_Passed, 'a page without any resources selects /Pattern');
  CheckOutcome(ContentPdf('/Fm1 Do', '', '', '/XObject << /Fm1 12 0 R >> /Font << /F1 10 0 R >>',
    [ObjText(10, Font), StreamObj(12, 'BT /F1 12 Tf ET', Form + ' /Resources 13 0 R'),
    StreamObj(13, '', ' /Font << /F1 10 0 R >>')]), par_6_2_2_2, pro_Failed,
    'form resources that are a stream count as none');
end;

{ 6.2.10-2: a page that contains transparency, as veraPDF finds
  it, needs a group colour space when the document has no
  PDF/A output intent. }
procedure TestPdfATransparency;
const
  NoExtra: array[0..0] of AnsiString = ('');
  Form = ' /Type /XObject /Subtype /Form /BBox [0 0 1 1]';
  Font = '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>';
  Half = '/ExtGState << /GS1 << /ca 0.5 >> >>';
  Fill = '/GS1 gs 0 0 10 10 re f';
  T3 = '<< /Type /Font /Subtype /Type3 /FontBBox [0 0 1 1] /FontMatrix [1 0 0 1 0 0] /CharProcs << /a 12 0 R /b ' +
    '13 0 R >> /Encoding << /Differences [97 /a /b] >> /FirstChar 97 /LastChar 98 /Widths [1 1] /Resources << ' +
    '/ExtGState << /GS1 << /ca 0.5 >> >> >> >>';
  T3Self = '<< /Type /Font /Subtype /Type3 /FontBBox [0 0 1 1] /FontMatrix [1 0 0 1 0 0] /CharProcs << /a 12 0 R ' +
    '/b 13 0 R >> /Encoding << /Differences [97 /a /b] >> /FirstChar 97 /LastChar 98 /Widths [1 1] /Resources << ' +
    '/Font << /T3 11 0 R >> /ExtGState << /GS1 << /ca 0.5 >> >> >> >>';
  T3Win = '<< /Type /Font /Subtype /Type3 /FontBBox [0 0 1 1] /FontMatrix [1 0 0 1 0 0] /CharProcs << /z 12 0 R >> ' +
    '/Encoding /WinAnsiEncoding /FirstChar 122 /LastChar 122 /Widths [1] >>';
  T3Twice = '<< /Type /Font /Subtype /Type3 /FontBBox [0 0 1 1] /FontMatrix [1 0 0 1 0 0] /CharProcs << /a 12 0 R ' +
    '/a 13 0 R >> /Encoding << /Differences [97 /a] >> /FirstChar 97 /LastChar 97 /Widths [1] /Resources << ' +
    '/ExtGState << /GS1 << /ca 0.5 >> >> >> >>';
  T3E1 = '<< /Type /Font /Subtype /Type3 /FontBBox [0 0 1 1] /FontMatrix [1 0 0 1 0 0] /CharProcs << /a 12 0 R /b ' +
    '13 0 R >> /Encoding << /Differences [225 /a /b] >> /FirstChar 225 /LastChar 226 /Widths [1 1] /Resources << ' +
    '/ExtGState << /GS1 << /ca 0.5 >> >> >> >>';
var
  Rgb: AnsiString;
begin
  Rgb := StreamObj(10, IccHead('mntr', 'RGB ', 2), ' /N 3');
  CheckOutcome(ContentPdf(Fill, '', '', Half, NoExtra), par_6_2_10_2, pro_Failed, 'a fill with ca 0.5');
  CheckOutcome(ContentPdf(Fill, '', '/Group << /S /Transparency /CS /DeviceRGB >>', Half, NoExtra), par_6_2_10_2,
    pro_Passed, 'a page group with a colour space');
  CheckOutcome(ContentPdf(Fill, '', '/Group << /S /Transparency /CS /CS0 >>', Half, NoExtra), par_6_2_10_2,
    pro_Failed, 'a group colour space name is built without resources');
  CheckOutcome(CatalogPdf('/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]', Fill, '', '', Half,
    [Rgb]), par_6_2_10_2, pro_Passed, 'an output intent');
  CheckOutcome(ContentPdf('/GS1 gs', '', '', Half, NoExtra), par_6_2_10_2, pro_Passed, 'nothing painted');
  CheckOutcome(ContentPdf('/GS1 gs 0 0 10 10 re S', '', '', Half, NoExtra), par_6_2_10_2, pro_Passed,
    'a stroke with a fill alpha');
  CheckOutcome(ContentPdf('/GS1 gs 0 0 10 10 re S', '', '', '/ExtGState << /GS1 << /CA 0.5 >> >>', NoExtra),
    par_6_2_10_2, pro_Failed, 'a stroke with CA 0.5');
  CheckOutcome(ContentPdf('q /GS1 gs Q 0 0 10 10 re f', '', '', Half, NoExtra), par_6_2_10_2, pro_Passed, 'Q restores');
  CheckOutcome(ContentPdf('/GS1 gs /GS2 gs 0 0 10 10 re f', '', '',
    '/ExtGState << /GS1 << /SMask << /S /Luminosity /G 11 0 R >> >> /GS2 << /LW 1 >> >>',
    [StreamObj(11, '', Form)]), par_6_2_10_2, pro_Passed, 'a graphics state without /SMask removes the soft mask');
  CheckOutcome(ContentPdf(Fill, '', '', '/ExtGState << /GS1 << /SMask << /S /Luminosity /G 11 0 R >> >> >>',
    [StreamObj(11, '', Form)]), par_6_2_10_2, pro_Failed, 'a soft mask');
  CheckOutcome(ContentPdf(Fill, '', '', '/ExtGState << /GS1 << /BM /Compatible >> >>', NoExtra), par_6_2_10_2,
    pro_Failed, '/Compatible is not Normal');
  CheckOutcome(ContentPdf(Fill, '', '', '/ExtGState << /GS1 << /BM [/Normal] >> >>', NoExtra), par_6_2_10_2,
    pro_Passed, '[/Normal]');
  CheckOutcome(ContentPdf(Fill, '', '', '/ExtGState << /GS1 << /BM [] >> >>', NoExtra), par_6_2_10_2, pro_Failed,
    'an empty blend mode array');
  CheckOutcome(ContentPdf('/Im1 Do', '', '', '/XObject << /Im1 11 0 R >>',
    [StreamObj(11, #0, ' /Type /XObject /Subtype /Image /Width 1 /Height 1 /BitsPerComponent 8 ' +
    '/ColorSpace /DeviceGray /SMask 12 0 R'), StreamObj(12, #0, ' /Type /XObject /Subtype /Image /Width 1 ' +
    '/Height 1 /BitsPerComponent 8 /ColorSpace /DeviceGray')]), par_6_2_10_2, pro_Failed, 'an image with a soft mask');
  CheckOutcome(ContentPdf('/Fm1 Do', '', '', '/XObject << /Fm1 11 0 R >>',
    [StreamObj(11, '', Form + ' /Group << /S /Transparency >>')]), par_6_2_10_2, pro_Failed,
    'a transparency group form');
  CheckOutcome(ContentPdf('/Fm1 Do', '', '', '/XObject << /Fm1 11 0 R >>',
    [StreamObj(11, Fill, Form + ' /Resources << ' + Half + ' >>')]), par_6_2_10_2, pro_Failed,
    'transparency in a form');
  CheckOutcome(ContentPdf('/GS1 gs BT /F1 1 Tf 3 Tr (a) Tj ET', '', '', Half + ' /Font << /F1 11 0 R >>',
    [ObjText(11, Font)]), par_6_2_10_2, pro_Passed, 'invisible text');
  CheckOutcome(ContentPdf('/GS1 gs BT /F1 1 Tf (a) Tj ET', '', '', Half + ' /Font << /F1 11 0 R >>',
    [ObjText(11, Font)]), par_6_2_10_2, pro_Failed, 'filled text');
  CheckOutcome(ContentPdf('/GS1 gs BI /W 1 /H 1 /CS /G /BPC 8 ID ' + #0 + ' EI', '', '', Half, NoExtra), par_6_2_10_2,
    pro_Passed, 'an inline image is not checked');
  CheckOutcome(ContentPdf('', '', '/Annots [11 0 R]', '', [ObjText(11, '<< /Type /Annot /Subtype /Square ' +
    '/Rect [0 0 1 1] /F 4 /AP << /N 12 0 R >> >>'), StreamObj(12, '', Form + ' /Group << /S /Transparency >>')]),
    par_6_2_10_2, pro_Failed, 'an appearance with a transparency group');
  CheckOutcome(ContentPdf(Fill, '', '', '/ExtGState << /GS1 << /ca 0.999995 >> >>', NoExtra), par_6_2_10_2,
    pro_Incomplete, 'an alpha this close to 1 is not decided');
  CheckOutcome(ContentPdf('/Pattern cs /P1 scn 0 0 10 10 re f', '', '', '/Pattern << /P1 11 0 R >>',
    [StreamObj(11, Fill, ' /PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 1 1] /XStep 1 /YStep 1 ' +
    '/Resources << ' + Half + ' >>')]), par_6_2_10_2, pro_Failed, 'a transparent tiling pattern painted');
  CheckOutcome(ContentPdf('/Pattern cs /P1 scn 0 0 10 10 re S', '', '', '/Pattern << /P1 11 0 R >>',
    [StreamObj(11, Fill, ' /PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 1 1] /XStep 1 /YStep 1 ' +
    '/Resources << ' + Half + ' >>')]), par_6_2_10_2, pro_Passed, 'a fill pattern with a stroke');
  CheckOutcome(ContentPdf('BT /T3 1 Tf (a) Tj ET', '', '', '/Font << /T3 11 0 R >>', [ObjText(11, T3),
    StreamObj(12, '1 0 d0 /GS1 gs 0 0 1 1 re f', ''), StreamObj(13, '1 0 d0 0 0 1 1 re f', '')]), par_6_2_10_2,
    pro_Failed, 'a transparent Type 3 glyph shown');
  CheckOutcome(ContentPdf('BT /T3 1 Tf (b) Tj ET', '', '', '/Font << /T3 11 0 R >>', [ObjText(11, T3),
    StreamObj(12, '1 0 d0 /GS1 gs 0 0 1 1 re f', ''), StreamObj(13, '1 0 d0 0 0 1 1 re f', '')]), par_6_2_10_2,
    pro_Passed, 'another glyph of the font shown');
  CheckOutcome(ContentPdf('BT /T3 1 Tf <E1> Tj ET', '', '', '/Font << /T3 11 0 R >>', [ObjText(11, T3E1),
    StreamObj(12, '1 0 d0 /GS1 gs 0 0 1 1 re f', ''), StreamObj(13, '1 0 d0 0 0 1 1 re f', '')]), par_6_2_10_2,
    pro_Passed, 'a code from 128 on selects no glyph');
  CheckOutcome(ContentPdf('BT /T3 1 Tf (a) Tj ET', '', '', '/Font << /T3 11 0 R >>', [ObjText(11, T3Self),
    StreamObj(12, '1 0 d0 BT /T3 1 Tf (b) Tj ET', ''), StreamObj(13, '1 0 d0 /GS1 gs 0 0 1 1 re f', '')]),
    par_6_2_10_2, pro_Incomplete, 'a glyph that shows text in its own font makes veraPDF stop');
  CheckOutcome(ContentPdf('/GS1 gs EI', '', '', Half, NoExtra), par_6_2_10_2, pro_Failed,
    'an EI without its image is checked as a fill');
  CheckOutcome(ContentPdf(Fill, '', '/Group << /S /Transparency /CS [/Pattern /DeviceRGB] >>', Half, NoExtra),
    par_6_2_10_2, pro_Incomplete, 'a pattern space as the group colour space makes veraPDF stop');
  CheckOutcome(ContentPdf('/Pattern cs /P1 scn /Fm1 Do', '', '', '/Pattern << /P1 11 0 R >> /XObject << /Fm1 12 0 R >>',
    [StreamObj(11, Fill, ' /PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 1 1] /XStep 1 /YStep 1 ' +
    '/Resources << ' + Half + ' >>'), StreamObj(12, '0 0 1 1 re f', Form)]), par_6_2_10_2, pro_Incomplete,
    'a pattern set by the page and painted in a form');
  CheckOutcome(ContentPdf('BT /T3 1 Tf (z) Tj ET', '', '', '/Font << /T3 11 0 R >>', [ObjText(11, T3Win),
    StreamObj(12, '1 0 d0 0 0 1 1 re f', '')]), par_6_2_10_2, pro_Passed,
    'a base table encoding whose glyphs are not transparent');
  CheckOutcome(ContentPdf('BT /T3 1 Tf (a) Tj ET', '', '', '/Font << /T3 11 0 R >>', [ObjText(11, T3Twice),
    StreamObj(12, '1 0 d0 /GS1 gs 0 0 1 1 re f', ''), StreamObj(13, '1 0 d0 0 0 1 1 re f', '')]), par_6_2_10_2,
    pro_Passed, 'a glyph name given twice: the last stream counts');
end;

function Be32(AValue: Integer): AnsiString;
begin
  Result := AnsiChar((AValue shr 24) and $FF) + AnsiChar((AValue shr 16) and $FF) + AnsiChar((AValue shr 8) and $FF) +
    AnsiChar(AValue and $FF);
end;

function JpxBox(const AType, AData: AnsiString): AnsiString;
begin
  Result := Be32(8 + Length(AData)) + AType + AData;
end;

{ A JP2 file: signature, file type box and a header box with an image header
  (ANc channels, the raw bit depth byte ABpc) and the boxes AMore. }
function JpxData(ANc, ABpc: Integer; const AMore: AnsiString): AnsiString;
begin
  Result := #0#0#0#12'jP  '#13#10#$87#10 + JpxBox('ftyp', 'jp2 '#0#0#0#0'jp2 ') +
    JpxBox('jp2h', JpxBox('ihdr', Be32(1) + Be32(1) + AnsiChar(ANc shr 8) + AnsiChar(ANc and $FF) + AnsiChar(ABpc) +
    #7#0#0) + AMore) + JpxBox('jp2c', #$FF#$4F);
end;

function ColrEnum(AApprox, AEnum: Integer): AnsiString;
begin
  Result := JpxBox('colr', AnsiString(#1#0) + AnsiChar(AApprox) + Be32(AEnum));
end;

{ A Separation tint transform of type 2 with /C0 AC0. }
function SepFn(const AC0: AnsiString): AnsiString;
begin
  Result := '<< /FunctionType 2 /Domain [0 1] /C0 ' + AC0 + ' /C1 [1 1 1 1] /N 1 >>';
end;

{ A page painting with two Separations /Spot of the tint transforms AFa and
  AFb. }
function TwoSeps(const AFa, AFb: AnsiString; const AExtra: array of AnsiString): AnsiString;
begin
  Result := ContentPdf('/A cs 1 sc 0 0 1 1 re f /B cs 1 sc 0 0 1 1 re f', '', '',
    '/ColorSpace << /A [/Separation /Spot /DeviceCMYK ' + AFa + '] /B [/Separation /Spot /DeviceCMYK ' + AFb +
    '] >>', AExtra);
end;

{ Images, groups, output profiles and Separations as veraPDF reads them. }
procedure TestPdfAContentObjects;
const
  F4 = ' /FunctionType 4 /Domain [0 1] /Range [0 1 0 1 0 1 0 1]';
  Ps = '{ dup dup dup }';
  BadSep = '[/Separation /Spot /Foo << /FunctionType 2 /Domain [0 1] /C0 [0] /C1 [1] /N 1 >>]';
  Img = ' /Type /XObject /Subtype /Image /Width 1 /Height 1 /BitsPerComponent 8';
  Form = ' /Type /XObject /Subtype /Form /BBox [0 0 1 1]';
  Intent = '/OutputIntents [<< /Type /OutputIntent /S /GTS_PDFA1 /OutputConditionIdentifier (x) ' +
    '/DestOutputProfile 11 0 R >>]';
  Fn = '<< /FunctionType 2 /Domain [0 1] /C0 [0 0 0 0] /C1 [1 1 1 1] /N 1 >>';
  Fn2 = '<< /FunctionType 2 /Domain [0 1] /C0 [0 0 0 1] /C1 [1 1 1 1] /N 1 >>';
var
  Neg: AnsiString;
begin
  Neg := #0#0#0#12'jP  '#13#10#$87#10 + JpxBox('ftyp', 'jp2 '#0#0#0#0'jp2 ') + Be32(0) + 'jp2h' +
    JpxBox('ihdr', Be32(1) + Be32(1) + #0#3#7#7#0#0) + #$90#0#0#0'colr'#2#0#0;
  CheckOutcome(ContentPdf('/Im Do', '', '', '/XObject << /Im << ' + Img + ' /Filter /JPXDecode >> >>', []),
    par_6_1_12_1, pro_Incomplete, 'a JPEG 2000 image that is no stream makes veraPDF throw');
  CheckOutcome(ContentPdf('0 0 1 1 re n', '', '', '/XObject << /Im 10 0 R >>', [StreamObj(10, Neg, Img +
    ' /Filter /JPXDecode')]), par_6_1_12_1, pro_Incomplete,
    'a JPEG 2000 image veraPDF throws on makes it stop even when not drawn');
  CheckOutcome(ContentPdf('/Im Do', '', '', '/XObject << /Im 10 0 R >>', [StreamObj(10, 'a', Img +
    ' /ColorSpace /Pattern')]), par_6_1_12_1, pro_Incomplete, 'an image colour space /Pattern makes veraPDF stop');
  CheckOutcome(ContentPdf('0 0 1 1 re f', '', '/Group << /S /Transparency /CS /Pattern >>', '', []), par_6_1_12_1,
    pro_Incomplete, 'a group colour space /Pattern makes veraPDF stop');
  CheckOutcome(ContentPdf('/Fm Do', '', '', '/XObject << /Fm 10 0 R >>', [StreamObj(10, '0 0 1 1 re f', Form +
    ' /Group << /S /Transparency /CS /Pattern >>')]), par_6_1_12_1, pro_Incomplete,
    'a form group colour space /Pattern makes veraPDF stop');
  CheckOutcome(CatalogPdf(Intent, '', '', '', '', [StreamObj(11, IccHead('mntr', #0#0#0#0, 2), ' /N 3')]),
    par_6_2_3_1, pro_Failed, 'a profile colour space of four zero bytes is none');
  CheckOutcome(CatalogPdf(Intent, '', '', '', '', ['11 0 obj' + LF + '<< /N 3 /Length 12 0 R >>' + LF + 'stream' + LF +
    IccHead('abst', 'RGB ', 2) + LF + 'endstream' + LF + 'endobj' + LF, ObjText(12, '128')]), par_6_2_3_1, pro_Failed,
    'a profile with an indirect /Length');
  CheckOutcome(PagesPdf('<< /Type /Pages /Kids [3 0 R 6 0 R] /Count 2 >>', '<< /Type /Page /Parent 2 0 R ' +
    '/MediaBox [0 0 612 792] /Contents 4 0 R /Resources << /ColorSpace << /A [/Separation /Spot /DeviceCMYK ' + Fn +
    '] >> >> >>', [StreamObj(4, '/A cs 1 sc 0 0 1 1 re f', ''), ObjText(6, '<< /Type /Page /Parent 2 0 R ' +
    '/MediaBox [0 0 612 792] /Contents 7 0 R /Resources << /ColorSpace << /B [/Separation /Spot /DeviceCMYK ' + Fn2 +
    '] >> >> >>'), StreamObj(7, '/B cs 1 sc 0 0 1 1 re f', '')]), par_6_2_4_4_2, pro_Failed,
    'Separations of one name on two pages');
  CheckOutcome(PagesPdf('<< /Type /Pages /Kids [3 0 R 6 0 R] /Count 2 >>', '<< /Type /Page /Parent 2 0 R ' +
    '/MediaBox [0 0 612 792] /Contents 4 0 R /Resources << /ColorSpace << /A [/Separation /Spot /DeviceCMYK ' + Fn +
    '] >> >> >>', [StreamObj(4, '/A cs 1 sc 0 0 1 1 re f', ''), ObjText(6, '<< /Type /Page /Parent 2 0 R ' +
    '/MediaBox [0 0 612 792] /Contents 7 0 R /Resources << /ColorSpace << /B [/Separation /Spot /DeviceCMYK ' + Fn +
    '] >> >> >>'), StreamObj(7, '/B cs 1 sc 0 0 1 1 re f', '')]), par_6_2_4_4_2, pro_Passed,
    'equal Separations of one name on two pages');
  { how two Separations of one name are compared }
  CheckOutcome(TwoSeps(SepFn('[0 0 0 0]'), SepFn('[10 0 R 0 0 0]'), [ObjText(10, '0')]), par_6_2_4_4_2, pro_Passed,
    'an equal reference inside an array');
  CheckOutcome(TwoSeps(SepFn('[1 0 0 0]'), SepFn('[10 0 R 0 0 0]'), [ObjText(10, '0')]), par_6_2_4_4_2, pro_Failed,
    'another reference inside an array');
  CheckOutcome(TwoSeps(SepFn('[0 0 0 0]'), SepFn('10 0 R'), [ObjText(10, '[0 0 0 0]')]), par_6_2_4_4_2, pro_Failed,
    'a reference against a direct array');
  CheckOutcome(TwoSeps(SepFn('10 0 R'), SepFn('11 0 R'), [ObjText(10, '[0 0 0 0]'), ObjText(11, '[0 0 0 0]')]),
    par_6_2_4_4_2, pro_Passed, 'references to equal arrays');
  CheckOutcome(TwoSeps('10 0 R', '11 0 R', [StreamObj(10, Ps, F4), StreamObj(11, Ps, F4)]), par_6_2_4_4_2,
    pro_Passed, 'equal function streams');
  CheckOutcome(TwoSeps('10 0 R', '11 0 R', [StreamObj(10, Ps, F4), StreamObj(11, Ps, F4 + ' /Foo 1')]),
    par_6_2_4_4_2, pro_Failed, 'function streams with another entry');
  CheckOutcome(TwoSeps('10 0 R', '11 0 R', [StreamObj(10, Ps, F4), StreamObj(11, Ps + ' ', F4)]), par_6_2_4_4_2,
    pro_Failed, 'function streams with other bytes');
  { a Separation whose alternate space is no colour space }
  CheckOutcome(ContentPdf('/A cs 1 sc 0 0 1 1 re f', '', '', '/ColorSpace << /A 10 0 R >>', [ObjText(10, BadSep)]),
    par_6_2_4_3_4, pro_Failed, 'a Separation without an alternate space');
  CheckOutcome(ContentPdf('/A cs 1 sc 0 0 1 1 re f /B cs 1 sc 0 0 1 1 re f', '', '',
    '/ColorSpace << /A 10 0 R /B 10 0 R >>', [ObjText(10, BadSep)]), par_6_1_12_1, pro_Incomplete,
    'a Separation without an alternate space under two names makes veraPDF stop');
  CheckOutcome(ContentPdf('/A cs 1 sc 0 0 1 1 re f /Fm Do', '', '', '/ColorSpace << /A 10 0 R >> ' +
    '/XObject << /Fm 11 0 R >>', [ObjText(10, BadSep), StreamObj(11, '/A cs 1 sc 0 0 1 1 re f', Form +
    ' /Resources << /ColorSpace << /A 10 0 R >> >>')]), par_6_1_12_1, pro_Incomplete,
    'a Separation without an alternate space in two streams makes veraPDF stop');
  CheckOutcome(ContentPdf('/A cs 1 sc 0 0 1 1 re f /B cs 1 sc 0 0 1 1 re f', '', '',
    '/ColorSpace << /A 10 0 R /B 11 0 R >>', [ObjText(10, BadSep), ObjText(11, '[/Separation /Spot /DeviceCMYK ' +
    SepFn('[0 0 0 0]') + ']')]), par_6_1_12_1, pro_Incomplete,
    'a Separation without an alternate space and another of its name make veraPDF stop');
  CheckOutcome(ContentPdf('/A cs 1 sc 0 0 1 1 re f /B cs 1 sc 0 0 1 1 re f', '', '',
    '/ColorSpace << /A 10 0 R /B 11 0 R >>', [ObjText(10, BadSep), ObjText(11, '[/Separation /Other /DeviceCMYK ' +
    SepFn('[0 0 0 0]') + ']')]), par_6_2_4_3_4, pro_Failed, 'a Separation without an alternate space and another name');
end;

{ 6.2.8.3-1 to -5: JPEG 2000 data of images as veraPDF's reader takes them
  from the boxes. }
procedure TestPdfAJpeg2000;

  function Pdf(const AData, AExtra: AnsiString): AnsiString;
  begin
    Result := ContentPdf('/Im1 Do', '', '', '/XObject << /Im1 11 0 R >>',
      [StreamObj(11, AData, ' /Type /XObject /Subtype /Image /Width 1 /Height 1 /Filter /JPXDecode' + AExtra)]);
  end;

var
  Good: AnsiString;
  R: TLandrixEInvoicePdfARule;
begin
  Good := JpxData(3, 7, ColrEnum(0, 16));
  for R := par_6_2_8_3_1 to par_6_2_8_3_5 do
    CheckOutcome(Pdf(Good, ''), R, pro_Passed, 'a JP2 image with three channels and sRGB');
  CheckOutcome(Pdf(JpxData(2, 7, ColrEnum(0, 16)), ''), par_6_2_8_3_1, pro_Failed, 'two channels');
  CheckOutcome(Pdf(JpxData(3, 7, ColrEnum(0, 16) + ColrEnum(0, 16)), ''), par_6_2_8_3_2, pro_Failed,
    'two colour specifications without APPROX 1');
  CheckOutcome(Pdf(JpxData(3, 7, ColrEnum(1, 16) + ColrEnum(0, 16)), ''), par_6_2_8_3_2, pro_Passed,
    'two colour specifications, one with APPROX 1');
  CheckOutcome(Pdf(JpxData(3, 7, ColrEnum(0, 16) + ColrEnum(0, 16)), ' /ColorSpace /DeviceRGB'), par_6_2_8_3_2,
    pro_Passed, 'a /ColorSpace overrides the colour specifications');
  CheckOutcome(Pdf(JpxData(3, 7, JpxBox('colr', #4#0#0)), ''), par_6_2_8_3_3, pro_Failed, 'METH 4');
  CheckOutcome(Pdf(JpxData(3, 7, JpxBox('colr', #2#0#0'xxxxxxxxxxxxxxxxxxxx')), ''), par_6_2_8_3_3, pro_Passed,
    'METH 2 with a profile');
  CheckOutcome(Pdf(JpxData(3, 7, ColrEnum(0, 19)), ''), par_6_2_8_3_4, pro_Failed, 'CIEJab');
  CheckOutcome(Pdf(JpxData(3, 7, ColrEnum(0, 19)), ' /ColorSpace /DeviceRGB'), par_6_2_8_3_4, pro_Passed,
    'CIEJab with a /ColorSpace');
  CheckOutcome(Pdf(JpxData(3, 7, ColrEnum(0, 16) + JpxBox('bpcc', #7#7#7)), ''), par_6_2_8_3_5, pro_Failed,
    'a bpcc box');
  CheckOutcome(Pdf(JpxData(3, 37, ColrEnum(0, 16)), ''), par_6_2_8_3_5, pro_Passed, '38 bits');
  CheckOutcome(Pdf(JpxData(3, 38, ColrEnum(0, 16)), ''), par_6_2_8_3_5, pro_Failed, '39 bits');
  CheckOutcome(Pdf(JpxData(3, 135, ColrEnum(0, 16)), ''), par_6_2_8_3_5, pro_Failed,
    'the bit depth byte is read signed');
  CheckOutcome(Pdf(#$FF#$4F#$FF#$51, ''), par_6_2_8_3_1, pro_Failed, 'a codestream without the JP2 boxes');
  CheckOutcome(Pdf(#$FF#$4F#$FF#$51, ' /ColorSpace /DeviceRGB'), par_6_2_8_3_3, pro_Passed,
    'a codestream with a /ColorSpace');
  CheckOutcome(ContentPdf('/Im1 Do', '', '', '/XObject << /Im1 11 0 R >>',
    [StreamObj(11, #$FF#$4F#$FF#$51, ' /Type /XObject /Subtype /Image /Width 1 /Height 1 /Filter [/JPXDecode null]')]),
    par_6_2_8_3_1, pro_Incomplete, 'a filter array with a value that is no name makes veraPDF stop');
  CheckOutcome(ContentPdf('/Im1 Do', '', '', '/XObject << /Im1 11 0 R >>',
    [StreamObj(11, ZlibStored(#$FF#$4F#$FF#$51, False), ' /Type /XObject /Subtype /Image /Width 1 /Height 1 ' +
    '/Filter [/FlateDecode /JPXDecode]')]), par_6_2_8_3_1, pro_Failed, 'JPXDecode after FlateDecode');
  CheckOutcome(Pdf(#0#0#0#12'jP  '#13#10#$87#10 + JpxBox('ftyp', 'jp2 '#0#0#0#0'jp2 ') + Be32(1) + 'jp2h' +
    #$80#0#0#0#0#0#0#0 + JpxBox('ihdr', Be32(1) + Be32(1) + #0#3#7#7#0#0) + ColrEnum(0, 16), ''), par_6_2_8_3_1,
    pro_Passed, 'a header box length that wraps to a large one');
  CheckOutcome(Pdf(#0#0#0#12'jP  '#13#10#$87#10 + JpxBox('ftyp', 'jp2 '#0#0#0#0'jp2 ') + Be32(0) + 'jp2h' +
    JpxBox('ihdr', Be32(1) + Be32(1) + #0#3#7#7#0#0) + #$90#0#0#0'colr'#2#0#0, ''), par_6_2_8_3_1, pro_Incomplete,
    'a negative profile length makes veraPDF throw');
  CheckOutcome(Pdf(JpxData(3, 7, ''), ''), par_6_2_8_3_2, pro_Failed, 'no colour specification (6.2.8.3-2)');
  CheckOutcome(Pdf(JpxData(3, 7, ''), ''), par_6_2_8_3_3, pro_Failed, 'no colour specification (6.2.8.3-3)');
  CheckOutcome(Pdf(JpxData(3, 7, ''), ''), par_6_2_8_3_4, pro_Passed, 'no colour specification (6.2.8.3-4)');
  CheckOutcome(Pdf(#0#0#0#12'jP  '#13#10#$87#10 + JpxBox('ftyp', 'jp2 '#0#0#0#0'jp2 ') + Be32(1) + 'jp2h' +
    #$FF#$FF#$FF#$FF#$FF#$FF#$FF#$FF + JpxBox('ihdr', Be32(1) + Be32(1) + #0#2#7#7#0#0) + ColrEnum(0, 16), ''),
    par_6_2_8_3_1, pro_Failed, 'a header box length of all ones');
  CheckOutcome(Pdf(#0#0#0#12'jP  '#13#10#$87#10 + JpxBox('ftyp', 'jp2 '#0#0#0#0'jp2 ') +
    JpxBox('jp2h', JpxBox('ihdr', Be32(1) + Be32(1) + #0#2#7#7#0#0) + ColrEnum(0, 16)) +
    JpxBox('jp2h', JpxBox('ihdr', Be32(1) + Be32(1) + #0#3#7#7#0#0) + ColrEnum(0, 16)), ''), par_6_2_8_3_1,
    pro_Failed, 'the first of two header boxes counts');
  CheckOutcome(Pdf(#0#0#0#12'jP  '#13#10#$87#10 + JpxBox('ftyp', 'jp2 '#0#0#0#0'jp2 ') + Be32(30) + 'jp2h' +
    Be32(22) + 'ihdr' + Be32(1) + Be32(1), ''), par_6_2_8_3_1, pro_Failed, 'an image header cut short');
end;

function Be16(AValue: Integer): AnsiString;
begin
  Result := AnsiChar((AValue shr 8) and $FF) + AnsiChar(AValue and $FF);
end;

function Zeros(ACount: Integer): AnsiString;
var
  I: Integer;
begin
  Result := '';
  SetLength(Result, ACount);
  for I := 1 to ACount do
    Result[I] := #0;
end;

{ A cmap subtable of format 0 that maps the codes ACodeGids[2i] to the glyphs
  ACodeGids[2i + 1] (every other code to glyph 0). }
function Fmt0(const ACodeGids: array of Integer): AnsiString;
var
  Glyphs: AnsiString;
  I: Integer;
begin
  Glyphs := Zeros(256);
  I := 0;
  while I + 1 <= Integer(High(ACodeGids)) do
  begin
    Glyphs[ACodeGids[I] + 1] := AnsiChar(ACodeGids[I + 1]);
    Inc(I, 2);
  end;
  Result := Be16(0) + Be16(262) + Be16(0) + Glyphs;
end;

{ A TrueType program veraPDF accepts: head (1000 units per em), hhea and
  hmtx with two metrics, maxp with two glyphs, a cmap with the subtable ASub
  under each pair of platform and encoding IDs in APairs (no cmap without
  pairs), and the post table APost (none if empty). }
function TtfBuild(const APairs: array of Integer; const ASub, APost: AnsiString): AnsiString;
var
  Tables, Tags, Dir, Cmap: AnsiString;
  N, K, I, Off, First: Integer;
  Parts: array of AnsiString;
begin
  K := (Integer(High(APairs)) + 1) div 2;
  Cmap := Be16(0) + Be16(K);
  for I := 0 to K - 1 do
    Cmap := Cmap + Be16(APairs[2 * I]) + Be16(APairs[2 * I + 1]) + Be32(4 + 8 * K);
  Cmap := Cmap + ASub;
  Parts := nil;
  SetLength(Parts, 6);
  Tags := 'cmapheadhheahmtxmaxppost';
  Parts[0] := Cmap;
  Parts[1] := Zeros(18) + Be16(1000) + Zeros(34);
  Parts[2] := Zeros(34) + Be16(2);
  Parts[3] := Be16(500) + Be16(0) + Be16(500) + Be16(0);
  Parts[4] := Be32($5000) + Be16(2);
  Parts[5] := APost;
  First := 0;
  N := 6;
  if K = 0 then
    First := 1;
  if APost = '' then
    N := 5;
  Off := 12 + 16 * (N - First);
  Dir := '';
  Tables := '';
  for I := First to N - 1 do
  begin
    Dir := Dir + Copy(Tags, 4 * I + 1, 4) + Be32(0) + Be32(Off + Length(Tables)) + Be32(Length(Parts[I]));
    Tables := Tables + Parts[I];
  end;
  Result := Be32($10000) + Be16(N - First) + Be16(0) + Be16(0) + Be16(0) + Dir + Tables;
end;

{ TtfBuild with a format 0 subtable that maps code 97 to glyph 1 and no post
  table. }
function TtfData(const APairs: array of Integer): AnsiString;
begin
  Result := TtfBuild(APairs, Fmt0([97, 1]), '');
end;

{ A CFF INDEX with offset size 2 of the elements AItems. }
function CffIndex(const AItems: array of AnsiString): AnsiString;
var
  I, Off: Integer;
  Data: AnsiString;
begin
  if Length(AItems) = 0 then
  begin
    Result := Be16(0);
    Exit;
  end;
  Result := Be16(Integer(Length(AItems))) + #2;
  Off := 1;
  Data := '';
  for I := 0 to Integer(High(AItems)) do
  begin
    Result := Result + Be16(Off);
    Off := Off + Length(AItems[I]);
    Data := Data + AItems[I];
  end;
  Result := Result + Be16(Off) + Data;
end;

{ AText with the first AOld replaced by ANew (same length). }
function SwapBytes(const AText, AOld, ANew: AnsiString): AnsiString;
var
  I, J: Integer;
  Hit: Boolean;
begin
  Result := AText;
  for I := 1 to Length(AText) - Length(AOld) + 1 do
  begin
    Hit := True;
    for J := 1 to Length(AOld) do
      if AText[I + J - 1] <> AOld[J] then
      begin
        Hit := False;
        Break;
      end;
    if Hit then
    begin
      for J := 1 to Length(ANew) do
        Result[I + J - 1] := ANew[J];
      Exit;
    end;
  end;
end;

{ A CFF DICT integer of five bytes (operator 29). }
function Cff29(AValue: Integer): AnsiString;
begin
  Result := #29 + Be32(AValue);
end;

{ A CFF program with the charstrings ACharStrings and, for glyphs 1 on, the
  string IDs (ARos empty: charset format 0) or CIDs (ARos the ROS operands
  and operator: charset format 0, one font DICT for every glyph) AIds;
  AExtra ends the Top DICT. The Top DICT has fixed size, so the offsets are
  known before the data. }
function CffBuildX(const ARos, AExtra: AnsiString; const ACharStrings: array of AnsiString;
  const AIds: array of Integer): AnsiString;
var
  Head, Top, Cs, Charset, FdSel, FdArr: AnsiString;
  I, Base, CsAt, CharsetAt, FdSelAt, FdArrAt: Integer;
  ACid: Boolean;
begin
  ACid := ARos <> '';
  Head := #1#0#4#4 + CffIndex(['A']);
  { the Top DICT INDEX takes 2 + 1 + 4 bytes plus the DICT }
  if ACid then
    Base := Length(Head) + 7 + Length(ARos) + 26 + Length(AExtra) + 4
  else
    Base := Length(Head) + 7 + 12 + Length(AExtra) + 4;
  Cs := CffIndex(ACharStrings);
  Charset := #0;
  for I := 0 to Integer(High(AIds)) do
    Charset := Charset + Be16(AIds[I]);
  FdSel := #3 + Be16(1) + Be16(0) + #0 + Be16(Integer(Length(ACharStrings)));
  FdArr := CffIndex(['']);
  CsAt := Base;
  CharsetAt := CsAt + Length(Cs);
  FdSelAt := CharsetAt + Length(Charset);
  FdArrAt := FdSelAt + Length(FdSel);
  if ACid then
    Top := ARos + Cff29(CharsetAt) + #15 + Cff29(CsAt) + #17 + Cff29(FdArrAt) + #12#36 + Cff29(FdSelAt) + #12#37 +
      AExtra
  else
    Top := Cff29(CharsetAt) + #15 + Cff29(CsAt) + #17 + AExtra;
  Result := Head + CffIndex([Top]) + Be16(0) + Be16(0) + Cs + Charset;
  if ACid then
    Result := Result + FdSel + FdArr;
end;

{ CffBuildX without extra Top DICT entries; ACid: ROS as the first
  operator (registry 108, ordering 108, supplement 0). }
function CffBuild(ACid: Boolean; const ACharStrings: array of AnsiString; const AIds: array of Integer): AnsiString;
begin
  if ACid then
    Result := CffBuildX(#247#0#247#0#139#12#30, '', ACharStrings, AIds)
  else
    Result := CffBuildX('', '', ACharStrings, AIds);
end;

{ CffBuild (not CID-keyed) with an encoding of the program's own: AEncoding,
  the encoding's bytes, comes last. }
function CffOwnEncoding(const ACharStrings: array of AnsiString; const AIds: array of Integer;
  const AEncoding: AnsiString): AnsiString;
var
  L: Integer;
begin
  L := Length(CffBuildX('', Cff29(0) + #16, ACharStrings, AIds));
  Result := CffBuildX('', Cff29(L) + #16, ACharStrings, AIds) + AEncoding;
end;

{ An OpenType program with the one table ATable under the tag ATag. }
function OtfWrap(const ATag, ATable: AnsiString): AnsiString;
begin
  Result := 'OTTO' + Be16(1) + Be16(16) + Be16(0) + Be16(0) + ATag + Be32(0) + Be32(28) + Be32(Length(ATable)) + ATable;
end;

{ A cmap subtable of format 6 for the 256 codes from AFirst, code AFirst +
  ACode mapped to glyph 1 (the others to glyph 0). }
function Fmt6(AFirst, ACode: Integer): AnsiString;
var
  I: Integer;
begin
  Result := Be16(6) + Be16(10 + 512) + Be16(0) + Be16(AFirst) + Be16(256);
  for I := 0 to 255 do
    if I = ACode then
      Result := Result + Be16(1)
    else
      Result := Result + Be16(0);
end;

{ A post table of format 2 for two glyphs with the name indices AIdx0 and
  AIdx1 and the extra names ANames (Pascal strings). }
function Post2(AIdx0, AIdx1: Integer; const ANames: AnsiString): AnsiString;
begin
  Result := Be32($20000) + Zeros(28) + Be16(2) + Be16(AIdx0) + Be16(AIdx1) + ANames;
end;

{ 6.2.11.2, 6.2.11.3, 6.2.11.4.1-1 and 6.2.11.6-2/-3: the font dictionaries
  of the fonts text operators show. }
procedure TestPdfAFonts;

  function Pdf(const AText, AFont: AnsiString; const AMore: array of AnsiString): AnsiString;
  var
    Extra: array of AnsiString;
    I: Integer;
  begin
    Extra := nil;
    SetLength(Extra, Length(AMore) + 1);
    Extra[0] := ObjText(10, AFont);
    for I := 0 to Integer(High(AMore)) do
      Extra[I + 1] := AMore[I];
    Result := ContentPdf('BT /F1 1 Tf ' + AText + ' ET', '', '', '/Font << /F1 10 0 R >>', Extra);
  end;

const
  NoExtra: array[0..0] of AnsiString = ('');
  NoPairs: array[0..0] of Integer = (0);
  Helv = '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>';
  Desc = ' /FontDescriptor 11 0 R';
  Simple = ' /FirstChar 97 /LastChar 98 /Widths [500 500]';
  Prog2 = '<< /Type /FontDescriptor /FontName /Arial /Flags 32 /FontFile2 12 0 R >>';
  Prog3T1 = '<< /Type /FontDescriptor /FontName /Arial /Flags 32 /FontFile3 12 0 R >>';
  Plain = '<< /Type /FontDescriptor /FontName /Arial /Flags 32 >>';
  Sym = '<< /Type /FontDescriptor /FontName /Arial /Flags 4 >>';
  Cid = '<< /Type /Font /Subtype /CIDFontType2 /BaseFont /Arial /CIDSystemInfo << /Registry (Adobe) /Ordering ' +
    '(Japan1) /Supplement 2 >> /FontDescriptor 11 0 R';
var
  Font, Cff1, Cff2, CidFont, CidDesc, CidCff: AnsiString;
  Many: array of AnsiString;
  I: Integer;
begin
  Many := nil;
  { embedding }
  CheckOutcome(Pdf('(a) Tj', Helv, NoExtra), par_6_2_11_4_1_1, pro_Failed, 'a standard font not embedded');
  CheckOutcome(Pdf('3 Tr (a) Tj', Helv, NoExtra), par_6_2_11_4_1_1, pro_Passed, 'invisible text needs no program');
  CheckOutcome(Pdf('3.5 Tr (a) Tj', Helv, NoExtra), par_6_2_11_4_1_1, pro_Incomplete,
    'a rendering mode not decided');
  CheckOutcome(Pdf('(a) Tj', Helv, NoExtra), par_6_2_11_2_4, pro_Passed, 'a standard font needs no /FirstChar');
  Font := '<< /Type /Font /Subtype /TrueType /BaseFont /Arial /Encoding /WinAnsiEncoding' + Simple + Desc + ' >>';
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Plain)]),
    par_6_2_11_4_1_1, pro_Failed, 'a TrueType font without a program');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, 'x', '')]), par_6_2_11_4_1_1, pro_Failed,
    'a TrueType program veraPDF rejects');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfData([3, 1]), '')]), par_6_2_11_4_1_1,
    pro_Passed, 'a TrueType program veraPDF accepts');
  { which tables veraPDF needs, and the cmap formats it maps }
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, SwapBytes(TtfData([3, 1]), 'hhea', 'xhea'),
    '')]), par_6_2_11_4_1_1, pro_Failed, 'a TrueType program without hhea');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, SwapBytes(TtfData([3, 1]), 'hmtx', 'xmtx'),
    '')]), par_6_2_11_4_1_1, pro_Failed, 'a TrueType program without hmtx');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, SwapBytes(TtfData([3, 1]), 'head', 'xead'),
    '')]), par_6_2_11_5_1, pro_Failed, 'a TrueType program without head has 2048 units per em');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfBuild([3, 1], Be16(4) + Be16(32) + Be16(0) +
    Be16(4) + Be16(4) + Be16(1) + Be16(0) + Be16(97) + Be16($FFFF) + Be16(0) + Be16(97) + Be16($FFFF) +
    Be16($10000 - 96) + Be16(1) + Be16(0) + Be16(0), ''), '')]), par_6_2_11_4_1_2, pro_Passed, 'a cmap of format 4');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfBuild([3, 1], Be16(6) + Be16(12) + Be16(0) +
    Be16(97) + Be16(1) + Be16(1), ''), '')]), par_6_2_11_4_1_2, pro_Passed, 'a cmap of format 6');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfBuild([3, 1], Be16(12) + Be16(0) + Be32(28) +
    Be32(0) + Be32(1) + Be32(97) + Be32(97) + Be32(1), ''), '')]), par_6_2_11_4_1_2, pro_Failed,
    'a cmap of format 12 maps nothing');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfBuild([3, 1], Fmt0([97, 1]), Be32($28000) +
    Zeros(28) + #0#$FB), '')]), par_6_2_11_4_1_1, pro_Failed,
    'a post 2.5 offset outside the standard names');
  CheckOutcome(Pdf('(a) Tj', '<< /Type /Font /Subtype /TrueType /BaseFont /Arial /Encoding /WinAnsiEncoding ' +
    '/FirstChar 97 /LastChar 98 /Widths [700 500]' + Desc + ' >>', [ObjText(11, Prog2), StreamObj(12,
    SwapBytes(TtfBuild([0, 3], Fmt0([97, 1]), ''), #1#$F4#0#0#1#$F4#0#0, #1#$F4#0#0#2#$BC#0#0), '')]),
    par_6_2_11_5_1, pro_Failed, 'a name without a (3,1) or (1,0) cmap has the width of glyph 0');
  CheckOutcome(Pdf('(a) Tj', '<< /Type /Font /Subtype /TrueType /BaseFont /Arial /FirstChar 97 /LastChar 98 ' +
    '/Widths [700 500]' + Desc + ' >>', [ObjText(11, '<< /Type /FontDescriptor /FontName /Arial /Flags 4 ' +
    '/FontFile2 12 0 R >>'), StreamObj(12, SwapBytes(TtfBuild([0, 3], Fmt0([97, 1]), ''), #1#$F4#0#0#1#$F4#0#0,
    #1#$F4#0#0#2#$BC#0#0), '')]), par_6_2_11_5_1, pro_Passed,
    'a symbolic font without a (3,0) or (1,0) cmap takes the width from the first subtable');
  { glyphs of a simple TrueType font (program: glyph 1 for code 97, two
    glyphs of width 500) }
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfData([3, 1]), '')]), par_6_2_11_8_1,
    pro_Passed, 'a glyph name of WinAnsiEncoding');
  CheckOutcome(Pdf('<01> Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfData([3, 1]), '')]), par_6_2_11_8_1,
    pro_Failed, 'code 1 is .notdef in WinAnsiEncoding');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfData([3, 1]), '')]), par_6_2_11_4_1_2,
    pro_Passed, 'a name the (3,1) cmap maps');
  CheckOutcome(Pdf('(b) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfData([3, 1]), '')]), par_6_2_11_4_1_2,
    pro_Failed, 'a name the (3,1) cmap does not map');
  CheckOutcome(Pdf('3 Tr (b) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfData([3, 1]), '')]),
    par_6_2_11_4_1_2, pro_Passed, 'invisible text needs no glyph');
  CheckOutcome(Pdf('(b) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfData([3, 1]), '')]), par_6_2_11_5_1,
    pro_Passed, 'a missing glyph has the width of glyph 0');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfData([1, 0]), '')]), par_6_2_11_4_1_2,
    pro_Passed, 'a name the (1,0) cmap maps by its Mac OS Roman code');
  CheckOutcome(Pdf('<80> Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfBuild([1, 0], Fmt0([219, 1]), ''), '')]),
    par_6_2_11_4_1_2, pro_Incomplete, 'the Euro sign over a (1,0) cmap');
  CheckOutcome(Pdf('(c) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfData([3, 1]), '')]), par_6_2_11_5_1,
    pro_Failed, 'a code beyond /LastChar without /MissingWidth has width 0');
  CheckOutcome(Pdf('(c) Tj', Font, [ObjText(11, '<< /Type /FontDescriptor /FontName /Arial /Flags 32 /MissingWidth ' +
    '500 /FontFile2 12 0 R >>'), StreamObj(12, TtfData([3, 1]), '')]), par_6_2_11_5_1, pro_Passed,
    'a code beyond /LastChar takes /MissingWidth');
  CheckOutcome(Pdf('(a) Tj', '<< /Type /Font /Subtype /TrueType /BaseFont /Arial /Encoding /WinAnsiEncoding ' +
    '/FirstChar 97 /LastChar 98 /Widths [600 500]' + Desc + ' >>', [ObjText(11, Prog2),
    StreamObj(12, TtfData([3, 1]), '')]), par_6_2_11_5_1, pro_Failed, 'widths that differ');
  CheckOutcome(Pdf('(a) Tj', '<< /Type /Font /Subtype /TrueType /BaseFont /Arial /Encoding /WinAnsiEncoding ' +
    '/FirstChar /a /LastChar 98 /Widths [500 500]' + Desc + ' >>', [ObjText(11, Prog2),
    StreamObj(12, TtfData([3, 1]), '')]), par_6_2_11_5_1, pro_Incomplete,
    'a /FirstChar that is no number makes veraPDF throw');
  CheckOutcome(Pdf('(a) Tj', '<< /Type /Font /Subtype /TrueType /BaseFont /Arial /Encoding /WinAnsiEncoding ' +
    '/FirstChar (abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrs) ' +
    '/LastChar 98 /Widths [500 500]' + Desc + ' >>', [ObjText(11, Prog2), StreamObj(12, TtfData([3, 1]), '')]),
    par_6_2_11_5_1, pro_Passed, 'a /FirstChar string counts by its length');
  CheckOutcome(Pdf('<00> Tj', '<< /Type /Font /Subtype /TrueType /BaseFont /Arial' + Simple + Desc + ' >>',
    [ObjText(11, Plain)]), par_6_2_11_8_1, pro_Failed, 'code 0 without a font program is .notdef');
  CheckOutcome(Pdf('(b) Tj', Font, [ObjText(11, Prog2), StreamObj(12, 'x', '')]), par_6_2_11_4_1_2, pro_Passed,
    'no presence check for a rejected program');
  CheckOutcome(Pdf('<A4> Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfBuild([1, 0], Fmt0([219, 1]), ''), '')]),
    par_6_2_11_4_1_2, pro_Incomplete, 'the currency sign over a (1,0) cmap');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfBuild([3, 1], Fmt0(NoPairs),
    Be32($28000) + Zeros(28) + #0#67), '')]), par_6_2_11_4_1_2, pro_Passed, 'a name of a post table of format 2.5');
  CheckOutcome(Pdf('(a) Tj', '<< /Type /Font /Subtype /TrueType /BaseFont /Arial /Encoding /WinAnsiEncoding ' +
    '/FirstChar 97 /LastChar /b /Widths [500 500]' + Desc + ' >>', [ObjText(11, Prog2),
    StreamObj(12, TtfData([3, 1]), '')]), par_6_2_11_5_1, pro_Incomplete,
    'a /LastChar that is no number makes veraPDF throw');
  CheckOutcome(ContentPdf('BT /F1 1 Tf (a) Tj /F2 1 Tf (a) Tj ET', '', '', '/Font << /F1 10 0 R /F2 13 0 R >>',
    [ObjText(10, Font), ObjText(13, '<< /Type /Font /Subtype /TrueType /BaseFont /Arial' + Simple + Desc + ' >>'),
    ObjText(11, Prog2), StreamObj(12, TtfData([3, 1]), '')]), par_6_2_11_4_1_2, pro_Incomplete,
    'fonts with and without /Encoding sharing a program');
  CheckOutcome(Pdf('(a) Tj', '<< /Type /Font /Subtype /TrueType /BaseFont /Arial' + Simple + Desc + ' >>',
    [ObjText(11, Plain)]), par_6_2_11_8_1, pro_Passed, 'another code without a font program has no name');
  CheckOutcome(ContentPdf('BT /F1 1 Tf (b) Tj ET /Fm1 Do', '', '', '/Font << /F1 10 0 R >> /XObject << /Fm1 15 0 R >>',
    [ObjText(10, Font), ObjText(11, Prog2), StreamObj(12, TtfData([3, 1]), ''),
    StreamObj(15, 'BT /F1 1 Tf (a) Tj ET', ' /Type /XObject /Subtype /Form /BBox [0 0 1 1] /Resources << /Font ' +
    '<< /F1 10 0 R >> >>')]), par_6_2_11_4_1_2, pro_Incomplete, 'a simple font shown in two contexts');
  CheckOutcome(ContentPdf('BT /F1 1 Tf <01> Tj ET /Fm1 Do', '', '', '/Font << /F1 10 0 R >> /XObject << /Fm1 15 0 R >>',
    [ObjText(10, Font), ObjText(11, Prog2), StreamObj(12, TtfData([3, 1]), ''),
    StreamObj(15, 'BT /F1 1 Tf (a) Tj ET', ' /Type /XObject /Subtype /Form /BBox [0 0 1 1] /Resources << /Font ' +
    '<< /F1 10 0 R >> >>')]), par_6_2_11_8_1, pro_Failed, '.notdef in any context');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfData([3, 1]), '')]), par_6_2_11_6_1,
    pro_Passed, 'a non-symbolic program with a (3,1) cmap');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfData(NoPairs), '')]), par_6_2_11_6_1,
    pro_Failed, 'a non-symbolic program without a cmap');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfData([3, 0]), '')]), par_6_2_11_6_1,
    pro_Failed, 'a non-symbolic program with only a (3,0) cmap');
  CheckOutcome(Pdf('3 Tr (a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, '00', ' /Filter /FlateDecode')]),
    par_6_2_11_6_1, pro_Incomplete, 'the cmaps of a program whose data are not decided');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, Be32($10000) + Be16(1) + Zeros(6) + 'head' +
    Be32(0) + Be32($7FFFFFF0) + Be32(54), '')]), par_6_2_11_4_1_1, pro_Failed,
    'a seek past the end of a small program rejects it');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, Be32($10000) + Be16(1) + Zeros(6) + 'head' +
    Be32(0) + Be32($7FFFFFF0) + Be32(54) + Zeros(10240), '')]), par_6_2_11_4_1_1, pro_Incomplete,
    'a seek past the end of a large program makes veraPDF throw');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, Be32($10000) + Be16(1) + Zeros(6) + 'head' +
    Be32(0) + Be32($7FFFFFF0) + Be32(54) + Zeros(10211), '')]), par_6_2_11_4_1_1, pro_Failed,
    'a program of 10239 bytes is rejected');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, Be32($10000) + Be16(1) + Zeros(6) + 'head' +
    Be32(0) + Be32($7FFFFFF0) + Be32(54) + Zeros(10212), '')]), par_6_2_11_4_1_1, pro_Incomplete,
    'a program of 10240 bytes makes veraPDF throw');
  CheckOutcome(ContentPdf('BT /F1 1 Tf (a) Tj /F2 1 Tf (a) Tj ET', '', '', '/Font << /F1 10 0 R /F2 13 0 R >>',
    [ObjText(10, Font), ObjText(13, '<< /Type /Font /Subtype /TrueType /BaseFont /Arial /Encoding ' +
    '/StandardEncoding' + Simple + Desc + ' >>'), ObjText(11, Prog2), StreamObj(12, TtfData([3, 1]), '')]),
    par_6_2_11_4_1_1, pro_Incomplete, 'fonts sharing a program with different encodings');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, Copy(TtfData([3, 1]), 1, 60), '')]),
    par_6_2_11_4_1_1, pro_Failed, 'a truncated program');
  CheckOutcome(Pdf('(a) Tj', Font,
    [ObjText(11, '<< /Type /FontDescriptor /FontName /Arial /Flags 32 /FontFile 12 0 R >>'),
    StreamObj(12, 'x', '')]), par_6_2_11_4_1_1, pro_Failed, 'a TrueType font with a Type 1 program');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, 'x', '')]), par_6_2_11_6_2, pro_Passed,
    'WinAnsiEncoding');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, 'x', ' /Subtype /Type1')]),
    par_6_2_11_2_7, pro_Failed, 'a font program of /Subtype /Type1');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, 'x', ' /Subtype /OpenType')]),
    par_6_2_11_2_7, pro_Passed, 'an OpenType program');
  { simple fonts }
  Font := '<< /Type /Font /Subtype /TrueType /BaseFont /Arial /Encoding /StandardEncoding' + Simple + Desc + ' >>';
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Plain)]), par_6_2_11_6_2, pro_Failed,
    'a non-symbolic TrueType font with StandardEncoding');
  Font := '<< /Type /Font /Subtype /TrueType /BaseFont /Arial /Encoding << /BaseEncoding /WinAnsiEncoding ' +
    '/Differences [97 /a] >>' + Simple + Desc + ' >>';
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Plain)]), par_6_2_11_6_2, pro_Passed,
    '/Differences without a font program');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, 'x', '')]), par_6_2_11_6_2, pro_Failed,
    '/Differences with a program veraPDF rejects');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfData([1, 0]), '')]), par_6_2_11_6_2,
    pro_Failed, '/Differences with a program without a (3,1) cmap');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfData([3, 1]), '')]), par_6_2_11_6_2,
    pro_Passed, '/Differences with names of the Adobe Glyph List');
  Font := '<< /Type /Font /Subtype /TrueType /BaseFont /Arial /Encoding << /BaseEncoding /WinAnsiEncoding ' +
    '/Differences [97 /foo] >>' + Simple + Desc + ' >>';
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfData([3, 1]), '')]), par_6_2_11_6_2,
    pro_Failed, '/Differences with a name outside the Adobe Glyph List');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfData([3, 1]), '')]), par_6_2_11_4_1_2,
    pro_Failed, 'a name neither cmap nor post table has');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfBuild([3, 1], Fmt0(NoPairs),
    Post2(0, 258, #3'foo')), '')]), par_6_2_11_4_1_2, pro_Passed, 'a name of the post table');
  Font := '<< /Type /Font /Subtype /TrueType /BaseFont /Arial /Encoding << /BaseEncoding /WinAnsiEncoding ' +
    '/Differences [97 /Omega] >>' + Simple + Desc + ' >>';
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfBuild([3, 1], Fmt0(NoPairs),
    Post2(0, 159, '')), '')]), par_6_2_11_4_1_2, pro_Incomplete,
    'a standard post name veraPDF reads under another name');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfBuild([3, 1], Fmt0(NoPairs),
    Post2(0, 147, '')), '')]), par_6_2_11_4_1_2, pro_Failed, 'a standard post name of another glyph');
  CheckOutcome(ContentPdf('BT /F1 1 Tf (a) Tj /F2 1 Tf (a) Tj ET', '', '', '/Font << /F1 10 0 R /F2 13 0 R >>',
    [ObjText(10, Font), ObjText(13, '<< /Type /Font /Subtype /TrueType /BaseFont /Arial /Encoding << ' +
    '/BaseEncoding /WinAnsiEncoding /Differences [97 /a] >>' + Simple + Desc + ' >>'), ObjText(11, Prog2),
    StreamObj(12, TtfData([3, 1]), '')]), par_6_2_11_4_1_2, pro_Incomplete,
    'fonts sharing a program with different glyph names');
  Font := '<< /Type /Font /Subtype /TrueType /BaseFont /Arial /Encoding << /BaseEncoding /WinAnsiEncoding ' +
    '/Differences [-5 /a] >>' + Simple + Desc + ' >>';
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfData([3, 1]), '')]), par_6_2_11_4_1_1,
    pro_Incomplete, 'a negative /Differences code makes veraPDF throw');
  Font := '<< /Type /Font /Subtype /TrueType /BaseFont /Arial /Encoding /StandardEncoding' + Simple + Desc + ' >>';
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfData([3, 1]), '')]), par_6_2_11_4_1_1,
    pro_Failed, 'StandardEncoding: veraPDF does not take the program as parsed');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfData([3, 1]), '')]), par_6_2_11_8_1,
    pro_Failed, 'a program veraPDF does not take as parsed gives .notdef');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog2), StreamObj(12, TtfData([3, 1]), '')]), par_6_2_11_4_1_2,
    pro_Incomplete, 'a program not parsed only because of the encoding leaves presence open');
  CheckOutcome(ContentPdf('BT /F1 1 Tf <01> Tj /F2 1 Tf <01> Tj ET', '', '', '/Font << /F1 10 0 R /F2 13 0 R >>',
    [ObjText(10, Font), ObjText(13, Font), ObjText(11, Prog2), StreamObj(12, TtfData([3, 1]), '')]),
    par_6_2_11_4_1_1, pro_Incomplete, 'two fonts sharing a program not parsed because of their encoding');
  Font := '<< /Type /Font /Subtype /TrueType /BaseFont /Arial' + Simple + Desc + ' >>';
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, '<< /Type /FontDescriptor /FontName /Arial /Flags 4 /FontFile2 ' +
    '12 0 R >>'), StreamObj(12, TtfData([1, 0, 3, 1]), '')]), par_6_2_11_6_4, pro_Failed,
    'a symbolic program with two cmaps and no (3,0)');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, '<< /Type /FontDescriptor /FontName /Arial /Flags 4 /FontFile2 ' +
    '12 0 R >>'), StreamObj(12, TtfData([1, 0, 3, 0]), '')]), par_6_2_11_6_4, pro_Passed,
    'a symbolic program with a (3,0) cmap');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, '<< /Type /FontDescriptor /FontName /Arial /Flags 4 /FontFile2 ' +
    '12 0 R >>'), StreamObj(12, TtfData([3, 0]), '')]), par_6_2_11_4_1_2, pro_Passed,
    'a symbolic font: the code in the (3,0) cmap');
  CheckOutcome(Pdf('(b) Tj', Font, [ObjText(11, '<< /Type /FontDescriptor /FontName /Arial /Flags 4 /FontFile2 ' +
    '12 0 R >>'), StreamObj(12, TtfData([3, 0]), '')]), par_6_2_11_4_1_2, pro_Failed,
    'a symbolic font: a code the (3,0) cmap maps to glyph 0');
  CheckOutcome(Pdf('(b) Tj', Font, [ObjText(11, '<< /Type /FontDescriptor /FontName /Arial /Flags 4 /FontFile2 ' +
    '12 0 R >>'), StreamObj(12, TtfData([3, 0]), '')]), par_6_2_11_8_1, pro_Passed,
    'a symbolic font gives no glyph name');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, '<< /Type /FontDescriptor /FontName /Arial /Flags 4 /FontFile2 ' +
    '12 0 R >>'), StreamObj(12, TtfBuild([3, 0], Fmt6($F000, 97), ''), '')]), par_6_2_11_4_1_2, pro_Passed,
    'a symbolic font: a (3,0) cmap from F000');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, '<< /Type /FontDescriptor /FontName /Arial /Flags 4 /FontFile2 ' +
    '12 0 R >>'), StreamObj(12, TtfBuild([3, 0], Fmt6($E000, 97), ''), '')]), par_6_2_11_4_1_2, pro_Failed,
    'a symbolic font: a (3,0) cmap from E000 maps nothing');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, '<< /Type /FontDescriptor /FontName /Arial /Flags 4 /FontFile2 ' +
    '12 0 R >>'), StreamObj(12, TtfData([1, 0]), '')]), par_6_2_11_4_1_2, pro_Passed,
    'a symbolic font: the code in the (1,0) cmap');
  Font := '<< /Type /Font /Subtype /TrueType /BaseFont /Arial /Encoding /WinAnsiEncoding' + Simple + Desc + ' >>';
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Sym)]), par_6_2_11_6_3, pro_Failed, 'a symbolic font with an encoding');
  Font := '<< /Type /Font /Subtype /TrueType /BaseFont /Arial' + Simple + Desc + ' >>';
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Sym)]), par_6_2_11_6_3, pro_Passed, 'a symbolic font without one');
  Font := '<< /Subtype /TrueType /BaseFont /Arial /Encoding /WinAnsiEncoding' + Simple + Desc + ' >>';
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Plain)]), par_6_2_11_2_1, pro_Failed, 'no /Type');
  Font := '<< /Type /Font /Subtype /TrueType /Encoding /WinAnsiEncoding' + Simple + Desc + ' >>';
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Plain)]), par_6_2_11_2_3, pro_Failed, 'no /BaseFont');
  Font := '<< /Type /Font /Subtype /TrueType /BaseFont /Arial /Encoding /WinAnsiEncoding /LastChar 98 ' +
    '/Widths [500 500]' + Desc + ' >>';
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Plain)]), par_6_2_11_2_4, pro_Failed, 'no /FirstChar');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Plain)]), par_6_2_11_2_6, pro_Failed,
    'a missing /FirstChar counts as 0');
  Font := '<< /Type /Font /Subtype /TrueType /BaseFont /Arial /Encoding /WinAnsiEncoding /FirstChar 97 ' +
    '/LastChar 99 /Widths [500 500]' + Desc + ' >>';
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Plain)]), par_6_2_11_2_6, pro_Failed, 'two widths for three codes');
  Font := '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /FontDescriptor 11 0 R >>';
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, '<< /Type /FontDescriptor /FontName /Helvetica /Flags 32 ' +
    '/FontFile 12 0 R >>'), StreamObj(12, 'x', '')]), par_6_2_11_2_4, pro_Incomplete,
    'an embedded standard font may need /FirstChar');
  CheckOutcome(Pdf('(a) Tj', '<< /Type /Font /Subtype /Type3 /CharProcs << >> /FontBBox [0 0 1 1] ' +
    '/FontMatrix [1 0 0 1 0 0] >>', NoExtra), par_6_2_11_2_5, pro_Failed, 'a Type 3 font without /LastChar');
  { CFF programs (glyph 1 "a" of width 500; 248 136 is 500, 14 endchar) }
  Font := '<< /Type /Font /Subtype /Type1 /BaseFont /Arial /FirstChar 97 /LastChar 97 /Widths [500]' + Desc + ' >>';
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, CffBuild(False, [#248#136#14, #248#136#14],
    [66]), ' /Subtype /Type1C')]), par_6_2_11_4_1_1, pro_Passed, 'an embedded CFF program');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, CffBuild(False, [#248#136#14, #248#136#14],
    [66]), ' /Subtype /Type1C /Filter /Foo')]), par_6_2_11_4_1_1, pro_Passed,
    'a CFF program with a filter veraPDF does not know is read undecoded');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, CffBuild(False, [#248#136#14, #248#136#14],
    [66]), ' /Subtype /Type1C /Filter [/FlateDecode /Foo]')]), par_6_2_11_4_1_1, pro_Incomplete,
    'FlateDecode on data that is no zlib stream');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, Copy(CffBuild(False, [#248#136#14,
    #248#136#14], [66]), 1, 30), ' /Subtype /Type1C')]), par_6_2_11_4_1_1, pro_Failed,
    'a truncated CFF program veraPDF rejects');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, #1#0#4#4 + CffIndex(['A']) + Be16(1) + #2 +
    Be16(5) + Be16(2) + 'x' + Be16(0) + Be16(0), ' /Subtype /Type1C')]), par_6_2_11_4_1_1, pro_Incomplete,
    'Top DICT offsets that decrease make veraPDF stop');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, OtfWrap('CFF ', CffBuild(False,
    [#248#136#14, #248#136#14], [66])), ' /Subtype /OpenType')]), par_6_2_11_4_1_1, pro_Passed,
    'an OpenType program with a CFF table');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, OtfWrap('glyf', CffBuild(False,
    [#248#136#14, #248#136#14], [66])), ' /Subtype /OpenType')]), par_6_2_11_4_1_1, pro_Failed,
    'an OpenType program without a CFF table');
  { CharStrings whose second offset is above the third: reading glyph 1
    makes veraPDF stop, for a subset while it reads the program }
  Font := '<< /Type /Font /Subtype /Type1 /BaseFont /ABCDEF+Arial /FirstChar 97 /LastChar 97 /Widths [500]' + Desc +
    ' >>';
  CheckOutcome(Pdf('() Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, SwapBytes(CffBuild(False,
    [#248#136#14, #248#136#14], [66]), #2#0#1#0#4#0#7, #2#0#1#0#7#0#4), ' /Subtype /Type1C')]),
    par_6_2_11_4_1_1, pro_Incomplete, 'a subset whose charstrings make veraPDF stop');
  Font := '<< /Type /Font /Subtype /Type1 /BaseFont /Arial /FirstChar 97 /LastChar 97 /Widths [500]' + Desc + ' >>';
  CheckOutcome(Pdf('() Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, SwapBytes(CffBuild(False,
    [#248#136#14, #248#136#14], [66]), #2#0#1#0#4#0#7, #2#0#1#0#7#0#4), ' /Subtype /Type1C')]),
    par_6_2_11_4_1_1, pro_Passed, 'the same font without a subset tag and without glyphs');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, SwapBytes(CffBuild(False,
    [#248#136#14, #248#136#14], [66]), #2#0#1#0#4#0#7, #2#0#1#0#7#0#4), ' /Subtype /Type1C')]),
    par_6_2_11_4_1_1, pro_Incomplete, 'the same font with glyphs');
  { a FontMatrix too large for a single, in a subset: not decided, no error }
  Font := '<< /Type /Font /Subtype /Type1 /BaseFont /ABCDEF+Arial /FirstChar 97 /LastChar 97 /Widths [500]' + Desc +
    ' >>';
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, CffBuildX('', #30#$4B#$38#$FF#30#$4B#$38#$FF +
    #139#139#139#139#12#7, [#248#136#14, #248#136#14], [66]), ' /Subtype /Type1C')]), par_6_2_11_4_1_1,
    pro_Incomplete, 'a font matrix beyond the singles');
  { no charset: ISOAdobe, here shorter than the 230 glyphs }
  SetLength(Many, 230);
  for I := 0 to 229 do
    Many[I] := #14;
  Font := '<< /Type /Font /Subtype /Type1 /BaseFont /Arial /FirstChar 97 /LastChar 97 /Widths [500]' + Desc + ' >>';
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, CffBuildX('', Cff29(0) + #15, Many, [66]),
    ' /Subtype /Type1C')]), par_6_2_11_4_1_1, pro_Incomplete,
    'a predefined charset shorter than the glyphs makes veraPDF stop');
  Font := '<< /Type /Font /Subtype /Type0 /BaseFont /Arial /Encoding /Identity-H /DescendantFonts [13 0 R] >>';
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, '<< /Type /Font /Subtype /CIDFontType0 /BaseFont /Arial ' +
    '/CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >> /FontDescriptor 11 0 R >>'),
    ObjText(11, Prog3T1), StreamObj(12, CffBuildX(#16#139#139#139#12#30, '', [#248#136#14, #248#136#14], [1]),
    ' /Subtype /CIDFontType0C')]), par_6_2_11_4_1_1, pro_Passed,
    'ROS after an Encoding operator without operands');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, '<< /Type /Font /Subtype /CIDFontType0 /BaseFont /Arial ' +
    '/CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >> /FontDescriptor 11 0 R >>'),
    ObjText(11, Prog3T1), StreamObj(12, CffBuild(True, [#248#136#14, #248#136#14], [1]), ' /Subtype /CIDFontType0C')]),
    par_6_2_11_4_1_1, pro_Passed, 'an embedded CID-keyed CFF program');
  { CID-keyed: an unknown charset format, an FDSelect format or font DICT
    index beyond the tables }
  CidCff := '<< /Type /Font /Subtype /CIDFontType0 /BaseFont /Arial /CIDSystemInfo << /Registry (Adobe) ' +
    '/Ordering (Identity) /Supplement 0 >> /FontDescriptor 11 0 R /DW 500 >>';
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidCff), ObjText(11, Prog3T1), StreamObj(12,
    SwapBytes(CffBuild(True, [#248#136#14, #248#136#14], [1]), #14#0#0#1, #14#7#0#1), ' /Subtype /CIDFontType0C')]),
    par_6_2_11_4_1_2, pro_Failed, 'an unknown charset format of a CID-keyed font');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidCff), ObjText(11, Prog3T1), StreamObj(12,
    SwapBytes(CffBuild(True, [#248#136#14, #248#136#14], [1]), #3#0#1#0#0#0, #9#0#1#0#0#0),
    ' /Subtype /CIDFontType0C')]), par_6_2_11_4_1_1, pro_Failed, 'an unknown FDSelect format');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidCff), ObjText(11, Prog3T1), StreamObj(12,
    SwapBytes(CffBuild(True, [#248#136#14, #248#136#14], [1]), #3#0#1#0#0#0, #3#0#1#0#0#5),
    ' /Subtype /CIDFontType0C')]), par_6_2_11_5_1, pro_Passed, 'a font DICT index beyond the FDArray');
  { simple fonts: an unknown charset format, a charstring without an
    operator, a font matrix }
  Font := '<< /Type /Font /Subtype /Type1 /BaseFont /Arial /FirstChar 97 /LastChar 97 /Widths [500]' + Desc + ' >>';
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, SwapBytes(CffBuild(False, [#248#136#14,
    #248#136#14], [66]), #14#0#0#66, #14#9#0#66), ' /Subtype /Type1C')]), par_6_2_11_4_1_1, pro_Failed,
    'an unknown charset format');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, CffBuild(False, [#248#136#14, #248#136],
    [66]), ' /Subtype /Type1C')]), par_6_2_11_5_1, pro_Failed, 'a charstring without an operator');
  Font := '<< /Type /Font /Subtype /Type1 /BaseFont /Arial /FirstChar 97 /LastChar 97 /Widths [1000]' + Desc + ' >>';
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, CffBuildX('', #30#$0A#$00#$2F#139#139 +
    #30#$0A#$00#$2F#139#139#12#7, [#248#136#14, #248#136#14], [66]), ' /Subtype /Type1C')]), par_6_2_11_5_1,
    pro_Passed, 'a font matrix scales the width');
  { glyphs of Type 1 fonts: glyph 0 of width 700, glyph 1 "a" of width 500;
    without /Encoding the program's Standard encoding names the codes }
  Cff1 := CffBuild(False, [#249#80#14, #248#136#14], [66]);
  Font := '<< /Type /Font /Subtype /Type1 /BaseFont /Arial /FirstChar 97 /LastChar 97 /Widths [500]' + Desc + ' >>';
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, Cff1, ' /Subtype /Type1C')]),
    par_6_2_11_4_1_2, pro_Passed, 'a glyph the Standard encoding of the program names');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, Cff1, ' /Subtype /Type1C')]),
    par_6_2_11_5_1, pro_Passed, 'CFF widths that agree');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, Cff1, ' /Subtype /Type1C')]),
    par_6_2_11_8_1, pro_Passed, 'a code without a name of the dictionary');
  Font := '<< /Type /Font /Subtype /Type1 /BaseFont /Arial /FirstChar 97 /LastChar 97 /Widths [600]' + Desc + ' >>';
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, Cff1, ' /Subtype /Type1C')]),
    par_6_2_11_5_1, pro_Failed, 'CFF widths that differ');
  { a name twice in the charset: the later glyph (width 600) counts }
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, CffBuild(False, [#249#80#14, #248#136#14,
    #248#136#14, #248#236#14], [66, 67, 66]), ' /Subtype /Type1C')]), par_6_2_11_5_1, pro_Passed,
    'a name twice in the charset takes the later glyph');
  { a name the charset lacks: no glyph, the width of glyph 0 }
  Font := '<< /Type /Font /Subtype /Type1 /BaseFont /Arial /FirstChar 98 /LastChar 98 /Widths [700]' + Desc + ' >>';
  CheckOutcome(Pdf('(b) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, Cff1, ' /Subtype /Type1C')]),
    par_6_2_11_4_1_2, pro_Failed, 'a glyph the charset lacks');
  CheckOutcome(Pdf('(b) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, Cff1, ' /Subtype /Type1C')]),
    par_6_2_11_5_1, pro_Passed, 'a name the charset lacks has the width of glyph 0');
  Font := '<< /Type /Font /Subtype /Type1 /BaseFont /Arial /Encoding /WinAnsiEncoding /FirstChar 98 /LastChar 98 ' +
    '/Widths [700]' + Desc + ' >>';
  CheckOutcome(Pdf('(b) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, Cff1, ' /Subtype /Type1C')]),
    par_6_2_11_4_1_2, pro_Failed, 'a WinAnsiEncoding name the charset lacks');
  Font := '<< /Type /Font /Subtype /Type1 /BaseFont /Arial /Encoding << /Differences [98 /a] >> /FirstChar 98 ' +
    '/LastChar 98 /Widths [500]' + Desc + ' >>';
  CheckOutcome(Pdf('(b) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, Cff1, ' /Subtype /Type1C')]),
    par_6_2_11_4_1_2, pro_Passed, 'a /Differences name of the charset');
  CheckOutcome(Pdf('(b) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, Cff1, ' /Subtype /Type1C')]),
    par_6_2_11_5_1, pro_Passed, 'the width of the glyph of a /Differences name');
  Font := '<< /Type /Font /Subtype /Type1 /BaseFont /Arial /Encoding << /Differences [97 /.notdef] >> ' +
    '/FirstChar 97 /LastChar 97 /Widths [700]' + Desc + ' >>';
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, Cff1, ' /Subtype /Type1C')]),
    par_6_2_11_8_1, pro_Failed, 'a /Differences .notdef');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, Cff1, ' /Subtype /Type1C')]),
    par_6_2_11_4_1_2, pro_Passed, '.notdef is in every charset');
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Plain)]), par_6_2_11_8_1, pro_Failed,
    'the names of a Type 1 font without a program');
  Font := '<< /Type /Font /Subtype /Type1 /BaseFont /Arial /Encoding /WinAnsiEncoding /FirstChar 97 /LastChar 97 ' +
    '/Widths [500]' + Desc + ' >>';
  CheckOutcome(Pdf('(a) Tj', Font, [ObjText(11, Plain)]), par_6_2_11_8_1, pro_Passed,
    'a WinAnsiEncoding name of a Type 1 font without a program');
  CheckOutcome(Pdf('(a) Tj', '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding << /Differences ' +
    '[97 /.notdef] >> >>', NoExtra), par_6_2_11_8_1, pro_Incomplete,
    'a standard font without a descriptor takes the encoding of its metrics');
  { an encoding of the program's own maps code 98 to glyph 1; a code it
    leaves out leads to glyph 1 as well }
  Cff2 := CffOwnEncoding([#249#80#14, #248#136#14], [66], #0#1#98);
  Font := '<< /Type /Font /Subtype /Type1 /BaseFont /Arial /FirstChar 98 /LastChar 99 /Widths [500 500]' + Desc + ' >>';
  CheckOutcome(Pdf('(b) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, Cff2, ' /Subtype /Type1C')]),
    par_6_2_11_4_1_2, pro_Passed, 'a glyph of the program''s own encoding');
  CheckOutcome(Pdf('(b) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, Cff2, ' /Subtype /Type1C')]),
    par_6_2_11_5_1, pro_Passed, 'the width of a glyph of the program''s own encoding');
  CheckOutcome(Pdf('(c) Tj', Font, [ObjText(11, Prog3T1), StreamObj(12, Cff2, ' /Subtype /Type1C')]),
    par_6_2_11_5_1, pro_Passed, 'a code the program''s own encoding leaves out has the width of glyph 1');
  { glyphs of an Identity CMap over a CFF program, /DW 500 }
  Font := '<< /Type /Font /Subtype /Type0 /BaseFont /Arial /Encoding /Identity-H /DescendantFonts [13 0 R] >>';
  CidFont := '<< /Type /Font /Subtype /CIDFontType0 /BaseFont /Arial /CIDSystemInfo << /Registry (Adobe) ' +
    '/Ordering (Identity) /Supplement 0 >> /FontDescriptor 11 0 R /DW 500 >>';
  Cff1 := CffBuild(True, [#248#136#14, #248#136#14], [1]);
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidFont), ObjText(11, Prog3T1), StreamObj(12, Cff1,
    ' /Subtype /CIDFontType0C')]), par_6_2_11_4_1_2, pro_Passed, 'a CID of the charset');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidFont), ObjText(11, Prog3T1), StreamObj(12, Cff1,
    ' /Subtype /CIDFontType0C')]), par_6_2_11_5_1, pro_Passed, 'the width of a CID of the charset');
  CheckOutcome(Pdf('<0002> Tj', Font, [ObjText(13, CidFont), ObjText(11, Prog3T1), StreamObj(12, Cff1,
    ' /Subtype /CIDFontType0C')]), par_6_2_11_4_1_2, pro_Failed, 'a CID the charset lacks');
  CheckOutcome(Pdf('<0002> Tj', Font, [ObjText(13, CidFont), ObjText(11, Prog3T1), StreamObj(12, Cff1,
    ' /Subtype /CIDFontType0C')]), par_6_2_11_8_1, pro_Failed, 'a CID the charset lacks is .notdef');
  CheckOutcome(Pdf('<0002> Tj', Font, [ObjText(13, CidFont), ObjText(11, Prog3T1), StreamObj(12, Cff1,
    ' /Subtype /CIDFontType0C')]), par_6_2_11_5_1, pro_Passed, 'a CID the charset lacks has the width /DW');
  CheckOutcome(Pdf('<0000> Tj', Font, [ObjText(13, CidFont), ObjText(11, Prog3T1), StreamObj(12, Cff1,
    ' /Subtype /CIDFontType0C')]), par_6_2_11_8_1, pro_Failed, 'CID 0 of a CID-keyed program is .notdef');
  CheckOutcome(Pdf('<0000> Tj', Font, [ObjText(13, CidFont), ObjText(11, Prog3T1), StreamObj(12, Cff1,
    ' /Subtype /CIDFontType0C')]), par_6_2_11_4_1_2, pro_Passed, 'code 0 counts as present');
  { a program that is not CID-keyed: the CIDs are glyph IDs }
  Cff1 := CffBuild(False, [#248#136#14, #248#136#14], [66]);
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidFont), ObjText(11, Prog3T1), StreamObj(12, Cff1,
    ' /Subtype /CIDFontType0C')]), par_6_2_11_4_1_2, pro_Passed, 'a CID below the number of glyphs');
  CheckOutcome(Pdf('<0005> Tj', Font, [ObjText(13, CidFont), ObjText(11, Prog3T1), StreamObj(12, Cff1,
    ' /Subtype /CIDFontType0C')]), par_6_2_11_4_1_2, pro_Failed, 'a CID beyond the glyphs');
  CheckOutcome(Pdf('<0005> Tj', Font, [ObjText(13, CidFont), ObjText(11, Prog3T1), StreamObj(12, Cff1,
    ' /Subtype /CIDFontType0C')]), par_6_2_11_5_1, pro_Failed, 'a CID beyond the glyphs has the default width 0');
  CheckOutcome(Pdf('<0000> Tj', Font, [ObjText(13, CidFont), ObjText(11, Prog3T1), StreamObj(12, Cff1,
    ' /Subtype /CIDFontType0C')]), par_6_2_11_8_1, pro_Passed, 'CID 0 is the glyph the program''s encoding names');
  { 6.2.11.4.2-2: the /CIDSet (object 14) of a subset; CID 1 is bit $40 }
  Font := '<< /Type /Font /Subtype /Type0 /BaseFont /ABCDEF+Arial /Encoding /Identity-H /DescendantFonts [13 0 R] >>';
  CidFont := '<< /Type /Font /Subtype /CIDFontType0 /BaseFont /ABCDEF+Arial /CIDSystemInfo << /Registry (Adobe) ' +
    '/Ordering (Identity) /Supplement 0 >> /FontDescriptor 11 0 R /DW 500 >>';
  CidDesc := '<< /Type /FontDescriptor /FontName /ABCDEF+Arial /Flags 32 /FontFile3 12 0 R /CIDSet 14 0 R >>';
  Cff1 := CffBuild(True, [#248#136#14, #248#136#14], [1]);
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidFont), ObjText(11, CidDesc), StreamObj(12, Cff1,
    ' /Subtype /CIDFontType0C'), StreamObj(14, #$40, '')]), par_6_2_11_4_2_2, pro_Passed,
    'a /CIDSet with the CIDs of the charset');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidFont), ObjText(11, CidDesc), StreamObj(12, Cff1,
    ' /Subtype /CIDFontType0C'), StreamObj(14, #$C0, '')]), par_6_2_11_4_2_2, pro_Passed, 'bit 0 does not count');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidFont), ObjText(11, CidDesc), StreamObj(12, Cff1,
    ' /Subtype /CIDFontType0C'), StreamObj(14, #$00, '')]), par_6_2_11_4_2_2, pro_Failed,
    'a /CIDSet without a CID of the charset');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidFont), ObjText(11, CidDesc), StreamObj(12, Cff1,
    ' /Subtype /CIDFontType0C'), StreamObj(14, '', '')]), par_6_2_11_4_2_2, pro_Failed, 'an empty /CIDSet');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidFont), ObjText(11, CidDesc), StreamObj(12, Cff1,
    ' /Subtype /CIDFontType0C'), StreamObj(14, #$60, '')]), par_6_2_11_4_2_2, pro_Failed,
    'a /CIDSet with a CID the charset lacks');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidFont), ObjText(11, CidDesc), StreamObj(12, Cff1,
    ' /Subtype /CIDFontType0C'), StreamObj(14, ZlibStored(#$40, False), ' /Filter /FlateDecode')]),
    par_6_2_11_4_2_2, pro_Passed, 'a short /CIDSet with a filter');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidFont), ObjText(11, CidDesc), StreamObj(12, Cff1,
    ' /Subtype /CIDFontType0C'), StreamObj(14, ZlibStored(#$40 + Zeros(2048), False), ' /Filter /FlateDecode')]),
    par_6_2_11_4_2_2, pro_Incomplete, 'veraPDF may cut a long filtered /CIDSet short');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidFont), ObjText(11, CidDesc), StreamObj(12, Cff1,
    ' /Subtype /CIDFontType0C'), StreamObj(14, #$40 + Zeros(20000) + #$FF, '')]), par_6_2_11_4_2_2, pro_Passed,
    'veraPDF reads 16384 bytes of the /CIDSet');
  CheckOutcome(Pdf('<0001> Tj', '<< /Type /Font /Subtype /Type0 /BaseFont /Arial /Encoding /Identity-H ' +
    '/DescendantFonts [13 0 R] >>', [ObjText(13, '<< /Type /Font /Subtype /CIDFontType0 /BaseFont /Arial ' +
    '/CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >> /FontDescriptor 11 0 R /DW 500 >>'),
    ObjText(11, CidDesc), StreamObj(12, Cff1, ' /Subtype /CIDFontType0C'), StreamObj(14, #$00, '')]),
    par_6_2_11_4_2_2, pro_Passed, 'a font without a subset tag');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidFont), ObjText(11, CidDesc), StreamObj(12, #0,
    ' /Subtype /CIDFontType0C'), StreamObj(14, #$00, '')]), par_6_2_11_4_2_2, pro_Passed,
    'a program veraPDF rejects');
  { a CFF program that is not CID-keyed has no CIDs }
  Cff1 := CffBuild(False, [#248#136#14, #248#136#14], [66]);
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidFont), ObjText(11, CidDesc), StreamObj(12, Cff1,
    ' /Subtype /CIDFontType0C'), StreamObj(14, #$40, '')]), par_6_2_11_4_2_2, pro_Failed,
    'a CID set for a program that is not CID-keyed');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidFont), ObjText(11, CidDesc), StreamObj(12, Cff1,
    ' /Subtype /CIDFontType0C'), StreamObj(14, #$80, '')]), par_6_2_11_4_2_2, pro_Passed,
    'only CID 0 for a program that is not CID-keyed');
  { a TrueType program with two glyphs and two metrics }
  CidFont := '<< /Type /Font /Subtype /CIDFontType2 /BaseFont /ABCDEF+Arial /CIDSystemInfo << /Registry (Adobe) ' +
    '/Ordering (Identity) /Supplement 0 >> /FontDescriptor 11 0 R /CIDToGIDMap /Identity >>';
  CidDesc := '<< /Type /FontDescriptor /FontName /ABCDEF+Arial /Flags 32 /FontFile2 12 0 R /CIDSet 14 0 R >>';
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidFont), ObjText(11, CidDesc), StreamObj(12, TtfData(NoPairs),
    ''), StreamObj(14, #$40, '')]), par_6_2_11_4_2_2, pro_Passed, 'the CIDs of a TrueType program');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidFont), ObjText(11, CidDesc), StreamObj(12, TtfData(NoPairs),
    ''), StreamObj(14, #$00, '')]), par_6_2_11_4_2_2, pro_Failed, 'a /CIDSet without a CID of the metrics');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidFont), ObjText(11, CidDesc), StreamObj(12, TtfData(NoPairs),
    ''), StreamObj(14, #$60, '')]), par_6_2_11_4_2_2, pro_Failed, 'a CID beyond the glyphs of a TrueType program');
  { without a maxp table the number of metrics is the number of glyphs }
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidFont), ObjText(11, CidDesc), StreamObj(12,
    SwapBytes(TtfData(NoPairs), 'maxp', 'zzzz'), ''), StreamObj(14, #$40, '')]), par_6_2_11_4_2_2, pro_Passed,
    'the CIDs of a TrueType program without maxp');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidFont), ObjText(11, CidDesc), StreamObj(12,
    SwapBytes(TtfData(NoPairs), 'maxp', 'zzzz'), ''), StreamObj(14, #$60, '')]), par_6_2_11_4_2_2, pro_Failed,
    'a CID beyond the metrics of a TrueType program without maxp');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidFont), ObjText(11, CidDesc), StreamObj(12, TtfData(NoPairs),
    ''), StreamObj(14, #$40, ' /Filter /Foo')]), par_6_2_11_4_2_2, pro_Passed,
    'a /CIDSet with a filter veraPDF does not know is read undecoded');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidFont), ObjText(11, CidDesc), StreamObj(12, TtfData(NoPairs),
    ' /Filter /Foo'), StreamObj(14, #$40, '')]), par_6_2_11_4_2_2, pro_Passed,
    'a TrueType program with a filter veraPDF does not know is read undecoded');
  { a /CIDToGIDMap stream (object 15): CID 1 to glyph 1, CID 2 to glyph 5 }
  CidFont := '<< /Type /Font /Subtype /CIDFontType2 /BaseFont /ABCDEF+Arial /CIDSystemInfo << /Registry (Adobe) ' +
    '/Ordering (Identity) /Supplement 0 >> /FontDescriptor 11 0 R /CIDToGIDMap 15 0 R >>';
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidFont), ObjText(11, CidDesc), StreamObj(12, TtfData(NoPairs),
    ''), StreamObj(14, #$40, ''), StreamObj(15, #0#0#0#1#0#5, '')]), par_6_2_11_4_2_2, pro_Passed,
    'the CIDs a /CIDToGIDMap maps to glyphs of the program');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidFont), ObjText(11, CidDesc), StreamObj(12, TtfData(NoPairs),
    ''), StreamObj(14, #$60, ''), StreamObj(15, #0#0#0#1#0#5, '')]), par_6_2_11_4_2_2, pro_Failed,
    'a CID the /CIDToGIDMap maps beyond the glyphs');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, CidFont), ObjText(11, CidDesc), StreamObj(12, TtfData(NoPairs),
    ''), StreamObj(14, #$40, ''), StreamObj(15, #0#0#0#1, ' /Filter /Foo')]), par_6_2_11_4_1_2, pro_Failed,
    'a /CIDToGIDMap with a filter veraPDF does not know reads as empty');
  { composite fonts }
  Font := '<< /Type /Font /Subtype /Type0 /BaseFont /Arial /Encoding /Identity-H /DescendantFonts [13 0 R] >>';
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, Cid + ' >>'), ObjText(11, Prog2), StreamObj(12, 'x', '')]),
    par_6_2_11_3_2_1, pro_Passed, 'a rejected CIDFontType2 program needs no /CIDToGIDMap');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, Cid + ' >>'), ObjText(11, Prog2),
    StreamObj(12, TtfData(NoPairs), '')]), par_6_2_11_3_2_1, pro_Failed,
    'an embedded CIDFontType2 without /CIDToGIDMap');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, '<< /Type /Font /Subtype /CIDFontType2 /CIDSystemInfo << ' +
    '/Registry (Adobe) /Ordering (Japan1) /Supplement 2 >> /FontDescriptor 11 0 R >>'), ObjText(11, Prog2),
    StreamObj(12, TtfData(NoPairs), '')]), par_6_2_11_3_2_1, pro_Incomplete,
    'a parsed CIDFont program without a /BaseFont name makes veraPDF throw');
  { glyphs of an Identity CMap over a TrueType program with two glyphs of
    width 500 }
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, Cid + ' /DW 500 >>'), ObjText(11, Prog2),
    StreamObj(12, TtfData(NoPairs), '')]), par_6_2_11_4_1_2, pro_Passed, 'a glyph present');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, Cid + ' /DW 500 >>'), ObjText(11, Prog2),
    StreamObj(12, TtfData(NoPairs), '')]), par_6_2_11_5_1, pro_Passed, 'equal widths');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, Cid + ' /DW 500 >>'), ObjText(11, Prog2),
    StreamObj(12, TtfData(NoPairs), '')]), par_6_2_11_8_1, pro_Passed, 'no .notdef');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, Cid + ' /W [1 [600]] >>'), ObjText(11, Prog2),
    StreamObj(12, TtfData(NoPairs), '')]), par_6_2_11_5_1, pro_Failed, 'widths that differ');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, Cid + ' /W [0 5 500.5] >>'), ObjText(11, Prog2),
    StreamObj(12, TtfData(NoPairs), '')]), par_6_2_11_5_1, pro_Passed, 'a /W range within the tolerance');
  CheckOutcome(Pdf('<0005> Tj', Font, [ObjText(13, Cid + ' /DW 500 >>'), ObjText(11, Prog2),
    StreamObj(12, TtfData(NoPairs), '')]), par_6_2_11_4_1_2, pro_Failed, 'a CID beyond the glyphs');
  CheckOutcome(Pdf('3 Tr <0005> Tj', Font, [ObjText(13, Cid + ' /DW 500 >>'), ObjText(11, Prog2),
    StreamObj(12, TtfData(NoPairs), '')]), par_6_2_11_4_1_2, pro_Passed, 'invisible glyphs need not be present');
  CheckOutcome(Pdf('3 Tr <0005> Tj', Font, [ObjText(13, Cid + ' /DW 500 >>'), ObjText(11, Prog2),
    StreamObj(12, TtfData(NoPairs), '')]), par_6_2_11_8_1, pro_Failed, '.notdef also in mode 3');
  CheckOutcome(Pdf('<0000> Tj', Font, [ObjText(13, Cid + ' /DW 500 >>'), ObjText(11, Prog2),
    StreamObj(12, TtfData(NoPairs), '')]), par_6_2_11_8_1, pro_Failed, 'CID 0 is .notdef');
  CheckOutcome(Pdf('<0000> Tj', Font, [ObjText(13, Cid + ' /DW 500 >>'), ObjText(11, Prog2),
    StreamObj(12, TtfData(NoPairs), '')]), par_6_2_11_4_1_2, pro_Passed, 'code 0 counts as present');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, Cid + ' /W [/a [500]] >>'), ObjText(11, Prog2),
    StreamObj(12, TtfData(NoPairs), '')]), par_6_2_11_2_1, pro_Incomplete,
    'a /W group without a first CID makes veraPDF throw');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, Cid + ' /DW 500 /CIDToGIDMap 14 0 R >>'), ObjText(11, Prog2),
    StreamObj(12, TtfData(NoPairs), ''), StreamObj(14, #0#0#0#7, '')]), par_6_2_11_4_1_2, pro_Failed,
    'a /CIDToGIDMap to a glyph beyond the program');
  CheckOutcome(ContentPdf('BT /F1 1 Tf <0005> Tj ET /Fm1 Do', '', '', '/Font << /F1 10 0 R >> /XObject << /Fm1 15 0 R >>',
    [ObjText(10, Font), ObjText(13, Cid + ' /DW 500 >>'), ObjText(11, Prog2), StreamObj(12, TtfData(NoPairs), ''),
    StreamObj(15, 'BT /F1 1 Tf <0001> Tj ET', ' /Type /XObject /Subtype /Form /BBox [0 0 1 1] /Resources << /Font ' +
    '<< /F1 10 0 R >> >>')]), par_6_2_11_4_1_2, pro_Incomplete, 'a font shown in two contexts');
  CheckOutcome(Pdf('<> Tj', Font, [ObjText(13, Cid + ' /W [/a [500]] >>'), ObjText(11, Prog2),
    StreamObj(12, TtfData(NoPairs), '')]), par_6_2_11_2_1, pro_Passed, 'a /W veraPDF cannot read but no glyph shown');
  CheckOutcome(Pdf('<00> Tj', Font, [ObjText(13, Cid + ' /DW 500 >>'), ObjText(11, Prog2),
    StreamObj(12, TtfData(NoPairs), '')]), par_6_2_11_4_1_2, pro_Failed, 'a single last byte is read with FF');
  CheckOutcome(Pdf('[(x) <0005>] TJ', Font, [ObjText(13, Cid + ' /DW 500 >>'), ObjText(11, Prog2),
    StreamObj(12, TtfData(NoPairs), '')]), par_6_2_11_4_1_2, pro_Failed, 'the strings of a TJ array');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, Cid + ' /DW /a >>'), ObjText(11, Prog2),
    StreamObj(12, TtfData(NoPairs), '')]), par_6_2_11_5_1, pro_Failed, 'a /DW that is no number gives 1000');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, Cid + ' /W [1 [500] 1 1 600] >>'), ObjText(11, Prog2),
    StreamObj(12, TtfData(NoPairs), '')]), par_6_2_11_5_1, pro_Passed, 'a single width wins over a range');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, Cid + ' /W [0 3 500 1 1 600] >>'), ObjText(11, Prog2),
    StreamObj(12, TtfData(NoPairs), '')]), par_6_2_11_5_1, pro_Passed, 'the first range wins');
  CheckOutcome(Pdf('<0005> Tj', '<< /Type /Font /Subtype /Type0 /BaseFont /Arial /Encoding /Identity-V ' +
    '/DescendantFonts [13 0 R] >>', [ObjText(13, Cid + ' /DW 500 >>'), ObjText(11, Prog2),
    StreamObj(12, TtfData(NoPairs), '')]), par_6_2_11_4_1_2, pro_Failed, 'Identity-V');
  CheckOutcome(Pdf('<0002> Tj', Font, [ObjText(13, Cid + ' /W [1 99999999999999999999 600 2 [700]] >>'),
    ObjText(11, Prog2), StreamObj(12, TtfData(NoPairs), '')]), par_6_2_11_5_1, pro_Incomplete,
    'an integer beyond 64 bits in /W');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, Cid + ' /CIDToGIDMap /Identity >>'), ObjText(11, Prog2),
    StreamObj(12, 'x', '')]), par_6_2_11_3_2_1, pro_Passed, 'a CIDFontType2 with /CIDToGIDMap');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, Cid + ' >>'), ObjText(11, Plain)]), par_6_2_11_4_1_1,
    pro_Failed, 'a CIDFont without a program');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, Cid + ' >>'), ObjText(11, Plain)]), par_6_2_11_3_1_1,
    pro_Passed, 'an Identity CMap');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, '<< /Type /Font /Subtype /CIDFontType3 /BaseFont /Arial >>')]),
    par_6_2_11_2_2, pro_Failed, 'a descendant of /Subtype /CIDFontType3');
  Font := '<< /Type /Font /Subtype /Type0 /BaseFont /Arial /Encoding /UniJIS-UCS2-H /DescendantFonts [13 0 R] >>';
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, Cid + ' >>'), ObjText(11, Plain)]), par_6_2_11_3_1_1,
    pro_Passed, 'Japan1 supplement 2 with a CMap of supplement 4');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, '<< /Type /Font /Subtype /CIDFontType2 /BaseFont /Arial ' +
    '/CIDSystemInfo << /Registry (Adobe) /Ordering (Japan1) /Supplement 5 >> /FontDescriptor 11 0 R >>'),
    ObjText(11, Plain)]), par_6_2_11_3_1_1, pro_Failed, 'a CIDFont supplement above the CMap''s');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, '<< /Type /Font /Subtype /CIDFontType2 /BaseFont /Arial ' +
    '/CIDSystemInfo << /Registry (Adobe) /Ordering (GB1) /Supplement 0 >> /FontDescriptor 11 0 R >>'),
    ObjText(11, Plain)]), par_6_2_11_3_1_1, pro_Failed, 'another ordering');
  Font := '<< /Type /Font /Subtype /Type0 /BaseFont /Arial /Encoding /Foo-H /DescendantFonts [13 0 R] >>';
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, Cid + ' >>'), ObjText(11, Plain)]), par_6_2_11_3_3_1,
    pro_Failed, 'a CMap that is neither predefined nor embedded');
  Font := '<< /Type /Font /Subtype /Type0 /BaseFont /Arial /Encoding 14 0 R /DescendantFonts [13 0 R] >>';
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, Cid + ' >>'), ObjText(11, Plain), StreamObj(14, 'x',
    ' /Type /CMap /CMapName /Custom /UseCMap 15 0 R'), StreamObj(15, 'x', ' /Type /CMap /CMapName /Custom2')]),
    par_6_2_11_3_3_3, pro_Failed, 'an embedded CMap named by /UseCMap');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, Cid + ' >>'), ObjText(11, Plain), StreamObj(14, 'x',
    ' /Type /CMap /CMapName /Custom /UseCMap 15 0 R'), StreamObj(15, 'x', ' /Type /CMap /CMapName /Custom2')]),
    par_6_2_11_3_3_1, pro_Passed, 'embedded CMaps are allowed');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, Cid + ' >>'), ObjText(11, Plain), StreamObj(14, 'x',
    ' /Type /CMap /CMapName /Custom /UseCMap /90ms-RKSJ-H')]), par_6_2_11_3_3_3, pro_Passed,
    'a predefined CMap named by /UseCMap');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, Cid + ' >>'), ObjText(11, Plain), StreamObj(14, 'x',
    ' /Type /CMap /CMapName /Custom /UseCMap 14 0 R')]), par_6_2_11_3_3_1, pro_Incomplete,
    'a /UseCMap loop makes veraPDF throw');
  CheckOutcome(Pdf('<0001> Tj', '<< /Type /Font /Subtype /Type0 /BaseFont /Arial /DescendantFonts [13 0 R] >>',
    [ObjText(13, Cid + ' >>'), ObjText(11, Plain)]), par_6_2_11_2_1, pro_Incomplete,
    'a Type 0 font without /Encoding makes veraPDF throw');
  CheckOutcome(ContentPdf('BT (a) Tj ET', '', '', '', NoExtra), par_6_2_11_2_1, pro_Passed,
    'text without a font has no font to check');
  { a font shown in several rendering modes }
  CheckOutcome(Pdf('3 Tr (a) Tj 0 Tr (b) Tj', Helv, NoExtra), par_6_2_11_4_1_1, pro_Incomplete,
    'a font shown invisibly and visibly');
  CheckOutcome(Pdf('(a) Tj', '<< /Type /Font /Subtype /TrueType /BaseFont /Arial /Encoding [1]' + Simple + Desc +
    ' >>', [ObjText(11, Plain)]), par_6_2_11_6_2, pro_Incomplete, 'an /Encoding array makes veraPDF throw');
  CheckOutcome(Pdf('(a) Tj', '<< /Type /Font /Subtype /TrueType /BaseFont /Arial /Encoding /WinAnsiEncoding' +
    Simple + Desc + ' >>', [ObjText(11, Prog3T1), StreamObj(12, 'x', ' /Subtype /')]), par_6_2_11_2_7,
    pro_Failed, 'an empty name as program subtype');
  CheckOutcome(Pdf('(a) Tj', '<< /Type /Font /Subtype /TrueType /BaseFont /Arial /Encoding /WinAnsiEncoding ' +
    '/FirstChar -10000000000000000000 /LastChar 98 /Widths [500 500]' + Desc + ' >>', [ObjText(11, Plain)]),
    par_6_2_11_2_6, pro_Incomplete, 'a /FirstChar far out of range');
  CheckOutcome(Pdf('(a) Tj', '<< /Type /Font /Subtype /Type3 /CharProcs << >> /FontBBox [0 0 1 1] ' +
    '/FontMatrix [1 0 0 1 0 0] /FirstChar 97 /LastChar 98 /Widths [1] >>', NoExtra), par_6_2_11_2_6, pro_Failed,
    'a Type 3 font with too few widths');
  CheckOutcome(Pdf('(a) Tj', '<< /Type /Font /Subtype /Type1 /FirstChar 97 /LastChar 98 /Widths [1 1]' + Desc +
    ' >>', [ObjText(11, '<< /Type /FontDescriptor /Flags 32 /FontFile 12 0 R >>'), StreamObj(12, 'x', '')]),
    par_6_2_11_2_3, pro_Incomplete, 'a Type 1 program without a /BaseFont name leaves every rule open');
  Font := '<< /Type /Font /Subtype /Type0 /BaseFont /Arial /Encoding /Identity-H /DescendantFonts [13 0 R] >>';
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, '<< /Type /Font /Subtype /TrueType /BaseFont /Arial ' +
    '/FontDescriptor 11 0 R >>'), ObjText(11, Plain)]), par_6_2_11_2_2, pro_Passed,
    'a descendant of /Subtype /TrueType');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, '<< /Type /Font /Subtype /Type1 /BaseFont /Arial ' +
    '/FontDescriptor 11 0 R >>'), ObjText(11, Prog3T1), StreamObj(12, 'x', ' /Subtype /CIDFontType0C')]),
    par_6_2_11_4_1_1, pro_Failed, 'a descendant takes the CIDFont program path (a CFF program veraPDF rejects)');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, Cid + ' >>'), ObjText(11, Prog3T1),
    StreamObj(12, 'x', ' /Subtype (x)')]), par_6_2_11_4_1_1, pro_Incomplete,
    'a program /Subtype that is no name makes veraPDF throw');
  CheckOutcome(Pdf('<0001> Tj', '<< /Type /Font /Subtype /Type0 /BaseFont /Arial /Encoding /Identity-H >>',
    NoExtra), par_6_2_11_2_1, pro_Failed, 'a Type 0 font without a descendant');
  CheckOutcome(Pdf('<0001> Tj', '<< /Type /Font /Subtype /Type0 /BaseFont /Arial /Encoding [/Identity-H] ' +
    '/DescendantFonts [13 0 R] >>', [ObjText(13, Cid + ' >>'), ObjText(11, Plain)]), par_6_2_11_3_1_1,
    pro_Incomplete, 'a Type 0 /Encoding array makes veraPDF throw');
  Font := '<< /Type /Font /Subtype /Type0 /BaseFont /Arial /Encoding /UniJIS-UCS2-H /DescendantFonts [13 0 R] >>';
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, '<< /Type /Font /Subtype /CIDFontType2 /BaseFont /Arial ' +
    '/CIDSystemInfo << /Registry (Ad' + #$C3#$B6 + 'be) /Ordering (Japan1) /Supplement 0 >> ' +
    '/FontDescriptor 11 0 R >>'), ObjText(11, Plain)]), par_6_2_11_3_1_1, pro_Incomplete,
    'a registry beyond ASCII is not decided');
  CheckOutcome(Pdf('<0001> Tj', Font, [ObjText(13, '<< /Type /Font /Subtype /CIDFontType2 /BaseFont /Arial ' +
    '/CIDSystemInfo << /Registry /Adobe /Ordering /Japan1 /Supplement 0 >> /FontDescriptor 11 0 R >>'),
    ObjText(11, Plain)]), par_6_2_11_3_1_1, pro_Failed, 'registry and ordering as names');
  CheckOutcome(Pdf('<0001> Tj', '<< /Subtype /Type0 /Encoding /Identity-H /DescendantFonts [13 0 R] >>',
    [ObjText(13, Cid + ' >>'), ObjText(11, Plain)]), par_6_2_11_2_1, pro_Passed,
    'a Type 0 font without /Type and /BaseFont');
  CheckOutcome(Pdf('(a) Tj', '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /FontDescriptor [11 0 R] >>',
    [ObjText(11, Plain)]), par_6_2_11_4_1_1, pro_Failed, 'a font descriptor given as an array');
  Font := '<< /Type /Font /Subtype /TrueType /BaseFont /Arial' + Simple + Desc;
  CheckOutcome(Pdf('(a) Tj', Font + ' /Encoding << /BaseEncoding /WinAnsiEncoding /Differences [97 /.notdef] >> >>', [ObjText(11, Prog2),
    StreamObj(12, TtfData([3, 1]), '')]), par_6_2_11_6_2, pro_Passed, '.notdef in /Differences');
  CheckOutcome(Pdf('(a) Tj', Font + ' /Encoding << /BaseEncoding /WinAnsiEncoding /Differences [97 /foo] >> >>', [ObjText(11, Prog2),
    StreamObj(12, TtfData([3, 1]), '')]), par_6_2_11_6_2, pro_Failed, 'a name outside the list in /Differences');
  Font := '<< /Type /Font /Subtype /TrueType /BaseFont /Arial /Encoding /WinAnsiEncoding /FirstChar 97 /LastChar 98' +
    Desc;
  CheckOutcome(Pdf('(a) Tj', Font + ' /Widths [(' + RepeatedText('x', 500) + ') 500] >>', [ObjText(11, Prog2),
    StreamObj(12, TtfData([3, 1]), '')]), par_6_2_11_5_1, pro_Passed, 'a width string counts by its length');
  CheckOutcome(Pdf('(a) Tj', Font + ' /Widths [/a 500] >>', [ObjText(11, Prog2),
    StreamObj(12, TtfData([3, 1]), '')]), par_6_2_11_5_1, pro_Failed, 'a width name counts as 0');
  CheckOutcome(Pdf('(a) Tj', '<< /Type /Font /Subtype /Type1 /BaseFont /+ /FirstChar 97 /LastChar 97 /Widths [500]' +
    Desc + ' >>', [ObjText(11, Prog3T1), StreamObj(12, CffBuild(False, [#248#136#14, #248#136#14], [66]),
    ' /Subtype /Type1C')]), par_6_2_11_4_1_1, pro_Failed, 'a /BaseFont of only + builds no program');
  CheckOutcome(Pdf('(a) Tj', '<< /Type /Font /Subtype /Type1 /FirstChar 97 /LastChar 97 /Widths [500]' +
    Desc + ' >>', [ObjText(11, Prog3T1), StreamObj(12, CffBuild(False, [#248#136#14, #248#136#14], [66]),
    ' /Subtype /Type1C')]), par_6_2_11_4_1_1, pro_Failed, 'a CFF program needs a /BaseFont name');
  CheckOutcome(Pdf('(a) Tj', '<< /Type /Font /Subtype /Type1 /BaseFont /ABCDEF+Arial /FirstChar 97 /LastChar 97 ' +
    '/Widths [500]' + Desc + ' >>', [ObjText(11, '<< /Type /FontDescriptor /FontName /ABCDEF+Arial /Flags 32 ' +
    '/CharSet (/a) /FontFile3 12 0 R >>'), StreamObj(12, CffBuild(True, [#248#136#14, #248#136#14], [1]),
    ' /Subtype /Type1C')]), par_6_2_11_4_1_1, pro_Incomplete,
    'a /CharSet of a subset over a CID-keyed program makes veraPDF stop');
end;

{ The filters of a font program, a /CIDSet and a /CIDToGIDMap as veraPDF
  reads them: a CFF program it reads passes 6.2.11.4.1-1, a /CIDSet with
  bit 1 passes 6.2.11.4.2-2 (bits 1 and 2 fail it), a /CIDToGIDMap it reads
  as empty fails 6.2.11.4.1-2. }
procedure TestPdfAProgramFilters;
const
  Desc = ' /FontDescriptor 11 0 R';
  Prog3T1 = '<< /Type /FontDescriptor /FontName /Arial /Flags 32 /FontFile3 12 0 R >>';
  Type1 = '<< /Type /Font /Subtype /Type1 /BaseFont /Arial /FirstChar 97 /LastChar 97 /Widths [500]' + Desc + ' >>';
  Type0 = '<< /Type /Font /Subtype /Type0 /BaseFont /ABCDEF+Arial /Encoding /Identity-H /DescendantFonts [13 0 R] >>';
  CidDesc = '<< /Type /FontDescriptor /FontName /ABCDEF+Arial /Flags 32 /FontFile2 12 0 R /CIDSet 14 0 R >>';
  NoPairs: array[0..0] of Integer = (0);
  Map = #0#0#0#1#0#5;
var
  K, Z, Long: AnsiString;

  function Pdf(const AText, AFont: AnsiString; const AMore: array of AnsiString): AnsiString;
  var
    Extra: array of AnsiString;
    I: Integer;
  begin
    Extra := nil;
    SetLength(Extra, Length(AMore) + 1);
    Extra[0] := ObjText(10, AFont);
    for I := 0 to Integer(High(AMore)) do
      Extra[I + 1] := AMore[I];
    Result := ContentPdf('BT /F1 1 Tf ' + AText + ' ET', '', '', '/Font << /F1 10 0 R >>', Extra);
  end;

  { a CFF program (FontFile3) }
  procedure C(const AData, ADict: AnsiString; AExpected: TLandrixEInvoicePdfARuleOutcome; const AMessage: string);
  begin
    CheckOutcome(Pdf('(a) Tj', Type1, [ObjText(11, Prog3T1), StreamObj(12, AData, ' /Subtype /Type1C' + ADict)]),
      par_6_2_11_4_1_1, AExpected, AMessage);
  end;

  { the /CIDSet of a TrueType program with two glyphs }
  procedure S(const AData, ADict: AnsiString; AExpected: TLandrixEInvoicePdfARuleOutcome; const AMessage: string);
  begin
    CheckOutcome(Pdf('<0001> Tj', Type0, [ObjText(13, '<< /Type /Font /Subtype /CIDFontType2 /BaseFont ' +
      '/ABCDEF+Arial /CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >>' + Desc +
      ' /CIDToGIDMap /Identity >>'), ObjText(11, CidDesc), StreamObj(12, TtfData(NoPairs), ''),
      StreamObj(14, AData, ADict)]), par_6_2_11_4_2_2, AExpected, AMessage);
  end;

  { a /CIDToGIDMap stream: CID 1 to glyph 1, CID 2 to glyph 5 }
  procedure M(const AData, ADict: AnsiString; AExpected: TLandrixEInvoicePdfARuleOutcome; const AMessage: string);
  begin
    CheckOutcome(Pdf('<0001> Tj', Type0, [ObjText(13, '<< /Type /Font /Subtype /CIDFontType2 /BaseFont ' +
      '/ABCDEF+Arial /CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >>' + Desc +
      ' /CIDToGIDMap 15 0 R >>'), ObjText(11, CidDesc), StreamObj(12, TtfData(NoPairs), ''),
      StreamObj(14, #$40, ''), StreamObj(15, AData, ADict)]), par_6_2_11_4_1_2, AExpected, AMessage);
  end;

begin
  K := CffBuild(False, [#248#136#14, #248#136#14], [66]);
  Z := ZlibStored(K, False);
  { a filter veraPDF has no decoder for here passes the bytes on, anywhere }
  C(K, ' /Filter /AHx', pro_Passed, 'the short form AHx passes a font program on');
  C(K, ' /Filter /Fl', pro_Passed, 'the short form Fl passes a font program on');
  C(K, ' /Filter /JPXDecode', pro_Passed, 'JPXDecode passes a font program on');
  C(K, ' /Filter [/Foo /Bar]', pro_Passed, 'two unknown filters pass a font program on');
  C(Z, ' /Filter [/Foo /FlateDecode]', pro_Passed, 'an unknown filter before FlateDecode');
  C(Z, ' /Filter [/AHx /FlateDecode]', pro_Passed, 'the short form AHx before FlateDecode');
  C(Z, ' /Filter [/DCTDecode /FlateDecode]', pro_Passed, 'DCTDecode before FlateDecode');
  C(Z, ' /Filter [/FlateDecode /Fl]', pro_Passed, 'the short form Fl after FlateDecode');
  { Crypt passes the bytes on whatever its name }
  C(K, ' /Filter /Crypt /DecodeParms << /Name /Std >>', pro_Passed, 'Crypt with another name on a font program');
  C(Z, ' /Filter [/Crypt /FlateDecode] /DecodeParms [<< /Name /Std >> null]', pro_Passed,
    'Crypt with another name before FlateDecode');
  { decode parameters that do not fit the filters: the stored bytes }
  C(K, ' /Filter /FlateDecode /DecodeParms [null null]', pro_Passed,
    'two decode parameters for one filter: the stored bytes');
  C(Z, ' /Filter /FlateDecode /DecodeParms [null null]', pro_Failed,
    'two decode parameters for one filter: not inflated');
  C(K, ' /Filter [/FlateDecode /FlateDecode] /DecodeParms << >>', pro_Passed,
    'a dictionary of decode parameters for two filters: the stored bytes');
  C(K, ' /Filter [/FlateDecode] /DecodeParms []', pro_Passed, 'no decode parameters for one filter: the stored bytes');
  C(K, ' /Filter [/FlateDecode] /DecodeParms [5]', pro_Passed,
    'a decode parameter that is no dictionary: the stored bytes');
  { a /Predictor that counts as none }
  C(Z, ' /Filter /FlateDecode /DecodeParms << /Predictor 0 >>', pro_Passed, 'predictor 0 on a font program');
  C(Z, ' /Filter /FlateDecode /DecodeParms << /Predictor 3 >>', pro_Passed, 'predictor 3 on a font program');
  C(Z, ' /Filter /FlateDecode /DecodeParms << /Predictor 9 >>', pro_Passed, 'predictor 9 on a font program');
  C(Z, ' /Filter /FlateDecode /DecodeParms << /Predictor (x) >>', pro_Passed,
    'a string as predictor on a font program');
  C(Z, ' /Filter /FlateDecode /DecodeParms << /Predictor null >>', pro_Passed, 'a null predictor on a font program');
  C(Z, ' /Filter /FlateDecode /DecodeParms << /Columns 3 /Colors 2 >>', pro_Passed,
    'columns without a predictor on a font program');
  { a /Filter that names no filter }
  C(K, ' /Filter 5', pro_Passed, 'a number as /Filter of a font program');
  C(K, ' /Filter << /A 1 >>', pro_Passed, 'a dictionary as /Filter of a font program');
  { the same for a /CIDSet; a long one is read whole }
  S(#$40, ' /Filter /AHx', pro_Passed, 'the short form AHx passes a /CIDSet on');
  S(#$60, ' /Filter /AHx', pro_Failed, 'the short form AHx passes a /CIDSet with a CID too many on');
  S(ZlibStored(#$40, False), ' /Filter [/Foo /FlateDecode]', pro_Passed, 'a /CIDSet with an unknown filter first');
  S(#$40, ' /Filter /FlateDecode /DecodeParms [null null]', pro_Passed,
    'a /CIDSet with decode parameters that do not fit');
  S(#$40, ' /Filter /Crypt /DecodeParms << /Name /Std >>', pro_Passed, 'a /CIDSet with Crypt of another name');
  Long := #$40 + Zeros(2500) + #$FF;
  S(Long, ' /Filter /AHx', pro_Failed, 'a long /CIDSet the short form AHx passes on is read whole');
  S(Long, ' /Filter [/Foo /Bar]', pro_Failed, 'a long /CIDSet two unknown filters pass on is read whole');
  S(Long, ' /Filter /FlateDecode /DecodeParms [null null]', pro_Failed,
    'a long /CIDSet with decode parameters that do not fit is read whole');
  { a /CIDToGIDMap is read like a content stream }
  M(Map, '', pro_Passed, 'a /CIDToGIDMap without a filter');
  M(ZlibStored(Map, False), ' /Filter [/Foo /FlateDecode]', pro_Passed,
    'a /CIDToGIDMap with an unknown filter before FlateDecode');
  M(Map, ' /Filter /AHx', pro_Failed, 'a /CIDToGIDMap with the short form AHx reads as empty');
  M(ZlibStored(Map, False), ' /Filter [/FlateDecode /Fl]', pro_Failed,
    'a /CIDToGIDMap with the short form Fl last reads as empty');
  M(Map, ' /Filter /FlateDecode /DecodeParms [null null]', pro_Failed,
    'a /CIDToGIDMap with decode parameters that do not fit reads as empty');
  M(Map, ' /Filter /Crypt', pro_Passed, 'a /CIDToGIDMap with Crypt');
end;

{ AData in hexadecimal digits (ASCIIHexDecode, without >). }
function HexEnc(const AData: AnsiString): AnsiString;
const
  Digits: AnsiString = '0123456789ABCDEF';
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(AData) do
    Result := Result + Digits[Ord(AData[I]) shr 4 + 1] + Digits[Ord(AData[I]) and 15 + 1];
end;

{ AData (a multiple of four bytes) in ASCII85 groups (without ~>). }
function A85Enc(const AData: AnsiString): AnsiString;
var
  I, K: Integer;
  V: Int64;
  G: AnsiString;
begin
  Result := '';
  I := 1;
  while I + 3 <= Length(AData) do
  begin
    V := (Int64(Ord(AData[I])) shl 24) or (Ord(AData[I + 1]) shl 16) or (Ord(AData[I + 2]) shl 8) or Ord(AData[I + 3]);
    G := '';
    for K := 1 to 5 do
    begin
      G := AnsiChar(V mod 85 + 33) + G;
      V := V div 85;
    end;
    Result := Result + G;
    Inc(I, 4);
  end;
end;

{ AData in ASCII85 groups (without ~>), a last partial group of one to
  three bytes as two to four characters. }
function A85EncAll(const AData: AnsiString): AnsiString;
var
  N, K: Integer;
  G: AnsiString;
begin
  N := Length(AData) - Length(AData) mod 4;
  Result := A85Enc(Copy(AData, 1, N));
  if N < Length(AData) then
  begin
    G := Copy(AData, N + 1, 4);
    K := Length(G);
    while Length(G) < 4 do
      G := G + #0;
    Result := Result + Copy(A85Enc(G), 1, K + 1);
  end;
end;

{ AData as RunLengthDecode literal runs, ended by 128. }
function RlEnc(const AData: AnsiString): AnsiString;
var
  I, N: Integer;
begin
  Result := '';
  I := 1;
  while I <= Length(AData) do
  begin
    N := Length(AData) - I + 1;
    if N > 128 then
      N := 128;
    Result := Result + AnsiChar(N - 1) + Copy(AData, I, N);
    Inc(I, N);
  end;
  Result := Result + #128;
end;

{ AData LZW-coded (a clear code first, 257 last, codes widened one entry
  earlier with AEarly 1); below 3800 bytes. }
function LzwEnc(const AData: AnsiString; AEarly: Integer): AnsiString;
var
  Child: array of Integer;
  Codes: array of Integer;
  Count, NCodes, W, I, J, K, N, Width, Acc, Bits: Integer;
  Outp: AnsiString;

  procedure Emit(ACode: Integer);
  begin
    if NCodes >= Length(Codes) then
      SetLength(Codes, 2 * Length(Codes) + 16);
    Codes[NCodes] := ACode;
    Inc(NCodes);
  end;

  procedure PutBits(ACode, AWidth: Integer);
  var
    B: Integer;
  begin
    for B := AWidth - 1 downto 0 do
    begin
      Acc := (Acc shl 1) or ((ACode shr B) and 1);
      Inc(Bits);
      if Bits = 8 then
      begin
        Outp := Outp + AnsiChar(Acc);
        Acc := 0;
        Bits := 0;
      end;
    end;
  end;

begin
  Outp := '';
  Child := nil;
  Codes := nil;
  SetLength(Child, 4096 * 256);
  for I := 0 to Integer(Length(Child)) - 1 do
    Child[I] := -1;
  Count := 258;
  NCodes := 0;
  if Length(AData) > 0 then
  begin
    W := Ord(AData[1]);
    for I := 2 to Length(AData) do
    begin
      K := Child[W * 256 + Ord(AData[I])];
      if K >= 0 then
        W := K
      else
      begin
        Emit(W);
        Child[W * 256 + Ord(AData[I])] := Count;
        Inc(Count);
        W := Ord(AData[I]);
      end;
    end;
    Emit(W);
  end;
  Emit(257);
  Acc := 0;
  Bits := 0;
  PutBits(256, 9);
  for J := 0 to NCodes - 1 do
  begin
    if J = 0 then
      N := 0
    else
      N := 258 + J - 1 + AEarly;
    if N < 512 then
      Width := 9
    else if N < 1024 then
      Width := 10
    else if N < 2048 then
      Width := 11
    else
      Width := 12;
    PutBits(Codes[J], Width);
  end;
  if Bits > 0 then
    Outp := Outp + AnsiChar(Acc shl (8 - Bits));
  Result := Outp;
end;

{ AData in PNG rows of ARowLen bytes, each of the row type 0. }
function PngRows(const AData: AnsiString; ARowLen: Integer): AnsiString;
var
  I: Integer;
begin
  Result := '';
  I := 1;
  while I <= Length(AData) do
  begin
    Result := Result + #0 + Copy(AData, I, ARowLen);
    Inc(I, ARowLen);
  end;
end;

{ The decoders veraPDF has for streams: a content stream it reads fails
  6.2.4.3-2, a /CIDSet with bit 1 (only) passes 6.2.11.4.2-2, a CFF program
  it reads passes 6.2.11.4.1-1, a /CIDToGIDMap it reads as empty fails
  6.2.11.4.1-2. }
procedure TestPdfADecoders;
const
  Desc = ' /FontDescriptor 11 0 R';
  Prog3T1 = '<< /Type /FontDescriptor /FontName /Arial /Flags 32 /FontFile3 12 0 R >>';
  Type1 = '<< /Type /Font /Subtype /Type1 /BaseFont /Arial /FirstChar 97 /LastChar 97 /Widths [500]' + Desc + ' >>';
  Type0 = '<< /Type /Font /Subtype /Type0 /BaseFont /ABCDEF+Arial /Encoding /Identity-H /DescendantFonts [13 0 R] >>';
  CidDesc = '<< /Type /FontDescriptor /FontName /ABCDEF+Arial /Flags 32 /FontFile2 12 0 R /CIDSet 14 0 R >>';
  NoPairs: array[0..0] of Integer = (0);
  NoExtra: array[0..0] of AnsiString = ('');
  Map = #0#0#0#1#0#5;
  Text = '1 0 0 rg 0 0 10 10 re f ';
  Png = ' /Filter /FlateDecode /DecodeParms << /Predictor 12 /Columns 2';
var
  K, KL, Z: AnsiString;
  I: Integer;

  function Pdf(const AText, AFont: AnsiString; const AMore: array of AnsiString): AnsiString;
  var
    Extra: array of AnsiString;
    J: Integer;
  begin
    Extra := nil;
    SetLength(Extra, Length(AMore) + 1);
    Extra[0] := ObjText(10, AFont);
    for J := 0 to Integer(High(AMore)) do
      Extra[J + 1] := AMore[J];
    Result := ContentPdf('BT /F1 1 Tf ' + AText + ' ET', '', '', '/Font << /F1 10 0 R >>', Extra);
  end;

  procedure T(const AData, ADict: AnsiString; AExpected: TLandrixEInvoicePdfARuleOutcome; const AMessage: string);
  begin
    CheckOutcome(ContentPdf(AData, ADict, '', '', NoExtra), par_6_2_4_3_2, AExpected, AMessage);
  end;

  procedure C(const AData, ADict: AnsiString; AExpected: TLandrixEInvoicePdfARuleOutcome; const AMessage: string);
  begin
    CheckOutcome(Pdf('(a) Tj', Type1, [ObjText(11, Prog3T1), StreamObj(12, AData, ' /Subtype /Type1C' + ADict)]),
      par_6_2_11_4_1_1, AExpected, AMessage);
  end;

  procedure S(const AData, ADict: AnsiString; AExpected: TLandrixEInvoicePdfARuleOutcome; const AMessage: string);
  begin
    CheckOutcome(Pdf('<0001> Tj', Type0, [ObjText(13, '<< /Type /Font /Subtype /CIDFontType2 /BaseFont ' +
      '/ABCDEF+Arial /CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >>' + Desc +
      ' /CIDToGIDMap /Identity >>'), ObjText(11, CidDesc), StreamObj(12, TtfData(NoPairs), ''),
      StreamObj(14, AData, ADict)]), par_6_2_11_4_2_2, AExpected, AMessage);
  end;

  procedure M(const AData, ADict: AnsiString; AExpected: TLandrixEInvoicePdfARuleOutcome; const AMessage: string);
  begin
    CheckOutcome(Pdf('<0001> Tj', Type0, [ObjText(13, '<< /Type /Font /Subtype /CIDFontType2 /BaseFont ' +
      '/ABCDEF+Arial /CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >>' + Desc +
      ' /CIDToGIDMap 15 0 R >>'), ObjText(11, CidDesc), StreamObj(12, TtfData(NoPairs), ''),
      StreamObj(14, #$40, ''), StreamObj(15, AData, ADict)]), par_6_2_11_4_1_2, AExpected, AMessage);
  end;

begin
  { content streams }
  T(HexEnc(Text) + '>', ' /Filter /ASCIIHexDecode', pro_Failed, 'ASCIIHexDecode content is read');
  T(A85Enc(Text) + '~>', ' /Filter /ASCII85Decode', pro_Failed, 'ASCII85Decode content is read');
  T(A85Enc(Text), ' /Filter /ASCII85Decode', pro_Failed, 'ASCII85Decode content without ~> is read');
  T(RlEnc(Text), ' /Filter /RunLengthDecode', pro_Failed, 'RunLengthDecode content is read');
  T(LzwEnc(Text, 1), ' /Filter /LZWDecode', pro_Failed, 'LZWDecode content is read');
  T(LzwEnc(Text + '      ', 1), ' /Filter /LZWDecode', pro_Failed,
    'LZWDecode content with a code that is defined by its own use');
  T(ZlibStored(PngRows(Text, 8), False), ' /Filter /FlateDecode /DecodeParms << /Predictor 12 /Columns 8 >>',
    pro_Failed, 'content with PNG predictor rows is read');
  T(ZlibStored(PngRows(Text, 24), False), ' /Filter /FlateDecode /DecodeParms << /Predictor 10 /Columns 24 >>',
    pro_Failed, 'content with predictor 10 is read');
  T(ZlibStored(Text, False), ' /Filter /FlateDecode /DecodeParms << /Predictor 3 >>', pro_Failed,
    'predictor 3 on content counts as none');
  T(ZlibStored(Text, False), ' /Filter /FlateDecode /DecodeParms << /Predictor (x) >>', pro_Failed,
    'a string as predictor on content counts as none');
  T(LzwEnc(PngRows(Text, 24), 1), ' /Filter /LZWDecode /DecodeParms << /Predictor 12 /Columns 24 >>', pro_Failed,
    'LZWDecode content with a PNG predictor is read');
  T(Text, ' /Filter /Crypt /DecodeParms << /Name /Std >>', pro_Passed,
    'Crypt with another name as the last filter gives no data');
  T(ZlibStored(Text, False), ' /Filter [/Crypt /FlateDecode] /DecodeParms [<< /Name /Std >> null]', pro_Failed,
    'Crypt with another name before FlateDecode passes the bytes on');
  T(Text, ' /Filter /Crypt /DecodeParms << /Name 5 >>', pro_Failed, 'Crypt with a number as name passes the bytes on');
  T(ZlibStored(Text, False), ' /Filter [/FlateDecode] /DecodeParms [5]', pro_Passed,
    'a decode parameter of content that is no dictionary gives no data');
  { ASCII85Decode content: partial last groups }
  T(A85EncAll(' 1 0 0 rg') + '~>', ' /Filter /ASCII85Decode', pro_Failed,
    'ASCII85Decode content with a last group of two characters');
  T(A85EncAll('  1 0 0 rg') + '~>', ' /Filter /ASCII85Decode', pro_Failed,
    'ASCII85Decode content with a last group of three characters');
  T(A85EncAll('   1 0 0 rg'), ' /Filter /ASCII85Decode', pro_Failed,
    'ASCII85Decode content with a last group of four characters, without ~>');
  T(A85EncAll('  1 0 0 r') + '~>', ' /Filter /ASCII85Decode', pro_Passed,
    'ASCII85Decode content: a partial last group gives one byte less than it has characters');
  T(A85Enc('1 0 0 rg') + '6~>', ' /Filter /ASCII85Decode', pro_Failed,
    'ASCII85Decode content: a single last character gives nothing');
  T(A85Enc('1 0 0 rg') + ' 6 ', ' /Filter /ASCII85Decode', pro_Failed,
    'ASCII85Decode content: a single last character between spaces gives nothing');
  T(A85Enc('1 0 0 rg') + 'uu~>', ' /Filter /ASCII85Decode', pro_Incomplete,
    'ASCII85Decode content with a partial last group above 32 bits: not decided');
  T(A85Enc('1 0 0 rg') + '6z~>', ' /Filter /ASCII85Decode', pro_Incomplete,
    'ASCII85Decode content with z inside a group: not decided');
  { FlateDecode content that ends early }
  Z := ZlibStored(Text, False);
  T(Copy(Z, 1, Length(Z) - 4), ' /Filter /FlateDecode', pro_Failed, 'FlateDecode content without the check value');
  T(Copy(Z, 1, Length(Z) - 1), ' /Filter /FlateDecode', pro_Failed,
    'FlateDecode content with three bytes of the check value');
  T(ZlibStored(Text, True), ' /Filter /FlateDecode', pro_Incomplete,
    'FlateDecode content with a wrong check value: not decided');
  T(Copy(Z, 1, 7 + 8), ' /Filter /FlateDecode', pro_Failed, 'FlateDecode content cut short after rg is read up to there');
  T(Copy(Z, 1, 7 + 7), ' /Filter /FlateDecode', pro_Passed, 'FlateDecode content cut short inside rg');
  T(Copy(Z, 1, 2), ' /Filter /FlateDecode', pro_Passed, 'FlateDecode content of a zlib header only gives no bytes');
  T(Copy(Z, 1, 1), ' /Filter /FlateDecode', pro_Incomplete,
    'FlateDecode content without a whole zlib header: not decided');
  T(A85EncAll(Copy(Z, 1, 7 + 8)) + '~>', ' /Filter [/ASCII85Decode /FlateDecode]', pro_Failed,
    'ASCII85Decode before FlateDecode content cut short');
  T(Copy(Z, 1, 7 + 8), ' /Filter /FlateDecode /DecodeParms << /Predictor 1 >>', pro_Incomplete,
    'FlateDecode content cut short with decode parameters: not decided');
  T(Copy(Z, 1, 7 + 8), ' /Filter [/FlateDecode /Crypt]', pro_Incomplete,
    'FlateDecode content cut short before another filter: not decided');
  { ASCIIHexDecode on a /CIDSet }
  S('40>', ' /Filter /ASCIIHexDecode', pro_Passed, 'ASCIIHexDecode on a /CIDSet');
  S('60>', ' /Filter /ASCIIHexDecode', pro_Failed, 'ASCIIHexDecode on a /CIDSet with a CID too many');
  S('40', ' /Filter /ASCIIHexDecode', pro_Passed, 'ASCIIHexDecode without >');
  S(' 4'#10'0 '#9'>', ' /Filter /ASCIIHexDecode', pro_Passed, 'ASCIIHexDecode skips spaces, tabs and line feeds');
  S('4'#13'0'#12#0'>', ' /Filter /ASCIIHexDecode', pro_Passed,
    'ASCIIHexDecode skips carriage returns, form feeds and zero bytes');
  S('40>60', ' /Filter /ASCIIHexDecode', pro_Passed, 'ASCIIHexDecode ends at >');
  S('c0>', ' /Filter /ASCIIHexDecode', pro_Passed, 'ASCIIHexDecode in lower case');
  S('C0>', ' /Filter /ASCIIHexDecode', pro_Passed, 'ASCIIHexDecode in upper case');
  S('4>', ' /Filter /ASCIIHexDecode', pro_Incomplete, 'ASCIIHexDecode with an odd number of digits: not decided');
  { ASCII85Decode }
  S('5QCca~>', ' /Filter /ASCII85Decode', pro_Passed, 'ASCII85Decode on a /CIDSet');
  S('?iU0,~>', ' /Filter /ASCII85Decode', pro_Failed, 'ASCII85Decode on a /CIDSet with a CID too many');
  S('5QCca', ' /Filter /ASCII85Decode', pro_Passed, 'ASCII85Decode without ~>');
  S('5QCca~', ' /Filter /ASCII85Decode', pro_Passed, 'ASCII85Decode ends at ~');
  S('5Q Cc'#10'a'#13#9'~>', ' /Filter /ASCII85Decode', pro_Passed, 'ASCII85Decode skips white space');
  S('5QCcaz~>', ' /Filter /ASCII85Decode', pro_Passed, 'ASCII85Decode with z for four zero bytes');
  S('5QCca~>?iU0,', ' /Filter /ASCII85Decode', pro_Passed, 'ASCII85Decode ends at ~>');
  S('5QCc~>', ' /Filter /ASCII85Decode', pro_Incomplete, 'ASCII85Decode with a partial group: not decided');
  S('5QCcv~>', ' /Filter /ASCII85Decode', pro_Incomplete, 'ASCII85Decode with another character: not decided');
  S('s8W-"~>', ' /Filter /ASCII85Decode', pro_Incomplete, 'ASCII85Decode with a group above 32 bits: not decided');
  { RunLengthDecode }
  S(#0#$40#128, ' /Filter /RunLengthDecode', pro_Passed, 'RunLengthDecode on a /CIDSet');
  S(#0#$60#128, ' /Filter /RunLengthDecode', pro_Failed, 'RunLengthDecode on a /CIDSet with a CID too many');
  S(#0#$40, ' /Filter /RunLengthDecode', pro_Passed, 'RunLengthDecode without 128');
  S(#0#$40#$FE#0#128, ' /Filter /RunLengthDecode', pro_Passed, 'RunLengthDecode with a repeated byte');
  S(#0#$40#128#0#$60, ' /Filter /RunLengthDecode', pro_Passed, 'RunLengthDecode ends at 128');
  S(#1#$40, ' /Filter /RunLengthDecode', pro_Incomplete, 'RunLengthDecode with a run cut short: not decided');
  { LZWDecode (9-bit codes) }
  S(#$80#$10#$20#$20, ' /Filter /LZWDecode', pro_Passed, 'LZWDecode on a /CIDSet');
  S(#$80#$18#$20#$20, ' /Filter /LZWDecode', pro_Failed, 'LZWDecode on a /CIDSet with a CID too many');
  S(#$20#$40#$40, ' /Filter /LZWDecode', pro_Passed, 'LZWDecode without a clear code first');
  S(#$80#$10#$00, ' /Filter /LZWDecode', pro_Passed, 'LZWDecode without 257');
  S(#$80, ' /Filter /LZWDecode', pro_Incomplete, 'LZWDecode with a code cut short: not decided');
  S(#$80#$10#$01, ' /Filter /LZWDecode', pro_Incomplete, 'LZWDecode with bits after the last code: not decided');
  S(#$80#$10#$25#$80, ' /Filter /LZWDecode', pro_Incomplete, 'LZWDecode with a code beyond the table: not decided');
  S(#$80#$00#$08#$10#$10, ' /Filter /LZWDecode /DecodeParms << /Predictor 12 >>', pro_Passed,
    'LZWDecode with a PNG predictor');
  { PNG and TIFF predictors after FlateDecode }
  S(ZlibStored(#0#$40, False), ' /Filter /FlateDecode /DecodeParms << /Predictor 12 >>', pro_Passed,
    'a PNG row of type 0');
  S(ZlibStored(#0#$60, False), ' /Filter /FlateDecode /DecodeParms << /Predictor 12 >>', pro_Failed,
    'a PNG row of type 0 with a CID too many');
  S(ZlibStored(#0#$40#2#$C0, False), ' /Filter /FlateDecode /DecodeParms << /Predictor 12 >>', pro_Passed,
    'a PNG row of type 2 (up)');
  S(ZlibStored(#1#$40#$C0, False), Png + ' >>', pro_Passed, 'a PNG row of type 1 (sub)');
  S(ZlibStored(#3#$40#$E0, False), Png + ' >>', pro_Passed, 'a first PNG row of type 3 (average)');
  S(ZlibStored(#4#$40#$C0, False), Png + ' >>', pro_Passed, 'a PNG row of type 4 (Paeth)');
  S(ZlibStored(#0#$40#0#4#$C0#0, False), Png + ' >>', pro_Passed, 'a second PNG row of type 4 (Paeth)');
  S(ZlibStored(#0#$40, False), ' /Filter /FlateDecode /DecodeParms << /Predictor 10 >>', pro_Passed, 'predictor 10');
  S(ZlibStored(#5#$40, False), ' /Filter /FlateDecode /DecodeParms << /Predictor 12 >>', pro_Incomplete,
    'a PNG row of type 5: not decided');
  S(ZlibStored(#0#$40#0#3#0#0, False), Png + ' >>', pro_Incomplete, 'a second PNG row of type 3: not decided');
  S(ZlibStored(#0#$40#0#0, False), Png + ' >>', pro_Incomplete, 'a PNG row cut short: not decided');
  S(ZlibStored(#0#$40, False), ' /Filter /FlateDecode /DecodeParms << /Predictor 12 /Columns 1.0 >>',
    pro_Incomplete, 'a real number as /Columns: not decided');
  S(ZlibStored(#0#$40, False), ' /Filter /FlateDecode /DecodeParms << /Predictor 15 >>', pro_Passed, 'predictor 15');
  S(ZlibStored(#0#$40, False), ' /Filter /FlateDecode /DecodeParms << /Predictor 99 >>', pro_Passed, 'predictor 99');
  S(ZlibStored(#1#$40#0#0#$C0#0#0, False), Png + ' /Colors 3 >>', pro_Passed, 'PNG rows of three colours');
  S(ZlibStored(#1#$40#0#$C0#0, False), Png + ' /BitsPerComponent 16 >>', pro_Passed, 'PNG rows of 16 bits');
  S(ZlibStored(#1#$40#$C0, False), ' /Filter /FlateDecode /DecodeParms << /Predictor 12 /BitsPerComponent 1 ' +
    '/Columns 16 >>', pro_Passed, 'PNG rows of 1 bit');
  S(ZlibStored(#$40#$C0, False), ' /Filter /FlateDecode /DecodeParms << /Predictor 2 /Columns 2 >>', pro_Passed,
    'the TIFF predictor');
  S(ZlibStored(#$40#0#0#$C0#0#0, False), ' /Filter /FlateDecode /DecodeParms << /Predictor 2 /Colors 3 ' +
    '/Columns 2 >>', pro_Passed, 'the TIFF predictor with three colours');
  S(ZlibStored(#$40#0, False), ' /Filter /FlateDecode /DecodeParms << /Predictor 2 >>', pro_Incomplete,
    'the TIFF predictor on two rows: not decided');
  { chains }
  S(HexEnc(ZlibStored(#$40, False)) + '>', ' /Filter [/ASCIIHexDecode /FlateDecode]', pro_Passed,
    'ASCIIHexDecode before FlateDecode');
  S(A85Enc(ZlibStored(#$40, False)) + '~>', ' /Filter [/ASCII85Decode /FlateDecode]', pro_Passed,
    'ASCII85Decode before FlateDecode');
  S(ZlibStored('40>', False), ' /Filter [/FlateDecode /ASCIIHexDecode]', pro_Passed,
    'FlateDecode before ASCIIHexDecode');
  S(RlEnc(ZlibStored(#$40, False)), ' /Filter [/RunLengthDecode /FlateDecode]', pro_Passed,
    'RunLengthDecode before FlateDecode');
  { a CFF program: long LZW data with codes of 9 to 11 bits }
  K := CffBuild(False, [#248#136#14, #248#136#14], [66]);
  KL := K;
  for I := 1 to 1500 do
    KL := KL + AnsiChar((I * 37 + I div 7) mod 251);
  C(KL, '', pro_Passed, 'a CFF program with data after it');
  C(HexEnc(K) + '>', ' /Filter /ASCIIHexDecode', pro_Passed, 'ASCIIHexDecode on a font program');
  C(LzwEnc(KL, 1), ' /Filter /LZWDecode', pro_Passed, 'long LZW data widened one entry early');
  C(LzwEnc(KL, 0), ' /Filter /LZWDecode /DecodeParms << /EarlyChange 0 >>', pro_Passed,
    'long LZW data with /EarlyChange 0');
  C(LzwEnc(KL, 1), ' /Filter /LZWDecode /DecodeParms << /EarlyChange 2 >>', pro_Passed,
    '/EarlyChange 2 counts as 1');
  for I := 1501 to 2600 do
    KL := KL + AnsiChar((I * 37 + I div 7) mod 251);
  C(LzwEnc(KL, 1), ' /Filter /LZWDecode', pro_Passed, 'LZW data with codes of 12 bits');
  C(LzwEnc(KL, 1), ' /Filter /LZWDecode /DecodeParms << /EarlyChange (x) >>', pro_Passed,
    'a string as /EarlyChange counts as 1');
  { a /CIDToGIDMap }
  M(HexEnc(Map) + '>', ' /Filter /ASCIIHexDecode', pro_Passed, 'ASCIIHexDecode on a /CIDToGIDMap');
  M(LzwEnc(Map, 1), ' /Filter /LZWDecode', pro_Passed, 'LZWDecode on a /CIDToGIDMap');
  M(Map, ' /Filter /Crypt /DecodeParms << /Name /Std >>', pro_Failed,
    'a /CIDToGIDMap with Crypt of another name last reads as empty');
  M(ZlibStored(Map, False), ' /Filter [/Crypt /FlateDecode] /DecodeParms [<< /Name /Std >> null]', pro_Passed,
    'a /CIDToGIDMap with Crypt of another name before FlateDecode');
  M(ZlibStored(Map, False), ' /Filter /FlateDecode /DecodeParms << /Predictor (x) >>', pro_Passed,
    'a string as predictor of a /CIDToGIDMap counts as none');
  M(ZlibStored(Map, False), ' /Filter [/FlateDecode] /DecodeParms [5]', pro_Failed,
    'a /CIDToGIDMap with a decode parameter that is no dictionary reads as empty');
  M(RlEnc(Map), ' /Filter /RunLengthDecode', pro_Incomplete, 'RunLengthDecode on a /CIDToGIDMap: not decided');
  M(ZlibStored(Map, False), ' /Filter /FlateDecode /DecodeParms << /Predictor 2 >>', pro_Incomplete,
    'a predictor on a /CIDToGIDMap: not decided');
end;

{ 6.2.11.4.2-1 on Type 1 fonts with a CFF program (glyphs .notdef, a and
  b): the /CharSet of a subset (its /BaseFont starts with six capital
  letters and +) names exactly the glyphs of the program. }
procedure TestPdfACharSet;
const
  W = #248#136#14;
  Show = 'BT /F1 1 Tf (a) Tj ET';
  Tag = '/ABCDEF+Probe';
var
  K: AnsiString;

  function Doc(const AContent, AType, ABase, AName, ACharSet, AFile, AProgram: AnsiString): AnsiString;
  var
    Desc, Sub: AnsiString;
  begin
    Desc := '<< /Type /FontDescriptor /FontName ' + AName + ' /Flags 32';
    if AFile <> '' then
      Desc := Desc + ' /' + AFile + ' 12 0 R';
    if ACharSet <> '' then
      Desc := Desc + ' /CharSet ' + ACharSet;
    if AFile = 'FontFile' then
      Sub := ' /Length1 ' + IntToAnsi(Length(AProgram)) + ' /Length2 0 /Length3 0'
    else
      Sub := ' /Subtype /Type1C';
    Result := ContentPdf(AContent, '', '', '/Font << /F1 10 0 R >>', [ObjText(10, '<< /Type /Font /Subtype /' +
      AType + ' /BaseFont ' + ABase + ' /FirstChar 97 /LastChar 97 /Widths [500] /FontDescriptor 11 0 R >>'),
      ObjText(11, Desc + ' >>'), StreamObj(12, AProgram, Sub), ObjText(20, '(/a/b)'), ObjText(21, '(/a)')]);
  end;

  procedure T(const ACharSet: AnsiString; AExpected: TLandrixEInvoicePdfARuleOutcome; const AMessage: string);
  begin
    CheckOutcome(Doc(Show, 'Type1', Tag, Tag, ACharSet, 'FontFile3', K), par_6_2_11_4_2_1, AExpected, AMessage);
  end;

  procedure N(const ABase, AName: AnsiString; AExpected: TLandrixEInvoicePdfARuleOutcome; const AMessage: string);
  begin
    CheckOutcome(Doc(Show, 'Type1', ABase, AName, '(/a)', 'FontFile3', K), par_6_2_11_4_2_1, AExpected, AMessage);
  end;

begin
  K := CffBuild(False, [W, W, W], [66, 67]);
  { the comparison }
  T('(/a/b)', pro_Passed, 'a /CharSet with the glyphs of the program');
  T('(/b/a)', pro_Passed, 'the order does not count');
  T('(/a/b/a)', pro_Passed, 'a repeated name does not count');
  T('(/.notdef/a/b)', pro_Passed, '.notdef may be listed');
  CheckOutcome(Doc(Show, 'Type1', Tag, Tag, '(/a/b)', 'FontFile3', CffBuild(False, [W, W, W, W], [66, 67, 66])),
    par_6_2_11_4_2_1, pro_Passed, 'a program with two glyphs of one name');
  CheckOutcome(Doc(Show, 'Type1', Tag, Tag, '(/a)', 'FontFile3', CffBuild(False, [W, W, W], [66, 0])),
    par_6_2_11_4_2_1, pro_Incomplete, 'a glyph other than glyph 0 named .notdef: not decided');
  T('(/a)', pro_Failed, 'a /CharSet without a glyph of the program');
  T('(/a/b/c)', pro_Failed, 'a /CharSet with a name the program lacks');
  T('(/.notdef)', pro_Failed, '.notdef alone does not list the glyphs');
  T('()', pro_Failed, 'an empty /CharSet');
  T('(/a/b/'#$E9')', pro_Failed, 'a name with a byte above 127 the program lacks');
  { reading the string }
  T('( /a /b )', pro_Passed, 'names apart by spaces');
  T('(/a'#9'/b'#10')', pro_Passed, 'names apart by a tab and a line feed');
  T('(/a'#13'/b'#12#0')', pro_Passed, 'names apart by a carriage return, a form feed and a zero byte');
  T('(/a%x'#10'/b)', pro_Passed, 'a comment up to the end of the line');
  T('(/a/b%c)', pro_Passed, 'a comment at the end');
  T('(/a/b x/c)', pro_Passed, 'reading stops at a token that is no name');
  T('(/a/b 5)', pro_Passed, 'reading stops at a number');
  T('(/a/b (x))', pro_Incomplete, 'a string after the names: not decided');
  T('(/a/b])', pro_Passed, 'reading stops at ]');
  T('(/a/b\))', pro_Passed, 'reading stops at )');
  T('(/a/b{)', pro_Passed, 'reading stops at {');
  T('(/a/b})', pro_Passed, 'reading stops at }');
  T('(x/a/b)', pro_Failed, 'a first token that is no name: no names');
  T('(/a b)', pro_Failed, 'a name ends at a space');
  T('(/a/b/)', pro_Failed, 'an empty name the program lacks');
  T('(/a/b'#1')', pro_Failed, 'a control character belongs to the name');
  T('(/a/b[)', pro_Incomplete, 'a [ after the names: not decided');
  T('(/a/b<)', pro_Incomplete, 'a < after the names: not decided');
  T('(/a/b>)', pro_Incomplete, 'a > after the names: not decided');
  T('(/a/b\()', pro_Incomplete, 'a ( after the names: not decided');
  T('(/#61/b)', pro_Incomplete, 'a name with #: not decided');
  T('<2F612F62>', pro_Passed, 'a hexadecimal string');
  T('<2F61>', pro_Failed, 'a hexadecimal string without a glyph');
  T('20 0 R', pro_Passed, 'an indirect /CharSet');
  T('21 0 R', pro_Failed, 'an indirect /CharSet without a glyph');
  T('/a', pro_Passed, 'a /CharSet that is no string is not checked');
  T('5', pro_Passed, 'a number as /CharSet is not checked');
  { which fonts }
  N('/Probe', '/Probe', pro_Passed, 'a font without a subset tag is not checked');
  N('/Probe', Tag, pro_Passed, 'a subset tag in /FontName only does not count');
  N(Tag, '/Probe', pro_Failed, 'the subset tag of /BaseFont counts');
  N('/abcdef+Probe', '/abcdef+Probe', pro_Passed, 'a subset tag in lower case does not count');
  N('/ABCDE1+Probe', '/ABCDE1+Probe', pro_Passed, 'a subset tag with a digit does not count');
  N('/ABCDE+Probe', '/ABCDE+Probe', pro_Passed, 'a subset tag of five letters does not count');
  N('/ABCDEF+', '/ABCDEF+', pro_Failed, 'a subset tag alone');
  CheckOutcome(Doc(Show, 'MMType1', Tag, Tag, '(/a)', 'FontFile3', K), par_6_2_11_4_2_1, pro_Failed,
    'an MMType1 subset is checked');
  CheckOutcome(Doc(Show, 'Type1', Tag, Tag, '(/a)', '', K), par_6_2_11_4_2_1, pro_Passed,
    'a subset without a font program is not checked');
  CheckOutcome(Doc(Show, 'Type1', Tag, Tag, '(/a)', 'FontFile3', #1#0#4#4'garbage'), par_6_2_11_4_2_1, pro_Passed,
    'a program veraPDF does not parse is not checked');
  CheckOutcome(Doc(Show, 'Type1', Tag, Tag, '(/a)', 'FontFile', '%!PS-AdobeFont-1.0: Probe'), par_6_2_11_4_2_1,
    pro_Passed, 'a Type 1 program veraPDF does not parse is not checked');
  CheckOutcome(Doc('BT /F1 1 Tf ET', 'Type1', Tag, Tag, '(/a)', 'FontFile3', K), par_6_2_11_4_2_1, pro_Passed,
    'a font only selected is not checked');
  CheckOutcome(Doc('BT /F1 1 Tf () Tj ET', 'Type1', Tag, Tag, '(/a)', 'FontFile3', K), par_6_2_11_4_2_1, pro_Failed,
    'a font showing an empty string is checked');
  CheckOutcome(Doc('BT 3 Tr /F1 1 Tf (a) Tj ET', 'Type1', Tag, Tag, '(/a)', 'FontFile3', K), par_6_2_11_4_2_1,
    pro_Failed, 'a font of invisible text is checked');
end;

{ A Type 1 charstring number. }
function T1Num(V: Integer): AnsiString;
begin
  if (V >= -107) and (V <= 107) then
    Result := AnsiChar(V + 139)
  else if (V >= 108) and (V <= 1131) then
    Result := AnsiChar(247 + (V - 108) shr 8) + AnsiChar((V - 108) and $FF)
  else if (V >= -1131) and (V <= -108) then
    Result := AnsiChar(251 + (-V - 108) shr 8) + AnsiChar((-V - 108) and $FF)
  else
    Result := #255 + AnsiChar((V shr 24) and $FF) + AnsiChar((V shr 16) and $FF) + AnsiChar((V shr 8) and $FF) +
      AnsiChar(V and $FF);
end;

{ A charstring: 0 AWidth hsbw endchar. }
function T1Hsbw(AWidth: Integer): AnsiString;
begin
  Result := T1Num(0) + T1Num(AWidth) + #13#14;
end;

{ Type 1 encryption with key AKey after ACount zero bytes. }
function T1Crypt(const AData: AnsiString; AKey: Integer; ACount: Integer): AnsiString;
var
  I: Integer;
  R: Int64;
  Plain: AnsiString;
  C: Byte;
begin
  Plain := StringOfChar(AnsiChar(#0), ACount) + AData;
  Result := '';
  SetLength(Result, Length(Plain));
  R := AKey;
  for I := 1 to Length(Plain) do
  begin
    C := Byte(Ord(Plain[I]) xor (R shr 8));
    Result[I] := AnsiChar(C);
    R := ((C + R) * 52845 + 22719) and $FFFF;
  end;
end;

{ A Type 1 program with the glyphs ANames (charstrings AStrings) and the
  subroutines ASubrs: AEncoding after /Encoding ('' none), AMatrix after
  /FontMatrix ('' none), ALenIV (4: no /lenIV entry), ARdName and ANdName the
  names of RD and ND, ASep the bytes after eexec, ATrailer the zeros and
  cleartomark. }
function T1Build(const ANames, AStrings, ASubrs: array of AnsiString; const AEncoding, AMatrix, ARdName, ANdName,
  ASep: AnsiString; ALenIV: Integer; ATrailer: Boolean): AnsiString;
var
  Clear, Priv, E: AnsiString;
  I: Integer;
begin
  Clear := '%!PS-AdobeFont-1.0: Probe 001.000'#10'11 dict begin'#10'/FontName /Probe def'#10;
  if AEncoding <> '' then
    Clear := Clear + '/Encoding ' + AEncoding + ' def'#10;
  Clear := Clear + '/PaintType 0 def'#10'/FontType 1 def'#10;
  if AMatrix <> '' then
    Clear := Clear + '/FontMatrix ' + AMatrix + ' readonly def'#10;
  Clear := Clear + '/FontBBox {0 0 1000 1000} readonly def'#10'currentdict end'#10'currentfile eexec' + ASep;
  Priv := 'dup /Private 8 dict dup begin'#10'/RD{string currentfile exch readstring pop}executeonly def'#10 +
    '/ND{noaccess def}executeonly def'#10'/NP{noaccess put}executeonly def'#10;
  if ALenIV <> 4 then
    Priv := Priv + '/lenIV ' + IntToAnsi(ALenIV) + ' def'#10;
  Priv := Priv + '/MinFeature{16 16}def'#10'/password 5839 def'#10'/BlueValues [] def'#10 + '/Subrs ' +
    IntToAnsi(Integer(Length(ASubrs))) + ' array'#10;
  for I := 0 to Integer(High(ASubrs)) do
  begin
    E := ASubrs[I];
    if ALenIV >= 0 then
      E := T1Crypt(E, 4330, ALenIV);
    Priv := Priv + 'dup ' + IntToAnsi(I) + ' ' + IntToAnsi(Length(E)) + ' ' + ARdName + ' ' + E + ' NP'#10;
  end;
  Priv := Priv + ANdName + #10'2 index /CharStrings ' + IntToAnsi(Integer(Length(ANames))) + ' dict dup begin'#10;
  for I := 0 to Integer(High(AStrings)) do
  begin
    E := AStrings[I];
    if ALenIV >= 0 then
      E := T1Crypt(E, 4330, ALenIV);
    Priv := Priv + '/' + ANames[I] + ' ' + IntToAnsi(Length(E)) + ' ' + ARdName + ' ' + E + ' ' + ANdName + #10;
  end;
  Priv := Priv + 'end'#10'end'#10'readonly put'#10'noaccess put'#10'dup /FontName get exch definefont pop'#10 +
    'mark currentfile closefile'#10;
  Result := Clear + T1Crypt(Priv, 55665, 4);
  if ATrailer then
  begin
    for I := 1 to 8 do
      Result := Result + StringOfChar(AnsiChar('0'), 64) + #10;
    Result := Result + 'cleartomark'#10;
  end;
end;

{ 6.2.11.4.1-1, 6.2.11.4.1-2, 6.2.11.5-1, 6.2.11.8-1 and 6.2.11.4.2-1 on
  simple Type 1 fonts with a Type 1 program (/FontFile): which programs
  veraPDF parses, which glyphs are present, the widths of hsbw and sbw. }
procedure TestPdfAType1;
const
  Std = 'StandardEncoding';
  Mtx = '[0.001 0 0 0.001 0 0]';
  Cust98 = '256 array 0 1 255 {1 index exch /.notdef put} for dup 98 /a put readonly';
  Tag = '/ABCDEF+Probe';
var
  P, PAB, PNow, P300, K: AnsiString;
  I: Integer;

  { a program with the defaults of T1Build }
  function Prog(const AGlyphNames, AGlyphStrings: array of AnsiString): AnsiString;
  begin
    Result := T1Build(AGlyphNames, AGlyphStrings, [], Std, Mtx, 'RD', 'ND', #10, 4, True);
  end;

  function Doc(const AText, AProgram, AEnc: AnsiString; AFirst: Integer; const AWidths, ADesc: AnsiString;
    const ABase: AnsiString = '/Probe'): AnsiString;
  var
    Count, I: Integer;
  begin
    Count := 1;
    for I := 1 to Length(AWidths) do
      if AWidths[I] = ' ' then
        Inc(Count);
    Result := ContentPdf('BT /F1 1 Tf ' + AText + ' Tj ET', '', '', '/Font << /F1 10 0 R >>',
      [ObjText(10, '<< /Type /Font /Subtype /Type1 /BaseFont ' + ABase + ' ' + AEnc + ' /FirstChar ' +
      IntToAnsi(AFirst) + ' /LastChar ' + IntToAnsi(AFirst + Count - 1) + ' /Widths [' + AWidths +
      '] /FontDescriptor 11 0 R >>'), ObjText(11, '<< /Type /FontDescriptor /FontName ' + ABase +
      ' /Flags 32 /FontBBox [0 0 1000 1000] /ItalicAngle 0 /Ascent 800 /Descent -200 /CapHeight 700 /StemV 80' +
      ' /FontFile 12 0 R' + ADesc + ' >>'), StreamObj(12, AProgram, ' /Length1 ' + IntToAnsi(Length(AProgram)) +
      ' /Length2 0 /Length3 0')]);
  end;

  procedure C(const AText, AProgram: AnsiString; ARule: TLandrixEInvoicePdfARule;
    AExpected: TLandrixEInvoicePdfARuleOutcome; const AMessage: string);
  begin
    CheckOutcome(Doc(AText, AProgram, '', Ord(AText[2]), '500', ''), ARule, AExpected, AMessage);
  end;

  procedure W(const AText, AProgram, AEnc: AnsiString; AFirst: Integer; const AWidths, ADesc: AnsiString;
    AExpected: TLandrixEInvoicePdfARuleOutcome; const AMessage: string);
  begin
    CheckOutcome(Doc(AText, AProgram, AEnc, AFirst, AWidths, ADesc), par_6_2_11_5_1, AExpected, AMessage);
  end;

  { the program P with its separator after eexec replaced by ASep }
  function Sep(const ASep: AnsiString): AnsiString;
  begin
    Result := T1Build(['.notdef', 'a'], [T1Hsbw(0), T1Hsbw(500)], [], Std, Mtx, 'RD', 'ND', ASep, 4, True);
  end;

begin
  P := Prog(['.notdef', 'a'], [T1Hsbw(0), T1Hsbw(500)]);
  PAB := Prog(['.notdef', 'a', 'b'], [T1Hsbw(0), T1Hsbw(500), T1Hsbw(500)]);
  PNow := Prog(['.notdef', 'a', 'b'], [T1Hsbw(0), T1Hsbw(500), #14]);
  P300 := Prog(['.notdef', 'a'], [T1Hsbw(300), T1Hsbw(500)]);
  { which programs veraPDF parses }
  C('(a)', P, par_6_2_11_4_1_1, pro_Passed, 'a Type 1 program');
  C('(a)', 'garbage', par_6_2_11_4_1_1, pro_Failed, 'a Type 1 program without eexec');
  C('(a)', '', par_6_2_11_4_1_1, pro_Failed, 'an empty Type 1 program');
  C('(a)', Copy(P, 1, RawPos('eexec', P, 1) + 6), par_6_2_11_4_1_1, pro_Failed,
    'the clear text part of a Type 1 program alone');
  C('(a)', T1Build(['.notdef', 'a'], [T1Hsbw(0), T1Hsbw(500)], [], Std, Mtx, 'RD', 'ND', #10, 4, False),
    par_6_2_11_4_1_1, pro_Passed, 'a Type 1 program without the zeros at its end');
  C('(a)', Sep(#13#10), par_6_2_11_4_1_2, pro_Passed, 'CR LF after eexec');
  C('(a)', Sep(#13), par_6_2_11_4_1_2, pro_Passed, 'CR after eexec');
  C('(a)', Sep(' '), par_6_2_11_4_1_2, pro_Passed, 'a space after eexec');
  C('(a)', Sep(#9), par_6_2_11_4_1_2, pro_Passed, 'a tab after eexec');
  C('(a)', Sep(#10#10), par_6_2_11_4_1_2, pro_Passed, 'two line feeds after eexec');
  C('(a)', Sep(''), par_6_2_11_4_1_1, pro_Incomplete, 'the encrypted part right after eexec: not decided');
  I := RawPos('currentfile ', P, 1);
  C('(a)', Copy(P, 1, I) + Copy(P, I + 13, MaxInt), par_6_2_11_4_1_2, pro_Passed, 'eexec without currentfile');
  C('(a)', T1Build(['.notdef', 'a'], [T1Hsbw(0), T1Hsbw(500)], [], Std, Mtx, '-|', '|-', #10, 4, True),
    par_6_2_11_4_1_2, pro_Passed, '-| and |- for RD and ND');
  C('(a)', T1Build(['.notdef', 'a'], [T1Hsbw(0), T1Hsbw(500)], [], Std, Mtx, 'RD', 'ND', #10, 0, True),
    par_6_2_11_4_1_2, pro_Passed, '/lenIV 0');
  C('(a)', T1Build(['.notdef', 'a'], [T1Hsbw(0), T1Hsbw(500)], [], Std, Mtx, 'RD', 'ND', #10, 2, True),
    par_6_2_11_4_1_2, pro_Passed, '/lenIV 2');
  C('(a)', T1Build(['.notdef', 'a'], [T1Hsbw(0), T1Hsbw(500)], [], Std, Mtx, 'RD', 'ND', #10, -1, True),
    par_6_2_11_4_1_2, pro_Incomplete, '/lenIV -1: not decided');
  { which glyphs are present }
  C('(b)', P, par_6_2_11_4_1_2, pro_Failed, 'a name the program lacks');
  C('(a)', Prog(['.notdef', 'a'], [T1Hsbw(0), #14]), par_6_2_11_4_1_2, pro_Failed,
    'a glyph without hsbw counts as missing');
  C('(a)', Prog(['a'], [T1Hsbw(500)]), par_6_2_11_4_1_2, pro_Passed, 'a program without .notdef');
  C('(a)', T1Build(['.notdef', 'a'], [T1Hsbw(0), T1Hsbw(500)], [], '', Mtx, 'RD', 'ND', #10, 4, True),
    par_6_2_11_4_1_2, pro_Failed, 'a program without /Encoding gives no code a name');
  C('(b)', T1Build(['.notdef', 'a'], [T1Hsbw(0), T1Hsbw(500)], [], Cust98, Mtx, 'RD', 'ND', #10, 4, True),
    par_6_2_11_4_1_2, pro_Passed, 'the program''s own encoding');
  CheckOutcome(Doc('(b)', T1Build(['.notdef', 'a'], [T1Hsbw(0), T1Hsbw(500)], [], Cust98, Mtx, 'RD', 'ND', #10, 4,
    True), '/Encoding << /Differences [97 /a] >>', 98, '500', ''), par_6_2_11_4_1_2, pro_Passed,
    'a code /Differences leaves out takes the program''s encoding');
  CheckOutcome(Doc('(b)', T1Build(['.notdef', 'a'], [T1Hsbw(0), T1Hsbw(500)], [], Cust98, Mtx, 'RD', 'ND', #10, 4,
    True), '/Encoding /WinAnsiEncoding', 98, '500', ''), par_6_2_11_4_1_2, pro_Failed,
    '/WinAnsiEncoding replaces the program''s encoding');
  CheckOutcome(Doc('<01>', P300, '', 1, '300', ''), par_6_2_11_4_1_2, pro_Failed,
    'a code the program''s encoding maps to .notdef is missing');
  CheckOutcome(Doc('<00>', P, '', 0, '0', ''), par_6_2_11_4_1_2, pro_Passed, 'code 0 counts as present');
  C('(a)', Prog(['.notdef', 'a'], [T1Hsbw(0), T1Num(0) + T1Num(3) + #12#16 + T1Hsbw(500)]),
    par_6_2_11_4_1_2, pro_Incomplete, 'callothersubr before hsbw: not decided');
  { .notdef }
  CheckOutcome(Doc('(a)', P, '/Encoding << /Differences [97 /.notdef] >>', 97, '0', ''), par_6_2_11_8_1,
    pro_Failed, 'the font''s encoding names .notdef');
  CheckOutcome(Doc('(a)', P, '/Encoding << /Differences [97 /.notdef] >>', 97, '0', ''), par_6_2_11_4_1_2,
    pro_Failed, 'a code named .notdef is missing');
  CheckOutcome(Doc('<00>', P, '', 0, '0', ''), par_6_2_11_8_1, pro_Passed,
    '.notdef through the program''s encoding');
  { widths }
  W('(a)', P, '', 97, '500', '', pro_Passed, 'the width of hsbw');
  W('(a)', P, '', 97, '600', '', pro_Failed, 'a width other than that of hsbw');
  W('(a)', Prog(['.notdef', 'a'], [T1Hsbw(0), T1Num(0) + T1Num(0) + T1Num(500) + T1Num(0) + #12#7#14]), '', 97,
    '600', '', pro_Failed, 'the width of sbw');
  W('(a)', Prog(['.notdef', 'a'], [T1Hsbw(0), T1Num(0) + T1Num(0) + T1Num(500) + T1Num(0) + #12#7#14]), '', 97,
    '500', '', pro_Passed, 'the width of sbw matches');
  W('(a)', T1Build(['.notdef', 'a'], [T1Hsbw(0), T1Num(0) + #10#14], [T1Num(0) + T1Num(500) + #13#11], Std, Mtx,
    'RD', 'ND', #10, 4, True), '', 97, '600', '', pro_Failed, 'hsbw in a subroutine');
  W('(a)', T1Build(['.notdef', 'a'], [T1Hsbw(0), T1Num(0) + #10#14], [T1Num(0) + T1Num(500) + #13#11], Std, Mtx,
    'RD', 'ND', #10, 4, True), '', 97, '500', '', pro_Passed, 'hsbw in a subroutine matches');
  W('(a)', Prog(['.notdef', 'a'], [T1Hsbw(0), T1Num(0) + T1Num(1000) + T1Num(2) + #12#12#13#14]), '', 97, '600', '',
    pro_Failed, 'a width from div');
  W('(a)', Prog(['.notdef', 'a'], [T1Hsbw(0), T1Num(0) + T1Num(1000) + T1Num(2) + #12#12#13#14]), '', 97, '500', '',
    pro_Passed, 'a width from div matches');
  W('(a)', Prog(['.notdef', 'a'], [T1Hsbw(0), T1Num(0) + #255#0#0#1#$F4#13#14]), '', 97, '500', '', pro_Passed,
    'a width of five bytes');
  W('(a)', Prog(['.notdef', 'a', 'b', 'c'], [T1Hsbw(0), T1Num(0) + T1Num(700) + #13 + T1Num(0) + T1Num(0) +
    T1Num(0) + T1Num(98) + T1Num(99) + #12#6, T1Hsbw(300), T1Hsbw(400)]), '', 97, '500', '', pro_Failed,
    'seac takes the width of hsbw');
  W('(a)', Prog(['.notdef', 'a', 'a'], [T1Hsbw(0), T1Hsbw(500), T1Hsbw(600)]), '', 97, '600', '', pro_Passed,
    'the last glyph of a name counts');
  W('(a)', Prog(['.notdef', 'a', 'a'], [T1Hsbw(0), T1Hsbw(500), T1Hsbw(600)]), '', 97, '500', '', pro_Failed,
    'the first glyph of a name does not count');
  W('(a)', T1Build(['.notdef', 'a'], [T1Hsbw(0), T1Hsbw(500)], [], Std, '[0.002 0 0 0.002 0 0]', 'RD', 'ND', #10, 4,
    True), '', 97, '500', '', pro_Failed, '/FontMatrix scales the width');
  W('(a)', T1Build(['.notdef', 'a'], [T1Hsbw(0), T1Hsbw(500)], [], Std, '[0.002 0 0 0.002 0 0]', 'RD', 'ND', #10, 4,
    True), '', 97, '1000', '', pro_Passed, '/FontMatrix scales the width, matching');
  W('(a)', T1Build(['.notdef', 'a'], [T1Hsbw(0), T1Hsbw(500)], [], Std, '[0.001 0.001 0 0.001 0 0]', 'RD', 'ND',
    #10, 4, True), '', 97, '500', '', pro_Passed, 'only the first element of /FontMatrix counts');
  W('(a)', T1Build(['.notdef', 'a'], [T1Hsbw(0), T1Hsbw(500)], [], Std, '[1 0 0 1 0 0]', 'RD', 'ND', #10, 4, True),
    '', 97, '500000', '', pro_Passed, 'an integer /FontMatrix');
  W('(a)', T1Build(['.notdef', 'a'], [T1Hsbw(0), T1Hsbw(500)], [], Std, '', 'RD', 'ND', #10, 4, True), '', 97,
    '0', '', pro_Failed, 'without /FontMatrix the scale is 0.001');
  W('(a)', Prog(['.notdef', 'a'], [T1Hsbw(0), T1Num(0) + T1Num(0) + #21 + T1Hsbw(500)]), '', 97, '600', '',
    pro_Failed, 'rmoveto before hsbw');
  W('(a)', Prog(['.notdef', 'a'], [T1Hsbw(0), T1Num(0) + T1Num(500) + #13]), '', 97, '500', '', pro_Passed,
    'a charstring without endchar');
  W('(a)', Prog(['.notdef', 'a'], [T1Hsbw(0), T1Num(0) + T1Num(500) + #13#0#0#2]), '', 97, '600', '', pro_Failed,
    'bytes after hsbw do not count');
  W('(a)', Prog(['.notdef', 'a'], [T1Hsbw(0), #14]), '', 97, '0', '', pro_Passed, 'a glyph without hsbw has width 0');
  W('(a)', Prog(['.notdef', 'a'], [T1Hsbw(0), #14]), '', 97, '500', '', pro_Failed,
    'a glyph without hsbw has width 0, not 500');
  W('(b)', P300, '', 98, '0', '', pro_Passed, 'a missing glyph has width 0, not that of .notdef');
  W('(b)', P300, '', 98, '300', '', pro_Failed, 'a missing glyph does not take the width of .notdef');
  W('(c)', PNow, '', 99, '300', ' /MissingWidth 300', pro_Passed, 'a missing glyph takes /MissingWidth');
  W('(c)', PNow, '', 99, '0', ' /MissingWidth 300', pro_Failed, 'a missing glyph takes /MissingWidth, not 0');
  W('(b)', PNow, '', 98, '300', ' /MissingWidth 300', pro_Passed, 'a glyph without hsbw takes /MissingWidth');
  W('<01>', P300, '', 1, '300', '', pro_Passed, 'a code the program''s encoding maps to .notdef');
  W('<01>', P300, '', 1, '0', '', pro_Failed, 'a code the program''s encoding maps to .notdef, not 0');
  W('(c)', T1Build(['.notdef', 'a'], [T1Hsbw(300), T1Hsbw(500)], [], Cust98, Mtx, 'RD', 'ND', #10, 4, True), '', 99,
    '300', '', pro_Passed, 'a code a custom encoding of the program maps to .notdef');
  W('<01>', Prog(['a'], [T1Hsbw(500)]), '', 1, '0', '', pro_Passed, '.notdef the program lacks has width 0');
  W('<00>', Prog(['a'], [T1Hsbw(500)]), '', 0, '300', ' /MissingWidth 300', pro_Passed,
    '.notdef the program lacks takes /MissingWidth');
  W('<00>', Prog(['.notdef', 'a'], [#14, T1Hsbw(500)]), '', 0, '0', '', pro_Passed, '.notdef without hsbw');
  { values beyond what this reader decides }
  W('(a)', T1Build(['.notdef', 'a'], [T1Hsbw(0), T1Hsbw(500)], [], Std, '[1000000000000000000000000 0 0 0.001 0 0]',
    'RD', 'ND', #10, 4, True), '', 97, '500', '', pro_Incomplete, 'a number of 25 digits in /FontMatrix: not decided');
  W('(a)', T1Build(['.notdef', 'a'], [T1Hsbw(0), T1Hsbw(500)], [], Std, '[10000000 0 0 0.001 0 0]', 'RD', 'ND', #10,
    4, True), '', 97, '500', '', pro_Incomplete, 'a large /FontMatrix: not decided');
  K := T1Num(1);
  for I := 1 to 4 do
    K := K + T1Num(1) + T1Num(30000) + #12#12#12#12;
  W('(a)', Prog(['.notdef', 'a'], [T1Hsbw(0), K + T1Num(500) + #13#14]), '', 97, '500', '', pro_Incomplete,
    'div growing beyond the limit: not decided');
  W('(a)', Prog(['.notdef', 'a'], [T1Hsbw(0), T1Num(2147483647) + #10 + T1Hsbw(500)]), '', 97, '500', '',
    pro_Incomplete, 'callsubr with a large index: not decided');
  { /CharSet }
  CheckOutcome(Doc('(a)', PAB, '', 97, '500', ' /CharSet (/a/b)', Tag), par_6_2_11_4_2_1, pro_Passed,
    'a /CharSet with the glyphs of a Type 1 program');
  CheckOutcome(Doc('(a)', PAB, '', 97, '500', ' /CharSet (/a)', Tag), par_6_2_11_4_2_1, pro_Failed,
    'a /CharSet without a glyph of a Type 1 program');
  CheckOutcome(Doc('(a)', PAB, '', 97, '500', ' /CharSet (/a/b/c)', Tag), par_6_2_11_4_2_1, pro_Failed,
    'a /CharSet with a name a Type 1 program lacks');
  CheckOutcome(Doc('(a)', PAB, '', 97, '500', ' /CharSet (/.notdef/a/b)', Tag), par_6_2_11_4_2_1, pro_Passed,
    '.notdef may be listed for a Type 1 program');
  CheckOutcome(Doc('(a)', PNow, '', 97, '500', ' /CharSet (/a/b)', Tag), par_6_2_11_4_2_1, pro_Failed,
    'a glyph without hsbw is not in the program');
  CheckOutcome(Doc('(a)', PNow, '', 97, '500', ' /CharSet (/a)', Tag), par_6_2_11_4_2_1, pro_Passed,
    'a glyph without hsbw need not be listed');
end;

{ 6.2.11.3.3-2 on Type 0 fonts with an embedded CMap: the /WMode of the
  CMap dictionary (0 without one) and of the CMap program agree. }
procedure TestPdfACMapWMode;
const
  Csi = '<< /Registry (Adobe) /Ordering (Identity) /Supplement 0 >>';
var
  K: AnsiString;

  { a CMap program with AWMode before its code space }
  function Prog(const AWMode: AnsiString): AnsiString;
  begin
    Result := '%!PS-Adobe-3.0 Resource-CMap'#10'/CIDInit /ProcSet findresource begin'#10'12 dict begin'#10 +
      'begincmap'#10'/CIDSystemInfo ' + Csi + ' def'#10'/CMapName /Probe-H def'#10'/CMapType 1 def'#10 + AWMode +
      #10'1 begincodespacerange'#10'<0000> <FFFF>'#10'endcodespacerange'#10'1 begincidrange'#10 +
      '<0000> <FFFF> 0'#10'endcidrange'#10'endcmap'#10'CMapName currentdict /CMap defineresource pop'#10'end'#10 +
      'end'#10;
  end;

  function Doc(const AText, AProgram, ADict: AnsiString): AnsiString;
  begin
    Result := ContentPdf('BT /F1 12 Tf ' + AText + ' ET', '', '', '/Font << /F1 10 0 R >>', [ObjText(10,
      '<< /Type /Font /Subtype /Type0 /BaseFont /Probe /Encoding 14 0 R /DescendantFonts [13 0 R] >>'),
      ObjText(11, '<< /Type /FontDescriptor /FontName /Probe /Flags 32 /FontBBox [0 0 1000 1000] /ItalicAngle 0' +
      ' /Ascent 800 /Descent -200 /CapHeight 700 /StemV 80 /FontFile3 12 0 R >>'),
      StreamObj(12, K, ' /Subtype /CIDFontType0C'), ObjText(13, '<< /Type /Font /Subtype /CIDFontType0 ' +
      '/BaseFont /Probe /CIDSystemInfo ' + Csi + ' /FontDescriptor 11 0 R /DW 500 >>'), StreamObj(14, AProgram,
      ' /Type /CMap /CMapName /Probe-H /CIDSystemInfo ' + Csi + ADict), ObjText(15, '1')]);
  end;

  procedure C(const AWMode, ADict: AnsiString; AExpected: TLandrixEInvoicePdfARuleOutcome; const AMessage: string);
  begin
    CheckOutcome(Doc('<0001> Tj', Prog(AWMode), ADict), par_6_2_11_3_3_2, AExpected, AMessage);
  end;

begin
  K := CffBuild(True, [#248#136#14, #248#136#14], [1]);
  { the values }
  C('/WMode 0 def', ' /WMode 0', pro_Passed, '/WMode 0 in both');
  C('/WMode 1 def', ' /WMode 1', pro_Passed, '/WMode 1 in both');
  C('/WMode 0 def', ' /WMode 1', pro_Failed, '/WMode 1 in the dictionary, 0 in the program');
  C('/WMode 1 def', ' /WMode 0', pro_Failed, '/WMode 0 in the dictionary, 1 in the program');
  C('/WMode 1 def', '', pro_Failed, 'a dictionary without /WMode has 0');
  C('/WMode 0 def', '', pro_Passed, 'a dictionary without /WMode and 0 in the program');
  C('', ' /WMode 1', pro_Failed, 'a program without /WMode has 0');
  C('', ' /WMode 0', pro_Passed, 'a program without /WMode and 0 in the dictionary');
  C('', '', pro_Passed, '/WMode in neither');
  C('/WMode 2 def', ' /WMode 2', pro_Passed, '/WMode 2 in both');
  C('/WMode 2 def', ' /WMode 0', pro_Failed, '/WMode 2 in the program');
  C('/WMode -1 def', ' /WMode 0', pro_Failed, 'a negative /WMode in the program');
  C('/WMode -1 def', ' /WMode -1', pro_Passed, 'a negative /WMode in both');
  C('/WMode 1.0 def', ' /WMode 1', pro_Passed, 'a real without fraction in the program');
  C('/WMode 1.0 def', ' /WMode 0', pro_Failed, 'a real without fraction in the program, 0 in the dictionary');
  C('/WMode 1 def', ' /WMode 1.0', pro_Passed, 'a real without fraction in the dictionary');
  C('/WMode 1 def', ' /WMode 15 0 R', pro_Passed, 'an indirect /WMode in the dictionary');
  C('/WMode 01 def', ' /WMode 1', pro_Passed, 'a leading zero');
  C('/WMode +1 def', ' /WMode 1', pro_Passed, 'a plus sign');
  C('/WMode 1.5 def', ' /WMode 1', pro_Incomplete, 'a real with a fraction in the program: not decided');
  C('/WMode 1 def', ' /WMode 1.5', pro_Incomplete, 'a real with a fraction in the dictionary: not decided');
  C('/WMode 4294967297 def', ' /WMode 1', pro_Incomplete, 'a value beyond 32 bits: not decided');
  C('/WMode 1 def', ' /WMode (1)', pro_Incomplete, 'a string as /WMode of the dictionary: not decided');
  C('/WMode 0 def', ' /WMode /One', pro_Incomplete, 'a name as /WMode of the dictionary: not decided');
  { reading the program }
  C('/WMode 0 def /WMode 1 def', ' /WMode 1', pro_Passed, 'the last /WMode counts');
  C('/WMode 0 def /WMode 1 def', ' /WMode 0', pro_Failed, 'the last /WMode counts, not the first');
  C('def/WMode 1 def/X', ' /WMode 0', pro_Failed, '/WMode without white space around it');
  C('/WMode %x'#10' 1 %y'#10' def', ' /WMode 0', pro_Failed, 'comments between the tokens');
  C('%/WMode 1 def', ' /WMode 0', pro_Passed, '/WMode in a comment does not count');
  C('(/WMode 1 def)', ' /WMode 0', pro_Passed, '/WMode in a string does not count');
  C('<2F574D6F6465203120646566>', ' /WMode 0', pro_Passed, '/WMode in a hexadecimal string does not count');
  C('/X << /WMode 1 def >> def', ' /WMode 0', pro_Failed, '/WMode in a dictionary counts');
  C('/X { /WMode 1 def } def', ' /WMode 0', pro_Passed, '/WMode in a procedure does not count');
  C('/X [ /WMode 1 def ] def', ' /WMode 0', pro_Passed, '/WMode in an array does not count');
  C(') /WMode 1 def', ' /WMode 0', pro_Failed, '/WMode after a stray parenthesis');
  C('} /WMode 1 def', ' /WMode 0', pro_Failed, '/WMode after a stray curly bracket');
  C(#$80#$81#$FF' /WMode 1 def', ' /WMode 0', pro_Failed, '/WMode after bytes of no token');
  C('/WMode 1', ' /WMode 0', pro_Incomplete, '/WMode without def: not decided');
  C('/WMode 1 2 def', ' /WMode 0', pro_Incomplete, '/WMode with two numbers: not decided');
  C('/WMode /One def', ' /WMode 0', pro_Incomplete, 'a name as /WMode of the program: not decided');
  C('/WMod#65 1 def', ' /WMode 0', pro_Incomplete, 'a name with #: not decided');
  C('(abc'#10'/WMode 1 def', ' /WMode 0', pro_Incomplete, 'a string not closed: not decided');
  C('/WMode 1. def', ' /WMode 1', pro_Incomplete, 'a real with a point and no digits after it: not decided');
  C('/WMode ' + StringOfChar(AnsiChar('9'), 400) + ' def', ' /WMode 1', pro_Incomplete,
    'a number of 400 digits: not decided');
  C('/WMode 0.' + StringOfChar(AnsiChar('9'), 400) + ' def', ' /WMode 1', pro_Incomplete,
    'a real of 400 digits: not decided');
  C('[ } /WMode 1 def', ' /WMode 0', pro_Incomplete, 'brackets of two kinds: not decided');
  C('<2F57', ' /WMode 0', pro_Incomplete, 'a hexadecimal string not closed: not decided');
  CheckOutcome(Doc('<0001> Tj', Prog('') + '/WMode', ' /WMode 0'), par_6_2_11_3_3_2, pro_Incomplete,
    '/WMode at the end of the program: not decided');
  CheckOutcome(Doc('<0001> Tj', Prog('/Identity-V usecmap'), ' /WMode 0'), par_6_2_11_3_3_2, pro_Incomplete,
    'the usecmap operator without /UseCMap: not decided');
  CheckOutcome(Doc('<0001> Tj', '20>', ' /WMode 0 /Filter /ASCIIHexDecode'), par_6_2_11_3_3_2, pro_Incomplete,
    'a filter other than FlateDecode: not decided');
  CheckOutcome(Doc('<0001> Tj', 'garbage', ' /WMode 0'), par_6_2_11_3_3_2, pro_Passed,
    'a program veraPDF cannot read has /WMode 0');
  CheckOutcome(Doc('<0001> Tj', 'garbage', ' /WMode 1'), par_6_2_11_3_3_2, pro_Failed,
    'a program veraPDF cannot read has /WMode 0, not 1');
  CheckOutcome(Doc('<0001> Tj', '', ' /WMode 1'), par_6_2_11_3_3_2, pro_Failed, 'an empty program has /WMode 0');
  { which fonts }
  CheckOutcome(Doc('() Tj', Prog('/WMode 1 def'), ' /WMode 0'), par_6_2_11_3_3_2, pro_Failed,
    'a font shown by an empty string is checked');
  CheckOutcome(Doc('', Prog('/WMode 1 def'), ' /WMode 0'), par_6_2_11_3_3_2, pro_Passed,
    'a font that shows no text is not checked');
  CheckOutcome(Doc('<0001> Tj', Prog('/Identity-V usecmap'#10'/WMode 0 def'), ' /WMode 0 /UseCMap /Identity-V'),
    par_6_2_11_3_3_2, pro_Incomplete, 'a CMap with usecmap: not decided');
end;

{ 6.2.11.4.1-2, 6.2.11.5-1 and 6.2.11.8-1 on Type 3 fonts: the glyph name
  of the encoding, its /CharProcs entry and the width of its glyph
  description against /Widths (the font has /FirstChar and /LastChar 97). }
procedure TestPdfAType3Glyphs;
const
  D1 = '1000 0 0 0 750 750 d1 0 0 750 750 re f';
  DA = '<< /Differences [97 /a] >>';
  Std = '[0.001 0 0 0.001 0 0]';
  FD = ' /FontDescriptor << /Type /FontDescriptor /FontName /T3 /Flags 4 /FontBBox [0 0 750 750] /ItalicAngle 0' +
    ' /Ascent 750 /Descent 0 /CapHeight 750 /StemV 80 /MissingWidth ';

  { S with AOld (of the same length as ANew, so the offsets stay) replaced by ANew }
  function RawSwap(const S, AOld, ANew: AnsiString): AnsiString;
  var
    I: Integer;
  begin
    I := RawPos(AOld, S, 1);
    Check((I > 0) and (Length(AOld) = Length(ANew)), 'RawSwap: text not found or of another length');
    Result := S;
    if (I > 0) and (Length(AOld) = Length(ANew)) then
      Result := Copy(S, 1, I - 1) + ANew + Copy(S, I + Length(AOld), MaxInt);
  end;

  function Doc(const AText, AProcs, AEnc, AWidths, AMatrix, AGlyph: AnsiString): AnsiString;
  begin
    Result := ContentPdf('BT /F1 12 Tf 10 10 Td ' + AText + ' ET', '', '', '/Font << /F1 10 0 R >>',
      [ObjText(10, '<< /Type /Font /Subtype /Type3 /FontBBox [0 0 750 750] /FontMatrix ' + AMatrix +
      ' /CharProcs << ' + AProcs + ' >> /Encoding ' + AEnc + ' /FirstChar 97 /LastChar 97 /Widths ' + AWidths +
      ' /Resources << >> >>'), StreamObj(20, AGlyph, '')]);
  end;

  { the width of glyph description AGlyph against the /Widths entry AWidths }
  procedure W(const AGlyph, AWidths: AnsiString; AExpected: TLandrixEInvoicePdfARuleOutcome; const AMessage: string);
  begin
    CheckOutcome(Doc('(a) Tj', '/a 20 0 R', DA, AWidths, Std, AGlyph), par_6_2_11_5_1, AExpected, AMessage);
  end;

  { the width of glyph description AGlyph with the stream entries ADict (a
    filter) against the /Widths entry AWidths }
  procedure FW(const AGlyph, ADict, AWidths: AnsiString; AExpected: TLandrixEInvoicePdfARuleOutcome;
    const AMessage: string);
  begin
    CheckOutcome(ContentPdf('BT /F1 12 Tf 10 10 Td (a) Tj ET', '', '', '/Font << /F1 10 0 R >>',
      [ObjText(10, '<< /Type /Font /Subtype /Type3 /FontBBox [0 0 750 750] /FontMatrix ' + Std +
      ' /CharProcs << /a 20 0 R >> /Encoding ' + DA + ' /FirstChar 97 /LastChar 97 /Widths ' + AWidths +
      ' /Resources << >> >>'), StreamObj(20, AGlyph, ADict)]), par_6_2_11_5_1, AExpected, AMessage);
  end;

  { presence of the glyph of (a) with the encoding AEnc and the entries AProcs }
  procedure P(const AProcs, AEnc: AnsiString; AExpected: TLandrixEInvoicePdfARuleOutcome; const AMessage: string);
  begin
    CheckOutcome(Doc('(a) Tj', AProcs, AEnc, '[1000]', Std, D1), par_6_2_11_4_1_2, AExpected, AMessage);
  end;

begin
  { widths }
  W(D1, '[1000]', pro_Passed, 'the d1 width and /Widths agree');
  W(D1, '[0]', pro_Failed, 'a /Widths entry other than the d1 width');
  W(D1, '[999.5]', pro_Passed, 'widths within one unit');
  W(D1, '[998.9]', pro_Failed, 'widths more than one unit apart');
  W('1000 0 d0', '[1000]', pro_Passed, 'the d0 width');
  W('1000.0 0 d0', '[1000]', pro_Passed, 'a real d0 width');
  W('-500 0 d0', '[500]', pro_Failed, 'the sign of the width counts');
  W('500 0 d0 1000 0 d0', '[500]', pro_Passed, 'the first d0 counts');
  W('% c' + #10 + '500 0 d0', '[500]', pro_Passed, 'a comment before d0');
  W('q Q 500 0 d0', '[500]', pro_Failed, 'd0 after another operator is not read');
  W('q Q 500 0 d0', '[0]', pro_Passed, 'd0 after another operator gives width 0');
  W('500 d0', '[500]', pro_Failed, 'd0 with one operand is not read');
  W('7 500 0 d0', '[7]', pro_Failed, 'd0 with three operands is not read');
  W('7 500 0 d0', '[0]', pro_Passed, 'd0 with three operands gives width 0');
  W('1000 0 0 0 750 d1', '[0]', pro_Passed, 'd1 with five operands gives width 0');
  W('1000 /x d0', '[1000]', pro_Passed, 'only the first operand of d0 must be a number');
  W('1000 0 /x 0 750 750 d1', '[1000]', pro_Passed, 'only the first operand of d1 must be a number');
  W('/x 0 d0', '[0]', pro_Passed, 'a d0 width that is no number gives 0');
  W('0 0 750 750 re f', '[1000]', pro_Failed, 'a glyph without d0 or d1 has width 0');
  W('', '[0]', pro_Passed, 'an empty glyph description has width 0');
  CheckOutcome(Doc('(a) Tj', '/a 20 0 R', DA, '[1000]', '[0.002 0 0 0.002 0 0]', '500 0 d0'), par_6_2_11_5_1,
    pro_Failed, 'the widths are compared as given, whatever the font matrix');
  CheckOutcome(Doc('(a) Tj', '/a 20 0 R', DA, '[500.75]', '[0.002 0 0 0.002 0 0]', '500 0 d0'), par_6_2_11_5_1,
    pro_Passed, 'widths within one unit with another font matrix');
  CheckOutcome(Doc('(a) Tj', '/a 20 0 R', DA, '[501.5]', '[0.002 0 0 0.002 0 0]', '500 0 d0'), par_6_2_11_5_1,
    pro_Failed, 'the tolerance does not scale with the font matrix');
  W('1000 0 ] d0', '[0]', pro_Passed, 'a stray ] before d0 gives width 0');
  { a filter without a decoder as the last filter gives no data, width 0;
    before another filter it passes the bytes on }
  FW('1000 0 d0', ' /Filter /DCTDecode', '[1000]', pro_Failed, 'a last DCTDecode gives width 0');
  FW('1000 0 d0', ' /Filter /DCTDecode', '[0]', pro_Passed, 'a last DCTDecode, width 0');
  FW('1000 0 d0', ' /Filter /FooDecode', '[0]', pro_Passed, 'an unknown last filter, width 0');
  FW('31303030203020643020>', ' /Filter [/DCTDecode /ASCIIHexDecode]', '[1000]', pro_Passed,
    'DCTDecode before ASCIIHexDecode passes the bytes on');
  FW('31303030203020643020>', ' /Filter [/ASCIIHexDecode /DCTDecode]', '[0]', pro_Passed,
    'DCTDecode after ASCIIHexDecode gives width 0');
  FW('1000 0 d0', ' /Filter /Crypt', '[1000]', pro_Passed, 'a Crypt filter without parameters');
  FW('1000 0 d0', ' /Filter /Crypt /DecodeParms << /Name /X >>', '[0]', pro_Passed,
    'a Crypt filter with another name gives width 0');
  CheckOutcome(Doc('(b) Tj', '/a 20 0 R', '<< /Differences [98 /a] >>', '[1000]', Std, D1), par_6_2_11_5_1,
    pro_Failed, 'a code outside /FirstChar to /LastChar has dictionary width 0');
  CheckOutcome(Doc('(b) Tj', '/a 20 0 R', '<< /Differences [98 /a] >>', '[0]' + FD + '1000 >>', Std, D1),
    par_6_2_11_5_1, pro_Passed, 'a code outside /FirstChar to /LastChar has the /MissingWidth');
  CheckOutcome(Doc('(b) Tj', '/a 20 0 R', '<< /Differences [98 /a] >>', '[0]' + FD + '500 >>', Std, D1),
    par_6_2_11_5_1, pro_Failed, 'a /MissingWidth other than the glyph width');
  CheckOutcome(Doc('(b) Tj', '/a 20 0 R', '<< /Differences [98 /a] >>', '[0]' + FD + 'null >>', Std, D1),
    par_6_2_11_5_1, pro_Failed, 'a null /MissingWidth is 0');
  CheckOutcome(RawSwap(Doc('(a) Tj', '/a 20 0 R', DA, '[1000]', Std, D1), '/FirstChar 97', '/FirstChar /x'),
    par_6_2_11_5_1, pro_Incomplete, 'a /FirstChar that is no number makes veraPDF stop');
  CheckOutcome(Doc('(a) Tj', '/b 20 0 R', DA, '[1000]', Std, D1), par_6_2_11_5_1, pro_Failed,
    'a missing glyph has width 0');
  { presence }
  P('/a 20 0 R', DA, pro_Passed, 'a glyph in /CharProcs');
  P('/b 20 0 R', DA, pro_Failed, 'a glyph name not in /CharProcs');
  P('/a null', DA, pro_Failed, 'a null /CharProcs entry is missing');
  P('', DA, pro_Failed, 'an empty /CharProcs');
  P('/a 5', DA, pro_Incomplete, 'a /CharProcs entry that is no stream makes veraPDF stop');
  P('/a 99 0 R', DA, pro_Incomplete, 'a /CharProcs entry that refers to nothing makes veraPDF stop');
  P('/a 20 0 R', '/WinAnsiEncoding', pro_Passed, 'the name from WinAnsiEncoding');
  P('/a 20 0 R', '/MacRomanEncoding', pro_Passed, 'the name from MacRomanEncoding');
  P('/a 20 0 R', '<< /BaseEncoding /WinAnsiEncoding >>', pro_Passed, 'the name from a base encoding');
  P('/a 20 0 R', '/StandardEncoding', pro_Failed, 'StandardEncoding gives a Type 3 font no names');
  P('/a 20 0 R', '/MacExpertEncoding', pro_Failed, 'MacExpertEncoding gives a Type 3 font no names');
  P('/a 20 0 R', '<< /BaseEncoding /StandardEncoding >>', pro_Failed, 'a StandardEncoding base gives no names');
  P('/a 20 0 R', '<< >>', pro_Failed, 'an encoding dictionary without base or differences gives no names');
  P('/a 20 0 R', '[/a]', pro_Failed, 'an encoding array gives no names');
  P('/a 20 0 R', '99 0 R', pro_Failed, 'an encoding that refers to nothing gives no names');
  CheckOutcome(Doc('<00> Tj', '/a 20 0 R', '<< /Differences [0 /a] >>', '[1000]', Std, D1), par_6_2_11_4_1_2,
    pro_Passed, 'code 0 with a glyph');
  CheckOutcome(Doc('<00> Tj', '/a 20 0 R', DA, '[1000]', Std, D1), par_6_2_11_4_1_2, pro_Failed,
    'code 0 is not special for a Type 3 font');
  { .notdef }
  CheckOutcome(Doc('(a) Tj', '/.notdef 20 0 R', '<< /Differences [97 /.notdef] >>', '[1000]', Std, D1),
    par_6_2_11_8_1, pro_Failed, 'a code named .notdef');
  CheckOutcome(Doc('(a) Tj', '/.notdef 20 0 R', '<< /Differences [97 /.notdef] >>', '[1000]', Std, D1),
    par_6_2_11_4_1_2, pro_Passed, 'a .notdef glyph in /CharProcs is present');
  CheckOutcome(Doc('3 Tr (a) Tj', '/.notdef 20 0 R', '<< /Differences [97 /.notdef] >>', '[1000]', Std, D1),
    par_6_2_11_8_1, pro_Failed, '.notdef counts in rendering mode 3');
  CheckOutcome(Doc('3 Tr (a) Tj', '/b 20 0 R', DA, '[0]', Std, D1), par_6_2_11_4_1_2, pro_Passed,
    'presence does not count in rendering mode 3');
  CheckOutcome(Doc('(a) Tj', '/a 20 0 R', DA, '[1000]', Std, D1), par_6_2_11_8_1, pro_Passed,
    'a named glyph is no .notdef');
end;

{ Encrypted documents. 6.1.7.1-1: an empty stream is not decided, a stream
  with data is. 6.6: an XMP packet that /EncryptMetadata false left
  unencrypted is not decided, an encrypted one is. The files come from
  qpdf 12.4.2 (empty user password; --static-id --static-aes-iv
  --object-streams=disable): a page with an empty content stream and one
  with q Q (RC4 128 bits), a valid PDF/A-3b file with and without
  --cleartext-metadata (AES-128). Content streams are read decrypted; with
  AES-128 only unfiltered or FlateDecode alone, otherwise veraPDF may stop.
  RgRc4, RgAes, AhxAes and JpxRc4 are encrypted twins of other tests of
  this unit (rg without an output intent, ASCIIHexDecode content, a JPEG
  2000 image veraPDF throws on) as tools/pdfcheck/crypt-oracle.py writes
  them. }
procedure TestPdfAEncryptedStreams;
const
  XmpClearAes =
    '255044462D312E370A25BFF7A2FE0A312030206F626A0A3C3C202F4D65746164617461203220302052202F5061676573' +
    '203320302052202F54797065202F436174616C6F67203E3E0A656E646F626A0A322030206F626A0A3C3C202F53756274' +
    '797065202F584D4C202F54797065202F4D65746164617461202F4C656E67746820333039203E3E0A73747265616D0A3C' +
    '3F787061636B657420626567696E3D22222069643D2257354D304D7043656869487A7265537A4E54637A6B633964223F' +
    '3E3C783A786D706D65746120786D6C6E733A783D2261646F62653A6E733A6D6574612F223E3C7264663A52444620786D' +
    '6C6E733A7264663D22687474703A2F2F7777772E77332E6F72672F313939392F30322F32322D7264662D73796E746178' +
    '2D6E7323223E3C7264663A4465736372697074696F6E207264663A61626F75743D222220786D6C6E733A706466616964' +
    '3D22687474703A2F2F7777772E6169696D2E6F72672F706466612F6E732F69642F22207064666169643A706172743D22' +
    '3322207064666169643A636F6E666F726D616E63653D2242222F3E3C2F7264663A5244463E3C2F783A786D706D657461' +
    '3E3C3F787061636B657420656E643D2277223F3E656E6473747265616D0A656E646F626A0A332030206F626A0A3C3C20' +
    '2F436F756E742031202F4B696473205B203420302052205D202F54797065202F5061676573203E3E0A656E646F626A0A' +
    '342030206F626A0A3C3C202F436F6E74656E7473203520302052202F4D65646961426F78205B20302030203631322037' +
    '3932205D202F506172656E74203320302052202F54797065202F50616765203E3E0A656E646F626A0A352030206F626A' +
    '0A3C3C202F4C656E677468203332203E3E0A73747265616D0A0E1C2A38465462707E8C9AA8B6C4D2E0E02E80B390D38D' +
    '9D9D29AF5CDC30ECD8656E6473747265616D0A656E646F626A0A362030206F626A0A3C3C202F4346203C3C202F537464' +
    '4346203C3C202F417574684576656E74202F446F634F70656E202F43464D202F4145535632202F4C656E677468203136' +
    '203E3E203E3E202F456E63727970744D657461646174612066616C7365202F46696C746572202F5374616E6461726420' +
    '2F4C656E67746820313238202F4F203C3737623866623039383032326433616233343233376561353634336330383731' +
    '30656135313233666335663838626639393361363863636135663132623430663E202F4F45203C3E202F50202D34202F' +
    '522034202F53746D46202F5374644346202F53747246202F5374644346202F55203C3938663531363839303434616631' +
    '306538613166353963616363646431663065303032313434363939306239653431313430373161346439313034393834' +
    '63313E202F5545203C3E202F562034203E3E0A656E646F626A0A787265660A3020370A30303030303030303030203635' +
    '3533352066200A30303030303030303135203030303030206E200A30303030303030303830203030303030206E200A30' +
    '303030303030343639203030303030206E200A30303030303030353238203030303030206E200A303030303030303631' +
    '37203030303030206E200A30303030303030363938203030303030206E200A747261696C6572203C3C202F526F6F7420' +
    '3120302052202F53697A652037202F4944205B3C30303131323233333434353536363737383839396161626263636464' +
    '656566663E3C33313431353932363533353839373933323338343632363433333833323739353E5D202F456E63727970' +
    '74203620302052203E3E0A7374617274787265660A313033340A2525454F460A';
  XmpEncAes =
    '255044462D312E370A25BFF7A2FE0A312030206F626A0A3C3C202F4D65746164617461203220302052202F5061676573' +
    '203320302052202F54797065202F436174616C6F67203E3E0A656E646F626A0A322030206F626A0A3C3C202F53756274' +
    '797065202F584D4C202F54797065202F4D65746164617461202F4C656E67746820333336203E3E0A73747265616D0A0E' +
    '1C2A38465462707E8C9AA8B6C4D2E0228C74CA7CF423095554345D039A016E68EE7169516287EAB62A525CF40F6652EF' +
    'B15284010728E3AF8FA80FEFE2FEAF79E7B5A00058F93C71E8FEEB7037ED23A21FFA9E665802A6941DAF3DFA08B88058' +
    'EDB107CB20D0FBDE176795B4047684F30070036360E3786381558202F95FE0AAEF37A8C9E1847E61B4C5BCB54FB3249E' +
    '4A66046225EEA800C3178C1F0105D62C41BED3B3E37F43005C46356F292F8FC8C184314C34A476DCFC06DEDA9EF03DE9' +
    '28C8E5BCA333A2F2843A0BD88A0F06660385F625989E62DFA0FA5A8A0B22FF4534F821ED39AD5C0FC8655A4243583BF5' +
    '9C9C4DDA10E1A1AD6368F059F8F9CB888D833176CD73452DCEB7B9970E61A9B2F6D7335198C603E12400F3271CF55951' +
    '9D7011AD73C2BF33C3BF92963DDC6403741FC4EB131E8D959D872ED070F726F36ED1B03619EB1B914D326805BF1B0465' +
    '6E6473747265616D0A656E646F626A0A332030206F626A0A3C3C202F436F756E742031202F4B696473205B2034203020' +
    '52205D202F54797065202F5061676573203E3E0A656E646F626A0A342030206F626A0A3C3C202F436F6E74656E747320' +
    '3520302052202F4D65646961426F78205B203020302036313220373932205D202F506172656E74203320302052202F54' +
    '797065202F50616765203E3E0A656E646F626A0A352030206F626A0A3C3C202F4C656E677468203332203E3E0A737472' +
    '65616D0A0E1C2A38465462707E8C9AA8B6C4D2E00EF1C608C14D1832A06315AB0CE6EAC3656E6473747265616D0A656E' +
    '646F626A0A362030206F626A0A3C3C202F4346203C3C202F5374644346203C3C202F417574684576656E74202F446F63' +
    '4F70656E202F43464D202F4145535632202F4C656E677468203136203E3E203E3E202F46696C746572202F5374616E64' +
    '617264202F4C656E67746820313238202F4F203C37376238666230393830323264336162333432333765613536343363' +
    '3038373130656135313233666335663838626639393361363863636135663132623430663E202F4F45203C3E202F5020' +
    '2D34202F522034202F53746D46202F5374644346202F53747246202F5374644346202F55203C32313761353237346634' +
    '393937613961313430363864633161376136306662333030323134343639393062396534313134303731613464393130' +
    '3439383463313E202F5545203C3E202F562034203E3E0A656E646F626A0A787265660A3020370A303030303030303030' +
    '302036353533352066200A30303030303030303135203030303030206E200A3030303030303030383020303030303020' +
    '6E200A30303030303030343936203030303030206E200A30303030303030353535203030303030206E200A3030303030' +
    '3030363434203030303030206E200A30303030303030373235203030303030206E200A747261696C6572203C3C202F52' +
    '6F6F74203120302052202F53697A652037202F4944205B3C303031313232333334343535363637373838393961616262' +
    '63636464656566663E3C33313431353932363533353839373933323338343632363433333833323739353E5D202F456E' +
    '6372797074203620302052203E3E0A7374617274787265660A313033380A2525454F460A';
  EmptyRc4 =
    '255044462D312E370A25BFF7A2FE0A312030206F626A0A3C3C202F4D65746164617461203220302052202F5061676573' +
    '203320302052202F54797065202F436174616C6F67203E3E0A656E646F626A0A322030206F626A0A3C3C202F53756274' +
    '797065202F584D4C202F54797065202F4D65746164617461202F4C656E67746820333039203E3E0A73747265616D0A8F' +
    '53534CD36D8D0B4096A4264495EF6AEA4E384EB2897B82A166E818F9A11051B11EC40A96AEC752ABA1DF5A6BD21537FE' +
    'ACAE97BF5B4A9AA1A0CCA31C1B6E4E2CEEFFFB124C6E393D9630172FC5F4DFD2F40A53DB22BDD17B75E45CC6A1219AA1' +
    '3605DCBD05E02372154A754168AC5A40ADE869DE8EAD0BCB44E572C909890274657362EB7273315492038779AA18EFC9' +
    '7338A247C8E06D14BC442D22D4CE21B7EA58E46AA830C228C3A3FA59BA54948A09A7AD68FC21B316376332D32E2C4890' +
    '6A99AEAC94D3C3EA4F253E9740CB4FFADDC19D90C9DE79301C1F34FDFC5DC862834FC9B8F08B638A90DE53955ABB1277' +
    '46D7E1FA82B2AB989EDF57966B97FFC1D143797B13DC11D6642EC62F65EA8B71B0EF9D2B79D02D7BA8EAD396C95E88B9' +
    '9E268248C1B1628A014472402EBDE9D18A5920BE656E6473747265616D0A656E646F626A0A332030206F626A0A3C3C20' +
    '2F436F756E742031202F4B696473205B203420302052205D202F54797065202F5061676573203E3E0A656E646F626A0A' +
    '342030206F626A0A3C3C202F436F6E74656E7473203520302052202F4D65646961426F78205B20302030203631322037' +
    '3932205D202F506172656E74203320302052202F54797065202F50616765203E3E0A656E646F626A0A352030206F626A' +
    '0A3C3C202F4C656E6774682030203E3E0A73747265616D0A656E6473747265616D0A656E646F626A0A362030206F626A' +
    '0A3C3C202F46696C746572202F5374616E64617264202F4C656E67746820313238202F4F203C37376238666230393830' +
    '323264336162333432333765613536343363303837313065613531323366633566383862663939336136386363613566' +
    '3132623430663E202F50202D34202F522033202F55203C32313761353237346634393937613961313430363864633161' +
    '3761363066623330303231343436393930623965343131343037316134643931303439383463313E202F562032203E3E' +
    '0A656E646F626A0A787265660A3020370A303030303030303030302036353533352066200A3030303030303030313520' +
    '3030303030206E200A30303030303030303830203030303030206E200A30303030303030343639203030303030206E20' +
    '0A30303030303030353238203030303030206E200A30303030303030363137203030303030206E200A30303030303030' +
    '363635203030303030206E200A747261696C6572203C3C202F526F6F74203120302052202F53697A652037202F494420' +
    '5B3C30303131323233333434353536363737383839396161626263636464656566663E3C333134313539323635333538' +
    '39373933323338343632363433333833323739353E5D202F456E6372797074203620302052203E3E0A73746172747872' +
    '65660A3837320A2525454F460A';
  QQRc4 =
    '255044462D312E370A25BFF7A2FE0A312030206F626A0A3C3C202F4D65746164617461203220302052202F5061676573' +
    '203320302052202F54797065202F436174616C6F67203E3E0A656E646F626A0A322030206F626A0A3C3C202F53756274' +
    '797065202F584D4C202F54797065202F4D65746164617461202F4C656E67746820333039203E3E0A73747265616D0A8F' +
    '53534CD36D8D0B4096A4264495EF6AEA4E384EB2897B82A166E818F9A11051B11EC40A96AEC752ABA1DF5A6BD21537FE' +
    'ACAE97BF5B4A9AA1A0CCA31C1B6E4E2CEEFFFB124C6E393D9630172FC5F4DFD2F40A53DB22BDD17B75E45CC6A1219AA1' +
    '3605DCBD05E02372154A754168AC5A40ADE869DE8EAD0BCB44E572C909890274657362EB7273315492038779AA18EFC9' +
    '7338A247C8E06D14BC442D22D4CE21B7EA58E46AA830C228C3A3FA59BA54948A09A7AD68FC21B316376332D32E2C4890' +
    '6A99AEAC94D3C3EA4F253E9740CB4FFADDC19D90C9DE79301C1F34FDFC5DC862834FC9B8F08B638A90DE53955ABB1277' +
    '46D7E1FA82B2AB989EDF57966B97FFC1D143797B13DC11D6642EC62F65EA8B71B0EF9D2B79D02D7BA8EAD396C95E88B9' +
    '9E268248C1B1628A014472402EBDE9D18A5920BE656E6473747265616D0A656E646F626A0A332030206F626A0A3C3C20' +
    '2F436F756E742031202F4B696473205B203420302052205D202F54797065202F5061676573203E3E0A656E646F626A0A' +
    '342030206F626A0A3C3C202F436F6E74656E7473203520302052202F4D65646961426F78205B20302030203631322037' +
    '3932205D202F506172656E74203320302052202F54797065202F50616765203E3E0A656E646F626A0A352030206F626A' +
    '0A3C3C202F4C656E6774682033203E3E0A73747265616D0AEFDEB2656E6473747265616D0A656E646F626A0A36203020' +
    '6F626A0A3C3C202F46696C746572202F5374616E64617264202F4C656E67746820313238202F4F203C37376238666230' +
    '393830323264336162333432333765613536343363303837313065613531323366633566383862663939336136386363' +
    '6135663132623430663E202F50202D34202F522033202F55203C32313761353237346634393937613961313430363864' +
    '6331613761363066623330303231343436393930623965343131343037316134643931303439383463313E202F562032' +
    '203E3E0A656E646F626A0A787265660A3020370A303030303030303030302036353533352066200A3030303030303030' +
    '3135203030303030206E200A30303030303030303830203030303030206E200A30303030303030343639203030303030' +
    '206E200A30303030303030353238203030303030206E200A30303030303030363137203030303030206E200A30303030' +
    '303030363638203030303030206E200A747261696C6572203C3C202F526F6F74203120302052202F53697A652037202F' +
    '4944205B3C30303131323233333434353536363737383839396161626263636464656566663E3C333134313539323635' +
    '33353839373933323338343632363433333833323739353E5D202F456E6372797074203620302052203E3E0A73746172' +
    '74787265660A3837350A2525454F460A';

  RgRc4 =
    '255044462D312E370A25E2E3CFD30A312030206F626A0A3C3C202F54797065202F436174616C6F67202F506167657320' +
    '322030205220203E3E0A656E646F626A0A322030206F626A0A3C3C202F54797065202F5061676573202F4B696473205B' +
    '33203020525D202F436F756E742031203E3E0A656E646F626A0A332030206F626A0A3C3C202F54797065202F50616765' +
    '202F506172656E74203220302052202F4D65646961426F78205B30203020363132203739325D202F436F6E74656E7473' +
    '20342030205220202F5265736F7572636573203C3C20203E3E203E3E0A656E646F626A0A342030206F626A0A3C3C202F' +
    '4C656E677468203233203E3E0A73747265616D0AF347558D82E4E23D704793E44AA509D450D5A182C4327C0A656E6473' +
    '747265616D0A656E646F626A0A787265660A3020350A3030303030303030303020363535333520660D0A303030303030' +
    '30303135203030303030206E0D0A30303030303030303635203030303030206E0D0A3030303030303031323220303030' +
    '3030206E0D0A30303030303030323238203030303030206E0D0A747261696C65720A3C3C202F53697A652035202F526F' +
    '6F74203120302052202F4944205B3C30313032303330343035303630373038303930413042304330443045304631303E' +
    '3C30313032303330343035303630373038303930413042304330443045304631303E5D203E3E0A737461727478726566' +
    '0A3330310A2525454F460A352030206F626A0A3C3C202F46696C746572202F5374616E64617264202F562032202F5220' +
    '33202F4C656E67746820313238202F4F203C353636666138373365653333633739376364336239303466646164663831' +
    '346166613334646639613338663665643431623938346532633664613261613666353E202F55203C6532316363336431' +
    '336230666161393933346462376432306631316533333365303030303030303030303030303030303030303030303030' +
    '30303030303030303E202F50202D34203E3E0A656E646F626A0A787265660A3520310A30303030303030353339203030' +
    '303030206E200A747261696C65720A3C3C202F53697A652036202F526F6F74203120302052202F456E63727970742035' +
    '20302052202F4944205B3C33313431353932363533353839373933323338343632363433333833323739353E3C333134' +
    '31353932363533353839373933323338343632363433333833323739353E5D202F5072657620333031203E3E0A737461' +
    '7274787265660A3734360A2525454F460A';
  RgAes =
    '255044462D312E370A25E2E3CFD30A312030206F626A0A3C3C202F54797065202F436174616C6F67202F506167657320' +
    '322030205220203E3E0A656E646F626A0A322030206F626A0A3C3C202F54797065202F5061676573202F4B696473205B' +
    '33203020525D202F436F756E742031203E3E0A656E646F626A0A332030206F626A0A3C3C202F54797065202F50616765' +
    '202F506172656E74203220302052202F4D65646961426F78205B30203020363132203739325D202F436F6E74656E7473' +
    '20342030205220202F5265736F7572636573203C3C20203E3E203E3E0A656E646F626A0A342030206F626A0A3C3C202F' +
    '4C656E677468203438203E3E0A73747265616D0A000102030405060708090A0B0C0D0E0FC1FC97EED56479BFB27E76BF' +
    '89D68265E2A0BB493909BA24BE2E750695CCFF470A656E6473747265616D0A656E646F626A0A787265660A3020350A30' +
    '30303030303030303020363535333520660D0A30303030303030303135203030303030206E0D0A303030303030303036' +
    '35203030303030206E0D0A30303030303030313232203030303030206E0D0A3030303030303032323820303030303020' +
    '6E0D0A747261696C65720A3C3C202F53697A652035202F526F6F74203120302052202F4944205B3C3031303230333034' +
    '3035303630373038303930413042304330443045304631303E3C30313032303330343035303630373038303930413042' +
    '304330443045304631303E5D203E3E0A7374617274787265660A3332360A2525454F460A352030206F626A0A3C3C202F' +
    '46696C746572202F5374616E64617264202F562034202F522034202F4C656E67746820313238202F4346203C3C202F53' +
    '74644346203C3C202F43464D202F4145535632202F4C656E677468203136203E3E203E3E202F53746D46202F53746443' +
    '46202F53747246202F5374644346202F4F203C3536366661383733656533336337393763643362393034666461646638' +
    '31346166613334646639613338663665643431623938346532633664613261613666353E202F55203C65323163633364' +
    '313362306661613939333464623764323066313165333333653030303030303030303030303030303030303030303030' +
    '3030303030303030303E202F50202D34203E3E0A656E646F626A0A787265660A3520310A303030303030303536342030' +
    '30303030206E200A747261696C65720A3C3C202F53697A652036202F526F6F74203120302052202F456E637279707420' +
    '3520302052202F4944205B3C33313431353932363533353839373933323338343632363433333833323739353E3C3331' +
    '3431353932363533353839373933323338343632363433333833323739353E5D202F5072657620333236203E3E0A7374' +
    '617274787265660A3834330A2525454F460A';
  AhxAes =
    '255044462D312E370A25E2E3CFD30A312030206F626A0A3C3C202F54797065202F436174616C6F67202F506167657320' +
    '322030205220203E3E0A656E646F626A0A322030206F626A0A3C3C202F54797065202F5061676573202F4B696473205B' +
    '33203020525D202F436F756E742031203E3E0A656E646F626A0A332030206F626A0A3C3C202F54797065202F50616765' +
    '202F506172656E74203220302052202F4D65646961426F78205B30203020363132203739325D202F436F6E74656E7473' +
    '20342030205220202F5265736F7572636573203C3C20203E3E203E3E0A656E646F626A0A342030206F626A0A3C3C202F' +
    '4C656E677468203830202F46696C746572202F41534349494865784465636F6465203E3E0A73747265616D0A00010203' +
    '0405060708090A0B0C0D0E0F7481CD448BF4CDBE4708344F2A5AB8E497EA08DFCC6515AA15C953140A8ACA0B173234B3' +
    '30CB269287FCBA0B9437A0C1AACEC2231CE7DA65B03D9C04B39EDEE90A656E6473747265616D0A656E646F626A0A7872' +
    '65660A3020350A3030303030303030303020363535333520660D0A30303030303030303135203030303030206E0D0A30' +
    '303030303030303635203030303030206E0D0A30303030303030313232203030303030206E0D0A303030303030303232' +
    '38203030303030206E0D0A747261696C65720A3C3C202F53697A652035202F526F6F74203120302052202F4944205B3C' +
    '30313032303330343035303630373038303930413042304330443045304631303E3C3031303230333034303530363037' +
    '3038303930413042304330443045304631303E5D203E3E0A7374617274787265660A3338320A2525454F460A35203020' +
    '6F626A0A3C3C202F46696C746572202F5374616E64617264202F562034202F522034202F4C656E67746820313238202F' +
    '4346203C3C202F5374644346203C3C202F43464D202F4145535632202F4C656E677468203136203E3E203E3E202F5374' +
    '6D46202F5374644346202F53747246202F5374644346202F4F203C353636666138373365653333633739376364336239' +
    '303466646164663831346166613334646639613338663665643431623938346532633664613261613666353E202F5520' +
    '3C6532316363336431336230666161393933346462376432306631316533333365303030303030303030303030303030' +
    '30303030303030303030303030303030303E202F50202D34203E3E0A656E646F626A0A787265660A3520310A30303030' +
    '303030363230203030303030206E200A747261696C65720A3C3C202F53697A652036202F526F6F74203120302052202F' +
    '456E6372797074203520302052202F4944205B3C33313431353932363533353839373933323338343632363433333833' +
    '323739353E3C33313431353932363533353839373933323338343632363433333833323739353E5D202F507265762033' +
    '3832203E3E0A7374617274787265660A3839390A2525454F460A';
  JpxRc4 =
    '255044462D312E370A25E2E3CFD30A312030206F626A0A3C3C202F54797065202F436174616C6F67202F506167657320' +
    '322030205220203E3E0A656E646F626A0A322030206F626A0A3C3C202F54797065202F5061676573202F4B696473205B' +
    '33203020525D202F436F756E742031203E3E0A656E646F626A0A332030206F626A0A3C3C202F54797065202F50616765' +
    '202F506172656E74203220302052202F4D65646961426F78205B30203020363132203739325D202F436F6E74656E7473' +
    '20342030205220202F5265736F7572636573203C3C202F584F626A656374203C3C202F496D20313020302052203E3E20' +
    '3E3E203E3E0A656E646F626A0A342030206F626A0A3C3C202F4C656E677468203132203E3E0A73747265616D0AF34755' +
    '8D82E4A17A221293BA0A656E6473747265616D0A656E646F626A0A31302030206F626A0A3C3C202F4C656E6774682037' +
    '33202F54797065202F584F626A656374202F53756274797065202F496D616765202F57696474682031202F4865696768' +
    '742031202F42697473506572436F6D706F6E656E742038202F46696C746572202F4A50584465636F6465203E3E0A7374' +
    '7265616D0AD0BFE3A5A3C5332B21A7D911E0BA1BE31CD99FCF1B6C86EBE377B4132A00B4FC71083F32DDD31C5B5832D5' +
    '02F024FA7D4F191E5A3B3ADB33C2F68C737264B58B5F6AD72EA4463B4D620A656E6473747265616D0A656E646F626A0A' +
    '787265660A302031310A3030303030303030303020363535333520660D0A30303030303030303135203030303030206E' +
    '0D0A30303030303030303635203030303030206E0D0A30303030303030313232203030303030206E0D0A303030303030' +
    '30323533203030303030206E0D0A3030303030303030303020363535333520660D0A3030303030303030303020363535' +
    '333520660D0A3030303030303030303020363535333520660D0A3030303030303030303020363535333520660D0A3030' +
    '303030303030303020363535333520660D0A30303030303030333135203030303030206E0D0A747261696C65720A3C3C' +
    '202F53697A65203131202F526F6F74203120302052202F4944205B3C3031303230333034303530363037303830393041' +
    '3042304330443045304631303E3C30313032303330343035303630373038303930413042304330443045304631303E5D' +
    '203E3E0A7374617274787265660A3532380A2525454F460A31312030206F626A0A3C3C202F46696C746572202F537461' +
    '6E64617264202F562032202F522033202F4C656E67746820313238202F4F203C35363666613837336565333363373937' +
    '636433623930346664616466383134616661333464663961333866366564343162393834653263366461326161366635' +
    '3E202F55203C653231636333643133623066616139393334646237643230663131653333336530303030303030303030' +
    '303030303030303030303030303030303030303030303E202F50202D34203E3E0A656E646F626A0A787265660A313120' +
    '310A30303030303030383838203030303030206E200A747261696C65720A3C3C202F53697A65203132202F526F6F7420' +
    '3120302052202F456E637279707420313120302052202F4944205B3C3331343135393236353335383937393332333834' +
    '3632363433333833323739353E3C33313431353932363533353839373933323338343632363433333833323739353E5D' +
    '202F5072657620353238203E3E0A7374617274787265660A313039360A2525454F460A';

  function Unhex(const AHex: AnsiString): AnsiString;
  var
    I: Integer;

    function Nibble(C: AnsiChar): Integer;
    begin
      if C <= '9' then
        Result := Ord(C) - Ord('0')
      else
        Result := Ord(C) - Ord('A') + 10;
    end;

  begin
    Result := '';
    SetLength(Result, Length(AHex) div 2);
    for I := 1 to Length(AHex) div 2 do
      Result[I] := AnsiChar(Nibble(AHex[2 * I - 1]) * 16 + Nibble(AHex[2 * I]));
  end;

begin
  CheckOutcome(Unhex(EmptyRc4), par_6_1_7_1_1, pro_Incomplete, 'an empty stream in an encrypted document');
  CheckOutcome(Unhex(QQRc4), par_6_1_7_1_1, pro_Passed, 'a stream with data in an encrypted document');
  CheckOutcome(Unhex(XmpClearAes), par_6_6_4_1, pro_Incomplete, 'XMP left unencrypted');
  CheckOutcome(Unhex(XmpEncAes), par_6_6_4_1, pro_Passed, 'encrypted XMP');
  CheckOutcome(Unhex(XmpEncAes), par_6_6_4_2, pro_Passed, 'encrypted XMP with pdfaid:part 3');
  CheckOutcome(Unhex(RgRc4), par_6_2_4_3_2, pro_Failed, 'rg without an output intent in content encrypted with RC4');
  CheckOutcome(Unhex(RgAes), par_6_2_4_3_2, pro_Failed, 'rg without an output intent in content encrypted with AES');
  CheckOutcome(Unhex(AhxAes), par_6_2_4_3_2, pro_Incomplete,
    'ASCIIHexDecode content encrypted with AES leaves every rule open');
  CheckOutcome(Unhex(JpxRc4), par_6_1_12_1, pro_Incomplete,
    'a JPEG 2000 image veraPDF throws on makes it stop also encrypted with RC4');
end;

{ 6.2.11.4.1-2, 6.2.11.5-1, 6.2.11.8-1 and 6.1.13-10 on Type 0 fonts with
  an embedded CMap: the codes and CIDs of its program. The CFF program has
  the CIDs 0, 1 (width 500) and 5 (width 700), /DW is 500: a code on CID 1
  passes, on CID 5 fails the widths, on a CID the program lacks fails
  presence and .notdef, on CID 0 fails .notdef. }
procedure TestPdfACMapGlyphs;
const
  Csi = '<< /Registry (Adobe) /Ordering (Identity) /Supplement 0 >>';
  Cs2 = '1 begincodespacerange'#10'<0000> <FFFF>'#10'endcodespacerange'#10;
  Cs1 = '1 begincodespacerange <00> <7F> endcodespacerange'#10;
  Sj = '2 begincodespacerange <00> <7F> <8140> <9FFC> endcodespacerange'#10;
  IdMap = '1 begincidrange <0000> <FFFF> 0 endcidrange'#10;
  GidMap = '/CIDToGIDMap /Identity';
  Digits: AnsiString = '0123456789ABCDEF';
var
  K, T, Many: AnsiString;
  I: Integer;

  { a CMap program with the codespace ASpace and the entries AMap }
  function Prog(const ASpace, AMap: AnsiString): AnsiString;
  begin
    Result := '%!PS-Adobe-3.0 Resource-CMap'#10'/CIDInit /ProcSet findresource begin'#10'12 dict begin'#10 +
      'begincmap'#10'/CIDSystemInfo ' + Csi + ' def'#10'/CMapName /Probe-H def'#10'/CMapType 1 def'#10 + ASpace +
      AMap + 'endcmap'#10'CMapName currentdict /CMap defineresource pop'#10'end'#10'end'#10;
  end;

  { the font over the CFF program, or with ACidFont the CIDFontType2 font
    (with ACidFont in its dictionary) over the TrueType program }
  function Doc(const AText, AProgram, ADict, ACidFont, AW: AnsiString): AnsiString;
  var
    Sub, FontFile, FontProg: AnsiString;
  begin
    if ACidFont <> '' then
    begin
      Sub := 'CIDFontType2 ' + ACidFont;
      FontFile := '/FontFile2';
      FontProg := StreamObj(12, T, '');
    end
    else
    begin
      Sub := 'CIDFontType0';
      FontFile := '/FontFile3';
      FontProg := StreamObj(12, K, ' /Subtype /CIDFontType0C');
    end;
    Result := ContentPdf('BT /F1 12 Tf ' + AText + ' ET', '', '', '/Font << /F1 10 0 R >>', [ObjText(10,
      '<< /Type /Font /Subtype /Type0 /BaseFont /Probe /Encoding 14 0 R /DescendantFonts [13 0 R] >>'),
      ObjText(11, '<< /Type /FontDescriptor /FontName /Probe /Flags 32 /FontBBox [0 0 1000 1000] /ItalicAngle 0' +
      ' /Ascent 800 /Descent -200 /CapHeight 700 /StemV 80 ' + FontFile + ' 12 0 R >>'), FontProg,
      ObjText(13, '<< /Type /Font ' +
      '/Subtype /' + Sub + ' /BaseFont /Probe /CIDSystemInfo ' + Csi + ' /FontDescriptor 11 0 R /DW 500' + AW +
      ' >>'), StreamObj(14, AProgram, ' /Type /CMap /CMapName /Probe-H /CIDSystemInfo ' + Csi + ADict)]);
  end;

  { the three glyph rules for the string AText }
  procedure G(const AText, ASpace, AMap: AnsiString; APresent, AWidth, ANotdef: TLandrixEInvoicePdfARuleOutcome;
    const AMessage: string);
  var
    D: AnsiString;
  begin
    D := Doc(AText + ' Tj', Prog(ASpace, AMap), '', '', '');
    CheckOutcome(D, par_6_2_11_4_1_2, APresent, AMessage + ' (presence)');
    CheckOutcome(D, par_6_2_11_5_1, AWidth, AMessage + ' (widths)');
    CheckOutcome(D, par_6_2_11_8_1, ANotdef, AMessage + ' (.notdef)');
  end;

  { 6.1.13-10 for the entries AMap, the font showing AText }
  procedure L(const AText, AMap, ADict: AnsiString; AExpected: TLandrixEInvoicePdfARuleOutcome;
    const AMessage: string);
  begin
    CheckOutcome(Doc(AText, Prog(Cs2, AMap), ADict, '', ''), par_6_1_13_10, AExpected, AMessage);
  end;

  { the three glyph rules over the TrueType program }
  procedure TT(const AText, AMap, AW: AnsiString; APresent, AWidth, ANotdef: TLandrixEInvoicePdfARuleOutcome;
    const AMessage: string);
  var
    D: AnsiString;
  begin
    D := Doc(AText + ' Tj', Prog(Cs2, AMap), '', GidMap, AW);
    CheckOutcome(D, par_6_2_11_4_1_2, APresent, AMessage + ' (presence)');
    CheckOutcome(D, par_6_2_11_5_1, AWidth, AMessage + ' (widths)');
    CheckOutcome(D, par_6_2_11_8_1, ANotdef, AMessage + ' (.notdef)');
  end;

begin
  K := CffBuild(True, [#248#136#14, #248#136#14, #249#80#14], [1, 5]);
  T := TtfBuild([3, 1], Fmt0([97, 1]), '');
  { CIDs }
  G('<0001>', Cs2, IdMap, pro_Passed, pro_Passed, pro_Passed, 'a code on CID 1');
  G('<0005>', Cs2, IdMap, pro_Passed, pro_Failed, pro_Passed, 'a code on CID 5');
  G('<0003>', Cs2, IdMap, pro_Failed, pro_Passed, pro_Failed, 'a code on a CID the program lacks');
  G('<0000>', Cs2, IdMap, pro_Passed, pro_Passed, pro_Failed, 'code 0 on CID 0');
  G('<0002>', Cs2, '1 begincidrange <0000> <00FF> 3 endcidrange'#10, pro_Passed, pro_Failed, pro_Passed,
    'a cidrange from CID 3');
  G('<0002>', Cs2, '1 begincidchar <0002> 5 endcidchar'#10, pro_Passed, pro_Failed, pro_Passed, 'a cidchar');
  G('<0002>', Cs2, '1 begincidchar <0003> 1 endcidchar'#10, pro_Failed, pro_Passed, pro_Failed,
    'a code without entry is CID 0');
  G('<0002>', Cs2, '1 beginnotdefrange <0000> <00FF> 5 endnotdefrange'#10, pro_Passed, pro_Failed, pro_Passed,
    'a notdefrange gives its CID to every code');
  G('<0002>', Cs2, '1 begincidchar <0002> 5 endcidchar'#10'1 beginnotdefrange <0000> <00FF> 1 endnotdefrange'#10,
    pro_Passed, pro_Failed, pro_Passed, 'a cidchar wins over a later notdefrange');
  G('<0002>', Cs2, '1 beginnotdefrange <0000> <00FF> 1 endnotdefrange'#10'1 begincidchar <0002> 5 endcidchar'#10,
    pro_Passed, pro_Failed, pro_Passed, 'a cidchar wins over an earlier notdefrange');
  G('<0002>', Cs2, '2 beginnotdefrange <0000> <00FF> 5 <0000> <00FF> 1 endnotdefrange'#10, pro_Passed, pro_Failed,
    pro_Passed, 'the first notdefrange wins');
  G('<0002>', Cs2, '2 begincidrange <0000> <00FF> 0 <0002> <0002> 5 endcidrange'#10, pro_Passed, pro_Failed,
    pro_Passed, 'the last cidrange wins');
  G('<0002>', Cs2, '2 begincidrange <0002> <0002> 5 <0000> <00FF> 0 endcidrange'#10, pro_Failed, pro_Passed,
    pro_Failed, 'the last cidrange wins, not the first');
  G('<0002>', Cs2, '1 begincidrange <0000> <00FF> 3 endcidrange'#10'1 begincidrange <0000> <00FF> 0 endcidrange'#10,
    pro_Failed, pro_Passed, pro_Failed, 'the last block wins');
  G('<0005>', Cs2, '1 begincidchar <05> 5 endcidchar'#10, pro_Passed, pro_Failed, pro_Passed,
    'a source code of one byte matches a code of two with its value');
  G('<0101>', Cs2, '1 begincidrange <00FC> <0105> 0 endcidrange'#10, pro_Passed, pro_Failed, pro_Passed,
    'a cidrange across a byte boundary');
  G('<0005>', Cs2, '1 begincidrange <0009> <0001> 0 endcidrange'#10, pro_Failed, pro_Passed, pro_Failed,
    'a cidrange with the high bound below the low one has no codes');
  G('<0000>', Cs2, '1 begincidchar <0000> 3 endcidchar'#10, pro_Passed, pro_Passed, pro_Failed,
    'code 0 on a CID the program lacks is not checked for presence');
  G('<0002>', Cs2, '1 begincidchar <0002> 0 endcidchar'#10, pro_Failed, pro_Passed, pro_Failed,
    'another code on CID 0');
  G('<00000002>', Cs2, '2 begincidchar <0000> 3 <0002> 3 endcidchar'#10, pro_Failed, pro_Passed, pro_Failed,
    'code 0 and another code on one CID the program lacks');
  G('<0001>', Cs2, '1 begincidchar <0001> 65535 endcidchar'#10, pro_Failed, pro_Passed, pro_Failed, 'CID 65535');
  G('<0001>', Cs2, '1 begincidchar <0001> 65536 endcidchar'#10, pro_Failed, pro_Incomplete, pro_Failed,
    'CID 65536 has no glyph, its widths are not decided');
  G('<0001>', Cs2, '1 begincidchar <0001> -1 endcidchar'#10, pro_Failed, pro_Incomplete, pro_Failed,
    'a negative CID has no glyph');
  { codes }
  G('<0105>', '1 begincodespacerange <00> <FF> endcodespacerange'#10, '1 begincidrange <00> <FF> 0 endcidrange'#10,
    pro_Passed, pro_Failed, pro_Passed, 'codes of one byte');
  G('<00000005>', '1 begincodespacerange <00000000> <FFFFFFFF> endcodespacerange'#10,
    '1 begincidrange <00000000> <000000FF> 0 endcidrange'#10, pro_Passed, pro_Failed, pro_Passed, 'codes of four bytes');
  G('<80000005>', '1 begincodespacerange <00000000> <FFFFFFFF> endcodespacerange'#10,
    '1 begincidchar <00000005> 5 endcidchar'#10, pro_Incomplete, pro_Incomplete, pro_Incomplete,
    'a code beyond 31 bits: not decided');
  G('<000005>', '1 begincodespacerange <000000> <FFFFFF> endcodespacerange'#10,
    '1 begincidrange <000000> <0000FF> 0 endcidrange'#10, pro_Passed, pro_Failed, pro_Passed, 'codes of three bytes');
  G('<01800501>', '2 begincodespacerange <00> <7F> <8000> <FFFF> endcodespacerange'#10,
    '2 begincidrange <00> <7F> 0 <8000> <80FF> 0 endcidrange'#10, pro_Passed, pro_Failed, pro_Passed,
    'codes of one and two bytes');
  G('<85>', Cs1, '1 begincidchar <85> 5 endcidchar'#10, pro_Passed, pro_Passed, pro_Failed,
    'a byte outside the codespace is code 0');
  G('<85>', Cs1, '1 begincidchar <00> 5 endcidchar'#10, pro_Passed, pro_Failed, pro_Passed,
    'code 0 outside the codespace takes the CID of code 0');
  G('<8505>', Cs1, '1 begincidchar <05> 5 endcidchar'#10, pro_Passed, pro_Failed, pro_Failed,
    'a byte outside the codespace is one code');
  G('<812005>', Sj, '2 begincidchar <20> 5 <05> 1 endcidchar'#10, pro_Passed, pro_Passed, pro_Failed,
    'a first byte of a two-byte range takes two bytes');
  G('<A02005>', Sj, '2 begincidchar <20> 5 <05> 1 endcidchar'#10, pro_Passed, pro_Failed, pro_Failed,
    'a first byte of no range takes the length of the first range');
  G('<820005>', Sj, '2 begincidchar <8200> 5 <05> 1 endcidchar'#10, pro_Passed, pro_Passed, pro_Failed,
    'each byte of a code lies in the bytes of the bounds');
  G('<0181>', Sj, '2 begincidchar <01> 1 <81FF> 5 endcidchar'#10, pro_Passed, pro_Passed, pro_Failed,
    'a byte beyond the string is FF');
  G('<000105>', Cs2, IdMap + '1 begincidchar <05FF> 5 endcidchar'#10, pro_Passed, pro_Failed, pro_Passed,
    'a last single byte reads FF after it');
  G('<0590>', '2 begincodespacerange <00> <7F> <9000> <90FF> endcodespacerange'#10,
    '2 begincidchar <90FF> 5 <05> 1 endcidchar'#10, pro_Passed, pro_Failed, pro_Passed,
    'a last first byte of a two-byte range reads FF after it');
  G('<8120>', '2 begincodespacerange <8140> <81FC> <8100> <81FF> endcodespacerange'#10,
    '2 begincidchar <8120> 5 <00> 1 endcidchar'#10, pro_Passed, pro_Passed, pro_Passed,
    'the first range whose first byte matches decides');
  G('<8120814005>', '1 begincodespacerange <814000> <81FFFF> endcodespacerange'#10,
    '2 begincidchar <814005> 5 <00> 1 endcidchar'#10, pro_Passed, pro_Passed, pro_Passed,
    'a code not in its range takes the length of the range');
  G('<058005>', '2 begincodespacerange <8000> <8FFF> <900000> <9FFFFF> endcodespacerange'#10,
    '2 begincidchar <8005> 5 <00> 1 endcidchar'#10, pro_Passed, pro_Passed, pro_Passed,
    'a first byte of no range takes two bytes after a two-byte range');
  G('<81200505>', '2 begincodespacerange <8140> <81FC> <810000> <81FFFF> endcodespacerange'#10,
    '2 begincidchar <812005> 5 <00> 1 endcidchar'#10, pro_Passed, pro_Passed, pro_Passed,
    'a two-byte range stops the search before a longer one');
  G('<0005>', '', '1 begincidchar <0005> 5 endcidchar'#10, pro_Passed, pro_Passed, pro_Failed,
    'without codespace every code is 0');
  { more than 64 entries (a lookup table): the same choice of entry }
  Many := '';
  for I := 16 to 99 do
    Many := Many + '<00' + Digits[I div 16 + 1] + Digits[I mod 16 + 1] + '> 3'#10;
  Many := '84 begincidchar'#10 + Many + 'endcidchar'#10 +
    '2 beginnotdefrange <0000> <00FF> 5 <0000> <FFFF> 1 endnotdefrange'#10 +
    '3 begincidrange <0042> <0050> 1 <0045> <0045> 5 <0060> <0001> 5 endcidrange'#10 +
    '1 begincidrange <FFF0> <00010010> 5 endcidrange'#10;
  G('<0042>', Cs2, Many, pro_Passed, pro_Passed, pro_Passed, 'a table: a later cidrange over cidchar entries');
  G('<0045>', Cs2, Many, pro_Passed, pro_Failed, pro_Passed, 'a table: the last cidrange wins');
  G('<0060>', Cs2, Many, pro_Failed, pro_Passed, pro_Failed, 'a table: a cidchar entry');
  G('<0002>', Cs2, Many, pro_Passed, pro_Failed, pro_Passed, 'a table: the first notdefrange');
  G('<0105>', Cs2, Many, pro_Passed, pro_Passed, pro_Passed, 'a table: the second notdefrange');
  G('<FFF5>', Cs2, Many, pro_Failed, pro_Passed, pro_Failed, 'a table: a cidrange beyond 65535');
  { reading the program }
  G('<0005>', Cs2, '1 begincidchar <0005> 1 endcidchar'#10'/X { 1 begincidchar <0005> 5 endcidchar } def'#10,
    pro_Passed, pro_Passed, pro_Passed, 'a block in a procedure does not count');
  G('<0005>', Cs2, '1 begincidchar <0005> 1 endcidchar'#10'/X [ 1 begincidchar <0005> 5 endcidchar ] def'#10,
    pro_Passed, pro_Passed, pro_Passed, 'a block in an array does not count');
  G('<0005>', Cs2, '1 begincidchar <0005> 1 endcidchar'#10'/X << 1 begincidchar <0005> 5 endcidchar >> def'#10,
    pro_Passed, pro_Failed, pro_Passed, 'a block in a dictionary counts');
  G('<0001>', Cs2, '1 begincidchar <0005> 5 <0001> 1 endcidchar'#10, pro_Failed, pro_Passed, pro_Failed,
    'a block has the entries its count gives');
  G('<0005>', Cs2, '0 begincidchar endcidchar'#10'1 begincidchar <0005> 5 endcidchar'#10, pro_Passed, pro_Failed,
    pro_Passed, 'an empty block');
  G('<0005>', Cs2, '1 begincidchar %c'#10'<0005> %x'#10' 5 %y'#10'endcidchar'#10, pro_Passed, pro_Failed, pro_Passed,
    'comments in a block');
  G('<0005>', Cs2, '1 begincidchar <00 05> 5 endcidchar'#10, pro_Passed, pro_Failed, pro_Passed,
    'white space in a source code');
  G('<0005>', Cs2, '1 begincidchar <0005> +5'#10, pro_Passed, pro_Failed, pro_Passed,
    'a plus sign, no end keyword');
  G('<0005>', Cs2, '1 begincidchar <0005> <0005> endcidchar'#10, pro_Incomplete, pro_Incomplete, pro_Incomplete,
    'a hexadecimal string as CID: not decided');
  G('<0005>', Cs2, '1 begincidchar <0005> /five endcidchar'#10, pro_Incomplete, pro_Incomplete, pro_Incomplete,
    'a name as CID: not decided');
  G('<0005>', Cs2, '1 begincidchar <0005> 5.0 endcidchar'#10, pro_Incomplete, pro_Incomplete, pro_Incomplete,
    'a real as CID: not decided');
  G('<0005>', Cs2, '1 begincidchar <005> 5 endcidchar'#10, pro_Incomplete, pro_Incomplete, pro_Incomplete,
    'an odd number of digits: not decided');
  G('<0005>', Cs2, '1 begincidchar <0000000005> 5 endcidchar'#10, pro_Incomplete, pro_Incomplete, pro_Incomplete,
    'a source code of five bytes: not decided');
  G('<0005>', Cs2, '3 begincidchar <0005> 5 endcidchar'#10, pro_Incomplete, pro_Incomplete, pro_Incomplete,
    'a block shorter than its count: not decided');
  G('<0005>', Cs2, '1.0 begincidchar <0005> 5 endcidchar'#10, pro_Incomplete, pro_Incomplete, pro_Incomplete,
    'a real as count: not decided');
  G('<0005>', Cs2, 'begincidchar <0005> 5 endcidchar'#10, pro_Incomplete, pro_Incomplete, pro_Incomplete,
    'a block without count: not decided');
  G('<0005>', Cs2, IdMap + '1 beginbfchar <0005> <0041> endbfchar'#10, pro_Incomplete, pro_Incomplete,
    pro_Incomplete, 'a bfchar block: not decided');
  G('<0005>', '1 begincodespacerange <00> <FFFF> endcodespacerange'#10, '1 begincidchar <0005> 5 endcidchar'#10,
    pro_Incomplete, pro_Incomplete, pro_Incomplete, 'codespace bounds of two lengths: not decided');
  G('<8005>', '2 begincodespacerange <8000> <FFFF> <00> <FF> endcodespacerange'#10,
    '3 begincidchar <80> 1 <05> 5 <8005> 1 endcidchar'#10, pro_Incomplete, pro_Incomplete, pro_Incomplete,
    'a codespace range shorter than one before it: not decided');
  G('<0005>', Cs2, '/Identity-H usecmap'#10'1 begincidchar <0005> 5 endcidchar'#10, pro_Incomplete,
    pro_Incomplete, pro_Incomplete, 'the usecmap operator: not decided');
  CheckOutcome(Doc('<0005> Tj', Prog(Cs2, IdMap), ' /Filter /ASCIIHexDecode', '', ''), par_6_2_11_5_1,
    pro_Incomplete, 'a filter other than FlateDecode: not decided');
  CheckOutcome(Doc('<0005> Tj', Prog(Cs2, IdMap), ' /UseCMap /Identity-H', '', ''), par_6_2_11_5_1,
    pro_Incomplete, '/UseCMap: not decided');
  { the TrueType program: glyphs 0 and 1 of width 500 }
  TT('<0002>', '1 begincidchar <0002> 1 endcidchar'#10, ' /W [1 [700]]', pro_Passed, pro_Failed, pro_Passed,
    'a TrueType program: a code on CID 1');
  TT('<0001>', '1 begincidchar <0001> 2 endcidchar'#10, '', pro_Failed, pro_Passed, pro_Failed,
    'a TrueType program: a code on a CID the program lacks');
  TT('<0001>', '1 begincidchar <0001> 70000 endcidchar'#10, '', pro_Failed, pro_Incomplete, pro_Failed,
    'a TrueType program: CID 70000');
  TT('<0000>', '1 begincidchar <0000> 2 endcidchar'#10, '', pro_Passed, pro_Passed, pro_Failed,
    'a TrueType program: code 0');
  { 6.1.13-10 }
  L('<0001> Tj', '2 begincidchar <0001> 1 <0009> 70000 endcidchar'#10, '', pro_Failed,
    'a CID above 65535 a code does not use');
  L('<0001> Tj', '1 begincidchar <0001> 65535 endcidchar'#10, '', pro_Passed, 'CID 65535');
  L('<0001> Tj', '1 begincidchar <0001> 65536 endcidchar'#10, '', pro_Failed, 'CID 65536');
  L('<0001> Tj', '1 begincidchar <0001> -1 endcidchar'#10, '', pro_Passed, 'a negative CID');
  L('<0001> Tj', '1 begincidrange <0000> <0010> 65530 endcidrange'#10, '', pro_Failed,
    'the last CID of a cidrange above 65535');
  L('<0001> Tj', '1 begincidrange <0000> <0005> 65530 endcidrange'#10, '', pro_Passed,
    'the last CID of a cidrange at 65535');
  L('<0001> Tj', '1 begincidrange <0009> <0001> 65540 endcidrange'#10, '', pro_Passed,
    'a cidrange with the high bound below the low one: its last CID counts');
  L('<0001> Tj', '1 begincidrange <0009> <0001> 70000 endcidrange'#10, '', pro_Failed,
    'a cidrange with the high bound below the low one above 65535');
  L('<0001> Tj', '1 begincidrange <00> <0100> 65400 endcidrange'#10, '', pro_Failed,
    'a cidrange with bounds of two lengths');
  L('<0001> Tj', '2 begincidchar <0009> 70000 <0009> 1 endcidchar'#10, '', pro_Failed,
    'a CID above 65535 replaced by a later entry');
  L('<0001> Tj', '1 beginnotdefrange <0009> <0009> 70000 endnotdefrange'#10, '', pro_Passed,
    'a notdefrange does not count');
  L('<0001> Tj', '1 begincidchar <0009> 70000.0 endcidchar'#10, '', pro_Incomplete, 'a real as CID: not decided');
  L('<0001> Tj', '/X { 1 begincidchar <0009> 70000 endcidchar } def'#10, '', pro_Passed,
    'a block in a procedure does not count');
  L('() Tj', '1 begincidchar <0009> 70000 endcidchar'#10, '', pro_Failed, 'a font shown by an empty string');
  L('', '1 begincidchar <0009> 70000 endcidchar'#10, '', pro_Passed, 'a font that shows no text is not checked');
  L('3 Tr <0001> Tj', '1 begincidchar <0009> 70000 endcidchar'#10, '', pro_Failed, 'text rendering mode 3');
  L('<0001> Tj', '1 begincidchar <0009> 70000 endcidchar'#10, ' /UseCMap /Identity-H', pro_Failed,
    'a CID above 65535 with /UseCMap');
  L('<0001> Tj', '1 begincidchar <0009> 1 endcidchar'#10, ' /UseCMap /Identity-H', pro_Incomplete,
    '/UseCMap below the limit: not decided');
  CheckOutcome(Doc('<0001> Tj', Prog(Cs2, IdMap), '', '', ' /W [70000 [700]]'), par_6_1_13_10, pro_Passed,
    '/W does not count');
end;

{ 6.2.4: colour spaces used in content. }
procedure TestPdfAColour;
const
  NoExtra: array[0..0] of AnsiString = ('');
  Intent = '/OutputIntents [<< /S /GTS_PDFA1 /DestOutputProfile 10 0 R >>]';
  ImageDict = ' /Type /XObject /Subtype /Image /Width 1 /Height 1';
var
  Rgb, Cmyk, Good, Bad, Fn, Stencil, Names: AnsiString;
  I: Integer;
begin
  Rgb := StreamObj(10, IccHead('mntr', 'RGB ', 2), ' /N 3');
  Cmyk := StreamObj(10, IccHead('prtr', 'CMYK', 2), ' /N 4');
  Good := StreamObj(11, IccHead('mntr', 'RGB ', 2), ' /N 3');
  Bad := StreamObj(12, IccHead('abst', 'RGB ', 2), ' /N 3');
  Fn := ObjText(13, '<< /FunctionType 2 /Domain [0 1] /C0 [0 0 0 0] /C1 [1 1 1 1] /N 1 >>');
  Stencil := StreamObj(14, 'a', ImageDict + ' /ImageMask true');

  { the operators }
  CheckOutcome(ContentPdf('0 0 1 rg 0 0 10 10 re f', '', '', '', NoExtra), par_6_2_4_3_2, pro_Failed,
    'rg without an output intent');
  CheckOutcome(CatalogPdf(Intent, '0 0 1 rg 0 0 10 10 re f', '', '', '', [Rgb]), par_6_2_4_3_2, pro_Passed,
    'rg with an RGB output intent');
  CheckOutcome(CatalogPdf(Intent, '0 0 1 rg', '', '', '', [Cmyk]), par_6_2_4_3_2, pro_Failed,
    'rg with a CMYK output intent');
  CheckOutcome(CatalogPdf(Intent, '0 0 0 1 k', '', '', '', [Cmyk]), par_6_2_4_3_3, pro_Passed,
    'k with a CMYK output intent');
  CheckOutcome(ContentPdf('0 0 10 10 re f', '', '', '', NoExtra), par_6_2_4_3_4, pro_Failed,
    'painting in the initial DeviceGray');
  CheckOutcome(CatalogPdf(Intent, '0 0 10 10 re f', '', '', '', [Rgb]), par_6_2_4_3_4, pro_Passed,
    'DeviceGray with any output intent');
  CheckOutcome(ContentPdf('0 0 10 10 re n', '', '', '', NoExtra), par_6_2_4_3_4, pro_Passed, 'n paints nothing');
  CheckOutcome(ContentPdf('0.5 SC', '', '', '', NoExtra), par_6_2_4_3_4, pro_Passed, 'SC links no space');
  CheckOutcome(ContentPdf('0.5 SCN', '', '', '', NoExtra), par_6_2_4_3_4, pro_Failed, 'SCN links the stroke space');
  CheckOutcome(ContentPdf('/Bad cs', '', '', '', NoExtra), par_6_2_4_3_4, pro_Failed,
    'cs with an unknown name links the empty space');
  CheckOutcome(ContentPdf('0 0 0 0 0 0 d1 1 0 0 rg', '', '', '', NoExtra), par_6_2_4_3_2, pro_Passed,
    'no colour after d1');
  CheckOutcome(ContentPdf('BT /F0 1 Tf 3 Tr (a) Tj ET', '', '', F0Res, NoExtra),
    par_6_2_4_3_4, pro_Passed, 'invisible text');
  CheckOutcome(ContentPdf('BT /F0 1 Tf (a) Tj ET', '', '', F0Res, NoExtra), par_6_2_4_3_4, pro_Failed, 'filled text');
  CheckOutcome(ContentPdf('/Pattern cs /P0 scn', '', '', '', NoExtra), par_6_2_4_3_4, pro_Failed,
    'a pattern name that selects nothing');

  { defaults and ICC profiles }
  CheckOutcome(ContentPdf('1 0 0 rg 0 0 10 10 re f', '', '', '/ColorSpace << /DefaultRGB [/ICCBased 11 0 R] >>',
    [Good]), par_6_2_4_3_2, pro_Passed, '/DefaultRGB replaces DeviceRGB');
  CheckOutcome(ContentPdf('1 0 0 rg', '', '', '/ColorSpace << /DefaultRGB [/ICCBased 11 0 R] >>', [Good]),
    par_6_2_4_2_1, pro_Passed, 'a monitor input profile');
  CheckOutcome(ContentPdf('1 0 0 rg', '', '', '/ColorSpace << /DefaultRGB [/ICCBased 12 0 R] >>', [Bad]),
    par_6_2_4_2_1, pro_Failed, 'an abstract profile');
  CheckOutcome(ContentPdf('1 0 0 rg', '', '', '/ColorSpace << /DefaultRGB /DeviceCMYK /DefaultCMYK /DeviceGray >>',
    NoExtra), par_6_2_4_3_3, pro_Incomplete, 'a default reached from a default');
  CheckOutcome(ContentPdf('/A cs /B cs', '', '', '/ColorSpace << /A [/ICCBased 11 0 R] /B [/ICCBased 12 0 R] >>',
    [Good, Bad]), par_6_2_4_2_1, pro_Failed, 'two direct RGB profiles');
  CheckOutcome(ContentPdf('/A cs /B cs', '', '', '/ColorSpace << /A [/ICCBased 11 0 R] /B [/ICCBased 12 0 R] >>',
    [StreamObj(11, IccHead('prtr', 'CMYK', 2), ' /N 4'), StreamObj(12, IccHead('abst', 'CMYK', 2), ' /N 4')]),
    par_6_2_4_2_1, pro_Incomplete, 'direct CMYK profiles share one identity');

  { nested spaces }
  CheckOutcome(ContentPdf('/CS0 cs 1 scn 0 0 10 10 re f', '', '',
    '/ColorSpace << /CS0 [/Separation /Spot /DeviceCMYK 13 0 R] >>', [Fn]), par_6_2_4_3_3, pro_Failed,
    'the alternate of a Separation space');
  CheckOutcome(CatalogPdf(Intent, '/CS0 cs 1 scn 0 0 10 10 re f', '', '',
    '/ColorSpace << /CS0 [/Separation /Spot /DeviceCMYK 13 0 R] >>', [Cmyk, Fn]), par_6_2_4_3_3, pro_Passed,
    'a CMYK alternate with a CMYK output intent');
  CheckOutcome(ContentPdf('/CS0 cs', '', '', '/ColorSpace << /CS0 [/Indexed /DeviceRGB 1 <000000FFFFFF>] >>',
    NoExtra), par_6_2_4_3_2, pro_Failed, 'the base of an Indexed space');
  CheckOutcome(ContentPdf('/CS0 cs', '', '', '/ColorSpace << /CS0 [/Indexed /Missing 1 <0000>] >>', NoExtra),
    par_6_2_4_3_4, pro_Failed, 'an Indexed base that is not built');

  { DeviceN }
  Names := '';
  for I := 1 to 33 do
    Names := Names + ' /None';
  CheckOutcome(ContentPdf('/CS0 cs', '', '', '/ColorSpace << /CS0 [/DeviceN [' + Names + '] /DeviceCMYK 13 0 R] >>',
    [Fn]), par_6_1_13_9, pro_Failed, '33 colourants');
  CheckOutcome(ContentPdf('/CS0 cs', '', '', '/ColorSpace << /CS0 [/DeviceN [' + Copy(Names, 7, MaxInt) +
    '] /DeviceCMYK 13 0 R] >>', [Fn]), par_6_1_13_9, pro_Passed, '32 colourants');
  CheckOutcome(ContentPdf('/CS0 cs', '', '', '/ColorSpace << /CS0 [/DeviceN [/Spot] /DeviceCMYK 13 0 R] >>', [Fn]),
    par_6_2_4_4_1, pro_Failed, 'a spot colourant without /Colorants');
  CheckOutcome(ContentPdf('/CS0 cs', '', '', '/ColorSpace << /CS0 [/DeviceN [/Spot] /DeviceCMYK 13 0 R ' +
    '<< /Colorants << /Spot [/Separation /Spot /DeviceCMYK 13 0 R] >> >>] >>', [Fn]), par_6_2_4_4_1, pro_Passed,
    'a spot colourant in /Colorants');
  CheckOutcome(ContentPdf('/CS0 cs', '', '', '/ColorSpace << /CS0 [/DeviceN [/Spot] /DeviceCMYK 13 0 R ' +
    '<< /Process << /ColorSpace /DeviceCMYK /Components [/Spot] >> >>] >>', [Fn]), par_6_2_4_4_1, pro_Passed,
    'a process component');
  CheckOutcome(ContentPdf('/CS0 cs', '', '', '/ColorSpace << /CS0 [/DeviceN [/Cyan /None] /DeviceCMYK 13 0 R] >>',
    [Fn]), par_6_2_4_4_1, pro_Passed, 'process and None colourants');

  { images, shadings, groups }
  CheckOutcome(ContentPdf('/Im1 Do', '', '', '/XObject << /Im1 14 0 R >>',
    [StreamObj(14, 'abc', ImageDict + ' /ColorSpace /DeviceRGB /BitsPerComponent 8')]), par_6_2_4_3_2, pro_Failed,
    'an RGB image');
  CheckOutcome(ContentPdf('/Im1 Do', '', '', '/XObject << /Im1 14 0 R >>',
    [StreamObj(14, 'abc', ImageDict + ' /BitsPerComponent 8')]), par_6_2_4_3_4, pro_Passed,
    'an image without a colour space links none');
  CheckOutcome(ContentPdf('/Im1 Do', '', '', '/XObject << /Im1 14 0 R >>',
    [StreamObj(14, 'abc', ImageDict + ' /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /JPXDecode')]),
    par_6_2_4_3_2, pro_Incomplete, 'a JPEG 2000 image');
  CheckOutcome(ContentPdf('0 0 0 0 0 0 d1 /Im1 Do', '', '', '/XObject << /Im1 14 0 R >>', [Stencil]),
    par_6_2_4_3_4, pro_Failed, 'a stencil mask takes the fill space, also after d1');
  CheckOutcome(ContentPdf('/Im1 Do /CS0 cs /Im1 Do', '', '',
    '/XObject << /Im1 14 0 R >> /ColorSpace << /CS0 [/ICCBased 11 0 R] >>', [Stencil, Good]), par_6_2_4_3_4,
    pro_Incomplete, 'a shared stencil mask is validated in its first context');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS /RGB /BPC 8 ID abc EI', '', '', '', NoExtra), par_6_2_4_3_2, pro_Failed,
    'an RGB inline image');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /BPC 8 ID a EI', '', '', '', NoExtra), par_6_2_4_3_4, pro_Failed,
    'an inline image without a colour space');
  CheckOutcome(ContentPdf('/Sh1 sh', '', '',
    '/Shading << /Sh1 << /ShadingType 2 /ColorSpace /DeviceCMYK /Coords [0 0 1 0] /Function 13 0 R >> >>', [Fn]),
    par_6_2_4_3_3, pro_Failed, 'a CMYK shading');
  CheckOutcome(ContentPdf('', '', '/Group << /S /Transparency /CS /DeviceRGB >>', '', NoExtra), par_6_2_4_3_2,
    pro_Failed, 'a page group');
  CheckOutcome(ContentPdf('', '', '/Group << /CS /DeviceRGB >>', '', NoExtra), par_6_2_4_3_2, pro_Failed,
    'a page group without /S');
  CheckOutcome(ContentPdf('/Fm1 Do', '', '', '/XObject << /Fm1 14 0 R >>',
    [StreamObj(14, '', ' /Type /XObject /Subtype /Form /BBox [0 0 1 1] /Group << /S /Transparency /CS /DeviceCMYK >>')]),
    par_6_2_4_3_3, pro_Failed, 'a form group');
  CheckOutcome(ContentPdf('/CS0 cs /Fm1 Do', '', '', '/XObject << /Fm1 14 0 R >> /ColorSpace << /CS0 [/ICCBased 11 0 R] >>',
    [Good, StreamObj(14, '0 0 1 1 re f', ' /Type /XObject /Subtype /Form /BBox [0 0 1 1]')]), par_6_2_4_3_4, pro_Passed,
    'a form keeps the caller''s fill space');
  CheckOutcome(ContentPdf('/Fm1 Do', '', '', '/XObject << /Fm1 14 0 R >> /ColorSpace << /DefaultGray /DeviceRGB >>',
    [StreamObj(14, '0 0 1 1 re f', ' /Type /XObject /Subtype /Form /BBox [0 0 1 1]')]), par_6_2_4_3_2, pro_Failed,
    'a form paints in the page''s initial space');
  CheckOutcome(ContentPdf('BT /F0 1 Tf 3 0 Tr (a) Tj ET', '', '', F0Res, NoExtra), par_6_2_4_3_4, pro_Passed,
    'Tr takes its first operand');
  CheckOutcome(ContentPdf('BT /F0 1 Tf 9 Tr (a) Tj ET', '', '', F0Res, NoExtra), par_6_2_4_3_4, pro_Failed,
    'an invalid rendering mode fills');
  CheckOutcome(ContentPdf('/DeviceRGB cs', '', '', '/ColorSpace << /DefaultRGB 20 0 R >>', NoExtra), par_6_2_4_3_4,
    pro_Failed, 'a default that leads to no object gives the empty space');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS [/Indexed /RGB 0 <000000>] /BPC 8 ID a EI', '', '', '', NoExtra),
    par_6_2_4_3_4, pro_Failed, 'an abbreviation inside an inline array is no device space');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS [/Indexed /RGB 0 <000000>] /BPC 8 ID a EI', '', '', '', NoExtra),
    par_6_2_4_3_2, pro_Passed, 'an abbreviation inside an inline array is not DeviceRGB');
  CheckOutcome(ContentPdf('/Fm1 Do /Fm2 Do', '', '', '/XObject << /Fm1 14 0 R /Fm2 15 0 R >>',
    [StreamObj(14, '', ' /Type /XObject /Subtype /Form /BBox [0 0 1 1] /Group 16 0 R ' +
    '/Resources << /ColorSpace << /C [/CalRGB << /WhitePoint [1 1 1] >>] >> >>'),
    StreamObj(15, '', ' /Type /XObject /Subtype /Form /BBox [0 0 1 1] /Group 16 0 R ' +
    '/Resources << /ColorSpace << /C /DeviceRGB >> >>'), ObjText(16, '<< /S /Transparency /CS /C >>')]),
    par_6_2_4_3_2, pro_Incomplete, 'a shared group is validated in its first context');
  CheckOutcome(ContentPdf('/A Do', '', '', '/XObject << /A << /Subtype /Form /Group << /CS /DeviceRGB >> >> >>',
    NoExtra), par_6_2_4_3_2, pro_Failed, 'the group of a form that is no stream');
  CheckOutcome(ContentPdf('/CS0 cs', '', '', '/ColorSpace << /CS0 [/DeviceN [/Spot] /DeviceCMYK 13 0 R ' +
    '<< /Process 17 0 R >>] >>', [Fn, StreamObj(17, '', ' /Components [/Spot]')]), par_6_2_4_4_1, pro_Passed,
    'process components of a /Process stream');
  CheckOutcome(ContentPdf('/Im1 Do', '', '', '/XObject << /Im1 14 0 R >> /ColorSpace << /DeviceRGB /DeviceCMYK >>',
    [StreamObj(14, 'abc', ImageDict + ' /ColorSpace [/DeviceRGB] /BitsPerComponent 8')]), par_6_2_4_3_2,
    pro_Incomplete, 'a one-name image array the resources may change');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS /RGB /BPC 8 ID abc EI', '', '', '/ColorSpace << /DeviceRGB /DeviceCMYK >>',
    NoExtra), par_6_2_4_3_3, pro_Passed, 'an inline device name does not look at an entry named like the device');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS /DeviceRGB /BPC 8 ID abc EI', '', '',
    '/ColorSpace << /DeviceRGB [/ICCBased 11 0 R] >>', [Good]), par_6_2_4_3_2, pro_Failed,
    'an inline device name stays the device space whatever the entry of its name');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS /RGB /BPC 8 ID abc EI', '', '',
    '/ColorSpace << /DefaultRGB [/ICCBased 11 0 R] >>', [Good]), par_6_2_4_3_2, pro_Passed,
    'an inline device name takes /DefaultRGB');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS /CS0 /BPC 8 ID a EI', '', '',
    '/ColorSpace << /CS0 15 0 R >>', [ObjText(15, '[/Indexed /DeviceRGB 0 <000000>]')]), par_6_2_4_3_2, pro_Failed,
    'an inline image takes a named space from the resources');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS /CS0 /BPC 8 ID abc EI', '', '',
    '/ColorSpace << /CS0 [/ICCBased 11 0 R] >>', [Good]), par_6_2_4_3_2, pro_Passed,
    'an inline image with an ICC space from the resources');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS /CS0 /BPC 8 ID abc EI', '', '',
    '/ColorSpace << /CS0 /DeviceRGB /DefaultRGB [/ICCBased 11 0 R] >>', [Good]), par_6_2_4_3_2, pro_Passed,
    'an inline name that selects a device name takes its default');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS /CS0 /BPC 8 ID a EI', '', '',
    '/ColorSpace << /CS1 [/ICCBased 11 0 R] >>', [Good]), par_6_2_4_3_4, pro_Failed,
    'an inline name the resources do not hold is the empty space');
  CheckOutcome(ContentPdf('/Fm1 Do', '', '', '/XObject << /Fm1 14 0 R >> /ColorSpace << /CS0 [/Indexed /DeviceRGB 0 ' +
    '<000000>] >>', [StreamObj(14, 'BI /W 1 /H 1 /CS /CS0 /BPC 8 ID a EI', ' /Type /XObject /Subtype /Form /BBox ' +
    '[0 0 1 1] /Resources << >>')]), par_6_2_4_3_2, pro_Incomplete,
    'an inline name in a form with its own resources: not decided');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS [/X] /BPC 8 ID a EI /X cs', '', '',
    '/ColorSpace << /X [/Indexed /DeviceRGB 0 <000000>] >>', NoExtra), par_6_2_4_3_2, pro_Incomplete,
    'an inline array not modelled leaves the colour rules open');
  CheckOutcome(ContentPdf('/CS0 cs', '', '', '/ColorSpace << /CS0 [/Separation /Spot] >>', NoExtra), par_6_2_4_3_4,
    pro_Incomplete, 'a Separation space without an alternate');
  CheckOutcome(ContentPdf('BT /F0 1 Tf 3.0 Tr (a) Tj ET', '', '', F0Res, NoExtra), par_6_2_4_3_4, pro_Incomplete,
    'a real rendering mode');
  CheckOutcome(ContentPdf('BT /F0 1 Tf 1 0 0 rg 1 Tr (a) Tj ET', '', '', F0Res, NoExtra), par_6_2_4_3_4, pro_Failed,
    'stroked text uses the stroke space');
  CheckOutcome(ContentPdf('BT /F0 1 Tf 1 0 0 RG 1 Tr (a) Tj ET', '', '', F0Res, NoExtra), par_6_2_4_3_4, pro_Passed,
    'stroked text does not use the fill space');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS /Fl /BPC 8 ID a EI', '', '',
    '/ColorSpace << /Fl /DeviceCMYK /FlateDecode /DeviceRGB >>', NoExtra), par_6_2_4_3_3, pro_Passed,
    'inline names are expanded like filter names');
  CheckOutcome(ContentPdf('BT /F0 1 Tf 7 Tr (a) Tj ET', '', '', F0Res, NoExtra),
    par_6_2_4_3_4, pro_Passed, 'clipping text');
  CheckOutcome(CatalogPdf(Intent, '1 0 0 rg 0 0 0 1 k 0 g', '', '', '', [Cmyk]), par_6_2_4_3_4, pro_Passed,
    'DeviceGray with a CMYK output intent');
end;

{ Round 64 of the reviews: a tiling pattern starts with the state its
  calling stream started with, a Type 3 glyph with the current state, an
  underlying pattern space is not followed, exponents are no numbers. }
procedure TestPdfAContent8;
var
  Pat, P1, Font: AnsiString;
begin
  Pat := StreamObj(11, Saves(29), ' /PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 1 1] /XStep 1 /YStep 1 ' +
    '/Resources << >>');
  P1 := StreamObj(12, '/P2 scn', ' /PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 1 1] /XStep 1 /YStep 1 ' +
    '/Resources << >>');
  CheckOutcome(ContentPdf('/Pattern cs /X Do', '', '', '/Pattern << /P1 12 0 R /P2 11 0 R >> /XObject << /X 13 0 R >>',
    [Pat, P1, StreamObj(13, '/P1 scn', ' /Type /XObject /Subtype /Form /BBox [0 0 1 1]')]), par_6_1_13_8, pro_Failed,
    'a pattern starts with the state its form started with');
  Font := ObjText(14, '<< /Type /Font /Subtype /Type3 /FontBBox [0 0 1 1] /FontMatrix [1 0 0 1 0 0] ' +
    '/CharProcs << /a 15 0 R >> /Encoding << /Type /Encoding /Differences [97 /a] >> /FirstChar 97 /LastChar 97 ' +
    '/Widths [1] >>');
  CheckOutcome(ContentPdf('/Pattern cs BT /F1 1 Tf (a) Tj ET', '', '', '/Font << /F1 14 0 R >> ' +
    '/Pattern << /P2 11 0 R >>', [Pat, Font, StreamObj(15, '/P2 scn', '')]), par_6_1_13_8, pro_Failed,
    'a glyph starts with the current state');
  CheckOutcome(ContentPdf('/PCS cs /P1 scn', '', '', '/ColorSpace << /PCS [/Pattern /DeviceRGB] >> ' +
    '/Pattern << /P1 12 0 R /P2 11 0 R >>', [Pat, P1]), par_6_1_13_8, pro_Incomplete,
    'an underlying pattern space');
  CheckOutcome(ContentPdf('/Pattern cs /P1 scn', '', '', '/Pattern << /P1 11 0 R >>',
    [StreamObj(11, Saves(29), ' /PatternType 1e0 /PaintType 1 /TilingType 1 /BBox [0 0 1 1] ' +
    '/XStep 1 /YStep 1 /Resources << >>')]), par_6_1_13_8, pro_Incomplete, 'an exponent makes veraPDF stop');
end;

{ Round 63 of the reviews: exact large integers, the initial colour space of
  patterns and Type 3 glyphs, aliases only where they were found, deep
  pattern arrays, name tree values through a chain, header generations. }
procedure TestPdfAContent7;
var
  Pat, P1, Pdf, Deep: AnsiString;
  I: Integer;
begin
  Pat := StreamObj(11, Saves(29), ' /PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 1 1] /XStep 1 /YStep 1 ' +
    '/Resources << >>');
  CheckOutcome(ContentPdf('/Pattern cs /P1 scn', '', '', '/Pattern << /P1 11 0 R >>',
    [StreamObj(11, Saves(29), ' /PatternType 9007199254740993 /PaintType 1 /TilingType 1 /BBox [0 0 1 1] ' +
    '/XStep 1 /YStep 1 /Resources << >>')]), par_6_1_13_8, pro_Failed, 'a pattern type above 2^53');
  { the pattern's own default does not set its initial space }
  P1 := StreamObj(12, '/P scn', ' /PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 1 1] /XStep 1 /YStep 1 ' +
    '/Resources << /ColorSpace << /DefaultGray /Pattern >> /Pattern << /P 11 0 R >> >>');
  CheckOutcome(ContentPdf('/Pattern cs /P1 scn', '', '', '/Pattern << /P1 12 0 R >>', [Pat, P1]), par_6_1_13_8,
    pro_Passed, 'a pattern starts with the top-level space');
  { the page's default does }
  P1 := StreamObj(12, '/P scn', ' /PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 1 1] /XStep 1 /YStep 1 ' +
    '/Resources << >>');
  CheckOutcome(ContentPdf('/Pattern cs /P1 scn', '', '', '/ColorSpace << /DefaultGray /Pattern >> ' +
    '/Pattern << /P1 12 0 R /P 11 0 R >>', [Pat, P1]), par_6_1_13_8, pro_Failed,
    'a pattern starts with the page''s default');
  { an alias of a form is not looked up in the page's resources }
  CheckOutcome(ContentPdf('/F Do', '', '', '/ColorSpace << /Alias /Pattern >> /Pattern << /P 11 0 R >> ' +
    '/XObject << /F 12 0 R >>', [Pat, StreamObj(12, '/CS1 cs /P scn', ' /Type /XObject /Subtype /Form ' +
    '/BBox [0 0 1 1] /Resources << /ColorSpace << /CS1 /Alias >> >>')]), par_6_1_13_8, pro_Passed,
    'an alias only where it was found');
  Deep := '11 0 R';
  for I := 1 to 33 do
    Deep := '[' + Deep + ']';
  CheckOutcome(ContentPdf('/Pattern cs /P1 scn', '', '', '/Pattern << /P1 ' + Deep + ' >>', [Pat]), par_6_1_13_8,
    pro_Incomplete, 'thirty-three one-element arrays');
  { a name tree value through an object holding a reference }
  Pdf := BuildPdf(GoodHeader, [
    ObjText(1, '<< /Type /Catalog /Pages 2 0 R /AF [5 0 R] /Names << /EmbeddedFiles << /Names [(a) 7 0 R] >> >> >>'),
    ObjText(2, '<< /Type /Pages /Kids [3 0 R] /Count 1 >>'),
    ObjText(3, '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] >>'),
    ObjText(5, '<< /F (m) /UF (m) /AFRelationship /Data >>'),
    ObjText(7, '5 0 R')], LF, FileId, LF);
  CheckOutcome(Pdf, par_6_8_4, pro_Passed, 'a name tree value through a chain');
  { a real number as the generation of an object header: not the object }
  CheckOutcome(ContentPdf('/F Do', '', '', '/XObject << /F 13 0 R >>',
    ['13 0.0 obj' + LF + '<< /Length ' + IntToAnsi(Length(Saves(29))) + ' /Type /XObject /Subtype /Form ' +
    '/BBox [0 0 1 1] >>' + LF + 'stream' + LF + Saves(29) + LF + 'endstream' + LF + 'endobj' + LF]), par_6_1_13_8,
    pro_Incomplete, 'a real number as a header generation');
end;

{ Round 62 of the reviews: many tombstones, aliases resolved where they
  were found, defaults before entries, built-in spaces before the page's,
  unusable defaults, deep pattern arrays, /AF through an object holding a
  reference, object headers, large integers, the root in the page check. }
procedure TestPdfAContent6;
const
  NoExtra: array[0..0] of AnsiString = ('');
var
  Pat, Spec, Pdf, Pairs: AnsiString;
  I: Integer;
begin
  Spec := ObjText(10, '<< /Type /Filespec /F (m) /UF (m) /AFRelationship /Data >>');
  Pairs := '';
  for I := 1 to 20000 do
    Pairs := Pairs + '/K 1 /K null ';
  CheckOutcome(ContentPdf('', '', '/X << ' + Pairs + '/K 2147483648 >>', '', NoExtra), par_6_1_13_1, pro_Failed,
    'many tombstones of one key');
  Pat := StreamObj(11, Saves(29), ' /PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 1 1] /XStep 1 /YStep 1 ' +
    '/Resources << >>');
  CheckOutcome(ContentPdf('/F Do', '', '', '/ColorSpace << /C /Alias /Alias /Pattern >> /Pattern << /P1 11 0 R >> ' +
    '/XObject << /F 12 0 R >>', [Pat, StreamObj(12, '/C cs /P1 scn', ' /Type /XObject /Subtype /Form ' +
    '/BBox [0 0 1 1] /Resources << /ColorSpace << /Alias /DeviceRGB >> >>')]), par_6_1_13_8, pro_Failed,
    'an alias is resolved where it was found');
  CheckOutcome(ContentPdf('/F Do', '', '', '/ColorSpace << /DeviceRGB /Pattern >> /Pattern << /P1 11 0 R >> ' +
    '/XObject << /F 12 0 R >>', [Pat, StreamObj(12, '0 0 0 rg /P1 scn', ' /Type /XObject /Subtype /Form ' +
    '/BBox [0 0 1 1] /Resources << /ColorSpace << >> >>')]), par_6_1_13_8, pro_Passed,
    'the built-in space before the page''s entry');
  CheckOutcome(ContentPdf('0 g /P1 scn', '', '', '/ColorSpace << /DeviceGray /Pattern /DefaultGray /DeviceRGB >> ' +
    '/Pattern << /P1 11 0 R >>', [Pat]), par_6_1_13_8, pro_Passed, 'the default before the entry');
  CheckOutcome(ContentPdf('/Pattern cs /P1 scn', '', '', '/ColorSpace << /Pattern 7 >> /Pattern << /P1 11 0 R >>',
    [Pat]), par_6_1_13_8, pro_Passed, 'an unusable /Pattern entry');
  CheckOutcome(ContentPdf(Saves(29), '', '', '/ColorSpace << /DefaultGray 9 >>', NoExtra), par_6_1_13_8, pro_Failed,
    'an unusable default leaves the device space');
  CheckOutcome(ContentPdf('/Pattern cs /P1 scn', '', '', '/Pattern << /P1 [[[[[[[[[11 0 R]]]]]]]]] >>', [Pat]),
    par_6_1_13_8, pro_Failed, 'nine one-element arrays');
  CheckOutcome(ContentPdf('', '', '/AF [14 0 R]', '', [Spec, ObjText(14, '10 0 R')]), par_6_8_4, pro_Passed,
    '/AF through an object holding a reference');
  CheckOutcome(ContentPdf('/F Do', '', '', '/XObject << /F 13 0 R >>',
    ['13 1 obj' + LF + '<< /Length 1 /Type /XObject /Subtype /Form /BBox [0 0 1 1] >>' + LF + 'stream' + LF + 'q' + LF +
    'endstream' + LF + 'endobj' + LF]), par_6_1_13_8, pro_Passed, 'an object header of another generation');
  CheckOutcome(ContentPdf('/F Do', '', '', '/XObject << /F 13 0 R >>',
    ['13 x obj' + LF + '<< /Length ' + IntToAnsi(Length(Saves(29))) + ' /Type /XObject /Subtype /Form ' +
    '/BBox [0 0 1 1] >>' + LF + 'stream' + LF + Saves(29) + LF + 'endstream' + LF + 'endobj' + LF]), par_6_1_13_8,
    pro_Incomplete, 'an object header without a generation');
  CheckOutcome(ContentPdf('/F Do', '', '', '/XObject << /F 13 0 R >>',
    ['13 4294967296 obj' + LF + '<< /Length ' + IntToAnsi(Length(Saves(29))) + ' /Type /XObject /Subtype /Form ' +
    '/BBox [0 0 1 1] >>' + LF + 'stream' + LF + Saves(29) + LF + 'endstream' + LF + 'endobj' + LF]), par_6_1_13_8,
    pro_Failed, 'a header generation keeps its low 32 bits');
  CheckOutcome(ContentPdf('/F Do', '', '', '/XObject << /F 13 0 R >>',
    ['13 4294967297 obj' + LF + '<< /Length ' + IntToAnsi(Length(Saves(29))) + ' /Type /XObject /Subtype /Form ' +
    '/BBox [0 0 1 1] >>' + LF + 'stream' + LF + Saves(29) + LF + 'endstream' + LF + 'endobj' + LF]), par_6_1_13_8,
    pro_Passed, 'a header generation of another low 32 bits');
  CheckOutcome(ContentPdf('/Pattern cs /P1 scn', '', '', '/Pattern << /P1 11 0 R >>',
    [StreamObj(11, Saves(29), ' /PatternType 1125899906842625 /PaintType 1 /TilingType 1 /BBox [0 0 1 1] ' +
    '/XStep 1 /YStep 1 /Resources << >>')]), par_6_1_13_8, pro_Failed, 'a large pattern type as an int');
  { the page check: the root is a node }
  Pdf := BuildPdf(GoodHeader, [
    ObjText(1, '<< /Type /Catalog /Pages 2 0 R >>'),
    ObjText(2, '<< /Type /Page /Kids [3 0 R] /Count 1 >>'),
    ObjText(3, '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /PresSteps << >> >>')], LF, FileId, LF);
  CheckOutcome(Pdf, par_6_10_2, pro_Failed, 'the page check walks below a root with /Type /Page');
end;

{ Round 59 of the reviews: f/t/n tokens and d0/d1, fonts of Tf and gs, the
  initial pattern space, resource fallback per category, generations on the
  way, /AF owners, intermediate /Count, array identity, null keys, the last
  of repeated keys, BI after EI, unread callers, the live token limit. }
procedure TestPdfAContent3;
const
  NoExtra: array[0..0] of AnsiString = ('');
var
  Pat, Glyph, Font, Spec, Form29, Pdf, K: AnsiString;
begin
  Spec := '10 0 obj' + LF + '<< /Type /Filespec /F (m) /UF (m) /AFRelationship /Data >>' + LF + 'endobj' + LF;
  Form29 := StreamObj(13, Saves(29), ' /Type /XObject /Subtype /Form /BBox [0 0 1 1]');
  CheckOutcome(ContentPdf('f2147483648 w', '', '', '', NoExtra), par_6_1_13_1, pro_Passed,
    'a token starting with f is one operator');
  CheckOutcome(ContentPdf('d1q 2147483648 g', '', '', '', NoExtra), par_6_1_13_1, pro_Failed,
    'd1q is one undefined operator');
  Glyph := StreamObj(11, '0 0 d0 ' + Saves(29), '');
  Font := '10 0 obj' + LF + '<< /Type /Font /Subtype /Type3 /CharProcs << /a 11 0 R >> /FontBBox [0 0 1 1] ' +
    '/FontMatrix [1 0 0 1 0 0] /FirstChar 0 /LastChar 0 /Widths [1] >>' + LF + 'endobj' + LF;
  CheckOutcome(ContentPdf('BT /F1 1 Tf /GS gs () Tj ET', '', '',
    '/Font << /F1 10 0 R >> /ExtGState << /GS << /Font [<< >> 1] >> >>', [Font, Glyph]), par_6_1_13_8, pro_Failed,
    'gs keeps the font where it has none to build');
  CheckOutcome(ContentPdf('BT /F1 1 Tf /F2 1 Tf () Tj ET', '', '', '/Font << /F1 10 0 R >>', [Font, Glyph]),
    par_6_1_13_8, pro_Passed, 'Tf without a font clears it: the text shows no glyph');
  Pat := StreamObj(10, Saves(29), ' /PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 1 1] /XStep 1 /YStep 1 ' +
    '/Resources << >>');
  CheckOutcome(ContentPdf('/P1 scn', '', '', '/ColorSpace << /DefaultGray /Pattern >> /Pattern << /P1 10 0 R >>',
    [Pat]), par_6_1_13_8, pro_Failed, 'the initial space is DefaultGray');
  CheckOutcome(ContentPdf('/Pattern cs 0 scn /P1 scn', '', '', '/Pattern << /P1 10 0 R >>', [Pat]), par_6_1_13_8,
    pro_Passed, 'scn without a name leaves the pattern space');
  { a local XObject veraPDF does not build falls back to the page's }
  CheckOutcome(ContentPdf('/F Do', '', '', '/XObject << /F 11 0 R /G 13 0 R >>',
    [StreamObj(11, '/G Do', ' /Type /XObject /Subtype /Form /BBox [0 0 1 1] /Resources << /XObject << /G 12 0 R >> >>'),
    StreamObj(12, 'x', ' /Type /XObject /Subtype /Foo'), Form29]), par_6_1_13_8, pro_Failed,
    'an XObject of unknown subtype falls back');
  { any local /Properties entry hides the page's }
  CheckOutcome(ContentPdf('/F Do', '', '', '/XObject << /F 11 0 R >> /Properties << /MC0 [10 0 R] >>',
    [Spec, StreamObj(11, '/AF /MC0 BDC EMC', ' /Type /XObject /Subtype /Form /BBox [0 0 1 1] ' +
    '/Resources << /Properties << /MC0 7 >> >>')]), par_6_8_4, pro_Failed, 'a local property hides the page''s');
  { generations on the way to an object }
  CheckOutcome(ContentPdf('/F Do', '', '', '/XObject 12 1 R',
    ['12 0 obj' + LF + '<< /F 13 0 R >>' + LF + 'endobj' + LF, Form29]), par_6_1_13_8, pro_Passed,
    'a category dictionary of another generation');
  CheckOutcome(ContentPdf('', '', '/Annots [12 1 R]', '',
    [Spec, '12 0 obj' + LF + '<< /Type /Annot /Subtype /Square /Rect [0 0 1 1] /AF [10 0 R] >>' + LF + 'endobj' + LF]),
    par_6_8_4, pro_Failed, 'an annotation of another generation');
  { /AF owners }
  CheckOutcome(ContentPdf('', '', '/Annots [12 0 R]', '',
    [Spec, StreamObj(12, 'x', ' /Type /Annot /Subtype /Square /Rect [0 0 1 1] /AF [10 0 R]')]), par_6_8_4, pro_Failed,
    'an annotation stream is no annotation');
  CheckOutcome(ContentPdf('', '', '', '/XObject << /I 12 0 R >>',
    [Spec, '12 0 obj' + LF + '<< /Type /XObject /Subtype /Image /AF [10 0 R] >>' + LF + 'endobj' + LF]), par_6_8_4,
    pro_Passed, 'an image XObject dictionary associates');
  { an intermediate /Count hides a page from veraPDF }
  Pdf := BuildPdf(GoodHeader, [
    '1 0 obj' + LF + '<< /Type /Catalog /Pages 2 0 R >>' + LF + 'endobj' + LF,
    '2 0 obj' + LF + '<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 3 >>' + LF + 'endobj' + LF,
    '3 0 obj' + LF + '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] >>' + LF + 'endobj' + LF,
    '4 0 obj' + LF + '<< /Type /Pages /Parent 2 0 R /Kids [5 0 R 6 0 R] /Count 1 >>' + LF + 'endobj' + LF,
    '5 0 obj' + LF + '<< /Type /Page /Parent 4 0 R /MediaBox [0 0 612 792] >>' + LF + 'endobj' + LF,
    '6 0 obj' + LF + '<< /Type /Page /Parent 4 0 R /MediaBox [0 0 612 792] /Contents 7 0 R >>' + LF + 'endobj' + LF,
    StreamObj(7, '2147483648 w', '')], LF, FileId, LF);
  CheckOutcome(Pdf, par_6_1_13_1, pro_Incomplete, 'an intermediate /Count does not match');
  { two array objects with the same member are two identities }
  Pdf := BuildPdf(GoodHeader, [
    '1 0 obj' + LF + '<< /Type /Catalog /Pages 2 0 R >>' + LF + 'endobj' + LF,
    '2 0 obj' + LF + '<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>' + LF + 'endobj' + LF,
    '3 0 obj' + LF + '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 20 0 R ' +
    '/Resources << /XObject << /F 13 0 R >> >> >>' + LF + 'endobj' + LF,
    '4 0 obj' + LF + '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 21 0 R >>' + LF + 'endobj' + LF,
    StreamObj(5, '/F Do', ''), Form29,
    '20 0 obj' + LF + '[5 0 R]' + LF + 'endobj' + LF,
    '21 0 obj' + LF + '[5 0 R]' + LF + 'endobj' + LF], LF, FileId, LF);
  CheckOutcome(Pdf, par_6_1_13_8, pro_Failed, 'two arrays with the same member');
  { null removes a key; the last of repeated keys counts }
  K := '/' + Repeated('k', 128);
  CheckOutcome(ContentPdf('', '', '/K << ' + K + ' null >>', '', NoExtra), par_6_1_13_4, pro_Passed,
    'a key with null is removed');
  CheckOutcome(ContentPdf('', '', '/K << ' + K + ' 1 ' + K + ' null >>', '', NoExtra), par_6_1_13_4, pro_Passed,
    'a key replaced by null is removed');
  CheckOutcome(ContentPdf('', '', '/K << ' + K + ' null ' + K + ' 2 >>', '', NoExtra), par_6_1_13_4, pro_Failed,
    'a key set again after null');
  CheckOutcome(ContentPdf('2147483648 w', '', '/Contents 12 0 R', '', [StreamObj(12, '1 w', '')]), par_6_1_13_1,
    pro_Passed, 'the last /Contents counts');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS /G /BPC 8 ID x EI BI /W 1 /H 1 /CS /G /BPC 8 ID y EI 2147483648 w', '', '',
    '', NoExtra), par_6_1_13_1, pro_Incomplete, 'BI after EI is not decided');
  { an unread page may reach the appearance's form first, in another state }
  CheckOutcome(ContentPdf('>', ' /Filter /FlateDecode', '/Annots [12 0 R]', '',
    [StreamObj(11, '2147483648 g', ' /Type /XObject /Subtype /Form /BBox [0 0 1 1]'),
    '12 0 obj' + LF + '<< /Type /Annot /Subtype /Square /Rect [0 0 1 1] /AP << /N 11 0 R >> >>' + LF + 'endobj' + LF]),
    par_6_1_13_1, pro_Incomplete, 'an appearance behind an unread page');
  CheckOutcome(ContentPdf('[' + Bytes2(500001, '1', ' ') + '] pop 2147483648 w', '', '', '', NoExtra), par_6_1_13_1,
    pro_Incomplete, 'too many values alive');
end;

{ Round 58 of the reviews: operator boundaries, tokens starting with I, the
  inline image length, null values, pattern and default colour spaces,
  generations, the font of a graphics state, the page count, repeated keys,
  long reals, veraPDF's UTF-8 decoding. }
procedure TestPdfAContent2;
const
  NoExtra: array[0..0] of AnsiString = ('');
var
  Pat, Glyph, Font, Pdf: AnsiString;
begin
  CheckOutcome(ContentPdf('2147483648 w%c' + LF + '1 w', '', '', '', NoExtra), par_6_1_13_1, pro_Passed,
    'w%c is one undefined operator');
  CheckOutcome(ContentPdf('q2147483648 w', '', '', '', NoExtra), par_6_1_13_1, pro_Failed, 'q ends at a digit');
  CheckOutcome(ContentPdf('2147483648 w Ix', '', '', '', NoExtra), par_6_1_13_1, pro_Incomplete,
    'a token starting with I is not decided');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS /G /BPC 8 /L 3 ID xEI 2147483648 w', '', '', '', NoExtra), par_6_1_13_1,
    pro_Failed, '/L counts EI');
  CheckOutcome(ContentPdf('/Span << /' + Repeated('k', 128) + ' null >> BDC EMC', '', '', '', NoExtra), par_6_1_13_4,
    pro_Passed, 'a key with null is removed');
  CheckOutcome(ContentPdf('BI /W 1 /H 1 /CS /G /BPC 8 /F null /Filter /LZW ID x EI', '', '', '', NoExtra),
    par_6_1_10_1, pro_Failed, '/F null leaves /Filter');
  Pat := StreamObj(10, Saves(29), ' /PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 1 1] /XStep 1 /YStep 1 ' +
    '/Resources << >>');
  CheckOutcome(ContentPdf('/Pattern cs /Missing scn /P1 scn', '', '', '/Pattern << /P1 10 0 R >>', [Pat]),
    par_6_1_13_8, pro_Passed, 'a missing pattern ends the pattern space');
  CheckOutcome(ContentPdf('0 g /P1 scn', '', '', '/ColorSpace << /DefaultGray /Pattern >> /Pattern << /P1 10 0 R >>',
    [Pat]), par_6_1_13_8, pro_Failed, 'DefaultGray is a pattern space');
  CheckOutcome(ContentPdf('/X1 Do', '', '', '/XObject << /X1 10 1 R >>',
    [StreamObj(10, Saves(29), ' /Type /XObject /Subtype /Form /BBox [0 0 1 1]')]), par_6_1_13_8, pro_Passed,
    'a reference with another generation');
  Glyph := StreamObj(11, '0 0 d0 ' + Saves(29), '');
  Font := '10 0 obj' + LF + '<< /Type /Font /Subtype /Type3 /CharProcs << /a 11 0 R >> /FontBBox [0 0 1 1] ' +
    '/FontMatrix [1 0 0 1 0 0] /FirstChar 0 /LastChar 0 /Widths [1] >>' + LF + 'endobj' + LF;
  CheckOutcome(ContentPdf('BT /GS gs () Tj ET', '', '', '/ExtGState << /GS << /Font [10 0 R 1] >> >>', [Font, Glyph]),
    par_6_1_13_8, pro_Failed, 'the font of a graphics state');
  CheckOutcome(ContentPdf(Repeated('0', 405) + Repeated('9', 39) + '.0 w', '', '', '', NoExtra), par_6_1_13_2,
    pro_Failed, 'leading zeros are not cut');
  CheckOutcome(ContentPdf('0.' + Repeated('0', 405) + Repeated('9', 39) + ' w', '', '', '', NoExtra), par_6_1_13_5,
    pro_Incomplete, 'a real that may underflow to zero');
  CheckOutcome(ContentPdf('/F0 1 Tf (' + Bytes3(11000, AnsiChar($ED), AnsiChar($A0), AnsiChar($80)) + ') Tj',
    '', '', F0Res, NoExtra), par_6_1_13_3, pro_Incomplete, 'veraPDF may take three bytes as one malformed sequence');
  { /Count 1 with two pages: veraPDF may see only the first }
  Pdf := BuildPdf(GoodHeader, [
    '1 0 obj' + LF + '<< /Type /Catalog /Pages 2 0 R >>' + LF + 'endobj' + LF,
    '2 0 obj' + LF + '<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 1 >>' + LF + 'endobj' + LF,
    '3 0 obj' + LF + '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] >>' + LF + 'endobj' + LF,
    '4 0 obj' + LF + '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 5 0 R >>' + LF + 'endobj' + LF,
    StreamObj(5, '2147483648 w', '')], LF, FileId, LF);
  CheckOutcome(Pdf, par_6_1_13_1, pro_Incomplete, '/Count does not match the pages');
  { a repeated key: the dictionary keeps the last value }
  Pdf := BuildPdf(GoodHeader, [
    '1 0 obj' + LF + '<< /Type /Catalog /Pages 2 0 R /K << /X 2147483648 /X 0 >> >>' + LF + 'endobj' + LF,
    '2 0 obj' + LF + '<< /Type /Pages /Kids [3 0 R] /Count 1 >>' + LF + 'endobj' + LF,
    '3 0 obj' + LF + '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] >>' + LF + 'endobj' + LF], LF, FileId, LF);
  CheckOutcome(Pdf, par_6_1_13_1, pro_Passed, 'a replaced value does not count');
  Pdf := BuildPdf(GoodHeader, [
    '1 0 obj' + LF + '<< /Type /Catalog /Pages 2 0 R /K << /X 0 /X 2147483648 >> >>' + LF + 'endobj' + LF,
    '2 0 obj' + LF + '<< /Type /Pages /Kids [3 0 R] /Count 1 >>' + LF + 'endobj' + LF,
    '3 0 obj' + LF + '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] >>' + LF + 'endobj' + LF], LF, FileId, LF);
  CheckOutcome(Pdf, par_6_1_13_1, pro_Failed, 'the last value counts');
end;

procedure TestPdfAProperties;
var
  Pdf: AnsiString;
  Facts: TLandrixEInvoicePdfSyntaxFacts;
  Doc: TLandrixEInvoicePdfDocument;
  Rules: TLandrixEInvoicePdfARuleCheck;
begin
  { xmp:CreateDate no date (-2); xmp:Rating .5 (veraPDF reads Real: not
    decided); foo:undefined defined nowhere (-1, -2); urn:my defines size
    (Dimensions, here with a foreign field: -2), pt (MyType, valid) and n
    (Integer, valid) }
  Pdf := BuildPdf(GoodHeader, [
    '1 0 obj' + LF + '<< /Type /Catalog /Pages 2 0 R /Metadata 20 0 R >>' + LF + 'endobj' + LF, Pages, PageObj,
    MetaObj(20, XmpHead + XmpPdfA3B +
      ExtDesc(ExtSchema('urn:my', ExtProp('size', 'Dimensions') + ExtProp('pt', 'MyType') + ExtProp('n', 'Integer'),
      ExtMyType)) +
      '<rdf:Description rdf:about="" xmlns:xmp="http://ns.adobe.com/xap/1.0/" xmlns:foo="urn:foo" ' +
      'xmp:CreateDate="yesterday" xmp:Rating=".5" foo:undefined="x"/>' + LF +
      '<rdf:Description rdf:about="" xmlns:my="urn:my" xmlns:t="urn:my#t" ' +
      'xmlns:stDim="http://ns.adobe.com/xap/1.0/sType/Dimensions#"><my:size rdf:parseType="Resource">' +
      '<stDim:w>1</stDim:w><stDim:depth>2</stDim:depth></my:size><my:pt rdf:parseType="Resource"><t:f><rdf:Bag>' +
      '<rdf:li>a</rdf:li></rdf:Bag></t:f></my:pt><my:n>7</my:n></rdf:Description>' + LF + XmpTail)], LF, FileId, LF);
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  Rules := TLandrixEInvoicePdfARuleCheck.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Check(Facts.Complete, 'complete: ' + Facts.Problems.Text);
      Rules.Check(Doc, Facts);
      DumpChecked(Pdf, 'TestPdfAProperties 1', Rules);
      CheckEqualsStr('6.6.2.3.1-1 6.6.2.3.1-2', FailedRules(Rules), 'failed rules');
      CheckEquals(1, Rules.RuleResult(par_6_6_2_3_1_1).Failures, 'only foo:undefined is undefined: ' +
        Rules.RuleResult(par_6_6_2_3_1_1).Detail);
      CheckEquals(3, Rules.RuleResult(par_6_6_2_3_1_2).Failures, 'CreateDate, foo:undefined and my:size');
    finally
      Doc.Free;
    end;
  finally
    Rules.Free;
    Facts.Free;
  end;

  { the same property in two packets with different answers: veraPDF judges
    it once, which occurrence is not established }
  Pdf := BuildPdf(GoodHeader, [
    '1 0 obj' + LF + '<< /Type /Catalog /Pages 2 0 R /Metadata 20 0 R >>' + LF + 'endobj' + LF,
    '2 0 obj' + LF + '<< /Type /Pages /Kids [3 0 R] /Count 1 >>' + LF + 'endobj' + LF,
    '3 0 obj' + LF + '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Metadata 21 0 R >>' + LF + 'endobj' + LF,
    MetaObj(20, XmpHead + XmpPdfA3B + '<rdf:Description rdf:about="" xmlns:xmp="http://ns.adobe.com/xap/1.0/" ' +
      'xmp:CreateDate="2020-01-01"/>' + LF + XmpTail),
    MetaObj(21, XmpHead + '<rdf:Description rdf:about="" xmlns:xmp="http://ns.adobe.com/xap/1.0/" ' +
      'xmp:CreateDate="never"/>' + LF + XmpTail)], LF, FileId, LF);
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  Rules := TLandrixEInvoicePdfARuleCheck.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Check(Facts.Complete, 'complete: ' + Facts.Problems.Text);
      Rules.Check(Doc, Facts);
      DumpChecked(Pdf, 'TestPdfAProperties 2', Rules);
      CheckEqualsStr('', FailedRules(Rules), 'failed rules');
      Check(Rules.RuleResult(par_6_6_2_3_1_2).Outcome = pro_Incomplete, '6.6.2.3.1-2 incomplete');
      Check(Rules.RuleResult(par_6_6_2_3_1_1).Outcome = pro_Passed, '6.6.2.3.1-1 passed');
    finally
      Doc.Free;
    end;
  finally
    Rules.Free;
    Facts.Free;
  end;

  { a wrong date in one page packet, while another page packet is not
    decided (an empty rdf:about after a non-empty one) and may hold the occurrence
    veraPDF judges: not decided }
  Pdf := BuildPdf(GoodHeader, [
    '1 0 obj' + LF + '<< /Type /Catalog /Pages 2 0 R /Metadata 20 0 R >>' + LF + 'endobj' + LF,
    '2 0 obj' + LF + '<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>' + LF + 'endobj' + LF,
    '3 0 obj' + LF + '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Metadata 21 0 R >>' + LF + 'endobj' + LF,
    '4 0 obj' + LF + '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Metadata 22 0 R >>' + LF + 'endobj' + LF,
    MetaObj(20, XmpHead + XmpPdfA3B + XmpTail),
    MetaObj(21, XmpHead + '<rdf:Description rdf:about="" xmlns:xmp="http://ns.adobe.com/xap/1.0/" ' +
      'xmp:CreateDate="never"/>' + LF + XmpTail),
    MetaObj(22, '<x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">' +
      '<rdf:Description rdf:about="a"/>' +
      '<rdf:Description rdf:about="" xmlns:xmp="http://ns.adobe.com/xap/1.0/" xmp:CreateDate="2020"/>' +
      '</rdf:RDF></x:xmpmeta>')], LF, FileId, LF);
  Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
  Rules := TLandrixEInvoicePdfARuleCheck.Create;
  try
    Doc := LoadWithFacts(Pdf, Facts);
    try
      Check(Facts.Complete, 'complete: ' + Facts.Problems.Text);
      Rules.Check(Doc, Facts);
      DumpChecked(Pdf, 'TestPdfAProperties 3', Rules);
      Check(Rules.RuleResult(par_6_6_2_3_1_2).Outcome = pro_Incomplete, '6.6.2.3.1-2 incomplete: ' +
        Rules.RuleResult(par_6_6_2_3_1_2).Detail);
    finally
      Doc.Free;
    end;
  finally
    Rules.Free;
    Facts.Free;
  end;
end;

{ The state of an XMP packet read from AText. }
function XmpState(APacket: TLandrixEInvoiceXmpPacket; const AText: AnsiString): TLandrixEInvoiceXmpState;
var
  B: TLandrixEInvoicePdfBytes;
  I: Integer;
begin
  B := nil;
  SetLength(B, Length(AText));
  for I := 1 to Length(AText) do
    B[I - 1] := Ord(AText[I]);
  APacket.Parse(B);
  Result := APacket.State;
end;

{ An XMP packet with ABody in its rdf:RDF. }
function XmpOf(const ABody: AnsiString): AnsiString;
begin
  Result := '<x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">' +
    ABody + '</rdf:RDF></x:xmpmeta>';
end;

{ An rdf:Description with the namespace q (urn:q) holding ABody. }
function XmpDesc(const ABody: AnsiString): AnsiString;
begin
  Result := XmpOf('<rdf:Description rdf:about="" xmlns:q="urn:q" xmlns:a="urn:q">' + ABody + '</rdf:Description>');
end;

{ AText as UTF-16BE with byte order mark (ASCII only). }
function Utf16Be(const AText: AnsiString): AnsiString;
var
  I: Integer;
begin
  Result := AnsiChar(254) + AnsiChar(255);
  for I := 1 to Length(AText) do
    Result := Result + AnsiChar(0) + AText[I];
end;

{ The UTF-8 bytes of the code point ACode (below U+10000). }
function Utf8Of(ACode: Integer): AnsiString;
begin
  if ACode < $80 then
    Result := AnsiChar(ACode)
  else if ACode < $800 then
    Result := AnsiChar($C0 or (ACode shr 6)) + AnsiChar($80 or (ACode and $3F))
  else
    Result := AnsiChar($E0 or (ACode shr 12)) + AnsiChar($80 or ((ACode shr 6) and $3F)) +
      AnsiChar($80 or (ACode and $3F));
end;

{ White space between XMP elements and the encoding of a packet: the
  characters veraPDF skips between elements (any other rejects the packet,
  so it has no identification: 6.6.4-1), the encodings that pass or fail
  6.6.2.1-5 (a packet not in UTF-8 fails it, also where this reader cannot
  read it), and document type declarations (rejected). }
procedure TestPdfAXmpEncoding;
const
  X = XmpHead + XmpPdfA3B + XmpTail;

  procedure Space(ACode: Integer; AExpected: TLandrixEInvoicePdfARuleOutcome; const AMessage: string);
  var
    S: AnsiString;
  begin
    S := Utf8Of(ACode);
    CheckOutcome(CatalogPdf('/Metadata 20 0 R', '', '', '', '', [MetaObj(20, XmpHead + XmpPdfA3B +
      '<rdf:Description rdf:about="" xmlns:xmp="http://ns.adobe.com/xap/1.0/">' + S +
      '<xmp:CreatorTool>a</xmp:CreatorTool>' + S + '</rdf:Description>' + XmpTail)]), par_6_6_4_1, AExpected,
      AMessage);
  end;

  { AText (ASCII) in AUnits bytes per character, without byte order mark }
  function Wide(const AText: AnsiString; ABig: Boolean; AUnits: Integer): AnsiString;
  var
    I, J: Integer;
  begin
    Result := '';
    for I := 1 to Length(AText) do
    begin
      if ABig then
        for J := 2 to AUnits do
          Result := Result + AnsiChar(0);
      Result := Result + AText[I];
      if not ABig then
        for J := 2 to AUnits do
          Result := Result + AnsiChar(0);
    end;
  end;

  procedure Enc(const AXml: AnsiString; AExpected: TLandrixEInvoicePdfARuleOutcome; const AMessage: string);
  begin
    CheckOutcome(CatalogPdf('/Metadata 20 0 R', '', '', '', '', [MetaObj(20, AXml)]), par_6_6_2_1_5, AExpected,
      AMessage);
  end;

begin
  Space($09, pro_Passed, 'a tab between elements');
  Space($1680, pro_Passed, 'U+1680 between elements');
  Space($2000, pro_Passed, 'U+2000 between elements');
  Space($2006, pro_Passed, 'U+2006 between elements');
  Space($200A, pro_Passed, 'U+200A between elements');
  Space($2028, pro_Passed, 'U+2028 between elements');
  Space($2029, pro_Passed, 'U+2029 between elements');
  Space($205F, pro_Passed, 'U+205F between elements');
  Space($3000, pro_Passed, 'U+3000 between elements');
  Space($85, pro_Failed, 'U+0085 between elements is text');
  Space($A0, pro_Failed, 'U+00A0 between elements is text');
  Space($2007, pro_Failed, 'U+2007 between elements is text');
  Space($200B, pro_Failed, 'U+200B between elements is text');
  Space($202F, pro_Failed, 'U+202F between elements is text');
  Space($FEFF, pro_Failed, 'U+FEFF between elements is text');
  { C0 controls other than tab, LF and CR: the strict reader rejects them }
  Space($0B, pro_Incomplete, 'U+000B between elements');
  Space($1C, pro_Incomplete, 'U+001C between elements');

  Enc(AnsiChar($EF) + AnsiChar($BB) + AnsiChar($BF) + X, pro_Passed, 'UTF-8 with a byte order mark');
  Enc('<?xml version="1.0" encoding="UTF-8"?>' + X, pro_Passed, 'a declaration naming UTF-8');
  Enc('<?xml version="1.0" encoding="ISO-8859-1"?>' + X, pro_Passed, 'a declaration naming ISO-8859-1');
  Enc('<?xml version="1.0" encoding="iso-8859-1"?>' + X, pro_Passed, 'a declaration naming iso-8859-1');
  Enc('<?xml version=''1.0'' encoding=''ISO-8859-1''?>' + X, pro_Passed, 'a declaration in single quotes');
  Enc('<?xml version="1.0" encoding="US-ASCII"?>' + X, pro_Passed, 'a declaration naming US-ASCII');
  Enc('<?xml version="1.0" encoding="windows-1252"?>' + X, pro_Passed, 'a declaration naming windows-1252');
  Enc('<?xml version="1.0" encoding="ISO-8859-15"?>' + X, pro_Passed, 'a declaration naming ISO-8859-15');
  Enc('<?xml version="1.0" encoding="latin1"?>' + X, pro_Passed, 'a declaration naming latin1');
  Enc('<?xml version="1.0" encoding="UTF8"?>' + X, pro_Passed, 'a declaration naming UTF8');
  { 8-bit input is UTF-8 whatever the declaration names; a name the
    reader cannot decode leaves the packet and the rule open }
  Enc('<?xml version="1.0" encoding="Shift_JIS"?>' + X, pro_Incomplete, 'a declaration naming Shift_JIS');
  Enc(Utf16Be(X), pro_Failed, 'UTF-16BE with a byte order mark');
  Enc(Wide(X, True, 2), pro_Failed, 'UTF-16BE without a byte order mark');
  Enc(Wide(X, False, 2), pro_Failed, 'UTF-16LE without a byte order mark');
  Enc(Utf16Le('<!DOCTYPE x:xmpmeta>' + X), pro_Failed, 'UTF-16LE with a document type declaration');
  Enc(AnsiChar(255) + AnsiChar(254) + AnsiChar(0) + AnsiChar(0) + Wide(X, False, 4), pro_Failed,
    'UTF-32LE with a byte order mark');
  Enc(Wide(X, True, 4), pro_Failed, 'UTF-32BE without a byte order mark');
  Enc(AnsiChar(0) + X, pro_Failed, 'a zero byte before UTF-8');

  { any document type declaration makes the packet invalid }
  CheckOutcome(CatalogPdf('/Metadata 20 0 R', '', '', '', '', [MetaObj(20, '<!DOCTYPE x:xmpmeta>' + X)]),
    par_6_6_4_1, pro_Failed, 'a document type declaration before the packet');
  CheckOutcome(CatalogPdf('/Metadata 20 0 R', '', '', '', '', [MetaObj(20,
    '<!DOCTYPE x:xmpmeta SYSTEM "x.dtd">' + X)]), par_6_6_4_1, pro_Failed, 'a document type declaration with a system id');
  CheckOutcome(CatalogPdf('/Metadata 20 0 R', '', '', '', '', [MetaObj(20,
    '<!DOCTYPE x:xmpmeta [<!ELEMENT x:xmpmeta ANY>]>' + X)]), par_6_6_4_1, pro_Failed,
    'a document type declaration with an internal subset');
end;

{ Whether the property q:v (urn:q) written as AElement is a value of AType
  among the built-in types. }
function XmpValue(APacket: TLandrixEInvoiceXmpPacket; ATypes: TLandrixEInvoiceXmpSchemaTypes;
  const AElement: AnsiString; const AType: TLandrixEInvoiceString): TLandrixEInvoiceXmpTruth;
begin
  Result := xmt_Unknown;
  if XmpState(APacket, XmpDesc(AElement)) = xms_Valid then
    Result := ATypes.Validate(APacket.Find('urn:q', 'v'), AType, LandrixEInvoiceXmpPredefinedEntry);
end;

procedure TestPdfAXmpReader;
var
  P: TLandrixEInvoiceXmpPacket;
  N: TLandrixEInvoiceXmpNode;
  T: TLandrixEInvoiceXmpSchemaTypes;
begin
  P := TLandrixEInvoiceXmpPacket.Create;
  T := TLandrixEInvoiceXmpSchemaTypes.Create;
  try
    { type names as veraPDF simplifies them, for a schema without an entry
      (the 14 basic types) }
    Check(XmpState(P, XmpDesc('')) = xms_Valid, 'empty description');
    T.Build(P, nil, False);
    Check(T.IsKnown(-1, 'Closed Choice of Text') = xmt_Yes, 'Closed Choice of Text');
    Check(T.IsKnown(-1, 'choice of integer') = xmt_Yes, 'choice of integer');
    Check(T.IsKnown(-1, 'Open Choice') = xmt_Yes, 'Open Choice (text)');
    Check(T.IsKnown(-1, 'Seq Lang Alt') = xmt_Yes, 'Seq Lang Alt');
    Check(T.IsKnown(-1, 'Bag') = xmt_Yes, 'Bag (Bag Text)');
    Check(T.IsKnown(-1, ' URI ') = xmt_Yes, 'URI with spaces');
    Check(T.IsKnown(-1, 'Bag  Text') = xmt_No, 'Bag with two spaces');
    Check(T.IsKnown(-1, 'MIME Type') = xmt_No, 'MIME Type');
    Check(T.IsKnown(-1, 'Dimensions') = xmt_No, 'Dimensions without a schema entry');
    Check(T.IsKnown(-1, WideChar(228)) = xmt_Unknown, 'beyond ASCII');
    { schemas as veraPDF registers them: an array as namespace URI counts as
      ''; a type without namespace URI whose field has a structure as name
      is not registered; a text as pdfaSchema:valueType defines nothing; a
      text as pdfaType:field leaves the type without fields (Text) }
    Check(XmpState(P, XmpOf(ExtDesc('<rdf:li rdf:parseType="Resource"><pdfaSchema:namespaceURI><rdf:Bag/>' +
      '</pdfaSchema:namespaceURI><pdfaSchema:property><rdf:Seq/></pdfaSchema:property></rdf:li>' +
      ExtSchema('urn:a', '', '<pdfaSchema:valueType><rdf:Seq><rdf:li rdf:parseType="Resource"><pdfaType:type>W' +
      '</pdfaType:type><pdfaType:field><rdf:Seq><rdf:li rdf:parseType="Resource"><pdfaField:name><rdf:Bag/>' +
      '</pdfaField:name><pdfaField:valueType>Text</pdfaField:valueType></rdf:li></rdf:Seq></pdfaType:field>' +
      '</rdf:li><rdf:li rdf:parseType="Resource"><pdfaType:type>V</pdfaType:type><pdfaType:field>x' +
      '</pdfaType:field></rdf:li></rdf:Seq></pdfaSchema:valueType>') +
      ExtSchema('urn:b', '', '<pdfaSchema:valueType>x</pdfaSchema:valueType>')))) = xms_Valid,
      'extension schemas: ' + P.Reason);
    T.Build(P, nil, False);
    Check(T.Entry('', True) >= 0, 'an entry under the empty URI');
    Check(T.IsKnown(T.Entry('', True), 'Dimensions') = xmt_Yes, 'Dimensions under the empty URI');
    Check(T.IsKnown(T.Entry('urn:a', True), 'W') = xmt_No, 'W not registered');
    Check(T.IsKnown(T.Entry('urn:a', True), 'V') = xmt_Yes, 'V registered as text');
    Check(T.IsKnown(T.Entry('urn:b', True), 'Nope') = xmt_No, 'no types from a text');
    { values as veraPDF checks them }
    Check(XmpValue(P, T, '<q:v></q:v>', 'Date') = xmt_Yes, 'empty date');
    Check(XmpValue(P, T, '<q:v>2020-01-02T10:11:12.5+01:00</q:v>', 'Date') = xmt_Yes, 'full date');
    Check(XmpValue(P, T, '<q:v>1-99-99T1+0130</q:v>', 'Date') = xmt_Yes, 'loose date');
    Check(XmpValue(P, T, '<q:v>2020-01-02t10</q:v>', 'Date') = xmt_No, 'lower-case t');
    Check(XmpValue(P, T, '<q:v>2020-01-</q:v>', 'Date') = xmt_No, 'separator without digits');
    Check(XmpValue(P, T, '<q:v>2020-01-02T10:11:12Zx</q:v>', 'Date') = xmt_No, 'trailing characters');
    Check(XmpValue(P, T, '<q:v>+007</q:v>', 'Integer') = xmt_Yes, 'integer with sign');
    Check(XmpValue(P, T, '<q:v>1.5</q:v>', 'Integer') = xmt_No, 'no integer');
    Check(XmpValue(P, T, '<q:v>.5</q:v>', 'Real') = xmt_Yes, 'real .5');
    Check(XmpValue(P, T, '<q:v>1.</q:v>', 'Real') = xmt_Yes, 'real 1.');
    Check(XmpValue(P, T, '<q:v>1e5</q:v>', 'Real') = xmt_No, 'no exponent');
    Check(XmpValue(P, T, '<q:v>true</q:v>', 'Boolean') = xmt_No, 'boolean true');
    Check(XmpValue(P, T, '<q:v>application/pdf</q:v>', 'MIMEType') = xmt_Yes, 'MIME type');
    Check(XmpValue(P, T, '<q:v>text/plain; charset=x</q:v>', 'MIMEType') = xmt_No, 'MIME type with parameter');
    Check(XmpValue(P, T, '<q:v>52,30.5N</q:v>', 'GPSCoordinate') = xmt_Yes, 'GPS coordinate');
    Check(XmpValue(P, T, '<q:v>52,30N</q:v>', 'GPSCoordinate') = xmt_No, 'GPS coordinate without seconds');
    Check(XmpValue(P, T, '<q:v>/a</q:v>', 'XPath') = xmt_Unknown, 'XPath not decided');
    Check(XmpValue(P, T, '<q:v><rdf:Alt><rdf:li xml:lang="de">a</rdf:li><rdf:li>b</rdf:li></rdf:Alt></q:v>',
      'Lang Alt') = xmt_Yes, 'Lang Alt with one language');
    Check(XmpValue(P, T, '<q:v><rdf:Alt><rdf:li>b</rdf:li></rdf:Alt></q:v>', 'Lang Alt') = xmt_No,
      'Lang Alt without language');
    Check(XmpValue(P, T, '<q:v><rdf:Seq><rdf:li>1</rdf:li><rdf:li>x</rdf:li></rdf:Seq></q:v>', 'seq Integer') =
      xmt_No, 'seq Integer with text');
    Check(XmpValue(P, T, '<q:v><rdf:Seq/></q:v>', 'bag Text') = xmt_No, 'a Seq is no bag');
    Check(XmpValue(P, T, '<q:v rdf:parseType="Resource" xmlns:stDim="http://ns.adobe.com/xap/1.0/sType/Dimensions#">' +
      '<stDim:w>1.5</stDim:w></q:v>', 'Dimensions') = xmt_Yes, 'Dimensions with one field');
    Check(XmpValue(P, T, '<q:v rdf:parseType="Resource" xmlns:stDim="http://ns.adobe.com/xap/1.0/sType/Dimensions#">' +
      '<stDim:w>wide</stDim:w></q:v>', 'Dimensions') = xmt_No, 'Dimensions with a text width');
    Check(XmpValue(P, T, '<q:v>x</q:v>', 'Dimensions') = xmt_No, 'Dimensions as text');
    Check(XmpValue(P, T, '<q:v>2026T</q:v>', 'Date') = xmt_No, 'T after a year');
    Check(XmpValue(P, T, '<q:v>99999999999-01-02T10:00</q:v>', 'Date') = xmt_Unknown, 'long year with a time');
    Check(XmpValue(P, T, '<q:v>0000002026-01-01T12</q:v>', 'Date') = xmt_Unknown, 'long year, full date and T');
    Check(XmpValue(P, T, '<q:v rdf:parseType="Resource" xmlns:exif="http://ns.adobe.com/exif/1.0/">' +
      '<exif:Mode>auto</exif:Mode></q:v>', 'Flash') = xmt_Yes, 'Flash Mode is a closed choice of text');
    Check(XmpValue(P, T, '<q:v rdf:parseType="Resource" xmlns:xapG="http://ns.adobe.com/xap/1.0/g/">' +
      '<xapG:A>1.5</xapG:A></q:v>', 'Colorant') = xmt_Unknown, 'Colorant A 1.5: veraPDF reads Real');
    { types of an extension schema: a field of type Any takes any value, an
      array item type is simplified again, a type named Lang Alt is not
      decided }
    Check(XmpState(P, XmpOf(ExtDesc(ExtSchema('urn:c', ExtProp('w', 'Wrapper'), '<pdfaSchema:valueType><rdf:Seq>' +
      '<rdf:li rdf:parseType="Resource"><pdfaType:type>Wrapper</pdfaType:type><pdfaType:namespaceURI>urn:c#w' +
      '</pdfaType:namespaceURI><pdfaType:field><rdf:Seq><rdf:li rdf:parseType="Resource"><pdfaField:name>x' +
      '</pdfaField:name><pdfaField:valueType>Any</pdfaField:valueType></rdf:li><rdf:li rdf:parseType="Resource">' +
      '<pdfaField:name>y</pdfaField:name><pdfaField:valueType>Bag  Text</pdfaField:valueType></rdf:li></rdf:Seq>' +
      '</pdfaType:field></rdf:li><rdf:li rdf:parseType="Resource"><pdfaType:type>Lang Alt</pdfaType:type></rdf:li>' +
      '</rdf:Seq></pdfaSchema:valueType>')) + '<rdf:Description rdf:about="" xmlns:c="urn:c" xmlns:w="urn:c#w">' +
      '<c:w rdf:parseType="Resource"><w:x rdf:parseType="Resource"><w:z>1</w:z></w:x><w:y><rdf:Bag><rdf:li>ok' +
      '</rdf:li></rdf:Bag></w:y></c:w><c:l>hello</c:l></rdf:Description>')) = xms_Valid, 'custom types: ' + P.Reason);
    T.Build(P, nil, False);
    Check(T.Validate(P.Find('urn:c', 'w'), 'Wrapper', T.Entry('urn:c', True)) = xmt_Yes, 'Any and Bag  Text');
    Check(T.Validate(P.Find('urn:c', 'l'), 'Lang Alt', T.Entry('urn:c', True)) = xmt_Unknown, 'own Lang Alt');
    { a qualified value: rdf:value is the value, the other field a qualifier }
    Check(XmpState(P, XmpDesc('<q:prop rdf:parseType="Resource"><rdf:value>hi</rdf:value><q:qual>two</q:qual>' +
      '</q:prop>')) = xms_Valid, 'qualified value: ' + P.Reason);
    N := P.Find('urn:q', 'prop');
    Check((N <> nil) and (N.Kind = xmk_Simple) and (N.Value = 'hi') and (N.QualifierCount = 1), 'qualified value read');
    { a qualifier attribute keeps its written name, a field moved to a
      qualifier gets the registry's prefix: attribute and field of the same
      name are not decided; the same written attribute twice is rejected }
    Check(XmpState(P, XmpDesc('<q:prop rdf:parseType="Resource"><rdf:value rdf:value="hi" a:qual="one"/>' +
      '<a:qual>two</a:qual></q:prop>')) = xms_Unknown, 'attribute and field qualifier');
    Check(XmpState(P, XmpDesc('<q:prop rdf:parseType="Resource"><rdf:value rdf:value="hi" q:qual="one"/>' +
      '<q:qual>two</q:qual></q:prop>')) = xms_Unknown, 'attribute and field of the same written name');
    Check(XmpState(P, XmpDesc('<q:prop rdf:parseType="Resource"><rdf:value xmlns:q="urn:other" rdf:value="hi" ' +
      'q:qual="one"/><a:qual>two</a:qual></q:prop>')) = xms_Unknown, 'field named by the registry prefix');
    Check(XmpState(P, XmpDesc('<q:prop><q:Thing><rdf:value rdf:parseType="Resource"><rdf:value>hi</rdf:value>' +
      '<rdf:type xmlns:rdf="urn:q">x</rdf:type></rdf:value></q:Thing></q:prop>')) = xms_Unknown,
      'field moved up through a nested value');
    { the same two with other local names }
    Check(XmpState(P, XmpDesc('<q:prop rdf:parseType="Resource"><rdf:value xmlns:q="urn:other" rdf:value="hi" ' +
      'q:qual="one"/><a:other>two</a:other></q:prop>')) = xms_Valid, 'other local name: ' + P.Reason);
    Check(XmpState(P, XmpDesc('<q:prop><q:Thing><rdf:value rdf:parseType="Resource"><rdf:value>hi</rdf:value>' +
      '<rdf:other xmlns:rdf="urn:q">x</rdf:other></rdf:value></q:Thing></q:prop>')) = xms_Valid,
      'other local name, nested: ' + P.Reason);
    Check(XmpState(P, XmpDesc('<q:prop rdf:parseType="Resource"><rdf:value rdf:value="hi" xml:lang="de"/>' +
      '<q:qual>two</q:qual></q:prop>')) = xms_Valid, 'attribute and field qualifiers: ' + P.Reason);
    Check(XmpState(P, XmpDesc('<q:prop rdf:parseType="Resource" xml:lang="de"><rdf:value xml:lang="de">x</rdf:value>' +
      '</q:prop>')) = xms_Invalid, 'xml:lang on a qualified property and its value');
    { an array and a structure }
    Check(XmpState(P, XmpDesc('<q:arr><rdf:Seq><rdf:li>a</rdf:li><rdf:li>b</rdf:li></rdf:Seq></q:arr>' +
      '<q:st><rdf:Description><q:f>1</q:f></rdf:Description></q:st>')) = xms_Valid, 'array and structure');
    N := P.Find('urn:q', 'arr');
    Check((N <> nil) and (N.Kind = xmk_Array) and (N.ArrayForm = xma_Seq) and (N.ChildCount = 2), 'Seq of two');
    N := P.Find('urn:q', 'st');
    Check((N <> nil) and (N.Kind = xmk_Struct) and (N.ChildCount = 1), 'structure of one field');
    { forms the parser rejects }
    Check(XmpState(P, XmpDesc('<q:p rdf:parseType="Literal">x</q:p>')) = xms_Invalid, 'parseType Literal');
    Check(XmpState(P, XmpDesc('<rdf:li>x</rdf:li>')) = xms_Invalid, 'top-level rdf:li');
    Check(XmpState(P, XmpDesc('<q:p><![CDATA[3]]></q:p>')) = xms_Invalid, 'CDATA');
    Check(XmpState(P, XmpDesc('<q:p rdf:resource="x"> </q:p>')) = xms_Invalid, 'rdf:resource with content');
    Check(XmpState(P, XmpOf('<q:Thing xmlns:q="urn:q"/>')) = xms_Invalid, 'top-level typed node');
    Check(XmpState(P, XmpOf('<rdf:Description rdf:about="a"/><rdf:Description rdf:about="b"/>')) = xms_Invalid,
      'different rdf:about');
    Check(XmpState(P, '<!DOCTYPE x>' + XmpDesc('')) = xms_Invalid, 'document type');
    { not decided here }
    Check(XmpState(P, XmpOf('<rdf:Description rdf:about="a"/><rdf:Description rdf:about=""/>')) = xms_Unknown,
      'empty rdf:about after a non-empty one');
    Check(XmpState(P, '<x:xmpmeta xmlns:x="adobe:ns:meta/" xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">' +
      '<rdf:RDF><rdf:Description/></rdf:RDF></x:xmpmeta>') = xms_Valid, 'rdf:RDF without attributes (veraPDF reads it)');
    Check(XmpState(P, XmpDesc('<q:p>' + AnsiChar($C3) + '</q:p>')) = xms_Unknown, 'bytes that are no UTF-8');
    { encodings }
    Check(XmpState(P, '<?xml version="1.0" encoding="ISO-8859-1"?>' + XmpDesc('<q:p>x</q:p>')) = xms_Valid,
      'ISO-8859-1 declaration: ' + P.Reason);
    CheckEqualsStr('UTF-8', P.Encoding, 'reported as UTF-8');
    Check(XmpState(P, Utf16Be(XmpDesc('<q:p>x</q:p>'))) = xms_Valid, 'UTF-16BE: ' + P.Reason);
    CheckEqualsStr('UTF-16BE', P.Encoding, 'UTF-16BE');
    { the root search: an x:xmpmeta without RDF ends it; the last xpacket wins }
    Check(XmpState(P, '<o><x:xmpmeta xmlns:x="adobe:ns:meta/"/>' + XmpDesc('') + '</o>') = xms_Valid, 'wrapper first');
    Check(not P.HasRoot, 'no RDF behind an empty x:xmpmeta');
    Check(XmpState(P, '<?xpacket a?><?xpacket b?>' + XmpDesc('')) = xms_Valid, 'two headers');
    CheckEqualsStr('b', string(P.Header), 'the last header');
  finally
    T.Free;
    P.Free;
  end;
end;

procedure TestPdfAVeraPdf;
var
  Expected, Exceptions, Used: TStringList;
  Local, Line, Path, ExpectedRules, FileName, Key: string;
  M: TMemoryStream;
  Facts: TLandrixEInvoicePdfSyntaxFacts;
  Doc: TLandrixEInvoicePdfDocument;
  Rules: TLandrixEInvoicePdfARuleCheck;
  R: TLandrixEInvoicePdfARule;
  Failed: Boolean;
  I, J, Files, Missing, Incomplete, Agree: Integer;
  Err: string;
begin
  Local := RepositoryRoot + 'tests' + PathDelim + 'data' + PathDelim + 'local' + PathDelim;
  if not DirectoryExists(Local + 'pdf') and not DirectoryExists(Local + 'verapdf') then
  begin
    Skip('no local PDF corpora (tools/testdata/sync-local.py)');
    Exit;
  end;
  Expected := TStringList.Create;
  Exceptions := TStringList.Create;
  Used := TStringList.Create;
  Rules := TLandrixEInvoicePdfARuleCheck.Create;
  try
    Expected.LoadFromFile(RepositoryRoot + 'tests' + PathDelim + 'data' + PathDelim + 'verapdf-expected.txt');
    Exceptions.LoadFromFile(RepositoryRoot + 'tests' + PathDelim + 'data' + PathDelim + 'pdfa-exceptions.txt');
    { an exception: path<TAB>rule<TAB>reason; the key is path<TAB>rule }
    for I := Exceptions.Count - 1 downto 0 do
      if (Exceptions[I] = '') or (Exceptions[I][1] = '#') then
        Exceptions.Delete(I)
      else
      begin
        J := Pos(#9, Exceptions[I]);
        J := J + Pos(#9, Copy(Exceptions[I], J + 1, MaxInt));
        Exceptions[I] := Copy(Exceptions[I], 1, J - 1);
      end;
    Files := 0;
    Missing := 0;
    Incomplete := 0;
    Agree := 0;
    for I := 0 to Expected.Count - 1 do
    begin
      Line := Expected[I];
      if (Line = '') or (Line[1] = '#') then
        Continue;
      J := Pos(#9, Line);
      Path := Copy(Line, 1, J - 1);
      { the failed rules are the fifth column }
      ExpectedRules := Line;
      for J := 1 to 4 do
        ExpectedRules := Copy(ExpectedRules, Pos(#9, ExpectedRules) + 1, MaxInt);
      if Pos(#9, ExpectedRules) > 0 then
        ExpectedRules := '';
      FileName := Local + StringReplace(Path, '/', PathDelim, [rfReplaceAll]);
      if not FileExists(FileName) then
      begin
        Inc(Missing);
        Continue;
      end;
      Inc(Files);
      Facts := TLandrixEInvoicePdfSyntaxFacts.Create;
      Doc := TLandrixEInvoicePdfDocument.Create;
      M := TMemoryStream.Create;
      try
        M.LoadFromFile(FileName);
        Doc.Syntax := Facts;
        if not Doc.Load(M, Err) then
        begin
          Inc(Incomplete);
          Continue;
        end;
        Facts.Inspect(Doc);
        Rules.Check(Doc, Facts);
        if not Facts.Complete then
          Inc(Incomplete);
        Failed := False;
        for R := Low(TLandrixEInvoicePdfARule) to High(TLandrixEInvoicePdfARule) do
        begin
          Key := Path + #9 + LandrixEInvoicePdfARuleNumber(R);
          if (Rules.RuleResult(R).Outcome = pro_Failed) and not HasRule(ExpectedRules, LandrixEInvoicePdfARuleNumber(R)) then
          begin
            if Exceptions.IndexOf(Key) >= 0 then
              Used.Add(Key)
            else
            begin
              Failed := True;
              Fail(Path + ': ' + LandrixEInvoicePdfARuleId(R) + ' fails, veraPDF passes it: ' +
                Rules.RuleResult(R).Detail);
            end;
          end;
          if (Rules.RuleResult(R).Outcome = pro_Passed) and HasRule(ExpectedRules, LandrixEInvoicePdfARuleNumber(R)) then
          begin
            if Exceptions.IndexOf(Key) >= 0 then
              Used.Add(Key)
            else
            begin
              Failed := True;
              Fail(Path + ': ' + LandrixEInvoicePdfARuleId(R) + ' passes, veraPDF fails it');
            end;
          end;
        end;
        if not Failed then
          Inc(Agree);
      finally
        M.Free;
        Doc.Free;
        Facts.Free;
      end;
    end;
    for I := 0 to Exceptions.Count - 1 do
      Check(Used.IndexOf(Exceptions[I]) >= 0, 'unused exception ' + Exceptions[I]);
    Check(Files > 0, 'files of tests/data/verapdf-expected.txt found locally');
    if Missing > 0 then
      Skip(IntToStr(Missing) + ' files of tests/data/verapdf-expected.txt not found locally (tools/testdata/sync-local.py)');
    CheckEquals(Files, Agree, 'files that agree with veraPDF');
    WriteLn('  PDF/A against veraPDF: ', Files, ' files, ', Incomplete, ' with incomplete facts');
  finally
    Rules.Free;
    Used.Free;
    Exceptions.Free;
    Expected.Free;
  end;
end;

procedure Register;
begin
  RegisterTest('PdfSyntax.Facts', TestFacts);
  RegisterTest('PdfSyntax.Violations', TestViolations);
  RegisterTest('PdfSyntax.Chain', TestChain);
  RegisterTest('PdfSyntax.ObjectStream', TestObjectStream);
  RegisterTest('PdfSyntax.StreamEnds', TestStreamEnds);
  RegisterTest('PdfSyntax.EnvelopeOffset', TestEnvelopeOffset);
  RegisterTest('PdfSyntax.TrailerAndStrings', TestTrailerAndStrings);
  RegisterTest('PdfSyntax.Hybrid', TestHybrid);
  RegisterTest('PdfSyntax.Recovery', TestRecovery);
  RegisterTest('PdfSyntax.InspectMisuse', TestInspectMisuse);
  RegisterTest('PdfA.Clean', TestPdfAClean);
  RegisterTest('PdfA.Violations', TestPdfAViolations);
  RegisterTest('PdfA.Limits', TestPdfALimits);
  RegisterTest('PdfA.Interactive', TestPdfAInteractive);
  RegisterTest('PdfA.Interactive2', TestPdfAInteractive2);
  RegisterTest('PdfA.Files', TestPdfAFiles);
  RegisterTest('PdfA.Metadata', TestPdfAMetadata);
  RegisterTest('PdfA.XmpReader', TestPdfAXmpReader);
  RegisterTest('PdfA.Extension', TestPdfAExtension);
  RegisterTest('PdfA.Properties', TestPdfAProperties);
  RegisterTest('PdfA.Content', TestPdfAContent);
  RegisterTest('PdfA.Content2', TestPdfAContent2);
  RegisterTest('PdfA.Content3', TestPdfAContent3);
  RegisterTest('PdfA.Content4', TestPdfAContent4);
  RegisterTest('PdfA.Content5', TestPdfAContent5);
  RegisterTest('PdfA.Content6', TestPdfAContent6);
  RegisterTest('PdfA.Content7', TestPdfAContent7);
  RegisterTest('PdfA.Content8', TestPdfAContent8);
  RegisterTest('PdfA.Content9', TestPdfAContent9);
  RegisterTest('PdfA.Content10', TestPdfAContent10);
  RegisterTest('PdfA.Graphics', TestPdfAGraphics);
  RegisterTest('PdfA.OutputIntents', TestPdfAOutputIntents);
  RegisterTest('PdfA.Colour', TestPdfAColour);
  RegisterTest('PdfA.Colour2', TestPdfAColour2);
  RegisterTest('PdfA.Resources', TestPdfAResources);
  RegisterTest('PdfA.Transparency', TestPdfATransparency);
  RegisterTest('PdfA.Jpeg2000', TestPdfAJpeg2000);
  RegisterTest('PdfA.ContentObjects', TestPdfAContentObjects);
  RegisterTest('PdfA.Fonts', TestPdfAFonts);
  RegisterTest('PdfA.ProgramFilters', TestPdfAProgramFilters);
  RegisterTest('PdfA.Decoders', TestPdfADecoders);
  RegisterTest('PdfA.CharSet', TestPdfACharSet);
  RegisterTest('PdfA.Type1', TestPdfAType1);
  RegisterTest('PdfA.CMapWMode', TestPdfACMapWMode);
  RegisterTest('PdfA.CMapGlyphs', TestPdfACMapGlyphs);
  RegisterTest('PdfA.Type3Glyphs', TestPdfAType3Glyphs);
  RegisterTest('PdfA.EncryptedStreams', TestPdfAEncryptedStreams);
  RegisterTest('PdfA.Signatures', TestPdfASignatures);
  RegisterTest('PdfA.NameTrees', TestPdfANameTrees);
  RegisterTest('PdfA.OrderLoops', TestPdfAOrderLoops);
  RegisterTest('PdfA.ContentParse', TestPdfAContentParse);
  RegisterTest('PdfA.ContentFilters', TestPdfAContentFilters);
  RegisterTest('PdfA.CatalogEntries', TestPdfACatalogEntries);
  RegisterTest('PdfA.RdfForms', TestPdfARdfForms);
  RegisterTest('PdfA.XmpDates', TestPdfAXmpDates);
  RegisterTest('PdfA.XmpEncoding', TestPdfAXmpEncoding);
  RegisterTest('PdfA.XmpSchemas', TestPdfAXmpSchemas);
  RegisterTest('PdfA.Review', TestPdfAReview);
  RegisterTest('PdfA.VeraPdf', TestPdfAVeraPdf);
end;

end.
