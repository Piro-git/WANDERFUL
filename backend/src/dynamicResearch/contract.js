import {validCoordinate} from './places.js';
import {UNDERSTANDING_COMPANIONS,WISH_KINDS} from '../intentSchema.js';
import {BIKE_TYPES} from '../routing/cycling/bikeType.js';
// bike_stop_approach: a ride may reach a stop off the bike network at its nearest rideable point.
// stop_free_loop: a loop may come back without stops (GraphHopper's own round trip from the start).
// six_trip_stops: a hike over several days may come back with up to six stops instead of three.
// open_loop_length: a loop to a named place may be longer than the length the app assumed.
// open_start: the user named only an area, so the loop may begin at another place in it.
// trail_highlights: shows the longest parts in the woods and by the water, and mapped places up to 300 m beside the way.
export const CLIENT_FEATURES=Object.freeze(['bike_stop_approach','stop_free_loop','hiking_providers','six_trip_stops','open_loop_length','open_start','trail_highlights']);
const fail=()=>{throw Object.assign(new TypeError('invalid_request'),{code:'invalid_request'});};
function fields(value,required,optional=[]) {
  if(!value||typeof value!=='object'||Array.isArray(value)||required.some(k=>!Object.hasOwn(value,k))||Object.keys(value).some(k=>![...required,...optional].includes(k)))fail();
}
function coordinate(value) {fields(value,['latitude','longitude']);if(!validCoordinate(value))fail();}
// The intent step's restatement. Clients send it only when /api/parse-intent returned it.
// wishKinds, requiredWishKinds and namedTrails are optional so older clients stay valid.
function understanding(value) {
  fields(value,['mustVisitPlaces','companions','wishes'],['summary','wishKinds','requiredWishKinds','namedTrails']);
  const text=(x,max)=>typeof x==='string'&&x.trim()&&x.length<=max&&!/[<>\u0000-\u001f]/.test(x);
  if(value.summary!==undefined&&value.summary!==null&&!text(value.summary,200))fail();
  for(const [key,count,max] of [['mustVisitPlaces',3,80],['wishes',6,60],['namedTrails',3,80]]) {
    const list=value[key];
    if(key==='namedTrails'&&list===undefined)continue;
    if(!Array.isArray(list)||list.length>count||list.some(x=>!text(x,max))||new Set(list).size!==list.length)fail();
  }
  const kinds=value.wishKinds;
  if(kinds!==undefined&&(!Array.isArray(kinds)||kinds.length>8||new Set(kinds).size!==kinds.length||kinds.some(x=>!WISH_KINDS.includes(x))))fail();
  // Required kinds are a marked subset of the wished kinds, never a second list.
  const required=value.requiredWishKinds;
  if(required!==undefined&&(!Array.isArray(required)||required.length>8||new Set(required).size!==required.length||
    required.some(x=>!WISH_KINDS.includes(x)||!(kinds??[]).includes(x))))fail();
  const companions=value.companions;
  if(!Array.isArray(companions)||companions.length>UNDERSTANDING_COMPANIONS.length||new Set(companions).size!==companions.length||
    companions.some(x=>!UNDERSTANDING_COMPANIONS.includes(x)))fail();
}
export function validateDynamicRequest(body) {
  if(Buffer.byteLength(JSON.stringify(body)??'')>16384)fail();
  fields(body,['schemaVersion','prompt','anchor','end','intent','constraints','parserSource'],['researchMode','locationName','endLocationName','plannedStartAt','preferences','locale','understanding','clientFeatures','allowJunctionLoop']);
  // Response shapes a newer client can verify. Older clients omit it and keep the stricter shape.
  if(body.clientFeatures!==undefined&&(!Array.isArray(body.clientFeatures)||body.clientFeatures.length>CLIENT_FEATURES.length||
    new Set(body.clientFeatures).size!==body.clientFeatures.length||body.clientFeatures.some(x=>!CLIENT_FEATURES.includes(x))))fail();
  // Explicit UI language only; omitted by older clients means English instructions.
  if(body.locale!==undefined&&!['en','de'].includes(body.locale))fail();
  if(body.schemaVersion!==3||body.parserSource!=='remoteAI'||typeof body.prompt!=='string'||!body.prompt.trim()||body.prompt.length>4000||body.prompt.includes('\u0000'))fail();
  if(body.researchMode!==undefined&&!['mapped_places','web_and_map'].includes(body.researchMode))fail();
  if(body.researchMode==='web_and_map'&&(typeof body.locationName!=='string'||!body.locationName.trim()||body.locationName.length>200))fail();
  // Optional display name of the destination (point-to-point), used only to name it in the guide story.
  if(body.endLocationName!==undefined&&(typeof body.endLocationName!=='string'||!body.endLocationName.trim()||body.endLocationName.length>200||/[<>\u0000-\u001f]/.test(body.endLocationName)))fail();
  if(body.plannedStartAt!=null&&(typeof body.plannedStartAt!=='string'||body.plannedStartAt.length>40||!/T.*(Z|[+-]\d\d:\d\d)$/.test(body.plannedStartAt)||!Number.isFinite(Date.parse(body.plannedStartAt))))fail();
  if(body.preferences!==undefined) {
    fields(body.preferences,['desiredFeatures','avoidFeatures','targetDurationMinutes','distanceOrigin','preferenceOrigin']);
    for(const key of ['desiredFeatures','avoidFeatures'])if(!Array.isArray(body.preferences[key])||body.preferences[key].length>16||body.preferences[key].some(x=>typeof x!=='string'||!x.trim()||x.length>120||/[<>\u0000-\u001f]/.test(x)))fail();
    if(body.preferences.targetDurationMinutes!==null&&(!Number.isFinite(body.preferences.targetDurationMinutes)||body.preferences.targetDurationMinutes<=0||body.preferences.targetDurationMinutes>1440))fail();
    for(const key of ['distanceOrigin','preferenceOrigin'])if(!['prompt','saved_profile','planner_suggestion'].includes(body.preferences[key]))fail();
  }
  if(body.understanding!==undefined)understanding(body.understanding);
  coordinate(body.anchor);
  // bikeType and bikeAssist are optional so older clients stay valid; they belong to biking only.
  fields(body.intent,['activityType','routeType','targetDistanceKm','difficulty'],['bikeType','bikeAssist']);
  if(!['hiking','trailRunning','biking'].includes(body.intent.activityType)||!['loop','pointToPoint'].includes(body.intent.routeType)||
    ![null,'easy','moderate','hard'].includes(body.intent.difficulty))fail();
  const hikingFeatures=['hiking_providers','six_trip_stops','open_loop_length','open_start','trail_highlights'];
  if(body.clientFeatures?.some(x=>hikingFeatures.includes(x)) &&
     (body.intent.activityType!=='hiking' || body.clientFeatures.some(x=>!hikingFeatures.includes(x))))fail();
  if(body.clientFeatures?.some(x=>['open_loop_length','open_start'].includes(x))&&body.intent.routeType!=='loop')fail();
  const biking=body.intent.activityType==='biking';
  if(body.intent.bikeType!==undefined&&body.intent.bikeType!==null&&(!biking||!BIKE_TYPES.includes(body.intent.bikeType)))fail();
  if(body.intent.bikeAssist!==undefined&&body.intent.bikeAssist!==null&&(!biking||typeof body.intent.bikeAssist!=='boolean'))fail();
  if(body.intent.targetDistanceKm!==null&&(!Number.isFinite(body.intent.targetDistanceKm)||body.intent.targetDistanceKm<1||body.intent.targetDistanceKm>100))fail();
  if(body.allowJunctionLoop!==undefined&&(body.allowJunctionLoop!==true||body.intent.activityType!=='hiking'||
    body.intent.routeType!=='loop'||body.intent.targetDistanceKm<2||body.intent.targetDistanceKm>20))fail();
  if(body.intent.routeType==='pointToPoint')coordinate(body.end);else if(body.end!==null)fail();
  fields(body.constraints,['maximumDistanceKm','maximumDurationMinutes','maximumElevationGainMeters','hardAvoidances']);
  for(const [key,max] of [['maximumDistanceKm',100],['maximumDurationMinutes',1440],['maximumElevationGainMeters',10000]]) {
    const value=body.constraints[key];if(value!==null&&(!Number.isFinite(value)||value<=0||value>max))fail();
  }
  if(!Array.isArray(body.constraints.hardAvoidances)||body.constraints.hardAvoidances.length>4||new Set(body.constraints.hardAvoidances).size!==body.constraints.hardAvoidances.length||
    body.constraints.hardAvoidances.some(x=>!['majorRoads','steepClimbs','crowds','repeatedPath'].includes(x)))fail();
  return structuredClone(body);
}
