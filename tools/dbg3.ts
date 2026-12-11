import { Sim } from '../src/sim';
const sim = new Sim({ seed: 777 });
for (let i = 0; i < 690; i++) sim.update(1 / 60);
const nest = sim.nestPos;
console.log('nest', nest);
console.log('ants sample', sim.ants.map(a => ({ c: a.caste, t: a.task, x: Math.round(a.x), y: Math.round(a.y), d: Math.round(Math.hypot(a.x-nest.x, a.y-nest.y)) })).slice(0, 12));
console.log('alive', sim.ants.length, 'eggs', sim.eggs.length);
