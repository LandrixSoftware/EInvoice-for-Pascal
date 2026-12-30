<#
.SYNOPSIS
  Downloads the official files LandrixEInvoiceKsef needs to check and show
  Polish KSeF invoices of the structure FA(3): the XML schema and the HTML
  stylesheet of the Polish Ministry of Finance, with the files both refer to.

.DESCRIPTION
  Reads ksef.json next to this script; every file is pinned by URL and
  SHA-256 and verified after the download. The files go to fa3/ in the
  target folder, unchanged; TLandrixEInvoiceKsefViewer.Folder takes that
  folder. A file that is there with the pinned SHA-256 is not loaded again.
  Runs with Windows PowerShell 5.1 and PowerShell 7 (Windows, Linux, macOS).

.EXAMPLE
  ./addons/ksef/install-ksef.ps1
  ./addons/ksef/install-ksef.ps1 -Target C:\MyApp\ksef
#>
param(
  # folder to install into (default: this script's folder)
  [string]$Target = $PSScriptRoot
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$Manifest = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'ksef.json') | ConvertFrom-Json
$Folder = Join-Path $Target $Manifest.folder
New-Item -ItemType Directory -Force -Path $Folder | Out-Null
$Folder = (Resolve-Path -LiteralPath $Folder).Path

function Get-Sha256([string]$Path) {
  return (Get-FileHash -Algorithm SHA256 -LiteralPath $Path).Hash.ToLower()
}

Write-Host "Installing into $Folder"
foreach ($entry in $Manifest.files) {
  $file = Join-Path $Folder $entry.file
  if ((Test-Path -LiteralPath $file) -and ((Get-Sha256 $file) -eq $entry.sha256)) {
    Write-Host "  $($entry.file): up to date"
    continue
  }
  # under another name until it is verified: an interrupted or changed
  # download never stands in for the pinned file
  $part = "$file.part"
  Invoke-WebRequest -Uri $entry.url -OutFile $part -UseBasicParsing
  $hash = Get-Sha256 $part
  if ($hash -ne $entry.sha256) {
    Remove-Item -Force -LiteralPath $part
    throw "SHA-256 mismatch for $($entry.url)`n  expected $($entry.sha256)`n  got      $hash"
  }
  Move-Item -Force -LiteralPath $part -Destination $file
  Write-Host "  $($entry.file): installed"
}
Write-Host 'Done.'
