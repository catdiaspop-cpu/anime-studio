import './style.css';
import { Sim } from './sim';
import { Renderer, type Camera } from './render';
import { UI } from './ui';
import { InputController, type Tool } from './input';
import type { ChamberType } from './world';
import { clearSave, loadSave, saveGame } from './save';

const clamp01 = (v: number) => (v < 0 ? 0 : v > 1 ? 1 : v);

export const BUILD = '0.6.0';

function fatalOverlay(err: unknown) {
  const msg = err instanceof Error ? `${err.name}: ${err.message}\n${err.stack ?? ''}` : String(err);
  let box = document.getElementById('fatal');
  if (!box) {
    box = document.createElement('pre');
    box.id = 'fatal';
    box.style.cssText =
      'position:fixed;inset:auto 8px 8px 8px;max-height:60vh;overflow:auto;z-index:9999;' +
      'background:rgba(40,8,8,.96);border:1px solid #ff6b6b;color:#ffd7d7;border-radius:10px;' +
      'padding:12px;font:11px/1.5 ui-monospace,monospace;white-space:pre-wrap;margin:0';
    document.body.appendChild(box);
  }
  const text = `🐜 Муравейник ${BUILD}\n${msg}`;
  box.textContent = box.dataset.boot ? text : box.textContent + '\n\n' + text;
}

window.addEventListener('error', (e) => fatalOverlay(e.error ?? e.message));
window.addEventListener('unhandledrejection', (e) => fatalOverlay(e.reason));
console.log('[antnest] build', BUILD);
(window as any).__ANTNEST_BUILD__ = BUILD;

const canvas = document.getElementById('game') as HTMLCanvasElement;
// ipa shell: expose a tiny flag so the UI can hide the browser-only bits
if ((window as any).webkit?.messageHandlers?.antnest) (window as any).__ANTNEST_APP__ = true;

const params = new URLSearchParams(location.search);
const saved = params.has('fresh') ? null : loadSave();
const seed = Number(params.get('seed') ?? saved?.seed ?? Math.floor(Math.random() * 1e9));

let sim = new Sim({ seed });
let restored = false;
try {
  const muts = JSON.parse(localStorage.getItem('antnest.mutations') ?? '[]');
  for (const m of muts) sim.applyMutation(m);
  sim.mutations = muts;
  const arch = JSON.parse(localStorage.getItem('antnest.archive') ?? '[]');
  if (Array.isArray(arch)) sim.archive = arch;
} catch {
  /* ignore */
}
if (saved && saved.seed === seed) {
  // fast-forward background simulation roughly to the saved day, then re-apply dug tunnels
  sim.time = saved.time;
  sim.stats.food = saved.food;
  sim.stats.dugTiles = saved.dugTiles;
  sim.stats.deaths = saved.deaths;
  sim.stats.born = saved.born;
  sim.stats.essence = saved.essence;
  Object.assign(sim.casteRatio, saved.casteRatio);
  for (let i = 0; i < 60 * 20; i++) sim.update(1 / 60);
  for (const i of saved.dug) {
    if (i >= 0 && i < sim.world.tiles.length) sim.world.tiles[i] = 1;
  }
  sim.rebuildToNest();
  sim.world.computeAir();
  restored = true;
}
const cam: Camera = {
  x: saved?.cam.x ?? sim.nestPos.x,
  y: saved?.cam.y ?? sim.nestPos.y,
  zoom: saved?.cam.zoom ?? 1.1,
  targetZoom: saved?.cam.zoom ?? 1.1,
};
const renderer = new Renderer(canvas, sim.world, cam);


const ui = new UI(sim, {
  setTool: (t: Tool) => input.setTool(t),
  setSpeed: () => {},
  togglePause: () => {
    sim.paused = !sim.paused;
    document.getElementById('btn-pause')!.textContent = sim.paused ? '▶' : '⏸';
  },
  centerOn: (x, y) => {
    cam.x = x;
    cam.y = y;
  },
  buildChamber: (type: ChamberType) => {
    input.pendingBuild = type;
    ui.toast('Кликни по выкопанной пустоте, чтобы поставить камеру');
  },
  promoteSelected: () => {
    const a = sim.selectedAnt();
    if (a) {
      sim.promoteToHero(a);
      ui.refreshGodPanel();
    }
  },
  setPower: (p, on) => {
    const a = sim.selectedAnt();
    if (a) {
      sim.setPower(a, p, on);
      ui.refreshGodPanel();
    }
  },
  setName: (n) => {
    const a = sim.selectedAnt();
    if (a) {
      sim.renameAnt(a, n);
      ui.refreshGodPanel();
    }
  },
  setPersonality: (t) => {
    const a = sim.selectedAnt();
    if (a) {
      sim.setPersonality(a, t);
      ui.refreshGodPanel();
    }
  },
  spawnHero: () => {
    if (sim.stats.food < 40) {
      ui.toast('Нужно 40 еды');
      return;
    }
    sim.stats.food -= 40;
    const a = sim.spawnAnt(pickHeroCaste(), undefined, undefined, true);
    sim.selectedAntId = a.id;
    cam.x = a.x;
    cam.y = a.y;
    sim.log(`✨ Родился герой: ${a.name}`, 'hero');
    ui.refreshGodPanel();
    document.getElementById('god-panel')?.classList.add('open');
  },
  toggleField: (which) => {
    if (which === 'pheromones') renderer.showPheromones = !renderer.showPheromones;
    if (which === 'dig') renderer.showDigOrder = !renderer.showDigOrder;
    if (which === 'labels') renderer.labels = !renderer.labels;
  },
  reset: () => {
    clearSave();
    const s = Math.floor(Math.random() * 1e9);
    location.search = '?seed=' + s + '&fresh=1';
  },
  toggleSandbox: () => {},
  restartWithMutation: (id) => {
    const all = [...(saved?.mutations ?? []), ...sim.mutations];
    if (!all.includes(id)) all.push(id);
    try {
      localStorage.setItem('antnest.mutations', JSON.stringify(all.slice(-8)));
      localStorage.setItem('antnest.archive', JSON.stringify([...(saved?.archive ?? []), ...sim.archive].slice(0, 40)));
    } catch {
      /* ignore */
    }
    clearSave();
    const s2 = Math.floor(Math.random() * 1e9);
    location.search = '?seed=' + s2 + '&fresh=1';
  },
});

const input = new InputController(canvas, sim, cam, renderer, ui);

function pickHeroCaste() {
  const r = Math.random();
  return r < 0.4 ? 'forager' : r < 0.7 ? 'soldier' : r < 0.85 ? 'digger' : 'scout';
}

// center camera initially
cam.y = sim.nestPos.y;

// resize
function onResize() {
  renderer.resize();
}
window.addEventListener('resize', onResize);
onResize();

// FPS / loop
let last = performance.now();
let acc = 0;
const STEP = 1 / 60;
let frames = 0;
let fpsT = 0;
const fpsEl = document.getElementById('fps')!;

function frame(now: number) {
  const dt = Math.min(0.1, (now - last) / 1000);
  last = now;

  acc += dt;
  let steps = 0;
  while (acc >= STEP && steps < 5) {
    sim.update(STEP);
    acc -= STEP;
    steps++;
  }
  if (steps === 5) acc = 0;

  // render one physics step behind and interpolate for smooth motion
  renderer.alpha = clamp01(acc / STEP);
  renderer.render(sim, dt);
  ui.update(dt);
  renderer.drawScreenFX(renderer.ctx, sim);

  frames++;
  fpsT += dt;
  if (fpsT > 0.5) {
    fpsEl.textContent = `${Math.round(frames / fpsT)} FPS · ${sim.stats.population} ants`;
    frames = 0;
    fpsT = 0;
  }

  requestAnimationFrame(frame);
}
requestAnimationFrame(frame);

// initial camera zoom-out flourish
cam.targetZoom = 1.15;
cam.zoom = 0.65;

window.addEventListener('keydown', (e) => {
  if (e.key === 'Escape') input.pendingBuild = null;
});

// boot marker for the fatal overlay
const fatalEl = document.getElementById('fatal');
if (fatalEl) fatalEl.dataset.boot = String(Date.now());

// autosave
setInterval(() => {
  if (saveGame(sim, { x: cam.x, y: cam.y, zoom: cam.zoom }) && !restored) {
    /* silent */
  }
}, 15000);
window.addEventListener('beforeunload', () => saveGame(sim, { x: cam.x, y: cam.y, zoom: cam.zoom }));

// chronicle button
if (!document.getElementById('btn-chronicle')) {
  const chronBtn = document.createElement('button');
  chronBtn.id = 'btn-chronicle';
  chronBtn.title = 'Летопись героев';
  chronBtn.textContent = '📜';
  document.querySelector('.top-actions')!.insertBefore(chronBtn, document.getElementById('btn-god'));
  chronBtn.addEventListener('click', () => ui.openChronicle());
} else {
  document.getElementById('btn-chronicle')!.addEventListener('click', () => ui.openChronicle());
}

if (restored) ui.toast('Муравейник восстановлен из сохранения');
console.log('🐜 Ant Nest ready. seed=', seed, 'restored=', restored);
