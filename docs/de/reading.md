# Lesen

[English](../reading.md)

```pascal
Doc := TLandrixEInvoice.LoadFromFile('invoice.xml');   // XML oder PDF
try
  WriteLn(string(Doc.Invoice.InvoiceNumber));
finally
  Doc.Free;
end;
```

| Methode | Eingabe |
|---|---|
| `LoadFromFile(AFileName)` | Eine Datei: XML oder ein PDF mit eingebetteter Rechnung (am Inhalt erkannt). |
| `LoadFromStream(AStream)` | Ebenso, ab der aktuellen Position des Streams bis zu seinem Ende. |
| `LoadFromUtf8(ABytes)` | XML als UTF-8-Bytes. Nie ein PDF. |
| `LoadFromText(AText)` | XML als dekodierter UTF-16-Text. Nie ein PDF. |

Alle nehmen ein optionales `AOptions: TLandrixEInvoiceOptions = []`. Für das Lesen:

| Option | Wirkung |
|---|---|
| `eio_InvoiceOnly` | Nur `Invoice` behalten; das Syntaxmodell wird nach der Abbildung freigegeben. |
| `eio_CheckOnRead` | Die Regelprüfung der erkannten Spezifikation ausführen und ihre Befunde zu `Diagnostics` hinzufügen (nichts bei unbekanntem BT-24). |
| `eio_NoPdf` | Die Eingabe als XML behandeln; nie nach einem PDF suchen. |

## Das Dokument

`TLandrixEInvoiceDocument` besitzt alles, was es liefert; geben Sie das Dokument frei, nicht
seine Teile.

| Eigenschaft | Inhalt |
|---|---|
| `Invoice` | Die Rechnung als `TLandrixInvoice`. `DetachInvoice` übergibt sie Ihnen. |
| `CII`, `UBLInvoice`, `UBLCreditNote` | Das Syntaxmodell, aus dem gelesen wurde (eines davon; `nil` mit `eio_InvoiceOnly`). Es behält Inhalt, den das semantische Modell nicht hält. |
| `Diagnostics` | Was das Lesen gefunden hat: unbekannte Elemente, Inhalt, den das Modell nicht hält, unbekannte Codes. |
| `Info` | Wurzelelement, Syntax, BT-24 und BT-23 wie gelesen, die Spezifikation, PDF-Angaben. |

Rechnung und Syntaxmodell sind unabhängige Kopien: Eine Änderung an einem ändert das andere
nicht.

## Was das Modell nicht hält

Einige Fälle der Syntaxen haben in `TLandrixInvoice` keinen Platz. Was dabei wegfällt, meldet das Lesen in
`Diagnostics` (Art `edk_NotMapped`); das Syntaxmodell behält es.

| Fall | Was geschieht |
|---|---|
| Mehrere Zahlungsbedingungen (Factur-X EXTENDED) | Die Felder der Zahlungsbedingung halten eine Nettobedingung und bis zu drei Skontostufen, die aus verschiedenen Bedingungen stammen können. Eine weitere Nettobedingung wird gemeldet, außer sie enthält nur ein Fälligkeitsdatum und einen Text und der Rechnung fehlt noch das Fälligkeitsdatum: dann liefert sie dieses (und ihren Text, wenn die Felder keinen haben). Eine vierte Skontostufe wird gemeldet. |
| Karte und Konto oder zwei Konten in einem Zahlungsmittel | Gelesen wird die Gruppe, die der Code des Zahlungsmittels auswählt: die Karte für 48, 54 und 55, das belastete Konto für 49 und 59, das Konto des Zahlungsempfängers für die übrigen Codes. Die anderen werden gemeldet. In CII bleibt ein BIC (BT-86) neben einer Lastschrift erhalten; in UBL gehört er zum gemeldeten Konto des Zahlungsempfängers. |
| Ein zweites, abweichendes Lastschriftmandat (BT-89) | EN 16931 erlaubt eines je Rechnung; das erste wird gelesen, ein weiteres gemeldet. |
| Eine weitere Kennung von Verkäufer oder Käufer | Je eine Kennung und eine globale Kennung; weitere werden gemeldet. |

Zwei Fälle werden ohne Meldung vereinheitlicht; der Wert bleibt, nur das Element ändert sich:

- Ein CII-`ram:ID` mit `schemeID` beim Zahlungsempfänger oder beim Lieferort wird als Kennung mit Schema gelesen und
  als `ram:GlobalID` zurückgeschrieben.
- Das Konto des Zahlungsempfängers (BT-84) ist ein Feld, `FinancialAccount`, für `ram:IBANID` und `ram:ProprietaryID`.
  CII schreibt `ram:IBANID`, wenn der Wert die Form einer IBAN hat, sonst `ram:ProprietaryID`.

## Welche Spezifikation

Die Spezifikation entscheidet BT-24 (`cbc:CustomizationID`,
`ram:GuidelineSpecifiedDocumentContextParameter/ram:ID`), nie der Inhalt. `Info.SpecFound` ist
True, wenn die Bibliothek die Kennung kennt; `Info.Spec` ist dann der Eintrag. Eine unbekannte
Kennung (z. B. XRechnung 2.x) wird trotzdem gelesen, mit einer Warnung, und `Info.SpecFound` ist
False. Reines EN 16931 (`urn:cen.eu:en16931:2017`) wird in UBL als reines EN 16931 (`est_EN16931`)
erkannt und in CII als Factur-X EN 16931, dessen Kennung es ist. Die ZUGFeRD-Kennungen `urn:zugferd.de:2p0:...`, die Factur-X
annimmt, werden erkannt.

## Peppol-Umschlag (SBDH)

Eine Rechnung in einem `StandardBusinessDocument` (dem Umschlag des Peppol-Netzes) wird gelesen wie die Rechnung
allein, UBL und CII. `Info.RootName` und die Pfade in `Diagnostics` sind die der Rechnung; Zeile und Spalte zählen in
der Datei. Der Kopf (Absender, Empfänger, Prozess) wird übersprungen, nicht geprüft und nicht gemeldet.

Auch die Dokumentvalidierung nimmt die Rechnung aus dem Umschlag ([Validieren](validation.md)).

## Fehler

Eine Ausnahme gibt es nur, wenn kein Dokument entsteht:

| Ausnahme | Ursache |
|---|---|
| `ELandrixEInvoiceFormatError` | Kein wohlgeformtes XML (mit `Line`, `Column`, `Offset`), keine Rechnungswurzel, ZUGFeRD 1.0. |
| `ELandrixEInvoicePdfError` | Ein PDF ohne eingebettete Rechnung oder eines, das nicht gelesen werden kann. |

Eine fehlende Datei löst die übliche Dateiausnahme der RTL aus.

## Kodierung

`LoadFromFile` und `LoadFromStream` folgen der Kodierungsangabe des XML (UTF-8, UTF-16,
ISO-8859-1 und andere). `LoadFromUtf8` und `LoadFromText` beachten sie nicht: Die Bytes sind
UTF-8, der Text ist bereits dekodiert.

Unter Delphi 6 bis 2007 gehört ein `AnsiString` mit UTF-8-Bytes in `LoadFromUtf8`. An
`LoadFromText` übergeben, wird er über die System-Codepage umgewandelt, und Nicht-ASCII-Zeichen
werden ohne Meldung verfälscht.

## PDF

ZUGFeRD- und Factur-X-PDFs tragen die Rechnung als eingebettete Datei. `LoadFromFile` und
`LoadFromStream` erkennen ein PDF am Inhalt und lesen die eingebettete Rechnung;
`Info.Source` ist `eso_Pdf`, `Info.PdfAttachmentName` der Name der eingebetteten Datei und
`Info.Pdf` die Angaben der Extraktion. Alle eingebetteten Dateien (auch Anhänge der Rechnung)
liefert `TLandrixEInvoicePdfExtractor` in der Unit `LandrixEInvoicePdf`; eine Datei, deren Stream
sich nicht dekodieren lässt oder die eine Grenze überschreitet, fehlt dann, gezählt in
`Info.Pdf.SkippedAttachments`; `Info.Pdf.Warning` nennt die erste (eine Grenze beim Gang durch
die Dateispezifikationen gibt eine Warnung ohne Zählung).

Ein PDF wird an `%PDF-` ganz am Anfang der Daten erkannt, wie `TLandrixEInvoicePdfExtractor.IsPdfStream`
es meldet. Eine Datei mit Bytes vor dem Kopf wird als XML gelesen und löst `ELandrixEInvoiceFormatError` aus;
die Dokumentvalidierung ([Validieren](validation.md)) erkennt eine solche Datei als PDF und meldet LX-PDF-13,
wenn höchstens 1.024 Bytes vor dem Kopf stehen und die Daten nicht wie XML anfangen (`<` nach optionaler
Bytereihenfolge-Markierung und Leerraum).
Eine spätere Nebenversion kann `LoadFromFile` und `LoadFromStream` auch solche Dateien lesen lassen;
`IsPdfFile` und `IsPdfStream` sehen weiterhin nur auf die ersten Bytes.
