import {statedDurationDays,statesSingleDay} from '../parseIntent.js';
import {initialPlaceSearch} from './selectionHints.js';
import {distanceMeters} from './places.js';
import {matchesKind,requestedWishKinds,requiredWishKinds,sameName} from './wishCoverage.js';
import {automaticSacLimit,wantsGentle} from './pathDifficulty.js';
import {placeFame} from './knownHighlights.js';

// Older apps verify at most three stops. A newer app announces that it accepts
// more on a trip of several days: two for each day, six in total.
export const TRIP_STOPS=Object.freeze({standard:3,perDay:2,maximum:6,feature:'six_trip_stops'});
export function stopLimit(request) {
  if(!request.clientFeatures?.includes(TRIP_STOPS.feature))return TRIP_STOPS.standard;
  const trip=hikingTrip(request);
  return trip?.mode==='multi_day'?Math.min(TRIP_STOPS.maximum,Math.max(TRIP_STOPS.standard,trip.days*TRIP_STOPS.perDay)):TRIP_STOPS.standard;
}
// How far a trip can reach in straight lines from place to place. Walked paths
// are longer than these lines. Phase 35 measured 1.4 to 1.5 times across the
// Harz. A usual day is a planning assumption only and never a promised stage.
export const PATH_WINDING=1.45;
const DAY_KM=Object.freeze({easy:14,moderate:20,hard:24}),MAXIMUM_REACH_METERS=300000;
export function tripReachMeters(request,trip) {
  const direct=request.end?distanceMeters(request.anchor,request.end):0;
  const easy=wantsGentle(request)||request.understanding?.companions?.some(c=>['children','seniors','beginners'].includes(c));
  const target=request.intent.targetDistanceKm,maximum=request.constraints?.maximumDistanceKm;
  const planned=target>0?target:trip.mode==='multi_day'?trip.days*DAY_KM[easy?'easy':request.intent.difficulty??'moderate']:Math.max(10,direct*1.4/1000);
  const reach=Math.max(planned*1000/PATH_WINDING,direct*1.1);
  return Math.round(Math.min(reach,maximum>0?maximum*1000:Infinity,MAXIMUM_REACH_METERS));
}

// Schema 3 carries the app's multi-day choice in the prompt, including a
// one-day override. This is planning context only, never a new size constraint.
function tripLength(request) {
  const {prompt}=request;
  if(request.intent.routeType!=='pointToPoint'||statesSingleDay(prompt)||/\b(?:ohne übernachtung|no overnight|without overnight)\b/iu.test(prompt))return null;
  const multiDayConfirmed=/\b(?:multi[ -]?day|mehrtägig\w*|mehrtagestour|overnight stays?|mit übernachtung)\b/iu.test(prompt);
  const days=statedDurationDays(prompt,{multiDayConfirmed});
  return days===null?null:{days};
}

export function hikingTrip(request) {
  if(request.intent.activityType!=='hiking')return null;
  const length=tripLength(request);
  const trail=!!request.understanding?.namedTrails?.length;
  const fixed=!!request.understanding?.mustVisitPlaces?.length;
  const distances=[request.intent.targetDistanceKm,request.constraints?.maximumDistanceKm];
  const durations=[request.preferences?.targetDurationMinutes,request.constraints?.maximumDurationMinutes];
  const small=distances.some(km=>km>0&&km<=8)||durations.some(minutes=>minutes>0&&minutes<=120);
  if(!length&&!trail&&small&&!fixed)return {mode:'local'};
  const flexible=request.preferences?.distanceOrigin==='planner_suggestion'||
    ![...distances,...durations].some(Number.isFinite);
  if(!length&&!trail&&(fixed||!flexible))return null;
  return {
    mode:length?'multi_day':trail?'named_trail':'explore',
    ...(length??{}),
    ...(request.locationName?{startName:request.locationName}:{}),
    ...(request.end&&request.endLocationName?{endName:request.endLocationName}:{}),
    instruction:'Build one coherent outing around the resolved endpoints. Compare a distinctive local highlight with a more direct option. Prefer varied, well-spaced places that fit the party and the requested effort. Use named trails as leads only. Keep user requirements first, never turn suggestions into requirements. Use mapped IDs only. Respect missing evidence.'+
      (length?' Spread highlights along the journey. Distinguish total and per-day wishes. Review the measured effort for the whole trip. Preserve the remaining category lookup for overnight research when sufficient highlights are known. No individual stage, overnight stop or transport connection is confirmed.':'')
  };
}

// A broad trip with no POI categories would otherwise spend a model turn
// deciding what to search for. Keep the existing radius, corridor and caps.
// Do not change request.preferences or claim that any extra kind was requested.
export function tripDiscovery(request,trip) {
  const search=categorySearch(request,trip);
  // A search ordered by category finds what lies beside the direct line. The
  // sights people travel for can be a day's walk away from it.
  if(!search||trip?.mode!=='multi_day'||!request.end)return search;
  return {...search,known:{from:request.anchor,to:request.end,reachMeters:tripReachMeters(request,trip),maximumSac:automaticSacLimit(request)}};
}
function categorySearch(request,trip) {
  const explicit=initialPlaceSearch(request);
  if(!trip||trip.mode==='local'||explicit)return explicit;
  const kinds=['viewpoint','waterfall','lake','gorge','rock'];
  if(request.intent.difficulty!=='easy'&&!request.understanding?.companions?.some(c=>['stroller','wheelchair'].includes(c)))kinds.push('peak');
  return initialPlaceSearch({...request,preferences:{...request.preferences,desiredFeatures:kinds}});
}

// A long list sorted by prominence can be clustered around one town. Compare
// options near the start, middle and end across the full disclosed registry.
// Relative position is the projection onto the chord between endpoints via
// the cosine rule. These groups are neither daily stages nor routing targets.
export function corridorOptions(request,places,failedPlaces) {
  const direct=distanceMeters(request.anchor,request.end);
  if(direct<500)return null;
  const required=requiredWishKinds(request),wishes=requestedWishKinds(request);
  const trip=hikingTrip(request),reach=trip?.mode==='multi_day'?tripReachMeters(request,trip):0;
  const groups=[[],[],[]];
  for(const p of places) {
    if(!p.source||failedPlaces.has(p.id)||p.access?.state==='excluded'||p.routingRole==='shaping')continue;
    const start=distanceMeters(request.anchor,p.coordinate),end=distanceMeters(p.coordinate,request.end);
    if(Math.min(start,end)<100)continue;
    const progress=(start**2+direct**2-end**2)/(2*direct**2);
    // A known sight can lie a little before the start or behind the end.
    const fame=start+end<=reach?placeFame(p):0;
    if(!fame&&(progress<0||progress>1))continue;
    const extra=Math.max(0,start+end-direct);
    if(request.constraints?.maximumDistanceKm!=null&&direct+extra>1000*request.constraints.maximumDistanceKm)continue;
    const named=request.understanding?.mustVisitPlaces?.some(name=>sameName(name,p.name));
    const matches=kind=>matchesKind(kind,p.category);
    const priority=named?0:[...required].some(matches)?1:wishes.some(matches)?2:3;
    groups[Math.max(0,Math.min(2,Math.floor(progress*3)))].push({id:p.id,category:p.category,priority,fame,extra});
  }
  const options=groups.map(group=>{
    group.sort((a,b)=>a.priority-b.priority||b.fame-a.fame||a.extra-b.extra);
    const [first,...rest]=group;
    if(!first)return [];
    const second=rest[0];
    const other=rest.find(p=>p.category!==first.category&&p.priority===second.priority)??second;
    return [first,other].filter(Boolean).map(p=>p.id);
  });
  return {early:options[0],middle:options[1],late:options[2],
    instruction:'Optional comparisons by straight-line position only. No path, visit or stage is established. Use all records for mandatory stops and access checks. Empty groups can reflect limited search coverage.'};
}
