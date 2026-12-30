# Rechnungen validieren und anzeigen

[English](../validation.md)

Die Bibliothek prüft eine Rechnung auf zwei Arten, ohne Java:

| | Was | Unit | Status |
|---|---|---|---|
| Regelprüfung | die Geschäftsregeln am Modell, vor dem Schreiben | `TLandrixEInvoice.Check` ([Prüfen](checking.md)) | stabil |
| Dokumentvalidierung | ein XML- oder PDF-Dokument, wie es ist, gegen die offiziellen KoSIT-Konfigurationen (XML-Schema, Schematron) samt PDF-Einbettung | `TLandrixEInvoiceDocumentValidator` | Vorschau |

Die Dokumentvalidierung kommt zum selben Urteil wie der KoSIT-Validator (Java); die Tests des
Repositorys vergleichen sie mit dessen Berichten. Sie braucht die unten beschriebenen
Konfigurations- und Regeldateien; diese gehören nicht zur Bibliothek. Bei einer Rechnung in einem SBDH-Umschlag gilt
das Urteil der Rechnung darin, nicht der Datei.

Eine bekannte Ausnahme: Die Peppol-Regeldateien (`CEN-EN16931-UBL.sch` mit den EN-16931-Regeln 1.3.17
und `PEPPOL-EN16931-UBL.sch`) sind die von Peppol BIS Billing 3.1.0 (OpenPEPPOL, Dezember 2026,
verpflichtend ab 22.02.2027), die Peppol-BIS-Konfiguration von KoSIT dagegen noch 3.0.21. Wo sich
die Regeln von 3.1.0 und 3.0.21 unterscheiden (neue und strengere Regeln, andere Codelisten), folgt
das Urteil 3.1.0 und nicht dem KoSIT-Validator mit seiner Konfiguration. Mit den 3.1.0-Regeln in
seiner Konfiguration kommt der KoSIT-Validator zu denselben Urteilen und Berichten (in den Tests des
Repositorys geprüft). Das gilt, bis KoSIT eine neuere Konfiguration veröffentlicht.

> **Vorschau.** Dokumentvalidierung, Berichte und Darstellung der Rechnung liegen in Units mit
> der Markierung `API: internal` (`LandrixEInvoiceValidator`, `LandrixEInvoiceValidation`,
> `LandrixEInvoiceValidationReport`, `LandrixEInvoiceValidationHtml`, `LandrixEInvoiceReportHtml`,
> `LandrixEInvoiceRenderHtml`, `LandrixEInvoiceRenderMarkdown`, `LandrixEInvoiceKositReportInput`,
> `LandrixEInvoiceKositReport`, `LandrixEInvoiceKositVisualization`, `LandrixEInvoiceKsef`, `LandrixEInvoiceAdvisory`). Sie funktionieren und sind getestet, bleiben
> aber auch nach 1.0 eine Vorschau: Namen und Signaturen können sich in einer Nebenversion ändern, das Changelog nennt
> jede solche Änderung. Das XML-Berichtsformat hat eine eigene Version (siehe [Das Ergebnis](#das-ergebnis)). [examples/ValidateInvoice](../../examples/ValidateInvoice/ValidateInvoice.dpr)
> validiert ein Dokument, schreibt die Berichte und zeigt die Rechnung;
> [examples/Workbench](../../examples/Workbench/WorkbenchMain.pas) nutzt die meisten davon.

## Die KoSIT-Dateien besorgen

```powershell
./addons/kosit/install-kosit.ps1                          # XRechnung, Peppol BIS, ZUGFeRD, EN 16931, Visualisierung
./addons/kosit/install-kosit.ps1 -Modules xrechnung       # nur, was gebraucht wird
./addons/kosit/install-kosit.ps1 -Target C:\MyApp\kosit   # direkt in die eigene Anwendung
```

Das Skript (Windows PowerShell 5.1 oder PowerShell 7 unter Windows, Linux, macOS) lädt jede Datei
beim Herausgeber, prüft ihre SHA-256 (festgeschrieben in
[addons/kosit/kosit.json](../../addons/kosit/kosit.json)) und schreibt einen Ordner:

| Ordner | Inhalt | Modul |
|---|---|---|
| `validator-configuration-xrechnung/` | KoSIT-Konfiguration XRechnung 3.0.2, Stand 2026-08-31 | `xrechnung` |
| `validator-configuration-bis/` | KoSIT-Konfiguration Peppol BIS Billing 3.0.21 | `bis` |
| `validator-configuration-zugferd/` | Konfiguration ZUGFeRD 2.6 / Factur-X 1.10, Stand 2027-01-04, mit ihren Schematron-Quellen | `zugferd` |
| `validator-configuration-en16931/` | Konfiguration für reine EN 16931 in UBL (CEN 1.3.17, LandrixSoftware, 2026-12-28), mit ihrer Schematron-Quelle | `en16931` |
| `rules/en16931-ubl.xml`, `en16931-cii.xml`, `xrechnung-ubl.xml`, `xrechnung-cii.xml` | die Schematron von EN 16931 und XRechnung, von LandrixXML übersetzt (aus dem Submodul kopiert oder vom LandrixXML-Release geladen) | `xrechnung` |
| `rules/CEN-EN16931-UBL.sch`, `PEPPOL-EN16931-UBL.sch` | die Schematron von Peppol BIS Billing 3.1.0 (OpenPEPPOL, Dezember 2026; EN-16931-Regeln 1.3.17 und die Peppol-Regeln), von der Bibliothek beim Laden übersetzt | `bis` |
| `rules/NOTICE.md` | Herkunft und Lizenzen der vier LandrixXML-Regeldateien (der Hinweis des LandrixXML-Ordners, aus dem sie kommen; seine übrigen Abschnitte gelten hier nicht) | `xrechnung` |
| `xrechnung-visualization/` | die KoSIT-XRechnung-Visualisierung, Stand 2026-12-03; benutzt wird ihr Ordner `xsl/` ([Die Rechnung anzeigen](#die-rechnung-anzeigen)) | `visualization` |

Warum Regeldateien: Die KoSIT-Konfigurationen enthalten die Schematron als XSLT, das die
Validierung nicht ausführt (die XSLT-Maschine dient nur dem KoSIT-Prüfbericht, der
KoSIT-Visualisierung und der Seite einer KSeF-Rechnung). Jeder XSLT-Schritt einer Konfiguration wird einer Regeldatei mit
denselben Regeln zugeordnet (siehe unten); die ZUGFeRD- und die EN-16931-Konfiguration bringen
die Schematron-Quellen selbst mit, die Bibliothek übersetzt sie beim Laden.

Ohne PowerShell: die fünf Archive und die beiden Peppol-Dateien von den URLs in `kosit.json` laden, jedes
Archiv in seinen Ordner entpacken und die vier Regeldateien und `NOTICE.md` aus
`external/landrix-xml/tests/data/schematron/` (Regeldateien unter `rules/`) nach `rules/` kopieren.

## Validieren

```pascal
uses
  SysUtils, LandrixEInvoiceDiagnostics, LandrixEInvoiceValidator, LandrixEInvoiceValidation;

{ die Konfigurationen XRechnung und Peppol BIS: XSLT-Schritt -> Regeldatei }
procedure MapRules(V: TLandrixEInvoiceValidator; const ARules: string);
begin
  V.RuleFiles.Values['EN16931-UBL-validation.xsl'] := ARules + 'en16931-ubl.xml';
  V.RuleFiles.Values['EN16931-CII-validation.xsl'] := ARules + 'en16931-cii.xml';
  V.RuleFiles.Values['XRechnung-UBL-validation.xsl'] := ARules + 'xrechnung-ubl.xml';
  V.RuleFiles.Values['XRechnung-CII-validation.xsl'] := ARules + 'xrechnung-cii.xml';
  V.RuleFiles.Values['CEN-EN16931-UBL.xslt'] := ARules + 'CEN-EN16931-UBL.sch';
  V.RuleFiles.Values['PEPPOL-EN16931-UBL.xslt'] := ARules + 'PEPPOL-EN16931-UBL.sch';
end;

{ die ZUGFeRD-Konfiguration: Schema/Factur-X-1.10_<Profil>.xslt -> die .sch dieses Profils }
procedure MapZUGFeRD(V: TLandrixEInvoiceValidator; const AConfig: string);
const
  Profiles: array[0..4, 0..1] of string = (
    ('MINIMUM', '0_Factur-X_1.10.0_MINIMUM/FACTUR-X_MINIMUM.sch'),
    ('BASICWL', '1_Factur-X_1.10.0_BASICWL/FACTUR-X_BASIC-WL.sch'),
    ('BASIC', '2_Factur-X_1.10.0_BASIC/FACTUR-X_BASIC.sch'),
    ('EN16931', '3_Factur-X_1.10.0_EN16931/FACTUR-X_EN16931.sch'),
    ('EXTENDED', '4_Factur-X_1.10.0_EXTENDED/FACTUR-X_EXTENDED.sch'));
var
  I: Integer;
begin
  for I := 0 to 4 do
    V.RuleFiles.Values['Factur-X-1.10_' + Profiles[I, 0] + '.xslt'] :=
      AConfig + 'Schema/factur-x-1.10/' + Profiles[I, 1];
end;

var
  Kosit: string;
  XRechnung, Peppol, ZUGFeRD, EN16931: TLandrixEInvoiceValidator;
  Validator: TLandrixEInvoiceDocumentValidator;
  Res: TLandrixEInvoiceDocumentValidation;
  I: Integer;
begin
  Kosit := 'C:/MyApp/kosit/';                  { der Ordner, den install-kosit.ps1 geschrieben hat }
  XRechnung := TLandrixEInvoiceValidator.Create;
  Peppol := TLandrixEInvoiceValidator.Create;
  ZUGFeRD := TLandrixEInvoiceValidator.Create;
  EN16931 := TLandrixEInvoiceValidator.Create;
  Validator := TLandrixEInvoiceDocumentValidator.Create;
  Res := TLandrixEInvoiceDocumentValidation.Create;
  try
    XRechnung.LoadConfiguration(Kosit + 'validator-configuration-xrechnung/scenarios.xml');
    MapRules(XRechnung, Kosit + 'rules/');
    Peppol.LoadConfiguration(Kosit + 'validator-configuration-bis/scenarios.xml');
    MapRules(Peppol, Kosit + 'rules/');
    ZUGFeRD.LoadConfiguration(Kosit + 'validator-configuration-zugferd/scenarios.xml');
    MapZUGFeRD(ZUGFeRD, Kosit + 'validator-configuration-zugferd/');
    EN16931.LoadConfiguration(Kosit + 'validator-configuration-en16931/scenarios.xml');
    EN16931.RuleFiles.Values['EN16931-UBL-validation.xslt'] := Kosit +
      'validator-configuration-en16931/resources/en16931/1.3.17/schematron/EN16931-UBL-validation-preprocessed.sch';

    { es läuft die Konfiguration, deren Szenarien zum Dokument passen }
    Validator.Options.AddConfiguration(XRechnung, eck_XRechnung);
    Validator.Options.AddConfiguration(Peppol, eck_PeppolBIS);
    Validator.Options.AddConfiguration(ZUGFeRD, eck_ZUGFeRD);
    Validator.Options.AddConfiguration(EN16931, eck_EN16931);

    case Validator.ValidateFile('rechnung.xml', Res) of   { XML oder ZUGFeRD-/Factur-X-PDF }
      ev_Accepted: WriteLn('angenommen (', string(Res.ScenarioName), ')');
      ev_Rejected: WriteLn('abgelehnt');                   { auch: keine registrierte Konfiguration passt }
      ev_Incomplete: WriteLn('kein Urteil (keine Konfiguration, oder die Prüfung von Einbettung oder XMP unvollständig)');
    end;
    for I := 0 to Res.FindingCount - 1 do
      if not Res[I].Predicted then
        WriteLn(string(Res[I].RuleID), ': ', string(Res[I].Text));
  finally
    Res.Free;
    Validator.Free;
    EN16931.Free;
    ZUGFeRD.Free;
    Peppol.Free;
    XRechnung.Free;
  end;
end.
```

- `LoadConfiguration` liest `scenarios.xml` und löst die XML-Schemas gegen dessen Ordner auf.
  `RuleFiles` ordnet den Dateinamen eines XSLT-Schritts (ohne Ordner) einer Regeldatei zu; ein
  Wert auf `.sch` wird beim Laden aus ISO-Schematron übersetzt (die Factur-X-`.sch` brauchen ihre
  `*_codedb.xml` daneben, wie die Konfiguration sie mitbringt). `RuleFiles` vor der ersten
  Validierung füllen.
- Schemas und Regeln werden beim ersten Gebrauch geladen und behalten: Das erste Dokument einer
  Konfiguration dauert einige Sekunden, die weiteren Millisekunden. Die Validatoren für die
  Laufzeit der Anwendung behalten.
- Threads: Die Validatoren sind nicht threadsicher. Weil Schemas und Regeln beim ersten Gebrauch
  geladen werden, können zwei Threads, die mit demselben `TLandrixEInvoiceValidator` prüfen
  (direkt oder über einen Dokument-Validator, bei dem er registriert ist), dieselbe Datei
  gleichzeitig laden und ablegen. Jedem Thread eigene Validatoren und einen eigenen
  `TLandrixEInvoiceDocumentValidator` geben oder immer nur einen Thread prüfen lassen (etwa hinter
  einer Sperre). Jedes laufende Dokument braucht ein eigenes Ergebnisobjekt und einen eigenen
  Stream; ein Ergebnis wird geleert, wenn die nächste Validierung hinein beginnt. Paralleles Prüfen
  ist noch nicht getestet.
- Ein Schritt behält höchstens 10.000 XML-Schema-Fehler und 10.000 Schematron-Befunde (die zweite Grenze ist
  einstellbar: `TLandrixEInvoiceValidator.MaxSchematronResults`, 0 = ohne Grenze), damit ein präpariertes Dokument
  die Befundliste nicht unbegrenzt wachsen lassen kann; auch der behaltene Text ist begrenzt: Meldungen und ihre
  Pfade bzw. Orte zusammen höchstens 64 KB mal die Grenze, der erste Befund bleibt immer (mit `KeepSvrl` wächst das
  SVRL weiter mit dem Dokument). Jenseits der Grenze bekommt das Ergebnis eine Fehlermeldung dazu; ein
  abgebrochener Schematron-Schritt hat den Rest seiner Regeln nicht geprüft, daher wird das Dokument nie
  angenommen, und der KoSIT-Bericht verweigert ein solches Ergebnis. Der KoSIT-Validator listet alles; echte
  Rechnungen bleiben weit unter diesen Zahlen.
- Eine Rechnung in einem `StandardBusinessDocument` (SBDH, dem Umschlag des Peppol-Netzes) wird herausgenommen und
  geprüft wie die Rechnung allein; der Kopf wird nicht geprüft. Die Zeilen der Befunde zählen in `InvoiceXml`, der
  Rechnung ohne den Umschlag. Das macht `TLandrixEInvoiceDocumentValidator`; ein allein benutzter
  `TLandrixEInvoiceValidator` beurteilt die Datei, wie sie ist.
- Eine fehlende Regeldatei oder ein Schema, das nicht lädt, löst `ELandrixEInvoiceError` aus: ein
  Problem der Einrichtung, nicht des Dokuments. Eine Konfiguration, die diese Bibliothek nicht
  ausführen kann (anderes `acceptMatch`, Szenario ohne match-Ausdruck oder mit mehreren
  XML-Schema-Ressourcen), lehnt `LoadConfiguration` ab.
- Die Validatoren gehören dem Aufrufer: nach dem Dokumentvalidator freigeben, nie solange sie
  registriert sind.
- Wahl: Eine Konfiguration ist Kandidat, wenn genau eines ihrer Szenarien zum Dokument passt (bei
  zwei oder mehr fällt sie heraus); unter mehreren Kandidaten hat ZUGFeRD Vorrang vor Peppol BIS,
  Peppol BIS vor EN 16931, EN 16931 vor XRechnung (ein Factur-X-EN-16931-CII-Dokument passt zu
  ZUGFeRD und zu XRechnung). Reine EN 16931 in UBL (`est_EN16931`) passt zur EN-16931-Konfiguration
  mit den CEN-Regeln 1.3.17 und zu den EN-16931-Szenarien der XRechnung-Konfiguration mit 1.3.16. Ohne
  EN-16931-Konfiguration prüft die XRechnung-Konfiguration, mit einer Warnung, dass keine EN-16931-Konfiguration
  registriert ist.
  Ein Dokument, das keine registrierte Konfiguration nimmt, wird abgelehnt, wie der
  KoSIT-Validator ein Dokument ohne Szenario ablehnt (`Res.ConfigurationChoice = ecc_NoMatch`).
  `Options.Configuration := XRechnung` erzwingt eine Konfiguration. `Res.ConfigurationChoice` und
  `Res.CandidateCount` sagen, wie gewählt wurde.
- Das Beispiel schreibt Pfade mit `/`, das auch Windows annimmt; unter Linux und macOS zählt die
  Groß- und Kleinschreibung, so wie das Skript die Namen anlegt.
- Nur die installierten Konfigurationen registrieren: `LoadConfiguration` löst bei fehlender
  `scenarios.xml` eine Ausnahme aus.
- `ValidateStream` nimmt die Bytes aus einem Stream, etwa eine Rechnung aus einer Datenbank.

## Das Ergebnis

| `Res.Verdict` | Bedeutung |
|---|---|
| `ev_Accepted` | der KoSIT-Lauf nimmt das Dokument an (bei einem PDF auch Einbettung und XMP-Metadaten) |
| `ev_Rejected` | der KoSIT-Lauf lehnt ab (auch nicht wohlgeformtes XML), oder keine registrierte Konfiguration nimmt das Dokument, oder ein PDF fällt bei Einbettung oder Metadaten durch |
| `ev_Incomplete` | keine Konfiguration registriert (bei einem PDF auch, wenn die Prüfung von Einbettung oder Metadaten, Ebenen 2 und 3, nicht abgeschlossen werden konnte): es gibt kein Urteil, auch wenn die Regelprüfung nichts findet |

- `Res.Status[Teil]` je Teil: `evp_Read` (Lesen über die Fassade), `evp_KoSIT`, `evp_ModelCheck`
  (die eigenen Regeln der Bibliothek), `evp_PdfEmbedding` und `evp_PdfMetadata` (PDF-Ebenen 2 und
  3), `evp_PdfA` (PDF/A-3b, Ebene 1: bisher die Regeln der Abschnitte 6.1 (Dateistruktur), 6.2
  (Grafik teilweise: noch nicht Schriften, JPEG-2000-Bilder, Überdrucken, Separation-Konsistenz,
  der Mischfarbraum von Transparenzgruppen und implizite Ressourcen), 6.3 bis 6.5 (Annotationen,
  Formulare, Aktionen), 6.6 (XMP-Metadaten: Pakete, Eigenschaften,
  Erweiterungsschemas, PDF/A-Kennung) und 6.8 bis 6.11
  (eingebettete Dateien, optionale Inhalte, Präsentationen, Anforderungen);
  `evr_Failed` bei einem Verstoß, sonst `evr_Incomplete`, weil nicht jede PDF/A-Regel umgesetzt
  ist; zählt nicht für das Urteil), `evp_Advisory` (eigene Hinweise der Bibliothek, siehe unten).
- Hinweisprüfungen (`Options.Advisory`, eine Menge von Familien; Vorgabe
  `LandrixEInvoiceAdvisoryTechnical`, `[]` schaltet sie ab): Hinweise zur gelesenen Rechnung, die kein
  Standard verlangt, Regeln LX-... (bisher LX-ID-01 bis LX-ID-10: unsichtbare und täuschende Zeichen
  und Kennungen nach ihrem Schema wie GLN, GTIN und Leitweg-ID; LX-PL-01 bis LX-PL-05: Daten und
  Zahlung; auf Anforderung mit `eaf_German` LX-DE-01: MINIMUM oder BASIC WL zwischen deutschen
  Beteiligten; siehe [Regeln dieser Bibliothek](rules.md)). Was die Regelprüfung derselben Validierung
  gemeldet hat, wird nicht wiederholt. Sie sind Hinweise oder Warnungen, nie Fehler, zählen
  nie für das Urteil und werden getrennt gezählt (`advisory` im XML-Bericht). `evp_Advisory` ist
  `evr_Passed`, wenn sie liefen, `evr_Incomplete`, wenn sie abbrachen (mit einer Warnung), nie
  `evr_Failed`. Rechtliche und kontextabhängige Familien (deutsches Steuerrecht, Empfänger) laufen
  künftig nur auf Anforderung.
- `Res.Findings[I]`: `RuleID`, `Severity`, `Text`, `Location`, `Line`, `Column`, `Part` und für die
  Regelprüfung `Terms`, `Expected`, `Found` und `Calculation` (siehe [Prüfen](checking.md);
  `Location` ist dann der Modellpfad, oft leer). Befunde der
  eigenen Regelprüfung (`evp_ModelCheck`) sind als `Predicted` markiert: Sie sagen voraus, was KoSIT
  meldet, und ändern das Urteil nie. `WithoutSchematron` kennzeichnet zusätzlich die Regeln, die eine
  Spezifikation nennt, die aber kein Schematron prüft (BR-FX-02, BR-FX-07, BR-FX-DE-04 bis
  BR-FX-DE-06 von Factur-X 1.10): KoSIT meldet sie nie. Hinweise (`evp_Advisory`) sind keine Vorhersagen; sie tragen
  den Modellpfad in `Location`, `Terms` und den maskierten Wert in `Found`. PDF-Befunde haben die Kennungen BR-HYBRID-... (ZUGFeRD), LX-PDF-...
  (eigene Prüfungen, siehe [Regeln dieser Bibliothek](rules.md)) und PDFA-<Abschnitt>-<Test> (PDF/A, nummeriert wie bei veraPDF, z. B.
  PDFA-6.1.7.1-1).
- Peppol BIS: Die Konfiguration hat kein `acceptMatch`, deshalb lehnt jede fehlgeschlagene
  Assertion ab, auch eine Warnung. So entscheidet der KoSIT-Validator; sein HTML-Bericht zeigt
  stattdessen die Bewertung seines Stylesheets, die nur bei Fehlern ablehnt (das Skript
  `tools/validate.ps1` des Repositorys nutzt diese Bewertung).

### Umsatzsteuerliche Einordnung

Jeder Regelbefund trägt `VatRelevance` und bei `evat_Potential` in `VatReferences` die Vorschriften
des UStG, die er betreffen kann (z. B. `14(4) Nr. 7; 14(4) Nr. 8`). Das ist eine Lesehilfe zum
deutschen Umsatzsteuerrecht und **keine Steuerberatung**. Das BMF-Schreiben vom 15. Oktober 2025
(Rn. 6a, 35a) unterscheidet Formatfehler von Fehlern der Geschäftsregeln und zählt einen
Geschäftsregelfehler nur, wenn er eine umsatzsteuerliche Pflichtangabe betrifft; KoSIT und FeRD
ordnen diese Angaben den Geschäftsbegriffen der EN 16931 zu. Die Zuordnung jeder Regel steht in
[VAT relevance of rule findings](../vat-relevance.md) (englisch).

| `VatRelevance` | Bedeutung |
|---|---|
| `evat_Format` | die Rechnungs-XML ist nicht wohlgeformt oder nicht schemagültig (KoSIT-Schritte; nicht eine Datei, die sich nicht lesen lässt, zu groß ist oder eine Grenze des Parsers überschreitet), oder das PDF enthält keine Rechnung, die sich extrahieren lässt (BR-HYBRID-16: keine eingebettete Datei, keine ist eine Rechnung, der Strom lässt sich nicht dekodieren oder ist leer), oder eine Regel, deren Bedingung bedeutet, dass das Dokument keine zulässige E-Rechnung ist (Profil MINIMUM oder BASIC WL zwischen deutschen Parteien: LX-DE-01, BR-HYBRID-DE-01/-02; BMF-Schreiben vom 15. Oktober 2025) |
| `evat_Potential` | die Regel kann eine umsatzsteuerliche Pflichtangabe betreffen (§ 14 Abs. 4, 14 Abs. 5, 14a, 22c UStG) |
| `evat_Unrelated` | unter den Geschäftsbegriffen, die die Regel prüft, wurde keine Pflichtangabe festgestellt |
| `evat_Unknown` | nicht eingeordnet; das heißt nicht unbedenklich |
| `evat_None` | kein Regelbefund (Lesen, ein Befund der Prüfung selbst, eine KoSIT-Meldung mit dem Code `generic-error`, die kein Formatfehler ist: eine Datei, die sich nicht lesen lässt, eine Parsergrenze, der Hinweis, dass die Liste gekürzt wurde) |

`Res.VatCount(Relevance, Severity)` zählt sie; eine Vorhersage einer Regel, die KoSIT gemeldet hat,
zählt nicht noch einmal. Alle Schweregrade werden gezählt, das Urteil ändert sich nicht, und es gibt
keine Aussage über die Rechnung als Ganzes: Ob sie ordnungsgemäß ist, zum Vorsteuerabzug berechtigt
oder angenommen werden muss, wird hier nicht entschieden. Ein falscher Steuersatz oder Betrag, der
gegen keine Regel verstößt, wird nicht erkannt. Ohne KoSIT-Konfiguration bekommt ein XML-Dokument
für einen technischen Formatfehler keine Einordnung (das Lesen unterscheidet einen Syntaxfehler nicht von anderen Ursachen);
dasselbe gilt für ein PDF, dessen eingebettete Rechnungs-XML nicht wohlgeformt ist (sein Befund
BR-HYBRID-16 bleibt `evat_Unknown`, den Formatfehler markiert der KoSIT-Schritt). Der
XML-Bericht hat je Befund die Attribute `vatRelevance` und `vatReferences` und an `findings` die
Zähler (siehe unten); der HTML-Bericht zeigt eine Spalte und den Hinweis auf die Grenzen.

### Befundgruppen

Jeder Regelbefund hat außerdem `Group`: das Sachthema, das die Regel prüft, eine Lesehilfe für den
Empfänger (welcher Teil der Rechnung Aufmerksamkeit braucht). Die Gruppe ändert nie Urteil oder
Schweregrad. Die Gruppe jeder Regel ist in [Finding groups](../finding-groups.md) dokumentiert
(englisch).

| `Group` | Sachthema |
|---|---|
| `efg_Tax` | USt-IdNr., Steuerkategorien, Steuersätze, Befreiungsgründe, die Aufschlüsselung der Umsatzsteuer und andere Steuern |
| `efg_Amounts` | Preise, Mengen, Abschläge, Zuschläge, Summen und ihre Berechnung |
| `efg_Payment` | Zahlungsart, Konten, Mandate, Zahlungsbedingungen, Fälligkeit |
| `efg_Parties` | Verkäufer, Käufer, Zahlungsempfänger, Steuervertreter, Lieferempfänger |
| `efg_References` | Rechnungsnummer, Daten, Rechnungsart, Bemerkungen, Bezüge auf andere Dokumente, Liefer- und Abrechnungszeitraum, Anhänge |
| `efg_Lines` | Rechnungspositionen und Artikel |
| `efg_Form` | wie die Rechnung geschrieben ist: Spezifikationskennung, Datentypen, Code- und Syntaxkonventionen, Elemente, die das Format nicht verwendet; auch eine XML, die nicht wohlgeformt oder nicht schemagültig ist (KoSIT-Schritte) |
| `efg_File` | die Datei: PDF, PDF/A, XMP, die eingebettete Rechnung |
| `efg_Unknown` | eine Regel ohne Entscheidung |
| `efg_None` | kein Regelbefund (dieselben Befunde wie `evat_None`) |

`efg_Tax` ist ein Sachthema und unabhängig von `VatRelevance`: BR-CO-10 (Summe der
Positionsnettobeträge) gehört zu `efg_Amounts` und kann eine umsatzsteuerliche Pflichtangabe
betreffen. Die Liste ist offen: `case` mit `else` verwenden. `Res.GroupCount(Group, Severity)` zählt
wie `VatCount`. Der XML-Bericht hat je Befund `group` und an `findings` `groupMapping`; der
HTML-Bericht zeigt eine Spalte und eine Tabelle der Befunde je Gruppe mit einem Satz zu jeder Gruppe.

Berichte:

```pascal
uses LandrixEInvoiceReportHtml, LandrixEInvoiceValidationReport, LandrixEInvoiceValidationHtml;

with TLandrixEInvoiceValidationReportWriter.Create do      { XML, eigenes versioniertes Format }
try
  DocumentName := 'rechnung.xml';
  SaveToFile(Res, 'bericht.xml');
finally
  Free;
end;
with TLandrixEInvoiceValidationHtmlWriter.Create do        { eine HTML-Datei, ohne Skripte }
try
  Language := eln_German;
  DocumentName := 'rechnung.xml';
  ShowInvoice := True;                                     { optional: die Rechnung nach den Befunden }
  SaveToFile(Res, 'bericht.html');                         { oder SaveToFile(Res, Doc, ...) mit gelesenem Dokument }
finally
  Free;
end;
```

Mit `ShowInvoice` (Vorgabe aus; aus ist die Seite dieselbe wie bisher) zeigt die HTML-Seite die Rechnung nach
den Befunden, so wie [Die Rechnung anzeigen](#die-rechnung-anzeigen) sie zeigt, in der Sprache der Seite und mit
`ShowBusinessTerms` mit den Business Terms. Die Seite liest die Rechnung selbst aus `InvoiceXml` (bei einem PDF die
eingebettete Rechnung); wer das Dokument schon gelesen hat, übergibt es stattdessen an die Überladung von
`WriteToStream` oder `SaveToFile`. Von den Lesemeldungen zeigt sie nur, was das Lesen nicht übernommen hat; die
Herkunft des Dokuments steht schon auf der Seite. Ohne Rechnung oder wenn sie sich nicht lesen lässt, sagt der
Abschnitt das.

Der XML-Bericht folgt `schemas/landrix-einvoice-validation-report-2.xsd` (Formatversion 2.3,
Namespace `urn:landrix:einvoice:validation-report:2`). Unter dem Wurzelelement steht ein
`document` mit Urteil, Teilen, PDF-Fakten und Befunden (das Schema erlaubt mehrere für einen
späteren Bericht über mehrere Dokumente). Ein Befund hat seinen Pfad in `location` (XPath,
Elementpfad, Modellpfad der Regelprüfung oder Ort im PDF) und die Einzelheiten der Regelprüfung in
den Attributen `terms`, `expected`, `found` und `calculation`; `predicted` kennzeichnet einen Befund
der Regelprüfung und `withoutSchematron` (neu in 2.1) einen, dessen Regel kein Schematron prüft. Neu
in 2.2: je Befund `vatRelevance` (`format`, `potential`, `unrelated`, `unknown`; fehlt bei einem
Befund, der kein Regelbefund ist) und `vatReferences`, an `findings` der Stand der Zuordnung
`vatMapping` und je Klasse Fehler, Warnungen und Hinweise (`vatFormat="1 0 0"`, `vatPotential`,
`vatUnrelated`, `vatUnknown`). Neu in 2.3: je Befund `group` (`tax`, `amounts`, `payment`, `parties`,
`references`, `lines`, `form`, `file`, `unknown`; fehlt bei einem Befund, der kein Regelbefund ist)
und an `findings` `groupMapping`. Urteil, Status, Schweregrad und Teil
sind geschlossene Listen: ein neuer Wert ist eine neue Hauptversion. Standard, Profil, hybride Art,
Wahl und Art der Konfiguration, die umsatzsteuerliche Einordnung und die Gruppe sind offen: einen unbekannten
Wert als „sonstige“ behandeln.
`document/@sha256` ist der SHA-256 der geprüften Bytes (die ganze Datei oder der Stream ab seiner
Position), `pdf/@invoiceSha256` der der eingebetteten Rechnung, wie sie aus dem PDF dekodiert wurde
(dieselben Werte: `DocumentSha256` und `InvoiceSha256` des Ergebnisses). Version 1
(`schemas/landrix-einvoice-validation-report-1.xsd`) wird nicht mehr geschrieben.

Der KoSIT-Prüfbericht: der Bericht, den der KoSIT-Validator schreibt, auf demselben Weg erzeugt.
Der Berichtseingang (`LandrixEInvoiceKositReportInput`: Engine, Zeit, Hash des Dokuments, das
gewählte Szenario, die Schritte, das SVRL jedes Schematron-Schritts) wird mit dem
Bericht-Stylesheet der Konfiguration transformiert (`xrechnung-report.xsl` und andere), das auch
eine HTML-Seite einbettet. Die XSLT-Maschine ist die von LandrixXML; ein Programm bindet sie nur ein,
wenn es `LandrixEInvoiceKositReport`, `LandrixEInvoiceKositVisualization` oder `LandrixEInvoiceKsef` verwendet. Die
Konfigurationen müssen das SVRL behalten:

```pascal
uses LandrixEInvoiceKositReport;

XRechnung.KeepSvrl := True;          { vor dem Prüfen; auch bei den anderen }
...
Reporter := TLandrixEInvoiceKositReporter.Create;   { behält die übersetzten Stylesheets }
try
  Report := Reporter.CreateReport(Res);              { der KoSIT-Lauf von Res }
  try
    Report.SaveXmlToFile('kosit-report.xml');        { rep:report }
    if Report.HasHtml then
      Report.SaveHtmlToFile('kosit-report.html');    { die Seite darin }
  finally
    Report.Free;
  end;
finally
  Reporter.Free;
end;
```

- Bericht und Seite sind die des KoSIT-Validators, in den Tests des Repositorys Byte für Byte mit
  ihm verglichen, bis auf das, was von Natur aus abweicht: Engine-Name, Zeit, Verweis auf das
  Dokument, der Wortlaut von Wohlgeformtheits- und XML-Schema-Meldungen (der KoSIT-Validator zeigt
  die Texte von Xerces in der Sprache des Systems) und die Form der Schematron-Orte der
  Konfigurationen Peppol BIS und ZUGFeRD (`/Q{namespace}name[1]`, wie die XRechnung-Konfiguration
  sie schreibt). Bis KoSIT seine Peppol-BIS-Konfiguration aktualisiert, weicht auch der Text einer
  fehlgeschlagenen PEPPOL-EN16931-P0112 ab (siehe die Peppol-Ausnahme oben).
- `Report.Accepted` ist die Bewertung des Bericht-Stylesheets. Bei Peppol BIS kann es die Annahme
  eines Dokuments mit nur Warnungen empfehlen, das der Validator ablehnt (siehe oben). Bei einem
  Szenario mit `acceptMatch` folgt das Urteil von `Validate` der Bewertung des
  Standard-Bericht-Stylesheets von KoSIT (`customLevel`, dann Fehler); mit einem eigenen
  Bericht-Stylesheet zählt dort `Report.Accepted`.
- `TLandrixEInvoiceValidator.Validate` liefert das Ergebnis der unteren Ebene; `CreateReport(Result,
  DocumentStream)` nimmt es mit dem Dokument.

## Die Rechnung anzeigen

`TLandrixEInvoiceRenderHtmlWriter` schreibt eine Rechnung als eine HTML-Seite,
`TLandrixEInvoiceRenderMarkdownWriter` als CommonMark-Text (für Protokolle, Tickets, Mails). Beide
zeigen jedes Feld des Modells, leere Gruppen weggelassen, englisch oder deutsch, auf Wunsch mit
den Business Terms (BT-...). Sie nehmen die `TLandrixInvoice` oder das gelesene
`TLandrixEInvoiceDocument` (dann mit den Lesemeldungen).
Fehlt der Rechnung ein Wert, den EN 16931 verlangt (Rechnungsnummer, Name des Verkäufers,
mindestens eine Position oder Umsatzsteueraufschlüsselung, die Steuerkategorie eines Ab- oder
Zuschlags auf Belegebene, ...), steht dort „nicht angegeben“ (HTML-Klasse `missing`), damit eine
unvollständige Rechnung nicht vollständig aussieht; ein gelesenes Factur-X-Dokument wird an seinem
Profil gemessen (MINIMUM und BASIC WL brauchen keine Positionen). Beträge werden nicht markiert:
das Modell unterscheidet 0 nicht von fehlend. Das ist keine Prüfung: die Regeln nennt die
Validierung.

```pascal
uses LandrixEInvoiceReportHtml, LandrixEInvoiceRenderHtml, LandrixEInvoiceRenderMarkdown;

Html := TLandrixEInvoiceRenderHtmlWriter.Create;
try
  Html.Language := eln_German;
  Html.ShowBusinessTerms := True;
  Html.SaveToFile(Doc, 'rechnung.html');     { oder Html.WriteToString(Invoice) }
finally
  Html.Free;
end;
```

Auch die KoSIT-XRechnung-Visualisierung steht zur Verfügung, ausgeführt mit der XSLT-Maschine von
LandrixXML (Modul `visualization` des Installers): Eine UBL-Rechnung, UBL-Gutschrift oder
CII-Rechnung wird zur XR-Form und zu einer HTML-Seite, wie mit Saxon, Byte für Byte.

```pascal
uses LandrixEInvoiceReportHtml, LandrixEInvoiceKositVisualization;

Viz := TLandrixEInvoiceKositVisualizer.Create;
try
  Viz.Folder := 'kosit/xrechnung-visualization/xsl';
  Viz.Language := eln_English;                        { Vorgabe Deutsch }
  Viz.WriteHtml(InvoiceStream, PageStream);           { oder WriteXr, WriteHtmlFromXr }
finally
  Viz.Free;
end;
```

Sie zeigt das XML, wie es ist (auch, was das Modell nicht hält); die Darstellung oben zeigt das
Modell mit jedem Feld und braucht keine Dateien. Ein PDF der Rechnung entsteht nicht (die
Visualisierung erzeugt es mit Apache FOP).

Die Seite der Visualisierung ist aktiver Inhalt: Sie enthält JavaScript (zum Öffnen eines Anhangs)
und Links, deren Ziele aus der Rechnung stammen. Das Stylesheet des festgelegten Stands
(2026-12-03) verlinkt das externe Dokument (BT-124) nur bei `http` und `https` und übergibt dem
Skript nur eine erzeugte Kennung; MIME-Code und Dateiname eines Anhangs stehen in einfachen
Attributen. Der Visualizer filtert seine Ausgabe zusätzlich: Ein Link mit einem anderen Schema als
`http`, `https`, `mailto` oder `ftp` wird zu `#`, und ein Anhang-Link, dessen Skriptaufruf nicht
genau `downloadData('...')` mit einem einfachen Argument ist, bewirkt nichts (mit dem Stylesheet
eines älteren Stands, das Referenz, MIME-Code und Dateiname an das Skript übergibt, bewirken die
Anhang-Links daher nichts: den festgelegten Stand installieren). Bei einer regulären Rechnung
bleibt die Seite unverändert. Zeigen Sie die Seite trotzdem in einem Browser oder Web-View als
fremden Inhalt an: in einer Sandbox oder mit einer Content Security Policy, nicht im Origin der
eigenen Anwendung. Die Darstellung oben schreibt überhaupt kein Skript.

## Polnische KSeF-Rechnungen, FA(3)

Rechnungen aus Polen kommen als FA(3), der Struktur des nationalen Systems KSeF (Wurzelelement `Faktura`). Das ist
ein eigenes Format, weder UBL noch CII; `TLandrixEInvoice` und die Validierung oben nehmen es darum nicht an.
`LandrixEInvoiceKsef` leistet zweierlei, ohne Java: Es prüft die Datei gegen das amtliche XML-Schema und zeigt
sie mit dem amtlichen Stylesheet als HTML-Seite, beides vom polnischen Finanzministerium. Die Seite ist polnisch.
`./addons/ksef/install-ksef.ps1` lädt die Dateien (per SHA-256 festgelegt) nach `addons/ksef/fa3/`, mit `-Target`
anderswohin; die Bibliothek selbst öffnet keine Netzverbindung.

```pascal
uses LandrixEInvoiceDiagnostics, LandrixEInvoiceKsef;

Viewer := TLandrixEInvoiceKsefViewer.Create;
try
  Viewer.Folder := 'ksef/fa3';
  if TLandrixEInvoiceKsefViewer.IsKsefInvoice(InvoiceStream) then
  begin
    if not Viewer.Validate(InvoiceStream, Diagnostics) then
      WriteLn(string(Diagnostics.ToText));
    InvoiceStream.Position := 0;                      { Validate hat bis zum Ende gelesen }
    Viewer.WriteHtml(InvoiceStream, PageStream);
  end;
finally
  Viewer.Free;
end;
```

- Die Meldungen tragen den Code des Schemafehlers (`cvc-...`) in `RuleID`, dazu Pfad, Zeile und Spalte. Eine gültige
  Datei ist nicht zwingend eine angenommene Rechnung: Das Schema prüft die Schreibweise der Beträge, nicht ob sie aufgehen, und ob KSeF die Rechnung
  angenommen hat, steht nicht in der Datei.
- `WriteHtml` prüft nicht: Auch eine ungültige Rechnung wird gezeigt, soweit das Stylesheet es kann. Ein Text mit einem
  in HTML nicht erlaubten Steuerzeichen (U+0080 bis U+009F) löst `ELandrixEInvoiceError` aus.
- Die ältere Struktur FA(2) wird nicht unterstützt (`IsKsefInvoice` liefert False).
- Das festgelegte Stylesheet schreibt kein Skript und höchstens einen festen Link (zur KSeF-Seite des Ministeriums); zeigen Sie
  die Seite trotzdem als fremden Inhalt an.

`tools/ksef/ksef-oracle.py` vergleicht Ergebnis und Fehlerzeilen mit xmllint und die Seite Byte für Byte mit Saxon.
[examples/ShowKsefInvoice](../../examples/ShowKsefInvoice/ShowKsefInvoice.dpr) ist ein vollständiges Programm. FA(3)
in das Rechnungsmodell lesen oder schreiben kann die Bibliothek nicht; bei Bedarf siehe
[Further formats on request](../../README.md#further-formats-on-request).

## Was ausgeliefert werden muss

| Funktion | Braucht zur Laufzeit |
|---|---|
| Lesen, Schreiben, Regelprüfung, Berechnung, PDF-Extraktion, PDF-Prüfung, Berichte, Darstellung | nichts: alles ist ins Programm übersetzt (Codelisten und Regeltabellen sind Pascal-Units); keine DLL, kein MSXML, kein Java, keine Datendateien |
| Dokumentvalidierung mit KoSIT, KoSIT-Prüfbericht | den Ordner von `install-kosit.ps1` (nur die genutzten Module; die Marker `.installed` dürfen fehlen), unter einem Pfad, den das Programm an `LoadConfiguration` übergibt |
| KoSIT-Visualisierung | `xrechnung-visualization/` aus diesem Ordner (Modul `visualization`; das Programm nutzt `xsl/`) |
| Polnische KSeF-Rechnungen | den Ordner `fa3/` von `addons/ksef/install-ksef.ps1` |

Unter Unix nehmen Programme wie üblich `cwstring` in die uses-Liste; die Bibliothek selbst braucht
es nicht.

Lizenzen, die mit einer Anwendung ausgeliefert werden:

- diese Bibliothek unter GPL-3.0-or-later oder der Landrix Software Commercial License (siehe
  [README](../../README.md#license)), mit [THIRD-PARTY-NOTICES.md](../../THIRD-PARTY-NOTICES.md), den
  Texten in [LICENSES/](../../LICENSES/) und den Hinweisen von LandrixXML
  (`external/landrix-xml/THIRD-PARTY-NOTICES.md`);
- wer den KoSIT-Ordner mitliefert, die Bedingungen seines Inhalts, die die kommerzielle Lizenz
  nicht abdeckt: KoSIT-Konfigurationen und XRechnung-Schematron (Apache-2.0, KoSIT), die
  Validierungsartefakte der EN 16931 und die daraus übersetzten Regeldateien (EUPL-1.2, CEN/TC 434;
  siehe `rules/NOTICE.md`), die KoSIT-XRechnung-Visualisierung (Apache-2.0, KoSIT), die ZUGFeRD-Konfiguration (Apache-2.0; ihre Schemas und Schematron
  unter den Bedingungen von FeRD und FNFE-MPE), die EN-16931-Konfiguration (Apache-2.0; die CEN-Artefakte darin
  EUPL-1.2), die Peppol-Schematron (OpenPEPPOL; die Datei
  trägt nur einen Vermerk des CEN, keine Lizenz: vor dem Weitergeben die Bedingungen von OpenPEPPOL
  prüfen), die
  UBL-Schemas (OASIS) und die CII-Schemas (UN/CEFACT);
- Schema und Stylesheet für KSeF (polnisches Finanzministerium): Die Dateien nennen keine Lizenz; vor dem Weitergeben die
  Bedingungen des Herausgebers prüfen oder `install-ksef.ps1` sie bei der Installation laden lassen.
