import {distanceMeters,validCoordinate} from './places.js';
import {routingTargetForPlace} from './routing.js';
import {betterBikeCharacter,bikeRouteCharacter,bikeWeaknesses} from '../routing/cycling/bikeSelection.js';

export const CIRCUIT_LIMITS=Object.freeze({candidates:3,targets:12,intermediatePoints:3,reservedRouteCalls:2});
// A hiking circuit with more than this measured share on streets is kept only as a fallback
// while a distinct sourced circuit can still be tried; the materially better accepted one wins.
export const STREET_HEAVY_SHARE=0.4;
const STREET_CLASSES=new Set(['motorway','trunk','primary','secondary','tertiary','unclassified','residential','living_street','service','pedestrian','road']);

// Share of the measured length on streets, from GraphHopper's road_class details. Null when the
// details do not cover the whole geometry: unknown is never counted as a trail.
export function measuredStreetShare(path) {
  const coordinates=path?.points?.coordinates,details=path?.details?.road_class;
  if(!Array.isArray(coordinates)||coordinates.length<2||!Array.isArray(details)||!details.length)return null;
  const segment=i=>distanceMeters({latitude:coordinates[i][1],longitude:coordinates[i][0]},{latitude:coordinates[i+1][1],longitude:coordinates[i+1][0]});
  let covered=0,total=0,street=0;
  for(const [from,to,roadClass] of details) {
    if(from!==covered||!Number.isInteger(to)||to<=from||to>coordinates.length-1)return null;
    let meters=0;for(let i=from;i<to;i++)meters+=segment(i);
    total+=meters;if(STREET_CLASSES.has(String(roadClass).toLowerCase()))street+=meters;
    covered=to;
  }
  return covered===coordinates.length-1&&total>0?street/total:null;
}
// Measured weaknesses that make an accepted hiking circuit worth one more distinct attempt.
// Thresholds are selection heuristics over GraphHopper measurements, never claims about a
// route: an accepted route is always kept, and the limits of the route check are unchanged.
// A loop may retrace up to 45 % before it is rejected; above a quarter it is a weak loop.
// 50 m of climb per km (500 m on 10 km) is not what "easy" or "not steep" asks for.
export const ROUTE_CHARACTER=Object.freeze({repeatHeavyRatio:0.25,steepGainPerKm:50,shareStep:0.05,gainStep:10});
const known=value=>Number.isFinite(value)?value:null;
// The request asks for gentle terrain: stated difficulty, avoidance or companions on wheels.
const wantsGentle=request=>request.intent?.difficulty==='easy'||
  [...(request.preferences?.avoidFeatures??[]),...(request.constraints?.hardAvoidances??[])].some(f=>/^steep\s?climbs$/i.test(String(f).trim()))||
  (request.understanding?.companions??[]).some(c=>c==='stroller'||c==='wheelchair');
export function routeCharacter(measured,request) {
  // Rides are judged by surface for their bike type, traffic and pushing, not by street share.
  if(request.intent?.activityType==='biking')return bikeRouteCharacter(measured,request);
  const meters=known(measured.statistics?.distanceMeters),gain=known(measured.statistics?.elevationGainMeters),target=known(request.intent?.targetDistanceKm);
  return {street:measuredStreetShare(measured.path),repeat:known(measured.metrics?.backtrackingRatio),
    gainPerKm:wantsGentle(request)&&meters>0&&gain!==null?gain/(meters/1000):null,
    deviation:target>0&&meters!==null?Math.abs(meters-target*1000)/(target*1000):null};
}
export const characterWeaknesses=c=>c.kind==='bike'?bikeWeaknesses(c):[c.gainPerKm!==null&&c.gainPerKm>ROUTE_CHARACTER.steepGainPerKm&&'steep',
  c.street!==null&&c.street>STREET_HEAVY_SHARE&&'street',c.repeat!==null&&c.repeat>ROUTE_CHARACTER.repeatHeavyRatio&&'repeat'].filter(Boolean);
// True when a is materially better than b. Compared in fixed steps so a few metres never
// decide, in the order the user feels them: asked-for gentleness, streets, retraced path,
// then the distance fit (both already inside the accepted range). Unknown is never a difference.
export function betterCharacter(a,b) {
  if(a.kind==='bike'||b.kind==='bike')return a.kind==='bike'&&b.kind==='bike'&&betterBikeCharacter(a,b);
  for(const [key,step] of [['gainPerKm',ROUTE_CHARACTER.gainStep],['street',ROUTE_CHARACTER.shareStep],['repeat',ROUTE_CHARACTER.shareStep],['deviation',ROUTE_CHARACTER.shareStep]]) {
    if(a[key]===null||b[key]===null)continue;
    const x=Math.floor(a[key]/step+1e-9),y=Math.floor(b[key]/step+1e-9);
    if(x!==y)return x<y;
  }
  return false;
}
const samePoint=(a,b)=>a.latitude===b.latitude&&a.longitude===b.longitude;
const keyOf=stops=>JSON.stringify(stops.map(p=>p.id));
const cancelled=()=>Object.assign(new Error('request_cancelled'),{code:'request_cancelled'});

// This is a bounded proposal builder, not an OSM path solver. Only GraphHopper
// can demonstrate a connection. All targets retain their exact source position.
export function circuitShapingPlaces(registered,activityType) {
  const found=new Map(),conflicting=new Set();
  const permitted=e=>['yes','designated','permissive'].includes(e.activityAccess??e.access);
  for(const place of registered)for(const t of place.access?.routingTargets??[]) {
    const node=t.evidence?.find(e=>e.id===t.osmId);
    const ways=t.evidence?.filter(e=>/^osm:way:[1-9]\d*$/.test(e.id)&&permitted(e)&&
      Array.isArray(e.nodeIds)&&e.nodeIds.includes(Number(t.osmId?.split(':').at(-1))))??[];
    if(t.activityType!==activityType||!/^osm:node:[1-9]\d*$/.test(t.osmId)||t.relationship!=='shared_node_on_documented_paths'||
      !validCoordinate(t.coordinate)||!validCoordinate(node?.coordinate)||!samePoint(t.coordinate,node.coordinate)||
      ways.length<2||new Set(ways.map(w=>w.id)).size<2||
      t.evidence.some(e=>!Number.isSafeInteger(e.version)||e.version<1||!Number.isFinite(Date.parse(e.snapshotAt))))continue;
    const existing=found.get(t.osmId);
    if(existing&&!samePoint(existing.coordinate,t.coordinate)){conflicting.add(t.osmId);continue;}
    if(existing&&t.origin!=='nearby_paths')delete existing.origin;
    if(!existing)found.set(t.osmId,{id:t.osmId,coordinate:structuredClone(t.coordinate),...(t.origin==='nearby_paths'?{origin:'nearby_paths'}:{}),
      source:{provider:'openstreetmap',url:node.url,version:node.version,snapshotAt:node.snapshotAt},
      routingRole:'shaping',access:{state:'documented',target:null,evidence:structuredClone(t.evidence)}});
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
export function buildCircuitCandidates({request,places,shapingPlaces,failedIds=new Set()}) {
  const primary=places.filter(p=>!failedIds.has(p.id));
  if(!primary.length)return [];
  const target=request.intent.targetDistanceKm*1000;
  const maximum=request.constraints?.maximumDistanceKm==null?null:request.constraints.maximumDistanceKm*1000;
  const support=shapingPlaces.filter(p=>!failedIds.has(p.id)&&!places.some(q=>q.id===p.id||distanceMeters(routingTargetForPlace(q),p.coordinate)<100)&&
    distanceMeters(request.anchor,p.coordinate)>=100)
    .sort((a,b)=>shapeScore(request.anchor,[...primary,a],target).score-shapeScore(request.anchor,[...primary,b],target).score)
    .reverse().slice(0,CIRCUIT_LIMITS.targets);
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
    candidates.push({stops,key,score:rank.score,shaped:extra.length>0});
  }
  return candidates.sort((a,b)=>Number(b.shaped)-Number(a.shaped)||b.score-a.score||a.key.localeCompare(b.key));
}

// Every candidate calls the existing single-itinerary validator. The planner
// reserves its attempt BEFORE invocation; durable provider charging stays intact.
export function createDynamicCircuitRouter({route}) {
  return async({request,places,registeredPlaces,requiredPlaceIds=[]},{signal,reserveCandidate,remainingCandidates,attemptedKeys=new Set(),onCandidate}={})=>{
    if(typeof reserveCandidate!=='function'||!Number.isInteger(remainingCandidates)||remainingCandidates<1)throw new TypeError('invalid_circuit_budget');
    const shaping=circuitShapingPlaces(registeredPlaces,request.intent.activityType);
    const failed=new Set(),attempts=[],required=new Set(requiredPlaceIds);
    const limit=Math.min(CIRCUIT_LIMITS.candidates,remainingCandidates);
    let last={accepted:false,reasonCode:'loop_circuit_unavailable'},best=null;
    const accept=(measured,candidate)=>({...measured,
        stopVisits:measured.stopVisits.filter(v=>places.some(p=>p.id===v.placeId)),
        selectedPlaceIds:candidate.stops.filter(p=>p.routingRole!=='shaping').map(p=>p.id),
        circuitEvidence:{strategy:'sourced_via_circuits_v1',candidateCount:attempts.length,omittedPlaceIds:places.filter(p=>failed.has(p.id)).map(p=>p.id),
          shapingTargets:candidate.stops.filter(p=>p.routingRole==='shaping').map(p=>({id:p.id,coordinate:p.coordinate,source:p.source,
            pathSources:p.access.evidence.filter(e=>e.id!==p.id).map(({nodeIds,...source})=>source)}))}});
    const prefersTrails=['hiking','trailRunning'].includes(request.intent.activityType);
    const nearbyOnly=shaping.length>0&&shaping.every(p=>p.origin==='nearby_paths');
    for(let index=0;index<limit;index++) {
      if(signal?.aborted)throw cancelled();
      const candidates=request.intent.routeType==='loop'&&shaping.length
        ?buildCircuitCandidates({request,places,shapingPlaces:shaping,failedIds:failed})
        :[{stops:places,key:keyOf(places),shaped:false}];
      const open=c=>!attemptedKeys.has(c.key)&&!c.stops.some(p=>failed.has(p.id));
      let candidate=candidates.find(open);
      // Nearby-path junctions are optional hints for stops that are on no mapped
      // path. While nothing is accepted, the last attempt goes to the itinerary
      // without them, so such hints never turn a routable request into a failure.
      const plain=nearbyOnly&&candidates.find(c=>!c.shaped&&open(c));
      if(!best&&plain&&index===limit-1)candidate=plain;
      if(!candidate){
        if(!attempts.length&&candidates.length===0&&request.constraints?.maximumDistanceKm!=null)
          last={accepted:false,reasonCode:'hard_constraint_exceeded'};
        break;
      }
      if(reserveCandidate(candidate.stops)===false)break;
      attemptedKeys.add(candidate.key);
      let measured;
      try{measured=await route({request,places:candidate.stops},{signal});}
      finally{onCandidate?.(candidate.stops,measured);}
      if(signal?.aborted)throw cancelled();
      if(typeof measured?.accepted!=='boolean')throw new TypeError('invalid_route_evaluation');
      last=measured;
      attempts.push({placeIds:candidate.stops.map(p=>p.id),accepted:measured.accepted,reasonCode:measured.reasonCode??null});
      if(measured.accepted) {
        const entry={result:accept(measured,candidate),character:routeCharacter(measured,request)};
        // The first accepted circuit stays unless a later one is materially better.
        if(!best||betterCharacter(entry.character,best.character))best=entry;
        // Another circuit may only use route calls the planner can spare: wish repair and
        // one model revision keep theirs.
        const spare=remainingCandidates-attempts.length>CIRCUIT_LIMITS.reservedRouteCalls;
        // Rides use the same spare calls: on the free GraphHopper plan the bike type acts only here.
        const improvable=spare&&(prefersTrails||request.intent.activityType==='biking')&&request.intent.routeType==='loop'&&shaping.length>0&&characterWeaknesses(entry.character).length>0;
        if(!improvable)return best.result;
        // Mostly streets, a retraced return or more climb than asked: remember it and try a
        // distinct circuit; an accepted route is never lost.
        continue;
      }
      for(const id of measured.unreachedPlaceIds??[])failed.add(id);
      // A different circuit cannot repair the same unresolved start/end snap.
      if((measured.waypointFailures??[]).some(f=>f.role==='start'||f.role==='end')||
        ['start','end'].includes(measured.waypointEvidence?.role))break;
      // A missed required target cannot be removed to repair the shape.
      if((measured.unreachedPlaceIds??[]).some(id=>required.has(id)))break;
      // Provider missing connection does not identify the inaccessible point.
      // Try a distinct sourced circuit, never silently delete a required stop.
      if(!shaping.length||!['waypoint_snap_exceeded','waypoint_not_reached','place_approach_too_far','waypoint_order_invalid','excessive_backtracking','soft_distance_deviation','hard_constraint_exceeded','route_connection_not_found'].includes(measured.reasonCode))break;
    }
    if(best)return best.result;
    return {...last,circuitEvidence:{strategy:'sourced_via_circuits_v1',candidateCount:attempts.length,shapingTargets:[]}};
  };
}
