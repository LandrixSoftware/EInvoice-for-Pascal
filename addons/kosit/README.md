# KoSIT configurations and rule files

What the native KoSIT check of EInvoice-for-Pascal needs: the validator configurations of the KoSIT
(XRechnung, Peppol BIS Billing), of ZUGFeRD / Factur-X and of plain EN 16931, and the rule files of LandrixXML and OpenPEPPOL;
and the KoSIT XRechnung visualization. No Java. How to use them: [docs/validation.md](../../docs/validation.md).

```powershell
./addons/kosit/install-kosit.ps1                          # all: xrechnung, bis, zugferd, en16931, visualization
./addons/kosit/install-kosit.ps1 -Modules xrechnung       # only XRechnung
./addons/kosit/install-kosit.ps1 -Target C:\MyApp\kosit   # into another folder
```

Every file is pinned by URL and SHA-256 in [kosit.json](kosit.json) and verified after the download
(downloads are kept in `download/` next to the script). The installed files are git-ignored; ship the target
folder with an application that runs the check or shows the visualization. A module that is installed is skipped; `-Force` installs it
again, also after files were deleted by hand. Windows PowerShell 5.1 cannot unpack the ZUGFeRD archive below a
long `-Target` path (260 characters with its deepest file); PowerShell 7 can.

Each configuration folder also gets a `landrix-einvoice-config.xml` (its kind and the rule file of each XSLT step,
from `kosit.json`). `TLandrixEInvoiceDocumentValidator.CreateFromKositFolder` reads it, so a program needs one line
and no change when the files are updated. The script writes it on every run into every configuration of the target
folder that is up to date and warns about one of another release: for a folder of an older script, run the script once
more for the modules it holds.

| Module | Installs |
|---|---|
| `xrechnung` | `validator-configuration-xrechnung/` (KoSIT, XRechnung 3.0.2, 2026-08-31); `rules/en16931-ubl.xml`, `en16931-cii.xml`, `xrechnung-ubl.xml`, `xrechnung-cii.xml`, `NOTICE.md` |
| `bis` | `validator-configuration-bis/` (KoSIT, Peppol BIS Billing 3.0.21); `rules/CEN-EN16931-UBL.sch` (EN 16931 rules 1.3.17) and `PEPPOL-EN16931-UBL.sch` of Peppol BIS Billing 3.1.0 (OpenPEPPOL, December 2026), compiled by LandrixXML when the validator loads them |
| `zugferd` | `validator-configuration-zugferd/` (ZUGFeRD 2.6 / Factur-X 1.10, 2027-01-04, with its Schematron sources) |
| `en16931` | `validator-configuration-en16931/` (plain EN 16931 in UBL, CEN 1.3.17, LandrixSoftware, 2026-12-28, with its Schematron source `resources/en16931/1.3.17/schematron/EN16931-UBL-validation-preprocessed.sch`) |
| `visualization` | `xrechnung-visualization/` (KoSIT XRechnung visualization 2026-12-03); its `xsl/` folder is what `LandrixEInvoiceKositVisualization` reads (the PDF stylesheets for Apache FOP are not used) |

The rule files `*.xml` are the EN 16931 and XRechnung Schematron compiled by LandrixXML (the configurations
ship the rules as XSLT, which the native check does not run); the script copies them from the submodule
`external/landrix-xml` or downloads them from the LandrixXML release. `rules/NOTICE.md` names their sources
and licences. The Java tools of the repository's own test scripts are in [addons/java-tools](../java-tools/).

New versions: change the URL and SHA-256 in `kosit.json`, and `ruleFiles` when the steps or files are named differently; a new set of rule files comes with a new LandrixXML
release.
