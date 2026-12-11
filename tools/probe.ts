import { Sim } from '../src/sim';
import { TILE } from '../src/world';
const sim = new Sim({ seed: 4242 });
const surfY = sim.nestPos.y; // approx surface at nest
for (let t = 0; t < 60 * 240; t++) {
  if (t % (60 * 12) === 0) {
    for (let s = 1; s <= 10; s++) sim.digBrush(sim.nestPos.x + s * TILE, sim.nestPos.y + 2 * TILE * Math.random(), sim.nestPos.x + s * TILE, sim.nestPos.y + 2 * TILE * Math.random(), 1, false);
  }
  sim.update(1 / 60);
  if (t > 0 && t % 1800 === 0) {
    const tasks: any = {};
    sim.ants.forEach((a) => (tasks[a.task] = (tasks[a.task] || 0) + 1));
    const surface = sim.ants.filter((a) => a.y < sim.world.surfaceY[Math.min(419, Math.max(0, Math.round(a.x / TILE)))] * TILE).length;
    const carrying = sim.ants.filter((a) => a.carrying > 0).length;
    console.log(`t=${t / 60}s pop=${sim.ants.length} food=${sim.stats.food.toFixed(0)} items=${sim.food.length} surface=${surface} carrying=${carrying} tasks=${JSON.stringify(tasks)} pred=${sim.predators.length}`);
  }
}
