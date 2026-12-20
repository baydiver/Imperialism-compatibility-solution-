#requires -Version 5.1
<#
.SYNOPSIS
  Startet Imperialism auf einem einzelnen Prozessorkern (hilft alten Spielen gegen Hänger).

.DESCRIPTION
  Das Kit kopiert dieses Skript nach "<Spielordner>\.imperialism-kit\" und legt eine
  Desktop-Verknüpfung darauf an. Ohne -GamePath wird der übergeordnete Ordner verwendet.
#>
param(
    [string]$GamePath,
    [switch]$AlleKerne
)

$ErrorActionPreference = 'Stop'
if (-not $GamePath) { $GamePath = Split-Path -Parent $PSScriptRoot }
$exe = Join-Path $GamePath 'Imperialism.exe'
if (-not (Test-Path -LiteralPath $exe)) {
    Add-Type -AssemblyName PresentationFramework -ErrorAction SilentlyContinue
    [System.Windows.MessageBox]::Show("Imperialism.exe wurde nicht gefunden:`n$exe", 'Imperialism-Kit') | Out-Null
    exit 1
}
$p = Start-Process -FilePath $exe -WorkingDirectory $GamePath -PassThru
if (-not $AlleKerne) {
    Start-Sleep -Milliseconds 300
    try { $p.ProcessorAffinity = [IntPtr]1 } catch { Write-Verbose 'Prozessorzuordnung nicht möglich.' }
}
