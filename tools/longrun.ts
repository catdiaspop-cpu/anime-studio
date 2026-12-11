import { Sim } from '../src/sim';
import { TILE } from '../src/world';
const sim = new Sim({ seed: Number(process.env.SEED ?? 4242) });
const dirs = [[1,0],[-1,0],[0,1],[0.7,0.7],[-0.7,0.7]];
let di = 0;
for (let t = 0; t < 60 * 900; t++) {
  if (t % (60 * 10) === 0) {
    const [dx, dy] = dirs[di++ % dirs.length];
    for (let s = 1; s <= 12; s++) sim.digBrush(sim.nestPos.x + dx * s * TILE, sim.nestPos.y + dy * s * TILE, sim.nestPos.x + dx * s * TILE, sim.nestPos.y + dy * s * TILE, 1, false);
  }
  sim.update(1 / 60);
  if (t % (60 * 60) === 0) {
    console.log(`${String(Math.round(t/60)).padStart(4)}s pop=${String(sim.ants.length).padStart(3)}/${sim.nestCapacity} food=${sim.stats.food.toFixed(0).padStart(4)} eggs=${String(sim.eggs.length).padStart(2)} dead=${String(sim.stats.deaths).padStart(3)} dug=${sim.stats.dugTiles} items=${sim.food.length} pred=${sim.predators.length} season=${sim.stats.season} y=${sim.stats.year}`);
  }
}
