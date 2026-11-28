"""Kurzer Clip des Wegs vom Tipp auf das O bis zum Prüfergebnis, aufgenommen aus der Testlabor-Einzeldatei.

Die Aufnahme läuft Bild für Bild: Eine gestellte Uhr ersetzt in der Seite Zeitgeber, Bildwechsel und Datum,
CSS-Übergänge werden angehalten und mit derselben Uhr weitergestellt. So entstehen genau 30 Bilder je Sekunde,
auch wenn der Rechner die 3D-Bühne langsamer zeichnet. Bedient wird mit echten Mauseingaben; der Zeiger im
Bild ist eingeblendet, weil ein Browser ohne Fenster keinen zeichnet. Kein Ton.

Braucht Playwright, Chrome und ffmpeg. Aufruf: python3 Tests/browser/clip.py <ziel.mp4> [--probe ORDNER]
Mit --probe entstehen nur Standbilder der wichtigsten Momente zum Ansehen vor der ganzen Aufnahme.
"""
import asyncio, base64, subprocess, sys
from pathlib import Path
from playwright.async_api import async_playwright
from seite import open_page, TESTLABOR

W, H, FPS = 1440, 900, 30
UHR = r'''
(() => {
  const RealDate = Date, epoch = RealDate.now();
  let jetzt = 0, lauf = 1, bilder = [];
  const wecker = new Map(), beginn = new WeakMap();
  performance.now = () => jetzt;
  class GestellteZeit extends RealDate {
    constructor(...a) { if (a.length) super(...a); else super(epoch + jetzt); }
    static now() { return epoch + jetzt; }
  }
  window.Date = GestellteZeit;
  window.setTimeout = (fn, ms, ...a) => { const id = lauf++; wecker.set(id, { um: jetzt + Math.max(0, Number(ms) || 0), fn, a, alle: 0 }); return id; };
  window.setInterval = (fn, ms, ...a) => { const id = lauf++, alle = Math.max(1, Number(ms) || 0); wecker.set(id, { um: jetzt + alle, fn, a, alle }); return id; };
  window.clearTimeout = window.clearInterval = id => { wecker.delete(id); };
  window.requestAnimationFrame = fn => { const id = lauf++; bilder.push({ id, fn }); return id; };
  window.cancelAnimationFrame = id => { bilder = bilder.filter(b => b.id !== id); };
  window.__film = {
    schritt(dt) {
      jetzt += dt;
      for (let schutz = 0; schutz < 2000; schutz++) {
        let faellig = null;
        for (const [id, w] of wecker) if (w.um <= jetzt && (!faellig || w.um < faellig.w.um)) faellig = { id, w };
        if (!faellig) break;
        if (faellig.w.alle) faellig.w.um += faellig.w.alle; else wecker.delete(faellig.id);
        try { if (typeof faellig.w.fn === 'function') faellig.w.fn(...faellig.w.a); } catch (e) { console.error(e); }
      }
      const dran = bilder; bilder = [];
      for (const b of dran) { try { b.fn(jetzt); } catch (e) { console.error(e); } }
      // CSS-Übergänge und -Animationen: anhalten und mit der gestellten Uhr weiterführen.
      for (const a of document.getAnimations()) {
        if (!beginn.has(a)) { beginn.set(a, jetzt); try { a.pause(); } catch (e) {} }
        const t = jetzt - beginn.get(a), ende = a.effect ? a.effect.getComputedTiming().endTime : 0;
        try { if (t >= ende) a.finish(); else a.currentTime = t; } catch (e) {}
      }
    },
    zeiger(x, y) {
      let z = document.getElementById('film-zeiger');
      if (!z) {
        z = document.createElement('div'); z.id = 'film-zeiger';
        z.style.cssText = 'position:fixed;left:0;top:0;width:26px;height:26px;pointer-events:none;z-index:2147483647;will-change:transform';
        z.innerHTML = '<svg viewBox="0 0 26 26" width="26" height="26"><path d="M4 2.5v18.2l4.9-4.3 3.1 7.1 3.2-1.4-3.1-7 6.5-.5z" fill="#fff" stroke="#0a0b0d" stroke-width="1.6" stroke-linejoin="round"/></svg>';
        document.documentElement.appendChild(z);
        const st = document.createElement('style');
        st.textContent = '@keyframes film-tipp{from{transform:translate(-50%,-50%) scale(.3);opacity:.9}to{transform:translate(-50%,-50%) scale(1);opacity:0}}.film-tipp{position:fixed;width:54px;height:54px;border-radius:50%;border:2px solid #a9dcff;pointer-events:none;z-index:2147483646;animation:film-tipp 460ms ease-out forwards}';
        document.head.appendChild(st);
      }
      z.style.transform = 'translate(' + (x - 4) + 'px,' + (y - 2.5) + 'px)';
    },
    tipp(x, y) { const r = document.createElement('div'); r.className = 'film-tipp'; r.style.left = x + 'px'; r.style.top = y + 'px'; document.documentElement.appendChild(r); setTimeout(() => r.remove(), 600); }
  };
})();
'''

async def main():
    ziel = Path(sys.argv[1]).resolve()
    probe = Path(sys.argv[sys.argv.index('--probe') + 1]).resolve() if '--probe' in sys.argv else None
    if probe: probe.mkdir(parents=True, exist_ok=True)
    async with async_playwright() as p:
        b, pg, logs, reqs = await open_page(p, TESTLABOR, W, H, vorab=UHR)
        await pg.wait_for_timeout(1500)                       # Bilder und Schriften laden in echter Zeit
        cdp = await pg.context.new_cdp_session(pg)
        ffmpeg = None; roh = ziel.with_name('aufnahme-' + ziel.name)
        if not probe:
            ffmpeg = subprocess.Popen(['ffmpeg', '-y', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', str(FPS), '-c:v', 'mjpeg', '-i', '-',
                                       '-c:v', 'libx264', '-crf', '19', '-preset', 'veryfast', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', str(roh)], stdin=subprocess.PIPE)
        stand = {'bild': 0, 'x': 1010.0, 'y': 700.0}
        merken = {}                                           # Bildnummer → Name eines Probebilds

        async def bild():
            await pg.evaluate('__film.schritt(%f); __film.zeiger(%f, %f)' % (1000 / FPS, stand['x'], stand['y']))
            stand['bild'] += 1
            if probe and stand['bild'] not in merken: return
            aufnahme = base64.b64decode((await cdp.send('Page.captureScreenshot', {'format': 'jpeg', 'quality': 92}))['data'])
            if probe: (probe / ('%s.jpg' % merken[stand['bild']])).write_bytes(aufnahme)
            else: ffmpeg.stdin.write(aufnahme)
        async def halte(n):
            for _ in range(n): await bild()
        async def probebild(name): merken[stand['bild'] + 1] = name; await bild()
        async def gleite(x, y, n):
            x0, y0 = stand['x'], stand['y']
            for i in range(1, n + 1):
                t = i / n; t = t * t * (3 - 2 * t)
                stand['x'], stand['y'] = x0 + (x - x0) * t, y0 + (y - y0) * t
                await pg.mouse.move(stand['x'], stand['y']); await bild()
        async def mitte(selector):
            r = await pg.evaluate("(() => { const r = document.querySelector(%r).getBoundingClientRect(); return [r.left + r.width / 2, r.top + r.height / 2]; })()" % selector)
            return r[0], r[1]
        async def tippe():
            await pg.evaluate('__film.tipp(%f, %f)' % (stand['x'], stand['y']))
            await pg.mouse.down(); await halte(3); await pg.mouse.up(); await halte(2)
        async def bis(bedingung, hoechstens=120):
            for _ in range(hoechstens):
                if await pg.evaluate(bedingung): return
                await bild()

        # 1. Die Marke: Standbild, dann die 3D-Bühne. Ein kurzer Zug dreht das O und zeigt die Tiefe.
        await pg.mouse.move(stand['x'], stand['y']); await halte(30)
        ox, oy = await mitte('.orb')
        await gleite(ox + 20, oy + 6, 26); await halte(4)
        await probebild('1-uebersicht')
        await pg.mouse.down(); await gleite(ox + 150, oy - 12, 20); await gleite(ox + 60, oy + 14, 16); await pg.mouse.up(); await halte(14)
        # 2. Tipp auf das O: die Bauteile fahren auseinander und werden beschriftet.
        ox, oy = await mitte('.orb'); await gleite(ox, oy, 12); await tippe(); await halte(22)
        await probebild('2-auseinander'); await halte(34)
        await probebild('3-beschriftet')
        # 3. Adresse prüfen, noch ohne Einrichtung: keine Schicht greift.
        await gleite(*await mitte('#pruefen'), 24); await tippe(); await halte(12)
        await probebild('4-lichtpunkt-unterwegs'); await halte(46)
        await probebild('5-offen')
        # 4. Die Einrichtung nachholen: Passwort, Safari-Erweiterungen, Bildschirmzeit-Zugriff.
        await gleite(*await mitte('#pult [data-do="guide"][data-arg="passwort"]'), 22); await tippe()
        await bis('S.admin === true'); await halte(16)
        await gleite(*await mitte('#pult [data-do="guide"][data-arg="safari"]'), 16); await tippe(); await halte(34)
        await probebild('6-segmente-sitzen')
        await gleite(*await mitte('#pult [data-do="guide"][data-arg="bildschirmzeit"]'), 16); await tippe(); await halte(40)
        await probebild('7-schutz-bestaetigt')
        # 5. Dieselbe Adresse nochmals: Safari lässt sie durch, Apples Filter bleibt offen.
        await gleite(*await mitte('#pruefen'), 22); await tippe(); await halte(62)
        await probebild('8-systemfilter-offen')
        # 6. example.org selbst sperren und erneut prüfen: der Lichtpunkt hält am eigenen Segment.
        await gleite(*await mitte('#pult [data-do="guide"][data-arg="domain"]'), 22); await tippe()
        await bis("S.manual.includes('example.org')"); await halte(26)
        await gleite(*await mitte('#pruefen'), 22); await tippe(); await halte(14)
        await probebild('9-lichtpunkt-zum-segment'); await halte(40)
        await gleite(stand['x'] - 60, stand['y'] + 150, 18); await halte(60)
        await probebild('10-eigene-website-sperre')

        if ffmpeg:
            ffmpeg.stdin.close()
            if ffmpeg.wait() != 0: raise SystemExit('ffmpeg ist gescheitert')
            roh.replace(ziel)                                  # erst die fertige Datei bekommt den Namen
        print('%d Bilder, %.1f Sekunden%s' % (stand['bild'], stand['bild'] / FPS, '' if probe else ', geschrieben: ' + str(ziel)))
        print('Konsole:', logs, '| Netzanfragen:', reqs)
        await b.close()
asyncio.run(main())
