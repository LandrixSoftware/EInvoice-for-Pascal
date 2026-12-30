{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ Console test runner. Exit code 0 = all tests passed.

  Usage: LandrixEInvoiceTests [repository-root] [-filter=Prefix] [-counts]
  (-counts: checks and milliseconds of every test, to compare two runs) }

program LandrixEInvoiceTests;

{$I LandrixEInvoice.inc}

{$IFDEF MSWINDOWS}
  {$APPTYPE CONSOLE}
{$ENDIF}

uses
  SysUtils,
  LandrixEInvoiceTestFramework,
  LandrixEInvoiceTestSelf,
  LandrixEInvoiceTestTypes,
  LandrixEInvoiceTestLexical,
  LandrixEInvoiceTestFiles,
  LandrixEInvoiceTestNullable,
  LandrixEInvoiceTestModel,
  LandrixEInvoiceTestCompat,
  LandrixEInvoiceTestSpecs,
  LandrixEInvoiceTestCheck,
  LandrixEInvoiceTestCheckPeppol,
  LandrixEInvoiceTestAdvisory,
  LandrixEInvoiceTestIdentifiers,
  LandrixEInvoiceTestValidator,
  LandrixEInvoiceTestKositReport,
  LandrixEInvoiceTestKsef,
  LandrixEInvoiceTestCII,
  LandrixEInvoiceTestCIIProfiles,
  LandrixEInvoiceTestCIICodeRules,
  LandrixEInvoiceTestCIICardinalityRules,
  LandrixEInvoiceTestUBL,
  LandrixEInvoiceTestScenarioRun,
  LandrixEInvoiceTestMapCII,
  LandrixEInvoiceTestMapUBL,
  LandrixEInvoiceTestCompatAdapter,
  LandrixEInvoiceTestPdf,
  LandrixEInvoiceTestPdfSyntax,
  LandrixEInvoiceTestSweep,
  LandrixEInvoiceTestBusinessCases,
  LandrixEInvoiceTestFacade,
  LandrixEInvoiceTestCalculate,
  LandrixEInvoiceTestSubLines,
  LandrixEInvoiceTestRender,
  LandrixEInvoiceTestRenderMarkdown;

function FilterParam: string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to ParamCount do
    if Copy(ParamStr(I), 1, 8) = '-filter=' then
      Result := Copy(ParamStr(I), 9, MaxInt);
end;

begin
  LandrixEInvoiceTestSelf.Register;
  LandrixEInvoiceTestTypes.Register;
  LandrixEInvoiceTestLexical.Register;
  LandrixEInvoiceTestFiles.Register;
  LandrixEInvoiceTestNullable.Register;
  LandrixEInvoiceTestModel.Register;
  LandrixEInvoiceTestCompat.Register;
  LandrixEInvoiceTestSpecs.Register;
  LandrixEInvoiceTestCheck.Register;
  LandrixEInvoiceTestCheckPeppol.Register;
  LandrixEInvoiceTestAdvisory.Register;
  LandrixEInvoiceTestIdentifiers.Register;
  LandrixEInvoiceTestValidator.Register;
  LandrixEInvoiceTestKositReport.Register;
  LandrixEInvoiceTestKsef.Register;
  LandrixEInvoiceTestCII.Register;
  LandrixEInvoiceTestCIIProfiles.Register;
  LandrixEInvoiceTestCIICodeRules.Register;
  LandrixEInvoiceTestCIICardinalityRules.Register;
  LandrixEInvoiceTestUBL.Register;
  LandrixEInvoiceTestScenarioRun.Register;
  LandrixEInvoiceTestMapCII.Register;
  LandrixEInvoiceTestMapUBL.Register;
  LandrixEInvoiceTestCompatAdapter.Register;
  LandrixEInvoiceTestPdf.Register;
  LandrixEInvoiceTestPdfSyntax.Register;
  LandrixEInvoiceTestSweep.Register;
  LandrixEInvoiceTestBusinessCases.Register;
  LandrixEInvoiceTestFacade.Register;
  LandrixEInvoiceTestCalculate.Register;
  LandrixEInvoiceTestSubLines.Register;
  LandrixEInvoiceTestRender.Register;
  LandrixEInvoiceTestRenderMarkdown.Register;
  LandrixEInvoiceTestValidator.RegisterLast;
  ExitCode := RunAllTests(FilterParam);
end.
