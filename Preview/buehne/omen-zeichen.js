/* Omen-Zeichen: das O als flache Vektorzeichnung.
 *
 * Dieselbe Geometrie wie in der iPhone-App (Omen/UI/OmenMark.swift) und im App-Icon (tools/make_app_icon.py):
 * vier Ringsegmente für die Safari-Erweiterungen, eine Umlaufbahn für den Bildschirmzeit-Zugriff, der Kern.
 * Ein offenes Segment rückt aus dem Ring und wird nur umrissen. Fehlt der Bildschirmzeit-Zugriff, bleibt die
 * Bahn ein Bogen: wie in der 3D-Bühne steht der vordere Teil, hinten rechts bleibt eine Lücke.
 */
(function (global) {
'use strict';

const GEO = {
  ringIn: 50, ringOut: 72, span: 84, centres: { s1: 135, s2: 45, s3: -45, sp: -135 },
  core: 27, orbit: { rx: 97, ry: 37, turn: 12, openBackEnd: 223, bead: 160 }, openShift: 10
};
const TON = { mint: '#7fe8bd', rot: '#ff7b88', sand: '#e8c483', eis: '#a9dcff', ruhe: '#5f6b77', aus: '#3a414b' };
const rad = d => d * Math.PI / 180;
const pt = (r, deg) => (r * Math.cos(rad(deg))).toFixed(2) + ' ' + (-r * Math.sin(rad(deg))).toFixed(2);

function sector(r1, r2, a0, a1) {
  // Winkel mathematisch (gegen den Uhrzeigersinn), y zeigt in SVG nach unten.
  return 'M' + pt(r2, a0) + 'A' + r2 + ' ' + r2 + ' 0 0 0 ' + pt(r2, a1) + 'L' + pt(r1, a1) + 'A' + r1 + ' ' + r1 + ' 0 0 1 ' + pt(r1, a0) + 'Z';
}
function orbitArc(from, to) {
  // Punkte auf der gedrehten Ellipse; from/to in Grad entlang der Bahn (0 = rechts, 90 = unten vorne).
  const o = GEO.orbit, pts = [];
  for (let a = from; a <= to + 0.01; a += 6) {
    const x = o.rx * Math.cos(rad(a)), y = o.ry * Math.sin(rad(a)), c = Math.cos(rad(o.turn)), s = Math.sin(rad(o.turn));
    pts.push((x * c - y * s).toFixed(2) + ' ' + (x * s + y * c).toFixed(2));
  }
  return 'M' + pts.join('L');
}

/* states: { s1: {ton, sitzt}, s2, s3, sp, bz: {ton, sitzt}, kern: {ton} }
   options: size (px), simple (für sehr kleine Darstellungen), title (für Bildschirmleser, sonst dekorativ) */
function svg(states, options) {
  options = options || {}; states = states || {};
  // Feste Kennungen statt Zufall: gleiche Zustände ergeben dasselbe Markup, und nichts ändert sich ohne Zustandswechsel.
  const simple = Boolean(options.simple), uid = 'oz-' + (TON[(states.kern || {}).ton] ? states.kern.ton : 'eis') + '-';
  const st = id => Object.assign({ ton: 'eis', sitzt: true }, states[id] || {});
  let out = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="-112 -112 224 224"' + (options.size ? ' width="' + options.size + '" height="' + options.size + '"' : '')
    + (options.title ? ' role="img" aria-label="' + String(options.title).replace(/"/g, '&quot;') + '"' : ' aria-hidden="true" focusable="false"') + ' class="omen-zeichen">';
  out += '<defs><linearGradient id="' + uid + 'g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#232830"/><stop offset=".5" stop-color="#12151a"/><stop offset=".52" stop-color="#0b0d10"/><stop offset="1" stop-color="#0d0f13"/></linearGradient>'
    + '<radialGradient id="' + uid + 'k" cx=".42" cy=".38" r=".7"><stop offset="0" stop-color="' + TON[st('kern').ton] + '" stop-opacity=".95"/><stop offset=".35" stop-color="' + TON[st('kern').ton] + '" stop-opacity=".28"/><stop offset="1" stop-color="#0b0d10"/></radialGradient></defs>';
  const bz = st('bz'), wide = simple ? 9 : 5;
  const orbit = (from, to, opacity) => '<path d="' + orbitArc(from, to) + '" fill="none" stroke="' + TON[bz.ton] + '" stroke-width="' + wide + '" stroke-linecap="round"' + (opacity ? ' opacity="' + opacity + '"' : '') + '/>';
  // Hinten liegender Teil der Bahn zuerst: Ring und Kern verdecken ihn. Ohne Zugriff endet er hinten links.
  out += orbit(180, bz.sitzt ? 360 : GEO.orbit.openBackEnd, '.8');
  for (const id of ['s1', 's2', 's3', 'sp']) {
    const s = st(id), c = GEO.centres[id], a0 = c - GEO.span / 2, a1 = c + GEO.span / 2;
    const shift = s.sitzt ? 0 : GEO.openShift, dx = (shift * Math.cos(rad(c))).toFixed(2), dy = (-shift * Math.sin(rad(c))).toFixed(2);
    out += '<g' + (shift ? ' transform="translate(' + dx + ' ' + dy + ')"' : '') + '>';
    if (s.sitzt) {
      out += '<path d="' + sector(GEO.ringIn, GEO.ringOut, a0, a1) + '" fill="' + (simple ? '#c5ced6' : 'url(#' + uid + 'g)') + '" stroke="' + (simple ? 'none' : '#6f7882') + '" stroke-width="1.6" stroke-linejoin="round"/>';
      if (!simple) out += '<path d="' + sector(GEO.ringIn + 5.5, GEO.ringOut - 5.5, a0 + 5, a1 - 5) + '" fill="none" stroke="' + TON[s.ton] + '" stroke-width="2.2" stroke-linejoin="round"/>';
    } else {
      out += '<path d="' + sector(GEO.ringIn, GEO.ringOut, a0, a1) + '" fill="none" stroke="' + TON[s.ton] + '" stroke-width="' + (simple ? 5 : 2.4) + '" stroke-dasharray="' + (simple ? '6 6' : '5 5') + '" stroke-linejoin="round"/>';
    }
    out += '</g>';
  }
  out += '<circle r="' + GEO.core + '" fill="url(#' + uid + 'k)" stroke="' + (simple ? 'none' : '#59626c') + '" stroke-width="1.2"/>';
  // Der vordere Teil der Bahn steht immer; der Lichtpunkt läuft nur auf der geschlossenen Bahn.
  out += orbit(0, 180);
  if (bz.sitzt) {
    const a = rad(GEO.orbit.bead), c = Math.cos(rad(GEO.orbit.turn)), sn = Math.sin(rad(GEO.orbit.turn)), x = GEO.orbit.rx * Math.cos(a), y = GEO.orbit.ry * Math.sin(a);
    out += '<circle cx="' + (x * c - y * sn).toFixed(2) + '" cy="' + (x * sn + y * c).toFixed(2) + '" r="' + (simple ? 8 : 5.5) + '" fill="#e9f5ff"/>';
  }
  return out + '</svg>';
}

global.OmenZeichen = { svg, GEO, TON };
})(window);
