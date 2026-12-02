import SwiftUI

struct LimitsView: View {
    var body: some View {
        List {
            Section("Websites") {
                Text("In Safari erfasst Omen gelistete Domains und ausgewählte Suchanfragen. Casino- und Gaming-Websites ergänzt du selbst.")
                Text("Mit Bildschirmzeit-Zugriff schaltet Omen zusätzlich Apples Filter für nicht jugendfreie Websites ein. Er wirkt auch in anderen Browsern und in Browsern innerhalb von Apps. Apple entscheidet, welche Seiten dieser Filter erfasst; Safari bietet dann kein privates Surfen an.")
                Text("Ohne Bildschirmzeit-Zugriff übernehmen andere Browser keine Omen-Regeln. Du kannst einen auswählbaren Browser als ganze App sperren.")
            }
            Section("Apps") {
                Text("Omen verwendet Apples Bildschirmzeit-Auswahl. Du wählst einzelne Apps selbst; iOS zeigt ihr Symbol und ihren Namen. Omen erhält nur nicht lesbare Kennungen. Deine festgelegten Pflicht-Apps bleiben frei.")
                Text("Solange Omen sperrt, verhindert der Löschschutz das Löschen von Apps und iOS verlangt die automatische Uhrzeit.")
                Text("iOS entscheidet, welche Apps auswählbar sind. Auf deinem eigenen Gerät kannst du den Bildschirmzeit-Zugriff in den Einstellungen widerrufen. Omen bemerkt das beim nächsten Öffnen und vermerkt es im Protokoll.")
            }
            Section("Deine Daten") {
                Text("Die Auswahl und das Protokoll bleiben auf deinem Gerät. Das Passwort liegt abgeleitet im lokalen Schlüsselbund. Omen führt keinen Browserverlauf.")
                Text("Für die Aktualisierung der Sperrliste ruft Omen etwa einmal pro Woche die öffentliche Liste bei GitHub ab. Dabei werden keine persönlichen Einstellungen gesendet.")
            }
        }.navigationTitle("Reichweite und Datenschutz")
    }
}
