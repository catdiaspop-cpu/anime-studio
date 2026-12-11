// run the sim + renderer in Node for a long while and catch runtime errors
import { fakeDocument, writePPM } from './ctx2d';
const g: any = globalThis as any;
g.performance = g.performance ?? { now: () => Date.now() };
g.document = fakeDocument();
g.window = { devicePixelRatio: 1, addEventListener() {}, innerWidth: 1200, innerHeight: 760 };
g.requestAnimationFrame = () => 0;
import { Sim } from '../src/sim';
import { Renderer } from '../src/render';
import { FakeCtx } from './ctx2d';
const W = 1000, H = 640;
const canvas: any = { width: W, height: H, style: {}, getBoundingClientRect: () => ({ width: W, height: H, left: 0, top: 0 }) };
canvas.getContext = () => (canvas.__ctx ??= new FakeCtx(canvas));
const sim = new Sim({ seed: 31337 });
const cam = { x: sim.nestPos.x, y: sim.nestPos.y, zoom: 1.2, targetZoom: 1.2 };
const r = new Renderer(canvas, sim.world, cam);
r.w = W; r.h = H;
let frames = 0;
for (let i = 0; i < 60 * 240; i++) {
  // simulate player digging occasionally + camera drift
  if (i % 300 === 0) {
    cam.x += (Math.random() - 0.5) * 300;
    cam.y += (Math.random() - 0.5) * 200;
    cam.targetZoom = 0.4 + Math.random() * 3;
    sim.digBrush(cam.x + (Math.random() - 0.5) * 200, cam.y + (Math.random() - 0.5) * 200, cam.x + (Math.random() - 0.5) * 200, cam.y + (Math.random() - 0.5) * 200, 1, false);
  }
  sim.update(1 / 60);
  if (i % 4 === 0) { r.render(sim, 1 / 60); frames++; }
}
console.log('rendered frames', frames, 'pop', sim.ants.length, 'dug', sim.stats.dugTiles, 'chambers', sim.world.chambers.length);
const buf: any = (r.ctx as any)._pixels();
writePPM('/tmp/idle.ppm', buf.data, buf.w, buf.h);
