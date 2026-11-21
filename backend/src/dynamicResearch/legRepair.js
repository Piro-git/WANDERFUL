import {measureBacktracking} from '../llmPlanning/backtrackingGeometry.js';
import {BIKE_ROUTE_PATH_DETAILS,validateRouteRequest} from '../routing/routeValidation.js';
import {LLM_FIRST_PLANNING_POLICY_V1} from '../llmPlanning/llmFirstPlanningPolicy.js';
import {distanceMeters} from './places.js';
import {measuredWayShares} from './wayShares.js';

// Leg repair: when a walking route retraces its own way or runs mostly on streets and no
// mapped trail junction is known (for example while public Overpass is down), one of
// GraphHopper's own alternative paths between the ends of the weakest leg replaces that leg.
// Every piece is GraphHopper geometry between the same snapped points, and the repaired route
// passes the same checks as any other. This also works with three stops, where a free-plan
// request has no room for another via point.
// Limits: alternative_route allows at most 3 paths and a weight factor up to 2 (used here).
// A route that shares its way across several legs can need two replaced legs (two probes).
export const LEG_REPAIR=Object.freeze({maxPaths:3,maxWeightFactor:2,maxShareFactor:0.6,
  minimumGain:0.05,repeatTolerance:0.25,streetTolerance:0.4,maximumDetourRatio:1.25,rounds:2});

// The geometry behind a measured result, kept out of every serialized result: the circuit
// router reads it to locate the weak leg, nothing else sees it.
const measuredGeometry=new WeakMap();
export function rememberGeometry(result,response) {
  const path=response?.paths?.[0];
  if(result&&typeof result==='object'&&Array.isArray(path?.points?.coordinates))measuredGeometry.set(result,response);
  return result;
}
// The single-path provider response a result was measured from, or null.
export const responseOf=result=>(result&&typeof result==='object'?measuredGeometry.get(result):null)??null;

const latLon=c=>({latitude:c[1],longitude:c[0]});
const polylineMeters=coordinates=>{let total=0;for(let i=1;i<coordinates.length;i++)total+=distanceMeters(latLon(coordinates[i-1]),latLon(coordinates[i]));return total;};
const repeatedMeters=coordinates=>{const m=measureBacktracking(coordinates.map(latLon));return m.complete?m.repeatedLengthMeters:null;};

// Leg boundaries from GraphHopper's "via reached" instructions (sign 5): one per stop.
export function legBoundaries(path,waypointCount) {
  const coordinates=path?.points?.coordinates;
  if(!Array.isArray(coordinates)||coordinates.length<2||!Array.isArray(path.instructions))return null;
  const vias=path.instructions.filter(i=>i?.sign===5).map(i=>i.interval?.[0]);
  if(vias.length!==waypointCount-2||vias.some(v=>!Number.isInteger(v)||v<=0||v>=coordinates.length-1))return null;
  const bounds=[0,...vias,coordinates.length-1];
  return bounds.every((b,i)=>i===0||b>bounds[i-1])?bounds:null;
}
const sliceRows=(rows,from,to)=>Array.isArray(rows)?rows.filter(r=>r[1]>from&&r[0]<to).map(r=>[Math.max(r[0],from)-from,Math.min(r[1],to)-from,r[2]]):undefined;
function legPath(path,from,to) {
  return {points:{coordinates:path.points.coordinates.slice(from,to+1)},
    details:{road_class:sliceRows(path.details?.road_class,from,to),surface:sliceRows(path.details?.surface,from,to)}};
}
// Street or street-plus-paved-footway metres, as the circuit character weighs them.
function builtMeters(path) {
  const shares=measuredWayShares(path,true);
  const share=shares?.builtWays??shares?.street;
  return Number.isFinite(share)?share*polylineMeters(path.points.coordinates):null;
}

// The leg to replace: for a retraced route the leg with the most length shared with itself
// or another leg (the later of two equal legs, usually the way back); for a street-heavy
// route the leg with the most street metres.
export function weakestLeg(path,waypointCount,kind,{exclude=[]}={}) {
  const bounds=legBoundaries(path,waypointCount);
  if(!bounds)return null;
  const legs=bounds.slice(1).map((to,i)=>({index:i,from:bounds[i],to,path:legPath(path,bounds[i],to)}));
  let scores;
  if(kind==='repeat') {
    const own=legs.map(l=>repeatedMeters(l.path.points.coordinates));
    if(own.some(v=>v===null))return null;
    scores=legs.map((l,i)=>own[i]+legs.reduce((sum,other,j)=>{
      if(i===j)return sum;
      const both=repeatedMeters([...l.path.points.coordinates,...other.path.points.coordinates]);
      return sum+(both===null?0:Math.max(0,both-own[i]-own[j]));
    },0));
  } else scores=legs.map(l=>builtMeters(l.path));
  let best=null;
  legs.forEach((l,i)=>{if(!exclude.includes(i)&&Number.isFinite(scores[i])&&scores[i]>0&&(!best||scores[i]>=best.score))best={...l,score:scores[i]};});
  return best;
}

// One provider call: GraphHopper's alternative paths between the ends of the weak leg.
export function createLegAlternativeProbe({provider}) {
  return async({request,from,to},{signal}={})=>{
    const routeRequest=validateRouteRequest({profile:request.intent.activityType==='biking'?'bike':'foot',routeType:'pointToPoint',
      points:[from,to],algorithm:'alternative_route',alternativeRoute:{maxPaths:LEG_REPAIR.maxPaths,maxWeightFactor:LEG_REPAIR.maxWeightFactor,maxShareFactor:LEG_REPAIR.maxShareFactor},
      locale:request.locale??'en',includeElevation:true,includeInstructions:true,includePathDetails:['surface','road_class',...(request.intent.activityType==='biking'?BIKE_ROUTE_PATH_DETAILS:['hike_rating'])]});
    const response=await provider.route(routeRequest,{signal,unsimplifiedGeometry:true});
    return Array.isArray(response?.paths)?response.paths:[];
  };
}

// GraphHopper's statistics for a stretch of a path: distance and time are its instruction
// sums, ascent and descent the sums over its unsimplified 3D points, as GraphHopper counts them.
function stretch(instructions,coordinates,from,to) {
  let distance=0,time=0,ascend=0,descend=0;
  for(const i of instructions)if(i.interval[0]>=from&&i.interval[1]<=to&&i.interval[1]>i.interval[0]){distance+=i.distance;time+=i.time;}
  for(let k=from+1;k<=to;k++){const e=coordinates[k][2]-coordinates[k-1][2];if(e>0)ascend+=e;else descend-=e;}
  return {distance,time,ascend,descend};
}
const shiftRows=(rows,offset)=>rows.map(r=>[r[0]+offset,r[1]+offset,r[2]]);
// Path details with the leg's rows replaced by the alternative's, joined at the leg ends.
function stitchRows(rows,altRows,from,to,altLast) {
  if(!Array.isArray(rows)||!Array.isArray(altRows))return undefined;
  const delta=altLast-(to-from);
  return [...rows.filter(r=>r[0]<from).map(r=>[r[0],Math.min(r[1],from),r[2]]),...shiftRows(altRows,from),
    ...rows.filter(r=>r[1]>to).map(r=>[Math.max(r[0],to)+delta,r[1]+delta,r[2]])];
}

// The measured path with one leg replaced by a GraphHopper alternative between the same
// snapped points, or null when the pieces do not join or lack 3D points.
export function stitchLeg(path,leg,alternative) {
  const coordinates=path.points.coordinates,alt=alternative?.points?.coordinates;
  if(!Array.isArray(alt)||alt.length<2||!Array.isArray(alternative.instructions)||
    [coordinates,alt].some(c=>c.some(p=>p.length!==3||!Number.isFinite(p[2]))))return null;
  // The alternative starts and ends where the leg does (both are GraphHopper snaps of the same points).
  if(distanceMeters(latLon(alt[0]),latLon(coordinates[leg.from]))>5||distanceMeters(latLon(alt.at(-1)),latLon(coordinates[leg.to]))>5)return null;
  const altLast=alt.length-1,delta=altLast-(leg.to-leg.from);
  const joined=[...coordinates.slice(0,leg.from+1),...alt.slice(1,-1),...coordinates.slice(leg.to)];
  const before=path.instructions.filter(i=>i.interval[1]<=leg.from);
  // An inserted loop (from === to) keeps the stop's own "via reached" instruction before it.
  const inserted=leg.from===leg.to;
  const after=path.instructions.filter(i=>i.interval[0]>=leg.to&&!(inserted&&i.interval[1]===leg.to)).map(i=>({...i,interval:[i.interval[0]+delta,i.interval[1]+delta]}));
  // A round trip's own generated via points are not stops of this route.
  const middle=alternative.instructions.filter(i=>i.sign!==4&&!(i.sign===5&&i.interval[0]===i.interval[1]))
    .map(i=>({...i,interval:[i.interval[0]+leg.from,i.interval[1]+leg.from]}));
  if(before.length+after.length+middle.length<2)return null;
  const old=stretch(path.instructions,coordinates,leg.from,leg.to),added=stretch(alternative.instructions,alt,0,altLast);
  const details=Object.fromEntries(Object.entries(path.details??{}).map(([k,rows])=>[k,stitchRows(rows,alternative.details?.[k],leg.from,leg.to,altLast)]).filter(([,rows])=>rows));
  let ascend=0,descend=0;
  for(let k=1;k<joined.length;k++){const e=joined[k][2]-joined[k-1][2];if(e>0)ascend+=e;else descend-=e;}
  return {...path,distance:path.distance-old.distance+added.distance,time:path.time-old.time+added.time,ascend,descend,
    points:{type:'LineString',coordinates:joined},instructions:[...before,...middle,...after],details};
}

// The stitched path for the alternative that measurably reduces the weakness within the
// requested distance, with its shares, or null. `current` holds the measured shares; `done`
// says the weakness is gone, otherwise another leg may still be replaced.
// `measuredDistance` is the route before any repair, so two replaced legs never add up two detours.
export function chooseLegAlternative({request,path,leg,alternatives,kind,current,measuredDistance=path.distance}) {
  const target=request.intent.targetDistanceKm,maximum=request.constraints?.maximumDistanceKm;
  let best=null;
  for(const alternative of alternatives) {
    const stitched=stitchLeg(path,leg,alternative);
    if(!stitched)continue;
    const d=stitched.distance;
    if((Number.isFinite(target)&&target>0&&(d<target*800||d>target*1300))||(Number.isFinite(maximum)&&d>maximum*1000)||
      (request.intent.routeType!=='loop'&&d>measuredDistance*LEG_REPAIR.maximumDetourRatio))continue;
    const repeated=repeatedMeters(stitched.points.coordinates),total=polylineMeters(stitched.points.coordinates);
    const repeat=repeated===null||!(total>0)?null:repeated/total;
    const built=builtMeters(stitched),share=Number.isFinite(built)&&total>0?built/total:null;
    if(kind==='repeat'&&!(Number.isFinite(repeat)&&(!Number.isFinite(current.repeat)||repeat<=current.repeat-LEG_REPAIR.minimumGain)))continue;
    if(kind==='street'&&!(Number.isFinite(share)&&Number.isFinite(current.built)&&share<=current.built-LEG_REPAIR.minimumGain&&
      (!Number.isFinite(repeat)||repeat<=Math.max(LEG_REPAIR.repeatTolerance,current.repeat??0))))continue;
    const score=kind==='repeat'?repeat:share;
    if(!best||score<best.score)best={score,path:stitched,current:{repeat,built:share},
      done:kind==='repeat'?repeat<=LEG_REPAIR.repeatTolerance:share<=LEG_REPAIR.streetTolerance};
  }
  return best;
}

// Loop extension: a loop far below the requested distance (its stops lie close together) gets a
// GraphHopper round trip inserted at one stop, so the walk reaches the asked length without
// leaving out or adding stops. The round trip starts and ends at that stop's snapped point;
// the extended route passes every route check again.
// repeatLimit is the loop retracing limit every route check applies.
export const LOOP_EXTENSION=Object.freeze({shortRatio:0.8,aimRatio:0.9,minimumMeters:1000,seeds:[11,29],
  repeatLimit:LLM_FIRST_PLANNING_POLICY_V1.limits.maximumLoopBacktrackingRatio});
export function createLoopExtensionProbe({provider}) {
  return async({request,at,distanceMeters,seed},{signal}={})=>{
    const routeRequest=validateRouteRequest({profile:request.intent.activityType==='biking'?'bike':'foot',routeType:'loop',points:[at],
      algorithm:'round_trip',roundTrip:{distanceMeters:Math.round(distanceMeters),seed},
      locale:request.locale??'en',includeElevation:true,includeInstructions:true,includePathDetails:['surface','road_class',...(request.intent.activityType==='biking'?BIKE_ROUTE_PATH_DETAILS:['hike_rating'])]});
    const response=await provider.route(routeRequest,{signal,unsimplifiedGeometry:true});
    return Array.isArray(response?.paths)?response.paths:[];
  };
}
// The round trip to ask for, or null when the loop is not clearly too short.
export function extensionDistance(request,path) {
  const target=request.intent.targetDistanceKm;
  if(request.intent.routeType!=='loop'||!(target>0)||!(path?.distance>0)||path.distance>=target*1000*LOOP_EXTENSION.shortRatio)return null;
  const missing=(target*1000-path.distance)*LOOP_EXTENSION.aimRatio;
  return missing>=LOOP_EXTENSION.minimumMeters?missing:null;
}
// The extended path within the requested distance with the least retraced share, or null.
export function chooseLoopExtension({request,path,at,loops}) {
  const target=request.intent.targetDistanceKm,maximum=request.constraints?.maximumDistanceKm;
  let best=null;
  for(const loop of loops) {
    const stitched=stitchLeg(path,{from:at,to:at},loop);
    if(!stitched)continue;
    const d=stitched.distance;
    if(d<target*800||d>target*1300||(Number.isFinite(maximum)&&d>maximum*1000))continue;
    const repeated=repeatedMeters(stitched.points.coordinates),total=polylineMeters(stitched.points.coordinates);
    const repeat=repeated===null||!(total>0)?null:repeated/total;
    if(!Number.isFinite(repeat)||repeat>=LOOP_EXTENSION.repeatLimit)continue;
    if(!best||repeat<best.repeat)best={repeat,path:stitched,insertedMeters:stitched.distance-path.distance};
  }
  return best;
}
