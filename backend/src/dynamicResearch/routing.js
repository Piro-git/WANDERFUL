import {MAX_HIKING_FORKS,routingName} from '../routing/hikingProviders.js';
import {safeWaypointFailure,safeWaypointTarget,safeWaypointFailures} from '../llmPlanning/waypointFailureEvidence.js';
import {safeBacktrackingFailure,measureRepeatedPath} from '../llmPlanning/backtrackingGeometry.js';
import {validCoordinate,distanceMeters} from './places.js';
import {evaluateLLMRouteCandidateV1} from '../llmPlanning/llmFirstPlanningOrchestrator.js';
import {BIKE_ROUTE_PATH_DETAILS,validateRouteRequest} from '../routing/routeValidation.js';
import {RouteError} from '../routing/routeErrors.js';
import {assertWikidataPlace} from './wikidataPlaces.js';
import {measuredPavedShare,measuredWayShares} from './wayShares.js';
import {rememberGeometry} from './legRepair.js';
import {automaticSacLimit,highestSac} from './pathDifficulty.js';
import {stopLimit} from './hikingTrip.js';
import {promptLanguage} from './wishCoverage.js';
import {WATERFALL_APPROACH_KIND,WATERFALL_APPROACH_MAX_METERS,waterfallApproachOffset,waterfallApproachText} from './waterfallApproach.js';

export function prefersTrailWays(request) {
  return ['hiking','trailRunning'].includes(request.intent.activityType) &&
    !(request.understanding?.companions ?? []).some(c => c === 'stroller' || c === 'wheelchair');
}

// A soft preference only. The surface does not verify forest cover or quiet.
export function prefersNaturalSurface(request) {
  return request?.intent?.activityType==='hiking'&&prefersTrailWays(request)&&
    (request.preferences?.desiredFeatures??[]).some(f=>/^(forest|quiet|quiet route)$/i.test(String(f).trim()));
}

function footRoutingPreferences(request) {
  if (!prefersTrailWays(request)) return undefined;
  const requested = new Set([...(request.preferences?.avoidFeatures ?? []), ...(request.constraints?.hardAvoidances ?? [])]);
  return {
    activityType: request.intent.activityType,
    avoid: ['majorRoads','steepClimbs'].filter(value => requested.has(value)),
    ...(request.intent.difficulty === 'easy' ? {difficulty:'easy'} : {})
  };
}

// A direct hike or trail run asks GraphHopper for its own alternative paths in
// the same call. The standard graph serves these without flexible mode, so the
// walking cost model is not sent with them. An alternative replaces the first
// path only for a measured improvement in roads or preferred surface and a bounded
// detour; every later check applies to the chosen path unchanged.
export const TRAIL_ALTERNATIVES=Object.freeze({maxPaths:3,maxWeightFactor:1.4,maxShareFactor:0.6,maximumDetourRatio:1.25,minimumShareGain:0.05});
const usesTrailAlternatives=(request,places)=>request.intent.routeType==='pointToPoint'&&places.length===0&&prefersTrailWays(request);
// Greener alternatives first (fewest streets/paved footways), GraphHopper's first path last.
export function trailAlternativeOrder(paths,request) {
  const first=paths?.[0];
  if(!Array.isArray(paths)||!first)return [];
  if(paths.length<2||!(first.distance>0))return [first];
  const base=measuredWayShares(first,true),baseBuilt=base?.builtWays??base?.street;
  const basePaved=prefersNaturalSurface(request)?measuredPavedShare(first):null;
  if(!Number.isFinite(baseBuilt)&&basePaved===null)return [first];
  const greener=paths.slice(1).flatMap(path=>{
    if(!(path?.distance>0)||path.distance>first.distance*TRAIL_ALTERNATIVES.maximumDetourRatio)return [];
    const ways=measuredWayShares(path,true),built=ways?.builtWays;
    const paved=basePaved===null?null:measuredPavedShare(path);
    const step=TRAIL_ALTERNATIVES.minimumShareGain;
    const fewerRoads=Number.isFinite(baseBuilt)&&Number.isFinite(built)&&built<=baseBuilt-step;
    const lessPaving=paved!==null&&paved<=basePaved-step&&
      (!Number.isFinite(baseBuilt)||(Number.isFinite(built)&&built<=baseBuilt&&ways.street<=base.street));
    return fewerRoads||lessPaving?[{path,built,paved}]:[];
  }).sort((a,b)=>(Number.isFinite(baseBuilt)?a.built-b.built:0)||
    (a.paved!==null&&b.paved!==null?a.paved-b.paved:0));
  return [...greener.map(g=>g.path),first];
}
export const selectTrailAlternative=paths=>trailAlternativeOrder(paths)[0];

// Many castles and viewpoints lie off every bike-legal way. For a client that can show it,
// a ride may stop at the point where GraphHopper itself joins such a stop to the bike network,
// never at an invented coordinate. The stop is then not reported as reached: the response
// names that point and its straight-line distance to the stop, which the rider covers on foot.
export const BIKE_STOP_APPROACH=Object.freeze({minimumMeters:100,maximumMeters:400,
  limitation:'Some stops lie off the bike network. The route goes to the nearest rideable point; the shown straight-line distance to the stop is not part of the route.'});
const offersBikeApproach=request=>request.intent.activityType==='biking'&&(request.clientFeatures??[]).includes('bike_stop_approach');
function providerSnappedPoints(path,response,count) {
  const coordinates=(path?.snapped_waypoints??response?.snapped_waypoints)?.coordinates;
  if(!Array.isArray(coordinates)||coordinates.length!==count)return null;
  const points=coordinates.map(c=>Array.isArray(c)?{latitude:c[1],longitude:c[0]}:null);
  return points.every(validCoordinate)?points:null;
}

// The pins shape the request only. The checks below see the start and the turns, as without them.
function withLoopPins(points,legs) {
  if(legs.length!==points.length-1)throw new TypeError('invalid_loop_pins');
  const all=[points[0]],pins=[],stops=[];
  for(const [i,leg] of legs.entries()) {
    for(const pin of leg){pins.push(all.length);all.push(pin);}
    stops.push(all.push(points[i+1])-1);
  }
  const chords=line=>line.slice(1).reduce((sum,p,i)=>sum+distanceMeters(line[i],p),0);
  return pins.length?{points:all,pins,stops,share:1-chords(points)/Math.max(1,chords(all))}:null;
}
function withoutLoopPins(response,pins) {
  const drop=new Set(pins);
  return {...response,paths:response.paths.map(path=>({...path,snapped_waypoints:{...path.snapped_waypoints,
    coordinates:path.snapped_waypoints.coordinates.filter((_,i)=>!drop.has(i))}}))};
}

// GraphHopper may also return the points it generated for a round trip. Only the start and
// the return to it were requested, so only those snaps are checked against the start.
function roundTripEvaluation(providerResponse,anchor) {
  const path=providerResponse?.paths?.[0],own=path?.snapped_waypoints;
  const coordinates=(own??providerResponse?.snapped_waypoints)?.coordinates;
  if(!Array.isArray(coordinates)||coordinates.length<2)return {providerResponse,waypoints:[anchor]};
  const snapped={type:'LineString',coordinates:[coordinates[0],coordinates.at(-1)]};
  return {waypoints:[anchor,anchor],providerResponse:own
    ?{...providerResponse,paths:[{...path,snapped_waypoints:snapped},...providerResponse.paths.slice(1)]}
    :{...providerResponse,snapped_waypoints:snapped}};
}

// All geometry/statistics originate in the central routing provider; model output contains IDs only.
// roundTrip ({seed}) asks GraphHopper for its own loop of the requested distance from the start,
// without stops; every check below applies to it unchanged.
export function createDynamicItineraryRouter({provider,onPrivateReplay,now=Date.now}) {
  const geometryProvider = provider?.id ?? 'graphhopper';
  const name = routingName(geometryProvider);
  // insertedRoundTripMeters: internal to the circuit router's loop extension, the length of a
  // GraphHopper round trip stitched into this itinerary. Like a round trip request, that part is
  // exempt from the detour limit against the straight lines between the stops.
  // loopPins: internal to the circuit router, returns points of a planned loop for each leg.
  // The detour limit then compares the route with the straight lines through these points.
  // Only openrouteservice needs them, and it counts a request once whatever its points.
  return async({request,places,roundTrip=null,insertedRoundTripMeters=0,loopPins=null},{signal,hikingCorridor=false}={})=>{
    const {intent}=request;
    // Extra points belong only to the internal hiking detour pass. The model
    // and client never exceed the stop limit of this request.
    const shapingIndices=places.flatMap((p,i)=>p.routingRole==='shaping'?[i]:[]);
    const extended=hikingCorridor&&['geoapify','openrouteservice'].includes(geometryProvider)&&intent?.activityType==='hiking'&&
      intent.routeType==='pointToPoint'&&prefersTrailWays(request)&&shapingIndices.length<=MAX_HIKING_FORKS&&
      shapingIndices.every(i=>places[i].trailJunction&&places[i].source?.provider==='openstreetmap'&&
        places[i].access?.evidence?.some(e=>e.id===places[i].id))&&new Set(places.map(p=>p.id)).size===places.length;
    if(places.length>stopLimit(request)+(extended?shapingIndices.length:0))return {accepted:false,reasonCode:'too_many_places'};
    if(!['hiking','trailRunning','biking'].includes(intent?.activityType))throw new TypeError('invalid_research_activity');
    const target=intent.targetDistanceKm;
    if(target!=null&&(!Number.isFinite(target)||target<=0))throw new TypeError('invalid_research_constraints');
    if(roundTrip&&(intent.routeType!=='loop'||places.length||target==null||!Number.isSafeInteger(roundTrip.seed)||roundTrip.seed<0))
      throw new TypeError('invalid_round_trip');
    if(!Number.isFinite(insertedRoundTripMeters)||insertedRoundTripMeters<0||(insertedRoundTripMeters>0&&(roundTrip||intent.routeType!=='loop')))
      throw new TypeError('invalid_round_trip');
    const constraints=request.constraints??{};
    const hardAvoidances=constraints.hardAvoidances??[];
    if(!Array.isArray(hardAvoidances)||hardAvoidances.some(x=>!['majorRoads','repeatedPath'].includes(x))) {
      return {accepted:false,reasonCode:'hard_constraint_evidence_unavailable'};
    }
    for(const key of ['maximumDistanceKm','maximumDurationMinutes','maximumElevationGainMeters']) {
      if(constraints[key]!=null&&(!Number.isFinite(constraints[key])||constraints[key]<=0))throw new TypeError('invalid_research_constraints');
    }
    if(places.some(p=>p.access?.state==='excluded'))return {accepted:false,reasonCode:'access_excluded'};
    for(const p of places)if(p.source?.provider==='wikidata') {
      assertWikidataPlace(p,{now:now()});
      // Nearby OSM junctions are independent shaping evidence, not access to the entity.
      if(p.access?.state==='documented'||p.access?.target||p.access?.evidence?.length)throw new TypeError('invalid_access_evidence');
    }
    const targets=places.map(routingTargetForPlace);
    const points=roundTrip?[request.anchor]:[request.anchor,...targets,intent.routeType==='loop'?request.anchor:request.end];
    const targetEvidence=index=>{
      const place=places[index-1],target=targets[index-1];
      if(!place)return safeWaypointTarget({kind:'endpoint',accessState:'not_applicable',sourceOffsetMeters:0,poiVisitConfirmed:false});
      const entrance=place.access?.state==='documented'&&place.access?.target?.kind==='entrance';
      return safeWaypointTarget({kind:place.waterfallApproach?WATERFALL_APPROACH_KIND:entrance?'mapped_entrance':place.source?.provider==='wikidata'?'poi_entity_coordinate':place.id.startsWith('osm:way:')?'poi_way_center':place.id.startsWith('osm:relation:')?'poi_relation_center':'poi_node',
        accessState:place.access?.state??'unknown',sourceOffsetMeters:distanceMeters(place.waterfallApproach?.coordinate??place.coordinate,target),poiVisitConfirmed:false});
    };
    const alternatives=geometryProvider==='graphhopper'&&usesTrailAlternatives(request,places);
    const routeRequest=validateRouteRequest({profile:intent.activityType==='biking'?'bike':'foot',routeType:intent.routeType,points,
      ...(roundTrip?{algorithm:'round_trip',roundTrip:{distanceMeters:Math.round(target*1000),seed:roundTrip.seed}}
      :alternatives?{algorithm:'alternative_route',alternativeRoute:{maxPaths:TRAIL_ALTERNATIVES.maxPaths,
        maxWeightFactor:TRAIL_ALTERNATIVES.maxWeightFactor,maxShareFactor:TRAIL_ALTERNATIVES.maxShareFactor}}
        :{preferences:footRoutingPreferences(request)}),
      locale:request.locale??'en',includeElevation:true,includeInstructions:true,includePathDetails:['surface','road_class',...(intent.activityType==='biking'?BIKE_ROUTE_PATH_DETAILS:['hike_rating'])]});
    if(onPrivateReplay)await onPrivateReplay({type:'routing_sources',request,places});
    const pinned=loopPins&&geometryProvider==='openrouteservice'?withLoopPins(points,loopPins()):null;
    // Nobody asked for the turns and forks chosen here, so the hike does not announce them as reached.
    const silent=geometryProvider==='graphhopper'?[]:pinned
      ?[...pinned.pins,...shapingIndices.map(i=>pinned.stops[i])].map(i=>i-1).sort((a,b)=>a-b):shapingIndices;
    let providerResponse;
    try {
      providerResponse=await provider.route(pinned?validateRouteRequest({...routeRequest,points:pinned.points}):routeRequest,
        {signal,unsimplifiedGeometry:true,...(silent.length?{shapingIndices:silent}:{}),
        retryDisconnectedEndpoints:intent.routeType==='pointToPoint'&&places.length===0&&routeRequest.profile==='foot'});
      if(pinned)providerResponse=withoutLoopPins(providerResponse,pinned.pins);
    } catch (error) {
      // A provider-confirmed missing connection is itinerary feedback, not a service outage.
      // The state machine may ask the model for a distinct revision inside the same route budget.
      if (!signal?.aborted && error instanceof RouteError && error.code === 'route_not_found') {
        return {accepted:false,reasonCode:error.providerReason==='outside_coverage'?'route_area_outside_coverage':
          error.providerReason==='point_not_found'?'route_point_not_found':'route_connection_not_found'};
      }
      throw error;
    }
    // Each greener alternative runs every check below; the first path is the
    // fallback, so a valid first path is never lost to a failing alternative.
    if(alternatives&&Array.isArray(providerResponse?.paths)&&providerResponse.paths.length>1) {
      const order=trailAlternativeOrder(providerResponse.paths,request);
      for(const candidate of order.slice(0,-1)) {
        const result=evaluated({...providerResponse,paths:[candidate]});
        if(result.accepted)return result;
      }
      return evaluated({...providerResponse,paths:[order.at(-1)]});
    }
    return evaluated(providerResponse);
    // The measured geometry stays with the result for the circuit router's leg repair only.
    function evaluated(response){return rememberGeometry(evaluatePath(response),response);}
    function evaluatePath(providerResponse) {
    const path=providerResponse?.paths?.[0];
    // Where the provider joined each stop that is too far from a rideable way to the bike network.
    const bikeApproaches=()=>{
      const snapped=offersBikeApproach(request)&&path&&!flatGeometryStatisticsConflict(path)?providerSnappedPoints(path,providerResponse,points.length):null;
      return (snapped?places:[]).flatMap((p,i)=>{
        if(p.routingRole==='shaping'||p.bikeApproach)return [];
        const point=snapped[i+1],offset=distanceMeters(p.coordinate,point);
        if(distanceMeters(targets[i],point)<=BIKE_STOP_APPROACH.minimumMeters||offset<=BIKE_STOP_APPROACH.minimumMeters||offset>BIKE_STOP_APPROACH.maximumMeters)return [];
        return [{placeId:p.id,coordinate:{latitude:point.latitude,longitude:point.longitude},straightLineOffsetMeters:Math.round(offset)}];
      });
    };
    // Statistics are disclosed only after validating real geometry, instructions and provenance.
    const evaluation=roundTrip?roundTripEvaluation(providerResponse,request.anchor):{providerResponse,waypoints:points};
    const exempt=insertedRoundTripMeters||(path?.distance??0)*(pinned?.share??0);
    const quality=evaluateLLMRouteCandidateV1({intent:{...intent,targetDistanceKm:null},routeRequest,requestedWaypoints:evaluation.waypoints,
      providerResponse:evaluation.providerResponse,maximumWaypointApproachMeters:100,...(exempt>0?{insertedRoundTripMeters:exempt}:{})},geometryProvider);
    if(!quality.accepted) {
      const failed=quality.failedWaypointIndex;
      const unreachedPlaceId=Number.isInteger(failed)&&failed>0&&failed<=places.length&&
        ['waypoint_snap_exceeded','waypoint_not_reached'].includes(quality.reasonCode)
        ? places[failed-1].id : null;
      const unreachedPlaceIds=[...new Set([unreachedPlaceId,
        ...(quality.unreachedWaypointIndices?.length&&!flatGeometryStatisticsConflict(path)?quality.unreachedWaypointIndices
          .filter(i=>i>0&&i<=places.length).map(i=>places[i-1].id):[])].filter(Boolean))];
      const backtrackingEvidence=quality.backtrackingEvidence&&!flatGeometryStatisticsConflict(path)?safeBacktrackingFailure(quality.backtrackingEvidence,intent.routeType):null;
      const waypointFailures=safeWaypointFailures(quality.waypointFailures);
      return {accepted:false,reasonCode:quality.reasonCode,
        ...(quality.geometryCause?{geometryCause:quality.geometryCause}:{}),
        ...(waypointFailures?.some(row=>row.role!=='stop'&&row.reasonCode==='waypoint_snap_exceeded')?{anchorOutOfRange:true}:{}),
        ...(waypointFailures&&!flatGeometryStatisticsConflict(path)?{waypointFailures}:{}),
        ...(Number.isFinite(quality.rejectedCandidateDistanceMeters)&&!flatGeometryStatisticsConflict(path)
          ?{rejectedCandidateDistanceMeters:quality.rejectedCandidateDistanceMeters}:{}),
        ...(quality.waypointEvidence?{targetEvidence:targetEvidence(failed)}:{}),
        ...(backtrackingEvidence?{backtrackingEvidence}:{}),
        ...(safeWaypointFailure(quality.waypointEvidence,quality.reasonCode)?{waypointEvidence:safeWaypointFailure(quality.waypointEvidence,quality.reasonCode)}:{}),
        ...(unreachedPlaceIds.length?{unreachedPlaceIds}:{}),...withApproaches(bikeApproaches())};
    }
    const coordinates=quality.path.points.coordinates;
    const endpointDistance=(point,coordinate)=>distanceMeters(point,{longitude:coordinate[0],latitude:coordinate[1]});
    if(endpointDistance(points[0],coordinates[0])>100||endpointDistance(points.at(-1),coordinates.at(-1))>100) {
      return {accepted:false,reasonCode:'route_anchor_not_reached'};
    }
    if (flatGeometryStatisticsConflict(quality.path)) {
      return {accepted:false,reasonCode:'invalid_statistics'};
    }
    const statistics={distanceMeters:path.distance,durationSeconds:path.time/1000,elevationGainMeters:path.ascend??null};
    const rejected=reasonCode=>({accepted:false,reasonCode,statistics});
    const unreached=quality.waypointChecks.filter(c=>c.snapDistanceMeters>100||c.routeApproachMeters>100);
    if(unreached.length) {
      const failed=unreached[0],index=failed.waypointIndex;
      const waypointEvidence=safeWaypointFailure({index,count:points.length,
        role:index===0?'start':index===points.length-1?'end':'stop',
        measurement:failed.snapDistanceMeters>100?'source_to_snap':'source_to_path',
        distanceMeters:failed.snapDistanceMeters>100?failed.snapDistanceMeters:failed.routeApproachMeters,thresholdMeters:100},'place_approach_too_far');
      return {...rejected('place_approach_too_far'),waypointFailures:unreached.map(c=>({reasonCode:'place_approach_too_far',
        index:c.waypointIndex,count:points.length,role:c.waypointIndex===0?'start':c.waypointIndex===points.length-1?'end':'stop',
        measurement:c.snapDistanceMeters>100?'source_to_snap':'source_to_path',distanceMeters:c.snapDistanceMeters>100?c.snapDistanceMeters:c.routeApproachMeters,thresholdMeters:100})),targetEvidence:targetEvidence(index),unreachedPlaceIds:unreached.map(c=>places[c.waypointIndex-1]?.id).filter(Boolean),
        reachedPlaceIds:quality.waypointChecks.filter(c=>c.snapDistanceMeters<=100&&c.routeApproachMeters<=100).map(c=>places[c.waypointIndex-1]?.id).filter(Boolean),
        ...(waypointEvidence?{waypointEvidence}:{}),...withApproaches(bikeApproaches())};
    }
    if((constraints.maximumDistanceKm!=null&&path.distance>constraints.maximumDistanceKm*1000)||
      (constraints.maximumDurationMinutes!=null&&path.time>constraints.maximumDurationMinutes*60000)||
      (constraints.maximumElevationGainMeters!=null&&(!Number.isFinite(path.ascend)||path.ascend>constraints.maximumElevationGainMeters)))return rejected('hard_constraint_exceeded');
    if(hardAvoidances.includes('majorRoads')) {
      const details=path.details?.road_class;
      let covered=0;
      if(!Array.isArray(details)||details.length===0)return rejected('road_evidence_unavailable');
      for(const [from,to,road] of details) {
        if(from!==covered||!Number.isInteger(to)||to<=from||!['path','track','footway','pedestrian','cycleway','steps','service','residential','living_street'].includes(road))return rejected('road_exclusion_unverified');
        covered=to;
      }
      if(covered!==path.points.coordinates.length-1)return rejected('road_evidence_incomplete');
    }
    if(hardAvoidances.includes('repeatedPath')) {
      const repeated=measureRepeatedPath(quality.path.points.coordinates.map(p=>({longitude:p[0],latitude:p[1]})));
      if(!repeated.complete)return rejected('hard_constraint_evidence_unavailable');
      if(repeated.ratio>0.02)return rejected('repeated_path_excluded');
    }
    if(target!=null&&(path.distance<target*1000*0.8||path.distance>target*1000*1.3))return rejected('soft_distance_deviation');
    // The application chose these turns, so nobody asked for a graded mountain path.
    if(intent.activityType==='hiking'&&places.length&&places.every(p=>p.routingRole==='shaping'&&p.trailJunction)&&
      highestSac(path)>automaticSacLimit(request))return rejected('difficulty_evidence_conflict');
    const waterfallVisits=new Map(),waterfallLimitations=[];
    for(const [index,point] of places.entries()) {
      const waterfall=point.waterfallApproach;
      if(!waterfall)continue;
      const snapped=providerSnappedPoints(path,providerResponse,points.length)?.[index+1];
      const offset=waterfallApproachOffset(waterfall.coordinate,point.coordinate);
      const snappedOffset=snapped?waterfallApproachOffset(waterfall.coordinate,snapped):null;
      // The mapped junction and GraphHopper's routed approach both fit the cap,
      // even with the ordinary waypoint-to-geometry tolerance.
      if(offset===null||snappedOffset===null||Math.max(offset,snappedOffset)+quality.waypointChecks[index+1].routeApproachMeters>WATERFALL_APPROACH_MAX_METERS)
        return rejected('place_approach_too_far');
      const meters=Math.round(offset);
      waterfallVisits.set(point.id,{placeId:point.id,waterfallId:waterfall.id,targetKind:WATERFALL_APPROACH_KIND,
        targetReached:true,poiVisitConfirmed:false,targetCoordinate:point.coordinate,straightLineOffsetMeters:meters});
      waterfallLimitations.push(waterfallApproachText(promptLanguage(request),waterfall.name,meters));
    }
    const approached=places.some(p=>p.bikeApproach);
    return {accepted:true,stopVisits:places.map(p=>waterfallVisits.get(p.id)??(p.bikeApproach
        ?{placeId:p.id,targetKind:'bike_network_point',targetReached:true,poiVisitConfirmed:false,
          targetCoordinate:{...p.bikeApproach.coordinate},straightLineOffsetMeters:p.bikeApproach.straightLineOffsetMeters}
        :{placeId:p.id,targetKind:p.access?.target?.kind??'poi',targetReached:true,poiVisitConfirmed:false})),geometryProvider,path:quality.path,statistics,waypointChecks:quality.waypointChecks,
      metrics:quality.metrics,limitations:['Routes are planning aids. Check weather, local rules, trail conditions and water availability.',
        'Mapped place categories do not verify current views, access or safety.',...(approached?[BIKE_STOP_APPROACH.limitation]:[]),...waterfallLimitations],
      explanation:roundTrip?`GraphHopper calculated a ${(path.distance/1000).toFixed(1)} km round trip from your start against your requested ${target} km.`:
        target==null?`Gemini selected and ordered sourced places. ${name} calculated the route.`:
        `Gemini selected and ordered sourced places. ${name} measured ${(path.distance/1000).toFixed(1)} km against your requested ${target} km.`};
    }
  };
}

// Shared by proposal preflight and final provider request construction. A POI
// center must not accidentally become a hard-limit bound for a mapped entrance.
const withApproaches=list=>list.length?{bikeApproaches:list}:{};
export function routingTargetForPlace(p) {
  // Set only by the circuit router, from the provider's own snap of this stop on a bike ride.
  if(p.bikeApproach)return p.bikeApproach.coordinate;
  const a=p.access;
  if(a?.state!=='documented'||a.target?.kind!=='entrance')return p.coordinate;
  const t=a.target,poi=a.evidence?.find(e=>e.id===p.id);
  const nodeID=Number(t.osmId?.split(':').at(-1));
  if(a.placeId!==p.id||t.relationship!=='entrance_node_on_poi_boundary'||!validCoordinate(t.coordinate)||
    !p.id.startsWith('osm:way:')||!t.osmId?.startsWith('osm:node:')||!Number.isSafeInteger(nodeID)||nodeID<=0||
    !a.evidence?.some(e=>e.id===t.osmId)||!Array.isArray(poi?.nodeIds)||poi.nodeIds.length<4||
    poi.nodeIds[0]!==poi.nodeIds.at(-1)||!poi.nodeIds.includes(nodeID)||t.poiVisitConfirmed!==false||t.remainingWalkMeters!==null)throw new TypeError('invalid_access_evidence');
  return t.coordinate;
}

function flatGeometryStatisticsConflict(path) {
  const points = path.points.coordinates;
  // Do not mistake a sparse 2D chord or real elevation for an invalid distance.
  // Tighten only complete, flat 3D evidence with explicitly zero ascent/descent.
  if (path.ascend !== 0 || path.descend !== 0 ||
      points.some(p => p.length !== 3 || !Number.isFinite(p[2]))) return false;
  const baseElevation = points[0][2];
  if (points.some(p => Math.abs(p[2] - baseElevation) > 0.1)) return false;
  let horizontal = 0;
  for (let i = 1; i < points.length; i++) {
    horizontal += distanceMeters(
      {longitude:points[i-1][0],latitude:points[i-1][1]},
      {longitude:points[i][0],latitude:points[i][1]});
  }
  // Screening allowance: 1% for geodesic/model differences, minimum 10m.
  // Extra vertices must not buy a larger error budget for the same route.
  // This screens unresolved conflicts; it is not a universal error bound for
  // simplification. Hosted behaviour still requires a live provider receipt.
  const allowance = Math.max(10, horizontal * 0.01);
  return Math.abs(path.distance - horizontal) > allowance;
}
