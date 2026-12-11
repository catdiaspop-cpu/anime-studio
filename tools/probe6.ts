import { Sim } from '../src/sim';
import { MAP_W, TILE } from '../src/world';
const sim = new Sim({ seed: 4242 });
for (let t = 0; t < 60 * 120; t++) sim.update(1 / 60);
const carriers = sim.ants.filter(a => a.carrying > 0).slice(0, 4);
for (const a of carriers) {
  console.log(`\n=== ant ${a.id} ${a.caste} tile(${Math.floor(a.x/TILE)},${Math.floor(a.y/TILE)}) nestDist=${sim.nestDistPx(a.x,a.y)}`);
  let prevD = sim.nestDistPx(a.x, a.y);
  for (let i = 0; i < 120; i++) {
    sim.update(1/60);
    if (i % 20 === 0) {
      const d = sim.nestDistPx(a.x, a.y);
      console.log(`  ${i}: tile(${Math.floor(a.x/TILE)},${Math.floor(a.y/TILE)}) task=${a.task} dist=${d} prevD=${prevD} target(${a.targetTx},${a.targetTy}) carry=${a.carrying.toFixed(0)} stuck=${a.stuckT.toFixed(2)}`);
      prevD = d;
    }
    if (!a.carrying) { console.log('  >>> deposited'); break; }
  }
}
