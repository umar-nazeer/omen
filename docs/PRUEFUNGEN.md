# Prüfstand vom 27. November 2026 (v1.2)

## Neu ausgeführt

Umgebung: Linux (Ubuntu 24.04), Chrome for Testing 153 ohne Fenster, gesteuert mit Playwright 1.63. WebGL lief über einen Software-Renderer (Mesa llvmpipe). Bedient wurde über die normalen Bedienelemente der Seite; die Skripte liegen in `Tests/browser`.

- **Python:** 41 Prüfungen bestanden ([test-results.txt](../test-results.txt)). Neu sind sechs: gleiche Zustandssätze in App und Testlabor, gleiche Masse des Zeichens in App, Website und Icon, Icon ohne Transparenz, Einzeldatei ohne Nachladen, Bestandszahlen aus den Projektdaten, Bewegung des Zeichens nur an bestätigten Änderungen.
- **Testlabor, Hauptablauf:** sechs Läufe, alle bestanden. Je 68 Prüfungen bei 1440 Pixeln, bei 390 Pixeln mit Touch, bei 390 Pixeln mit reduzierter Bewegung und bei 1440 Pixeln offline mit reduzierter Bewegung; je 67 ohne 3D-Renderer bei 1440 Pixeln und bei 390 Pixeln offline. Zusammen mit den übrigen Läufen sind das 537 Prüfungen in 11 Läufen (`python Tests/browser/alle.py`).
  Inhalt: Tipp auf das O und Explosionsansicht, Erkunden ändert keinen Zustand, Prüfung vor der Einrichtung, Einrichtung, ein Safari-Segment aus (Rot, beim Namen genannt, Befund folgt), persönliche Domain hinzufügen, Adresse davor und danach prüfen («Eigene Website-Sperre», Lichtpunkt hält am Segment), falsches Passwort (Ring und Statuszeile unverändert, Feld geleert), befristete Freigabe (Sand, Endzeit; auch der Befund bleibt ruhig und folgt ohne neue Prüfung), Fristablauf bei geschlossener App (Bildschirmzeit sperrt wieder, Safari folgt), erneuter Safari-Abgleich beim Öffnen, «Systemfilter: Ergebnis offen», Fokus nach dem Schliessen von Detailansicht und Dialog zurück am Auslöser, Ziele der drei Embleme, Bestand als Bestand beschriftet, Demo-Kennzeichnung, kein waagrechter Überlauf, keine Konsolenfehler, keine Netzanfragen der Seite.
- **Abläufe aus v1.1:** zwei Läufe mit je 46 Prüfungen (1440 Pixel; 390 Pixel mit Touch, offline), alle bestanden: Passwortregeln, vier Freigabedauern, unbegrenzte Freigabe, Wieder-Sperren ohne Passwort, Pflicht-Apps und App-Sperren, Entfernen mit Passwort, Löschschutz, Passwort ändern, Wartezeit nach fünf Fehlversuchen, Zurücksetzen nach 7 Tagen, Löschen während einer Freigabe, Neuinstallation mit bisherigem Passwort, Protokoll.
- **Präsentationsseite:** drei Läufe mit je 13 Prüfungen (1440 Pixel; 390 Pixel mit Touch, reduziert, offline; 1440 Pixel ohne 3D-Renderer), alle bestanden.
- **Gehostete Variante** (`Preview/` über einen lokalen Webserver): Daten als eigene Dateien geladen, Verknüpfungen in beide Richtungen. Einmal ausgeführt, nicht Teil von `alle.py`.
- **App-Icon:** bei 180, 120, 87, 60, 40 und 32 Pixeln angesehen (`Preview/Ansichten/App-Icon-Groessen.png`).
- **Swift-Syntax:** 30 Dateien mit einem Swift-Parser (tree-sitter) gelesen, keine Auffälligkeit. Das ist keine Typprüfung.

## Nicht ausgeführt

- **Swift-Kompilierung und Swift-Tests.** 36 Tests sind vorbereitet (27 Kernlogik, davon 9 neu für den Schnappschuss; 9 Passwort, Speicher, Protokoll). In der Arbeitsumgebung gab es keinen Swift-Compiler. Der CI-Workflow ist noch nicht gelaufen.
- **Die neuen SwiftUI-Ansichten.** Zeichen, Statuskarte und Bauteil-Ansicht wurden weder in einer Xcode-Vorschau noch im Simulator oder auf einem iPhone gesehen. Darstellung, grosse Schrift, VoiceOver und Animation sind ungeprüft.
- **Windows.** Die Einzeldatei wurde nicht auf einem Windows-PC geöffnet. Geprüft ist das Öffnen als lokale Datei ohne Netz unter Linux.
- **Andere Browser und echte Geräte.** Safari, Firefox und Edge sind ungeprüft. Die Läufe bei 390 Pixeln sind eine Emulation in Chrome, kein iPhone.
- **Grafikkarte.** Die 3D-Bühne lief nur mit Software-Renderer (rund 16 bis 20 Bilder je Sekunde). Tempo und Aussehen mit echter Grafikkarte sind ungeprüft.
- **Alles, was ein iPhone braucht:** Schlüsselbund, Safari-Regelübernahme, Bildschirmzeit-Sperren, Apples Filter, Monitor-Erweiterung, Hintergrundaktualisierung. Siehe [IPHONE-TESTPLAN.md](IPHONE-TESTPLAN.md).

## Frühere Ergebnisse

Die 45 Ablaufprüfungen vom 17. November 2026 (v1.1) wurden nicht wiederholt; ihr Prüfwerkzeug lag dem Archiv nicht bei. Sie gelten nicht als neu ausgeführt. Dieselben Abläufe sind oben mit `Tests/browser/ablauf_v11.py` neu geprüft.

Das Testlabor bildet Safari und Bildschirmzeit nach. Es beweist die Logik der Abläufe und die Regeln, nicht das Verhalten von iOS.
