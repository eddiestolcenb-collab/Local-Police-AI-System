// How often do cops find a hidden rider?  node training/dispatcher/search.cjs [chases]
// Compares the old random search, a simple rule and the trained dispatcher on towns and riders it never saw.
'use strict';
const S = require('./sim.cjs'), fs = require('fs'), path = require('path');
const text = fs.readFileSync(path.join(__dirname, '../../game/DispatcherBrain.lua'), 'utf8');
const hidden = [...text.matchAll(/\t\t\{ ([^}]+) \},/g)].map(m => m[1].split(', ').map(Number)), outW = text.match(/out = \{ ([^}]+) \}/)[1].split(', ').map(Number);
const F = S.INPUTS, x = new Float64Array(F);
const brain = (p, seen, t, h) => { S.features(p, seen, t, h, x, 0); let o = 0; for (let k = 0; k < hidden.length; k++) { let a = hidden[k][F]; for (let f = 0; f < F; f++) a += hidden[k][f] * x[f]; o += Math.tanh(a) * outW[k]; } return o; };
const rule = (p, seen, t) => { const l = Math.hypot(p.x - seen.x, p.z - seen.z); return -Math.abs(l - seen.speed * Math.min(t, 5)) / 60 + ((p.x - seen.x) * seen.hx + (p.z - seen.z) * seen.hz) / (l + 1); };
const SPEED = 60, SIGHT = 120, CLOSE = 30, ESCAPE = [14, 18, 22, 26];
function chances(kind, spots, seen, t, h, checked, now) {
  const s = spots.map(p => kind === 'brain' ? brain(p, seen, t, h) : rule(p, seen, t)), top = Math.max(...s);
  return s.map((v, i) => Math.exp(v - top) * (now - (checked[i] ?? -99) < 12 ? 0.15 : 1));
}
const SMART = [0, 1, 2, 3]; // same as SMART_UNITS in game/SmartConfig.lua; the rest of the units search at random, so low stars stay escapable
function hunt(mode, map, s, truth, h, stars, r) {
  const near = (a, v) => a.findIndex(c => Math.abs(c - v) < 14);
  map.views = map.views || map.spots.map((p, i) => map.spots.flatMap((q, k) => i !== k && Math.hypot(p.x - q.x, p.z - q.z) < SIGHT && ((near(map.xs, p.x) >= 0 && near(map.xs, p.x) === near(map.xs, q.x)) || (near(map.zs, p.z) >= 0 && near(map.zs, p.z) === near(map.zs, q.z))) ? [k] : []));
  const { spots, xs, zs } = map, checked = [], units = Array.from({ length: stars + 1 }, (_, i) => ({ x: s.seen.cx + (r() - 0.5) * 60 * i, z: s.seen.cz + (r() - 0.5) * 60 * i, goal: null, until: 0 }));
  if (mode === 'no habits') h = S.newHabits();
  const line = (a, v) => a.findIndex(c => Math.abs(c - v) < 14);
  for (let t = 0; t < ESCAPE[stars - 1]; t += 0.5) {
    const p = truth[Math.min(truth.length - 1, Math.round(t / 0.5))];
    units.forEach((u, i) => {
      const kind = mode === 'old' ? 'old' : mode === 'game' ? (i >= units.length - (process.env.SMART ? process.env.SMART.split(',').map(Number) : SMART)[stars - 1] ? 'brain' : 'old') : mode === 'rule' ? 'rule' : 'brain';
      const there = u.goal && Math.hypot(u.goal.x - u.x, u.goal.z - u.z) < 12;
      if (!u.goal || t >= u.until || (kind !== 'old' && there)) {
        u.until = t + (kind === 'old' ? 6 : 5);
        if (kind === 'old') { const near = spots.filter(q => q.type === 0 && Math.hypot(q.x - s.seen.x, q.z - s.seen.z) < 156); u.goal = i === 0 ? { x: s.seen.x, z: s.seen.z } : near[Math.floor(r() * near.length)] || s.seen; }
        else { const c = chances(kind, spots, s.seen, t + 3, h, checked, t); let b = -1, bv = -1; c.forEach((own, k) => { const v = kind === 'brain' && !process.env.NOVIEW ? own + map.views[k].reduce((a, q) => a + c[q], 0) : own; if (units.some(o => o !== u && o.goal === spots[k])) return; const q = v / (1 + Math.hypot(spots[k].x - u.x, spots[k].z - u.z) / 200); if (q > bv) { bv = q; b = k; } }); u.goal = spots[b]; }
      }
      let left = SPEED * 0.5; for (const a of Math.abs(u.goal.x - u.x) > Math.abs(u.goal.z - u.z) ? ['x', 'z'] : ['z', 'x']) { const d = u.goal[a] - u[a], m = Math.max(-left, Math.min(left, d)); u[a] += m; left -= Math.abs(m); }
      spots.forEach((q, k) => { if (Math.hypot(q.x - u.x, q.z - u.z) < 25) { checked[k] = t; if (!process.env.NOVIEW) for (const v of map.views[k]) checked[v] = t; } });
    });
    if (t > 1.5) for (const u of units) { const l = Math.hypot(p[0] - u.x, p[1] - u.z), a = line(xs, u.x), b = line(zs, u.z); if (l < CLOSE || (l < SIGHT && ((a >= 0 && a === line(xs, p[0])) || (b >= 0 && b === line(zs, p[1]))))) return true; }
  }
  return false;
}
const n = +process.argv[2] || 4000, cases = [['new riders', 0], ['riders they chased 6 times before', 6]];
for (const [name, past] of cases) { const row = {};
  for (const kind of ['old', 'rule', 'no habits', 'brain', 'game']) { const r = S.rng(777); let found = [0, 0, 0, 0], all = [0, 0, 0, 0];
    for (let k = 0; k < n; k++) { const cr = S.rng(5000 + k), map = S.town(cr, k % 2 === 0), who = S.person(cr), h = S.history(cr, map, who, past), s = S.start(cr, map), truth = S.escape(cr, map, who, [s.seen.x, s.seen.z], s.dir, s.seen.speed, [s.seen.cx, s.seen.cz], 28), stars = 1 + k % 4;
      all[stars - 1]++; found[stars - 1] += hunt(kind, map, s, truth, h, stars, r); }
    row[kind] = `${(100 * found.reduce((a, b) => a + b) / n).toFixed(0)}% (by stars ${found.map((f, i) => (100 * f / all[i]).toFixed(0)).join(' ')})`; }
  console.log(name, row); }
