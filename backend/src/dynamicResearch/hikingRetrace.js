import {reverseRuns} from '../llmPlanning/backtrackingGeometry.js';
import {pathProfile,routeStopPositions,profileApproach} from './wishCoverage.js';
import {pointAt} from './forestAreas.js';
import {distanceMeters} from './places.js';
import {circuitShapingPlaces} from './circuitRouting.js';

export function hikingOverlap(measured) {
  const profile=pathProfile(measured.path?.points?.coordinates);
  return profile&&reverseRuns(profile.points);
}

// Split both traversals at required visits. A summit turn can be one
// uninterrupted repeated run, yet only its descent needs a different path.
export function retraceProbes(measured,selected,overlap) {
  const coordinates=measured.path.points.coordinates;
  const profile=pathProfile(coordinates),positions=routeStopPositions(coordinates,selected);
  if(!profile||!positions||positions.some(p=>p.along===null||p.distance>100))return [];
  const limits=[0,...positions.map(p=>p.along),profile.along.at(-1)];
  const turns=[];
  for(let i=1;i<limits.length-1;i++) {
    const at=limits[i];
    for(const run of overlap.runs) {
      if(run.start>at+100||run.end<at-100)continue;
      for(const sign of [-1,1]) {
        const length=Math.min(Math.abs(limits[i+sign]-at),sign>0?run.end-at:at-run.start);
        if(length<500)continue;
        const current=pointAt(profile,at+sign*Math.min(1400,length/2));
        const target=profile.points[sign>0?profile.points.length-1:0];
        const toward=positions[i-1+sign]?.place.coordinate??target;
        const origin=positions[i-1].place.coordinate;
        const direct=distanceMeters(origin,toward);
        if(direct<500)continue;
        const excess=distanceMeters(origin,current)+distanceMeters(current,toward)-direct;
        // Look toward the neighbouring visit, away from the doubled stem.
        // This probe is only a search centre. Only sourced forks can be routed.
        const coordinate=pointAt({points:[origin,toward],along:[0,direct]},Math.min(1800,length/2,direct/2));
        turns.push({coordinate,index:sign>0?i:i-1,origin,toward,score:excess+length});
      }
    }
  }
  return turns.sort((a,b)=>b.score-a.score).slice(0,3);
}

export function retraceDetour({measured,selected,probes,groups,attempted,excluded}) {
  const profile=pathProfile(measured.path.points.coordinates);
  let best=null;
  for(const [i,probe] of probes.entries()) {
    const {index,origin,toward}=probe;
    const forks=circuitShapingPlaces([{access:{routingTargets:groups[i]}}],'hiking');
    for(const p of forks) {
      if(!p.trailJunction||excluded.has(p.id)||selected.some(s=>s.id===p.id)||
        distanceMeters(probe.coordinate,p.coordinate)>800||profileApproach(profile,p.coordinate)?.distance<150)continue;
      const stops=[...selected.slice(0,index),p,...selected.slice(index)];
      const key=JSON.stringify(stops.map(s=>s.id));
      if(attempted.has(key))continue;
      const cost=distanceMeters(origin,p.coordinate)+distanceMeters(p.coordinate,toward)-distanceMeters(origin,toward);
      const score=probe.score-cost;
      if(!best||score>best.score)best={stops,key,junction:p,score};
    }
  }
  return best;
}
