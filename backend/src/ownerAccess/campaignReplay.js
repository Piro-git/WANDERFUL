import {isDeepStrictEqual} from 'node:util';
import {buildCustomModel} from '../routing/graphHopperProvider.js';
import {ROUTE_PATH_DETAILS} from '../routing/routeValidation.js';
import {validCoordinate} from '../dynamicResearch/places.js';
import {assertWikidataPlace} from '../dynamicResearch/wikidataPlaces.js';
import {createDynamicItineraryRouter} from '../dynamicResearch/routing.js';
import {safePrivateProgress} from './privatePlanningDiagnostics.js';
const osm=/^osm:(node|way|relation):[1-9][0-9]{0,15}$/;
const fail=()=>{throw Error('campaign_capture_invalid');};
const coord=c=>{if(!validCoordinate(c))fail();return {latitude:c.latitude,longitude:c.longitude};};
const numeric=(n,nullable=false)=>{if(nullable&&n==null)return null;if(!Number.isFinite(n))fail();return n;};
const osmURL=id=>`https://www.openstreetmap.org/${id.slice(4).replace(':','/')}`;
function source(e){
  if(!osm.test(e.id)||e.url!==osmURL(e.id)||!Number.isSafeInteger(e.version)||e.version<1)fail();
  if(e.nodeIds!=null&&(!Array.isArray(e.nodeIds)||e.nodeIds.length>500||e.nodeIds.some(n=>!Number.isSafeInteger(n)||n<1)))fail();
  return {id:e.id,url:e.url,version:e.version,...Object.fromEntries(['updatedAt','retrievedAt','snapshotAt'].filter(k=>e[k]!=null).map(k=>{if(!Number.isFinite(Date.parse(e[k])))fail();return [k,new Date(e[k]).toISOString()];})),
    ...Object.fromEntries(['access','activityAccess'].filter(k=>e[k]!=null).map(k=>{if(!/^[a-z_]{1,30}$/.test(e[k]))fail();return [k,e[k]];})),
    ...(Array.isArray(e.nodeIds)?{nodeIds:[...e.nodeIds]}:{}),...(e.coordinate?{coordinate:coord(e.coordinate)}:{})};
}
function place(p){
  if(p.source?.provider==='wikidata'){
    assertWikidataPlace(p);
    if(p.access&&(p.access.state!=='unknown'||p.access.target||p.access.evidence?.length||p.access.routingTargets?.length))fail();
    return {id:p.id,wikidataId:p.wikidataId,coordinate:coord(p.coordinate),coordinateKind:'entity_coordinate',coordinatePrecisionDegrees:p.coordinatePrecisionDegrees,coordinatePrecisionMeters:p.coordinatePrecisionMeters,source:{provider:'wikidata',url:p.source.url,license:'CC0',attribution:'Wikidata contributors',revision:p.source.revision,updatedAt:p.source.updatedAt,retrievedAt:p.source.retrievedAt},...(p.access?{access:{schemaVersion:1,placeId:p.id,state:'unknown',reason:'source_unavailable',checkedAt:p.access.checkedAt,evidence:[],target:null}}:{})};
  }
  if(!osm.test(p.id))fail();
  const a=p.access,t=a?.target;
  if(p.source?.id!=null&&p.source.id!==p.id)fail();
  return {id:p.id,coordinate:coord(p.coordinate),source:source({...p.source,id:p.id}),
    ...(p.routingRole==='shaping'?{routingRole:'shaping'}:{}),
    ...(a?{access:{schemaVersion:a.schemaVersion??1,placeId:a.placeId??p.id,state:['documented','excluded','unknown'].includes(a.state)?a.state:'unknown',
      evidence:(a.evidence??[]).map(source),target:t?{kind:t.kind,osmId:t.osmId,coordinate:coord(t.coordinate),relationship:t.relationship,
        straightLineOffsetMeters:numeric(t.straightLineOffsetMeters),remainingWalkMeters:null,poiVisitConfirmed:false}:null}}:{})};
}
function geometry(g){
  if(g?.type!=='LineString'||!Array.isArray(g.coordinates)||g.coordinates.length>20000||g.coordinates.some(p=>!Array.isArray(p)||p.length<2||p.length>3||p.some(n=>!Number.isFinite(n))))fail();
  return {type:'LineString',coordinates:structuredClone(g.coordinates)};
}
function details(d){
  if(!d||typeof d!=='object'||Array.isArray(d)||Object.keys(d).some(k=>!ROUTE_PATH_DETAILS.includes(k)))fail();
  // Typed values per detail: ratings and speeds are numbers, get_off_bike is a flag, the rest are enum names.
  const valid=(key,v)=>v===null||(key==='hike_rating'?Number.isInteger(v)&&v>=0&&v<=6:key==='max_speed'?Number.isFinite(v)&&v>=0&&v<=300:
    key==='get_off_bike'?typeof v==='boolean':typeof v==='string'&&/^[a-z_0-9]{1,40}$/i.test(v));
  for(const [key,rows] of Object.entries(d)){
    if(!Array.isArray(rows)||rows.length>20000||rows.some(r=>!Array.isArray(r)||r.length!==3||!Number.isInteger(r[0])||r[0]<0||!Number.isInteger(r[1])||r[1]<r[0]||
      !valid(key,r[2])))fail();
  }
  return structuredClone(d);
}
// A private capture may contain only a complete server-generated walking model.
const walkingModels = [];
for (const activityType of ['hiking','trailRunning']) {
  for (const avoid of [[],['majorRoads'],['steepClimbs'],['majorRoads','steepClimbs']]) {
    for (const difficulty of [undefined,'easy']) {
      walkingModels.push(buildCustomModel({activityType,avoid,difficulty}));
    }
  }
}
const payloadFields=['profile','points','locale','elevation','points_encoded','instructions','details','way_point_max_distance','algorithm','round_trip.distance','round_trip.seed','alternative_route.max_paths','alternative_route.max_weight_factor','alternative_route.max_share_factor','ch.disable','custom_model'];
export function sanitizeCampaignReplay(event,{secrets=[]}={}){
  let out;
  if(event.type==='routing_sources'){
    const r=event.request;
    out={type:event.type,request:{anchor:coord(r.anchor),end:r.end?coord(r.end):null,intent:{activityType:r.intent.activityType,routeType:r.intent.routeType,targetDistanceKm:numeric(r.intent.targetDistanceKm,true),difficulty:r.intent.difficulty??null},
      constraints:{maximumDistanceKm:numeric(r.constraints?.maximumDistanceKm,true),maximumDurationMinutes:numeric(r.constraints?.maximumDurationMinutes,true),maximumElevationGainMeters:numeric(r.constraints?.maximumElevationGainMeters,true),hardAvoidances:r.constraints?.hardAvoidances??[]},locale:r.locale??'en'},places:event.places.map(place)};
  }else if(['provider_request','provider_dispatch'].includes(event.type)){
    const p=event.payload;
    if(Object.keys(p).some(k=>!payloadFields.includes(k))||!['foot','bike'].includes(p.profile)||!['en','de'].includes(p.locale)||!Array.isArray(p.points)||p.points.length>5||p.points.some(c=>!Array.isArray(c)||c.length!==2||!validCoordinate({longitude:c[0],latitude:c[1]})))fail();
    if(p.custom_model !== undefined && (p.profile !== 'foot' || !walkingModels.some(model => isDeepStrictEqual(model, p.custom_model))))fail();
    if(event.type==='provider_dispatch'&&!/^[a-f0-9-]{36}$/.test(event.attemptId))fail();
    out={type:event.type,...(event.type==='provider_dispatch'?{attemptId:event.attemptId}:{}),payload:structuredClone(p)};
  }else if(event.type==='provider_response'){
    const r=event.response;
    if(r.provider!=='graphhopper'||!Array.isArray(r.paths)||r.paths.length>3)fail();
    out={type:event.type,response:{provider:'graphhopper',paths:r.paths.map(p=>({distance:numeric(p.distance),time:numeric(p.time),
      ...(p.ascend!=null?{ascend:numeric(p.ascend)}:{}),...(p.descend!=null?{descend:numeric(p.descend)}:{}),points:geometry(p.points),
      instructions:p.instructions.map(i=>({text:'Provider instruction (text omitted)',distance:numeric(i.distance),time:numeric(i.time),interval:structuredClone(i.interval),sign:i.sign})),
      ...(p.details?{details:details(p.details)}:{}),...(p.snapped_waypoints?{snapped_waypoints:geometry(p.snapped_waypoints)}:{})})),
      ...(r.snapped_waypoints?{snapped_waypoints:geometry(r.snapped_waypoints)}:{})}};
  }else if(event.type==='selection'){
    if([...event.placeIds,...event.requiredPlaceIds].some(id=>!osm.test(id)&&!/^wikidata:Q[1-9][0-9]{0,15}$/.test(id)))fail();
    out={type:event.type,placeIds:[...event.placeIds],requiredPlaceIds:[...event.requiredPlaceIds]};
    if(event.applicationSelection!==undefined){const a=event.applicationSelection;if(!a||Object.keys(a).sort().join()!=='modelDisclosed,modelSelectedName,reason'||!['resolution_budget_exhausted','finalization_reserve_only'].includes(a.reason)||typeof a.modelSelectedName!=='boolean'||typeof a.modelDisclosed!=='boolean')fail();out.applicationSelection={...a};}
    if(event.request&&event.places){const selected=sanitizeCampaignReplay({type:'routing_sources',request:event.request,places:event.places},{secrets});out.request=selected.request;out.selectedSources=selected.places;}
  }else if(event.type==='provider_failure'){
    if(!['configuration_missing','routing_unavailable','route_timed_out','request_cancelled','route_not_found','flexible_mode_unavailable','invalid_request','routing_rate_limited','research_budget_exhausted'].includes(event.code))fail();
    out={type:event.type,code:event.code};
  }else if(event.type==='progress')out={type:event.type,...safePrivateProgress(event.progress)};
  else fail();
  const text=JSON.stringify(out);
  if(Buffer.byteLength(text)>2_000_000||secrets.filter(s=>typeof s==='string'&&s.length>=8).some(s=>text.includes(s))||
    /"(?:authorization|token|apiKey|signature|prompt|rawPrompt|sessionNonce)"\s*:/i.test(text)||/https?:\/\/[^\s"]*(?:\?|@)/.test(text))fail();
  return out;
}
const repairProbe=payload=>(payload?.algorithm==='alternative_route'&&payload.points?.length===2)||(payload?.algorithm==='round_trip'&&payload.points?.length===1);
export async function replayCampaignCapture(events){
  const results=[];let input=null,payload=null;
  for(const event of events){
    if(event.type==='selection'&&event.selectedSources)input={request:event.request,places:event.selectedSources};
    if(event.type==='routing_sources')input=event;
    if(event.type==='provider_dispatch')payload=event.payload;
    if(event.type==='provider_response'){
      // A repair probe (alternatives for one leg, or a round trip inserted at a stop) is not an
      // itinerary measurement.
      if(!input&&repairProbe(payload)){payload=null;continue;}
      if(!input||!payload)fail();
      const replay=createDynamicItineraryRouter({now:()=>Math.max(...input.places.filter(p=>p.source?.provider==='wikidata').map(p=>Date.parse(p.source.retrievedAt)),Date.parse('1970-01-01T00:00:00Z')),provider:{route:async request=>{
        if(JSON.stringify(request.points.map(p=>[p.longitude,p.latitude]))!==JSON.stringify(payload.points))fail();return structuredClone(event.response);
      }}});
      const result=await replay({request:input.request,places:input.places});
      results.push({accepted:result.accepted,reasonCode:result.reasonCode??null,statistics:result.statistics??null,waypointFailures:result.waypointFailures??[],metrics:result.metrics??null});input=null;payload=null;
    }
    // A failed repair probe leaves nothing to replay.
    if(event.type==='provider_failure'&&!input&&repairProbe(payload))payload=null;
    if(event.type==='provider_failure'&&input&&payload){results.push({accepted:false,reasonCode:event.code==='route_not_found'?'route_connection_not_found':event.code,statistics:null});input=null;payload=null;}
  }
  return {schemaVersion:1,kind:'offline_replay_no_provider_calls',results,partialEvidence:!!input||!!payload};
}
