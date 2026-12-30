# Files for Polish KSeF invoices, FA(3)

`LandrixEInvoiceKsef` checks a KSeF invoice of the structure FA(3) against the official XML schema and shows it with
the official HTML stylesheet. Both are published by the Polish Ministry of Finance in the central repository of
electronic document templates (crd.gov.pl) and are not part of this repository. How to use them:
[docs/validation.md](../../docs/validation.md#polish-ksef-invoices-fa3).

```powershell
./addons/ksef/install-ksef.ps1                         # into addons/ksef/fa3/
./addons/ksef/install-ksef.ps1 -Target C:\MyApp\ksef   # into C:\MyApp\ksef\fa3\
```

Every file is pinned by URL and SHA-256 in [ksef.json](ksef.json) and stays unchanged. The files are git-ignored.

| File | What it is |
|---|---|
| `schemat.xsd` | the FA(3) schema |
| `StrukturyDanych_v10-0E.xsd`, `ElementarneTypyDanych_v10-0E.xsd`, `KodyKrajow_v10-0E.xsd` | the type definitions it imports; the last one also gives the stylesheet the names of the countries |
| `styl.xsl` | the stylesheet that makes the HTML page (Polish) |
| `WspolneSzablonyWizualizacji_v12-0E.xsl` | the templates it imports |

They refer to each other by `http://crd.gov.pl/...` addresses. The library maps these addresses to the files of the
folder and never opens a network connection.

The files name no licence. Check the terms of their publisher before you ship them with an application, or run the
script at the customer's site.
