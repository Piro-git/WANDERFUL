import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {digest} from '../src/ownerAccess/campaignManifest.js';
import {campaignIntentProjection,assertCampaignPlanRequest} from '../src/ownerAccess/campaignRequestBinding.js';
const issued=()=>({parserSource:'remoteAI',activityType:'hiking',routeType:'loop',startLocationQuery:'Public start',endLocationQuery:null,regionQuery:null,targetDistanceKm:15,targetDurationMinutes:null,difficulty:'moderate',rawPrompt:'omitted private prose'});
const nativeBody=()=>({schemaVersion:3,parserSource:'remoteAI',prompt:'An explicit 15 km moderate loop.',locale:'en',plannedStartAt:null,researchMode:'web_and_map',locationName:'Public start',anchor:{latitude:51,longitude:10},end:null,
  intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:15,difficulty:'moderate'},preferences:{desiredFeatures:['Views'],avoidFeatures:[],targetDurationMinutes:null,distanceOrigin:'prompt',preferenceOrigin:'prompt'},
  constraints:{maximumDistanceKm:20,maximumDurationMinutes:null,maximumElevationGainMeters:null,hardAvoidances:['majorRoads']}});
const boundary=p=>({promptSHA256:digest(p.prompt),locale:p.locale,constraintsSHA256:digest(p.constraints)});
test('actual issued intent is projected without prompt/model prose; native-shaped body binds only after schema/core/constraints checks',()=>{
  const p=nativeBody(),actual=campaignIntentProjection(issued());assert.ok(!JSON.stringify(actual).includes('prose'));
  assert.equal(assertCampaignPlanRequest(p,boundary(p),actual),digest(p));
  const resolvedLater={...p,anchor:{latitude:51.123456789,longitude:10.123456789}};
  assert.equal(assertCampaignPlanRequest(resolvedLater,boundary(p),actual),digest(resolvedLater));assert.notEqual(digest(resolvedLater),digest(p));
  for(const patch of [{prompt:p.prompt+' edited'},{locale:'de'},{intent:{...p.intent,targetDistanceKm:16}},{locationName:'Unissued start'},
    {constraints:{...p.constraints,hardAvoidances:[]}},{constraints:{...p.constraints,maximumDistanceKm:99}},{schemaVersion:2},{unexpected:'field'}])assert.throws(()=>assertCampaignPlanRequest({...p,...patch},boundary(p),actual));
});
test('issued intent does not accept a local-parser replacement or profile override as the actual remote intent',()=>{
  assert.throws(()=>campaignIntentProjection({...issued(),parserSource:'localRuleBased'}));
  const p=nativeBody(),actual=campaignIntentProjection({...issued(),difficulty:null});
  assert.throws(()=>assertCampaignPlanRequest(p,boundary(p),actual));
});
test('exact Swift/Foundation production encoder extract passes binding without confusing raw bytes with canonical parsed hash',()=>{
  const f=JSON.parse(readFileSync(new URL('./fixtures/campaign-native-encoder-674d11d.json',import.meta.url),'utf8'));
  assert.equal(f.synthetic,true);assert.equal(f.notLinkedAppOrLiveProof,true);
  assert.equal(createHash('sha256').update(f.planBodyUTF8).digest('hex'),f.planRawSHA256);
  const p=JSON.parse(f.planBodyUTF8),i=JSON.parse(f.intentBodyUTF8);
  assert.equal(p.prompt,i.prompt);assert.equal(digest(p),f.expectedCanonicalSHA256);assert.notEqual(digest(p),f.planRawSHA256);
  const projection=campaignIntentProjection({...issued(),...p.intent,startLocationQuery:p.locationName,targetDurationMinutes:null});
  assert.equal(assertCampaignPlanRequest(p,boundary(p),projection),f.expectedCanonicalSHA256);
});
