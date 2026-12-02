# Omen für iPhone

Omen kombiniert Safari-Sperren mit Apples Bildschirmzeit. Eine Vertrauensperson richtet ein Passwort ein. Ihr Passwort öffnet alle Omen-Sperren gemeinsam, wahlweise für 15 Minuten, 1 Stunde, 4 Stunden oder unbegrenzt. Nach Ablauf sperrt Omen wieder.

- **Safari:** 92’278 vorinstallierte Pornografie-Domains und 870 Suchregeln, verteilt auf vier Safari-Erweiterungen (drei Teile Grundbestand, eine für eigene Sperren und Suchregeln). Erfasst sind Google, Bing, DuckDuckGo, Yahoo, Brave, Ecosia, Startpage, Qwant und Yandex bei unterstützten Suchadressen. Unbekannte Inhalte können durchkommen.
- **Alle Browser:** Mit Bildschirmzeit-Zugriff schaltet Omen Apples Filter für nicht jugendfreie Websites ein. Er wirkt auch in anderen Browsern und in Browsern innerhalb von Apps. Die ersten 30 eigenen Domains gelten dort ebenfalls.
- **Apps:** Einzelne von iOS angebotene Apps sperren, Pflicht-Apps freihalten. Die Sperrliste umfasst höchstens 50 App-Tokens.
- **Härtung:** Solange Omen sperrt, verhindert der Löschschutz das Löschen von Apps und iOS verlangt die automatische Uhrzeit. Ein Protokoll hält Freigaben, Passwortereignisse und abgeschaltete Schutzbausteine fest.
- **Verwaltung:** Einträge entfernen und den Löschschutz ausschalten braucht das Passwort. Das Passwort lässt sich ändern; ohne altes Passwort gilt eine Wartefrist von 7 Tagen.
- **Aktualität:** Omen prüft die Sperrliste etwa wöchentlich bei GitHub. Bisherige Einträge bleiben erhalten.
- **Passwort:** gesalzener PBKDF2-Ableitungswert im lokalen Schlüsselbund. Fehlversuche lösen eine Wartezeit aus.
- **Eine Marke (v1.2):** Das atomare O ist Logo, App-Icon und Statusobjekt. Vier Ringsegmente stehen für die vier Safari-Erweiterungen, die Umlaufbahn für den Bildschirmzeit-Zugriff. Mint heisst bestätigt, Rot Störung, Sand gewollte Freigabe; der Zustand steht immer auch als Text da.

Grenzen: Der Bildschirmzeit-Zugriff und die Safari-Erweiterungen lassen sich auf dem eigenen iPhone in den Einstellungen abschalten. Omen bemerkt das beim nächsten Öffnen und vermerkt es im Protokoll, kann es aber nicht verhindern.

**Ausprobieren:** [Preview/Omen-Testlabor.html](Preview/Omen-Testlabor.html) per Doppelklick öffnen, auf das O tippen und mit example.org prüfen, welche Schicht greift. Die Datei läuft offline und sperrt nichts auf dem Gerät. Bilder und ein kurzer Clip liegen in [Preview/Ansichten](Preview/Ansichten).

**Stand:** Der Swift-Code ist nicht kompiliert und nicht auf einem iPhone getestet; das gilt auch für die neuen SwiftUI-Ansichten. Den ersten Build liefert GitHub Actions (siehe [START-HIER.txt](START-HIER.txt)). Die Vorschau ist im Browser geprüft, die Abläufe dazu liegen in [Tests/browser](Tests/browser).

[Start](START-HIER.txt) · [Technik](docs/TECHNIK.md) · [Gerätetest](docs/IPHONE-TESTPLAN.md) · [Prüfstand](docs/PRUEFUNGEN.md) · [Quellen und Lizenzen](docs/QUELLEN.md) · [Testergebnisse](test-results.txt)
