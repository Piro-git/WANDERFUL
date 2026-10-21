import {digest} from './campaignManifest.js';
import {validateDynamicRequest} from '../dynamicResearch/contract.js';
const fail=()=>{throw Error('campaign_request_binding_invalid');};
const name=x=>typeof x==='string'?x.normalize('NFC').trim().toLowerCase():null;

// Private, typed projection of the actual server-issued intent. No raw prompt,
// model prose, coordinates, credentials or client-supplied replacement intent.
export function campaignIntentProjection(p){
  if(p?.parserSource!=='remoteAI'||!['hiking','trailRunning','biking'].includes(p.activityType)||!['loop','pointToPoint'].includes(p.routeType)||
    ![null,'easy','moderate','hard'].includes(p.difficulty)||
    (p.targetDistanceKm!==null&&(!Number.isFinite(p.targetDistanceKm)||p.targetDistanceKm<1||p.targetDistanceKm>100))||
    (p.targetDurationMinutes!==null&&(!Number.isFinite(p.targetDurationMinutes)||p.targetDurationMinutes<=0||p.targetDurationMinutes>1440)))fail();
  const start=p.startLocationQuery??(p.routeType==='loop'?p.regionQuery:null),end=p.routeType==='loop'?null:p.endLocationQuery;
  if(!name(start)||start.length>200||(p.routeType==='pointToPoint'&&(!name(end)||end.length>200)))fail();
  return {parserSource:'remoteAI',activityType:p.activityType,routeType:p.routeType,startLocationQuery:start,endLocationQuery:end,
    targetDistanceKm:p.targetDistanceKm,targetDurationMinutes:p.targetDurationMinutes,difficulty:p.difficulty};
}

export function assertCampaignPlanRequest(body,input,issuedIntent){
  validateDynamicRequest(body);
  if(body.researchMode!=='web_and_map'||digest(body.prompt)!==input.promptSHA256||body.locale!==input.locale||digest(body.constraints)!==input.constraintsSHA256||
    body.intent.activityType!==issuedIntent.activityType||body.intent.routeType!==issuedIntent.routeType||body.intent.targetDistanceKm!==issuedIntent.targetDistanceKm||body.intent.difficulty!==issuedIntent.difficulty||
    name(body.locationName)!==name(issuedIntent.startLocationQuery)||
    (body.preferences?.targetDurationMinutes??null)!==(issuedIntent.targetDurationMinutes===null?null:Math.round(issuedIntent.targetDurationMinutes)))fail();
  return digest(body);
}
