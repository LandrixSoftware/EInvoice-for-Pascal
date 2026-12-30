# Moving from ZUGFeRD-for-Delphi: field by field

[Deutsch](de/compat-zugferd-fields.md)

Where each property of `TZUGFeRDInvoiceDescriptor` goes in this library: the business term (BT) and
the field of `TLandrixInvoice`, or of the CII syntax model where `TLandrixInvoice` has none. The
element a property becomes is the one the ZUGFeRD 2.x CII writer of ZUGFeRD-for-Delphi writes
(`intf.ZUGFeRDInvoiceDescriptor23CIIWriter.pas`); the field is the one the CII reader and writer of
this library use for that element (`source/LandrixEInvoiceMapCII.pas`). See
[Moving from ZUGFeRD-for-Delphi](compat-zugferd.md) for reading, writing, checking and PDF.

Conventions:

- `Desc` is the `TZUGFeRDInvoiceDescriptor`, `Item` a `TZUGFeRDTradeLineItem`
  (`Desc.TradeLineItems[i]`).
- `Invoice` is the `TLandrixInvoice`; lists are written `Invoice.InvoiceLines[i]...` and are filled
  with their `Add...` methods (`Invoice.InvoiceLines.AddInvoiceLine`, `Invoice.Notes.AddNote`,
  `Invoice.AllowanceCharges.AddAllowanceCharge`, `Invoice.PaymentTypes.AddPaymentType`,
  `Invoice.TaxAmountSubtotals.AddTaxAmount`, `Invoice.PrecedingInvoiceReferences.AddPrecedingInvoiceReference`,
  `Invoice.Attachments.AddAttachment(...)`, `Invoice.InvoiceLines[i].ItemAttributes.AddItemAttribute`,
  `...ItemClassifications.AddItemClassification`, `...AllowanceCharges.AddAllowanceCharge`,
  `...SubInvoiceLines.AddInvoiceLine`).
- "CII model only" means: `TLandrixInvoice` has no field; the element is reached through the CII
  syntax model `TLandrixCIIInvoice` (`Doc.CII`). Its members carry the CII element names. Short forms
  for the paths: `CII` = the `TLandrixCIIInvoice`, `HA` = `CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement`,
  `HD` = `...ApplicableHeaderTradeDelivery`, `HS` = `...ApplicableHeaderTradeSettlement`,
  `LI[i]` = `CII.SupplyChainTradeTransaction.IncludedSupplyChainTradeLineItem[i]`; `[k]` marks a list.
- "none": neither model has it, or the ZUGFeRD-for-Delphi CII writer does not write it (then nothing
  arrives in the file either).
- A BT-X term is a Factur-X EXTENDED term: EInvoice for Pascal writes it only for the EXTENDED
  profile. "(EXTENDED)" in a row marks another element EInvoice for Pascal writes in EXTENDED only.
  In which profiles the descriptor writes an element is not repeated here.

## Document header and context

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `TZUGFeRDInvoiceDescriptor.CreateInvoice(invoiceNo, invoiceDate, currency, invoiceNoAsReference)` | BT-1, BT-2, BT-5, BT-83, BT-3 | `Invoice.InvoiceNumber`, `Invoice.InvoiceIssueDate`, `Invoice.InvoiceCurrencyCode`, `Invoice.PaymentID`; type code 380 in `Invoice.InvoiceTypeCode` |
| `Desc.InvoiceNo` | BT-1 | `Invoice.InvoiceNumber` |
| `Desc.InvoiceDate` | BT-2 | `Invoice.InvoiceIssueDate` |
| `Desc.Type_` | BT-3 | `Invoice.InvoiceTypeCode` (code not in the enumeration: `Invoice.InvoiceTypeCodeOther`) |
| `Desc.Name` | BT-X-2 | `Invoice.DocumentName` (EXTENDED) |
| `Desc.Currency` | BT-5 | `Invoice.InvoiceCurrencyCode` |
| `Desc.TaxCurrency` | BT-6 | `Invoice.TaxCurrencyCode` (EInvoice for Pascal writes it whenever it differs from `Invoice.InvoiceCurrencyCode`, not in MINIMUM; the tax total in that currency, BT-111, is then required, BR-53) |
| `Desc.IsTest` | BT-X-1 | `Invoice.TestIndicator` (EXTENDED) |
| `Desc.BusinessProcess` | BT-23 | `Invoice.ProfileID` |
| `Desc.Profile` | BT-24 | no field: the target of `SaveToStream`/`SaveToFile` (`TLandrixEInvoiceTargets`), read back in `Doc.Info.Spec` |
| `Desc.GuideLine` | BT-24 | none (the 2.x CII writer writes BT-24 from `Profile`, not from `GuideLine`) |

## References

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.ReferenceOrderNo` | BT-10 | `Invoice.BuyerReference` |
| `Desc.OrderNo` | BT-13 | `Invoice.PurchaseOrderReference` |
| `Desc.OrderDate` | BT-X-147 | `Invoice.PurchaseOrderReferenceDate` (EXTENDED) |
| `Desc.SetBuyerOrderReferenceDocument(orderNo, orderDate)` | BT-13, BT-X-147 | `Invoice.PurchaseOrderReference`, `Invoice.PurchaseOrderReferenceDate` |
| `Desc.SellerOrderReferencedDocument.ID` | BT-14 | `Invoice.SellerOrderReference` |
| `Desc.SellerOrderReferencedDocument.IssueDateTime` | BT-X-146 | `Invoice.SellerOrderReferenceDate` (EXTENDED) |
| `Desc.ContractReferencedDocument.ID` | BT-12 | `Invoice.ContractDocumentReference` |
| `Desc.ContractReferencedDocument.IssueDateTime` | BT-X-148 | CII model only: `HA.ContractReferencedDocument.FormattedIssueDateTime` |
| `Desc.SetContractReferencedDocument(contractNo, contractDate)` | BT-12, BT-X-148 | `Invoice.ContractDocumentReference`; the date CII model only (row above) |
| `Desc.SpecifiedProcuringProject.ID` | BT-11 | `Invoice.ProjectReference` |
| `Desc.SpecifiedProcuringProject.Name` | BT-11-0 | CII model only: `HA.SpecifiedProcuringProject.Name` (writing a `TLandrixInvoice` puts 'Project reference' there, as the descriptor does for an empty name) |
| `Desc.SetSpecifiedProcuringProject(id, name)` | BT-11, BT-11-0 | `Invoice.ProjectReference`; the name CII model only (row above) |
| `Desc.DespatchAdviceReferencedDocument.ID` | BT-16 | `Invoice.DeliveryReceiptNumber` |
| `Desc.DespatchAdviceReferencedDocument.IssueDateTime` | BT-X-200 | `Invoice.DeliveryReceiptDate` (EXTENDED) |
| `Desc.SetDespatchAdviceReferencedDocument(no, date)` | BT-16, BT-X-200 | `Invoice.DeliveryReceiptNumber`, `Invoice.DeliveryReceiptDate` |
| `Desc.ReceivingAdviceReferencedDocument.ID` | BT-15 | `Invoice.ReceiptDocumentReference` |
| `Desc.ReceivingAdviceReferencedDocument.IssueDateTime` | BT-X-201 | CII model only: `HD.ReceivingAdviceReferencedDocument.FormattedIssueDateTime` |
| `Desc.SetReceivingAdviceReferencedDocument(no, date)` | BT-15, BT-X-201 | `Invoice.ReceiptDocumentReference`; the date CII model only |
| `Desc.DeliveryNoteReferencedDocument.ID` | BT-X-202 | `Invoice.DeliveryReceiptNumberExtended` (EXTENDED) |
| `Desc.DeliveryNoteReferencedDocument.IssueDateTime` | BT-X-203 | `Invoice.DeliveryReceiptDateExtended` (EXTENDED) |
| `Desc.SetDeliveryNoteReferenceDocument(no, date)` | BT-X-202, BT-X-203 | `Invoice.DeliveryReceiptNumberExtended`, `Invoice.DeliveryReceiptDateExtended` |
| `Desc.InvoiceReferencedDocuments[i].ID` | BT-25 | `Invoice.PrecedingInvoiceReferences[i].ID` |
| `Desc.InvoiceReferencedDocuments[i].IssueDateTime` | BT-26 | `Invoice.PrecedingInvoiceReferences[i].IssueDate` |
| `Desc.InvoiceReferencedDocuments[i].TypeCode` | BT-X-555 | CII model only: `HS.InvoiceReferencedDocument[k].TypeCode` |
| `Desc.AddInvoiceReferencedDocument(id, issueDateTime, invoiceTypeCode)` | BG-3 | `Invoice.PrecedingInvoiceReferences.AddPrecedingInvoiceReference`; the type code CII model only |
| `Desc.ReceivableSpecifiedTradeAccountingAccounts[i].TradeAccountID` | BT-19 | `Invoice.BuyerAccountingReference` (one value; the descriptor writes several in BASIC WL and EXTENDED only: reading keeps the first and reports the others as not mapped, they stay in the CII model) |
| `Desc.ReceivableSpecifiedTradeAccountingAccounts[i].TradeAccountTypeCode` | BT-X-290 | CII model only: `HS.ReceivableSpecifiedTradeAccountingAccount[k].TypeCode` |
| `Desc.AddReceivableSpecifiedTradeAccountingAccount(accountID, accountTypeCode)` | BT-19, BT-X-290 | `Invoice.BuyerAccountingReference`; the type code CII model only |
| `Desc.SellerReferenceNo` | BT-X-204 | CII model only: `HS.InvoiceIssuerReference` |

## Seller (BG-4)

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.SetSeller(name, postcode, city, street, country, id, globalID, legalOrganization, description)` | BG-4 | the fields of `Invoice.AccountingSupplierParty` in the rows below |
| `Desc.Seller.Name` | BT-27 | `Invoice.AccountingSupplierParty.RegistrationName` (not `.Name`, which is BT-28) |
| `Desc.Seller.Description` | BT-33 | `Invoice.AccountingSupplierParty.AdditionalLegalInformationSeller` |
| `Desc.Seller.ID.ID` | BT-29 | `Invoice.AccountingSupplierParty.IdentifierSellerBuyer` (the writer leaves `ID.SchemeID` out) |
| `Desc.Seller.GlobalID.ID` | BT-29-0 | `Invoice.AccountingSupplierParty.GlobalIdentifierSellerBuyer` (the descriptor writes it only with a scheme) |
| `Desc.Seller.GlobalID.SchemeID` | BT-29-1 | `Invoice.AccountingSupplierParty.GlobalIdentifierSellerBuyerSchemeID` (empty: 0088) |
| `Desc.Seller.SpecifiedLegalOrganization.ID.ID` | BT-30 | `Invoice.AccountingSupplierParty.CompanyID` |
| `Desc.Seller.SpecifiedLegalOrganization.ID.SchemeID` | BT-30-1 | `Invoice.AccountingSupplierParty.CompanyIDSchemeID` |
| `Desc.Seller.SpecifiedLegalOrganization.TradingBusinessName` | BT-28 | `Invoice.AccountingSupplierParty.Name` |
| `Desc.Seller.Street` | BT-35 (BT-36 when `Street2` or `ContactName` is set) | `Invoice.AccountingSupplierParty.Address.StreetName` (`.AdditionalStreetName`) |
| `Desc.Seller.Street2` | BT-35 | `Invoice.AccountingSupplierParty.Address.StreetName` (the writer puts `Street2` first and `Street` second) |
| `Desc.Seller.ContactName` | BT-35 (only without `Street2`) | `Invoice.AccountingSupplierParty.Address.StreetName` (an address line, not the contact) |
| `Desc.Seller.AddressLine3` | BT-162 | `Invoice.AccountingSupplierParty.Address.AddressLine` |
| `Desc.Seller.Postcode` | BT-38 | `Invoice.AccountingSupplierParty.Address.PostalZone` |
| `Desc.Seller.City` | BT-37 | `Invoice.AccountingSupplierParty.Address.City` |
| `Desc.Seller.CountrySubdivisionName` | BT-39 | `Invoice.AccountingSupplierParty.Address.CountrySubentity` |
| `Desc.Seller.Country` | BT-40 | `Invoice.AccountingSupplierParty.Address.CountryCode` (a string, e.g. 'DE') |
| `Desc.SellerContact.Name` | BT-41 | `Invoice.AccountingSupplierParty.ContactName` |
| `Desc.SellerContact.OrgUnit` | BT-41-0 | `Invoice.AccountingSupplierParty.ContactDepartment` (both write the department only without a person name; EInvoice for Pascal writes both in EXTENDED) |
| `Desc.SellerContact.PhoneNo` | BT-42 | `Invoice.AccountingSupplierParty.ContactTelephone` |
| `Desc.SellerContact.FaxNo` | BT-X-107 | CII model only: `HA.SellerTradeParty.DefinedTradeContact[k].FaxUniversalCommunication.CompleteNumber` |
| `Desc.SellerContact.EmailAddress` | BT-43 | `Invoice.AccountingSupplierParty.ContactElectronicMail` |
| `Desc.SetSellerContact(name, orgunit, emailAddress, phoneno, faxno)` | BG-6 | the contact fields above; the fax CII model only |
| `Desc.SellerElectronicAddress.Address` | BT-34 | `Invoice.AccountingSupplierParty.ElectronicAddressSellerBuyer` |
| `Desc.SellerElectronicAddress.ElectronicAddressSchemeID` | BT-34-1 | `Invoice.AccountingSupplierParty.ElectronicAddressSellerBuyerSchemeID` |
| `Desc.SetSellerElectronicAddress(address, schemeID)` | BT-34, BT-34-1 | the two fields above |
| `Desc.AddSellerTaxRegistration(no, VA)` | BT-31 | `Invoice.AccountingSupplierParty.VATCompanyID` |
| `Desc.AddSellerTaxRegistration(no, FC)` | BT-32 | `Invoice.AccountingSupplierParty.VATCompanyNumber` (the descriptor writes FC in EN 16931, EXTENDED and XRechnung only) |
| `Desc.SellerTaxRegistration[i]` (other schemes) | - | none (the writer writes VA and FC only) |

## Buyer (BG-7)

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.SetBuyer(name, postcode, city, street, country, id, globalID, receiver, legalOrganization)` | BG-7 | the fields of `Invoice.AccountingCustomerParty` below; `receiver` is `Buyer.ContactName`, an address line |
| `Desc.Buyer.Name` | BT-44 | `Invoice.AccountingCustomerParty.RegistrationName` |
| `Desc.Buyer.Description` | BT-X-334 | CII model only: `HA.BuyerTradeParty.Description` (EXTENDED) |
| `Desc.Buyer.ID.ID` | BT-46 | `Invoice.AccountingCustomerParty.IdentifierSellerBuyer` (with a global identifier set, EInvoice for Pascal writes only the global one where the target forbids both, CII-SR-450 in XRechnung CII) |
| `Desc.Buyer.GlobalID.ID` | BT-46-0 | `Invoice.AccountingCustomerParty.GlobalIdentifierSellerBuyer` |
| `Desc.Buyer.GlobalID.SchemeID` | BT-46-1 | `Invoice.AccountingCustomerParty.GlobalIdentifierSellerBuyerSchemeID` |
| `Desc.Buyer.SpecifiedLegalOrganization.ID.ID` | BT-47 | `Invoice.AccountingCustomerParty.CompanyID` |
| `Desc.Buyer.SpecifiedLegalOrganization.ID.SchemeID` | BT-47-1 | `Invoice.AccountingCustomerParty.CompanyIDSchemeID` |
| `Desc.Buyer.SpecifiedLegalOrganization.TradingBusinessName` | BT-45 | `Invoice.AccountingCustomerParty.Name` |
| `Desc.Buyer.Street` | BT-50 (BT-51 when `Street2` or `ContactName` is set) | `Invoice.AccountingCustomerParty.Address.StreetName` (`.AdditionalStreetName`) |
| `Desc.Buyer.Street2` | BT-50 | `Invoice.AccountingCustomerParty.Address.StreetName` |
| `Desc.Buyer.ContactName` | BT-50 (only without `Street2`) | `Invoice.AccountingCustomerParty.Address.StreetName` |
| `Desc.Buyer.AddressLine3` | BT-163 | `Invoice.AccountingCustomerParty.Address.AddressLine` |
| `Desc.Buyer.Postcode` | BT-53 | `Invoice.AccountingCustomerParty.Address.PostalZone` |
| `Desc.Buyer.City` | BT-52 | `Invoice.AccountingCustomerParty.Address.City` |
| `Desc.Buyer.CountrySubdivisionName` | BT-54 | `Invoice.AccountingCustomerParty.Address.CountrySubentity` |
| `Desc.Buyer.Country` | BT-55 | `Invoice.AccountingCustomerParty.Address.CountryCode` |
| `Desc.BuyerContact.Name` | BT-56 | `Invoice.AccountingCustomerParty.ContactName` |
| `Desc.BuyerContact.OrgUnit` | BT-56-0 | `Invoice.AccountingCustomerParty.ContactDepartment` |
| `Desc.BuyerContact.PhoneNo` | BT-57 | `Invoice.AccountingCustomerParty.ContactTelephone` |
| `Desc.BuyerContact.FaxNo` | BT-X-115 | CII model only: `HA.BuyerTradeParty.DefinedTradeContact[k].FaxUniversalCommunication.CompleteNumber` |
| `Desc.BuyerContact.EmailAddress` | BT-58 | `Invoice.AccountingCustomerParty.ContactElectronicMail` |
| `Desc.SetBuyerContact(name, orgunit, emailAddress, phoneno, faxno)` | BG-9 | the contact fields above; the fax CII model only |
| `Desc.BuyerElectronicAddress.Address` | BT-49 | `Invoice.AccountingCustomerParty.ElectronicAddressSellerBuyer` |
| `Desc.BuyerElectronicAddress.ElectronicAddressSchemeID` | BT-49-1 | `Invoice.AccountingCustomerParty.ElectronicAddressSellerBuyerSchemeID` |
| `Desc.SetBuyerElectronicAddress(address, schemeID)` | BT-49, BT-49-1 | the two fields above |
| `Desc.AddBuyerTaxRegistration(no, VA)`, `Desc.BuyerTaxRegistration[i]` (VA) | BT-48 | `Invoice.AccountingCustomerParty.VATCompanyID` |
| `Desc.AddBuyerTaxRegistration(no, FC)` | - | none: the descriptor writes only VA for the buyer (`Invoice.AccountingCustomerParty.VATCompanyNumber` exists, but Factur-X allows VA only and it is left out there) |

## Other parties

### Seller tax representative (BG-11)

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.SellerTaxRepresentative.Name` | BT-62 | `Invoice.TaxRepresentativeParty.Name` |
| `Desc.SellerTaxRepresentative.ID.ID` | BT-X-116 | `Invoice.TaxRepresentativeParty.Identifier` (EXTENDED) |
| `Desc.SellerTaxRepresentative.GlobalID` | BT-X-117, BT-X-117-1 | `Invoice.TaxRepresentativeParty.Identifier` + `.IdentifierSchemeID` (EXTENDED; one identifier in the model) |
| `Desc.SellerTaxRepresentative.Description` | - | CII model only: `HA.SellerTaxRepresentativeTradeParty.Description` (no business term) |
| `Desc.SellerTaxRepresentative.SpecifiedLegalOrganization.ID` | BT-X-118, BT-X-118-0 | none: the descriptor writes no legal organization for the tax representative (`Invoice.TaxRepresentativeParty.CompanyID`, `.CompanyIDSchemeID` hold BT-X-118 in EXTENDED) |
| `Desc.SellerTaxRepresentative.SpecifiedLegalOrganization.TradingBusinessName` | BT-X-119 | none: not written by the descriptor (CII model: `HA.SellerTaxRepresentativeTradeParty.SpecifiedLegalOrganization.TradingBusinessName`) |
| `Desc.SellerTaxRepresentative.Street` / `.Street2` / `.ContactName` | BT-64, BT-65 | `Invoice.TaxRepresentativeParty.Address.StreetName`, `.AdditionalStreetName` (same line order as the seller) |
| `Desc.SellerTaxRepresentative.AddressLine3` | BT-164 | `Invoice.TaxRepresentativeParty.Address.AddressLine` |
| `Desc.SellerTaxRepresentative.Postcode` | BT-67 | `Invoice.TaxRepresentativeParty.Address.PostalZone` |
| `Desc.SellerTaxRepresentative.City` | BT-66 | `Invoice.TaxRepresentativeParty.Address.City` |
| `Desc.SellerTaxRepresentative.CountrySubdivisionName` | BT-68 | `Invoice.TaxRepresentativeParty.Address.CountrySubentity` |
| `Desc.SellerTaxRepresentative.Country` | BT-69 | `Invoice.TaxRepresentativeParty.Address.CountryCode` |
| `Desc.AddSellerTaxRepresentativeTaxRegistration(no, VA)`, `Desc.SellerTaxRepresentativeTaxRegistration[i]` (VA) | BT-63 | `Invoice.TaxRepresentativeParty.VATCompanyID` |

The descriptor has no contact for the tax representative; `Invoice.TaxRepresentativeParty.Contact*`
(BT-X-120..124) has no counterpart there.

### Payee (BG-10)

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.Payee.Name` | BT-59 | `Invoice.PayeeParty.Name` |
| `Desc.Payee.ID.ID` | BT-60 | `Invoice.PayeeParty.Identifier` (`IdentifierSchemeID` empty) |
| `Desc.Payee.GlobalID` | BT-60-0, BT-60-1 | `Invoice.PayeeParty.Identifier` + `.IdentifierSchemeID` (one identifier in the model) |
| `Desc.Payee.Description` | - | CII model only: `HS.PayeeTradeParty.Description` (no business term) |
| `Desc.Payee.SpecifiedLegalOrganization.ID` | BT-61, BT-61-1 | `Invoice.PayeeParty.CompanyID`, `.CompanyIDSchemeID` |
| `Desc.Payee.SpecifiedLegalOrganization.TradingBusinessName` | BT-X-243 | CII model only: `HS.PayeeTradeParty.SpecifiedLegalOrganization.TradingBusinessName` |
| `Desc.Payee` address (`Street`, `Street2`, `ContactName`, `AddressLine3`, `Postcode`, `City`, `CountrySubdivisionName`, `Country`) | BT-X-249..BT-X-255 | `Invoice.PayeeParty.Address.*` (EXTENDED; same line order as the seller) |

The descriptor writes no contact, electronic address or tax registration for the payee;
`Invoice.PayeeParty.Contact*` and `.VATCompanyID` (EXTENDED) have no counterpart there.

### Invoicee (BG-X-36)

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.Invoicee.Name` | BT-X-226 | `Invoice.InvoiceeParty.Name` (EXTENDED) |
| `Desc.Invoicee.ID.ID` | BT-X-224 | `Invoice.InvoiceeParty.Identifier` |
| `Desc.Invoicee.GlobalID` | BT-X-225, BT-X-225-0 | `Invoice.InvoiceeParty.Identifier` + `.IdentifierSchemeID` |
| `Desc.Invoicee.Description` | - | CII model only: `HS.InvoiceeTradeParty.Description` (no business term) |
| `Desc.Invoicee.SpecifiedLegalOrganization.ID` | BT-X-227, BT-X-227-0 | `Invoice.InvoiceeParty.CompanyID`, `.CompanyIDSchemeID` |
| `Desc.Invoicee.SpecifiedLegalOrganization.TradingBusinessName` | BT-X-228 | CII model only: `HS.InvoiceeTradeParty.SpecifiedLegalOrganization.TradingBusinessName` |
| `Desc.Invoicee` address fields | BT-X-234..BT-X-240 | `Invoice.InvoiceeParty.Address.*` |
| `Desc.AddInvoiceeTaxRegistration(no, VA)`, `Desc.InvoiceeTaxRegistration[i]` (VA) | BT-X-242 | `Invoice.InvoiceeParty.VATCompanyID` |

The descriptor has no invoicee contact; `Invoice.InvoiceeParty.Contact*` (BT-X-229..233) has no
counterpart there.

### Invoicer, ultimate ship-to, ship-from (EXTENDED)

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.Invoicer` (all `TZUGFeRDParty` fields) | BG-X-33 (BT-X-205..) | CII model only: `HS.InvoicerTradeParty` |
| `Desc.InvoicerContact` | BG-X-34 | CII model only: `HS.InvoicerTradeParty.DefinedTradeContact[k]` |
| `Desc.UltimateShipTo` | BG-X-27 (BT-X-162..) | CII model only: `HD.UltimateShipToTradeParty` |
| `Desc.UltimateShipToContact` | contact of BG-X-27 | CII model only: `HD.UltimateShipToTradeParty.DefinedTradeContact[k]` |
| `Desc.ShipFrom` | BG-X-30 (BT-X-181..) | CII model only: `HD.ShipFromTradeParty` |

## Delivery

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.ShipTo.Name` | BT-70 | `Invoice.DeliveryInformation.Name` |
| `Desc.ShipTo.ID.ID` | BT-71 | `Invoice.DeliveryInformation.LocationIdentifier` (`LocationIdentifierSchemeID` empty) |
| `Desc.ShipTo.GlobalID` | BT-71-0, BT-71-1 | `Invoice.DeliveryInformation.LocationIdentifier` + `.LocationIdentifierSchemeID` (one identifier in the model) |
| `Desc.ShipTo.Description` | - | CII model only: `HD.ShipToTradeParty.Description` (no business term) |
| `Desc.ShipTo.SpecifiedLegalOrganization` | BT-X-153, BT-X-153-0, BT-X-154 | CII model only: `HD.ShipToTradeParty.SpecifiedLegalOrganization` (EXTENDED) |
| `Desc.ShipTo.Street` / `.Street2` / `.ContactName` | BT-75, BT-76 | `Invoice.DeliveryInformation.Address.StreetName`, `.AdditionalStreetName` (same line order as the seller) |
| `Desc.ShipTo.AddressLine3` | BT-165 | `Invoice.DeliveryInformation.Address.AddressLine` |
| `Desc.ShipTo.Postcode` | BT-78 | `Invoice.DeliveryInformation.Address.PostalZone` |
| `Desc.ShipTo.City` | BT-77 | `Invoice.DeliveryInformation.Address.City` |
| `Desc.ShipTo.CountrySubdivisionName` | BT-79 | `Invoice.DeliveryInformation.Address.CountrySubentity` |
| `Desc.ShipTo.Country` | BT-80 | `Invoice.DeliveryInformation.Address.CountryCode` |
| `Desc.ShipToContact.Name` | BT-X-155 | `Invoice.DeliveryInformation.ContactName` (EXTENDED) |
| `Desc.ShipToContact.OrgUnit` | BT-X-156 | CII model only: `HD.ShipToTradeParty.DefinedTradeContact[k].DepartmentName` |
| `Desc.ShipToContact.PhoneNo` | BT-X-157 | `Invoice.DeliveryInformation.ContactTelephone` (EXTENDED) |
| `Desc.ShipToContact.FaxNo` | BT-X-158 | CII model only: `HD.ShipToTradeParty.DefinedTradeContact[k].FaxUniversalCommunication.CompleteNumber` |
| `Desc.ShipToContact.EmailAddress` | BT-X-159 | `Invoice.DeliveryInformation.ContactElectronicMail` (EXTENDED) |
| `Desc.AddShipToTaxRegistration(no, VA)`, `Desc.ShipToTaxRegistration[i]` (VA) | BT-X-161 | CII model only: `HD.ShipToTradeParty.SpecifiedTaxRegistration[k].ID` |
| `Desc.ActualDeliveryDate` | BT-72 | `Invoice.DeliveryInformation.ActualDeliveryDate` |
| `Desc.ApplicableTradeDeliveryTermsCode` | BT-X-145 | CII model only: `HA.ApplicableTradeDeliveryTerms.DeliveryTypeCode` |
| `Desc.TransportMode` | BT-X-152 | CII model only: `HD.RelatedSupplyChainConsignment.SpecifiedLogisticsTransportMovement[k].ModeCode` |

## Payment

One `Desc.PaymentMeans` combines with every creditor and debtor account into one
`SpecifiedTradeSettlementPaymentMeans` each. In EInvoice for Pascal each of these is one
`Invoice.PaymentTypes[i]` with its own code: add one payment type per account and repeat the code.
`FinancialAccount` holds one account: the IBAN (credit transfer), the debited IBAN (codes 49 and 59)
or the card number (codes 48, 54, 55).

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.PaymentMeans.TypeCode` | BT-81 | `Invoice.PaymentTypes[i].PaymentMeansCode` (unknown code: `.PaymentMeansCodeOther`) |
| `Desc.PaymentMeans.Information` | BT-82 | `Invoice.PaymentTypes[i].PaymentMeansInformation` |
| `Desc.PaymentMeans.SEPACreditorIdentifier` | BT-90 | `Invoice.AccountingSupplierParty.BankAssignedCreditorIdentifier` (the descriptor writes it only with code 49 or 59) |
| `Desc.PaymentMeans.SEPAMandateReference` | BT-89 | `Invoice.PaymentMandateID` |
| `Desc.PaymentMeans.FinancialCard.Id` | BT-87 | `Invoice.PaymentTypes[i].FinancialAccount` (with code 48, 54 or 55) |
| `Desc.PaymentMeans.FinancialCard.CardholderName` | BT-88 | `Invoice.PaymentTypes[i].FinancialAccountName` (card code) |
| `Desc.SetPaymentMeans(paymentCode, information, identifikationsnummer, mandatsnummer)` | BT-81, BT-82, BT-90, BT-89 | `Invoice.PaymentTypes.AddPaymentType` with `PaymentMeansCode`, `PaymentMeansInformation`; `Invoice.AccountingSupplierParty.BankAssignedCreditorIdentifier`; `Invoice.PaymentMandateID` |
| `Desc.SetPaymentMeansSepaDirectDebit(sepaCreditorIdentifier, sepaMandateReference, information)` | BT-81 (59), BT-90, BT-89, BT-82 | as above with code 59 |
| `Desc.SetPaymentMeansFinancialCard(financialCardId, financialCardCardholder, information)` | BT-81 (48), BT-87, BT-88, BT-82 | a payment type with code 48, `FinancialAccount`, `FinancialAccountName`, `PaymentMeansInformation` |
| `Desc.CreditorBankAccounts[i].IBAN` | BT-84 | `Invoice.PaymentTypes[i].FinancialAccount` (written as `ram:IBANID` when it looks like an IBAN) |
| `Desc.CreditorBankAccounts[i].ID` | BT-84-0 | `Invoice.PaymentTypes[i].FinancialAccount` when there is no IBAN (written as `ram:ProprietaryID`); IBAN and proprietary ID together: reading keeps the IBAN and reports the proprietary ID as not mapped, it stays in the CII model (`HS.SpecifiedTradeSettlementPaymentMeans[k].PayeePartyCreditorFinancialAccount.ProprietaryID`) |
| `Desc.CreditorBankAccounts[i].Name` | BT-85 | `Invoice.PaymentTypes[i].FinancialAccountName` |
| `Desc.CreditorBankAccounts[i].BIC` | BT-86 | `Invoice.PaymentTypes[i].FinancialInstitutionBranch` |
| `Desc.CreditorBankAccounts[i].Bankleitzahl` | - | none (not written) |
| `Desc.CreditorBankAccounts[i].BankName` | - | none (not written) |
| `Desc.AddCreditorFinancialAccount(iban, bic, id, bankleitzahl, bankName, name)` | BG-17 | `Invoice.PaymentTypes.AddPaymentType` with the fields above |
| `Desc.DebitorBankAccounts[i].IBAN` | BT-91 | `Invoice.PaymentTypes[i].FinancialAccount` (with code 49 or 59) |
| `Desc.DebitorBankAccounts[i].ID` | - | none: the descriptor writes `ram:ProprietaryID` there, the CII model holds only `PayerPartyDebtorFinancialAccount.IBANID` |
| `Desc.DebitorBankAccounts[i].Name` | BT-216 | CII model only: `HS.SpecifiedTradeSettlementPaymentMeans[k].PayerPartyDebtorFinancialAccount.AccountName` (EXTENDED) |
| `Desc.DebitorBankAccounts[i].BIC` / `.Bankleitzahl` / `.BankName` | - | none (not written) |
| `Desc.AddDebitorFinancialAccount(iban, bic, id, bankleitzahl, bankName)` | BG-19 | `Invoice.PaymentTypes.AddPaymentType` with code 49 or 59 and `FinancialAccount` |
| `Desc.PaymentReference` | BT-83 | `Invoice.PaymentID` |

### Payment terms

The descriptor keeps a list of terms; EInvoice for Pascal has one net term and up to three cash
discount levels (`Invoice.PaymentTermsType` says how many). A term without `PaymentTermsType` is the
net term, a `Skonto` term is the next cash discount level.

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.PaymentTermsList[i].Description` (net term) | BT-20 | `Invoice.PaymentTermNetNote` |
| `Desc.PaymentTermsList[i].Description` (`Skonto` term) | BT-20 | `Invoice.PaymentTermCashDiscount1Note` (..3) (EInvoice for Pascal writes it in EXTENDED only) |
| `Desc.PaymentTermsList[i].DueDate` (net term) | BT-9 | `Invoice.InvoiceDueDate` |
| `Desc.PaymentTermsList[i].DueDate` (`Skonto` term) | BT-9 (`DueDateDateTime` of the discount term) | no field: written as `InvoiceIssueDate` + days (EXTENDED) |
| `Desc.PaymentTermsList[i].PaymentTermsType` = `Skonto` | BG-X-44 | `Invoice.PaymentTermsType` = `iptt_CashDiscount1` (..3) |
| `Desc.PaymentTermsList[i].PaymentTermsType` = `Verzug` | BG-X-43 (BT-X-276..281) | CII model only: `HS.SpecifiedTradePaymentTerms[k].ApplicableTradePaymentPenaltyTerms` |
| `Desc.PaymentTermsList[i].DueDays` | BT-X-283 (XRechnung: BT-20 `#SKONTO#TAGE=`) | `Invoice.PaymentTermCashDiscount1Days` (..3) |
| `Desc.PaymentTermsList[i].Percentage` | BT-X-286 (`PROZENT=`) | `Invoice.PaymentTermCashDiscount1Percent` (..3) |
| `Desc.PaymentTermsList[i].BaseAmount` | BT-X-285 (`BASISBETRAG=`) | `Invoice.PaymentTermCashDiscount1Base` (..3) |
| `Desc.PaymentTermsList[i].ActualAmount` | BT-X-287 | `Invoice.PaymentTermCashDiscount1ActualAmount` (..3) |
| `Desc.PaymentTermsList[i].MaturityDate` | BT-X-282 | no field: written as `InvoiceIssueDate`; another date CII model only, `HS.SpecifiedTradePaymentTerms[k].ApplicableTradePaymentDiscountTerms.BasisDateTime` |
| `Desc.PaymentTermsList[i].PartialPaymentAmount` | BT-X-275 | CII model only: `HS.SpecifiedTradePaymentTerms[k].PartialPaymentAmount` |
| `Desc.AddTradePaymentTerms(description, dueDate, paymentTermsType, dueDays, percentage, baseAmount, actualAmount, maturityDate)` | BG-X-44 / BT-20 | the fields above |
| `Desc.ClearTradePaymentTerms` | - | clear the payment term fields (`Invoice.PaymentTermsType := iptt_None`, the texts and `Invoice.InvoiceDueDate := 0`) |

### Advance payments (EXTENDED)

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.AdvancePayments[i].PaidAmount` | BT-X-291 (BG-X-45) | CII model only: `HS.SpecifiedAdvancePayment[k].PaidAmount` |
| `Desc.AdvancePayments[i].FormattedReceivedDateTime` | BT-X-292 | CII model only: `HS.SpecifiedAdvancePayment[k].FormattedReceivedDateTime` |
| `Desc.AdvancePayments[i].IncludedTradeTaxes[j]` (TaxAmount, TypeCode, CategoryCode, Percent) | BT-X-293, BT-X-294, BT-X-296, BT-X-298 | CII model only: `HS.SpecifiedAdvancePayment[k].IncludedTradeTax[m]` |
| `Desc.AdvancePayments[i].InvoiceSpecifiedReferencedDocument` (ID, TypeCode, IssueDateTime) | BT-X-558, BT-X-559, BT-X-560 | CII model only: `HS.SpecifiedAdvancePayment[k].InvoiceSpecifiedReferencedDocument` |

`Invoice.PrepaidPayments` (BG-DEX-09, XRechnung UBL extension) is a different group; the paid
amount of the invoice itself is `Invoice.PrepaidAmount` (BT-113).

## Tax and totals

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.Taxes[i].TaxAmount` | BT-117 | `Invoice.TaxAmountSubtotals[i].TaxAmount` |
| `Desc.Taxes[i].BasisAmount` | BT-116 | `Invoice.TaxAmountSubtotals[i].TaxableAmount` |
| `Desc.Taxes[i].Percent` | BT-119 | `Invoice.TaxAmountSubtotals[i].TaxPercent` |
| `Desc.Taxes[i].TypeCode` | BT-118-0 | no field: writing a `TLandrixInvoice` writes VAT; the CII model holds the code (`TypeCode` of `TLandrixCIITradeTax`) |
| `Desc.Taxes[i].CategoryCode` | BT-118 | `Invoice.TaxAmountSubtotals[i].TaxCategory` (unknown code: `.TaxCategoryOther`) |
| `Desc.Taxes[i].ExemptionReason` | BT-120 | `Invoice.TaxAmountSubtotals[i].TaxExemptionReason` |
| `Desc.Taxes[i].ExemptionReasonCode` | BT-121 | `Invoice.TaxAmountSubtotals[i].TaxExemptionReasonCode` (a string, e.g. 'VATEX-EU-IC') |
| `Desc.Taxes[i].TaxPointDate` | BT-7 | `Invoice.TaxPointDate` (document level; written in the first breakdown) |
| `Desc.Taxes[i].DueDateTypeCode` | BT-8 | `Invoice.TaxPointDateCode` (document level) |
| `Desc.Taxes[i].LineTotalBasisAmount` | BT-X-262 | CII model only: `HS.ApplicableTradeTax[k].LineTotalBasisAmount` |
| `Desc.Taxes[i].AllowanceChargeBasisAmount` | BT-X-263 | CII model only: `HS.ApplicableTradeTax[k].AllowanceChargeBasisAmount` |
| `Desc.AddApplicableTradeTax(calculatedAmount, basisAmount, percent, typeCode, categoryCode, allowanceChargeBasisAmount, exemptionReasonCode, exemptionReason, lineTotalBasisAmount)` | BG-23 | `Invoice.TaxAmountSubtotals.AddTaxAmount` with the fields above (or `TLandrixEInvoice.CalculateTotals`) |
| `Desc.LineTotalAmount` | BT-106 | `Invoice.LineAmount` |
| `Desc.ChargeTotalAmount` | BT-108 | `Invoice.ChargeTotalAmount` |
| `Desc.AllowanceTotalAmount` | BT-107 | `Invoice.AllowanceTotalAmount` |
| `Desc.TaxBasisAmount` | BT-109 | `Invoice.TaxExclusiveAmount` |
| `Desc.TaxTotalAmount` | BT-110 | `Invoice.TaxAmountTotal` |
| `Desc.TaxTotalAmountInAccountingCurrency` | BT-111 | `Invoice.TaxAmountTotalInTaxCurrency` |
| `Desc.SetTaxTotalInAccountingCurrency(taxTotalInAccountingCurrency, accountingCurrency)` | BT-111, BT-6 | `Invoice.TaxAmountTotalInTaxCurrency`, `Invoice.TaxCurrencyCode` |
| `Desc.GrandTotalAmount` | BT-112 | `Invoice.TaxInclusiveAmount` |
| `Desc.TotalPrepaidAmount` | BT-113 | `Invoice.PrepaidAmount` |
| `Desc.RoundingAmount` | BT-114 | `Invoice.PayableRoundingAmount` |
| `Desc.DuePayableAmount` | BT-115 | `Invoice.PayableAmount` |
| `Desc.SetTotals(lineTotal, chargeTotal, allowanceTotal, taxBasis, taxTotal, grandTotal, totalPrepaid, duePayable, rounding)` | BG-22 | the total fields above (or `TLandrixEInvoice.CalculateTotals`) |
| `Desc.BillingPeriodStart` | BT-73 | `Invoice.InvoicePeriodStartDate` |
| `Desc.BillingPeriodEnd` | BT-74 | `Invoice.InvoicePeriodEndDate` |
| `Desc.SetBillingPeriod(start, end)` | BT-73, BT-74 | the two fields above |

## Allowances, charges and service charges (document level)

`Desc.TradeAllowanceCharges[i]` is a `TZUGFeRDTradeAllowance` or `TZUGFeRDTradeCharge`; the target
is `Invoice.AllowanceCharges[i]` with `ChargeIndicator` False or True. The BT pairs read
allowance / charge.

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.TradeAllowanceCharges[i].ChargeIndicator` | BG-20 / BG-21 | `Invoice.AllowanceCharges[i].ChargeIndicator` |
| `Desc.TradeAllowanceCharges[i].ActualAmount` | BT-92 / BT-99 | `Invoice.AllowanceCharges[i].Amount` |
| `Desc.TradeAllowanceCharges[i].BasisAmount` | BT-93 / BT-100 | `Invoice.AllowanceCharges[i].BaseAmount` |
| `Desc.TradeAllowanceCharges[i].ChargePercentage` | BT-94 / BT-101 | `Invoice.AllowanceCharges[i].MultiplierFactorNumeric` |
| `Desc.TradeAllowanceCharges[i].Reason` | BT-97 / BT-104 | `Invoice.AllowanceCharges[i].Reason` |
| `TZUGFeRDTradeAllowance.ReasonCode` | BT-98 | `Invoice.AllowanceCharges[i].ReasonCodeAllowance` (unknown code: `.ReasonCodeAllowanceOther`) |
| `TZUGFeRDTradeCharge.ReasonCode` | BT-105 | `Invoice.AllowanceCharges[i].ReasonCodeCharge` (unknown code: `.ReasonCodeChargeOther`) |
| `Desc.TradeAllowanceCharges[i].Tax.CategoryCode` | BT-95 / BT-102 | `Invoice.AllowanceCharges[i].TaxCategory` |
| `Desc.TradeAllowanceCharges[i].Tax.Percent` | BT-96 / BT-103 | `Invoice.AllowanceCharges[i].TaxPercent` |
| `Desc.TradeAllowanceCharges[i].Tax.TypeCode` | BT-95-0 | no field: writing a `TLandrixInvoice` writes VAT; the CII model holds the code (`TypeCode` of `TLandrixCIITradeTax`) |
| `Desc.TradeAllowanceCharges[i].Tax.ExemptionReason` | BT-173 | `Invoice.AllowanceCharges[i].TaxExemptionReason` (EXTENDED) |
| `Desc.TradeAllowanceCharges[i].Tax.ExemptionReasonCode` | BT-174 | `Invoice.AllowanceCharges[i].TaxExemptionReasonCode` (EXTENDED) |
| `Desc.TradeAllowanceCharges[i].Currency` | - | none (not written; amounts are in BT-5) |
| `Desc.TradeAllowanceCharges[i].Amount` (inherited from `TZUGFeRDCharge`) | - | none (not written for allowances and charges; `ActualAmount` is) |
| `Desc.AddTradeAllowance(basisAmount, currency, actualAmount, [chargePercentage,] reason, taxTypeCode, taxCategoryCode, taxPercent, reasonCode)` | BG-20 | `Invoice.AllowanceCharges.AddAllowanceCharge` with `ChargeIndicator := False` and the fields above |
| `Desc.AddTradeCharge(basisAmount, currency, actualAmount, [chargePercentage,] reason, taxTypeCode, taxCategoryCode, taxPercent, reasonCode)` | BG-21 | `Invoice.AllowanceCharges.AddAllowanceCharge` with `ChargeIndicator := True` |
| `Desc.ServiceCharges[i].Description` | BT-X-271 | when reading, `Reason` of a document level charge appended to `Invoice.AllowanceCharges` after the others; the element itself: `HS.SpecifiedLogisticsServiceCharge[k].Description` |
| `Desc.ServiceCharges[i].Amount` | BT-X-272 | when reading, `Amount` of that charge; the element itself: `HS.SpecifiedLogisticsServiceCharge[k].AppliedAmount` |
| `Desc.ServiceCharges[i].Tax` (TypeCode, CategoryCode, Percent) | BT-X-273-0, BT-X-273, BT-X-274 | when reading, `TaxCategory` and `TaxPercent` of that charge; the element itself: `HS.SpecifiedLogisticsServiceCharge[k].AppliedTradeTax[m]` |
| `Desc.AddLogisticsServiceCharge(amount, description, taxTypeCode, taxCategoryCode, taxPercent)` | BG-X-42 | reading turns a service charge into a document level charge (BG-21, `Invoice.AllowanceCharges`); writing BG-X-42 itself: CII model only |

## Attachments and additional documents (BG-24, BT-17, BT-18)

The type code decides the term: 50 (tender or lot) BT-17, 130 (invoiced object) BT-18, 916 (other
supporting document) BT-122; EInvoice for Pascal keeps all three in `Invoice.Attachments`.

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.AdditionalReferencedDocuments[i].ID` | BT-122 / BT-17 / BT-18 | `Invoice.Attachments[i].ID` |
| `Desc.AdditionalReferencedDocuments[i].TypeCode` | BT-122-0 | `Invoice.Attachments[i].TypeCode` (unknown code: `.TypeCodeOther`) |
| `Desc.AdditionalReferencedDocuments[i].ReferenceTypeCode` | BT-18-1 | `Invoice.Attachments[i].SchemeID` (the descriptor writes it with type code 130 only) |
| `Desc.AdditionalReferencedDocuments[i].Name` | BT-123 | `Invoice.Attachments[i].DocumentDescription` |
| `Desc.AdditionalReferencedDocuments[i].URIID` | BT-124 | `Invoice.Attachments[i].ExternalReference` |
| `Desc.AdditionalReferencedDocuments[i].AttachmentBinaryObject` | BT-125 | `Invoice.Attachments[i].Data` |
| `Desc.AdditionalReferencedDocuments[i].Filename` | BT-125-2 | `Invoice.Attachments[i].Filename` |
| `Desc.AdditionalReferencedDocuments[i].MimeType` (read only, from the file name) | BT-125-1 | `Invoice.Attachments[i].AttachmentType` (set by the caller, `AddAttachment(AAttachmentType)`; unknown: `.AttachmentTypeOther`) |
| `Desc.AdditionalReferencedDocuments[i].IssueDateTime` | BT-X-149 | CII model only: `HA.AdditionalReferencedDocument[k].FormattedIssueDateTime` |
| `Desc.AdditionalReferencedDocuments[i].LineID` | - | none at document level (the writer writes it for line documents only) |
| `Desc.AddAdditionalReferencedDocument(id, typeCode, issueDateTime, name, referenceTypeCode, attachmentBinaryObject, filename)` | BG-24 | `Invoice.Attachments.AddAttachment(...)` with the fields above; the date CII model only |

## Notes

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.Notes[i].Content` | BT-22 | `Invoice.Notes[i].Content` |
| `Desc.Notes[i].SubjectCode` | BT-21 | `Invoice.Notes[i].SubjectCode` (unknown code: `.SubjectCodeOther`) |
| `Desc.Notes[i].ContentCode` | BT-X-5 | CII model only: `CII.ExchangedDocument.IncludedNote[k].ContentCode` |
| `Desc.AddNote(note, subjectCode, contentCode)` | BG-1 | `Invoice.Notes.AddNote` with `Content`, `SubjectCode`; the content code CII model only |

## Line items (BG-25)

### Adding lines, identification, notes

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.AddTradeLineItem(name, netUnitPrice, description, unitCode, unitQuantity, grossUnitPrice, billedQuantity, lineTotalAmount, taxType, categoryCode, taxPercent, comment, id, sellerAssignedID, buyerAssignedID, deliveryNoteID, deliveryNoteDate, buyerOrderLineID, buyerOrderID, buyerOrderDate, billingPeriodStart, billingPeriodEnd)`, `Desc._AddTradeLineItem(lineID, name, ...)` | BG-25 | `Invoice.InvoiceLines.AddInvoiceLine`, then the fields in the rows below (`unitQuantity` is `NetQuantity`, the base quantity; `comment` the line note; the line ID is not generated: set `ID`, the `lineID` of `_AddTradeLineItem`) |
| `Desc.AddTradeLineCommentItem([lineID,] comment, name, sellerAssignedId)` | BG-25, BT-127 | no comment line type: `Invoice.InvoiceLines.AddInvoiceLine` with `ID`, `Note`, `Name`, `SellersItemIdentification`, quantity 0 and the tax category (the descriptor uses O and unit C62) |
| `Desc.TradeLineItems[i]` | BG-25 | `Invoice.InvoiceLines[i]` |
| `Item.AssociatedDocument.LineID` | BT-126 | `Invoice.InvoiceLines[i].ID` |
| `Item.AssociatedDocument.Notes[k].Content` | BT-127 | `Invoice.InvoiceLines[i].Note` (one note; the reader reports further ones) |
| `Item.AssociatedDocument.Notes[k].ContentCode` | BT-X-9 | CII model only: `LI[i].AssociatedDocumentLineDocument.IncludedNote[k].ContentCode` |
| `Item.AssociatedDocument.Notes[k].SubjectCode` | BT-X-10 | CII model only: `LI[i].AssociatedDocumentLineDocument.IncludedNote[k].SubjectCode` |
| `Item.AssociatedDocument.ParentLineID`, `Item.SetParentLineId(parentLineId)` | BT-X-304 | no field: put the line into `Invoice.InvoiceLines[p].SubInvoiceLines` of its parent; the writer derives the parent line ID (EXTENDED; flattened elsewhere) |
| `Item.AssociatedDocument.LineStatusCode` | BT-X-7 | CII model only: `LI[i].AssociatedDocumentLineDocument.LineStatusCode` |
| `Item.AssociatedDocument.LineStatusReasonCode` | BT-X-8 | `Invoice.InvoiceLines[i].LineStatusReasonCode` (none: derived from the structure, GROUP / DETAIL) |
| `Item.SetLineStatus(lineStatusCode, lineStatusReasonCode)` | BT-X-7, BT-X-8 | `LineStatusReasonCode`; the status code CII model only |

### Product

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Item.Name` | BT-153 | `Invoice.InvoiceLines[i].Name` |
| `Item.Description` | BT-154 | `Invoice.InvoiceLines[i].Description` |
| `Item.SellerAssignedID` | BT-155 | `Invoice.InvoiceLines[i].SellersItemIdentification` |
| `Item.BuyerAssignedID` | BT-156 | `Invoice.InvoiceLines[i].BuyersItemIdentification` |
| `Item.GlobalID.ID` | BT-157 | `Invoice.InvoiceLines[i].StandardItemIdentifier` (scheme 0160 also fills `GlobalID_EAN_GTIN`; the descriptor writes it only with a scheme) |
| `Item.GlobalID.SchemeID` | BT-157-1 | `Invoice.InvoiceLines[i].StandardItemIdentifierSchemeID` |
| `Item.IndustryAssignedID` | BT-X-532 | CII model only: `LI[i].SpecifiedTradeProduct.IndustryAssignedID` |
| `Item.ModelID` | BT-X-533 | CII model only: `LI[i].SpecifiedTradeProduct.ModelID` |
| `Item.BatchID` | BT-X-534 | CII model only: `LI[i].SpecifiedTradeProduct.BatchID[k]` |
| `Item.BrandName` | BT-X-535 | CII model only: `LI[i].SpecifiedTradeProduct.BrandName` |
| `Item.Modelname` | BT-X-536 | CII model only: `LI[i].SpecifiedTradeProduct.ModelName` |
| `Item.OriginTradeCountry` | BT-159 | `Invoice.InvoiceLines[i].OriginTradeCountry` |
| `Item.ApplicableProductCharacteristics[k].Description` | BT-160 | `Invoice.InvoiceLines[i].ItemAttributes[k].Name` |
| `Item.ApplicableProductCharacteristics[k].Value` | BT-161 | `Invoice.InvoiceLines[i].ItemAttributes[k].Value` |
| `Item.DesignedProductClassifications[k].ClassCode` | BT-158 | `Invoice.InvoiceLines[i].ItemClassifications[k].ClassCode` |
| `Item.DesignedProductClassifications[k].ListID` | BT-158-1 | `Invoice.InvoiceLines[i].ItemClassifications[k].ListID` (a string) |
| `Item.DesignedProductClassifications[k].ListVersionID` | BT-158-2 | `Invoice.InvoiceLines[i].ItemClassifications[k].ListVersionID` |
| `Item.DesignedProductClassifications[k].ClassName_` | BT-X-13 | `Invoice.InvoiceLines[i].ItemClassifications[k].ClassificationName` (EXTENDED) |
| `Item.AddDesignatedProductClassification(listID, listVersionID, classCode, className)` | BT-158 | `Invoice.InvoiceLines[i].ItemClassifications.AddItemClassification` |
| `Item.IncludedReferencedProducts[k]` (GlobalID, SellerAssignedID, BuyerAssignedID, IndustryAssignedID, Name, Description, UnitQuantity, UnitCode) | BG-X-1 (BT-X-15..BT-X-20, BT-X-309) | CII model only: `LI[i].SpecifiedTradeProduct.IncludedReferencedProduct[k]` (EXTENDED) |
| `Item.AddIncludedReferencedProduct(name, unitQuantity, unitCode)` | BG-X-1 | CII model only (row above) |

### Quantity, price, amount

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Item.BilledQuantity` | BT-129 | `Invoice.InvoiceLines[i].Quantity` |
| `Item.UnitCode` | BT-130 | `Invoice.InvoiceLines[i].UnitCode` (unknown code: `.UnitCodeOther`) |
| `Item.NetUnitPrice` | BT-146 | `Invoice.InvoiceLines[i].NetPriceAmount` |
| `Item.NetQuantity` | BT-149 | `Invoice.InvoiceLines[i].BaseQuantity` |
| `Item.NetUnitCode` | BT-150 | `Invoice.InvoiceLines[i].BaseQuantityUnitCode` |
| `Item.GrossUnitPrice` | BT-148 | `Invoice.InvoiceLines[i].GrossPriceAmount` |
| `Item.GrossQuantity` | BT-149-1 | `Invoice.InvoiceLines[i].BaseQuantity` (one base quantity for both prices; a different gross quantity is not held) |
| `Item.GrossUnitCode` | BT-150-1 | `Invoice.InvoiceLines[i].BaseQuantityUnitCode` (same remark) |
| `Item.LineTotalAmount` | BT-131 | `Invoice.InvoiceLines[i].LineAmount` (or `TLandrixEInvoice.CalculateLineAmounts`) |
| `Item.TotalAllowanceChargeAmount` | BT-X-98 | CII model only: `LI[i].SpecifiedLineTradeSettlement.SpecifiedTradeSettlementLineMonetarySummation.TotalAllowanceChargeAmount` |
| `Item.ChargeFreeQuantity`, `Item.ChargeFreeUnitCode` | BT-X-46, BT-X-46-0 | CII model only: `LI[i].SpecifiedLineTradeDelivery.ChargeFreeQuantity` |
| `Item.PackageQuantity`, `Item.PackageUnitCode` | BT-X-47, BT-X-47-0 | CII model only: `LI[i].SpecifiedLineTradeDelivery.PackageQuantity` |
| `Item.BillingPeriodStart` | BT-134 | `Invoice.InvoiceLines[i].InvoiceLinePeriodStartDate` |
| `Item.BillingPeriodEnd` | BT-135 | `Invoice.InvoiceLines[i].InvoiceLinePeriodEndDate` |

### Line tax

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Item.TaxCategoryCode` | BT-151 | `Invoice.InvoiceLines[i].TaxCategory` (unknown code: `.TaxCategoryOther`) |
| `Item.TaxPercent` | BT-152 | `Invoice.InvoiceLines[i].TaxPercent` |
| `Item.TaxType` | BT-151-0 | no field: writing a `TLandrixInvoice` writes VAT; the CII model holds the code (`TypeCode` of `TLandrixCIITradeTax`) |
| `Item.TaxExemptionReason` | BT-X-96 | `Invoice.InvoiceLines[i].TaxExemptionReason` (EXTENDED) |
| `Item.TaxExemptionReasonCode` | BT-X-97 | `Invoice.InvoiceLines[i].TaxExemptionReasonCode` (EXTENDED) |

### Allowance or charge on the gross price (`Item.TradeAllowanceCharges`, BT-147)

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Item.TradeAllowanceCharges[k].ActualAmount` (allowance) | BT-147 | `Invoice.InvoiceLines[i].DiscountOnTheGrossPrice` (one allowance; further ones and charges on the gross price are not held) |
| `Item.TradeAllowanceCharges[k].ChargeIndicator` | BT-147-02 | no field: only an allowance (False) is held |
| `Item.TradeAllowanceCharges[k].ChargePercentage` | BT-X-34 | CII model only: `LI[i].SpecifiedLineTradeAgreement.GrossPriceProductTradePrice[k].AppliedTradeAllowanceCharge[m].CalculationPercent` |
| `Item.TradeAllowanceCharges[k].BasisAmount` | BT-X-35 | CII model only: `...AppliedTradeAllowanceCharge[m].BasisAmount` |
| `Item.TradeAllowanceCharges[k].ReasonCode` (of `TZUGFeRDTradeAllowance` or `TZUGFeRDTradeCharge`) | BT-X-313 | CII model only: `...AppliedTradeAllowanceCharge[m].ReasonCode` |
| `Item.TradeAllowanceCharges[k].Reason` | BT-X-36 | CII model only: `...AppliedTradeAllowanceCharge[m].Reason` |
| `Item.AddTradeAllowanceCharge(isDiscount, currency, basisAmount, actualAmount, reason, reasonCode)`, `Item.AddTradeAllowance(...)`, `Item.AddTradeCharge(...)` | BT-147 | `Invoice.InvoiceLines[i].DiscountOnTheGrossPrice` (allowance only) |

### Line allowances and charges (`Item.SpecifiedTradeAllowanceCharges`, BG-27 / BG-28)

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Item.SpecifiedTradeAllowanceCharges[k].ChargeIndicator` | BG-27 / BG-28 | `Invoice.InvoiceLines[i].AllowanceCharges[k].ChargeIndicator` |
| `Item.SpecifiedTradeAllowanceCharges[k].ActualAmount` | BT-136 / BT-141 | `Invoice.InvoiceLines[i].AllowanceCharges[k].Amount` |
| `Item.SpecifiedTradeAllowanceCharges[k].BasisAmount` | BT-137 / BT-142 | `Invoice.InvoiceLines[i].AllowanceCharges[k].BaseAmount` |
| `Item.SpecifiedTradeAllowanceCharges[k].ChargePercentage` | BT-138 / BT-143 | `Invoice.InvoiceLines[i].AllowanceCharges[k].MultiplierFactorNumeric` |
| `Item.SpecifiedTradeAllowanceCharges[k].Reason` | BT-139 / BT-144 | `Invoice.InvoiceLines[i].AllowanceCharges[k].Reason` |
| `TZUGFeRDTradeAllowance.ReasonCode` (line) | BT-140 | `Invoice.InvoiceLines[i].AllowanceCharges[k].ReasonCodeAllowance` |
| `TZUGFeRDTradeCharge.ReasonCode` (line) | BT-145 | `Invoice.InvoiceLines[i].AllowanceCharges[k].ReasonCodeCharge` |
| `Item.SpecifiedTradeAllowanceCharges[k].Tax` | - | none (the writer writes no tax for line allowances and charges) |
| `Item.SpecifiedTradeAllowanceCharges[k].Currency` | - | none (not written) |
| `Item.AddSpecifiedTradeAllowanceCharge(...)`, `Item.AddSpecifiedTradeAllowance(...)`, `Item.AddSpecifiedTradeCharge(...)` | BG-27 / BG-28 | `Invoice.InvoiceLines[i].AllowanceCharges.AddAllowanceCharge` |

### Line references

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Item.BuyerOrderReferencedDocument.ID` | BT-X-21 | `Invoice.InvoiceLines[i].OrderNumber` (EXTENDED) |
| `Item.BuyerOrderReferencedDocument.LineID` | BT-132 | `Invoice.InvoiceLines[i].OrderLineReference` |
| `Item.BuyerOrderReferencedDocument.IssueDateTime` | BT-X-22 | `Invoice.InvoiceLines[i].OrderDate` (EXTENDED) |
| `Item.SetOrderReferencedDocument(orderReferencedId, orderReferencedDate, orderReferencedLineId)` | BT-X-21, BT-X-22, BT-132 | the three fields above |
| `Item.SellerOrderReferencedDocument` (ID, IssueDateTime) | BT-X-537, BT-X-539 | CII model only: `LI[i].SpecifiedLineTradeAgreement.SellerOrderReferencedDocument` |
| `Item.ContractReferencedDocument` (ID, LineID, IssueDateTime) | BT-X-24, BT-X-25, BT-X-26 | CII model only: `LI[i].SpecifiedLineTradeAgreement.ContractReferencedDocument` |
| `Item.SetContractReferencedDocument(id, date, lineId)` | BT-X-24..26 | CII model only (row above) |
| `Item.DeliveryNoteReferencedDocument.ID` | BT-X-92 | `Invoice.InvoiceLines[i].DeliveryNoteNumber` (EXTENDED) |
| `Item.DeliveryNoteReferencedDocument.LineID` | BT-X-93 | `Invoice.InvoiceLines[i].DeliveryNoteLineID` |
| `Item.DeliveryNoteReferencedDocument.IssueDateTime` | BT-X-94 | `Invoice.InvoiceLines[i].DeliveryNoteDate` |
| `Item.SetDeliveryNoteReferencedDocument(deliveryNoteId, deliveryNoteDate, deliveryNoteReferencedLineId)` | BT-X-92..94 | the three fields above |
| `Item.AdditionalReferencedDocuments[k]` with type code 130 (`InvoiceDataSheet`): `ID` | BT-128 | `Invoice.InvoiceLines[i].ObjectIdentifier` |
| the same, `ReferenceTypeCode` | BT-128-1 | `Invoice.InvoiceLines[i].ObjectIdentifierSchemeID` |
| `Item.AdditionalReferencedDocuments[k]` with another type code (ID, URIID, LineID, TypeCode, ReferenceTypeCode, Name, AttachmentBinaryObject, IssueDateTime) | BG-X-3 (BT-X-27..BT-X-33, BT-X-299) | CII model only: `LI[i].SpecifiedLineTradeAgreement.AdditionalReferencedDocument[k]` (EXTENDED) |
| `Item.AddAdditionalReferencedDocument(id, code, issueDateTime)` / `(id, typeCode, issueDateTime, name, referenceTypeCode, attachmentBinaryObject, filename)` | BT-128 / BG-X-3 | as the two rows above |
| `Item.ReceivableSpecifiedTradeAccountingAccounts[k].TradeAccountID` | BT-133 | `Invoice.InvoiceLines[i].BuyerAccountingReference` (one value) |
| `Item.ReceivableSpecifiedTradeAccountingAccounts[k].TradeAccountTypeCode` | BT-X-99 | CII model only: `LI[i].SpecifiedLineTradeSettlement.ReceivableSpecifiedTradeAccountingAccount[k].TypeCode` |
| `Item.AddReceivableSpecifiedTradeAccountingAccount(accountID, accountTypeCode)` | BT-133, BT-X-99 | `BuyerAccountingReference`; the type code CII model only |

### Line delivery and parties

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Item.ActualDeliveryDate` | BT-X-85 | `Invoice.InvoiceLines[i].ActualDeliveryDate` (EXTENDED) |
| `Item.ShipTo`, `Item.ShipToContact`, `Item.ShipToTaxRegistration`, `Item.ShipToElectronicAddress` | BG-X-7 (BT-X-50.., BT-186) | CII model only: `LI[i].SpecifiedLineTradeDelivery.ShipToTradeParty` (EXTENDED) |
| `Item.UltimateShipTo`, `Item.UltimateShipToContact`, `Item.UltimateShipToTaxRegistration`, `Item.UltimateShipToElectronicAddress` | BG-X-10 (BT-X-67..) | CII model only: `LI[i].SpecifiedLineTradeDelivery.UltimateShipToTradeParty` (EXTENDED) |

## Not in EInvoice for Pascal

Properties and methods without a field in `TLandrixInvoice`. Those the descriptor's 2.x CII writer
does not write reach neither model; the others are kept in the CII model where noted:

- `Desc.GuideLine` (BT-24 comes from the target)
- `Desc.CreditorBankAccounts[i].Bankleitzahl`, `.BankName`; `Desc.DebitorBankAccounts[i].BIC`,
  `.Bankleitzahl`, `.BankName` (not written)
- `Desc.TradeAllowanceCharges[i].Currency`, `.Amount`; `Item.TradeAllowanceCharges[k].Currency`;
  `Item.SpecifiedTradeAllowanceCharges[k].Currency`, `.Tax` (not written)
- `Desc.Taxes[i].TypeCode`, `Desc.TradeAllowanceCharges[i].Tax.TypeCode`, `Item.TaxType` (no field;
  writing a `TLandrixInvoice` writes VAT, the CII model holds the code)
- `Desc.AddBuyerTaxRegistration(no, FC)` and tax registrations with schemes other than VA/FC (not
  written)
- `Desc.SellerTaxRepresentative.SpecifiedLegalOrganization` (not written)
- `Desc.DebitorBankAccounts[i].ID` (the CII model holds only the IBAN there)
- `Desc.AdditionalReferencedDocuments[i].LineID` at document level (not written)
- the comment line of `AddTradeLineCommentItem` as a line type (a normal line with a note instead)
- a second allowance, or a charge, on the gross price (`Item.TradeAllowanceCharges`): only one
  allowance is held (`DiscountOnTheGrossPrice`); the CII model holds all of them
- a gross base quantity that differs from the net base quantity (`Item.GrossQuantity`): one
  `BaseQuantity` (the CII model holds both)
- `Desc.PaymentTermsList[i].MaturityDate` other than the issue date and an explicit due date per
  discount term (the CII model holds both)

Reached only through the CII model (`TLandrixCIIInvoice`), mostly EXTENDED terms:
`Desc.ContractReferencedDocument.IssueDateTime`, `Desc.SpecifiedProcuringProject.Name` (EN 16931),
`Desc.ReceivingAdviceReferencedDocument.IssueDateTime`, `Desc.InvoiceReferencedDocuments[i].TypeCode`,
`Desc.ReceivableSpecifiedTradeAccountingAccounts[i].TradeAccountTypeCode`, `Desc.SellerReferenceNo`,
`Desc.SellerContact.FaxNo`, `Desc.BuyerContact.FaxNo`, `Desc.ShipToContact.FaxNo`,
`Desc.ShipToContact.OrgUnit`, `Desc.Buyer.Description`, the trading names of payee and invoicee, the descriptions of
tax representative, payee, invoicee and ship-to (no business term), `Desc.ShipTo.SpecifiedLegalOrganization`, `Desc.AddShipToTaxRegistration`,
`Desc.Invoicer`/`InvoicerContact`, `Desc.UltimateShipTo`/`UltimateShipToContact`, `Desc.ShipFrom`,
`Desc.ApplicableTradeDeliveryTermsCode`, `Desc.TransportMode`, penalty terms (`Verzug`),
`PartialPaymentAmount`, `Desc.AdvancePayments`, `Desc.Taxes[i].LineTotalBasisAmount`,
`.AllowanceChargeBasisAmount`, writing `Desc.ServiceCharges` / `AddLogisticsServiceCharge` as BG-X-42,
`Desc.AdditionalReferencedDocuments[i].IssueDateTime`, `Desc.Notes[i].ContentCode`,
`Desc.DebitorBankAccounts[i].Name`; on lines `LineStatusCode`, note content and subject
codes, `IndustryAssignedID`, `ModelID`, `BatchID`, `BrandName`, `Modelname`,
`IncludedReferencedProducts`, `TotalAllowanceChargeAmount`, `ChargeFreeQuantity`, `PackageQuantity`,
the gross price allowance details (BT-X-34, -35, -36, -313), `SellerOrderReferencedDocument`,
`ContractReferencedDocument`, additional documents other than type 130, accounting account type
code, `ShipTo` and `UltimateShipTo` of the line.
