import { Sim } from '../src/sim';
import { MAP_W, TILE } from '../src/world';
const sim = new Sim({ seed: 4242 });
for (let t = 0; t < 60 * 120; t++) sim.update(1 / 60);
const a = sim.ants.find(a => a.carrying > 0)!;
const tx = Math.floor(a.x / TILE), ty = Math.floor(a.y / TILE);
console.log('ant at', tx, ty, 'f=', sim.toNestField![ty*MAP_W+tx], 'walkable=', sim.world.isWalkable(tx,ty));
for (let dy = -1; dy <= 1; dy++) {
  let row = '';
  for (let dx = -1; dx <= 1; dx++) {
    const f = sim.toNestField![(ty+dy)*MAP_W + tx+dx];
    row += `(${tx+dx},${ty+dy}) w=${sim.world.isWalkable(tx+dx,ty+dy)?1:0} f=${f} | `;
  }
  console.log(row);
}
console.log('stepNest ->', sim.stepNest(a.x, a.y));
// also check tile kind around
console.log('tiles', [
  [tx, ty-1], [tx, ty], [tx, ty+1], [tx+1, ty], [tx+1, ty+1], [tx-1, ty]
].map(([x,y]) => `(${x},${y})=${sim.world.get(x,y)}`).join(' '));
