import { clamp, fbm, hash2, mulberry32 } from './util';

export const TILE = 12;
export const MAP_W = 420;
export const MAP_H = 320;

/** tile kinds */
export const T = {
  SKY: 0,
  AIR: 1,
  GRASS: 2,
  SOIL: 3,
  LOAM: 4,
  CLAY: 5,
  STONE: 6,
  ROOT: 7,
  SAND: 8,
  MOSS: 9,
} as const;

export const PASSABLE = new Uint8Array(16);
PASSABLE[T.AIR] = 1;
PASSABLE[T.GRASS] = 1;
PASSABLE[T.MOSS] = 1;

export const SOLID = new Uint8Array(16);
SOLID[T.GRASS] = 1;
SOLID[T.SOIL] = 1;
SOLID[T.LOAM] = 1;
SOLID[T.CLAY] = 1;
SOLID[T.STONE] = 1;
SOLID[T.ROOT] = 1;
SOLID[T.SAND] = 1;
SOLID[T.MOSS] = 1;

/** how many "dig points" one tile needs */
export const HARDNESS: number[] = [];
HARDNESS[T.GRASS] = 8;
HARDNESS[T.SOIL] = 10;
HARDNESS[T.LOAM] = 14;
HARDNESS[T.CLAY] = 24;
HARDNESS[T.STONE] = 1e9;
HARDNESS[T.ROOT] = 55;
HARDNESS[T.SAND] = 7;
HARDNESS[T.MOSS] = 9;

export type ChamberType =
  | 'queen'
  | 'nursery'
  | 'storage'
  | 'fungus'
  | 'barracks'
  | 'graveyard'
  | 'vent';

export interface Chamber {
  id: number;
  type: ChamberType;
  cx: number;
  cy: number;
  r: number;
  /** 0..1 dug out */
  dug: number;
  air: number;
  damp: number;
  heat: number;
  /** tiles reserved for excavation */
  reserve: number;
  announced?: boolean;
}

export type Field = { dist: Float32Array; goal: number };

export class World {
  tiles: Uint8Array;
  digProg: Float32Array;
  digOrder: Uint8Array;
  surfaceY: Int16Array;
  waterTable: number;

  /** pheromones */
  phFood: Float32Array;
  phAlarm: Float32Array;
  phDig: Float32Array;

  /** distance (in tiles) to fresh air, -1 = unknown/unreachable */
  airDist: Float32Array;
  air: Uint8Array;

  chambers: Chamber[] = [];
  nextChamberId = 1;

  seed = 1;
  rnd: () => number;

  fields = new Map<string, Field>();
  fieldSources = new Map<string, () => number[]>();

  /** surface decoration: grass tufts, stones, fungi */
  decor: { x: number; y: number; kind: number; s: number }[] = [];

  constructor(seed: number) {
    this.seed = seed;
    this.rnd = mulberry32(seed);
    const n = MAP_W * MAP_H;
    this.tiles = new Uint8Array(n);
    this.digProg = new Float32Array(n);
    this.digOrder = new Uint8Array(n);
    this.surfaceY = new Int16Array(MAP_W);
    this.phFood = new Float32Array(n);
    this.phAlarm = new Float32Array(n);
    this.phDig = new Float32Array(n);
    this.airDist = new Float32Array(n);
    this.air = new Uint8Array(n);
    this.waterTable = MAP_H - 40;
  }

  idx(tx: number, ty: number) {
    return ty * MAP_W + tx;
  }

  inBounds(tx: number, ty: number) {
    return tx >= 0 && ty >= 0 && tx < MAP_W && ty < MAP_H;
  }

  get(tx: number, ty: number): number {
    if (!this.inBounds(tx, ty)) return T.STONE;
    return this.tiles[ty * MAP_W + tx];
  }

  set(tx: number, ty: number, v: number) {
    if (!this.inBounds(tx, ty)) return;
    this.tiles[ty * MAP_W + tx] = v;
  }

  isPassable(tx: number, ty: number) {
    return PASSABLE[this.get(tx, ty)] === 1;
  }

  /** ants may walk in open air AND along the ground surface (sky tile on top of soil) */
  isWalkable(tx: number, ty: number) {
    const t = this.get(tx, ty);
    if (PASSABLE[t] === 1) return true;
    if (t === T.SKY) return SOLID[this.get(tx, ty + 1)] === 1;
    return false;
  }

  isSolid(tx: number, ty: number) {
    return SOLID[this.get(tx, ty)] === 1;
  }

  /** pixel -> tile */
  tileAt(wx: number, wy: number) {
    return { tx: Math.floor(wx / TILE), ty: Math.floor(wy / TILE) };
  }

  generate() {
    const rnd = this.rnd;
    const off = rnd() * 1000;

    // ---- surface profile
    for (let x = 0; x < MAP_W; x++) {
      const n =
        fbm(x * 0.012, off, 4, 7) * 22 +
        fbm(x * 0.06, off + 50, 3, 11) * 7 +
        Math.sin(x * 0.03) * 3;
      this.surfaceY[x] = clamp(Math.round(46 + n * 0.8), 18, 120);
    }

    // ---- fill columns
    for (let x = 0; x < MAP_W; x++) {
      const s = this.surfaceY[x];
      for (let y = 0; y < MAP_H; y++) {
        const i = y * MAP_W + x;
        if (y < s - 1) {
          this.tiles[i] = T.SKY;
        } else if (y === s - 1) {
          this.tiles[i] = T.GRASS;
        } else {
          const d = y - s;
          const n = fbm(x * 0.07, y * 0.07, 4, 21);
          const n2 = fbm(x * 0.02, y * 0.05, 3, 33);
          let t: number;
          if (d < 6 + n2 * 12) t = n > 0.55 ? T.LOAM : T.SOIL;
          else if (d < 40 + n2 * 30) t = n > 0.6 ? T.CLAY : T.SOIL;
          else t = n > 0.42 ? T.STONE : T.CLAY;
          if (y > this.waterTable) t = n > 0.5 ? T.SAND : T.CLAY;
          // scattered pebbles of stone in upper layers
          if (d > 6 && n > 0.78 && hash2(x, y, 5) > 0.72) t = T.STONE;
          // natural cracks / cavities
          const cav = fbm(x * 0.05, y * 0.05, 3, 77);
          if (d > 14 && cav > 0.735) t = T.AIR;
          this.tiles[i] = t;
        }
      }
    }

    // ---- roots
    for (let k = 0; k < 42; k++) {
      const rx = Math.floor(rnd() * MAP_W);
      const s = this.surfaceY[rx];
      let x = rx;
      let y = s;
      const len = 14 + Math.floor(rnd() * 45);
      let dir = (rnd() - 0.5) * 0.8;
      for (let step = 0; step < len; step++) {
        const tx = Math.floor(x);
        const ty = Math.floor(y);
        if (this.inBounds(tx, ty) && this.get(tx, ty) !== T.SKY) this.set(tx, ty, T.ROOT);
        dir += (rnd() - 0.5) * 0.5;
        dir = clamp(dir, -0.9, 0.9);
        x += dir;
        y += 1;
      }
    }

    // ---- surface decor
    for (let x = 0; x < MAP_W; x++) {
      const s = this.surfaceY[x];
      if (rnd() < 0.55) {
        this.decor.push({
          x: x * TILE + rnd() * TILE,
          y: (s - 1) * TILE,
          kind: rnd() < 0.12 ? 2 : rnd() < 0.5 ? 1 : 0,
          s: 0.6 + rnd() * 0.9,
        });
      }
    }

    // ---- initial nest: a small chamber with a shaft to the surface
    const nestX = Math.floor(MAP_W / 2);
    const nestSy = this.surfaceY[nestX];
    const queensY = nestSy + 26;
    // 2-wide straight shaft from surface down to the queen chamber
    for (let y = nestSy - 2; y <= queensY; y++) {
      this.set(nestX, y, T.AIR);
      this.set(nestX + 1, y, T.AIR);
    }
    // funnel on the surface so foragers find the entrance
    this.set(nestX - 1, nestSy - 1, T.AIR);
    this.set(nestX + 2, nestSy - 1, T.AIR);
    this.set(nestX - 2, nestSy - 2, T.AIR);
    this.set(nestX + 3, nestSy - 2, T.AIR);
    // side gallery for the first workers
    for (let x = nestX - 4; x <= nestX + 5; x++) this.set(x, queensY - 1, T.AIR);
    this.carveDisc(nestX, queensY, 4.2);
    this.addChamber('queen', nestX, queensY, 4);
    this.computeChambersAir();

    return { nestX: nestX * TILE + TILE / 2, nestY: queensY * TILE + TILE / 2, surfaceY: nestSy * TILE };
  }

  carveDisc(cx: number, cy: number, r: number) {
    for (let y = Math.floor(cy - r); y <= cy + r; y++) {
      for (let x = Math.floor(cx - r); x <= cx + r; x++) {
        if (!this.inBounds(x, y)) continue;
        const d = Math.hypot(x - cx, (y - cy) * 1.15);
        if (d <= r) {
          const t = this.get(x, y);
          if (t !== T.SKY && t !== T.STONE) this.set(x, y, T.AIR);
        }
      }
    }
  }

  addChamber(type: ChamberType, cx: number, cy: number, r: number): Chamber {
    const c: Chamber = {
      id: this.nextChamberId++,
      type,
      cx,
      cy,
      r,
      dug: 1,
      air: 1,
      damp: 0,
      heat: 0,
      reserve: 0,
    };
    this.chambers.push(c);
    return c;
  }

  chamberAt(tx: number, ty: number): Chamber | null {
    for (const c of this.chambers) {
      if (Math.hypot(tx - c.cx, (ty - c.cy) * 1.15) <= c.r) return c;
    }
    return null;
  }

  /** ants excavate a tile; returns true when the tile became air */
  dig(tx: number, ty: number, amount: number): boolean {
    if (!this.inBounds(tx, ty)) return false;
    const i = ty * MAP_W + tx;
    const t = this.tiles[i];
    if (t === T.AIR || t === T.SKY || t === T.STONE) return false;
    if (!this.isFrontier(tx, ty)) return false;
    this.digProg[i] += amount * (t === T.CLAY ? 0.55 : t === T.ROOT ? 0.35 : 1);
    if (this.digProg[i] >= HARDNESS[t]) {
      this.tiles[i] = T.AIR;
      this.digProg[i] = 0;
      this.digOrder[i] = 0;
      this.dirtyChunksNear(tx, ty);
      return true;
    }
    return false;
  }

  digOrderSet(tx: number, ty: number, on: boolean) {
    if (!this.inBounds(tx, ty)) return;
    const i = ty * MAP_W + tx;
    const t = this.tiles[i];
    if (t === T.AIR || t === T.SKY || t === T.STONE) {
      this.digOrder[i] = 0;
      return;
    }
    this.digOrder[i] = on ? 1 : 0;
    if (!on) this.digProg[i] = 0;
  }

  canDig(tx: number, ty: number) {
    const t = this.get(tx, ty);
    return t !== T.AIR && t !== T.SKY && t !== T.STONE;
  }

  /** dig-able tile that has an air neighbour (so it is actually reachable) */
  isFrontier(tx: number, ty: number) {
    if (!this.canDig(tx, ty)) return false;
    return (
      this.isPassable(tx + 1, ty) ||
      this.isPassable(tx - 1, ty) ||
      this.isPassable(tx, ty + 1) ||
      this.isPassable(tx, ty - 1) ||
      this.isPassable(tx, ty - 1)
    );
  }

  pheromoneDeposit(tx: number, ty: number, kind: 'food' | 'alarm' | 'dig', amount: number) {
    if (!this.inBounds(tx, ty)) return;
    const i = ty * MAP_W + tx;
    const arr = kind === 'food' ? this.phFood : kind === 'alarm' ? this.phAlarm : this.phDig;
    arr[i] = Math.min(1.6, arr[i] + amount);
  }

  phTick = 0;
  updatePheromones(dt: number) {
    if (++this.phTick % 2 !== 0) return;
    const decayFood = Math.pow(0.985, dt * 60);
    const decayAlarm = Math.pow(0.94, dt * 60);
    const decayDig = Math.pow(0.975, dt * 60);
    const a = this.phFood;
    const b = this.phAlarm;
    const c = this.phDig;
    // sample every tile: 134k cells, do in a strided way to keep it cheap
    for (let i = 0; i < a.length; i++) {
      if (a[i] > 0.001) a[i] *= decayFood;
      if (b[i] > 0.001) b[i] *= decayAlarm;
      if (c[i] > 0.001) c[i] *= decayDig;
    }
  }

  /** BFS distance from fresh-air sources through passable tiles */
  computeAir() {
    const n = MAP_W * MAP_H;
    const dist = this.airDist;
    dist.fill(-1);
    const q = new Int32Array(n);
    let head = 0;
    let tail = 0;
    // sources: passable tiles that touch the sky
    for (let x = 0; x < MAP_W; x++) {
      for (let y = Math.max(0, this.surfaceY[x] - 3); y < Math.min(MAP_H, this.surfaceY[x] + 6); y++) {
        const i = y * MAP_W + x;
        if (PASSABLE[this.tiles[i]]) {
          const above = y > 0 ? this.tiles[i - MAP_W] : T.SKY;
          if (above === T.SKY || y <= this.surfaceY[x]) {
            dist[i] = 0;
            q[tail++] = i;
          }
        }
      }
    }
    const MAXD = 140;
    while (head < tail) {
      const i = q[head++];
      const d = dist[i];
      if (d >= MAXD) continue;
      const x = i % MAP_W;
      const y = (i - x) / MAP_W;
      for (let k = 0; k < 4; k++) {
        const nx = x + (k === 0 ? 1 : k === 1 ? -1 : 0);
        const ny = y + (k === 2 ? 1 : k === 3 ? -1 : 0);
        if (nx < 0 || ny < 0 || nx >= MAP_W || ny >= MAP_H) continue;
        const j = ny * MAP_W + nx;
        if (dist[j] !== -1) continue;
        if (!this.isWalkable(nx, ny)) continue;
        dist[j] = d + 1;
        q[tail++] = j;
      }
    }
    this.computeChambersAir();
  }

  computeChambersAir() {
    for (const c of this.chambers) {
      let best = -1;
      for (let y = Math.floor(c.cy - c.r); y <= c.cy + c.r; y++) {
        for (let x = Math.floor(c.cx - c.r); x <= c.cx + c.r; x++) {
          if (!this.inBounds(x, y)) continue;
          const d = this.airDist[y * MAP_W + x];
          if (d >= 0 && (best < 0 || d < best)) best = d;
        }
      }
      const target = best < 0 ? 0 : clamp(1 - best / 90, 0, 1);
      c.air += (target - c.air) * 0.25;
      const depth = c.cy - this.surfaceY[clamp(Math.round(c.cx), 0, MAP_W - 1)];
      c.heat = clamp(depth / 180, 0, 1) * 0.7 + c.heat * 0.3;
      // damp: deeper + close to water table + surface rain
      const nearWater = clamp(1 - (this.waterTable - c.cy) / 40, 0, 1);
      c.damp += (nearWater * 0.5 - c.damp) * 0.02;
    }
  }

  // ---------------- flow fields ----------------
  fieldCache = new Map<string, { field: Field; stamp: number }>();
  stampCounter = 0;

  /**
   * BFS distances over passable tiles from a set of source tiles.
   * Cached per key, refreshed lazily when older than `maxAge` ms.
   */
  getField(key: string, sources: () => number[], maxAge = 900): Field | null {
    const now = performance.now();
    const hit = this.fieldCache.get(key);
    if (hit && now - hit.stamp < maxAge) return hit.field;
    const src = sources();
    if (!src.length) return null;
    const n = MAP_W * MAP_H;
    const dist = new Float32Array(n);
    dist.fill(-1);
    const q = new Int32Array(20000);
    let head = 0;
    let tail = 0;
    for (const s of src) {
      if (s < 0 || s >= n) continue;
      if (dist[s] === 0) continue;
      if (!PASSABLE[this.tiles[s]] && this.tiles[s] !== T.SKY) continue;
      dist[s] = 0;
      if (tail < q.length) q[tail++] = s;
    }
    while (head < tail) {
      const i = q[head++];
      const d = dist[i];
      if (d > 4000) continue;
      const x = i % MAP_W;
      const y = (i - x) / MAP_W;
      for (let k = 0; k < 4; k++) {
        const nx = x + (k === 0 ? 1 : k === 1 ? -1 : 0);
        const ny = y + (k === 2 ? 1 : k === 3 ? -1 : 0);
        if (nx < 0 || ny < 0 || nx >= MAP_W || ny >= MAP_H) continue;
        const j = ny * MAP_W + nx;
        if (dist[j] !== -1) continue;
        if (!this.isWalkable(nx, ny)) continue;
        dist[j] = d + 1;
        if (tail < q.length) q[tail++] = j;
      }
    }
    const field: Field = { dist, goal: src[0] };
    this.fieldCache.set(key, { field, stamp: now });
    if (this.fieldCache.size > 40) {
      // evict oldest
      let oldestKey = '';
      let oldest = Infinity;
      for (const [k, v] of this.fieldCache) if (v.stamp < oldest) ((oldest = v.stamp), (oldestKey = k));
      if (oldestKey) this.fieldCache.delete(oldestKey);
    }
    return field;
  }

  // ---------------- chunk dirty tracking (for renderer) ----------------
  dirty = new Set<string>();
  chunkSize = 16;
  dirtyChunksNear(tx: number, ty: number) {
    const cs = this.chunkSize;
    const cx = Math.floor(tx / cs);
    const cy = Math.floor(ty / cs);
    for (let y = cy - 1; y <= cy + 1; y++) {
      for (let x = cx - 1; x <= cx + 1; x++) this.dirty.add(x + ',' + y);
    }
  }

  /** nearest passable tile around a point */
  nearestPassable(tx: number, ty: number, radius = 6): { tx: number; ty: number } | null {
    for (let r = 0; r <= radius; r++) {
      for (let dy = -r; dy <= r; dy++) {
        for (let dx = -r; dx <= r; dx++) {
          if (Math.max(Math.abs(dx), Math.abs(dy)) !== r) continue;
          const x = tx + dx;
          const y = ty + dy;
          if (this.isPassable(x, y)) return { tx: x, ty: y };
        }
      }
    }
    return null;
  }

  /** find an entrance: air tile that touches sky, used as vent sources */
  entrances(): { tx: number; ty: number }[] {
    const out: { tx: number; ty: number }[] = [];
    for (let x = 0; x < MAP_W; x++) {
      const s = this.surfaceY[x];
      for (let y = Math.max(0, s - 1); y < Math.min(MAP_H, s + 4); y++) {
        const i = y * MAP_W + x;
        if (this.tiles[i] === T.AIR) {
          const above = y > 0 ? this.tiles[i - MAP_W] : T.SKY;
          if (above === T.SKY) out.push({ tx: x, ty: y });
        }
      }
    }
    return out;
  }
}
