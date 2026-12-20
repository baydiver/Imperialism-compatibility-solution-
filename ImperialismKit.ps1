#requires -Version 5.1
<#
.SYNOPSIS
  Imperialism-Kit: macht das Original-"Imperialism" (1997) unter Windows 10 und 11 spielbar.

.DESCRIPTION
  Ohne Parameter öffnet sich ein Menü. Alle Aktionen lassen sich auch direkt aufrufen, z. B.:

    .\ImperialismKit.ps1 -Aktion Diagnose
    .\ImperialismKit.ps1 -Aktion Empfohlen -Spielordner "C:\GOG Games\Imperialism"
    .\ImperialismKit.ps1 -Aktion CncDdraw -Profil Fenster
    .\ImperialismKit.ps1 -Aktion Paket -Paket "C:\Downloads\shim.zip"
    .\ImperialismKit.ps1 -Aktion Installer -Installer D:\
    .\ImperialismKit.ps1 -Aktion Rueckgaengig

  Jede Änderung wird im Spielordner unter ".imperialism-kit" protokolliert und kann
  mit "-Aktion Rueckgaengig" vollständig zurückgenommen werden.
#>
[CmdletBinding()]
param(
    [ValidateSet('Menue', 'Diagnose', 'Empfohlen', 'CncDdraw', 'Paket', 'WinmmAus', 'Kompatibilitaet', 'DirectPlay', 'Installer', 'Starten', 'Rueckgaengig')]
    [string]$Aktion = 'Menue',
    [string]$Spielordner,
    [string]$Paket,
    [string]$Profil,
    [string]$Installer,
    [switch]$Ja
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'src\ImperialismKit.psm1') -Force -DisableNameChecking

$LinkCompat = 'https://github.com/warthurton/imperialism-compat/releases'
$LinkImpSave = 'https://github.com/asvitkine/impsave/releases'

function Confirm-Kit([string]$Frage) {
    if ($Ja) { return $true }
    $a = Read-Host "$Frage [j/N]"
    return ($a -match '^(j|ja|y|yes)$')
}

function Select-GameFolder {
    if ($Spielordner) { return (Resolve-GameFolder $Spielordner) }
    $found = @(Find-ImperialismInstall)
    if ($found.Count -eq 1) {
        Write-Host "Gefunden: $($found[0])" -ForegroundColor Green
        return $found[0]
    }
    if ($found.Count -gt 1) {
        Write-Host 'Mehrere Installationen gefunden:'
        for ($i = 0; $i -lt $found.Count; $i++) { Write-Host ("  {0}) {1}" -f ($i + 1), $found[$i]) }
        $n = Read-Host 'Nummer wählen'
        if ($n -match '^\d+$' -and [int]$n -ge 1 -and [int]$n -le $found.Count) { return $found[[int]$n - 1] }
    }
    Write-Host 'Imperialism wurde nicht automatisch gefunden.' -ForegroundColor Yellow
    while ($true) {
        $p = Read-Host 'Pfad zum Spielordner (mit Imperialism.exe) eingeben oder Enter für Ordnerauswahl'
        if (-not $p) {
            try {
                Add-Type -AssemblyName System.Windows.Forms
                $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
                $dlg.Description = 'Ordner mit Imperialism.exe auswählen'
                if ($dlg.ShowDialog() -eq 'OK') { $p = $dlg.SelectedPath }
            } catch {
                Write-Host 'Ordnerauswahl nicht verfügbar – bitte Pfad eintippen.' -ForegroundColor Yellow
            }
        }
        if ($p) {
            try { return (Resolve-GameFolder $p.Trim('"')) } catch { Write-Host $_.Exception.Message -ForegroundColor Red }
        }
    }
}

function Select-File([string]$Titel, [string]$Filter = 'ZIP-Archiv (*.zip)|*.zip|Alle Dateien (*.*)|*.*') {
    $p = Read-Host "$Titel (Pfad eingeben oder Enter für Dateiauswahl)"
    if (-not $p) {
        try {
            Add-Type -AssemblyName System.Windows.Forms
            $dlg = New-Object System.Windows.Forms.OpenFileDialog
            $dlg.Title = $Titel
            $dlg.Filter = $Filter
            if ($dlg.ShowDialog() -eq 'OK') { $p = $dlg.FileName }
        } catch {
            Write-Host 'Dateiauswahl nicht verfügbar.' -ForegroundColor Yellow
        }
    }
    return $p.Trim('"')
}

function Show-Diagnose([string]$Game) {
    $d = Get-ImperialismDiagnosis -GamePath $Game
    $text = Format-ImperialismDiagnosis $d
    foreach ($f in $d.Findings) {
        $color = switch ($f.Stufe) { 'ok' { 'Green' } 'warnung' { 'Yellow' } 'tipp' { 'Cyan' } default { 'Gray' } }
        Write-Host ("{0,-15} {1}" -f $f.Thema, $f.Text) -ForegroundColor $color
    }
    try {
        $file = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Imperialism-Diagnose.txt'
        Set-Content -LiteralPath $file -Value $text -Encoding UTF8
        Write-Host "`nBericht gespeichert: $file" -ForegroundColor Green
    } catch {
        Write-Verbose 'Bericht konnte nicht gespeichert werden.'
    }
}

function Invoke-KitAktion([string]$Name, [string]$Game) {
    switch ($Name) {
        'Diagnose' { Show-Diagnose $Game }
        'Empfohlen' {
            Set-ImperialismCompatProfile -GamePath $Game -Profil 'Standard'
            New-ImperialismShortcut -GamePath $Game -LauncherSource (Join-Path $PSScriptRoot 'Start-Imperialism.ps1')
            $pe = Get-PeInfo (Join-Path $Game 'Imperialism.exe')
            if ($pe.Imports -contains 'ddraw.dll') { Write-Host 'Empfehlung: zusätzlich cnc-ddraw installieren (Menüpunkt 3).' -ForegroundColor Cyan }
            if ($pe.Imports -contains 'msvfw32.dll') { Write-Host "Empfehlung: Display-Shim von imperialism-compat installieren (Menüpunkt 4, Download: $LinkCompat)." -ForegroundColor Cyan }
            Write-Host 'Starte das Spiel ab jetzt über die Desktop-Verknüpfung "Imperialism (Kit)".' -ForegroundColor Green
        }
        'CncDdraw' {
            $p = $Profil
            if (-not $p) {
                Write-Host '  1) Vollbild (randlos, Seitenverhältnis bleibt)  2) Fenster (1280x960, skalierbar)  3) Original (640x480 exklusiv)'
                $p = @{ '1' = 'Vollbild'; '2' = 'Fenster'; '3' = 'Original' }[(Read-Host 'Profil')]
                if (-not $p) { $p = 'Vollbild' }
            }
            $pe = Get-PeInfo (Join-Path $Game 'Imperialism.exe')
            $force = $false
            if ($pe.Imports -notcontains 'ddraw.dll') {
                Write-Host 'Achtung: Imperialism.exe lädt keine ddraw.dll. cnc-ddraw wird dann vermutlich nichts bewirken.' -ForegroundColor Yellow
                if (-not (Confirm-Kit 'Trotzdem installieren?')) { return }
                $force = $true
            }
            $zip = $Paket
            if (-not $zip -and -not (Confirm-Kit 'Neueste cnc-ddraw-Version von GitHub (FunkyFr3sh/cnc-ddraw) herunterladen?')) {
                $zip = Select-File 'cnc-ddraw.zip auswählen'
            }
            Install-CncDdraw -GamePath $Game -ZipPath $zip -Profil $p -Force:$force
        }
        'Paket' {
            $zip = $Paket
            if (-not $zip) {
                Write-Host "Passende Pakete für Imperialism (Display- oder Musik-Shim): $LinkCompat"
                $zip = Select-File 'Paket (ZIP) auswählen'
            }
            if (-not $zip) { return }
            Install-CompatPackage -GamePath $Game -Source $zip | Out-Null
        }
        'WinmmAus' {
            if (Confirm-Kit 'winmm.dll deaktivieren? (stabiler, aber ohne Musik – jederzeit rückgängig)') { Disable-GogWinmm -GamePath $Game }
        }
        'Kompatibilitaet' {
            $p = $Profil
            if (-not $p) {
                Write-Host '  1) Standard (Windows 95, DPI, ohne Vollbildoptimierung)  2) Farben (+ 256 Farben)  3) Klassisch640 (+ 640x480)  4) Keine'
                $p = @{ '1' = 'Standard'; '2' = 'Farben'; '3' = 'Klassisch640'; '4' = 'Keine' }[(Read-Host 'Profil')]
                if (-not $p) { $p = 'Standard' }
            }
            Set-ImperialismCompatProfile -GamePath $Game -Profil $p
        }
        'DirectPlay' {
            if (Confirm-Kit 'Windows-Funktion DirectPlay aktivieren (Administratorrechte)?') { Enable-DirectPlay }
        }
        'Starten' { Start-Imperialism -GamePath $Game -SingleCpu | Out-Null }
        'Rueckgaengig' {
            if (Confirm-Kit 'Wirklich alle Änderungen des Kits rückgängig machen?') { Undo-ImperialismKit -GamePath $Game }
        }
        default { throw "Unbekannte Aktion $Name" }
    }
}

function Invoke-InstallerHilfe {
    $path = $Installer
    if (-not $path) {
        $drives = @()
        try { $drives = @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=5' | ForEach-Object { $_.DeviceID + '\' }) } catch { $drives = @() }
        if ($drives) { Write-Host "CD/DVD-Laufwerke (auch eingebundene ISO-Abbilder): $($drives -join ', ')" }
        $path = Read-Host 'Laufwerk oder Ordner der Imperialism-CD (z. B. D:\)'
    }
    if (-not $path) { return }
    $result = @(Test-ImperialismInstaller -Path $path.Trim('"'))
    if (-not $result) { Write-Host 'Kein Installationsprogramm gefunden.' -ForegroundColor Yellow; return }
    $result | Format-List | Out-String | Write-Host
    $starter = $result | Where-Object { $_.Format -like 'PE32 *' } | Select-Object -First 1
    if ($starter -and (Confirm-Kit "$($starter.Datei) im Kompatibilitätsmodus Windows 95 starten?")) {
        Start-ImperialismInstaller -InstallerPath $starter.Datei
    }
}

function Show-Menue {
    $game = $null
    while ($true) {
        Clear-Host
        Write-Host '=== Imperialism-Kit für Windows 10/11 ===' -ForegroundColor Cyan
        if ($game) { Write-Host "Spielordner: $game" } else { Write-Host 'Spielordner: (noch nicht gewählt)' }
        Write-Host ''
        Write-Host ' 1  Diagnose anzeigen (Bericht landet auf dem Desktop)'
        Write-Host ' 2  Empfohlene Einstellungen (Kompatibilitätsmodus + Desktop-Verknüpfung)'
        Write-Host ' 3  DirectDraw-Ersatz cnc-ddraw installieren'
        Write-Host ' 4  Kompatibilitätspaket aus ZIP installieren (z. B. Display-/Musik-Shim)'
        Write-Host ' 5  winmm.dll deaktivieren (bei Abstürzen der GOG-Version; ohne Musik)'
        Write-Host ' 6  Kompatibilitätsmodus wählen (Standard / 256 Farben / 640x480 / keiner)'
        Write-Host ' 7  DirectPlay aktivieren (Mehrspieler, Administratorrechte)'
        Write-Host ' 8  Original-CD prüfen und Installer starten'
        Write-Host ' 9  Spiel starten (ein Prozessorkern)'
        Write-Host ' 0  Alle Änderungen rückgängig machen'
        Write-Host ' A  Anderen Spielordner wählen'
        Write-Host ' Q  Beenden'
        Write-Host ''
        Write-Host "Bekannte Absturzfehler des Spiels selbst: Community-Patches mit ImpSave ($LinkImpSave)" -ForegroundColor DarkGray
        $choice = (Read-Host 'Auswahl').Trim().ToUpperInvariant()
        if ($choice -eq 'Q') { return }
        try {
            if ($choice -eq '8') { Invoke-InstallerHilfe }
            elseif ($choice -eq 'A') { $script:Spielordner = $null; $game = Select-GameFolder }
            else {
                $map = @{ '1' = 'Diagnose'; '2' = 'Empfohlen'; '3' = 'CncDdraw'; '4' = 'Paket'; '5' = 'WinmmAus'; '6' = 'Kompatibilitaet'; '7' = 'DirectPlay'; '9' = 'Starten'; '0' = 'Rueckgaengig' }
                if (-not $map.ContainsKey($choice)) { continue }
                if ($map[$choice] -ne 'DirectPlay' -and -not $game) { $game = Select-GameFolder }
                Invoke-KitAktion $map[$choice] $game
            }
        } catch {
            Write-Host "Fehler: $($_.Exception.Message)" -ForegroundColor Red
        }
        Read-Host "`nWeiter mit Enter" | Out-Null
    }
}

if ($Aktion -eq 'Menue') {
    Show-Menue
} elseif ($Aktion -eq 'Installer') {
    Invoke-InstallerHilfe
} elseif ($Aktion -eq 'DirectPlay') {
    Invoke-KitAktion 'DirectPlay' $null
} else {
    Invoke-KitAktion $Aktion (Select-GameFolder)
}
