"""Ablaufprüfung des Testlabors über die normalen Bedienelemente (Klicks, Tastatur, Eingabefelder):
Bühne und Explosionsansicht, Fokus, Prüfung vor und nach der Einrichtung, ein Safari-Segment aus,
persönliche Domain, falsches Passwort, befristete Freigabe, Ablauf mit erneutem Safari-Abgleich, Embleme.
Aufruf: python3 ablauf_testlabor.py <breite> <höhe> [touch] [reduziert] [offline] [ohnegl]"""
import asyncio, sys, json
from playwright.async_api import async_playwright
from seite import open_page, TESTLABOR as URL
PW = 'ein-langes-testpasswort'
ok = []; bad = []
def check(name, cond, detail=''):
    (ok if cond else bad).append(name)
    print(('  ok   ' if cond else '  FEHL ') + name + (('  → ' + str(detail)) if detail and not cond else ''))

async def main():
    w, h = int(sys.argv[1]), int(sys.argv[2]); flags = sys.argv[3:]
    async with async_playwright() as p:
        b, pg, logs, reqs = await open_page(p, URL, w, h, reduced='reduziert' in flags, offline='offline' in flags, webgl='ohnegl' not in flags, touch='touch' in flags)
        await pg.wait_for_timeout(1500)
        T = lambda sel: pg.inner_text(sel)
        focus = lambda: pg.evaluate("(() => { const a = document.activeElement; return a ? (a.id ? '#' + a.id : (a.getAttribute('data-do') || a.getAttribute('data-buehne') || a.className || a.tagName) + (a.getAttribute('data-arg') ? ':' + a.getAttribute('data-arg') : '')) : null; })()")
        ton = lambda teil: pg.get_attribute('.teil-' + teil, 'data-ton')
        async def click(sel): await pg.locator(sel).first.scroll_into_view_if_needed(); await pg.locator(sel).first.click()
        async def settle(ms=350): await pg.wait_for_timeout(ms)
        async def busy_done():
            for _ in range(80):
                if not await pg.query_selector('#screen .busy'): return
                await pg.wait_for_timeout(100)
        async def pruefe(url=None):
            if url is not None: await pg.fill('#url', url)
            await click('#pruefen'); await settle(1500 if 'reduziert' not in flags else 300)
            return (await T('#result')).replace('\n', ' ')

        print('== Start', w, 'x', h, flags)
        check('Renderer', await pg.get_attribute('#buehne', 'data-renderer') == ('standbild' if 'ohnegl' in flags else 'gl'), await pg.get_attribute('#buehne', 'data-renderer'))
        check('Demo-Kennzeichnung sichtbar', await pg.locator('.plakette.demo').is_visible() and 'demo' in (await T('.plakette.demo')).lower())
        check('kein waagrechter Überlauf (Übersicht)', await pg.evaluate('document.documentElement.scrollWidth <= window.innerWidth'))
        check('Bewegung-Schalter folgt dem System', (await pg.get_attribute('[data-vorliebe="bewegung"]', 'aria-pressed')) == ('false' if 'reduziert' in flags else 'true'))
        check('Ton ist aus', (await pg.get_attribute('[data-vorliebe="ton"]', 'aria-pressed')) == 'false')

        # --- Logo-Tipp: Erkunden öffnen, Detail eines Bauteils, Fokusrückkehr ---
        await pg.focus('[data-buehne="erkunden"]'); await pg.keyboard.press('Enter'); await settle(1300)
        check('Erkunden geöffnet', await pg.get_attribute('#buehne', 'data-ansicht') == 'erkunden')
        check('Fokus auf Überschrift der Ansicht', await focus() == '#erkunden-titel', await focus())
        check('fünf Bauteile als Schaltflächen', await pg.locator('.teil-kopf').count() == 5)
        await pg.focus('.teil-sp .teil-kopf'); await pg.keyboard.press('Enter'); await settle()
        check('Bauteil erklärt Funktion', 'eigenen Domains' in await T('#teil-sp-mehr'), await T('#teil-sp-mehr'))
        check('Bauteil zeigt Bestand', '870' in await T('#teil-sp-mehr'))
        await pg.keyboard.press('Escape'); await settle()
        check('Detail geschlossen, Fokus auf Bauteil', await pg.get_attribute('.teil-sp .teil-kopf', 'aria-expanded') == 'false' and 'teil-kopf' in (await focus() or ''), await focus())
        vorher = await pg.evaluate('JSON.stringify(S)')
        await click('.teil-s1 .teil-kopf'); await settle(); await click('.teil-s1 .teil-kopf'); await settle()
        check('Erkunden verändert keinen Zustand', vorher == await pg.evaluate('JSON.stringify(S)'))
        await click('[data-buehne="uebersicht"]'); await settle(900)
        check('Zur Übersicht: Fokus zurück auf «Schutz erkunden»', await focus() == 'erkunden', await focus())
        await click('[data-buehne="erkunden"]'); await settle(1200)

        # --- Prüfung vor der Einrichtung ---
        r = await pruefe()
        check('example.org vor Einrichtung: offen', 'Safari: offen' in r and 'Aus: Bildschirmzeit-Zugriff fehlt' in r, r)
        check('Lichtmarke nennt den Befund', 'keine Schicht greift' in await T('.lichtmarke'), await T('.lichtmarke'))

        # --- Einrichtung über die normalen Bedienelemente der App ---
        await click('#screen [data-do="tab"][data-arg="admin"]'); await settle()
        await pg.fill('#pw', PW); await pg.fill('#pw2', PW); await click('#screen [data-do="run"][data-arg="setup"]'); await busy_done(); await settle()
        check('eingerichtet', await pg.evaluate('S.admin === true'))
        check('Passwortfeld geleert', await pg.input_value('#pw') == '')
        for slot in ['1', '2', '3', 'personal']: await click('#side [data-do="ext"][data-arg="%s"]' % slot); await settle(120)
        await click('#side [data-do="screentime"]'); await settle()
        check('Schutz bestätigt (Bühne)', 'Schutz bestätigt' in await T('.lage'), await T('.lage'))
        check('alle Bauteile mint', [await ton(t) for t in ['s1', 's2', 's3', 'sp', 'bz']] == ['mint'] * 5)
        await click('#screen [data-do="tab"][data-arg="home"]'); await settle()
        check('Übersicht im iPhone: Status zuerst', (await T('#screen .card.status h3')).strip() == 'Schutz bestätigt')
        check('Bestand im iPhone beschriftet', 'Domains im Bestand' in await T('#screen .content'))

        # --- ein Safari-Segment aus ---
        slot = await pg.evaluate("slotOf('pornhub.com')")
        await click('#side [data-do="ext"][data-arg="%s"]' % slot); await settle()
        check('Segment aus: Bauteil rot und benannt', await ton('s' + slot) == 'rot' and 'In Safari aus' in await T('.teil-s%s' % slot), await T('.teil-s%s' % slot))
        check('iPhone nennt die betroffene Erweiterung', ('Offen: ' + {'1': 'Poleward Web Blocker', '2': 'Poleward Filter Blocker', '3': 'Poleward Text Blocker'}[slot]) in await T('#screen .ring-knopf'), await T('#screen .ring-knopf'))
        r = await pruefe('https://www.pornhub.com/')
        check('Prüfung folgt dem abgeschalteten Segment', 'Erweiterung in Safari deaktiviert' in r and 'Systemfilter: Ergebnis offen' in r, r)
        check('Lichtmarke: Systemfilter: Ergebnis offen', (await T('.lichtmarke')).strip() == 'Systemfilter: Ergebnis offen', await T('.lichtmarke'))
        check('Protokoll vermerkt Deaktivierung', await pg.evaluate("S.events.some(e => e.level === 'warning' && e.text.includes('wurde deaktiviert'))"))
        await click('#side [data-do="ext"][data-arg="%s"]' % slot); await settle()
        r = await pruefe('https://www.pornhub.com/')
        check('Segment wieder an: Grundbestand sperrt', 'Safari: gesperrt' in r and 'Grundbestand' in r, r)

        # --- persönliche Domain hinzufügen, davor und danach prüfen ---
        r = await pruefe('https://example.org/')
        check('example.org vor dem Hinzufügen: Systemfilter offen', 'Systemfilter: Ergebnis offen' in r and 'Keine Poleward-Regel' in r, r)
        await click('#screen [data-do="tab"][data-arg="sites"]'); await settle()
        await pg.fill('#site', 'example.org'); await click('#screen [data-do="run"][data-arg="addSite"]'); await busy_done(); await settle()
        check('Meldung nach dem Hinzufügen', 'Website gespeichert' in await T('#screen .dialog'), await T('#screen .dialog') if await pg.query_selector('#screen .dialog') else 'kein Dialog')
        check('Fokus im Dialog', await pg.evaluate("document.querySelector('#screen .dialog').contains(document.activeElement)"))
        await pg.keyboard.press('Enter'); await settle()
        check('Dialog zu, Fokus zurück auf «Website sperren»', await focus() == 'run:addSite', await focus())
        r = await pruefe('https://example.org/')
        check('example.org danach: gesperrt, Grund genannt', 'Safari: gesperrt' in r and 'Grund: Eigene Website-Sperre' in r, r)
        check('Lichtmarke: Eigene Website-Sperre', (await T('.lichtmarke')).strip() == 'Eigene Website-Sperre', await T('.lichtmarke'))
        if 'ohnegl' not in flags:
            d = await pg.evaluate("(() => { const p = document.querySelector('.lichtpunkt').getBoundingClientRect(); const a = buehne.anker('sp', 0); return Math.hypot(p.left + 6 - a.x, p.top + 6 - a.y); })()")
            check('Lichtpunkt hält an der Kante des Segments', d < 6, d)

        # --- falsches Passwort: nichts ändert sich ---
        await click('#screen [data-do="tab"][data-arg="admin"]'); await settle()
        toene = [await ton(t) for t in ['s1', 's2', 's3', 'sp', 'bz']]
        zeile = await pg.evaluate("document.querySelector('#screen [data-region=\"admin-status\"]').outerHTML")
        check('Verwaltung zeigt den Zustand über den Eingaben', 'Schutz bestätigt' in await T('#screen [data-region="admin-status"]'), await T('#screen [data-region="admin-status"]'))
        await pg.fill('#pw', 'falsches-passwort-1'); await click('#screen [data-do="run"][data-arg="release"]'); await busy_done(); await settle()
        check('falsches Passwort gemeldet', 'Das Passwort stimmt nicht' in await T('#screen .dialog'))
        check('Ring bleibt im bisherigen Zustand', toene == [await ton(t) for t in ['s1', 's2', 's3', 'sp', 'bz']] and await pg.evaluate('S.paused === false'))
        check('Statuszeile der Verwaltung unverändert', zeile == await pg.evaluate("document.querySelector('#screen [data-region=\"admin-status\"]').outerHTML"))
        await click('#screen [data-do="dismiss"]'); await settle()
        check('Fokus zurück auf «Alles freigeben»', await focus() == 'run:release', await focus())
        check('Passwortfeld nach Fehlversuch leer', await pg.input_value('#pw') == '')

        # --- korrekte zeitliche Freigabe ---
        await pg.fill('#pw', PW); await pg.select_option('#minutes', '15'); await click('#screen [data-do="run"][data-arg="release"]'); await busy_done(); await settle()
        check('Freigabe aktiv', await pg.evaluate('S.paused === true && S.releasedUntil !== null'))
        check('Bauteile ruhig (Sand) mit Endzeit', await ton('s1') == 'sand' and await ton('bz') == 'sand' and 'Freigegeben bis' in await T('.teil-s1'), await T('.teil-s1'))
        check('Lage nennt Freigabe', 'Alles freigegeben' in await T('.lage'), await T('.lage'))
        check('Befund folgt der Freigabe ohne neue Prüfung', (await T('#result .befund-kopf')).strip() == await pg.evaluate('urteil(testUrl(ui.geprueft)).kopf') and 'gesperrt' not in (await T('#result .befund-kopf')).lower(), await T('#result'))
        check('Statuszeile der Verwaltung: ruhig, mit Endzeit', await pg.get_attribute('#screen [data-region="admin-status"]', 'data-ton') == 'sand' and 'Freigegeben bis' in await T('#screen [data-region="admin-status"]'), await T('#screen [data-region="admin-status"]'))
        await click('#screen [data-do="tab"][data-arg="home"]'); await settle()
        check('Übersicht während Freigabe: Endzeit und Wieder-Sperren', 'Alles freigegeben' in await T('#screen [data-region="status"] h3') and 'Freigegeben bis' in await T('#screen [data-region="status"]') and await pg.locator('#screen [data-region="status"] [data-arg="relock"]').count() == 1, await T('#screen [data-region="status"]'))
        r = await pruefe('https://example.org/')
        check('während Freigabe: offen, Regeln freigegeben', 'Safari: offen' in r and 'Regeln freigegeben' in r and 'Aus: Poleward ist freigegeben' in r, r)
        check('Befund während der Freigabe ruhig (Sand), nicht Rot', await pg.get_attribute('#result .befund-kopf', 'data-ton') == 'sand', await pg.get_attribute('#result .befund-kopf', 'data-ton'))

        # --- Ablauf: Bildschirmzeit sperrt zuerst, Safari folgt beim Öffnen ---
        await click('#side [data-do="toggleOpen"]'); await settle()
        await click('#side [data-do="time"][data-arg="15"]'); await settle()
        check('Hinweis: Systemsperren wieder gesetzt', 'ohne geöffnete App' in await T('#devnote'), await T('#devnote'))
        check('Zwischenzustand: Bildschirmzeit sperrt wieder', await ton('bz') == 'mint' and 'Sperrt wieder' in await T('.teil-bz'), await T('.teil-bz'))
        check('Zwischenzustand: Safari folgt noch', await ton('sp') == 'eis' and 'Safari folgt' in await T('.teil-sp'), await T('.teil-sp'))
        check('Lage: Frist abgelaufen', 'Frist abgelaufen' in await T('.lage'), await T('.lage'))
        r = await pruefe('https://example.org/')
        check('Zwischenzustand geprüft: Systemfilter sperrt, Safari-Regel noch frei', 'Gesperrt durch den Systemfilter' in r and 'Regeln freigegeben' in r, r)
        await click('#side [data-do="toggleOpen"]'); await busy_done(); await settle()
        check('nach dem Öffnen: Safari abgeglichen', [await ton(t) for t in ['s1', 's2', 's3', 'sp', 'bz']] == ['mint'] * 5 and await pg.evaluate('S.paused === false'))
        check('Protokoll: Freigabe abgelaufen', await pg.evaluate("S.events.some(e => e.text.includes('befristete Freigabe ist abgelaufen'))"))
        r = await pruefe('https://example.org/')
        check('nach Abgleich: wieder gesperrt', 'Safari: gesperrt' in r, r)

        # --- Fokusrückkehr aus Detailansichten im iPhone ---
        await click('#screen [data-do="tab"][data-arg="home"]'); await settle()
        await pg.focus('#screen .ring-knopf'); await pg.keyboard.press('Enter'); await settle()
        check('Bauteile-Ansicht offen, Fokus auf Titel', (await T('#phonetitel')).strip() == 'Bauteile' and await focus() == '#phonetitel', await focus())
        await pg.keyboard.press('Escape'); await settle()
        check('Zurück: Fokus auf dem O', await focus() == 'page:parts', await focus())
        await click('#screen [data-do="tab"][data-arg="sites"]'); await settle()
        await pg.focus('#screen [data-do="askSite"]'); await pg.keyboard.press('Enter'); await settle()
        check('Entfernen fragt nach Passwort, Fokus im Feld', await focus() == '#dpw', await focus())
        await pg.keyboard.press('Escape'); await settle()
        check('Abbrechen: Fokus zurück auf «Entfernen»', await focus() == 'askSite:example.org', await focus())

        # --- Embleme führen zu ihren Zielen ---
        await click('.emblem[data-ziel="casino"]'); await settle(1200)
        check('Casino: Websites-Ansicht mit Hinweis, Fokus im Feld', 'Casino-Website hinzufügen' in await T('#screen .content') and await focus() == '#site', await focus())
        await click('.emblem[data-ziel="apps"]'); await settle(1200)
        check('Gamesucht: Apps-Ansicht erklärt Pflicht-Apps', 'Zuerst Pflicht-Apps vormerken' in await T('#screen .content') and await focus() == 'pick:essential', await focus())
        await click('.emblem[data-ziel="grundbestand"]'); await settle(1500)
        check('Pornografie: Grundbestand und Suchfilter', 'Grundbestand: drei Safari-Erweiterungen' in await T('#pult') and (await focus() or '').startswith('example:https://www.google.ch'), await focus())
        await pg.keyboard.press('Enter'); await settle(1500 if 'reduziert' not in flags else 300)
        r = (await T('#result')).replace('\n', ' ')
        check('harmloses Testwort trifft eine Suchregel', 'Safari: gesperrt' in r and 'Grund: Suchregel' in r, r)

        check('Bestand beschriftet', 'Bestand:' in await T('.bestand-zeile') and '92’278' in await T('.bestand-zeile') and '870' in await T('.bestand-zeile'), await T('.bestand-zeile'))
        check('kein waagrechter Überlauf (Ende)', await pg.evaluate('document.documentElement.scrollWidth <= window.innerWidth'), await pg.evaluate('[document.documentElement.scrollWidth, window.innerWidth]'))
        check('keine Fehler in der Konsole', not logs, logs[:5])
        check('keine Netzanfragen', not reqs, reqs[:5])
        await b.close()
    print('== %d bestanden, %d fehlgeschlagen' % (len(ok), len(bad)))
    if bad: print('FEHLGESCHLAGEN:', bad)
asyncio.run(main())
sys.exit(1 if bad else 0)
