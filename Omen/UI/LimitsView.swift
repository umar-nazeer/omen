import SwiftUI

struct LimitsView: View {
    var body: some View {
        List {
            Section("Websites") {
                Text(L("In Safari, Poleward covers listed domains and selected search queries. Pornography and casino lists are built in; you add further websites yourself.", "In Safari erfasst Poleward gelistete Domains und ausgewählte Suchanfragen. Die Listen für Pornografie und Casino sind eingebaut; weitere Websites ergänzt du selbst."))
                Text(L("With Screen Time access, Poleward also turns on Apple's filter for adult websites. It works in other browsers and in browsers inside apps too. Apple decides which sites this filter covers; Safari then offers no private browsing.", "Mit Bildschirmzeit-Zugriff schaltet Poleward zusätzlich Apples Filter für nicht jugendfreie Websites ein. Er wirkt auch in anderen Browsern und in Browsern innerhalb von Apps. Apple entscheidet, welche Seiten dieser Filter erfasst; Safari bietet dann kein privates Surfen an."))
                Text(L("Without Screen Time access, other browsers do not apply any Poleward rules. You can block a browser as a whole app.", "Ohne Bildschirmzeit-Zugriff übernehmen andere Browser keine Poleward-Regeln. Du kannst einen auswählbaren Browser als ganze App sperren."))
            }
            Section("Apps") {
                Text(L("Poleward uses Apple's Screen Time controls. Apps from the groups are blocked by name; under “More apps” you choose single apps yourself and Poleward only receives unreadable identifiers.", "Poleward verwendet Apples Bildschirmzeit. Apps aus den Gruppen werden beim Namen gesperrt; unter «Weitere Apps» wählst du einzelne Apps selbst und Poleward erhält nur nicht lesbare Kennungen."))
                Text(L("While Poleward is blocking, delete protection prevents apps from being deleted and iOS requires automatic date and time.", "Solange Poleward sperrt, verhindert der Löschschutz das Löschen von Apps und iOS verlangt die automatische Uhrzeit."))
                Text(L("iOS decides which apps can be chosen. On your own device you can revoke Screen Time access in Settings. Poleward notices this the next time it is opened and records it in the log.", "iOS entscheidet, welche Apps auswählbar sind. Auf deinem eigenen Gerät kannst du den Bildschirmzeit-Zugriff in den Einstellungen widerrufen. Poleward bemerkt das beim nächsten Öffnen und vermerkt es im Protokoll."))
            }
            Section(L("Your data", "Deine Daten")) {
                Text(L("Your selection and the log stay on your device. The password is stored in derived form in the local keychain. Poleward keeps no browsing history.", "Die Auswahl und das Protokoll bleiben auf deinem Gerät. Das Passwort liegt abgeleitet im lokalen Schlüsselbund. Poleward führt keinen Browserverlauf."))
                Text(L("To update the blocklist, Poleward fetches the public list from GitHub about once a week. No personal settings are sent.", "Für die Aktualisierung der Sperrliste ruft Poleward etwa einmal pro Woche die öffentliche Liste bei GitHub ab. Dabei werden keine persönlichen Einstellungen gesendet."))
            }
        }.navigationTitle(L("Reach and privacy", "Reichweite und Datenschutz"))
    }
}
