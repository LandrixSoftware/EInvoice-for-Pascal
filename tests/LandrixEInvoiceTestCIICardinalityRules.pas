{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ Tests for the generated cardinality asserts
  (LandrixEInvoiceCIICardinalityRules) of Factur-X and of EN 16931 CII
  (CII-SR, for XRechnung CII): a complete invoice passes every profile; an
  upper bound is a rule violation of its own; a lower bound gives the
  writer's missing element entry the assert identifier, and is a rule
  violation where the writer reports nothing; the severity follows the
  rule set (XRechnung levels for EN 16931 CII); the conditions of the
  context (allowance or charge, document type code, VAT identifier scheme)
  and of the counted child (scheme, currency, allowance, price without type
  code) select the asserts as in the schematron; LandrixEInvoiceCheckCII,
  the facade and reading with eio_CheckOnRead report them. }
unit LandrixEInvoiceTestCIICardinalityRules;

{$I LandrixEInvoice.inc}

interface

procedure Register;

implementation

uses
  SysUtils,
  LandrixXmlBase,
  LandrixXmlWriter,
  LandrixEInvoiceTypes,
  LandrixEInvoiceDiagnostics,
  LandrixEInvoiceSpecs,
  LandrixEInvoiceInvoice,
  LandrixEInvoiceCII,
  LandrixEInvoiceCIIWriter,
  LandrixEInvoiceMapCII,
  LandrixEInvoiceCIICardinalityRules,
  LandrixEInvoiceCheck,
  LandrixEInvoice,
  LandrixEInvoiceTestFramework,
  LandrixEInvoiceTestCheck;

const
  Agreement = '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement';
  Settlement = '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement';
  LineAgreement = '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem/' +
    'ram:SpecifiedLineTradeAgreement';
  FacturXProfiles: array[0..4] of TLandrixEInvoiceProfile = (epr_Minimum, epr_BasicWL, epr_Basic, epr_EN16931,
    epr_Extended);

function FacturX(AProfile: TLandrixEInvoiceProfile): TLandrixEInvoiceSpec;
begin
  Check(LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.FacturX('1.10', AProfile), Result), 'Factur-X spec');
end;

function XRechnung(ASyntax: TLandrixEInvoiceSyntax): TLandrixEInvoiceSpec;
begin
  Check(LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.XRechnung('3.0', ASyntax), Result), 'XRechnung spec');
end;

{ the complete invoice of the check tests, mapped to the profile }
function MappedCII(AProfile: TLandrixEInvoiceProfile): TLandrixCIIInvoice;
var
  Invoice: TLandrixInvoice;
begin
  Invoice := TLandrixInvoice.Create;
  try
    FillComplete(Invoice);
    Result := LandrixEInvoiceInvoiceToCII(Invoice, FacturX(AProfile), nil);
  finally
    Invoice.Free;
  end;
end;

{ the rule identifiers of D (every kind), separated by blanks }
function RulesOf(D: TLandrixEInvoiceDiagnostics): string;
var
  I: TLandrixEInvoiceListIndex;
begin
  Result := '';
  for I := 0 to D.Count - 1 do
    if D[I].RuleID <> '' then
      Result := Result + ' ' + string(D[I].RuleID);
  Result := Trim(Result);
end;

{ the CII writer of ASpec, then the cardinality check (as
  LandrixEInvoiceCheckCII runs them); the rule identifiers }
function CardsOf(ACII: TLandrixCIIInvoice; const ASpec: TLandrixEInvoiceSpec; D: TLandrixEInvoiceDiagnostics): string;
var
  W: TLandrixXmlWriter;
begin
  D.Clear;
  W := TLandrixXmlWriter.Create;
  try
    LandrixEInvoiceWriteCII(ACII, W, D, ASpec.Target.Profile);
  finally
    W.Free;
  end;
  LandrixEInvoiceCheckCIICardinality(ACII, ASpec, D, 0);
  Result := RulesOf(D);
end;

{ the same for the Factur-X profile AProfile }
function Cards(ACII: TLandrixCIIInvoice; AProfile: TLandrixEInvoiceProfile; D: TLandrixEInvoiceDiagnostics): string;
begin
  Result := CardsOf(ACII, FacturX(AProfile), D);
end;

{ the only entry of D with the path APath }
function EntryAt(D: TLandrixEInvoiceDiagnostics; const APath: string): TLandrixEInvoiceDiagnostic;
var
  I: TLandrixEInvoiceListIndex;
begin
  Result := nil;
  for I := 0 to D.Count - 1 do
    if D[I].Path = TLandrixEInvoiceString(APath) then
    begin
      Check(Result = nil, 'one entry at ' + APath + ': ' + string(D.ToText));
      Result := D[I];
    end;
  Check(Result <> nil, 'entry at ' + APath + ': ' + string(D.ToText));
end;

{ The complete invoice passes every profile: no entry at all; a target
  without Factur-X profile has no cardinality asserts. }
procedure TestComplete;
var
  CII: TLandrixCIIInvoice;
  D: TLandrixEInvoiceDiagnostics;
  I: Integer;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  try
    for I := Low(FacturXProfiles) to High(FacturXProfiles) do
    begin
      CII := MappedCII(FacturXProfiles[I]);
      try
        CheckEqualsStr('', Cards(CII, FacturXProfiles[I], D), 'profile ' + IntToStr(I));
        CheckEquals(0, Integer(D.Count), 'profile ' + IntToStr(I) + ': ' + string(D.ToText));
        CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.BuyerTradeParty.Name := '';
        CheckEquals(0, LandrixEInvoiceCheckCIICardinality(CII, XRechnung(esy_UBL), nil, 0), 'UBL');
        CheckEquals(0, LandrixEInvoiceCheckCIICardinality(CII, XRechnung(esy_CII), nil, 0), 'XRechnung CII');
        CheckEquals(1, LandrixEInvoiceCheckCIICardinality(CII, FacturX(FacturXProfiles[I]), nil, 0), 'nil diagnostics');
      finally
        CII.Free;
      end;
    end;
  finally
    D.Free;
  end;
end;

{ An upper bound adds a rule violation with the count, the filter of the
  counted child and the limit; the price lists hold one price in BASIC and
  EN16931, three in EXTENDED, there at most one without type code. }
procedure TestUpperBounds;
var
  CII: TLandrixCIIInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Reg: TLandrixCIITaxRegistration;
  Total: TLandrixCIIAmount;
  Price: TLandrixCIITradePrice;
  Allowance: TLandrixCIITradeAllowanceCharge;
  Item: TLandrixEInvoiceDiagnostic;
  Line: TLandrixCIILineTradeAgreement;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  CII := MappedCII(epr_EN16931);
  try
    Reg := CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.SellerTradeParty.
      SpecifiedTaxRegistration.Add;
    Reg.ID.Value := 'DE999999999';
    Reg.ID.SchemeID := 'VA';
    CheckEqualsStr('FX-SCH-A-000033', Cards(CII, epr_EN16931, D), 'second VA registration');
    Item := EntryAt(D, Agreement + '/ram:SellerTradeParty/ram:SpecifiedTaxRegistration');
    Check(Item.Kind = edk_RuleViolation, 'rule violation');
    Check(Item.Severity = eds_Error, 'error');
    CheckEqualsStr('occurs 2 times with ram:ID/@schemeID ''VA''; Factur-X EN16931 allows at most 1',
      string(Item.Message), 'message');
    CheckEqualsStr('FX-SCH-A-000033', Cards(CII, epr_Minimum, D), 'the identifier is shared by the profiles');
    Reg.ID.SchemeID := 'FC';
    CheckEqualsStr('', Cards(CII, epr_EN16931, D), 'one VA, one FC');
    Reg.ID.SchemeID := 'va';
    CheckEqualsStr('', Cards(CII, epr_EN16931, D), 'scheme va is neither');
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.SellerTradeParty.SpecifiedTaxRegistration.Clear;

    { the VAT total in the invoice currency at most once }
    Total := CII.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.
      SpecifiedTradeSettlementHeaderMonetarySummation.TaxTotalAmount[0];
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.
      SpecifiedTradeSettlementHeaderMonetarySummation.TaxTotalAmount.Add(Total);
    CheckEqualsStr('FX-SCH-A-000042', Cards(CII, epr_EN16931, D), 'two VAT totals in the invoice currency');
    Check(Pos('in the invoice currency', string(D[0].Message)) > 0, 'filter in the message: ' + string(D[0].Message));
    Total.CurrencyID := 'USD';
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.
      SpecifiedTradeSettlementHeaderMonetarySummation.TaxTotalAmount[1] := Total;
    CheckEqualsStr('', Cards(CII, epr_EN16931, D), 'USD without VAT accounting currency');
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.
      SpecifiedTradeSettlementHeaderMonetarySummation.TaxTotalAmount.Add(Total);
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.TaxCurrencyCode := 'USD';
    CheckEqualsStr('FX-SCH-A-000192', Cards(CII, epr_EN16931, D), 'two VAT totals in the VAT accounting currency');
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.TaxCurrencyCode := '';
    CheckEqualsStr('', Cards(CII, epr_EN16931, D), 'no VAT accounting currency: not counted');
    Total := CII.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.
      SpecifiedTradeSettlementHeaderMonetarySummation.TaxTotalAmount[0];
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.
      SpecifiedTradeSettlementHeaderMonetarySummation.TaxTotalAmount.Clear;
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.
      SpecifiedTradeSettlementHeaderMonetarySummation.TaxTotalAmount.Add(Total);

    { the allowances on the gross price at most once (BASIC, EN16931) }
    Line := CII.SupplyChainTradeTransaction.IncludedSupplyChainTradeLineItem[0].SpecifiedLineTradeAgreement;
    Line.GrossPriceProductTradePrice.Clear;
    Line.GrossPriceProductTradePrice.Add.ChargeAmount.Value := '12.00';
    Allowance := Line.GrossPriceProductTradePrice[0].AppliedTradeAllowanceCharge.Add;
    Allowance.ChargeIndicator := 'false';
    Allowance.ActualAmount.Value := '1.00';
    CheckEqualsStr('', Cards(CII, epr_EN16931, D), 'one allowance');
    Allowance := Line.GrossPriceProductTradePrice[0].AppliedTradeAllowanceCharge.Add;
    Allowance.ChargeIndicator := 'true';
    Allowance.ActualAmount.Value := '1.00';
    CheckEqualsStr('', Cards(CII, epr_EN16931, D), 'an allowance and a charge');
    Allowance.ChargeIndicator := 'false';
    CheckEqualsStr('FX-SCH-A-000274', Cards(CII, epr_EN16931, D), 'two allowances');
    Check(Pos('as allowance', string(D[0].Message)) > 0, 'filter in the message: ' + string(D[0].Message));
    CheckEqualsStr('', Cards(CII, epr_Extended, D), 'EXTENDED allows several');
    Line.GrossPriceProductTradePrice[0].AppliedTradeAllowanceCharge.Clear;

    { one net price in EN16931; in EXTENDED up to three, one without type code }
    Price := Line.NetPriceProductTradePrice.Add;
    Price.ChargeAmount.Value := '9.00';
    CheckEqualsStr('FX-SCH-A-000272', Cards(CII, epr_EN16931, D), 'two net prices in EN16931');
    CheckEqualsStr('occurs 2 times; Factur-X EN16931 requires exactly 1', string(D[0].Message), 'exactly');
    CheckEqualsStr('BR-FXEXT-14', Cards(CII, epr_Extended, D), 'two net prices without type code');
    CheckEqualsInvoiceStr(LineAgreement + '/ram:NetPriceProductTradePrice', D[0].Path, 'path of BR-FXEXT-14');
    CheckEqualsStr('occurs 2 times without ram:TypeCode; Factur-X EXTENDED allows at most 1', string(D[0].Message),
      'filter of BR-FXEXT-14');
    Price.TypeCode := 'AAA';
    CheckEqualsStr('', Cards(CII, epr_Extended, D), 'the second one with type code');
    Price := Line.NetPriceProductTradePrice.Add;
    Price.ChargeAmount.Value := '8.00';
    Price.TypeCode := 'AAB';
    Price := Line.NetPriceProductTradePrice.Add;
    Price.ChargeAmount.Value := '7.00';
    Price.TypeCode := 'AAB';
    CheckEqualsStr('FX-SCH-A-002542', Cards(CII, epr_Extended, D), 'four net prices');
    Line.NetPriceProductTradePrice.Delete(3);
    Line.NetPriceProductTradePrice.Delete(2);
    Line.NetPriceProductTradePrice.Delete(1);
    Price := Line.GrossPriceProductTradePrice.Add;
    Price.ChargeAmount.Value := '12.00';
    CheckEqualsStr('FX-SCH-A-002398', Cards(CII, epr_EN16931, D), 'two gross prices in EN16931');
    CheckEqualsStr('BR-FXEXT-13', Cards(CII, epr_Extended, D), 'two gross prices without type code');
  finally
    CII.Free;
    D.Free;
  end;
end;

{ A lower bound sets the identifier on the writer's missing element entry
  and adds nothing; without such an entry (the Factur-X field table does
  not require the element, or the writer has not run) it is a rule
  violation. }
procedure TestLowerBounds;
var
  CII: TLandrixCIIInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Item: TLandrixEInvoiceDiagnostic;
  ID: TLandrixCIIID;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  CII := MappedCII(epr_EN16931);
  try
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.BuyerTradeParty.Name := '';
    CheckEqualsStr('FX-SCH-A-000030', Cards(CII, epr_EN16931, D), 'buyer name');
    CheckEquals(1, Integer(D.Count), 'one entry: ' + string(D.ToText));
    Item := EntryAt(D, Agreement + '/ram:BuyerTradeParty/ram:Name');
    Check(Item.Kind = edk_MissingElement, 'the writer''s entry');
    Check(Item.Severity = eds_Error, 'error');
    { without the writer's entry }
    D.Clear;
    CheckEquals(1, LandrixEInvoiceCheckCIICardinality(CII, FacturX(epr_EN16931), D, 0), 'count');
    Item := EntryAt(D, Agreement + '/ram:BuyerTradeParty/ram:Name');
    Check(Item.Kind = edk_RuleViolation, 'a rule violation of its own');
    CheckEqualsStr('FX-SCH-A-000030', string(Item.RuleID), 'rule');
    CheckEqualsStr('occurs 0 times; Factur-X EN16931 requires exactly 1', string(Item.Message), 'message');
    { the writer's entry before AWriterStart is not used }
    Cards(CII, epr_EN16931, D);
    D[0].RuleID := '';
    CheckEquals(1, LandrixEInvoiceCheckCIICardinality(CII, FacturX(epr_EN16931), D, D.Count), 'count again');
    CheckEquals(2, Integer(D.Count), 'a second entry: ' + string(D.ToText));
    CheckEqualsStr('', string(D[0].RuleID), 'the writer''s entry keeps no identifier');
    Check(D[1].Kind = edk_RuleViolation, 'a rule violation of its own');
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.BuyerTradeParty.Name := 'Buyer';

    { a required attribute }
    ID.Value := '4000001123452';
    ID.SchemeID := '';
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.SellerTradeParty.GlobalID.Add(ID);
    CheckEqualsStr('FX-SCH-A-000440', Cards(CII, epr_EN16931, D), 'scheme of the global identifier');
    Item := EntryAt(D, Agreement + '/ram:SellerTradeParty/ram:GlobalID/@schemeID');
    Check(Item.Kind = edk_MissingElement, 'the writer''s entry');
    D.Clear;
    LandrixEInvoiceCheckCIICardinality(CII, FacturX(epr_EN16931), D, 0);
    CheckEqualsStr('attribute missing; Factur-X EN16931 requires it', string(D[0].Message), 'attribute message');
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.SellerTradeParty.GlobalID.Clear;

    { MINIMUM requires the buyer's legal registration identifier, the field
      table does not: the writer reports nothing }
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.BuyerTradeParty.SpecifiedLegalOrganization.
      ID.Value := '';
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.BuyerTradeParty.SpecifiedLegalOrganization.
      ID.SchemeID := '';
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.BuyerTradeParty.SpecifiedLegalOrganization.
      TradingBusinessName := 'Buyer Trading';
    CheckEqualsStr('FX-SCH-A-000408', Cards(CII, epr_Minimum, D), 'MINIMUM legal organization without ID');
    Item := EntryAt(D, Agreement + '/ram:BuyerTradeParty/ram:SpecifiedLegalOrganization/ram:ID');
    Check(Item.Kind = edk_RuleViolation, 'a rule violation of its own');
  finally
    CII.Free;
    D.Free;
  end;
end;

{ The context conditions choose the identifier: allowance or charge, the
  document type code 130, 50 or 916; another indicator or type code leaves
  the writer's entry without identifier. }
procedure TestConditions;
var
  CII: TLandrixCIIInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Charge: TLandrixCIITradeAllowanceCharge;
  Document: TLandrixCIIReferencedDocument;
  Path: string;
  First, Second: TLandrixEInvoiceDiagnostic;
  I: TLandrixEInvoiceListIndex;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  CII := MappedCII(epr_EN16931);
  try
    Path := Settlement + '/ram:SpecifiedTradeAllowanceCharge/ram:ActualAmount';
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.SpecifiedTradeAllowanceCharge.Clear;
    Charge := CII.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.SpecifiedTradeAllowanceCharge.Add;
    Charge.ChargeIndicator := 'false';
    Charge.Reason := 'Discount';
    Cards(CII, epr_EN16931, D);
    CheckEqualsStr('FX-SCH-A-000184', string(EntryAt(D, Path).RuleID), 'allowance');
    Charge.ChargeIndicator := 'true';
    Cards(CII, epr_EN16931, D);
    CheckEqualsStr('FX-SCH-A-000478', string(EntryAt(D, Path).RuleID), 'charge');
    Charge.ChargeIndicator := '1';
    Cards(CII, epr_EN16931, D);
    CheckEqualsStr('', string(EntryAt(D, Path).RuleID), 'indicator 1 selects no assert');
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.SpecifiedTradeAllowanceCharge.Clear;

    Path := Agreement + '/ram:AdditionalReferencedDocument/ram:IssuerAssignedID';
    Document := CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.AdditionalReferencedDocument.Add;
    Document.Name := 'Timesheet';
    Document.TypeCode := '916';
    Cards(CII, epr_EN16931, D);
    CheckEqualsStr('FX-SCH-A-000563', string(EntryAt(D, Path).RuleID), 'type 916');
    Document.TypeCode := '130';
    Cards(CII, epr_EN16931, D);
    CheckEqualsStr('FX-SCH-A-000557', string(EntryAt(D, Path).RuleID), 'type 130');
    Document.TypeCode := '50';
    Cards(CII, epr_EN16931, D);
    CheckEqualsStr('FX-SCH-A-000560', string(EntryAt(D, Path).RuleID), 'type 50');
    Document.TypeCode := '999';
    Cards(CII, epr_EN16931, D);
    CheckEqualsStr('', string(EntryAt(D, Path).RuleID), 'type 999 selects no assert');
    { two documents without identifier: the assert of the second one tags
      the writer's entry of the second one, not the first }
    Document := CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.AdditionalReferencedDocument.Add;
    Document.Name := 'Report';
    Document.TypeCode := '916';
    Cards(CII, epr_EN16931, D);
    Second := nil;
    First := nil;
    for I := 0 to D.Count - 1 do
      if D[I].Path = TLandrixEInvoiceString(Path) then
        if First = nil then
          First := D[I]
        else
          Second := D[I];
    Check((First <> nil) and (Second <> nil), 'two entries: ' + string(D.ToText));
    if (First <> nil) and (Second <> nil) then
    begin
      CheckEqualsStr('', string(First.RuleID), 'the first document (type 999)');
      CheckEqualsStr('FX-SCH-A-000563', string(Second.RuleID), 'the second document (type 916)');
    end;
  finally
    CII.Free;
    D.Free;
  end;
end;

{ LandrixEInvoiceCheckCIICardinalityRule checks one identifier; an
  identifier of another profile holds, an unknown one raises. }
procedure TestRule;
var
  CII: TLandrixCIIInvoice;
  D: TLandrixEInvoiceDiagnostics;
begin
  D := TLandrixEInvoiceDiagnostics.Create;
  CII := MappedCII(epr_EN16931);
  try
    Check(LandrixEInvoiceCheckCIICardinalityRule(CII, FacturX(epr_EN16931), 'FX-SCH-A-000576', nil), 'holds');
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.SellerTradeParty.DefinedTradeContact.Add.
      PersonName := 'Second';
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.BuyerTradeParty.Name := '';
    Check(not LandrixEInvoiceCheckCIICardinalityRule(CII, FacturX(epr_EN16931), 'FX-SCH-A-000576', D), 'violated');
    CheckEqualsStr('FX-SCH-A-000576', RulesOf(D), 'only this rule reported');
    Check(LandrixEInvoiceCheckCIICardinalityRule(CII, FacturX(epr_Extended), 'FX-SCH-A-000576', nil), 'other profile');
    { asserts the model cannot break: the seller, the type code a type 130
      condition selects }
    Check(LandrixEInvoiceCheckCIICardinalityRule(CII, FacturX(epr_EN16931), 'FX-SCH-A-000027', nil), 'always met');
    Check(LandrixEInvoiceCheckCIICardinalityRule(CII, FacturX(epr_EN16931), 'FX-SCH-A-000558', nil),
      'met by its condition');
    try
      LandrixEInvoiceCheckCIICardinalityRule(CII, FacturX(epr_EN16931), 'FX-SCH-A-999999', nil);
      FailNotRaised('ELandrixEInvoiceError for an unknown rule');
    except
      on ELandrixEInvoiceError do ;
    end;
  finally
    CII.Free;
    D.Free;
  end;
end;

{ the complete invoice of the check tests, mapped to XRechnung CII }
function MappedXRechnungCII: TLandrixCIIInvoice;
var
  Invoice: TLandrixInvoice;
begin
  Invoice := TLandrixInvoice.Create;
  try
    FillComplete(Invoice);
    Result := LandrixEInvoiceInvoiceToCII(Invoice, XRechnung(esy_CII), nil);
  finally
    Invoice.Free;
  end;
end;

{ the entries of D with the rule identifier ARuleID }
function CountRule(D: TLandrixEInvoiceDiagnostics; const ARuleID: string): Integer;
var
  I: TLandrixEInvoiceListIndex;
begin
  Result := 0;
  for I := 0 to D.Count - 1 do
    if D[I].RuleID = TLandrixEInvoiceString(ARuleID) then
      Inc(Result);
end;

{ XRechnung CII (rule set ers_CEN1316) checks the CII-SR count asserts of
  EN 16931 with their severity, also over a path of two elements and with
  the type code of a referenced document as written or with white space
  collapsed; the Factur-X profiles check the CII-SR asserts of their own
  schematron only. }
procedure TestCEN;
var
  CII: TLandrixCIIInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Item: TLandrixEInvoiceDiagnostic;
  Doc: TLandrixCIIReferencedDocument;
  Spec: TLandrixEInvoiceSpec;
  Amount: TLandrixCIIAmount;
  TaxDate: TLandrixCIIDate;
  Tax: TLandrixCIITradeTax;
  Party: TLandrixCIITradeParty;
  Contact: TLandrixCIITradeContact;
begin
  Spec := XRechnung(esy_CII);
  D := TLandrixEInvoiceDiagnostics.Create;
  CII := MappedXRechnungCII;
  try
    CheckEqualsStr('', CardsOf(CII, Spec, D), 'complete invoice: ' + string(D.ToText));

    { an upper bound over a path: the seller's contacts }
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.SellerTradeParty.DefinedTradeContact.Add.
      PersonName := 'Second';
    CheckEqualsStr('CII-SR-455', CardsOf(CII, Spec, D), 'two seller contacts');
    Item := EntryAt(D, Agreement + '/ram:SellerTradeParty/ram:DefinedTradeContact');
    Check(Item.Kind = edk_RuleViolation, 'a rule violation');
    Check(Item.Severity = eds_Error, 'fatal: error');
    CheckEqualsStr('occurs 2 times; EN 16931 (CII) allows at most 1', string(Item.Message), 'message');
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.SellerTradeParty.DefinedTradeContact.Delete(1);

    { CII-SR-465/466: a person name and a department name in the contacts of
      the seller (also in different contacts) or of the buyer; errors in
      XRechnung and in Factur-X EN16931, not in EXTENDED }
    Party := CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.SellerTradeParty;
    Party.DefinedTradeContact.Clear;
    Party.DefinedTradeContact.Add.PersonName := 'Person';
    CheckEqualsStr('', CardsOf(CII, Spec, D), 'a person name only');
    Party.DefinedTradeContact.Add.DepartmentName := 'Sales';
    { two contacts: also CII-SR-455 }
    CheckEqualsStr('CII-SR-455 CII-SR-465', CardsOf(CII, Spec, D), 'person and department in two contacts');
    Cards(CII, epr_EN16931, D);
    CheckEquals(1, CountRule(D, 'CII-SR-465'), 'Factur-X EN16931: ' + string(D.ToText));
    Cards(CII, epr_Extended, D);
    CheckEquals(0, CountRule(D, 'CII-SR-465'), 'not in Factur-X EXTENDED');
    Party.DefinedTradeContact.Delete(1);
    Party.DefinedTradeContact[0].DepartmentName := ' ';
    CheckEqualsStr('', CardsOf(CII, Spec, D), 'a blank department name is not written');
    Party.DefinedTradeContact[0].DepartmentName := '';
    Party := CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.BuyerTradeParty;
    Party.DefinedTradeContact.Clear;
    Contact := Party.DefinedTradeContact.Add;
    Contact.PersonName := 'Person';
    Contact.DepartmentName := 'Purchasing';
    CheckEqualsStr('CII-SR-466', CardsOf(CII, Spec, D), 'person and department of the buyer');
    Item := EntryAt(D, Agreement + '/ram:BuyerTradeParty/ram:DefinedTradeContact');
    Check(Item.Kind = edk_RuleViolation, 'CII-SR-466 is a rule violation');
    Check(Item.Severity = eds_Error, 'CII-SR-466 is an error in XRechnung');
    CheckEqualsStr('ram:DefinedTradeContact/ram:PersonName and ram:DefinedTradeContact/ram:DepartmentName ' +
      'both occur; EN 16931 (CII) allows only one of them', string(Item.Message), 'pair message');
    Contact.DepartmentName := '';
    CheckEqualsStr('', CardsOf(CII, Spec, D), 'a person name of the buyer only');

    { warnings of the schematron the XRechnung configuration makes errors:
      two payment terms, both with a description }
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.SpecifiedTradePaymentTerms.Clear;
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.SpecifiedTradePaymentTerms.Add.Description :=
      'First';
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.SpecifiedTradePaymentTerms.Add.Description :=
      'Second';
    CheckEqualsStr('CII-SR-452 CII-SR-453', CardsOf(CII, Spec, D), 'two payment terms');
    Item := EntryAt(D, Settlement + '/ram:SpecifiedTradePaymentTerms/ram:Description');
    Check(Item.Severity = eds_Error, 'CII-SR-453 is an error in XRechnung');
    CheckEqualsStr('occurs 2 times; EN 16931 (CII) allows at most 1', string(Item.Message), 'warning message');
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.SpecifiedTradePaymentTerms.Delete(1);
    CheckEqualsStr('', CardsOf(CII, Spec, D), 'one payment term');

    { a path whose second step occurs once in each entry: one tax point
      date in all VAT breakdown entries together }
    TaxDate.Value := '20261217';
    TaxDate.Format := '102';
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.ApplicableTradeTax[0].TaxPointDate := TaxDate;
    CheckEqualsStr('', CardsOf(CII, Spec, D), 'one tax point date');
    Tax := CII.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.ApplicableTradeTax.Add;
    Tax.TaxPointDate := TaxDate;
    CardsOf(CII, Spec, D);
    CheckEquals(1, CountRule(D, 'CII-SR-461'), 'two tax point dates: ' + string(D.ToText));
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.ApplicableTradeTax.Delete(
      CII.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.ApplicableTradeTax.Count - 1);
    TaxDate.Value := '';
    TaxDate.Format := '';
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeSettlement.ApplicableTradeTax[0].TaxPointDate := TaxDate;

    { the type code: '50' as written (CII-SR-457), '916' with white space
      collapsed (CII-SR-475) }
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.AdditionalReferencedDocument.Clear;
    Doc := CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.AdditionalReferencedDocument.Add;
    Doc.IssuerAssignedID.Value := 'T1';
    Doc.TypeCode := '50';
    Doc := CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.AdditionalReferencedDocument.Add;
    Doc.IssuerAssignedID.Value := 'T2';
    Doc.TypeCode := '50';
    CheckEqualsStr('CII-SR-457', CardsOf(CII, Spec, D), 'two tenders');
    CheckEqualsStr('occurs 2 times with ram:TypeCode ''50''; EN 16931 (CII) allows at most 1',
      string(EntryAt(D, Agreement + '/ram:AdditionalReferencedDocument').Message), 'filter message');
    Cards(CII, epr_EN16931, D);
    CheckEquals(0, CountRule(D, 'CII-SR-457'), 'two tenders: not in Factur-X');
    Doc.TypeCode := ' 50';
    CheckEqualsStr('', CardsOf(CII, Spec, D), 'a type code with a blank is no tender');
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.AdditionalReferencedDocument.Clear;
    Doc := CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.AdditionalReferencedDocument.Add;
    Doc.IssuerAssignedID.Value := 'A1';
    Doc.TypeCode := '916';
    Doc.Name := 'First';
    Doc := CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.AdditionalReferencedDocument.Add;
    Doc.IssuerAssignedID.Value := 'A2';
    Doc.TypeCode := ' 916 ';
    Doc.Name := 'Second';
    CheckEqualsStr('CII-SR-475', CardsOf(CII, Spec, D), 'two attachment descriptions');
    Item := EntryAt(D, Agreement + '/ram:AdditionalReferencedDocument/ram:Name');
    Check(Item.Severity = eds_Info, 'CII-SR-475 is an information in XRechnung');
    { the Factur-X EN16931 schematron has CII-SR-475 as a warning, BASIC
      does not have it }
    Check(Pos('CII-SR-475', Cards(CII, epr_EN16931, D)) > 0, 'Factur-X EN16931: ' + string(D.ToText));
    Check(EntryAt(D, Agreement + '/ram:AdditionalReferencedDocument/ram:Name').Severity = eds_Warning,
      'CII-SR-475 is a warning in Factur-X');
    Cards(CII, epr_Basic, D);
    CheckEquals(0, CountRule(D, 'CII-SR-475'), 'not in Factur-X BASIC');
    Doc.Name := '';
    CheckEqualsStr('', CardsOf(CII, Spec, D), 'one attachment description');
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.AdditionalReferencedDocument.Clear;

    { a lower bound over a path: no net price; its own entry (with a gross
      price: an empty agreement is not written, the assert has no context) }
    CII.SupplyChainTradeTransaction.IncludedSupplyChainTradeLineItem[0].SpecifiedLineTradeAgreement.
      NetPriceProductTradePrice.Clear;
    CardsOf(CII, Spec, D);
    CheckEquals(0, CountRule(D, 'CII-SR-439'), 'no agreement: ' + string(D.ToText));
    Amount.Value := '10.00';
    Amount.CurrencyID := '';
    CII.SupplyChainTradeTransaction.IncludedSupplyChainTradeLineItem[0].SpecifiedLineTradeAgreement.
      GrossPriceProductTradePrice.Add.ChargeAmount := Amount;
    CardsOf(CII, Spec, D);
    CheckEquals(1, CountRule(D, 'CII-SR-439'), 'no net price: ' + string(D.ToText));
    Item := EntryAt(D, LineAgreement + '/ram:NetPriceProductTradePrice/ram:ChargeAmount');
    Check(Item.Kind = edk_RuleViolation, 'no writer entry taken over');
    CheckEqualsStr('occurs 0 times; EN 16931 (CII) requires exactly 1', string(Item.Message), 'lower bound message');

    { two net prices (D16B allows one, the model a list): exactly one and
      at most one net price amount }
    CII.SupplyChainTradeTransaction.IncludedSupplyChainTradeLineItem[0].SpecifiedLineTradeAgreement.
      NetPriceProductTradePrice.Add.ChargeAmount := Amount;
    CII.SupplyChainTradeTransaction.IncludedSupplyChainTradeLineItem[0].SpecifiedLineTradeAgreement.
      NetPriceProductTradePrice.Add.ChargeAmount := Amount;
    CheckEqualsStr('CII-SR-439 CII-SR-441', CardsOf(CII, Spec, D), 'two net prices: ' + string(D.ToText));
  finally
    CII.Free;
  end;

  CII := MappedXRechnungCII;
  try
    { a fatal lower bound on a child takes over the writer's entry }
    CII.ExchangedDocument.TypeCode := '';
    CheckEqualsStr('CII-SR-014', CardsOf(CII, Spec, D), 'no document type code: ' + string(D.ToText));
    Item := EntryAt(D, '/rsm:CrossIndustryInvoice/rsm:ExchangedDocument/ram:TypeCode');
    Check(Item.Kind = edk_MissingElement, 'the writer''s entry');
    CII.ExchangedDocument.TypeCode := '380';

    { a lower bound without a writer entry adds an entry of its own: no
      line VAT (a warning of the schematron, an error in XRechnung) }
    CII.SupplyChainTradeTransaction.IncludedSupplyChainTradeLineItem[0].SpecifiedLineTradeSettlement.
      ApplicableTradeTax.Clear;
    CardsOf(CII, Spec, D);
    CheckEquals(1, CountRule(D, 'CII-SR-454'), 'no line VAT: ' + string(D.ToText));
    Item := EntryAt(D, '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/' +
      'ram:IncludedSupplyChainTradeLineItem/ram:SpecifiedLineTradeSettlement/ram:ApplicableTradeTax');
    Check(Item.Severity = eds_Error, 'CII-SR-454 is an error in XRechnung');

    { one rule: CII-SR asserts of EN 16931 belong to XRechnung CII; an
      assert the model cannot break holds; a value rule is unknown here }
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.SellerTradeParty.DefinedTradeContact.Add.
      PersonName := 'Second';
    D.Clear;
    Check(not LandrixEInvoiceCheckCIICardinalityRule(CII, Spec, 'CII-SR-455', D), 'violated');
    CheckEqualsStr('CII-SR-455', RulesOf(D), 'only this rule');
    Check(LandrixEInvoiceCheckCIICardinalityRule(CII, FacturX(epr_EN16931), 'CII-SR-455', nil), 'not in Factur-X');
    Check(LandrixEInvoiceCheckCIICardinalityRule(CII, Spec, 'CII-SR-477', nil), 'always met');
    try
      LandrixEInvoiceCheckCIICardinalityRule(CII, Spec, 'CII-SR-467', nil);
      FailNotRaised('ELandrixEInvoiceError for a value rule');
    except
      on ELandrixEInvoiceError do ;
    end;
  finally
    CII.Free;
    D.Free;
  end;
end;

{ LandrixEInvoiceCheckCII and the facade report one entry per missing
  element, with the identifier unless eio_NoRuleCheck is given, and the
  upper bounds; reading with eio_CheckOnRead reports both as rule
  violations. }
procedure TestIntegration;
var
  CII: TLandrixCIIInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Target: TLandrixEInvoiceTarget;
  Reg: TLandrixCIITaxRegistration;
  Xml: TLandrixXmlUtf8;
  Doc: TLandrixEInvoiceDocument;
begin
  Target := TLandrixEInvoiceTargets.FacturX('1.10', epr_EN16931);
  D := TLandrixEInvoiceDiagnostics.Create;
  CII := MappedCII(epr_EN16931);
  try
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.BuyerTradeParty.Name := '';
    CheckEquals(1, LandrixEInvoiceCheckCII(CII, FacturX(epr_EN16931), D), 'CheckCII: ' + string(D.ToText));
    CheckEqualsStr('FX-SCH-A-000030', RulesOf(D), 'CheckCII rule');
    Check(D[0].Kind = edk_MissingElement, 'the writer''s entry');
    D.Clear;
    CheckEquals(1, TLandrixEInvoice.Check(CII, Target, [], D), 'facade, CII model: ' + string(D.ToText));
    CheckEqualsStr('FX-SCH-A-000030', RulesOf(D), 'facade rule');
    D.Clear;
    CheckEquals(1, TLandrixEInvoice.Check(CII, Target, [eio_NoRuleCheck], D), 'no rule check');
    CheckEqualsStr('', RulesOf(D), 'no rule check: no identifier');

    Reg := CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.SellerTradeParty.
      SpecifiedTaxRegistration.Add;
    Reg.ID.Value := 'DE999999999';
    Reg.ID.SchemeID := 'VA';
    D.Clear;
    CheckEquals(2, TLandrixEInvoice.Check(CII, Target, [], D), 'facade, upper bound: ' + string(D.ToText));
    CheckEqualsStr('FX-SCH-A-000030 FX-SCH-A-000033', RulesOf(D), 'facade rules');
    Xml := TLandrixEInvoice.SaveToUtf8(CII, Target, [eio_NoRuleCheck, eio_WriteDespiteErrors]);
  finally
    CII.Free;
  end;
  try
    Doc := TLandrixEInvoice.LoadFromUtf8(Xml, [eio_CheckOnRead]);
    try
      Check(Pos('FX-SCH-A-000030', RulesOf(Doc.Diagnostics)) > 0, 'FX-SCH-A-000030 on read: ' +
        string(Doc.Diagnostics.ToText));
      Check(Pos('FX-SCH-A-000033', RulesOf(Doc.Diagnostics)) > 0, 'FX-SCH-A-000033 on read');
    finally
      Doc.Free;
    end;
  finally
    D.Free;
  end;
end;

procedure Register;
begin
  RegisterTest('CIICardinalityRules.Complete', TestComplete);
  RegisterTest('CIICardinalityRules.UpperBounds', TestUpperBounds);
  RegisterTest('CIICardinalityRules.LowerBounds', TestLowerBounds);
  RegisterTest('CIICardinalityRules.Conditions', TestConditions);
  RegisterTest('CIICardinalityRules.Rule', TestRule);
  RegisterTest('CIICardinalityRules.CEN', TestCEN);
  RegisterTest('CIICardinalityRules.Integration', TestIntegration);
end;

end.
