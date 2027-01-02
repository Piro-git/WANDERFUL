import {distanceMeters,safeLabel} from '../dynamicResearch/places.js';
import {nearbyKnownHighlights,parseKnownHighlights} from '../dynamicResearch/knownHighlights.js';

// The places Buddy may bring up. They come from the bundled worldwide index, so nobody has to
// trust the memory of a language model. The planner checks each of them again before it is used.
const KINDS={p:'summit',v:'volcano',h:'hill',c:'cave',f:'cliff',r:'rock',a:'rock arch',g:'gorge',y:'hot spring',w:'waterfall',o:'viewpoint',s:'sight',b:'castle or ruin',t:'tower'};
export const SIGHTS=28;
let bundled;
const loadBundled=()=>bundled??=import('../dynamicResearch/knownHighlightsData.js').then(module=>parseKnownHighlights(module.default));

export async function sightsAround(center,{load=loadBundled}={}) {
  if(!center)return [];
  const from={latitude:center.latitude,longitude:center.longitude},names=new Set();
  return nearbyKnownHighlights(await load(),{from,to:from,reachMeters:center.kilometers*2000},SIGHTS*2).flatMap(p=>{
    const name=safeLabel(p.name,80);
    // Square brackets mark a place in Buddy's answer. A name nobody here can read is no help either.
    if(!name||/[[\]]/.test(name)||!/\p{Script=Latin}{2}/u.test(name)||names.has(name))return [];
    names.add(name);
    const east=distanceMeters(from,{latitude:from.latitude,longitude:p.coordinate.longitude})*Math.sign(p.coordinate.longitude-from.longitude);
    return [{name,kind:KINDS[p.kind]??'sight',eastKilometers:Math.round(east/1000),northKilometers:Math.round((p.coordinate.latitude-from.latitude)*111.2)}];
  }).slice(0,SIGHTS);
}
