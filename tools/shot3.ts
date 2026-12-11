import { fakeDocument, writePPM } from './ctx2d';
const g: any = globalThis as any;
g.performance = g.performance ?? { now: () => Date.now() };
g.document = fakeDocument();
g.window = { devicePixelRatio: 1, addEventListener() {}, innerWidth: 1280, innerHeight: 800 };
g.requestAnimationFrame = () => 0;
import { Sim } from '../src/sim';
import { Renderer } from '../src/render';
import { FakeCtx } from './ctx2d';
import { TILE } from '../src/world';

const W = 1280, H = 800;
const canvas: any = { width: W, height: H, style: {}, getBoundingClientRect: () => ({ width: W, height: H, left: 0, top: 0 }) };
canvas.getContext = () => (canvas.__ctx ??= new FakeCtx(canvas));
const sim = new Sim({ seed: 2024 });
const cam = { x: sim.nestPos.x, y: sim.nestPos.y, zoom: 1.0, targetZoom: 1.0 };
const r = new Renderer(canvas, sim.world, cam);
r.w = W; r.h = H;

// player-like session: dig corridors & chambers
const dirs = [[0,1],[1,0.3],[-1,0.35],[0.6,1],[-0.6,0.9]];
for (let i = 0; i < 60 * 300; i++) {
  if (i % 240 === 0) {
    const [dx, dy] = dirs[(i / 240) % dirs.length | 0];
    for (let s2 = 1; s2 <= 14; s2++) sim.digBrush(sim.nestPos.x + dx*s2*TILE, sim.nestPos.y + dy*s2*TILE, sim.nestPos.x + dx*s2*TILE, sim.nestPos.y + dy*s2*TILE, 1, false);
  }
  if (i === 60 * 120) { const p = sim.world.nearestPassable(sim.world.tileAt(sim.nestPos.x, sim.nestPos.y).tx + 6, sim.world.tileAt(sim.nestPos.x, sim.nestPos.y).ty, 5); if (p) sim.buildChamber('nursery', p.tx*TILE, p.ty*TILE); }
  if (i === 60 * 180) { const p = sim.world.nearestPassable(sim.world.tileAt(sim.nestPos.x, sim.nestPos.y).tx - 7, sim.world.tileAt(sim.nestPos.x, sim.nestPos.y).ty - 3, 6); if (p) sim.buildChamber('storage', p.tx*TILE, p.ty*TILE); }
  sim.update(1 / 60);
}
const hero = sim.ants.find(a => a.hero && a.caste !== 'queen') || sim.spawnAnt('soldier', sim.nestPos.x, sim.nestPos.y - 30, true);
sim.selectedAntId = hero.id;
sim.mark('food', sim.nestPos.x + 40, sim.world.surfaceY[210] * TILE - 6, 60, 0.9);
cam.x = sim.nestPos.x; cam.y = sim.nestPos.y - 40; cam.zoom = cam.targetZoom = 1.05;
sim.stats.danger = 0.25;
r.render(sim, 1 / 60);
const buf: any = (r.ctx as any)._pixels();
writePPM('/tmp/hero.ppm', buf.data, buf.w, buf.h);
const tasks: any = {}; sim.ants.forEach(a => tasks[a.task] = (tasks[a.task]||0)+1);
console.log('pop', sim.ants.length, 'chambers', sim.world.chambers.map(c=>`${c.type}:${c.dug.toFixed(2)}`).join(','), 'tasks', JSON.stringify(tasks), 'hero', hero.name, hero.powers);
