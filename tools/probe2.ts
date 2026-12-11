import { Sim } from '../src/sim';
import { TILE } from '../src/world';
const sim = new Sim({ seed: 4242 });
let gained = 0, deposits = 0, pickupFail = 0;
const origDeposit = (sim as any).deposit.bind(sim);
(sim as any).deposit = (a: any) => { deposits++; gained += a.carrying; origDeposit(a); };
for (let t = 0; t < 60 * 180; t++) {
  sim.update(1 / 60);
  if (t > 0 && t % 1800 === 0) {
    console.log(`t=${t/60}s pop=${sim.ants.length} food=${sim.stats.food.toFixed(0)} deposits=${deposits} gained=${gained.toFixed(0)}  haulJobs=${sim.ants.filter(a=>a.task==='haul').length} returners=${sim.ants.filter(a=>a.task==='return').length}`);
    deposits = 0; gained = 0;
  }
}
