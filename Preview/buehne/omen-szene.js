/* Omen-Szene: das O als bewegliches Objekt.
 *
 * WebGL 1 ohne Bibliothek. Kern, Umlaufbahnen und die vier Ringsegmente sind eigene Formen mit eigener
 * Lage; der Tiefenpuffer sorgt dafür, dass der Kern die hintere Bahn verdeckt. Das Licht ist eine kleine
 * berechnete Umgebung: dunkler Graphit, ein Horizontband und ein schmaler eisblauer Streifen, dessen
 * Spiegelung beim Drehen über Glas und Metallkante wandert.
 *
 * Die Szene kennt keine Regeln und keinen Zustand der App. Sie bekommt je Bauteil nur «sitzt / offen»
 * und einen Farbton und liefert Bildschirmpunkte zurück (für Beschriftungen und den Lichtpunkt).
 */
(function (global) {
'use strict';

/* ---------- Mathematik (spaltenweise 4x4-Matrizen) ---------- */
const RAD = Math.PI / 180;
function mIdent() { return new Float32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]); }
function mMul(a, b) {
  const o = new Float32Array(16);
  for (let c = 0; c < 4; c++) for (let r = 0; r < 4; r++) {
    o[c * 4 + r] = a[r] * b[c * 4] + a[4 + r] * b[c * 4 + 1] + a[8 + r] * b[c * 4 + 2] + a[12 + r] * b[c * 4 + 3];
  }
  return o;
}
function mChain() { let m = arguments[0]; for (let i = 1; i < arguments.length; i++) m = mMul(m, arguments[i]); return m; }
function mTrans(x, y, z) { const m = mIdent(); m[12] = x; m[13] = y; m[14] = z; return m; }
function mScale(s) { const m = mIdent(); m[0] = s; m[5] = s; m[10] = s; return m; }
function mRotX(a) { const c = Math.cos(a), s = Math.sin(a), m = mIdent(); m[5] = c; m[6] = s; m[9] = -s; m[10] = c; return m; }
function mRotY(a) { const c = Math.cos(a), s = Math.sin(a), m = mIdent(); m[0] = c; m[2] = -s; m[8] = s; m[10] = c; return m; }
function mRotZ(a) { const c = Math.cos(a), s = Math.sin(a), m = mIdent(); m[0] = c; m[1] = s; m[4] = -s; m[5] = c; return m; }
function mPersp(fovy, aspect, near, far) {
  const f = 1 / Math.tan(fovy / 2), m = new Float32Array(16);
  m[0] = f / aspect; m[5] = f; m[10] = (far + near) / (near - far); m[11] = -1; m[14] = 2 * far * near / (near - far);
  return m;
}
function mPoint(m, p) {
  return [m[0] * p[0] + m[4] * p[1] + m[8] * p[2] + m[12], m[1] * p[0] + m[5] * p[1] + m[9] * p[2] + m[13],
    m[2] * p[0] + m[6] * p[1] + m[10] * p[2] + m[14], m[3] * p[0] + m[7] * p[1] + m[11] * p[2] + m[15]];
}
const clamp = (v, a, b) => Math.min(b, Math.max(a, v));
const mix = (a, b, t) => a + (b - a) * t;
const easeOut = t => 1 - Math.pow(1 - t, 3);
const easeInOut = t => (t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2);

/* ---------- Formen ---------- */
const MAT = { GLASS: 0, METAL: 1, INLAY: 2, CORE: 3, WIRE: 4, BEAD: 5, HALO: 6, BACK: 7 };
const STRIDE = 12; // Ort 3, Normale 3, Tangente 3, Material 1, Fläche 2

function Mesh() { this.v = []; this.i = []; this.n = 0; }
Mesh.prototype.vert = function (p, n, t, mat, u, v) {
  this.v.push(p[0], p[1], p[2], n[0], n[1], n[2], t[0], t[1], t[2], mat, u, v); return this.n++;
};
Mesh.prototype.quad = function (a, b, c, d) { this.i.push(a, b, c, a, c, d); };

/* Ringsegment: ein Profil (Fase, gewölbte Glasfront mit zwei Lichtlinien, Metallwände) entlang eines Bogens.
   Das Segment liegt um den Winkel 0 und wird später an seinen Platz gedreht. */
function ringSegment(o) {
  const m = new Mesh();
  const s2 = Math.SQRT1_2, r0 = o.rin + o.c, r1 = o.rout - o.c, mid = (r0 + r1) / 2, half = (r1 - r0) / 2;
  const zf = r => o.h + o.dome * (1 - Math.pow((r - mid) / half, 2));
  const nf = r => { const dz = -2 * o.dome * (r - mid) / (half * half), l = Math.hypot(dz, 1); return [-dz / l, 1 / l]; };
  const strips = []; let run = 0;
  function add(a, b, na, nb, mat, tag) {
    const len = Math.hypot(b[0] - a[0], b[1] - a[1]);
    strips.push({ a, b, na, nb, mat, tag: tag || '', va: run, vb: run + len }); run += len;
  }
  add([o.rin, -o.h + o.c], [o.rin, o.h - o.c], [-1, 0], [-1, 0], MAT.METAL);
  add([o.rin, o.h - o.c], [r0, o.h], [-s2, s2], [-s2, s2], MAT.METAL);
  const inner = r0 + o.margin, inner2 = inner + o.inlay, outer = r1 - o.margin, outer2 = outer - o.inlay;
  const cuts = [[r0, inner, MAT.GLASS, 'rand'], [inner, inner2, MAT.INLAY, 'linie']];
  const N = 8; for (let k = 0; k < N; k++) cuts.push([mix(inner2, outer2, k / N), mix(inner2, outer2, (k + 1) / N), MAT.GLASS, 'mitte']);
  cuts.push([outer2, outer, MAT.INLAY, 'linie'], [outer, r1, MAT.GLASS, 'rand']);
  for (const c of cuts) add([c[0], zf(c[0])], [c[1], zf(c[1])], nf(c[0]), nf(c[1]), c[2], c[3]);
  add([r1, o.h], [o.rout, o.h - o.c], [s2, s2], [s2, s2], MAT.METAL);
  add([o.rout, o.h - o.c], [o.rout, -o.h + o.c], [1, 0], [1, 0], MAT.METAL);
  add([o.rout, -o.h + o.c], [r1, -o.h], [s2, -s2], [s2, -s2], MAT.METAL);
  add([r1, -o.h], [r0, -o.h], [0, -1], [0, -1], MAT.BACK);
  add([r0, -o.h], [o.rin, -o.h + o.c], [-s2, -s2], [-s2, -s2], MAT.METAL);

  // Winkelraster mit Stützstellen für die Lichtlinie an beiden Enden.
  const a0 = -o.span / 2, a1 = o.span / 2, em = o.endMargin / mid, ei = o.inlay / mid;
  const marks = [a0, a0 + em, a0 + em + ei];
  for (let k = 1; k < o.steps; k++) marks.push(mix(a0 + em + ei, a1 - em - ei, k / o.steps));
  marks.push(a1 - em - ei, a1 - em, a1);
  for (let k = 0; k < marks.length - 1; k++) {
    const t0 = marks[k], t1 = marks[k + 1], tm = (t0 + t1) / 2;
    const inLoop = tm > a0 + em && tm < a1 - em;                       // innerhalb des Randes
    const endBar = inLoop && (tm < a0 + em + ei || tm > a1 - em - ei); // Querstück der Lichtlinie
    for (const s of strips) {
      let mat = s.mat;
      if (s.tag === 'linie' && !inLoop) mat = MAT.GLASS;
      if (s.tag === 'mitte' && endBar) mat = MAT.INLAY;
      const ids = [];
      for (const [t, p, n, v] of [[t0, s.a, s.na, s.va], [t1, s.a, s.na, s.va], [t1, s.b, s.nb, s.vb], [t0, s.b, s.nb, s.vb]]) {
        const c = Math.cos(t), sn = Math.sin(t);
        ids.push(m.vert([p[0] * c, p[0] * sn, p[1]], [n[0] * c, n[0] * sn, n[1]], [-sn, c, 0], mat, t * mid, v));
      }
      m.quad(ids[0], ids[1], ids[2], ids[3]);
    }
  }
  const lines = strips.filter(s => s.tag === 'linie').map(s => (s.va + s.vb) / 2);
  const uA = (a0 + em + ei / 2) * mid, uB = (a1 - em - ei / 2) * mid;
  m.line = [(uA + uB) / 2, (lines[0] + lines[1]) / 2, (uB - uA) / 2, (lines[1] - lines[0]) / 2];   // Mitte und halbe Ausdehnung
  // Stirnflächen: quer gebürstetes Metall.
  const outline = strips.map(s => s.a);
  let cx = 0, cz = 0; for (const p of outline) { cx += p[0]; cz += p[1]; } cx /= outline.length; cz /= outline.length;
  for (const [t, sign] of [[a0, -1], [a1, 1]]) {
    const c = Math.cos(t), sn = Math.sin(t), nor = [-sn * sign, c * sign, 0], tan = [c, sn, 0];
    const centre = m.vert([cx * c, cx * sn, cz], nor, tan, MAT.METAL, cx, cz);
    const ring = outline.map(p => m.vert([p[0] * c, p[0] * sn, p[1]], nor, tan, MAT.METAL, p[0], p[1]));
    for (let k = 0; k < ring.length; k++) m.i.push(centre, ring[k], ring[(k + 1) % ring.length]);
  }
  return m;
}

function sphere(mat, U, V) {
  const m = new Mesh();
  for (let y = 0; y <= V; y++) for (let x = 0; x <= U; x++) {
    const th = y / V * Math.PI, ph = x / U * 2 * Math.PI;
    const p = [Math.sin(th) * Math.cos(ph), Math.cos(th), Math.sin(th) * Math.sin(ph)];
    m.vert(p, p, [-Math.sin(ph), 0, Math.cos(ph)], mat, x / U, y / V);
  }
  for (let y = 0; y < V; y++) for (let x = 0; x < U; x++) {
    const a = y * (U + 1) + x; m.quad(a, a + 1, a + U + 2, a + U + 1);
  }
  return m;
}

/* Bahn als dünner Schlauch. Die Flächen sind entlang des Umlaufs geordnet, damit sich ein offener Bogen
   einfach über die Anzahl der gezeichneten Flächen ergibt. */
function torus(mat, R, tube, U, V, start) {
  const m = new Mesh();
  for (let u = 0; u <= U; u++) for (let v = 0; v <= V; v++) {
    const a = (start || 0) + u / U * 2 * Math.PI, b = v / V * 2 * Math.PI;
    const n = [Math.cos(a) * Math.cos(b), Math.sin(a) * Math.cos(b), Math.sin(b)];
    m.vert([Math.cos(a) * R + n[0] * tube, Math.sin(a) * R + n[1] * tube, n[2] * tube], n, [-Math.sin(a), Math.cos(a), 0], mat, a, b);
  }
  for (let u = 0; u < U; u++) for (let v = 0; v < V; v++) {
    const a = u * (V + 1) + v; m.quad(a, a + V + 1, a + V + 2, a + 1);
  }
  m.perStep = V * 6;
  return m;
}

/* ---------- Shader ---------- */
const VS = `
attribute vec3 aPos; attribute vec3 aNor; attribute vec3 aTan; attribute float aMat; attribute vec2 aUV;
uniform mat4 uModel; uniform mat4 uViewProj; uniform float uInflate;
varying vec3 vPos; varying vec3 vNor; varying vec3 vTan; varying float vMat; varying vec2 vUV; varying vec3 vLoc;
void main() {
  vec3 p = aPos + aNor * uInflate;
  vec4 w = uModel * vec4(p, 1.0);
  vPos = w.xyz; vNor = mat3(uModel) * aNor; vTan = mat3(uModel) * aTan; vMat = aMat; vUV = aUV; vLoc = aPos;
  gl_Position = uViewProj * w;
}`;

const FS = `
#ifdef GL_OES_standard_derivatives
#extension GL_OES_standard_derivatives : enable
#endif
precision highp float;
varying vec3 vPos; varying vec3 vNor; varying vec3 vTan; varying float vMat; varying vec2 vUV; varying vec3 vLoc;
uniform vec3 uCam; uniform vec3 uInlay; uniform vec3 uCore; uniform vec3 uWire;
uniform float uDim; uniform float uTime; uniform float uExposure; uniform vec4 uLine;

float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(vec2 p) {
  vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Umgebung: Graphitraum mit hartem Horizont wie im Schriftzug (oben ein Verlauf, unten dunkel)
// und dem schmalen eisblauen Streifen oben links.
vec3 env(vec3 r, float rough) {
  float up = r.y;
  float edge = mix(0.012, 0.26, rough);
  float sky = smoothstep(-edge, edge, up);
  float grad = exp(-max(up, 0.0) / mix(0.20, 0.46, rough));
  float front = 0.30 + 0.70 * smoothstep(-0.5, 0.8, r.z);
  vec3 above = vec3(0.40, 0.45, 0.53) * grad * front + vec3(0.018, 0.022, 0.030);
  vec3 below = vec3(0.004, 0.005, 0.007) + vec3(0.010, 0.012, 0.016) * smoothstep(-0.9, -0.1, up);
  vec3 col = mix(below, above, sky);
  vec3 L = normalize(vec3(-0.60, 0.58, 0.55));
  vec3 across = normalize(cross(L, vec3(0.30, 1.0, 0.05)));
  vec3 along = cross(across, L);
  float d1 = dot(r, across), d2 = dot(r, along), f = dot(r, L);
  float w1 = mix(0.030, 0.22, rough), w2 = mix(0.58, 0.80, rough);
  float strip = exp(-d1 * d1 / (w1 * w1)) * smoothstep(w2, w2 * 0.55, abs(d2)) * smoothstep(0.0, 0.3, f);
  col += vec3(0.60, 0.85, 1.0) * strip * mix(7.5, 1.5, rough);
  vec3 L2 = normalize(vec3(0.78, 0.30, 0.55));
  col += vec3(0.50, 0.56, 0.66) * exp(-(1.0 - dot(r, L2)) / mix(0.018, 0.14, rough)) * mix(1.1, 0.45, rough);
  vec3 L3 = normalize(vec3(0.45, -0.75, 0.35));
  col += vec3(0.40, 0.34, 0.95) * exp(-(1.0 - dot(r, L3)) / mix(0.06, 0.2, rough)) * 0.30;
  return col;
}

float veins(vec3 p) {
  p += 0.35 * sin(p.yzx * 2.3 + uTime * 0.35);
  float g = dot(sin(p * 3.1), cos(p.zxy * 3.1));
  return pow(clamp(1.0 - abs(g) * 0.6, 0.0, 1.0), 14.0);
}

void main() {
  vec3 N = normalize(vNor); vec3 V = normalize(uCam - vPos);
  if (dot(N, V) < 0.0) N = -N;          // geschlossene Körper: sichtbare Flächen zeigen zum Betrachter
  float nv = clamp(dot(N, V), 0.0, 1.0);
  vec3 R = reflect(-V, N);
  float fres = pow(1.0 - nv, 5.0);
  vec3 col; float m = floor(vMat + 0.5);

  if (m == 1.0) {
    // Gebürstetes Metall: die Spiegelung verschmiert quer zur Bürstrichtung, ein feines Korn läuft mit.
    vec3 T = normalize(vTan - N * dot(vTan, N)); vec3 B = cross(N, T);
    vec3 acc = vec3(0.0);
    for (int i = -3; i <= 3; i++) {
      float k = float(i); vec3 Ni = normalize(N + B * (k * 0.085));
      acc += env(reflect(-V, Ni), 0.16) * (1.0 - abs(k) * 0.22);
    }
    acc /= 4.36;
    float g = noise(vec2(vUV.x * 1.6, vUV.y * 120.0)), g2 = noise(vec2(vUV.x * 0.7, vUV.y * 42.0));
    #ifdef GL_OES_standard_derivatives
    g = mix(g, 0.5, smoothstep(0.30, 0.95, fwidth(vUV.y * 120.0)));
    g2 = mix(g2, 0.5, smoothstep(0.30, 0.95, fwidth(vUV.y * 42.0)));
    #endif
    float grain = 0.70 + 0.38 * g + 0.22 * g2;
    vec3 steel = vec3(0.50, 0.53, 0.58);
    col = acc * steel * grain * 1.30 + vec3(0.010, 0.011, 0.014);
    col += env(R, 0.02) * fres * 0.35;
    col *= mix(1.0, 0.42, uDim);
  } else if (m == 2.0) {
    // Lichtlinie im Glas: die Farbe trägt den Zustand.
    col = uInlay * (0.85 + 0.35 * nv) + env(R, 0.03) * (0.05 + fres * 0.5);
  } else if (m == 3.0) {
    // Kern: dunkles Glas. Innen sitzt ein kleiner heller Punkt mit weichem Hof und wenigen feinen Adern.
    vec3 inside = normalize(N - V * 0.55);
    float v1 = veins(inside * 2.6 + 3.0);
    float hot = pow(nv, 12.0), halo = pow(nv, 3.0);
    vec3 glow = uCore * (hot * 0.55 + halo * 0.075 + 0.004) + uCore * v1 * halo * 0.10;
    glow += vec3(0.36, 0.26, 1.0) * halo * halo * 0.030;
    col = vec3(0.002, 0.003, 0.005) + glow + env(R, 0.02) * (0.10 + fres * 0.9);
  } else if (m == 4.0) {
    col = uWire * (0.75 + 0.6 * nv) + env(R, 0.05) * 0.2;
  } else if (m == 5.0) {
    col = vec3(0.02, 0.025, 0.035) + env(R, 0.03) * (0.25 + fres * 0.9) + uWire * 0.55 * pow(nv, 2.0);
  } else if (m == 6.0) {
    col = uWire * pow(nv, 2.6) * 0.34;
    gl_FragColor = vec4(col, 0.0); return;
  } else {
    // Dunkles Glas (Front) und die matte Rückseite. Um die Lichtlinie liegt ein weicher Hof im Glas.
    float back = step(6.5, m);
    vec3 body = vec3(0.0020, 0.0025, 0.0038);
    float clear = 0.15 + 0.85 * fres;
    col = body + env(R, 0.02) * clear * mix(1.0, 0.2, back);
    vec2 q = abs(vUV - uLine.xy) - uLine.zw;
    float d = abs(length(max(q, 0.0)) + min(max(q.x, q.y), 0.0));
    col += uInlay * (exp(-d / 0.010) * 0.30 + exp(-d / 0.034) * 0.045) * (1.0 - back);
    col *= mix(1.0, 0.45, uDim);
  }
  col = 1.0 - exp(-col * uExposure);
  gl_FragColor = vec4(pow(col, vec3(0.4545)), 1.0);
}`;

const GLOW_VS = `
attribute vec2 aQ; uniform vec4 uRect; uniform float uZ; varying vec2 vQ;
void main() { vQ = aQ; gl_Position = vec4(uRect.xy + aQ * uRect.zw, uZ, 1.0); }`;
const GLOW_FS = `
precision mediump float; varying vec2 vQ; uniform vec3 uColor; uniform float uPow;
void main() { float d = length(vQ); float a = pow(max(0.0, 1.0 - d), uPow); gl_FragColor = vec4(uColor * a, 0.0); }`;

/* ---------- Bauteile ---------- */
const SEGMENTS = [
  { id: 's1', angle: 135, depth: 0.10 },
  { id: 's2', angle: 45, depth: 0.34 },
  { id: 's3', angle: -45, depth: -0.14 },
  { id: 'sp', angle: -135, depth: 0.52 }
];
const ORBITS = [
  { id: 'bz', turn: -12, tilt: -67, R: 1.62, tube: 0.014, main: true, speed: 0.42, phase: 3.6 },
  { id: 'o2', turn: 46, tilt: 66, R: 1.70, tube: 0.006, speed: -0.31, phase: 1.1 },
  { id: 'o3', turn: 96, tilt: -68, R: 1.76, tube: 0.006, speed: 0.26, phase: 4.4 },
  { id: 'o4', turn: 138, tilt: 67, R: 1.70, tube: 0.006, speed: -0.36, phase: 0.2 }
];
const RING = { rin: 0.70, rout: 1.0, h: 0.13, c: 0.034, dome: 0.03, margin: 0.03, inlay: 0.017, endMargin: 0.045, span: 84 * RAD, steps: 34 };
const CORE_R = 0.42;
/* Die Bildschirmzeit-Bahn beginnt hinten rechts. Fehlt der Zugriff, bleibt dort eine Lücke: der vordere Bogen steht immer. */
const ARC_START = 137 * RAD, ARC_OPEN = 0.62;
const onArc = (ang, shown) => ((((ang - ARC_START) % (2 * Math.PI)) + 2 * Math.PI) % (2 * Math.PI)) / (2 * Math.PI) <= shown;
const TONES = {
  mint: [0.12, 0.95, 0.55], rot: [1.00, 0.16, 0.22], sand: [1.00, 0.66, 0.28], eis: [0.30, 0.66, 1.00],
  ruhe: [0.11, 0.26, 0.50], aus: [0.015, 0.02, 0.03]
};
const POSE = { overview: { yaw: -9, pitch: 7 }, explore: { yaw: -27, pitch: 17 } };
const FOV = 36 * RAD, CAM_Z = 7.6, FILL = 1 / (Math.tan(FOV / 2) * CAM_Z); // Anteil des Ringradius an der halben Bildkante

function create(canvas, opts) {
  opts = opts || {};
  const attrs = { alpha: true, antialias: true, premultipliedAlpha: true, depth: true, stencil: false, powerPreference: 'default' };
  let gl = null;
  try { gl = canvas.getContext('webgl', attrs) || canvas.getContext('experimental-webgl', attrs); } catch (e) { gl = null; }
  if (!gl) return null;
  const deriv = gl.getExtension('OES_standard_derivatives');

  function compile(type, src) {
    const s = gl.createShader(type); gl.shaderSource(s, src); gl.compileShader(s);
    if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s) || 'Shader');
    return s;
  }
  function program(vs, fs, names) {
    const p = gl.createProgram();
    gl.attachShader(p, compile(gl.VERTEX_SHADER, vs)); gl.attachShader(p, compile(gl.FRAGMENT_SHADER, fs));
    names.forEach((n, i) => gl.bindAttribLocation(p, i, n));
    gl.linkProgram(p);
    if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(p) || 'Programm');
    const u = {}; const count = gl.getProgramParameter(p, gl.ACTIVE_UNIFORMS);
    for (let i = 0; i < count; i++) { const info = gl.getActiveUniform(p, i); u[info.name] = gl.getUniformLocation(p, info.name); }
    return { p, u };
  }
  let lit, glow;
  try {
    lit = program(VS, deriv ? FS : FS.replace(/#ifdef GL_OES_standard_derivatives[\s\S]*?#endif/g, ''), ['aPos', 'aNor', 'aTan', 'aMat', 'aUV']);
    glow = program(GLOW_VS, GLOW_FS, ['aQ']);
  } catch (e) { if (opts.onError) opts.onError(e); return null; }

  function upload(mesh) {
    const vb = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, vb); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(mesh.v), gl.STATIC_DRAW);
    const ib = gl.createBuffer(); gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, ib); gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, new Uint16Array(mesh.i), gl.STATIC_DRAW);
    return { vb, ib, count: mesh.i.length, perStep: mesh.perStep || 0, line: mesh.line || [0, 0, -9, -9] };
  }
  const meshes = {
    segment: upload(ringSegment(RING)),
    core: upload(sphere(MAT.CORE, 56, 36)),
    bead: upload(sphere(MAT.BEAD, 20, 14)),
    quad: (() => { const vb = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, vb); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, 1, 1, -1, -1, 1, 1, -1, 1]), gl.STATIC_DRAW); return { vb }; })()
  };
  const ORBIT_STEPS = 180;
  for (const o of ORBITS) {
    meshes['wire-' + o.id] = upload(torus(MAT.WIRE, o.R, o.tube, ORBIT_STEPS, 8, o.main ? ARC_START : 0));
    meshes['halo-' + o.id] = upload(torus(MAT.HALO, o.R, o.tube * (o.main ? 4.2 : 5.5), ORBIT_STEPS, 8, o.main ? ARC_START : 0));
  }

  /* ----- Zustand ----- */
  const parts = {};
  for (const s of SEGMENTS) parts[s.id] = { seat: 1, seatTo: 1, seatV: 0, tone: TONES.ruhe.slice(), toneTo: TONES.ruhe, hot: 0, hotTo: 0 };
  parts.bz = { seat: 1, seatTo: 1, seatV: 0, tone: TONES.ruhe.slice(), toneTo: TONES.ruhe, hot: 0, hotTo: 0 };
  parts.kern = { tone: TONES.eis.slice(), toneTo: TONES.eis };
  const st = {
    mode: 'overview', explode: 0, explodeTo: 0,
    yaw: POSE.overview.yaw * RAD, pitch: POSE.overview.pitch * RAD, dragYaw: 0, dragPitch: 0, dragYawTo: 0, dragPitchTo: 0, held: false,
    view: { cx: 0, cy: 0, r: 100 }, viewTo: { cx: 0, cy: 0, r: 100 }, viewSet: false,
    calm: false, running: false, visible: true, dirty: true, time: 0, last: 0, raf: 0, dpr: 1, w: 0, h: 0, lost: false
  };
  const listeners = [];

  function resize() {
    const rect = canvas.getBoundingClientRect();
    const dpr = Math.min(global.devicePixelRatio || 1, 2);
    let scale = dpr; const pixels = rect.width * rect.height * dpr * dpr;
    if (pixels > 3.4e6) scale = dpr * Math.sqrt(3.4e6 / pixels);
    const w = Math.max(1, Math.round(rect.width * scale)), h = Math.max(1, Math.round(rect.height * scale));
    if (canvas.width !== w || canvas.height !== h) { canvas.width = w; canvas.height = h; }
    st.dpr = rect.width ? w / rect.width : 1; st.w = rect.width; st.h = rect.height; st.dirty = true;
  }

  /* ----- Lage der Bauteile (wird für Zeichnen, Beschriften und Treffen gleich berechnet) ----- */
  let frame = null;
  function layout() {
    const e = st.explode;
    const part = d => easeInOut(clamp((e - d) / (1 - 0.34), 0, 1));       // gestaffelt
    const pose = { yaw: mix(POSE.overview.yaw, POSE.explore.yaw, easeInOut(e)) * RAD, pitch: mix(POSE.overview.pitch, POSE.explore.pitch, easeInOut(e)) * RAD };
    const sway = st.calm ? 0 : 1;
    const yaw = pose.yaw + st.dragYaw + Math.sin(st.time * 0.33) * 3.2 * RAD * sway;
    const pitch = pose.pitch + st.dragPitch + Math.sin(st.time * 0.27 + 1.3) * 1.6 * RAD * sway;
    const root = mMul(mRotX(pitch), mRotY(yaw));
    const proj = mPersp(FOV, 1, 1, 30), view = mTrans(0, 0, -CAM_Z), vp = mMul(proj, view);
    const out = { root, vp, seg: {}, orbit: {}, beads: [], core: null };
    SEGMENTS.forEach((s, k) => {
      // Ein offenes Segment sitzt nicht im Ring. In der Übersicht bleibt das O lesbar: dort rückt es nur leicht ab.
      const p = parts[s.id], ex = part(0.10 + k * 0.08), open = (1 - p.seat) * mix(0.36, 1, easeInOut(e));
      const radial = 0.60 * ex + 0.17 * open, z = s.depth * ex + 0.05 * open;
      out.seg[s.id] = mChain(root, mRotZ(s.angle * RAD), mTrans(radial, 0, z), mRotY(-open * 11 * RAD));
    });
    ORBITS.forEach((o, k) => {
      const ex = part(o.main ? 0 : 0.2);
      const lift = o.main ? 0.50 * ex : -0.25 * ex, grow = o.main ? 1 + 0.12 * ex : 1 + 0.05 * ex;
      const local = mChain(mTrans(0, 0, lift), mRotZ(o.turn * RAD), mRotX(o.tilt * RAD), mScale(grow));
      out.orbit[o.id] = { m: mMul(root, local), fade: o.main ? 1 : mix(1, 0.32, ex), R: o.R };
      const ang = o.phase + (st.calm ? 0 : st.time * o.speed);
      const bead = mChain(out.orbit[o.id].m, mTrans(Math.cos(ang) * o.R, Math.sin(ang) * o.R, 0), mScale((o.main ? 0.062 : 0.045) / grow));
      out.beads.push({ m: bead, id: o.id, fade: out.orbit[o.id].fade, ang });
    });
    const cex = part(0.05);
    out.core = mChain(root, mTrans(0, 0, -0.30 * cex), mScale(CORE_R * (1 - 0.10 * cex)));
    frame = out; return out;
  }

  // Quadratischer Bildausschnitt um den Mittelpunkt des O; die Ringkante liegt bei FILL der halben Kante.
  function square() {
    const half = st.view.r / FILL;
    return { x: st.view.cx - half, y: st.view.cy - half, size: half * 2 };
  }
  function toScreen(world) {
    const c = mPoint(frame.vp, world), sq = square();
    return { x: sq.x + (c[0] / c[3] * 0.5 + 0.5) * sq.size, y: sq.y + (1 - (c[1] / c[3] * 0.5 + 0.5)) * sq.size, depth: c[2] / c[3], w: c[3] };
  }
  function partPoint(id, t) {
    if (!frame) layout();
    if (frame.seg[id]) {
      // t: -1…1 entlang des Bogens; der Punkt liegt auf der Aussenkante der Front.
      const a = (t || 0) * RING.span / 2 * 0.86;
      const w = mPoint(frame.seg[id], [Math.cos(a) * RING.rout, Math.sin(a) * RING.rout, RING.h * 0.4, 1]);
      return toScreen([w[0], w[1], w[2], 1]);
    }
    if (id === 'bz') {
      // Ohne Vorgabe: der tiefste Punkt des sichtbaren Bogens. Dort setzt die Beschriftung an und dort hält der Lichtpunkt.
      const o = ORBITS[0], at = a => { const w = mPoint(frame.orbit.bz.m, [Math.cos(a) * o.R, Math.sin(a) * o.R, 0, 1]); return toScreen([w[0], w[1], w[2], 1]); };
      if (t !== undefined) return at(t * Math.PI * 2);
      let best = null; const shown = orbitShown();
      for (let k = 0; k <= 60; k++) { if (k / 60 > shown) break; const p = at(ARC_START + k / 60 * Math.PI * 2); if (!best || p.y > best.y) best = p; }
      return best;
    }
    const w = mPoint(frame.core, [0, 0, 0, 1]);
    return toScreen([w[0], w[1], w[2], 1]);
  }
  function pick(x, y) {
    if (!frame) layout();
    const px = st.view.r; let best = null;
    const consider = (id, d, limit, depth) => { if (d < limit && (!best || depth < best.depth - 0.002 || (Math.abs(depth - best.depth) <= 0.002 && d < best.d))) best = { id, d, depth }; };
    for (const s of SEGMENTS) {
      for (let k = -6; k <= 6; k++) {
        const a = k / 6 * RING.span / 2, rm = (RING.rin + RING.rout) / 2;
        const w = mPoint(frame.seg[s.id], [Math.cos(a) * rm, Math.sin(a) * rm, RING.h, 1]);
        const p = toScreen([w[0], w[1], w[2], 1]);
        consider(s.id, Math.hypot(p.x - x, p.y - y), px * 0.20, p.depth);
      }
    }
    const o = ORBITS[0], shown = orbitShown();
    for (let k = 0; k < 72; k++) {
      if (k / 72 > shown) break;
      const a = ARC_START + k / 72 * Math.PI * 2;
      const w = mPoint(frame.orbit.bz.m, [Math.cos(a) * o.R, Math.sin(a) * o.R, 0, 1]);
      const p = toScreen([w[0], w[1], w[2], 1]);
      consider('bz', Math.hypot(p.x - x, p.y - y), Math.max(14, px * 0.09), p.depth + 0.004);
    }
    const c = partPoint('kern');
    if (!best && Math.hypot(c.x - x, c.y - y) < px * CORE_R * 1.1) best = { id: 'kern', d: 0, depth: c.depth };
    return best ? best.id : null;
  }
  // Offen heisst bei der Bildschirmzeit-Bahn: ein Bogen statt eines geschlossenen Umlaufs.
  function orbitShown() { return mix(ARC_OPEN, 1, clamp(parts.bz.seat, 0, 1)); }

  /* ----- Zeichnen ----- */
  function bind(mesh) {
    gl.bindBuffer(gl.ARRAY_BUFFER, mesh.vb); gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, mesh.ib);
    const B = STRIDE * 4;
    gl.vertexAttribPointer(0, 3, gl.FLOAT, false, B, 0); gl.vertexAttribPointer(1, 3, gl.FLOAT, false, B, 12);
    gl.vertexAttribPointer(2, 3, gl.FLOAT, false, B, 24); gl.vertexAttribPointer(3, 1, gl.FLOAT, false, B, 36);
    gl.vertexAttribPointer(4, 2, gl.FLOAT, false, B, 40);
    for (let i = 0; i < 5; i++) gl.enableVertexAttribArray(i);
  }
  function drawMesh(mesh, model, count) {
    bind(mesh); gl.uniformMatrix4fv(lit.u.uModel, false, model);
    gl.drawElements(gl.TRIANGLES, count === undefined ? mesh.count : count, gl.UNSIGNED_SHORT, 0);
  }
  function sprite(point, sizePx, color, power, depthTest) {
    const sq = square();
    const nx = (point.x - sq.x) / sq.size * 2 - 1, ny = 1 - (point.y - sq.y) / sq.size * 2, s = sizePx / sq.size * 2;
    gl.uniform4f(glow.u.uRect, nx, ny, s, s); gl.uniform1f(glow.u.uZ, depthTest ? clamp(point.depth - 0.0015, -1, 1) : 0);
    gl.uniform3f(glow.u.uColor, color[0], color[1], color[2]); gl.uniform1f(glow.u.uPow, power);
    if (depthTest) gl.enable(gl.DEPTH_TEST); else gl.disable(gl.DEPTH_TEST);
    gl.drawArrays(gl.TRIANGLES, 0, 6);
  }
  function render() {
    if (st.lost) return;
    const f = layout(), sq = square(), d = st.dpr;
    gl.viewport(0, 0, canvas.width, canvas.height);
    gl.disable(gl.SCISSOR_TEST); gl.clearColor(0, 0, 0, 0); gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
    gl.viewport(Math.round(sq.x * d), Math.round(canvas.height - (sq.y + sq.size) * d), Math.round(sq.size * d), Math.round(sq.size * d));
    gl.enable(gl.DEPTH_TEST); gl.depthFunc(gl.LEQUAL); gl.depthMask(true); gl.disable(gl.CULL_FACE); gl.disable(gl.BLEND);
    gl.useProgram(lit.p);
    gl.uniformMatrix4fv(lit.u.uViewProj, false, f.vp);
    gl.uniform3f(lit.u.uCam, 0, 0, CAM_Z); gl.uniform1f(lit.u.uTime, st.calm ? 0 : st.time); gl.uniform1f(lit.u.uExposure, 1.55);
    gl.uniform1f(lit.u.uInflate, 0); gl.uniform1f(lit.u.uDim, 0);
    const kern = parts.kern.tone;
    gl.uniform3f(lit.u.uCore, kern[0], kern[1], kern[2]);
    gl.uniform3f(lit.u.uInlay, 0, 0, 0); gl.uniform3f(lit.u.uWire, 0, 0, 0); gl.uniform4f(lit.u.uLine, 0, 0, -9, -9);
    drawMesh(meshes.core, f.core);
    gl.uniform4fv(lit.u.uLine, meshes.segment.line);
    for (const s of SEGMENTS) {
      const p = parts[s.id], k = 0.80 + p.hot * 1.4;
      gl.uniform3f(lit.u.uInlay, p.tone[0] * k, p.tone[1] * k, p.tone[2] * k);
      gl.uniform1f(lit.u.uDim, clamp(1 - p.seat, 0, 1) * 0.85);
      drawMesh(meshes.segment, f.seg[s.id]);
    }
    gl.uniform1f(lit.u.uDim, 0);
    // Dünne Bahnen bleiben auf kleinen Displays sichtbar: der Schlauch wird auf mindestens gut einen Bildpunkt aufgeblasen.
    const unit = st.view.r * st.dpr;                                   // Bildpunkte je Einheit
    const wireColor = (o) => {
      if (o.main) { const p = parts.bz, k = 0.95 + p.hot * 1.4; return [p.tone[0] * k, p.tone[1] * k, p.tone[2] * k]; }
      const fade = f.orbit[o.id].fade; return [0.17 * fade, 0.36 * fade, 0.78 * fade];
    };
    for (const o of ORBITS) {
      const c = wireColor(o), min = (o.main ? 1.5 : 0.9) / unit;
      gl.uniform3f(lit.u.uWire, c[0], c[1], c[2]); gl.uniform1f(lit.u.uInflate, Math.max(0, min - o.tube));
      const mesh = meshes['wire-' + o.id];
      drawMesh(mesh, f.orbit[o.id].m, o.main ? Math.round(orbitShown() * ORBIT_STEPS) * mesh.perStep : undefined);
    }
    gl.uniform1f(lit.u.uInflate, 0);
    for (const b of f.beads) {
      const o = ORBITS.find(x => x.id === b.id);
      if (o.main && !onArc(b.ang, orbitShown())) continue;
      const c = wireColor(o); gl.uniform3f(lit.u.uWire, c[0], c[1], c[2]);
      drawMesh(meshes.bead, b.m);
    }
    // Leuchten: additiv über das fertige Bild, ohne in den Tiefenpuffer zu schreiben.
    gl.enable(gl.BLEND); gl.blendFuncSeparate(gl.ONE, gl.ONE, gl.ZERO, gl.ONE); gl.depthMask(false);
    for (const o of ORBITS) {
      const c = wireColor(o); gl.uniform3f(lit.u.uWire, c[0], c[1], c[2]);
      const mesh = meshes['halo-' + o.id];
      drawMesh(mesh, f.orbit[o.id].m, o.main ? Math.round(orbitShown() * ORBIT_STEPS) * mesh.perStep : undefined);
    }
    gl.useProgram(glow.p); gl.bindBuffer(gl.ARRAY_BUFFER, meshes.quad.vb);
    for (let i = 1; i < 5; i++) gl.disableVertexAttribArray(i);
    gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0); gl.enableVertexAttribArray(0);
    const centre = partPoint('kern');
    sprite(centre, st.view.r * 1.9, [kern[0] * 0.20, kern[1] * 0.20, kern[2] * 0.22], 2.4, false);
    sprite(centre, st.view.r * 0.78, [kern[0] * 0.30, kern[1] * 0.30, kern[2] * 0.34], 1.8, true);
    for (const b of f.beads) {
      const o = ORBITS.find(x => x.id === b.id);
      if (o.main && !onArc(b.ang, orbitShown())) continue;
      const w = mPoint(b.m, [0, 0, 0, 1]), p = toScreen([w[0], w[1], w[2], 1]), c = wireColor(o);
      sprite(p, st.view.r * (o.main ? 0.34 : 0.24), [c[0] * 0.55, c[1] * 0.55, c[2] * 0.55], 2.6, true);
    }
    gl.disable(gl.BLEND); gl.depthMask(true); gl.enable(gl.DEPTH_TEST);
    st.dirty = false;
    for (const fn of listeners) fn();
  }

  /* ----- Bewegung ----- */
  function approach(cur, to, rate, dt) { return to + (cur - to) * Math.exp(-rate * dt); }
  function step(dt) {
    let moving = false;
    // Auseinanderfahren: gleichmässig laufende Zeitachse, die Staffelung entsteht in layout().
    if (st.explode !== st.explodeTo) {
      const dir = st.explodeTo > st.explode ? 1 : -1;
      st.explode = clamp(st.explode + dir * dt / 0.95, 0, 1);
      if ((dir > 0 && st.explode > st.explodeTo) || (dir < 0 && st.explode < st.explodeTo)) st.explode = st.explodeTo;
      moving = true;
    }
    for (const id in parts) {
      const p = parts[id];
      if (p.seat !== undefined) {
        // Einrasten als gedämpfte Feder: kurz, mit einem kleinen Nachschwingen.
        const k = 190, c = 19;
        p.seatV += (-k * (p.seat - p.seatTo) - c * p.seatV) * dt; p.seat += p.seatV * dt;
        if (Math.abs(p.seat - p.seatTo) < 0.0006 && Math.abs(p.seatV) < 0.004) { p.seat = p.seatTo; p.seatV = 0; } else moving = true;
        if (Math.abs(p.hot - p.hotTo) > 0.004) { p.hot = approach(p.hot, p.hotTo, 9, dt); moving = true; } else p.hot = p.hotTo;
      }
      for (let i = 0; i < 3; i++) {
        if (Math.abs(p.tone[i] - p.toneTo[i]) > 0.003) { p.tone[i] = approach(p.tone[i], p.toneTo[i], 7, dt); moving = true; } else p.tone[i] = p.toneTo[i];
      }
    }
    // Der Fingerzug dreht leicht; losgelassen kehrt das Objekt ruhig in die Grundlage zurück.
    if (!st.held) { st.dragYawTo = approach(st.dragYawTo, 0, 1.1, dt); st.dragPitchTo = approach(st.dragPitchTo, 0, 1.1, dt); }
    for (const key of ['dragYaw', 'dragPitch']) {
      const to = st[key + 'To'];
      if (Math.abs(st[key] - to) > 0.0004) { st[key] = approach(st[key], to, 14, dt); moving = true; } else st[key] = to;
    }
    for (const key of ['cx', 'cy', 'r']) {
      if (Math.abs(st.view[key] - st.viewTo[key]) > 0.2) { st.view[key] = approach(st.view[key], st.viewTo[key], 6.5, dt); moving = true; } else st.view[key] = st.viewTo[key];
    }
    return moving;
  }
  function settle() {
    st.explode = st.explodeTo;
    for (const id in parts) { const p = parts[id]; if (p.seat !== undefined) { p.seat = p.seatTo; p.seatV = 0; p.hot = p.hotTo; } p.tone = p.toneTo.slice(); }
    st.dragYaw = st.dragYawTo; st.dragPitch = st.dragPitchTo;
    st.view = { cx: st.viewTo.cx, cy: st.viewTo.cy, r: st.viewTo.r };
  }
  function tick(now) {
    st.raf = 0;
    if (!st.running || st.lost) return;
    const dt = Math.min(0.05, st.last ? (now - st.last) / 1000 : 0.016); st.last = now;
    if (st.calm) { settle(); if (st.dirty) render(); return; }           // feste Lagen, nur bei Änderung neu zeichnen
    st.time += dt;
    let n = Math.max(1, Math.ceil(dt / 0.012)); for (let i = 0; i < n; i++) step(dt / n);
    render();
    st.raf = global.requestAnimationFrame(tick);
  }
  function kick() { st.dirty = true; if (st.running && !st.raf && !st.lost) { st.last = 0; st.raf = global.requestAnimationFrame(tick); } }

  canvas.addEventListener('webglcontextlost', event => { event.preventDefault(); st.lost = true; if (opts.onLost) opts.onLost(); });

  const api = {
    ok: true,
    parts: SEGMENTS.map(s => s.id).concat(['bz']),
    resize() { resize(); kick(); },
    /* Wo das O im Canvas liegt (Mittelpunkt und Radius der Ringkante in CSS-Bildpunkten). */
    setView(view, immediate) {
      st.viewTo = { cx: view.cx, cy: view.cy, r: view.r };
      if (immediate || !st.viewSet || st.calm) { st.view = { cx: view.cx, cy: view.cy, r: view.r }; st.viewSet = true; }
      kick();
    },
    setMode(mode, immediate) {
      st.mode = mode; st.explodeTo = mode === 'explore' ? 1 : 0;
      if (immediate || st.calm) st.explode = st.explodeTo;
      kick();
    },
    /* states: { s1: {seated, tone}, …, bz: {seated, tone}, kern: {tone} }. Bewegt wird nur, was sich geändert hat. */
    setState(states, immediate) {
      for (const id in states) {
        const p = parts[id], s = states[id]; if (!p) continue;
        if (p.seat !== undefined && s.seated !== undefined) { p.seatTo = s.seated ? 1 : 0; if (immediate || st.calm) { p.seat = p.seatTo; p.seatV = 0; } }
        if (s.tone && TONES[s.tone]) { p.toneTo = TONES[s.tone]; if (immediate || st.calm) p.tone = p.toneTo.slice(); }
      }
      kick();
    },
    highlight(id) { for (const key in parts) if (parts[key].hot !== undefined) parts[key].hotTo = key === id ? 1 : 0; kick(); },
    setCalm(calm) { st.calm = Boolean(calm); if (st.calm) { settle(); } kick(); },
    nudge(dx, dy) {
      st.dragYawTo = clamp(st.dragYawTo + dx * 0.006, -30 * RAD, 30 * RAD);
      st.dragPitchTo = clamp(st.dragPitchTo + dy * 0.005, -16 * RAD, 16 * RAD);
      if (st.calm) { st.dragYaw = st.dragYawTo; st.dragPitch = st.dragPitchTo; }
      kick();
    },
    hold(held) { st.held = held; kick(); },
    recenter() { st.dragYawTo = 0; st.dragPitchTo = 0; if (st.calm) { st.dragYaw = 0; st.dragPitch = 0; } kick(); },
    pick, point: partPoint,
    onFrame(fn) { listeners.push(fn); },
    start() { if (st.running) return; st.running = true; kick(); },
    stop() { st.running = false; if (st.raf) { global.cancelAnimationFrame(st.raf); st.raf = 0; } },
    renderNow() { if (st.calm) settle(); render(); },
    get exploded() { return st.explode; },
    get moving() { return Boolean(st.raf); }
  };
  resize();
  return api;
}

global.OmenSzene = { create, TONES: Object.keys(TONES) };
})(window);
