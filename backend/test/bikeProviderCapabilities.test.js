import test from 'node:test';
import assert from 'node:assert/strict';
import {AREAS,CANDIDATE_CONDITIONS,createProbeClient,markdownReceipt,payloadFor,providerMessage,rejectedDetails,runProbe} from '../evaluation/bikeProviderCapabilities/probe.js';

const KEY='secret-test-key-123';
const STEP=0.000899322;
const path=(count=11)=>({distance:(count-1)*100,time:600000,ascend:12,
  points:{type:'LineString',coordinates:Array.from({length:count},(_,i)=>[10,50+i*STEP,100+i])},instructions:[{sign:2},{sign:4}]});

function fakeProvider({profiles=['bike','racingbike','mtb'],unknownDetails=['urban_density'],flexible=true,unknownConditions=['mtb_rating']}={}) {
  const seen=[];
  const fetchImpl=async(url,init)=>{
    seen.push(String(url));
    const body=JSON.parse(init.body);
    const reply=(status,payload)=>({ok:status<400,status,json:async()=>payload});
    if(!profiles.includes(body.profile))return reply(400,{message:`The requested profile '${body.profile}' does not exist`});
    const bad=body.details.filter(d=>unknownDetails.includes(d));
    if(bad.length)return reply(400,{message:`Cannot find the path details: [${bad.join(', ')}] key=${KEY}`});
    if(body.custom_model) {
      if(!flexible)return reply(400,{message:`Flexible mode is not available for your plan https://graphhopper.com/route?key=${KEY}`});
      const condition=body.custom_model.priority[0].if;
      if(unknownConditions.some(name=>condition.startsWith(name)))return reply(400,{message:`Cannot compile expression: ${condition}`});
    }
    const p=path();
    p.details=Object.fromEntries(body.details.map(d=>[d,[[0,10,d==='get_off_bike'?false:d==='mtb_rating'?0:'missing']]]));
    return reply(200,{paths:[p]});
  };
  return {fetchImpl,seen};
}

test('probe records profiles, details, conditions, areas and round trips', async () => {
  const {fetchImpl}=fakeProvider();
  const client=createProbeClient({apiKey:KEY,fetchImpl});
  const result=await runProbe(client);
  assert.equal(result.profiles.mtb.state,'available');
  assert.deepEqual(result.details.rejected,['urban_density']);
  assert.ok(!result.details.supported.includes('urban_density'));
  assert.equal(result.flexibleMode.state,'available');
  assert.equal(result.conditions.mtb_rating.state,'unavailable');
  assert.equal(result.conditions.bike_network.state,'available');
  assert.equal(Object.keys(result.conditions).length,Object.keys(CANDIDATE_CONDITIONS).length);
  assert.equal(Object.keys(result.areas).length,AREAS.length);
  assert.equal(result.areas[AREAS[0].id].profiles.bike.state,'routed');
  assert.equal(result.roundTrip.loops.length,4);
  assert.equal(result.providerCalls,client.calls());
});

test('unavailable profiles and flexible mode skip dependent calls', async () => {
  const {fetchImpl}=fakeProvider({profiles:['bike'],flexible:false});
  const result=await runProbe(createProbeClient({apiKey:KEY,fetchImpl}));
  assert.equal(result.profiles.racingbike.state,'unavailable');
  assert.equal(result.flexibleMode.state,'unavailable');
  assert.deepEqual(result.conditions,{});
  assert.deepEqual(Object.keys(result.areas[AREAS[1].id].profiles),['bike']);
});

test('the key never reaches results or the receipt', async () => {
  const {fetchImpl,seen}=fakeProvider({flexible:false});
  const result=await runProbe(createProbeClient({apiKey:KEY,fetchImpl}));
  assert.ok(seen.every(url=>url.includes(KEY)),'the provider itself still receives the key');
  const text=JSON.stringify(result)+markdownReceipt(result,{startedAt:'test'});
  assert.ok(!text.includes(KEY));
  assert.ok(!text.includes('graphhopper.com/route'));
});

test('network failures are reported without the error object', async () => {
  const client=createProbeClient({apiKey:KEY,fetchImpl:async url=>{throw new Error(`failed ${url}`);}});
  const r=await client.call(payloadFor({profile:'bike',points:[AREAS[0].start,AREAS[0].end]}));
  assert.deepEqual(r,{ok:false,status:null,message:'network_error'});
});

test('detail rejection parsing only names requested details', () => {
  assert.deepEqual(rejectedDetails('Cannot find the path details: [smoothness, urban_density]',['road_class','smoothness','urban_density']),['smoothness','urban_density']);
  assert.deepEqual(rejectedDetails('Point 0 is out of bounds',['road_class']),[]);
  assert.equal(providerMessage({message:'x key=abc',hints:[{message:'see https://example.com/a?key=abc'}]}),'x key=<redacted> | see <url>');
});

test('round-trip payload carries heading and flexible payload disables CH', () => {
  const loop=payloadFor({profile:'bike',points:[AREAS[0].start],roundTrip:{distanceMeters:30000,seed:0,heading:90}});
  assert.equal(loop.algorithm,'round_trip');assert.deepEqual(loop.headings,[90]);
  const flexible=payloadFor({profile:'bike',points:[AREAS[0].start,AREAS[0].end],customModel:{priority:[]}});
  assert.equal(flexible['ch.disable'],true);
});
