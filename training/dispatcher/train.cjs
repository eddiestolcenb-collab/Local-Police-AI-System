// Trains the dispatcher:  node training/dispatcher/train.cjs   (under a minute, processor only)
'use strict';
const S = require('./sim.cjs'), fs = require('fs'), path = require('path');
const F = S.INPUTS, H = 16, N = F * H + H + H, r = S.rng(11);
function sample(r) {
  const map = S.town(r, r() < 0.2), who = S.person(r), h = S.history(r, map, who, Math.floor(r() * 9)), s = S.start(r, map), t = 2 + r() * 26;
  const path = S.escape(r, map, who, [s.seen.x, s.seen.z], s.dir, s.seen.speed, [s.seen.cx, s.seen.cz], t), n = map.spots.length, x = new Float64Array(n * F);
  map.spots.forEach((p, i) => S.features(p, s.seen, t, h, x, i * F));
  return { x, n, y: S.nearestSpot(map.spots, path[path.length - 1]) };
}
const w = new Float64Array(N).map((_, i) => i < F * H ? (r() - 0.5) * 0.8 : i < F * H + H ? 0 : (r() - 0.5) * 0.5), m = new Float64Array(N), v = new Float64Array(N), g = new Float64Array(N);
const hid = new Float64Array(400 * H), out = new Float64Array(400);
function forward(s) {
  let top = -1e9, sum = 0;
  for (let i = 0; i < s.n; i++) { let o = 0; for (let k = 0; k < H; k++) { let a = w[F * H + k]; for (let f = 0; f < F; f++) a += w[k * F + f] * s.x[i * F + f]; a = Math.tanh(a); hid[i * H + k] = a; o += a * w[F * H + H + k]; } out[i] = o; if (o > top) top = o; }
  for (let i = 0; i < s.n; i++) sum += (out[i] = Math.exp(out[i] - top)); for (let i = 0; i < s.n; i++) out[i] /= sum; return -Math.log(out[s.y] + 1e-12);
}
function back(s) {
  for (let i = 0; i < s.n; i++) { const e = out[i] - (i === s.y ? 1 : 0); if (Math.abs(e) < 1e-6) continue;
    for (let k = 0; k < H; k++) { const a = hid[i * H + k]; g[F * H + H + k] += e * a; const d = e * w[F * H + H + k] * (1 - a * a); g[F * H + k] += d; for (let f = 0; f < F; f++) g[k * F + f] += d * s.x[i * F + f]; } }
}
const data = Array.from({ length: 24000 }, () => sample(r)), r2 = S.rng(99), test = Array.from({ length: 3000 }, () => sample(r2));
const score = () => { let l = 0, one = 0, three = 0; for (const s of test) { l += forward(s); const p = out[s.y]; let better = 0; for (let i = 0; i < s.n; i++) if (out[i] > p) better++; one += better === 0; three += better < 3; } return `loss ${(l / test.length).toFixed(3)} first guess ${(100 * one / test.length).toFixed(1)}% in top 3 ${(100 * three / test.length).toFixed(1)}%`; };
console.log('untrained', score()); let step = 0; const EPOCHS = 14, B = 32;
for (let e = 0; e < EPOCHS; e++) {
  for (let i = data.length - 1; i > 0; i--) { const j = Math.floor(r() * (i + 1)); [data[i], data[j]] = [data[j], data[i]]; }
  for (let b = 0; b + B <= data.length; b += B) { g.fill(0); for (let i = 0; i < B; i++) { forward(data[b + i]); back(data[b + i]); }
    step++; const lr = 0.004 * (1 - step / (EPOCHS * data.length / B + 1)) + 1e-5;
    for (let i = 0; i < N; i++) { const q = g[i] / B; m[i] = 0.9 * m[i] + 0.1 * q; v[i] = 0.999 * v[i] + 0.001 * q * q; w[i] -= lr * (m[i] / (1 - 0.9 ** step)) / (Math.sqrt(v[i] / (1 - 0.999 ** step)) + 1e-8); } }
  if (e % 3 === 1 || e === EPOCHS - 1) console.log('round', e + 1, score());
}
const n = a => Array.from(a, q => +q.toFixed(4)).join(', ');
const rows = Array.from({ length: H }, (_, k) => `		{ ${n([...w.slice(k * F, k * F + F), w[F * H + k]])} },`).join('\n');
fs.writeFileSync(path.join(__dirname, '../../game/DispatcherBrain.lua'), `-- ServerScriptService/StealthRides/DispatcherBrain (ModuleScript): what the dispatcher learned. Made by training/dispatcher/train.cjs.
-- Each hidden row is ${F} input weights and then its offset.
return {
	hidden = {
${rows}
	},
	out = { ${n(w.slice(F * H + H))} },
}
`);
