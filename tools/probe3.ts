import { Sim } from '../src/sim';
import { TILE } from '../src/world';
const sim = new Sim({ seed: 4242 });
for (let t = 0; t < 60 * 120; t++) sim.update(1 / 60);
// pick a returner
sim.ants.filter(a => a.carrying > 0).slice(0, 3).forEach((a, k) => {
  console.log(`\n=== ant ${a.id} ${a.caste} carrying=${a.carrying.toFixed(1)} at tile`, Math.floor(a.x/TILE), Math.floor(a.y/TILE), 'nestDist', sim.nestDistPx(a.x,a.y));
  for (let i = 0; i < 40; i++) {
    const before = { x: a.x, y: a.y, t: a.task, tt: a.targetTx, tty: a.targetTy, d: sim.nestDistPx(a.x, a.y) };
    sim.update(1/60);
    if (i % 10 === 0) console.log(`  step ${i}: pos(${Math.round(before.x)},${Math.round(before.y)}) tile(${Math.floor(before.x/TILE)},${Math.floor(before.y/TILE)}) task=${before.t} target(${before.tt},${before.tty}) nestDist=${before.d.toFixed(1)} carrying=${a.carrying.toFixed(1)} stuck=${a.stuckT.toFixed(2)}`);
    if (!a.carrying) { console.log('  deposited at step', i); break; }
  }
});
console.log('\nchambers', sim.world.chambers.map(c => ({ t: c.type, x: c.cx, y: c.cy, r: c.r })));
