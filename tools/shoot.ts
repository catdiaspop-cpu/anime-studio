import { fakeDocument, writePPM } from './ctx2d';

const g: any = globalThis as any;
g.performance = g.performance ?? { now: () => Date.now() };
const doc = fakeDocument();
g.document = doc;
g.window = { devicePixelRatio: 1, addEventListener() {}, innerWidth: 1280, innerHeight: 720 };
g.requestAnimationFrame = () => 0;

import { Sim } from '../src/sim';
import { Renderer } from '../src/render';
import { TILE } from '../src/world';

const W = 1200;
const H = 760;
const canvas: any = {
  width: W,
  height: H,
  style: {},
  getBoundingClientRect: () => ({ width: W, height: H, left: 0, top: 0 }),
};
canvas.getContext = () => (canvas.__ctx ??= new (require('./ctx2d').FakeCtx)(canvas));

const sim = new Sim({ seed: Number(process.env.SEED ?? 12345) });
const cam = { x: sim.nestPos.x, y: sim.nestPos.y, zoom: Number(process.env.ZOOM ?? 1.4), targetZoom: Number(process.env.ZOOM ?? 1.4) };
const r = new Renderer(canvas, sim.world, cam);

// order some digging
for (let i = 0; i < 6; i++) {
  sim.digBrush(sim.nestPos.x + i * 20, sim.nestPos.y + 40, sim.nestPos.x + i * 20, sim.nestPos.y + 120, 1, false);
}
// run the sim a bit so ants spread out
const steps = Number(process.env.STEPS ?? 900);
for (let i = 0; i < steps; i++) sim.update(1 / 60);

// force a camera position
if (process.env.CAMX) cam.x = Number(process.env.CAMX);
if (process.env.CAMY) cam.y = Number(process.env.CAMY);

r.w = W;
r.h = H;
// avoid resize() which needs getBoundingClientRect (fine here)
r.render(sim, 1 / 60);
const ctx: any = r.ctx;
const buf = ctx._pixels();
writePPM(process.env.OUT ?? '/tmp/frame.ppm', buf.data, buf.w, buf.h);
console.log('wrote', process.env.OUT ?? '/tmp/frame.ppm', buf.w, buf.h, 'pop', sim.stats.population);
