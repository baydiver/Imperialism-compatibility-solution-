#requires -Version 5.1
<#
  Imperialism-Kit – Kompatibilitätswerkzeuge für das Original-"Imperialism" (1997)
  unter Windows 10 und Windows 11.

  Grundsätze:
  - Es werden keine Spieldateien mitgeliefert oder verändert (Imperialism.exe bleibt unangetastet).
  - Jede Änderung (Dateien, Registry, Verknüpfungen) wird im Spielordner unter
    ".imperialism-kit" protokolliert und lässt sich mit Undo-ImperialismKit rückgängig machen.
  - Läuft mit Windows PowerShell 5.1 (in Windows enthalten) und PowerShell 7.
#>

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$script:KitDirName = '.imperialism-kit'
$script:GameExeName = 'Imperialism.exe'
$script:LayersKey = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers'

# Kompatibilitätsprofile (Windows-"Layer", wie sie auch der Reiter "Kompatibilität" setzt)
$script:CompatProfiles = [ordered]@{
    'Standard'     = @('WIN95', 'HIGHDPIAWARE', 'DISABLEDXMAXIMIZEDWINDOWEDMODE')
    'Farben'       = @('WIN95', 'HIGHDPIAWARE', 'DISABLEDXMAXIMIZEDWINDOWEDMODE', '256COLOR')
    'Klassisch640' = @('WIN95', 'HIGHDPIAWARE', 'DISABLEDXMAXIMIZEDWINDOWEDMODE', '256COLOR', '640X480')
    'Keine'        = @()
}

# Einstellungen für den DirectDraw-Ersatz cnc-ddraw (Abschnitt [ddraw] in ddraw.ini)
$script:CncProfiles = [ordered]@{
    # Randloses Vollbild, Seitenverhältnis bleibt erhalten
    'Vollbild' = [ordered]@{ fullscreen = 'true'; windowed = 'true'; maintas = 'true'; adjmouse = 'true'; border = 'false'; singlecpu = 'true' }
    # Skalierbares Fenster mit doppelter Größe (1280x960)
    'Fenster'  = [ordered]@{ fullscreen = 'false'; windowed = 'true'; width = '1280'; height = '960'; maintas = 'true'; adjmouse = 'true'; border = 'true'; resizable = 'true'; singlecpu = 'true' }
    # Exklusiver Vollbildmodus in der Originalauflösung
    'Original' = [ordered]@{ fullscreen = 'false'; windowed = 'false'; width = '0'; height = '0'; singlecpu = 'true' }
}

# Bekannte DLL-Namen und was sie für Imperialism bedeuten
$script:InterestingImports = [ordered]@{
    'ddraw.dll'   = 'DirectDraw (Grafik)'
    'msvfw32.dll' = 'Video for Windows / DrawDib (Grafik)'
    'wing32.dll'  = 'WinG (Grafik)'
    'winmm.dll'   = 'Windows-Multimedia (Musik, CD-Audio, Zeitgeber)'
    'dsound.dll'  = 'DirectSound (Klang)'
    'dplayx.dll'  = 'DirectPlay (Mehrspieler)'
    'dplay.dll'   = 'DirectPlay 1 (Mehrspieler)'
    'wsock32.dll' = 'Winsock (Netzwerk)'
    'smackw32.dll' = 'Smacker (Videos)'
}

# ---------------------------------------------------------------------------
# Allgemeine Hilfsfunktionen
# ---------------------------------------------------------------------------

function Test-KitIsWindows {
    if ($PSVersionTable.PSEdition -eq 'Desktop') { return $true }
    return [bool](Get-Variable -Name IsWindows -ValueOnly -ErrorAction SilentlyContinue)
}

function Write-KitInfo([string]$Text) { Write-Host $Text }
function Write-KitOk([string]$Text) { Write-Host "  [OK]   $Text" -ForegroundColor Green }
function Write-KitWarn([string]$Text) { Write-Host "  [!]    $Text" -ForegroundColor Yellow }
function Write-KitBad([string]$Text) { Write-Host "  [X]    $Text" -ForegroundColor Red }

function Resolve-GameFolder {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$GamePath)
    $full = [System.IO.Path]::GetFullPath($GamePath)
    if (Test-Path -LiteralPath $full -PathType Leaf) { $full = Split-Path -Parent $full }
    $exe = Join-Path $full $script:GameExeName
    if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) {
        throw "Im Ordner '$full' wurde keine $($script:GameExeName) gefunden."
    }
    return $full
}

# ---------------------------------------------------------------------------
# Analyse von Programmdateien (PE/NE-Format)
# ---------------------------------------------------------------------------

function Read-AsciiZ([byte[]]$Bytes, [int]$Offset) {
    $end = $Offset
    while ($end -lt $Bytes.Length -and $Bytes[$end] -ne 0) { $end++ }
    return [System.Text.Encoding]::ASCII.GetString($Bytes, $Offset, $end - $Offset)
}

function Get-PeInfo {
    <#
      .SYNOPSIS
      Liest Format (16/32/64 Bit) und importierte DLLs einer Windows-Programmdatei.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)

    $bytes = [System.IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $Path).ProviderPath)
    $info = [pscustomobject]@{
        Path    = $Path
        Format  = 'Unbekannt'
        Is64Bit = $false
        Machine = $null
        Imports = @()
    }
    if ($bytes.Length -lt 64 -or $bytes[0] -ne 0x4D -or $bytes[1] -ne 0x5A) { return $info }  # 'MZ'
    $info.Format = 'MZ (DOS)'
    $lfanew = [BitConverter]::ToInt32($bytes, 0x3C)
    if ($lfanew -le 0 -or $lfanew + 2 -gt $bytes.Length) { return $info }
    if ($bytes[$lfanew] -eq 0x4E -and $bytes[$lfanew + 1] -eq 0x45) {  # 'NE'
        $info.Format = 'NE (16 Bit)'
        return $info
    }
    if ($lfanew + 24 -gt $bytes.Length -or
        $bytes[$lfanew] -ne 0x50 -or $bytes[$lfanew + 1] -ne 0x45 -or $bytes[$lfanew + 2] -ne 0 -or $bytes[$lfanew + 3] -ne 0) {
        return $info
    }
    $coff = $lfanew + 4
    $info.Machine = '0x{0:X4}' -f [BitConverter]::ToUInt16($bytes, $coff)
    $sectionCount = [BitConverter]::ToUInt16($bytes, $coff + 2)
    $optSize = [BitConverter]::ToUInt16($bytes, $coff + 16)
    $opt = $coff + 20
    $magic = [BitConverter]::ToUInt16($bytes, $opt)
    if ($magic -eq 0x20B) {
        $info.Format = 'PE32+ (64 Bit)'
        $info.Is64Bit = $true
        $dirBase = $opt + 112
    } elseif ($magic -eq 0x10B) {
        $info.Format = 'PE32 (32 Bit)'
        $dirBase = $opt + 96
    } else {
        $info.Format = 'PE (unbekannt)'
        return $info
    }
    $importRva = [BitConverter]::ToUInt32($bytes, $dirBase + 8)
    if ($importRva -eq 0) { return $info }

    $sections = @()
    $secBase = $opt + $optSize
    for ($i = 0; $i -lt $sectionCount; $i++) {
        $s = $secBase + $i * 40
        if ($s + 40 -gt $bytes.Length) { break }
        $sections += [pscustomobject]@{
            VirtualSize    = [BitConverter]::ToUInt32($bytes, $s + 8)
            VirtualAddress = [BitConverter]::ToUInt32($bytes, $s + 12)
            RawSize        = [BitConverter]::ToUInt32($bytes, $s + 16)
            RawPointer     = [BitConverter]::ToUInt32($bytes, $s + 20)
        }
    }
    $toOffset = {
        param([uint32]$rva)
        foreach ($sec in $sections) {
            $size = [Math]::Max($sec.VirtualSize, $sec.RawSize)
            if ($rva -ge $sec.VirtualAddress -and $rva -lt $sec.VirtualAddress + $size) {
                return [int64]($rva - $sec.VirtualAddress + $sec.RawPointer)
            }
        }
        return [int64]-1
    }

    $imports = New-Object System.Collections.Generic.List[string]
    $desc = & $toOffset $importRva
    for ($n = 0; $desc -ge 0 -and $desc + 20 -le $bytes.Length -and $n -lt 512; $n++) {
        $nameRva = [BitConverter]::ToUInt32($bytes, [int]$desc + 12)
        $firstThunk = [BitConverter]::ToUInt32($bytes, [int]$desc + 16)
        if ($nameRva -eq 0 -and $firstThunk -eq 0) { break }
        $nameOff = & $toOffset $nameRva
        if ($nameOff -ge 0 -and $nameOff -lt $bytes.Length) {
            $imports.Add((Read-AsciiZ $bytes ([int]$nameOff)).ToLowerInvariant())
        }
        $desc += 20
    }
    $info.Imports = @($imports | Select-Object -Unique)
    return $info
}

function Get-FileDescription {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)
    try {
        $v = [System.Diagnostics.FileVersionInfo]::GetVersionInfo((Resolve-Path -LiteralPath $Path).ProviderPath)
        $parts = @($v.ProductName, $v.FileDescription, $v.OriginalFilename, $v.CompanyName, $v.FileVersion) |
            Where-Object { $_ -and $_.Trim() } | Select-Object -Unique
        if ($parts) { return ($parts -join ' · ') }
    } catch {
        Write-Verbose "Keine Versionsinfo für $Path"
    }
    return 'ohne Versionsangaben'
}

# ---------------------------------------------------------------------------
# INI-Dateien
# ---------------------------------------------------------------------------

function Get-IniValue {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$Section, [Parameter(Mandatory)][string]$Key)
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    $current = $null
    foreach ($line in [System.IO.File]::ReadAllLines($Path)) {
        $t = $line.Trim()
        if ($t -match '^\[(.+)\]$') { $current = $Matches[1].Trim(); continue }
        if ($current -ne $null -and $current -ieq $Section -and $t -match '^([^;#=][^=]*)=(.*)$') {
            if ($Matches[1].Trim() -ieq $Key) { return $Matches[2].Trim() }
        }
    }
    return $null
}

function Set-IniValue {
    <#
      .SYNOPSIS
      Setzt einen Wert in einer INI-Datei und lässt Kommentare und alle übrigen Zeilen unverändert.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Section,
        [Parameter(Mandatory)][string]$Key,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Value
    )
    $lines = New-Object System.Collections.Generic.List[string]
    if (Test-Path -LiteralPath $Path) { $lines.AddRange([string[]][System.IO.File]::ReadAllLines($Path)) }
    $inSection = $false
    $sectionFound = $false
    $lastLineOfSection = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $t = $lines[$i].Trim()
        if ($t -match '^\[(.+)\]$') {
            $inSection = ($Matches[1].Trim() -ieq $Section)
            if ($inSection) { $sectionFound = $true; $lastLineOfSection = $i }
            continue
        }
        if (-not $inSection) { continue }
        if ($t -ne '') { $lastLineOfSection = $i }
        if ($t -match '^([^;#=][^=]*)=(.*)$' -and $Matches[1].Trim() -ieq $Key) {
            $lines[$i] = "$Key=$Value"
            if ($PSCmdlet.ShouldProcess($Path, "$Section/$Key=$Value")) {
                [System.IO.File]::WriteAllLines($Path, $lines.ToArray())
            }
            return
        }
    }
    if ($sectionFound) {
        $lines.Insert($lastLineOfSection + 1, "$Key=$Value")
    } else {
        if ($lines.Count -gt 0 -and $lines[$lines.Count - 1].Trim() -ne '') { $lines.Add('') }
        $lines.Add("[$Section]")
        $lines.Add("$Key=$Value")
    }
    if ($PSCmdlet.ShouldProcess($Path, "$Section/$Key=$Value")) {
        [System.IO.File]::WriteAllLines($Path, $lines.ToArray())
    }
}

# ---------------------------------------------------------------------------
# Protokoll aller Änderungen (für das Rückgängigmachen)
# ---------------------------------------------------------------------------

function Get-KitDir([string]$GameFolder) { return (Join-Path $GameFolder $script:KitDirName) }

function Get-KitState {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$GameFolder)
    $file = Join-Path (Get-KitDir $GameFolder) 'state.json'
    if (-not (Test-Path -LiteralPath $file)) {
        return [pscustomobject]@{ version = 1; actions = @() }
    }
    $state = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json
    $state.actions = @($state.actions)
    return $state
}

function Save-KitState {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$GameFolder, [Parameter(Mandatory)]$State)
    $dir = Get-KitDir $GameFolder
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
    $json = ConvertTo-Json -InputObject $State -Depth 6
    [System.IO.File]::WriteAllText((Join-Path $dir 'state.json'), $json, (New-Object System.Text.UTF8Encoding($false)))
}

function Add-KitAction {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$GameFolder, [Parameter(Mandatory)][hashtable]$Action)
    $state = Get-KitState $GameFolder
    $Action['time'] = (Get-Date).ToString('s')
    $state.actions = @($state.actions) + @([pscustomobject]$Action)
    Save-KitState -GameFolder $GameFolder -State $state
}

function Copy-KitFile {
    <#
      .SYNOPSIS
      Kopiert eine Datei in den Spielordner. Eine vorhandene Datei wird vorher gesichert.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][string]$GameFolder, [Parameter(Mandatory)][string]$Source, [Parameter(Mandatory)][string]$RelativeTarget)
    $target = Join-Path $GameFolder $RelativeTarget
    if ([System.IO.Path]::GetFileName($target) -ieq $script:GameExeName) {
        throw 'Imperialism.exe wird vom Kit niemals überschrieben.'
    }
    if (-not $PSCmdlet.ShouldProcess($target, 'Datei kopieren')) { return }
    $parent = Split-Path -Parent $target
    if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    if (Test-Path -LiteralPath $target) {
        $backupDir = Join-Path (Get-KitDir $GameFolder) 'backup'
        if (-not (Test-Path -LiteralPath $backupDir)) { New-Item -ItemType Directory -Path $backupDir -Force | Out-Null }
        $backup = Join-Path $backupDir ('{0:yyyyMMdd-HHmmss-fff}_{1}' -f (Get-Date), ($RelativeTarget -replace '[\\/:]', '_'))
        Copy-Item -LiteralPath $target -Destination $backup -Force
        Copy-Item -LiteralPath $Source -Destination $target -Force
        Add-KitAction -GameFolder $GameFolder -Action @{ type = 'file-replaced'; path = $RelativeTarget; backup = $backup }
    } else {
        Copy-Item -LiteralPath $Source -Destination $target -Force
        Add-KitAction -GameFolder $GameFolder -Action @{ type = 'file-added'; path = $RelativeTarget }
    }
}

function Rename-KitFile {
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][string]$GameFolder, [Parameter(Mandatory)][string]$From, [Parameter(Mandatory)][string]$To)
    $src = Join-Path $GameFolder $From
    $dst = Join-Path $GameFolder $To
    if (-not (Test-Path -LiteralPath $src)) { throw "$From ist nicht vorhanden." }
    if (Test-Path -LiteralPath $dst) { throw "$To ist bereits vorhanden." }
    if ($PSCmdlet.ShouldProcess($src, "Umbenennen in $To")) {
        Move-Item -LiteralPath $src -Destination $dst
        Add-KitAction -GameFolder $GameFolder -Action @{ type = 'file-renamed'; from = $From; to = $To }
    }
}

function Undo-ImperialismKit {
    <#
      .SYNOPSIS
      Macht alle vom Kit vorgenommenen Änderungen in umgekehrter Reihenfolge rückgängig.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][string]$GamePath)
    $game = Resolve-GameFolder $GamePath
    $state = Get-KitState $game
    $actions = @($state.actions)
    if ($actions.Count -eq 0) {
        Write-KitInfo 'Es gibt keine Änderungen des Kits, die rückgängig gemacht werden müssten.'
        return
    }
    [array]::Reverse($actions)
    foreach ($a in $actions) {
        switch ($a.type) {
            'file-added' {
                $p = Join-Path $game $a.path
                if ((Test-Path -LiteralPath $p) -and $PSCmdlet.ShouldProcess($p, 'Entfernen')) { Remove-Item -LiteralPath $p -Recurse -Force }
                Write-KitOk "entfernt: $($a.path)"
            }
            'file-replaced' {
                $p = Join-Path $game $a.path
                if ((Test-Path -LiteralPath $a.backup) -and $PSCmdlet.ShouldProcess($p, 'Original wiederherstellen')) {
                    Copy-Item -LiteralPath $a.backup -Destination $p -Force
                    Write-KitOk "wiederhergestellt: $($a.path)"
                } else {
                    Write-KitWarn "Sicherung fehlt für $($a.path)"
                }
            }
            'file-renamed' {
                $from = Join-Path $game $a.from
                $to = Join-Path $game $a.to
                if ((Test-Path -LiteralPath $to) -and -not (Test-Path -LiteralPath $from) -and $PSCmdlet.ShouldProcess($to, "Zurück in $($a.from)")) {
                    Move-Item -LiteralPath $to -Destination $from
                    Write-KitOk "zurückbenannt: $($a.to) -> $($a.from)"
                }
            }
            'registry-layer' {
                if (Test-KitIsWindows) {
                    if ($PSCmdlet.ShouldProcess($a.exe, 'Kompatibilitätseinstellung zurücksetzen')) {
                        Set-RegistryLayerValue -ExePath $a.exe -Value $a.previous
                    }
                    Write-KitOk 'Kompatibilitätsmodus zurückgesetzt'
                }
            }
            'shortcut' {
                if ((Test-Path -LiteralPath $a.path) -and $PSCmdlet.ShouldProcess($a.path, 'Verknüpfung entfernen')) {
                    Remove-Item -LiteralPath $a.path -Force
                }
                Write-KitOk 'Verknüpfung entfernt'
            }
            default { Write-KitWarn "Unbekannter Eintrag im Protokoll: $($a.type)" }
        }
    }
    $kitDir = Get-KitDir $game
    if ($PSCmdlet.ShouldProcess($kitDir, 'Protokoll und Sicherungen löschen')) {
        Remove-Item -LiteralPath $kitDir -Recurse -Force
    }
    Write-KitInfo 'Alle Änderungen des Kits wurden rückgängig gemacht.'
}

# ---------------------------------------------------------------------------
# Spiel finden
# ---------------------------------------------------------------------------

function Find-ImperialismInstall {
    <#
      .SYNOPSIS
      Sucht Installationen von Imperialism (GOG-Registry und übliche Ordner).
    #>
    [CmdletBinding()]
    param()
    $candidates = New-Object System.Collections.Generic.List[string]
    if (Test-KitIsWindows) {
        foreach ($root in @('HKLM:\SOFTWARE\WOW6432Node\GOG.com\Games', 'HKLM:\SOFTWARE\GOG.com\Games')) {
            if (-not (Test-Path $root)) { continue }
            foreach ($key in Get-ChildItem $root -ErrorAction SilentlyContinue) {
                $p = Get-ItemProperty $key.PSPath -ErrorAction SilentlyContinue
                if (-not $p) { continue }
                $names = @($p.PSObject.Properties | Where-Object { $_.Name -match '^(gameName|GAMENAME)$' } | ForEach-Object { [string]$_.Value })
                $paths = @($p.PSObject.Properties | Where-Object { $_.Name -match '^(path|PATH)$' } | ForEach-Object { [string]$_.Value })
                if (($names | Where-Object { $_ -match '^Imperialism\s*$' }) -and $paths) { $candidates.Add($paths[0]) }
            }
        }
        $pf86 = [Environment]::GetFolderPath('ProgramFilesX86')
        $sys = $env:SystemDrive
        foreach ($p in @(
                "$sys\GOG Games\Imperialism",
                "$pf86\GOG Galaxy\Games\Imperialism",
                "$pf86\GOG.com\Imperialism",
                "$pf86\Imperialism",
                "$pf86\SSI\Imperialism",
                "$sys\Games\Imperialism",
                "$sys\Spiele\Imperialism",
                "$sys\Imperialism")) {
            $candidates.Add($p)
        }
    }
    $found = foreach ($c in ($candidates | Select-Object -Unique)) {
        if ($c -and (Test-Path -LiteralPath (Join-Path $c $script:GameExeName))) { (Resolve-Path -LiteralPath $c).ProviderPath }
    }
    return @($found | Select-Object -Unique)
}

# ---------------------------------------------------------------------------
# Kompatibilitätsmodus (Registry-Layer)
# ---------------------------------------------------------------------------

function Get-LayerString {
    [CmdletBinding()]
    param([string[]]$Layers)
    $l = @($Layers | Where-Object { $_ })
    if ($l.Count -eq 0) { return $null }
    return '~ ' + ($l -join ' ')
}

function Get-CompatLayers {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$ExePath)
    if (-not (Test-KitIsWindows)) { return $null }
    if (-not (Test-Path $script:LayersKey)) { return $null }
    $prop = Get-ItemProperty -Path $script:LayersKey -Name $ExePath -ErrorAction SilentlyContinue
    if ($prop) { return [string]$prop.$ExePath }
    return $null
}

function Set-RegistryLayerValue {
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][string]$ExePath, [AllowNull()][AllowEmptyString()][string]$Value)
    if (-not $PSCmdlet.ShouldProcess($ExePath, 'Kompatibilitätsmodus setzen')) { return }
    if (-not (Test-Path $script:LayersKey)) { New-Item -Path $script:LayersKey -Force | Out-Null }
    if ([string]::IsNullOrWhiteSpace($Value)) {
        Remove-ItemProperty -Path $script:LayersKey -Name $ExePath -ErrorAction SilentlyContinue
    } else {
        New-ItemProperty -Path $script:LayersKey -Name $ExePath -Value $Value -PropertyType String -Force | Out-Null
    }
}

function Set-ImperialismCompatProfile {
    <#
      .SYNOPSIS
      Setzt einen Kompatibilitätsmodus für Imperialism.exe (nur für den aktuellen Benutzer).
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][string]$GamePath,
        [ValidateSet('Standard', 'Farben', 'Klassisch640', 'Keine')][string]$Profil = 'Standard'
    )
    if (-not (Test-KitIsWindows)) { throw 'Der Kompatibilitätsmodus kann nur unter Windows gesetzt werden.' }
    $game = Resolve-GameFolder $GamePath
    $exe = Join-Path $game $script:GameExeName
    $previous = Get-CompatLayers -ExePath $exe
    $value = Get-LayerString $script:CompatProfiles[$Profil]
    if ($PSCmdlet.ShouldProcess($exe, "Kompatibilitätsprofil $Profil")) {
        Set-RegistryLayerValue -ExePath $exe -Value $value
        Add-KitAction -GameFolder $game -Action @{ type = 'registry-layer'; exe = $exe; previous = $previous; value = $value }
        if ($value) { Write-KitOk "Kompatibilitätsmodus: $value" } else { Write-KitOk 'Kompatibilitätsmodus entfernt' }
    }
}

# ---------------------------------------------------------------------------
# Pakete (DirectDraw-Ersatz, Shims) installieren
# ---------------------------------------------------------------------------

function Expand-KitSource {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Source)
    if (Test-Path -LiteralPath $Source -PathType Container) { return (Resolve-Path -LiteralPath $Source).ProviderPath }
    if (-not (Test-Path -LiteralPath $Source -PathType Leaf)) { throw "Paket '$Source' nicht gefunden." }
    $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('imperialism-kit-' + [guid]::NewGuid().ToString('N'))
    Expand-Archive -LiteralPath $Source -DestinationPath $tmp -Force
    return $tmp
}

function Find-PackageRoot {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Folder, [string]$RequiredFile)
    if ($RequiredFile) {
        $hit = Get-ChildItem -LiteralPath $Folder -Recurse -File -Filter $RequiredFile -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $hit) { throw "Das Paket enthält keine $RequiredFile." }
        return $hit.DirectoryName
    }
    $dll = Get-ChildItem -LiteralPath $Folder -Recurse -File -Filter '*.dll' -ErrorAction SilentlyContinue |
        Sort-Object { $_.FullName.Length } | Select-Object -First 1
    if (-not $dll) { throw 'Das Paket enthält keine DLL-Datei.' }
    return $dll.DirectoryName
}

function Install-CompatPackage {
    <#
      .SYNOPSIS
      Installiert ein Kompatibilitätspaket (ZIP oder Ordner) in den Spielordner, mit Sicherung.
      Dokumentation (*.md, *.txt, *.html, *.pdf) wird nicht kopiert, Imperialism.exe nie überschrieben.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][string]$GamePath,
        [Parameter(Mandatory)][string]$Source,
        [string]$RequiredFile
    )
    $game = Resolve-GameFolder $GamePath
    $expanded = Expand-KitSource $Source
    $root = Find-PackageRoot -Folder $expanded -RequiredFile $RequiredFile
    $files = Get-ChildItem -LiteralPath $root -Recurse -File | Where-Object {
        $_.Extension -notin @('.md', '.txt', '.html', '.htm', '.pdf') -and $_.Name -ine $script:GameExeName
    }
    if (-not $files) { throw 'Das Paket enthält keine installierbaren Dateien.' }
    $installed = @()
    foreach ($f in $files) {
        $rel = $f.FullName.Substring($root.Length).TrimStart('\', '/')
        Copy-KitFile -GameFolder $game -Source $f.FullName -RelativeTarget $rel
        $installed += $rel
    }
    foreach ($r in $installed) { Write-KitOk "installiert: $r" }
    return $installed
}

function Get-GitHubLatestAsset {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Repository, [Parameter(Mandatory)][string]$AssetPattern)
    if ($PSVersionTable.PSEdition -eq 'Desktop') {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    }
    $release = Invoke-RestMethod -Uri "https://api.github.com/repos/$Repository/releases/latest" -Headers @{ 'User-Agent' = 'imperialism-kit' }
    $asset = @($release.assets | Where-Object { $_.name -match $AssetPattern }) | Select-Object -First 1
    if (-not $asset) { throw "Keine passende Datei in der neuesten Version von $Repository gefunden." }
    $digest = $null
    if ($asset.PSObject.Properties['digest'] -and $asset.digest) { $digest = [string]$asset.digest }
    return [pscustomobject]@{ Tag = $release.tag_name; Name = $asset.name; Url = $asset.browser_download_url; Digest = $digest }
}

function Save-VerifiedDownload {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Asset)
    $file = Join-Path ([System.IO.Path]::GetTempPath()) $Asset.Name
    Invoke-WebRequest -Uri $Asset.Url -OutFile $file -UseBasicParsing -Headers @{ 'User-Agent' = 'imperialism-kit' }
    $hash = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($Asset.Digest -and $Asset.Digest -match '^sha256:([0-9a-f]{64})$') {
        if ($Matches[1] -ne $hash) {
            Remove-Item -LiteralPath $file -Force
            throw "Prüfsumme stimmt nicht – Download verworfen ($($Asset.Name))."
        }
        Write-KitOk "Prüfsumme bestätigt (SHA-256 $hash)"
    } else {
        Write-KitWarn "Keine Prüfsumme veröffentlicht. SHA-256 der Datei: $hash"
    }
    return $file
}

function Set-CncDdrawProfile {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][string]$IniPath,
        [ValidateSet('Vollbild', 'Fenster', 'Original')][string]$Profil = 'Vollbild'
    )
    foreach ($kv in $script:CncProfiles[$Profil].GetEnumerator()) {
        if ($PSCmdlet.ShouldProcess($IniPath, "$($kv.Key)=$($kv.Value)")) {
            Set-IniValue -Path $IniPath -Section 'ddraw' -Key $kv.Key -Value $kv.Value
        }
    }
}

function Install-CncDdraw {
    <#
      .SYNOPSIS
      Installiert den DirectDraw-Ersatz cnc-ddraw (Open Source, MIT) in den Spielordner.
      Ohne -ZipPath wird die neueste offizielle Version von GitHub geladen.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][string]$GamePath,
        [string]$ZipPath,
        [ValidateSet('Vollbild', 'Fenster', 'Original')][string]$Profil = 'Vollbild',
        [switch]$Force
    )
    $game = Resolve-GameFolder $GamePath
    $pe = Get-PeInfo (Join-Path $game $script:GameExeName)
    if ($pe.Imports -notcontains 'ddraw.dll' -and -not $Force) {
        throw 'Imperialism.exe lädt keine ddraw.dll – cnc-ddraw hätte keine Wirkung. (Mit -Force trotzdem installieren.)'
    }
    if (-not $ZipPath) {
        $asset = Get-GitHubLatestAsset -Repository 'FunkyFr3sh/cnc-ddraw' -AssetPattern '^cnc-ddraw.*\.zip$'
        Write-KitInfo "Lade cnc-ddraw $($asset.Tag) ($($asset.Name)) …"
        $ZipPath = Save-VerifiedDownload $asset
    }
    $null = Install-CompatPackage -GamePath $game -Source $ZipPath -RequiredFile 'ddraw.dll'
    $ini = Join-Path $game 'ddraw.ini'
    if (-not (Test-Path -LiteralPath $ini)) {
        [System.IO.File]::WriteAllLines($ini, [string[]]@('[ddraw]'))
        Add-KitAction -GameFolder $game -Action @{ type = 'file-added'; path = 'ddraw.ini' }
    }
    Set-CncDdrawProfile -IniPath $ini -Profil $Profil
    Write-KitOk "cnc-ddraw eingerichtet (Profil: $Profil). Feinschliff: ddraw.ini im Spielordner."
}

function Disable-GogWinmm {
    <#
      .SYNOPSIS
      Deaktiviert die winmm.dll im Spielordner (GOG-Musikersatz), die bei manchen Systemen Abstürze verursacht.
      Danach läuft das Spiel stabiler, die Musik bleibt aber stumm.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][string]$GamePath)
    $game = Resolve-GameFolder $GamePath
    if (-not (Test-Path -LiteralPath (Join-Path $game 'winmm.dll'))) { throw 'Im Spielordner liegt keine winmm.dll.' }
    Rename-KitFile -GameFolder $game -From 'winmm.dll' -To '_winmm.dll'
    Write-KitOk 'winmm.dll deaktiviert (umbenannt in _winmm.dll).'
}

function Enable-DirectPlay {
    <#
      .SYNOPSIS
      Aktiviert die Windows-Funktion "DirectPlay" (für den Mehrspielermodus). Benötigt Administratorrechte.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param()
    if (-not (Test-KitIsWindows)) { throw 'Nur unter Windows möglich.' }
    $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $PSCmdlet.ShouldProcess('Windows', 'DirectPlay aktivieren')) { return }
    $dismArgs = @('/Online', '/Enable-Feature', '/FeatureName:DirectPlay', '/All', '/NoRestart')
    if ($isAdmin) {
        $p = Start-Process -FilePath 'dism.exe' -ArgumentList $dismArgs -Wait -PassThru -NoNewWindow
    } else {
        Write-KitInfo 'Windows fragt jetzt nach Administratorrechten …'
        $p = Start-Process -FilePath 'dism.exe' -ArgumentList $dismArgs -Verb RunAs -Wait -PassThru
    }
    if ($p.ExitCode -notin 0, 3010) { throw "DISM meldet Fehlercode $($p.ExitCode)." }
    Write-KitOk 'DirectPlay ist aktiviert.'
}

# ---------------------------------------------------------------------------
# Installer der Original-CD prüfen und starten
# ---------------------------------------------------------------------------

function Test-ImperialismInstaller {
    <#
      .SYNOPSIS
      Prüft die Installationsprogramme einer CD (oder eines Ordners/ISO-Laufwerks).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { throw "Pfad '$Path' nicht gefunden." }
    $candidates = @()
    if (Test-Path -LiteralPath $Path -PathType Leaf) {
        $candidates = @((Get-Item -LiteralPath $Path))
    } else {
        $candidates = @(Get-ChildItem -LiteralPath $Path -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match '^(setup|install|_setup|instmsiw?)\.exe$' })
        $autorun = Join-Path $Path 'autorun.inf'
        if (Test-Path -LiteralPath $autorun) {
            $open = Get-IniValue -Path $autorun -Section 'autorun' -Key 'open'
            if ($open) {
                $exe = Join-Path $Path (($open -split '\s+')[0])
                if ((Test-Path -LiteralPath $exe) -and -not ($candidates | Where-Object { $_.FullName -ieq $exe })) {
                    $candidates += Get-Item -LiteralPath $exe
                }
            }
        }
    }
    $os64 = [Environment]::Is64BitOperatingSystem
    foreach ($c in $candidates) {
        $pe = Get-PeInfo $c.FullName
        $advice = switch -Wildcard ($pe.Format) {
            'NE*' {
                if ($os64) { '16-Bit-Installer: läuft auf 64-Bit-Windows nicht. Lösung: winevdm/otvdm (siehe Anleitung) oder Spiel direkt in einen Ordner kopieren.' }
                else { '16-Bit-Installer: läuft nur auf 32-Bit-Windows mit aktivierter NTVDM.' }
            }
            'PE32 *' { '32-Bit-Installer: mit Kompatibilitätsmodus "Windows 95" starten (Menüpunkt im Kit).' }
            'PE32+*' { '64-Bit-Installer: sollte direkt laufen.' }
            default { 'Kein Windows-Programm erkannt.' }
        }
        [pscustomobject]@{ Datei = $c.FullName; Format = $pe.Format; Empfehlung = $advice }
    }
}

function Start-ImperialismInstaller {
    <#
      .SYNOPSIS
      Startet ein 32-Bit-Installationsprogramm mit Kompatibilitätsmodus, ohne die Registry zu verändern.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][string]$InstallerPath, [string]$Layers = 'WIN95')
    $pe = Get-PeInfo $InstallerPath
    if ($pe.Format -like 'NE*' -and [Environment]::Is64BitOperatingSystem) {
        throw 'Das ist ein 16-Bit-Installer. Er kann auf 64-Bit-Windows nicht gestartet werden (siehe Anleitung: winevdm/otvdm).'
    }
    if (-not $PSCmdlet.ShouldProcess($InstallerPath, "Starten mit Kompatibilitätsmodus $Layers")) { return }
    $old = $env:__COMPAT_LAYER
    try {
        $env:__COMPAT_LAYER = $Layers
        Start-Process -FilePath $InstallerPath -WorkingDirectory (Split-Path -Parent $InstallerPath)
    } finally {
        $env:__COMPAT_LAYER = $old
    }
    Write-KitInfo 'Tipp: Installiere nach C:\Spiele\Imperialism statt nach "C:\Programme" – dort darf das Spiel seine Spielstände schreiben.'
}

# ---------------------------------------------------------------------------
# Starter und Verknüpfung
# ---------------------------------------------------------------------------

function Start-Imperialism {
    <#
      .SYNOPSIS
      Startet Imperialism. Mit -SingleCpu läuft das Spiel auf nur einem Prozessorkern
      (hilft bei alten Spielen gegen Hänger und Abstürze).
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][string]$GamePath, [switch]$SingleCpu)
    $game = Resolve-GameFolder $GamePath
    $exe = Join-Path $game $script:GameExeName
    if (-not $PSCmdlet.ShouldProcess($exe, 'Starten')) { return }
    $p = Start-Process -FilePath $exe -WorkingDirectory $game -PassThru
    if ($SingleCpu) {
        try {
            Start-Sleep -Milliseconds 300
            $p.ProcessorAffinity = [IntPtr]1
        } catch {
            Write-KitWarn 'Prozessorzuordnung konnte nicht gesetzt werden.'
        }
    }
    return $p
}

function New-ImperialismShortcut {
    <#
      .SYNOPSIS
      Legt eine Desktop-Verknüpfung an, die Imperialism über den Kit-Starter (ein Prozessorkern) startet.
      Der Starter wird in den Spielordner kopiert, die Verknüpfung funktioniert also auch ohne den Kit-Ordner.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][string]$GamePath, [string]$LauncherSource)
    if (-not (Test-KitIsWindows)) { throw 'Verknüpfungen können nur unter Windows angelegt werden.' }
    $game = Resolve-GameFolder $GamePath
    if (-not $LauncherSource) { $LauncherSource = Join-Path (Split-Path -Parent $PSScriptRoot) 'Start-Imperialism.ps1' }
    $kitLauncher = Join-Path $script:KitDirName 'Start-Imperialism.ps1'
    Copy-KitFile -GameFolder $game -Source $LauncherSource -RelativeTarget $kitLauncher
    $lnk = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Imperialism (Kit).lnk'
    if (-not $PSCmdlet.ShouldProcess($lnk, 'Verknüpfung anlegen')) { return }
    $shell = New-Object -ComObject WScript.Shell
    $sc = $shell.CreateShortcut($lnk)
    $sc.TargetPath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $sc.Arguments = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}" -GamePath "{1}"' -f (Join-Path $game $kitLauncher), $game
    $sc.WorkingDirectory = $game
    $sc.IconLocation = (Join-Path $game $script:GameExeName) + ',0'
    $sc.Description = 'Imperialism mit Kompatibilitätseinstellungen starten'
    $sc.Save()
    Add-KitAction -GameFolder $game -Action @{ type = 'shortcut'; path = $lnk }
    Write-KitOk "Verknüpfung angelegt: $lnk"
}

# ---------------------------------------------------------------------------
# Diagnose
# ---------------------------------------------------------------------------

function Get-ImperialismDiagnosis {
    <#
      .SYNOPSIS
      Untersucht System und Spielordner und gibt Befunde mit Empfehlungen zurück.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$GamePath)
    $game = Resolve-GameFolder $GamePath
    $exe = Join-Path $game $script:GameExeName
    $findings = New-Object System.Collections.Generic.List[object]
    $add = { param($level, $topic, $text) $findings.Add([pscustomobject]@{ Stufe = $level; Thema = $topic; Text = $text }) }

    # System
    $os = [Environment]::OSVersion.VersionString
    if (Test-KitIsWindows) {
        try {
            $cim = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
            $os = "$($cim.Caption) ($($cim.Version))"
        } catch {
            Write-Verbose 'Betriebssystemname nicht abrufbar'
        }
    }
    & $add 'info' 'System' "$os, $(if ([Environment]::Is64BitOperatingSystem) { '64 Bit' } else { '32 Bit' }), PowerShell $($PSVersionTable.PSVersion)"

    # Spieldatei
    $pe = Get-PeInfo $exe
    $size = (Get-Item -LiteralPath $exe).Length
    & $add 'info' 'Spiel' "$exe – $($pe.Format), $([Math]::Round($size / 1KB)) KB, $(Get-FileDescription $exe)"
    $known = @($pe.Imports | Where-Object { $script:InterestingImports.Contains($_) } | ForEach-Object { "$_ ($($script:InterestingImports[$_]))" })
    & $add 'info' 'Schnittstellen' $(if ($known) { $known -join '; ' } else { 'keine der bekannten Grafik-/Klang-DLLs' })
    & $add 'info' 'Alle Importe' (($pe.Imports | Sort-Object) -join ', ')

    $usesDdraw = $pe.Imports -contains 'ddraw.dll'
    $usesVfw = $pe.Imports -contains 'msvfw32.dll'
    if ($usesDdraw) {
        & $add 'tipp' 'Grafik' 'Das Spiel nutzt DirectDraw: Der DirectDraw-Ersatz cnc-ddraw (Menüpunkt 3) behebt typischerweise falsche Farben, schwarze Bildschirme und Skalierungsprobleme.'
    }
    if ($usesVfw) {
        & $add 'tipp' 'Grafik' 'Das Spiel zeichnet über Video for Windows (msvfw32.dll): DirectDraw-Ersatz-DLLs greifen dafür nicht. Passend ist der Display-Shim von imperialism-compat (msvfw32.dll, Menüpunkt 4) oder DxWnd.'
    }
    if (-not $usesDdraw -and -not $usesVfw) {
        & $add 'tipp' 'Grafik' 'Keine DirectDraw- oder Video-for-Windows-Abhängigkeit gefunden: Bei Grafikfehlern zuerst die Kompatibilitätsprofile "Farben" bzw. "Klassisch640" testen, sonst DxWnd.'
    }
    if ($pe.Imports -contains 'dplayx.dll' -or $pe.Imports -contains 'dplay.dll') {
        & $add 'tipp' 'Mehrspieler' 'Für Netzwerk- und Hot-Seat-Spiele ggf. DirectPlay aktivieren (Menüpunkt 7).'
    }

    # Ordner
    $pf = @([Environment]::GetFolderPath('ProgramFiles'), [Environment]::GetFolderPath('ProgramFilesX86')) | Where-Object { $_ }
    if ($pf | Where-Object { $game.StartsWith($_, [StringComparison]::OrdinalIgnoreCase) }) {
        & $add 'warnung' 'Ordner' 'Das Spiel liegt unter "Programme". Windows lenkt Schreibzugriffe dort in den VirtualStore um – Spielstände landen dann an unerwarteter Stelle. Besser: nach C:\Spiele\Imperialism verschieben bzw. dort installieren.'
    } else {
        & $add 'ok' 'Ordner' 'Der Spielordner liegt außerhalb von "Programme".'
    }

    # Vorhandene Ersatz-DLLs
    foreach ($dll in @('ddraw.dll', 'msvfw32.dll', 'winmm.dll', 'dsound.dll', 'dplayx.dll', '_winmm.dll')) {
        $p = Join-Path $game $dll
        if (Test-Path -LiteralPath $p) {
            & $add 'info' 'Ersatz-DLL' "$dll im Spielordner: $(Get-FileDescription $p)"
        }
    }
    if (Test-Path -LiteralPath (Join-Path $game 'winmm.dll')) {
        & $add 'tipp' 'Musik/Abstürze' 'Im Spielordner liegt eine winmm.dll (bei GOG der Musikersatz für die CD-Musik). Stürzt das Spiel ab, kann sie deaktiviert werden (Menüpunkt 5) – dann ohne Musik – oder durch den Musik-Shim von imperialism-compat ersetzt werden (Menüpunkt 4).'
    }

    # Kompatibilitätsmodus
    $layers = Get-CompatLayers -ExePath $exe
    if (Test-KitIsWindows) {
        & $add 'info' 'Kompatibilität' $(if ($layers) { "eingestellt: $layers" } else { 'kein Kompatibilitätsmodus gesetzt' })
    }

    # Protokoll
    $count = @((Get-KitState $game).actions).Count
    & $add 'info' 'Kit' $(if ($count) { "$count protokollierte Änderung(en) – mit Menüpunkt 0 rückgängig zu machen." } else { 'noch keine Änderungen durch das Kit.' })

    & $add 'tipp' 'Abstürze' 'Bekannte Absturzfehler des Spiels selbst (z. B. bei der Abstimmung des Rates) behebt das Community-Werkzeug ImpSave mit optionalen Patches für die GOG-Version; es legt zudem automatische Sicherungen der Spielstände an.'

    return [pscustomobject]@{ GameFolder = $game; Pe = $pe; Findings = $findings.ToArray() }
}

function Format-ImperialismDiagnosis {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Diagnosis)
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('Imperialism-Kit – Diagnose')
    [void]$sb.AppendLine(('Erstellt: {0:dd.MM.yyyy HH:mm}' -f (Get-Date)))
    [void]$sb.AppendLine('')
    $labels = @{ ok = '[OK]   '; info = '[i]    '; tipp = '[Tipp] '; warnung = '[!]    ' }
    foreach ($f in $Diagnosis.Findings) {
        [void]$sb.AppendLine(('{0}{1}: {2}' -f $labels[$f.Stufe], $f.Thema, $f.Text))
    }
    return $sb.ToString()
}

Export-ModuleMember -Function @(
    'Get-PeInfo', 'Get-FileDescription', 'Get-IniValue', 'Set-IniValue',
    'Get-KitState', 'Copy-KitFile', 'Rename-KitFile', 'Undo-ImperialismKit',
    'Find-ImperialismInstall', 'Resolve-GameFolder',
    'Get-LayerString', 'Get-CompatLayers', 'Set-ImperialismCompatProfile',
    'Install-CompatPackage', 'Install-CncDdraw', 'Set-CncDdrawProfile', 'Disable-GogWinmm', 'Enable-DirectPlay',
    'Test-ImperialismInstaller', 'Start-ImperialismInstaller',
    'Start-Imperialism', 'New-ImperialismShortcut',
    'Get-ImperialismDiagnosis', 'Format-ImperialismDiagnosis'
)
