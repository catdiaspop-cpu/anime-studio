export const TAU = Math.PI * 2;

export function mulberry32(seed: number): () => number {
  let s = seed | 0;
  return () => {
    s = (s + 0x6d2b79f5) | 0;
    let t = Math.imul(s ^ (s >>> 15), 1 | s);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

export const clamp = (v: number, a: number, b: number) => (v < a ? a : v > b ? b : v);
export const lerp = (a: number, b: number, t: number) => a + (b - a) * t;

export function hash2(x: number, y: number, seed = 0): number {
  let h = Math.imul(x | 0, 374761393) ^ Math.imul(y | 0, 668265263) ^ Math.imul(seed | 0, 2246822519);
  h = Math.imul(h ^ (h >>> 13), 1274126177);
  return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
}

function smooth(t: number) {
  return t * t * (3 - 2 * t);
}

export function valueNoise2(x: number, y: number, seed = 0): number {
  const xi = Math.floor(x);
  const yi = Math.floor(y);
  const xf = x - xi;
  const yf = y - yi;
  const a = hash2(xi, yi, seed);
  const b = hash2(xi + 1, yi, seed);
  const c = hash2(xi, yi + 1, seed);
  const d = hash2(xi + 1, yi + 1, seed);
  const u = smooth(xf);
  const v = smooth(yf);
  return lerp(lerp(a, b, u), lerp(c, d, u), v);
}

export function fbm(x: number, y: number, octaves = 4, seed = 0): number {
  let sum = 0;
  let amp = 0.5;
  let freq = 1;
  let norm = 0;
  for (let i = 0; i < octaves; i++) {
    sum += valueNoise2(x * freq, y * freq, seed + i * 131) * amp;
    norm += amp;
    amp *= 0.5;
    freq *= 2;
  }
  return sum / norm;
}

export function angDiff(a: number, b: number): number {
  let d = (b - a) % TAU;
  if (d > Math.PI) d -= TAU;
  if (d < -Math.PI) d += TAU;
  return d;
}

export function dist(ax: number, ay: number, bx: number, by: number): number {
  const dx = bx - ax;
  const dy = by - ay;
  return Math.sqrt(dx * dx + dy * dy);
}

export function pick<T>(arr: T[], rnd: () => number): T {
  return arr[Math.min(arr.length - 1, Math.floor(rnd() * arr.length))];
}

export function uid(): string {
  return Math.random().toString(36).slice(2, 9);
}

const FIRST = [
  'Мураш', 'Зубастик', 'Тихон', 'Бурый', 'Шустрик', 'Клещ', 'Семён', 'Грыз', 'Топот', 'Крошка',
  'Усач', 'Шершень', 'Молот', 'Ветка', 'Камушек', 'Пыль', 'Шило', 'Гвоздь', 'Хвощ', 'Огонёк',
  'Барс', 'Клык', 'Сосна', 'Ручей', 'Уголёк', 'Пепел', 'Гром', 'Тень', 'Пик', 'Жмых',
];
const TITLES = [
  'Первая Лапа', 'Хранитель Нор', 'Пожиратель Семян', 'Тот-Кто-Копает', 'Гроза Божьих Коровок',
  'Ночной Разведчик', 'Мастер Усиков', 'Собиратель Крошек', 'Страж Входа', 'Легенда Муравейника',
  'Грызущий Камень', 'Быстрый как Мысль', 'Терпеливый', 'Двухцветный', 'Великий Копатель',
];

export function antName(rnd: () => number): string {
  const f = FIRST[Math.floor(rnd() * FIRST.length)];
  if (rnd() < 0.35) return `${f} ${TITLES[Math.floor(rnd() * TITLES.length)]}`;
  return f;
}

export function fmt(n: number): string {
  if (n >= 1e6) return (n / 1e6).toFixed(1) + 'M';
  if (n >= 1e4) return (n / 1e3).toFixed(1) + 'k';
  if (n >= 100) return Math.round(n).toString();
  return n.toFixed(n < 10 ? 1 : 0);
}

export function lerpAngle(a: number, b: number, t: number): number {
  let d = ((b - a + Math.PI * 3) % TAU) - Math.PI;
  return a + d * t;
}
