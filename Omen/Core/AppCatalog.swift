import Foundation

/// Eine bekannte App mit ihrer Kennung im App Store.
struct CatalogApp: Equatable, Identifiable {
    var name: String
    var bundle: String
    var id: String { bundle }
}

/// Eine Gruppe bekannter Apps, die Poleward beim Namen sperren kann.
struct CatalogGroup: Equatable, Identifiable {
    var id: String
    var title: String
    var subtitle: String
    var apps: [CatalogApp]
}

/// Bekannte Apps nach Gruppen. Die Kennungen sind die Bundle-IDs der iPhone-Apps; eine falsche oder
/// veraltete Kennung sperrt nichts, deshalb zeigt die Oberfläche immer den Hinweis, das Ergebnis zu prüfen.
enum AppCatalog {
    static var groups: [CatalogGroup] { [
        CatalogGroup(id: "social", title: "Social Media",
                     subtitle: L("Feeds, channels and private messages show the same content as the blocked websites.", "Feeds, Kanäle und private Nachrichten zeigen dieselben Inhalte wie die gesperrten Websites."),
                     apps: [CatalogApp(name: "Instagram", bundle: "com.burbn.instagram"),
                            CatalogApp(name: "TikTok", bundle: "com.zhiliaoapp.musically"),
                            CatalogApp(name: "X", bundle: "com.atebits.Tweetie2"),
                            CatalogApp(name: "Snapchat", bundle: "com.toyopagroup.picaboo"),
                            CatalogApp(name: "Discord", bundle: "com.hammerandchisel.discord"),
                            CatalogApp(name: "Reddit", bundle: "com.reddit.Reddit"),
                            CatalogApp(name: "Telegram", bundle: "ph.telegra.Telegraph"),
                            CatalogApp(name: "Facebook", bundle: "com.facebook.Facebook"),
                            CatalogApp(name: "Threads", bundle: "com.burbn.barcelona"),
                            CatalogApp(name: "Twitch", bundle: "tv.twitch")]),
        CatalogGroup(id: "games", title: "Games",
                     subtitle: L("Games with prize wheels, loot boxes and rewards by the minute pull like a casino.", "Spiele mit Glücksrad, Lootboxen und Belohnungen im Minutentakt ziehen wie ein Casino."),
                     apps: [CatalogApp(name: "Roblox", bundle: "com.roblox.robloxmobile"),
                            CatalogApp(name: "Clash of Clans", bundle: "com.supercell.magic"),
                            CatalogApp(name: "Clash Royale", bundle: "com.supercell.scroll"),
                            CatalogApp(name: "Brawl Stars", bundle: "com.supercell.laser"),
                            CatalogApp(name: "Candy Crush", bundle: "com.midasplayer.apps.candycrushsaga"),
                            CatalogApp(name: "Coin Master", bundle: "com.moonactive.coinmaster"),
                            CatalogApp(name: "Monopoly Go", bundle: "com.scopely.monopolygo"),
                            CatalogApp(name: "PUBG Mobile", bundle: "com.tencent.ig"),
                            CatalogApp(name: "Call of Duty", bundle: "com.activision.callofduty.shooter"),
                            CatalogApp(name: "EA FC Mobile", bundle: "com.ea.ios.fifamobile")]),
        CatalogGroup(id: "entertainment", title: L("Entertainment", "Unterhaltung"),
                     subtitle: L("Series and videos without end: one episode quickly turns into a whole night.", "Serien und Videos ohne Ende: eine Folge wird schnell zur ganzen Nacht."),
                     apps: [CatalogApp(name: "YouTube", bundle: "com.google.ios.youtube"),
                            CatalogApp(name: "Netflix", bundle: "com.netflix.Netflix"),
                            CatalogApp(name: "Disney+", bundle: "com.disney.disneyplus"),
                            CatalogApp(name: "Paramount+", bundle: "com.cbsvideo.app"),
                            CatalogApp(name: "Prime Video", bundle: "com.amazon.aiv.AIVApp"),
                            CatalogApp(name: "Apple TV", bundle: "com.apple.tv"),
                            CatalogApp(name: "Crunchyroll", bundle: "com.crunchyroll.iphone")]),
        CatalogGroup(id: "browser", title: "Browser",
                     subtitle: L("In other browsers only Apple's filter applies, not your lists. Without them Safari is the only way.", "In anderen Browsern greift nur Apples Filter, nicht deine Listen. Ohne sie bleibt Safari der einzige Weg."),
                     apps: [CatalogApp(name: "Chrome", bundle: "com.google.chrome.ios"),
                            CatalogApp(name: "Firefox", bundle: "org.mozilla.ios.Firefox"),
                            CatalogApp(name: "Edge", bundle: "com.microsoft.msedge"),
                            CatalogApp(name: "Brave", bundle: "com.brave.ios.browser"),
                            CatalogApp(name: "Opera", bundle: "com.opera.OperaTouch"),
                            CatalogApp(name: "DuckDuckGo", bundle: "com.duckduckgo.mobile.ios")])
    ] }

    /// Alle Kennungen des Katalogs.
    static var known: Set<String> { Set(groups.flatMap { $0.apps.map { $0.bundle } }) }

    /// Name einer Kennung; die Kennung selbst, wenn der Katalog sie nicht kennt.
    static func name(of bundle: String) -> String {
        for group in groups { if let app = group.apps.first(where: { $0.bundle == bundle }) { return app.name } }
        return bundle
    }
}
