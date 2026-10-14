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
