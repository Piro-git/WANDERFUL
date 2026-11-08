// Local probe of the worldwide place sources against the real services. Not
// part of the production path and never run by the test suite.
//
//   GEOAPIFY_API_KEY=$(security find-generic-password -a wanderful-backend -s GEOAPIFY_API_KEY -w) \
//     node scripts/local/probe-worldwide-places.js [--kinds viewpoint,peak,waterfall,lake] [--radius 12000] [--record <empty-dir>]
//
// Optional OSM_PLACES_SUPABASE_URL/KEY route covered areas to the Supabase copy.
// Credits: Geoapify bills one credit per 20 returned places; each kind asks for
// up to 2x its share (80 places / kinds), so four kinds cost about 8 credits per
// place. --record writes each JSON answer (never a request header) for fixtures.
import {mkdirSync,writeFileSync,readdirSync} from 'node:fs';
import {join} from 'node:path';
import {createPlaceSources} from '../../src/dynamicResearch/placeSources.js';
import {selfHostedPlaceSource} from '../../src/dynamicResearch/places.js';
import {geoapifyPlaceSource} from '../../src/dynamicResearch/geoapifyPlaces.js';
import {placeCoverage} from '../../src/dynamicResearch/placeCoverage.js';

const PLACES=[['Stubai (Tirol)',47.11,11.31],['Glen Nevis (Scotland)',56.78,-5.05],['Yosemite Valley (California)',37.74,-119.59],['Ilsenburg (Harz)',51.8667,10.6833]];
const arg=name=>{const i=process.argv.indexOf(name);return i>0?process.argv[i+1]:undefined;};
const kinds=(arg('--kinds')??'viewpoint,peak,waterfall,lake').split(',');
const radiusMeters=Number(arg('--radius')??12000);
const record=arg('--record');
if(record){mkdirSync(record,{recursive:true});if(readdirSync(record).length)throw new Error('--record needs an empty directory');}
const geoapify=geoapifyPlaceSource(process.env);
if(!geoapify)throw new Error('GEOAPIFY_API_KEY is not set');

let calls=[],sequence=0;
const fetchImpl=async(url,init)=>{
  const started=performance.now(),host=new URL(url).hostname;
  try{
    const response=await fetch(url,init);
    const text=await response.text();
    calls.push({host,status:response.status,ms:Math.round(performance.now()-started),bytes:text.length});
    if(record&&response.ok)writeFileSync(join(record,`${String(++sequence).padStart(2,'0')}-${host}.json`),text);
    return new Response(text,{status:response.status,headers:response.headers});
  }catch(error){calls.push({host,error:error.name,ms:Math.round(performance.now()-started)});throw error;}
};

for(const [label,latitude,longitude] of PLACES){
  calls=[];
  const sources=createPlaceSources({fetchImpl,userAgent:'Wanderful/1.0 (+https://github.com/Piro-git/WANDERFUL) local probe',
    selfHosted:selfHostedPlaceSource(process.env),geoapify});
  const request={anchor:{latitude,longitude},radiusMeters,kinds};
  const started=performance.now();
  let places=[],failure=null;
  try{places=await sources.search(request);}catch(error){failure=error.code??error.message;}
  const byKind=Object.fromEntries(kinds.map(k=>[k,places.filter(p=>p.category===k)]));
  console.log(JSON.stringify({place:label,coverage:placeCoverage(request),state:sources.state(),failure,
    totalMs:Math.round(performance.now()-started),calls,
    kinds:Object.fromEntries(Object.entries(byKind).map(([k,list])=>[k,{count:list.length,
      sources:[...new Set(list.map(p=>p.source.distributor??p.source.provider))],
      top:list.slice(0,5).map(p=>p.name)}]))},null,1));
}
