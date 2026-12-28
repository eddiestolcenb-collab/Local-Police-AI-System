// Prints made-up situations with the dispatcher's scores, for tests/test_smart.py.
'use strict';
const S = require('./sim.cjs'), fs = require('fs'), path = require('path');
const text = fs.readFileSync(path.join(__dirname, '../../game/DispatcherBrain.lua'), 'utf8');
const hidden = [...text.matchAll(/\t\t\{ ([^}]+) \},/g)].map(m => m[1].split(', ').map(Number)), out = text.match(/out = \{ ([^}]+) \}/)[1].split(', ').map(Number);
const F = S.INPUTS, x = new Float64Array(F), list = [];
for (let k = 0; k < 60; k++) {
  const r = S.rng(4242 + k), map = S.town(r, k % 2 === 0), who = S.person(r);
  const seen = S.start(r, map).seen, t = 1 + r() * 28, habits = S.history(r, map, who, k % 9);
  for (let i = 0; i < 6; i++) { const p = map.spots[Math.floor(r() * map.spots.length)]; S.features(p, seen, t, habits, x, 0); let o = 0; hidden.forEach((w, n) => { let a = w[F]; for (let f = 0; f < F; f++) a += w[f] * x[f]; o += Math.tanh(a) * out[n]; }); list.push({ spot: p, seen, t, habits, score: o }); }
}
console.log(JSON.stringify(list));
