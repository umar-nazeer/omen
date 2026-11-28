"""Präsentationsseite (Preview/index.html) über die normalen Bedienelemente: Bühne, Explosionsansicht,
Bestand aus den Projektdaten, direkte Wege ins Testlabor. Die Seite bringt kein eigenes Regelmodell mit.
Aufruf: python3 ablauf_praesentation.py <breite> <höhe> [touch] [reduziert] [offline] [ohnegl]"""
import asyncio, sys
from playwright.async_api import async_playwright
from seite import open_page, PRAESENTATION as URL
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
        async def click(sel): await pg.locator(sel).first.scroll_into_view_if_needed(); await pg.locator(sel).first.click()
        print('== Präsentation', w, 'x', h, flags)
        check('Renderer wie erwartet', await pg.get_attribute('#buehne', 'data-renderer') == ('standbild' if 'ohnegl' in flags else 'gl'), await pg.get_attribute('#buehne', 'data-renderer'))
        check('kein waagrechter Überlauf', await pg.evaluate('document.documentElement.scrollWidth <= window.innerWidth'))
        check('kein eigenes Regelmodell', await pg.evaluate("typeof testUrl === 'undefined' && typeof S === 'undefined'"))
        await click('[data-buehne="erkunden"]'); await pg.wait_for_timeout(1300)
        check('Erkunden öffnet die Bauteile', await pg.get_attribute('#buehne', 'data-ansicht') == 'erkunden' and await pg.locator('.teil').count() == 5)
        await click('.teil-sp'); await pg.wait_for_timeout(500)
        check('Segment erklärt seine Funktion', 'eigenen Domains' in await T('.teil-sp'), await T('.teil-sp'))
        await pg.keyboard.press('Escape'); await pg.wait_for_timeout(300)
        await click('[data-buehne="uebersicht"]'); await pg.wait_for_timeout(1000)
        check('Zur Übersicht setzt zurück', await pg.get_attribute('#buehne', 'data-ansicht') == 'uebersicht')
        bestand = await pg.evaluate('JSON.stringify(window.OMEN_BESTAND)')
        zahl = await pg.evaluate("OMEN_BESTAND.domains.toString().replace(/\\B(?=(\\d{3})+(?!\\d))/g, '\u2019')")
        check('Bestand aus den Projektdaten, als Bestand beschriftet', zahl in await T('main') and 'Bestand' in await T('main'), bestand)
        check('drei Embleme mit Ziel im Testlabor', await pg.evaluate("[...document.querySelectorAll('a.emblem')].map(a => a.getAttribute('href')).join()") == 'Omen-Testlabor.html#grundbestand,Omen-Testlabor.html#casino,Omen-Testlabor.html#apps')
        titel = await pg.evaluate("[...document.querySelectorAll('a.emblem .emblem-titel')].map(h => h.textContent.trim()).join(' | ')")
        check('Titel der Embleme', titel == 'X PORNOGRAFIE | X CASINO | X GAMESUCHT', titel)
        await click('a[href="Omen-Testlabor.html#pruefen"]'); await pg.wait_for_timeout(2500)
        check('Verknüpfung führt ins Testlabor zum Prüfpult', pg.url.endswith('Omen-Testlabor.html#pruefen') and await pg.evaluate("typeof testUrl === 'function'") and await pg.get_attribute('#buehne', 'data-ansicht') == 'erkunden', pg.url)
        await click('#pruefen'); await pg.wait_for_timeout(1500 if 'reduziert' not in flags else 300)
        check('dort lässt sich sofort prüfen', 'Safari: offen' in await T('#result'), (await T('#result'))[:80])
        check('keine Fehler in der Konsole', not logs, logs[:5])
        check('keine Netzanfragen', not reqs, reqs[:5])
        await b.close()
    print('== %d bestanden, %d fehlgeschlagen' % (len(ok), len(bad)))
    if bad: print('FEHLGESCHLAGEN:', bad)
asyncio.run(main())
sys.exit(1 if bad else 0)
