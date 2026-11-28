# Filterquellen und Abdeckung

Abruf: 31. Oktober 2026. Der lizenzierte Snapshot wurde um 12:42:25 UTC abgerufen. Details und SHA-256-Werte stehen in `Omen/Resources/Data/source-manifest.json`. Die bearbeitete Domainliste liegt als `DataAudit/baseline-domains.txt` bei und wird nicht in die App gepackt.

## Mitgelieferte Daten

HaGeZi NSFW, Revision `a0b7b67e62ae89b3b3daac013bf68c7ac2d5c521`: **92 280** Quelldomains. Die pauschalen Einträge `onlyfans.com` und `fansly.com` wurden bewusst ausgeschlossen, da es gemischte Plattformen sind. Es verbleiben **92 278** eindeutige Domains. Die sechs verlangten Beispiele und `toppornsites.com` sind enthalten. Omen ergänzt die Domainregeln um 870 eigene Suchregeln einschliesslich des harmlosen Testworts. Die Regeln sind auf vier Safari-Erweiterungen verteilt; Details und Prüfsummen je Datei stehen im Manifest unter `ruleFiles`.

Die vollständige Originalquelle, die bearbeitete Domainliste und die vollständige GPL-3.0-Lizenz liegen bei. Der Herausgeber veröffentlicht seine Listen ausdrücklich unter GPL-3.0. Die Änderungen bestehen aus Normalisierung, Entdoppelung, dokumentierten Plattform-Ausschlüssen und der Umwandlung in Safari-Regeln; der entsprechende Transformationscode ist enthalten. Eine spätere öffentliche/App-Store-Distribution erfordert eine gesonderte Prüfung der Lizenzbedingungen und der verwendeten Assets. Hier wurde nichts veröffentlicht.

- [HaGeZi-Projekt und Lizenzhinweise](https://github.com/hagezi/dns-blocklists)
- [Unveränderlicher NSFW-Snapshot](https://raw.githubusercontent.com/hagezi/dns-blocklists/a0b7b67e62ae89b3b3daac013bf68c7ac2d5c521/wildcard/nsfw-onlydomains.txt)
- [Lizenz derselben Revision](https://github.com/hagezi/dns-blocklists/blob/a0b7b67e62ae89b3b3daac013bf68c7ac2d5c521/LICENSE)
- [Public Suffix List](https://publicsuffix.org/list/public_suffix_list.dat), vollständig beigefügt unter MPL-2.0. Sie ist keine Pornografieliste, sondern verhindert zu breite Domain-Eingaben.

Einzelne gelistete Blog-/Hosting-Unterdomains können gesperrt werden, ohne die gesamte gemeinsame Plattform zu sperren. Normale Kontrollseiten wie Apple, SBB, Wikipedia und Google sind im lokalen Abgleich nicht erfasst. Das ist keine Garantie gegen sämtliche Fehlklassifizierungen der Quelle oder Apples Filter.

## Referenzverzeichnis

Die öffentlich erreichbare [Startübersicht](https://toppornsites.com/) wurde vollständig im HTML ausgewertet: **224 Anbieter-/Link-Einträge aus 35 Kategorien**, darunter Videos, Premium, Cams, Bilder, Animationen und KI-Angebote. Mehrfachnennungen eines Anbieters in unterschiedlichen Kategorien sind möglich.

Die Robots-Datei und die öffentlich verlinkte [Rechtsseite](https://toppornsites.com/legal/) wurden geprüft. Die Robots-Datei untersagte die gelesenen Übersichten nicht; das ist keine Nutzungslizenz. Es wurde keine offene Datenlizenz gefunden. Deshalb wird das Verzeichnis als privater Metadaten-Abgleich verwendet; seine redaktionellen Inhalte und Rangfolge werden nicht als Produktdaten übernommen. Eine allgemeine rechtliche Freigabe für die Weiterveröffentlichung dieses Verzeichnisses wird nicht behauptet.

`/sitemap.xml` lieferte 404. Die öffentlich erreichbare WordPress-Sitemap listete 35 zusätzliche Kategorieübersichten; **alle 35 lieferten beim tatsächlichen Abruf HTTP 404**. Ihre URLs und Fehler stehen im Audit. Die Bookmark-Sitemap enthält einzelne Review-Seiten; sie wurde zur Einordnung gelesen, die 226 Einzelreviews wurden nicht als zusätzliche Übersichtsseiten abgerufen. Nicht erreichbare Inhalte werden nicht als geprüft bezeichnet. Es wurden keine Zugangssperren umgangen.

Bei 20 auffälligen Affiliate-/Weiterleitungslinks wurden ausschliesslich HTTP-HEAD-Antworten geprüft. 17 Prüfungen endeten mit einer auswertbaren Antwort, drei mit 405/404. Eine 200-Antwort beweist keine Auflösung eines JavaScript-Redirects: `awejmp.com` blieb beispielsweise auf dem Weiterleitungsdienst selbst. Dieser Dienst wird nicht pauschal übernommen. Verifizierte HTTP-Ketten sind im Bericht enthalten, unklare Ziele bleiben offen.

| Audit-Kategorie | Einträge |
|---|---:|
| Ziel/Link durch lizenzierten Bestand abgedeckt | 199 |
| Shop oder redaktionelles Angebot, nicht als Pornoanbieter klassifiziert | 10 |
| Nur im Verzeichnis; keine unabhängige Lizenzgrundlage für Übernahme festgestellt | 7 |
| Weiterleitung technisch unaufgelöst | 3 |
| Gemischte Plattform oder gemeinsamer Weiterleitungsdienst | 5 |

Die sieben separat dokumentierten Kandidaten sind `animatorhub.ai`, `dondi.ai`, `findafuckbuddy.net`, `fling.com`, `flirt.com`, `freelocalsex.net` und `myspicyvanilla.com`. Darunter sind auch Dating-/Chatangebote; die Kategorisierung im Verzeichnis allein belegt nicht jeden konkreten Inhalt. Sie wurden nicht stillschweigend als abgedeckt ausgegeben.

**Die Anforderung, jeden Verzeichniseintrag zweifelsfrei als gesperrten Anbieter zu übernehmen, ist damit nicht vollständig erfüllt.** Die Gründe sind dokumentiert: fehlende zusätzliche Seiten, unaufgelöste Ziele, gemischte Plattformen und fehlende Lizenzklärung. Apples automatischer Filter könnte einzelne offene Kandidaten erfassen; das wurde nicht getestet.

`DataAudit/provider-coverage.csv` enthält für jeden Eintrag Linkdomain, ermitteltes Ziel, Status und gegebenenfalls die tatsächlich abdeckende Domain. Eine technisch unaufgelöste Weiterleitung kann dennoch bereits über ihre Linkdomain abgedeckt sein; hierfür ist die Spalte `covered_by` massgeblich. `directory-audit.json` und `redirect-resolution.json` enthalten die nachvollziehbaren Metadaten. Keine Bilder, Videos oder redaktionellen Beschreibungen wurden mitgeliefert.

## App-Icon

Das App-Icon (`AppIcon.appiconset/icon-1024.png`) ist eine eigene Grafik aus `tools/make_app_icon.py`: ein Stahlring mit Glaskern und einer eisblauen Umlaufbahn auf Graphit. Es verwendet weder Vorlage noch Bildmaterial; die Masse entsprechen dem Zeichen in der App. Das frühere Icon mit Mond und Bergen entfällt.

## Logo und Standbild

`Preview/omen-neutron.png` ist das vom Nutzer bereitgestellte Referenzbild der Marke: das Atom als O, daneben der Schriftzug «MEN». Es liegt unverändert bei. `Preview/buehne/logo.webp` und `men.webp` sind Ausschnitte daraus (`tools/make_stage_assets.py`): zugeschnitten, auf den Graphitgrund gerechnet und am Rand ausgeblendet. Herkunft und Lizenz des Referenzbilds sind in diesem Projekt nicht belegt. Vor einer Veröffentlichung ist das zu klären. Die 3D-Bühne, das flache Zeichen und das App-Icon sind eigener Code und kommen ohne das Bild aus.

Das frühere vorläufige Logo (`OmenLogo.imageset`, mit Wasserzeichen) ist aus dem Projekt entfernt. Die App zeichnet ihr Zeichen selbst (`Omen/UI/OmenMark.swift`).

## Schriften der Vorschau

In `Preview/buehne/schriften/` und eingebettet in `Preview/Omen-Testlabor.html` liegt jeweils der lateinische Zeichensatz aus den Fontsource-Paketen (Version 5.3.0):

- Sofia Sans und Sofia Sans Semi Condensed (variabel), Copyright 2019 The Sofia Sans Project Authors, SIL Open Font License 1.1
- IBM Plex Mono 400 und 500, Copyright 2017 IBM Corp., SIL Open Font License 1.1

Die Lizenztexte liegen als `OFL-*.txt` daneben. Die App selbst verwendet nur Systemschriften.

## Gestaltungsreferenzen

Die im Auftrag genannten Seiten (SoBra, Spline, Lusion, Apple Human Interface Guidelines) dienten als Hinweis auf Interaktionsprinzipien. Von dort stammen weder Code noch Grafik, Texte oder Bewegungsabläufe. Für v1.2 wurde nichts gekauft, kein Konto verbunden, kein Bild oder Video extern erzeugt und nichts veröffentlicht.
