import test from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {sanitizeCampaignReplay,replayCampaignCapture} from '../src/ownerAccess/campaignReplay.js';
import {createDynamicItineraryRouter} from '../src/dynamicResearch/routing.js';
import {circuitFixture} from './helpers/circuitFixture.js';
import {buildGraphHopperRequest} from '../src/routing/graphHopperProvider.js';

test('private capture drops arbitrary text, credentials/headers/model history; replay uses exact source positions without HTTP',async()=>{
  const f=circuitFixture(),events=[],secret='DO_NOT_RECORD_BEARER_SECRET';
  const onPrivateReplay=async e=>events.push(sanitizeCampaignReplay(e,{secrets:[secret]}));
  const router=createDynamicItineraryRouter({onPrivateReplay,provider:{route:async request=>{
    const payload=JSON.parse(buildGraphHopperRequest(request,{baseUrl:'https://graphhopper.com/api/1',apiKey:secret},{unsimplifiedGeometry:true}).init.body);
    await onPrivateReplay({type:'provider_request',payload,authorization:secret,signature:secret});
    await onPrivateReplay({type:'provider_dispatch',attemptId:randomUUID(),payload});
    const response=f.response(request.points);response.paths[0].instructions[0].text=secret;
    await onPrivateReplay({type:'provider_response',response});return response;
  }}});
  f.request.prompt=secret;f.places[0].name=secret;f.places[0].source.extra=secret;
  const original=await router({request:f.request,places:f.places});assert.equal(original.accepted,false);
  await onPrivateReplay({type:'selection',placeIds:f.places.map(p=>p.id),requiredPlaceIds:[],thoughtSignature:secret});
  assert.ok(!JSON.stringify(events).includes(secret));
  const replay=await replayCampaignCapture(events);assert.equal(replay.results[0].reasonCode,original.reasonCode);assert.equal(replay.partialEvidence,false);
  assert.deepEqual(events[0].places[0].coordinate,f.places[0].coordinate);
  const partial=await replayCampaignCapture(events.slice(0,3));assert.equal(partial.partialEvidence,true);assert.equal(partial.results.length,0);
});

test('capture refuses credentials in URLs/payloads and poisoned source nodes instead of persisting them',()=>{
  const f=circuitFixture(),p=f.places[0];
  for(const change of [{url:p.source.url+'?key=secret'},{version:0}])assert.throws(()=>sanitizeCampaignReplay({type:'routing_sources',request:f.request,places:[{...p,source:{...p.source,...change}}]}));
  assert.throws(()=>sanitizeCampaignReplay({type:'provider_request',payload:{profile:'foot',locale:'en',points:[[0,0]],apiKey:'bad'}}));
  assert.throws(()=>sanitizeCampaignReplay({type:'provider_request',payload:{profile:'foot',locale:'en',points:[[0,0]],
    custom_model:{priority:[{if:'private text',multiply_by:'1'}]}}}));
  const poisoned=structuredClone(p);poisoned.access.evidence[1].nodeIds=[1,'SECRET'];
  assert.throws(()=>sanitizeCampaignReplay({type:'routing_sources',request:f.request,places:[poisoned]}));
  assert.throws(()=>sanitizeCampaignReplay({type:'routing_sources',request:f.request,places:[{...p,source:{...p.source,id:'osm:node:999'}}]}));
  const response=f.response([f.request.anchor,...f.places.map(p=>p.coordinate),f.request.anchor]);
  response.paths[0].details.surface=[[0,1,'arbitrary provider prose']];
  assert.throws(()=>sanitizeCampaignReplay({type:'provider_response',response}));
});


test('application selection metadata stays distinct from model disclosure and rejects extra claims',()=>{
 const event={type:'selection',placeIds:['wikidata:Q123456'],requiredPlaceIds:[],applicationSelection:{reason:'finalization_reserve_only',modelSelectedName:true,modelDisclosed:false}};
 assert.deepEqual(sanitizeCampaignReplay(event),event);
 for(const patch of [{reason:'model_selected_route'},{modelDisclosed:'true'},{modelThought:'invented'}])assert.throws(()=>sanitizeCampaignReplay({...event,applicationSelection:{...event.applicationSelection,...patch}}));
});
