// Simulated maps, riders and searches for training the dispatcher. Distances in studs, times in seconds.
'use strict';
function rng(seed) { let a = seed >>> 0; return () => { a = (a + 0x6D2B79F5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }
const pick = (r, w) => { let s = 0; for (const x of w) s += x; let v = r() * s; for (let i = 0; i < w.length; i++) if ((v -= w[i]) <= 0) return i; return w.length - 1; };
const ROAD = 0, ALLEY = 1, GARAGE = 2, PLAZA = 3;

// A town of roads and blocks. Spots are junctions and hiding places, like the game's markers.
function town(r, fixed) {
  const line = () => { const n = fixed ? 7 : 5 + Math.floor(r() * 4), out = [0]; for (let i = 1; i < n; i++) out.push(out[i - 1] + (fixed ? 120 : 85 + r() * 80)); const m = out[n - 1] / 2; return out.map(v => v - m); };
  const xs = line(), zs = line(), spots = [];
  for (const x of xs) for (const z of zs) spots.push({ x, z, type: ROAD });
  for (let i = 0; i < xs.length - 1; i++) for (let j = 0; j < zs.length - 1; j++) {
    const k = r(), type = k < 0.6 ? ALLEY : k < 0.7 ? PLAZA : k < 0.78 ? GARAGE : -1;
    if (type >= 0) spots.push({ x: (xs[i] + xs[i + 1]) / 2 + (type === ALLEY ? 0 : (r() - 0.5) * 30), z: (zs[j] + zs[j + 1]) / 2, type });
  }
  return { xs, zs, spots };
}

// How one person likes to get away.
function person(r) {
  const like = () => Math.pow(r(), 2.5) + 0.03;
  return { turn: [0.3 + r(), like(), like(), 0.02], types: [like(), like() * 1.5, like(), like()], run: r() < 0.5 ? r() * 120 : 60 + r() * 380, park: 0.3 + r() * 0.7, away: r() * 2,
    favourite: r() < 0.5, spots: new Map() };
}
const DIR = [[0, -1], [1, 0], [0, 1], [-1, 0]]; // north, east, south, west

// Rides from the last place they were seen. Returns position(t) as a list, one entry each half second.
function escape(r, map, who, from, dir, speed, cop, seconds) {
  const { xs, zs, spots } = map; let [x, z] = from, d = dir, gone = 0, goal = null, wait = 0; const path = [];
  speed *= 0.6 + r() * 0.3; // corners cost speed
  const limit = who.run * (0.6 + r() * 0.8), dt = 0.5; let queue = [];
  const nearest = (a, v) => a.reduce((b, c, i) => Math.abs(c - v) < Math.abs(a[b] - v) ? i : b, 0);
  const next = () => { // next junction ahead, or turn
    let i = nearest(xs, x), j = nearest(zs, z);
    const w = [d, (d + 1) % 4, (d + 3) % 4, (d + 2) % 4].map((e, k) => {
      const a = i + DIR[e][0], b = j + DIR[e][1]; if (a < 0 || b < 0 || a >= xs.length || b >= zs.length) return 0;
      const ax = x - cop[0], az = z - cop[1], l = Math.hypot(ax, az) || 1;
      return who.turn[k] * Math.exp(who.away * (DIR[e][0] * ax + DIR[e][1] * az) / l * Math.exp(-l / 200)); });
    const k = pick(r, w); d = [d, (d + 1) % 4, (d + 3) % 4, (d + 2) % 4][k];
    queue = [[xs[i + DIR[d][0]], zs[j + DIR[d][1]]]];
  };
  // finish the piece of road they are on
  { const alongX = DIR[d][0] !== 0, a = alongX ? xs : zs, v = alongX ? x : z, s = alongX ? DIR[d][0] : DIR[d][1];
    const ahead = a.filter(c => (c - v) * s > 1).sort((p, q) => (p - q) * s)[0]; queue = ahead === undefined ? [] : [alongX ? [ahead, z] : [x, ahead]]; }
  for (let t = 0; t <= seconds; t += dt) {
    path.push([x, z]); if (wait > 0) { wait -= dt; continue; }
    let left = speed * dt;
    while (left > 0.01) {
      if (!queue.length) {
        if (goal) { goal = null; if (r() < who.park) { wait = 1e9; } else { wait = 3 + r() * 12; gone = 0; } break; }
        if (gone > limit) {
          const w = spots.map((s, i) => { const l = Math.hypot(s.x - x, s.z - z); const back = (s.x - from[0]) * DIR[dir][0] + (s.z - from[1]) * DIR[dir][1];
            return who.types[s.type] * (s.type ? 1 : 0.35) * Math.exp(-l / 70) * (back < -40 ? 0.35 : 1) * (who.favourite ? 1 + 6 * (who.spots.get(i) || 0) : 1); });
          const g = pick(r, w); goal = spots[g]; who.last = g; queue = r() < 0.5 ? [[goal.x, z], [goal.x, goal.z]] : [[x, goal.z], [goal.x, goal.z]];
        } else next();
        if (!queue.length) break;
      }
      const [gx, gz] = queue[0], l = Math.hypot(gx - x, gz - z);
      if (l <= left) { x = gx; z = gz; left -= l; gone += l; queue.shift(); } else { x += (gx - x) / l * left; z += (gz - z) / l * left; gone += left; left = 0; }
    }
  }
  return path;
}
const nearestSpot = (spots, p) => { let b = 0, bd = 1e9; for (let i = 0; i < spots.length; i++) { const d = Math.hypot(spots[i].x - p[0], spots[i].z - p[1]); if (d < bd) { bd = d; b = i; } } return b; };

// ---- what the game will also compute: keep game/Dispatcher.lua the same ----
const sector = (hx, hz, dx, dz) => { const along = hx * dx + hz * dz, side = hx * dz - hz * dx; return Math.abs(along) >= Math.abs(side) ? (along > 0 ? 0 : 3) : side > 0 ? 1 : 2; }; // ahead, right, left, behind
const newHabits = () => ({ n: 0, types: [0, 0, 0, 0], dirs: [0, 0, 0, 0], places: [] });
function remember(h, seen, end, type) {
  const f = 0.9; h.n = h.n * f + 1; for (let i = 0; i < 4; i++) { h.types[i] *= f; h.dirs[i] *= f; }
  h.types[type]++; h.dirs[sector(seen.hx, seen.hz, end[0] - seen.x, end[1] - seen.z)]++; h.places.push(end); if (h.places.length > 8) h.places.shift();
}
const INPUTS = 15;
// seen: { x, z, hx, hz (unit heading), speed, cx, cz (closest cop) }, t: seconds since then
function features(spot, seen, t, h, out, o) {
  const dx = spot.x - seen.x, dz = spot.z - seen.z, dist = Math.hypot(dx, dz), l = dist + 1e-6;
  const reach = dist / (90 * t + 20), off = dist - seen.speed * t, ax = seen.x - seen.cx, az = seen.z - seen.cz, al = Math.hypot(ax, az) + 1e-6;
  const trust = h.n / (h.n + 2), n = Math.max(h.n, 1e-6); let near = 0;
  for (const p of h.places) if (Math.hypot(p[0] - spot.x, p[1] - spot.z) < 50) near++;
  out[o] = Math.min(reach, 3); out[o + 1] = reach > 1.1 ? 1 : 0; out[o + 2] = Math.min(dist / 300, 2); out[o + 3] = Math.exp(-off * off / 12800);
  out[o + 4] = dist < 1 ? 0 : (dx * seen.hx + dz * seen.hz) / l; out[o + 5] = dist < 1 ? 0 : (dx * ax + dz * az) / (l * al); out[o + 6] = dist < 40 ? 1 : 0;
  out[o + 7] = spot.type === ALLEY ? 1 : 0; out[o + 8] = spot.type === GARAGE ? 1 : 0; out[o + 9] = spot.type === PLAZA ? 1 : 0; out[o + 10] = Math.min(t / 30, 1);
  out[o + 11] = trust * (h.types[spot.type] / n - 0.25); out[o + 12] = trust * (h.dirs[sector(seen.hx, seen.hz, dx, dz)] / n - 0.25);
  out[o + 13] = trust * (h.places.length ? near / h.places.length : 0); out[o + 14] = trust;
}
function start(r, map) { // cops lose sight as the rider turns a corner, so the closest cop is still on the side road
  const { xs, zs } = map, alongX = r() < 0.5, i = Math.floor(r() * xs.length), j = Math.floor(r() * zs.length);
  const x = alongX ? xs[0] + r() * (xs[xs.length - 1] - xs[0]) : xs[i], z = alongX ? zs[j] : zs[0] + r() * (zs[zs.length - 1] - zs[0]);
  const room = alongX ? [xs[xs.length - 1] - x, x - xs[0]] : [zs[zs.length - 1] - z, z - zs[0]], plus = r() * (room[0] + room[1]) < room[0];
  const dir = alongX ? (plus ? 1 : 3) : (plus ? 2 : 0), gap = 15 + r() * 60, side = (r() < 0.5 ? -1 : 1) * (40 + r() * 100), speed = 35 + r() * 59;
  const [hx, hz] = DIR[dir];
  return { dir, seen: { x, z, hx, hz, speed, cx: x - hx * gap - hz * side, cz: z - hz * gap + hx * side } };
}
function history(r, map, who, count) {
  const h = newHabits();
  for (let k = 0; k < count; k++) { const s = start(r, map); const path = escape(r, map, who, [s.seen.x, s.seen.z], s.dir, s.seen.speed, [s.seen.cx, s.seen.cz], 14 + r() * 10);
    const end = path[path.length - 1], at = nearestSpot(map.spots, end); remember(h, s.seen, end, map.spots[at].type); who.spots.set(at, (who.spots.get(at) || 0) + 1); }
  return h;
}
module.exports = { rng, pick, town, person, escape, nearestSpot, features, INPUTS, start, history, newHabits, ROAD, ALLEY, GARAGE, PLAZA };
