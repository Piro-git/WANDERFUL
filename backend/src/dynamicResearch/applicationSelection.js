import {distanceMeters,validCoordinate} from './places.js';
import {matchesKind,requestedWishKinds,requiredWishKinds,sameName} from './wishCoverage.js';

// When the planning model cannot finish (no usable answer, turns or time used up),
// the application itself proposes itineraries from the places this request already
// researched. Nothing is invented: only registered source records are used, and
// every proposal still goes through the same router, limits, condition and wish
// checks as a model itinerary. Straight lines are selection hints, never distances.
export const APPLICATION_SELECTION=Object.freeze({itineraries:2,stops:3,
  // A sensible circuit's straight-line outline is about 0.7 of its walked length.
  idealChordShare:0.7,maximumChordShare:0.85,fillBelowChordShare:0.5,minimumStopDistanceMeters:100,nearbyShare:0.15});
export const APPLICATION_SELECTION_LIMITATION='The planning assistant could not finish, so Wanderful chose these stops itself from the places it had researched for this request. The route was measured and checked, but not reviewed against your whole request.';
// Used only when the request names no kind of place: Wanderful takes people into nature.
const NATURE=Object.freeze(['peak','viewpoint','waterfall','lake','gorge','rock','cave','spring']);
const DEFAULT_KM=Object.freeze({hiking:10,trailRunning:8,biking:25});

const chord=points=>points.slice(1).reduce((sum,p,i)=>sum+distanceMeters(points[i],p),0);
const keyOf=stops=>JSON.stringify(stops.map(p=>p.id));

// A hike whose way back can be planned over the mapped paths may start with one place
// near the start: the way back fills up the length. A far place only makes the loop too long.
export function nearbyLoopStop({request,places,failedPlaces=new Map(),requiredPlaceIds=new Set(),attemptedKeys=new Set()}) {
  const target=request.intent?.targetDistanceKm*1000,maximum=request.constraints?.maximumDistanceKm*1000;
  if(request.intent?.routeType!=='loop'||!(target>0)||requiredPlaceIds.size||request.understanding?.mustVisitPlaces?.length||!validCoordinate(request.anchor))return null;
  const aim=Math.min(target,maximum>0?maximum:Infinity)*APPLICATION_SELECTION.nearbyShare;
  const required=requiredWishKinds(request),kinds=required.size?[...required]:requestedWishKinds(request);
  return places.filter(p=>typeof p?.id==='string'&&validCoordinate(p.coordinate)&&p.routingRole!=='shaping'&&!failedPlaces.has(p.id)&&
      p.access?.state!=='excluded'&&!attemptedKeys.has(JSON.stringify([p.id]))&&
      (kinds.length?kinds.some(kind=>matchesKind(kind,p.category)):NATURE.includes(p.category)))
    .map(p=>({id:p.id,meters:distanceMeters(request.anchor,p.coordinate)}))
    .filter(p=>p.meters>=APPLICATION_SELECTION.minimumStopDistanceMeters&&p.meters<=aim*2)
    .sort((a,b)=>Math.abs(a.meters-aim)-Math.abs(b.meters-aim)||a.id.localeCompare(b.id))[0]?.id??null;
}

export function applicationItineraries({request,places,failedPlaces=new Map(),requiredPlaceIds=new Set(),attemptedKeys=new Set(),minimumStops=1}) {
  const loop=request.intent?.routeType==='loop';
  const end=loop?request.anchor:request.end;
  if(!validCoordinate(request.anchor)||!validCoordinate(end))return [];
  const targetKm=Number.isFinite(request.intent?.targetDistanceKm)&&request.intent.targetDistanceKm>0?request.intent.targetDistanceKm
    :DEFAULT_KM[request.intent?.activityType]??DEFAULT_KM.hiking;
  const maximumKm=request.constraints?.maximumDistanceKm;
  const target=Math.min(targetKm,Number.isFinite(maximumKm)&&maximumKm>0?maximumKm:Infinity)*1000;
  const direct=distanceMeters(request.anchor,end);
  // The outline can never be shorter than the direct line between the endpoints.
  const ideal=Math.max(target*APPLICATION_SELECTION.idealChordShare,direct);
  const limit=Math.max(target*APPLICATION_SELECTION.maximumChordShare,direct*1.05);

  const pool=places.filter(p=>p&&typeof p.id==='string'&&validCoordinate(p.coordinate)&&p.routingRole!=='shaping'&&
    !failedPlaces.has(p.id)&&p.access?.state!=='excluded'&&
    distanceMeters(request.anchor,p.coordinate)>=APPLICATION_SELECTION.minimumStopDistanceMeters&&
    (loop||distanceMeters(end,p.coordinate)>=APPLICATION_SELECTION.minimumStopDistanceMeters));
  // A destination the user named is never dropped to make a fallback possible:
  // every resolved required place and every named destination must be among the
  // researched places with one exact identity, or the application proposes nothing.
  const required=[...requiredPlaceIds].map(id=>pool.find(p=>p.id===id));
  const mandatory=new Set(requiredPlaceIds);
  for(const name of Array.isArray(request.understanding?.mustVisitPlaces)?request.understanding.mustVisitPlaces:[]) {
    if(required.some(p=>p&&sameName(p.name,name)))continue;
    const matches=pool.filter(p=>sameName(p.name,name));
    if(matches.length!==1)return [];
    required.push(matches[0]);mandatory.add(matches[0].id);
  }
  if(required.some(p=>!p)||required.length>APPLICATION_SELECTION.stops)return [];

  // A loop visits its stops in compass order around the start; a one-way route
  // in their order along the direct line. Both avoid crossing back and forth.
  const longitudeDelta=longitude=>((longitude-request.anchor.longitude+540)%360)-180;
  const position=p=>{
    const east=longitudeDelta(p.coordinate.longitude)*Math.cos(request.anchor.latitude*Math.PI/180),north=p.coordinate.latitude-request.anchor.latitude;
    if(loop)return Math.atan2(east,north);
    const dEast=longitudeDelta(end.longitude)*Math.cos(request.anchor.latitude*Math.PI/180),dNorth=end.latitude-request.anchor.latitude;
    return east*dEast+north*dNorth;
  };
  const ordered=stops=>[...stops].sort((a,b)=>position(a)-position(b)||a.id.localeCompare(b.id));
  const outline=stops=>chord([request.anchor,...ordered(stops).map(p=>p.coordinate),end]);
  const closest=(stops,candidates)=>candidates.filter(p=>!stops.includes(p)).map(p=>({p,length:outline([...stops,p])}))
    .filter(x=>x.length<=limit).sort((a,b)=>Math.abs(a.length-ideal)-Math.abs(b.length-ideal)||a.p.id.localeCompare(b.p.id))[0]?.p??null;

  let stops=[...required];
  if(stops.length&&outline(stops)>limit&&Number.isFinite(maximumKm))return [];
  // Required kinds first, then the other wished kinds in the user's order.
  const requiredKinds=requiredWishKinds(request),wished=requestedWishKinds(request);
  const kinds=[...wished.filter(k=>requiredKinds.has(k)),...wished.filter(k=>!requiredKinds.has(k))];
  const wishStops=new Set();
  for(const kind of kinds) {
    const serving=stops.find(p=>matchesKind(kind,p.category));
    if(serving){wishStops.add(serving.id);continue;}
    if(stops.length>=APPLICATION_SELECTION.stops)continue;
    const chosen=closest(stops,pool.filter(p=>matchesKind(kind,p.category)));
    if(chosen){stops.push(chosen);wishStops.add(chosen.id);}
  }
  // Without a fitting wished place, or with a much too small outline, add the
  // natural highlight that brings the outline closest to the requested size.
  const nature=pool.filter(p=>NATURE.includes(p.category));
  while(stops.length<APPLICATION_SELECTION.stops&&(stops.length<minimumStops||outline(stops)<target*APPLICATION_SELECTION.fillBelowChordShare)) {
    const filler=closest(stops,nature.length?nature:stops.length?[]:pool);
    if(!filler||(stops.length>=minimumStops&&Math.abs(outline([...stops,filler])-ideal)>=Math.abs(outline(stops)-ideal)))break;
    stops.push(filler);
  }
  if(!stops.length)return [];

  const seen=new Set(attemptedKeys),out=[];
  const offer=candidate=>{
    const list=ordered(candidate),key=keyOf(list),reverse=keyOf([...list].reverse());
    if(list.length<minimumStops||seen.has(key)||(loop&&seen.has(reverse)))return;
    seen.add(key);out.push(list.map(p=>p.id));
  };
  offer(stops);
  // A smaller second proposal: give up the optional stop that serves no wish
  // (otherwise the last optional one), never a required destination.
  const optional=stops.filter(p=>!mandatory.has(p.id));
  const dropped=optional.find(p=>!wishStops.has(p.id))??optional.at(-1);
  if(dropped&&stops.length>1)offer(stops.filter(p=>p!==dropped));
  // Or, with a single optional stop, the next best single place of the same kind.
  if(dropped&&stops.length===1) {
    const other=closest([],pool.filter(p=>p!==dropped&&p.category===dropped.category));
    if(other)offer([other]);
  }
  // A retracing loop can exhaust the first choice and its reverse. Swap one
  // optional stop for another mapped place so the router can test a new circuit.
  if(!out.length&&loop&&minimumStops>1) {
    const replacements=optional.flatMap(stop=>pool.filter(p=>!stops.includes(p)&&
      (!wishStops.has(stop.id)||p.category===stop.category)).map(p=>{
        const candidate=stops.map(s=>s===stop?p:s);
        return {candidate,length:outline(candidate)};
      })).filter(x=>x.length<=limit).sort((a,b)=>Math.abs(a.length-ideal)-Math.abs(b.length-ideal));
    for(const {candidate} of replacements) {
      offer(candidate);
      if(out.length>=APPLICATION_SELECTION.itineraries)break;
    }
  }
  return out.slice(0,APPLICATION_SELECTION.itineraries);
}
