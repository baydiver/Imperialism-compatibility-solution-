# Imperialism-Kit für Windows 10 und 11

Werkzeugkasten, um das **Original-„Imperialism“ (1997)** auf aktuellen Windows-Versionen zum Laufen zu bringen,
wenn der normale Kompatibilitätsmodus nicht reicht.

Das Kit **untersucht** deine Installation, **empfiehlt** passende Maßnahmen und **wendet sie umkehrbar an**.
Jede Änderung wird protokolliert und lässt sich mit einem Menüpunkt vollständig zurücknehmen.

> Es werden **keine Spieldateien** mitgeliefert und `Imperialism.exe` wird nie verändert.
> Du brauchst eine eigene Kopie des Spiels (Original-CD oder die GOG.com-Version).
> Dies ist ein inoffizielles Fanprojekt ohne Verbindung zu den Rechteinhabern.

---

## Schnellstart

1. Oben auf **Code → Download ZIP** klicken und das ZIP entpacken, z. B. nach `C:\Spiele\Imperialism-Kit`.
   *Falls Windows die Dateien blockiert: Rechtsklick auf das ZIP → Eigenschaften → „Zulassen“ anhaken, dann entpacken.*
2. **`ImperialismKit.cmd`** doppelklicken. Es öffnet sich ein Menü.
3. **1 – Diagnose** wählen. Das Kit sucht das Spiel (GOG-Installation oder übliche Ordner, sonst fragt es nach),
   analysiert `Imperialism.exe` und legt einen Bericht `Imperialism-Diagnose.txt` auf dem Desktop ab.
4. **2 – Empfohlene Einstellungen** wählen: setzt einen passenden Kompatibilitätsmodus und legt die
   Desktop-Verknüpfung **„Imperialism (Kit)“** an, die das Spiel auf einem einzelnen Prozessorkern startet.
5. Je nach Diagnose die vorgeschlagenen Punkte ausführen (Grafik-Ersatz, Musik/winmm, DirectPlay).
6. Spiel über die neue Verknüpfung starten.

Klappt etwas nicht: **0 – Alle Änderungen rückgängig machen** stellt den Ausgangszustand wieder her.

## Menü

| Punkt | Wirkung |
| --- | --- |
| 1 Diagnose | Windows-Version, Spielversion, **welche Grafik-/Klang-Schnittstellen `Imperialism.exe` tatsächlich lädt** (DirectDraw, Video for Windows, WinG, DirectPlay …), vorhandene Ersatz-DLLs, Kompatibilitätsmodus, Ordnerlage |
| 2 Empfohlene Einstellungen | Kompatibilitätsprofil „Standard“ + Desktop-Verknüpfung mit Start auf einem Prozessorkern |
| 3 cnc-ddraw | Lädt den Open-Source-DirectDraw-Ersatz [cnc-ddraw](https://github.com/FunkyFr3sh/cnc-ddraw) (Prüfsumme wird geprüft, sofern GitHub sie angibt) oder nimmt ein lokales ZIP. Profile: randloses **Vollbild**, skalierbares **Fenster** (1280×960) oder **Original** (640×480). Wird nur empfohlen, wenn das Spiel DirectDraw nutzt. |
| 4 Paket aus ZIP | Installiert ein Kompatibilitätspaket in den Spielordner – gedacht für die spielspezifischen Shims von [imperialism-compat](https://github.com/warthurton/imperialism-compat/releases) (Display-Shim `msvfw32.dll`, Musik-Shim `winmm.dll`). Vorhandene Dateien werden gesichert. |
| 5 winmm.dll deaktivieren | Für die GOG-Version: benennt die mitgelieferte `winmm.dll` (CD-Musik-Ersatz) in `_winmm.dll` um. Hilft laut Spielerberichten gegen Abstürze – dafür bleibt die Musik stumm. |
| 6 Kompatibilitätsmodus | **Standard** (Windows 95, hohe DPI, ohne Vollbildoptimierung), **Farben** (+ 256 Farben), **Klassisch640** (+ 640×480) oder **Keine** |
| 7 DirectPlay | Aktiviert die Windows-Funktion DirectPlay (Mehrspieler). Fragt nach Administratorrechten. |
| 8 Original-CD prüfen | Erkennt, ob das Installationsprogramm 16- oder 32-Bit ist, und startet einen 32-Bit-Installer im Windows-95-Modus – ohne Registry-Änderung |
| 9 Spiel starten | Startet `Imperialism.exe` auf einem Prozessorkern |
| 0 Rückgängig | Nimmt alle Änderungen des Kits in umgekehrter Reihenfolge zurück |

Alle Aktionen gehen auch ohne Menü, z. B.:

```bat
ImperialismKit.cmd -Aktion Diagnose
ImperialismKit.cmd -Aktion Empfohlen -Spielordner "C:\GOG Games\Imperialism"
ImperialismKit.cmd -Aktion CncDdraw -Profil Fenster
ImperialismKit.cmd -Aktion Paket -Paket "%USERPROFILE%\Downloads\imperialism-display.zip"
ImperialismKit.cmd -Aktion Installer -Installer D:\
ImperialismKit.cmd -Aktion Rueckgaengig
```

## Welcher Weg passt?

| Ausgangslage | Empfehlung |
| --- | --- |
| **GOG-Version** | Am einfachsten: bereits für moderne Systeme vorbereitet. Kit: Diagnose → Empfohlen. Bei Abstürzen Punkt 5 oder den Musik-Shim (Punkt 4). |
| **Original-CD** | Punkt 8 prüft den Installer. 32-Bit-Installer: im Windows-95-Modus starten und nach `C:\Spiele\Imperialism` (nicht nach „Programme“) installieren. 16-Bit-Installer: siehe [Fehlerbehebung](docs/FEHLERBEHEBUNG.md#installer-startet-nicht). Danach wie oben. |
| **Nichts hilft** | Echtes Windows 98 in einem PC-Emulator – siehe [Plan C: Emulator](docs/EMULATOR.md). Am originalgetreuesten, aber aufwendiger. |

Bekannte Absturzfehler **im Spiel selbst** (z. B. bei der Abstimmung des Rates) kann kein Kompatibilitätsmodus beheben.
Dafür gibt es das Community-Werkzeug [ImpSave](https://github.com/asvitkine/impsave/releases): Es legt automatische
Sicherungen der Spielstände an und kann die GOG-Version mit optionalen Fehlerkorrekturen versehen (benötigt Java).

## Was das Kit verändert – und was nicht

- **Dateien im Spielordner:** nur auf Wunsch (Wrapper, Shims, Umbenennen der `winmm.dll`). Ersetzte Dateien werden
  unter `<Spielordner>\.imperialism-kit\backup` gesichert.
- **Registry:** nur der Kompatibilitätsmodus für `Imperialism.exe` unter
  `HKCU\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers` (nur dein Benutzerkonto) –
  derselbe Eintrag, den auch der Reiter „Kompatibilität“ in den Dateieigenschaften schreibt.
- **Desktop:** die Verknüpfung „Imperialism (Kit)“.
- **Windows-Funktionen:** DirectPlay nur, wenn du Punkt 7 wählst.
- Protokoll: `<Spielordner>\.imperialism-kit\state.json`. Rückgängig machen entfernt auch diesen Ordner.

## Voraussetzungen

- Windows 10 oder 11 (64 Bit) mit der eingebauten Windows PowerShell 5.1 – nichts zu installieren
- Für Punkt 3 ohne lokales ZIP: Internetzugang zu GitHub

## Stand und Grenzen

- Die Werkzeuge (Programmanalyse, Sicherung/Wiederherstellung, INI-Bearbeitung, Installer-Erkennung, Diagnose)
  sind mit automatischen Tests abgesichert, die unter Windows (PowerShell 5.1 und 7) laufen.
- Mit einer echten Imperialism-Installation konnte das Kit bei der Entwicklung **nicht** ausprobiert werden.
  Welche Maßnahme bei dir wirkt, hängt von Spielversion, Grafiktreiber und Windows-Build ab – genau deshalb
  beginnt alles mit der Diagnose. Rückmeldungen (Diagnosebericht + was geholfen hat) gerne als Issue.

## Entwicklung

```powershell
Install-Module Pester -MinimumVersion 5.0 -Scope CurrentUser -Force -SkipPublisherCheck
Invoke-Pester ./tests
```

## Lizenz

MIT – siehe [LICENSE](LICENSE). Drittwerkzeuge (cnc-ddraw, imperialism-compat, ImpSave, DxWnd, winevdm, 86Box)
werden nicht mitgeliefert; es gelten deren eigene Lizenzen.
