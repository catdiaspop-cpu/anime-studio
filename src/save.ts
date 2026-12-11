import type { Sim } from './sim';

const KEY = 'antnest.save.v1';

export interface SaveBlob {
  v: 1;
  seed: number;
  time: number;
  food: number;
  dugTiles: number;
  deaths: number;
  born: number;
  essence: number;
  casteRatio: Record<string, number>;
  /** dug-out tiles delta vs freshly generated world */
  dug: number[];
  names: string[];
  heroes: { name: string; caste: string; powers: string[]; personality: string }[];
  cam: { x: number; y: number; zoom: number };
  mutations: string[];
  archive: any[];
}

export function saveGame(sim: Sim, cam: { x: number; y: number; zoom: number }) {
  try {
    const w = sim.world;
    const dug: number[] = [];
    // store AIR tiles: regenerating the same seed reproduces everything else
    for (let i = 0; i < w.tiles.length; i++) if (w.tiles[i] === 1) dug.push(i);
    const heroes = sim.ants
      .filter((a) => a.hero && a.caste !== 'queen')
      .map((a) => ({ name: a.name, caste: a.caste, powers: a.powers.slice(), personality: a.personality }));
    const blob: SaveBlob = {
      v: 1,
      seed: w.seed,
      time: sim.time,
      food: sim.stats.food,
      dugTiles: sim.stats.dugTiles,
      deaths: sim.stats.deaths,
      born: sim.stats.born,
      essence: sim.stats.essence,
      casteRatio: { ...sim.casteRatio } as any,
      dug,
      names: sim.ants.filter((a) => a.name).map((a) => a.name),
      heroes,
      cam,
      mutations: sim.mutations,
      archive: sim.archive,
    };
    localStorage.setItem(KEY, JSON.stringify(blob));
    return true;
  } catch {
    return false;
  }
}

export function loadSave(): SaveBlob | null {
  try {
    const raw = localStorage.getItem(KEY);
    if (!raw) return null;
    const b = JSON.parse(raw) as SaveBlob;
    if (b.v !== 1) return null;
    return b;
  } catch {
    return null;
  }
}

export function clearSave() {
  try {
    localStorage.removeItem(KEY);
  } catch {
    /* ignore */
  }
}
