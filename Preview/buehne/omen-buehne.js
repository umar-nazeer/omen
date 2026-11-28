/* Omen-Bühne: verbindet das Logo, die 3D-Szene, die Beschriftung der Bauteile und den Lichtpunkt.
 *
 * Die Bühne kennt weder Regeln noch App-Zustand. Sie fragt die Seite über cfg.status(id) nach Farbton und Text
 * je Bauteil und zeigt, was sie bekommt. Erkunden verändert nichts: es blendet nur um.
 *
 * Ohne 3D-Renderer (kein WebGL oder Kontext verloren) bleibt das Standbild stehen; Beschriftung, Details,
 * Prüfung und Lichtpunkt arbeiten dann mit der Liste der Bauteile.
 */
(function (global) {
'use strict';

/* Lage des Atoms im Logo-Bild. Muss zu tools/make_stage_assets.py passen. */
const LOCKUP = { aspect: 1.8814, centreX: 0.2753, centreY: 0.4923, ring: 0.1267, letters: 0.4089 };
const STORE = 'omen-vorlieben-v1';

/* ---------- Vorlieben: Bewegung und Ton ---------- */
const media = global.matchMedia ? global.matchMedia('(prefers-reduced-motion: reduce)') : { matches: false, addEventListener() {} };
const prefs = { bewegung: null, ton: false };       // bewegung: null folgt dem System
try { Object.assign(prefs, JSON.parse(global.localStorage.getItem(STORE) || '{}')); } catch (e) { /* ohne Speicher gelten die Vorgaben */ }
const watchers = [];
function ruhig() { return prefs.bewegung === null ? media.matches : !prefs.bewegung; }
function savePrefs() { try { global.localStorage.setItem(STORE, JSON.stringify(prefs)); } catch (e) { /* bleibt bis zum Neuladen */ } }
function applyPrefs() {
  document.documentElement.classList.toggle('ruhig', ruhig());
  for (const b of document.querySelectorAll('[data-vorliebe="bewegung"]')) {
    b.setAttribute('aria-pressed', String(!ruhig()));
    const label = b.querySelector('span'); if (label) label.textContent = ruhig() ? 'Bewegung aus' : 'Bewegung an';
    b.title = ruhig() ? 'Bewegung ist reduziert. Antippen schaltet sie ein.' : 'Bewegung ist an. Antippen reduziert sie.';
  }
  for (const b of document.querySelectorAll('[data-vorliebe="ton"]')) {
    b.setAttribute('aria-pressed', String(prefs.ton));
    const label = b.querySelector('span'); if (label) label.textContent = prefs.ton ? 'Ton an' : 'Ton aus';
    b.title = prefs.ton ? 'Ton ist an.' : 'Ton ist aus.';
  }
  for (const fn of watchers) fn();
}
document.addEventListener('click', event => {
  const b = event.target.closest && event.target.closest('[data-vorliebe]');
  if (!b) return;
  if (b.dataset.vorliebe === 'bewegung') prefs.bewegung = ruhig();      // ruhig → Bewegung an, sonst aus
  else { prefs.ton = !prefs.ton; if (prefs.ton) ton('klick'); }
  savePrefs(); applyPrefs();
});
if (media.addEventListener) media.addEventListener('change', applyPrefs);

/* Ton ist aus, bis ihn jemand einschaltet. Kurze mechanische Geräusche, im Browser erzeugt. */
let audio = null;
function ton(name) {
  if (!prefs.ton) return;
  try {
    const Ctx = global.AudioContext || global.webkitAudioContext; if (!Ctx) return;
    audio = audio || new Ctx(); if (audio.state === 'suspended') audio.resume();
    const t = audio.currentTime;
    const click = (at, freq, len, gain) => {
      const o = audio.createOscillator(), g = audio.createGain();
      o.type = 'triangle'; o.frequency.setValueAtTime(freq, at); o.frequency.exponentialRampToValueAtTime(freq * 0.45, at + len);
      g.gain.setValueAtTime(0.0001, at); g.gain.exponentialRampToValueAtTime(gain, at + 0.004); g.gain.exponentialRampToValueAtTime(0.0001, at + len);
      o.connect(g); g.connect(audio.destination); o.start(at); o.stop(at + len + 0.02);
    };
    if (name === 'rast') { click(t, 150, 0.09, 0.22); click(t + 0.012, 1900, 0.025, 0.05); }
    else if (name === 'iris') { click(t, 2400, 0.02, 0.05); click(t + 0.07, 1700, 0.03, 0.06); click(t + 0.15, 420, 0.05, 0.10); }
    else if (name === 'taste') { click(t, 520, 0.04, 0.10); click(t + 0.19, 760, 0.03, 0.06); }
    else if (name === 'halt') { click(t, 320, 0.07, 0.12); click(t + 0.01, 2100, 0.02, 0.04); }
    else click(t, 1200, 0.03, 0.06);
  } catch (e) { /* Ton ist Beiwerk */ }
}

const el = (tag, cls, html) => { const n = document.createElement(tag); if (cls) n.className = cls; if (html !== undefined) n.innerHTML = html; return n; };
const esc = v => String(v).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const ease = t => (t < 0.5 ? 2 * t * t : 1 - Math.pow(-2 * t + 2, 2) / 2);

/* cfg: { teile: [{id, nr, name, satz, bestand}], status(id) → {ton, sitzt, text}, lage() → {ton, text}, onModus(modus) } */
function mount(root, cfg) {
  const rahmen = root.querySelector('.buehne-rahmen');
  const gruppen = { uebersicht: root.querySelector('[data-gruppe="uebersicht"]'), erkunden: root.querySelector('[data-gruppe="erkunden"]') };
  const lockup = root.querySelector('.lockup'), feld = root.querySelector('.objektfeld'), ort = root.querySelector('.objekt-ort');
  const liste = root.querySelector('.teile'), lage = root.querySelector('.lage'), linien = root.querySelector('.leitlinien'), marken = root.querySelector('.marken');
  let modus = 'uebersicht', offen = null, rueckkehr = null, gezogen = null;

  for (const g of Object.values(gruppen)) g.addEventListener('animationend', () => g.classList.remove('kommt'));
  const canvas = el('canvas', 'buehne-canvas'); canvas.setAttribute('aria-hidden', 'true'); root.insertBefore(canvas, root.firstChild);
  const orb = el('button', 'orb'); orb.type = 'button'; orb.setAttribute('aria-expanded', 'false');
  orb.innerHTML = '<span class="nur-vorlesen"></span>'; rahmen.appendChild(orb);
  const hinweis = el('span', 'orb-hinweis', 'Ziehen dreht · Antippen öffnet'); hinweis.setAttribute('aria-hidden', 'true'); rahmen.appendChild(hinweis);
  const punkt = el('div', 'lichtpunkt'); punkt.setAttribute('aria-hidden', 'true'); document.body.appendChild(punkt);
  const marke = el('div', 'lichtmarke'); marke.setAttribute('aria-hidden', 'true'); document.body.appendChild(marke);

  /* ----- Bauteile als normale Schaltflächen ----- */
  const teilKnoten = {};
  for (const t of cfg.teile) {
    const li = el('li', 'teil teil-' + t.id); li.dataset.teil = t.id; li.dataset.ton = 'ruhe';
    li.innerHTML = '<button type="button" class="teil-kopf" aria-expanded="false" aria-controls="teil-' + t.id + '-mehr">'
      + '<span class="teil-nr" aria-hidden="true">' + t.nr + '</span><span class="teil-name">' + esc(t.name) + '</span>'
      + '<span class="teil-status"><i class="lampe" aria-hidden="true"></i><span class="teil-text"></span></span></button>'
      + '<div class="teil-mehr" id="teil-' + t.id + '-mehr" hidden><p>' + esc(t.satz) + '</p><p class="bestand"></p></div>';
    liste.appendChild(li);
    const badge = el('i', '', String(t.nr)); marken.appendChild(badge);
    const line = document.createElementNS('http://www.w3.org/2000/svg', 'path'), dot = document.createElementNS('http://www.w3.org/2000/svg', 'circle');
    dot.setAttribute('r', '3.5'); linien.appendChild(line); linien.appendChild(dot);
    teilKnoten[t.id] = { li, knopf: li.querySelector('button'), text: li.querySelector('.teil-text'), mehr: li.querySelector('.teil-mehr'), bestand: li.querySelector('.bestand'), badge, line, dot, def: t };
    teilKnoten[t.id].knopf.addEventListener('click', () => oeffne(offen === t.id ? null : t.id));
  }
  function oeffne(id) {
    offen = id;
    for (const key in teilKnoten) {
      const k = teilKnoten[key], on = key === id;
      k.knopf.setAttribute('aria-expanded', String(on)); k.mehr.hidden = !on; k.li.dataset.offen = String(on);
      k.line.classList.toggle('aktiv', on);
    }
    if (szene) szene.highlight(id);
    folge();
  }

  /* ----- Szene ----- */
  let szene = null, bereit = false;
  function standbild() { szene = null; bereit = false; root.dataset.renderer = 'standbild'; folge(); }
  if (global.OmenSzene && !cfg.ohneSzene) {
    szene = global.OmenSzene.create(canvas, { onLost: standbild, onError: () => {} });
    if (szene) { szene.setCalm(ruhig()); szene.onFrame(folge); }
  }

  function sicht(m) {
    const base = canvas.getBoundingClientRect();
    if (m === 'uebersicht') {
      const r = lockup.getBoundingClientRect();
      return { cx: r.left - base.left + r.width * LOCKUP.centreX, cy: r.top - base.top + r.height * LOCKUP.centreY, r: r.width * LOCKUP.ring };
    }
    const r = ort.getBoundingClientRect();
    return { cx: r.left - base.left + r.width / 2, cy: r.top - base.top + r.height / 2, r: Math.max(40, Math.min(r.width / 4.5, r.height / 3.75)) };
  }
  function legeOrb() {
    const base = rahmen.getBoundingClientRect(), c = canvas.getBoundingClientRect(), v = sicht(modus);
    const x = v.cx + c.left - base.left, y = v.cy + c.top - base.top;
    if (modus === 'uebersicht') {
      const d = v.r * 2.9;
      Object.assign(orb.style, { left: (x - d / 2) + 'px', top: (y - d / 2) + 'px', width: d + 'px', height: d + 'px', borderRadius: '50%' });
      hinweis.style.transform = 'translate(' + x.toFixed(1) + 'px,' + (y + v.r * 2.02).toFixed(1) + 'px) translate(-50%, 0)';
    } else {
      const r = ort.getBoundingClientRect();
      Object.assign(orb.style, { left: (r.left - base.left) + 'px', top: (r.top - base.top) + 'px', width: r.width + 'px', height: r.height + 'px', borderRadius: '28px' });
    }
  }
  function messen(sofort) {
    if (szene) { szene.resize(); szene.setView(sicht(modus), sofort); }
    legeOrb(); folge();
  }

  /* Bildschirmpunkt eines Bauteils (im Fenster). Ohne Szene dient die Nummer in der Liste als Ziel. */
  function anker(id, t) {
    if (szene && bereit) {
      const c = canvas.getBoundingClientRect(), p = szene.point(id, t);
      return { x: c.left + p.x, y: c.top + p.y };
    }
    const k = teilKnoten[id];
    if (k) { const r = k.li.querySelector('.teil-nr').getBoundingClientRect(); return { x: r.left + r.width / 2, y: r.top + r.height / 2 }; }
    const r = root.querySelector('.standbild').getBoundingClientRect();          // Kern: die Mitte des Atoms im Standbild
    return { x: r.left + r.width * LOCKUP.centreX, y: r.top + r.height * LOCKUP.centreY };
  }
  /* Nach jedem Bild: Leitlinien, Nummern und der ruhende Lichtpunkt folgen dem Objekt. */
  function folge() {
    if (modus === 'erkunden' && szene && bereit) {
      const f = feld.getBoundingClientRect();
      for (const id in teilKnoten) {
        const k = teilKnoten[id], a = anker(id), ax = a.x - f.left, ay = a.y - f.top;
        k.badge.style.transform = 'translate(' + ax.toFixed(1) + 'px,' + ay.toFixed(1) + 'px)';
        const b = k.knopf.getBoundingClientRect(), oben = b.top + b.height / 2 < f.top + f.height / 2;
        const lx = Math.min(Math.max(a.x, b.left + 18), b.right - 18) - f.left, ly = (oben ? b.bottom : b.top) - f.top;
        k.line.setAttribute('d', 'M' + lx.toFixed(1) + ' ' + ly.toFixed(1) + 'L' + ax.toFixed(1) + ' ' + ay.toFixed(1));
        k.dot.setAttribute('cx', ax.toFixed(1)); k.dot.setAttribute('cy', ay.toFixed(1));
      }
    }
    if (licht.plan && !licht.laeuft) setzeLicht(licht.ziel());
  }

  /* ----- Übersicht ↔ Erkunden ----- */
  function setModus(next, opt) {
    opt = opt || {};
    if (next === modus) { if (opt.fokus) opt.fokus(); return; }
    const vorher = modus; modus = next;
    if (next === 'erkunden') rueckkehr = opt.von || document.activeElement;
    root.dataset.ansicht = next;
    gruppen[vorher].hidden = true; gruppen[next].hidden = false;
    // Die Einblendung wird nach dem Ablauf wieder entfernt: sonst läge die Gruppe als eigene Ebene unter dem Canvas.
    if (!ruhig()) { gruppen[next].classList.remove('kommt'); void gruppen[next].offsetWidth; gruppen[next].classList.add('kommt'); }
    orb.setAttribute('aria-expanded', String(next === 'erkunden'));
    orb.querySelector('span').textContent = next === 'erkunden' ? 'Objekt drehen oder ein Bauteil antippen. Eingabetaste führt zur Übersicht.' : 'Schutz erkunden: das O öffnen. Pfeiltasten drehen das Objekt.';
    hinweis.hidden = next !== 'uebersicht';
    if (next === 'uebersicht') { oeffne(null); loescheLicht(); }
    if (szene) { szene.resize(); szene.setMode(next === 'erkunden' ? 'explore' : 'overview'); szene.setView(sicht(next)); szene.recenter(); }
    legeOrb(); aktualisiere(); folge();
    if (cfg.onModus) cfg.onModus(next);
    // Fokus: beim Öffnen auf die Überschrift der neuen Ansicht, beim Schliessen zurück zum Auslöser.
    if (opt.fokus) opt.fokus();
    else if (next === 'erkunden') { if (document.activeElement !== orb) { const h = gruppen.erkunden.querySelector('h2'); if (h) h.focus({ preventScroll: true }); } }
    else {
      const ziel = rueckkehr && rueckkehr.isConnected && !rueckkehr.closest('[hidden]') ? rueckkehr : gruppen.uebersicht.querySelector('[data-buehne="erkunden"]');
      if (ziel && document.activeElement !== orb) ziel.focus({ preventScroll: true });
    }
  }
  root.addEventListener('click', event => {
    const b = event.target.closest('[data-buehne]'); if (!b) return;
    const was = b.dataset.buehne;
    if (was === 'erkunden') setModus('erkunden', { von: b });
    else if (was === 'uebersicht') setModus('uebersicht');
    else if (was === 'pruefen') setModus('erkunden', { von: b, fokus: () => { if (cfg.zumPruefen) cfg.zumPruefen(); } });
  });

  /* ----- Zeiger, Finger, Tastatur ----- */
  orb.addEventListener('pointerdown', event => {
    if (event.button) return;
    gezogen = { x: event.clientX, y: event.clientY, lx: event.clientX, ly: event.clientY, weit: false };
    try { orb.setPointerCapture(event.pointerId); } catch (e) { /* ältere Browser */ }
    if (szene) szene.hold(true);
  });
  orb.addEventListener('pointermove', event => {
    if (!gezogen) return;
    if (!gezogen.weit && Math.hypot(event.clientX - gezogen.x, event.clientY - gezogen.y) < 6) return;
    gezogen.weit = true;
    if (szene) szene.nudge(event.clientX - gezogen.lx, event.clientY - gezogen.ly);
    gezogen.lx = event.clientX; gezogen.ly = event.clientY;
  });
  function loslassen(event, abbruch) {
    if (!gezogen) return;
    const tipp = !gezogen.weit && !abbruch; gezogen = null;
    if (szene) szene.hold(false);
    if (!tipp) return;
    if (modus === 'uebersicht') { setModus('erkunden', { von: orb }); return; }
    if (szene && bereit) {
      const c = canvas.getBoundingClientRect(), hit = szene.pick(event.clientX - c.left, event.clientY - c.top);
      if (hit && teilKnoten[hit]) oeffne(offen === hit ? null : hit);
    }
  }
  orb.addEventListener('pointerup', event => loslassen(event, false));
  orb.addEventListener('pointercancel', event => loslassen(event, true));
  orb.addEventListener('click', event => {
    if (event.detail !== 0) return;                          // Zeiger-Tipps laufen über pointerup
    setModus(modus === 'uebersicht' ? 'erkunden' : 'uebersicht', { von: orb });
  });
  orb.addEventListener('keydown', event => {
    const step = { ArrowLeft: [-46, 0], ArrowRight: [46, 0], ArrowUp: [0, -46], ArrowDown: [0, 46] }[event.key];
    if (step && szene) { event.preventDefault(); szene.nudge(step[0], step[1]); }
  });
  root.addEventListener('keydown', event => {
    if (event.key !== 'Escape') return;
    if (offen) { const k = teilKnoten[offen]; oeffne(null); k.knopf.focus(); event.stopPropagation(); }
    else if (modus === 'erkunden' && !event.target.closest('input, select, textarea')) setModus('uebersicht');
  });

  /* ----- Zustand der Bauteile übernehmen ----- */
  function aktualisiere() {
    const states = {};
    for (const id in teilKnoten) {
      const k = teilKnoten[id], s = cfg.status(id) || { ton: 'ruhe', sitzt: true, text: '' };
      k.li.dataset.ton = s.ton; if (k.text.textContent !== s.text) k.text.textContent = s.text;
      const bestand = s.bestand || k.def.bestand || ''; if (k.bestand.textContent !== bestand) k.bestand.textContent = bestand; k.bestand.hidden = !bestand;
      states[id] = { seated: s.sitzt, tone: s.ton };
    }
    const kern = cfg.status('kern') || { ton: 'eis' }; states.kern = { tone: kern.ton };
    if (szene) szene.setState(states, !bereit);
    if (lage && cfg.lage) { const l = cfg.lage(); lage.dataset.ton = l.ton; lage.querySelector('.lage-text').textContent = l.text; }
  }

  /* ----- Der Lichtpunkt ----- */
  const licht = { plan: null, laeuft: false, raf: 0, ziel: () => ({ x: 0, y: 0 }) };
  function setzeLicht(p) {
    punkt.style.transform = 'translate(' + p.x.toFixed(1) + 'px,' + p.y.toFixed(1) + 'px)';
    const w = marke.offsetWidth, right = p.x + 18 + w < global.innerWidth - 8;
    marke.style.transform = 'translate(' + (right ? p.x + 18 : Math.max(8, p.x - 18 - w)).toFixed(1) + 'px,' + (p.y - 16).toFixed(1) + 'px)';
  }
  function loescheLicht() {
    if (licht.raf) global.cancelAnimationFrame(licht.raf);
    licht.plan = null; licht.laeuft = false; punkt.style.opacity = '0'; marke.style.opacity = '0'; punkt.dataset.halt = 'false';
    if (szene && !offen) szene.highlight(null);
  }
  /* plan: { von: Element, weg: [{teil, t}], text, ton }. Das letzte Wegstück ist der Haltepunkt.
     animiert: nur nach ausdrücklicher Prüfung; sonst steht der Punkt sofort am Ziel. */
  function zeigeLicht(plan, animiert) {
    if (licht.raf) global.cancelAnimationFrame(licht.raf);
    licht.plan = plan; const letzt = plan.weg[plan.weg.length - 1];
    licht.ziel = () => anker(letzt.teil, letzt.t);
    marke.textContent = plan.text; marke.dataset.ton = plan.ton; punkt.dataset.ton = plan.ton;
    const ende = () => {
      licht.laeuft = false; punkt.dataset.halt = 'true'; punkt.style.opacity = '1'; marke.style.opacity = '1'; setzeLicht(licht.ziel());
      if (szene && !offen) szene.highlight(teilKnoten[letzt.teil] ? letzt.teil : null);
    };
    if (!animiert || ruhig()) { ende(); return; }
    licht.laeuft = true; punkt.dataset.halt = 'false'; marke.style.opacity = '0'; punkt.style.opacity = '1';
    const r = plan.von.getBoundingClientRect(), start = { x: r.left + Math.min(26, r.width / 2), y: r.top + r.height / 2 };
    let bein = 0, t0 = 0, von = start;
    const schritt = now => {
      if (!t0) t0 = now;
      const ziel = anker(plan.weg[bein].teil, plan.weg[bein].t);
      const dauer = Math.min(900, Math.max(420, Math.hypot(ziel.x - von.x, ziel.y - von.y) * 1.25));
      const k = Math.min(1, (now - t0) / dauer), e = ease(k), bogen = Math.sin(e * Math.PI) * Math.min(60, Math.hypot(ziel.x - von.x, ziel.y - von.y) * 0.12);
      setzeLicht({ x: von.x + (ziel.x - von.x) * e, y: von.y + (ziel.y - von.y) * e - bogen });
      if (k < 1) { licht.raf = global.requestAnimationFrame(schritt); return; }
      if (bein < plan.weg.length - 1) {                      // offenes Bauteil: kurz aufleuchten und weiter
        if (szene) szene.highlight(plan.weg[bein].teil);
        von = ziel; bein++; t0 = 0; licht.raf = global.requestAnimationFrame(schritt); return;
      }
      licht.raf = 0; ton(plan.ton === 'mint' ? 'halt' : 'klick'); ende();
    };
    licht.raf = global.requestAnimationFrame(schritt);
  }

  /* ----- Pausen: im Hintergrund und ausser Sicht steht die Szene ----- */
  let sichtbar = true;
  function lauf() { if (!szene) return; if (!document.hidden && sichtbar) szene.start(); else szene.stop(); }
  document.addEventListener('visibilitychange', lauf);
  if ('IntersectionObserver' in global) new IntersectionObserver(entries => { sichtbar = entries[entries.length - 1].isIntersecting; lauf(); }, { threshold: 0.02 }).observe(root);
  if ('ResizeObserver' in global) new ResizeObserver(() => messen(true)).observe(rahmen); else global.addEventListener('resize', () => messen(true));
  global.addEventListener('scroll', () => { if (licht.plan && !licht.laeuft) setzeLicht(licht.ziel()); }, { passive: true });
  watchers.push(() => { if (szene) szene.setCalm(ruhig()); });

  orb.querySelector('span').textContent = 'Schutz erkunden: das O öffnen. Pfeiltasten drehen das Objekt.';
  aktualisiere();
  if (szene) {
    // Das Standbild bleibt stehen, bis das erste Bild der Szene gezeichnet ist.
    const start = () => { messen(true); szene.renderNow(); bereit = true; root.dataset.renderer = 'gl'; lauf(); folge(); };
    const bild = root.querySelector('.lockup-bild');
    if (bild && !bild.complete) bild.addEventListener('load', start, { once: true }); else global.requestAnimationFrame(start);
  } else { root.dataset.renderer = 'standbild'; legeOrb(); }

  return {
    get modus() { return modus; }, get szene() { return szene; }, get renderer() { return szene && bereit ? 'gl' : 'standbild'; },
    setModus, aktualisiere, oeffne, messen, zeigeLicht, loescheLicht, anker,
    teilKnopf: id => teilKnoten[id] && teilKnoten[id].knopf
  };
}

applyPrefs();
global.OmenBuehne = { mount, LOCKUP, ruhig, ton, onVorliebe: fn => watchers.push(fn), applyPrefs };
})(window);
