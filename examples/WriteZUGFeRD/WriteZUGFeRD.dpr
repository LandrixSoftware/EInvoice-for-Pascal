{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ Example: write an invoice as ZUGFeRD 2.6 / Factur-X 1.10 (always CII) in
  the profiles EN 16931 and EXTENDED, and set a field that only EXTENDED
  has and the semantic model does not hold, through the CII syntax model.

  Usage: WriteZUGFeRD [output-folder]

  Writes zugferd-en16931.xml and zugferd-extended.xml. Exit code 0 when both
  files were written. }

program WriteZUGFeRD;

{$IFDEF FPC}
  {$MODE DELPHI}
{$ENDIF}
{$IFDEF MSWINDOWS}
  {$APPTYPE CONSOLE}
{$ENDIF}

uses
  {$IFDEF UNIX}
  cwstring,
  {$ENDIF}
  SysUtils,
  LandrixEInvoiceTypes,
  LandrixEInvoiceCodes,
  LandrixEInvoiceDiagnostics,
  LandrixEInvoiceSpecs,
  LandrixEInvoiceInvoice,
  LandrixEInvoiceCII,
  LandrixEInvoice;

{ The invoice: seller, buyer, two lines with 19 % VAT, SEPA credit transfer.
  Line amounts, VAT breakdown and totals are calculated afterwards. }
procedure FillInvoice(Invoice: TLandrixInvoice);
var
  Party: TLandrixInvoiceAccountingParty;
  Line: TLandrixInvoiceLine;
  Payment: TLandrixInvoicePaymentType;
begin
  Invoice.InvoiceNumber := 'RE-2026-0002';
  Invoice.InvoiceIssueDate := EncodeDate(2026, 10, 22);
  Invoice.InvoiceDueDate := EncodeDate(2026, 11, 21);
  Invoice.InvoiceTypeCode := itc_CommercialInvoice;
  Invoice.InvoiceCurrencyCode := 'EUR';
  { BT-13 purchase order reference }
  Invoice.PurchaseOrderReference := 'PO-4711';
  Invoice.PaymentTermNetNote := 'Payable within 30 days without deduction.';
  { BT-X-2, a field of the model that only Factur-X EXTENDED allows: the
    EN 16931 profile leaves it out with a warning }
  Invoice.DocumentName := 'RECHNUNG';
  { BT-72; between German parties every line needs a delivery date or a
    period (BR-FX-DE-04, a warning) }
  Invoice.DeliveryInformation.ActualDeliveryDate := EncodeDate(2026, 10, 20);

  Party := Invoice.AccountingSupplierParty;
  Party.RegistrationName := 'Example Seller GmbH';
  Party.Address.StreetName := 'Market Street 1';
  Party.Address.City := 'Berlin';
  Party.Address.PostalZone := '10115';
  Party.Address.CountryCode := 'DE';
  Party.VATCompanyID := 'DE123456789';

  Party := Invoice.AccountingCustomerParty;
  Party.RegistrationName := 'Example Buyer AG';
  Party.Address.StreetName := 'Harbour Road 5';
  Party.Address.City := 'Hamburg';
  Party.Address.PostalZone := '20095';
  Party.Address.CountryCode := 'DE';

  Line := Invoice.InvoiceLines.AddInvoiceLine;
  Line.ID := '1';
  Line.Name := 'Printer paper A4, 500 sheets';
  Line.Quantity := 10;
  Line.UnitCode := iuc_piece;
  Line.NetPriceAmount := 4.5;
  Line.TaxCategory := idtfcc_S_StandardRate;
  Line.TaxPercent := 19;

  Line := Invoice.InvoiceLines.AddInvoiceLine;
  Line.ID := '2';
  Line.Name := 'Delivery';
  Line.Quantity := 1;
  Line.UnitCode := iuc_piece;
  Line.NetPriceAmount := 15;
  Line.TaxCategory := idtfcc_S_StandardRate;
  Line.TaxPercent := 19;

  Payment := Invoice.PaymentTypes.AddPaymentType;
  Payment.PaymentMeansCode := ipmc_SEPACreditTransfer;
  Payment.FinancialAccount := 'DE02120300000000202051';
end;

procedure PrintMessages(D: TLandrixEInvoiceDiagnostics);
begin
  if D.Count > 0 then
    WriteLn(string(D.ToText));
end;

{ EN 16931 profile: straight from the semantic model. Writing checks the
  business rules and the profile and refuses an invoice with errors. }
function WriteEN16931(Invoice: TLandrixInvoice; const AFileName: TLandrixEInvoiceString): Boolean;
var
  Target: TLandrixEInvoiceTarget;
  D: TLandrixEInvoiceDiagnostics;
begin
  Result := False;
  Target := TLandrixEInvoiceTargets.ZUGFeRD('2.6', epr_EN16931);
  D := TLandrixEInvoiceDiagnostics.Create;
  try
    try
      TLandrixEInvoice.SaveToFile(Invoice, AFileName, Target, [], D);
      WriteLn('Written: ', string(AFileName), ' (', string(LandrixEInvoiceTargetToStr(Target)), ')');
      { here: the document name (BT-X-2) left out, not in this profile }
      PrintMessages(D);
      Result := True;
    except
      on E: ELandrixEInvoiceWriteError do
      begin
        WriteLn('Refused: ', E.Message);
        PrintMessages(E.Diagnostics);
      end;
      on E: Exception do
        WriteLn('Not written: ', E.Message);
    end;
  finally
    D.Free;
  end;
end;

{ EXTENDED profile: the business rules need the semantic model, so they are
  checked first; ToCII only maps. Then a field the semantic model does not
  hold is set in the CII syntax model: the package quantity of the first
  line (BT-X-47, ram:PackageQuantity). Writing a syntax model checks the
  profile, the required elements and the Factur-X code lists. }
function WriteExtended(Invoice: TLandrixInvoice; const AFileName: TLandrixEInvoiceString): Boolean;
var
  Target: TLandrixEInvoiceTarget;
  D: TLandrixEInvoiceDiagnostics;
  CII: TLandrixCIIInvoice;
  Item: TLandrixCIISupplyChainTradeLineItem;
begin
  Result := False;
  Target := TLandrixEInvoiceTargets.ZUGFeRD('2.6', epr_Extended);
  D := TLandrixEInvoiceDiagnostics.Create;
  try
    try
      if TLandrixEInvoice.Check(Invoice, Target, [], D) > 0 then
      begin
        WriteLn('Refused by the business rules:');
        PrintMessages(D);
        Exit;
      end;
      CII := TLandrixEInvoice.ToCII(Invoice, Target, D);
      try
        Item := CII.SupplyChainTradeTransaction.IncludedSupplyChainTradeLineItem[0];
        { 10 pieces in 2 packages (UN/ECE Recommendation 21: XPK = package) }
        Item.SpecifiedLineTradeDelivery.PackageQuantity.Value := '2';
        Item.SpecifiedLineTradeDelivery.PackageQuantity.UnitCode := 'XPK';
        TLandrixEInvoice.SaveToFile(CII, AFileName, Target, [], D);
      finally
        CII.Free;
      end;
      WriteLn('Written: ', string(AFileName), ' (', string(LandrixEInvoiceTargetToStr(Target)), ')');
      PrintMessages(D);
      Result := True;
    except
      on E: ELandrixEInvoiceWriteError do
      begin
        WriteLn('Refused: ', E.Message);
        PrintMessages(E.Diagnostics);
      end;
      on E: Exception do
        WriteLn('Not written: ', E.Message);
    end;
  finally
    D.Free;
  end;
end;

var
  Invoice: TLandrixInvoice;
  D: TLandrixEInvoiceDiagnostics;
  Folder: TLandrixEInvoiceString;
  Ok: Boolean;
begin
  Folder := '';
  if ParamCount > 0 then
    Folder := TLandrixEInvoiceString(IncludeTrailingPathDelimiter(ParamStr(1)));
  Invoice := TLandrixInvoice.Create;
  try
    FillInvoice(Invoice);
    { 45 + 15 = 60 net, 11.40 VAT, 71.40 payable }
    D := TLandrixEInvoiceDiagnostics.Create;
    try
      if (TLandrixEInvoice.CalculateLineAmounts(Invoice, D) > 0) or
         (TLandrixEInvoice.CalculateTotals(Invoice, D) > 0) then
      begin
        WriteLn('Not calculated: ', string(D.ToText));
        ExitCode := 1;
        Exit;
      end;
    finally
      D.Free;
    end;
    Ok := WriteEN16931(Invoice, Folder + 'zugferd-en16931.xml');
    Ok := WriteExtended(Invoice, Folder + 'zugferd-extended.xml') and Ok;
  finally
    Invoice.Free;
  end;
  if not Ok then
    ExitCode := 1;
end.
