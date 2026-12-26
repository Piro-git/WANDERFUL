import {distanceMeters} from './places.js';
import {highlightSequences} from './highlightSequences.js';
import {wantsGentle} from './pathDifficulty.js';
import {placeFame} from './knownHighlights.js';
import {sameName} from './wishCoverage.js';

// A hike over several days without a stated length should leave room to look
// around. 100 m of ascent count like 1 km on the flat, as in stage balancing.
// These are planning assumptions, never a promised stage or a time estimate.
// Someone who asks for a hard trip gets the full reach and no such limit.
export const COMFORT=Object.freeze({reachShare:0.85,dayEffortKm:Object.freeze({easy:15.5,moderate:22}),
  minimumGain:0.1,shorterShare:0.85,longerRatio:1.5,fameStep:0.5});
const gentle=request=>wantsGentle(request)||request.intent.difficulty==='easy'||
  request.understanding?.companions?.some(c=>['children','seniors','beginners'].includes(c));

export function openTripLength(request) {
  const {intent,preferences,constraints}=request;
  return intent.activityType==='hiking'&&intent.difficulty!=='hard'&&!request.understanding?.namedTrails?.length&&
    (preferences?.distanceOrigin==='planner_suggestion'||!(intent.targetDistanceKm>0))&&
    !(preferences?.targetDurationMinutes>0)&&!(constraints?.maximumDurationMinutes>0);
}
export const comfortableReach=(request,reachMeters)=>openTripLength(request)&&request.end
  ?Math.round(Math.min(reachMeters,Math.max(reachMeters*COMFORT.reachShare,distanceMeters(request.anchor,request.end)*1.1))):reachMeters;
export function comfortableEffort(request,days) {
  return days>1&&openTripLength(request)?days*1000*COMFORT.dayEffortKm[gentle(request)?'easy':'moderate']:null;
}
export function tripEffort(measured) {
  const {distanceMeters:distance,elevationGainMeters:climb}=measured?.statistics??{};
  return Number.isFinite(distance)&&distance>0?distance+(Number.isFinite(climb)&&climb>0?10*climb:0):null;
}

export const outline=(request,stops)=>{
  const points=[request.anchor,...stops.map(p=>p.coordinate),request.end];
  return points.slice(1).reduce((sum,p,i)=>sum+distanceMeters(points[i],p),0);
};
// One highlight a day, but never more than the trip had, and never none.
export const fewestStops=(selected,days)=>Math.max(1,Math.min(selected.length,Math.max(2,days??2)));

export function committedStops({request,selected,coverage,required}) {
  const pinned=new Set(required);
  for(const item of coverage?.items??[])if(item.status==='on_route'&&item.place?.role==='stop')pinned.add(item.place.id);
  for(const p of selected)if(request.understanding?.mustVisitPlaces?.some(name=>sameName(p.name,name)))pinned.add(p.id);
  return pinned;
}

// Stops for a trip whose straight lines stay within `budget` meters. Other known
// sights may replace the present ones, because a shorter way often passes
// different places. Otherwise keep as many of the present stops as possible.
export function shorterTrip({request,selected,pinned,places,failed=new Set(),checked,attempted=new Set(),trip,budget,minimum}) {
  const direct=distanceMeters(request.anchor,request.end),length=outline(request,selected);
  const reachMeters=Math.max(budget,direct*1.1),least=Math.max(1,minimum);
  if(!(length>0))return null;
  const byId=new Map(places.filter(p=>checked.has(p.id)).map(p=>[p.id,p]));
  const kept=selected.filter(p=>pinned.has(p.id)).map(p=>p.id);
  const suits=(stops,limit=reachMeters)=>stops.length>=least&&outline(request,stops)<=limit&&
    !attempted.has(JSON.stringify(stops.map(p=>p.id)));
  if(reachMeters<length*0.98&&selected.some(p=>placeFame(p)>0)) {
    const lists=highlightSequences(request,[...byId.values()],failed,pinned,attempted,{...trip,reachMeters});
    for(const ids of lists) {
      const stops=ids.map(id=>byId.get(id));
      if(suits(stops)&&ids.filter(id=>pinned.has(id)).every((id,i)=>id===kept[i]))return stops;
    }
  }
  let best=null,shortest=null;
  for(let mask=1;mask<2**selected.length-1;mask++) {
    const stops=selected.filter((_,i)=>mask&1<<i);
    if(!kept.every(id=>stops.some(p=>p.id===id))||!suits(stops,length*0.92))continue;
    const next={stops,fame:stops.reduce((sum,p)=>sum+placeFame(p),0),length:outline(request,stops)};
    if(!shortest||next.length<shortest.length)shortest=next;
    if(next.length>reachMeters)continue;
    if(!best||next.stops.length>best.stops.length||next.stops.length===best.stops.length&&
      (next.fame>best.fame||next.fame===best.fame&&next.length<best.length))best=next;
  }
  // Some regions allow no trip this short. The router measures how much it saves.
  return (best??shortest)?.stops??null;
}

// The comfortable trip can miss the best-known sight of a region. Offer it as
// the longer option when the days still reach it.
export function fartherTrip({request,selected,pinned,places,failed=new Set(),checked,attempted=new Set(),trip}) {
  const famous=Math.max(0,...selected.map(placeFame)),length=outline(request,selected);
  const pool=places.filter(p=>checked.has(p.id)),byId=new Map(pool.map(p=>[p.id,p]));
  if(!pool.some(p=>!failed.has(p.id)&&placeFame(p)>=famous+COMFORT.fameStep))return null;
  const kept=selected.filter(p=>pinned.has(p.id)).map(p=>p.id);
  for(const ids of highlightSequences(request,pool,failed,pinned,attempted,trip)) {
    const stops=ids.map(id=>byId.get(id)),line=outline(request,stops);
    if(Math.max(...stops.map(placeFame))>=famous+COMFORT.fameStep&&line>length&&line<=length*COMFORT.longerRatio&&
      stops.length>=Math.min(selected.length,trip?.days??2)&&ids.filter(id=>pinned.has(id)).every((id,i)=>id===kept[i]))return stops;
  }
  return null;
}
