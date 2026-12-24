import {distanceMeters,validCoordinate,PLACE_LIMITS,PLACE_SEARCH_KINDS} from './places.js';
import {matchesKind,requestedWishKinds,requiredWishKinds,sameName} from './wishCoverage.js';

// Structured wishes only, never a prompt regex or regional default. Older apps send
// display labels ("Views"), newer ones raw values ("viewpoint"); forest, quiet and
// sunset name no mappable place and stay with the planner as preferences.
const FEATURE_KINDS=Object.freeze({views:['viewpoint'],view:['viewpoint'],viewpoint:['viewpoint'],
  water:['lake','waterfall'],alpine_hut:['hut']});
const featureKinds=value=>{
  const key=typeof value==='string'?value.trim().toLowerCase():'';
  return FEATURE_KINDS[key]??(PLACE_SEARCH_KINDS.includes(key)?[key]:[]);
};
// Default outing length per activity when the request names none (AGENTS.md defaults).
const DEFAULT_KM=Object.freeze({hiking:10,trailRunning:8,biking:25});
const clamp=(value,low,high)=>Math.min(high,Math.max(low,value));
function midpoint(a,b) {
  const lon=a.longitude+(((b.longitude-a.longitude+540)%360)-180)/2;
  return {latitude:(a.latitude+b.latitude)/2,longitude:((lon+540)%360)-180};
}
export function initialPlaceSearch(request) {
  const features=request.preferences?.desiredFeatures,wishes=request.understanding?.wishKinds;
  if(features!==undefined&&(!Array.isArray(features)||features.length>16))return null;
  // Reserve search slots for required hiking wishes before the six-kind cap.
  const required=request.intent?.activityType==='hiking'?requiredWishKinds(request):[];
  const ordered=[...required,...(Array.isArray(wishes)?wishes.slice(0,16):[]),...requestedWishKinds(request),...(features??[])].flatMap(featureKinds);
  const kinds=[...new Set(ordered)].slice(0,6).sort();
  if(!kinds.length)return null;
  const requested=[request.intent?.targetDistanceKm,request.constraints?.maximumDistanceKm].find(km=>Number.isFinite(km)&&km>=1&&km<=100)??null;
  const end=request.intent?.routeType==='pointToPoint'&&validCoordinate(request.end)&&validCoordinate(request.anchor)?request.end:null;
  const direct=end?distanceMeters(request.anchor,end):0;
  // A loop stays around its start: no point of a loop of length L is farther than L/2.
  if(!end||direct<500) {
    const target=requested??DEFAULT_KM[request.intent?.activityType]??DEFAULT_KM.hiking;
    return {radiusMeters:clamp(Math.round(target*500),250,PLACE_LIMITS.maximumRadiusMeters),kinds};
  }
  // A one-way route of length L stays inside the ellipse with foci start and end;
  // a band of its half-width around the straight line contains that ellipse.
  // A stated length above the line sets L (trails are never perfectly straight);
  // otherwise assume a typical 1.4x trail detour. The circle around the midpoint
  // covers the band up to the 20 km source radius; beyond that the ends fall outside.
  const length=requested!==null&&requested*1000>direct?Math.max(requested*1000,direct*1.05):direct*1.4;
  const widthMeters=Math.round(clamp(Math.sqrt((length/2)**2-(direct/2)**2),1000,5000));
  return {anchor:midpoint(request.anchor,end),radiusMeters:Math.min(PLACE_LIMITS.maximumRadiusMeters,Math.ceil(direct/2+widthMeters)),kinds,
    corridor:{from:{latitude:request.anchor.latitude,longitude:request.anchor.longitude},to:{latitude:end.latitude,longitude:end.longitude},widthMeters}};
}
function bearing(a,b) {
  if(distanceMeters(a,b)<1)return null;
  const radians=Math.PI/180,lat=a.latitude*radians,end=b.latitude*radians,delta=(b.longitude-a.longitude)*radians;
  return Math.round((Math.atan2(Math.sin(delta)*Math.cos(end),Math.cos(lat)*Math.sin(end)-Math.sin(lat)*Math.cos(end)*Math.cos(delta))/radians+360)%360)%360;
}
// A dense cluster of a single category can crowd all other wishes out of
// the pair table. Keep the source order within each group and the full registry.
function tablePlaces(request,all) {
  const limit=12;
  if(request.intent.activityType!=='hiking'||all.length<=limit)return all.slice(0,limit);
  const eligible=all.filter(p=>p.access?.state!=='excluded'&&p.routingRole!=='shaping');
  const chosen=new Set();
  for(const name of request.understanding?.mustVisitPlaces??[]) {
    const matches=eligible.filter(p=>sameName(p.name,name));
    if(matches.length===1)chosen.add(matches[0]);
  }
  for(const kind of new Set([...requiredWishKinds(request),...requestedWishKinds(request)])) {
    const matches=p=>matchesKind(kind,p.category);
    if([...chosen].some(matches))continue;
    const candidate=eligible.find(p=>matches(p)&&p.access?.state==='documented')??eligible.find(matches);
    if(candidate)chosen.add(candidate);
  }
  return [...new Set([...chosen,...eligible,...all])].slice(0,limit);
}
// Small supplemental table only. All complete records remain available separately.
// A straight line is not a route, and collinearity never excludes a candidate.
export function spatialSelectionHints(request,registered) {
  const all=registered.filter(p=>typeof p.id==='string'&&p.source&&validCoordinate(p.coordinate));
  const chosen=tablePlaces(request,all),end=request.intent.routeType==='loop'?request.anchor:request.end;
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
    instruction:'Each pair row follows pairColumns; indices are zero-based positions in candidates, never place IDs. Select actual placeId strings from the complete records. A null lower bound means no verified end coordinate. Distances and bearings describe source POIs, not verified paths or visits. The two-stop chord lower bound uses the shorter ordering from start through both source POIs to end; a documented entrance may differ. This table is bounded, not a ranking or exclusion. Collinear highlights may form a valid loop over different real paths. Preserve explicitly requested named highlights; resolve important missing names from sources. Choose an ordered circuit using the complete records and source evidence, then let the routing service validate it. Never infer access, connection, safety or actual walking distance from these hints.'};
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
    instruction:'Use the already disclosed source records and IDs directly; do not resolve known identities again. Preserve required destinations. After removing failed stops, preserve the loop shape with other sourced route-shaping points; one highlight can remain the only attraction, but start-highlight-start alone supplies no separate return-side shaping point to standard via-point routing. Prefer a plausible circuit within the requested distance. The angular order only highlights spatial alternatives: these are not verified paths or connections, and collinear places are not excluded. Routing, distance, backtracking, access, current information and quality must still validate the result. If no supported circuit can be formed, report failure rather than inventing points or shifting coordinates.'};
}
