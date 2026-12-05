import hashlib, json, plistlib, re, struct, sys, unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'tools'))
from prepare_data import Normalizer, parse_domains, compile_rules, covers, preserve_update, search_rules, plan_rules, slots, pattern, REQUIRED, SHARDS, PERSONAL, NEUTRAL
from prepare_data import casino_rules, CASINO, CASINO_HOST_WORDS, VENUE_HOST_WORDS, REQUIRED_CASINO

class PipelineTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.data=ROOT/'Omen/Resources/Data'
        cls.norm=Normalizer((cls.data/'public_suffix_list.dat').read_text(encoding='utf8'))
        cls.manifest=json.loads((cls.data/'source-manifest.json').read_text())
        cls.domains=set((ROOT/'DataAudit/baseline-domains.txt').read_text().splitlines())
        cls.files={slot:json.loads((ROOT/f'ContentBlocker/rules-{slot}.json').read_text()) for slot in slots()}
        cls.rules=[rule for slot in slots() for rule in cls.files[slot]]

    def test_url_normalization(self):
        self.assertEqual(self.norm.normalize(' HTTPS://WWW.Example.COM:443/path?q=1#x '),'example.com')
        self.assertEqual(self.norm.normalize('news.example.com/a'),'news.example.com')
        self.assertEqual(self.norm.normalize('example.com.'),'example.com')
    def test_idn_and_ascii_equivalence(self):
        self.assertEqual(self.norm.normalize('https://BÜCHER.de/a'),'xn--bcher-kva.de')
    def test_www_public_suffix_exception_is_preserved(self):
        self.assertEqual(Normalizer('ck\n*.ck\n!www.ck\n').normalize('www.ck'),'www.ck')
    def test_invalid_urls(self):
        for text in ['','a b.com','https://u:p@example.com','ftp://example.com','127.0.0.1','[::1]','co.uk','*.example.com','a..com','-a.com','example.com:70000','https://example.com\\@ok.com']:
            with self.subTest(text=text),self.assertRaises(ValueError):self.norm.normalize(text)
    def test_subdomains_have_boundaries(self):
        self.assertTrue(covers('example.com','a.example.com'))
        self.assertFalse(covers('example.com','notexample.com'))
        self.assertFalse(covers('example.com','example.com.evil.com'))
    def test_import_deduplicates(self):
        result,_=parse_domains('# comment\nEXAMPLE.COM\nwww.example.com\n',self.norm,minimum=1)
        self.assertEqual(result,{'example.com'})
    def test_malformed_import_rejects_entire_update(self):
        with self.assertRaises(ValueError):parse_domains('example.com\nhttps://bad.com/path',self.norm,minimum=1)
    def test_empty_update_rejected(self):
        with self.assertRaises(ValueError):parse_domains('# empty',self.norm,minimum=1)
    def test_update_keeps_personal_and_old_entries(self):
        base,personal=preserve_update({'old.com'},{'new.com'},['mine.com'])
        self.assertEqual(base,{'old.com','new.com'});self.assertEqual(personal,['mine.com'])
    def test_empty_update_cannot_replace_previous(self):
        old={'old.com'};personal=['mine.com']
        with self.assertRaises(ValueError):preserve_update(old,set(),personal)
        self.assertEqual(old,{'old.com'});self.assertEqual(personal,['mine.com'])
    def test_full_source_hash(self):
        raw=(self.data/'hagezi-source.txt').read_bytes()
        self.assertEqual(hashlib.sha256(raw).hexdigest(),self.manifest['rawSHA256'])
    def test_baseline_matches_complete_licensed_source(self):
        parsed,excluded=parse_domains((self.data/'hagezi-source.txt').read_text(),self.norm)
        self.assertEqual(self.domains,parsed|REQUIRED)
        self.assertEqual(set(excluded),{'onlyfans.com','fansly.com'})
    def test_required_sites_included(self):self.assertTrue(REQUIRED.issubset(self.domains))
    def test_casino_list_and_host_words(self):
        casino=json.loads((self.data/'casino.json').read_text())
        own=set(casino['domains'])
        # Nichts doppelt: weder mit der Pornografie-Liste noch mit einem Wortfilter.
        self.assertFalse(own&self.domains)
        self.assertFalse([d for d in own if any(word in d for word in CASINO_HOST_WORDS)])
        self.assertGreater(casino['listed'],len(own)); self.assertGreater(len(own),10000)
        rules=self.files[CASINO]; patterns=[re.compile(r['trigger']['url-filter']) for r in rules]
        def blocked(url,pool=None): return any(p.search(url) for p in (pool or patterns))
        for domain in REQUIRED_CASINO: self.assertTrue(blocked(f'https://www.{domain}/start'),domain)
        for url in ['https://mycasino.ch/','https://www.swiss-poker.example/tische','http://sportwetten.example.org/x?a=1']: self.assertTrue(blocked(url),url)
        # Das Wort zählt nur im Namen der Website, nicht im Pfad, und harmlose Namen bleiben frei.
        for url in ['https://example.org/casino','https://www.alphabet.com/','https://better.example.com/','https://example.org/?q=poker']: self.assertFalse(blocked(url),url)
        venue=[re.compile(r['trigger']['url-filter']) for r in self.files[PERSONAL]]
        for url in ['https://www.bordell-zuerich.example/','https://stripclub.example.ch/preise','https://escort-service.example/']: self.assertTrue(blocked(url,venue),url)
        for url in ['https://www.sussex.ac.uk/','https://example.org/escort','https://www.sbb.ch/']: self.assertFalse(blocked(url,venue),url)
        self.assertEqual(len(VENUE_HOST_WORDS),len(set(VENUE_HOST_WORDS)))
    def test_each_domain_has_exactly_one_rule(self):
        casino=casino_rules(json.loads((self.data/'casino.json').read_text())['domains'])
        self.assertEqual(self.files,plan_rules(self.domains, search=search_rules(), casino=casino))
        self.assertEqual(self.files[CASINO],casino)
        # Reihenfolge der Plätze: Pornografie-Liste, Casino, dann Wortfilter.
        self.assertEqual(self.rules,compile_rules(self.domains)+casino+search_rules())
        self.assertEqual(json.loads((self.data/'search-rules.json').read_text()), search_rules())
        self.assertEqual(len(self.rules),self.manifest['safariRules'])
        self.assertEqual(self.files[PERSONAL],search_rules())
    def test_rule_files_are_balanced_and_match_manifest(self):
        sizes=[len(self.files[str(i)]) for i in range(1,SHARDS)]
        self.assertEqual(sum(sizes),len(self.domains))
        self.assertLessEqual(max(sizes)-min(sizes),SHARDS)
        self.assertLess(max(sizes+[len(self.files[CASINO])]),50000,'keep each extension well below sizes reported to fail on iPhones')
        for slot in slots():
            raw=(ROOT/f'ContentBlocker/rules-{slot}.json').read_bytes()
            self.assertEqual(hashlib.sha256(raw).hexdigest(),self.manifest['ruleFiles'][slot]['sha256'])
            self.assertLess(len(raw),8_000_000)
        self.assertFalse((ROOT/'ContentBlocker/baseline-rules.json').exists())
    def test_plan_separates_personal_domains_and_handles_small_lists(self):
        plan=plan_rules({'a.com','b.com'},personal=['mine.com','a.com'],search=[],shards=3)
        self.assertEqual([len(plan[k]) for k in ('1','2','3')],[1,1,1])
        self.assertEqual(plan['3'],[NEUTRAL])
        self.assertEqual([r['trigger']['url-filter'] for r in plan[PERSONAL]],[pattern('mine.com')])
    def test_rule_capacity_fails_instead_of_truncating(self):
        with self.assertRaises(ValueError):compile_rules({'a.com','b.com'},limit=1)
        with self.assertRaises(ValueError):compile_rules({'a.com'},limit=1,search=search_rules())

    def test_explicit_search_requests(self):
        patterns = [re.compile(rule['trigger']['url-filter'], re.I) for rule in search_rules()]
        for url in ['https://www.google.ch/search?q=omen-suchfiltertest', 'https://www.google.ch/search?q=PORNO', 'https://www.google.de/search?tbm=isch&q=gratis%20pornobilder',
                    'https://www.bing.com/videos/search?q=free+sex%20cam', 'https://www.bing.com/images/search?q=sexbilder&form=HDRSC3',
                    'https://duckduckgo.com/?q=adult+webcam&ia=web', 'https://www.google.com/search?q=free%20adult+webcams',
                    'https://www.google.es/search?q=porn', 'https://www.google.com.br/search?q=xxx&hl=pt',
                    'https://search.yahoo.com/search?p=hentai', 'https://de.search.yahoo.com/search?fr=x&p=free+porn',
                    'https://search.brave.com/search?q=porn', 'https://search.brave.com/images?q=nudes&source=web',
                    'https://www.ecosia.org/search?method=index&q=milf', 'https://www.startpage.com/sp/search?query=porn',
                    'https://www.startpage.com/do/search?q=rule34', 'https://www.qwant.com/?q=pornhub&t=web',
                    'https://yandex.com/search/?text=porn', 'https://www.google.ch/search?q=nackte+frauen',
                    'https://www.google.com/search?q=naked%20girls&client=safari', 'https://www.bing.com/search?q=onlyfans+leaks']:
            self.assertTrue(any(p.search(url) for p in patterns), url)

    def test_neutral_search_requests(self):
        patterns = [re.compile(rule['trigger']['url-filter'], re.I) for rule in search_rules()]
        for url in ['https://www.google.ch/search?q=Livecam+Z%C3%BCrich', 'https://www.google.com/search?q=sexualkunde',
                    'https://www.google.ch/search?q=Pornografiesucht+Hilfe', 'https://www.bing.com/images/search?q=Bilder',
                    'https://duckduckgo.com/?q=video&tag=porno', 'https://www.google.ch/search?q=Hilfe#&q=porno',
                    'https://www.google.ch/search?q=popcorn', 'https://sample.org/search?q=porno',
                    'https://www.google.ch.example.org/search?q=porno', 'https://www.google.ch/maps?q=porno',
                    'https://www.google.ch/search?q=sex+education', 'https://www.google.ch/search?q=sexualit%C3%A4t',
                    'https://search.yahoo.com/search?p=wetter&q=porn', 'https://search.brave.com/search?q=nudeln',
                    'https://www.ecosia.org/search?q=camping', 'https://www.startpage.com/sp/search?query=xxxl+m%C3%B6bel',
                    'https://yandex.com/search/?text=milford+sound', 'https://www.qwant.com/?q=hentaigana']:
            self.assertFalse(any(p.search(url) for p in patterns), url)
    def test_control_sites_not_in_baseline(self):
        for host in ['apple.com','sbb.ch','wikipedia.org','google.com','menshealth.com','reddit.com','onlyfans.com']:
            self.assertFalse(any(covers(parent,host) for parent in self.domains),host)
    def test_rule_positive_and_negative_boundaries(self):
        rule=compile_rules({'example.com'})[0]['trigger']['url-filter']; compiled=re.compile(rule,re.I)
        for url in ['https://example.com','http://www.example.com/path','https://a.example.com.:8443/?q=x','https://user:pass@example.com/',
                    'https://example.com?x=1','https://example.com#top','https://example.com:8443','HTTPS://A.B.EXAMPLE.COM/','https://u@www.example.com./x']:
            self.assertIsNotNone(compiled.search(url),url)
        for url in ['https://notexample.com/','https://example.com.evil.com/','https://ok.com/example.com',
                    'https://ok.com/?next=https://example.com/','https://ok.com/@example.com','https://example.community/',
                    'https://ok.com#.example.com','https://ok.com?u=x@example.com','ftp://example.com/']:
            self.assertIsNone(compiled.search(url),url)
    def test_every_generated_regex_is_syntactically_valid(self):
        for rule in self.rules:
            pattern = rule['trigger']['url-filter']
            self.assertNotIn('|', pattern, 'WebKit rejects regex alternation in content blockers')
            re.compile(pattern)
    def test_no_partial_release_rules(self):
        self.assertTrue(all(r['action']['type'] == 'block' for r in self.rules))
    def test_tenant_subdomain_not_entire_platform(self):
        result,excluded=parse_domains('onlyfans.com\ntumblr.com\nporn.example.tumblr.com',self.norm,minimum=1)
        self.assertEqual(result,{'porn.example.tumblr.com'});self.assertEqual(set(excluded),{'onlyfans.com','tumblr.com'})
    def test_licences_and_psl_integrity_present(self):
        self.assertIn('GNU GENERAL PUBLIC LICENSE',(self.data/'hagezi-license.txt').read_text())
        self.assertIn('Mozilla Public License',(self.data/'MPL-2.0.txt').read_text())
        self.assertEqual(hashlib.sha256((self.data/'public_suffix_list.dat').read_bytes()).hexdigest(),self.manifest['pslSHA256'])

class ProjectTests(unittest.TestCase):
    def pbx(self): return (ROOT/'Omen.xcodeproj/project.pbxproj').read_text(encoding='utf8')
    def test_all_app_and_test_sources_referenced(self):
        pbx=self.pbx()
        for folder in ['Omen','ContentBlocker','Shared','ActivityMonitor','Tests']:
            for path in (ROOT/folder).rglob('*.swift'): self.assertIn(path.relative_to(ROOT).as_posix(),pbx)
    def test_object_references_resolve(self):
        pbx=self.pbx()
        defined=set(re.findall(r'^([A-F0-9]{24}) =',pbx,re.M))
        self.assertEqual(set(re.findall(r'\b[A-F0-9]{24}\b',pbx)),defined)
    def test_entitlements_and_extension_point(self):
        app=plistlib.loads((ROOT/'Omen/Omen.entitlements').read_bytes())
        extension=plistlib.loads((ROOT/'ContentBlocker/ContentBlocker.entitlements').read_bytes())
        monitor=plistlib.loads((ROOT/'ActivityMonitor/ActivityMonitor.entitlements').read_bytes())
        info=plistlib.loads((ROOT/'ContentBlocker/Info.plist').read_bytes())
        self.assertIs(app['com.apple.developer.family-controls'], True)
        self.assertIs(monitor['com.apple.developer.family-controls'], True)
        self.assertNotIn('com.apple.developer.family-controls',extension)
        group='com.apple.security.application-groups'
        self.assertEqual(app[group],extension[group]);self.assertEqual(app[group],monitor[group])
        self.assertEqual(info['NSExtension']['NSExtensionPointIdentifier'],'com.apple.Safari.content-blocker')
        self.assertEqual(info['OmenRuleSlot'],'$(OMEN_RULE_SLOT)')
        monitor_info=plistlib.loads((ROOT/'ActivityMonitor/Info.plist').read_bytes())
        self.assertEqual(monitor_info['NSExtension']['NSExtensionPointIdentifier'],'com.apple.deviceactivity.monitor-extension')
        self.assertEqual(monitor_info['NSExtension']['NSExtensionPrincipalClass'],'$(PRODUCT_MODULE_NAME).OmenActivityMonitor')
        self.assertIn('final class OmenActivityMonitor',(ROOT/'ActivityMonitor/OmenActivityMonitor.swift').read_text(encoding='utf8'))
    def test_every_rule_slot_has_an_extension_target(self):
        pbx=self.pbx();app=plistlib.loads((ROOT/'Omen/Info.plist').read_bytes())
        self.assertEqual(app['OmenBaselineShards'],str(SHARDS))
        self.assertEqual(app['OmenBlockerPrefix'],'$(OMEN_BUNDLE_ID).Blocker')
        for slot in slots():
            suffix='Personal' if slot==PERSONAL else slot
            self.assertIn(f'"PRODUCT_BUNDLE_IDENTIFIER" = "$(OMEN_BUNDLE_ID).Blocker{suffix}"',pbx)
            self.assertIn(f'"OMEN_RULE_SLOT" = "{slot}"',pbx)
            self.assertIn(f'ContentBlocker/rules-{slot}.json',pbx)
            self.assertIn(f'OmenBlocker{suffix}.appex',pbx)
        swift=(ROOT/'Omen/Storage/StateRepository.swift').read_text(encoding='utf8')
        self.assertIn('slot == RulePlanner.personalSlot ? "Personal" : slot',swift)
        self.assertEqual(app['BGTaskSchedulerPermittedIdentifiers'],[app['OmenRefreshTaskID']])
    def test_swift_and_python_generate_the_same_rule_format(self):
        compiler=(ROOT/'Omen/Core/Blocklist.swift').read_text(encoding='utf8')
        self.assertIn(r'return "^https?://([^/?#]*[.@])?" + escaped + "\\.?([:/?#].*)?$"',compiler)
        self.assertEqual(pattern('a.b'),'^https?://([^/?#]*[.@])?a\\.b\\.?([:/?#].*)?$')
        self.assertIn(r'urlFilter: "^https?://omen-disabled\\.invalid/"',compiler)
        self.assertEqual(NEUTRAL['trigger']['url-filter'],'^https?://omen-disabled\\.invalid/')
        self.assertIn('static let personalSlot = "personal"',compiler)
    def test_global_release_and_explicit_app_selection(self):
        app=(ROOT/'Omen/App/AppModel.swift').read_text(encoding='utf8')
        compiler=(ROOT/'Omen/Core/Blocklist.swift').read_text(encoding='utf8')
        shields=(ROOT/'Shared/ShieldEnforcer.swift').read_text(encoding='utf8')
        self.assertIn('try await verify(password)', app)
        self.assertIn('try await commit(next, authenticated: released)', app)
        self.assertIn('selected.isDisjoint',app)
        self.assertIn('settings.shield.applications',shields)
        self.assertIn('settings.webContent.blockedByFilter',shields)
        self.assertIn('settings.application.denyAppRemoval',shields)
        self.assertNotIn('ignore-previous-rules',compiler)
        self.assertNotIn('addException',app)
    def test_weakening_actions_verify_the_password_first(self):
        app=(ROOT/'Omen/App/AppModel.swift').read_text(encoding='utf8')
        for name in ['removeWebsite','setAppRemovalProtection','removeApp']:
            body=app[app.index('func '+name+'('):]; body=body[:body.index('\n    }\n')]
            self.assertIn('try await verify(password)',body,name)
            self.assertLess(body.index('try await verify(password)'),body.rindex('try await commit('),name)
    def test_ci_builds_and_tests_without_a_mac(self):
        workflow=(ROOT/'.github/workflows/ci.yml').read_text(encoding='utf8')
        for needle in ['macos-','swift test','xcodebuild','CODE_SIGNING_ALLOWED=NO','unittest']: self.assertIn(needle,workflow)
    def test_desktop_test_lab_uses_the_real_rules_without_listing_domains(self):
        sys.path.insert(0,str(ROOT/'tools'))
        from build_preview import h64
        lab=ROOT/'Preview/testlabor'
        hashes=json.loads((lab/'data/domain-hashes.json').read_text())
        domains=(ROOT/'DataAudit/baseline-domains.txt').read_text().split()
        self.assertEqual(hashes,[h64(d) for d in domains])
        self.assertEqual(h64('pornhub.com'),hashes[domains.index('pornhub.com')])
        self.assertEqual(json.loads((lab/'data/search-rules.json').read_text()),[r['trigger']['url-filter'] for r in search_rules()])
        page=(lab/'index.html').read_text(encoding='utf8')
        self.assertEqual(page.count('<!--OMEN_INLINE_DATA-->'),1)
        self.assertIn("'^https?://([^/?#]*[.@])?'",page)
        single=(ROOT/'Preview/Omen-Testlabor.html').read_text(encoding='utf8')
        self.assertIn('window.OMEN_INLINE=',single)
        # No readable directory of blocked sites: only the few example addresses appear in clear text.
        self.assertNotIn('"0-0.asia"',single); self.assertNotIn('xvideos',page)
    def test_status_reading_is_shared_by_app_and_test_lab(self):
        # Übersicht, Statusobjekt und Testlabor lesen den Zustand mit denselben Sätzen: eine Lesart, kein zweites Modell.
        swift=(ROOT/'Omen/Core/ProtectionSnapshot.swift').read_text(encoding='utf8')
        lab=(ROOT/'Preview/testlabor/index.html').read_text(encoding='utf8')
        for sentence in ['Schutz bestätigt','Safari bestätigt, System offen','Einrichtung prüfen','Alles freigegeben','Noch nicht eingerichtet','Frist abgelaufen',
                'In Safari deaktiviert. Dieser Teil der Sperrliste wirkt dort nicht.','In Safari noch nicht aktiviert.',
                'Aktiviert mit dem mitgelieferten Bestand. Die Einrichtung ist offen.','Aktiviert. Übernahme der aktuellen Regeln unbestätigt.',
                'Aktiviert; aktuelle Regeln von Safari übernommen.','So lange gelten hier keine Regeln.',
                'Kein Zugriff. Andere Browser, In-App-Browser und Apps bleiben ungefiltert.','Noch nicht erlaubt.','Zugriff erteilt. Die Einrichtung ist offen.',
                'So lange ruhen Systemfilter, App-Sperren und Löschschutz.','Der Löschschutz ist aus.',
                'Zuerst legt deine Vertrauensperson ihr Passwort fest.',
                'Die Bildschirmzeit sperrt bereits wieder. Safari folgt, sobald Poleward die Regeln neu geladen hat.',
                'Danach sperrt die Bildschirmzeit sofort wieder, Safari beim nächsten Öffnen von Poleward.',
                'Der Schutz wirkt nur teilweise, bis die offenen Bauteile wieder aktiv sind.','Safari hat die aktuellen Regeln noch nicht bestätigt.',
                'Ohne Bildschirmzeit-Zugriff bleiben andere Browser, In-App-Browser und Apps ungefiltert.',
                'Kein Bauteil offen','Alle Bauteile freigegeben','Safari wartet auf neue Regeln','Bestätigt','Störung','Freigegeben','Nicht eingerichtet']:
            self.assertIn(sentence,swift,sentence); self.assertIn(sentence,lab,sentence)
        # Das Testlabor zeigt noch die frühere Aufteilung (drei Teile einer Liste). Die App beschreibt jede Ebene eigens:
        # kein Satz kommt zweimal vor.
        for sentence in ['Sperrt Online-Casinos, Sportwetten und Poker in Safari.','Filtert Suchbegriffe, verdächtige Wörter in Adressen und deine eigenen Sperren.',
                'Schützt ausserhalb von Safari: andere Browser, Apps und das Löschen von Poleward.','Du bist geschützt.','Der Schutz ist pausiert.']:
            self.assertEqual(swift.count(sentence),1,sentence)
        # Die Namen der Erweiterungen stehen einmal im Kern und passen zu den Targets.
        core=(ROOT/'Omen/Core/Blocklist.swift').read_text(encoding='utf8')
        names={'1':'Pornografie Blocker 1','2':'Pornografie Blocker 2','3':'Casino Blocker','personal':'Wort Filter'}
        for slot,title in names.items():
            key='personalSlot' if slot=='personal' else f'"{slot}"'
            self.assertIn(f'case {key}: return "Poleward {title}"',core)
        # In den Safari-Einstellungen setzt iOS den App-Namen davor; die Erweiterung trägt deshalb nur den Rest.
        for title in names.values(): self.assertIn(f'"OMEN_BLOCKER_DISPLAY_NAME" = "{title}"',self.pbx())
    def test_status_object_moves_only_with_confirmed_changes(self):
        # Das Zeichen kennt weder Modell noch Passwort: es liest den Schnappschuss, und seine Bewegung hängt an dessen Wert.
        mark=(ROOT/'Omen/UI/OmenMark.swift').read_text(encoding='utf8')
        self.assertNotIn('AppModel',mark); self.assertNotIn('password',mark.lower())
        self.assertIn('value: snapshot.parts',mark); self.assertIn('accessibilityReduceMotion',mark)
        app=(ROOT/'Omen/App/AppModel.swift').read_text(encoding='utf8')
        body=app[app.index('func snapshot('):]; body=body[:body.index('\n    }\n')]
        for source in ['state.policy','blockerStatus','confirmedSlots','appAccess']: self.assertIn(source,body)
        # Der Stand wechselt nur in commit, nach bestandener Prüfung; eine abgelehnte Eingabe erreicht adopt nicht.
        self.assertEqual(app.count('adopt(proposed)'),1)
        release=app[app.index('func setReleased('):]; release=release[:release.index('\n    }\n')]
        self.assertLess(release.index('try await verify(password)'),release.index('try await commit('))
    def test_mark_geometry_is_the_same_in_app_website_and_icon(self):
        swift=(ROOT/'Omen/UI/OmenMark.swift').read_text(encoding='utf8')
        web=(ROOT/'Preview/buehne/omen-zeichen.js').read_text(encoding='utf8')
        icon=(ROOT/'tools/make_omen_mark_icon.py').read_text(encoding='utf8')
        def value(text,pattern): return float(re.search(pattern,text).group(1))
        for name,in_swift,in_web,in_icon in [('ring inside',r'ringInner: CGFloat = ([\d.]+)',r'ringIn: ([\d.]+)',r'RING_IN=([\d.]+)'),
                ('ring outside',r'ringOuter: CGFloat = ([\d.]+)',r'ringOut: ([\d.]+)',r'RING_OUT=([\d.]+)'),
                ('core',r'static let core: CGFloat = ([\d.]+)',r'core: ([\d.]+)',r'CORE=([\d.]+)'),
                ('orbit width',r'orbitX: Double = ([\d.]+)',r'rx: ([\d.]+)',r'ORBIT_X=([\d.]+)'),
                ('orbit height',r'orbitY: Double = ([\d.]+)',r'ry: ([\d.]+)',r'ORBIT_Y=([\d.]+)'),
                ('orbit turn',r'orbitTurn: Double = ([\d.]+)',r'turn: ([\d.]+)',r'ORBIT_TURN=([\d.]+)'),
                ('bead',r'static let bead: Double = ([\d.]+)',r'bead: ([\d.]+)',r'BEAD_AT=([\d.]+)')]:
            self.assertEqual({value(swift,in_swift),value(web,in_web),value(icon,in_icon)},{value(swift,in_swift)},name)
        self.assertEqual(value(swift,r'openBackEnd: Double = ([\d.]+)'),value(web,r'openBackEnd: ([\d.]+)'))
    def test_app_icon_is_opaque_and_the_preliminary_logo_is_gone(self):
        icon=(ROOT/'Omen/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png').read_bytes()
        self.assertEqual(icon[:8],b'\x89PNG\r\n\x1a\n')
        # 1024 x 1024, 8 bit, colour type 2: RGB without alpha. iOS rejects icons with transparency.
        self.assertEqual(struct.unpack('>IIBB',icon[16:26]),(1024,1024,8,2))
        self.assertFalse((ROOT/'Omen/Resources/Assets.xcassets/OmenLogo.imageset').exists())
        for path in (ROOT/'Omen').rglob('*.swift'): self.assertNotIn('OmenLogo',path.read_text(encoding='utf8'),path.name)
    def test_single_file_test_lab_needs_nothing_else(self):
        from build_preview import assert_self_contained
        single=(ROOT/'Preview/Omen-Testlabor.html').read_text(encoding='utf8')
        assert_self_contained(single)
        for needle in ['data:font/woff2;base64,','data:image/webp;base64,','OmenSzene = {','OmenBuehne = {','OmenZeichen = {','OmenEmbleme = {','SIL Open Font License']:
            self.assertTrue(needle in single,needle)
        self.assertFalse('<script src=' in single); self.assertFalse('rel="stylesheet"' in single)
        for name in ['OFL-Sofia-Sans.txt','OFL-Sofia-Sans-Semi-Condensed.txt','OFL-IBM-Plex-Mono.txt']:
            self.assertIn('SIL Open Font License',(ROOT/'Preview/buehne/schriften'/name).read_text(encoding='utf8'))
        # Die Präsentation führt direkt ins Testlabor und bringt kein eigenes Regelmodell mit.
        presentation=(ROOT/'Preview/index.html').read_text(encoding='utf8')
        for target in ['Omen-Testlabor.html#pruefen','Omen-Testlabor.html#grundbestand','Omen-Testlabor.html#casino','Omen-Testlabor.html#apps']: self.assertIn(target,presentation)
        self.assertFalse('testUrl' in presentation); self.assertEqual(single.count('function testUrl('),1)
    def test_inventory_numbers_come_from_the_project_resources(self):
        text=(ROOT/'Preview/buehne/bestand.js').read_text(encoding='utf8')
        bestand=json.loads(text[text.index('{'):text.rindex('}')+1])
        domains=(ROOT/'DataAudit/baseline-domains.txt').read_text().split()
        self.assertEqual(bestand['domains'],len(domains)); self.assertEqual(bestand['suchregeln'],len(search_rules()))
        self.assertEqual(len(bestand['teile']),SHARDS); self.assertEqual(sum(bestand['teile']),len(domains))
        # Die fest geschriebenen Zahlen der Präsentation (sichtbar, bevor das Skript läuft) stimmen mit dem Bestand überein.
        written=(ROOT/'Preview/index.html').read_text(encoding='utf8')
        for number in [bestand['domains'],bestand['suchregeln'],*bestand['teile']]: self.assertIn(f'{number:,}'.replace(',','’'),written)
        # Die Seiten nennen die Zahl als Bestand, nicht als Anfragen oder blockierte Aufrufe.
        for page in ['Preview/index.html','Preview/testlabor/index.html']:
            html=(ROOT/page).read_text(encoding='utf8'); self.assertIn('Bestand',html)
            for wrong in ['blockierte Aufrufe','Anfragen blockiert','abgewehrt']: self.assertNotIn(wrong,html,page)
    def test_directory_coverage_accounts_for_every_entry(self):
        audit=json.loads((ROOT/'DataAudit/directory-audit.json').read_text(encoding='utf8'))
        manifest=json.loads((ROOT/'Omen/Resources/Data/source-manifest.json').read_text())
        self.assertEqual(sum(manifest['directoryCoverage'].values()),len(audit['entries']))
        self.assertEqual(len(audit['pages']),36)

if __name__=='__main__':unittest.main(verbosity=2)
