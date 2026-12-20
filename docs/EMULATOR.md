# Plan C: Imperialism in einem PC-Emulator mit Windows 98

Wenn sich das Spiel unter Windows 10/11 trotz aller Maßnahmen nicht stabil betreiben lässt, ist ein **echter
PC-Emulator** der sicherste Weg: Er bildet einen kompletten PC der späten 1990er-Jahre nach, auf dem ein
originales Windows 98 läuft – und darauf das Spiel genau so wie damals.

Ein eigener Emulator nur für Imperialism wäre dafür nicht besser als die ausgereiften, freien Projekte, die es
bereits gibt. Diese Anleitung beschreibt den Weg mit **86Box**.

## Was du brauchst

- **86Box** (freier PC-Emulator, Windows/Linux/macOS) samt dem **ROM-Paket** des Projekts
  (BIOS-Dateien der nachgebildeten Hardware; ohne sie startet kein Rechner)
- Optional ein Verwaltungsprogramm für die virtuellen Rechner (neuere 86Box-Versionen bringen eines mit,
  sonst z. B. „86Box Manager“)
- Eine **Windows-98-SE-Installations-CD mit gültigem Lizenzschlüssel** (bzw. ein Abbild davon)
- Deine **Imperialism-CD** (oder ein Abbild davon)

## Empfohlener virtueller Rechner

Ein typischer Spiele-PC von 1998 reicht völlig. Bewährt sind etwa:

| Bauteil | Wahl |
| --- | --- |
| Hauptplatine/Prozessor | eine Socket-7-Platine mit Pentium MMX (200–233 MHz) oder eine Slot-1-Platine mit Pentium II |
| Arbeitsspeicher | 64 MB |
| Grafik | eine verbreitete 2D-Karte der Zeit, z. B. S3 Trio64 oder S3 ViRGE (Treiber sind in Windows 98 enthalten) |
| Klang | Sound Blaster 16 |
| Festplatte | IDE, 2 GB |
| Laufwerke | CD-ROM (IDE), Diskettenlaufwerk |

Imperialism stellt nur geringe Anforderungen (640×480, 256 Farben). Ein zu schneller virtueller Prozessor bringt
nichts und kostet Rechenleistung auf deinem PC.

## Ablauf

1. 86Box installieren, ROM-Paket in den vorgesehenen `roms`-Ordner entpacken.
2. Neuen Rechner mit den Werten oben anlegen und eine leere Festplatte (z. B. 2 GB) erzeugen.
3. Das Windows-98-Abbild ins virtuelle CD-Laufwerk einlegen, Rechner starten und Windows 98 installieren
   (von CD starten bzw. Startdiskette verwenden, Festplatte mit FDISK/FORMAT vorbereiten – der Windows-98-Installer
   führt dich durch die Schritte).
4. Nach der Installation die Grafikauflösung auf 640×480 oder 800×600 mit **256 Farben** stellen.
5. Imperialism-Abbild einlegen und das Spiel ganz normal installieren. Musik von der CD funktioniert, solange das
   Abbild die Audiospuren enthält (z. B. als BIN/CUE).
6. Spielstände sichern: Die virtuelle Festplatte ist eine Datei auf deinem PC – eine Kopie davon ist eine
   vollständige Sicherung.

## Alternativen

- **PCem** – der Vorläufer von 86Box, ähnliche Bedienung.
- **DOSBox-X** – kann ebenfalls Windows 9x ausführen; einfacher einzurichten, aber weniger genau.
- **VirtualBox/VMware** sind für Windows 98 wenig geeignet (fehlende Grafiktreiber, Zeitprobleme).

## Rechtlicher Hinweis

Verwende nur eigene Lizenzen für Windows 98 und Imperialism. ROM-Dateien und Software-Abbilder werden von diesem
Projekt nicht bereitgestellt.
