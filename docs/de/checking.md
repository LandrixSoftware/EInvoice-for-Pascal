# Prüfen

[English](../checking.md)

```pascal
Errors := TLandrixEInvoice.Check(Invoice, Target, [], Diagnostics);
```

`Check` führt die Prüfungen von `SaveTo*` aus, ohne zu schreiben, und liefert die Anzahl der
Fehler, bei denen `SaveTo*` verweigern würde. Überladungen gibt es für die drei Syntaxmodelle.

## Was geprüft wird

- Die Geschäftsregeln des Ziels: EN 16931 (BR-...), die Rechenregeln (BR-CO-10 bis
  BR-CO-17), die Regeln der Steuerkategorien (BR-S-..., BR-Z-..., BR-E-..., BR-AE-...,
  BR-IC-..., BR-G-..., BR-O-..., BR-AF-... und BR-AG-... bzw. BR-IG-... und BR-IP-..., BR-B-01, BR-B-02, BR-CO-03, BR-CO-04,
  BR-CO-09, BR-CO-18), die übrigen BR-CO-Regeln (Gründe, Verkäuferkennung,
  Zahlungsbedingungen), XRechnung (BR-DE-...), Peppol (PEPPOL-EN16931-...), die
  Codelistenregeln von XRechnung, Peppol und reinem EN 16931 (BR-CL-...), die Regeln von Factur-X EXTENDED
  (BR-FXEXT-...), Regeln der Factur-X-1.10-Spezifikation, die kein Schematron prüft
  (BASIC bis EXTENDED: BR-FX-02, eine Basismenge BT-149 braucht die Einheit der Menge BT-130;
  BR-FX-07, Information: eine Basismenge, durch die geteilt wird, ist größer als null;
  BR-FX-DE-04, eine Warnung bei Verkäufer und Käufer in Deutschland: jede Position einer Rechnung,
  die keine Anzahlungsrechnung 386 ist, hat das Lieferdatum BT-72, den Rechnungszeitraum BG-14
  oder einen Positionszeitraum BG-26, und ohne BT-72 mindestens das Lieferland BT-80; für alle
  Profile, als Warnungen bei Verkäufer und Käufer in Deutschland, wobei ein fehlendes Käuferland
  als Deutschland gilt, weil MINIMUM es nicht enthält: BR-FX-DE-05, MINIMUM und BASIC WL verwenden
  den Typcode 751, und BR-FX-DE-06, BASIC bis EXTENDED verwenden ihn nicht), die
  Syntaxregeln zu mehreren Zahlungsanweisungen (CII-SR-467, CII-SR-468,
  UBL-SR-47, UBL-SR-54, UBL-SR-55; der UBL-Writer schreibt BT-82 einmal, UBL-SR-46 hält daher
  immer), MIME-Code und Dateiname eines angehängten Dokuments in UBL (UBL-DT-06, UBL-DT-07),
  BR-DEC-15 (CII), BR-TMP-2, BR-DEX-14 und die Codelisten der Extension (BR-DEX-01,
  BR-DEX-04 bis BR-DEX-08) (XRechnung). Jeder Verstoß ist ein Eintrag der Art
  `edk_RuleViolation` mit der Regelkennung in `RuleID`.
- Kennungen und Prüfungen folgen dem Regelstand des Ziels (`Spec.RuleSet`), so wie seine offizielle
  Konfiguration sie meldet: XRechnung nutzt CEN 1.3.16 (IGIC und IPSI: BR-AF-..., BR-AG-...), Peppol BIS 3.1.0
  und reine EN 16931 (`est_EN16931`, die Konfiguration LandrixSoftware/validator-configuration-en16931)
  CEN 1.3.17 (BR-IG-..., BR-IP-...; seiner Liste für BR-CO-09 fehlt
  das griechische Präfix EL, eine USt-IdNr. mit EL verletzt die Regel dort), Factur-X 1.10 einen
  eigenen Regelstand (BR-IG-..., BR-IP-..., BR-FXEXT-IG-01,
  BR-FXEXT-IP-01; BR-CO-25 ab BASIC WL als Warnung; BR-50 und BR-61 auch ganz ohne Konto).
  `CheckRule` mit einer Kennung eines anderen Regelstands liefert True (gilt nicht).
- Für Factur-X die Codeprüfungen des Factur-X-Schematrons (FX-SCH-A-..., BR-FXEXT-27) auf dem
  CII-Syntaxmodell, wie es geschrieben wird, auch für ein CII-Modell, das Sie `Check` oder
  `SaveTo*` direkt übergeben, und ebenso seine Kardinalitätsprüfungen (FX-SCH-A-..., BR-FXEXT-13
  und BR-FXEXT-14), ab BASIC dazu BR-FX-01 und BR-FX-02 der Spezifikation für das, was nur das
  CII-Modell halten kann: angewandter Brutto- und Nettopreis und effektiver Nettopreis einer
  Position haben alle oder keiner eine Basismenge, dieselbe mit derselben Einheit
  (`LandrixEInvoiceCheckCIIPrices`; das Rechnungsmodell hält eine Basismenge, eine Rechnung, die Sie
  schreiben, verletzt sie also nie). Für XRechnung CII ebenso die Zählregeln unter den CII-Syntaxregeln von
  EN 16931 (CII-SR-...).
- Alles, was die Abbildung meldet: Inhalt, den das Ziel oder sein Factur-X-Profil nicht
  aufnehmen kann (`edk_NotAllowed`), fehlender Pflichtinhalt (`edk_MissingElement`), Werte,
  die sich nicht umwandeln lassen.

Regeln, die die Writer beim Abbilden einer `TLandrixInvoice` immer einhalten (das Modell kann
nicht aufnehmen, was sie verbieten, oder der Writer leitet den Wert ab), haben keine Zeile;
`Check` und `eio_CheckOnRead` melden sie daher nicht. Der Kopf von
`source/LandrixEInvoiceCheck.pas` nennt sie (die Peppol-Regeln der Kopf von
`source/LandrixEInvoiceCheckPeppol.pas`). Einige solcher Regeln behalten eine Zeile, weil das
Modell Daten halten kann, die der Writer verwerfen würde (etwa BR-CO-03). Ein Syntaxmodell, das
Sie selbst füllen und direkt prüfen, deckt diese Zusage nicht ab. Für ein fremdes Dokument prüft der
Validator sie an der Datei selbst.

Die Regelprüfung sagt voraus, was der KoSIT-Validator für das geschriebene Dokument melden
würde. Sie ersetzt den Validator nicht: Schema- und Schematron-Prüfung der offiziellen
Konfiguration bleiben der Maßstab, und die Bibliothek führt sie ebenfalls aus, ohne Java
([Validieren](validation.md)). Noch nicht geprüft werden unter anderem die Stellenregeln
BR-DEC außer BR-DEC-15, die das geschriebene Dokument immer einhält (die Writer schreiben Beträge mit zwei
Nachkommastellen), ein gelesenes Dokument aber verletzen kann; dort urteilt der Validator. Die Formatregeln
BR-DE-17, BR-DE-19, BR-DE-20 (IBAN-Prüfsumme), BR-DE-27, BR-DE-28 und BR-51 werden geprüft; bis
auf BR-51 in CII sind alle Warnungen.

Die PEPPOL-EN16931-Regeln, die auch das XRechnung-Schematron enthält, gelten für XRechnung und
Peppol: R003 (nur Peppol), R005, R010, R020, R040 bis R042, R046, R053 bis R055, R061, R110,
R111, R120, R121 und R130. Sie vergleichen Beträge, Preise und Mengen exakt so, wie sie
geschrieben werden, mit der Toleranz des Schematrons (0,02; XRechnung 0,5 für die
Rechnungswährung HUF) und seiner Division des Preises durch die Basismenge (18 Nachkommastellen,
halb abwärts gerundet, wie der Saxon-Prozessor des Validators rechnet). R120 (Positionsnettobetrag) ist in
XRechnung eine Warnung und in Peppol ein Fehler. Nicht jede Regel kann an dem scheitern, was die
Bibliothek schreibt: ein Prozentsatz, Grundbetrag, Bruttopreis oder eine Basismenge von 0 wird
nicht geschrieben, und das Modell hält eine Steuersumme je Währung.

Für Peppol werden auch die Regeln geprüft, die nur das Peppol-Schematron 3.1.0 enthält: die
übrigen PEPPOL-EN16931-Regeln (Bemerkungen, Profil, Typcodes, Befreiungsgrund-Codes, die
Peppol-Codelisten), PEPPOL-COMMON-R040 bis R062 (Formate und Prüfziffern von Kennungen je Schema,
z. B. GLN sowie norwegische, dänische, belgische, italienische, schwedische, australische und
luxemburgische Nummern) und die nationalen Regeln von Deutschland (DE-R-...), Dänemark,
Griechenland, Island, Italien, den Niederlanden, Norwegen, der Slowakei und Schweden. Eine nationale Regel gilt, wenn die
Länderbedingung des Schematrons für das geschriebene Dokument zutrifft (das Präfix der USt-IdNr.
oder das Land der Anschrift von Verkäufer und Käufer). Regeln, die der UBL-Writer immer erfüllt
(etwa das Datumsformat oder die Spezifikationskennung), brauchen keine Prüfung. Von den
Kardinalitätsregeln von 3.1.0 (PEPPOL-EN16931-R141 bis R276, ein Element genau einmal) werden die
43 geprüft, die der Writer verletzen kann: eine Partei, Anschrift, Steuerkategorie, Position, ein
Zahlungsempfänger oder Steuervertreter ohne ein verlangtes Element, ein Verweis auf eine
vorausgegangene Rechnung ohne Nummer und Datum, eine Rechnung ohne Rechnungsart oder Währung. Die Regeln für
Gutschriften (R141 bis R208) gelten für die Art 381, die als `ubl:CreditNote` geschrieben wird,
die Regeln für Rechnungen (R210 bis R276) für jede andere Art. Maßstab sind die
OpenPEPPOL-Unit-Tests des Release (`tools/rulecheck/peppol-oracle.py`); von den
Kardinalitätsregeln decken sie nur zwei ab, die der Writer immer erfüllt, daher vergleicht
`peppol-oracle.py --written` die mit Zeile an geschriebenen Dateien mit dem KoSIT-Validator.

Die Codelistenregeln BR-CL-01 bis BR-CL-26 verwenden die Listen der Validatoren. Die von
XRechnung 3.0.2 (CEN 1.3.16) sind etwas älter als die Codelisten der Bibliothek: die Währung STD
gilt, STN nicht, CII nimmt das Land AN an und SS nicht, die EAS-Codes 0219 und 0220 gelten und
9960 nicht, die neuesten ICD-Codes (0249 bis 0251) und die spanischen Befreiungsgrund-Codes
(VATEX-ES-...) fehlen, und in UBL fehlen die 18 neuesten Betreffcodes für Bemerkungen. Die von
Peppol BIS 3.1.0 und reiner EN 16931 (CEN 1.3.17) sind die Listen der Bibliothek. Beide nehmen die Steuerkategorie B an.
Codes werden nach dem Entfernen umgebender Leerzeichen mit Unterscheidung von Groß- und
Kleinschreibung verglichen, der Befreiungsgrund-Code (BR-CL-22) in Großbuchstaben und der
MIME-Code (BR-CL-24) genau so, wie er geschrieben wird. XRechnung meldet BR-CL-21 und BR-CL-23 als Warnungen und, wenn die
Rechnung mit der XRechnung-Extension geschrieben wird, statt BR-CL-10, 11, 21, 24, 25 und 26 die Regeln
BR-DEX-04, 05, 06, 01, 07 und 08 (dieselben Prüfungen, die Extension-Codes XR01 bis XR03 und der MIME-Code
application/xml erlaubt; KoSIT führt diese BR-CL-Befunde im Bericht auf der Stufe Information).
UBL schreibt die Rechnungsart 381 als `ubl:CreditNote` und jeden anderen Code als
`ubl:Invoice`; ein Code der Gutschriftenliste wie 261 verletzt deshalb in UBL BR-CL-01.

Die Factur-X-Codeprüfungen haben je Profil eine eigene Kennung (für die Rechnungsart
FX-SCH-A-000555 in EN 16931, FX-SCH-A-000635 in EXTENDED). Jede vergleicht den Wert, wie er
geschrieben wird, unverändert und mit Unterscheidung von Groß- und Kleinschreibung mit der
Codeliste ihres Profils; ein leeres Element wird nicht geschrieben und nicht geprüft. Wie im
Schematron gelten manche nur in einem Zusammenhang: der Grundcode eines Nachlasses oder
Zuschlags (Kennzeichen `false` oder `true`), das Schema, der MIME-Code, die Art oder das
Datumsformat eines Referenzdokuments mit Art 130, 50 oder 916, die Währung eines Steuerbetrags,
die der Rechnungs- oder Steuerwährung entspricht (eine Währung, die beides ist, zählt nur für die
Rechnungswährung, weil das Schematron die erste passende Regel anwendet).
BR-FXEXT-27 (EXTENDED) nimmt die Liste für den Typcode eines Produktmerkmals aus seinem
`@listID`: FACTUR-X, UNTDID 6313, 6063, 7143 oder 7405; ohne `@listID` ein FACTUR-X- oder
6313-Code. Wie das Schematron übergeht sie Leerraum an beiden Enden; Leerraum im Wert und ein
leerer Wert (ein Element, das nur wegen seiner Attribute geschrieben wird) scheitern. Ein
unbekannter `@listID` verletzt zusätzlich FX-SCH-A-002413. Das CII-Modell unterscheidet ein leeres
Attribut oder Element nicht von einem fehlenden: in einem gelesenen Dokument zählt ein leeres
`listID=""` als kein `@listID`, und ein leeres `<ram:TypeCode/>` ohne Attribute wird nicht geprüft
(der Writer schreibt beides nicht). Die Abbildung aus
`TLandrixInvoice` schreibt keinen solchen Typcode.
(Die interne Unit `LandrixEInvoiceCIICodeRules` hält die Tabelle; ihr
`LandrixEInvoiceCheckCIICodeRule` prüft eine einzelne Kennung.)

Die Factur-X-Kardinalitätsprüfungen (höchstens, genau oder mindestens n Vorkommen eines
Kindelements, ein Pflichtattribut; BR-FXEXT-13 und BR-FXEXT-14: höchstens ein Brutto- und ein
Nettopreis ohne Typcode in EXTENDED) zählen, was der CII-Writer schreibt: einen Text, der nicht
leer ist, einen Wert mit Inhalt oder Attribut, ein Objekt, das nicht leer ist, jeden
Listeneintrag. Eine Kennung gehört zu jedem Profil, dessen Schematron sie enthält. 163 der 559
können am Syntaxmodell nie scheitern, weil es das Element höchstens einmal hält, die
Kontextbedingung es voraussetzt oder es das einzige Kind eines optionalen Objekts ist, das nur mit
ihm geschrieben wird; die übrigen 396 werden geprüft, mit den Bedingungen des Schematrons (Nachlass oder Zuschlag, Dokumentart,
Steuernummernschema VA oder FC, ein Steuerbetrag in Rechnungs- oder Steuerwährung). Eine
Obergrenze ist ein `edk_RuleViolation` wie `occurs 2 times with ram:ID/@schemeID 'VA'; Factur-X
EN16931 allows at most 1`. Ein fehlendes Element oder Attribut meldet meist schon der Writer
(`edk_MissingElement`, aus der Factur-X-Feldtabelle): der Eintrag des Writers für dieses Element
erhält dann die Kennung des Asserts in `RuleID`, die Prüfung fügt dafür keinen zweiten Eintrag an
(die Abbildung aus `TLandrixInvoice` kann das Quellfeld noch selbst melden). Wo der Writer nichts meldet
(vier Untergrenzen, die die Feldtabelle nicht kennt, etwa FX-SCH-A-000408 in MINIMUM, und beim
Lesen mit `eio_CheckOnRead`), ist die Untergrenze ein eigenes `edk_RuleViolation`. Mehrere
Obergrenzen von BASIC und EN 16931 wiederholen, was schon das Schema des Profils verbietet (zum
Beispiel zwei Nettopreise); der Validator meldet dort stattdessen einen Schemafehler. (Die
interne Unit `LandrixEInvoiceCIICardinalityRules` hält die Tabelle;
`LandrixEInvoiceCheckCIICardinalityRule` prüft eine einzelne Kennung.)

Für XRechnung CII (Regelstand CEN 1.3.16) enthält dieselbe Tabelle die Zählregeln unter den
CII-Syntaxregeln des EN-16931-Schematrons: seine 52 `count()`-Asserts außer CII-SR-462, CII-SR-467,
CII-SR-468 und CII-SR-470, die Werte vergleichen (CII-SR-467 und CII-SR-468 sind Regeln der
Regelprüfung oben). 19 der 48 können am Syntaxmodell scheitern: höchstens ein Kontakt des Verkäufers
und des Käufers (CII-SR-455, CII-SR-456), eine Zahlungsbedingung und eine Beschreibung in allen
zusammen (CII-SR-452, CII-SR-453), ein Steuerzeitpunkt in allen Steueraufschlüsselungen zusammen
(CII-SR-461), eine Ausschreibung (Typcode 50, CII-SR-457) und ein Rechnungsobjekt (130, CII-SR-458)
unter den referenzierten Dokumenten im Kopf, ein Rechnungsobjekt je Position (CII-SR-474), ein Name
und ein angehängtes Objekt in allen Dokumenten der Art 916 zusammen (CII-SR-475, CII-SR-476: eine
Rechnung mit zwei Anhängen, die beide eine Beschreibung oder eine Datei haben, wird als Information
gemeldet), genau ein Typcode des Dokuments (CII-SR-014), eine Spezifikationskennung (CII-SR-010), ein
Nettopreisbetrag (CII-SR-439, CII-SR-441), genau ein Steuerelement (`ram:ApplicableTradeTax`) je
Position (CII-SR-454), Beschreibung und Wert je Produkteigenschaft (CII-SR-069, CII-SR-072) und
höchstens eine Bemerkung je Position (CII-SR-039, CII-SR-040). Sie enthält auch CII-SR-465 und
CII-SR-466: Die Kontakte des Verkäufers (des Käufers) dürfen nicht einen Personen- und einen
Abteilungsnamen haben, auch nicht in verschiedenen Kontakten (die Abbildung aus `TLandrixInvoice`
schreibt die Abteilung nur ohne Personennamen, daher kann nur ein selbst befülltes oder aus XML
gelesenes Syntaxmodell sie verletzen). Die übrigen betreffen Elemente, die das Modell höchstens einmal
hält oder nicht kennt. Wie im Schematron vergleichen CII-SR-457 und CII-SR-458 den Typcode wie
geschrieben, CII-SR-474 bis CII-SR-476 mit zusammengefasstem Leerraum. Die Schwere ist die, die die
XRechnung-Konfiguration der KoSIT den Regeln gibt: fatale sind Fehler, ebenso CII-SR-452, CII-SR-453,
CII-SR-454, CII-SR-465 und CII-SR-466, die das Schematron als Warnung kennzeichnet; CII-SR-475 und
CII-SR-476 sind Informationen (`eds_Info`), die übrigen Warnungen `eds_Warning`. In den
Factur-X-Profilen behalten die Regeln die Schwere des Schematrons. Nur ein Fehler übernimmt den
Eintrag des Writers, nie eine Regel, die über einen Pfad aus zwei Elementen zählt. Eine
Positionsvereinbarung oder ein anderer Kontext, den der Writer nicht schreibt (weil er leer ist), wird
nicht geprüft, denn das Schematron hat dort keinen Kontext. Die Factur-X-Schematrons enthalten acht
der Regeln (CII-SR-465, CII-SR-466, CII-SR-469, CII-SR-472 bis CII-SR-476), die dort je Profil gelten
(CII-SR-465 und CII-SR-466 in BASIC WL, BASIC und EN16931 als Fehler; CII-SR-465, CII-SR-466 und
CII-SR-474 bis CII-SR-476 können am Modell scheitern). Die übrigen 428 CII-SR-Asserts des
EN-16931-Schematrons werden hier nicht geprüft: 426 Warnungen, davon 422 `not(...)`-Asserts (421, dass
ein Element nicht vorkommen soll, CII-SR-186 zu einem Attribut), und die fatalen CII-SR-046 (eine
globale Kennung braucht eine Schema-Kennung) und CII-SR-463 (ein Nachlass oder Zuschlag braucht seinen
Indikator). Der Validator meldet sie.

Die Regeln beurteilen die Rechnung so, wie sie geschrieben würde. Ein Steuersatz, den die
Rechnung nicht setzt, ist 0 und wird als 0 geschrieben; Positionen, Nachlässe und Zuschläge
der Kategorie O werden ohne Satz geschrieben.

## Schwere

Jeder Eintrag hat eine `Severity`: `eds_Error`, `eds_Warning` oder `eds_Info`. Fehler sind das,
worauf `SaveTo*` verweigert. Mit `eio_Strict` zählen auch Inhalt, den das Ziel nicht erlaubt,
und Abgeratenes als Fehler.

```pascal
for I := 0 to Integer(D.Count) - 1 do
  if D[I].Severity = eds_Error then
    WriteLn(string(D[I].RuleID), ' ', string(D[I].Message));
```

Jeder Verstoß gegen eine Regel auf dem Rechnungsmodell nennt in `Terms` die Geschäftsbegriffe,
um die es in der Regel geht (z. B. `BT-106, BT-131`); die Factur-X-Code-Asserts behalten den
Elementpfad in `Path`. Die Rechenregeln sagen zusätzlich, was sie erwartet und gefunden haben:
BR-CO-10 bis BR-CO-17, BR-FXEXT-CO-10 bis BR-FXEXT-CO-13, BR-FXEXT-CO-15, BR-FXEXT-CO-16,
BR-DEX-09, die Bemessungsgrundlagen und Steuerbeträge der Steuerkategorie-Regeln (BR-S-08, BR-S-09,
BR-E-08, BR-E-09 und so fort für jede Kategorie) und PEPPOL-EN16931-R040, R046, R110, R111 und R120
setzen `Expected` und `Found` (Dezimalzahlen mit `.`, Datumswerte als `JJJJ-MM-TT`; `Found` wie
geschrieben, `Expected` wie die Regel ihn berechnet, unter Umständen mit mehr Nachkommastellen; bei
R110 ist `Expected` der Beginn des Rechnungszeitraums, vor dem der Beginn des Positionszeitraums
nicht liegen darf, bei R111 das Ende des Rechnungszeitraums, nach dem das Ende des Positionszeitraums
nicht liegen darf), `Calculation` (wie der erwartete Wert zustande kam, englisch; der
Wortlaut kann sich ändern) und
`Path`, den Modellpfad der ersten falschen Stelle, z. B. `InvoiceLines[0].LineAmount` oder
`TaxAmountSubtotals[1].TaxAmount` (Indizes ab 0). R041, R042, R121, R130, die Regeln zum
Befreiungsgrund BR-xx-10 und BR-FX-DE-04 bis BR-FX-DE-06 setzen nur den Pfad. Findet BR-S-08 in UBL
keine Position, keinen Nachlass und keinen Zuschlag der Dokumentebene mit Kategorie und Satz der
Aufschlüsselung, oder BR-xx-08 einer anderen Kategorie in UBL überhaupt keine Rechnungsposition,
erklärt die Regel das in `Calculation` und lässt `Expected` und `Found` leer. BR-CO-17 vergleicht Beträge ohne Vorzeichen, wie die offizielle Regel, und zeigt
sie so (außer bei einem Satz, der auf 0 rundet: dann muss der Steuerbetrag selbst auf 0 runden). BR-xx-09 der
Kategorien mit Satz (S, in UBL auch L (IGIC) und M (IPSI)) vergleicht ebenfalls Beträge ohne Vorzeichen, ohne diese Ausnahme. Eine Regel, die mehrere Stellen beurteilt, meldet die erste. Schreibt das Ziel
Unterpositionen flach, entfällt ein Pfad in die Positionen, weil er nicht zu Ihrer Rechnung
passen würde. Die übrigen Regeln lassen diese Felder vorerst leer. Lesen und Schreiben nutzen
`Path` weiterhin für den Elementpfad.

```pascal
for I := 0 to Integer(D.Count) - 1 do
  if D[I].Expected <> '' then
    WriteLn(string(D[I].RuleID), ' bei ', string(D[I].Path), ': erwartet ', string(D[I].Expected),
      ', gefunden ', string(D[I].Found), ' (', string(D[I].Calculation), ')');
```

`D.ToText` liefert alle Einträge, einen je Zeile, mit den Begriffen nach dem Pfad und erwartetem
und gefundenem Wert nach dem Text. Einen Eintrag mit allen Feldern kopiert `AddCopy`.

## Eine gelesene Rechnung prüfen

`eio_CheckOnRead` prüft beim Lesen die Geschäftsregeln der erkannten Spezifikation; die
Verstöße landen in `Doc.Diagnostics`. Oder `Check` mit `Doc.Info.Spec.Target` aufrufen, wie
[examples/CheckInvoice](../../examples/CheckInvoice/CheckInvoice.dpr) es tut. Die Regeln beurteilen
die Rechnung so, wie diese Bibliothek sie für die Spezifikation schreibt: Unterpositionen, die sie
dort nicht verschachtelt (z. B. `cac:SubInvoiceLine` in einer Peppol-Datei), werden flach geprüft,
siehe [Schreiben](writing.md).

## Regelkennungen

Regelkennungen sind stabil. Regeln dieser Bibliothek, die die Standards nicht haben, beginnen
mit `LX-` (z. B. LX-CC-04); [Regeln dieser Bibliothek](rules.md) führt sie auf und sagt, wie sie
stabil bleiben.
