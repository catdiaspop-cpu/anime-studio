import { Sim } from '../src/sim';
import { TILE } from '../src/world';

const sim = new Sim({ seed: 12345 });
console.log('chambers', sim.world.chambers.length, 'nest', sim.nestPos);
console.log('ants', sim.ants.length);

// order a dig line from nest to surface
const n = sim.world.tileAt(sim.nestPos.x, sim.nestPos.y);
let ordered = 0;
for (let y = n.ty; y > 0; y--) {
  sim.digBrush(n.tx * TILE, y * TILE, n.tx * TILE, y * TILE, 1, false);
}
for (let i = 0; i < sim.world.digOrder.length; i++) if (sim.world.digOrder[i]) ordered++;
console.log('dig orders', ordered);

const t0 = Date.now();
for (let step = 0; step < 60 * 120; step++) {
  sim.update(1 / 60);
  if (step % 1800 === 0) {
    console.log(
      `t=${(step / 60).toFixed(0)}s pop=${sim.stats.population} food=${sim.stats.food.toFixed(1)} eggs=${sim.eggs.length} dug=${sim.stats.dugTiles} foodItems=${sim.food.length} air=${sim.stats.nestAir.toFixed(2)} season=${sim.stats.season}`,
    );
  }
}
console.log('elapsed wall ms', Date.now() - t0);
console.log('tasks', sim.ants.reduce((acc: any, a) => ((acc[a.task] = (acc[a.task] || 0) + 1), acc), {}));
console.log('carrying', sim.ants.filter(a=>a.carrying>0).length);
