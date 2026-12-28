{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ Tests for LandrixEInvoiceSpecs: targets, factories, specification
  directory, detection. }

unit LandrixEInvoiceTestSpecs;

{$I LandrixEInvoice.inc}

interface

procedure Register;

implementation

uses
  SysUtils,
  LandrixEInvoiceTypes,
  LandrixEInvoiceSpecs,
  LandrixEInvoiceRules,
  LandrixEInvoiceTestFramework;

procedure TestEveryEntryFoundByItsTarget;
var
  I: Integer;
  Spec, Found: TLandrixEInvoiceSpec;
  Ext: Boolean;
  Root: TLandrixEInvoiceString;
begin
  Check(LandrixEInvoiceSpecCount = 9, 'nine entries');
  for I := 0 to LandrixEInvoiceSpecCount - 1 do
  begin
    Spec := LandrixEInvoiceSpec(I);
    Check(LandrixEInvoiceFindSpec(Spec.Target, Found), 'entry ' + IntToStr(I) + ' found by its target');
    Check(LandrixEInvoiceSameTarget(Found.Target, Spec.Target), 'entry ' + IntToStr(I) + ' same target');
    Check(Spec.CustomizationID <> '', 'entry ' + IntToStr(I) + ' has an identifier');
    Check(Spec.CanRead and Spec.CanWrite, 'entry ' + IntToStr(I) + ' readable and writable');
    if Spec.Target.Syntax = esy_UBL then
      Root := 'Invoice'
    else
      Root := 'CrossIndustryInvoice';
    Check(LandrixEInvoiceDetectSpec(Root, Spec.CustomizationID, Found, Ext), 'entry ' + IntToStr(I) + ' detected');
    Check(LandrixEInvoiceSameTarget(Found.Target, Spec.Target), 'entry ' + IntToStr(I) + ' detected as itself');
    Check(not Ext, 'entry ' + IntToStr(I) + ' without extension');
  end;
  try
    LandrixEInvoiceSpec(LandrixEInvoiceSpecCount);
    FailNotRaised('ELandrixEInvoiceError for index out of range');
  except
    on E: ELandrixEInvoiceError do ;
  end;
end;

procedure TestFactoriesAndVersions;
var
  Spec: TLandrixEInvoiceSpec;
begin
  Check(LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.XRechnung('3.0.2', esy_UBL), Spec), 'XRechnung 3.0.2 UBL');
  CheckEqualsInvoiceStr('3.0.2', Spec.ExactVersion, 'exact version');
  Check(LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.XRechnung('3.0.1', esy_CII), Spec), 'XRechnung 3.0.1 CII (patch)');
  Check(LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII), Spec), 'XRechnung 3.0 CII');
  CheckEqualsInvoiceStr('xrechnung.xml', Spec.AttachmentFileName, 'XRechnung CII attachment name');
  Check(LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.FacturX('1.10.0', epr_Extended), Spec), 'Factur-X 1.10.0 EXTENDED');
  CheckEqualsInvoiceStr('urn:cen.eu:en16931:2017#conformant#urn:factur-x.eu:1p0:extended', Spec.CustomizationID, 'EXTENDED identifier');
  Check(LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.PeppolBIS('3.0'), Spec), 'Peppol BIS 3.0');
  CheckEqualsInvoiceStr('urn:fdc:peppol.eu:2017:poacc:billing:01:1.0', Spec.ProfileID, 'Peppol ProfileID');
  CheckEqualsInvoiceStr('3.1.0', Spec.ExactVersion, 'Peppol exact version');

  { invalid targets }
  Check(not LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.XRechnung('', esy_UBL), Spec), 'empty version');
  Check(not LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.XRechnung('3', esy_UBL), Spec), 'incomplete version');
  Check(LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.XRechnung('3.0.x', esy_UBL), Spec), 'family 3.0.x');
  Check(not LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.XRechnung('3.0.a', esy_UBL), Spec), 'non-numeric patch');
  Check(not LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.XRechnung('3.0.', esy_UBL), Spec), 'empty patch');
  Check(not LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.XRechnung('3.0.2.1', esy_UBL), Spec), 'four parts');
  Check(not LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.XRechnung('.3.0', esy_UBL), Spec), 'leading dot');
  Check(not LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.XRechnung('2.3', esy_UBL), Spec), 'XRechnung 2.3 not writable');
  Check(not LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.XRechnung('3.0', esy_None), Spec), 'no syntax');
  Check(LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.FacturX('1.10', epr_Basic), Spec), 'Factur-X 1.10 BASIC');
  CheckEqualsInvoiceStr('urn:cen.eu:en16931:2017#compliant#urn:factur-x.eu:1p0:basic', Spec.CustomizationID,
    'BASIC identifier');
  Check(LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.FacturX('1.10', epr_BasicWL), Spec), 'Factur-X 1.10 BASIC WL');
  CheckEqualsInvoiceStr('urn:factur-x.eu:1p0:basicwl', Spec.CustomizationID, 'BASIC WL identifier');
  Check(LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.FacturX('1.10', epr_Minimum), Spec), 'Factur-X 1.10 MINIMUM');
  CheckEqualsInvoiceStr('urn:factur-x.eu:1p0:minimum', Spec.CustomizationID, 'MINIMUM identifier');
  CheckEqualsInvoiceStr('factur-x.xml', Spec.AttachmentFileName, 'MINIMUM attachment name');
  Check(not LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.FacturX('1.10', epr_None), Spec), 'Factur-X without profile');
  { Factur-X 1.10 replaced 1.09: the old release is no longer a target
    DE: Factur-X 1.10 hat 1.09 abgeloest: der alte Stand ist kein Ziel mehr }
  Check(not LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.FacturX('1.09', epr_EN16931), Spec), 'Factur-X 1.09 is gone');
  Check((Spec.Target.Standard = est_None) and not Spec.CanWrite and (Spec.CustomizationID = '') and
    (Spec.RuleSet = ers_None), 'empty entry when not found');
end;

procedure TestZUGFeRD;
var
  Spec: TLandrixEInvoiceSpec;
  T: TLandrixEInvoiceTarget;
begin
  Check(LandrixEInvoiceSameTarget(TLandrixEInvoiceTargets.ZUGFeRD('2.6', epr_EN16931),
    TLandrixEInvoiceTargets.FacturX('1.10', epr_EN16931)), 'ZUGFeRD 2.6 = Factur-X 1.10');
  Check(LandrixEInvoiceSameTarget(TLandrixEInvoiceTargets.ZUGFeRD('2.6.0', epr_Extended),
    TLandrixEInvoiceTargets.FacturX('1.10', epr_Extended)), 'ZUGFeRD 2.6.0 EXTENDED');
  Check(LandrixEInvoiceSameTarget(TLandrixEInvoiceTargets.ZUGFeRD('2.6', epr_XRechnung),
    TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII)), 'ZUGFeRD XRECHNUNG profile');
  Check(LandrixEInvoiceSameTarget(TLandrixEInvoiceTargets.ZUGFeRD('2.6', epr_Basic),
    TLandrixEInvoiceTargets.FacturX('1.10', epr_Basic)), 'ZUGFeRD 2.6 BASIC');
  Check(LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.ZUGFeRD('2.6', epr_Minimum), Spec), 'ZUGFeRD 2.6 MINIMUM');
  CheckEqualsInvoiceStr('XRechnung 3.0 CII', LandrixEInvoiceTargetToStr(TLandrixEInvoiceTargets.ZUGFeRD('2.6', epr_XRechnung)),
    'ZUGFeRD XRECHNUNG name');
  Check(not LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.ZUGFeRD('2.5', epr_Extended), Spec), 'ZUGFeRD 2.5 is gone');
  T := TLandrixEInvoiceTargets.ZUGFeRD('2.1', epr_EN16931);
  Check(not LandrixEInvoiceFindSpec(T, Spec), 'unknown ZUGFeRD release matches nothing');
  CheckEqualsInvoiceStr('Factur-X ZUGFeRD 2.1 EN16931', LandrixEInvoiceTargetToStr(T), 'unknown release stays visible');
end;

procedure TestSameTargetAndNames;
begin
  Check(LandrixEInvoiceSameTarget(TLandrixEInvoiceTargets.XRechnung('3.0.2', esy_UBL),
    TLandrixEInvoiceTargets.XRechnung('3.0', esy_UBL)), 'patch versions are the same target');
  Check(not LandrixEInvoiceSameTarget(TLandrixEInvoiceTargets.XRechnung('3.0', esy_UBL),
    TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII)), 'different syntax');
  Check(not LandrixEInvoiceSameTarget(TLandrixEInvoiceTargets.FacturX('1.10', epr_EN16931),
    TLandrixEInvoiceTargets.FacturX('1.08', epr_EN16931)), 'different minor version');
  CheckEqualsInvoiceStr('XRechnung 3.0.2 UBL', LandrixEInvoiceTargetToStr(TLandrixEInvoiceTargets.XRechnung('3.0.2', esy_UBL)), 'XRechnung name');
  CheckEqualsInvoiceStr('Factur-X 1.10 EXTENDED', LandrixEInvoiceTargetToStr(TLandrixEInvoiceTargets.FacturX('1.10', epr_Extended)), 'Factur-X name');
  CheckEqualsInvoiceStr('Peppol BIS 3.0', LandrixEInvoiceTargetToStr(TLandrixEInvoiceTargets.PeppolBIS('3.0')), 'Peppol name');
end;

procedure TestDetect;
var
  Spec: TLandrixEInvoiceSpec;
  Ext: Boolean;
begin
  { identifiers as written by XRechnung-for-Delphi }
  Check(LandrixEInvoiceDetectSpec('Invoice',
    'urn:cen.eu:en16931:2017#compliant#urn:xeinkauf.de:kosit:xrechnung_3.0#conformant#urn:xeinkauf.de:kosit:extension:xrechnung_3.0',
    Spec, Ext), 'XRechnung UBL with extension');
  Check(Ext, 'extension reported');
  Check(Spec.Target.Syntax = esy_UBL, 'extension: UBL entry');
  Check(LandrixEInvoiceDetectSpec('CreditNote',
    'URN:CEN.EU:EN16931:2017#COMPLIANT#URN:XEINKAUF.DE:KOSIT:XRECHNUNG_3.0', Spec, Ext), 'credit note, upper case');
  Check(not Ext, 'no extension');
  Check(LandrixEInvoiceDetectSpec('CrossIndustryInvoice',
    'urn:cen.eu:en16931:2017#compliant#urn:xeinkauf.de:kosit:xrechnung_3.0', Spec, Ext), 'XRechnung CII');
  Check(Spec.Target.Standard = est_XRechnung, 'XRechnung CII standard');
  Check(LandrixEInvoiceDetectSpec('CrossIndustryInvoice', 'urn:cen.eu:en16931:2017', Spec, Ext), 'Factur-X EN16931');
  Check(Spec.Target.Profile = epr_EN16931, 'EN16931 profile');
  Check(LandrixEInvoiceDetectSpec('CrossIndustryInvoice', 'urn:factur-x.eu:1p0:minimum', Spec, Ext) and
    (Spec.Target.Profile = epr_Minimum), 'Factur-X MINIMUM');
  Check(LandrixEInvoiceDetectSpec('CrossIndustryInvoice', 'urn:factur-x.eu:1p0:basicwl', Spec, Ext) and
    (Spec.Target.Profile = epr_BasicWL), 'Factur-X BASIC WL');
  Check(LandrixEInvoiceDetectSpec('CrossIndustryInvoice', 'urn:cen.eu:en16931:2017#compliant#urn:factur-x.eu:1p0:basic',
    Spec, Ext) and (Spec.Target.Profile = epr_Basic), 'Factur-X BASIC');
  Check(not LandrixEInvoiceDetectSpec('CrossIndustryInvoice', 'urn:zugferd.de:2p0:basic', Spec, Ext),
    'BASIC identifier without the EN 16931 prefix not recognised');
  Check(LandrixEInvoiceDetectSpec('CrossIndustryInvoice', 'urn:zugferd.de:2p0:minimum', Spec, Ext) and
    (Spec.Target.Standard = est_FacturX) and (Spec.Target.Profile = epr_Minimum), 'ZUGFeRD MINIMUM identifier');
  Check(LandrixEInvoiceDetectSpec('CrossIndustryInvoice', ' URN:ZUGFERD.DE:2P0:BASICWL ', Spec, Ext) and
    (Spec.Target.Profile = epr_BasicWL), 'ZUGFeRD BASIC WL identifier, case and white space');
  Check(LandrixEInvoiceDetectSpec('CrossIndustryInvoice', 'urn:cen.eu:en16931:2017#compliant#urn:zugferd.de:2p0:basic',
    Spec, Ext) and (Spec.Target.Profile = epr_Basic), 'ZUGFeRD BASIC identifier');
  Check(LandrixEInvoiceDetectSpec('CrossIndustryInvoice',
    'urn:cen.eu:en16931:2017#conformant#urn:zugferd.de:2p0:extended', Spec, Ext) and
    (Spec.Target.Profile = epr_Extended) and not Ext, 'ZUGFeRD EXTENDED identifier');
  CheckEqualsInvoiceStr('urn:cen.eu:en16931:2017#conformant#urn:factur-x.eu:1p0:extended', Spec.CustomizationID,
    'the entry keeps the Factur-X identifier');
  Check(not LandrixEInvoiceDetectSpec('Invoice', 'urn:zugferd.de:2p0:minimum', Spec, Ext),
    'ZUGFeRD identifier in UBL');
  Check(LandrixEInvoiceDetectSpec('CrossIndustryInvoice',
    '  urn:cen.eu:en16931:2017#compliant#urn:xeinkauf.de:kosit:xrechnung_3.0#conformant#urn:xeinkauf.de:kosit:extension:xrechnung_3.0 ',
    Spec, Ext), 'XRechnung CII with extension, surrounding white space');
  Check(Ext and (Spec.Target.Syntax = esy_CII), 'CII extension reported');
  Check(not LandrixEInvoiceDetectSpec('invoice', 'urn:cen.eu:en16931:2017#compliant#urn:xeinkauf.de:kosit:xrechnung_3.0',
    Spec, Ext), 'root name is case-sensitive');
  Check(Spec.Target.Standard = est_None, 'empty entry when not detected');
  Check(LandrixEInvoiceDetectSpec('Invoice', 'urn:cen.eu:en16931:2017', Spec, Ext) and
    (Spec.Target.Standard = est_EN16931) and (Spec.Target.Syntax = esy_UBL), 'EN 16931 in UBL');
  Check(LandrixEInvoiceSameTarget(Spec.Target, TLandrixEInvoiceTargets.EN16931('2017.0')), 'EN 16931 factory');
  CheckEqualsInvoiceStr('EN 16931 2017.0', LandrixEInvoiceTargetToStr(Spec.Target), 'EN 16931 name');
  Check(Spec.ProfileID = '', 'EN 16931 without a default profile');
  Check(not LandrixEInvoiceDetectSpec('Order', 'urn:cen.eu:en16931:2017', Spec, Ext), 'unknown root');
  Check(not LandrixEInvoiceDetectSpec('Invoice',
    'urn:cen.eu:en16931:2017#compliant#urn:xoev-de:kosit:standard:xrechnung_2.3', Spec, Ext), 'XRechnung 2.3 not yet');
end;

procedure TestCodeListsOfXRechnung;
var
  Spec: TLandrixEInvoiceSpec;
begin
  Check(LandrixEInvoiceFindSpec(TLandrixEInvoiceTargets.XRechnung('3.0', esy_UBL), Spec), 'entry');
  Check(Pos('urn:xoev-de:kosit:codeliste:rec20_3', Spec.CodeLists) > 0, 'rec20_3 listed');
  Check(Pos('urn:xoev-de:xrechnung:codeliste:untdid.4461_3', Spec.CodeLists) > 0, '4461 in the XRechnung namespace');
end;

function SpecOf(const ATarget: TLandrixEInvoiceTarget): TLandrixEInvoiceSpec;
begin
  Check(LandrixEInvoiceFindSpec(ATarget, Result), 'spec ' + string(LandrixEInvoiceTargetToStr(ATarget)));
end;

{ XMP description per target: conformance level with blanks, attachment
  name of the entry, nothing for UBL. }
procedure TestPdfXmp;
const
  Head = '<rdf:Description xmlns:fx="urn:factur-x:pdfa:CrossIndustryDocument:invoice:1p0#" rdf:about="">' + #10 +
    '<fx:DocumentType>INVOICE</fx:DocumentType>' + #10;
begin
  CheckEqualsStr(Head + '<fx:DocumentFileName>factur-x.xml</fx:DocumentFileName>' + #10 +
    '<fx:Version>1.0</fx:Version>' + #10 +
    '<fx:ConformanceLevel>EN 16931</fx:ConformanceLevel></rdf:Description>',
    string(LandrixEInvoicePdfXmpDescription(TLandrixEInvoiceTargets.FacturX('1.10', epr_EN16931))), 'EN 16931');
  Check(Pos('<fx:ConformanceLevel>BASIC WL</fx:ConformanceLevel>',
    string(LandrixEInvoicePdfXmpDescription(TLandrixEInvoiceTargets.FacturX('1.10', epr_BasicWL)))) > 0, 'BASIC WL');
  Check(Pos('<fx:DocumentFileName>xrechnung.xml</fx:DocumentFileName>' + #10 + '<fx:Version>3.0</fx:Version>' + #10 +
    '<fx:ConformanceLevel>XRECHNUNG</fx:ConformanceLevel>',
    string(LandrixEInvoicePdfXmpDescription(TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII)))) > 0, 'XRechnung CII');
  CheckEqualsStr('', string(LandrixEInvoicePdfXmpDescription(TLandrixEInvoiceTargets.XRechnung('3.0', esy_UBL))),
    'UBL is not embedded');
  CheckEqualsStr('', string(LandrixEInvoicePdfXmpDescription(TLandrixEInvoiceTargets.FacturX('9.9', epr_Extended))),
    'unknown target');
  Check(Pos('<pdfaSchema:prefix>fx</pdfaSchema:prefix>', LandrixEInvoicePdfXmpSchema) > 0, 'schema prefix fx');
end;

procedure TestRules;
var
  XrUbl, XrCii, FxEn, FxExt, Peppol: TLandrixEInvoiceSpec;
  Rule: TLandrixEInvoiceRule;
  I: Integer;
begin
  XrUbl := SpecOf(TLandrixEInvoiceTargets.XRechnung('3.0', esy_UBL));
  XrCii := SpecOf(TLandrixEInvoiceTargets.XRechnung('3.0', esy_CII));
  FxEn := SpecOf(TLandrixEInvoiceTargets.FacturX('1.10', epr_EN16931));
  FxExt := SpecOf(TLandrixEInvoiceTargets.FacturX('1.10', epr_Extended));
  Peppol := SpecOf(TLandrixEInvoiceTargets.PeppolBIS('3.0'));
  Check(LandrixEInvoiceRuleLevel(FxExt, LandrixEInvoiceRuleLineSubLines) = erl_Allowed, 'sub lines EXTENDED');
  Check(LandrixEInvoiceRuleLevel(FxEn, LandrixEInvoiceRuleLineSubLines) = erl_Forbidden, 'sub lines EN16931');
  Check(LandrixEInvoiceRuleLevel(XrCii, LandrixEInvoiceRuleLineSubLines) = erl_Forbidden, 'sub lines XRechnung CII');
  Check(LandrixEInvoiceRuleLevel(XrUbl, LandrixEInvoiceRuleLineSubLines) = erl_Allowed, 'sub lines XRechnung UBL');
  Check(LandrixEInvoiceRuleLevel(Peppol, LandrixEInvoiceRuleLineSubLines) = erl_Discouraged, 'sub lines Peppol');
  Check(LandrixEInvoiceRuleLevel(FxExt, LandrixEInvoiceRuleLineDelivery) = erl_Allowed, 'line delivery EXTENDED');
  Check(LandrixEInvoiceRuleLevel(XrCii, LandrixEInvoiceRuleLineDelivery) = erl_Forbidden, 'line delivery XRechnung CII');
  Check(LandrixEInvoiceRuleLevel(XrUbl, LandrixEInvoiceRuleBuyerReferencePlaceholder) = erl_Allowed, 'placeholder XRechnung');
  Check(LandrixEInvoiceRuleLevel(FxEn, LandrixEInvoiceRuleBuyerReferencePlaceholder) = erl_Forbidden, 'placeholder Factur-X');
  Check(LandrixEInvoiceRuleLevel(Peppol, LandrixEInvoiceRuleElectronicAddressDefaultEM) = erl_Forbidden, 'EM Peppol');
  Check(LandrixEInvoiceRuleLevel(XrUbl, LandrixEInvoiceRuleElectronicAddressDefaultEM) = erl_Allowed, 'EM XRechnung');
  Check(LandrixEInvoiceRuleLevel(FxEn, 'No.Such.Key') = erl_Allowed, 'unknown key allowed');
  Check(LandrixEInvoiceRuleLevel(XrCii, LandrixEInvoiceRuleMultiplePrecedingInvoices) = erl_Forbidden,
    'preceding invoices XRechnung CII');
  Check(LandrixEInvoiceRuleLevel(FxEn, LandrixEInvoiceRuleMultiplePrecedingInvoices) = erl_Forbidden,
    'preceding invoices EN16931');
  Check(LandrixEInvoiceRuleLevel(SpecOf(TLandrixEInvoiceTargets.FacturX('1.10', epr_Basic)),
    LandrixEInvoiceRuleMultiplePrecedingInvoices) = erl_Allowed, 'preceding invoices BASIC');
  Check(LandrixEInvoiceRuleLevel(FxExt, LandrixEInvoiceRuleMultiplePrecedingInvoices) = erl_Allowed,
    'preceding invoices EXTENDED');
  Check(LandrixEInvoiceRuleLevel(XrUbl, LandrixEInvoiceRuleMultiplePrecedingInvoices) = erl_Allowed,
    'preceding invoices UBL');
  Check(LandrixEInvoiceRuleLevel(Peppol, LandrixEInvoiceRuleBuyerReferencePlaceholder) = erl_Allowed, 'placeholder Peppol');
  Check(LandrixEInvoiceRuleLevel(XrUbl, LandrixEInvoiceRuleLineOrderNumber) = erl_Forbidden, 'line order number UBL');
  Check(LandrixEInvoiceRuleLevel(Peppol, LandrixEInvoiceRuleDeliveryNote) = erl_Forbidden, 'delivery note Peppol');
  Check(LandrixEInvoiceRuleLevel(XrUbl, LandrixEInvoiceRuleBuyerIDWithGlobalID) = erl_Forbidden, 'one buyer ID UBL');
  Check(LandrixEInvoiceRuleLevel(FxExt, LandrixEInvoiceRuleBuyerIDWithGlobalID) = erl_Allowed, 'buyer IDs EXTENDED');
  Check(LandrixEInvoiceRuleLevel(Peppol, LandrixEInvoiceRuleSellerIDWithGlobalID) = erl_Forbidden, 'one seller ID UBL');
  Check(LandrixEInvoiceRuleLevel(XrCii, LandrixEInvoiceRuleSellerIDWithGlobalID) = erl_Allowed, 'seller IDs CII');
  Check(LandrixEInvoiceRuleLevel(FxExt, LandrixEInvoiceRuleTestIndicator) = erl_Allowed, 'test indicator EXTENDED');
  Check(LandrixEInvoiceRuleLevel(FxEn, LandrixEInvoiceRuleTestIndicator) = erl_Forbidden, 'test indicator EN16931');
  Check(LandrixEInvoiceRuleLevel(XrUbl, LandrixEInvoiceRuleInvoicee) = erl_Forbidden, 'invoicee UBL');
  Check(LandrixEInvoiceRuleLevel(FxExt, LandrixEInvoiceRulePayeeExtended) = erl_Allowed, 'payee details EXTENDED');
  Check(LandrixEInvoiceRuleLevel(XrCii, LandrixEInvoiceRulePayeeExtended) = erl_Forbidden, 'payee details XRechnung');
  Check(LandrixEInvoiceRuleLevel(Peppol, LandrixEInvoiceRuleContactDepartment) = erl_Forbidden, 'department UBL');
  Check(LandrixEInvoiceRuleLevel(FxEn, LandrixEInvoiceRuleContactDepartment) = erl_Allowed, 'department CII');
  Check(LandrixEInvoiceFindRule(Peppol, LandrixEInvoiceRuleLineSubLines, Rule) and (Rule.Source = 'UBL-CR-646 (warning)'),
    'rule with source');
  Check(LandrixEInvoiceRuleCount > 0, 'rules');
  for I := 0 to LandrixEInvoiceRuleCount - 1 do
    Check((LandrixEInvoiceRule(I).Key <> '') and (LandrixEInvoiceRule(I).Source <> ''), 'rule ' + IntToStr(I) + ' complete');
end;

procedure Register;
begin
  RegisterTest('Specs.EveryEntryFoundByItsTarget', TestEveryEntryFoundByItsTarget);
  RegisterTest('Specs.FactoriesAndVersions', TestFactoriesAndVersions);
  RegisterTest('Specs.ZUGFeRD', TestZUGFeRD);
  RegisterTest('Specs.SameTargetAndNames', TestSameTargetAndNames);
  RegisterTest('Specs.Detect', TestDetect);
  RegisterTest('Specs.CodeListsOfXRechnung', TestCodeListsOfXRechnung);
  RegisterTest('Specs.Rules', TestRules);
  RegisterTest('Specs.PdfXmp', TestPdfXmp);
end;

end.
