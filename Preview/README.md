# Lokale Vorschau

**Testlabor:** `Omen-Testlabor.html` per Doppelklick im Browser öffnen. Die Datei enthält Regeldaten, Skripte, Schriften und Bilder und lädt nichts nach. Sie sperrt nichts auf dem Gerät. Der Stand bleibt im Browser gespeichert, bis du das Testlabor zurücksetzt.

1. Tippe auf das O oder auf «Schutz erkunden». Die Bauteile fahren auseinander: vier Ringsegmente für die vier Safari-Erweiterungen, die Umlaufbahn für den Bildschirmzeit-Zugriff. Ein Tipp auf ein Bauteil nennt seine Funktion und seinen Zustand.
2. «Adresse prüfen» schickt einen Lichtpunkt vom Adressfeld zur zuständigen Schicht. Der Befund steht sofort als Text daneben.
3. Die Schaltflächen im Prüfpult holen fehlende Einrichtungsschritte nach. Danach sperrst du example.org und prüfst erneut: der Lichtpunkt hält am Segment «Poleward Individual Blocker».

Darunter führen drei Embleme zu Grundbestand und Suchfilter, zur eigenen Website-Sperre und zur App-Auswahl. Die iPhone-Nachbildung zeigt alle Abläufe der App; daneben schaltest du, was ein Nutzer in den iPhone-Einstellungen tun könnte.

**Präsentationsseite:** `index.html` zeigt Marke, Aufbau und Bestand und führt direkt ins Testlabor. Sie rechnet nichts selbst.

**Bedienung:** Maus, Touch und Tastatur sind gleichwertig (Tab, Eingabe, Pfeiltasten drehen das O, Esc schliesst). Der Schalter «Bewegung» und die Systemeinstellung «Bewegung reduzieren» liefern feste Positionen mit denselben Texten und Aktionen. Ton ist aus, bis du ihn einschaltest. Ohne WebGL erscheint das Standbild; alles bleibt bedienbar.

**Ordner**

- `buehne/`: 3D-Bühne, flaches Zeichen, Embleme, Gestaltung, Standbild und Schriften.
- `testlabor/`: Quelle des Testlabors, mit den Daten als eigene Dateien für einen Webserver.
- `Ansichten/`: Bildschirmfotos bei 1440 und 390 Pixeln, das App-Icon in kleinen Grössen und ein Clip vom Tipp auf das O bis zum Prüfergebnis.
- `omen-neutron.png`: das Referenzbild der Marke.

`python tools/build_preview.py` erzeugt Einzeldatei und Daten neu. Der Prüfstand steht in `PRUEFUNG.txt`.
