import {setTimeout as delay} from 'node:timers/promises';
import {parseArgs} from 'node:util';
import {compareCase, hikingCases, providers} from '../evaluation/engineBench/hikingProviders.js';

function selection() {
  const {values} = parseArgs({options: {
    case: {type: 'string', multiple: true}, provider: {type: 'string', multiple: true}, live: {type: 'boolean'}
  }});
  const all = hikingCases();
  const byId = new Map(all.map(c => [c.id, c]));
  const ids = new Set(values.case ?? ['lueneburg-tiergarten', 'harz-ilsefaelle-brocken']);
  const names = new Set(values.provider ?? Object.keys(providers));
  if (Array.from(ids).some(id => !byId.has(id)) || Array.from(names).some(name => !Object.hasOwn(providers, name))) {
    throw new Error('invalid_selection');
  }
  return {cases: Array.from(ids, id => byId.get(id)), names, live: values.live};
}

async function main() {
  const {cases, names, live} = selection();
  for (const name of names) {
    const key = live ? process.env[providers[name]]?.trim() : undefined;
    for (const [index,route] of cases.entries()) {
      if (!live) {
        console.log(JSON.stringify({provider: name, case: route.id, waypoints: route.stops.length + 2, state: 'dry_run'}));
        continue;
      }
      if (index) await delay(1600);
      const result = await compareCase(route, name, key);
      console.log(JSON.stringify(result));
      if (result.state !== 'measured') process.exitCode = 1;
      if (['missing_key', 'request_failed'].includes(result.state) || [401,403,429].includes(result.status)) break;
    }
  }
}

main().catch(() => {
  console.error('Comparison failed. Use [--case id] [--provider graphhopper|geoapify|openrouteservice] [--live].');
  process.exitCode = 2;
});
