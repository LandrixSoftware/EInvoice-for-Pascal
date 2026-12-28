{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ Tests for LandrixEInvoiceMapCII against the golden files of
  XRechnung-for-Delphi (tests/data/local/golden/, git-ignored):
  - Golden write: every CII scenario of LandrixEInvoiceExampleScenarios is
    mapped, written and compared with its golden file;
  - Golden read: every CII golden file is read, mapped to the invoice model,
    mapped back with the specification of its identifier, written and
    compared with itself; nothing may be reported as not mapped.
  Both are skipped when the local folders are missing. }

unit LandrixEInvoiceTestMapCII;

{$I LandrixEInvoice.inc}

interface

uses
  LandrixEInvoiceInvoice;

procedure Register;

{ Fills an invoice with every field added after the field comparison
  against the Factur-X 1.09.2 table; used by the CII and UBL tests. }
procedure FillPhase2(AInvoice: TLandrixInvoice);

implementation

uses
  SysUtils,
  Classes,
  LandrixXmlBase,
  LandrixXmlReader,
  LandrixXmlWriter,
  LandrixEInvoiceTypes,
  LandrixEInvoiceDiagnostics,
  LandrixEInvoiceCodes,
  LandrixEInvoiceSpecs,
  LandrixEInvoiceCII,
  LandrixEInvoiceCIIReader,
  LandrixEInvoiceCIIWriter,
  LandrixEInvoiceMapCII,
  LandrixEInvoiceTestFramework,
  LandrixEInvoiceTestXmlCompare,
  LandrixEInvoiceExampleScenarios,
  LandrixEInvoiceTestGolden;

function LocalDir(const AName: string): string;
begin
  Result := RepositoryRoot + 'tests' + PathDelim + 'data' + PathDelim + 'local' + PathDelim +
    AName + PathDelim;
end;

function LoadFile(const FileName: string): TLandrixXmlUtf8;
var
  S: TFileStream;
begin
  Result := '';
  S := TFileStream.Create(FileName, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Result, Integer(S.Size));
    if S.Size > 0 then
      S.ReadBuffer(PAnsiChar(Result)^, Integer(S.Size));
  finally
    S.Free;
  end;
end;

function WriteCII(ACII: TLandrixCIIInvoice): TLandrixXmlUtf8;
var
  W: TLandrixXmlWriter;
begin
  W := TLandrixXmlWriter.Create;
  try
    W.Indent := True;
    LandrixEInvoiceWriteCII(ACII, W, nil);
    W.EndDocument;
    Result := W.AsUtf8;
  finally
    W.Free;
  end;
end;

function ReadCII(const AXml: TLandrixXmlUtf8; ADiagnostics: TLandrixEInvoiceDiagnostics): TLandrixCIIInvoice;
var
  R: TLandrixXmlReader;
begin
  R := TLandrixXmlReader.Create;
  try
    R.LoadFromUtf8(AXml);
    Result := LandrixEInvoiceReadCII(R, ADiagnostics);
  finally
    R.Free;
  end;
end;

{ Diagnostics of the given kinds, one per line. }
function DiagnosticsOf(D: TLandrixEInvoiceDiagnostics; AKinds: array of TLandrixEInvoiceDiagnosticKind): string;
var
  I: TLandrixEInvoiceListIndex;
  J: Integer;
begin
  Result := '';
  for I := 0 to D.Count - 1 do
    for J := 0 to Integer(High(AKinds)) do
      if D[I].Kind = AKinds[J] then
        Result := Result + '    ' + string(LandrixEInvoiceDiagnosticKindToStr(D[I].Kind)) + ' ' +
          string(D[I].Path) + ': ' + string(D[I].Message) + #13#10;
end;

type
  PGoldenState = ^TGoldenState;
  TGoldenState = record
    Dir: string;
    Files: Integer;
    Failed: Integer;
  end;

procedure GoldenSink(AInvoice: TLandrixInvoice; const ATarget: TLandrixEInvoiceTarget;
  const AFileName: string; AData: Pointer);
var
  State: PGoldenState;
  Spec: TLandrixEInvoiceSpec;
  CII: TLandrixCIIInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Written: TLandrixXmlUtf8;
  Diff, Errors: string;
begin
  State := PGoldenState(AData);
  if not LandrixEInvoiceFindSpec(ATarget, Spec) or (Spec.Target.Syntax <> esy_CII) then
    Exit;
  Inc(State^.Files);
  D := TLandrixEInvoiceDiagnostics.Create;
  try
    CII := LandrixEInvoiceInvoiceToCII(AInvoice, Spec, D);
    try
      Written := WriteCII(CII);
    finally
      CII.Free;
    end;
    Errors := DiagnosticsOf(D, [edk_ConversionFailed, edk_MissingElement, edk_NotAllowed]);
    if not XmlEquivalent(LoadFile(State^.Dir + AFileName), GoldenView(AFileName, Written), Diff) then
    begin
      Inc(State^.Failed);
      WriteLn('  ', AFileName, ': ', Diff);
      if Errors <> '' then
        Write(Errors);
    end
    else if D.HasErrors then
    begin
      { the golden files are valid: an error means a rule is too strict }
      Inc(State^.Failed);
      WriteLn('  ', AFileName, ': errors reported');
      Write(Errors);
    end;
  finally
    D.Free;
  end;
end;

procedure TestGoldenWrite;
var
  State: TGoldenState;
begin
  State.Dir := LocalDir('golden');
  if not DirectoryExists(State.Dir) then
  begin
    Skip('no local golden files');
    Exit;
  end;
  State.Files := 0;
  State.Failed := 0;
  RunAllScenarios(GoldenSink, @State, ScenarioAttachmentDir);
  CheckEquals(82, State.Files, 'CII outputs');
  CheckEquals(0, State.Failed, IntToStr(State.Files) + ' CII outputs, differences to the golden files');
end;

function IsCIIFile(const AName: string): Boolean;
begin
  Result := (Pos('-cii', AName) > 0);
end;

procedure TestGoldenRead;
var
  Dir: string;
  SR: TSearchRec;
  Xml, Written: TLandrixXmlUtf8;
  CII, Back: TLandrixCIIInvoice;
  Invoice: TLandrixInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Spec: TLandrixEInvoiceSpec;
  UsesExtension: Boolean;
  Diff, Lost: string;
  Files, Failed: Integer;
begin
  Dir := LocalDir('golden');
  if not DirectoryExists(Dir) then
  begin
    Skip('no local golden files in ' + Dir);
    Exit;
  end;
  Files := 0;
  Failed := 0;
  if FindFirst(Dir + '*.xml', faAnyFile, SR) = 0 then
  try
    repeat
      if not IsCIIFile(SR.Name) then
        Continue;
      Inc(Files);
      Xml := LoadFile(Dir + SR.Name);
      D := TLandrixEInvoiceDiagnostics.Create;
      Invoice := TLandrixInvoice.Create;
      try
        CII := ReadCII(Xml, D);
        try
          LandrixEInvoiceCIIToInvoice(CII, Invoice, D);
          if not LandrixEInvoiceDetectSpec('CrossIndustryInvoice',
            CII.ExchangedDocumentContext.GuidelineSpecifiedDocumentContextParameter.ID.Value, Spec, UsesExtension) then
          begin
            Inc(Failed);
            WriteLn('  ', SR.Name, ': specification not detected');
            Continue;
          end;
        finally
          CII.Free;
        end;
        Back := LandrixEInvoiceInvoiceToCII(Invoice, Spec, D);
        try
          Written := WriteCII(Back);
        finally
          Back.Free;
        end;
        Lost := DiagnosticsOf(D, [edk_NotMapped, edk_ConversionFailed, edk_UnknownElement, edk_NotAllowed]);
        if not XmlEquivalent(Xml, Written, Diff) then
        begin
          Inc(Failed);
          WriteLn('  ', SR.Name, ': ', Diff);
        end
        else if Lost <> '' then
        begin
          Inc(Failed);
          WriteLn('  ', SR.Name, ':');
          Write(Lost);
        end;
      finally
        Invoice.Free;
        D.Free;
      end;
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;
  CheckEquals(82, Files, 'CII golden files');
  CheckEquals(0, Failed, IntToStr(Files) + ' CII golden files, failed read round trips');
end;

const
  Ns =
    'xmlns:rsm="urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100" ' +
    'xmlns:ram="urn:un:unece:uncefact:data:standard:ReusableAggregateBusinessInformationEntity:100" ' +
    'xmlns:udt="urn:un:unece:uncefact:data:standard:UnqualifiedDataType:100"';

  { an EN16931 invoice with content the invoice model cannot hold, an
    unknown unit, an invalid amount and an unknown type code }
  Unusual =
    '<rsm:CrossIndustryInvoice ' + Ns + '>' +
    '<rsm:ExchangedDocumentContext><ram:GuidelineSpecifiedDocumentContextParameter>' +
    '<ram:ID>urn:cen.eu:en16931:2017</ram:ID></ram:GuidelineSpecifiedDocumentContextParameter>' +
    '</rsm:ExchangedDocumentContext>' +
    '<rsm:ExchangedDocument><ram:ID>R-1</ram:ID><ram:Name>Doc name</ram:Name><ram:TypeCode>999</ram:TypeCode>' +
    '<ram:IssueDateTime><udt:DateTimeString format="102">20261018</udt:DateTimeString></ram:IssueDateTime>' +
    '</rsm:ExchangedDocument>' +
    '<rsm:SupplyChainTradeTransaction>' +
    '<ram:IncludedSupplyChainTradeLineItem>' +
    '<ram:AssociatedDocumentLineDocument><ram:LineID>1</ram:LineID></ram:AssociatedDocumentLineDocument>' +
    '<ram:SpecifiedTradeProduct><ram:SellerAssignedID schemeID="X">A1</ram:SellerAssignedID>' +
    '<ram:Name>Item</ram:Name><ram:BrandName>Brand</ram:BrandName></ram:SpecifiedTradeProduct>' +
    '<ram:SpecifiedLineTradeAgreement><ram:NetPriceProductTradePrice><ram:ChargeAmount>10</ram:ChargeAmount>' +
    '</ram:NetPriceProductTradePrice></ram:SpecifiedLineTradeAgreement>' +
    '<ram:SpecifiedLineTradeDelivery><ram:BilledQuantity unitCode="QQQ">1</ram:BilledQuantity>' +
    '</ram:SpecifiedLineTradeDelivery>' +
    '<ram:SpecifiedLineTradeSettlement><ram:SpecifiedTradeSettlementLineMonetarySummation>' +
    '<ram:LineTotalAmount>1,00</ram:LineTotalAmount></ram:SpecifiedTradeSettlementLineMonetarySummation>' +
    '</ram:SpecifiedLineTradeSettlement>' +
    '</ram:IncludedSupplyChainTradeLineItem>' +
    '<ram:ApplicableHeaderTradeAgreement><ram:SellerTradeParty><ram:Name>S</ram:Name></ram:SellerTradeParty>' +
    '<ram:BuyerTradeParty><ram:Name>B</ram:Name><ram:Description>buyer note</ram:Description></ram:BuyerTradeParty>' +
    '</ram:ApplicableHeaderTradeAgreement>' +
    '<ram:ApplicableHeaderTradeDelivery/>' +
    '<ram:ApplicableHeaderTradeSettlement><ram:InvoiceCurrencyCode>EUR</ram:InvoiceCurrencyCode>' +
    '<ram:SpecifiedTradeSettlementHeaderMonetarySummation><ram:DuePayableAmount>10.00</ram:DuePayableAmount>' +
    '</ram:SpecifiedTradeSettlementHeaderMonetarySummation></ram:ApplicableHeaderTradeSettlement>' +
    '</rsm:SupplyChainTradeTransaction></rsm:CrossIndustryInvoice>';

function CountKind(D: TLandrixEInvoiceDiagnostics; AKind: TLandrixEInvoiceDiagnosticKind;
  const APathEnd: string): Integer;
var
  I: TLandrixEInvoiceListIndex;
  Path: string;
begin
  Result := 0;
  for I := 0 to D.Count - 1 do
  begin
    Path := string(D[I].Path);
    if (D[I].Kind = AKind) and (Copy(Path, Length(Path) - Length(APathEnd) + 1, Length(APathEnd)) = APathEnd) then
      Inc(Result);
  end;
end;

procedure TestReadReports;
var
  CII: TLandrixCIIInvoice;
  Invoice: TLandrixInvoice;
  D: TLandrixEInvoiceDiagnostics;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  Invoice := TLandrixInvoice.Create;
  try
    CII := ReadCII(Unusual, D);
    try
      LandrixEInvoiceCIIToInvoice(CII, Invoice, D);
    finally
      CII.Free;
    end;
    CheckEquals(0, CountKind(D, edk_NotMapped, '/rsm:ExchangedDocument/ram:Name'), 'document name mapped');
    CheckEqualsInvoiceStr('Doc name', Invoice.DocumentName, 'document name (BT-X-2)');
    CheckEquals(1, CountKind(D, edk_NotMapped, '/ram:SpecifiedTradeProduct/ram:BrandName'), 'brand name not mapped');
    CheckEquals(1, CountKind(D, edk_NotMapped, '/ram:SellerAssignedID/@schemeID'), 'identifier scheme not mapped');
    CheckEquals(1, CountKind(D, edk_NotMapped, '/ram:BuyerTradeParty/ram:Description'), 'buyer description not mapped');
    CheckEquals(1, CountKind(D, edk_UnknownCode, '/ram:BilledQuantity/@unitCode'), 'unknown unit');
    CheckEquals(1, CountKind(D, edk_UnknownCode, '/ram:TypeCode'), 'unknown type code');
    CheckEquals(1, CountKind(D, edk_ConversionFailed, '/ram:LineTotalAmount'), 'invalid amount');
    Check(D.HasErrors, 'conversion failure is an error');
    CheckEqualsInvoiceStr('QQQ', Invoice.InvoiceLines[0].UnitCodeOther, 'unit kept in UnitCodeOther');
    Check(Invoice.InvoiceLines[0].UnitCode = iuc_None, 'unit enumeration not set');
    CheckEqualsInvoiceStr('999', Invoice.InvoiceTypeCodeOther, 'type code kept');
    Check(Invoice.InvoiceLines[0].LineAmount = 0, 'invalid amount gives 0');
    CheckEqualsInvoiceStr('A1', Invoice.InvoiceLines[0].SellersItemIdentification, 'value taken');
  finally
    Invoice.Free;
    D.Free;
  end;
end;

procedure TestWriteRules;
var
  Invoice: TLandrixInvoice;
  Line: TLandrixInvoiceLine;
  CII: TLandrixCIIInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Spec: TLandrixEInvoiceSpec;
  Xml: string;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  Invoice := TLandrixInvoice.Create;
  try
    Invoice.InvoiceNumber := 'R-1';
    Invoice.InvoiceTypeCodeOther := '999';
    Line := Invoice.InvoiceLines.AddInvoiceLine;
    Line.ID := '1';
    Line.UnitCodeOther := 'QQQ';
    Line.SubInvoiceLines.AddInvoiceLine.ID := '1.1';
    Line.SubInvoiceLines[0].DeliveryNoteNumber := 'LS-1';
    { the group line is left out below EXTENDED: the sub line carries what is checked }
    Line.SubInvoiceLines[0].UnitCodeOther := 'QQQ';
    { CII D16B of the KoSIT scenario EN16931 allows one preceding invoice }
    Invoice.PrecedingInvoiceReferences.AddPrecedingInvoiceReference.ID := 'RE-A';
    Invoice.PrecedingInvoiceReferences.AddPrecedingInvoiceReference.ID := 'RE-B';
    Check(LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.FacturX('1.10', epr_EN16931), Spec), 'spec');
    CII := LandrixEInvoiceInvoiceToCII(Invoice, Spec, D);
    try
      Xml := LandrixXmlUtf8ToString(WriteCII(CII));
    finally
      CII.Free;
    end;
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:SpecifiedLineTradeDelivery'), 'line delivery not allowed');
    { below EXTENDED the sub line is written flat in place of its group }
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:IncludedSupplyChainTradeLineItem'), 'sub lines written flat');
    Check(Pos('LS-1', Xml) = 0, 'delivery note left out');
    Check(Pos('<ram:LineID>1.1</ram:LineID>', Xml) > 0, 'sub line written as a line');
    Check(Pos('<ram:LineID>1</ram:LineID>', Xml) = 0, 'group line left out');
    Check(Pos('unitCode="QQQ"', Xml) > 0, 'other unit written');
    Check(Pos('<ram:TypeCode>999</ram:TypeCode>', Xml) > 0, 'other type code written');
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:InvoiceReferencedDocument'), 'second preceding invoice left out');
    Check((Pos('RE-A', Xml) > 0) and (Pos('RE-B', Xml) = 0), 'first preceding invoice written');
    D.Clear;
    Check(LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.FacturX('1.10', epr_Extended), Spec), 'spec');
    CII := LandrixEInvoiceInvoiceToCII(Invoice, Spec, D);
    try
      Xml := LandrixXmlUtf8ToString(WriteCII(CII));
    finally
      CII.Free;
    end;
    CheckEquals(0, D.CountOf(edk_NotAllowed), 'EXTENDED allows both');
    Check(Pos('<ram:ParentLineID>1</ram:ParentLineID>', Xml) > 0, 'sub line with parent');
    Check(Pos('LS-1', Xml) > 0, 'delivery note written');
    Check((Pos('RE-A', Xml) > 0) and (Pos('RE-B', Xml) > 0), 'EXTENDED writes both preceding invoices');
  finally
    Invoice.Free;
    D.Free;
  end;
end;

{ EXTENDED with one cash discount and nothing else: the single payment
  term carries discount terms and must not be read as the XRechnung form. }
procedure TestDiscountOnlyRoundTrip;
var
  Invoice, Back: TLandrixInvoice;
  CII: TLandrixCIIInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Spec: TLandrixEInvoiceSpec;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  Invoice := TLandrixInvoice.Create;
  Back := TLandrixInvoice.Create;
  try
    Invoice.InvoiceIssueDate := EncodeDate(2026, 10, 18);
    Invoice.PaymentTermsType := iptt_CashDiscount1;
    Invoice.PaymentTermCashDiscount1Days := 10;
    Invoice.PaymentTermCashDiscount1Percent := 2;
    Check(LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.FacturX('1.10', epr_Extended), Spec), 'spec');
    CII := LandrixEInvoiceInvoiceToCII(Invoice, Spec, D);
    try
      LandrixEInvoiceCIIToInvoice(CII, Back, D);
    finally
      CII.Free;
    end;
    Check(Back.PaymentTermsType = iptt_CashDiscount1, 'cash discount read back');
    CheckEquals(10, Back.PaymentTermCashDiscount1Days, 'days');
    Check(Back.PaymentTermCashDiscount1Percent = 2, 'percent');
    Check(Back.InvoiceDueDate = 0, 'no due date invented');
    CheckEquals(0, D.CountOf(edk_NotMapped), 'nothing lost: ' + string(D.ToText));
  finally
    Back.Free;
    Invoice.Free;
    D.Free;
  end;
end;

{ BT-110 is written in the invoice currency; a differing VAT accounting
  currency needs BT-111: an error without it, a second total with it. }
procedure TestTaxCurrency;
var
  Invoice: TLandrixInvoice;
  CII: TLandrixCIIInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Spec: TLandrixEInvoiceSpec;
  Xml: string;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  Invoice := TLandrixInvoice.Create;
  try
    Invoice.InvoiceCurrencyCode := 'EUR';
    Invoice.TaxCurrencyCode := 'SEK';
    Check(LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.FacturX('1.10', epr_EN16931), Spec), 'spec');
    CII := LandrixEInvoiceInvoiceToCII(Invoice, Spec, D);
    try
      Xml := LandrixXmlUtf8ToString(WriteCII(CII));
    finally
      CII.Free;
    end;
    Check(Pos('<ram:TaxCurrencyCode>SEK', Xml) > 0, 'BT-6 written');
    Check(Pos('currencyID="EUR"', Xml) > 0, 'BT-110 in the invoice currency');
    CheckEquals(1, CountKind(D, edk_MissingElement, '/ram:TaxTotalAmount'), 'BT-111 missing');
    D.Clear;
    Invoice.TaxAmountTotalInTaxCurrency.SetValue(1.5);
    CII := LandrixEInvoiceInvoiceToCII(Invoice, Spec, D);
    try
      Xml := LandrixXmlUtf8ToString(WriteCII(CII));
    finally
      CII.Free;
    end;
    Check(Pos('<ram:TaxTotalAmount currencyID="SEK">1.50</ram:TaxTotalAmount>', Xml) > 0, 'BT-111 written');
    Check(not D.HasErrors, 'no error with BT-111: ' + string(D.ToText));
    D.Clear;
    Invoice.TaxCurrencyCode := 'EUR';
    CII := LandrixEInvoiceInvoiceToCII(Invoice, Spec, D);
    CII.Free;
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:TaxTotalAmount'), 'BT-111 without differing BT-6 left out');
  finally
    Invoice.Free;
    D.Free;
  end;
end;

procedure FillPhase2(AInvoice: TLandrixInvoice);
var
  Line: TLandrixInvoiceLine;
  Attachment: TLandrixInvoiceAttachment;
  Subtotal: TLandrixInvoiceTaxAmount;
  Allowance: TLandrixInvoiceAllowanceCharge;
begin
  AInvoice.InvoiceNumber := 'R-2';
  AInvoice.InvoiceTypeCode := itc_CommercialInvoice;
  AInvoice.InvoiceIssueDate := EncodeDate(2026, 10, 19);
  AInvoice.InvoiceCurrencyCode := 'EUR';
  AInvoice.TaxCurrencyCode := 'SEK';
  AInvoice.TaxAmountTotal := 19;
  AInvoice.TaxAmountTotalInTaxCurrency.SetValue(215.5);
  AInvoice.TestIndicator.SetValue(True);
  AInvoice.DocumentName := 'RECHNUNG';
  AInvoice.TaxPointDate.SetValue(EncodeDate(2026, 10, 1));
  AInvoice.SellerOrderReference := 'SO-1';
  AInvoice.SellerOrderReferenceDate.SetValue(EncodeDate(2026, 9, 1));
  AInvoice.PurchaseOrderReference := 'PO-1';
  AInvoice.PurchaseOrderReferenceDate.SetValue(EncodeDate(2026, 9, 2));
  AInvoice.AccountingSupplierParty.RegistrationName := 'Seller';
  AInvoice.AccountingSupplierParty.CompanyID := 'HRB 1';
  AInvoice.AccountingSupplierParty.CompanyIDSchemeID := '0002';
  AInvoice.AccountingSupplierParty.ContactName := 'Ms Seller';
  AInvoice.AccountingCustomerParty.RegistrationName := 'Buyer';
  AInvoice.AccountingCustomerParty.ContactDepartment := 'Purchasing';
  AInvoice.DeliveryInformation.LocationIdentifier := 'LOC-7';
  AInvoice.DeliveryInformation.LocationIdentifierSchemeID := '';
  AInvoice.DeliveryInformation.ContactName := 'Gate';
  AInvoice.DeliveryInformation.ContactTelephone := '+49 1';
  AInvoice.DeliveryInformation.ContactElectronicMail := 'gate@example.com';
  AInvoice.PayeeParty.Name := 'Payee';
  AInvoice.PayeeParty.Identifier := '4000001000005';
  AInvoice.PayeeParty.IdentifierSchemeID := '0088';
  AInvoice.PayeeParty.CompanyID := 'HRB 2';
  AInvoice.PayeeParty.CompanyIDSchemeID := '0002';
  AInvoice.PayeeParty.Address.City := 'Payee City';
  AInvoice.PayeeParty.Address.CountryCode := 'DE';
  AInvoice.TaxRepresentativeParty.Name := 'Representative';
  AInvoice.TaxRepresentativeParty.VATCompanyID := 'DE123456789';
  AInvoice.TaxRepresentativeParty.Address.City := 'Rep City';
  AInvoice.TaxRepresentativeParty.Address.CountryCode := 'DE';
  AInvoice.TaxRepresentativeParty.ContactName := 'Mr Rep';
  AInvoice.InvoiceeParty.Name := 'Invoicee';
  AInvoice.InvoiceeParty.Address.CountryCode := 'DE';
  AInvoice.PaymentTermsType := iptt_CashDiscount1;
  AInvoice.PaymentTermNetNote := 'Net 30 days';
  AInvoice.PaymentTermCashDiscount1Days := 10;
  AInvoice.PaymentTermCashDiscount1Percent := 2;
  AInvoice.PaymentTermCashDiscount1Note := '2 % within 10 days';
  Attachment := AInvoice.Attachments.AddAttachment(iat_application_None);
  Attachment.TypeCode := iatc_130;
  Attachment.ID := 'OBJ-1';
  Attachment.SchemeID := 'AAG';
  Subtotal := AInvoice.TaxAmountSubtotals.AddTaxAmount;
  Subtotal.TaxableAmount := 100;
  Subtotal.TaxAmount := 19;
  Subtotal.TaxPercent := 19;
  Subtotal.TaxCategory := idtfcc_S_StandardRate;
  Subtotal := AInvoice.TaxAmountSubtotals.AddTaxAmount;
  Subtotal.TaxableAmount := 0;
  Subtotal.TaxAmount := 0;
  Subtotal.TaxPercent := 7;
  Subtotal.TaxCategory := idtfcc_S_StandardRate;
  { BT-173/BT-174: EXTENDED only }
  Allowance := AInvoice.AllowanceCharges.AddAllowanceCharge;
  Allowance.Amount := 5;
  Allowance.Reason := 'Exempt discount';
  Allowance.TaxCategory := idtfcc_E_ExemptFromTax;
  Allowance.TaxExemptionReason := 'Exempt under article 132';
  Allowance.TaxExemptionReasonCode := 'VATEX-EU-132';
  Line := AInvoice.InvoiceLines.AddInvoiceLine;
  Line.ID := '1';
  Line.Name := 'Item';
  Line.Quantity := 1;
  Line.UnitCode := iuc_piece;
  Line.NetPriceAmount := 100;
  Line.LineAmount := 100;
  Line.TaxPercent := 19;
  Line.TaxCategory := idtfcc_S_StandardRate;
  Line.StandardItemIdentifier := '123456789';
  Line.StandardItemIdentifierSchemeID := '0088';
  Line.OrderLineReference := '10';
  Line.OrderNumber := 'PO-1';
  Line.OrderDate.SetValue(EncodeDate(2026, 9, 2));
end;

function Occurrences(const APattern, AText: string): Integer;
var
  P: Integer;
  Remaining: string;
begin
  Result := 0;
  Remaining := AText;
  P := Pos(APattern, Remaining);
  while P > 0 do
  begin
    Inc(Result);
    Remaining := Copy(Remaining, P + Length(APattern), Length(Remaining));
    P := Pos(APattern, Remaining);
  end;
end;

function MapToCIIXml(AInvoice: TLandrixInvoice; const ATarget: TLandrixEInvoiceTarget;
  ADiagnostics: TLandrixEInvoiceDiagnostics; ABack: TLandrixInvoice): string;
var
  Spec: TLandrixEInvoiceSpec;
  CII: TLandrixCIIInvoice;
  Xml: TLandrixXmlUtf8;
begin
  Check(LandrixEInvoiceFindSpec(ATarget, Spec), 'spec');
  CII := LandrixEInvoiceInvoiceToCII(AInvoice, Spec, ADiagnostics);
  try
    Xml := WriteCII(CII);
  finally
    CII.Free;
  end;
  Result := LandrixXmlUtf8ToString(Xml);
  if ABack <> nil then
  begin
    CII := ReadCII(Xml, ADiagnostics);
    try
      LandrixEInvoiceCIIToInvoice(CII, ABack, ADiagnostics);
    finally
      CII.Free;
    end;
  end;
end;

{ EXTENDED holds every field of FillPhase2: write, read back, nothing lost. }
procedure TestPhase2Extended;
var
  Invoice, Back: TLandrixInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Xml: string;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  Invoice := TLandrixInvoice.Create;
  Back := TLandrixInvoice.Create;
  try
    FillPhase2(Invoice);
    Xml := MapToCIIXml(Invoice, TLandrixEInvoiceTargets.FacturX('1.10', epr_Extended), D, Back);
    CheckEquals(0, D.CountOf(edk_NotAllowed), 'nothing left out: ' + string(D.ToText));
    CheckEquals(0, D.CountOf(edk_NotMapped), 'nothing lost: ' + string(D.ToText));
    Check(not D.HasErrors, 'no errors: ' + string(D.ToText));
    CheckEquals(1, Occurrences('<ram:TaxPointDate>', Xml), 'BT-7 once (CII-SR-461)');
    Check(Pos('<ram:ID>LOC-7</ram:ID>', Xml) > 0, 'BT-71 without scheme as ram:ID');
    Check(Pos('currencyID="SEK">215.50<', Xml) > 0, 'BT-111 in SEK');
    Check(Back.TestIndicator.HasValue and Back.TestIndicator.Value, 'BT-X-1');
    CheckEqualsInvoiceStr('RECHNUNG', Back.DocumentName, 'BT-X-2');
    Check(Back.TaxPointDate.HasValue and (Back.TaxPointDate.Value = EncodeDate(2026, 10, 1)), 'BT-7');
    Check(Back.TaxAmountTotalInTaxCurrency.HasValue and (Back.TaxAmountTotalInTaxCurrency.Value = 215.5), 'BT-111');
    Check(Back.SellerOrderReferenceDate.Value = EncodeDate(2026, 9, 1), 'BT-X-146');
    Check(Back.PurchaseOrderReferenceDate.Value = EncodeDate(2026, 9, 2), 'BT-X-147');
    CheckEqualsInvoiceStr('0002', Back.AccountingSupplierParty.CompanyIDSchemeID, 'BT-30-1');
    CheckEqualsInvoiceStr('Purchasing', Back.AccountingCustomerParty.ContactDepartment, 'BT-56-0');
    CheckEqualsInvoiceStr('LOC-7', Back.DeliveryInformation.LocationIdentifier, 'BT-71');
    CheckEqualsInvoiceStr('', Back.DeliveryInformation.LocationIdentifierSchemeID, 'BT-71 without scheme');
    CheckEqualsInvoiceStr('Gate', Back.DeliveryInformation.ContactName, 'deliver to contact');
    CheckEqualsInvoiceStr('gate@example.com', Back.DeliveryInformation.ContactElectronicMail, 'deliver to email');
    CheckEqualsInvoiceStr('Payee', Back.PayeeParty.Name, 'BT-59');
    CheckEqualsInvoiceStr('4000001000005', Back.PayeeParty.Identifier, 'BT-60');
    CheckEqualsInvoiceStr('0088', Back.PayeeParty.IdentifierSchemeID, 'BT-60-1');
    CheckEqualsInvoiceStr('HRB 2', Back.PayeeParty.CompanyID, 'BT-61');
    CheckEqualsInvoiceStr('Payee City', Back.PayeeParty.Address.City, 'payee address (EXTENDED)');
    CheckEqualsInvoiceStr('DE123456789', Back.TaxRepresentativeParty.VATCompanyID, 'BT-63');
    CheckEqualsInvoiceStr('Rep City', Back.TaxRepresentativeParty.Address.City, 'BG-12');
    CheckEqualsInvoiceStr('Mr Rep', Back.TaxRepresentativeParty.ContactName, 'tax representative contact');
    CheckEqualsInvoiceStr('Invoicee', Back.InvoiceeParty.Name, 'invoicee');
    Check(Back.PaymentTermsType = iptt_CashDiscount1, 'cash discount');
    CheckEqualsInvoiceStr('2 % within 10 days', Back.PaymentTermCashDiscount1Note, 'text of the discount level');
    CheckEqualsInvoiceStr('Net 30 days', Back.PaymentTermNetNote, 'net note');
    CheckEqualsInvoiceStr('AAG', Back.Attachments[0].SchemeID, 'BT-18-1');
    CheckEqualsInvoiceStr('123456789', Back.InvoiceLines[0].StandardItemIdentifier, 'BT-157');
    CheckEqualsInvoiceStr('0088', Back.InvoiceLines[0].StandardItemIdentifierSchemeID, 'BT-157-1');
    CheckEqualsInvoiceStr('', Back.InvoiceLines[0].GlobalID_EAN_GTIN, 'no GTIN for scheme 0088');
    Check(Back.InvoiceLines[0].OrderDate.Value = EncodeDate(2026, 9, 2), 'BT-X-22');
    Check(Pos('<ram:ExemptionReason>Exempt under article 132</ram:ExemptionReason>', Xml) > 0, 'BT-173 written');
    CheckEqualsInvoiceStr('Exempt under article 132', Back.AllowanceCharges[0].TaxExemptionReason, 'BT-173');
    CheckEqualsInvoiceStr('VATEX-EU-132', Back.AllowanceCharges[0].TaxExemptionReasonCode, 'BT-174');
  finally
    Back.Free;
    Invoice.Free;
    D.Free;
  end;
end;

{ EN 16931 writes the EN 16931 part and reports every EXTENDED-only field. }
procedure TestPhase2EN16931;
var
  Invoice: TLandrixInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Xml: string;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  Invoice := TLandrixInvoice.Create;
  try
    FillPhase2(Invoice);
    Xml := MapToCIIXml(Invoice, TLandrixEInvoiceTargets.FacturX('1.10', epr_EN16931), D, nil);
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:TestIndicator'), 'BT-X-1 left out');
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/rsm:ExchangedDocument/ram:Name'), 'BT-X-2 left out');
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:ApplicableHeaderTradeAgreement'), 'order dates left out');
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:BuyerOrderReferencedDocument/ram:FormattedIssueDateTime'),
      'line order date left out');
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:ShipToTradeParty/ram:DefinedTradeContact'),
      'deliver to contact left out');
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:InvoiceeTradeParty'), 'invoicee left out');
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:PayeeTradeParty'), 'payee address left out');
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:SellerTaxRepresentativeTradeParty'),
      'tax representative contact left out');
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:SpecifiedTradePaymentTerms/ram:Description'),
      'text of the discount level left out');
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:SpecifiedTradeAllowanceCharge/ram:CategoryTradeTax'),
      'exemption reason of the allowance left out');
    Check(Pos('VATEX-EU-132', Xml) = 0, 'no BT-174');
    Check(Pos('RECHNUNG', Xml) = 0, 'no document name');
    Check(Pos('Invoicee', Xml) = 0, 'no invoicee');
    Check(Pos('Payee City', Xml) = 0, 'no payee address');
    Check(Pos('<ram:Name>Payee</ram:Name>', Xml) > 0, 'payee name written');
    Check(Pos('<ram:GlobalID schemeID="0088">4000001000005</ram:GlobalID>', Xml) > 0, 'payee identifier written');
    Check(Pos('Rep City', Xml) > 0, 'tax representative address written');
    Check(Pos('DE123456789', Xml) > 0, 'tax representative VAT identifier written');
    Check(Pos('Mr Rep', Xml) = 0, 'no tax representative contact');
    Check(Pos('<ram:DepartmentName>Purchasing</ram:DepartmentName>', Xml) > 0, 'BT-56-0 written');
    Check(Pos('<ram:ID schemeID="0002">HRB 1</ram:ID>', Xml) > 0, 'BT-30-1 written');
    Check(Pos('<ram:ReferenceTypeCode>AAG</ram:ReferenceTypeCode>', Xml) > 0, 'BT-18-1 written');
    Check(Pos('<udt:DateString format="102">20261001</udt:DateString>', Xml) > 0, 'BT-7 written');
    Check(Pos('<ram:GlobalID schemeID="0088">123456789</ram:GlobalID>', Xml) > 0, 'BT-157 written');
    Check(not D.HasErrors, 'no errors: ' + string(D.ToText));
    D.Clear;
    Invoice.AccountingSupplierParty.ContactDepartment := 'Accounts';
    Xml := MapToCIIXml(Invoice, TLandrixEInvoiceTargets.FacturX('1.10', epr_EN16931), D, nil);
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:SellerTradeParty/ram:DefinedTradeContact/ram:DepartmentName'),
      'department besides a person name left out (CII-SR-465)');
    Check(Pos('Accounts', Xml) = 0, 'department not written');
    { Factur-X 1.10 EXTENDED has no CII-SR-465/466 }
    D.Clear;
    Xml := MapToCIIXml(Invoice, TLandrixEInvoiceTargets.FacturX('1.10', epr_Extended), D, nil);
    CheckEquals(0, CountKind(D, edk_NotAllowed, '/ram:SellerTradeParty/ram:DefinedTradeContact/ram:DepartmentName'),
      'EXTENDED: department besides a person name');
    Check(Pos('<ram:DepartmentName>Accounts</ram:DepartmentName>', Xml) > 0, 'EXTENDED: department written');
  finally
    Invoice.Free;
    D.Free;
  end;
end;

{ Factur-X terms in the order discount, then net: the net term keeps the
  discount, the discount keeps its text. }
procedure TestPaymentTermsOrder;
const
  Xml =
    '<rsm:CrossIndustryInvoice ' + Ns + '>' +
    '<rsm:ExchangedDocumentContext><ram:GuidelineSpecifiedDocumentContextParameter>' +
    '<ram:ID>urn:cen.eu:en16931:2017#conformant#urn:factur-x.eu:1p0:extended</ram:ID>' +
    '</ram:GuidelineSpecifiedDocumentContextParameter></rsm:ExchangedDocumentContext>' +
    '<rsm:ExchangedDocument><ram:ID>R-1</ram:ID><ram:TypeCode>380</ram:TypeCode>' +
    '<ram:IssueDateTime><udt:DateTimeString format="102">20261019</udt:DateTimeString></ram:IssueDateTime>' +
    '</rsm:ExchangedDocument>' +
    '<rsm:SupplyChainTradeTransaction>' +
    '<ram:ApplicableHeaderTradeAgreement/><ram:ApplicableHeaderTradeDelivery/>' +
    '<ram:ApplicableHeaderTradeSettlement><ram:InvoiceCurrencyCode>EUR</ram:InvoiceCurrencyCode>' +
    '<ram:SpecifiedTradePaymentTerms><ram:Description>2 % until 29.10.</ram:Description>' +
    '<ram:ApplicableTradePaymentDiscountTerms><ram:BasisPeriodMeasure unitCode="DAY">10</ram:BasisPeriodMeasure>' +
    '<ram:CalculationPercent>2.00</ram:CalculationPercent></ram:ApplicableTradePaymentDiscountTerms>' +
    '</ram:SpecifiedTradePaymentTerms>' +
    '<ram:SpecifiedTradePaymentTerms><ram:Description>Net until 18.11.</ram:Description>' +
    '<ram:DueDateDateTime><udt:DateTimeString format="102">20261118</udt:DateTimeString></ram:DueDateDateTime>' +
    '</ram:SpecifiedTradePaymentTerms>' +
    '<ram:SpecifiedTradeSettlementHeaderMonetarySummation><ram:DuePayableAmount>0.00</ram:DuePayableAmount>' +
    '</ram:SpecifiedTradeSettlementHeaderMonetarySummation></ram:ApplicableHeaderTradeSettlement>' +
    '</rsm:SupplyChainTradeTransaction></rsm:CrossIndustryInvoice>';
var
  CII: TLandrixCIIInvoice;
  Invoice: TLandrixInvoice;
  D: TLandrixEInvoiceDiagnostics;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  Invoice := TLandrixInvoice.Create;
  try
    CII := ReadCII(Xml, D);
    try
      LandrixEInvoiceCIIToInvoice(CII, Invoice, D);
    finally
      CII.Free;
    end;
    Check(Invoice.PaymentTermsType = iptt_CashDiscount1, 'the net term keeps the discount');
    CheckEquals(10, Invoice.PaymentTermCashDiscount1Days, 'days');
    CheckEqualsInvoiceStr('2 % until 29.10.', Invoice.PaymentTermCashDiscount1Note, 'text of the discount level');
    CheckEqualsInvoiceStr('Net until 18.11.', Invoice.PaymentTermNetNote, 'net note');
    Check(Invoice.InvoiceDueDate = EncodeDate(2026, 11, 18), 'due date');
    CheckEquals(0, D.CountOf(edk_NotMapped), 'nothing lost: ' + string(D.ToText));
  finally
    Invoice.Free;
    D.Free;
  end;
end;

{ BT-23 of a new invoice in CII: the Peppol process for XRechnung, none for
  Factur-X; a value is written as it is. }
procedure TestProfileIDDefault;
const
  Peppol = 'urn:fdc:peppol.eu:2017:poacc:billing:01:1.0';
var
  Invoice: TLandrixInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Text: string;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  Invoice := TLandrixInvoice.Create;
  try
    FillPhase2(Invoice);
    Invoice.ProfileID := '';
    Text := MapToCIIXml(Invoice, TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII), D, nil);
    CheckEquals(1, Occurrences('<ram:BusinessProcessSpecifiedDocumentContextParameter>', Text),
      'XRechnung: business process written');
    CheckEquals(1, Occurrences(Peppol, Text), 'XRechnung: Peppol process');
    Text := MapToCIIXml(Invoice, TLandrixEInvoiceTargets.FacturX('1.10', epr_EN16931), D, nil);
    CheckEquals(0, Occurrences('BusinessProcessSpecifiedDocumentContextParameter', Text),
      'Factur-X: no business process');
    Invoice.ProfileID := 'urn:example:process';
    Text := MapToCIIXml(Invoice, TLandrixEInvoiceTargets.FacturX('1.10', epr_EN16931), D, nil);
    CheckEquals(1, Occurrences('urn:example:process', Text), 'Factur-X: value kept');
  finally
    Invoice.Free;
    D.Free;
  end;
end;

{ A header document reference without type code (as in the CEN examples) is
  no attachment and is reported; one with 916 stays BG-24. }
procedure TestReferenceWithoutTypeCode;
const
  Xml =
    '<rsm:CrossIndustryInvoice ' + Ns + '>' +
    '<rsm:ExchangedDocumentContext><ram:GuidelineSpecifiedDocumentContextParameter>' +
    '<ram:ID>urn:cen.eu:en16931:2017</ram:ID>' +
    '</ram:GuidelineSpecifiedDocumentContextParameter></rsm:ExchangedDocumentContext>' +
    '<rsm:ExchangedDocument><ram:ID>R-1</ram:ID><ram:TypeCode>380</ram:TypeCode>' +
    '<ram:IssueDateTime><udt:DateTimeString format="102">20261019</udt:DateTimeString></ram:IssueDateTime>' +
    '</rsm:ExchangedDocument>' +
    '<rsm:SupplyChainTradeTransaction>' +
    '<ram:ApplicableHeaderTradeAgreement>' +
    '<ram:AdditionalReferencedDocument><ram:IssuerAssignedID>Lot567</ram:IssuerAssignedID>' +
    '</ram:AdditionalReferencedDocument>' +
    '<ram:AdditionalReferencedDocument><ram:IssuerAssignedID>DOC-1</ram:IssuerAssignedID>' +
    '<ram:TypeCode>916</ram:TypeCode></ram:AdditionalReferencedDocument>' +
    '</ram:ApplicableHeaderTradeAgreement><ram:ApplicableHeaderTradeDelivery/>' +
    '<ram:ApplicableHeaderTradeSettlement><ram:InvoiceCurrencyCode>EUR</ram:InvoiceCurrencyCode>' +
    '<ram:SpecifiedTradeSettlementHeaderMonetarySummation><ram:DuePayableAmount>0.00</ram:DuePayableAmount>' +
    '</ram:SpecifiedTradeSettlementHeaderMonetarySummation></ram:ApplicableHeaderTradeSettlement>' +
    '</rsm:SupplyChainTradeTransaction></rsm:CrossIndustryInvoice>';
var
  CII: TLandrixCIIInvoice;
  Invoice: TLandrixInvoice;
  D: TLandrixEInvoiceDiagnostics;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  Invoice := TLandrixInvoice.Create;
  try
    CII := ReadCII(Xml, D);
    try
      LandrixEInvoiceCIIToInvoice(CII, Invoice, D);
      CheckEquals(2,
        Integer(CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.AdditionalReferencedDocument.Count),
        'both kept in the CII model');
    finally
      CII.Free;
    end;
    CheckEquals(1, Integer(Invoice.Attachments.Count), 'only the typed reference is an attachment');
    CheckEqualsInvoiceStr('DOC-1', Invoice.Attachments[0].ID, 'BG-24 kept');
    Check(Invoice.Attachments[0].TypeCode = iatc_916, 'type code 916');
    CheckEquals(1, CountKind(D, edk_NotMapped, '/ram:ApplicableHeaderTradeAgreement/ram:AdditionalReferencedDocument'),
      'untyped reference reported: ' + string(D.ToText));
    CheckEquals(1, D.CountOf(edk_NotMapped), 'nothing else lost: ' + string(D.ToText));
  finally
    Invoice.Free;
    D.Free;
  end;
end;

{ CII with the given payment terms, issued on AIssue (none when empty). }
function PaymentTermsXml(const AIssue, ATerms: string): string;
begin
  Result := '<rsm:CrossIndustryInvoice ' + Ns + '>' +
    '<rsm:ExchangedDocumentContext><ram:GuidelineSpecifiedDocumentContextParameter>' +
    '<ram:ID>urn:cen.eu:en16931:2017#conformant#urn:factur-x.eu:1p0:extended</ram:ID>' +
    '</ram:GuidelineSpecifiedDocumentContextParameter></rsm:ExchangedDocumentContext>' +
    '<rsm:ExchangedDocument><ram:ID>R-1</ram:ID><ram:TypeCode>380</ram:TypeCode>';
  if AIssue <> '' then
    Result := Result + '<ram:IssueDateTime><udt:DateTimeString format="102">' + AIssue +
      '</udt:DateTimeString></ram:IssueDateTime>';
  Result := Result + '</rsm:ExchangedDocument>' +
    '<rsm:SupplyChainTradeTransaction>' +
    '<ram:ApplicableHeaderTradeAgreement/><ram:ApplicableHeaderTradeDelivery/>' +
    '<ram:ApplicableHeaderTradeSettlement><ram:InvoiceCurrencyCode>EUR</ram:InvoiceCurrencyCode>' + ATerms +
    '<ram:SpecifiedTradeSettlementHeaderMonetarySummation><ram:DuePayableAmount>0.00</ram:DuePayableAmount>' +
    '</ram:SpecifiedTradeSettlementHeaderMonetarySummation></ram:ApplicableHeaderTradeSettlement>' +
    '</rsm:SupplyChainTradeTransaction></rsm:CrossIndustryInvoice>';
end;

{ A cash discount term with the period ABasis (none when empty) plus ADays
  in AUnit and the due date ADue. }
function DiscountTermXml(const ABasis, ADays, AUnit, ADue: string): string;
begin
  Result := '<ram:SpecifiedTradePaymentTerms><ram:Description>#SKONTO#TAGE=' + ADays + '#PROZENT=3#</ram:Description>' +
    '<ram:DueDateDateTime><udt:DateTimeString format="102">' + ADue + '</udt:DateTimeString></ram:DueDateDateTime>' +
    '<ram:ApplicableTradePaymentDiscountTerms>';
  if ABasis <> '' then
    Result := Result + '<ram:BasisDateTime><udt:DateTimeString format="102">' + ABasis +
      '</udt:DateTimeString></ram:BasisDateTime>';
  Result := Result + '<ram:BasisPeriodMeasure unitCode="' + AUnit + '">' + ADays + '</ram:BasisPeriodMeasure>' +
    '<ram:BasisAmount>100.00</ram:BasisAmount><ram:CalculationPercent>3</ram:CalculationPercent>' +
    '</ram:ApplicableTradePaymentDiscountTerms></ram:SpecifiedTradePaymentTerms>';
end;

function NetTermXml(const ADue: string): string;
begin
  Result := '<ram:SpecifiedTradePaymentTerms><ram:Description>Net</ram:Description>' +
    '<ram:DueDateDateTime><udt:DateTimeString format="102">' + ADue + '</udt:DateTimeString></ram:DueDateDateTime>' +
    '</ram:SpecifiedTradePaymentTerms>';
end;

{ A net payment term with only a description (ADescription) or only a due
  date (ADue), whichever is not empty. }
function NetTermPartXml(const ADescription, ADue: string): string;
begin
  Result := '<ram:SpecifiedTradePaymentTerms>';
  if ADescription <> '' then
    Result := Result + '<ram:Description>' + ADescription + '</ram:Description>';
  if ADue <> '' then
    Result := Result + '<ram:DueDateDateTime><udt:DateTimeString format="102">' + ADue +
      '</udt:DateTimeString></ram:DueDateDateTime>';
  Result := Result + '</ram:SpecifiedTradePaymentTerms>';
end;

{ Reads AXml into AInvoice (cleared first); D gets the diagnostics. }
procedure ReadInvoiceXml(const AXml: string; AInvoice: TLandrixInvoice; D: TLandrixEInvoiceDiagnostics);
var
  CII: TLandrixCIIInvoice;
begin
  AInvoice.Clear;
  D.Clear;
  CII := ReadCII(LandrixXmlStringToUtf8(AXml), D);
  try
    LandrixEInvoiceCIIToInvoice(CII, AInvoice, D);
  finally
    CII.Free;
  end;
end;

{ Two net payment terms (Factur-X EXTENDED): the due date of the second is
  kept when the first has none. }
procedure TestPaymentTermsSecondNetTerm;
var
  Invoice: TLandrixInvoice;
  D: TLandrixEInvoiceDiagnostics;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  Invoice := TLandrixInvoice.Create;
  try
    ReadInvoiceXml(PaymentTermsXml('20261111', NetTermPartXml('Zahlbar ohne Abzug', '') +
      NetTermPartXml('', '20261211')), Invoice, D);
    Check(Invoice.PaymentTermsType = iptt_Net, 'net terms');
    Check(Invoice.InvoiceDueDate = EncodeDate(2026, 12, 11), 'due date of the second term');
    CheckEqualsInvoiceStr('Zahlbar ohne Abzug', Invoice.PaymentTermNetNote, 'description of the first term');
    CheckEquals(0, D.CountOf(edk_NotMapped), 'nothing lost: ' + string(D.ToText));

    ReadInvoiceXml(PaymentTermsXml('20261111', NetTermPartXml('', '') + NetTermXml('20261211')), Invoice, D);
    Check(Invoice.InvoiceDueDate = EncodeDate(2026, 12, 11), 'due date after an empty term');
    CheckEqualsInvoiceStr('Net', Invoice.PaymentTermNetNote, 'description of the second term');
    CheckEquals(0, D.CountOf(edk_NotMapped), 'nothing lost after an empty term: ' + string(D.ToText));

    ReadInvoiceXml(PaymentTermsXml('20261111', NetTermPartXml('Zahlbar ohne Abzug', '') +
      NetTermXml('20261211')), Invoice, D);
    Check(Invoice.InvoiceDueDate = EncodeDate(2026, 12, 11), 'due date beside two descriptions');
    CheckEqualsInvoiceStr('Zahlbar ohne Abzug', Invoice.PaymentTermNetNote, 'the first description stays');
    CheckEquals(1, D.CountOf(edk_NotMapped), 'the second description is reported: ' + string(D.ToText));

    ReadInvoiceXml(PaymentTermsXml('20261111', NetTermXml('20261204') + NetTermXml('20261211')), Invoice, D);
    Check(Invoice.InvoiceDueDate = EncodeDate(2026, 12, 4), 'the first due date wins');
    CheckEquals(1, D.CountOf(edk_NotMapped), 'the second term is reported: ' + string(D.ToText));

    { a discount term first: the net due date wins over the fallback from
      the discount term, which is reported }
    ReadInvoiceXml(PaymentTermsXml('20261111', DiscountTermXml('20261111', '10', 'DAY', '20261231') +
      NetTermPartXml('Zahlbar ohne Abzug', '') + NetTermPartXml('', '20261211')), Invoice, D);
    Check(Invoice.PaymentTermsType = iptt_CashDiscount1, 'cash discount kept');
    Check(Invoice.InvoiceDueDate = EncodeDate(2026, 12, 11), 'net due date beside a discount term');
    CheckEquals(1, D.CountOf(edk_NotMapped), 'the discount due date is reported: ' + string(D.ToText));

    { not merged: a partial payment amount, a #SKONTO# text }
    ReadInvoiceXml(PaymentTermsXml('20261111', NetTermPartXml('Zahlbar ohne Abzug', '') +
      '<ram:SpecifiedTradePaymentTerms><ram:DueDateDateTime><udt:DateTimeString format="102">20261211' +
      '</udt:DateTimeString></ram:DueDateDateTime><ram:PartialPaymentAmount>50.00</ram:PartialPaymentAmount>' +
      '</ram:SpecifiedTradePaymentTerms>'), Invoice, D);
    Check(Invoice.InvoiceDueDate = 0, 'a partial payment date is no due date of the invoice');
    CheckEquals(1, D.CountOf(edk_NotMapped), 'the partial payment term is reported: ' + string(D.ToText));
    ReadInvoiceXml(PaymentTermsXml('20261111', NetTermPartXml('', '') +
      NetTermPartXml('#SKONTO#TAGE=10#PROZENT=2.00#', '20261211')), Invoice, D);
    Check(Invoice.InvoiceDueDate = 0, 'no due date from a #SKONTO# term');
    CheckEquals(1, D.CountOf(edk_NotMapped), 'the #SKONTO# term is reported: ' + string(D.ToText));
  finally
    Invoice.Free;
    D.Free;
  end;
end;

{ ZUGFeRD EXTENDED with a cash discount term that carries its own period
  (BasisDateTime + BasisPeriodMeasure) and a later due date: that due date
  is the net due date BT-9, kept on reading and after a round trip. A net
  term wins and the other date is reported once, in either order. Without
  a known period end or with a unit other than days nothing is inferred. }
procedure TestPaymentTermsNetDueBesideDiscount;
var
  CII: TLandrixCIIInvoice;
  Invoice, Back: TLandrixInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Spec: TLandrixEInvoiceSpec;
  Xml: TLandrixXmlUtf8;
begin
  Invoice := nil;
  Back := nil;
  D := TLandrixEInvoiceDiagnostics.Create;
  try
    Invoice := TLandrixInvoice.Create;
    Back := TLandrixInvoice.Create;
    ReadInvoiceXml(PaymentTermsXml('20261111', DiscountTermXml('20261111', '16', 'DAY', '20261231')), Invoice, D);
    Check(Invoice.PaymentTermsType = iptt_CashDiscount1, 'cash discount');
    CheckEquals(16, Invoice.PaymentTermCashDiscount1Days, 'days');
    Check(Invoice.InvoiceDueDate = EncodeDate(2026, 12, 31), 'net due date from the discount term');
    CheckEquals(0, D.CountOf(edk_NotMapped), 'nothing lost: ' + string(D.ToText));

    D.Clear;
    Check(LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.FacturX('1.10', epr_Extended), Spec), 'spec');
    CII := LandrixEInvoiceInvoiceToCII(Invoice, Spec, D);
    try
      Xml := WriteCII(CII);
    finally
      CII.Free;
    end;
    ReadInvoiceXml(LandrixXmlUtf8ToString(Xml), Back, D);
    Check(Back.InvoiceDueDate = EncodeDate(2026, 12, 31), 'net due date after a round trip');
    CheckEquals(16, Back.PaymentTermCashDiscount1Days, 'days after a round trip');
    CheckEquals(0, D.CountOf(edk_NotMapped), 'nothing lost after a round trip: ' + string(D.ToText));

    ReadInvoiceXml(PaymentTermsXml('20261111', DiscountTermXml('20261111', '16', 'DAY', '20261231') +
      NetTermXml('20261218')), Invoice, D);
    Check(Invoice.InvoiceDueDate = EncodeDate(2026, 12, 18), 'the net term wins');
    CheckEquals(1, D.CountOf(edk_NotMapped), 'the other due date is reported: ' + string(D.ToText));
    ReadInvoiceXml(PaymentTermsXml('20261111', NetTermXml('20261218') +
      DiscountTermXml('20261111', '16', 'DAY', '20261231')), Invoice, D);
    Check(Invoice.InvoiceDueDate = EncodeDate(2026, 12, 18), 'the net term wins before the discount term');
    CheckEquals(1, D.CountOf(edk_NotMapped), 'reported before the discount term: ' + string(D.ToText));

    ReadInvoiceXml(PaymentTermsXml('20261111', DiscountTermXml('20261111', '16', 'DAY', '20261231') +
      DiscountTermXml('20261111', '10', 'DAY', '20261218') + NetTermXml('20261218')), Invoice, D);
    Check(Invoice.InvoiceDueDate = EncodeDate(2026, 12, 18), 'net term beside two discount terms');
    CheckEquals(1, D.CountOf(edk_NotMapped), 'only the date not kept is reported: ' + string(D.ToText));
    Check(Pos('due date 20261231 ', string(D.ToText)) > 0, 'the date not kept: ' + string(D.ToText));

    ReadInvoiceXml(PaymentTermsXml('', DiscountTermXml('', '16', 'DAY', '20261231')), Invoice, D);
    Check(Invoice.InvoiceDueDate = 0, 'no period end without basis and issue date');
    ReadInvoiceXml(PaymentTermsXml('20261111', DiscountTermXml('20261111', '2', 'WEE', '20261125')), Invoice, D);
    Check(Invoice.InvoiceDueDate = 0, 'no inference for weeks');
    ReadInvoiceXml(PaymentTermsXml('20261111', DiscountTermXml('20261111', 'abc', 'DAY', '20261231')), Invoice, D);
    Check(Invoice.InvoiceDueDate = 0, 'no inference from an unreadable period');
    ReadInvoiceXml(PaymentTermsXml('20261111', DiscountTermXml('2026-11-11', '16', 'DAY', '20261231')), Invoice, D);
    Check(Invoice.InvoiceDueDate = 0, 'no inference from an unreadable basis date');
    ReadInvoiceXml(PaymentTermsXml('20261111', DiscountTermXml('', '16', 'DAY', '20261231')), Invoice, D);
    Check(Invoice.InvoiceDueDate = EncodeDate(2026, 12, 31), 'period from the issue date without basis');
    ReadInvoiceXml(PaymentTermsXml('20261111', StringReplace(DiscountTermXml('20261111', '16', 'DAY', '20261231'),
      '>20261111</udt:DateTimeString></ram:BasisDateTime>', '/></ram:BasisDateTime>', [])), Invoice, D);
    Check(Invoice.InvoiceDueDate = 0, 'no inference from an empty basis date');
    ReadInvoiceXml(PaymentTermsXml('20261111', DiscountTermXml('20261111', '0', 'DAY', '20261231')), Invoice, D);
    Check(Invoice.InvoiceDueDate = EncodeDate(2026, 12, 31), 'a period of 0 days ends on the basis date');
    { a period beyond the calendar is reported, not wrapped }
    ReadInvoiceXml(PaymentTermsXml('20261111', DiscountTermXml('20261111', '4294967297', 'DAY', '20261231')), Invoice,
      D);
    Check(D.CountOf(edk_ConversionFailed) = 1, 'period out of range reported: ' + string(D.ToText));
    Check(Invoice.InvoiceDueDate = 0, 'no inference from a period out of range');
  finally
    Back.Free;
    Invoice.Free;
    D.Free;
  end;
end;

{ A cash discount term with structured terms for one level whose text holds
  two #SKONTO# lines (2 % after 10 and after 20 days): the structured level
  is taken over, the other line is reported; a line that matches the
  structured level (days from the issue date or the period) is not, nor is
  a text repeated on two terms that each give one of its levels. }
procedure TestPaymentTermsTextBesideStructured;

  function Term(const AText, APeriod: string): string;
  begin
    Result := '<ram:SpecifiedTradePaymentTerms><ram:Description>' + AText + '</ram:Description>' +
      '<ram:ApplicableTradePaymentDiscountTerms>' +
      '<ram:BasisPeriodMeasure unitCode="DAY">' + APeriod + '</ram:BasisPeriodMeasure>' +
      '<ram:BasisAmount>500.00</ram:BasisAmount><ram:CalculationPercent>2</ram:CalculationPercent>' +
      '<ram:ActualDiscountAmount>10.00</ram:ActualDiscountAmount>' +
      '</ram:ApplicableTradePaymentDiscountTerms></ram:SpecifiedTradePaymentTerms>';
  end;

var
  Invoice: TLandrixInvoice;
  D: TLandrixEInvoiceDiagnostics;
begin
  Invoice := nil;
  D := TLandrixEInvoiceDiagnostics.Create;
  try
    Invoice := TLandrixInvoice.Create;
    ReadInvoiceXml(PaymentTermsXml('20261111', Term('#SKONTO#TAGE=10#PROZENT=2.00#' + #10 +
      '#SKONTO#TAGE=20#PROZENT=2.00#', '20')), Invoice, D);
    Check(Invoice.PaymentTermsType = iptt_CashDiscount1, 'one cash discount');
    CheckEquals(20, Invoice.PaymentTermCashDiscount1Days, 'the structured level');
    CheckEquals(1, D.CountOf(edk_NotMapped), 'the other text level is reported: ' + string(D.ToText));
    Check(Pos('2.00 % after 10 days', string(D.ToText)) > 0, 'the level not taken over: ' + string(D.ToText));
    ReadInvoiceXml(PaymentTermsXml('20261111', Term('#SKONTO#TAGE=20#PROZENT=2#', '20')), Invoice, D);
    CheckEquals(0, D.CountOf(edk_NotMapped), 'a matching line is not reported: ' + string(D.ToText));
    ReadInvoiceXml(PaymentTermsXml('20261111', Term('#SKONTO#TAGE=20#PROZENT=3#', '20')), Invoice, D);
    CheckEquals(1, D.CountOf(edk_NotMapped), 'a line with another percentage is reported: ' + string(D.ToText));
    ReadInvoiceXml(PaymentTermsXml('20261111', Term('#SKONTO#TAGE=10#PROZENT=2.00#' + #10 +
      '#SKONTO#TAGE=20#PROZENT=2.00#', '10') + Term('#SKONTO#TAGE=10#PROZENT=2.00#' + #10 +
      '#SKONTO#TAGE=20#PROZENT=2.00#', '20')), Invoice, D);
    Check(Invoice.PaymentTermsType = iptt_CashDiscount2, 'two cash discounts');
    CheckEquals(0, D.CountOf(edk_NotMapped), 'a text repeated on both terms is not reported: ' + string(D.ToText));
    ReadInvoiceXml(PaymentTermsXml('20261019',
      '<ram:SpecifiedTradePaymentTerms><ram:Description>#SKONTO#TAGE=27#PROZENT=3.00#</ram:Description>' +
      '<ram:DueDateDateTime><udt:DateTimeString format="102">20261115</udt:DateTimeString></ram:DueDateDateTime>' +
      '<ram:ApplicableTradePaymentDiscountTerms><ram:CalculationPercent>3</ram:CalculationPercent>' +
      '</ram:ApplicableTradePaymentDiscountTerms></ram:SpecifiedTradePaymentTerms>'), Invoice, D);
    CheckEquals(27, Invoice.PaymentTermCashDiscount1Days, 'days from the due date');
    CheckEquals(0, D.CountOf(edk_NotMapped), 'days counted from the due date match: ' + string(D.ToText));
    ReadInvoiceXml(PaymentTermsXml('20261111', Term('#SKONTO#TAGE=0#PROZENT=2.00#', 'abc')), Invoice, D);
    CheckEquals(1, D.CountOf(edk_NotMapped), 'an unreadable period matches no line: ' + string(D.ToText));
    ReadInvoiceXml(PaymentTermsXml('20261111', Term('#SKONTO#TAGE=20#PROZENT=1' + StringOfChar('0', 304) + '#',
      '20')), Invoice, D);
    CheckEquals(1, D.CountOf(edk_NotMapped), 'a huge percentage is reported, not raised: ' + string(D.ToText));
  finally
    Invoice.Free;
    D.Free;
  end;
end;

{ BT-7 and BT-8 when writing: BT-8 once in UNTDID 2475, an unknown code
  unchanged, BT-8 left out next to BT-7 (BR-CO-03), both left out without a
  VAT breakdown. }
procedure TestTaxPointDateWrite;
var
  Invoice, Back: TLandrixInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Subtotal: TLandrixInvoiceTaxAmount;
  Target: TLandrixEInvoiceTarget;
  Xml: string;
begin
  Target := TLandrixEInvoiceTargets.FacturX('1.10', epr_EN16931);
  D := TLandrixEInvoiceDiagnostics.Create;
  Invoice := TLandrixInvoice.Create;
  Back := TLandrixInvoice.Create;
  try
    Invoice.InvoiceCurrencyCode := 'EUR';
    Invoice.TaxPointDateCode := '432';
    Xml := MapToCIIXml(Invoice, Target, D, nil);
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:ApplicableTradeTax'), 'BT-8 without breakdown left out');
    CheckEquals(0, Occurrences('<ram:DueDateTypeCode>', Xml), 'no BT-8 without breakdown');
    D.Clear;
    Subtotal := Invoice.TaxAmountSubtotals.AddTaxAmount;
    Subtotal.TaxCategory := idtfcc_S_StandardRate;
    Subtotal.TaxPercent := 19;
    Subtotal := Invoice.TaxAmountSubtotals.AddTaxAmount;
    Subtotal.TaxCategory := idtfcc_S_StandardRate;
    Subtotal.TaxPercent := 7;
    Xml := MapToCIIXml(Invoice, Target, D, Back);
    CheckEquals(1, Occurrences('<ram:DueDateTypeCode>72</ram:DueDateTypeCode>', Xml), 'BT-8 432 once as 72');
    CheckEqualsInvoiceStr('432', Back.TaxPointDateCode, 'BT-8 read back as 432');
    CheckEquals(0, CountKind(D, edk_UnknownCode, '/ram:ApplicableTradeTax/ram:DueDateTypeCode'), 'known code');
    D.Clear;
    Back.Clear;
    Invoice.TaxPointDateCode := 'X9';
    Xml := MapToCIIXml(Invoice, Target, D, Back);
    CheckEquals(2, CountKind(D, edk_UnknownCode, '/ram:ApplicableTradeTax/ram:DueDateTypeCode'),
      'unknown code reported when writing and reading');
    Check(Pos('<ram:DueDateTypeCode>X9</ram:DueDateTypeCode>', Xml) > 0, 'unknown code written unchanged');
    CheckEqualsInvoiceStr('X9', Back.TaxPointDateCode, 'unknown code read back unchanged');
    D.Clear;
    Invoice.TaxPointDateCode := '3';
    Invoice.TaxPointDate.SetValue(EncodeDate(2026, 10, 1));
    Xml := MapToCIIXml(Invoice, Target, D, nil);
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:ApplicableTradeTax/ram:DueDateTypeCode'),
      'BT-8 next to BT-7 left out (BR-CO-03)');
    CheckEquals(0, Occurrences('<ram:DueDateTypeCode>', Xml), 'no BT-8 next to BT-7');
    CheckEquals(1, Occurrences('<ram:TaxPointDate>', Xml), 'BT-7 written once');
    D.Clear;
    Invoice.TaxAmountSubtotals.Clear;
    Invoice.TaxPointDateCode := '';
    Xml := MapToCIIXml(Invoice, Target, D, nil);
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:ApplicableTradeTax'), 'BT-7 without breakdown left out');
    CheckEquals(0, Occurrences('<ram:TaxPointDate>', Xml), 'no BT-7 without breakdown');
  finally
    Back.Free;
    Invoice.Free;
    D.Free;
  end;
end;

{ Reading: the first VAT point date and code count, differing ones are
  reported; a contact with person name and department keeps both. }
procedure TestTaxPointDateRead;
const
  Tax1 =
    '<ram:ApplicableTradeTax><ram:CalculatedAmount>19.00</ram:CalculatedAmount><ram:TypeCode>VAT</ram:TypeCode>' +
    '<ram:BasisAmount>100.00</ram:BasisAmount><ram:CategoryCode>S</ram:CategoryCode>' +
    '<ram:TaxPointDate><udt:DateString format="102">20261001</udt:DateString></ram:TaxPointDate>' +
    '<ram:DueDateTypeCode>5</ram:DueDateTypeCode>' +
    '<ram:RateApplicablePercent>19</ram:RateApplicablePercent></ram:ApplicableTradeTax>';
  Tax2 =
    '<ram:ApplicableTradeTax><ram:CalculatedAmount>7.00</ram:CalculatedAmount><ram:TypeCode>VAT</ram:TypeCode>' +
    '<ram:BasisAmount>100.00</ram:BasisAmount><ram:CategoryCode>S</ram:CategoryCode>' +
    '<ram:TaxPointDate><udt:DateString format="102">20261002</udt:DateString></ram:TaxPointDate>' +
    '<ram:DueDateTypeCode>29</ram:DueDateTypeCode>' +
    '<ram:RateApplicablePercent>7</ram:RateApplicablePercent></ram:ApplicableTradeTax>';
  Xml =
    '<rsm:CrossIndustryInvoice ' + Ns + '>' +
    '<rsm:ExchangedDocumentContext><ram:GuidelineSpecifiedDocumentContextParameter>' +
    '<ram:ID>urn:cen.eu:en16931:2017</ram:ID>' +
    '</ram:GuidelineSpecifiedDocumentContextParameter></rsm:ExchangedDocumentContext>' +
    '<rsm:ExchangedDocument><ram:ID>R-1</ram:ID><ram:TypeCode>380</ram:TypeCode>' +
    '<ram:IssueDateTime><udt:DateTimeString format="102">20261019</udt:DateTimeString></ram:IssueDateTime>' +
    '</rsm:ExchangedDocument>' +
    '<rsm:SupplyChainTradeTransaction>' +
    '<ram:ApplicableHeaderTradeAgreement><ram:SellerTradeParty><ram:Name>Seller</ram:Name>' +
    '<ram:DefinedTradeContact><ram:PersonName>Ms Seller</ram:PersonName>' +
    '<ram:DepartmentName>Accounts</ram:DepartmentName></ram:DefinedTradeContact>' +
    '</ram:SellerTradeParty></ram:ApplicableHeaderTradeAgreement><ram:ApplicableHeaderTradeDelivery/>' +
    '<ram:ApplicableHeaderTradeSettlement><ram:InvoiceCurrencyCode>EUR</ram:InvoiceCurrencyCode>' +
    Tax1 + Tax2 +
    '<ram:SpecifiedTradeSettlementHeaderMonetarySummation><ram:DuePayableAmount>0.00</ram:DuePayableAmount>' +
    '</ram:SpecifiedTradeSettlementHeaderMonetarySummation></ram:ApplicableHeaderTradeSettlement>' +
    '</rsm:SupplyChainTradeTransaction></rsm:CrossIndustryInvoice>';
var
  CII: TLandrixCIIInvoice;
  Invoice: TLandrixInvoice;
  D: TLandrixEInvoiceDiagnostics;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  Invoice := TLandrixInvoice.Create;
  try
    CII := ReadCII(Xml, D);
    try
      LandrixEInvoiceCIIToInvoice(CII, Invoice, D);
    finally
      CII.Free;
    end;
    Check(Invoice.TaxPointDate.HasValue and (Invoice.TaxPointDate.Value = EncodeDate(2026, 10, 1)), 'first BT-7');
    CheckEqualsInvoiceStr('3', Invoice.TaxPointDateCode, 'first BT-8');
    CheckEquals(1, CountKind(D, edk_NotMapped, '/ram:ApplicableTradeTax/ram:TaxPointDate'), 'differing BT-7');
    CheckEquals(1, CountKind(D, edk_NotMapped, '/ram:ApplicableTradeTax/ram:DueDateTypeCode'), 'differing BT-8');
    CheckEqualsInvoiceStr('Ms Seller', Invoice.AccountingSupplierParty.ContactName, 'person name');
    CheckEqualsInvoiceStr('Accounts', Invoice.AccountingSupplierParty.ContactDepartment, 'department');
    CheckEquals(0, CountKind(D, edk_NotMapped, '/ram:DefinedTradeContact'), 'contact complete');
  finally
    Invoice.Free;
    D.Free;
  end;
end;

{ XRechnung CII declares the extension (BT-24) only with extension content:
  an XR01 to XR03 scheme (also of a legal registration, the payee or an
  item standard identifier) or an embedded XML attachment; Factur-X never. }
procedure TestExtensionIdentifier;
const
  Extension = '#conformant#urn:xeinkauf.de:kosit:extension:xrechnung_3.0';
var
  Invoice, Back: TLandrixInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Target: TLandrixEInvoiceTarget;
  Attachment: TLandrixInvoiceAttachment;
  Xml: string;
begin
  Target := TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII);
  D := TLandrixEInvoiceDiagnostics.Create;
  Invoice := TLandrixInvoice.Create;
  Back := TLandrixInvoice.Create;
  try
    Invoice.InvoiceCurrencyCode := 'EUR';
    Invoice.AccountingSupplierParty.ElectronicAddressSellerBuyer := 'seller@example.com';
    Invoice.AccountingSupplierParty.ElectronicAddressSellerBuyerSchemeID := 'EM';
    Xml := MapToCIIXml(Invoice, Target, D, nil);
    CheckEquals(0, Occurrences(Extension, Xml), 'no extension without extension content');
    Invoice.DeliveryInformation.LocationIdentifier := 'L-1';
    Invoice.DeliveryInformation.LocationIdentifierSchemeID := 'XR02';
    Xml := MapToCIIXml(Invoice, Target, D, Back);
    CheckEquals(1, Occurrences(Extension, Xml), 'XR02 scheme declares the extension');
    CheckEqualsInvoiceStr('XR02', Back.DeliveryInformation.LocationIdentifierSchemeID, 'scheme read back');
    Invoice.DeliveryInformation.LocationIdentifierSchemeID := '0088';
    Invoice.AccountingSupplierParty.CompanyID := 'HRB 1';
    Invoice.AccountingSupplierParty.CompanyIDSchemeID := 'XR01';
    Xml := MapToCIIXml(Invoice, Target, D, nil);
    CheckEquals(1, Occurrences(Extension, Xml), 'XR01 as legal registration scheme (BR-DEX-05)');
    Invoice.AccountingSupplierParty.CompanyIDSchemeID := '0002';
    Invoice.PayeeParty.Name := 'Payee';
    Invoice.PayeeParty.Identifier := 'P-1';
    Invoice.PayeeParty.IdentifierSchemeID := 'XR03';
    Xml := MapToCIIXml(Invoice, Target, D, nil);
    CheckEquals(1, Occurrences(Extension, Xml), 'XR03 as payee identifier scheme (BR-DEX-04)');
    Invoice.PayeeParty.IdentifierSchemeID := '0088';
    with Invoice.InvoiceLines.AddInvoiceLine do
    begin
      ID := '1';
      StandardItemIdentifier := '4711';
      StandardItemIdentifierSchemeID := 'XR01';
    end;
    Xml := MapToCIIXml(Invoice, Target, D, nil);
    CheckEquals(1, Occurrences(Extension, Xml), 'XR01 as item standard identifier scheme (BR-DEX-06)');
    Invoice.InvoiceLines[0].StandardItemIdentifierSchemeID := '0160';
    Xml := MapToCIIXml(Invoice, Target, D, nil);
    CheckEquals(0, Occurrences(Extension, Xml), 'no extension with ICD schemes');
    Attachment := Invoice.Attachments.AddAttachment(iat_application_xml);
    Attachment.ID := 'A-1';
    Attachment.Filename := 'a.xml';
    Attachment.EmbedDataFromText(TLandrixEInvoiceString('<a/>'));
    Xml := MapToCIIXml(Invoice, Target, D, nil);
    CheckEquals(1, Occurrences(Extension, Xml), 'XML attachment declares the extension');
    Xml := MapToCIIXml(Invoice, TLandrixEInvoiceTargets.FacturX('1.10', epr_Extended), D, nil);
    CheckEquals(0, Occurrences('extension', Xml), 'Factur-X has no XRechnung extension');
  finally
    Back.Free;
    Invoice.Free;
    D.Free;
  end;
end;

{ ACents / 100 as Currency without a float division. }
function Cents(ACents: Int64): Currency;
begin
  PInt64(@Result)^ := ACents * 100;
end;

{ The XML without the white space between tags (the writer indents). }
function StripIndent(const AText: string): string;
var
  I, J: Integer;
begin
  Result := '';
  I := 1;
  while I <= Length(AText) do
  begin
    if AText[I] = '>' then
    begin
      J := I + 1;
      while (J <= Length(AText)) and ((AText[J] = ' ') or (AText[J] = #9) or (AText[J] = #10) or
        (AText[J] = #13)) do
        Inc(J);
      if (J <= Length(AText)) and (AText[J] = '<') then
      begin
        Result := Result + '>';
        I := J;
        Continue;
      end;
    end;
    Result := Result + AText[I];
    Inc(I);
  end;
end;

{ Factur-X EXTENDED logistics service charge: read as document level charge
  (BG-21) with an information, written back as such a charge. }
procedure TestLogisticsCharge;
const
  Xml =
    '<rsm:CrossIndustryInvoice ' + Ns + '>' +
    '<rsm:ExchangedDocumentContext><ram:GuidelineSpecifiedDocumentContextParameter>' +
    '<ram:ID>urn:cen.eu:en16931:2017#conformant#urn:factur-x.eu:1p0:extended</ram:ID>' +
    '</ram:GuidelineSpecifiedDocumentContextParameter></rsm:ExchangedDocumentContext>' +
    '<rsm:ExchangedDocument><ram:ID>R-1</ram:ID><ram:TypeCode>380</ram:TypeCode>' +
    '<ram:IssueDateTime><udt:DateTimeString format="102">20261019</udt:DateTimeString></ram:IssueDateTime>' +
    '</rsm:ExchangedDocument>' +
    '<rsm:SupplyChainTradeTransaction>' +
    '<ram:ApplicableHeaderTradeAgreement/><ram:ApplicableHeaderTradeDelivery/>' +
    '<ram:ApplicableHeaderTradeSettlement><ram:InvoiceCurrencyCode>EUR</ram:InvoiceCurrencyCode>' +
    '<ram:SpecifiedLogisticsServiceCharge><ram:Description>Freight</ram:Description>' +
    '<ram:AppliedAmount>15.00</ram:AppliedAmount><ram:AppliedTradeTax><ram:TypeCode>VAT</ram:TypeCode>' +
    '<ram:CategoryCode>S</ram:CategoryCode><ram:RateApplicablePercent>19.00</ram:RateApplicablePercent>' +
    '</ram:AppliedTradeTax></ram:SpecifiedLogisticsServiceCharge>' +
    '<ram:SpecifiedTradeSettlementHeaderMonetarySummation><ram:ChargeTotalAmount>15.00</ram:ChargeTotalAmount>' +
    '<ram:DuePayableAmount>17.85</ram:DuePayableAmount>' +
    '</ram:SpecifiedTradeSettlementHeaderMonetarySummation></ram:ApplicableHeaderTradeSettlement>' +
    '</rsm:SupplyChainTradeTransaction></rsm:CrossIndustryInvoice>';
var
  CII: TLandrixCIIInvoice;
  Invoice: TLandrixInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Charge: TLandrixInvoiceAllowanceCharge;
  Back: string;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  Invoice := TLandrixInvoice.Create;
  try
    CII := ReadCII(Xml, D);
    try
      LandrixEInvoiceCIIToInvoice(CII, Invoice, D);
    finally
      CII.Free;
    end;
    CheckEquals(1, Integer(Invoice.AllowanceCharges.Count), 'one document level charge');
    Charge := Invoice.AllowanceCharges[0];
    Check(Charge.ChargeIndicator, 'charge');
    CheckEqualsInvoiceStr('Freight', Charge.Reason, 'description as reason');
    Check(Charge.Amount = 15, 'amount');
    Check(Charge.TaxCategory = idtfcc_S_StandardRate, 'category');
    Check(Charge.TaxPercent = 19, 'rate');
    CheckEquals(1, CountKind(D, edk_NotMapped, '/ram:SpecifiedLogisticsServiceCharge'), 'conversion reported');
    CheckEquals(1, Integer(D.Count), 'nothing else reported: ' + string(D.ToText));
    Check(D[0].Severity = eds_Info, 'as information');
    D.Clear;
    Back := StripIndent(MapToCIIXml(Invoice, TLandrixEInvoiceTargets.FacturX('1.10', epr_Extended), D, nil));
    Check(Pos('<ram:SpecifiedTradeAllowanceCharge><ram:ChargeIndicator><udt:Indicator>true</udt:Indicator>' +
      '</ram:ChargeIndicator><ram:ActualAmount>15.00</ram:ActualAmount><ram:Reason>Freight</ram:Reason>', Back) > 0,
      'written back as document level charge');
    CheckEquals(0, Occurrences('LogisticsServiceCharge', Back), 'no logistics charge written');
  finally
    Invoice.Free;
    D.Free;
  end;
end;

{ Factur-X 1.10 EXTENDED price lists (BT-X-617, BT-X-618): the price without
  type code is the one applied, wherever it stands; typed prices are reported
  as not mapped; a line with typed prices only has no price. }
procedure TestTypedPrices;
var
  Invoice, Back: TLandrixInvoice;
  Spec: TLandrixEInvoiceSpec;
  CII: TLandrixCIIInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Agreement: TLandrixCIILineTradeAgreement;
  Price: TLandrixCIITradePrice;
  Net, Gross: Double;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  Invoice := TLandrixInvoice.Create;
  Back := TLandrixInvoice.Create;
  try
    FillPhase2(Invoice);
    Invoice.InvoiceLines[0].GrossPriceAmount := 100;
    Check(LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.FacturX('1.10', epr_Extended), Spec), 'spec');
    CII := LandrixEInvoiceInvoiceToCII(Invoice, Spec, D);
    try
      Agreement := CII.SupplyChainTradeTransaction.IncludedSupplyChainTradeLineItem[0].SpecifiedLineTradeAgreement;
      CheckEquals(1, Integer(Agreement.NetPriceProductTradePrice.Count), 'one net price written');
      CheckEquals(1, Integer(Agreement.GrossPriceProductTradePrice.Count), 'one gross price written');
      Net := Invoice.InvoiceLines[0].NetPriceAmount;
      Gross := Invoice.InvoiceLines[0].GrossPriceAmount;
      { a typed price before the applied one }
      Price := Agreement.NetPriceProductTradePrice.Add;
      Price.TypeCode := 'AAK';
      Price.ChargeAmount.Value := '999.00';
      Agreement.NetPriceProductTradePrice.Exchange(0, 1);
      Price := Agreement.GrossPriceProductTradePrice.Add;
      Price.TypeCode := 'AAL';
      Price.ChargeAmount.Value := '888.00';
      D.Clear;
      LandrixEInvoiceCIIToInvoice(CII, Back, D);
      Check(Back.InvoiceLines[0].NetPriceAmount = Net, 'the untyped net price applies');
      Check(Back.InvoiceLines[0].GrossPriceAmount = Gross, 'the untyped gross price applies');
      CheckEquals(1, CountKind(D, edk_NotMapped, '/ram:NetPriceProductTradePrice'), 'typed net price reported');
      CheckEquals(1, CountKind(D, edk_NotMapped, '/ram:GrossPriceProductTradePrice'), 'typed gross price reported');
      { typed prices only }
      Agreement.NetPriceProductTradePrice.Delete(1);
      Agreement.GrossPriceProductTradePrice.Delete(0);
      Back.Clear;
      D.Clear;
      LandrixEInvoiceCIIToInvoice(CII, Back, D);
      Check(Back.InvoiceLines[0].NetPriceAmount = 0, 'no net price applies');
      Check(Back.InvoiceLines[0].GrossPriceAmount = 0, 'no gross price applies');
      CheckEquals(1, CountKind(D, edk_NotMapped, '/ram:NetPriceProductTradePrice'), 'typed net price reported');
    finally
      CII.Free;
    end;
  finally
    Back.Free;
    Invoice.Free;
    D.Free;
  end;
end;

{ BG-DEX-09 third-party payments: Factur-X EXTENDED writes and reads them as
  financial adjustments; XRechnung CII leaves them out with an error, since
  the amount due includes them (BR-CO-16). }
procedure TestThirdPartyPayments;
var
  Invoice, Back: TLandrixInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Payment: TLandrixInvoicePrepaidPayment;
  Xml: string;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  Invoice := TLandrixInvoice.Create;
  Back := TLandrixInvoice.Create;
  try
    Invoice.InvoiceCurrencyCode := 'EUR';
    Payment := Invoice.PrepaidPayments.AddPrepaidPayment;
    Payment.ID := 'Deposit';
    Payment.PaidAmount := Cents(1996);
    Payment.InstructionID := 'Claim of provider A';
    Payment := Invoice.PrepaidPayments.AddPrepaidPayment;
    Payment.ID := 'Fee';
    Payment.PaidAmount := 10;
    Xml := StripIndent(MapToCIIXml(Invoice, TLandrixEInvoiceTargets.FacturX('1.10', epr_Extended), D, Back));
    Check(Pos('<ram:SpecifiedFinancialAdjustment><ram:Reason>Claim of provider A</ram:Reason>' +
      '<ram:ActualAmount>19.96</ram:ActualAmount></ram:SpecifiedFinancialAdjustment>', Xml) > 0,
      'description as reason');
    Check(Pos('<ram:SpecifiedFinancialAdjustment><ram:Reason>Fee</ram:Reason>' +
      '<ram:ActualAmount>10.00</ram:ActualAmount></ram:SpecifiedFinancialAdjustment>', Xml) > 0,
      'type as reason without description');
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:SpecifiedFinancialAdjustment'), 'type next to description lost');
    CheckEquals(2, Integer(Back.PrepaidPayments.Count), 'read back');
    CheckEqualsInvoiceStr('Claim of provider A', Back.PrepaidPayments[0].InstructionID, 'reason read back');
    Check(Back.PrepaidPayments[1].PaidAmount = 10, 'amount read back');
    D.Clear;
    Xml := MapToCIIXml(Invoice, TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII), D, nil);
    CheckEquals(0, Occurrences('FinancialAdjustment', Xml), 'XRechnung CII has no financial adjustment');
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:DuePayableAmount'), 'amount due reported');
    Check(D.HasErrors, 'as error');
  finally
    Back.Free;
    Invoice.Free;
    D.Free;
  end;
end;

{ What CEN 1.3.17 will reject is written as before, with an info: a second
  card (CII-SR-495) or debited account (CII-SR-496) in the CII as written,
  after pruning. }
procedure TestCen1317Hints;
var
  Invoice: TLandrixInvoice;
  D: TLandrixEInvoiceDiagnostics;
  I: Integer;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  Invoice := TLandrixInvoice.Create;
  try
    Invoice.InvoiceCurrencyCode := 'EUR';
    for I := 1 to 2 do
      with Invoice.PaymentTypes.AddPaymentType do
      begin
        PaymentMeansCode := ipmc_CreditCard;
        FinancialAccount := TLandrixEInvoiceString('1234' + IntToStr(I));
      end;
    for I := 1 to 2 do
      with Invoice.PaymentTypes.AddPaymentType do
      begin
        PaymentMeansCode := ipmc_SEPADirectDebit;
        FinancialAccount := TLandrixEInvoiceString('DE8937040044053201300' + IntToStr(I));
      end;
    D.Clear;
    MapToCIIXml(Invoice, TLandrixEInvoiceTargets.FacturX('1.10', epr_Extended), D, nil);
    CheckEquals(1, CountKind(D, edk_DuplicateElement, '/ram:ApplicableTradeSettlementFinancialCard'), 'second card');
    CheckEquals(1, CountKind(D, edk_DuplicateElement, '/ram:PayerPartyDebtorFinancialAccount'), 'second account');
    for I := 0 to Integer(D.Count) - 1 do
      if D[I].Kind = edk_DuplicateElement then
        Check(D[I].Severity = eds_Info, 'an info: ' + string(D[I].Message));
    { MINIMUM writes no payment means: nothing to report }
    D.Clear;
    MapToCIIXml(Invoice, TLandrixEInvoiceTargets.FacturX('1.10', epr_Minimum), D, nil);
    CheckEquals(0, CountKind(D, edk_DuplicateElement, '/ram:ApplicableTradeSettlementFinancialCard'), 'MINIMUM: card');
    CheckEquals(0, CountKind(D, edk_DuplicateElement, '/ram:PayerPartyDebtorFinancialAccount'), 'MINIMUM: account');
  finally
    Invoice.Free;
    D.Free;
  end;
end;

{ Factur-X EXTENDED takes several invoiced object identifiers (BT-18);
  elsewhere only the first is written (CII-SR-458). }
procedure TestObjectIdentifiers;
var
  Invoice, Back: TLandrixInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Xml: string;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  Invoice := TLandrixInvoice.Create;
  Back := TLandrixInvoice.Create;
  try
    Invoice.InvoiceCurrencyCode := 'EUR';
    with Invoice.Attachments.AddAttachment(iat_application_None) do
    begin
      ID := 'OBJ-1';
      TypeCode := iatc_130;
    end;
    with Invoice.Attachments.AddAttachment(iat_application_None) do
    begin
      ID := 'OBJ-2';
      TypeCode := iatc_130;
    end;
    Xml := StripIndent(MapToCIIXml(Invoice, TLandrixEInvoiceTargets.FacturX('1.10', epr_Extended), D, Back));
    Check(Pos('<ram:IssuerAssignedID>OBJ-2</ram:IssuerAssignedID>', Xml) > 0, 'second identifier in EXTENDED');
    CheckEquals(0, CountKind(D, edk_NotAllowed, '/ram:AdditionalReferencedDocument'), 'EXTENDED: no report');
    CheckEquals(2, Integer(Back.Attachments.Count), 'both read back');
    if Back.Attachments.Count = 2 then
    begin
      CheckEqualsInvoiceStr('OBJ-2', Back.Attachments[1].ID, 'second identifier read back');
      CheckEquals(Ord(iatc_130), Ord(Back.Attachments[1].TypeCode), 'second identifier: type code 130');
    end;
    D.Clear;
    Xml := StripIndent(MapToCIIXml(Invoice, TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII), D, nil));
    Check(Pos('<ram:IssuerAssignedID>OBJ-1</ram:IssuerAssignedID>', Xml) > 0, 'first identifier in XRechnung');
    CheckEquals(0, Occurrences('OBJ-2', Xml), 'second identifier left out in XRechnung');
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:AdditionalReferencedDocument'), 'XRechnung: reported');
  finally
    Back.Free;
    Invoice.Free;
    D.Free;
  end;
end;

{ A credit transfer account (BG-17) next to a direct debit is reported and
  not read as the debited account (BT-91). }
procedure TestDirectDebitPayeeAccount;
var
  Invoice, Back: TLandrixInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Spec: TLandrixEInvoiceSpec;
  CII: TLandrixCIIInvoice;
  Payment: TLandrixInvoicePaymentType;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  Invoice := TLandrixInvoice.Create;
  Back := TLandrixInvoice.Create;
  CII := nil;
  try
    Invoice.InvoiceCurrencyCode := 'EUR';
    Payment := Invoice.PaymentTypes.AddPaymentType;
    Payment.PaymentMeansCode := ipmc_DirectDebit;
    Check(LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII), Spec), 'spec');
    CII := LandrixEInvoiceInvoiceToCII(Invoice, Spec, D);
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.SpecifiedTradeSettlementPaymentMeans[0].
      PayeePartyCreditorFinancialAccount.IBANID.Value := 'DE21860000000086001055';
    D.Clear;
    LandrixEInvoiceCIIToInvoice(CII, Back, D);
    Check(Back.PaymentTypes[0].PaymentMeansCode = ipmc_DirectDebit, 'code read back');
    CheckEqualsInvoiceStr('', Back.PaymentTypes[0].FinancialAccount, 'not the debited account');
    CheckEquals(1, CountKind(D, edk_NotMapped, '/ram:PayeePartyCreditorFinancialAccount'), 'reported');
  finally
    CII.Free;
    Back.Free;
    Invoice.Free;
    D.Free;
  end;
end;

{ Code 49 is a direct debit like 59: the account is the debited account
  (BT-91), the BIC is written without a payee account. }
procedure TestDirectDebit49;
var
  Invoice, Back: TLandrixInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Payment: TLandrixInvoicePaymentType;
  Xml: string;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  Invoice := TLandrixInvoice.Create;
  Back := TLandrixInvoice.Create;
  try
    Invoice.InvoiceCurrencyCode := 'EUR';
    Invoice.PaymentMandateID := 'M-49';
    Payment := Invoice.PaymentTypes.AddPaymentType;
    Payment.PaymentMeansCode := ipmc_DirectDebit;
    Payment.FinancialAccount := 'DE21860000000086001055';
    Payment.FinancialInstitutionBranch := 'MARKDEF1860';
    Xml := StripIndent(MapToCIIXml(Invoice, TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII), D, Back));
    Check(Pos('<ram:PayerPartyDebtorFinancialAccount><ram:IBANID>DE21860000000086001055</ram:IBANID>', Xml) > 0,
      'debited account');
    CheckEquals(0, Occurrences('PayeePartyCreditorFinancialAccount', Xml), 'no payee account');
    Check(Pos('<ram:BICID>MARKDEF1860</ram:BICID>', Xml) > 0, 'BIC');
    Check(Pos('<ram:DirectDebitMandateID>M-49</ram:DirectDebitMandateID>', Xml) > 0, 'mandate');
    CheckEquals(0, CountKind(D, edk_NotAllowed, '/ram:PayerPartyDebtorFinancialAccount'), 'no name, no report');
    Check(Back.PaymentTypes[0].PaymentMeansCode = ipmc_DirectDebit, 'code read back');
    CheckEqualsInvoiceStr('DE21860000000086001055', Back.PaymentTypes[0].FinancialAccount, 'account read back');
    CheckEqualsInvoiceStr('M-49', Back.PaymentMandateID, 'mandate read back');
    Payment.FinancialAccountName := 'Buyer';
    D.Clear;
    MapToCIIXml(Invoice, TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII), D, nil);
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:PayerPartyDebtorFinancialAccount/ram:AccountName'),
      'account name reported');
  finally
    Back.Free;
    Invoice.Free;
    D.Free;
  end;
end;

{ Periods are compared as dates (BR-29, BR-30): a later start time on the
  end day is written, an end date before the start date is left out and
  reported. }
procedure TestPeriods;
var
  Invoice: TLandrixInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Line: TLandrixInvoiceLine;
  Xml: string;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  Invoice := TLandrixInvoice.Create;
  try
    Invoice.InvoiceCurrencyCode := 'EUR';
    Line := Invoice.InvoiceLines.AddInvoiceLine;
    Line.ID := '1';
    Invoice.InvoicePeriodStartDate := EncodeDate(2026, 10, 1) + EncodeTime(18, 0, 0, 0);
    Invoice.InvoicePeriodEndDate := EncodeDate(2026, 10, 1) + EncodeTime(8, 0, 0, 0);
    Line.InvoiceLinePeriodStartDate := EncodeDate(2026, 10, 2);
    Line.InvoiceLinePeriodEndDate := EncodeDate(2026, 10, 1);
    Xml := MapToCIIXml(Invoice, TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII), D, nil);
    CheckEquals(2, Occurrences('>20261001</udt:DateTimeString>', Xml), 'same day written');
    CheckEquals(0, Occurrences('20261002', Xml), 'reversed line period left out');
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:SpecifiedLineTradeSettlement/ram:BillingSpecifiedPeriod'),
      'line period reported');
    CheckEquals(0, CountKind(D, edk_NotAllowed, '/ram:ApplicableHeaderTradeSettlement/ram:BillingSpecifiedPeriod'),
      'invoice period kept');
    Invoice.InvoicePeriodEndDate := EncodeDate(2026, 9, 30);
    D.Clear;
    Xml := MapToCIIXml(Invoice, TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII), D, nil);
    CheckEquals(0, Occurrences('BillingSpecifiedPeriod', Xml), 'no period');
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:ApplicableHeaderTradeSettlement/ram:BillingSpecifiedPeriod'),
      'invoice period reported');
  finally
    Invoice.Free;
    D.Free;
  end;
end;

{ A payee of blank text and a scheme only is no payee. }
procedure TestBlankPayee;
var
  Invoice: TLandrixInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Xml: string;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  Invoice := TLandrixInvoice.Create;
  try
    Invoice.InvoiceCurrencyCode := 'EUR';
    Invoice.PayeeParty.Name := ' ';
    Invoice.PayeeParty.IdentifierSchemeID := '0088';
    Xml := MapToCIIXml(Invoice, TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII), D, nil);
    CheckEquals(0, Occurrences('PayeeTradeParty', Xml), 'no payee');
    CheckEquals(0, CountKind(D, edk_MissingElement, '/ram:PayeeTradeParty/ram:Name'), 'no missing name reported');
  finally
    Invoice.Free;
    D.Free;
  end;
end;

procedure TestWrongSpec;
var
  Invoice: TLandrixInvoice;
  Spec: TLandrixEInvoiceSpec;
begin
  Invoice := TLandrixInvoice.Create;
  try
    Check(LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.PeppolBIS('3.0'), Spec), 'spec');
    try
      LandrixEInvoiceInvoiceToCII(Invoice, Spec, nil).Free;
      FailNotRaised('ELandrixEInvoiceError for a UBL specification');
    except
      on ELandrixEInvoiceError do ;
    end;
  finally
    Invoice.Free;
  end;
end;

{ The corrections of the review: indicators with white space, group lines
  without quantity, the buyer tax number in Factur-X, accounts and BIC by
  the payment code, mandate references of later terms, discount periods in
  other units, VAT totals in the accounting currency, the currency of a
  third-party payment. }
procedure TestReviewCases;
var
  Invoice, Back: TLandrixInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Spec: TLandrixEInvoiceSpec;
  CII: TLandrixCIIInvoice;
  Item: TLandrixInvoiceAllowanceCharge;
  Line, Sub: TLandrixInvoiceLine;
  Payment: TLandrixInvoicePaymentType;
  Prepaid: TLandrixInvoicePrepaidPayment;
  Xml: string;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  Invoice := TLandrixInvoice.Create;
  Back := TLandrixInvoice.Create;
  CII := nil;
  try
    Check(LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.FacturX('1.10', epr_Extended), Spec), 'spec');

    { udt:Indicator is an xs:boolean: white space around it is collapsed }
    Invoice.InvoiceCurrencyCode := 'EUR';
    Item := Invoice.AllowanceCharges.AddAllowanceCharge;
    Item.ChargeIndicator := True;
    Item.Amount := 10;
    CII := LandrixEInvoiceInvoiceToCII(Invoice, Spec, D);
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.SpecifiedTradeAllowanceCharge[0].ChargeIndicator :=
      ' true ';
    LandrixEInvoiceCIIToInvoice(CII, Back, D);
    FreeAndNil(CII);
    Check(Back.AllowanceCharges[0].ChargeIndicator, 'charge with blanks around true');

    { a group line without quantity stays without (BR-FXEXT-BR-22) }
    Invoice.Clear;
    Invoice.InvoiceCurrencyCode := 'EUR';
    Line := Invoice.InvoiceLines.AddInvoiceLine;
    Line.ID := '1';
    Line.Name := 'Group';
    Sub := Line.SubInvoiceLines.AddInvoiceLine;
    Sub.ID := '1.1';
    Sub.Name := 'Detail';
    Sub.Quantity := 1;
    Sub.UnitCode := iuc_one;
    D.Clear;
    Xml := MapToCIIXml(Invoice, TLandrixEInvoiceTargets.FacturX('1.10', epr_Extended), D, nil);
    CheckEquals(1, Occurrences('<ram:BilledQuantity', Xml), 'only the detail line has a quantity');
    CheckEquals(1, Occurrences('<ram:BilledQuantity unitCode="C62">1.0000</ram:BilledQuantity>', Xml),
      'the detail line keeps its quantity');

    { Factur-X allows the buyer tax registration with scheme VA only }
    Invoice.Clear;
    Invoice.InvoiceCurrencyCode := 'EUR';
    Invoice.AccountingCustomerParty.VATCompanyNumber := '201/113/40209';
    D.Clear;
    Xml := MapToCIIXml(Invoice, TLandrixEInvoiceTargets.FacturX('1.10', epr_EN16931), D, nil);
    CheckEquals(0, Occurrences('schemeID="FC"', Xml), 'no FC for the buyer in Factur-X');
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:BuyerTradeParty/ram:SpecifiedTaxRegistration'),
      'buyer tax number reported');
    D.Clear;
    Xml := MapToCIIXml(Invoice, TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII), D, nil);
    CheckEquals(1, Occurrences('schemeID="FC"', Xml), 'XRechnung keeps FC');

    { a card payment has no BIC: written nowhere, so reported both ways }
    Invoice.Clear;
    Invoice.InvoiceCurrencyCode := 'EUR';
    Payment := Invoice.PaymentTypes.AddPaymentType;
    Payment.PaymentMeansCode := ipmc_CreditCard;
    Payment.FinancialAccount := '123456';
    Payment.FinancialInstitutionBranch := 'MARKDEF1860';
    D.Clear;
    Xml := MapToCIIXml(Invoice, TLandrixEInvoiceTargets.FacturX('1.10', epr_Extended), D, nil);
    CheckEquals(0, Occurrences('BICID', Xml), 'no BIC with a card');
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:PayeeSpecifiedCreditorFinancialInstitution'),
      'BIC with a card reported on writing');
    Payment.FinancialInstitutionBranch := '';
    CII := LandrixEInvoiceInvoiceToCII(Invoice, Spec, D);
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.SpecifiedTradeSettlementPaymentMeans[0].
      PayeeSpecifiedCreditorFinancialInstitution.BICID.Value := 'MARKDEF1860';
    Back.Clear;
    D.Clear;
    LandrixEInvoiceCIIToInvoice(CII, Back, D);
    FreeAndNil(CII);
    CheckEqualsInvoiceStr('', Back.PaymentTypes[0].FinancialInstitutionBranch, 'no BIC read with a card');
    CheckEquals(1, CountKind(D, edk_NotMapped, '/ram:PayeeSpecifiedCreditorFinancialInstitution'),
      'BIC with a card reported on reading');

    { a credit transfer takes the payee account, not the debited one }
    Payment.PaymentMeansCode := ipmc_SEPACreditTransfer;
    Payment.FinancialAccount := 'DE02120300000000202051';
    CII := LandrixEInvoiceInvoiceToCII(Invoice, Spec, D);
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.SpecifiedTradeSettlementPaymentMeans[0].
      PayerPartyDebtorFinancialAccount.IBANID.Value := 'DE21860000000086001055';
    Back.Clear;
    D.Clear;
    LandrixEInvoiceCIIToInvoice(CII, Back, D);
    FreeAndNil(CII);
    CheckEqualsInvoiceStr('DE02120300000000202051', Back.PaymentTypes[0].FinancialAccount,
      'payee account of a credit transfer');
    CheckEquals(1, CountKind(D, edk_NotMapped, '/ram:PayerPartyDebtorFinancialAccount'), 'debited account reported');

    { a net term after a discount term does not replace its mandate }
    ReadInvoiceXml(PaymentTermsXml('20261111',
      StringReplace(DiscountTermXml('20261111', '10', 'DAY', '20261121'),
        '</ram:DueDateDateTime><ram:ApplicableTradePaymentDiscountTerms>',
        '</ram:DueDateDateTime><ram:DirectDebitMandateID>M-A</ram:DirectDebitMandateID>' +
        '<ram:ApplicableTradePaymentDiscountTerms>', []) +
      StringReplace(NetTermXml('20261218'), '</ram:DueDateDateTime>',
        '</ram:DueDateDateTime><ram:DirectDebitMandateID>M-B</ram:DirectDebitMandateID>', [])), Invoice, D);
    CheckEqualsInvoiceStr('M-A', Invoice.PaymentMandateID, 'first mandate kept');
    CheckEquals(1, CountKind(D, edk_NotMapped, '/ram:DirectDebitMandateID'), 'second mandate reported');

    { a discount period in weeks counts 7 days each; months are reported }
    ReadInvoiceXml(PaymentTermsXml('20261111', DiscountTermXml('20261111', '2', 'WEE', '20261125')), Invoice, D);
    CheckEquals(14, Invoice.PaymentTermCashDiscount1Days, 'two weeks');
    ReadInvoiceXml(PaymentTermsXml('20261111', DiscountTermXml('20261111', '1', 'MON', '20261211')), Invoice, D);
    CheckEquals(30, Invoice.PaymentTermCashDiscount1Days, 'one month: the days come from the due date');
    CheckEquals(1, CountKind(D, edk_NotMapped, '/ram:BasisPeriodMeasure'), 'months reported');
    ReadInvoiceXml(PaymentTermsXml('20261111', '<ram:SpecifiedTradePaymentTerms>' +
      '<ram:ApplicableTradePaymentDiscountTerms><ram:BasisDateTime><udt:DateTimeString format="102">20261111' +
      '</udt:DateTimeString></ram:BasisDateTime><ram:CalculationPercent>2</ram:CalculationPercent>' +
      '</ram:ApplicableTradePaymentDiscountTerms></ram:SpecifiedTradePaymentTerms>'), Invoice, D);
    CheckEquals(1, CountKind(D, edk_NotMapped, '/ram:BasisDateTime'), 'basis date without period reported');

    { the only VAT total in the accounting currency is BT-111, not BT-110 }
    Xml := StringReplace(PaymentTermsXml('20261111', ''), '<ram:InvoiceCurrencyCode>EUR',
      '<ram:TaxCurrencyCode>SEK</ram:TaxCurrencyCode><ram:InvoiceCurrencyCode>EUR', []);
    Xml := StringReplace(Xml, '<ram:DuePayableAmount>',
      '<ram:TaxTotalAmount currencyID="SEK">5.00</ram:TaxTotalAmount><ram:DuePayableAmount>', []);
    ReadInvoiceXml(Xml, Invoice, D);
    Check(Invoice.TaxAmountTotal = 0, 'no BT-110');
    Check(Invoice.TaxAmountTotalInTaxCurrency.HasValue and (Invoice.TaxAmountTotalInTaxCurrency.Value = 5),
      'BT-111');
    CheckEquals(1, CountKind(D, edk_MissingElement, '/ram:TaxTotalAmount'), 'BT-110 missing');

    { MINIMUM has no BT-6, so BT-111 is left out }
    Invoice.Clear;
    Invoice.InvoiceCurrencyCode := 'EUR';
    Invoice.TaxCurrencyCode := 'SEK';
    Invoice.TaxAmountTotalInTaxCurrency.SetValue(1.5);
    D.Clear;
    Xml := MapToCIIXml(Invoice, TLandrixEInvoiceTargets.FacturX('1.10', epr_Minimum), D, nil);
    CheckEquals(0, Occurrences('currencyID="SEK"', Xml), 'no BT-111 in MINIMUM');
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:TaxTotalAmount'), 'BT-111 reported');

    { a third-party payment keeps its currency on reading; CII cannot write it }
    Invoice.Clear;
    Invoice.InvoiceCurrencyCode := 'EUR';
    Prepaid := Invoice.PrepaidPayments.AddPrepaidPayment;
    Prepaid.ID := 'Fee';
    Prepaid.PaidAmount := 10;
    Prepaid.PaidAmountCurrencyID := 'USD';
    D.Clear;
    Xml := MapToCIIXml(Invoice, TLandrixEInvoiceTargets.FacturX('1.10', epr_Extended), D, nil);
    CheckEquals(0, Occurrences('USD', Xml), 'no currency at the adjustment');
    CheckEquals(1, CountKind(D, edk_NotAllowed, '/ram:ActualAmount/@currencyID'), 'currency reported');
    CII := LandrixEInvoiceInvoiceToCII(Invoice, Spec, D);
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.SpecifiedFinancialAdjustment[0].
      ActualAmount.CurrencyID := 'USD';
    Back.Clear;
    D.Clear;
    LandrixEInvoiceCIIToInvoice(CII, Back, D);
    FreeAndNil(CII);
    CheckEqualsInvoiceStr('USD', Back.PrepaidPayments[0].PaidAmountCurrencyID, 'currency read');
    CheckEquals(0, CountKind(D, edk_NotMapped, '/@currencyID'), 'currency kept, not reported');
  finally
    CII.Free;
    Back.Free;
    Invoice.Free;
    D.Free;
  end;
end;

procedure Register;
begin
  RegisterTest('MapCII.GoldenWrite', TestGoldenWrite);
  RegisterTest('MapCII.Cen1317Hints', TestCen1317Hints);
  RegisterTest('MapCII.GoldenRead', TestGoldenRead);
  RegisterTest('MapCII.ReadReports', TestReadReports);
  RegisterTest('MapCII.WriteRules', TestWriteRules);
  RegisterTest('MapCII.WrongSpec', TestWrongSpec);
  RegisterTest('MapCII.ExtensionIdentifier', TestExtensionIdentifier);
  RegisterTest('MapCII.LogisticsCharge', TestLogisticsCharge);
  RegisterTest('MapCII.TypedPrices', TestTypedPrices);
  RegisterTest('MapCII.ThirdPartyPayments', TestThirdPartyPayments);
  RegisterTest('MapCII.DirectDebit49', TestDirectDebit49);
  RegisterTest('MapCII.DirectDebitPayeeAccount', TestDirectDebitPayeeAccount);
  RegisterTest('MapCII.ObjectIdentifiers', TestObjectIdentifiers);
  RegisterTest('MapCII.Periods', TestPeriods);
  RegisterTest('MapCII.BlankPayee', TestBlankPayee);
  RegisterTest('MapCII.TaxCurrency', TestTaxCurrency);
  RegisterTest('MapCII.DiscountOnlyRoundTrip', TestDiscountOnlyRoundTrip);
  RegisterTest('MapCII.Phase2Extended', TestPhase2Extended);
  RegisterTest('MapCII.Phase2EN16931', TestPhase2EN16931);
  RegisterTest('MapCII.PaymentTermsOrder', TestPaymentTermsOrder);
  RegisterTest('MapCII.ReferenceWithoutTypeCode', TestReferenceWithoutTypeCode);
  RegisterTest('MapCII.ProfileIDDefault', TestProfileIDDefault);
  RegisterTest('MapCII.PaymentTermsNetDueBesideDiscount', TestPaymentTermsNetDueBesideDiscount);
  RegisterTest('MapCII.PaymentTermsSecondNetTerm', TestPaymentTermsSecondNetTerm);
  RegisterTest('MapCII.PaymentTermsTextBesideStructured', TestPaymentTermsTextBesideStructured);
  RegisterTest('MapCII.TaxPointDateWrite', TestTaxPointDateWrite);
  RegisterTest('MapCII.TaxPointDateRead', TestTaxPointDateRead);
  RegisterTest('MapCII.ReviewCases', TestReviewCases);
end;

end.
