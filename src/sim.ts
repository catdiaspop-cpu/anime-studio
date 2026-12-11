import {
  Ant,
  MUTATIONS,
  type MutationId,
  type AntTask,
  type Caste,
  type Corpse,
  type EggItem,
  type FoodItem,
  type HeroPower,
  PERSONALITIES,
  makeHeroPowers,
  rollGenome,
} from './entities';
import { MAP_H, MAP_W, T, TILE, World, type ChamberType } from './world';
import { TAU, antName, clamp, lerpAngle, mulberry32 } from './util';

export interface SimConfig {
  seed: number;
}

export type Season = 'spring' | 'summer' | 'autumn' | 'winter';

export const SEASON_INFO: Record<Season, { name: string; color: string }> = {
  spring: { name: 'Весна', color: '#8ef58e' },
  summer: { name: 'Лето', color: '#ffe066' },
  autumn: { name: 'Осень', color: '#ffab5e' },
  winter: { name: 'Зима', color: '#a8d8ff' },
};

export interface Stats {
  food: number;
  foodRate: number;
  population: number;
  eggs: number;
  larvae: number;
  deaths: number;
  born: number;
  dugTiles: number;
  day: number;
  season: Season;
  year: number;
  timeOfDay: number;
  nestAir: number;
  danger: number;
  essence: number;
  populationHistory: number[];
  foodHistory: number[];
}

const CASTES: Caste[] = ['digger', 'forager', 'soldier', 'nurse', 'scout'];

export class Sim {
  world: World;
  ants: Ant[] = [];
  food: FoodItem[] = [];
  eggs: EggItem[] = [];
  corpses: Corpse[] = [];
  predators: { x: number; y: number; hp: number; angle: number; kind: number; vx: number; vy: number; cool: number }[] = [];

  queen: Ant;
  queenChamber!: { tx: number; ty: number };

  rnd: () => number;
  rndSeed: number;
  nextId = 1;
  time = 0;
  dayLength = 150;
  yearLength = 4 * 150;

  stats: Stats;
  casteRatio: Record<Caste, number> = {
    digger: 0.26,
    forager: 0.36,
    soldier: 0.14,
    nurse: 0.18,
    scout: 0.06,
    queen: 0,
  };

  /** player-selected dig tiles count */
  digOrders = 0;

  nestPos = { x: 0, y: 0 };
  surfaceY = 0;

  selectedAntId: number | null = null;
  gameSpeed = 1;
  paused = false;

  /** capacity */
  nestCapacity = 60;
  nurseryCapacity = 24;
  storageCapacity = 400;
  barracksCapacity = 10;
  fungusCapacity = 8;

  /** god-mode resources */
  essence = 0;

  /** chronicle of fallen heroes */
  archive: { name: string; caste: string; powers: string[]; dug: number; delivered: number; fights: number; age: number; cause: string }[] = [];
  /** legacy mutations carried between colonies */
  mutations: MutationId[] = [];
  mut = { dig: 1, gather: 1, meta: 1, lay: 1, combat: 1, carry: 1 };
  collapsed = false;
  collapseT = 0;
  ventBonus = 0;
  broodSpeed = 0;

  eventLog: { t: number; text: string; kind: 'info' | 'good' | 'bad' | 'hero' }[] = [];

  /** spatial hash */
  cell = 48;
  grid = new Map<number, Ant[]>();

  toNestField: Float32Array | null = null;
  toSurfaceField: Float32Array | null = null;
  toNestParent: Int32Array | null = null;
  toSurfaceParent: Int32Array | null = null;
  toNestStamp = 0;

  spawnTimer = 0;
  rescueTimer = 0;
  predatorTimer = 40;

  constructor(cfg: SimConfig) {
    this.rnd = mulberry32(cfg.seed);
    this.rndSeed = cfg.seed;
    this.world = new World(cfg.seed);
    const info = this.world.generate();
    this.nestPos = { x: info.nestX, y: info.nestY };
    this.surfaceY = info.surfaceY;
    this.queenChamber = this.world.tileAt(info.nestX, info.nestY);
    this.world.computeAir();

    this.stats = {
      food: 45,
      foodRate: 0,
      population: 0,
      eggs: 0,
      larvae: 0,
      deaths: 0,
      born: 0,
      dugTiles: 0,
      day: 1,
      season: 'spring',
      year: 1,
      timeOfDay: 0.25,
      nestAir: 1,
      danger: 0,
      essence: 0,
      populationHistory: [],
      foodHistory: [],
    };

    // starter colony population
    const qx = info.nestX;
    const qy = info.nestY;
    this.queen = new Ant(this.nextId++, 'queen', qx, qy, rollGenome(this.rnd, 'queen'));
    this.queen.name = 'Матка Первородная';
    this.queen.hero = true;
    this.queen.task = 'queen';
    this.queen.age = 1000;

    for (let i = 0; i < 14; i++) {
      const c: Caste = i < 5 ? 'digger' : i < 9 ? 'forager' : i < 11 ? 'nurse' : 'soldier';
      this.spawnAnt(c, qx, qy);
    }
    this.log('Колония основана. Матка ждёт первых семян.', 'good');
  }

  // ---------------------------------------------------------------- utils
  log(text: string, kind: 'info' | 'good' | 'bad' | 'hero' = 'info') {
    this.eventLog.unshift({ t: this.time, text, kind });
    if (this.eventLog.length > 60) this.eventLog.pop();
  }

  get season(): Season {
    const p = (this.time % this.yearLength) / this.yearLength;
    return p < 0.3 ? 'spring' : p < 0.55 ? 'summer' : p < 0.8 ? 'autumn' : 'winter';
  }

  selectedAnt(): Ant | null {
    if (this.selectedAntId == null) return null;
    return this.ants.find((a) => a.id === this.selectedAntId && a.alive) ?? null;
  }

  passablePx(x: number, y: number) {
    return this.world.isWalkable(Math.floor(x / TILE), Math.floor(y / TILE));
  }

  antAtPx(x: number, y: number, radius = 14): Ant | null {
    let best: Ant | null = null;
    let bd = radius * radius;
    for (const a of this.ants) {
      if (!a.alive) continue;
      const d = (a.x - x) ** 2 + (a.y - y) ** 2;
      if (d < bd) {
        bd = d;
        best = a;
      }
    }
    return best;
  }

  // ---------------------------------------------------------------- spawning
  spawnAnt(caste: Caste, x?: number, y?: number, hero = false): Ant {
    const pos = x != null && y != null ? { x, y } : this.findSpawnPos();
    const a = new Ant(this.nextId++, caste, pos.x, pos.y, rollGenome(this.rnd, caste));
    if (hero) {
      a.hero = true;
      a.name = antName(this.rnd);
      a.personality = PERSONALITIES[Math.floor(this.rnd() * PERSONALITIES.length)];
      a.powers = makeHeroPowers(this.rnd, 1);
      a.genome.lifespan *= 3;
    }
    a.hp = 1;
    a.energy = 1;
    this.ants.push(a);
    return a;
  }

  findSpawnPos(): { x: number; y: number } {
    const q = this.queenChamber;
    const r = 5;
    for (let i = 0; i < 40; i++) {
      const tx = q.tx + Math.round((this.rnd() - 0.5) * r * 2);
      const ty = q.ty + Math.round((this.rnd() - 0.5) * r * 2);
      if (this.world.isPassable(tx, ty)) return { x: tx * TILE + TILE / 2, y: ty * TILE + TILE / 2 };
    }
    return { x: this.nestPos.x, y: this.nestPos.y };
  }

  // ---------------------------------------------------------------- fields
  rebuildToNest() {
    const src: number[] = [];
    for (const c of this.world.chambers) {
      const mul = c.type === 'queen' ? 1 : 0.5;
      void mul;
      for (let y = Math.floor(c.cy - c.r); y <= c.cy + c.r; y++) {
        for (let x = Math.floor(c.cx - c.r); x <= c.cx + c.r; x++) {
          if (!this.world.inBounds(x, y)) continue;
          if (this.world.isPassable(x, y)) src.push(y * MAP_W + x);
        }
      }
    }
    const tree = this.bfsTree(src, 4000);
    this.toNestField = tree.dist;
    this.toNestParent = tree.parent;
    const surf: number[] = [];
    for (let x = 0; x < MAP_W; x++) {
      const sy = this.world.surfaceY[x];
      for (let y = Math.max(0, sy - 2); y < Math.min(MAP_H, sy + 3); y++) {
        if (this.world.isWalkable(x, y)) surf.push(y * MAP_W + x);
      }
    }
    const stree = this.bfsTree(surf, 4000);
    this.toSurfaceField = stree.dist;
    this.toSurfaceParent = stree.parent;
    this.toNestStamp = performance.now();
  }

  bfsTree(src: number[], maxDist = 9999): { dist: Float32Array; parent: Int32Array } {
    const n = MAP_W * MAP_H;
    const d = new Float32Array(n);
    d.fill(-1);
    const parent = new Int32Array(n);
    parent.fill(-1);
    const q = new Int32Array(n);
    let head = 0;
    let tail = 0;
    for (const s of src) {
      if (s < 0 || s >= n) continue;
      if (d[s] === 0) continue;
      d[s] = 0;
      q[tail++] = s;
    }
    while (head < tail) {
      const i = q[head++];
      const dd = d[i];
      if (dd >= maxDist) continue;
      const x = i % MAP_W;
      const y = (i - x) / MAP_W;
      for (let k = 0; k < 4; k++) {
        const nx = x + (k === 0 ? 1 : k === 1 ? -1 : 0);
        const ny = y + (k === 2 ? 1 : k === 3 ? -1 : 0);
        if (nx < 0 || ny < 0 || nx >= MAP_W || ny >= MAP_H) continue;
        const j = ny * MAP_W + nx;
        if (d[j] !== -1) continue;
        if (!this.world.isWalkable(nx, ny)) continue;
        d[j] = dd + 1;
        parent[j] = i;
        q[tail++] = j;
      }
    }
    return { dist: d, parent };
  }

  /** follow the BFS tree toward the surface */
  stepSurface(a: Ant): { tx: number; ty: number } | null {
    const parent = this.toSurfaceParent;
    if (!parent) return null;
    const tx = Math.floor(a.x / TILE);
    const ty = Math.floor(a.y / TILE);
    const i = ty * MAP_W + tx;
    let p = parent[i];
    if (p < 0) {
      for (let dy = -1; dy <= 1; dy++) {
        for (let dx = -1; dx <= 1; dx++) {
          const j = (ty + dy) * MAP_W + (tx + dx);
          if (this.toSurfaceField && this.toSurfaceField[j] >= 0 && parent[j] >= 0) {
            const nx = tx + dx;
            const ny = ty + dy;
            return { tx: nx, ty: ny };
          }
        }
      }
      return null;
    }
    const pxx = p % MAP_W;
    return { tx: pxx, ty: (p - pxx) / MAP_W };
  }

  /** follow the BFS tree toward the nest: always gives a tile one step closer */
  stepNest(px: number, py: number): { x: number; y: number } | null {
    const parent = this.toNestParent;
    if (!parent) return null;
    const tx = Math.floor(px / TILE);
    const ty = Math.floor(py / TILE);
    if (!this.world.inBounds(tx, ty)) return null;
    const i = ty * MAP_W + tx;
    let p = parent[i];
    if (p < 0) {
      const tree = this.toNestField;
      if (!tree) return null;
      for (let dy = -1; dy <= 1; dy++) {
        for (let dx = -1; dx <= 1; dx++) {
          const nx = tx + dx;
          const ny = ty + dy;
          if (!this.world.isWalkable(nx, ny)) continue;
          const j = ny * MAP_W + nx;
          if (tree[j] >= 0 && parent[j] >= 0) return { x: nx * TILE + TILE / 2, y: ny * TILE + TILE / 2 };
        }
      }
      return null;
    }
    const pxx = p % MAP_W;
    const pyy = (p - pxx) / MAP_W;
    return { x: pxx * TILE + TILE / 2, y: pyy * TILE + TILE / 2 };
  }

  nestDistPx(px: number, py: number): number {
    const f = this.toNestField;
    if (!f) return 0;
    const tx = Math.floor(px / TILE);
    const ty = Math.floor(py / TILE);
    const v = f[ty * MAP_W + tx];
    return v < 0 ? 999 : v;
  }

  // ---------------------------------------------------------------- dig brush
  digBrush(wx0: number, wy0: number, wx1: number, wy1: number, radiusTiles = 1, erase = false) {
    const t0 = this.world.tileAt(wx0, wy0);
    const t1 = this.world.tileAt(wx1, wy1);
    const steps = Math.max(Math.abs(t1.tx - t0.tx), Math.abs(t1.ty - t0.ty), 1);
    for (let s = 0; s <= steps; s++) {
      const cx = Math.round(t0.tx + ((t1.tx - t0.tx) * s) / steps);
      const cy = Math.round(t0.ty + ((t1.ty - t0.ty) * s) / steps);
      for (let dy = -radiusTiles; dy <= radiusTiles; dy++) {
        for (let dx = -radiusTiles; dx <= radiusTiles; dx++) {
          if (dx * dx + dy * dy > radiusTiles * radiusTiles + 0.5) continue;
          const tx = cx + dx;
          const ty = cy + dy;
          if (!this.world.canDig(tx, ty)) continue;
          if (erase) {
            this.world.digOrderSet(tx, ty, false);
          } else {
            // only allow digging reachable from existing tunnels
            if (!this.world.isFrontier(tx, ty)) continue;
            this.world.digOrderSet(tx, ty, true);
          }
        }
      }
    }
  }

  clearDigOrders() {
    for (let y = 0; y < MAP_H; y++) {
      for (let x = 0; x < MAP_W; x++) {
        if (this.world.digOrder[y * MAP_W + x]) this.world.digOrderSet(x, y, false);
      }
    }
  }

  /** place a pheromone blob (player tool) */
  mark(kind: 'food' | 'alarm' | 'dig', wx: number, wy: number, radiusPx = 40, strength = 0.9) {
    const t = this.world.tileAt(wx, wy);
    const r = Math.ceil(radiusPx / TILE);
    for (let dy = -r; dy <= r; dy++) {
      for (let dx = -r; dx <= r; dx++) {
        const d = Math.hypot(dx, dy) / r;
        if (d > 1) continue;
        this.world.pheromoneDeposit(t.tx + dx, t.ty + dy, kind, strength * (1 - d));
      }
    }
    if (kind === 'dig') {
      for (let dy = -r; dy <= r; dy++) {
        for (let dx = -r; dx <= r; dx++) {
          if (this.world.canDig(t.tx + dx, t.ty + dy) && this.world.isFrontier(t.tx + dx, t.ty + dy))
            this.world.digOrderSet(t.tx + dx, t.ty + dy, true);
        }
      }
    }
  }

  // ---------------------------------------------------------------- buildings
  buildChamber(type: ChamberType, wx: number, wy: number): boolean {
    const t = this.world.tileAt(wx, wy);
    const costs: Record<ChamberType, number> = {
      queen: 0,
      nursery: 25,
      storage: 20,
      fungus: 35,
      barracks: 30,
      graveyard: 10,
      vent: 12,
    };
    const cost = costs[type];
    if (this.stats.food < cost) {
      this.log(`Не хватает еды на «${type}» (нужно ${cost})`, 'bad');
      return false;
    }
    if (this.world.get(t.tx, t.ty) !== T.AIR) {
      this.log('Камеру можно строить только в выкопанной пустоте', 'bad');
      return false;
    }
    const r = type === 'queen' ? 5 : 3.2;
    this.world.carveDisc(t.tx, t.ty, r);
    const c = this.world.addChamber(type, t.tx, t.ty, r);
    this.stats.food -= cost;
    this.recountCapacity();
    this.log(`Построена камера: ${type}`, 'good');
    return true;
  }

  recountCapacity() {
    let nest = 40;
    let nursery = 0;
    let storage = 300;
    let barracks = 0;
    let fungus = 0;
    for (const c of this.world.chambers) {
      switch (c.type) {
        case 'queen':
          nest += 30;
          break;
        case 'nursery':
          nursery += 26;
          nest += 14;
          break;
        case 'storage':
          storage += 320;
          break;
        case 'barracks':
          barracks += 12;
          nest += 10;
          break;
        case 'fungus':
          fungus += 6;
          break;
        case 'vent':
          nest += 6;
          break;
      }
    }
    this.nestCapacity = nest;
    this.nurseryCapacity = nursery + 6;
    this.storageCapacity = storage;
    this.barracksCapacity = barracks;
    this.fungusCapacity = fungus;
  }

  // ---------------------------------------------------------------- god mode
  promoteToHero(ant: Ant, powers?: HeroPower[]) {
    const cost = 40;
    if (this.stats.food < cost) {
      this.log('Нужно 40 еды, чтобы возвысить муравья', 'bad');
      return false;
    }
    this.stats.food -= cost;
    ant.hero = true;
    if (!ant.name) ant.name = antName(this.rnd);
    ant.powers = powers ?? makeHeroPowers(this.rnd, 1);
    if (!ant.personality) ant.personality = PERSONALITIES[Math.floor(this.rnd() * PERSONALITIES.length)];
    ant.genome.lifespan *= 3;
    ant.genome.size *= 1.25;
    ant.genome.strength *= 1.2;
    ant.hp = 1;
    this.log(`✨ ${ant.name} возвышен(а)! Дар: ${ant.powers.join(', ')}`, 'hero');
    return true;
  }

  setPower(ant: Ant, power: HeroPower, on: boolean) {
    if (on) {
      if (!ant.powers.includes(power)) ant.powers.push(power);
    } else {
      ant.powers = ant.powers.filter((p) => p !== power);
    }
  }

  applyMutation(id: MutationId) {
    if (!this.mutations.includes(id)) this.mutations.push(id);
    switch (id) {
      case 'strongJaws':
        this.mut.dig *= 1.4;
        break;
      case 'lean':
        this.mut.meta *= 0.8;
        break;
      case 'fecund':
        this.mut.lay *= 1.35;
        break;
      case 'carriers':
        this.mut.carry *= 1.5;
        break;
      case 'plague':
        this.mut.combat *= 1.4;
        break;
      case 'deepBreath':
        this.mut.gather *= 1;
        this.ventBonus += 1;
        break;
      case 'swiftBrood':
        this.broodSpeed += 0.5;
        break;
    }
  }

  setPersonality(ant: Ant, text: string) {
    ant.personality = text;
  }

  renameAnt(ant: Ant, name: string) {
    ant.name = name.slice(0, 28);
  }

  // ---------------------------------------------------------------- food
  spawnFoodOnSurface(count = 1) {
    const s = this.season;
    const mult = s === 'winter' ? 0.22 : s === 'autumn' ? 1.4 : s === 'spring' ? 1.15 : 0.95;
    for (let i = 0; i < count; i++) {
      if (this.rnd() > mult) continue;
      const tx = Math.floor(this.rnd() * MAP_W);
      const sy = this.world.surfaceY[tx];
      if (sy <= 1) continue;
      const kindRoll = this.rnd();
      const kind = kindRoll < 0.62 ? 'seed' : kindRoll < 0.86 ? 'leaf' : 'sugar';
      this.food.push({
        id: this.nextId++,
        x: tx * TILE + TILE / 2,
        y: sy * TILE - 5,
        kind,
        value: kind === 'seed' ? 11 : kind === 'leaf' ? 7 : 16,
        taken: 0,
        max: kind === 'seed' ? 3 : 2,
        bob: this.rnd() * TAU,
        vx: 0,
        vy: 0,
        grounded: true,
        rot: this.rnd() * TAU,
      });
    }
  }

  spawnPredator(kind = 0) {
    const tx = Math.floor(this.rnd() * MAP_W * 0.8 + MAP_W * 0.1);
    const sy = this.world.surfaceY[clamp(tx, 0, MAP_W - 1)];
    this.predators.push({
      x: tx * TILE,
      y: (sy - 2) * TILE,
      hp: kind === 1 ? 3 : 1,
      angle: 0,
      kind,
      vx: 0,
      vy: 0,
      cool: 0,
    });
    this.log(kind === 1 ? 'Жук-бомбардир вышел на охоту!' : 'Божья коровка рыщет у входа', 'bad');
  }

  // ---------------------------------------------------------------- update
  updateChambers(dt: number) {
    for (const c of this.world.chambers) {
      if (c.dug >= 1) continue;
      if (!this.world.isPassable(Math.round(c.cx), Math.round(c.cy))) {
        if (this.rnd() < dt * 4) {
          for (let dy = -Math.ceil(c.r); dy <= Math.ceil(c.r); dy++) {
            for (let dx = -Math.ceil(c.r); dx <= Math.ceil(c.r); dx++) {
              if (Math.hypot(dx, dy) > c.r) continue;
              const x = Math.round(c.cx + dx);
              const y = Math.round(c.cy + dy);
              if (this.world.canDig(x, y) && this.world.isFrontier(x, y)) this.world.digOrderSet(x, y, true);
            }
          }
        }
      }
      c.dug = Math.min(1, c.dug + dt * 0.05);
      if (c.dug === 1 && !c.announced) {
        c.announced = true;
        this.log(`Камера готова: ${c.type}`, 'good');
      }
    }
  }

  update(dtRaw: number) {
    if (this.paused) return;
    const dt = dtRaw * this.gameSpeed;
    this.time += dt;

    // seasons / day
    this.stats.timeOfDay = (this.time % this.dayLength) / this.dayLength;
    this.stats.day = Math.floor(this.time / this.dayLength) + 1;
    this.stats.year = Math.floor(this.time / this.yearLength) + 1;
    const season = this.season;
    if (this.stats.season !== season) {
      this.stats.season = season;
      this.log(
        season === 'winter'
          ? '❄ Зима пришла. Поверхности пусты, надежда — на запасы в кладовых.'
          : season === 'spring'
            ? '🌱 Весна. Мир снова полон семян.'
            : season === 'summer'
              ? '☀ Лето. Добыча кипит.'
              : '🍂 Осень. Копите еду, зима близко.',
        season === 'winter' ? 'bad' : 'good',
      );
    }

    // fields refresh
    if (performance.now() - this.toNestStamp > 1200) {
      this.rebuildToNest();
      this.world.computeAir();
    }

    this.buildGrid();

    // food spawn
    this.spawnTimer += dt;
    const targetFood = season === 'winter' ? 22 : 88;
    if (this.spawnTimer > 0.9 && this.food.filter((f) => f.kind !== 'fungus').length < targetFood) {
      this.spawnTimer = 0;
      this.spawnFoodOnSurface(2);
    }

    // predators
    this.predatorTimer -= dt;
    if (this.predatorTimer <= 0) {
      this.predatorTimer = 40 + this.rnd() * 40;
      if (this.stats.population > 18 && season !== 'winter') this.spawnPredator(this.rnd() < 0.25 ? 1 : 0);
    }

    this.updateQueen(dt);
    this.updateEggs(dt);
    this.updateAnts(dt);
    this.updatePredators(dt);
    this.updateFood(dt);
    this.updateCorpses(dt);
    this.world.updatePheromones(dt);
    this.world.computeChambersAir();
    this.updateChambers(dt);
    this.updateStats(dt);
  }

  buildGrid() {
    this.grid.clear();
    for (const a of this.ants) {
      if (!a.alive) continue;
      const k = (((a.x / this.cell) | 0) << 12) ^ ((a.y / this.cell) | 0);
      let arr = this.grid.get(k);
      if (!arr) this.grid.set(k, (arr = []));
      arr.push(a);
    }
  }

  nearbyAnts(x: number, y: number, r: number): Ant[] {
    const out: Ant[] = [];
    const c = this.cell;
    const cx = (x / c) | 0;
    const cy = (y / c) | 0;
    const rr = Math.ceil(r / c);
    for (let dy = -rr; dy <= rr; dy++) {
      for (let dx = -rr; dx <= rr; dx++) {
        const arr = this.grid.get(((cx + dx) << 12) ^ (cy + dy));
        if (!arr) continue;
        for (const a of arr) {
          if (!a.alive) continue;
          if ((a.x - x) ** 2 + (a.y - y) ** 2 <= r * r) out.push(a);
        }
      }
    }
    return out;
  }

  updateQueen(dt: number) {
    const q = this.queen;
    q.age += dt;
    q.phase += dt * 1.2;
    // lay eggs
    const pop = this.ants.filter((a) => a.alive).length;
    const nestBonus = 1 + this.world.chambers.filter((c) => c.type === 'nursery').length * 0.55;
    const airFactor = clamp((this.world.chambers.find((c) => c.type === 'queen')?.air ?? 1) + this.ventBonus * 0.08, 0.25, 1.3);
    const winterFactor = this.season === 'winter' ? 0.25 : 1;
    const layRate = 1.15 * nestBonus * airFactor * winterFactor * clamp(this.stats.food / 30, 0.15, 1.5) * this.mut.lay;
    if (pop < this.nestCapacity && this.eggs.length < this.nurseryCapacity && this.stats.food > 10) {
      if (this.rnd() < layRate * dt) {
        const roll = this.rnd();
        let acc = 0;
        let caste: Caste = 'digger';
        for (const c of CASTES) {
          acc += this.casteRatio[c];
          if (roll <= acc) {
            caste = c;
            break;
          }
        }
        const pos = this.findSpawnPos();
        this.eggs.push({
          id: this.nextId++,
          x: pos.x,
          y: pos.y,
          caste,
          age: 0,
          hatch: 13 + this.rnd() * 7,
          parentHero: null,
        });
        this.stats.food -= 0.45;
      }
    }
    // rescue: a nearly dead colony gets a chance
    if (pop <= 3) {
      this.rescueTimer += dt;
      if (this.rescueTimer > (this.stats.food < 3 ? 9 : 22)) {
        this.rescueTimer = 0;
        this.stats.food += 12;
        const pos = this.findSpawnPos();
        this.eggs.push({
          id: this.nextId++,
          x: pos.x,
          y: pos.y,
          caste: this.rnd() < 0.6 ? 'forager' : 'digger',
          age: 0,
          hatch: 8,
          parentHero: null,
        });
        // drop some food on the surface near the entrance
        const ex = Math.round(this.nestPos.x / TILE);
        const ey = this.world.surfaceY[clamp(ex, 0, MAP_W - 1)];
        for (let i = 0; i < 4; i++) {
          this.food.push({
            id: this.nextId++,
            x: (ex + (this.rnd() - 0.5) * 10) * TILE,
            y: (ey - 1) * TILE,
            kind: 'seed',
            value: 11,
            taken: 0,
            max: 3,
            bob: 0,
            vx: 0,
            vy: 0,
            grounded: true,
            rot: 0,
          });
        }
        this.log('Матка в отчаянии: отложила яйцо и ждёт помощи...', 'bad');
      }
    } else this.rescueTimer = 0;
    q.hp = 1;
  }

  updateEggs(dt: number) {
    for (let i = this.eggs.length - 1; i >= 0; i--) {
      const e = this.eggs[i];
      e.age += dt;
      if (e.age >= e.hatch) {
        const a = this.spawnAnt(e.caste, e.x, e.y, false);
        if (e.parentHero) {
          a.hero = true;
          a.name = e.parentHero;
        }
        this.eggs.splice(i, 1);
        this.stats.born++;
        if (this.stats.born % 25 === 0) this.log(`Рой растёт: ${this.ants.filter((x) => x.alive).length} муравьёв`, 'good');
      }
    }
  }

  updateAnts(dt: number) {
    const ants = this.ants;
    for (let i = 0; i < ants.length; i++) {
      const a = ants[i];
      if (!a.alive) continue;
      a.age += dt;
      a.phase += dt * (6 + a.gait * 10);
      a.aura = Math.max(0, a.aura - dt * 0.6);

      // aging
      if (!a.hero && a.age > a.genome.lifespan && a.caste !== 'queen') {
        this.killAnt(a, 'age');
        continue;
      }
      if (a.caste === 'queen') continue;

      const thinkEvery = 0.22;
      const thinkPhase = ((a.id * 0.137) % thinkEvery) / thinkEvery;
      const think = this.time / thinkEvery + thinkPhase;
      const shouldThink = Math.floor(think) !== Math.floor((this.time - dt) / thinkEvery + thinkPhase);

      a.px = a.x;
      a.py = a.y;
      a.pa = a.angle;

      // movement target resolution
      let tx = a.targetTx * TILE + TILE / 2;
      let ty = a.targetTy * TILE + TILE / 2;
      let hasTarget = a.targetTx >= 0;

      if (shouldThink) {
        this.think(a, dt);
        tx = a.targetTx * TILE + TILE / 2;
        ty = a.targetTy * TILE + TILE / 2;
        hasTarget = a.targetTx >= 0;
      }

      let speed = a.speed;
      if (a.powers.includes('swift')) speed *= 1.6;
      if (a.carrying > 0) speed *= 0.82;
      if (a.task === 'nurse' || a.task === 'queen') speed *= 0.8;
      if (this.season === 'winter') speed *= 0.85;

      if (hasTarget) {
        this.steerTo(a, tx, ty, dt, speed);
        const d = Math.hypot(tx - a.x, ty - a.y);
        const reach = TILE * 0.9 + 3;
        if (d < reach) {
          this.arrive(a);
        }
      } else {
        // wander
        a.wander += (this.rnd() - 0.5) * 3 * dt * 10;
        const sp = speed * 0.55;
        const nx = a.x + Math.cos(a.wander) * sp * dt;
        const ny = a.y + Math.sin(a.wander) * sp * dt;
        if (this.passablePx(nx, ny)) {
          a.angle = lerpAngle(a.angle, a.wander, 1 - Math.pow(0.001, dt));
          a.x = nx;
          a.y = ny;
          a.gait = Math.min(1, a.gait + dt * 3);
        } else {
          a.wander += 1.7 + this.rnd();
          a.gait = Math.max(0, a.gait - dt * 4);
        }
      }

      // pheromone deposit while hauling
      if (a.carrying > 0) {
        const ptx = Math.floor(a.x / TILE);
        const pty = Math.floor(a.y / TILE);
        const amt = a.powers.includes('beacon') ? 0.16 : 0.075;
        this.world.pheromoneDeposit(ptx, pty, 'food', amt);
      }
      if (a.task === 'dig' && a.digT > 0) {
        this.world.pheromoneDeposit(Math.floor(a.x / TILE), Math.floor(a.y / TILE), 'dig', 0.02);
      }
    }

    // cleanup dead
    if (ants.length > 0 && ants.some((a) => !a.alive)) {
      this.ants = ants.filter((a) => a.alive);
    }
  }

  steerTo(a: Ant, tx: number, ty: number, dt: number, speed: number) {
    const wanted = Math.atan2(ty - a.y, tx - a.x);
    a.angle = lerpAngle(a.angle, wanted, 1 - Math.pow(0.0005, dt));
    const step = speed * dt;
    let moved = false;
    const tries = [0, 0.45, -0.45, 0.95, -0.95, 1.5, -1.5, 2.2, -2.2];
    for (const off of tries) {
      const ang = a.angle + off;
      const nx = a.x + Math.cos(ang) * step;
      const ny = a.y + Math.sin(ang) * step;
      if (this.passablePx(nx, ny)) {
        a.x = nx;
        a.y = ny;
        moved = true;
        if (off !== 0) a.angle = ang;
        break;
      }
    }
    if (moved) {
      a.gait = Math.min(1, a.gait + dt * 4);
      a.stuckT = Math.max(0, a.stuckT - dt);
    } else {
      a.gait = Math.max(0, a.gait - dt * 5);
      a.stuckT += dt;
      if (a.stuckT > 0.7) {
        a.stuckT = 0;
        a.targetTx = -1;
        a.targetTy = -1;
        a.wander = a.angle + Math.PI * (0.5 + this.rnd());
        a.task = 'idle';
      }
    }
    a.x = clamp(a.x, TILE, (MAP_W - 1) * TILE);
    a.y = clamp(a.y, TILE, (MAP_H - 1) * TILE);
  }

  /** pick a new goal */
  think(a: Ant, dt: number) {
    void dt;
    const hero = a.hero;
    const sight = 13 + (a.powers.includes('scoutEye') ? 14 : 0) + a.genome.social * 5;

    // ---- carrying: head home following the distance field
    if (a.carrying > 0) {
      const d = this.nestDistPx(a.x, a.y);
      if (d <= 3) {
        this.deposit(a);
        return;
      }
      // watchdog: stuck on the way home -> hand the load over to the nearest chamber
      if (d < a.bestNestDist - 0.5) {
        a.bestNestDist = d;
        a.noProgressT = 0;
      } else {
        a.noProgressT += 0.22;
      }
      const step = this.stepNest(a.x, a.y);
      if (step) {
        const t = this.world.tileAt(step.x, step.y);
        a.targetTx = t.tx;
        a.targetTy = t.ty;
        a.task = 'return';
        return;
      }
      a.targetTx = -1;
      a.targetTy = -1;
      return;
    }
    a.bestNestDist = 1e9;
    a.noProgressT = 0;

    // ---- diggers: work the player's orders
    if (a.caste === 'digger' || hero) {
      const keep = this.world.canDig(a.targetTx, a.targetTy) && this.world.digOrder[a.targetTy * MAP_W + a.targetTx];
      if (!keep) {
        const t = this.findDigTarget(a, a.caste === 'digger' ? 20 : 12);
        if (t) {
          a.targetTx = t.tx;
          a.targetTy = t.ty;
          a.task = 'dig';
          return;
        }
      } else if (a.task !== 'dig') {
        a.task = 'dig';
        return;
      }
    }

    // ---- foragers / scouts: food, pheromones, exploration
    const wantsFood =
      a.caste === 'forager' || a.caste === 'scout' || hero || (a.caste === 'soldier' && this.rnd() < 0.25);
    if (wantsFood) {
      let f = a.targetItemId > 0 ? this.food.find((f) => f.id === a.targetItemId && f.taken < f.max) : undefined;
      if (!f) f = this.nearestFood(a.x, a.y, sight * TILE) ?? undefined;
      if (f) {
        a.targetItemId = f.id;
        a.targetTx = Math.floor(f.x / TILE);
        a.targetTy = Math.floor(f.y / TILE);
        a.mem.lastFoodX = f.x;
        a.mem.lastFoodY = f.y;
        a.task = 'haul';
        return;
      }
      // follow a food trail upward
      const up = this.stepPheromoneUp(a);
      if (up) {
        a.targetTx = up.tx;
        a.targetTy = up.ty;
        a.task = a.caste === 'scout' ? 'scout' : 'haul';
        return;
      }
      const up2 = this.stepSurface(a);
      if (up2) {
        a.targetTx = up2.tx;
        a.targetTy = up2.ty;
        a.task = a.caste === 'scout' ? 'scout' : 'haul';
        return;
      }
    }

    // ---- nurses: keep the brood fed, hover in the nursery
    if (a.caste === 'nurse') {
      if (this.eggs.length && this.stats.food > 2) {
        const e = this.eggs[0];
        const t = this.world.tileAt(e.x, e.y);
        if (this.rnd() < 0.6) {
          a.targetTx = t.tx;
          a.targetTy = t.ty;
          a.task = 'nurse';
          return;
        }
      }
      const c =
        this.world.chambers.find((c) => c.type === 'nursery') ?? this.world.chambers.find((c) => c.type === 'queen');
      if (c) {
        const ang = this.rnd() * TAU;
        const rr = this.rnd() * c.r;
        a.targetTx = Math.round(c.cx + Math.cos(ang) * rr);
        a.targetTy = Math.round(c.cy + Math.sin(ang) * rr);
        a.task = 'nurse';
        return;
      }
    }

    // ---- soldiers: hunt, otherwise guard the entrance
    if (a.caste === 'soldier' || hero) {
      const p = this.nearestPredator(a.x, a.y, a.caste === 'soldier' ? 520 : 300);
      if (p) {
        a.targetTx = Math.floor(p.x / TILE);
        a.targetTy = Math.floor(p.y / TILE);
        a.task = 'fight';
        return;
      }
      if (a.caste === 'soldier' && this.rnd() < 0.55) {
        const near = this.nearestEntrance(a.x, a.y);
        if (near) {
          a.targetTx = near.tx;
          a.targetTy = near.ty;
          a.task = 'patrol';
          return;
        }
      }
    }

    // ---- anyone close by fights
    const pred = this.nearestPredator(a.x, a.y, a.caste === 'soldier' ? 520 : 110);
    if (pred) {
      a.targetTx = Math.floor(pred.x / TILE);
      a.targetTy = Math.floor(pred.y / TILE);
      a.task = 'fight';
      return;
    }

    // ---- otherwise: take a rest near the nest, occasionally drift out
    if (this.rnd() < 0.35) {
      const c = this.world.chambers[Math.floor(this.rnd() * this.world.chambers.length)];
      if (c) {
        const ang = this.rnd() * TAU;
        const rr = this.rnd() * c.r * 1.4;
        a.targetTx = Math.round(c.cx + Math.cos(ang) * rr);
        a.targetTy = Math.round(c.cy + Math.sin(ang) * rr);
        a.task = 'idle';
        return;
      }
    }
    a.task = 'idle';
    a.targetTx = -1;
    a.targetTy = -1;
    a.idleT += 0.22;
  }

  arrive(a: Ant) {
    // ---- dig
    if (a.task === 'dig') {
      const tx = a.targetTx;
      const ty = a.targetTy;
      if (this.world.canDig(tx, ty) && this.world.digOrder[ty * MAP_W + tx] && this.world.isFrontier(tx, ty)) {
        const power = (a.powers.includes('tunneler') ? 3.4 : 1.35) * a.genome.strength * this.mut.dig;
        const done = this.world.dig(tx, ty, power);
        a.digT = 0.3;
        if (done) {
          this.stats.dugTiles++;
          a.digTiles++;
          this.world.digOrderSet(tx, ty, false);
          a.aura = 0.5;
          // auto-extend the tunnel one tile deeper/forward so digging keeps flowing
          this.autoExtend(tx, ty);
          if (this.rnd() < 0.014) {
            this.food.push({
              id: this.nextId++,
              x: tx * TILE + TILE / 2,
              y: ty * TILE + TILE / 2,
              kind: 'fungus',
              value: 5,
              taken: 0,
              max: 1,
              bob: 0,
              vx: 0,
              vy: 0,
              grounded: true,
              rot: 0,
            });
          }
        }
        return;
      }
      a.targetTx = -1;
      a.targetTy = -1;
      return;
    }

    // ---- pick up food
    if (a.task === 'haul') {
      const f = this.food.find(
        (f) => Math.abs(f.x - a.x) < TILE * 1.4 && Math.abs(f.y - a.y) < TILE * 1.4 && f.taken < f.max,
      );
      if (f) {
        const amount = Math.min(1, f.max - f.taken) * this.mut.gather;
        f.taken += amount;
        a.carrying = f.value * amount * this.mut.carry;
        a.carryKind = f.kind === 'corpse' ? 'corpse' : f.kind === 'fungus' ? 'leaf' : (f.kind as any);
        a.targetItemId = -1;
        if (f.taken >= f.max) this.food = this.food.filter((x) => x !== f);
        a.energy = Math.min(1, a.energy + 0.2);
      } else {
        a.targetItemId = -1;
      }
      a.targetTx = -1;
      a.targetTy = -1;
      return;
    }

    // ---- fight
    if (a.task === 'fight') {
      const p = this.nearestPredator(a.x, a.y, 42);
      if (p && p.hp > 0) {
        const dmg = (a.powers.includes('warden') ? 0.4 : 0.18) * a.genome.strength * this.mut.combat;
        p.hp -= dmg;
        a.fights++;
        a.aura = 0.4;
        if (p.hp <= 0) this.killPredator(p);
      }
      a.targetTx = -1;
      a.targetTy = -1;
      return;
    }

    // ---- nurse: feed the brood
    if (a.task === 'nurse') {
      const e = this.eggs.find((e) => Math.hypot(e.x - a.x, e.y - a.y) < TILE * 2.2);
      if (e && this.stats.food > 12 && e.age < e.hatch) {
        e.age += 0.28 + this.broodSpeed * 0.2;
        this.stats.food -= 0.05;
        a.meals++;
      }
    }
    a.targetTx = -1;
    a.targetTy = -1;
  }

  /** after a tile is cleared, keep one neighbouring ordered frontier tile going */
  autoExtend(tx: number, ty: number) {
    const cands = [
      [tx, ty + 1],
      [tx + 1, ty],
      [tx - 1, ty],
      [tx, ty - 1],
    ];
    for (const [x, y] of cands) {
      if (this.world.canDig(x, y) && this.world.isFrontier(x, y) && !this.world.digOrder[y * MAP_W + x]) {
        // only extend if it continues an existing ordered corridor
        const neighboursOr = [
          [x + 1, y],
          [x - 1, y],
          [x, y + 1],
          [x, y - 1],
        ].filter(([nx, ny]) => this.world.inBounds(nx, ny) && this.world.digOrder[ny * MAP_W + nx]);
        if (neighboursOr.length >= 1 && this.rnd() < 0.5) this.world.digOrderSet(x, y, true);
      }
    }
  }

  deposit(a: Ant) {
    const val = a.carrying;
    this.stats.food = Math.min(this.storageCapacity, this.stats.food + val);
    a.bestNestDist = 1e9;
    a.noProgressT = 0;
    a.carrying = 0;
    a.carryKind = null;
    a.energy = 1;
    a.aura = 0.6;
    a.task = 'idle';
    a.targetTx = -1;
    a.targetTy = -1;
    a.meals++;
    a.delivered += val;
    if (a.hero) a.aura = 1;
  }

  findDigTarget(a: Ant, radiusTiles: number): { tx: number; ty: number } | null {
    const ctx = Math.floor(a.x / TILE);
    const cty = Math.floor(a.y / TILE);
    let best: { tx: number; ty: number } | null = null;
    let bestScore = Infinity;
    for (let dy = -radiusTiles; dy <= radiusTiles; dy++) {
      for (let dx = -radiusTiles; dx <= radiusTiles; dx++) {
        const tx = ctx + dx;
        const ty = cty + dy;
        if (!this.world.inBounds(tx, ty)) continue;
        if (!this.world.digOrder[ty * MAP_W + tx]) continue;
        if (!this.world.canDig(tx, ty)) continue;
        const d = Math.hypot(dx, dy);
        if (d > radiusTiles) continue;
        const score = d + (a.caste === 'digger' ? 0 : 4);
        if (score < bestScore) {
          bestScore = score;
          best = { tx, ty };
        }
      }
    }
    return best;
  }

  nearestFood(x: number, y: number, radiusPx: number): FoodItem | null {
    let best: FoodItem | null = null;
    let bd = radiusPx * radiusPx;
    for (const f of this.food) {
      if (f.taken >= f.max) continue;
      const d = (f.x - x) ** 2 + (f.y - y) ** 2;
      if (d < bd) {
        bd = d;
        best = f;
      }
    }
    return best;
  }

  nearestPredator(x: number, y: number, radiusPx: number) {
    let best: any = null;
    let bd = radiusPx * radiusPx;
    for (const p of this.predators) {
      if (p.hp <= 0) continue;
      const d = (p.x - x) ** 2 + (p.y - y) ** 2;
      if (d < bd) {
        bd = d;
        best = p;
      }
    }
    return best;
  }

  nearestEntrance(x: number, y: number): { tx: number; ty: number } | null {
    const tx = Math.floor(x / TILE);
    const sy = this.world.surfaceY[clamp(tx, 0, MAP_W - 1)];
    for (let r = 0; r < 6; r++) {
      for (const dx of [r, -r]) {
        const nx = tx + dx;
        if (nx < 0 || nx >= MAP_W) continue;
        const s = this.world.surfaceY[nx];
        for (let yy = s - 1; yy < s + 3; yy++) {
          if (this.world.isPassable(nx, yy)) return { tx: nx, ty: yy };
        }
        void sy;
      }
    }
    return { tx, ty: sy };
  }

  stepPheromoneUp(a: Ant): { tx: number; ty: number } | null {
    const tx = Math.floor(a.x / TILE);
    const ty = Math.floor(a.y / TILE);
    let best = this.world.phFood[ty * MAP_W + tx];
    let bx = -1;
    let by = -1;
    for (let dy = -3; dy <= 3; dy++) {
      for (let dx = -3; dx <= 3; dx++) {
        if (!dx && !dy) continue;
        const nx = tx + dx;
        const ny = ty + dy;
        if (!this.world.inBounds(nx, ny)) continue;
        if (!this.world.isWalkable(nx, ny)) continue;
        const v = this.world.phFood[ny * MAP_W + nx];
        if (v > best + 0.02) {
          best = v;
          bx = nx;
          by = ny;
        }
      }
    }
    if (bx < 0) return null;
    return { tx: bx, ty: by };
  }

  stepUp(a: Ant): { tx: number; ty: number } | null {
    const tx = Math.floor(a.x / TILE);
    const ty = Math.floor(a.y / TILE);
    for (let r = 1; r <= 3; r++) {
      const cand = [
        { tx: tx, ty: ty - r },
        { tx: tx + (this.rnd() < 0.5 ? 1 : -1), ty: ty - r },
        { tx: tx + (this.rnd() < 0.5 ? 2 : -2), ty: ty - r },
      ];
      for (const c of cand) {
        if (this.world.isPassable(c.tx, c.ty)) return c;
      }
    }
    return null;
  }

  updatePredators(dt: number) {
    for (const p of this.predators) {
      if (p.hp <= 0) continue;
      p.cool -= dt;
      // find nearest ant
      let best: Ant | null = null;
      let bd = 220 * 220;
      for (const a of this.ants) {
        if (!a.alive) continue;
        // bugs stay near the surface: they only chase what they can see
        const atx = Math.floor(a.x / TILE);
        const aty = Math.floor(a.y / TILE);
        const surf = this.world.surfaceY[clamp(atx, 0, MAP_W - 1)];
        if (aty > surf + 7) continue;
        const d = (a.x - p.x) ** 2 + (a.y - p.y) ** 2;
        if (d < bd) {
          bd = d;
          best = a;
        }
      }
      const sp = p.kind === 1 ? 26 : 30;
      if (best) {
        const ang = Math.atan2(best.y - p.y, best.x - p.x);
        p.angle = lerpAngle(p.angle, ang, 1 - Math.pow(0.001, dt));
        const nx = p.x + Math.cos(p.angle) * sp * dt;
        const ny = p.y + Math.sin(p.angle) * sp * dt;
        if (nx > 0 && ny > 0 && nx < MAP_W * TILE && ny < MAP_H * TILE) {
          p.x = nx;
          p.y = ny;
        }
        if (bd < 14 * 14 && p.cool <= 0) {
          p.cool = 1.1;
          best.hp -= p.kind === 1 ? 0.5 : 0.34;
          best.aura = 1;
          if (best.hp <= 0) this.killAnt(best, 'predator');
          else {
            this.world.pheromoneDeposit(Math.floor(best.x / TILE), Math.floor(best.y / TILE), 'alarm', 1);
            this.stats.danger = Math.min(1, this.stats.danger + 0.07);
          }
        }
      } else {
        // patrol the surface
        p.x += Math.sin(this.time * 0.7 + p.y) * 14 * dt;
        const ptx = clamp(Math.floor(p.x / TILE), 0, MAP_W - 1);
        const targetY = (this.world.surfaceY[ptx] - 2) * TILE;
        p.y += (targetY - p.y) * Math.min(1, dt * 1.2);
      }
      // keep them out of deep soil (fall back to the surface)
      const ptx2 = clamp(Math.floor(p.x / TILE), 0, MAP_W - 1);
      const maxY = (this.world.surfaceY[ptx2] + 6) * TILE;
      if (p.y > maxY) p.y = maxY;
    }
    if (this.predators.some((p) => p.hp <= 0)) this.predators = this.predators.filter((p) => p.hp > 0);
  }

  killPredator(p: any) {
    p.hp = 0;
    this.stats.essence += 3;
    this.stats.danger = Math.max(0, this.stats.danger - 0.2);
    this.corpses.push({ x: p.x, y: p.y, life: 60, kind: 'predator', angle: p.angle });
    this.log('Врага одолели! Рой отбил атаку.', 'good');
  }

  killAnt(a: Ant, reason: 'age' | 'predator' | 'starve') {
    if (!a.alive) return;
    a.alive = false;
    this.stats.deaths++;
    if (a.caste !== 'queen') {
      this.corpses.push({ x: a.x, y: a.y, life: 45, kind: 'ant', angle: a.angle });
    }
    if (a.hero) {
      this.log(`☠ ${a.name || 'Герой'} погиб${reason === 'age' ? ' от старости' : reason === 'starve' ? ' от голода' : ' в бою'}. Муравейник помнит.`, 'bad');
      this.stats.essence += 5;
      this.archive.unshift({
        name: a.name || 'Безымянный',
        caste: a.caste,
        powers: a.powers.slice(),
        dug: a.digTiles,
        delivered: Math.round(a.delivered),
        fights: a.fights,
        age: Math.round(a.age),
        cause: reason,
      });
      if (this.archive.length > 40) this.archive.pop();
    }
    if (this.selectedAntId === a.id) this.selectedAntId = null;
  }

  updateFood(dt: number) {
    void dt;
    // surface items gently bob
    for (const f of this.food) {
      f.bob += dt * 2;
      if (f.kind === 'fungus' && this.rnd() < 0.0004) f.value = Math.min(12, f.value + 0.2);
    }
  }

  updateCorpses(dt: number) {
    for (const c of this.corpses) c.life -= dt;
    if (this.corpses.some((c) => c.life <= 0)) this.corpses = this.corpses.filter((c) => c.life > 0);
  }

  updateStats(dt: number) {
    const alive = this.ants.filter((a) => a.alive);
    this.stats.population = alive.length;
    this.stats.eggs = this.eggs.length;
    this.stats.larvae = this.eggs.filter((e) => e.age > e.hatch * 0.5).length;

    // consumption
    let consumption = 0;
    for (const a of alive) consumption += 0.0016 * a.genome.metabolism * (a.caste === 'queen' ? 0.5 : 1) * this.mut.meta;
    consumption += this.eggs.length * 0.0014;
    const before = this.stats.food;
    this.stats.food = Math.max(0, this.stats.food - consumption * dt * 4);
    this.stats.foodRate = (this.stats.food - before) / Math.max(dt, 1e-4);

    // starvation
    if (this.stats.food <= 0.001) {
      for (const a of alive) {
        if (a.caste === 'queen') continue;
        if (this.rnd() < dt * 0.0025) this.killAnt(a, 'starve');
      }
      this.stats.danger = Math.min(1, this.stats.danger + dt * 0.05);
    } else {
      this.stats.danger = Math.max(0, this.stats.danger - dt * 0.02);
    }

    const workers = alive.filter((a) => a.caste !== 'queen').length;
    if (workers === 0) {
      this.collapseT += dt;
      if (this.collapseT > 40 && !this.collapsed) {
        this.collapsed = true;
        this.log('Колония погибла. Осталась только матка...', 'bad');
      }
    } else {
      this.collapseT = 0;
    }

    const qc = this.world.chambers.find((c) => c.type === 'queen');
    const targetAir = qc ? qc.air : 1;
    this.stats.nestAir += (clamp(targetAir, 0, 1.2) - this.stats.nestAir) * dt * 0.6;

    // vents suffocate-less: deeper chambers need vents
    const deep = this.world.chambers.filter((c) => c.cy - this.world.surfaceY[clamp(Math.round(c.cx), 0, MAP_W - 1)] > 30);
    if (deep.length && this.stats.nestAir < 0.45) {
      if (this.rnd() < dt * 0.05) {
        this.log('Душно в глубоких камерах — копайте вентиляционные шахты!', 'bad');
      }
    }

    // history
    if (Math.floor(this.time / 6) !== Math.floor((this.time - dt) / 6)) {
      this.stats.populationHistory.push(this.stats.population);
      this.stats.foodHistory.push(this.stats.food);
      if (this.stats.populationHistory.length > 120) this.stats.populationHistory.shift();
      if (this.stats.foodHistory.length > 120) this.stats.foodHistory.shift();
    }
  }
}
