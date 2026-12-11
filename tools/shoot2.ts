import { fakeDocument, writePPM } from './ctx2d';
const g: any = globalThis as any;
g.performance = g.performance ?? { now: () => Date.now() };
g.document = fakeDocument();
g.window = { devicePixelRatio: 1, addEventListener() {}, innerWidth: 1200, innerHeight: 760 };
g.requestAnimationFrame = () => 0;

import { Sim } from '../src/sim';
import { Renderer } from '../src/render';
import { FakeCtx } from './ctx2d';

const W = 1200, H = 760;
const canvas: any = { width: W, height: H, style: {}, getBoundingClientRect: () => ({ width: W, height: H, left: 0, top: 0 }) };
canvas.getContext = () => (canvas.__ctx ??= new FakeCtx(canvas));

const sim = new Sim({ seed: Number(process.env.SEED ?? 777) });
const cam = { x: 0, y: 0, zoom: Number(process.env.ZOOM ?? 1.4), targetZoom: Number(process.env.ZOOM ?? 1.4) };

// choose surface focus: find a nest shaft entrance x
const entranceX = Math.round(sim.nestPos.x / 12);
cam.x = entranceX * 12;
cam.y = sim.world.surfaceY[entranceX] * 12 + Number(process.env.DY ?? 20);
if (process.env.CAMX) cam.x = Number(process.env.CAMX);
if (process.env.CAMY) cam.y = Number(process.env.CAMY);

const r = new Renderer(canvas, sim.world, cam);
r.w = W; r.h = H;

// run sim a while with dig orders to get activity
for (let i = 0; i < 30; i++) sim.digBrush(sim.nestPos.x + 6, sim.nestPos.y + 20 + i * 12, sim.nestPos.x + 6 + i*8, sim.nestPos.y + 20 + i * 12, 1, false);
for (let i = 0; i < Number(process.env.STEPS ?? 1800); i++) {
  // keep digging orders flowing around the current camera
  if (i % 60 === 0) sim.digBrush(cam.x + (Math.random()-0.5)*160, cam.y + 60 + Math.random()*160, cam.x + (Math.random()-0.5)*160, cam.y + 60 + Math.random()*160, 1, false);
  sim.update(1 / 60);
}
// spawn a hero for the screenshot
const hero = sim.spawnAnt('soldier', cam.x + 20, cam.y + 10, true);
sim.selectedAntId = hero.id;
r.render(sim, 1 / 60);
const buf: any = (r.ctx as any)._pixels();
writePPM(process.env.OUT ?? '/tmp/f2.ppm', buf.data, buf.w, buf.h);
console.log('ok pop', sim.stats.population, 'dug', sim.stats.dugTiles, 'hero', hero.name);
