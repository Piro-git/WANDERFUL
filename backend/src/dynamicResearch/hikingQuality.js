import {remainingUnchecked} from './guideStory.js';
import {CIRCUIT_LIMITS,circuitShapingPlaces,routeCharacter} from './circuitRouting.js';
import {pointAt} from './forestAreas.js';
import {distanceMeters} from './places.js';
import {STREET_CLASSES} from './wayShares.js';
import {pathProfile,routeApproach,routeStopPositions} from './wishCoverage.js';

const TRAILS=new Set(['path','track','bridleway']);

// Only complete, validated road classes can justify a detour. The class
// identifies the kind of way, never its width, vegetation or right of access.
export function hikingProfile(measured,request) {
  const character=routeCharacter(measured,request);
  if(character.street===null)return null;
  const profile=pathProfile(measured.path.points.coordinates);
  if(!profile)return null;
  const {along}=profile,total=along.at(-1);
  let trailMeters=0,start=0,longest=0,midpoint=null;
  for(const [from,to,value] of measured.path.details.road_class) {
    const kind=String(value).toLowerCase();
    if(TRAILS.has(kind))trailMeters+=along[to]-along[from];
    if(!STREET_CLASSES.has(kind))start=along[to];
    else if(along[to]-start>longest) {
      longest=along[to]-start;
      midpoint=start+longest/2;
    }
  }
  const weak=longest>=500||character.street>=0.25;
  return {...character,trail:trailMeters/total,longest,
    weak:weak?{along:midpoint,coordinate:pointAt(profile,midpoint)}:null};
}

// Keep the first accepted route unless the gain is measurable and does not
// trade off another measured preference, an easy grade or the requested size.
export function improvesHike(before,after,original,trial,forestRequested,forest) {
  if(!before||!after)return false;
  const old=original.statistics,next=trial.statistics;
  if(!(old?.distanceMeters>0&&next?.distanceMeters>0&&next.distanceMeters<=old.distanceMeters*1.15))return false;
  if(Number.isFinite(old.durationSeconds)&&!(next.durationSeconds>0&&next.durationSeconds<=old.durationSeconds*1.15))return false;
  for(const key of ['street','builtWays','paved','repeat','gainPerKm','deviation']) {
    if(Number.isFinite(before[key])&&(!Number.isFinite(after[key])||after[key]>before[key]+1e-6))return false;
  }
  if(after.trail+1e-6<before.trail||after.longest>before.longest+1)return false;
  if(forestRequested&&(!forest||forest[1]<=0||forest[1]<forest[0]))return false;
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
