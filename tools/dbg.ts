import { Sim } from '../src/sim';
import { MAP_W, T, TILE } from '../src/world';
const sim = new Sim({ seed: 12345 });
const w = sim.world;
const n = w.tileAt(sim.nestPos.x, sim.nestPos.y);
console.log('nest tile', n, 'surfaceY', w.surfaceY[n.tx], 'tile there', w.get(n.tx, n.ty));
// print column
let col = '';
for (let y = w.surfaceY[n.tx] - 4; y < n.ty + 6; y++) {
  const t = w.get(n.tx, y);
  col += y + ':' + t + '(' + (w.airDist[y*MAP_W+n.tx]) + ') ';
}
console.log(col);
// count reachable
let reach = 0, airTiles=0;
for (let i=0;i<w.airDist.length;i++){ if (w.airDist[i]>=0) reach++; if (w.tiles[i]===T.AIR) airTiles++; }
console.log('reachable', reach, 'airTiles', airTiles);
console.log('toNestField?', sim.toNestField === null);
sim.rebuildToNest();
let r2=0; for (let i=0;i<sim.toNestField!.length;i++) if (sim.toNestField![i]>=0) r2++;
console.log('toNest reachable', r2);
