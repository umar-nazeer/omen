"""Abläufe aus v1.1 im Testlabor, neu ausgeführt über die normalen Bedienelemente:
Freigabedauern, unbegrenzte Freigabe, Pflicht-Apps und App-Sperren, Löschschutz, Passwort ändern,
Wartezeit nach Fehlversuchen, Zurücksetzen nach 7 Tagen, Löschen und Neuinstallation, Protokoll.
Aufruf: python3 ablauf_v11.py <breite> <höhe> [touch] [reduziert] [offline] [ohnegl]"""
import asyncio, sys
from playwright.async_api import async_playwright
from seite import open_page, TESTLABOR as URL
PW, NEU, NEU2 = 'ein-langes-testpasswort', 'zweites-langes-passwort', 'drittes-langes-passwort'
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
        J = lambda code: pg.evaluate(code)
        async def settle(ms=350): await pg.wait_for_timeout(ms)
        async def click(sel): await pg.locator(sel).first.scroll_into_view_if_needed(); await pg.locator(sel).first.click(); await settle(200)
        async def busy_done():
            for _ in range(120):
                if not await pg.query_selector('#screen .busy'): return
                await pg.wait_for_timeout(100)
        async def tab(name): await click('#screen [data-do="tab"][data-arg="%s"]' % name)
        async def meldung():
            node = await pg.query_selector('#screen .dialog')
            return (await node.inner_text()).replace('\n', ' ') if node else ''
        async def weg():
            if await pg.query_selector('#screen [data-do="dismiss"]'): await click('#screen [data-do="dismiss"]')
        async def freigeben(pw, minuten):
            await tab('admin'); await pg.fill('#pw', pw); await pg.select_option('#minutes', str(minuten))
            await click('#screen [data-do="run"][data-arg="release"]'); await busy_done(); await settle()
        async def sperren():
            await tab('admin'); await click('#screen [data-do="run"][data-arg="relock"]'); await busy_done(); await settle()
        protokoll = lambda text: J("S.events.some(e => e.text.includes(%r))" % text)

        print('== Abläufe aus v1.1', w, 'x', h, flags)
        # --- Einrichtung: Passwortregeln, dann einrichten ---
        await tab('admin')
        await pg.fill('#pw', 'zu-kurz'); await pg.fill('#pw2', 'zu-kurz'); await click('#screen [data-do="run"][data-arg="setup"]'); await busy_done(); await settle()
        check('kurzes Passwort abgelehnt', '12 Zeichen' in await meldung() and await J('S.admin === false'), await meldung()); await weg()
        await pg.fill('#pw', PW); await pg.fill('#pw2', PW + 'x'); await click('#screen [data-do="run"][data-arg="setup"]'); await busy_done(); await settle()
        check('abweichende Wiederholung abgelehnt', 'stimmen nicht überein' in await meldung() and await J('S.admin === false'), await meldung()); await weg()
        await pg.fill('#pw', PW); await pg.fill('#pw2', PW); await click('#screen [data-do="run"][data-arg="setup"]'); await busy_done(); await settle()
        check('eingerichtet, alles gesperrt', await J('S.admin === true && S.paused === false') and await protokoll('Poleward wurde eingerichtet'))
        for slot in ['1', '2', '3', 'personal']: await click('#side [data-do="ext"][data-arg="%s"]' % slot)
        await click('#side [data-do="screentime"]'); await settle()
        check('Schutz bestätigt', 'Schutz bestätigt' in await T('#screen [data-region="admin-status"]'), await T('#screen [data-region="admin-status"]'))

        # --- Freigabedauern: 15 Minuten, 1 Stunde, 4 Stunden, unbegrenzt ---
        dauern = await J("[...document.querySelectorAll('#minutes option')].map(o => o.value + ':' + o.textContent)")
        check('vier Freigabedauern', dauern == ['15:15 Minuten', '60:1 Stunde', '240:4 Stunden', '0:Unbegrenzt'], dauern)
        await freigeben(PW, 240)
        check('4 Stunden: Ende in 240 Minuten', await J('S.paused && Math.abs(S.releasedUntil - now() - 240 * 60000) < 15000'), await J('S.releasedUntil - now()'))
        check('Freigabe im Protokoll als Warnung', await J("S.events[0].level === 'warning' && S.events[0].text.includes('freigegeben')"), await J('S.events[0].text'))
        await sperren()
        check('Wieder sperren ohne Passwort', await J('S.paused === false && S.releasedUntil === null') and await protokoll('Alle Sperren wurden wieder aktiviert'))
        await freigeben(PW, 60)
        check('1 Stunde: Ende in 60 Minuten', await J('S.paused && Math.abs(S.releasedUntil - now() - 60 * 60000) < 15000'))
        await click('#side [data-do="time"][data-arg="60"]'); await busy_done(); await settle()
        check('nach Ablauf bei geöffneter App: sofort wieder gesperrt', await J('S.paused === false') and await protokoll('befristete Freigabe ist abgelaufen'))
        await freigeben(PW, 0)
        check('unbegrenzt: keine Endzeit', await J('S.paused === true && S.releasedUntil === null') and await protokoll('unbegrenzt freigegeben'))
        check('Lage und Bauteile nennen die unbegrenzte Freigabe', 'Unbegrenzt freigegeben' in await T('#screen [data-region="admin-status"]'), await T('#screen [data-region="admin-status"]'))
        await click('#side [data-do="time"][data-arg="1440"]'); await settle()
        check('unbegrenzte Freigabe läuft nicht ab', await J('S.paused === true'))
        await tab('home')
        await click('#screen [data-region="status"] [data-arg="relock"]'); await busy_done(); await settle()
        check('Wieder sperren aus der Übersicht', await J('S.paused === false') and 'Schutz bestätigt' in await T('#screen [data-region="status"] h3'), await T('#screen [data-region="status"] h3'))

        # --- Pflicht-Apps und App-Sperren ---
        await tab('apps')
        await click('#screen [data-do="pick"][data-arg="essential"]'); await settle()
        erste = await J("document.querySelectorAll('.pickbox')[0].value"); zweite = await J("document.querySelectorAll('.pickbox')[1].value")
        check('Auswahlfenster ohne Markenzuordnung', 'Nachbildung des Auswahlfensters von iOS' in await meldung(), await meldung())
        await pg.check('.pickbox[value="%s"]' % erste); await click('#screen [data-do="pickDone"]'); await busy_done(); await settle()
        check('Pflicht-App vorgemerkt', await J('S.essential.length === 1 && S.essential[0] === %r' % erste))
        await click('#screen [data-do="pick"][data-arg="blocked"]'); await settle()
        await pg.check('.pickbox[value="%s"]' % erste); await click('#screen [data-do="pickDone"]'); await busy_done(); await settle()
        check('Pflicht-App lässt sich nicht sperren', 'überschneidet sich' in await meldung() and await J('S.blocked.length === 0'), await meldung()); await weg()
        await click('#screen [data-do="pick"][data-arg="blocked"]'); await settle()
        await pg.check('.pickbox[value="%s"]' % zweite); await click('#screen [data-do="pickDone"]'); await busy_done(); await settle()
        check('App gesperrt, Pflicht-App bleibt frei', await J('S.blocked.length === 1 && shields().apps.length === 1 && !shields().apps.includes(%r)' % erste))
        await click('#screen [data-do="askApp"][data-essential="false"]'); await settle()
        await pg.fill('#dpw', 'falsches-passwort-2'); await click('#screen [data-do="dialogOk"]'); await busy_done(); await settle()
        check('gesperrte App freigeben: falsches Passwort ändert nichts', 'Das Passwort stimmt nicht' in await meldung() and await J('S.blocked.length === 1'), await meldung()); await weg()
        await click('#screen [data-do="askApp"][data-essential="false"]'); await settle()
        await pg.fill('#dpw', PW); await click('#screen [data-do="dialogOk"]'); await busy_done(); await settle()
        check('gesperrte App freigeben: mit Passwort', await J('S.blocked.length === 0') and await protokoll('aus der Sperrliste entfernt')); await weg()
        await click('#screen [data-do="askApp"][data-essential="true"]'); await busy_done(); await settle()
        check('Pflicht-App streichen: ohne Passwort', await J('S.essential.length === 0')); await weg()

        # --- Löschschutz ---
        await click('#side [data-do="deleteApp"]'); await settle()
        check('Löschen bei aktiver Sperre verweigert', 'iOS verweigert das Löschen' in await T('#devnote') and await J('S.dev.installed === true'), await T('#devnote'))
        await tab('admin')
        await pg.fill('#pwr', 'falsches-passwort-3'); await click('#screen [data-do="run"][data-arg="removalOff"]'); await busy_done(); await settle()
        check('Löschschutz ausschalten: falsches Passwort ändert nichts', await J('S.preventRemoval === true'), await meldung()); await weg()
        await pg.fill('#pwr', PW); await click('#screen [data-do="run"][data-arg="removalOff"]'); await busy_done(); await settle()
        check('Löschschutz aus: mit Passwort, im Protokoll', await J('S.preventRemoval === false && shields().denyRemoval === false') and await protokoll('Der Löschschutz wurde ausgeschaltet')); await weg()
        check('Bauteil nennt den ausgeschalteten Löschschutz', 'Der Löschschutz ist aus.' in await J('layerStates().bz.text'), await J('layerStates().bz.text'))
        await click('#screen [data-do="run"][data-arg="removalOn"]'); await busy_done(); await settle()
        check('Löschschutz ein: ohne Passwort', await J('S.preventRemoval === true && shields().denyRemoval === true')); await weg()

        # --- Passwort ändern ---
        await click('#screen [data-do="page"][data-arg="password"]'); await settle()
        await pg.fill('#pwo', PW); await pg.fill('#pwn', NEU); await pg.fill('#pwn2', NEU); await click('#screen [data-do="run"][data-arg="changePassword"]'); await busy_done(); await settle()
        check('Passwort geändert', 'Das Passwort wurde geändert' in await meldung() and await protokoll('Passwort der Vertrauensperson wurde geändert'), await meldung()); await weg()
        await click('#screen [data-do="back"]'); await settle()

        # --- Wartezeit nach Fehlversuchen ---
        for versuch in range(5):
            await freigeben(PW, 15); await weg()            # das alte Passwort gilt nicht mehr
        check('fünf Fehlversuche: nichts freigegeben', await J('S.paused === false && S.cred.failures === 5 && S.cred.lockedUntil > now()'), await J('JSON.stringify([S.cred.failures, S.cred.lockedUntil - now()])'))
        await freigeben(NEU, 15)
        check('Wartezeit sperrt auch das richtige Passwort', 'Zu viele Fehlversuche' in await meldung() and await J('S.paused === false'), await meldung()); await weg()
        await click('#side [data-do="time"][data-arg="15"]'); await settle()
        await freigeben(NEU, 15)
        check('nach der Wartezeit gilt das neue Passwort', await J('S.paused === true && S.cred.failures === 0'), await meldung()); await weg()
        await sperren()

        # --- Zurücksetzen ohne altes Passwort: Wartefrist von 7 Tagen ---
        await tab('admin'); await click('#screen [data-do="page"][data-arg="password"]'); await settle()
        await click('#screen [data-do="run"][data-arg="requestReset"]'); await busy_done(); await settle()
        check('Zurücksetzen angefragt, im Protokoll', 'Zurücksetzen angefragt' in await T('#screen .content') and await protokoll('Zurücksetzen des Passworts wurde angefragt'), await T('#screen .content'))
        check('vor Ablauf kein neues Passwort möglich', await pg.query_selector('#pwx') is None)
        await click('#screen [data-do="back"]'); await settle()
        await freigeben(NEU, 15); await weg()
        check('richtige Passworteingabe löscht die Anfrage', await J('S.cred.resetRequestedAt === null && S.paused === true'))
        await sperren()
        await click('#screen [data-do="page"][data-arg="password"]'); await settle()
        await click('#screen [data-do="run"][data-arg="requestReset"]'); await busy_done(); await settle()
        await click('#side [data-do="time"][data-arg="1440"]'); await settle()
        check('nach einem Tag weiter gesperrt und kein Feld', await pg.query_selector('#pwx') is None and await J('S.paused === false'))
        await click('#side [data-do="time"][data-arg="10080"]'); await settle()
        await pg.fill('#pwx', NEU2); await pg.fill('#pwx2', NEU2); await click('#screen [data-do="run"][data-arg="completeReset"]'); await busy_done(); await settle()
        check('nach 7 Tagen neu gesetzt, Sperren unverändert', 'Die Sperren bleiben unverändert' in await meldung() and await J('S.paused === false') and await protokoll('ohne das alte Passwort neu gesetzt'), await meldung()); await weg()
        await click('#screen [data-do="back"]'); await settle()

        # --- Löschen während einer Freigabe, Neuinstallation mit bisherigem Passwort ---
        await freigeben(NEU2, 0); await weg()
        check('Freigabe mit dem zurückgesetzten Passwort', await J('S.paused === true'))
        await click('#side [data-do="deleteApp"]'); await settle()
        check('während der Freigabe lässt sich Poleward löschen', await J('S.dev.installed === false && S.cred !== null') and 'Poleward ist gelöscht' in await T('#screen'), await T('#devnote'))
        check('gelöscht: Lage und Bauteile ohne Schutz', await J("lageJetzt().ton === 'aus' && layerStates().s1.ton === 'aus'"))
        await click('#screen [data-do="reinstall"]'); await settle()
        await tab('admin')
        check('Neuinstallation verlangt das bisherige Passwort', await pg.query_selector('#pw2') is None and 'bereits ein Poleward-Passwort hinterlegt' in await T('#screen .content'), await T('#screen .content'))
        await pg.fill('#pw', 'irgendein-anderes-passwort'); await click('#screen [data-do="run"][data-arg="setup"]'); await busy_done(); await settle()
        check('Neuinstallation: falsches Passwort richtet nichts ein', await J('S.admin === false'), await meldung()); await weg()
        await pg.fill('#pw', NEU2); await click('#screen [data-do="run"][data-arg="setup"]'); await busy_done(); await settle()
        check('Neuinstallation eingerichtet und als Warnung vermerkt', await J("S.admin === true && S.events.some(e => e.level === 'warning' && e.text.includes('neu eingerichtet'))"), await meldung()); await weg()

        # --- Protokoll ---
        await tab('home')
        check('Übersicht zählt die Warnungen', 'Warnungen)' in await T('#screen [data-do="page"][data-arg="journal"]'), await T('#screen [data-do="page"][data-arg="journal"]'))
        await click('#screen [data-do="page"][data-arg="journal"]'); await settle()
        check('Protokoll zeigt Einträge mit Zeit', await pg.locator('#screen .event').count() >= 2 and 'neu eingerichtet' in await T('#screen .content'))
        check('kein waagrechter Überlauf', await J('document.documentElement.scrollWidth <= window.innerWidth'))
        check('keine Fehler in der Konsole', not logs, logs[:5])
        check('keine Netzanfragen', not reqs, reqs[:5])
        await b.close()
    print('== %d bestanden, %d fehlgeschlagen' % (len(ok), len(bad)))
    if bad: print('FEHLGESCHLAGEN:', bad)
asyncio.run(main())
sys.exit(1 if bad else 0)
