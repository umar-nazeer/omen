/* Omen-Embleme: drei Objekte aus demselben Material wie das O.
 *
 *  Iris       schliesst sich mechanisch (Pornografie).
 *  Würfel     kippt genau um eine Kante auf die nächste Fläche und rastet ein (Casino). Immer dieselbe Fläche:
 *             kein Zufall, kein Gewinn.
 *  Controller die grosse Taste gibt nach (Gamesucht).
 *
 * spiele(name) liefert ein Promise, das nach der Bewegung endet. Mit reduzierter Bewegung steht sofort die Endlage.
 */
(function (global) {
'use strict';
const ruhig = () => document.documentElement.classList.contains('ruhig');
const ton = name => { if (global.OmenBuehne) global.OmenBuehne.ton(name); };
const NS = 'http://www.w3.org/2000/svg';

/* ---------- Iris ---------- */
const IRIS = { n: 7, offen: 0.60, zu: 0.085, dreh: 40 * Math.PI / 180 };
function irisPaths(p) {
  const a = IRIS.offen + (IRIS.zu - IRIS.offen) * p, phi = IRIS.dreh * p, n = IRIS.n, R = 1.04, V = [], W = [];
  for (let k = 0; k < n; k++) { const t = phi + k * 2 * Math.PI / n; V.push([a * Math.cos(t), a * Math.sin(t)]); }
  for (let k = 0; k < n; k++) {
    const A = V[k], B = V[(k + 1) % n], dx = B[0] - A[0], dy = B[1] - A[1];
    const qa = dx * dx + dy * dy, qb = 2 * (A[0] * dx + A[1] * dy), qc = A[0] * A[0] + A[1] * A[1] - R * R;
    const t = (-qb + Math.sqrt(qb * qb - 4 * qa * qc)) / (2 * qa);
    W.push([A[0] + dx * t, A[1] + dy * t]);
  }
  const f = v => v[0].toFixed(4) + ' ' + v[1].toFixed(4), out = [];
  for (let k = 0; k < n; k++) {
    const A = V[k], B = V[(k + 1) % n], Wk = W[k], Wp = W[(k + n - 1) % n];
    out.push({ blade: 'M' + f(A) + 'L' + f(B) + 'L' + f(Wk) + 'A' + R + ' ' + R + ' 0 0 0 ' + f(Wp) + 'Z', edge: 'M' + f(A) + 'L' + f(B), long: 'M' + f(B) + 'L' + f(Wk) });
  }
  return out;
}
function baueIris(host) {
  const wrap = document.createElement('div'); wrap.className = 'iris';
  let svg = '<svg viewBox="-1 -1 2 2" aria-hidden="true" focusable="false"><defs>'
    + '<radialGradient id="iris-glas" cx=".38" cy=".32" r=".9"><stop offset="0" stop-color="#27425c"/><stop offset=".35" stop-color="#0d1722"/><stop offset="1" stop-color="#05070a"/></radialGradient></defs>'
    + '<circle r="1" fill="url(#iris-glas)"/><path d="M-.42 -.34A.56 .56 0 0 1 .1 -.55" fill="none" stroke="#a9dcff" stroke-width=".035" stroke-linecap="round" opacity=".8"/>';
  for (let k = 0; k < IRIS.n; k++) {
    const light = 13 + 11 * Math.max(0, Math.cos(k * 2 * Math.PI / IRIS.n - 3.9));
    svg += '<path class="lamelle" fill="hsl(214 13% ' + light.toFixed(1) + '%)"/><path class="lang" fill="none" stroke="#4d5660" stroke-width=".014"/><path class="kante" fill="none" stroke="#a9dcff" stroke-width=".022" stroke-linecap="round" opacity=".7"/>';
  }
  wrap.innerHTML = svg + '</svg>';
  host.appendChild(wrap);
  const state = { p: 0, blades: wrap.querySelectorAll('.lamelle'), edges: wrap.querySelectorAll('.kante'), longs: wrap.querySelectorAll('.lang'), raf: 0 };
  const draw = p => { state.p = p; irisPaths(p).forEach((d, k) => { state.blades[k].setAttribute('d', d.blade); state.edges[k].setAttribute('d', d.edge); state.longs[k].setAttribute('d', d.long); }); };
  draw(0);
  function fahre(ziel, dauer) {
    return new Promise(done => {
      if (state.raf) cancelAnimationFrame(state.raf);
      if (ruhig() || dauer === 0) { draw(ziel); done(); return; }
      const von = state.p; let t0 = 0;
      const step = now => {
        if (!t0) t0 = now;
        const k = Math.min(1, (now - t0) / dauer);
        // Mechanisch: schnell los, kurz über das Ziel, dann sitzen.
        const e = 1 - Math.pow(1 - k, 3) + Math.sin(k * Math.PI) * 0.045 * (ziel > von ? 1 : -1);
        draw(Math.max(0, Math.min(1.03, von + (ziel - von) * e)));
        if (k < 1) state.raf = requestAnimationFrame(step); else { state.raf = 0; draw(ziel); done(); }
      };
      state.raf = requestAnimationFrame(step);
    });
  }
  return {
    spiele() { ton('iris'); return (state.p > 0.5 ? fahre(0, 130) : Promise.resolve()).then(() => fahre(1, 330)); },
    ruhe() { return fahre(0, 220); }
  };
}

/* ---------- Würfel ---------- */
function baueWuerfel(host) {
  const platz = document.createElement('div'); platz.className = 'wuerfel-platz';
  platz.innerHTML = '<span class="wuerfel-schatten"></span><span class="wuerfel-lage" data-lage="0"><i class="f1"></i><i class="f2"></i><i class="f3"></i><i class="f4"></i><i class="f5"></i><i class="f6"></i></span>';
  host.appendChild(platz);
  const lage = platz.querySelector('.wuerfel-lage');
  return {
    spiele() {
      return new Promise(done => {
        const next = lage.dataset.lage === '1' ? '0' : '1';
        lage.classList.remove('rastet'); lage.dataset.lage = next;
        const fertig = () => { ton('rast'); if (!ruhig()) { void lage.offsetWidth; lage.classList.add('rastet'); } done(); };
        if (ruhig()) fertig(); else setTimeout(fertig, 430);
      });
    },
    ruhe() { lage.classList.remove('rastet'); lage.dataset.lage = '0'; return Promise.resolve(); }
  };
}

/* ---------- Controller ---------- */
function baueController(host) {
  const body = 'M34 20h82c15 0 25 11 27 28l3 24c1 12-5 19-13 19-7 0-12-5-17-13l-5-8H39l-5 8c-5 8-10 13-17 13-8 0-14-7-13-19l3-24c2-17 12-28 27-28z';
  host.innerHTML = '<svg class="controller" viewBox="0 0 150 104" aria-hidden="true" focusable="false" data-gedrueckt="false"><defs>'
    + '<linearGradient id="ct-glas" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2d333c"/><stop offset=".47" stop-color="#151920"/><stop offset=".5" stop-color="#0b0d11"/><stop offset="1" stop-color="#161a21"/></linearGradient>'
    + '<linearGradient id="ct-metall" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#e3e9ee"/><stop offset=".25" stop-color="#6b747d"/><stop offset=".5" stop-color="#2a2e34"/><stop offset=".75" stop-color="#8d96a0"/><stop offset="1" stop-color="#3a414b"/></linearGradient>'
    + '<radialGradient id="ct-knopf" cx=".38" cy=".3" r=".9"><stop offset="0" stop-color="#3a4654"/><stop offset=".5" stop-color="#141920"/><stop offset="1" stop-color="#07090c"/></radialGradient></defs>'
    + '<ellipse cx="75" cy="96" rx="52" ry="5" fill="#000" opacity=".45"/>'
    + '<path d="' + body + '" fill="url(#ct-glas)" stroke="url(#ct-metall)" stroke-width="2.4" stroke-linejoin="round"/>'
    + '<path d="M36 25h78c11 0 19 7 22 19" fill="none" stroke="#a9dcff" stroke-width="1.1" stroke-linecap="round" opacity=".75"/>'
    + '<g fill="#1a1f26" stroke="#5a636d" stroke-width="1.1"><rect x="35" y="45" width="26" height="9" rx="2.5"/><rect x="43.5" y="36.5" width="9" height="26" rx="2.5"/></g>'
    + '<circle cx="88" cy="62" r="4.6" fill="#161a20" stroke="#5a636d" stroke-width="1.1"/>'
    + '<circle cx="106" cy="46" r="13" fill="#090b0e" stroke="url(#ct-metall)" stroke-width="1.6"/>'
    + '<ellipse class="knopf-schatten" cx="106" cy="50.5" rx="10.5" ry="9.5" fill="#000" opacity=".6"/>'
    + '<g class="knopf"><circle cx="106" cy="44" r="10" fill="url(#ct-knopf)" stroke="#7b848e" stroke-width="1"/>'
    + '<circle class="knopf-licht" cx="106" cy="44" r="6.2" fill="none" stroke="#a9dcff" stroke-width="1.4"/></g></svg>';
  const svg = host.querySelector('svg');
  return {
    spiele() {
      return new Promise(done => {
        ton('taste'); svg.dataset.gedrueckt = 'true';
        if (ruhig()) { done(); return; }
        setTimeout(() => { svg.dataset.gedrueckt = 'false'; setTimeout(done, 130); }, 230);
      });
    },
    ruhe() { svg.dataset.gedrueckt = 'false'; return Promise.resolve(); }
  };
}

const bauer = { iris: baueIris, wuerfel: baueWuerfel, controller: baueController }, gebaut = {};
function baue(root) {
  for (const host of (root || document).querySelectorAll('[data-emblem]')) {
    const name = host.dataset.emblem; if (!bauer[name] || host.dataset.gebaut) continue;
    host.dataset.gebaut = 'ja'; gebaut[name] = bauer[name](host);
  }
}
function spiele(name) { return gebaut[name] ? gebaut[name].spiele() : Promise.resolve(); }

global.OmenEmbleme = { baue, spiele, ruhe: name => (gebaut[name] ? gebaut[name].ruhe() : Promise.resolve()) };
})(window);
