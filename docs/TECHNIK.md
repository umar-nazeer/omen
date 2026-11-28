# Technischer Aufbau

## Schutzschichten

| Schicht | Wirkt in | Umsetzung |
|---|---|---|
| Domain- und Suchregeln | Safari | Vier Inhaltsblocker-Erweiterungen: `OmenBlocker1` bis `3` mit je rund 30’760 Domains, `OmenBlockerPersonal` mit eigenen Domains und 870 Suchregeln |
| Apples Filter für nicht jugendfreie Websites | Alle WebKit-Browser, auch in Apps | `ManagedSettingsStore.webContent.blockedByFilter = .auto(…)` mit den ersten 30 eigenen Domains |
| App-Sperren | Gewählte Apps | `shield.applications` |
| Löschschutz und automatische Uhrzeit | Ganzes Gerät | `application.denyAppRemoval`, `dateAndTime.requireAutomaticDateAndTime` |

Alle Bildschirmzeit-Einstellungen setzt `Shared/ShieldEnforcer.swift`. Sie gelten nur mit erteiltem Bildschirmzeit-Zugriff und werden bei jedem Abgleich neu gesetzt.

## Regeldateien und Speicher

Die App teilt den Grundbestand in gleich grosse Teile (`RulePlanner`). Jede Erweiterung liest ihren Regelplatz aus `OmenRuleSlot` in der Info.plist und liefert genau eine Datei.

Im App-Group-Ordner `Omen/` liegen:

- `active.json` und `pending.json`: Zeiger mit der Prüfsumme der Regeldatei je Regelplatz (`files`) und den von Safari bestätigten Prüfsummen (`confirmed`).
- `blobs/<sha256>.json`: Regeldateien, nach Inhalt benannt. Unveränderte Dateien werden nicht neu geschrieben.
- `<generation>/state.json`: der gespeicherte Stand.
- `shield.json`: kleine Beschreibung der Bildschirmzeit-Sperren für die Monitor-Erweiterung.
- `journal.json`: Protokoll und zuletzt beobachteter Zustand der Schutzbausteine.

Eine Änderung wird vorbereitet (`stage`), von Safari nur für geänderte und aktivierte Erweiterungen neu geladen und dann übernommen (`commit`). Eine neue eigene Website betrifft so nur die kleine persönliche Datei. Beim Start lädt Omen Safari nicht mehr pauschal neu, sondern holt nur nach, was unbestätigt ist: nach einer Unterbrechung oder wenn eine Erweiterung bei der letzten Änderung deaktiviert war. Vor der Einrichtung gilt der mitgelieferte Bestand `ContentBlocker/rules-<Platz>.json`. Eine Freigabe liefert in allen Erweiterungen einen neutralen Regelsatz.

Das Regelmuster je Domain lautet `^https?://([^/?#]*[.@])?domain\.tld\.?([:/?#].*)?$`. Swift (`SafariRuleCompiler.pattern`) und Python (`tools/prepare_data.py`) erzeugen dasselbe Muster; ein Test vergleicht beide.

## Befristete Freigabe

Die Freigabe speichert ihr Ende in `releasedUntil` und meldet es über DeviceActivity an. Die Erweiterung `OmenMonitor` setzt nach Ablauf die Bildschirmzeit-Sperren wieder, auch ohne geöffnete App. Die Safari-Regeln folgen beim nächsten Öffnen von Omen. iOS verlangt mindestens 15 Minuten. Eine laufende Freigabe lässt sich ohne Passwort weder verlängern noch entfristen.

## Passwort

PBKDF2-HMAC-SHA256 mit 600’000 Runden und 32 Byte Salt im Schlüsselbund. Ab fünf Fehlversuchen gilt eine wachsende Wartezeit. Ohne altes Passwort startet eine Anfrage die Wartefrist von 7 Tagen; die richtige Passworteingabe löscht die Anfrage. Der Schlüsselbundeintrag überlebt das Löschen der App: eine Neuinstallation verlangt das bisherige Passwort und wird im Protokoll als Warnung vermerkt.

## Listen-Update

`ListUpdater` holt die Liste von einer festen GitHub-Revision, prüft Lizenz und Pflichteinträge und lehnt unvollständige Listen ab. Omen prüft beim Öffnen, wenn die letzte Prüfung älter als 7 Tage ist, und zusätzlich über eine Hintergrundaktualisierung (`BGAppRefreshTask`). Bisherige Einträge bleiben erhalten.

## Zustand lesen: ein Schnappschuss

`Omen/Core/ProtectionSnapshot.swift` liest den Zustand an einer Stelle. Aus Einrichtung, Freigabe, Safari-Status je Regelplatz, bestätigten Regelplätzen und Bildschirmzeit-Zugriff entstehen fünf Bauteile mit Ton, Satz und Funktion, dazu Überschrift und Erklärung. Die Datei braucht nur Foundation und läuft in den Swift-Kerntests ohne iPhone.

| Ton | Bedeutung | Farbe |
|---|---|---|
| Bestätigt | Vom Modell bestätigte Konfiguration | Mint |
| Störung | Eingerichtet, aber ein Baustein fehlt | Rot |
| Freigegeben | Gewollte Freigabe, mit Endzeit oder unbegrenzt | Sand |
| Offen | Aktiv oder unterwegs, noch nicht bestätigt | Eisblau |
| Nicht eingerichtet | Vor der Einrichtung | Grau |

Jeder Ton hat zusätzlich ein eigenes Symbol und steht als Satz da. Ein Safari-Bauteil ohne gemeldeten Status gilt als offen, nicht als bestätigt.

Zwischenzustand nach Fristablauf: Steht die Freigabe noch im gespeicherten Stand, ihr Ende ist aber vorbei, meldet der Schnappschuss «Frist abgelaufen». Die Bildschirmzeit gilt dann bereits wieder als gesetzt (`AppModel.applyShields`), die Safari-Segmente bleiben offen, bis Omen die Regeln neu geladen hat. Sichtbar ist das, solange der Abgleich nach dem Öffnen läuft oder wenn er scheitert.

Das Testlabor liest denselben Zustand mit denselben Sätzen (`layerStates`, `lageJetzt` und `erklaerung` in `Preview/testlabor/index.html`). `Tests/test_pipeline.py` vergleicht die Texte.

## Statusobjekt und Marke

Das atomare O ist Logo, App-Icon und Statusobjekt. Seine Masse stehen an drei Stellen und werden per Test verglichen: `Omen/UI/OmenMark.swift` (SwiftUI), `Preview/buehne/omen-zeichen.js` (SVG) und `tools/make_app_icon.py` (Icon).

- `OmenMark`: je ein Ringsegment pro Safari-Erweiterung, die Umlaufbahn für den Bildschirmzeit-Zugriff. Ein fehlendes Segment rückt aus dem Ring und bleibt gestrichelt offen; ohne Zugriff bleibt die Bahn ein Bogen. Das Zeichen liest nur den Schnappschuss. Seine Bewegung hängt an dessen Wert, also an der bestätigten Änderung: `verify` wirft vor `commit`, ein falsches Passwort erreicht `adopt` nicht und der Ring bleibt stehen. «Bewegung reduzieren» schaltet die Animation ab.
- `ProtectionStatusCard` (Übersicht): zuerst Überschrift und Erklärung, dann das O als Schaltfläche zur Bauteil-Ansicht mit den Namen der offenen Bauteile, dann jede Schicht als Zeile. Bei sehr grosser Schrift steht das Zeichen über dem Text. Während einer Freigabe steht «Alle Omen-Sperren aktivieren» direkt in der Karte.
- `ProtectionStatusRow` (Verwaltung): derselbe Zustand kompakt über den Eingabefeldern. Dort zeigt sich, was eine Passworteingabe bewirkt hat.
- `ProtectionDetailView`: Funktion und Zustand je Bauteil. Antippen hebt das Bauteil im Zeichen hervor. Die Ansicht ändert weder Berechtigung noch Sperre.
- `OmenTheme`: Die Statusfläche ist in beiden Erscheinungsbildern Graphit. Listen, Formulare und Protokoll bleiben Systemflächen und folgen hell und dunkel.
- App-Icon: geschlossener Stahlring, Glaskern und eine eisblaue Umlaufbahn, die hinten hinter dem Ring und vorne davor läuft. Die Fugen der vier Segmente entfallen im Icon, damit es bei 32 Pixeln lesbar bleibt (`Preview/Ansichten/App-Icon-Groessen.png`).

## Vorschau im Browser

- `Preview/buehne/omen-szene.js`: 3D-Bühne mit WebGL 1 ohne Bibliothek. Kern, vier Ringsegmente und Umlaufbahnen sind getrennte Körper mit Tiefenpuffer; gebürstetes Metall, dunkles Glas und der schmale eisblaue Lichtstreifen entstehen im Shader. Ohne WebGL oder nach einem Kontextverlust zeigt die Bühne das Standbild; alle Funktionen bleiben bedienbar.
- `omen-buehne.js`: Übersicht und Explosionsansicht, Beschriftungen als Schaltflächen, Lichtpunkt, Tastatur und Fokus, Pause im Hintergrund und ausserhalb des Bildschirms, Schalter für Bewegung und Ton. Ton ist standardmässig aus.
- `omen-zeichen.js`, `omen-embleme.js`, `omen.css`: flaches Zeichen, die drei Embleme, Gestaltung und Schriften.
- `Preview/testlabor/index.html`: das Testlabor. Zustand und Regelprüfung (`testUrl`) gibt es genau einmal; Bühne, Prüfpult und iPhone-Nachbildung lesen daraus. Animiert wird nur auf «Adresse prüfen»; der Befund als Text folgt jeder Zustandsänderung sofort.
- `tools/build_preview.py` bettet Daten, Skripte, Schriften und Bilder in `Preview/Omen-Testlabor.html` ein und bricht ab, wenn die Datei noch etwas nachladen würde. `tools/make_stage_assets.py` schneidet das Standbild aus `Preview/omen-neutron.png`.
- `Tests/browser/`: Abläufe über die normalen Bedienelemente, Bildschirmfotos und Clip (`README.md` dort).

## Projekt und Build

`tools/make_xcode_project.py` erzeugt das Xcode-Projekt mit sieben Targets und nimmt alle Swift-Dateien unter `Omen/` und `Shared/` auf; neue Ansichten brauchen keinen Handgriff im Projekt. Die Zahl der Grundbestand-Erweiterungen steht als `SHARDS` in `tools/prepare_data.py`. `tools/make_app_icon.py` zeichnet das Icon. `.github/workflows/ci.yml` baut und testet auf GitHub ohne Signierung. Version 1.2, Build 3.

## Nicht geprüft

Kompilierung, Sperrwirkung, das Verhalten von Apples Filter, ein Abbruch während des Umschaltens, die Monitor-Erweiterung und der Widerruf der Berechtigung müssen im CI-Build und auf einem echten iPhone geprüft werden. Safari und Managed Settings bieten keine gemeinsame Systemtransaktion.

Die SwiftUI-Ansichten von v1.2 (Zeichen, Statuskarte, Bauteil-Ansicht) sind geschrieben, aber weder kompiliert noch in Vorschau, Simulator oder auf einem iPhone gesehen. Darstellung, grosse Schrift, VoiceOver und Bewegung sind dort zu prüfen; die Dateien enthalten dafür Xcode-Vorschauen mit Beispielzuständen.
