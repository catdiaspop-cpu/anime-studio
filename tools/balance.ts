import { Sim } from '../src/sim';
import { TILE } from '../src/world';

const sim = new Sim({ seed: 4242 });
const nest = sim.world.tileAt(sim.nestPos.x, sim.nestPos.y);

// a simulated player: digs corridors outward every ~15s, builds chambers when affordable
const dirs = [
  [1, 0], [-1, 0], [0, 1], [0.7, 0.7], [-0.7, 0.7], [0.5, -0.3], [-0.5, -0.3],
];
let di = 0;
for (let t = 0; t < 60 * 600; t++) {
  const sec = t / 60;
  if (t % (60 * 12) === 0) {
    const [dx, dy] = dirs[di++ % dirs.length];
    const len = 6 + Math.random() * 10;
    for (let s = 1; s <= len; s++) {
      sim.digBrush(sim.nestPos.x + dx * s * TILE, sim.nestPos.y + dy * s * TILE, sim.nestPos.x + dx * s * TILE, sim.nestPos.y + dy * s * TILE, 1, false);
    }
  }
  if (t % (60 * 40) === 0) {
    const type = ['nursery', 'storage', 'fungus', 'barracks', 'vent'][Math.floor(Math.random() * 5)] as any;
    // try building at the nest area
    const spot = sim.world.nearestPassable(nest.tx + Math.round((Math.random() - 0.5) * 10), nest.ty + Math.round(Math.random() * 8), 4);
    if (spot) sim.buildChamber(type, spot.tx * TILE, spot.ty * TILE);
  }
  sim.update(1 / 60);
  if (t % (60 * 30) === 0) {
    console.log(
      `${String(Math.round(sec)).padStart(4)}s pop=${String(sim.stats.population).padStart(3)} food=${sim.stats.food.toFixed(0).padStart(4)} eggs=${sim.eggs.length} dead=${sim.stats.deaths} dug=${sim.stats.dugTiles} air=${sim.stats.nestAir.toFixed(2)} pred=${sim.predators.length} season=${sim.stats.season} chambers=${sim.world.chambers.length}`,
    );
  }
}
console.log('final', { pop: sim.stats.population, heroes: sim.ants.filter((a) => a.hero).length, food: sim.stats.food, capacity: sim.nestCapacity });
