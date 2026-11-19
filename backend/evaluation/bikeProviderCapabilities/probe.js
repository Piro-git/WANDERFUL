import {bikeCharacter,detailLengths} from '../../src/routing/cycling/bikeCharacter.js';

// Phase 0 of the bike route engine (docs/BIKE_ROUTE_ENGINE_V1.md): which cycling
// profiles, path details, custom-model conditions and round-trip options does the
// GraphHopper plan behind GRAPHHOPPER_API_KEY really serve? The probe calls the
// provider directly, records only states, shares and value distributions, and never
// writes the key, the request URL, geometry or provider bodies.

export const PROBE_SCHEMA_VERSION=1;
export const PROFILES=Object.freeze(['bike','racingbike','mtb']);
export const CANDIDATE_DETAILS=Object.freeze(['road_class','surface','smoothness','track_type','bike_network','get_off_bike',
  'mtb_rating','average_slope','max_slope','max_speed','road_environment','urban_density','road_access']);
// One condition per encoded value the design wants to use in a custom model.
export const CANDIDATE_CONDITIONS=Object.freeze({
  road_class:'road_class == CYCLEWAY',surface:'surface == COMPACTED',smoothness:'smoothness == BAD',
  track_type:'track_type == GRADE1',bike_network:'bike_network != MISSING',get_off_bike:'get_off_bike',
  mtb_rating:'mtb_rating > 2',average_slope:'average_slope > 6',max_slope:'max_slope > 10',
  max_speed:'max_speed > 50',road_environment:'road_environment == TUNNEL',urban_density:'urban_density == CITY'});
// Public reference areas in different countries and network situations. Places are
// test inputs, not a coverage claim.
export const AREAS=Object.freeze([
  {id:'nl-utrecht-zeist',note:'node network region',start:{latitude:52.0894,longitude:5.1101},end:{latitude:52.0907,longitude:5.2330}},
  {id:'de-freiburg-kirchzarten',note:'low mountain range, signed routes',start:{latitude:47.9959,longitude:7.8494},end:{latitude:47.9653,longitude:7.9533}},
  {id:'es-girona-banyoles',note:'road and gravel riding area',start:{latitude:41.9794,longitude:2.8214},end:{latitude:42.1167,longitude:2.7667}},
  {id:'uk-keswick-ambleside',note:'lanes and hills',start:{latitude:54.6013,longitude:-3.1347},end:{latitude:54.4328,longitude:-2.9631}},
  {id:'us-boulder-lyons',note:'outside Europe',start:{latitude:40.0150,longitude:-105.2705},end:{latitude:40.2247,longitude:-105.2714}}]);
export const ROUND_TRIP={distanceMeters:30000,headings:[0,90,180,270]};

const finite=value=>typeof value==='number'&&Number.isFinite(value);
const round=(value,digits=3)=>finite(value)?Number(value.toFixed(digits)):null;

/** A short, key-free reason from a GraphHopper error body. */
export function providerMessage(body) {
  const parts=[body?.message,...(Array.isArray(body?.hints)?body.hints.map(h=>h?.message??h?.details):[])].filter(x=>typeof x==='string');
  // Defensive: a provider message must never carry a URL or key parameter into a receipt.
  return parts.join(' | ').replace(/https?:\/\/\S+/g,'<url>').replace(/key=[^&\s]+/gi,'key=<redacted>').slice(0,300)||null;
}

/** Path detail names a GraphHopper error rejects, from its message. */
export function rejectedDetails(message,requested) {
  if(typeof message!=='string')return [];
  const lower=message.toLowerCase();
  if(!/detail/.test(lower))return [];
  return requested.filter(name=>new RegExp(`(^|[^a-z_])${name}([^a-z_]|$)`).test(lower));
}

/** Length shares per value of one detail; numbers and booleans stay as they are. */
export function distribution(path,name) {
  const lengths=detailLengths(path,name);
  if(!lengths)return null;
  return Object.fromEntries([...lengths.byValue.entries()].sort((a,b)=>b[1]-a[1]).map(([value,meters])=>[String(value),round(meters/lengths.total)]));
}

function characterSummary(path) {
  const c=bikeCharacter(path);
  if(!c)return null;
  return Object.fromEntries(Object.entries(c).map(([key,value])=>[key,key==='coverage'?Object.fromEntries(Object.entries(value).map(([k,v])=>[k,round(v)])):round(value)]));
}

export function payloadFor({profile,points,details=[],customModel=null,roundTrip=null}) {
  const payload={profile,points:points.map(p=>[p.longitude,p.latitude]),elevation:true,points_encoded:false,instructions:true,locale:'en',details};
  if(roundTrip){payload.algorithm='round_trip';payload['round_trip.distance']=roundTrip.distanceMeters;payload['round_trip.seed']=roundTrip.seed??0;
    if(finite(roundTrip.heading)){payload.headings=[roundTrip.heading];payload.heading_penalty=120;}}
  if(customModel){payload.custom_model=customModel;payload['ch.disable']=true;}
  return payload;
}

export function createProbeClient({apiKey,baseUrl='https://graphhopper.com/api/1',fetchImpl=globalThis.fetch,timeoutMs=30000}) {
  if(typeof apiKey!=='string'||!apiKey.trim())throw new TypeError('graphhopper_key_missing');
  let calls=0;
  const call=async payload=>{
    calls++;
    const url=new URL(`${baseUrl.replace(/\/+$/,'')}/route`);
    url.searchParams.set('key',apiKey.trim());
    const controller=new AbortController(),timer=setTimeout(()=>controller.abort(),timeoutMs);
    try {
      const response=await fetchImpl(url,{method:'POST',signal:controller.signal,redirect:'error',
        headers:{'content-type':'application/json',accept:'application/json'},body:JSON.stringify(payload)});
      let body=null;try{body=await response.json();}catch{/* status only */}
      if(!response.ok)return {ok:false,status:response.status,message:providerMessage(body)};
      const path=body?.paths?.[0];
      if(!path?.points?.coordinates?.length)return {ok:false,status:response.status,message:'no_path'};
      return {ok:true,status:response.status,path};
    } catch(error) {
      // Never surface the error object: fetch errors may include the request URL.
      return {ok:false,status:null,message:error?.name==='AbortError'?'timeout':'network_error'};
    } finally {clearTimeout(timer);}
  };
  return {call,calls:()=>calls};
}

const pathFacts=path=>({distanceKm:round(path.distance/1000,2),durationMinutes:Math.round(path.time/60000),ascendMeters:round(path.ascend,0)});
const geometryKey=path=>{const c=path.points.coordinates,step=Math.max(1,Math.floor(c.length/24));
  return c.filter((_,i)=>i%step===0).map(p=>`${p[0].toFixed(3)},${p[1].toFixed(3)}`).join(';');};

export async function runProbe(client,{areas=AREAS,profiles=PROFILES,details=CANDIDATE_DETAILS,conditions=CANDIDATE_CONDITIONS,onStep=()=>{}}={}) {
  const reference=areas[0],points=[reference.start,reference.end];
  const result={schemaVersion:PROBE_SCHEMA_VERSION,profiles:{},details:{supported:[],rejected:[],attempts:[]},flexibleMode:null,conditions:{},roundTrip:null,areas:{}};

  for(const profile of profiles) {
    const r=await client.call(payloadFor({profile,points,details:['road_class']}));
    result.profiles[profile]=r.ok?{state:'available',...pathFacts(r.path)}:{state:'unavailable',status:r.status,message:r.message};
    onStep(`profile ${profile}: ${result.profiles[profile].state}`);
  }

  // Ask for every candidate detail and drop the ones the provider names as unknown.
  let remaining=[...details];
  for(let attempt=0;attempt<details.length&&remaining.length;attempt++) {
    const r=await client.call(payloadFor({profile:'bike',points,details:remaining}));
    if(r.ok){result.details.supported=[...remaining];break;}
    const rejected=rejectedDetails(r.message,remaining);
    result.details.attempts.push({status:r.status,message:r.message,rejected});
    if(!rejected.length)break;
    result.details.rejected.push(...rejected);
    remaining=remaining.filter(d=>!rejected.includes(d));
  }
  onStep(`details: ${result.details.supported.length} supported, ${result.details.rejected.length} rejected`);

  const flexible=await client.call(payloadFor({profile:'bike',points,details:['road_class'],customModel:{priority:[{if:'road_class == MOTORWAY',multiply_by:'0'}]}}));
  result.flexibleMode=flexible.ok?{state:'available'}:{state:'unavailable',status:flexible.status,message:flexible.message};
  onStep(`flexible mode (custom models): ${result.flexibleMode.state}`);
  if(flexible.ok) {
    for(const [name,condition] of Object.entries(conditions)) {
      const r=await client.call(payloadFor({profile:'bike',points,details:['road_class'],customModel:{priority:[{if:condition,multiply_by:'0.9'}]}}));
      result.conditions[name]=r.ok?{state:'available'}:{state:'unavailable',status:r.status,message:r.message};
      onStep(`condition ${name}: ${result.conditions[name].state}`);
    }
  }

  const supported=result.details.supported.length?result.details.supported:['road_class'];
  for(const area of areas) {
    const entry={note:area.note,profiles:{}};
    for(const profile of profiles.filter(p=>result.profiles[p]?.state==='available')) {
      const r=await client.call(payloadFor({profile,points:[area.start,area.end],details:supported}));
      entry.profiles[profile]=r.ok?{state:'routed',...pathFacts(r.path),character:characterSummary(r.path),
        distributions:Object.fromEntries(supported.map(d=>[d,distribution(r.path,d)]))}:{state:'failed',status:r.status,message:r.message};
      onStep(`area ${area.id} ${profile}: ${entry.profiles[profile].state}`);
    }
    result.areas[area.id]=entry;
  }

  // Round trips: does a heading steer the loop, so different headings give different loops?
  const loops=[];
  for(const heading of ROUND_TRIP.headings) {
    const r=await client.call(payloadFor({profile:'bike',points:[reference.start],details:['road_class'],roundTrip:{distanceMeters:ROUND_TRIP.distanceMeters,seed:0,heading}}));
    loops.push(r.ok?{heading,state:'routed',...pathFacts(r.path),key:geometryKey(r.path)}:{heading,state:'failed',status:r.status,message:r.message});
  }
  const routed=loops.filter(l=>l.state==='routed');
  result.roundTrip={targetKm:ROUND_TRIP.distanceMeters/1000,distinctLoops:new Set(routed.map(l=>l.key)).size,
    loops:loops.map(({key,...rest})=>rest)};
  onStep(`round trip headings: ${routed.length} routed, ${result.roundTrip.distinctLoops} distinct`);
  result.providerCalls=client.calls();
  return result;
}

export function markdownReceipt(result,{startedAt}) {
  const yes=s=>s==='available'||s==='routed'?'ja':'nein';
  const pct=v=>v===null||v===undefined?'–':`${Math.round(v*100)} %`;
  const lines=[`# GraphHopper-Fähigkeiten für Rad – ${startedAt}`,'',`${result.providerCalls} Provider-Aufrufe. Werte sind Messungen der jeweiligen Testroute, keine Abdeckungszusage.`,'',
    '## Profile','','| Profil | verfügbar | Hinweis |','|---|---|---|',
    ...Object.entries(result.profiles).map(([p,r])=>`| ${p} | ${yes(r.state)} | ${r.message??''} |`),'',
    '## Path Details','',`Unterstützt: ${result.details.supported.join(', ')||'–'}`,'',`Abgelehnt: ${result.details.rejected.join(', ')||'–'}`,'',
    ...result.details.attempts.map(a=>`- Abgelehnt (${a.status}): ${a.message}`),'',
    '## Custom Models (Flexible Mode)','',`Flexible Mode: ${yes(result.flexibleMode?.state)}${result.flexibleMode?.message?` – ${result.flexibleMode.message}`:''}`,'',
    ...(Object.keys(result.conditions).length?['| Encoded Value | als Bedingung nutzbar | Hinweis |','|---|---|---|',
      ...Object.entries(result.conditions).map(([n,r])=>`| ${n} | ${yes(r.state)} | ${r.message??''} |`)]:['Bedingungen nicht geprüft, weil der Flexible Mode nicht verfügbar ist.']),'',
    '## Testrouten','','| Gebiet | Profil | km | hm | Verkehr | ruhig | Radnetz | glatt asph. | unbef. fest | unbef. lose | Schieben | steilstes Stück | Abbiegen/km |','|---|---|---|---|---|---|---|---|---|---|---|---|---|',
    ...Object.entries(result.areas).flatMap(([id,a])=>Object.entries(a.profiles).map(([p,r])=>r.state!=='routed'?`| ${id} | ${p} | ${r.state} (${r.message??r.status}) |||||||||||`:
      `| ${id} | ${p} | ${r.distanceKm} | ${r.ascendMeters} | ${pct(r.character?.trafficShare)} | ${pct(r.character?.quietShare)} | ${pct(r.character?.networkShare)} | ${pct(r.character?.smoothPavedShare)} | ${pct(r.character?.firmUnpavedShare)} | ${pct(r.character?.looseUnpavedShare)} | ${pct(r.character?.pushShare)} | ${pct(r.character?.maxSustainedGradient)} | ${r.character?.turnsPerKm??'–'} |`)),'',
    '## Round Trip mit Richtung','',`${result.roundTrip.loops.filter(l=>l.state==='routed').length} von ${result.roundTrip.loops.length} geroutet, ${result.roundTrip.distinctLoops} verschiedene Loops (Ziel ${result.roundTrip.targetKm} km).`,'',
    ...result.roundTrip.loops.map(l=>`- ${l.heading}°: ${l.state==='routed'?`${l.distanceKm} km, ${l.ascendMeters} hm`:`${l.state} (${l.message??l.status})`}`),''];
  return lines.join('\n');
}
