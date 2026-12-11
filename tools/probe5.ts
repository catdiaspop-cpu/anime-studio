import { Sim } from '../src/sim';
import { MAP_W, TILE } from '../src/world';
const sim = new Sim({ seed: 4242 });
for (let t = 0; t < 60 * 120; t++) sim.update(1 / 60);
const stuck = sim.ants.filter(a => a.carrying > 0);
console.log('carriers', stuck.length);
for (const a of stuck.slice(0,5)) {
  const tx = Math.floor(a.x / TILE), ty = Math.floor(a.y / TILE);
  const f = sim.toNestField!;
  const nb = [[0,-1],[1,-1],[-1,-1],[0,1],[1,1],[-1,1],[1,0],[-1,0]].map(([dx,dy]) => {
    const x=tx+dx, y=ty+dy;
    return `(${dx},${dy}) w=${sim.world.isWalkable(x,y)?1:0} f=${f[y*MAP_W+x]} floor=${(y*TILE+TILE/2)}`;
  });
  console.log(`\nant ${a.id} tile(${tx},${ty}) px(${a.x.toFixed(1)},${a.y.toFixed(1)}) f=${f[ty*MAP_W+tx]} step=${JSON.stringify(sim.stepNest(a.x,a.y))}`);
  console.log('  ', nb.join('\n   '));
  console.log('  passablePx(above)', sim.passablePx(a.x, a.y - 12), 'passablePx(at)', sim.passablePx(a.x, a.y));
}
