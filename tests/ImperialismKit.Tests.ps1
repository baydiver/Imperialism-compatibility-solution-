#requires -Version 5.1
# Pester-Tests (Pester 5 oder neuer). Laufen unter Windows und – ohne Registry-Teile – auch unter Linux/macOS.

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..\src\ImperialismKit.psm1') -Force -DisableNameChecking

    function New-TestPe {
        param([string]$Path, [string[]]$Imports, [switch]$Pe64)
        $b = New-Object byte[] 0x400
        $b[0] = 0x4D; $b[1] = 0x5A
        [BitConverter]::GetBytes([int32]0x40).CopyTo($b, 0x3C)
        $b[0x40] = 0x50; $b[0x41] = 0x45
        $coff = 0x44
        $optSize = if ($Pe64) { 240 } else { 224 }
        [BitConverter]::GetBytes([uint16]$(if ($Pe64) { 0x8664 } else { 0x14C })).CopyTo($b, $coff)
        [BitConverter]::GetBytes([uint16]1).CopyTo($b, $coff + 2)
        [BitConverter]::GetBytes([uint16]$optSize).CopyTo($b, $coff + 16)
        $opt = $coff + 20
        [BitConverter]::GetBytes([uint16]$(if ($Pe64) { 0x20B } else { 0x10B })).CopyTo($b, $opt)
        $dirs = $opt + $(if ($Pe64) { 112 } else { 96 })
        [BitConverter]::GetBytes([uint32]0x1000).CopyTo($b, $dirs + 8)
        [BitConverter]::GetBytes([uint32](($Imports.Count + 1) * 20)).CopyTo($b, $dirs + 12)
        $sec = $opt + $optSize
        [System.Text.Encoding]::ASCII.GetBytes('.idata').CopyTo($b, $sec)
        [BitConverter]::GetBytes([uint32]0x200).CopyTo($b, $sec + 8)
        [BitConverter]::GetBytes([uint32]0x1000).CopyTo($b, $sec + 12)
        [BitConverter]::GetBytes([uint32]0x200).CopyTo($b, $sec + 16)
        [BitConverter]::GetBytes([uint32]0x200).CopyTo($b, $sec + 20)
        $nameRva = 0x1000 + ($Imports.Count + 1) * 20
        for ($i = 0; $i -lt $Imports.Count; $i++) {
            $d = 0x200 + $i * 20
            [BitConverter]::GetBytes([uint32]$nameRva).CopyTo($b, $d + 12)
            [BitConverter]::GetBytes([uint32]0x1180).CopyTo($b, $d + 16)
            $bytes = [System.Text.Encoding]::ASCII.GetBytes($Imports[$i])
            $bytes.CopyTo($b, $nameRva - 0x1000 + 0x200)
            $nameRva += $bytes.Length + 1
        }
        [System.IO.File]::WriteAllBytes($Path, $b)
    }

    function New-TestNe {
        param([string]$Path)
        $b = New-Object byte[] 0x100
        $b[0] = 0x4D; $b[1] = 0x5A
        [BitConverter]::GetBytes([int32]0x80).CopyTo($b, 0x3C)
        $b[0x80] = 0x4E; $b[0x81] = 0x45
        [System.IO.File]::WriteAllBytes($Path, $b)
    }

    function New-TestGame {
        param([string[]]$Imports = @('kernel32.dll', 'user32.dll', 'ddraw.dll', 'winmm.dll'))
        $dir = Join-Path ([System.IO.Path]::GetTempPath()) ('imp-test-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $dir | Out-Null
        New-TestPe -Path (Join-Path $dir 'Imperialism.exe') -Imports $Imports
        return $dir
    }

    function New-TestZip {
        param([hashtable]$Files)
        $src = Join-Path ([System.IO.Path]::GetTempPath()) ('imp-zip-' + [guid]::NewGuid().ToString('N'))
        foreach ($k in $Files.Keys) {
            $p = Join-Path $src $k
            New-Item -ItemType Directory -Path (Split-Path -Parent $p) -Force | Out-Null
            [System.IO.File]::WriteAllText($p, $Files[$k])
        }
        $zip = "$src.zip"
        Compress-Archive -Path (Join-Path $src '*') -DestinationPath $zip
        return $zip
    }
}

Describe 'Get-PeInfo' {
    It 'erkennt 32-Bit-Programme und ihre Importe' {
        $f = Join-Path ([System.IO.Path]::GetTempPath()) 'imp-pe32.exe'
        New-TestPe -Path $f -Imports @('KERNEL32.dll', 'DDRAW.dll', 'MSVFW32.dll')
        $pe = Get-PeInfo $f
        $pe.Format | Should -Be 'PE32 (32 Bit)'
        $pe.Is64Bit | Should -BeFalse
        $pe.Machine | Should -Be '0x014C'
        $pe.Imports | Should -Be @('kernel32.dll', 'ddraw.dll', 'msvfw32.dll')
    }

    It 'erkennt 64-Bit-Programme' {
        $f = Join-Path ([System.IO.Path]::GetTempPath()) 'imp-pe64.exe'
        New-TestPe -Path $f -Imports @('kernel32.dll') -Pe64
        $pe = Get-PeInfo $f
        $pe.Format | Should -Be 'PE32+ (64 Bit)'
        $pe.Is64Bit | Should -BeTrue
        $pe.Imports | Should -Be @('kernel32.dll')
    }

    It 'erkennt 16-Bit-Programme (NE)' {
        $f = Join-Path ([System.IO.Path]::GetTempPath()) 'imp-ne.exe'
        New-TestNe -Path $f
        (Get-PeInfo $f).Format | Should -Be 'NE (16 Bit)'
    }

    It 'meldet Unbekannt für Nicht-Programme' {
        $f = Join-Path ([System.IO.Path]::GetTempPath()) 'imp-text.exe'
        [System.IO.File]::WriteAllText($f, 'kein Programm')
        (Get-PeInfo $f).Format | Should -Be 'Unbekannt'
    }

    It 'liest echte Programme, wenn KIT_REAL_PE gesetzt ist' -Skip:(-not $env:KIT_REAL_PE) {
        $pe = Get-PeInfo $env:KIT_REAL_PE
        $pe.Format | Should -Match '^PE32'
        $pe.Imports | Should -Contain 'kernel32.dll'
    }
}

Describe 'INI-Dateien' {
    BeforeEach {
        $script:ini = Join-Path ([System.IO.Path]::GetTempPath()) ('imp-' + [guid]::NewGuid().ToString('N') + '.ini')
        [System.IO.File]::WriteAllLines($script:ini, [string[]]@(
                '; Kommentar oben',
                '[ddraw]',
                '; Fenstermodus',
                'windowed=false',
                'maintas=false',
                '',
                '[andere]',
                'windowed=egal'
            ))
    }

    It 'ersetzt vorhandene Werte und lässt Kommentare stehen' {
        Set-IniValue -Path $script:ini -Section 'ddraw' -Key 'windowed' -Value 'true'
        $lines = [System.IO.File]::ReadAllLines($script:ini)
        $lines | Should -Contain '; Fenstermodus'
        $lines | Should -Contain '; Kommentar oben'
        Get-IniValue -Path $script:ini -Section 'ddraw' -Key 'windowed' | Should -Be 'true'
        Get-IniValue -Path $script:ini -Section 'andere' -Key 'windowed' | Should -Be 'egal'
    }

    It 'fügt neue Schlüssel im richtigen Abschnitt ein' {
        Set-IniValue -Path $script:ini -Section 'DDRAW' -Key 'singlecpu' -Value 'true'
        $lines = [System.IO.File]::ReadAllLines($script:ini)
        [array]::IndexOf($lines, 'singlecpu=true') | Should -BeLessThan ([array]::IndexOf($lines, '[andere]'))
        Get-IniValue -Path $script:ini -Section 'ddraw' -Key 'singlecpu' | Should -Be 'true'
    }

    It 'legt fehlende Abschnitte an' {
        Set-IniValue -Path $script:ini -Section 'neu' -Key 'x' -Value '1'
        Get-IniValue -Path $script:ini -Section 'neu' -Key 'x' | Should -Be '1'
    }
}

Describe 'Pakete installieren und rückgängig machen' {
    It 'sichert ersetzte Dateien, überspringt Dokumentation und stellt alles wieder her' {
        $game = New-TestGame
        [System.IO.File]::WriteAllText((Join-Path $game 'ddraw.dll'), 'ALT')
        [System.IO.File]::WriteAllText((Join-Path $game 'readme.txt'), 'Spiel-Readme')
        $zip = New-TestZip @{
            'paket/ddraw.dll'       = 'NEU'
            'paket/ddraw.ini'       = "[ddraw]`r`nwindowed=false"
            'paket/readme.txt'      = 'Paket-Readme'
            'paket/Shaders/a.glsl'  = 'shader'
        }
        $installed = Install-CompatPackage -GamePath $game -Source $zip -RequiredFile 'ddraw.dll'
        $installed | Should -Contain 'ddraw.dll'
        [System.IO.File]::ReadAllText((Join-Path $game 'ddraw.dll')) | Should -Be 'NEU'
        [System.IO.File]::ReadAllText((Join-Path $game 'readme.txt')) | Should -Be 'Spiel-Readme'
        Test-Path (Join-Path $game 'Shaders/a.glsl') | Should -BeTrue
        @((Get-KitState $game).actions).Count | Should -Be 3

        Undo-ImperialismKit -GamePath $game
        [System.IO.File]::ReadAllText((Join-Path $game 'ddraw.dll')) | Should -Be 'ALT'
        Test-Path (Join-Path $game 'ddraw.ini') | Should -BeFalse
        Test-Path (Join-Path $game 'Shaders/a.glsl') | Should -BeFalse
        Test-Path (Join-Path $game '.imperialism-kit') | Should -BeFalse
        Test-Path (Join-Path $game 'Imperialism.exe') | Should -BeTrue
    }

    It 'überschreibt niemals Imperialism.exe' {
        $game = New-TestGame
        $src = Join-Path $game 'fremd.bin'
        [System.IO.File]::WriteAllText($src, 'x')
        { Copy-KitFile -GameFolder $game -Source $src -RelativeTarget 'Imperialism.exe' } | Should -Throw
    }

    It 'deaktiviert die winmm.dll umkehrbar' {
        $game = New-TestGame
        [System.IO.File]::WriteAllText((Join-Path $game 'winmm.dll'), 'gog')
        Disable-GogWinmm -GamePath $game
        Test-Path (Join-Path $game 'winmm.dll') | Should -BeFalse
        Test-Path (Join-Path $game '_winmm.dll') | Should -BeTrue
        Undo-ImperialismKit -GamePath $game
        Test-Path (Join-Path $game 'winmm.dll') | Should -BeTrue
        Test-Path (Join-Path $game '_winmm.dll') | Should -BeFalse
    }
}

Describe 'cnc-ddraw' {
    It 'verweigert die Installation, wenn das Spiel keine ddraw.dll lädt' {
        $game = New-TestGame -Imports @('kernel32.dll', 'msvfw32.dll')
        $zip = New-TestZip @{ 'ddraw.dll' = 'dll' }
        { Install-CncDdraw -GamePath $game -ZipPath $zip } | Should -Throw '*keine ddraw.dll*'
    }

    It 'installiert aus einem lokalen Paket und setzt das Profil' {
        $game = New-TestGame
        $zip = New-TestZip @{ 'cnc-ddraw/ddraw.dll' = 'dll'; 'cnc-ddraw/ddraw.ini' = "[ddraw]`r`n; Doku`r`nwindowed=false`r`nwidth=0" }
        Install-CncDdraw -GamePath $game -ZipPath $zip -Profil 'Fenster'
        $ini = Join-Path $game 'ddraw.ini'
        Get-IniValue -Path $ini -Section 'ddraw' -Key 'windowed' | Should -Be 'true'
        Get-IniValue -Path $ini -Section 'ddraw' -Key 'width' | Should -Be '1280'
        Get-IniValue -Path $ini -Section 'ddraw' -Key 'singlecpu' | Should -Be 'true'
        [System.IO.File]::ReadAllLines($ini) | Should -Contain '; Doku'
        Undo-ImperialismKit -GamePath $game
        Test-Path $ini | Should -BeFalse
        Test-Path (Join-Path $game 'ddraw.dll') | Should -BeFalse
    }

    It 'lässt sich mit -Force auch ohne ddraw-Import installieren' {
        $game = New-TestGame -Imports @('kernel32.dll')
        $zip = New-TestZip @{ 'ddraw.dll' = 'dll' }
        Install-CncDdraw -GamePath $game -ZipPath $zip -Force
        Get-IniValue -Path (Join-Path $game 'ddraw.ini') -Section 'ddraw' -Key 'fullscreen' | Should -Be 'true'
    }
}

Describe 'Kompatibilität und Installer' {
    It 'baut Layer-Zeichenketten wie Windows' {
        Get-LayerString @('WIN95', 'HIGHDPIAWARE') | Should -Be '~ WIN95 HIGHDPIAWARE'
        Get-LayerString @() | Should -BeNullOrEmpty
    }

    It 'erkennt 16- und 32-Bit-Installer auf einer CD' {
        $cd = Join-Path ([System.IO.Path]::GetTempPath()) ('imp-cd-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $cd | Out-Null
        New-TestNe -Path (Join-Path $cd 'SETUP.EXE')
        New-TestPe -Path (Join-Path $cd 'install.exe') -Imports @('kernel32.dll')
        [System.IO.File]::WriteAllLines((Join-Path $cd 'autorun.inf'), [string[]]@('[autorun]', 'open=install.exe /auto'))
        $r = @(Test-ImperialismInstaller -Path $cd)
        $r.Count | Should -Be 2
        ($r | Where-Object { $_.Datei -like '*SETUP.EXE' }).Format | Should -Be 'NE (16 Bit)'
        ($r | Where-Object { $_.Datei -like '*install.exe' }).Empfehlung | Should -Match 'Windows 95'
    }
}

Describe 'Diagnose' {
    It 'nennt Schnittstellen und passende Empfehlungen' {
        $game = New-TestGame -Imports @('kernel32.dll', 'ddraw.dll', 'msvfw32.dll', 'dplayx.dll')
        [System.IO.File]::WriteAllText((Join-Path $game 'winmm.dll'), 'gog')
        $d = Get-ImperialismDiagnosis -GamePath $game
        $text = Format-ImperialismDiagnosis $d
        $text | Should -Match 'Imperialism-Kit – Diagnose'
        $text | Should -Match 'cnc-ddraw'
        $text | Should -Match 'msvfw32'
        $text | Should -Match 'DirectPlay'
        $text | Should -Match 'winmm.dll'
    }

    It 'verlangt einen Ordner mit Imperialism.exe' {
        { Resolve-GameFolder ([System.IO.Path]::GetTempPath()) } | Should -Throw '*Imperialism.exe*'
    }
}
