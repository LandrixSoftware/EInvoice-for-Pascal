{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ Tests for the generated Factur-X cardinality asserts
  (LandrixEInvoiceCIICardinalityRules): a complete invoice passes every
  profile; an upper bound is a rule violation of its own; a lower bound
  gives the writer's missing element entry the assert identifier, and is a
  rule violation where the writer reports nothing; the conditions of the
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

{ the CII writer of AProfile, then the cardinality check (as
  LandrixEInvoiceCheckCII runs them); the rule identifiers }
function Cards(ACII: TLandrixCIIInvoice; AProfile: TLandrixEInvoiceProfile; D: TLandrixEInvoiceDiagnostics): string;
var
  W: TLandrixXmlWriter;
begin
  D.Clear;
  W := TLandrixXmlWriter.Create;
  try
    LandrixEInvoiceWriteCII(ACII, W, D, AProfile);
  finally
    W.Free;
  end;
  LandrixEInvoiceCheckCIICardinality(ACII, AProfile, D, 0);
  Result := RulesOf(D);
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
        CheckEquals(0, LandrixEInvoiceCheckCIICardinality(CII, epr_None, nil, 0), 'no Factur-X profile');
        CheckEquals(0, LandrixEInvoiceCheckCIICardinality(CII, epr_XRechnung, nil, 0), 'XRechnung');
        CheckEquals(1, LandrixEInvoiceCheckCIICardinality(CII, FacturXProfiles[I], nil, 0), 'nil diagnostics');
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
    CheckEquals(1, LandrixEInvoiceCheckCIICardinality(CII, epr_EN16931, D, 0), 'count');
    Item := EntryAt(D, Agreement + '/ram:BuyerTradeParty/ram:Name');
    Check(Item.Kind = edk_RuleViolation, 'a rule violation of its own');
    CheckEqualsStr('FX-SCH-A-000030', string(Item.RuleID), 'rule');
    CheckEqualsStr('occurs 0 times; Factur-X EN16931 requires exactly 1', string(Item.Message), 'message');
    { the writer's entry before AWriterStart is not used }
    Cards(CII, epr_EN16931, D);
    D[0].RuleID := '';
    CheckEquals(1, LandrixEInvoiceCheckCIICardinality(CII, epr_EN16931, D, D.Count), 'count again');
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
    LandrixEInvoiceCheckCIICardinality(CII, epr_EN16931, D, 0);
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
    Check(LandrixEInvoiceCheckCIICardinalityRule(CII, epr_EN16931, 'FX-SCH-A-000576', nil), 'holds');
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.SellerTradeParty.DefinedTradeContact.Add.
      PersonName := 'Second';
    CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement.BuyerTradeParty.Name := '';
    Check(not LandrixEInvoiceCheckCIICardinalityRule(CII, epr_EN16931, 'FX-SCH-A-000576', D), 'violated');
    CheckEqualsStr('FX-SCH-A-000576', RulesOf(D), 'only this rule reported');
    Check(LandrixEInvoiceCheckCIICardinalityRule(CII, epr_Extended, 'FX-SCH-A-000576', nil), 'other profile');
    { asserts the model cannot break: the seller, the type code a type 130
      condition selects }
    Check(LandrixEInvoiceCheckCIICardinalityRule(CII, epr_EN16931, 'FX-SCH-A-000027', nil), 'always met');
    Check(LandrixEInvoiceCheckCIICardinalityRule(CII, epr_EN16931, 'FX-SCH-A-000558', nil), 'met by its condition');
    try
      LandrixEInvoiceCheckCIICardinalityRule(CII, epr_EN16931, 'FX-SCH-A-999999', nil);
      FailNotRaised('ELandrixEInvoiceError for an unknown rule');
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
  RegisterTest('CIICardinalityRules.Integration', TestIntegration);
end;

end.
