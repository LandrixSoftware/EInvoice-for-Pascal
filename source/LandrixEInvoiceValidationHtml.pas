{
  EInvoice-for-Pascal

  Copyright (C) 2026 Landrix Software GmbH & Co. KG

  This file is dual-licensed under:
  - GNU GPL version 3 or later; or
  - the Landrix Software Commercial License.

  See LICENSE and COMMERCIAL-LICENSE.md.

  SPDX-License-Identifier: GPL-3.0-or-later OR LicenseRef-Landrix-Commercial
}

{ Writes the result of a validation (LandrixEInvoiceValidation) as one HTML
  page to read and print: the verdict, the document, every part with its
  status, the PDF facts and the findings in the order of the result. The
  page is self-contained (CSS inline, no script, nothing loaded from
  elsewhere) and also well-formed XML (polyglot HTML5, UTF-8). Labels in
  English or German; the texts of the findings stay as the rule sets
  write them. No timestamp: the same result gives the same bytes.
  Characters XML does not allow are replaced by U+FFFD
  (LandrixEInvoiceReportSanitize, LandrixEInvoiceReportHtml) and the page
  says so.
  DE: Schreibt das Ergebnis einer Pruefung (LandrixEInvoiceValidation) als
  eine HTML-Seite zum Lesen und Drucken: das Urteil, das Dokument, jeden
  Teil mit seinem Status, die PDF-Fakten und die Befunde in der
  Reihenfolge des Ergebnisses. Die Seite steht fuer sich (CSS eingebettet,
  kein Skript, nichts wird nachgeladen) und ist zugleich wohlgeformtes XML
  (polyglottes HTML5, UTF-8). Beschriftungen englisch oder deutsch; die
  Texte der Befunde bleiben, wie die Regelwerke sie schreiben. Kein
  Zeitstempel: dasselbe Ergebnis ergibt dieselben Bytes. Zeichen, die XML
  nicht erlaubt, werden durch U+FFFD ersetzt
  (LandrixEInvoiceReportSanitize, LandrixEInvoiceReportHtml), und die Seite
  sagt es. }

{ API: internal. Preview, documented in docs/validation.md: may change in
  a minor release, also after 1.0; the changelog lists every such change.
  DE: API: intern. Vorschau, dokumentiert in docs/validation.md: kann sich
  in einer Nebenversion aendern, auch nach 1.0; das Changelog nennt jede
  solche Aenderung. }

unit LandrixEInvoiceValidationHtml;

{$I LandrixEInvoice.inc}

interface

uses
  Classes,
  LandrixEInvoiceTypes,
  LandrixEInvoiceReportHtml,
  LandrixEInvoice,
  LandrixEInvoiceValidation;

type
  { Writes validation reports as HTML.
    DE: Schreibt Pruefberichte als HTML. }
  TLandrixEInvoiceValidationHtmlWriter = class(TObject)
  private
    FDocumentName: TLandrixEInvoiceString;
    FLanguage: TLandrixEInvoiceReportLanguage;
    FShowInvoice: Boolean;
    FShowBusinessTerms: Boolean;
    function Build(AResult: TLandrixEInvoiceDocumentValidation; ADocument: TLandrixEInvoiceDocument): TMemoryStream;
  public
    { Writes the page of AResult to AStream at its position. The page is
      built in memory first: if it raises, nothing is written. AResult nil
      raises ELandrixEInvoiceError. With ShowInvoice the invoice is read
      from AResult.InvoiceXml for the page.
      DE: Schreibt die Seite zu AResult an der Position von AStream. Die
      Seite entsteht zuerst im Speicher: loest sie eine Ausnahme aus, wird
      nichts geschrieben. AResult nil loest ELandrixEInvoiceError aus. Mit
      ShowInvoice wird die Rechnung fuer die Seite aus AResult.InvoiceXml
      gelesen. }
    procedure WriteToStream(AResult: TLandrixEInvoiceDocumentValidation; AStream: TStream); overload;
    { The same with an invoice the caller has already read (not owned; it
      should be the validated document): with ShowInvoice the page shows
      ADocument instead of reading InvoiceXml again; ADocument nil reads
      it as above.
      DE: Dasselbe mit einer Rechnung, die der Aufrufer schon gelesen hat
      (gehoert dem Aufrufer; sie sollte das gepruefte Dokument sein): mit
      ShowInvoice zeigt die Seite ADocument, statt InvoiceXml erneut zu
      lesen; ADocument nil liest es wie oben. }
    procedure WriteToStream(AResult: TLandrixEInvoiceDocumentValidation; ADocument: TLandrixEInvoiceDocument;
      AStream: TStream); overload;
    { The same into a file (created or overwritten).
      DE: Dasselbe in eine Datei (angelegt oder ueberschrieben). }
    procedure SaveToFile(AResult: TLandrixEInvoiceDocumentValidation; const AFileName: string); overload;
    procedure SaveToFile(AResult: TLandrixEInvoiceDocumentValidation; ADocument: TLandrixEInvoiceDocument;
      const AFileName: string); overload;
    { The name of the document as the page shows it, '' (the default) for
      none. The caller chooses it; the result does not know it.
      DE: Der Name des Dokuments, wie die Seite ihn zeigt, '' (Vorgabe) fuer
      keinen. Der Aufrufer waehlt ihn; das Ergebnis kennt ihn nicht. }
    property DocumentName: TLandrixEInvoiceString read FDocumentName write FDocumentName;
    { The language of the labels (default eln_English).
      DE: Die Sprache der Beschriftungen (Vorgabe eln_English). }
    property Language: TLandrixEInvoiceReportLanguage read FLanguage write FLanguage;
    { Show the invoice after the findings, as the invoice rendering
      (LandrixEInvoiceRenderHtml) shows it, with what reading did not take
      over; a short note instead when there is none or it cannot be read
      (default False: the page is the same as without the option).
      DE: Die Rechnung nach den Befunden zeigen, wie die Darstellung der
      Rechnung (LandrixEInvoiceRenderHtml) sie zeigt, mit dem, was das Lesen
      nicht uebernommen hat; ein kurzer Hinweis stattdessen, wenn es keine
      gibt oder sie nicht lesbar ist (Vorgabe False: die Seite ist dieselbe
      wie ohne die Option). }
    property ShowInvoice: Boolean read FShowInvoice write FShowInvoice;
    { With ShowInvoice: the business term (BT-/BG-) next to each label of
      the invoice (default False).
      DE: Mit ShowInvoice: den Geschaeftsbegriff (BT-/BG-) neben jeder
      Beschriftung der Rechnung zeigen (Vorgabe False). }
    property ShowBusinessTerms: Boolean read FShowBusinessTerms write FShowBusinessTerms;
  end;

implementation

uses
  SysUtils,
  LandrixEInvoiceDiagnostics,
  LandrixEInvoicePdfCheck,
  LandrixEInvoiceRenderHtml,
  LandrixEInvoiceVatRelevance;

type
  TLabel = (lbTitle, lbVerdict, lbDocument, lbName, lbSource, lbRootName, lbSyntax, lbCustomizationId,
    lbProfileId, lbSpecification, lbLibraryRelease, lbUsesExtension, lbYes, lbNo, lbParts, lbPart, lbStatus,
    lbDetails, lbConfiguration, lbScenario, lbChoice, lbPdf, lbHybridKind, lbFactsChecked, lbProfile, lbPdfVersion,
    lbCatalogVersion, lbInvoiceFile, lbInvoicePath, lbRelationship, lbXmpDocumentType, lbXmpDocumentFileName,
    lbXmpVersion, lbXmpConformanceLevel, lbXmpPdfA, lbFindings, lbSeverity, lbRule, lbStep, lbPosition,
    lbLocation, lbText, lbNoFindings, lbErrors, lbWarnings, lbInfos, lbError1, lbWarning1, lbInfo1,
    lbPredictedCount, lbPredicted,
    lbPredictedNote, lbLine, lbColumn, lbInInvoice, lbInXmp, lbSanitizedNote, lbGenerator, lbExpected, lbFound,
    lbCalculation, lbAdvisoryCount, lbAdvisory, lbAdvisoryNote, lbFoundAlone, lbWithoutSchematron,
    lbWithoutSchematronNote, lbVat, lbVatHeading, lbVatCounted, lbVatNote, lbVatMapping, lbGroup, lbGroupHeading,
    lbGroupNote, lbGroupMapping);

const
  { HTML snippets, ASCII with character references; written as they are }
  Labels: array[TLandrixEInvoiceReportLanguage, TLabel] of AnsiString = (
    ('Validation report', 'Verdict', 'Document', 'Name', 'Source', 'Root element', 'Syntax',
     'Specification identifier (BT-24)', 'Business process (BT-23)', 'Specification', 'Library release',
     'Uses the extension', 'yes', 'no', 'Parts', 'Part', 'Status', 'Details', 'Configuration', 'Scenario',
     'Chosen', 'PDF', 'Hybrid kind', 'Facts checked', 'Profile', 'PDF version', 'Catalog version', 'Invoice file',
     'Place in the PDF', 'Relationship (/AFRelationship)', 'XMP document type', 'XMP file name', 'XMP version',
     'XMP conformance level', 'PDF/A claimed by the XMP', 'Findings', 'Severity', 'Rule', 'Step', 'Position',
     'Location', 'Text', 'No findings.', 'errors', 'warnings', 'infos', 'error', 'warning', 'info', 'predicted',
     'predicted',
     'Predicted: the library''s own rule check predicts what KoSIT would report. It does not decide the ' +
     'verdict and is not counted with the errors, warnings and infos.', 'line', 'column', 'in the invoice',
     'in the XMP metadata', 'Characters that XML does not allow were replaced by U+FFFD.', 'Written by',
     'Expected', 'found', 'Calculation', 'advisory', 'advisory',
     'Advisory: the library''s own hints (rules LX-...), at most warnings. They never decide the verdict and are ' +
     'not counted with the errors, warnings and infos.', 'Found', 'specification, no schematron',
     'Specification, no schematron: a rule that the specification states but no schematron checks; KoSIT does ' +
     'not report it. Like a prediction it does not decide the verdict and is counted with the predictions, ' +
     'not with the errors, warnings and infos.',
     'VAT', 'Notes on mandatory VAT details',
     'Counted: the rule findings; a prediction of a rule that KoSIT reported is not counted again.',
     'The classification helps to check invoices against the documented mapping of the rules to the mandatory ' +
     'VAT details (sections 14(4), 14(5), 14a, 22c UStG, as KoSIT and FeRD map them to EN 16931). It does not ' +
     'consider all facts and legal circumstances of the transaction. It makes no statement about whether the ' +
     'invoice is correct, entitles to input tax deduction or must be accepted. A wrong rate or amount that ' +
     'breaks no rule is not found; &#8220;not classified&#8221; does not mean harmless. The recipient still ' +
     'has to check the invoice. No tax advice.', 'Mapping version', 'Subject', 'Findings by subject',
     'Subject: which part of the invoice a rule checks, as a reading aid for the recipient. It changes neither ' +
     'the verdict nor the severity. Counted like the notes on mandatory VAT details.', 'Group mapping'),
    ('Pr&#252;fbericht', 'Urteil', 'Dokument', 'Name', 'Herkunft', 'Wurzelelement', 'Syntax',
     'Spezifikationskennung (BT-24)', 'Gesch&#228;ftsprozess (BT-23)', 'Spezifikation', 'Stand der Bibliothek',
     'Nutzt die Extension', 'ja', 'nein', 'Teile', 'Teil', 'Status', 'Einzelheiten', 'Konfiguration', 'Szenario',
     'Gew&#228;hlt', 'PDF', 'Hybridart', 'Fakten gepr&#252;ft', 'Profil', 'PDF-Version', 'Katalog-Version', 'Rechnungsdatei',
     'Ort im PDF', 'Beziehung (/AFRelationship)', 'XMP-Dokumentart', 'XMP-Dateiname', 'XMP-Version',
     'XMP-Konformit&#228;tsstufe', 'PDF/A laut XMP', 'Befunde', 'Schweregrad', 'Regel', 'Schritt', 'Position',
     'Ort', 'Text', 'Keine Befunde.', 'Fehler', 'Warnungen', 'Hinweise', 'Fehler', 'Warnung', 'Hinweis',
     'vorhergesagt', 'vorhergesagt',
     'Vorhergesagt: Die eigene Regelpr&#252;fung der Bibliothek sagt voraus, was KoSIT melden w&#252;rde. ' +
     'Sie entscheidet nicht &#252;ber das Urteil und z&#228;hlt nicht zu Fehlern, Warnungen und Hinweisen.',
     'Zeile', 'Spalte', 'in der Rechnung', 'in den XMP-Metadaten',
     'Zeichen, die XML nicht erlaubt, wurden durch U+FFFD ersetzt.', 'Erstellt mit',
     'Erwartet', 'gefunden', 'Rechenweg', 'beratend', 'beratend',
     'Beratend: eigene Hinweise der Bibliothek (Regeln LX-...), h&#246;chstens Warnungen. Sie entscheiden nie ' +
     '&#252;ber das Urteil und z&#228;hlen nicht zu Fehlern, Warnungen und Hinweisen.', 'Gefunden',
     'Spezifikation, ohne Schematron',
     'Spezifikation, ohne Schematron: eine Regel, die die Spezifikation nennt, die aber kein Schematron ' +
     'pr&#252;ft; KoSIT meldet sie nicht. Wie eine Vorhersage entscheidet sie nicht &#252;ber das Urteil ' +
     'und z&#228;hlt zu den vorhergesagten Befunden, nicht zu Fehlern, Warnungen und Hinweisen.',
     'USt', 'Hinweise zu umsatzsteuerlichen Pflichtangaben',
     'Gez&#228;hlt: die Regelbefunde; eine Vorhersage einer Regel, die KoSIT gemeldet hat, z&#228;hlt nicht ' +
     'noch einmal.',
     'Die Einordnung unterst&#252;tzt die Pr&#252;fung von Rechnungen anhand der dokumentierten Zuordnung zu ' +
     'den umsatzsteuerlichen Pflichtangaben (&#167; 14 Abs. 4, 14 Abs. 5, 14a, 22c UStG, wie KoSIT und FeRD ' +
     'sie EN 16931 zuordnen). Sie ber&#252;cksichtigt nicht alle tats&#228;chlichen und rechtlichen ' +
     'Umst&#228;nde des Gesch&#228;ftsvorfalls. Sie trifft keine Aussage &#252;ber die Ordnungsm&#228;&#223;igkeit ' +
     'der Rechnung, die Berechtigung zum Vorsteuerabzug oder die Verpflichtung zur Annahme der Rechnung. Ein ' +
     'falscher Steuersatz oder Betrag, der gegen keine Regel verst&#246;&#223;t, wird nicht erkannt; ' +
     '&#8222;nicht eingeordnet&#8220; hei&#223;t nicht unbedenklich. Die Pr&#252;fung durch den ' +
     'Rechnungsempf&#228;nger bleibt erforderlich. Keine Steuerberatung.', 'Stand der Zuordnung', 'Bereich',
     'Befunde nach Bereich',
     'Bereich: welchen Teil der Rechnung eine Regel pr&#252;ft, als Lesehilfe f&#252;r den Empf&#228;nger. Er ' +
     '&#228;ndert weder das Urteil noch den Schweregrad. Gez&#228;hlt wie bei den Hinweisen zu ' +
     'umsatzsteuerlichen Pflichtangaben.', 'Stand der Gruppenzuordnung'));

  VerdictLabels: array[TLandrixEInvoiceReportLanguage, TLandrixEInvoiceVerdict] of AnsiString = (
    ('Accepted', 'Rejected', 'Incomplete'),
    ('Angenommen', 'Abgelehnt', 'Unvollst&#228;ndig'));
  PartLabels: array[TLandrixEInvoiceReportLanguage, TLandrixEInvoiceValidationPart] of AnsiString = (
    ('Reading', 'KoSIT', 'Rule check', 'PDF embedding (level 2)', 'PDF metadata, XMP (level 3)',
     'PDF/A (level 1)', 'Advisory checks'),
    ('Lesen', 'KoSIT', 'Regelpr&#252;fung', 'PDF-Einbettung (Ebene 2)',
     'PDF-Metadaten, XMP (Ebene 3)', 'PDF/A (Ebene 1)', 'Hinweispr&#252;fungen'));
  { How the configuration was chosen; precedence: text, number of
    candidates, ChoiceTail.
    DE: Wie die Konfiguration gewaehlt wurde; Vorrang: Text, Zahl der
    Kandidaten, ChoiceTail. }
  ChoiceLabels: array[TLandrixEInvoiceReportLanguage, TLandrixEInvoiceConfigurationChoice] of AnsiString = (
    ('', 'given by the caller', 'automatically, the only matching configuration',
     'automatically, by precedence among ', 'no registered configuration has exactly one matching scenario'),
    ('', 'vom Aufrufer vorgegeben', 'automatisch, die einzige passende Konfiguration',
     'automatisch, nach Vorrang unter ', 'keine registrierte Konfiguration hat genau ein passendes Szenario'));
  ChoiceTail: array[TLandrixEInvoiceReportLanguage] of AnsiString = (' matching configurations',
    ' passenden Konfigurationen');
  KindLabels: array[TLandrixEInvoiceReportLanguage, TLandrixEInvoiceConfigurationKind] of AnsiString = (
    ('other', 'XRechnung', 'ZUGFeRD', 'Peppol BIS', 'EN 16931'),
    ('andere', 'XRechnung', 'ZUGFeRD', 'Peppol BIS', 'EN 16931'));
  StatusLabels: array[TLandrixEInvoiceReportLanguage, TLandrixEInvoicePartStatus] of AnsiString = (
    ('not run', 'passed', 'failed', 'incomplete'),
    ('nicht gelaufen', 'bestanden', 'fehlgeschlagen', 'unvollst&#228;ndig'));
  SeverityLabels: array[TLandrixEInvoiceReportLanguage, TLandrixEInvoiceDiagnosticSeverity] of AnsiString = (
    ('info', 'warning', 'error'),
    ('Hinweis', 'Warnung', 'Fehler'));
  StepLabels: array[TLandrixEInvoiceReportLanguage, TLandrixEInvoiceFindingStep] of AnsiString = (
    ('', 'well-formedness', 'XML schema', 'Schematron'),
    ('', 'Wohlgeformtheit', 'XML-Schema', 'Schematron'));
  SourceLabels: array[TLandrixEInvoiceReportLanguage, TLandrixEInvoiceSource] of AnsiString = (
    ('XML', 'PDF (hybrid invoice)'),
    ('XML', 'PDF (hybride Rechnung)'));
  VatLabels: array[TLandrixEInvoiceReportLanguage, TLandrixEInvoiceVatRelevance] of AnsiString = (
    ('', 'No permitted e-invoice format', 'May concern a mandatory VAT detail', 'No mandatory VAT detail found',
     'VAT relevance not classified'),
    ('', 'Kein zul&#228;ssiges E-Rechnungsformat', 'Kann eine umsatzsteuerliche Pflichtangabe betreffen',
     'Kein Bezug zu einer umsatzsteuerlichen Pflichtangabe festgestellt',
     'Umsatzsteuerliche Bedeutung nicht eingeordnet'));
  VatClasses: array[TLandrixEInvoiceVatRelevance] of AnsiString = ('', 'format', 'potential', 'unrelated',
    'unknown');
  GroupLabels: array[TLandrixEInvoiceReportLanguage, TLandrixEInvoiceFindingGroup] of AnsiString = (
    ('', 'Tax', 'Amounts', 'Payment', 'Parties', 'References', 'Lines', 'Form', 'File', 'Not classified'),
    ('', 'Steuer', 'Betr&#228;ge', 'Zahlung', 'Parteien', 'Referenzen', 'Positionen', 'Form', 'Datei',
     'Nicht eingeordnet'));
  { what each group covers (docs/finding-groups.md)
    DE: was jede Gruppe umfasst (docs/finding-groups.md) }
  GroupMeanings: array[TLandrixEInvoiceReportLanguage, TLandrixEInvoiceFindingGroup] of AnsiString = (
    ('', 'VAT identifiers, VAT categories, rates, exemption reasons, the VAT breakdown and other taxes',
     'prices, quantities, allowances, charges, totals and how they add up',
     'means of payment, accounts, mandates, payment terms, due date',
     'seller, buyer, payee, tax representative, delivery party: names, addresses, contacts, identifiers',
     'invoice number, dates, type code, notes, references to orders, contracts and other documents, delivery ' +
     'and invoicing period, attachments',
     'invoice lines: item, line identifiers, line period, item attributes',
     'how the invoice is written: specification and process identifiers, data types, code and syntax ' +
     'conventions, elements the format does not use, well-formedness and XML schema',
     'the file: PDF, PDF/A, XMP metadata, the embedded invoice',
     'a rule without a decision'),
    ('', 'USt-IdNr., Steuerkategorien, Steuers&#228;tze, Befreiungsgr&#252;nde, die Aufschl&#252;sselung der ' +
     'Umsatzsteuer und andere Steuern',
     'Preise, Mengen, Abschl&#228;ge, Zuschl&#228;ge, Summen und ihre Berechnung',
     'Zahlungsart, Konten, Mandate, Zahlungsbedingungen, F&#228;lligkeit',
     'Verk&#228;ufer, K&#228;ufer, Zahlungsempf&#228;nger, Steuervertreter, Lieferempf&#228;nger: Namen, ' +
     'Anschriften, Kontakte, Kennungen',
     'Rechnungsnummer, Daten, Rechnungsart, Bemerkungen, Bez&#252;ge auf Bestellungen, Vertr&#228;ge und ' +
     'andere Dokumente, Liefer- und Abrechnungszeitraum, Anh&#228;nge',
     'Rechnungspositionen: Artikel, Positionskennungen, Zeitraum, Artikelmerkmale',
     'wie die Rechnung geschrieben ist: Spezifikations- und Prozesskennung, Datentypen, Code- und ' +
     'Syntaxkonventionen, Elemente, die das Format nicht verwendet, Wohlgeformtheit und XML-Schema',
     'die Datei: PDF, PDF/A, XMP-Metadaten, die eingebettete Rechnung',
     'eine Regel ohne Entscheidung'));
  HybridKindLabels: array[TLandrixEInvoiceReportLanguage, TLandrixEInvoicePdfHybridKind] of AnsiString = (
    ('no invoice found', 'Factur-X / ZUGFeRD 2.1 or later', 'XRechnung', 'ZUGFeRD 2.0', 'ZUGFeRD 1.0'),
    ('keine Rechnung gefunden', 'Factur-X / ZUGFeRD ab 2.1', 'XRechnung', 'ZUGFeRD 2.0', 'ZUGFeRD 1.0'));
  VerdictClasses: array[TLandrixEInvoiceVerdict] of AnsiString = ('accepted', 'rejected', 'incomplete');
  StatusClasses: array[TLandrixEInvoicePartStatus] of AnsiString = ('notrun', 'passed', 'failed', 'incomplete');
  SeverityClasses: array[TLandrixEInvoiceDiagnosticSeverity] of AnsiString = ('info', 'warning', 'error');
  LanguageCodes: array[TLandrixEInvoiceReportLanguage] of AnsiString = ('en', 'de');
  { the invoice section when there is no invoice to show: heading, no
    invoice in the result, invoice not readable }
  InvoiceLabels: array[TLandrixEInvoiceReportLanguage, 0..2] of AnsiString = (
    ('Invoice', 'The validation holds no invoice to show.',
     'The invoice could not be read for display; see the findings.'),
    ('Rechnung', 'Die Pr&#252;fung enth&#228;lt keine Rechnung zum Anzeigen.',
     'Die Rechnung lie&#223; sich zum Anzeigen nicht lesen; siehe die Befunde.'));
  SyntaxNames: array[TLandrixEInvoiceSyntax] of AnsiString = ('', 'UBL', 'CII');
  StandardNames: array[TLandrixEInvoiceStandard] of AnsiString = ('', 'XRechnung', 'Factur-X / ZUGFeRD',
    'Peppol BIS', 'EN 16931');
  ProfileNames: array[TLandrixEInvoiceProfile] of AnsiString = ('', 'MINIMUM', 'BASIC WL', 'BASIC', 'EN 16931',
    'EXTENDED', 'XRECHNUNG');

  Css =
    'body{font-family:system-ui,-apple-system,"Segoe UI",Roboto,Arial,sans-serif;margin:2em auto;' +
    'max-width:72em;padding:0 1em;color:#1a1a1a;background:#fff;line-height:1.4}' +
    'h1{font-size:1.6em;margin:0 0 .3em}' +
    'h2{font-size:1.2em;margin:1.6em 0 .5em;border-bottom:1px solid #ccc}' +
    'table{border-collapse:collapse;width:100%}' +
    'th,td{text-align:left;vertical-align:top;padding:.3em .6em;border-bottom:1px solid #e3e3e3}' +
    'table.facts th{width:18em;font-weight:600}' +
    '.document{font-size:1.1em;margin:0 0 .5em;word-break:break-all}' +
    '.verdict{display:inline-block;padding:.3em .8em;border-radius:.3em;font-weight:700}' +
    '.v-accepted{background:#dff3e2;color:#14532d}' +
    '.v-rejected{background:#fde2e1;color:#7f1d1d}' +
    '.v-incomplete{background:#fff3cd;color:#713f12}' +
    '.s-passed{color:#15803d}.s-failed{color:#b91c1c;font-weight:600}' +
    '.s-incomplete{color:#a16207;font-weight:600}.s-notrun{color:#6b7280}' +
    'td.sev-error{color:#b91c1c;font-weight:600}td.sev-warning{color:#a16207}td.sev-info{color:#374151}' +
    'tr.predicted td,tr.advisory td{font-style:italic;color:#4b5563}' +
    'td.text{white-space:pre-wrap}' +
    'td.loc{font-family:ui-monospace,Consolas,monospace;font-size:.9em;word-break:break-all}' +
    'td.vat-format,td.vat-potential{font-weight:600}' +
    '.note,footer{color:#6b7280;font-size:.9em}' +
    'footer{margin-top:2em}' +
    '@media print{body{margin:0;max-width:none}.verdict{border:1px solid #888}}';

type
  { the page under construction, with the labels of this report }
  TPage = class(TLandrixEInvoiceHtmlBuilder)
  public
    { a label in the page's language }
    procedure Lbl(ALabel: TLabel);
    { "1 error", "2 errors" }
    procedure Count(AValue: Integer; AOne, AMany: TLabel);
    { a row of a facts table; omitted when AValue is empty }
    procedure Fact(ALabel: TLabel; const AValue: TLandrixEInvoiceString);
    procedure FactRaw(ALabel: TLabel; const AHtml: AnsiString);
  end;

procedure TPage.Lbl(ALabel: TLabel);
begin
  Raw(Labels[Language, ALabel]);
end;

procedure TPage.Count(AValue: Integer; AOne, AMany: TLabel);
begin
  Int(AValue);
  Raw(' ');
  if AValue = 1 then
    Lbl(AOne)
  else
    Lbl(AMany);
end;

procedure TPage.Fact(ALabel: TLabel; const AValue: TLandrixEInvoiceString);
begin
  if AValue = '' then
    Exit;
  Raw('<tr><th>');
  Lbl(ALabel);
  Raw('</th><td>');
  Text(AValue);
  Raw('</td></tr>'#10);
end;

procedure TPage.FactRaw(ALabel: TLabel; const AHtml: AnsiString);
begin
  if AHtml = '' then
    Exit;
  Raw('<tr><th>');
  Lbl(ALabel);
  Raw('</th><td>');
  Raw(AHtml);
  Raw('</td></tr>'#10);
end;

procedure WriteDocument(P: TPage; AResult: TLandrixEInvoiceDocumentValidation);
var
  Info: TLandrixEInvoiceDocumentInfo;
begin
  Info := AResult.Info;
  P.Raw('<section><h2>');
  P.Lbl(lbDocument);
  P.Raw('</h2>'#10'<table class="facts">'#10);
  P.FactRaw(lbSource, SourceLabels[P.Language, Info.Source]);
  P.Fact(lbRootName, Info.RootName);
  P.FactRaw(lbSyntax, SyntaxNames[Info.Syntax]);
  P.Fact(lbCustomizationId, Info.CustomizationID);
  P.Fact(lbProfileId, Info.ProfileID);
  { the specification the library assigns to BT-24; ExactVersion is the
    release the library is built for, not the one of the sender
    DE: die Spezifikation, die die Bibliothek BT-24 zuordnet; ExactVersion
    ist der Stand, fuer den die Bibliothek gebaut ist, nicht der des
    Absenders }
  if Info.SpecFound then
  begin
    P.Raw('<tr><th>');
    P.Lbl(lbSpecification);
    P.Raw('</th><td>' + StandardNames[Info.Spec.Target.Standard]);
    if Info.Spec.Target.Version <> '' then
    begin
      P.Raw(' ');
      P.Text(Info.Spec.Target.Version);
    end;
    if Info.Spec.Target.Profile <> epr_None then
      P.Raw(', ' + ProfileNames[Info.Spec.Target.Profile]);
    P.Raw(' (' + SyntaxNames[Info.Spec.Target.Syntax] + ')</td></tr>'#10);
    P.Fact(lbLibraryRelease, Info.Spec.ExactVersion);
    if Info.UsesExtension then
      P.FactRaw(lbUsesExtension, Labels[P.Language, lbYes]);
  end;
  P.Raw('</table></section>'#10);
end;

procedure WriteParts(P: TPage; AResult: TLandrixEInvoiceDocumentValidation);
var
  Part: TLandrixEInvoiceValidationPart;
  Status: TLandrixEInvoicePartStatus;
begin
  P.Raw('<section><h2>');
  P.Lbl(lbParts);
  P.Raw('</h2>'#10'<table class="parts"><thead><tr><th>');
  P.Lbl(lbPart);
  P.Raw('</th><th>');
  P.Lbl(lbStatus);
  P.Raw('</th><th>');
  P.Lbl(lbDetails);
  P.Raw('</th></tr></thead><tbody>'#10);
  for Part := Low(TLandrixEInvoiceValidationPart) to High(TLandrixEInvoiceValidationPart) do
  begin
    Status := AResult.Status[Part];
    P.Raw('<tr><td>');
    P.Raw(PartLabels[P.Language, Part]);
    P.Raw('</td><td class="s-' + StatusClasses[Status] + '">');
    P.Raw(StatusLabels[P.Language, Status]);
    P.Raw('</td><td>');
    if Part = evp_KoSIT then
    begin
      if AResult.ConfigurationName <> '' then
      begin
        P.Lbl(lbConfiguration);
        P.Raw(': ');
        P.Text(AResult.ConfigurationName);
        if AResult.ScenarioName <> '' then
          P.Raw('<br/>');
      end;
      if AResult.ScenarioName <> '' then
      begin
        P.Lbl(lbScenario);
        P.Raw(': ');
        P.Text(AResult.ScenarioName);
      end;
      { an automatic choice; a configuration given by the caller is not
        mentioned (the page stays as before) }
      if AResult.ConfigurationChoice in [ecc_OnlyMatch, ecc_Precedence, ecc_NoMatch] then
      begin
        if (AResult.ConfigurationName <> '') or (AResult.ScenarioName <> '') then
          P.Raw('<br/>');
        P.Lbl(lbChoice);
        P.Raw(': ');
        P.Raw(ChoiceLabels[P.Language, AResult.ConfigurationChoice]);
        if AResult.ConfigurationChoice = ecc_Precedence then
        begin
          P.Int(AResult.CandidateCount);
          P.Raw(ChoiceTail[P.Language]);
        end;
        if AResult.ConfigurationChoice <> ecc_NoMatch then
          P.Raw(' (' + KindLabels[P.Language, AResult.ConfigurationKind] + ')');
      end;
    end;
    P.Raw('</td></tr>'#10);
  end;
  P.Raw('</tbody></table></section>'#10);
end;

procedure WritePdf(P: TPage; APdf: TLandrixEInvoicePdfCheckResult);
begin
  P.Raw('<section><h2>');
  P.Lbl(lbPdf);
  P.Raw('</h2>'#10'<table class="facts">'#10);
  P.FactRaw(lbHybridKind, HybridKindLabels[P.Language, APdf.HybridKind]);
  if APdf.FactsChecked then
  begin
    P.FactRaw(lbFactsChecked, Labels[P.Language, lbYes]);
    P.FactRaw(lbProfile, ProfileNames[APdf.Profile]);
  end
  else
    P.FactRaw(lbFactsChecked, Labels[P.Language, lbNo]);
  P.Fact(lbPdfVersion, APdf.PdfVersion);
  P.Fact(lbCatalogVersion, APdf.CatalogVersion);
  P.Fact(lbInvoiceFile, APdf.InvoiceFileName);
  P.Fact(lbInvoicePath, APdf.InvoicePath);
  P.Fact(lbRelationship, APdf.InvoiceRelationship);
  P.Fact(lbXmpDocumentType, APdf.XmpDocumentType);
  P.Fact(lbXmpDocumentFileName, APdf.XmpDocumentFileName);
  P.Fact(lbXmpVersion, APdf.XmpVersion);
  P.Fact(lbXmpConformanceLevel, APdf.XmpConformanceLevel);
  { the two XMP values as written, not a PDF/A check
    DE: die beiden XMP-Werte wie geschrieben, keine PDF/A-Pruefung }
  if (APdf.PdfAPart <> '') or (APdf.PdfAConformance <> '') then
  begin
    P.Raw('<tr><th>');
    P.Lbl(lbXmpPdfA);
    P.Raw('</th><td>');
    if APdf.PdfAPart <> '' then
    begin
      P.Raw('pdfaid:part ');
      P.Text(APdf.PdfAPart);
    end;
    if APdf.PdfAConformance <> '' then
    begin
      if APdf.PdfAPart <> '' then
        P.Raw(', ');
      P.Raw('pdfaid:conformance ');
      P.Text(APdf.PdfAConformance);
    end;
    P.Raw('</td></tr>'#10);
  end;
  P.Raw('</table></section>'#10);
end;

{ The VAT counters and the note, when there is a rule finding.
  DE: Die Zaehler der umsatzsteuerlichen Einordnung und der Hinweis, wenn
  es einen Regelbefund gibt. }
procedure WriteVat(P: TPage; AResult: TLandrixEInvoiceDocumentValidation);
var
  I: Integer;
  Any: Boolean;
  V: TLandrixEInvoiceVatRelevance;
begin
  Any := False;
  for I := 0 to AResult.FindingCount - 1 do
    if AResult[I].VatRelevance <> evat_None then
      Any := True;
  if not Any then
    Exit;
  P.Raw('<section><h2>');
  P.Lbl(lbVatHeading);
  P.Raw('</h2>'#10'<table class="vat"><tbody>'#10);
  for V := evat_Format to evat_Unknown do
  begin
    P.Raw('<tr><th>');
    P.Raw(VatLabels[P.Language, V]);
    P.Raw('</th><td>');
    P.Count(AResult.VatCount(V, eds_Error), lbError1, lbErrors);
    P.Raw(', ');
    P.Count(AResult.VatCount(V, eds_Warning), lbWarning1, lbWarnings);
    P.Raw(', ');
    P.Count(AResult.VatCount(V, eds_Info), lbInfo1, lbInfos);
    P.Raw('</td></tr>'#10);
  end;
  P.Raw('</tbody></table>'#10'<p class="note">');
  P.Lbl(lbVatCounted);
  P.Raw('</p>'#10'<p class="note">');
  P.Lbl(lbVatNote);
  P.Raw(' ');
  P.Lbl(lbVatMapping);
  P.Raw(': ' + LandrixEInvoiceVatMappingVersion + '.</p></section>'#10);
end;

{ The findings per group, only the groups with a finding; nothing when no
  finding has a group.
  DE: Die Befunde je Gruppe, nur die Gruppen mit einem Befund; nichts, wenn
  kein Befund eine Gruppe hat. }
procedure WriteGroups(P: TPage; AResult: TLandrixEInvoiceDocumentValidation);
var
  G: TLandrixEInvoiceFindingGroup;
  E, W, N: Integer;
  Any: Boolean;
begin
  Any := False;
  for G := efg_Tax to efg_Unknown do
    if AResult.GroupCount(G, eds_Error) + AResult.GroupCount(G, eds_Warning) + AResult.GroupCount(G, eds_Info) > 0 then
      Any := True;
  if not Any then
    Exit;
  P.Raw('<section><h2>');
  P.Lbl(lbGroupHeading);
  P.Raw('</h2>'#10'<table class="groups"><tbody>'#10);
  for G := efg_Tax to efg_Unknown do
  begin
    E := AResult.GroupCount(G, eds_Error);
    W := AResult.GroupCount(G, eds_Warning);
    N := AResult.GroupCount(G, eds_Info);
    if E + W + N = 0 then
      Continue;
    P.Raw('<tr><th>');
    P.Raw(GroupLabels[P.Language, G]);
    P.Raw('</th><td>');
    P.Count(E, lbError1, lbErrors);
    P.Raw(', ');
    P.Count(W, lbWarning1, lbWarnings);
    P.Raw(', ');
    P.Count(N, lbInfo1, lbInfos);
    P.Raw('</td><td>');
    P.Raw(GroupMeanings[P.Language, G]);
    P.Raw('</td></tr>'#10);
  end;
  P.Raw('</tbody></table>'#10'<p class="note">');
  P.Lbl(lbGroupNote);
  P.Raw(' ');
  P.Lbl(lbGroupMapping);
  P.Raw(': ' + LandrixEInvoiceGroupMappingVersion + '.</p></section>'#10);
end;

procedure WriteFindings(P: TPage; AResult: TLandrixEInvoiceDocumentValidation);
var
  I, Predicted, Advisory, WithoutSchematron: Integer;
  F: TLandrixEInvoiceFinding;
  Counts: array[TLandrixEInvoiceDiagnosticSeverity] of Integer;
  S: TLandrixEInvoiceDiagnosticSeverity;
begin
  for S := Low(TLandrixEInvoiceDiagnosticSeverity) to High(TLandrixEInvoiceDiagnosticSeverity) do
    Counts[S] := 0;
  Predicted := 0;
  Advisory := 0;
  WithoutSchematron := 0;
  for I := 0 to AResult.FindingCount - 1 do
    if AResult[I].Predicted then
    begin
      Inc(Predicted);
      if AResult[I].WithoutSchematron then
        Inc(WithoutSchematron);
    end
    else if AResult[I].Part = evp_Advisory then
      Inc(Advisory)
    else
      Inc(Counts[AResult[I].Severity]);
  P.Raw('<section><h2>');
  P.Lbl(lbFindings);
  P.Raw('</h2>'#10);
  if AResult.FindingCount = 0 then
  begin
    P.Raw('<p>');
    P.Lbl(lbNoFindings);
    P.Raw('</p></section>'#10);
    Exit;
  end;
  P.Raw('<p class="counts">');
  P.Count(Counts[eds_Error], lbError1, lbErrors);
  P.Raw(', ');
  P.Count(Counts[eds_Warning], lbWarning1, lbWarnings);
  P.Raw(', ');
  P.Count(Counts[eds_Info], lbInfo1, lbInfos);
  P.Raw(', ');
  P.Int(Predicted);
  P.Raw(' ');
  P.Lbl(lbPredictedCount);
  P.Raw(', ');
  P.Int(Advisory);
  P.Raw(' ');
  P.Lbl(lbAdvisoryCount);
  P.Raw('</p>'#10'<table class="findings"><thead><tr><th>');
  P.Lbl(lbPart);
  P.Raw('</th><th>');
  P.Lbl(lbSeverity);
  P.Raw('</th><th>');
  P.Lbl(lbRule);
  P.Raw('</th><th>');
  P.Lbl(lbGroup);
  P.Raw('</th><th>');
  P.Lbl(lbPosition);
  P.Raw('</th><th>');
  P.Lbl(lbLocation);
  P.Raw('</th><th>');
  P.Lbl(lbText);
  P.Raw('</th><th>');
  P.Lbl(lbVat);
  P.Raw('</th></tr></thead><tbody>'#10);
  for I := 0 to AResult.FindingCount - 1 do
  begin
    F := AResult[I];
    if F.Predicted then
      P.Raw('<tr class="predicted"><td>')
    else if F.Part = evp_Advisory then
      P.Raw('<tr class="advisory"><td>')
    else
      P.Raw('<tr><td>');
    P.Raw(PartLabels[P.Language, F.Part]);
    if F.Step <> efs_None then
    begin
      P.Raw('<br/>');
      P.Lbl(lbStep);
      P.Raw(': ');
      P.Raw(StepLabels[P.Language, F.Step]);
    end;
    P.Raw('</td><td class="sev-' + SeverityClasses[F.Severity] + '">');
    P.Raw(SeverityLabels[P.Language, F.Severity]);
    if F.WithoutSchematron then
    begin
      P.Raw(' (');
      P.Lbl(lbWithoutSchematron);
      P.Raw(')');
    end
    else if F.Predicted then
    begin
      P.Raw(' (');
      P.Lbl(lbPredicted);
      P.Raw(')');
    end
    else if F.Part = evp_Advisory then
    begin
      P.Raw(' (');
      P.Lbl(lbAdvisory);
      P.Raw(')');
    end;
    P.Raw('</td><td>');
    P.Text(F.RuleID);
    { the group; empty for a finding that is no rule finding
      DE: die Gruppe; leer fuer einen Befund, der kein Regelbefund ist }
    P.Raw('</td><td>');
    P.Raw(GroupLabels[P.Language, F.Group]);
    P.Raw('</td><td>');
    if F.Line > 0 then
    begin
      P.Lbl(lbLine);
      P.Raw(' ');
      P.Int(F.Line);
      if F.Column > 0 then
      begin
        P.Raw(', ');
        P.Lbl(lbColumn);
        P.Raw(' ');
        P.Int(F.Column);
      end;
      P.Raw('<br/>');
      { level 3 counts in the XMP packet, everything else in the invoice
        XML
        DE: Ebene 3 zaehlt im XMP-Paket, alles andere in der
        Rechnungs-XML }
      if F.Part = evp_PdfMetadata then
        P.Lbl(lbInXmp)
      else
        P.Lbl(lbInInvoice);
    end;
    P.Raw('</td><td class="loc">');
    P.Text(F.Location);
    if F.Terms <> '' then
      if F.Location = '' then
        P.Text(F.Terms)
      else
        P.Text(' (' + F.Terms + ')');
    P.Raw('</td><td class="text">');
    P.Text(F.Text);
    { a hint has a found value without an expected one
      DE: ein Hinweis hat einen gefundenen Wert ohne erwarteten }
    if F.Expected <> '' then
    begin
      P.Raw('<br/>');
      P.Lbl(lbExpected);
      P.Raw(': ');
      P.Text(F.Expected);
      P.Raw(', ');
      P.Lbl(lbFound);
      P.Raw(': ');
      P.Text(F.Found);
    end
    else if F.Found <> '' then
    begin
      P.Raw('<br/>');
      P.Lbl(lbFoundAlone);
      P.Raw(': ');
      P.Text(F.Found);
    end;
    if F.Calculation <> '' then
    begin
      P.Raw('<br/>');
      P.Lbl(lbCalculation);
      P.Raw(': ');
      P.Text(F.Calculation);
    end;
    { the VAT relevance; empty for a finding that is no rule finding
      DE: die umsatzsteuerliche Einordnung; leer fuer einen Befund, der kein
      Regelbefund ist }
    if F.VatRelevance = evat_None then
      P.Raw('</td><td>')
    else
    begin
      P.Raw('</td><td class="vat-' + VatClasses[F.VatRelevance] + '">');
      P.Raw(VatLabels[P.Language, F.VatRelevance]);
      if F.VatReferences <> '' then
      begin
        P.Raw('<br/>UStG ');
        P.Text(F.VatReferences);
      end;
    end;
    P.Raw('</td></tr>'#10);
  end;
  P.Raw('</tbody></table>'#10);
  if Predicted > WithoutSchematron then
  begin
    P.Raw('<p class="note">');
    P.Lbl(lbPredictedNote);
    P.Raw('</p>'#10);
  end;
  if WithoutSchematron > 0 then
  begin
    P.Raw('<p class="note">');
    P.Lbl(lbWithoutSchematronNote);
    P.Raw('</p>'#10);
  end;
  if Advisory > 0 then
  begin
    P.Raw('<p class="note">');
    P.Lbl(lbAdvisoryNote);
    P.Raw('</p>'#10);
  end;
  P.Raw('</section>'#10);
  WriteVat(P, AResult);
  WriteGroups(P, AResult);
end;

{ the invoice section: ADocument, or the invoice read from InvoiceXml as
  the validation read it; a note when there is none or reading fails.
  ASanitized: the rendering replaced characters }
procedure WriteInvoice(P: TPage; AOut: TStream; AResult: TLandrixEInvoiceDocumentValidation;
  ADocument: TLandrixEInvoiceDocument; AShowBusinessTerms: Boolean; var ASanitized: Boolean);
var
  Doc: TLandrixEInvoiceDocument;
  Xml: TMemoryStream;
  Fragment: TMemoryStream;
  Note: Integer;
  OldPos: Int64;
  FragmentSanitized: Boolean;
begin
  Doc := ADocument;
  Note := 0;
  Fragment := nil;
  try
    if Doc = nil then
    begin
      Xml := AResult.InvoiceXml;
      if Xml = nil then
        Note := 1
      else
      begin
        OldPos := Xml.Position;
        try
          Xml.Position := 0;
          try
            Doc := TLandrixEInvoice.LoadFromStream(Xml, [eio_NoPdf, eio_InvoiceOnly]);
          except
            on E: Exception do
            begin
              if E is EOutOfMemory then
                raise;
              Note := 2;
            end;
          end;
        finally
          Xml.Position := OldPos;
        end;
      end;
    end;
    if (Note = 0) and (Doc.Invoice = nil) then
      Note := 1;
    if Note = 0 then
    begin
      Fragment := LandrixEInvoiceRenderHtmlFragment(Doc, P.Language, AShowBusinessTerms, FragmentSanitized);
      if FragmentSanitized then
        ASanitized := True;
      if Fragment.Size > 0 then
        AOut.CopyFrom(Fragment, Fragment.Size);
    end
    else
    begin
      P.Raw('<section class="invoice"><h2>' + InvoiceLabels[P.Language, 0] + '</h2>'#10'<p class="note">' +
        InvoiceLabels[P.Language, Note] + '</p>'#10'</section>'#10);
    end;
  finally
    Fragment.Free;
    if Doc <> ADocument then
      Doc.Free;
  end;
end;

{ --- TLandrixEInvoiceValidationHtmlWriter -------------------------------- }

function TLandrixEInvoiceValidationHtmlWriter.Build(AResult: TLandrixEInvoiceDocumentValidation;
  ADocument: TLandrixEInvoiceDocument): TMemoryStream;
var
  P: TPage;
  Sanitized: Boolean;
begin
  if AResult = nil then
    raise ELandrixEInvoiceError.Create('No validation result to report');
  Result := TMemoryStream.Create;
  P := nil;
  try
    P := TPage.Create(Result, FLanguage);
    P.Raw('<!DOCTYPE html>'#10'<html xmlns="http://www.w3.org/1999/xhtml" lang="' + LanguageCodes[FLanguage] +
      '">'#10'<head>'#10'<meta charset="utf-8"/>'#10 +
      '<meta name="viewport" content="width=device-width, initial-scale=1"/>'#10'<title>');
    P.Lbl(lbTitle);
    if FDocumentName <> '' then
    begin
      P.Raw(': ');
      P.Text(FDocumentName);
    end;
    if FShowInvoice then
      P.Raw('</title>'#10'<style>' + Css + LandrixEInvoiceRenderHtmlFragmentCss + '</style>'#10'</head>'#10 +
        '<body>'#10'<header><h1>')
    else
      P.Raw('</title>'#10'<style>' + Css + '</style>'#10'</head>'#10'<body>'#10'<header><h1>');
    P.Lbl(lbTitle);
    P.Raw('</h1>'#10);
    if FDocumentName <> '' then
    begin
      P.Raw('<p class="document">');
      P.Text(FDocumentName);
      P.Raw('</p>'#10);
    end;
    P.Raw('<p class="verdict v-' + VerdictClasses[AResult.Verdict] + '">');
    P.Lbl(lbVerdict);
    P.Raw(': ');
    P.Raw(VerdictLabels[FLanguage, AResult.Verdict]);
    P.Raw('</p></header>'#10);
    WriteDocument(P, AResult);
    WriteParts(P, AResult);
    if AResult.Pdf <> nil then
      WritePdf(P, AResult.Pdf);
    WriteFindings(P, AResult);
    Sanitized := P.Sanitized;
    if FShowInvoice then
      WriteInvoice(P, Result, AResult, ADocument, FShowBusinessTerms, Sanitized);
    P.Raw('<footer>');
    if Sanitized then
    begin
      P.Raw('<p class="note">');
      P.Lbl(lbSanitizedNote);
      P.Raw('</p>');
    end;
    P.Raw('<p>');
    P.Lbl(lbGenerator);
    P.Raw(' EInvoice-for-Pascal ' + LandrixEInvoiceVersion + '</p></footer>'#10'</body>'#10'</html>'#10);
  except
    P.Free;
    Result.Free;
    raise;
  end;
  P.Free;
  Result.Position := 0;
end;

procedure TLandrixEInvoiceValidationHtmlWriter.WriteToStream(AResult: TLandrixEInvoiceDocumentValidation;
  AStream: TStream);
begin
  WriteToStream(AResult, nil, AStream);
end;

procedure TLandrixEInvoiceValidationHtmlWriter.WriteToStream(AResult: TLandrixEInvoiceDocumentValidation;
  ADocument: TLandrixEInvoiceDocument; AStream: TStream);
var
  Page: TMemoryStream;
begin
  Page := Build(AResult, ADocument);
  try
    if Page.Size > 0 then
      AStream.WriteBuffer(Page.Memory^, Integer(Page.Size));
  finally
    Page.Free;
  end;
end;

procedure TLandrixEInvoiceValidationHtmlWriter.SaveToFile(AResult: TLandrixEInvoiceDocumentValidation;
  const AFileName: string);
begin
  SaveToFile(AResult, nil, AFileName);
end;

procedure TLandrixEInvoiceValidationHtmlWriter.SaveToFile(AResult: TLandrixEInvoiceDocumentValidation;
  ADocument: TLandrixEInvoiceDocument; const AFileName: string);
var
  Page: TMemoryStream;
begin
  Page := Build(AResult, ADocument);
  try
    Page.SaveToFile(AFileName);
  finally
    Page.Free;
  end;
end;

end.
