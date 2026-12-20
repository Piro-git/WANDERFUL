import {remainingUnchecked} from './guideStory.js';
import {CIRCUIT_LIMITS,circuitShapingPlaces,routeCharacter} from './circuitRouting.js';
import {pointAt} from './forestAreas.js';
import {distanceMeters} from './places.js';
import {hikingWayBounds,measuredPavedShare} from './wayShares.js';
import {pathProfile,routeApproach,routeStopPositions} from './wishCoverage.js';

// Multi-day trips may use incomplete data to locate a documented street.
// Other trips retain the complete-classification requirement.
export function hikingProfile(measured,request,allowPartial=false) {
  const character=routeCharacter(measured,request);
  if(character.street===null&&!allowPartial)return null;
  const ways=hikingWayBounds(measured.path);
  if(!ways)return null;
  const {longest,midpoint}=ways;
  const weak=longest>=500||ways.street.min>=0.25;
  const profile=pathProfile(measured.path.points.coordinates);
  if(!profile)return null;
  return {...character,allowPartial,trail:ways.trail.min,longest,
    ...(character.street===null?{bounds:ways}:{}),
    weak:weak?{along:midpoint,coordinate:pointAt(profile,midpoint)}:null};
}

// Keep the first accepted route unless the gain is measurable and does not
// trade off another measured preference, an easy grade or the requested size.
export function improvesHike(before,after,original,trial,forestRequested,forest) {
  if(!before||!after)return false;
  // Compare the best plausible original to the worst plausible detour.
  // Never publish these internal limits as measured percentages.
  if(before.bounds)before={...before,street:before.bounds.street.min,trail:before.bounds.trail.max};
  if(after.bounds)after={...after,street:after.bounds.street.max,longest:after.bounds.maximumRun};
  const old=original.statistics,next=trial.statistics;
  if(!(old?.distanceMeters>0&&next?.distanceMeters>0&&next.distanceMeters<=old.distanceMeters*1.15))return false;
  if(Number.isFinite(old.durationSeconds)&&!(next.durationSeconds>0&&next.durationSeconds<=old.durationSeconds*1.15))return false;
  for(const key of ['builtWays','paved','repeat','gainPerKm','deviation']) {
    if(Number.isFinite(before[key])&&(!Number.isFinite(after[key])||after[key]>before[key]+1e-6))return false;
  }

  if(forestRequested&&(!forest||forest[1]<=0||forest[1]<forest[0]))return false;
  // Some providers only classify streets, leaving every other way unknown.
  // Compare complete surface data independently. This proves less pavement,
  // never that an unclassified way is a trail or in woodland.
  if(before.allowPartial&&before.bounds?.street.max>=1-1e-6&&after.bounds?.street.max>=1-1e-6) {
    const a=measuredPavedShare(original.path),b=measuredPavedShare(trial.path);
    return a!==null&&b!==null&&a-b>=0.02&&a*old.distanceMeters-b*next.distanceMeters>=500&&
      after.bounds.street.min*next.distanceMeters<=before.street*old.distanceMeters&&
      before.longest-after.bounds.longest>=500;
  }
  if(!Number.isFinite(after.street)||after.street>before.street+1e-6||
    after.trail+1e-6<before.trail||after.longest>before.longest+1)return false;
  // On a long journey a substantial street bypass can be well below
  // five percentage points. A longer path alone must not dilute the share.
  if(before.allowPartial) {
    const saved=old.distanceMeters*before.street-next.distanceMeters*after.street;
    if(saved < -1)return false;
    if(saved>=500&&before.longest-after.longest>=500)return true;
  }
  return before.street-after.street>=0.05||after.trail-before.trail>=0.1||
    (forestRequested&&forest[1]-forest[0]>=0.125);
}

export function detourStops({registered,selected,request,measured,weak,attempted,excluded=new Map()}) {
  const coordinates=measured.path.points.coordinates;
  const positions=routeStopPositions(coordinates,selected);
  if(!positions||positions.some(p=>p.along===null))return null;
  const index=positions.filter(p=>p.along<weak.along).length;
  const existing=[request.anchor,...selected.map(p=>p.coordinate),request.end].filter(Boolean);
  const choices=circuitShapingPlaces(registered,'hiking')
    .filter(p=>p.trailJunction&&!excluded.has(p.id)&&!selected.some(s=>s.id===p.id)&&existing.every(c=>distanceMeters(c,p.coordinate)>100))
    .map(p=>({p,distance:distanceMeters(weak.coordinate,p.coordinate)})).filter(c=>c.distance<=800)
    .sort((a,b)=>a.distance-b.distance||a.p.id.localeCompare(b.p.id)).slice(0,CIRCUIT_LIMITS.targets);
  for(const {p} of choices) {
    const stops=[...selected.slice(0,index),p,...selected.slice(index)];
    const key=JSON.stringify(stops.map(s=>s.id));
    if(!attempted.has(key)&&routeApproach(coordinates,p.coordinate)?.distance>100)return {stops,key,junction:p};
  }
  return null;
}

export function withShapingEvidence(original,trial,junction) {
  const {id,coordinate,source,access}=junction;
  const pathSources=access.evidence.filter(e=>e.id!==id).map(({nodeIds,...record})=>record);
  return {...trial,stopVisits:trial.stopVisits.filter(v=>v.placeId!==id),
    circuitEvidence:{strategy:'sourced_via_circuits_v1',candidateCount:(original.circuitEvidence?.candidateCount??1)+1,
      omittedPlaceIds:original.circuitEvidence?.omittedPlaceIds??[],shapingTargets:[{id,coordinate,source,pathSources}]}};
}

export function applyForestEstimate(facts,forestShare) {
  if(!facts||!(forestShare>0&&forestShare<=1))return;
  facts.forestPercent=Math.round(100*forestShare);
  facts.unchecked=remainingUnchecked(facts.unchecked,forestShare);
  if(!facts.providers.includes('openstreetmap'))facts.providers.push('openstreetmap');
}
