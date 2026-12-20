# Fehlerbehebung

Zuerst immer **Menüpunkt 1 – Diagnose** ausführen. Der Bericht (`Imperialism-Diagnose.txt` auf dem Desktop)
zeigt, welche Schnittstellen das Spiel nutzt – danach richtet sich, welche der folgenden Maßnahmen überhaupt wirken kann.

Jede Maßnahme lässt sich mit **Menüpunkt 0** zurücknehmen. Probiere immer **eine Änderung nach der anderen**.

---

## Installer startet nicht

**Meldung „nicht für Windows NT geschrieben“ oder Abbruch ohne Meldung**
→ Menüpunkt 8: CD-Laufwerk angeben. Ist es ein **32-Bit-Installer**, startet das Kit ihn im Windows-95-Modus.
Installiere nach `C:\Spiele\Imperialism`, **nicht** nach „C:\Programme“.

**„Diese App kann auf dem PC nicht ausgeführt werden“ / 16-Bit-Installer**
64-Bit-Windows (also jedes Windows 11) kann 16-Bit-Programme grundsätzlich nicht ausführen. Möglichkeiten:

1. **winevdm (otvdm)** – ein Open-Source-Nachbau der 16-Bit-Umgebung für 64-Bit-Windows. Damit lässt sich ein
   alter Installer oft direkt starten. Download über das GitHub-Projekt *otya128/winevdm*.
2. **Spiel aus einer funktionierenden Installation kopieren** (z. B. von einem alten PC oder aus einer VM, siehe
   [Emulator](EMULATOR.md)) nach `C:\Spiele\Imperialism` und dann das Kit anwenden.
3. Die **GOG-Version** verwenden – sie bringt einen modernen Installer mit.

**Kein CD-Laufwerk mehr?** Ein Abbild (ISO) der CD lässt sich in Windows 10/11 per Doppelklick als Laufwerk
einbinden. Das Abbild kannst du auf einem Rechner mit Laufwerk mit einem Brennprogramm (z. B. ImgBurn) erstellen.

## Falsche oder bunte Farben

1. Diagnose: Nutzt das Spiel **DirectDraw** (`ddraw.dll`)? → Menüpunkt 3 (**cnc-ddraw**). Das ist bei
   8-Bit-Spielen der zuverlässigste Weg; der Kompatibilitätsmodus „256 Farben“ ist dann nicht nötig.
2. Nutzt es **Video for Windows** (`msvfw32.dll`)? → DirectDraw-Ersatz wirkt nicht. Den Display-Shim aus
   [imperialism-compat](https://github.com/warthurton/imperialism-compat/releases) über Menüpunkt 4 installieren.
3. Sonst: Menüpunkt 6 → Profil **Farben**, danach **Klassisch640**.
4. Als Alternative: das Werkzeug **DxWnd** (allgemeiner Fenster- und Kompatibilitäts-Wrapper für alte Spiele).

## Das Bild ist winzig, verschwommen oder die Maus trifft daneben

- Profil **Standard** (Menüpunkt 6) setzt „hohe DPI“, damit Windows das Fenster nicht unscharf skaliert und
  die Mauskoordinaten stimmen.
- Mit cnc-ddraw: Profil **Fenster** (skalierbar) oder **Vollbild** (randlos, Seitenverhältnis bleibt).
  Feinheiten lassen sich in `ddraw.ini` im Spielordner einstellen.

## Absturz beim Start oder nach einiger Zeit

1. Das Spiel über die Verknüpfung **„Imperialism (Kit)“** starten (ein Prozessorkern – alte Spiele vertragen
   Mehrkernprozessoren oft schlecht).
2. **GOG-Version:** Menüpunkt 5 deaktiviert die mitgelieferte `winmm.dll`. Mehrere Spieler berichten, dass die
   Abstürze damit aufhören – die Musik ist dann allerdings stumm. Alternativ den Musik-Shim von imperialism-compat
   (Menüpunkt 4) ausprobieren.
3. Spielordner außerhalb von „Programme“ (siehe Diagnose).
4. Absturz immer an derselben Spielstelle (z. B. bei der Abstimmung des Rates, beim Verlassen eines Bildschirms)?
   Das sind Fehler im Spiel selbst. → [ImpSave](https://github.com/asvitkine/impsave/releases) mit seinen optionalen
   Korrekturen für die GOG-Version und automatischen Sicherungen.

## Keine Musik

- Die Original-CD spielt ihre Musik als CD-Audio ab: die CD (bzw. ein eingebundenes Abbild mit Audiospuren)
  muss eingelegt sein.
- GOG-Version: Die Musik kommt über die mitgelieferte `winmm.dll`. Wurde sie mit Menüpunkt 5 deaktiviert,
  fehlt die Musik – Menüpunkt 0 macht das rückgängig.

## Mehrspieler

- Menüpunkt 7 aktiviert DirectPlay. Windows fragt nach Administratorrechten; ein Neustart kann nötig sein.

## Spielstände sind verschwunden

Liegt das Spiel unter „C:\Programme“, leitet Windows Schreibzugriffe in den **VirtualStore** um:
`%LOCALAPPDATA%\VirtualStore\Program Files (x86)\…`. Dort liegen die Spielstände dann. Abhilfe: Spiel nach
`C:\Spiele\Imperialism` verschieben bzw. neu installieren und die Spielstände mitnehmen.

## Ich möchte alles zurücksetzen

Menüpunkt **0** stellt Sicherungen wieder her, entfernt hinzugefügte Dateien, setzt den Kompatibilitätsmodus
zurück und löscht die Desktop-Verknüpfung. DirectPlay bleibt aktiviert (es schadet nicht); deaktivieren lässt es
sich unter „Windows-Features aktivieren oder deaktivieren“ → „Legacykomponenten“.
