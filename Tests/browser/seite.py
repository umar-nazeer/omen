"""Gemeinsames Werkzeug der Browser-Abläufe: Chrome starten, die Testlabor-Einzeldatei öffnen,
Konsolenmeldungen und Netzanfragen mitschreiben. Braucht Playwright (pip install playwright) und einen
Chrome oder Chromium: zuerst die Variable OMEN_CHROME (Pfad zur Programmdatei), dann ein installiertes
Google Chrome, sonst das Chromium von Playwright (playwright install chromium)."""
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TESTLABOR = (ROOT / 'Preview' / 'Omen-Testlabor.html').as_uri()
PRAESENTATION = (ROOT / 'Preview' / 'index.html').as_uri()

async def starte(p, webgl=True):
    # Mit WebGL: Software-Renderer zulassen, damit die 3D-Bühne auch ohne Grafikkarte läuft. Ohne: Standbild.
    args = ['--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] if webgl else ['--disable-gpu', '--disable-3d-apis', '--disable-webgl']
    pfad = os.environ.get('OMEN_CHROME')
    if pfad: return await p.chromium.launch(executable_path=pfad, headless=True, args=args)
    try: return await p.chromium.launch(channel='chrome', headless=True, args=args)
    except Exception: return await p.chromium.launch(headless=True, args=args)

async def open_page(p, url, w=1440, h=900, scale=1, reduced=False, offline=False, webgl=True, touch=False, vorab=None):
    b = await starte(p, webgl)
    ctx = await b.new_context(viewport={'width': w, 'height': h}, device_scale_factor=scale, reduced_motion='reduce' if reduced else 'no-preference',
                              offline=offline, has_touch=touch, is_mobile=touch)
    if vorab: await ctx.add_init_script(vorab)      # läuft vor den Skripten der Seite (clip.py stellt damit die Uhr)
    pg = await ctx.new_page()
    logs = []
    pg.on('console', lambda m: logs.append(m.type + ': ' + m.text) if m.type in ('error', 'warning') and 'GPU stall' not in m.text else None)
    pg.on('pageerror', lambda e: logs.append('PAGEERROR: ' + str(e)))
    pg.on('requestfailed', lambda r: logs.append('REQFAILED: ' + r.url[:120]))
    reqs = []
    # Alles ausser eingebetteten Daten und lokalen Dateien zählt als Netzanfrage.
    pg.on('request', lambda r: reqs.append(r.url) if not r.url.startswith(('data:', 'file:', 'blob:')) else None)
    await pg.goto(url)
    return b, pg, logs, reqs
