<#
.SYNOPSIS
  Installs what the native KoSIT check of EInvoice-for-Pascal needs: the
  validator configurations and the rule files, and the XRechnung
  visualization. No Java.

.DESCRIPTION
  Reads kosit.json next to this script; every file is pinned by URL and
  SHA-256 and verified after the download (downloads are kept in
  download/ as a cache). Modules:

    xrechnung  KoSIT configuration XRechnung 3.0.2 (2026-08-31) and the
               LandrixXML rule files en16931-ubl/-cii.xml and
               xrechnung-ubl/-cii.xml
    bis        KoSIT configuration Peppol BIS Billing 3.0.21 and the rule
               files CEN-EN16931-UBL.sch and PEPPOL-EN16931-UBL.sch of
               Peppol BIS Billing 3.1.0 (OpenPEPPOL, December 2026)
    zugferd    ZUGFeRD 2.6 / Factur-X 1.10 configuration (2027-01-04);
               it ships its own Schematron sources
    en16931    configuration for plain EN 16931 in UBL (CEN 1.3.17,
               LandrixSoftware, 2026-12-28); it ships its own Schematron
               source
    visualization
               KoSIT XRechnung visualization (2026-12-03) for
               LandrixEInvoiceKositVisualization; its xsl/ folder is used

  Without -Modules all five are installed. The target folder then holds
  validator-configuration-xrechnung/, validator-configuration-bis/,
  validator-configuration-zugferd/, validator-configuration-en16931/,
  xrechnung-visualization/ and rules/;
  each configuration folder also gets landrix-einvoice-config.xml, which
  tells the library its kind and rule files;
  ship that folder with an application that runs the check or shows the
  visualization (see docs/validation.md). The LandrixXML
  rule files are copied from the submodule external/landrix-xml when it is
  checked out, else downloaded from the LandrixXML release. Downloads are
  kept in download/ next to this script, not in the target folder.

  A module is skipped when it is installed with the same archive (marker
  .installed in its folder); -Force reinstalls, also after files were
  deleted by hand. Runs with Windows PowerShell 5.1 and PowerShell 7
  (Windows, Linux, macOS); Windows PowerShell 5.1 cannot unpack below a
  long -Target path (260 characters with the deepest file).

.EXAMPLE
  ./addons/kosit/install-kosit.ps1
  ./addons/kosit/install-kosit.ps1 -Modules xrechnung,zugferd,visualization
  ./addons/kosit/install-kosit.ps1 -Target C:\MyApp\kosit
#>
param(
  [string[]]$Modules = @('xrechnung', 'bis', 'zugferd', 'en16931', 'visualization'),
  # folder to install into (default: this script's folder)
  [string]$Target = $PSScriptRoot,
  [switch]$Force
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

Add-Type -AssemblyName System.IO.Compression.FileSystem
$Here = $PSScriptRoot
$Repo = Split-Path -Parent (Split-Path -Parent $Here)
$Manifest = Get-Content -Raw -LiteralPath (Join-Path $Here 'kosit.json') | ConvertFrom-Json
$Modules = @(($Modules -join ',').Split(',') | ForEach-Object { $_.Trim().ToLower() } | Where-Object { $_ -ne '' })
$Known = @('xrechnung', 'bis', 'zugferd', 'en16931', 'visualization')
if ($Modules.Count -eq 0) { throw "No module given ($($Known -join ', '))" }
foreach ($m in $Modules) {
  if ($Known -notcontains $m) { throw "Unknown module '$m' ($($Known -join ', '))" }
}
New-Item -ItemType Directory -Force -Path $Target | Out-Null
$Target = (Resolve-Path -LiteralPath $Target).Path
$Cache = Join-Path $Here 'download'
New-Item -ItemType Directory -Force -Path $Cache | Out-Null

function Get-Sha256([string]$Path) {
  return (Get-FileHash -Algorithm SHA256 -LiteralPath $Path).Hash.ToLower()
}

# Downloads $Url to $File unless it is there with $Sha256; fails on a mismatch.
function Get-Verified([string]$Url, [string]$File, [string]$Sha256) {
  if ((Test-Path -LiteralPath $File) -and ((Get-Sha256 $File) -eq $Sha256)) { return }
  Write-Host "  downloading $Url"
  Invoke-WebRequest -Uri $Url -OutFile $File -UseBasicParsing
  $hash = Get-Sha256 $File
  if ($hash -ne $Sha256) {
    Remove-Item -Force -LiteralPath $File
    throw "SHA-256 mismatch for $Url`n  expected $Sha256`n  got      $hash"
  }
}

# Describes the configuration for the library
# (TLandrixEInvoiceDocumentValidator.CreateFromKositFolder): its kind and the
# rule file of each Schematron step; written on every run for every
# configuration in the target folder, also one of a module not asked for,
# unless that one is of another release than kosit.json (its steps may differ).
function Write-Description($Entry) {
  if ($Entry.PSObject.Properties.Name -notcontains 'ruleFiles') { return }
  $scenarios = Join-Path (Join-Path $Target $Entry.dir) 'scenarios.xml'
  if (-not (Test-Path -LiteralPath $scenarios)) { return }
  $marker = Join-Path (Join-Path $Target $Entry.dir) '.installed'
  if (-not (Test-Path -LiteralPath $marker) -or ("$(Get-Content -Raw -LiteralPath $marker)".Trim() -ne $Entry.sha256)) {
    Write-Warning "$($Entry.dir) is of another release; update it with -Modules $($Entry.module)"
    return
  }
  $lines = @('<?xml version="1.0" encoding="UTF-8"?>',
    '<!-- written by install-kosit.ps1, do not edit -->',
    "<kositConfiguration format=`"1`" kind=`"$($Entry.kind)`">")
  foreach ($rule in $Entry.ruleFiles.PSObject.Properties) {
    $step = [Security.SecurityElement]::Escape($rule.Name)
    $file = [Security.SecurityElement]::Escape($rule.Value)
    $lines += "  <ruleFile step=`"$step`" file=`"$file`"/>"
  }
  $lines += '</kositConfiguration>'
  $path = Join-Path (Join-Path $Target $Entry.dir) 'landrix-einvoice-config.xml'
  [IO.File]::WriteAllText($path, ($lines -join "`n") + "`n", (New-Object Text.UTF8Encoding $false))
}

function Install-Configuration($Entry) {
  $dir = Join-Path $Target $Entry.dir
  $marker = Join-Path $dir '.installed'
  if (-not $Force -and (Test-Path -LiteralPath $marker) -and ("$(Get-Content -Raw -LiteralPath $marker)".Trim() -eq $Entry.sha256)) {
    Write-Host "  $($Entry.dir): up to date"
    return
  }
  $zip = Join-Path $Cache $Entry.file
  Get-Verified $Entry.url $zip $Entry.sha256
  if (Test-Path -LiteralPath $dir) { Remove-Item -Recurse -Force -LiteralPath $dir }
  New-Item -ItemType Directory -Force -Path $dir | Out-Null
  # .NET instead of Expand-Archive, which takes -DestinationPath as a wildcard in 5.1
  [System.IO.Compression.ZipFile]::ExtractToDirectory($zip, $dir)
  # the file that shows the archive unpacked as expected
  $check = 'scenarios.xml'
  if ($Entry.PSObject.Properties.Name -contains 'check') { $check = $Entry.check }
  if (-not (Test-Path -LiteralPath (Join-Path $dir $check))) { throw "$($Entry.file): no $check" }
  Set-Content -NoNewline -LiteralPath $marker -Value $Entry.sha256
  Write-Host "  $($Entry.dir): installed"
}

function Install-Rule($Entry) {
  $rules = Join-Path $Target 'rules'
  New-Item -ItemType Directory -Force -Path $rules | Out-Null
  $dest = Join-Path $rules $Entry.file
  if (-not $Force -and (Test-Path -LiteralPath $dest) -and ((Get-Sha256 $dest) -eq $Entry.sha256)) {
    Write-Host "  rules/$($Entry.file): up to date"
    return
  }
  if ($Entry.PSObject.Properties.Name -contains 'landrixxml') {
    $local = Join-Path (Join-Path $Repo $Manifest.landrixxml.submodule) $Entry.landrixxml
    if ((Test-Path -LiteralPath $local) -and ((Get-Sha256 $local) -eq $Entry.sha256)) {
      Copy-Item -LiteralPath $local $dest -Force
    } else {
      Get-Verified ($Manifest.landrixxml.url + $Entry.landrixxml) $dest $Entry.sha256
    }
  } else {
    Get-Verified $Entry.url $dest $Entry.sha256
  }
  Write-Host "  rules/$($Entry.file): installed"
}

Write-Host "Installing into $Target"
foreach ($entry in $Manifest.configurations) {
  if ($Modules -contains $entry.module) { Install-Configuration $entry }
  Write-Description $entry
}
foreach ($entry in $Manifest.rules) {
  $needed = $false
  foreach ($m in $entry.modules) { if ($Modules -contains $m) { $needed = $true } }
  if ($needed) { Install-Rule $entry }
}
Write-Host 'Done.'
