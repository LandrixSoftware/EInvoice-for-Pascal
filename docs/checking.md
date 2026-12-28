# Checking

[Deutsch](de/checking.md)

```pascal
Errors := TLandrixEInvoice.Check(Invoice, Target, [], Diagnostics);
```

`Check` runs the checks of `SaveTo*` without writing and returns the number of errors
`SaveTo*` would refuse on. Overloads exist for the three syntax models.

## What is checked

- The business rules of the target: EN 16931 (BR-...), the calculation rules (BR-CO-10 to
  BR-CO-17), the VAT category rules (BR-S-..., BR-Z-..., BR-E-..., BR-AE-..., BR-IC-...,
  BR-G-..., BR-O-..., BR-AF-... and BR-AG-... or BR-IG-... and BR-IP-..., BR-B-01, BR-B-02, BR-CO-03, BR-CO-04, BR-CO-09,
  BR-CO-18), the other BR-CO rules (reasons, seller identifier, payment terms), XRechnung
  (BR-DE-...), Peppol (PEPPOL-EN16931-...), the code list rules of XRechnung, Peppol and plain EN 16931 (BR-CL-...)
  the rules of Factur-X EXTENDED (BR-FXEXT-...), rules of the Factur-X 1.10 specification that
  no schematron checks (BASIC to EXTENDED: BR-FX-02, a base quantity BT-149 needs the unit of the
  invoiced quantity BT-130; BR-FX-07, information: a base quantity used as a divisor is above zero;
  BR-FX-DE-04, a warning with seller and buyer in Germany: every line of an invoice other than a
  prepayment invoice 386 has the delivery date BT-72, the invoicing period BG-14 or a line period
  BG-26, and without BT-72 at least the delivery country BT-80; for all profiles, warnings with
  seller and buyer in Germany, a missing buyer country counting as Germany as MINIMUM does not
  carry it: BR-FX-DE-05, MINIMUM and BASIC WL use the type code 751, and BR-FX-DE-06, BASIC to
  EXTENDED do not use it),
  the syntax rules on several payment instructions (CII-SR-467, CII-SR-468, UBL-SR-47, UBL-SR-54,
  UBL-SR-55; the UBL writer writes BT-82 once, so UBL-SR-46 always holds), the MIME code and file name
  of an attached document in UBL (UBL-DT-06, UBL-DT-07), BR-DEC-15 (CII),
  BR-TMP-2, BR-DEX-14 and the code lists of the extension (BR-DEX-01, BR-DEX-04 to BR-DEX-08)
  (XRechnung). Each violation is an entry of kind
  `edk_RuleViolation` with its rule identifier in `RuleID`.
- The identifiers and tests follow the rule set of the target (`Spec.RuleSet`), as its official
  configuration reports them: XRechnung uses CEN 1.3.16 (IGIC and IPSI: BR-AF-..., BR-AG-...), Peppol BIS
  3.1.0 and plain EN 16931 (`est_EN16931`, the configuration LandrixSoftware/validator-configuration-en16931)
  CEN 1.3.17 (BR-IG-..., BR-IP-...; its BR-CO-09 list lacks the
  prefix EL of Greece, so an EL VAT identifier violates it there), Factur-X 1.10 its own rule set (BR-IG-..., BR-IP-..., BR-FXEXT-IG-01,
  BR-FXEXT-IP-01; BR-CO-25 a warning from BASIC WL on; BR-50 and BR-61 also without any account).
  `CheckRule` with an identifier of another rule set returns True (does not apply).
- For Factur-X, the code checks of the Factur-X Schematron (FX-SCH-A-..., BR-FXEXT-27) on the CII syntax
  model as it is written, also for a CII model you pass to `Check` or `SaveTo*` directly, and
  its cardinality checks (FX-SCH-A-..., BR-FXEXT-13 and BR-FXEXT-14) the same way, and from BASIC
  on BR-FX-01 and BR-FX-02 of the specification for what only the CII model can hold: the applied
  gross and net price and the effective net price of a line have all or none a base quantity, the
  same one with the same unit (`LandrixEInvoiceCheckCIIPrices`; the invoice model holds one base
  quantity, so an invoice you write never breaks them). For XRechnung
  CII, the count rules among the CII syntax rules of EN 16931 (CII-SR-...) the same way.
- Everything the mapping reports: content the target or its Factur-X profile cannot hold
  (`edk_NotAllowed`), required content that is missing (`edk_MissingElement`), values that
  cannot be converted.

Rules the writers always meet when they map a `TLandrixInvoice` (the model cannot hold what they
forbid, or the writer derives the value) have no row, so `Check` and `eio_CheckOnRead` do not
report them; the header of `source/LandrixEInvoiceCheck.pas` names them (the Peppol ones the header
of `source/LandrixEInvoiceCheckPeppol.pas`). A few such rules keep a row because the model can
hold data the writer would drop (BR-CO-03, for example). A syntax model you fill and check
directly is not covered by this guarantee. For a document from elsewhere, the validator checks
them on the file itself.

The rule check predicts what the KoSIT validator would report for the written document. It
does not replace the validator: schema and Schematron checks of the official configuration
remain the reference, and the library runs them too, without Java
([Validating](validation.md)). Not checked yet, among others: the decimal rules BR-DEC except
BR-DEC-15, which the written document always meets (the writers write amounts with two decimals) but a document
as read may break, so the validator judges them there. The format rules
BR-DE-17, BR-DE-19, BR-DE-20 (IBAN check sum), BR-DE-27, BR-DE-28 and BR-51 are checked; all of
them are warnings except BR-51 in CII.

The PEPPOL-EN16931 rules that the XRechnung Schematron contains as well apply to XRechnung and
Peppol: R003 (Peppol only), R005, R010, R020, R040 to R042, R046, R053 to R055, R061, R110,
R111, R120, R121 and R130. They compare amounts, prices and quantities exactly as they are
written, with the tolerance of the Schematron (0.02; XRechnung 0.5 for the invoice currency HUF)
and its division of the price by the base quantity (18 decimals, rounded half down, as the
Saxon processor of the validator computes it). R120 (line net amount) is a warning in XRechnung and an
error in Peppol. Not every rule can fail on what the library writes: a percentage, base amount,
gross price or base quantity of 0 is not written, and the model holds one VAT total per currency.

For Peppol, the rules that only the Peppol Schematron 3.1.0 contains are checked as well: the
other PEPPOL-EN16931 rules (notes, profile, type codes, exemption reason codes, the Peppol code
lists), PEPPOL-COMMON-R040 to R062 (formats and check digits of identifiers by scheme, e.g. GLN,
Norwegian, Danish, Belgian, Italian, Swedish, Australian and Luxembourg numbers) and the national
rules of Germany (DE-R-...), Denmark, Greece, Iceland, Italy, the Netherlands, Norway, Slovakia and
Sweden. A national
rule applies when the Schematron's country condition holds for the written document (the VAT
identifier prefix or the postal country of seller and buyer). Rules the UBL writer always meets
(for example the date format or the specification identifier) need no check. Of the cardinality
rules of 3.1.0 (PEPPOL-EN16931-R141 to R276, an element exactly once) the 43 the writer can break
are checked: a party, postal address, VAT category, item, payee or tax representative without a
required element, a preceding invoice reference without number and date, an invoice without type
code or currency code. The credit note rules (R141 to R208) apply to type 381, which is written as `ubl:CreditNote`,
the invoice rules (R210 to R276) to every other type. The OpenPEPPOL unit tests of the release are
the reference (`tools/rulecheck/peppol-oracle.py`); for the cardinality rules they cover only two the
writer always meets, so `peppol-oracle.py --written` compares those with a row on written files with
the KoSIT validator.

The code list rules BR-CL-01 to BR-CL-26 use the lists of the validators. Those of XRechnung 3.0.2
(CEN 1.3.16) are slightly older than the code lists of the library: the currency STD is accepted
and STN is not, CII accepts the country AN and not SS, the EAS codes 0219 and 0220 are accepted
and 9960 is not, the newest ICD codes (0249 to 0251) and the Spanish VAT exemption reason codes
(VATEX-ES-...) are not, and in UBL the 18 newest note subject codes are not. Those of Peppol BIS
3.1.0 and plain EN 16931 (CEN 1.3.17) are the lists of the library. Both accept the VAT category B. Codes are compared case sensitively after removing blanks around them, the VAT
exemption reason code (BR-CL-22) after upper-casing it and the MIME code (BR-CL-24) exactly as
written. XRechnung reports BR-CL-21 and BR-CL-23 as warnings, and when the invoice is written
with the XRechnung extension it reports BR-DEX-04, 05, 06, 01, 07 and 08 instead of BR-CL-10, 11, 21, 24,
25 and 26 (the same checks, the extension codes XR01 to XR03 and the MIME code application/xml allowed;
KoSIT keeps those BR-CL findings in its report at level information). UBL writes the invoice type code 381 as
`ubl:CreditNote` and every other code as `ubl:Invoice`, so a code of the credit note list such as
261 violates BR-CL-01 in UBL.

The Factur-X code checks have one identifier per profile (for the invoice type code
FX-SCH-A-000555 in EN 16931, FX-SCH-A-000635 in EXTENDED). Each compares the value as written,
unchanged and case sensitively, with the code list of its profile; a blank element is not
written and not checked. As in the Schematron, some apply only in a context: the reason code
of an allowance or a charge (charge indicator `false` or `true`), the scheme, MIME code, type
code or date format of a referenced document with type code 130, 50 or 916, the currency of a
VAT total that equals the invoice or VAT accounting currency (a currency that is both counts for
the invoice currency only, because the Schematron fires the first matching rule).
BR-FXEXT-27 (EXTENDED) takes the list for the type code of a product characteristic from its
`@listID`: FACTUR-X, UNTDID 6313, 6063, 7143 or 7405; without `@listID` a FACTUR-X or 6313 code.
As the Schematron does, it ignores white space at both ends; white space inside the value and an
empty value (an element written only for its attributes) fail. An unknown `@listID` also fails
FX-SCH-A-002413. The CII model does not tell an empty attribute or element from a missing one: in
a document read, an empty `listID=""` counts as no `@listID` and an empty `<ram:TypeCode/>` without
attributes is not checked (the writer writes neither).
The mapping from `TLandrixInvoice` writes no such type code.
(The internal unit `LandrixEInvoiceCIICodeRules` holds the table; its
`LandrixEInvoiceCheckCIICodeRule` checks a single identifier.)

The Factur-X cardinality checks (at most, exactly or at least n occurrences of a child, a
required attribute; BR-FXEXT-13 and BR-FXEXT-14: at most one gross and one net price without
type code in EXTENDED) count what the CII writer writes: a text that is not blank, a value
element with content or an attribute, an object that is not empty, every list entry. An identifier belongs to
every profile whose Schematron has it. 163 of the 559 can never fail on the syntax model, because
it holds the element once at most, the context condition requires it or it is the only child of
an optional object, which is written only with it; the other 396 are checked, with the conditions of the
Schematron (allowance or charge, document type code, VAT identifier scheme VA or FC, a VAT total
in the invoice or VAT accounting currency). An upper bound is an `edk_RuleViolation` such as
`occurs 2 times with ram:ID/@schemeID 'VA'; Factur-X EN16931 allows at most 1`. A missing element
or attribute is usually reported by the writer already (`edk_MissingElement`, from the Factur-X
field table): the writer's entry for that element then gets the identifier of the assert in
`RuleID`, so the check adds no second entry for it (the mapping from `TLandrixInvoice` may still
report the source field of its own). Where the writer reports nothing (four lower bounds the field table
does not have, e.g. FX-SCH-A-000408 in MINIMUM, and reading with `eio_CheckOnRead`), the lower
bound is an `edk_RuleViolation` of its own. Several upper bounds of BASIC and EN 16931 repeat
what the schema of the profile already forbids (two net prices, for example), so the validator
reports a schema error there instead. (The internal unit `LandrixEInvoiceCIICardinalityRules`
holds the table; `LandrixEInvoiceCheckCIICardinalityRule` checks a single identifier.)

For XRechnung CII (rule set CEN 1.3.16) the same table holds the count rules among the CII syntax
rules of the EN 16931 Schematron: its 52 `count()` asserts except CII-SR-462, CII-SR-467, CII-SR-468
and CII-SR-470, which compare values (CII-SR-467 and CII-SR-468 are rules of the rule check above). 19
of the 48 can fail on the syntax model: at most one contact of the seller and of the buyer
(CII-SR-455, CII-SR-456), one payment terms element and one description in all of them (CII-SR-452,
CII-SR-453), one tax point date in all VAT breakdown entries together (CII-SR-461), one tender (type
code 50, CII-SR-457) and one invoiced object (130, CII-SR-458) among the referenced documents of the
header, one invoiced object per line (CII-SR-474), one name and one attached object in all the
documents of type 916 together (CII-SR-475, CII-SR-476: an invoice with two attachments that both have
a description or a file is reported as information), exactly one type code of the document
(CII-SR-014), one specification identifier (CII-SR-010), one net price amount (CII-SR-439,
CII-SR-441), exactly one VAT element (`ram:ApplicableTradeTax`) per line (CII-SR-454), a description
and a value per product characteristic (CII-SR-069, CII-SR-072), and at most one note per line
(CII-SR-039, CII-SR-040). It also holds CII-SR-465 and CII-SR-466: the contacts of the seller (of the
buyer) must not have a person name and a department name, even in different contacts (the mapping from
`TLandrixInvoice` writes the department only without a person name, so only a syntax model you fill
yourself or read from XML can break them). The others concern elements the model holds once at most or
does not have. As in the Schematron, CII-SR-457 and CII-SR-458 compare the type code as written,
CII-SR-474 to CII-SR-476 with white space collapsed. The severity is the one the XRechnung
configuration of KoSIT gives the rules: fatal ones are errors, and so are CII-SR-452, CII-SR-453,
CII-SR-454, CII-SR-465 and CII-SR-466, which the Schematron flags as warnings; CII-SR-475 and
CII-SR-476 are information (`eds_Info`), the other warnings `eds_Warning`. In the Factur-X profiles
the rules keep the severity of the Schematron. Only an error takes the writer's entry over, and never
a rule that counts over a path of two elements. A line agreement or other context the writer does not
write (because it is empty) is not checked, as the Schematron has no context there. The Factur-X
Schematrons contain eight of the rules (CII-SR-465, CII-SR-466, CII-SR-469, CII-SR-472 to CII-SR-476),
which apply there per profile (CII-SR-465 and CII-SR-466 in BASIC WL, BASIC and EN16931 as errors;
CII-SR-465, CII-SR-466 and CII-SR-474 to CII-SR-476 can fail on the model). The other 428 CII-SR
asserts of the EN 16931 Schematron are not checked here: 426 warnings, 422 of them `not(...)` asserts
(421 that an element should not be present, CII-SR-186 on an attribute), and the fatal CII-SR-046 (a
global identifier needs a scheme identifier) and CII-SR-463 (an allowance or charge needs its
indicator). The validator reports them.

The rules judge the invoice as it would be written. A VAT rate the invoice does not set is 0
and is written as 0; lines, allowances and charges of category O are written without rate.

## Severity

Every entry has a `Severity`: `eds_Error`, `eds_Warning` or `eds_Info`. Errors are what
`SaveTo*` refuses on. With `eio_Strict`, content the target does not allow and discouraged
content count as errors too.

```pascal
for I := 0 to Integer(D.Count) - 1 do
  if D[I].Severity = eds_Error then
    WriteLn(string(D[I].RuleID), ' ', string(D[I].Message));
```

Every violation of a rule on the invoice model names the business terms the rule is about in
`Terms` (e.g. `BT-106, BT-131`); the Factur-X code asserts keep the element path in `Path`. The
calculation rules also tell what they expected and found: BR-CO-10 to BR-CO-17,
BR-FXEXT-CO-10 to BR-FXEXT-CO-13, BR-FXEXT-CO-15, BR-FXEXT-CO-16, BR-DEX-09, the taxable and tax
amounts of the VAT category rules (BR-S-08, BR-S-09, BR-E-08, BR-E-09 and so on for each category) and
PEPPOL-EN16931-R040, R046, R110, R111 and R120 set `Expected` and `Found` (decimal numbers with `.`,
dates as `YYYY-MM-DD`; `Found` as written, `Expected` as the rule computes it, which can have more
decimals; for R110 `Expected` is the invoicing period start date, which the line start date must not
precede, for R111 the invoicing period end date, which the line end date must not exceed), `Calculation`
(how the expected value came about, in English; the wording may change) and
`Path`, the model path of the first wrong place, e.g. `InvoiceLines[0].LineAmount` or
`TaxAmountSubtotals[1].TaxAmount` (indexes from 0). R041, R042, R121, R130, the exemption reason
rules BR-xx-10 and BR-FX-DE-04 to BR-FX-DE-06 set the path only. Where BR-S-08 in UBL finds no line,
document level allowance or charge with the category and rate of the breakdown, or BR-xx-08 of another
category in UBL finds no invoice line at all, it explains this in `Calculation` and leaves `Expected`
and `Found` empty. BR-CO-17 compares magnitudes, as the official rule does, so it shows them (except
for a rate that rounds to 0, where the tax amount itself must round to 0). BR-xx-09 of the categories with a
rate (S, and in UBL L (IGIC) and M (IPSI)) compares magnitudes too, without that exception. A rule
that judges several places reports the first one. When the target writes
sub lines flat, a path into the lines is left out, as it would not fit your invoice. The other
rules leave these fields empty for now. Reading and writing keep using `Path` for the element
path.

```pascal
for I := 0 to Integer(D.Count) - 1 do
  if D[I].Expected <> '' then
    WriteLn(string(D[I].RuleID), ' at ', string(D[I].Path), ': expected ', string(D[I].Expected),
      ', found ', string(D[I].Found), ' (', string(D[I].Calculation), ')');
```

`D.ToText` returns all entries, one per line, with the terms after the path and expected and
found value after the message. To copy an entry with every field, use `AddCopy`.

## Checking a read invoice

`eio_CheckOnRead` checks the business rules of the detected specification while reading; the
violations go to `Doc.Diagnostics`. Or call `Check` with `Doc.Info.Spec.Target`, as
[examples/CheckInvoice](../examples/CheckInvoice/CheckInvoice.dpr) does. The rules judge the
invoice as this library writes it for that specification: sub lines it does not nest (e.g.
`cac:SubInvoiceLine` in a Peppol file) are checked flat, see [Writing](writing.md).

## Rule identifiers

Rule identifiers are stable. Rules of this library that the standards do not have start with
`LX-` (e.g. LX-CC-04); [Rules of this library](rules.md) lists them and how they are kept stable.
