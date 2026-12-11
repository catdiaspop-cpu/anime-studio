import { clamp, TAU, lerp } from './util';
import type { World } from './world';

export type Caste = 'digger' | 'forager' | 'soldier' | 'nurse' | 'scout' | 'queen';

export interface Genome {
  speed: number; // 0.6 .. 1.6
  strength: number; // dig power & carry
  size: number; // body scale
  bravery: number; // 0..1
  social: number; // follows pheromones
  metabolism: number;
  lifespan: number; // seconds
}

export function rollGenome(rnd: () => number, caste: Caste): Genome {
  const jitter = (base: number, spread: number) => base + (rnd() - 0.5) * spread;
  switch (caste) {
    case 'digger':
      return {
        speed: jitter(0.92, 0.22),
        strength: jitter(1.35, 0.4),
        size: jitter(0.95, 0.15),
        bravery: jitter(0.4, 0.3),
        social: jitter(0.5, 0.3),
        metabolism: jitter(1.0, 0.2),
        lifespan: jitter(240, 60),
      };
    case 'forager':
      return {
        speed: jitter(1.2, 0.2),
        strength: jitter(1.0, 0.25),
        size: jitter(0.9, 0.12),
        bravery: jitter(0.35, 0.25),
        social: jitter(0.85, 0.2),
        metabolism: jitter(1.1, 0.2),
        lifespan: jitter(200, 60),
      };
    case 'soldier':
      return {
        speed: jitter(1.05, 0.2),
        strength: jitter(1.2, 0.3),
        size: jitter(1.45, 0.25),
        bravery: jitter(0.92, 0.15),
        social: jitter(0.4, 0.2),
        metabolism: jitter(1.25, 0.2),
        lifespan: jitter(300, 60),
      };
    case 'nurse':
      return {
        speed: jitter(0.8, 0.2),
        strength: jitter(0.75, 0.2),
        size: jitter(0.82, 0.12),
        bravery: jitter(0.2, 0.2),
        social: jitter(0.6, 0.2),
        metabolism: jitter(0.85, 0.15),
        lifespan: jitter(260, 60),
      };
    case 'scout':
      return {
        speed: jitter(1.5, 0.2),
        strength: jitter(0.8, 0.2),
        size: jitter(0.86, 0.1),
        bravery: jitter(0.65, 0.25),
        social: jitter(0.25, 0.2),
        metabolism: jitter(1.2, 0.2),
        lifespan: jitter(180, 50),
      };
    default:
      return {
        speed: 0.5,
        strength: 3,
        size: 3.2,
        bravery: 1,
        social: 0.2,
        metabolism: 0.6,
        lifespan: 1e9,
      };
  }
}

export type AntTask = 'idle' | 'dig' | 'haul' | 'return' | 'fight' | 'nurse' | 'queen' | 'scout' | 'patrol';

export interface Memory {
  lastFoodX: number;
  lastFoodY: number;
}

export class Ant {
  id: number;
  caste: Caste;
  name = '';
  hero = false;
  powers: string[] = [];
  personality = '';
  genome: Genome;

  x: number;
  y: number;
  angle = 0;
  vx = 0;
  vy = 0;
  /** leg animation phase */
  phase = 0;
  px = 0;
  py = 0;
  pa = 0;
  /** walking animation strength 0..1 */
  gait = 0;

  task: AntTask = 'idle';
  targetTx = -1;
  targetTy = -1;
  carrying = 0;
  carryKind: 'seed' | 'leaf' | 'corpse' | 'soil' | null = null;

  hp = 1;
  energy = 1;
  age = 0;
  alive = true;
  selected = false;

  /** for pheromone following */
  wander = Math.random() * TAU;
  stuckT = 0;
  idleT = 0;
  digT = 0;
  mem: Memory = { lastFoodX: 0, lastFoodY: 0 };
  aura = 0;
  targetItemId = -1;
  /** remembered route home: list of tile centres, last = nest */
  path: { x: number; y: number }[] = [];
  pathT = 0;
  bestNestDist = 1e9;
  noProgressT = 0;
  digTiles = 0;
  meals = 0;
  fights = 0;
  delivered = 0;

  constructor(id: number, caste: Caste, x: number, y: number, genome: Genome) {
    this.id = id;
    this.caste = caste;
    this.x = x;
    this.y = y;
    this.genome = genome;
    this.angle = Math.random() * TAU;
  }

  get speed() {
    return 26 * this.genome.speed;
  }
}

export type HeroPower =
  | 'swift'
  | 'tunneler'
  | 'warden'
  | 'beacon'
  | 'healer'
  | 'giant'
  | 'venom'
  | 'scoutEye';

export const POWER_INFO: Record<HeroPower, { name: string; desc: string; color: string }> = {
  swift: { name: 'Ветер в Лапах', desc: '+60% скорость, не устаёт', color: '#7ce0ff' },
  tunneler: { name: 'Камнегрыз', desc: 'копает втрое быстрее, грызёт даже камень', color: '#ffb347' },
  warden: { name: 'Страж', desc: 'в бою бьёт вдвое сильнее и пугает врагов', color: '#ff6b6b' },
  beacon: { name: 'Маяк', desc: 'вокруг него не гаснут феромонные тропы', color: '#ffe066' },
  healer: { name: 'Живица', desc: 'лечит раненых рядом', color: '#8ef58e' },
  giant: { name: 'Гигант', desc: '+70% размер и здоровье', color: '#c792ea' },
  venom: { name: 'Жало', desc: 'яд: враги умирают быстрее', color: '#9dff6b' },
  scoutEye: { name: 'Дальний Ус', desc: 'видит еду вдвое дальше остальных', color: '#ff9ff3' },
};

export interface FoodItem {
  id: number;
  x: number;
  y: number;
  kind: 'seed' | 'leaf' | 'sugar' | 'corpse' | 'fungus';
  value: number;
  taken: number;
  max: number;
  bob: number;
  vx: number;
  vy: number;
  grounded: boolean;
  rot: number;
}

export interface EggItem {
  id: number;
  x: number;
  y: number;
  caste: Caste;
  age: number;
  hatch: number;
  parentHero: string | null;
}

export interface Corpse {
  x: number;
  y: number;
  life: number;
  kind: 'ant' | 'predator';
  angle: number;
}

export function makeHeroPowers(rnd: () => number, count = 1): HeroPower[] {
  const all: HeroPower[] = ['swift', 'tunneler', 'warden', 'beacon', 'healer', 'giant', 'venom', 'scoutEye'];
  const pool = all.slice();
  const out: HeroPower[] = [];
  for (let i = 0; i < count && pool.length; i++) {
    out.push(pool.splice(Math.floor(rnd() * pool.length), 1)[0]);
  }
  return out;
}

export const PERSONALITIES = [
  'Беспокойный: носится без дела по всему муравейнику',
  'Упрямый: упирается и не бросает работу, пока не докопает',
  'Ласковый: всё время возвращается к яслям',
  'Голодный: первым чует еду и первым её ест',
  'Хмурый: недолюбливает чужаков, идёт в бой без приказа',
  'Мечтательный: часто застывает на месте, глядя вверх',
  'Заботливый: тащит раненых в безопасное место',
  'Хитрый: всегда выбирает дорогу короче, даже если опаснее',
];

export function behaviorTint(a: Ant): string {
  if (a.hero) return '#ffe066';
  switch (a.caste) {
    case 'soldier':
      return '#ff8a7a';
    case 'digger':
      return '#e0b070';
    case 'nurse':
      return '#a8e6a1';
    case 'scout':
      return '#8fd3ff';
    default:
      return '#d8c3a0';
  }
}

export function lerpAngle(a: number, b: number, t: number): number {
  let d = ((b - a + Math.PI * 3) % TAU) - Math.PI;
  return a + d * t;
}

export function antSize(a: Ant): number {
  return a.genome.size * (a.hero ? lerp(1, 1.7, a.powers.includes('giant') ? 1 : 0) : 1);
}

export function antRadius(a: Ant): number {
  return 1.6 + antSize(a) * 2.0;
}

export function clampHp(h: number) {
  return clamp(h, 0, 1);
}

export function antWorld(w: World, a: Ant) {
  return { tx: Math.floor(a.x / 12), ty: Math.floor(a.y / 12), w };
}

export type MutationId = 'strongJaws' | 'lean' | 'fecund' | 'swiftBrood' | 'carriers' | 'plague' | 'deepBreath';

export const MUTATIONS: Record<MutationId, { name: string; desc: string; apply: string }> = {
  strongJaws: { name: 'Крепкие Жвалы', desc: 'Копают на 40% быстрее', apply: 'dig' },
  lean: { name: 'Скудный Обмен', desc: 'Едят на 20% меньше', apply: 'meta' },
  fecund: { name: 'Плодовитость', desc: 'Матка откладывает на 35% больше яиц', apply: 'lay' },
  swiftBrood: { name: 'Быстрое Созревание', desc: 'Няньки растят личинок быстрее', apply: 'brood' },
  carriers: { name: 'Носильщики', desc: '+50% еды за ходку', apply: 'carry' },
  plague: { name: 'Ярость', desc: 'Солдаты бьют на 40% сильнее', apply: 'combat' },
  deepBreath: { name: 'Глубокое Дыхание', desc: 'Камеры лучше проветриваются', apply: 'air' },
};
