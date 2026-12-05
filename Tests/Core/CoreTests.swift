import XCTest
#if canImport(OmenCore)
@testable import OmenCore
#else
@testable import Omen
#endif

final class CoreTests: XCTestCase {
    /// Die Erwartungen unten sind deutsch; die Sprache wird dafür fest gesetzt.
    override func setUp() { super.setUp(); AppLanguage.current = .german }
    override func tearDown() { AppLanguage.current = .english; super.tearDown() }

    func testEnglishIsTheDefaultAndGermanCanBeChosen() {
        AppLanguage.current = .english
        XCTAssertEqual(L("Blocked", "Gesperrt"), "Blocked")
        XCTAssertEqual(ProtectionStreak.label(days: 12), "12 days protected")
        XCTAssertEqual(Milestone.sentence(days: 0), "7 days left until 1 week.")
        XCTAssertEqual(PartTone.allCases.map({ $0.word }), ["Confirmed", "Fault", "Unlocked", "Open", "Not set up"])
        AppLanguage.current = .german
        XCTAssertEqual(L("Blocked", "Gesperrt"), "Gesperrt")
        XCTAssertEqual(ProtectionStreak.label(days: 12), "12 Tage geschützt")
        XCTAssertEqual(AppLanguage.allCases.map({ $0.name }), ["English", "Deutsch"])
    }
    let normalizer = DomainNormalizer(suffixes: PublicSuffixes(text: "com\norg\nch\nde\nuk\nco.uk\n*.ck\n!www.ck\n"))
    func baseline(_ domains: Set<String>) -> Baseline { Baseline(domains: domains, retrievedAt: Date(timeIntervalSince1970: 0), sourceVersion: "test", sourceSHA256: "test") }

    func testFullURLCaseWWWAndPaths() throws {
        XCTAssertEqual(try normalizer.normalize(" HTTPS://WWW.Example.COM:443/a?b=c#d "), "example.com")
        XCTAssertEqual(try normalizer.normalize("video.example.com/a"), "video.example.com")
        XCTAssertEqual(try normalizer.normalize("example.com."), "example.com")
    }
    func testInternationalDomain() throws {
        XCTAssertEqual(try normalizer.normalize("https://bücher.de/lesen"), "xn--bcher-kva.de")
        XCTAssertEqual(try normalizer.normalize("xn--bcher-kva.de"), "xn--bcher-kva.de")
    }
    func testWWWThatIsPartOfRegistrableDomainIsPreserved() throws {
        XCTAssertEqual(try normalizer.normalize("www.ck"), "www.ck")
    }
    func testInvalidInputsAndPublicSuffixes() {
        for value in ["", "a b.com", "*.example.com", "co.uk", "https://user:password@example.com", "127.0.0.1", "http://[::1]", "ftp://example.com", "a..com", "-abc.com", "example.com:70000", "x.ck", "https://example.com\\@allowed.com"] {
            XCTAssertThrowsError(try normalizer.normalize(value), value)
        }
    }
    func testDomainBoundaries() {
        XCTAssertTrue(DomainNormalizer.covers("example.com", "a.example.com"))
        XCTAssertFalse(DomainNormalizer.covers("example.com", "notexample.com"))
        XCTAssertFalse(DomainNormalizer.covers("example.com", "example.com.evil.test"))
    }
    func testImportDeduplicatesAndRejectsPartialInput() throws {
        let importer = BlocklistImporter(normalizer: normalizer, excludedPlatforms: [])
        XCTAssertEqual(try importer.parse(Data("# Source\nEXAMPLE.COM\nwww.example.com\n".utf8), minimum: 1), ["example.com"])
        XCTAssertThrowsError(try importer.parse(Data("example.com\nhttps://bad.com/path".utf8), minimum: 1))
        XCTAssertThrowsError(try importer.parse(Data("# empty".utf8), minimum: 1))
    }
    func testSharedHostExclusionDoesNotLoseIsolatedTenant() throws {
        let importer = BlocklistImporter(normalizer: normalizer, excludedPlatforms: ["tumblr.com", "onlyfans.com"])
        let domains = try importer.parse(Data("onlyfans.com\ntumblr.com\nexample.tumblr.com".utf8), minimum: 1)
        XCTAssertEqual(domains, ["example.tumblr.com"])
    }
    func testUpdateRetainsPreviousDomainsAndPersonalPolicy() {
        let old = baseline(["old.com"]), new = baseline(["new.com"])
        let merged = BaselineMerge.replacing(old: old, with: new, approveRemovals: false)
        XCTAssertTrue(merged.allDomains.isSuperset(of: ["old.com", "new.com"]))
        XCTAssertTrue(BaselineMerge.replacing(old: old, with: new, approveRemovals: true).allDomains.contains("new.com"))
        XCTAssertFalse(BaselineMerge.replacing(old: old, with: new, approveRemovals: true).allDomains.contains("old.com"))
    }
    func testWeakeningsRequirePassword() {
        var old = ProtectionPolicy(); old.manualDomains = ["example.com"]
        var changed = old; changed.manualDomains = ["sub.example.com"]
        XCTAssertThrowsError(try MutationGuard.check(old: old, new: changed, authenticated: false))
        changed = old; changed.adminInitialized = false
        var initialized = old; initialized.adminInitialized = true
        XCTAssertThrowsError(try MutationGuard.check(old: initialized, new: changed, authenticated: false))
        changed = old; changed.paused = true
        XCTAssertNoThrow(try MutationGuard.check(old: old, new: changed, authenticated: true))
        XCTAssertThrowsError(try MutationGuard.check(old: old, new: changed, authenticated: false))
    }
    func testStrengtheningAndReorderingBeyondFiftyDomains() throws {
        var old = ProtectionPolicy(); old.manualDomains = (0..<60).map { "site\($0).com" }
        var next = old; next.manualDomains.append("extra.com")
        XCTAssertNoThrow(try MutationGuard.check(old: old, new: next, authenticated: false))
        let rules = try SafariRuleCompiler.compile(baseline: baseline([]), policy: next, searchRules: [])
        XCTAssertTrue(rules.contains { $0.trigger.urlFilter == SafariRuleCompiler.pattern("extra.com") })
        XCTAssertTrue(rules.contains { $0.trigger.urlFilter == SafariRuleCompiler.pattern("site59.com") })
        next.manualDomains.reverse()
        XCTAssertNoThrow(try MutationGuard.check(old: old, new: next, authenticated: false))
    }
    func testRuleBoundariesAndSearch() throws {
        var policy = ProtectionPolicy(); policy.manualDomains = ["example.com"]
        let search = ContentRule(trigger: .init(urlFilter: "example-search"), action: .init(type: "block"))
        let rules = try SafariRuleCompiler.compile(baseline: baseline([]), policy: policy, searchRules: [search])
        XCTAssertTrue(rules.contains(search))
        let expression = try NSRegularExpression(pattern: SafariRuleCompiler.pattern("example.com"), options: .caseInsensitive)
        func matches(_ text: String) -> Bool { expression.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil }
        XCTAssertTrue(matches("https://a.example.com.:8443/path"))
        XCTAssertTrue(matches("https://user:pass@example.com/path"))
        XCTAssertFalse(matches("https://notexample.com/"))
        XCTAssertFalse(matches("https://example.com.evil.test/"))
        XCTAssertTrue(rules.allSatisfy { $0.action.type == "block" })
    }
    func testCapacityRejectsInsteadOfTruncation() {
        let domains = Set((0..<150_001).map { "test\($0).com" })
        XCTAssertThrowsError(try SafariRuleCompiler.compile(baseline: baseline(domains), policy: ProtectionPolicy(), searchRules: []))
        var paused = ProtectionPolicy(); paused.paused = true
        XCTAssertThrowsError(try SafariRuleCompiler.compile(baseline: baseline(domains), policy: paused, searchRules: []))
    }
    func testGlobalReleaseAndDuplicates() throws {
        var policy = ProtectionPolicy()
        policy.paused = true
        let rules = try SafariRuleCompiler.compile(baseline: baseline(["example.com"]), policy: policy, searchRules: [])
        XCTAssertEqual(rules.count, 1)
        XCTAssertFalse(rules[0].trigger.urlFilter.contains("example"))
        policy.manualDomains = ["example.com", "example.com"]
        XCTAssertThrowsError(try policy.validated())
    }
    func testRulesAreSplitAcrossExtensionsWithoutLoss() throws {
        let domains = Set((0..<10).map { "site\($0).com" })
        var policy = ProtectionPolicy(); policy.manualDomains = ["personal.com", "site3.com"]
        let search = ContentRule(trigger: .init(urlFilter: "example-search"), action: .init(type: "block"))
        let plan = try RulePlanner.plan(baseline: baseline(domains), policy: policy, searchRules: [search], shards: 3)
        XCTAssertEqual(Set(plan.keys), ["1", "2", "3", "personal"])
        XCTAssertEqual(RulePlanner.slots(shards: 3), ["1", "2", "3", "personal"])
        let expected = baseline(domains).allDomains
        let sharded = (1...3).flatMap { plan[String($0)] ?? [] }
        XCTAssertEqual(Set(sharded.map(\.trigger.urlFilter)), Set(expected.map { SafariRuleCompiler.pattern($0) }))
        XCTAssertEqual(sharded.count, expected.count)
        XCTAssertLessThanOrEqual((plan["1"]?.count ?? 0) - (plan["3"]?.count ?? 0), expected.count / 3 + 1)
        // Personal extension: only domains the baseline lacks, plus the search rules.
        XCTAssertEqual(plan["personal"], [SafariRuleCompiler.block("personal.com"), search])
    }
    func testCasinoListTakesTheLastListSlot() throws {
        let domains = Set((0..<10).map { "site\($0).com" })
        let casino = CasinoList(domains: ["zocken.com", "abc-bets.com"],
                                rules: [ContentRule(trigger: .init(urlFilter: "^https?://[^/?#]*casino"), action: .init(type: "block"))])
        XCTAssertEqual(casino.contentRules.count, 3)
        XCTAssertEqual(casino.contentRules.first, SafariRuleCompiler.block("abc-bets.com"))
        let plan = try RulePlanner.plan(baseline: baseline(domains), policy: ProtectionPolicy(), searchRules: [], shards: 3,
                                        casino: casino.contentRules)
        XCTAssertEqual(Set(plan.keys), ["1", "2", "3", "personal"])
        XCTAssertEqual(RulePlanner.casinoSlot(shards: 3), "3")
        XCTAssertEqual(plan["3"], casino.contentRules)
        // Die Liste verteilt sich vollständig auf die Plätze davor.
        let listed = (plan["1"] ?? []) + (plan["2"] ?? [])
        XCTAssertEqual(Set(listed.map(\.trigger.urlFilter)), Set(baseline(domains).allDomains.map { SafariRuleCompiler.pattern($0) }))
        // Eine leere Casino-Liste lässt die Erweiterung gültig, aber wirkungslos.
        let empty = try RulePlanner.plan(baseline: baseline(domains), policy: ProtectionPolicy(), searchRules: [], shards: 3, casino: [])
        XCTAssertEqual(empty["3"], [SafariRuleCompiler.neutralRule])
        var paused = ProtectionPolicy(); paused.paused = true
        let released = try RulePlanner.plan(baseline: baseline(domains), policy: paused, searchRules: [], shards: 3, casino: casino.contentRules)
        XCTAssertTrue(released.values.allSatisfy { $0 == [SafariRuleCompiler.neutralRule] })
    }
    func testCallToActionSaysWhatToDo() {
        XCTAssertEqual(snapshot(facts()).callToAction, "Du bist geschützt.")
        XCTAssertEqual(snapshot(facts(disabled: ["2"])).callToAction, "Schalte 1 Erweiterung in Safari ein.")
        XCTAssertEqual(snapshot(facts(disabled: ["1", "3"])).callToAction, "Schalte 2 Erweiterungen in Safari ein.")
        XCTAssertEqual(snapshot(facts(screenTime: false)).callToAction, "Erlaube die Bildschirmzeit.")
        XCTAssertEqual(snapshot(facts(unconfirmed: ["personal"])).callToAction, "Safari lädt die Regeln.")
        XCTAssertEqual(snapshot(facts(paused: true)).callToAction, "Der Schutz ist pausiert.")
        XCTAssertEqual(snapshot(facts(paused: true, releasedUntil: clock.addingTimeInterval(-1))).callToAction, "Der Schutz startet neu.")
        XCTAssertEqual(snapshot(facts(initialized: false)).callToAction, "Richte Poleward ein.")
    }
    func testReleaseNeutralisesEveryExtension() throws {
        var policy = ProtectionPolicy(); policy.paused = true; policy.manualDomains = ["personal.com"]
        let plan = try RulePlanner.plan(baseline: baseline(["example.com"]), policy: policy, searchRules: [], shards: 2)
        XCTAssertEqual(plan.count, 3)
        XCTAssertTrue(plan.values.allSatisfy { $0 == [SafariRuleCompiler.neutralRule] })
        let files = try RulePlanner.encodedPlan(baseline: baseline(["example.com"]), policy: policy, searchRules: [], shards: 2)
        XCTAssertEqual(Set(files.values).count, 1)
    }
    func testEncodedRulesKeepSafariKeyAndPlainSlashes() throws {
        let files = try RulePlanner.encodedPlan(baseline: baseline(["example.com"]), policy: ProtectionPolicy(), searchRules: [], shards: 1)
        let text = String(decoding: try XCTUnwrap(files["1"]), as: UTF8.self)
        XCTAssertTrue(text.contains("\"url-filter\""))
        XCTAssertTrue(text.contains("https?://"))
        XCTAssertFalse(text.contains("\\/"))
    }
    func testReleaseExtensionAndRemovalProtectionRequirePassword() {
        var locked = ProtectionPolicy(); locked.adminInitialized = true
        var released = locked; released.paused = true; released.releasedUntil = Date(timeIntervalSince1970: 1_000)
        var longer = released; longer.releasedUntil = Date(timeIntervalSince1970: 2_000)
        var unlimited = released; unlimited.releasedUntil = nil
        var shorter = released; shorter.releasedUntil = Date(timeIntervalSince1970: 500)
        XCTAssertThrowsError(try MutationGuard.check(old: released, new: longer, authenticated: false))
        XCTAssertThrowsError(try MutationGuard.check(old: released, new: unlimited, authenticated: false))
        XCTAssertNoThrow(try MutationGuard.check(old: released, new: shorter, authenticated: false))
        XCTAssertNoThrow(try MutationGuard.check(old: released, new: locked, authenticated: false))
        var unprotected = locked; unprotected.preventAppRemoval = false
        XCTAssertThrowsError(try MutationGuard.check(old: locked, new: unprotected, authenticated: false))
        XCTAssertNoThrow(try MutationGuard.check(old: unprotected, new: locked, authenticated: false))
        var invalid = locked; invalid.releasedUntil = Date()
        XCTAssertThrowsError(try invalid.validated())
    }
    func testPreviousPolicyKeepsWebsitesAndPause() throws {
        // Legacy-only fields must not prevent existing Safari preferences from loading.
        let data = Data(#"{"adultFilter":true,"applicationTokens":["old"],"paused":true,"manualDomains":["personal.com"],"exceptions":["allowed.com"],"adminInitialized":true}"#.utf8)
        let policy = try JSONDecoder().decode(ProtectionPolicy.self, from: data)
        XCTAssertTrue(policy.paused)
        XCTAssertTrue(policy.adminInitialized)
        XCTAssertEqual(policy.manualDomains, ["personal.com"])
        // Fields added later fall back to the safe default.
        XCTAssertTrue(policy.preventAppRemoval)
        XCTAssertNil(policy.releasedUntil)
        let encoded = String(data: try JSONEncoder().encode(policy), encoding: .utf8)!
        XCTAssertFalse(encoded.contains("exceptions"))
        XCTAssertFalse(encoded.contains("applicationTokens"))
        XCTAssertFalse(encoded.contains("adultFilter"))
    }

    // MARK: Lesart des Schutzzustands (Übersicht, Statusobjekt, Bauteil-Ansicht)

    private let slots = RulePlanner.slots(shards: 3)
    private let clock = Date(timeIntervalSince1970: 1_800_000_000)

    private func facts(initialized: Bool = true, paused: Bool = false, releasedUntil: Date? = nil, disabled: Set<String> = [],
                       unconfirmed: Set<String> = [], screenTime: Bool = true, preventAppRemoval: Bool = true) -> ProtectionFacts {
        var enabled: [String: Bool] = [:]
        for slot in slots { enabled[slot] = !disabled.contains(slot) }
        return ProtectionFacts(initialized: initialized, paused: paused, releasedUntil: releasedUntil, preventAppRemoval: preventAppRemoval,
                               slots: slots, enabled: enabled, confirmed: Set(slots).subtracting(disabled).subtracting(unconfirmed),
                               screenTime: screenTime)
    }
    /// Zeiten erscheinen als Sekunden ab der Testuhr, unabhängig von Sprache und Zeitzone.
    private func snapshot(_ facts: ProtectionFacts) -> ProtectionSnapshot {
        let start = clock
        return ProtectionSnapshot(facts: facts, now: start, format: { "T+\(Int($0.timeIntervalSince(start)))" })
    }

    func testSnapshotConfirmedProtection() {
        let state = snapshot(facts())
        XCTAssertEqual(state.phase, .locked)
        XCTAssertEqual(state.headline, "Schutz bestätigt")
        XCTAssertEqual(state.tone, .confirmed)
        XCTAssertEqual(state.parts.map({ $0.title }), ["Poleward Porn Blocker 1", "Poleward Porn Blocker 2", "Poleward Casino Blocker", "Poleward Word Filter", "Bildschirmzeit-Zugriff"])
        XCTAssertTrue(state.parts.allSatisfy({ $0.seated && $0.tone == .confirmed }))
        XCTAssertEqual(state.openSummary, "Kein Bauteil offen")
        XCTAssertFalse(state.canRelock)
    }
    func testSnapshotNamesMissingSafariExtension() {
        let state = snapshot(facts(disabled: ["2"]))
        XCTAssertFalse(state.safari[1].seated)
        XCTAssertEqual(state.safari[1].tone, .fault)
        XCTAssertEqual(state.openSummary, "Offen: Poleward Porn Blocker 2")
        XCTAssertEqual(state.headline, "Einrichtung prüfen")
        XCTAssertEqual(state.tone, .fault)
        // Die übrigen Bauteile bleiben bestätigt.
        XCTAssertEqual(state.safari[0].tone, .confirmed)
        XCTAssertEqual(state.screenTime.tone, .confirmed)
    }
    func testSnapshotSeparatesUnconfirmedFromMissing() {
        let waiting = snapshot(facts(unconfirmed: ["personal"]))
        XCTAssertTrue(waiting.safari[3].seated)
        XCTAssertEqual(waiting.safari[3].tone, .pending)
        XCTAssertEqual(waiting.headline, "Einrichtung prüfen")
        XCTAssertEqual(waiting.tone, .pending)
        XCTAssertEqual(waiting.openSummary, "Offen: Poleward Word Filter")
        var silent = facts()
        silent.enabled["1"] = nil
        let unknown = snapshot(silent)
        XCTAssertFalse(unknown.safari[0].seated)
        XCTAssertEqual(unknown.safari[0].tone, .pending)
        XCTAssertEqual(unknown.safari[0].detail, "Safari-Status ist nicht verfügbar.")
    }
    func testSnapshotWithoutScreenTimeAccess() {
        let state = snapshot(facts(screenTime: false))
        XCTAssertEqual(state.headline, "Safari bestätigt, System offen")
        XCTAssertEqual(state.tone, .fault)
        XCTAssertFalse(state.screenTime.seated)
        XCTAssertEqual(state.openSummary, "Offen: Bildschirmzeit-Zugriff")
    }
    func testSnapshotTimedReleaseCarriesEndTime() {
        let until = clock.addingTimeInterval(900)
        let state = snapshot(facts(paused: true, releasedUntil: until))
        XCTAssertEqual(state.phase, .released(until: until))
        XCTAssertEqual(state.headline, "Alles freigegeben")
        XCTAssertEqual(state.tone, .released)
        XCTAssertTrue(state.explanation.hasPrefix("Freigegeben bis T+900."))
        XCTAssertTrue(state.parts.allSatisfy({ $0.seated && $0.tone == .released && $0.detail.contains("T+900") }))
        XCTAssertEqual(state.openSummary, "Alle Bauteile freigegeben")
        XCTAssertTrue(state.canRelock)
        let unlimited = snapshot(facts(paused: true))
        XCTAssertEqual(unlimited.phase, .released(until: nil))
        XCTAssertTrue(unlimited.explanation.hasPrefix("Unbegrenzt freigegeben."))
    }
    func testSnapshotExpiredReleaseIsAnInterimState() {
        // Bei Fristablauf sperrt die Bildschirmzeit sofort; Safari folgt erst, wenn Poleward die Regeln neu geladen hat.
        let state = snapshot(facts(paused: true, releasedUntil: clock.addingTimeInterval(-1)))
        XCTAssertEqual(state.phase, .expired)
        XCTAssertEqual(state.headline, "Frist abgelaufen")
        XCTAssertEqual(state.tone, .pending)
        XCTAssertEqual(state.screenTime.tone, .confirmed)
        XCTAssertTrue(state.safari.allSatisfy({ $0.seated && $0.tone == .pending }))
        XCTAssertEqual(state.openSummary, "Safari wartet auf neue Regeln")
        XCTAssertTrue(state.canRelock)
        // Genau zum Fristende gilt die Freigabe als abgelaufen, wie in AppModel.relockIfReleaseExpired.
        XCTAssertEqual(snapshot(facts(paused: true, releasedUntil: clock)).phase, .expired)
    }
    func testEveryLayerKeepsItsOwnNameAndRow() {
        XCTAssertEqual(RulePlanner.slots(shards: 3).map({ RulePlanner.slotTitle($0) }),
                       ["Poleward Porn Blocker 1", "Poleward Porn Blocker 2", "Poleward Casino Blocker", "Poleward Word Filter"])
        XCTAssertEqual(RulePlanner.slotTitle("7"), "Poleward Blocker 7")
        XCTAssertEqual(snapshot(facts()).parts.count, 5)
    }
    func testNamedAppsAreBlockedFreelyAndReleasedOnlyWithPassword() throws {
        var old = ProtectionPolicy(); old.adminInitialized = true
        var blocked = old; blocked.blockedBundles = ["com.burbn.instagram", "com.google.chrome.ios"]
        XCTAssertNoThrow(try MutationGuard.check(old: old, new: blocked, authenticated: false))
        var fewer = blocked; fewer.blockedBundles = ["com.burbn.instagram"]
        XCTAssertThrowsError(try MutationGuard.check(old: blocked, new: fewer, authenticated: false))
        XCTAssertNoThrow(try MutationGuard.check(old: blocked, new: fewer, authenticated: true))
        var doubled = blocked; doubled.blockedBundles.append("com.burbn.instagram")
        XCTAssertThrowsError(try doubled.validated())
        // Ältere Speicherstände kennen das Feld nicht.
        let legacy = try JSONDecoder().decode(ProtectionPolicy.self, from: Data(#"{"adminInitialized":true}"#.utf8))
        XCTAssertEqual(legacy.blockedBundles, [])
        // Der Katalog nennt jede Kennung genau einmal.
        let all = AppCatalog.groups.flatMap { $0.apps.map { $0.bundle } }
        XCTAssertEqual(Set(all).count, all.count)
        XCTAssertEqual(AppCatalog.groups.map({ $0.id }), ["social", "games", "entertainment", "browser"])
        XCTAssertEqual(AppCatalog.name(of: "com.reddit.Reddit"), "Reddit")
        XCTAssertEqual(AppCatalog.name(of: "unbekannt"), "unbekannt")
    }
    func testMilestonesMarkTheWay() {
        XCTAssertNil(Milestone.reached(days: 6)); XCTAssertEqual(Milestone.next(days: 6), 7)
        XCTAssertEqual(Milestone.reached(days: 7), 7); XCTAssertEqual(Milestone.next(days: 7), 30)
        XCTAssertEqual(Milestone.progress(days: 0), 0); XCTAssertEqual(Milestone.progress(days: 7), 0)
        XCTAssertEqual(Milestone.progress(days: 60), 0.5, accuracy: 0.0001)
        XCTAssertEqual(Milestone.progress(days: 400), 1); XCTAssertNil(Milestone.next(days: 365))
        XCTAssertEqual(Milestone.sentence(days: 0), "Noch 7 Tage bis 1 Woche.")
        XCTAssertEqual(Milestone.sentence(days: 29), "Noch 1 Tag bis 1 Monat.")
        XCTAssertEqual(Milestone.sentence(days: 30), "Meilenstein erreicht: 1 Monat.")
        XCTAssertEqual(Milestone.sentence(days: 31), "Noch 59 Tage bis 3 Monate.")
        XCTAssertEqual(Milestone.sentence(days: 500), "Über ein Jahr auf Kurs.")
    }
    func testStreakCountsCalendarDaysOfTheRunningLock() {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertNil(ProtectionStreak.days(since: nil, paused: false, now: now, calendar: calendar))
        XCTAssertNil(ProtectionStreak.days(since: now.addingTimeInterval(-86_400), paused: true, now: now, calendar: calendar))
        XCTAssertEqual(ProtectionStreak.days(since: now, paused: false, now: now, calendar: calendar), 0)
        XCTAssertEqual(ProtectionStreak.days(since: now.addingTimeInterval(-86_400 * 12), paused: false, now: now, calendar: calendar), 12)
        XCTAssertEqual(ProtectionStreak.label(days: 0), "Seit heute geschützt")
        XCTAssertEqual(ProtectionStreak.label(days: 1), "1 Tag geschützt")
        XCTAssertEqual(ProtectionStreak.label(days: 12), "12 Tage geschützt")
        XCTAssertNil(ProtectionStreak.label(days: nil))
        // Ältere Speicherstände ohne das Feld bleiben lesbar.
        let old = try? JSONDecoder().decode(ProtectionPolicy.self, from: Data("{\"adminInitialized\":true}".utf8))
        XCTAssertNotNil(old)
        XCTAssertNil(old?.protectedSince)
        XCTAssertEqual(old?.setupCompleted, false)
        // Eine abgeschlossene Einrichtung lässt sich nicht ohne Passwort zurücksetzen.
        var done = ProtectionPolicy(); done.adminInitialized = true; done.setupCompleted = true
        var undone = done; undone.setupCompleted = false
        XCTAssertTrue(undone.requiresPassword(comparedTo: done))
        XCTAssertFalse(done.requiresPassword(comparedTo: undone))
    }
    func testSnapshotBeforeSetup() {
        let state = snapshot(facts(initialized: false, disabled: ["1", "2", "3"], screenTime: false))
        XCTAssertEqual(state.phase, .setup)
        XCTAssertEqual(state.headline, "Noch nicht eingerichtet")
        XCTAssertEqual(state.tone, .idle)
        XCTAssertEqual(state.safari[0].tone, .idle)
        // Eine schon aktivierte Erweiterung liefert den mitgelieferten Bestand, bestätigt ist noch nichts.
        XCTAssertEqual(state.safari[3].tone, .pending)
        XCTAssertEqual(state.screenTime.tone, .idle)
        XCTAssertFalse(state.parts.contains(where: { $0.tone == .confirmed || $0.tone == .fault }))
        XCTAssertEqual(state.openSummary, "Alle 5 Bauteile offen")
    }
    func testSnapshotFollowsOnlyTheFacts() {
        // Eine abgelehnte Eingabe ändert die Fakten nicht: gleiche Fakten ergeben dieselbe Darstellung.
        XCTAssertEqual(snapshot(facts()), snapshot(facts()))
        XCTAssertNotEqual(snapshot(facts()), snapshot(facts(paused: true)))
    }
    func testSnapshotRemovalProtectionAndFunctionSentences() {
        XCTAssertTrue(snapshot(facts(preventAppRemoval: false)).screenTime.detail.hasSuffix("Der Löschschutz ist aus."))
        XCTAssertEqual(ProtectionSnapshot.function(of: "2", slots: slots), "Sperrt in Safari Teil 2 von 2 der Pornografie-Liste.")
        XCTAssertEqual(ProtectionSnapshot.function(of: "3", slots: slots), "Sperrt Online-Casinos, Sportwetten und Poker in Safari.")
        XCTAssertTrue(ProtectionSnapshot.function(of: RulePlanner.personalSlot, slots: slots).contains("eigenen Sperren"))
        // Jedes Bauteil erklärt sich mit eigenen Worten: kein Satz steht zweimal da.
        let parts = snapshot(facts()).parts
        XCTAssertEqual(Set(parts.map({ $0.function })).count, parts.count)
        XCTAssertEqual(Set(parts.map({ $0.purpose })).count, parts.count)
        XCTAssertTrue(parts.allSatisfy({ !$0.purpose.isEmpty }))
        XCTAssertEqual(PartTone.allCases.map({ $0.word }), ["Bestätigt", "Störung", "Freigegeben", "Offen", "Nicht eingerichtet"])
    }
}
