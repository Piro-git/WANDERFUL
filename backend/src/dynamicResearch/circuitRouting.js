import {connectedTurns,loopRanks,loopNetworks} from './loopTopology.js';
import {plausibleLoop,walkGraphs,walkingLoops} from './walkingLoops.js';
import {automaticSacLimit,wantsGentle} from './pathDifficulty.js';
import {distanceMeters,validCoordinate} from './places.js';
import {promptLanguage,requestedWishKinds,routeApproach,sameName,withoutProfileWishes} from './wishCoverage.js';
import {measuredPavedShare,measuredWayShares} from './wayShares.js';
import {createDynamicItineraryRouter,prefersNaturalSurface,prefersTrailWays,routingTargetForPlace} from './routing.js';
import {LEG_REPAIR,LOOP_EXTENSION,chooseLegAlternative,chooseLoopExtension,extensionDistance,legBoundaries,responseOf,weakestLeg} from './legRepair.js';
import {waterfallApproachOffset} from './waterfallApproach.js';
import {betterBikeCharacter,bikeRouteCharacter,bikeWeaknesses,lessRepeatedBikeCharacter} from '../routing/cycling/bikeSelection.js';

// Failures that name the unreachable stop, so leaving it out is a precise repair.
const BIKE_TRIM_REASONS=Object.freeze(['waypoint_snap_exceeded','waypoint_not_reached','place_approach_too_far']);
export const CIRCUIT_LIMITS=Object.freeze({candidates:3,targets:12,intermediatePoints:3,reservedRouteCalls:2});
// A hiking circuit with more than this measured share on streets is kept only as a fallback
// while a distinct sourced circuit can still be tried; the materially better accepted one wins.
export const STREET_HEAVY_SHARE=0.4;

export function measuredStreetShare(path) {
  return measuredWayShares(path, false)?.street ?? null;
}
// Measured weaknesses that make an accepted hiking circuit worth one more distinct attempt.
// Thresholds are selection heuristics over GraphHopper measurements, never claims about a
// route: an accepted route is always kept, and the limits of the route check are unchanged.
// A loop may retrace up to 45 % before it is rejected; above a quarter it is a weak loop.
// 50 m of climb per km (500 m on 10 km) is not what "easy" or "not steep" asks for.
export const ROUTE_CHARACTER=Object.freeze({repeatHeavyRatio:0.25,steepGainPerKm:50,shareStep:0.05,gainStep:10});
const known=value=>Number.isFinite(value)?value:null;
export function routeCharacter(measured,request) {
  // Rides are judged by surface for their bike type, traffic and pushing, not by street share.
  if(request.intent?.activityType==='biking')return bikeRouteCharacter(measured,request);
  const meters=known(measured.statistics?.distanceMeters),gain=known(measured.statistics?.elevationGainMeters),target=known(request.intent?.targetDistanceKm);
  const ways = measuredWayShares(measured.path, prefersTrailWays(request));
  return {street:ways?.street??null,builtWays:ways?.builtWays??null,repeat:known(measured.metrics?.backtrackingRatio),
    paved:prefersNaturalSurface(request)?measuredPavedShare(measured.path):null,
    gainPerKm:wantsGentle(request)&&meters>0&&gain!==null?gain/(meters/1000):null,
    deviation:target>0&&meters!==null?Math.abs(meters-target*1000)/(target*1000):null};
}
export const characterWeaknesses=c=>c.kind==='bike'?bikeWeaknesses(c):[c.gainPerKm!==null&&c.gainPerKm>ROUTE_CHARACTER.steepGainPerKm&&'steep',
  (c.builtWays??c.street)>STREET_HEAVY_SHARE&&'street',c.paved>STREET_HEAVY_SHARE&&'paved',c.repeat!==null&&c.repeat>ROUTE_CHARACTER.repeatHeavyRatio&&'repeat'].filter(Boolean);
// True when a is materially better than b. Compared in fixed steps so a few metres never
// decide, in the order the user feels them: asked-for gentleness, streets, retraced path,
// then requested surface preference and distance fit (both already inside the accepted range). Unknown is never a difference.
export function betterCharacter(a,b) {
  if(a.kind==='bike'||b.kind==='bike')return a.kind==='bike'&&b.kind==='bike'&&betterBikeCharacter(a,b);
  for(const [key,step] of [['gainPerKm',ROUTE_CHARACTER.gainStep],['builtWays',ROUTE_CHARACTER.shareStep],['street',ROUTE_CHARACTER.shareStep],['repeat',ROUTE_CHARACTER.shareStep],['paved',ROUTE_CHARACTER.shareStep],['deviation',ROUTE_CHARACTER.shareStep]]) {
    if(!Number.isFinite(a[key])||!Number.isFinite(b[key]))continue;
    const x=Math.floor(a[key]/step+1e-9),y=Math.floor(b[key]/step+1e-9);
    if(x!==y)return x<y;
  }
  return false;
}
// Keep the original unless the detour addresses a measured weakness without
// losing known evidence or materially worsening another walking preference.
function improvesDetour(before,after) {
  const step=ROUTE_CHARACTER.shareStep;
  for(const key of ['gainPerKm','street','builtWays','repeat','paved']) {
    if(!Number.isFinite(before[key]))continue;
    const tolerance=key==='gainPerKm'?ROUTE_CHARACTER.gainStep:step;
    if(!Number.isFinite(after[key])||after[key]-before[key]>=tolerance)return false;
  }
  return characterWeaknesses(before).some(kind=>{
    if(kind==='steep')return false;
    const base=kind==='street'?before.builtWays??before.street:before[kind];
    const next=kind==='street'?after.builtWays:after[kind];
    return Number.isFinite(next)&&base-next>=step;
  });
}
// The same stops with another way back. Worth it when clearly less is walked twice
// or the asked distance fits better, without more streets or an unwanted climb.
export const LOOP_RETURN=Object.freeze({repeat:0.15,deviation:0.15,minimumGain:0.1});
const wantsReturn=c=>c.repeat>LOOP_RETURN.repeat||c.deviation>LOOP_RETURN.deviation;
export function betterReturn(before,after,longer=1) {
  const cost=c=>(c.repeat??0)+0.5*(c.builtWays??c.street??0)+(c.deviation??0);
  if(before.gainPerKm!==null&&!(after.gainPerKm-before.gainPerKm<ROUTE_CHARACTER.gainStep))return false;
  return cost(before)-cost(after)-(before.deviation===null?0.5*Math.max(0,longer-1):0)>=LOOP_RETURN.minimumGain;
}
const samePoint=(a,b)=>a.latitude===b.latitude&&a.longitude===b.longitude;
// An approach is a different measurement than routing to the original place.
const keyOf=stops=>JSON.stringify(stops.map(p=>p.waterfallApproach?`${p.id}@${p.waterfallApproach.id}`:p.bikeApproach?`${p.id}@bike_network_point`:p.id));
const cancelled=()=>Object.assign(new Error('request_cancelled'),{code:'request_cancelled'});

// This is a bounded proposal builder, not an OSM path solver. Only GraphHopper
// can demonstrate a connection. All targets retain their exact source position.
export function circuitShapingPlaces(registered,activityType) {
  const found=new Map(),conflicting=new Set();
  const permitted=e=>['yes','designated','permissive'].includes(e.activityAccess??e.access);
  // Untagged trails count only for walking, only as trails, and never as documented access.
  const impliedTrail=e=>activityType!=='biking'&&['path','track','bridleway'].includes(e.highway)&&
    [undefined,null,'yes','designated','permissive'].includes(e.activityAccess??e.access);
  const relationships={shared_node_on_documented_paths:permitted,shared_node_on_trail_paths:impliedTrail};
  for(const place of registered)for(const t of place.access?.routingTargets??[]) {
    const node=t.evidence?.find(e=>e.id===t.osmId),usable=relationships[t.relationship];
    const ways=usable&&Array.isArray(t.evidence)?t.evidence.filter(e=>/^osm:way:[1-9]\d*$/.test(e.id)&&usable(e)&&
      Array.isArray(e.nodeIds)&&e.nodeIds.includes(Number(t.osmId?.split(':').at(-1)))):[];
    const implied=t.relationship==='shared_node_on_trail_paths';
    if(t.activityType!==activityType||!/^osm:node:[1-9]\d*$/.test(t.osmId)||!usable||(implied&&!t.trailJunction)||
      !validCoordinate(t.coordinate)||!validCoordinate(node?.coordinate)||!samePoint(t.coordinate,node.coordinate)||
      ways.length<2||new Set(ways.map(w=>w.id)).size<2||
      t.evidence.some(e=>!Number.isSafeInteger(e.version)||e.version<1||!Number.isFinite(Date.parse(e.snapshotAt))))continue;
    const existing=found.get(t.osmId);
    if(existing&&!samePoint(existing.coordinate,t.coordinate)){conflicting.add(t.osmId);continue;}
    if(existing&&t.origin!=='nearby_paths')delete existing.origin;
    if(!existing)found.set(t.osmId,{id:t.osmId,coordinate:structuredClone(t.coordinate),...(t.origin==='nearby_paths'?{origin:'nearby_paths'}:{}),
      source:{provider:'openstreetmap',url:node.url,version:node.version,snapshotAt:node.snapshotAt},
      ...(t.trailJunction ? {trailJunction:true} : {}),routingRole:'shaping',
      access:{state:implied?'unknown':'documented',...(implied?{reason:'trail_class_without_access_tag'}:{}),target:null,evidence:structuredClone(t.evidence)}});
    if(!existing)for(const map of [loopNetworks,walkGraphs])if(map.has(t))map.set(found.get(t.osmId),map.get(t));
  }
  return [...found.values()].filter(p=>!conflicting.has(p.id));
}
const length=points=>points.slice(1).reduce((s,p,i)=>s+distanceMeters(points[i],p),0);
function permutations(values) {
  if(values.length<2)return [values];
  return values.flatMap((p,i)=>permutations(values.filter((_,j)=>i!==j)).map(rest=>[p,...rest]));
}
function shapeScore(anchor,stops,target) {
  const points=[anchor,...stops.map(routingTargetForPlace),anchor],perimeter=length(points);
  const rad=Math.PI/180,xy=p=>{
    const lon=((p.longitude-anchor.longitude+540)%360)-180;
    return [lon*rad*6371000*Math.cos(anchor.latitude*rad),(p.latitude-anchor.latitude)*rad*6371000];
  };
  const coords=points.map(xy);
  const area=Math.abs(coords.slice(1).reduce((s,q,i)=>s+coords[i][0]*q[1]-q[0]*coords[i][1],0))/2;
  // Ranking hints only. Collinear points remain eligible and no chord becomes a
  // claimed walking distance, connectivity test or positive visit measurement.
  return {perimeter,score:area/Math.max(perimeter**2,1)-(target?Math.abs(perimeter-target*0.7)/target*0.1:0)};
}
export function allowsJunctionLoop(request) {
  const {intent,understanding}=request;
  return request.allowJunctionLoop===true&&intent.activityType==='hiking'&&intent.routeType==='loop'&&
    Number.isFinite(intent.targetDistanceKm)&&intent.targetDistanceKm>=2&&intent.targetDistanceKm<=20&&
    prefersTrailWays(request)&&!!understanding&&!understanding.mustVisitPlaces?.length&&!understanding.namedTrails?.length&&
    !understanding.requiredWishKinds?.length&&!requestedWishKinds(withoutProfileWishes(request)).length;
}

// The woods and the water are surroundings, not places. The way itself can answer them.
export function loopWish(request) {
  const named=pattern=>[request.preferences?.desiredFeatures,request.understanding?.wishes].map(list=>(list??[]).some(f=>pattern.test(String(f).trim())));
  const [forest,water]=[named(/^(forest|wald)$/i),named(/^(water|wasser)$/i)];
  const saved=request.preferences?.preferenceOrigin==='saved_profile';
  return {forest:forest.includes(true),water:water.includes(true),habit:saved&&!forest[1]&&!water[1],kinds:saved?requestedWishKinds(request):[]};
}
// A loop that keeps too little to the water does not answer a wish for it.
export const WATER_LOOP_SHARE=0.15;

// A loop without named stops needs two independent turns. Keep a bounded
// sample across directions before scoring pairs, even in a dense path network.
// Chords only rank proposals. The normal router measures and checks every leg.
export function junctionCircuits(request,allPlaces,history=[]) {
  const target=request.intent.targetDistanceKm*1000;
  if(!allowsJunctionLoop(request))return [];
  const settled=allPlaces.filter(settledTurn),shapingPlaces=settled.length>1?settled:allPlaces;
  const wish=loopWish(request),walked=mappedLoops(request,shapingPlaces,target,history,wish);
  if(wish.water&&!wish.habit)return walked.filter(loop=>loop.water>=WATER_LOOP_SHARE);
  if(walked.length===CIRCUIT_LIMITS.candidates)return walked;
  // Without a usable walking network, or beyond its few options, estimate from
  // the distribution of junctions as before.
  const estimated=estimatedCircuits(request,shapingPlaces,target,history).filter(e=>!walked.some(w=>w.key===e.key)&&
    plausibleLoop({anchor:request.anchor,target,stops:e.stops}));
  return [...walked,...estimated].slice(0,CIRCUIT_LIMITS.candidates);
}
// Routers update their map later than OpenStreetMap. A fork first mapped in the
// last weeks may not exist there yet, and the route then turns somewhere else.
function settledTurn(p) {
  const node=p.access?.evidence?.find(e=>e.id===p.id);
  const age=Date.parse(p.source?.snapshotAt)-Date.parse(node?.updatedAt);
  return !(p.source?.version===1&&age<60*86400000);
}
const plainWalk=request=>!wantsGentle(request)&&!request.preferences?.avoidFeatures?.length&&
  !request.constraints?.hardAvoidances?.length&&!request.understanding?.companions?.length;
function mappedLoops(request,places,target,history,wish) {
  return walkingLoops({anchor:request.anchor,target,places,history,wish,gentle:!plainWalk(request),maximumSac:plainWalk(request)?automaticSacLimit(request):1,
    maximum:(request.constraints?.maximumDistanceKm??Infinity)*1000
  }).map(({stops,pins,water})=>({stops,key:keyOf(stops),shaped:true,pins,water}));
}
function estimatedCircuits(request,shapingPlaces,target,history) {
  const {anchor}=request;
  const connected=connectedTurns(anchor,shapingPlaces);
  const last=history.at(-1),miss=history.findLast(h=>h.distance>0);
  // Infer a better triangle size from a measured miss. Bound the adjustment
  // because the next corridor need not have the same trail winding.
  const scale=miss?Math.max(0.7,Math.min(1.25,target/miss.distance)):1;
  const aim=miss?Math.max(0.46,Math.min(0.87,miss.perimeter*scale/target)):0.7;
  const sectors=Array.from({length:16},()=>[]);
  for(const p of shapingPlaces) {
    if(!p.trailJunction)continue;
    const d=distanceMeters(anchor,p.coordinate);
    if(d<target*0.14*Math.min(1,scale)||d>target*0.36)continue;
    const east=((p.coordinate.longitude-anchor.longitude+540)%360-180)*Math.cos(anchor.latitude*Math.PI/180);
    const bearing=Math.atan2(east,p.coordinate.latitude-anchor.latitude);
    const sector=sectors[Math.floor((bearing/Math.PI+1)*8)%16];
    sector.push({p,error:Math.abs(d-target*0.25*scale)});
  }
  const sample=sectors.flatMap(list=>{
    list.sort((a,b)=>a.error-b.error||a.p.id.localeCompare(b.p.id));
    const pool=list.slice(0,loopNetworks.has(shapingPlaces[0])?6:3);
    for(const entry of list.filter(x=>connected.has(x.p.id)).slice(0,2))
      if(!pool.includes(entry))pool.push(entry);
    return pool.map(x=>x.p);
  });
  const maximum=(request.constraints?.maximumDistanceKm??Infinity)*1000;
  // Local density of other independent junctions favours trail networks
  // with options to return a different way. It is not a forest measurement.
  const density=new Map(sample.map(p=>[p,shapingPlaces.filter(q=>q.trailJunction&&
    distanceMeters(p.coordinate,q.coordinate)<Math.min(500,target*0.09)).length]));
  const pairs=[];
  for(const [i,a] of sample.entries())for(const b of sample.slice(i+1)) {
    const stops=[a,b],{score,perimeter}=shapeScore(anchor,stops,target*aim/0.7);
    if(perimeter>maximum||perimeter<target*0.55*Math.min(1,scale)||perimeter>target*0.92||score<0.022)continue;
    const key=keyOf(stops);
    if(history.some(h=>h.key===key))continue;
    const linked=stops.every(p=>connected.has(p.id));
    const sizeError=Math.abs(perimeter/target-aim);
    const separate=history.every(h=>stops.every(p=>h.stops.every(q=>
      distanceMeters(p.coordinate,q.coordinate)>target*0.12)));
    // A broad angle gives different departure and return directions.
    const spread=distanceMeters(a.coordinate,b.coordinate)/perimeter;
    const retry=history.length?(separate?0.12:0)+(last.retrace?0.18*spread:0)-0.45*sizeError:0;
    pairs.push({stops,score:score+Math.min(density.get(a),density.get(b),40)*0.003+retry+(linked?0.10:0),key,shaped:true});
  }
  const independent=loopRanks(anchor,shapingPlaces,pairs,target,plainWalk(request));
  const priority=p=>p.score+(independent.get(p)??0)*(history.length?0.012:0.03);
  pairs.sort((a,b)=>priority(b)-priority(a)||a.key.localeCompare(b.key));
  // Keep the strongest pair first. For the remaining calls prefer pairs with
  // both turns outside the corridors already tried. A shared approach can
  // otherwise send every retry back along the same path. Sparse networks
  // retain the previous one-distinct-turn fallback.
  const distinct=[];
  for(const requireBoth of [true,false]) {
    const separation=target*(requireBoth?0.16:0.09);
    for(const pair of pairs) {
      const different=distinct.every(other=>{
        const isNewTurn=p=>other.stops.every(q=>distanceMeters(p.coordinate,q.coordinate)>separation);
        return requireBoth?pair.stops.every(isNewTurn):pair.stops.some(isNewTurn);
      });
      if(different)distinct.push(pair);
      if(distinct.length===CIRCUIT_LIMITS.candidates)return distinct;
    }
  }
  return distinct;
}

export function buildCircuitCandidates({request,places,shapingPlaces,failedIds=new Set()}) {
  const primary=places.filter(p=>!failedIds.has(p.id));
  if(!places.length)return junctionCircuits(request,shapingPlaces.filter(p=>!failedIds.has(p.id)));
  if(!primary.length)return [];
  const target=request.intent.targetDistanceKm*1000;
  const maximum=request.constraints?.maximumDistanceKm==null?null:request.constraints.maximumDistanceKm*1000;
  // This small bonus breaks close shape-score ties in favor of mapped trail
  // junctions. Required stops, the distance bound and measured checks still apply.
  const preferTrails = prefersTrailWays(request);
  const trailBonus = stops => preferTrails && stops.some(p => p.trailJunction) ? 0.025 : 0;
  const supportScore = p => shapeScore(request.anchor,[...primary,p],target).score + trailBonus([p]);
  const support=shapingPlaces.filter(p=>!failedIds.has(p.id)&&!places.some(q=>q.id===p.id||distanceMeters(routingTargetForPlace(q),p.coordinate)<100)&&
    distanceMeters(request.anchor,p.coordinate)>=100)
    .sort((a,b)=>supportScore(b)-supportScore(a)||a.id.localeCompare(b.id)).slice(0,CIRCUIT_LIMITS.targets);
  const slots=CIRCUIT_LIMITS.intermediatePoints-primary.length,sets=[[]];
  if(slots>=1)sets.push(...support.map(p=>[p]));
  if(slots>=2)for(let i=0;i<support.length;i++)for(let j=i+1;j<support.length;j++)sets.push([support[i],support[j]]);
  const seen=new Set(),candidates=[];
  for(const extra of sets)for(const stops of permutations([...primary,...extra])) {
    // Preserve the model's highlight order; shaping points can lie before,
    // between or after them. Reversing an itinerary is not a new circuit.
    if(stops.filter(p=>p.routingRole!=='shaping').some((p,i)=>p.id!==primary[i].id))continue;
    const key=keyOf(stops),reverse=keyOf([...stops].reverse()),canonical=[key,reverse].sort()[0];
    if(seen.has(canonical))continue;seen.add(canonical);
    const rank=shapeScore(request.anchor,stops,target);
    // A chord exceeding a hard limit proves impossibility for these exact via
    // points. Below the limit still requires real routing and measurement.
    if(maximum!==null&&Number.isFinite(maximum)&&rank.perimeter>maximum)continue;
    candidates.push({stops,key,score:rank.score+trailBonus(extra),shaped:extra.length>0});
  }
  return candidates.sort((a,b)=>Number(b.shaped)-Number(a.shaped)||b.score-a.score||a.key.localeCompare(b.key));
}

// Pick one documented trail junction along the requested stop order, using the
// smallest extra chord length as a routing hint. The real detour is checked after routing.
function pointToPointDetour(request, places, shaping, maximumMeters, originalPath) {
  if (places.length >= CIRCUIT_LIMITS.intermediatePoints) return null;
  const points = [request.anchor,...places.map(routingTargetForPlace),request.end];
  const direct = length(points);
  const candidates = [];
  for (const junction of shaping) {
    if (!junction.trailJunction || points.some(p=>distanceMeters(p,junction.coordinate)<100)) continue;
    let best = null;
    for (let index = 0; index < points.length-1; index++) {
      const from = points[index], to = points[index+1];
      const chord = direct - distanceMeters(from,to) + distanceMeters(from,junction.coordinate) + distanceMeters(junction.coordinate,to);
      if (chord > maximumMeters || (best && chord >= best.chord)) continue;
      const stops = [...places.slice(0,index),junction,...places.slice(index)];
      best = {stops,key:keyOf(stops),shaped:true,chord,junction};
    }
    if (best) candidates.push(best);
  }
  return candidates.sort((a,b)=>a.chord-b.chord || a.key.localeCompare(b.key)).slice(0,CIRCUIT_LIMITS.targets)
    .find(c=>routeApproach(originalPath,c.junction.coordinate)?.distance>100);
}

function waterfallCircuit({request,places,registeredPlaces,required,shaping,measured,attemptedKeys}) {
  if(request.intent.routeType!=='loop'||!prefersTrailWays(request)||!requestedWishKinds(request).includes('waterfall'))return null;
  const missed=new Set(measured.unreachedPlaceIds??[]);
  const failed=places.filter(p=>missed.has(p.id));
  // Preserve named requirements, ordinary stops and uncertain waypoint failures.
  if(!failed.length||failed.length!==missed.size||failed.some(p=>p.category!=='waterfall'||required.has(p.id)||
    (request.understanding?.mustVisitPlaces??[]).some(name=>sameName(name,p.name))))return null;
  const survivors=places.filter(p=>!missed.has(p.id));
  const reserved=new Set([...places,...registeredPlaces].map(p=>p.id));
  const candidates=[];
  for(const waterfall of failed)for(const junction of shaping) {
    if(reserved.has(junction.id))continue;
    const offset=waterfallApproachOffset(waterfall.coordinate,junction.coordinate);
    if(offset===null)continue;
    candidates.push({waterfall,junction,offset});
  }
  candidates.sort((a,b)=>a.offset-b.offset||a.junction.id.localeCompare(b.junction.id)||a.waterfall.id.localeCompare(b.waterfall.id));
  const name=promptLanguage(request)==='de'?'Kartierter Wegknoten':'Mapped trail junction';
  for(const {waterfall,junction} of candidates.slice(0,CIRCUIT_LIMITS.targets)) {
    const node=junction.access.evidence.find(e=>e.id===junction.id);
    const point={id:junction.id,name,category:'named_place',coordinate:junction.coordinate,coordinateKind:'mapped_point',
      source:{...junction.source,license:'ODbL-1.0',attribution:'© OpenStreetMap contributors',updatedAt:node.updatedAt,retrievedAt:node.retrievedAt},
      waterfallApproach:{id:waterfall.id,name:waterfall.name,coordinate:waterfall.coordinate}};
    const kept=places.flatMap(p=>p===waterfall?[point]:survivors.includes(p)?[p]:[]);
    const circuit=buildCircuitCandidates({request,places:kept,shapingPlaces:shaping}).find(c=>!attemptedKeys.has(c.key));
    if(circuit)return circuit;
  }
  return null;
}

// Every candidate calls the existing single-itinerary validator. The planner
// reserves its attempt BEFORE invocation; durable provider charging stays intact.
// A kept ride loop that retraces more than a quarter of itself and has no bike-network shaping
// targets gets the circuits the application can measure on its own, in this order:
// GraphHopper's round trip from the start, which avoids ways it already used, and the same
// stops in circular order around the start. The round trip leaves out the planner's stops, so
// it is tried only when none of them was named, wished for or required by the user, and only for
// a client that accepts a loop without stops (clientFeatures "stop_free_loop"): the shipped app
// rejects such a loop.
export const ROUND_TRIP_SEED=11;
function circularOrder(anchor,stops) {
  // With two stops the reverse is the only other order, and a reversed loop shares its paths.
  if(stops.length<3)return null;
  const rad=Math.PI/180;
  const angle=p=>{const t=routingTargetForPlace(p);
    return Math.atan2(t.latitude-anchor.latitude,(((t.longitude-anchor.longitude+540)%360)-180)*Math.cos(anchor.latitude*rad));};
  const sorted=stops.map(p=>({p,a:angle(p)})).sort((x,y)=>x.a-y.a||x.p.id.localeCompare(y.p.id));
  // Leave and return across the widest empty sector, so the way out and the way home part.
  let widest=0,gap=-1;
  for(let i=0;i<sorted.length;i++) {
    const nextAngle=sorted[i+1]?.a??sorted[0].a+2*Math.PI;
    const gapSize=nextAngle-sorted[i].a;
    if(gapSize>gap+1e-12){gap=gapSize;widest=i;}
  }
  const order=[...sorted.slice(widest+1),...sorted.slice(0,widest+1)].map(x=>x.p);
  const key=keyOf(order),current=keyOf(stops),reverse=keyOf([...stops].reverse());
  return key===current||key===reverse?null:order;
}
function repeatRepairCandidates(request,stops,required) {
  const out=[],target=request.intent.targetDistanceKm;
  const named=(request.understanding?.mustVisitPlaces??[]).length>0||requestedWishKinds(request).length>0;
  const stopFree=(request.clientFeatures??[]).includes('stop_free_loop');
  if(stopFree&&!required.size&&!named&&Number.isFinite(target)&&target>0)
    out.push({stops:[],key:`round_trip:${ROUND_TRIP_SEED}`,shaped:false,repeatRepair:true,roundTrip:{seed:ROUND_TRIP_SEED}});
  const circular=circularOrder(request.anchor,stops);
  if(circular)out.push({stops:circular,key:keyOf(circular),shaped:false,repeatRepair:true});
  return out;
}

// loopReturns finds another way back in the mapped walking network. With it, a loop
// is first measured over its stops alone and then once more on that way.
export function createDynamicCircuitRouter({route,legAlternatives=null,loopExtension=null,loopReturns=null}) {
  return async({request,places,registeredPlaces,requiredPlaceIds=[]},{signal,reserveCandidate,remainingCandidates,attemptedKeys=new Set(),onCandidate,nearbyForDetour,preservesWishes,forestPair}={})=>{
    if(typeof reserveCandidate!=='function'||!Number.isInteger(remainingCandidates)||remainingCandidates<1)throw new TypeError('invalid_circuit_budget');
    const shaping=circuitShapingPlaces(registeredPlaces,request.intent.activityType);
    if(!places.length&&request.intent.routeType==='loop'&&(!shaping.length||requiredPlaceIds.length))
      return {accepted:false,reasonCode:'loop_circuit_unavailable'};
    const failed=new Set(),attempts=[],required=new Set(requiredPlaceIds);
    const proposedIds=new Set(places.map(p=>p.id));
    const automatic=request.intent.routeType==='loop'&&!places.length;
    const limit=Math.min(CIRCUIT_LIMITS.candidates,remainingCandidates-(automatic?CIRCUIT_LIMITS.reservedRouteCalls:0));
    let last={accepted:false,reasonCode:'loop_circuit_unavailable'},best=null;
    const accept=(measured,candidate)=>{
      const stops=candidate.stops.filter(p=>p.routingRole!=='shaping');
      const selectedId=p=>proposedIds.has(p.id)?p.id:p.waterfallApproach?.id??p.id;
      const selectedPlaceIds=stops.map(selectedId);
      const approachPlaces=stops.flatMap(stop=>{
        const {waterfallApproach,...point}=stop;
        return waterfallApproach?[{selectedId:selectedId(stop),point}]:[];
      });
      return {...measured,...(automatic?{junctionLoop:true,explanation:'Wanderful selected two mapped trail junctions for this loop.'}:{}),
        stopVisits:measured.stopVisits.filter(v=>stops.some(p=>p.id===v.placeId)),selectedPlaceIds,
        ...(approachPlaces.length?{approachPlaces}:{}),
        circuitEvidence:{strategy:'sourced_via_circuits_v1',candidateCount:attempts.length,
          omittedPlaceIds:places.filter(p=>failed.has(p.id)&&!selectedPlaceIds.includes(p.id)).map(p=>p.id),
          shapingTargets:candidate.stops.filter(p=>p.routingRole==='shaping').map(p=>({id:p.id,coordinate:p.coordinate,source:p.source,
            pathSources:p.access.evidence.filter(e=>e.id!==p.id).map(({nodeIds,...source})=>source)})),
          ...(candidate.legRepair?.legIndices?.length?{legAlternatives:{legIndices:[...candidate.legRepair.legIndices],source:'graphhopper_alternative_route'}}:{}),
          ...(candidate.legRepair?.extendedAt?{loopExtension:{placeId:candidate.legRepair.extendedAt,source:'graphhopper_round_trip'}}:{})}};
    };
    const prefersTrails=['hiking','trailRunning'].includes(request.intent.activityType);
    const loop = request.intent.routeType === 'loop';
    const plainCandidate = {stops:places,key:keyOf(places),shaped:false};
    let pointCandidate = plainCandidate, maximumDetourMeters = 0, pendingWaterfallCircuit=null, waterfallTried=false;
    const trimmedOut = new Set();
    const nearbyOnly=shaping.length>0&&shaping.every(p=>p.origin==='nearby_paths');
    const ride=request.intent.activityType==='biking';
    let repeatRepairs=null;
    const nextRepeatRepair=()=>{
      const spare=remainingCandidates-attempts.length>CIRCUIT_LIMITS.reservedRouteCalls;
      return spare?repeatRepairs?.find(c=>!attemptedKeys.has(c.key))??null:null;
    };
    // Without mapped trail junctions, one leg repair from GraphHopper's own alternatives: a
    // probe call for the weakest leg, whose best alternative replaces that leg between the
    // same snapped points. The probe comes out of this router's budget, and the repaired route
    // runs every check again; a failed repair leaves the measured result as it was.
    let used=0,repair=null,repairTried=false,returnTried=false;
    const hasSpareCall=()=>remainingCandidates-used>CIRCUIT_LIMITS.reservedRouteCalls;
    const reserve=stops=>{if(reserveCandidate(stops)===false)return false;used++;return true;};
    const planRepair=async(candidate,measured,kind,calls)=>{
      repairTried=true;
      const response=responseOf(measured);
      let path=response?.paths?.[0];
      if(!legAlternatives||shaping.length||!prefersTrailWays(request)||(!loop&&!candidate.stops.length)||!path)return null;
      const character=measured.accepted?routeCharacter(measured,request):null;
      let current={repeat:character?.repeat??measured.backtrackingEvidence?.ratio??null,built:character?.builtWays??character?.street??null};
      // The weakest leg does not always have the better alternative: a leg without an
      // improving one is skipped, and the next weakest gets the remaining probe.
      const legs=[],probed=[];
      for(let round=0;round<Math.min(LEG_REPAIR.rounds,calls)&&used<limit;round++) {
        const leg=weakestLeg(path,candidate.stops.length+2,kind,{exclude:probed});
        if(!leg)break;
        const at=i=>{const [longitude,latitude]=path.points.coordinates[i];return {latitude,longitude};};
        if(!reserve(candidate.stops))break;
        let alternatives;
        try{alternatives=await legAlternatives({request,from:at(leg.from),to:at(leg.to)},{signal});}
        catch{if(signal?.aborted)throw cancelled();break;}
        probed.push(leg.index);
        const next=chooseLegAlternative({request,path,leg,alternatives,kind,current,measuredDistance:response.paths[0].distance});
        if(!next)continue;
        path=next.path;current=next.current;legs.push(leg.index);
        if(next.done)break;
      }
      if(!legs.length)return null;
      return {stops:candidate.stops,key:`${candidate.key}#legs${legs.join('-')}`,shaped:false,
        legRepair:{original:measured,legIndices:legs,response:{...response,paths:[path]}}};
    };
    // A walking loop far below the requested distance: a GraphHopper round trip inserted at the
    // stop farthest from the start, one probe per try.
    let extensionTried=false;
    const planExtension=async(candidate,measured,calls)=>{
      extensionTried=true;
      const response=responseOf(measured),path=response?.paths?.[0];
      const missing=extensionDistance(request,path);
      if(!loopExtension||shaping.length||!prefersTrailWays(request)||!candidate.stops.length||missing===null)return null;
      const bounds=legBoundaries(path,candidate.stops.length+2);
      if(!bounds)return null;
      // The stop farthest from the start leaves the town behind. GraphHopper's round trip length
      // varies with the seed, so a second try uses another seed with the asked length scaled by
      // how far the first one missed.
      const farthest=candidate.stops.map((p,i)=>({p,at:bounds[i+1],d:distanceMeters(request.anchor,routingTargetForPlace(p))})).sort((a,b)=>b.d-a.d)[0];
      const [longitude,latitude]=path.points.coordinates[farthest.at];
      let ask=missing;
      for(let attempt=0;attempt<Math.min(LOOP_EXTENSION.seeds.length,calls)&&used<limit;attempt++) {
        if(!reserve(candidate.stops))break;
        let loops;
        try{loops=await loopExtension({request,at:{latitude,longitude},distanceMeters:ask,seed:LOOP_EXTENSION.seeds[attempt]},{signal});}
        catch{if(signal?.aborted)throw cancelled();break;}
        const chosen=chooseLoopExtension({request,path,at:farthest.at,loops});
        if(chosen)return {stops:candidate.stops,key:`${candidate.key}#extend:${farthest.p.id}`,shaped:false,
          legRepair:{original:measured,baseKey:candidate.key,legIndices:[],extendedAt:farthest.p.id,insertedMeters:chosen.insertedMeters,response:{...response,paths:[chosen.path]}}};
        const got=loops[0]?.distance;
        if(got>0)ask=Math.max(LOOP_EXTENSION.minimumMeters,ask*missing/got);
      }
      return null;
    };
    const returning=loopReturns&&loop&&places.length>0&&request.intent.activityType==='hiking';
    const planReturn=async(candidate,measured)=>{
      const path=responseOf(measured)?.paths?.[0];
      if(!returning||returnTried||candidate.shaped||!path||used>=limit)return null;
      returnTried=true;
      const target=request.intent.targetDistanceKm;
      let plan=null;
      // A missing map leaves the measured route and the other circuits as they are.
      try {
        plan=await loopReturns({path,points:[request.anchor,...candidate.stops.map(routingTargetForPlace),request.anchor],
          target:target>0?target*1000:null,maximum:(request.constraints?.maximumDistanceKm??Infinity)*1000,
          maximumSac:plainWalk(request)?automaticSacLimit(request):1,gentle:!plainWalk(request)},{signal});
      } catch {}
      if(signal?.aborted)throw cancelled();
      return plan&&{stops:candidate.stops,key:`${candidate.key}#return`,shaped:false,returnOf:measured,pins:()=>plan.pins};
    };
    const loopHistory=[];
    // A planned repair is checked even when its probes used the last call.
    while(used<limit||repair) {
      if(signal?.aborted)throw cancelled();
      const retry=automatic&&loopHistory.length&&!repair;
      const candidates=repair?[repair]:retry
        ?junctionCircuits(request,shaping.filter(p=>!failed.has(p.id)),loopHistory)
        :loop&&shaping.length
        ?buildCircuitCandidates({request,places,shapingPlaces:shaping,failedIds:failed})
          .sort((a,b)=>returning&&!returnTried?Number(a.shaped)-Number(b.shaped):0)
        :[pointCandidate];
      const open=c=>!attemptedKeys.has(c.key)&&!c.stops.some(p=>failed.has(p.id));
      let candidate=candidates.find(open);
      if(retry&&!candidate)candidate=buildCircuitCandidates({request,places,shapingPlaces:shaping,failedIds:failed}).find(open);
      // Nearby-path junctions are optional hints for stops that are on no mapped
      // path. While nothing is accepted, the last attempt goes to the itinerary
      // without them, so such hints never turn a routable request into a failure.
      const plain=nearbyOnly&&candidates.find(c=>!c.shaped&&open(c));
      if(!best&&plain&&used===limit-1)candidate=plain;
      repair=null;
      const tryingWaterfall=pendingWaterfallCircuit!==null;
      if(tryingWaterfall)candidate=pendingWaterfallCircuit;
      if(!candidate){
        if(!attempts.length&&candidates.length===0&&request.constraints?.maximumDistanceKm!=null)
          last={accepted:false,reasonCode:'hard_constraint_exceeded'};
        break;
      }
      const optionalPair=Boolean(best&&!candidate.returnOf&&forestPair&&loop&&shaping.length);
      if(optionalPair&&(!hasSpareCall()||!forestPair.available()))return best.result;
      if(!candidate.legRepair&&!reserve(candidate.stops))break;
      attemptedKeys.add(candidate.key);
      let measured;
      // A repaired route is checked from its stitched GraphHopper pieces, without another call.
      const measure=candidate.legRepair?createDynamicItineraryRouter({provider:{route:async()=>structuredClone(candidate.legRepair.response)}}):route;
      const pairTimeout=optionalPair?AbortSignal.timeout(4500):null;
      const routeSignal=pairTimeout&&signal?AbortSignal.any([signal,pairTimeout]):pairTimeout??signal;
      try{measured=await measure({request,places:candidate.stops,...(candidate.roundTrip?{roundTrip:candidate.roundTrip}:{}),
        ...(candidate.pins?{loopPins:candidate.pins}:{}),
        ...(candidate.legRepair?.insertedMeters?{insertedRoundTripMeters:candidate.legRepair.insertedMeters}:{})},{signal:routeSignal});}
      catch(error) {
        if(optionalPair&&!signal?.aborted&&pairTimeout.aborted)return best.result;
        if(best && !signal?.aborted && ['routing_unavailable','route_timed_out','routing_rate_limited','research_budget_exhausted'].includes(error.code))return best.result;
        if(candidate.returnOf&&!signal?.aborted&&['routing_unavailable','route_timed_out','routing_rate_limited'].includes(error.code)) {
          last=candidate.returnOf;
          break;
        }
        if(tryingWaterfall&&!signal?.aborted&&['routing_unavailable','route_timed_out','routing_rate_limited'].includes(error.code))break;
        throw error;
      }
      finally{onCandidate?.(candidate.stops,measured);}
      if(signal?.aborted)throw cancelled();
      if(typeof measured?.accepted!=='boolean')throw new TypeError('invalid_route_evaluation');
      // A rejected repair says nothing about the itinerary the model chose: keep its own result.
      if(candidate.legRepair&&!measured.accepted){
        const {original,extendedAt,baseKey}=candidate.legRepair;
        // A rejected extension still leaves the leg repair against retracing for the original itinerary.
        if(extendedAt&&!best&&!repairTried&&original.reasonCode==='excessive_backtracking') {
          repair=await planRepair({stops:candidate.stops,key:baseKey},original,'repeat',limit-used);
          if(repair)continue;
        }
        if(!best)last=original;break;
      }
      attempts.push({placeIds:candidate.stops.map(p=>p.id),accepted:measured.accepted,reasonCode:measured.reasonCode??null});
      if(automatic&&!candidate.legRepair) {
        const meters=measured.statistics?.distanceMeters,target=request.intent.targetDistanceKm*1000;
        const miss=measured.reasonCode==='soft_distance_deviation'||(measured.accepted&&Math.abs(meters-target)>target*0.15);
        const distance=miss&&Number.isFinite(meters)?meters:null;
        const retrace=measured.reasonCode==='excessive_backtracking'||measured.reasonCode==='excessive_detour'||
          measured.metrics?.backtrackingRatio>0.10;
        if(distance>0||retrace||loopHistory.length)loopHistory.push({
          key:candidate.key,stops:candidate.stops,distance,retrace,
          perimeter:length([request.anchor,...candidate.stops.map(p=>p.coordinate),request.anchor])
        });
      }
      if(optionalPair&&!measured.accepted) {
        if(automatic&&best.character.repeat>0.20&&hasSpareCall()&&used<limit&&
          ['excessive_backtracking','excessive_detour','soft_distance_deviation','difficulty_evidence_conflict'].includes(measured.reasonCode))continue;
        return best.result;
      }
      if(tryingWaterfall) {
        if(measured.accepted)return accept(measured,candidate);
        // Keep the original waterfall failure and continue with distinct circuits
        // that leave the unreachable waterfall out, as before this approach retry.
        pendingWaterfallCircuit=null;
        continue;
      }
      last=measured.accepted?measured:candidate.returnOf??measured;
      if(measured.accepted) {
        const entry={result:accept(measured,candidate),character:routeCharacter(measured,request)};
        if(candidate.returnOf)return !best||((!preservesWishes||preservesWishes(best.result,entry.result))&&
          betterReturn(best.character,entry.character,entry.result.statistics.distanceMeters/best.result.statistics.distanceMeters))?entry.result:best.result;
        if(best&&preservesWishes&&!preservesWishes(best.result,entry.result)) {
          if(optionalPair||!loop||!hasSpareCall())return best.result;
          continue;
        }
        if (!loop && candidate.shaped) {
          return measured.statistics.distanceMeters<=maximumDetourMeters&&improvesDetour(best.character,entry.character)
            ?entry.result:best.result;
        }
        // Keep both geometries internal until the planner can check woodland
        // in one batch. Never swap the itinerary or its access points.
        if(optionalPair) {
          const a=best.result,b=entry.result;
          if(!a.approachPlaces&&!b.approachPlaces&&a.geometryProvider===b.geometryProvider&&
            JSON.stringify(a.selectedPlaceIds)===JSON.stringify(b.selectedPlaceIds)&&
            b.selectedPlaceIds.every(id=>b.stopVisits.some(v=>v.placeId===id&&v.targetReached)))
            forestPair.record(a,b);
          return a;
        }
        // The first accepted circuit stays unless a later one is materially better. A circuit
        // tried against retracing must retrace clearly less and be no worse otherwise.
        if(candidate.repeatRepair){if(lessRepeatedBikeCharacter(entry.character,best.character))best=entry;}
        else if(!best||betterCharacter(entry.character,best.character))best=entry;
        if(hasSpareCall()&&wantsReturn(entry.character)) {
          repair=await planReturn(candidate,measured);
          if(repair)continue;
        }
        // With no named stops to reach, even a moderate amount of retracing
        // is worth comparing against one more corridor. Keep the first route
        // if the extra attempt fails. The automatic limit already holds two calls.
        if(forestPair&&loop&&shaping.length&&used===1&&used<limit&&hasSpareCall())continue;
        if(automatic&&used===1&&used<limit&&best.character.repeat>0.10)continue;
        if(loop&&ride&&!shaping.length&&characterWeaknesses(best.character).includes('repeat')) {
          repeatRepairs??=repeatRepairCandidates(request,candidate.stops,required);
          const next=nextRepeatRepair();
          if(next){pointCandidate=next;continue;}
        }
        // Another circuit may only use route calls the planner can spare: wish repair and
        // one model revision keep theirs.
        const weaknesses = characterWeaknesses(entry.character);
        if (hasSpareCall() && !shaping.length && !repairTried && !candidate.legRepair) {
          // The repair bounds a point-to-point detour itself (LEG_REPAIR.maximumDetourRatio).
          const kind = weaknesses.includes('repeat') ? 'repeat' : weaknesses.includes('street') ? 'street' : null;
          repair = kind ? await planRepair(candidate, measured, kind, remainingCandidates - used - CIRCUIT_LIMITS.reservedRouteCalls) : null;
          if (repair) continue;
        }
        if (!hasSpareCall() || used>=limit || (loop&&!shaping.length)) return best.result;
        if (loop) {
          // Rides use the same spare calls: on the free GraphHopper plan the bike type acts only here.
          if (!(prefersTrails || request.intent.activityType === 'biking') || !weaknesses.length) return best.result;
        } else {
          const hike=request.intent.activityType==='hiking';
          const weak=weaknesses.includes('street')||hike&&(weaknesses.includes('repeat')||weaknesses.includes('paved'));
          if (!prefersTrailWays(request)||!weak||candidate.legRepair||candidate.stops.length>=CIRCUIT_LIMITS.intermediatePoints) return best.result;
          maximumDetourMeters = Math.min(measured.statistics.distanceMeters * 1.25,
            (request.constraints?.maximumDistanceKm ?? Infinity) * 1000);
          const detour=targets=>pointToPointDetour(request,candidate.stops,targets,maximumDetourMeters,measured.path.points.coordinates);
          pointCandidate=detour(shaping);
          if(!pointCandidate&&hike&&candidate.stops.length&&nearbyForDetour) {
            const nearby=await nearbyForDetour(candidate.stops,signal);
            if(signal?.aborted)throw cancelled();
            pointCandidate=detour(circuitShapingPlaces(nearby,request.intent.activityType));
          }
          if (!pointCandidate) return best.result;
        }
        // Mostly streets, a retraced return or more climb than asked: remember it and try a
        // distinct circuit; an accepted route is never lost.
        continue;
      }
      // A failed repair against retracing never touches the kept ride.
      if(candidate.repeatRepair) {
        const next=nextRepeatRepair();
        if(next){pointCandidate=next;continue;}
        break;
      }
      // A ride's stop off the bike network: while nothing is accepted, route the same itinerary
      // once more to where the provider joined each missed stop to the network, before leaving
      // any stop out. Only when that covers every missed stop; the response then says so.
      const approaches=new Map((measured.bikeApproaches??[]).map(a=>[a.placeId,a]));
      const missed=measured.unreachedPlaceIds??[];
      const endpointMissed=(measured.waypointFailures??[]).some(f=>f.role==='start'||f.role==='end')||['start','end'].includes(measured.waypointEvidence?.role);
      if(!best&&!waterfallTried&&!endpointMissed&&used<limit&&BIKE_TRIM_REASONS.includes(measured.reasonCode)) {
        pendingWaterfallCircuit=waterfallCircuit({request,places,registeredPlaces,required,shaping,measured,attemptedKeys});
        waterfallTried=pendingWaterfallCircuit!==null;
        if(pendingWaterfallCircuit) {
          for(const id of missed)failed.add(id);
          continue;
        }
      }
      if(!best&&!endpointMissed&&BIKE_TRIM_REASONS.includes(measured.reasonCode)&&missed.length&&missed.every(id=>approaches.has(id))) {
        const approach=p=>approaches.has(p.id)&&!p.bikeApproach?{...p,bikeApproach:{coordinate:approaches.get(p.id).coordinate,
          straightLineOffsetMeters:approaches.get(p.id).straightLineOffsetMeters}}:p;
        places=places.map(approach);
        const stops=pointCandidate.stops.map(approach);
        pointCandidate={stops,key:keyOf(stops),shaped:pointCandidate.shaped};
        continue;
      }
      for(const id of measured.unreachedPlaceIds??[])failed.add(id);
      // A different circuit cannot repair the same unresolved start/end snap.
      if((measured.waypointFailures??[]).some(f=>f.role==='start'||f.role==='end')||
        ['start','end'].includes(measured.waypointEvidence?.role))break;
      // A missed required target cannot be removed to repair the shape.
      if((measured.unreachedPlaceIds??[]).some(id=>required.has(id)))break;
      // A ride's optional stop is often a castle or viewpoint off every bike-legal way. While
      // nothing is accepted, route the same itinerary once more without the optional stops the
      // provider could not reach, instead of handing the whole ride back to the model. A loop
      // keeps at least two stops: start-stop-start would retrace its own way home.
      const trimmed=pointCandidate.stops.filter(p=>!failed.has(p.id));
      if(request.intent.activityType==='biking'&&!best&&BIKE_TRIM_REASONS.includes(measured.reasonCode)&&
        trimmed.length<pointCandidate.stops.length&&trimmed.length>=(loop?2:0)&&!attemptedKeys.has(keyOf(trimmed))&&
        (!loop||!shaping.length)) {
        for(const p of pointCandidate.stops)if(failed.has(p.id))trimmedOut.add(p.id);
        pointCandidate={stops:trimmed,key:keyOf(trimmed),shaped:false};
        continue;
      }
      // Provider missing connection does not identify the inaccessible point.
      // Try a distinct sourced circuit, never silently delete a required stop.
      // Too short a loop cannot be fixed by another leg; extend it first.
      if(candidate.returnOf&&best)return best.result;
      if(['excessive_backtracking','soft_distance_deviation'].includes(measured.reasonCode)) {
        repair=await planReturn(candidate,measured);
        if(repair)continue;
      }
      if(['excessive_backtracking','soft_distance_deviation'].includes(measured.reasonCode)&&!best&&!extensionTried&&!candidate.legRepair) {
        repair=await planExtension(candidate,measured,limit-used);
        if(repair)continue;
      }
      if(measured.reasonCode==='excessive_backtracking'&&!best&&!repairTried) {
        repair=await planRepair(candidate,measured,'repeat',limit-used);
        if(repair)continue;
      }
      if(automatic&&measured.reasonCode==='excessive_detour')continue;
      if(!shaping.length||!['waypoint_snap_exceeded','waypoint_not_reached','place_approach_too_far','waypoint_order_invalid','excessive_backtracking','soft_distance_deviation','hard_constraint_exceeded','route_connection_not_found'].includes(measured.reasonCode))break;
    }
    if(best)return best.result;
    // A failed retry still reports the stops it left out, so the model does not pick them again.
    const unreached=[...new Set([...(last.unreachedPlaceIds??[]),...trimmedOut])];
    // The final measurement then belongs to the shorter itinerary, not to the one the model chose.
    return {...last,...(unreached.length?{unreachedPlaceIds:unreached}:{}),
      ...(trimmedOut.size&&attempts.length?{measuredPlaceIds:[...attempts.at(-1).placeIds]}:{}),
      circuitEvidence:{strategy:'sourced_via_circuits_v1',candidateCount:attempts.length,shapingTargets:[]}};
  };
}
