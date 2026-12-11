import { Sim } from '../src/sim';
import { MUTATIONS } from '../src/entities';
import { TILE } from '../src/world';
const sim = new Sim({ seed: 555 });
// spawn some heroes and then starve the colony deliberately
for (let i = 0; i < 3; i++) { sim.stats.food += 50; const a = sim.spawnAnt('soldier', sim.nestPos.x, sim.nestPos.y, true); sim.promoteToHero(a); }
let t = 0;
for (; t < 60 * 600; t++) {
  // remove all surface food every frame -> forced starvation
  sim.food = sim.food.filter(f => Math.random() > 0.5);
  sim.update(1 / 60);
  if (sim.collapsed) { console.log('collapsed at', (t/60).toFixed(0), 's; archive', sim.archive.length, 'workers 0'); break; }
}
const arch = sim.archive;
console.log(arch.map(a => `${a.name} (${a.caste}) dug=${a.dug} del=${a.delivered} fights=${a.fights} cause=${a.cause}`).join('\n'));
import { MUTATIONS } from '../src/entities';
console.log('mutations:', Object.keys(MUTATIONS).join(','));
