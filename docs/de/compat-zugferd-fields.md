# Umstieg von ZUGFeRD-for-Delphi: Feld für Feld

[English](../compat-zugferd-fields.md)

Wohin jede Eigenschaft von `TZUGFeRDInvoiceDescriptor` in dieser Bibliothek geht: der Business Term
(BT) und das Feld von `TLandrixInvoice` oder, wo `TLandrixInvoice` keines hat, des
CII-Syntaxmodells. Das Element, zu dem eine Eigenschaft wird, ist das, welches der
ZUGFeRD-2.x-CII-Writer von ZUGFeRD-for-Delphi schreibt
(`intf.ZUGFeRDInvoiceDescriptor23CIIWriter.pas`); das Feld ist das, welches der CII-Reader und
-Writer dieser Bibliothek für dieses Element verwenden (`source/LandrixEInvoiceMapCII.pas`). Zum
Lesen, Schreiben, Prüfen und PDF siehe [Umstieg von ZUGFeRD-for-Delphi](compat-zugferd.md).

Konventionen:

- `Desc` ist der `TZUGFeRDInvoiceDescriptor`, `Item` eine `TZUGFeRDTradeLineItem`
  (`Desc.TradeLineItems[i]`).
- `Invoice` ist die `TLandrixInvoice`; Listen werden als `Invoice.InvoiceLines[i]...` geschrieben und
  mit ihren `Add...`-Methoden gefüllt (`Invoice.InvoiceLines.AddInvoiceLine`, `Invoice.Notes.AddNote`,
  `Invoice.AllowanceCharges.AddAllowanceCharge`, `Invoice.PaymentTypes.AddPaymentType`,
  `Invoice.TaxAmountSubtotals.AddTaxAmount`, `Invoice.PrecedingInvoiceReferences.AddPrecedingInvoiceReference`,
  `Invoice.Attachments.AddAttachment(...)`, `Invoice.InvoiceLines[i].ItemAttributes.AddItemAttribute`,
  `...ItemClassifications.AddItemClassification`, `...AllowanceCharges.AddAllowanceCharge`,
  `...SubInvoiceLines.AddInvoiceLine`).
- „nur im CII-Modell“ heißt: `TLandrixInvoice` hat kein Feld; das Element wird über das
  CII-Syntaxmodell `TLandrixCIIInvoice` (`Doc.CII`) erreicht. Seine Member tragen die Namen der
  CII-Elemente. Kurzformen für die Pfade: `CII` = die `TLandrixCIIInvoice`, `HA` = `CII.SupplyChainTradeTransaction.ApplicableHeaderTradeAgreement`,
  `HD` = `...ApplicableHeaderTradeDelivery`, `HS` = `...ApplicableHeaderTradeSettlement`,
  `LI[i]` = `CII.SupplyChainTradeTransaction.IncludedSupplyChainTradeLineItem[i]`; `[k]` kennzeichnet eine Liste.
- „nicht vorhanden“: Keines der beiden Modelle hat es, oder der CII-Writer von ZUGFeRD-for-Delphi
  schreibt es nicht (dann kommt auch nichts in der Datei an).
- Ein BT-X-Term ist ein Term von Factur-X EXTENDED: EInvoice for Pascal schreibt ihn nur für das Profil
  EXTENDED. „(EXTENDED)“ in einer Zeile kennzeichnet ein anderes Element, das EInvoice for Pascal nur
  in EXTENDED schreibt. In welchen Profilen der Descriptor ein Element schreibt, wird hier nicht
  wiederholt.

## Dokumentkopf und Kontext

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `TZUGFeRDInvoiceDescriptor.CreateInvoice(invoiceNo, invoiceDate, currency, invoiceNoAsReference)` | BT-1, BT-2, BT-5, BT-83, BT-3 | `Invoice.InvoiceNumber`, `Invoice.InvoiceIssueDate`, `Invoice.InvoiceCurrencyCode`, `Invoice.PaymentID`; Typcode 380 in `Invoice.InvoiceTypeCode` |
| `Desc.InvoiceNo` | BT-1 | `Invoice.InvoiceNumber` |
| `Desc.InvoiceDate` | BT-2 | `Invoice.InvoiceIssueDate` |
| `Desc.Type_` | BT-3 | `Invoice.InvoiceTypeCode` (Code nicht in der Aufzählung: `Invoice.InvoiceTypeCodeOther`) |
| `Desc.Name` | BT-X-2 | `Invoice.DocumentName` (EXTENDED) |
| `Desc.Currency` | BT-5 | `Invoice.InvoiceCurrencyCode` |
| `Desc.TaxCurrency` | BT-6 | `Invoice.TaxCurrencyCode` (EInvoice for Pascal schreibt sie immer, wenn sie von `Invoice.InvoiceCurrencyCode` abweicht, nicht in MINIMUM; der Steuergesamtbetrag in dieser Währung, BT-111, ist dann erforderlich, BR-53) |
| `Desc.IsTest` | BT-X-1 | `Invoice.TestIndicator` (EXTENDED) |
| `Desc.BusinessProcess` | BT-23 | `Invoice.ProfileID` |
| `Desc.Profile` | BT-24 | kein Feld: das Ziel von `SaveToStream`/`SaveToFile` (`TLandrixEInvoiceTargets`), zurückgelesen in `Doc.Info.Spec` |
| `Desc.GuideLine` | BT-24 | nicht vorhanden (der 2.x-CII-Writer schreibt BT-24 aus `Profile`, nicht aus `GuideLine`) |

## Referenzen

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.ReferenceOrderNo` | BT-10 | `Invoice.BuyerReference` |
| `Desc.OrderNo` | BT-13 | `Invoice.PurchaseOrderReference` |
| `Desc.OrderDate` | BT-X-147 | `Invoice.PurchaseOrderReferenceDate` (EXTENDED) |
| `Desc.SetBuyerOrderReferenceDocument(orderNo, orderDate)` | BT-13, BT-X-147 | `Invoice.PurchaseOrderReference`, `Invoice.PurchaseOrderReferenceDate` |
| `Desc.SellerOrderReferencedDocument.ID` | BT-14 | `Invoice.SellerOrderReference` |
| `Desc.SellerOrderReferencedDocument.IssueDateTime` | BT-X-146 | `Invoice.SellerOrderReferenceDate` (EXTENDED) |
| `Desc.ContractReferencedDocument.ID` | BT-12 | `Invoice.ContractDocumentReference` |
| `Desc.ContractReferencedDocument.IssueDateTime` | BT-X-148 | nur im CII-Modell: `HA.ContractReferencedDocument.FormattedIssueDateTime` |
| `Desc.SetContractReferencedDocument(contractNo, contractDate)` | BT-12, BT-X-148 | `Invoice.ContractDocumentReference`; das Datum nur im CII-Modell (Zeile darüber) |
| `Desc.SpecifiedProcuringProject.ID` | BT-11 | `Invoice.ProjectReference` |
| `Desc.SpecifiedProcuringProject.Name` | BT-11-0 | nur im CII-Modell: `HA.SpecifiedProcuringProject.Name` (das Schreiben einer `TLandrixInvoice` setzt dort 'Project reference' ein, wie der Descriptor bei leerem Namen) |
| `Desc.SetSpecifiedProcuringProject(id, name)` | BT-11, BT-11-0 | `Invoice.ProjectReference`; der Name nur im CII-Modell (Zeile darüber) |
| `Desc.DespatchAdviceReferencedDocument.ID` | BT-16 | `Invoice.DeliveryReceiptNumber` |
| `Desc.DespatchAdviceReferencedDocument.IssueDateTime` | BT-X-200 | `Invoice.DeliveryReceiptDate` (EXTENDED) |
| `Desc.SetDespatchAdviceReferencedDocument(no, date)` | BT-16, BT-X-200 | `Invoice.DeliveryReceiptNumber`, `Invoice.DeliveryReceiptDate` |
| `Desc.ReceivingAdviceReferencedDocument.ID` | BT-15 | `Invoice.ReceiptDocumentReference` |
| `Desc.ReceivingAdviceReferencedDocument.IssueDateTime` | BT-X-201 | nur im CII-Modell: `HD.ReceivingAdviceReferencedDocument.FormattedIssueDateTime` |
| `Desc.SetReceivingAdviceReferencedDocument(no, date)` | BT-15, BT-X-201 | `Invoice.ReceiptDocumentReference`; das Datum nur im CII-Modell |
| `Desc.DeliveryNoteReferencedDocument.ID` | BT-X-202 | `Invoice.DeliveryReceiptNumberExtended` (EXTENDED) |
| `Desc.DeliveryNoteReferencedDocument.IssueDateTime` | BT-X-203 | `Invoice.DeliveryReceiptDateExtended` (EXTENDED) |
| `Desc.SetDeliveryNoteReferenceDocument(no, date)` | BT-X-202, BT-X-203 | `Invoice.DeliveryReceiptNumberExtended`, `Invoice.DeliveryReceiptDateExtended` |
| `Desc.InvoiceReferencedDocuments[i].ID` | BT-25 | `Invoice.PrecedingInvoiceReferences[i].ID` |
| `Desc.InvoiceReferencedDocuments[i].IssueDateTime` | BT-26 | `Invoice.PrecedingInvoiceReferences[i].IssueDate` |
| `Desc.InvoiceReferencedDocuments[i].TypeCode` | BT-X-555 | nur im CII-Modell: `HS.InvoiceReferencedDocument[k].TypeCode` |
| `Desc.AddInvoiceReferencedDocument(id, issueDateTime, invoiceTypeCode)` | BG-3 | `Invoice.PrecedingInvoiceReferences.AddPrecedingInvoiceReference`; der Typcode nur im CII-Modell |
| `Desc.ReceivableSpecifiedTradeAccountingAccounts[i].TradeAccountID` | BT-19 | `Invoice.BuyerAccountingReference` (ein Wert; der Descriptor schreibt mehrere nur in BASIC WL und EXTENDED: beim Lesen bleibt der erste, die anderen werden als nicht abgebildet gemeldet, sie bleiben im CII-Modell) |
| `Desc.ReceivableSpecifiedTradeAccountingAccounts[i].TradeAccountTypeCode` | BT-X-290 | nur im CII-Modell: `HS.ReceivableSpecifiedTradeAccountingAccount[k].TypeCode` |
| `Desc.AddReceivableSpecifiedTradeAccountingAccount(accountID, accountTypeCode)` | BT-19, BT-X-290 | `Invoice.BuyerAccountingReference`; der Typcode nur im CII-Modell |
| `Desc.SellerReferenceNo` | BT-X-204 | nur im CII-Modell: `HS.InvoiceIssuerReference` |

## Verkäufer (BG-4)

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.SetSeller(name, postcode, city, street, country, id, globalID, legalOrganization, description)` | BG-4 | die Felder von `Invoice.AccountingSupplierParty` in den Zeilen darunter |
| `Desc.Seller.Name` | BT-27 | `Invoice.AccountingSupplierParty.RegistrationName` (nicht `.Name`, das ist BT-28) |
| `Desc.Seller.Description` | BT-33 | `Invoice.AccountingSupplierParty.AdditionalLegalInformationSeller` |
| `Desc.Seller.ID.ID` | BT-29 | `Invoice.AccountingSupplierParty.IdentifierSellerBuyer` (der Writer lässt `ID.SchemeID` weg) |
| `Desc.Seller.GlobalID.ID` | BT-29-0 | `Invoice.AccountingSupplierParty.GlobalIdentifierSellerBuyer` (der Descriptor schreibt sie nur mit einem Schema) |
| `Desc.Seller.GlobalID.SchemeID` | BT-29-1 | `Invoice.AccountingSupplierParty.GlobalIdentifierSellerBuyerSchemeID` (leer: 0088) |
| `Desc.Seller.SpecifiedLegalOrganization.ID.ID` | BT-30 | `Invoice.AccountingSupplierParty.CompanyID` |
| `Desc.Seller.SpecifiedLegalOrganization.ID.SchemeID` | BT-30-1 | `Invoice.AccountingSupplierParty.CompanyIDSchemeID` |
| `Desc.Seller.SpecifiedLegalOrganization.TradingBusinessName` | BT-28 | `Invoice.AccountingSupplierParty.Name` |
| `Desc.Seller.Street` | BT-35 (BT-36, wenn `Street2` oder `ContactName` gesetzt ist) | `Invoice.AccountingSupplierParty.Address.StreetName` (`.AdditionalStreetName`) |
| `Desc.Seller.Street2` | BT-35 | `Invoice.AccountingSupplierParty.Address.StreetName` (der Writer setzt `Street2` an die erste und `Street` an die zweite Stelle) |
| `Desc.Seller.ContactName` | BT-35 (nur ohne `Street2`) | `Invoice.AccountingSupplierParty.Address.StreetName` (eine Adresszeile, nicht der Ansprechpartner) |
| `Desc.Seller.AddressLine3` | BT-162 | `Invoice.AccountingSupplierParty.Address.AddressLine` |
| `Desc.Seller.Postcode` | BT-38 | `Invoice.AccountingSupplierParty.Address.PostalZone` |
| `Desc.Seller.City` | BT-37 | `Invoice.AccountingSupplierParty.Address.City` |
| `Desc.Seller.CountrySubdivisionName` | BT-39 | `Invoice.AccountingSupplierParty.Address.CountrySubentity` |
| `Desc.Seller.Country` | BT-40 | `Invoice.AccountingSupplierParty.Address.CountryCode` (ein String, z. B. 'DE') |
| `Desc.SellerContact.Name` | BT-41 | `Invoice.AccountingSupplierParty.ContactName` |
| `Desc.SellerContact.OrgUnit` | BT-41-0 | `Invoice.AccountingSupplierParty.ContactDepartment` (beide schreiben die Abteilung nur ohne Personennamen; EInvoice for Pascal schreibt in EXTENDED beides) |
| `Desc.SellerContact.PhoneNo` | BT-42 | `Invoice.AccountingSupplierParty.ContactTelephone` |
| `Desc.SellerContact.FaxNo` | BT-X-107 | nur im CII-Modell: `HA.SellerTradeParty.DefinedTradeContact[k].FaxUniversalCommunication.CompleteNumber` |
| `Desc.SellerContact.EmailAddress` | BT-43 | `Invoice.AccountingSupplierParty.ContactElectronicMail` |
| `Desc.SetSellerContact(name, orgunit, emailAddress, phoneno, faxno)` | BG-6 | die Kontaktfelder oben; das Fax nur im CII-Modell |
| `Desc.SellerElectronicAddress.Address` | BT-34 | `Invoice.AccountingSupplierParty.ElectronicAddressSellerBuyer` |
| `Desc.SellerElectronicAddress.ElectronicAddressSchemeID` | BT-34-1 | `Invoice.AccountingSupplierParty.ElectronicAddressSellerBuyerSchemeID` |
| `Desc.SetSellerElectronicAddress(address, schemeID)` | BT-34, BT-34-1 | die beiden Felder oben |
| `Desc.AddSellerTaxRegistration(no, VA)` | BT-31 | `Invoice.AccountingSupplierParty.VATCompanyID` |
| `Desc.AddSellerTaxRegistration(no, FC)` | BT-32 | `Invoice.AccountingSupplierParty.VATCompanyNumber` (der Descriptor schreibt FC nur in EN 16931, EXTENDED und XRechnung) |
| `Desc.SellerTaxRegistration[i]` (andere Schemata) | - | nicht vorhanden (der Writer schreibt nur VA und FC) |

## Käufer (BG-7)

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.SetBuyer(name, postcode, city, street, country, id, globalID, receiver, legalOrganization)` | BG-7 | die Felder von `Invoice.AccountingCustomerParty` darunter; `receiver` ist `Buyer.ContactName`, eine Adresszeile |
| `Desc.Buyer.Name` | BT-44 | `Invoice.AccountingCustomerParty.RegistrationName` |
| `Desc.Buyer.Description` | BT-X-334 | nur im CII-Modell: `HA.BuyerTradeParty.Description` (EXTENDED) |
| `Desc.Buyer.ID.ID` | BT-46 | `Invoice.AccountingCustomerParty.IdentifierSellerBuyer` (ist eine globale Kennung gesetzt, schreibt EInvoice for Pascal nur die globale, wo das Ziel beide verbietet, CII-SR-450 bei XRechnung CII) |
| `Desc.Buyer.GlobalID.ID` | BT-46-0 | `Invoice.AccountingCustomerParty.GlobalIdentifierSellerBuyer` |
| `Desc.Buyer.GlobalID.SchemeID` | BT-46-1 | `Invoice.AccountingCustomerParty.GlobalIdentifierSellerBuyerSchemeID` |
| `Desc.Buyer.SpecifiedLegalOrganization.ID.ID` | BT-47 | `Invoice.AccountingCustomerParty.CompanyID` |
| `Desc.Buyer.SpecifiedLegalOrganization.ID.SchemeID` | BT-47-1 | `Invoice.AccountingCustomerParty.CompanyIDSchemeID` |
| `Desc.Buyer.SpecifiedLegalOrganization.TradingBusinessName` | BT-45 | `Invoice.AccountingCustomerParty.Name` |
| `Desc.Buyer.Street` | BT-50 (BT-51, wenn `Street2` oder `ContactName` gesetzt ist) | `Invoice.AccountingCustomerParty.Address.StreetName` (`.AdditionalStreetName`) |
| `Desc.Buyer.Street2` | BT-50 | `Invoice.AccountingCustomerParty.Address.StreetName` |
| `Desc.Buyer.ContactName` | BT-50 (nur ohne `Street2`) | `Invoice.AccountingCustomerParty.Address.StreetName` |
| `Desc.Buyer.AddressLine3` | BT-163 | `Invoice.AccountingCustomerParty.Address.AddressLine` |
| `Desc.Buyer.Postcode` | BT-53 | `Invoice.AccountingCustomerParty.Address.PostalZone` |
| `Desc.Buyer.City` | BT-52 | `Invoice.AccountingCustomerParty.Address.City` |
| `Desc.Buyer.CountrySubdivisionName` | BT-54 | `Invoice.AccountingCustomerParty.Address.CountrySubentity` |
| `Desc.Buyer.Country` | BT-55 | `Invoice.AccountingCustomerParty.Address.CountryCode` |
| `Desc.BuyerContact.Name` | BT-56 | `Invoice.AccountingCustomerParty.ContactName` |
| `Desc.BuyerContact.OrgUnit` | BT-56-0 | `Invoice.AccountingCustomerParty.ContactDepartment` |
| `Desc.BuyerContact.PhoneNo` | BT-57 | `Invoice.AccountingCustomerParty.ContactTelephone` |
| `Desc.BuyerContact.FaxNo` | BT-X-115 | nur im CII-Modell: `HA.BuyerTradeParty.DefinedTradeContact[k].FaxUniversalCommunication.CompleteNumber` |
| `Desc.BuyerContact.EmailAddress` | BT-58 | `Invoice.AccountingCustomerParty.ContactElectronicMail` |
| `Desc.SetBuyerContact(name, orgunit, emailAddress, phoneno, faxno)` | BG-9 | die Kontaktfelder oben; das Fax nur im CII-Modell |
| `Desc.BuyerElectronicAddress.Address` | BT-49 | `Invoice.AccountingCustomerParty.ElectronicAddressSellerBuyer` |
| `Desc.BuyerElectronicAddress.ElectronicAddressSchemeID` | BT-49-1 | `Invoice.AccountingCustomerParty.ElectronicAddressSellerBuyerSchemeID` |
| `Desc.SetBuyerElectronicAddress(address, schemeID)` | BT-49, BT-49-1 | die beiden Felder oben |
| `Desc.AddBuyerTaxRegistration(no, VA)`, `Desc.BuyerTaxRegistration[i]` (VA) | BT-48 | `Invoice.AccountingCustomerParty.VATCompanyID` |
| `Desc.AddBuyerTaxRegistration(no, FC)` | - | nicht vorhanden: Der Descriptor schreibt für den Käufer nur VA (`Invoice.AccountingCustomerParty.VATCompanyNumber` gibt es, aber Factur-X erlaubt nur VA, und es wird dort weggelassen) |

## Weitere Beteiligte

### Steuervertreter des Verkäufers (BG-11)

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.SellerTaxRepresentative.Name` | BT-62 | `Invoice.TaxRepresentativeParty.Name` |
| `Desc.SellerTaxRepresentative.ID.ID` | BT-X-116 | `Invoice.TaxRepresentativeParty.Identifier` (EXTENDED) |
| `Desc.SellerTaxRepresentative.GlobalID` | BT-X-117, BT-X-117-1 | `Invoice.TaxRepresentativeParty.Identifier` + `.IdentifierSchemeID` (EXTENDED; eine Kennung im Modell) |
| `Desc.SellerTaxRepresentative.Description` | - | nur im CII-Modell: `HA.SellerTaxRepresentativeTradeParty.Description` (kein Business Term) |
| `Desc.SellerTaxRepresentative.SpecifiedLegalOrganization.ID` | BT-X-118, BT-X-118-0 | nicht vorhanden: Der Descriptor schreibt für den Steuervertreter keine rechtliche Organisation (`Invoice.TaxRepresentativeParty.CompanyID`, `.CompanyIDSchemeID` halten BT-X-118 in EXTENDED) |
| `Desc.SellerTaxRepresentative.SpecifiedLegalOrganization.TradingBusinessName` | BT-X-119 | nicht vorhanden: wird vom Descriptor nicht geschrieben (CII-Modell: `HA.SellerTaxRepresentativeTradeParty.SpecifiedLegalOrganization.TradingBusinessName`) |
| `Desc.SellerTaxRepresentative.Street` / `.Street2` / `.ContactName` | BT-64, BT-65 | `Invoice.TaxRepresentativeParty.Address.StreetName`, `.AdditionalStreetName` (gleiche Zeilenreihenfolge wie beim Verkäufer) |
| `Desc.SellerTaxRepresentative.AddressLine3` | BT-164 | `Invoice.TaxRepresentativeParty.Address.AddressLine` |
| `Desc.SellerTaxRepresentative.Postcode` | BT-67 | `Invoice.TaxRepresentativeParty.Address.PostalZone` |
| `Desc.SellerTaxRepresentative.City` | BT-66 | `Invoice.TaxRepresentativeParty.Address.City` |
| `Desc.SellerTaxRepresentative.CountrySubdivisionName` | BT-68 | `Invoice.TaxRepresentativeParty.Address.CountrySubentity` |
| `Desc.SellerTaxRepresentative.Country` | BT-69 | `Invoice.TaxRepresentativeParty.Address.CountryCode` |
| `Desc.AddSellerTaxRepresentativeTaxRegistration(no, VA)`, `Desc.SellerTaxRepresentativeTaxRegistration[i]` (VA) | BT-63 | `Invoice.TaxRepresentativeParty.VATCompanyID` |

Der Descriptor hat keinen Ansprechpartner für den Steuervertreter; `Invoice.TaxRepresentativeParty.Contact*`
(BT-X-120..124) hat dort kein Gegenstück.

### Zahlungsempfänger (BG-10)

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.Payee.Name` | BT-59 | `Invoice.PayeeParty.Name` |
| `Desc.Payee.ID.ID` | BT-60 | `Invoice.PayeeParty.Identifier` (`IdentifierSchemeID` leer) |
| `Desc.Payee.GlobalID` | BT-60-0, BT-60-1 | `Invoice.PayeeParty.Identifier` + `.IdentifierSchemeID` (eine Kennung im Modell) |
| `Desc.Payee.Description` | - | nur im CII-Modell: `HS.PayeeTradeParty.Description` (kein Business Term) |
| `Desc.Payee.SpecifiedLegalOrganization.ID` | BT-61, BT-61-1 | `Invoice.PayeeParty.CompanyID`, `.CompanyIDSchemeID` |
| `Desc.Payee.SpecifiedLegalOrganization.TradingBusinessName` | BT-X-243 | nur im CII-Modell: `HS.PayeeTradeParty.SpecifiedLegalOrganization.TradingBusinessName` |
| `Desc.Payee` Anschrift (`Street`, `Street2`, `ContactName`, `AddressLine3`, `Postcode`, `City`, `CountrySubdivisionName`, `Country`) | BT-X-249..BT-X-255 | `Invoice.PayeeParty.Address.*` (EXTENDED; gleiche Zeilenreihenfolge wie beim Verkäufer) |

Der Descriptor schreibt für den Zahlungsempfänger weder Ansprechpartner noch elektronische Adresse
noch Steuerregistrierung; `Invoice.PayeeParty.Contact*` und `.VATCompanyID` (EXTENDED) haben dort
kein Gegenstück.

### Rechnungsempfänger (BG-X-36)

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.Invoicee.Name` | BT-X-226 | `Invoice.InvoiceeParty.Name` (EXTENDED) |
| `Desc.Invoicee.ID.ID` | BT-X-224 | `Invoice.InvoiceeParty.Identifier` |
| `Desc.Invoicee.GlobalID` | BT-X-225, BT-X-225-0 | `Invoice.InvoiceeParty.Identifier` + `.IdentifierSchemeID` |
| `Desc.Invoicee.Description` | - | nur im CII-Modell: `HS.InvoiceeTradeParty.Description` (kein Business Term) |
| `Desc.Invoicee.SpecifiedLegalOrganization.ID` | BT-X-227, BT-X-227-0 | `Invoice.InvoiceeParty.CompanyID`, `.CompanyIDSchemeID` |
| `Desc.Invoicee.SpecifiedLegalOrganization.TradingBusinessName` | BT-X-228 | nur im CII-Modell: `HS.InvoiceeTradeParty.SpecifiedLegalOrganization.TradingBusinessName` |
| `Desc.Invoicee` Adressfelder | BT-X-234..BT-X-240 | `Invoice.InvoiceeParty.Address.*` |
| `Desc.AddInvoiceeTaxRegistration(no, VA)`, `Desc.InvoiceeTaxRegistration[i]` (VA) | BT-X-242 | `Invoice.InvoiceeParty.VATCompanyID` |

Der Descriptor hat keinen Ansprechpartner für den Rechnungsempfänger;
`Invoice.InvoiceeParty.Contact*` (BT-X-229..233) hat dort kein Gegenstück.

### Rechnungssteller, endgültiger Warenempfänger, Versender (EXTENDED)

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.Invoicer` (alle Felder von `TZUGFeRDParty`) | BG-X-33 (BT-X-205..) | nur im CII-Modell: `HS.InvoicerTradeParty` |
| `Desc.InvoicerContact` | BG-X-34 | nur im CII-Modell: `HS.InvoicerTradeParty.DefinedTradeContact[k]` |
| `Desc.UltimateShipTo` | BG-X-27 (BT-X-162..) | nur im CII-Modell: `HD.UltimateShipToTradeParty` |
| `Desc.UltimateShipToContact` | Ansprechpartner von BG-X-27 | nur im CII-Modell: `HD.UltimateShipToTradeParty.DefinedTradeContact[k]` |
| `Desc.ShipFrom` | BG-X-30 (BT-X-181..) | nur im CII-Modell: `HD.ShipFromTradeParty` |

## Lieferung

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.ShipTo.Name` | BT-70 | `Invoice.DeliveryInformation.Name` |
| `Desc.ShipTo.ID.ID` | BT-71 | `Invoice.DeliveryInformation.LocationIdentifier` (`LocationIdentifierSchemeID` leer) |
| `Desc.ShipTo.GlobalID` | BT-71-0, BT-71-1 | `Invoice.DeliveryInformation.LocationIdentifier` + `.LocationIdentifierSchemeID` (eine Kennung im Modell) |
| `Desc.ShipTo.Description` | - | nur im CII-Modell: `HD.ShipToTradeParty.Description` (kein Business Term) |
| `Desc.ShipTo.SpecifiedLegalOrganization` | BT-X-153, BT-X-153-0, BT-X-154 | nur im CII-Modell: `HD.ShipToTradeParty.SpecifiedLegalOrganization` (EXTENDED) |
| `Desc.ShipTo.Street` / `.Street2` / `.ContactName` | BT-75, BT-76 | `Invoice.DeliveryInformation.Address.StreetName`, `.AdditionalStreetName` (gleiche Zeilenreihenfolge wie beim Verkäufer) |
| `Desc.ShipTo.AddressLine3` | BT-165 | `Invoice.DeliveryInformation.Address.AddressLine` |
| `Desc.ShipTo.Postcode` | BT-78 | `Invoice.DeliveryInformation.Address.PostalZone` |
| `Desc.ShipTo.City` | BT-77 | `Invoice.DeliveryInformation.Address.City` |
| `Desc.ShipTo.CountrySubdivisionName` | BT-79 | `Invoice.DeliveryInformation.Address.CountrySubentity` |
| `Desc.ShipTo.Country` | BT-80 | `Invoice.DeliveryInformation.Address.CountryCode` |
| `Desc.ShipToContact.Name` | BT-X-155 | `Invoice.DeliveryInformation.ContactName` (EXTENDED) |
| `Desc.ShipToContact.OrgUnit` | BT-X-156 | nur im CII-Modell: `HD.ShipToTradeParty.DefinedTradeContact[k].DepartmentName` |
| `Desc.ShipToContact.PhoneNo` | BT-X-157 | `Invoice.DeliveryInformation.ContactTelephone` (EXTENDED) |
| `Desc.ShipToContact.FaxNo` | BT-X-158 | nur im CII-Modell: `HD.ShipToTradeParty.DefinedTradeContact[k].FaxUniversalCommunication.CompleteNumber` |
| `Desc.ShipToContact.EmailAddress` | BT-X-159 | `Invoice.DeliveryInformation.ContactElectronicMail` (EXTENDED) |
| `Desc.AddShipToTaxRegistration(no, VA)`, `Desc.ShipToTaxRegistration[i]` (VA) | BT-X-161 | nur im CII-Modell: `HD.ShipToTradeParty.SpecifiedTaxRegistration[k].ID` |
| `Desc.ActualDeliveryDate` | BT-72 | `Invoice.DeliveryInformation.ActualDeliveryDate` |
| `Desc.ApplicableTradeDeliveryTermsCode` | BT-X-145 | nur im CII-Modell: `HA.ApplicableTradeDeliveryTerms.DeliveryTypeCode` |
| `Desc.TransportMode` | BT-X-152 | nur im CII-Modell: `HD.RelatedSupplyChainConsignment.SpecifiedLogisticsTransportMovement[k].ModeCode` |

## Zahlung

Ein `Desc.PaymentMeans` ergibt mit jedem Empfänger- und Zahlerkonto je ein
`SpecifiedTradeSettlementPaymentMeans`. In EInvoice for Pascal ist jedes davon ein
`Invoice.PaymentTypes[i]` mit eigenem Code: Legen Sie je Konto eine Zahlungsart an und wiederholen
Sie den Code. `FinancialAccount` hält ein Konto: die IBAN (Überweisung), die belastete IBAN (Codes 49
und 59) oder die Kartennummer (Codes 48, 54, 55).

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.PaymentMeans.TypeCode` | BT-81 | `Invoice.PaymentTypes[i].PaymentMeansCode` (unbekannter Code: `.PaymentMeansCodeOther`) |
| `Desc.PaymentMeans.Information` | BT-82 | `Invoice.PaymentTypes[i].PaymentMeansInformation` |
| `Desc.PaymentMeans.SEPACreditorIdentifier` | BT-90 | `Invoice.AccountingSupplierParty.BankAssignedCreditorIdentifier` (der Descriptor schreibt sie nur bei Code 49 oder 59) |
| `Desc.PaymentMeans.SEPAMandateReference` | BT-89 | `Invoice.PaymentMandateID` |
| `Desc.PaymentMeans.FinancialCard.Id` | BT-87 | `Invoice.PaymentTypes[i].FinancialAccount` (mit Code 48, 54 oder 55) |
| `Desc.PaymentMeans.FinancialCard.CardholderName` | BT-88 | `Invoice.PaymentTypes[i].FinancialAccountName` (Kartencode) |
| `Desc.SetPaymentMeans(paymentCode, information, identifikationsnummer, mandatsnummer)` | BT-81, BT-82, BT-90, BT-89 | `Invoice.PaymentTypes.AddPaymentType` mit `PaymentMeansCode`, `PaymentMeansInformation`; `Invoice.AccountingSupplierParty.BankAssignedCreditorIdentifier`; `Invoice.PaymentMandateID` |
| `Desc.SetPaymentMeansSepaDirectDebit(sepaCreditorIdentifier, sepaMandateReference, information)` | BT-81 (59), BT-90, BT-89, BT-82 | wie oben mit Code 59 |
| `Desc.SetPaymentMeansFinancialCard(financialCardId, financialCardCardholder, information)` | BT-81 (48), BT-87, BT-88, BT-82 | eine Zahlungsart mit Code 48, `FinancialAccount`, `FinancialAccountName`, `PaymentMeansInformation` |
| `Desc.CreditorBankAccounts[i].IBAN` | BT-84 | `Invoice.PaymentTypes[i].FinancialAccount` (als `ram:IBANID` geschrieben, wenn es wie eine IBAN aussieht) |
| `Desc.CreditorBankAccounts[i].ID` | BT-84-0 | `Invoice.PaymentTypes[i].FinancialAccount`, wenn es keine IBAN gibt (als `ram:ProprietaryID` geschrieben); IBAN und proprietäre ID zusammen: beim Lesen bleibt die IBAN, die proprietäre ID wird als nicht abgebildet gemeldet, sie bleibt im CII-Modell (`HS.SpecifiedTradeSettlementPaymentMeans[k].PayeePartyCreditorFinancialAccount.ProprietaryID`) |
| `Desc.CreditorBankAccounts[i].Name` | BT-85 | `Invoice.PaymentTypes[i].FinancialAccountName` |
| `Desc.CreditorBankAccounts[i].BIC` | BT-86 | `Invoice.PaymentTypes[i].FinancialInstitutionBranch` |
| `Desc.CreditorBankAccounts[i].Bankleitzahl` | - | nicht vorhanden (wird nicht geschrieben) |
| `Desc.CreditorBankAccounts[i].BankName` | - | nicht vorhanden (wird nicht geschrieben) |
| `Desc.AddCreditorFinancialAccount(iban, bic, id, bankleitzahl, bankName, name)` | BG-17 | `Invoice.PaymentTypes.AddPaymentType` mit den Feldern oben |
| `Desc.DebitorBankAccounts[i].IBAN` | BT-91 | `Invoice.PaymentTypes[i].FinancialAccount` (mit Code 49 oder 59) |
| `Desc.DebitorBankAccounts[i].ID` | - | nicht vorhanden: Der Descriptor schreibt dort `ram:ProprietaryID`, das CII-Modell hält nur `PayerPartyDebtorFinancialAccount.IBANID` |
| `Desc.DebitorBankAccounts[i].Name` | BT-216 | nur im CII-Modell: `HS.SpecifiedTradeSettlementPaymentMeans[k].PayerPartyDebtorFinancialAccount.AccountName` (EXTENDED) |
| `Desc.DebitorBankAccounts[i].BIC` / `.Bankleitzahl` / `.BankName` | - | nicht vorhanden (wird nicht geschrieben) |
| `Desc.AddDebitorFinancialAccount(iban, bic, id, bankleitzahl, bankName)` | BG-19 | `Invoice.PaymentTypes.AddPaymentType` mit Code 49 oder 59 und `FinancialAccount` |
| `Desc.PaymentReference` | BT-83 | `Invoice.PaymentID` |

### Zahlungsbedingungen

Der Descriptor führt eine Liste von Bedingungen; EInvoice for Pascal hat eine Nettobedingung und bis
zu drei Skontostufen (`Invoice.PaymentTermsType` sagt, wie viele). Eine Bedingung ohne
`PaymentTermsType` ist die Nettobedingung, eine `Skonto`-Bedingung ist die nächste Skontostufe.

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.PaymentTermsList[i].Description` (Nettobedingung) | BT-20 | `Invoice.PaymentTermNetNote` |
| `Desc.PaymentTermsList[i].Description` (`Skonto`-Bedingung) | BT-20 | `Invoice.PaymentTermCashDiscount1Note` (..3) (EInvoice for Pascal schreibt es nur in EXTENDED) |
| `Desc.PaymentTermsList[i].DueDate` (Nettobedingung) | BT-9 | `Invoice.InvoiceDueDate` |
| `Desc.PaymentTermsList[i].DueDate` (`Skonto`-Bedingung) | BT-9 (`DueDateDateTime` der Skontobedingung) | kein Feld: als `InvoiceIssueDate` + Tage geschrieben (EXTENDED) |
| `Desc.PaymentTermsList[i].PaymentTermsType` = `Skonto` | BG-X-44 | `Invoice.PaymentTermsType` = `iptt_CashDiscount1` (..3) |
| `Desc.PaymentTermsList[i].PaymentTermsType` = `Verzug` | BG-X-43 (BT-X-276..281) | nur im CII-Modell: `HS.SpecifiedTradePaymentTerms[k].ApplicableTradePaymentPenaltyTerms` |
| `Desc.PaymentTermsList[i].DueDays` | BT-X-283 (XRechnung: BT-20 `#SKONTO#TAGE=`) | `Invoice.PaymentTermCashDiscount1Days` (..3) |
| `Desc.PaymentTermsList[i].Percentage` | BT-X-286 (`PROZENT=`) | `Invoice.PaymentTermCashDiscount1Percent` (..3) |
| `Desc.PaymentTermsList[i].BaseAmount` | BT-X-285 (`BASISBETRAG=`) | `Invoice.PaymentTermCashDiscount1Base` (..3) |
| `Desc.PaymentTermsList[i].ActualAmount` | BT-X-287 | `Invoice.PaymentTermCashDiscount1ActualAmount` (..3) |
| `Desc.PaymentTermsList[i].MaturityDate` | BT-X-282 | kein Feld: als `InvoiceIssueDate` geschrieben; ein anderes Datum nur im CII-Modell, `HS.SpecifiedTradePaymentTerms[k].ApplicableTradePaymentDiscountTerms.BasisDateTime` |
| `Desc.PaymentTermsList[i].PartialPaymentAmount` | BT-X-275 | nur im CII-Modell: `HS.SpecifiedTradePaymentTerms[k].PartialPaymentAmount` |
| `Desc.AddTradePaymentTerms(description, dueDate, paymentTermsType, dueDays, percentage, baseAmount, actualAmount, maturityDate)` | BG-X-44 / BT-20 | die Felder oben |
| `Desc.ClearTradePaymentTerms` | - | die Felder der Zahlungsbedingungen leeren (`Invoice.PaymentTermsType := iptt_None`, die Texte und `Invoice.InvoiceDueDate := 0`) |

### Vorauszahlungen (EXTENDED)

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.AdvancePayments[i].PaidAmount` | BT-X-291 (BG-X-45) | nur im CII-Modell: `HS.SpecifiedAdvancePayment[k].PaidAmount` |
| `Desc.AdvancePayments[i].FormattedReceivedDateTime` | BT-X-292 | nur im CII-Modell: `HS.SpecifiedAdvancePayment[k].FormattedReceivedDateTime` |
| `Desc.AdvancePayments[i].IncludedTradeTaxes[j]` (TaxAmount, TypeCode, CategoryCode, Percent) | BT-X-293, BT-X-294, BT-X-296, BT-X-298 | nur im CII-Modell: `HS.SpecifiedAdvancePayment[k].IncludedTradeTax[m]` |
| `Desc.AdvancePayments[i].InvoiceSpecifiedReferencedDocument` (ID, TypeCode, IssueDateTime) | BT-X-558, BT-X-559, BT-X-560 | nur im CII-Modell: `HS.SpecifiedAdvancePayment[k].InvoiceSpecifiedReferencedDocument` |

`Invoice.PrepaidPayments` (BG-DEX-09, Erweiterung XRechnung UBL) ist eine andere Gruppe; der bereits
gezahlte Betrag der Rechnung selbst ist `Invoice.PrepaidAmount` (BT-113).

## Steuer und Summen

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.Taxes[i].TaxAmount` | BT-117 | `Invoice.TaxAmountSubtotals[i].TaxAmount` |
| `Desc.Taxes[i].BasisAmount` | BT-116 | `Invoice.TaxAmountSubtotals[i].TaxableAmount` |
| `Desc.Taxes[i].Percent` | BT-119 | `Invoice.TaxAmountSubtotals[i].TaxPercent` |
| `Desc.Taxes[i].TypeCode` | BT-118-0 | kein Feld: Das Schreiben einer `TLandrixInvoice` schreibt VAT; das CII-Modell hält den Code (`TypeCode` von `TLandrixCIITradeTax`) |
| `Desc.Taxes[i].CategoryCode` | BT-118 | `Invoice.TaxAmountSubtotals[i].TaxCategory` (unbekannter Code: `.TaxCategoryOther`) |
| `Desc.Taxes[i].ExemptionReason` | BT-120 | `Invoice.TaxAmountSubtotals[i].TaxExemptionReason` |
| `Desc.Taxes[i].ExemptionReasonCode` | BT-121 | `Invoice.TaxAmountSubtotals[i].TaxExemptionReasonCode` (ein String, z. B. 'VATEX-EU-IC') |
| `Desc.Taxes[i].TaxPointDate` | BT-7 | `Invoice.TaxPointDate` (Dokumentebene; in der ersten Aufschlüsselung geschrieben) |
| `Desc.Taxes[i].DueDateTypeCode` | BT-8 | `Invoice.TaxPointDateCode` (Dokumentebene) |
| `Desc.Taxes[i].LineTotalBasisAmount` | BT-X-262 | nur im CII-Modell: `HS.ApplicableTradeTax[k].LineTotalBasisAmount` |
| `Desc.Taxes[i].AllowanceChargeBasisAmount` | BT-X-263 | nur im CII-Modell: `HS.ApplicableTradeTax[k].AllowanceChargeBasisAmount` |
| `Desc.AddApplicableTradeTax(calculatedAmount, basisAmount, percent, typeCode, categoryCode, allowanceChargeBasisAmount, exemptionReasonCode, exemptionReason, lineTotalBasisAmount)` | BG-23 | `Invoice.TaxAmountSubtotals.AddTaxAmount` mit den Feldern oben (oder `TLandrixEInvoice.CalculateTotals`) |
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
| `Desc.SetTotals(lineTotal, chargeTotal, allowanceTotal, taxBasis, taxTotal, grandTotal, totalPrepaid, duePayable, rounding)` | BG-22 | die Summenfelder oben (oder `TLandrixEInvoice.CalculateTotals`) |
| `Desc.BillingPeriodStart` | BT-73 | `Invoice.InvoicePeriodStartDate` |
| `Desc.BillingPeriodEnd` | BT-74 | `Invoice.InvoicePeriodEndDate` |
| `Desc.SetBillingPeriod(start, end)` | BT-73, BT-74 | die beiden Felder oben |

## Abschläge, Zuschläge und Servicegebühren (Dokumentebene)

`Desc.TradeAllowanceCharges[i]` ist eine `TZUGFeRDTradeAllowance` oder `TZUGFeRDTradeCharge`; das
Ziel ist `Invoice.AllowanceCharges[i]` mit `ChargeIndicator` False oder True. Die BT-Paare sind als
Abschlag / Zuschlag zu lesen.

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.TradeAllowanceCharges[i].ChargeIndicator` | BG-20 / BG-21 | `Invoice.AllowanceCharges[i].ChargeIndicator` |
| `Desc.TradeAllowanceCharges[i].ActualAmount` | BT-92 / BT-99 | `Invoice.AllowanceCharges[i].Amount` |
| `Desc.TradeAllowanceCharges[i].BasisAmount` | BT-93 / BT-100 | `Invoice.AllowanceCharges[i].BaseAmount` |
| `Desc.TradeAllowanceCharges[i].ChargePercentage` | BT-94 / BT-101 | `Invoice.AllowanceCharges[i].MultiplierFactorNumeric` |
| `Desc.TradeAllowanceCharges[i].Reason` | BT-97 / BT-104 | `Invoice.AllowanceCharges[i].Reason` |
| `TZUGFeRDTradeAllowance.ReasonCode` | BT-98 | `Invoice.AllowanceCharges[i].ReasonCodeAllowance` (unbekannter Code: `.ReasonCodeAllowanceOther`) |
| `TZUGFeRDTradeCharge.ReasonCode` | BT-105 | `Invoice.AllowanceCharges[i].ReasonCodeCharge` (unbekannter Code: `.ReasonCodeChargeOther`) |
| `Desc.TradeAllowanceCharges[i].Tax.CategoryCode` | BT-95 / BT-102 | `Invoice.AllowanceCharges[i].TaxCategory` |
| `Desc.TradeAllowanceCharges[i].Tax.Percent` | BT-96 / BT-103 | `Invoice.AllowanceCharges[i].TaxPercent` |
| `Desc.TradeAllowanceCharges[i].Tax.TypeCode` | BT-95-0 | kein Feld: Das Schreiben einer `TLandrixInvoice` schreibt VAT; das CII-Modell hält den Code (`TypeCode` von `TLandrixCIITradeTax`) |
| `Desc.TradeAllowanceCharges[i].Tax.ExemptionReason` | BT-173 | `Invoice.AllowanceCharges[i].TaxExemptionReason` (EXTENDED) |
| `Desc.TradeAllowanceCharges[i].Tax.ExemptionReasonCode` | BT-174 | `Invoice.AllowanceCharges[i].TaxExemptionReasonCode` (EXTENDED) |
| `Desc.TradeAllowanceCharges[i].Currency` | - | nicht vorhanden (wird nicht geschrieben; Beträge gelten in BT-5) |
| `Desc.TradeAllowanceCharges[i].Amount` (von `TZUGFeRDCharge` geerbt) | - | nicht vorhanden (bei Abschlägen und Zuschlägen nicht geschrieben; `ActualAmount` wird geschrieben) |
| `Desc.AddTradeAllowance(basisAmount, currency, actualAmount, [chargePercentage,] reason, taxTypeCode, taxCategoryCode, taxPercent, reasonCode)` | BG-20 | `Invoice.AllowanceCharges.AddAllowanceCharge` mit `ChargeIndicator := False` und den Feldern oben |
| `Desc.AddTradeCharge(basisAmount, currency, actualAmount, [chargePercentage,] reason, taxTypeCode, taxCategoryCode, taxPercent, reasonCode)` | BG-21 | `Invoice.AllowanceCharges.AddAllowanceCharge` mit `ChargeIndicator := True` |
| `Desc.ServiceCharges[i].Description` | BT-X-271 | beim Lesen `Reason` eines Zuschlags auf Dokumentebene, der in `Invoice.AllowanceCharges` hinter den anderen angehängt wird; das Element selbst: `HS.SpecifiedLogisticsServiceCharge[k].Description` |
| `Desc.ServiceCharges[i].Amount` | BT-X-272 | beim Lesen `Amount` dieses Zuschlags; das Element selbst: `HS.SpecifiedLogisticsServiceCharge[k].AppliedAmount` |
| `Desc.ServiceCharges[i].Tax` (TypeCode, CategoryCode, Percent) | BT-X-273-0, BT-X-273, BT-X-274 | beim Lesen `TaxCategory` und `TaxPercent` dieses Zuschlags; das Element selbst: `HS.SpecifiedLogisticsServiceCharge[k].AppliedTradeTax[m]` |
| `Desc.AddLogisticsServiceCharge(amount, description, taxTypeCode, taxCategoryCode, taxPercent)` | BG-X-42 | beim Lesen wird aus einer Servicegebühr ein Zuschlag auf Dokumentebene (BG-21, `Invoice.AllowanceCharges`); das Schreiben von BG-X-42 selbst: nur im CII-Modell |

## Anhänge und zusätzliche Dokumente (BG-24, BT-17, BT-18)

Der Typcode bestimmt den Term: 50 (Ausschreibung oder Los) BT-17, 130 (abgerechnetes Objekt) BT-18,
916 (sonstige rechnungsbegründende Unterlage) BT-122; EInvoice for Pascal führt alle drei in
`Invoice.Attachments`.

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.AdditionalReferencedDocuments[i].ID` | BT-122 / BT-17 / BT-18 | `Invoice.Attachments[i].ID` |
| `Desc.AdditionalReferencedDocuments[i].TypeCode` | BT-122-0 | `Invoice.Attachments[i].TypeCode` (unbekannter Code: `.TypeCodeOther`) |
| `Desc.AdditionalReferencedDocuments[i].ReferenceTypeCode` | BT-18-1 | `Invoice.Attachments[i].SchemeID` (der Descriptor schreibt es nur mit Typcode 130) |
| `Desc.AdditionalReferencedDocuments[i].Name` | BT-123 | `Invoice.Attachments[i].DocumentDescription` |
| `Desc.AdditionalReferencedDocuments[i].URIID` | BT-124 | `Invoice.Attachments[i].ExternalReference` |
| `Desc.AdditionalReferencedDocuments[i].AttachmentBinaryObject` | BT-125 | `Invoice.Attachments[i].Data` |
| `Desc.AdditionalReferencedDocuments[i].Filename` | BT-125-2 | `Invoice.Attachments[i].Filename` |
| `Desc.AdditionalReferencedDocuments[i].MimeType` (nur lesbar, aus dem Dateinamen) | BT-125-1 | `Invoice.Attachments[i].AttachmentType` (vom Aufrufer gesetzt, `AddAttachment(AAttachmentType)`; unbekannt: `.AttachmentTypeOther`) |
| `Desc.AdditionalReferencedDocuments[i].IssueDateTime` | BT-X-149 | nur im CII-Modell: `HA.AdditionalReferencedDocument[k].FormattedIssueDateTime` |
| `Desc.AdditionalReferencedDocuments[i].LineID` | - | auf Dokumentebene nicht vorhanden (der Writer schreibt es nur für Dokumente einer Position) |
| `Desc.AddAdditionalReferencedDocument(id, typeCode, issueDateTime, name, referenceTypeCode, attachmentBinaryObject, filename)` | BG-24 | `Invoice.Attachments.AddAttachment(...)` mit den Feldern oben; das Datum nur im CII-Modell |

## Bemerkungen

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.Notes[i].Content` | BT-22 | `Invoice.Notes[i].Content` |
| `Desc.Notes[i].SubjectCode` | BT-21 | `Invoice.Notes[i].SubjectCode` (unbekannter Code: `.SubjectCodeOther`) |
| `Desc.Notes[i].ContentCode` | BT-X-5 | nur im CII-Modell: `CII.ExchangedDocument.IncludedNote[k].ContentCode` |
| `Desc.AddNote(note, subjectCode, contentCode)` | BG-1 | `Invoice.Notes.AddNote` mit `Content`, `SubjectCode`; der Content Code nur im CII-Modell |

## Rechnungspositionen (BG-25)

### Positionen anlegen, Kennzeichnung, Bemerkungen

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Desc.AddTradeLineItem(name, netUnitPrice, description, unitCode, unitQuantity, grossUnitPrice, billedQuantity, lineTotalAmount, taxType, categoryCode, taxPercent, comment, id, sellerAssignedID, buyerAssignedID, deliveryNoteID, deliveryNoteDate, buyerOrderLineID, buyerOrderID, buyerOrderDate, billingPeriodStart, billingPeriodEnd)`, `Desc._AddTradeLineItem(lineID, name, ...)` | BG-25 | `Invoice.InvoiceLines.AddInvoiceLine`, dann die Felder in den Zeilen darunter (`unitQuantity` ist `NetQuantity`, die Basismenge; `comment` die Positionsbemerkung; die Positionskennung wird nicht erzeugt: `ID` setzen, das `lineID` von `_AddTradeLineItem`) |
| `Desc.AddTradeLineCommentItem([lineID,] comment, name, sellerAssignedId)` | BG-25, BT-127 | keine eigene Art von Kommentarposition: `Invoice.InvoiceLines.AddInvoiceLine` mit `ID`, `Note`, `Name`, `SellersItemIdentification`, Menge 0 und der Steuerkategorie (der Descriptor verwendet O und Einheit C62) |
| `Desc.TradeLineItems[i]` | BG-25 | `Invoice.InvoiceLines[i]` |
| `Item.AssociatedDocument.LineID` | BT-126 | `Invoice.InvoiceLines[i].ID` |
| `Item.AssociatedDocument.Notes[k].Content` | BT-127 | `Invoice.InvoiceLines[i].Note` (eine Bemerkung; der Reader meldet weitere) |
| `Item.AssociatedDocument.Notes[k].ContentCode` | BT-X-9 | nur im CII-Modell: `LI[i].AssociatedDocumentLineDocument.IncludedNote[k].ContentCode` |
| `Item.AssociatedDocument.Notes[k].SubjectCode` | BT-X-10 | nur im CII-Modell: `LI[i].AssociatedDocumentLineDocument.IncludedNote[k].SubjectCode` |
| `Item.AssociatedDocument.ParentLineID`, `Item.SetParentLineId(parentLineId)` | BT-X-304 | kein Feld: die Position in `Invoice.InvoiceLines[p].SubInvoiceLines` ihrer übergeordneten Position einfügen; der Writer leitet die Kennung der übergeordneten Position ab (EXTENDED; sonst flach geschrieben) |
| `Item.AssociatedDocument.LineStatusCode` | BT-X-7 | nur im CII-Modell: `LI[i].AssociatedDocumentLineDocument.LineStatusCode` |
| `Item.AssociatedDocument.LineStatusReasonCode` | BT-X-8 | `Invoice.InvoiceLines[i].LineStatusReasonCode` (nicht vorhanden: aus der Struktur abgeleitet, GROUP / DETAIL) |
| `Item.SetLineStatus(lineStatusCode, lineStatusReasonCode)` | BT-X-7, BT-X-8 | `LineStatusReasonCode`; der Statuscode nur im CII-Modell |

### Produkt

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Item.Name` | BT-153 | `Invoice.InvoiceLines[i].Name` |
| `Item.Description` | BT-154 | `Invoice.InvoiceLines[i].Description` |
| `Item.SellerAssignedID` | BT-155 | `Invoice.InvoiceLines[i].SellersItemIdentification` |
| `Item.BuyerAssignedID` | BT-156 | `Invoice.InvoiceLines[i].BuyersItemIdentification` |
| `Item.GlobalID.ID` | BT-157 | `Invoice.InvoiceLines[i].StandardItemIdentifier` (Schema 0160 füllt auch `GlobalID_EAN_GTIN`; der Descriptor schreibt sie nur mit einem Schema) |
| `Item.GlobalID.SchemeID` | BT-157-1 | `Invoice.InvoiceLines[i].StandardItemIdentifierSchemeID` |
| `Item.IndustryAssignedID` | BT-X-532 | nur im CII-Modell: `LI[i].SpecifiedTradeProduct.IndustryAssignedID` |
| `Item.ModelID` | BT-X-533 | nur im CII-Modell: `LI[i].SpecifiedTradeProduct.ModelID` |
| `Item.BatchID` | BT-X-534 | nur im CII-Modell: `LI[i].SpecifiedTradeProduct.BatchID[k]` |
| `Item.BrandName` | BT-X-535 | nur im CII-Modell: `LI[i].SpecifiedTradeProduct.BrandName` |
| `Item.Modelname` | BT-X-536 | nur im CII-Modell: `LI[i].SpecifiedTradeProduct.ModelName` |
| `Item.OriginTradeCountry` | BT-159 | `Invoice.InvoiceLines[i].OriginTradeCountry` |
| `Item.ApplicableProductCharacteristics[k].Description` | BT-160 | `Invoice.InvoiceLines[i].ItemAttributes[k].Name` |
| `Item.ApplicableProductCharacteristics[k].Value` | BT-161 | `Invoice.InvoiceLines[i].ItemAttributes[k].Value` |
| `Item.DesignedProductClassifications[k].ClassCode` | BT-158 | `Invoice.InvoiceLines[i].ItemClassifications[k].ClassCode` |
| `Item.DesignedProductClassifications[k].ListID` | BT-158-1 | `Invoice.InvoiceLines[i].ItemClassifications[k].ListID` (ein String) |
| `Item.DesignedProductClassifications[k].ListVersionID` | BT-158-2 | `Invoice.InvoiceLines[i].ItemClassifications[k].ListVersionID` |
| `Item.DesignedProductClassifications[k].ClassName_` | BT-X-13 | `Invoice.InvoiceLines[i].ItemClassifications[k].ClassificationName` (EXTENDED) |
| `Item.AddDesignatedProductClassification(listID, listVersionID, classCode, className)` | BT-158 | `Invoice.InvoiceLines[i].ItemClassifications.AddItemClassification` |
| `Item.IncludedReferencedProducts[k]` (GlobalID, SellerAssignedID, BuyerAssignedID, IndustryAssignedID, Name, Description, UnitQuantity, UnitCode) | BG-X-1 (BT-X-15..BT-X-20, BT-X-309) | nur im CII-Modell: `LI[i].SpecifiedTradeProduct.IncludedReferencedProduct[k]` (EXTENDED) |
| `Item.AddIncludedReferencedProduct(name, unitQuantity, unitCode)` | BG-X-1 | nur im CII-Modell (Zeile darüber) |

### Menge, Preis, Betrag

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Item.BilledQuantity` | BT-129 | `Invoice.InvoiceLines[i].Quantity` |
| `Item.UnitCode` | BT-130 | `Invoice.InvoiceLines[i].UnitCode` (unbekannter Code: `.UnitCodeOther`) |
| `Item.NetUnitPrice` | BT-146 | `Invoice.InvoiceLines[i].NetPriceAmount` |
| `Item.NetQuantity` | BT-149 | `Invoice.InvoiceLines[i].BaseQuantity` |
| `Item.NetUnitCode` | BT-150 | `Invoice.InvoiceLines[i].BaseQuantityUnitCode` |
| `Item.GrossUnitPrice` | BT-148 | `Invoice.InvoiceLines[i].GrossPriceAmount` |
| `Item.GrossQuantity` | BT-149-1 | `Invoice.InvoiceLines[i].BaseQuantity` (eine Basismenge für beide Preise; eine abweichende Bruttomenge wird nicht gehalten) |
| `Item.GrossUnitCode` | BT-150-1 | `Invoice.InvoiceLines[i].BaseQuantityUnitCode` (dieselbe Anmerkung) |
| `Item.LineTotalAmount` | BT-131 | `Invoice.InvoiceLines[i].LineAmount` (oder `TLandrixEInvoice.CalculateLineAmounts`) |
| `Item.TotalAllowanceChargeAmount` | BT-X-98 | nur im CII-Modell: `LI[i].SpecifiedLineTradeSettlement.SpecifiedTradeSettlementLineMonetarySummation.TotalAllowanceChargeAmount` |
| `Item.ChargeFreeQuantity`, `Item.ChargeFreeUnitCode` | BT-X-46, BT-X-46-0 | nur im CII-Modell: `LI[i].SpecifiedLineTradeDelivery.ChargeFreeQuantity` |
| `Item.PackageQuantity`, `Item.PackageUnitCode` | BT-X-47, BT-X-47-0 | nur im CII-Modell: `LI[i].SpecifiedLineTradeDelivery.PackageQuantity` |
| `Item.BillingPeriodStart` | BT-134 | `Invoice.InvoiceLines[i].InvoiceLinePeriodStartDate` |
| `Item.BillingPeriodEnd` | BT-135 | `Invoice.InvoiceLines[i].InvoiceLinePeriodEndDate` |

### Steuer der Position

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Item.TaxCategoryCode` | BT-151 | `Invoice.InvoiceLines[i].TaxCategory` (unbekannter Code: `.TaxCategoryOther`) |
| `Item.TaxPercent` | BT-152 | `Invoice.InvoiceLines[i].TaxPercent` |
| `Item.TaxType` | BT-151-0 | kein Feld: Das Schreiben einer `TLandrixInvoice` schreibt VAT; das CII-Modell hält den Code (`TypeCode` von `TLandrixCIITradeTax`) |
| `Item.TaxExemptionReason` | BT-X-96 | `Invoice.InvoiceLines[i].TaxExemptionReason` (EXTENDED) |
| `Item.TaxExemptionReasonCode` | BT-X-97 | `Invoice.InvoiceLines[i].TaxExemptionReasonCode` (EXTENDED) |

### Abschlag oder Zuschlag auf den Bruttopreis (`Item.TradeAllowanceCharges`, BT-147)

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Item.TradeAllowanceCharges[k].ActualAmount` (Abschlag) | BT-147 | `Invoice.InvoiceLines[i].DiscountOnTheGrossPrice` (ein Abschlag; weitere und Zuschläge auf den Bruttopreis werden nicht gehalten) |
| `Item.TradeAllowanceCharges[k].ChargeIndicator` | BT-147-02 | kein Feld: nur ein Abschlag (False) wird gehalten |
| `Item.TradeAllowanceCharges[k].ChargePercentage` | BT-X-34 | nur im CII-Modell: `LI[i].SpecifiedLineTradeAgreement.GrossPriceProductTradePrice[k].AppliedTradeAllowanceCharge[m].CalculationPercent` |
| `Item.TradeAllowanceCharges[k].BasisAmount` | BT-X-35 | nur im CII-Modell: `...AppliedTradeAllowanceCharge[m].BasisAmount` |
| `Item.TradeAllowanceCharges[k].ReasonCode` (von `TZUGFeRDTradeAllowance` oder `TZUGFeRDTradeCharge`) | BT-X-313 | nur im CII-Modell: `...AppliedTradeAllowanceCharge[m].ReasonCode` |
| `Item.TradeAllowanceCharges[k].Reason` | BT-X-36 | nur im CII-Modell: `...AppliedTradeAllowanceCharge[m].Reason` |
| `Item.AddTradeAllowanceCharge(isDiscount, currency, basisAmount, actualAmount, reason, reasonCode)`, `Item.AddTradeAllowance(...)`, `Item.AddTradeCharge(...)` | BT-147 | `Invoice.InvoiceLines[i].DiscountOnTheGrossPrice` (nur Abschlag) |

### Abschläge und Zuschläge der Position (`Item.SpecifiedTradeAllowanceCharges`, BG-27 / BG-28)

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Item.SpecifiedTradeAllowanceCharges[k].ChargeIndicator` | BG-27 / BG-28 | `Invoice.InvoiceLines[i].AllowanceCharges[k].ChargeIndicator` |
| `Item.SpecifiedTradeAllowanceCharges[k].ActualAmount` | BT-136 / BT-141 | `Invoice.InvoiceLines[i].AllowanceCharges[k].Amount` |
| `Item.SpecifiedTradeAllowanceCharges[k].BasisAmount` | BT-137 / BT-142 | `Invoice.InvoiceLines[i].AllowanceCharges[k].BaseAmount` |
| `Item.SpecifiedTradeAllowanceCharges[k].ChargePercentage` | BT-138 / BT-143 | `Invoice.InvoiceLines[i].AllowanceCharges[k].MultiplierFactorNumeric` |
| `Item.SpecifiedTradeAllowanceCharges[k].Reason` | BT-139 / BT-144 | `Invoice.InvoiceLines[i].AllowanceCharges[k].Reason` |
| `TZUGFeRDTradeAllowance.ReasonCode` (Position) | BT-140 | `Invoice.InvoiceLines[i].AllowanceCharges[k].ReasonCodeAllowance` |
| `TZUGFeRDTradeCharge.ReasonCode` (Position) | BT-145 | `Invoice.InvoiceLines[i].AllowanceCharges[k].ReasonCodeCharge` |
| `Item.SpecifiedTradeAllowanceCharges[k].Tax` | - | nicht vorhanden (der Writer schreibt für Abschläge und Zuschläge der Position keine Steuer) |
| `Item.SpecifiedTradeAllowanceCharges[k].Currency` | - | nicht vorhanden (wird nicht geschrieben) |
| `Item.AddSpecifiedTradeAllowanceCharge(...)`, `Item.AddSpecifiedTradeAllowance(...)`, `Item.AddSpecifiedTradeCharge(...)` | BG-27 / BG-28 | `Invoice.InvoiceLines[i].AllowanceCharges.AddAllowanceCharge` |

### Referenzen der Position

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Item.BuyerOrderReferencedDocument.ID` | BT-X-21 | `Invoice.InvoiceLines[i].OrderNumber` (EXTENDED) |
| `Item.BuyerOrderReferencedDocument.LineID` | BT-132 | `Invoice.InvoiceLines[i].OrderLineReference` |
| `Item.BuyerOrderReferencedDocument.IssueDateTime` | BT-X-22 | `Invoice.InvoiceLines[i].OrderDate` (EXTENDED) |
| `Item.SetOrderReferencedDocument(orderReferencedId, orderReferencedDate, orderReferencedLineId)` | BT-X-21, BT-X-22, BT-132 | die drei Felder oben |
| `Item.SellerOrderReferencedDocument` (ID, IssueDateTime) | BT-X-537, BT-X-539 | nur im CII-Modell: `LI[i].SpecifiedLineTradeAgreement.SellerOrderReferencedDocument` |
| `Item.ContractReferencedDocument` (ID, LineID, IssueDateTime) | BT-X-24, BT-X-25, BT-X-26 | nur im CII-Modell: `LI[i].SpecifiedLineTradeAgreement.ContractReferencedDocument` |
| `Item.SetContractReferencedDocument(id, date, lineId)` | BT-X-24..26 | nur im CII-Modell (Zeile darüber) |
| `Item.DeliveryNoteReferencedDocument.ID` | BT-X-92 | `Invoice.InvoiceLines[i].DeliveryNoteNumber` (EXTENDED) |
| `Item.DeliveryNoteReferencedDocument.LineID` | BT-X-93 | `Invoice.InvoiceLines[i].DeliveryNoteLineID` |
| `Item.DeliveryNoteReferencedDocument.IssueDateTime` | BT-X-94 | `Invoice.InvoiceLines[i].DeliveryNoteDate` |
| `Item.SetDeliveryNoteReferencedDocument(deliveryNoteId, deliveryNoteDate, deliveryNoteReferencedLineId)` | BT-X-92..94 | die drei Felder oben |
| `Item.AdditionalReferencedDocuments[k]` mit Typcode 130 (`InvoiceDataSheet`): `ID` | BT-128 | `Invoice.InvoiceLines[i].ObjectIdentifier` |
| dasselbe, `ReferenceTypeCode` | BT-128-1 | `Invoice.InvoiceLines[i].ObjectIdentifierSchemeID` |
| `Item.AdditionalReferencedDocuments[k]` mit anderem Typcode (ID, URIID, LineID, TypeCode, ReferenceTypeCode, Name, AttachmentBinaryObject, IssueDateTime) | BG-X-3 (BT-X-27..BT-X-33, BT-X-299) | nur im CII-Modell: `LI[i].SpecifiedLineTradeAgreement.AdditionalReferencedDocument[k]` (EXTENDED) |
| `Item.AddAdditionalReferencedDocument(id, code, issueDateTime)` / `(id, typeCode, issueDateTime, name, referenceTypeCode, attachmentBinaryObject, filename)` | BT-128 / BG-X-3 | wie in den beiden Zeilen oben |
| `Item.ReceivableSpecifiedTradeAccountingAccounts[k].TradeAccountID` | BT-133 | `Invoice.InvoiceLines[i].BuyerAccountingReference` (ein Wert) |
| `Item.ReceivableSpecifiedTradeAccountingAccounts[k].TradeAccountTypeCode` | BT-X-99 | nur im CII-Modell: `LI[i].SpecifiedLineTradeSettlement.ReceivableSpecifiedTradeAccountingAccount[k].TypeCode` |
| `Item.AddReceivableSpecifiedTradeAccountingAccount(accountID, accountTypeCode)` | BT-133, BT-X-99 | `BuyerAccountingReference`; der Typcode nur im CII-Modell |

### Lieferung und Beteiligte der Position

| ZUGFeRD-for-Delphi | BT | EInvoice for Pascal |
|---|---|---|
| `Item.ActualDeliveryDate` | BT-X-85 | `Invoice.InvoiceLines[i].ActualDeliveryDate` (EXTENDED) |
| `Item.ShipTo`, `Item.ShipToContact`, `Item.ShipToTaxRegistration`, `Item.ShipToElectronicAddress` | BG-X-7 (BT-X-50.., BT-186) | nur im CII-Modell: `LI[i].SpecifiedLineTradeDelivery.ShipToTradeParty` (EXTENDED) |
| `Item.UltimateShipTo`, `Item.UltimateShipToContact`, `Item.UltimateShipToTaxRegistration`, `Item.UltimateShipToElectronicAddress` | BG-X-10 (BT-X-67..) | nur im CII-Modell: `LI[i].SpecifiedLineTradeDelivery.UltimateShipToTradeParty` (EXTENDED) |

## Nicht in EInvoice for Pascal

Eigenschaften und Methoden ohne Feld in `TLandrixInvoice`. Was der 2.x-CII-Writer des Descriptors
nicht schreibt, erreicht keines der beiden Modelle; das Übrige bleibt, wo angegeben, im CII-Modell
erhalten:

- `Desc.GuideLine` (BT-24 kommt aus dem Ziel)
- `Desc.CreditorBankAccounts[i].Bankleitzahl`, `.BankName`; `Desc.DebitorBankAccounts[i].BIC`,
  `.Bankleitzahl`, `.BankName` (nicht geschrieben)
- `Desc.TradeAllowanceCharges[i].Currency`, `.Amount`; `Item.TradeAllowanceCharges[k].Currency`;
  `Item.SpecifiedTradeAllowanceCharges[k].Currency`, `.Tax` (nicht geschrieben)
- `Desc.Taxes[i].TypeCode`, `Desc.TradeAllowanceCharges[i].Tax.TypeCode`, `Item.TaxType` (kein Feld;
  das Schreiben einer `TLandrixInvoice` schreibt VAT, das CII-Modell hält den Code)
- `Desc.AddBuyerTaxRegistration(no, FC)` und Steuerregistrierungen mit anderen Schemata als VA/FC
  (nicht geschrieben)
- `Desc.SellerTaxRepresentative.SpecifiedLegalOrganization` (nicht geschrieben)
- `Desc.DebitorBankAccounts[i].ID` (das CII-Modell hält dort nur die IBAN)
- `Desc.AdditionalReferencedDocuments[i].LineID` auf Dokumentebene (nicht geschrieben)
- die Kommentarzeile von `AddTradeLineCommentItem` als Art der Position (stattdessen eine normale
  Position mit einer Bemerkung)
- ein zweiter Abschlag oder ein Zuschlag auf den Bruttopreis (`Item.TradeAllowanceCharges`): Es wird
  nur ein Abschlag gehalten (`DiscountOnTheGrossPrice`); das CII-Modell hält alle
- eine Brutto-Basismenge, die von der Netto-Basismenge abweicht (`Item.GrossQuantity`): eine
  `BaseQuantity` (das CII-Modell hält beide)
- `Desc.PaymentTermsList[i].MaturityDate`, das vom Rechnungsdatum abweicht, und ein ausdrückliches
  Fälligkeitsdatum je Skontobedingung (das CII-Modell hält beide)

Nur über das CII-Modell (`TLandrixCIIInvoice`) erreichbar, überwiegend EXTENDED-Terme:
`Desc.ContractReferencedDocument.IssueDateTime`, `Desc.SpecifiedProcuringProject.Name` (EN 16931),
`Desc.ReceivingAdviceReferencedDocument.IssueDateTime`, `Desc.InvoiceReferencedDocuments[i].TypeCode`,
`Desc.ReceivableSpecifiedTradeAccountingAccounts[i].TradeAccountTypeCode`, `Desc.SellerReferenceNo`,
`Desc.SellerContact.FaxNo`, `Desc.BuyerContact.FaxNo`, `Desc.ShipToContact.FaxNo`,
`Desc.ShipToContact.OrgUnit`, `Desc.Buyer.Description`, die Handelsnamen von
Zahlungsempfänger und Rechnungsempfänger, die Beschreibungen von Steuervertreter, Zahlungsempfänger,
Rechnungsempfänger und Warenempfänger (kein Business Term), `Desc.ShipTo.SpecifiedLegalOrganization`,
`Desc.AddShipToTaxRegistration`,
`Desc.Invoicer`/`InvoicerContact`, `Desc.UltimateShipTo`/`UltimateShipToContact`, `Desc.ShipFrom`,
`Desc.ApplicableTradeDeliveryTermsCode`, `Desc.TransportMode`, Verzugsbedingungen (`Verzug`),
`PartialPaymentAmount`, `Desc.AdvancePayments`, `Desc.Taxes[i].LineTotalBasisAmount`,
`.AllowanceChargeBasisAmount`, das Schreiben von `Desc.ServiceCharges` / `AddLogisticsServiceCharge` als BG-X-42,
`Desc.AdditionalReferencedDocuments[i].IssueDateTime`, `Desc.Notes[i].ContentCode`,
`Desc.DebitorBankAccounts[i].Name`; bei Positionen `LineStatusCode`, Content und Subject
Codes der Bemerkungen, `IndustryAssignedID`, `ModelID`, `BatchID`, `BrandName`, `Modelname`,
`IncludedReferencedProducts`, `TotalAllowanceChargeAmount`, `ChargeFreeQuantity`, `PackageQuantity`,
die Einzelheiten des Abschlags auf den Bruttopreis (BT-X-34, -35, -36, -313),
`SellerOrderReferencedDocument`, `ContractReferencedDocument`, zusätzliche Dokumente außer Typ 130,
der Typcode des Buchungskontos, `ShipTo` und `UltimateShipTo` der Position.
