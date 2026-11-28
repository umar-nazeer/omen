"""Bildschirmfotos der Vorschau für Preview/Ansichten: Desktop (1440 x 900) und iPhone-Grösse (390 x 844, doppelte
Auflösung). Die Zustände entstehen über die normalen Bedienelemente der Seite.
Aufruf: python3 Tests/browser/ansichten.py [zielordner]"""
import asyncio, sys
from pathlib import Path
from playwright.async_api import async_playwright
from seite import open_page, TESTLABOR, PRAESENTATION, ROOT

ZIEL = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else ROOT / 'Preview' / 'Ansichten'

async def testlabor(p, name, w, h, scale, touch, webgl=True):
    b, pg, logs, reqs = await open_page(p, TESTLABOR, w, h, scale=scale, touch=touch, webgl=webgl)
    await pg.wait_for_timeout(1800)
    async def click(sel): await pg.locator(sel).first.scroll_into_view_if_needed(); await pg.locator(sel).first.click(); await pg.wait_for_timeout(450)
    async def foto(titel, voll=False): await pg.screenshot(path=str(ZIEL / ('%s-%s.png' % (name, titel))), full_page=voll); print('  ', name, titel)
    async def oben(sel='#buehne', mitte=False):
        # Ohne weiches Rollen an die Stelle springen: sonst zeigt das Foto einen Zwischenstand.
        await pg.evaluate("(() => { const r = document.querySelector(%r).getBoundingClientRect(); const y = %s; window.scrollTo({ top: Math.max(0, y), behavior: 'instant' }); })()"
                          % (sel, 'window.scrollY + r.top + r.height / 2 - window.innerHeight / 2' if mitte else 'window.scrollY + r.top - 64'))
        await pg.wait_for_timeout(600)
    async def pruefe(): await click('#pruefen'); await pg.wait_for_timeout(1500)

    if not webgl:
        await click('[data-buehne="erkunden"]'); await pg.wait_for_timeout(900); await pruefe(); await oben()
        await foto('8-Standbild-ohne-3D'); await b.close(); return
    await foto('1-Uebersicht')
    await click('[data-buehne="erkunden"]'); await pg.wait_for_timeout(1300)
    for schritt in ['passwort', 'safari', 'bildschirmzeit']:
        await click('#pult [data-do="guide"][data-arg="%s"]' % schritt); await pg.wait_for_timeout(1200)
    await oben(); await click('.teil-sp'); await pg.wait_for_timeout(600)
    await foto('2-Bauteile-mit-Erklaerung')
    await pg.keyboard.press('Escape'); await pg.wait_for_timeout(300)
    await click('#pult [data-do="guide"][data-arg="domain"]'); await pg.wait_for_timeout(1300)
    await pruefe(); await oben('#pult' if w < 700 else '#buehne')
    await foto('3-Pruefergebnis-eigene-Sperre')
    await click('#side [data-do="ext"][data-arg="personal"]'); await pg.wait_for_timeout(600)
    await pruefe(); await oben('#pult' if w < 700 else '#buehne')
    await foto('4-Segment-aus')
    await click('#side [data-do="ext"][data-arg="personal"]'); await pg.wait_for_timeout(600)
    await click('#screen [data-do="tab"][data-arg="admin"]')
    await pg.fill('#pw', 'omen-demo-2026'); await pg.select_option('#minutes', '15'); await click('#screen [data-do="run"][data-arg="release"]'); await pg.wait_for_timeout(1500)
    await pruefe(); await oben('#pult' if w < 700 else '#buehne')
    await foto('5-Freigabe-mit-Endzeit')
    await click('#screen [data-do="tab"][data-arg="home"]'); await oben('.phone', mitte=True)
    await foto('6-iPhone-Nachbildung')
    await click('#screen [data-do="run"][data-arg="relock"]'); await pg.wait_for_timeout(1200)
    await oben('#bereiche'); await pg.wait_for_timeout(600)
    await foto('7-Embleme')
    print('   Konsole:', logs, '| Netzanfragen:', reqs)
    await b.close()

async def praesentation(p, name, w, h, scale, touch):
    b, pg, logs, reqs = await open_page(p, PRAESENTATION, w, h, scale=scale, touch=touch)
    await pg.wait_for_timeout(1800)
    await pg.screenshot(path=str(ZIEL / ('%s-9-Praesentation.png' % name))); print('  ', name, '9-Praesentation')
    await b.close()

async def main():
    ZIEL.mkdir(parents=True, exist_ok=True)
    async with async_playwright() as p:
        await testlabor(p, 'Desktop', 1440, 900, 1, False)
        await testlabor(p, 'Desktop', 1440, 900, 1, False, webgl=False)
        await praesentation(p, 'Desktop', 1440, 900, 1, False)
        await testlabor(p, 'iPhone', 390, 844, 2, True)
        await praesentation(p, 'iPhone', 390, 844, 2, True)
asyncio.run(main())
