import {distanceMeters,validCoordinate} from './places.js';

const KINDS = new Set(['viewpoint','peak','lake','waterfall','hut','landmark']);
// Only explicit structured categories, never a prompt regex or regional default.
export function initialPlaceSearch(request) {
  const features=request.preferences?.desiredFeatures;
  const target=request.intent?.targetDistanceKm;
  if(!Array.isArray(features)||features.length>16||!Number.isFinite(target)||target<1||target>100)return null;
  const kinds=[...new Set(features.flatMap(f=>{
    const value=typeof f==='string'?f.toLowerCase():'';
    return KINDS.has(value)?[value]:value==='water'?['lake','waterfall']:[];
  }))].sort();
  if(!kinds.length)return null;
  return {radiusMeters:Math.min(20000,Math.max(250,Math.round(target*500))),kinds};
}
function bearing(a,b) {
  if(distanceMeters(a,b)<1)return null;
  const radians=Math.PI/180,lat=a.latitude*radians,end=b.latitude*radians,delta=(b.longitude-a.longitude)*radians;
  return Math.round((Math.atan2(Math.sin(delta)*Math.cos(end),Math.cos(lat)*Math.sin(end)-Math.sin(lat)*Math.cos(end)*Math.cos(delta))/radians+360)%360)%360;
}
// Small supplemental table only. All complete records remain available separately.
// A straight line is not a route, and collinearity never excludes a candidate.
export function spatialSelectionHints(request,registered) {
  const all=registered.filter(p=>typeof p.id==='string'&&p.source&&validCoordinate(p.coordinate));
  const chosen=all.slice(0,12),end=request.intent.routeType==='loop'?request.anchor:request.end;
  const candidates=chosen.map(p=>({placeId:p.id,
    distanceFromStartMeters:Math.floor(distanceMeters(request.anchor,p.coordinate)),
    bearingFromStartDegrees:bearing(request.anchor,p.coordinate),
    accessState:['documented','excluded'].includes(p.access?.state)?p.access.state:'unknown',
    targetKind:p.access?.state==='documented'&&p.access?.target?.kind==='entrance'?'documented_entrance':'poi',
    ...(validCoordinate(end)?{distanceToEndMeters:Math.floor(distanceMeters(p.coordinate,end))}:{})}));
  const pairs=[];
  for(let i=0;i<chosen.length;i++)for(let j=i+1;j<chosen.length;j++) {
    const a=chosen[i].coordinate,b=chosen[j].coordinate,d=distanceMeters(a,b);
    // Lossless tuples avoid repeating long place IDs and property names 66 times.
    pairs.push([i,j,Math.floor(d),validCoordinate(end)?Math.floor(d+Math.min(
      distanceMeters(request.anchor,a)+distanceMeters(b,end),distanceMeters(request.anchor,b)+distanceMeters(a,end))):null]);
  }
  return {kind:'selection_hints_only',omittedFromTable:all.length-chosen.length,candidates,
    pairColumns:['candidateIndexA','candidateIndexB','straightLineMeters','twoStopChordLowerBoundMeters'],pairs,
    instruction:'Each pair row follows pairColumns; indices are zero-based positions in candidates, never place IDs. Select actual placeId strings from the complete records. A null lower bound means no verified end coordinate. Distances and bearings describe source POIs, not verified paths or visits. The two-stop chord lower bound uses the shorter ordering from start through both source POIs to end; a documented entrance may differ. This table is bounded, not a ranking or exclusion. Collinear highlights may form a valid loop over different real paths. Preserve explicitly requested named highlights; resolve important missing names from sources. Choose an ordered circuit using the complete records and source evidence, then let GraphHopper validate it. Never infer access, connection, safety or actual walking distance from these hints.'};
}

// Revision advice over existing source identities only, never a path-connectivity
// test. Keep the retained highlight and expose other mapped shaping candidates.
export function loopCircuitSelection(request,registered,retainedPlaceIds,failedIds) {
  if(request.intent.routeType!=='loop')return null;
  const eligible=registered.filter(p=>p.source&&validCoordinate(p.coordinate)&&!failedIds.has(p.id)&&p.access?.state!=='excluded');
  const retained=eligible.filter(p=>retainedPlaceIds.includes(p.id));
  const angle=(a,b)=>a===null||b===null?0:Math.min(Math.abs(a-b),360-Math.abs(a-b));
  const alternatives=eligible.filter(p=>!retainedPlaceIds.includes(p.id)).map(p=>({placeId:p.id,
    bearingFromStartDegrees:bearing(request.anchor,p.coordinate),
    straightLineDistanceFromStartMeters:Math.floor(distanceMeters(request.anchor,p.coordinate)),
    separationFromRetainedBearingDegrees:retained.length?Math.min(...retained.map(q=>angle(bearing(request.anchor,p.coordinate),bearing(request.anchor,q.coordinate)))):0,
    straightLineDistancesToRetained:retained.map(q=>({placeId:q.id,meters:Math.floor(distanceMeters(q.coordinate,p.coordinate))}))
  })).sort((a,b)=>b.separationFromRetainedBearingDegrees-a.separationFromRetainedBearingDegrees||a.placeId.localeCompare(b.placeId));
  return {kind:'sourced_circuit_selection_hints_only',retainedPlaceIds:retained.map(p=>p.id),
    sourcedAlternatives:alternatives.slice(0,6),omittedAlternatives:Math.max(0,alternatives.length-6),
    instruction:'Use the already disclosed source records and IDs directly; do not resolve known identities again. Preserve required destinations. After removing failed stops, preserve the loop shape with other sourced route-shaping points; one highlight can remain the only attraction, but start-highlight-start alone supplies no separate return-side shaping point to standard via-point routing. Prefer a plausible circuit within the requested distance. The angular order only highlights spatial alternatives: these are not verified paths or connections, and collinear places are not excluded. GraphHopper, distance, backtracking, access, current information and quality must still validate the result. If no supported circuit can be formed, report failure rather than inventing points or shifting coordinates.'};
}
