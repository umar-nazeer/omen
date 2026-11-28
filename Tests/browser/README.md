# Abläufe im Browser

Diese Skripte bedienen die Vorschau wie ein Besucher: Klicks, Tastatur, Eingabefelder. Sie prüfen Zustand, Texte und Fokus und schreiben Konsolenmeldungen und Netzanfragen der Seite mit.

    pip install playwright
    python Tests/browser/alle.py

Gebraucht wird ein Chrome oder Chromium: zuerst die Variable `OMEN_CHROME` (Pfad zur Programmdatei), sonst ein installiertes Google Chrome, sonst `playwright install chromium`. Alles läuft lokal und kostenlos.

| Skript | Inhalt |
|---|---|
| `alle.py` | Alle Läufe nacheinander, mit Übersicht am Ende |
| `ablauf_testlabor.py` | Bühne und Explosionsansicht, Fokus, Prüfung vor und nach der Einrichtung, ein Safari-Segment aus, persönliche Domain, falsches Passwort, befristete Freigabe, Ablauf mit erneutem Safari-Abgleich, Embleme |
| `ablauf_v11.py` | Abläufe aus v1.1: vier Freigabedauern, Pflicht-Apps und App-Sperren, Löschschutz, Passwort ändern, Wartezeit nach Fehlversuchen, Zurücksetzen nach 7 Tagen, Löschen und Neuinstallation, Protokoll |
| `ablauf_praesentation.py` | Präsentationsseite: Bühne, Bestand, Wege ins Testlabor |
| `ansichten.py` | Bildschirmfotos für `Preview/Ansichten` |
| `clip.py` | Clip vom Tipp auf das O bis zum Prüfergebnis, Bild für Bild mit gestellter Uhr; braucht zusätzlich ffmpeg |

Einzelner Lauf: `python Tests/browser/ablauf_testlabor.py 390 844 touch reduziert`. Schalter: `touch`, `reduziert` (Bewegung reduzieren), `offline`, `ohnegl` (ohne 3D-Renderer).

**Grenzen:** Die Läufe prüfen die Nachbildung im Browser, nicht iOS. Sie ersetzen weder den Xcode-Build noch ein iPhone. In der CI laufen sie nicht mit: `python -m unittest` findet sie absichtlich nicht, weil sie einen Browser brauchen.
