import test from 'node:test';
import assert from 'node:assert/strict';
import {EventEmitter} from 'node:events';
import {createOwnerRequestHandler} from '../src/ownerAccess/ownerService.js';
import {OVERPASS_HEALTH_QUERY,OVERPASS_SOURCE_ENDPOINTS} from '../src/ownerAccess/overpassSourceFetch.js';
// Real private handler, only synthetic HTTP responses; no DB, paid provider or socket.
for(const mode of ['primaryHealthy','primary502MirrorHealthy','bothUnavailable','stale','unexpectedPlaces'])test(`campaign readyz proves public source availability before paid requests: ${mode}`,async()=>{
 let paid=0;const calls=[];
 const repository={isDurable:true,async readiness(){},async campaignReadiness(){return {manifestSHA256:'a'.repeat(64),stage:'http'};},async consumePlanningProviderAttempt(){paid++;assert.fail('paid during readyz');}};
 const expiresAt=Date.now()+600000,configuration={origin:'https://owner.example.com',dynamic:{keyId:'synthetic-key',origin:'https://owner.example.com',expiresAt,campaign:{source:{commit:'b'.repeat(40),backendTree:'c'.repeat(40)}},providerEnv:{DYNAMIC_RESEARCH_USER_AGENT:'Offline readiness fixture'}}};
 const handler=createOwnerRequestHandler({repository,configuration,privatePrefix:true,fetchImpl:async(url,init)=>{
  calls.push(String(url));if(new URL(url).hostname==='www.wikidata.org'){assert.equal(init.method,'GET');return new Response('',{status:503});}assert.ok(OVERPASS_SOURCE_ENDPOINTS.includes(String(url)));assert.equal(init.method,'POST');assert.equal(init.credentials,'omit');assert.equal(init.redirect,'error');assert.equal(new URLSearchParams(init.body).get('data'),OVERPASS_HEALTH_QUERY);
  assert.deepEqual([...new Headers(init.headers).keys()].sort(),['accept','content-type','user-agent']);
  if(mode==='bothUnavailable'||mode==='primary502MirrorHealthy'&&calls.length===1)return new Response('Synthetic unavailable source',{status:502});
  return Response.json({osm3s:{timestamp_osm_base:mode==='stale'?'2020-01-01T00:00:00Z':new Date().toISOString()},elements:mode==='unexpectedPlaces'?[{id:123}]:[]});
 }});
 const req=new EventEmitter();Object.assign(req,{method:'GET',url:'/api/private-owner/readyz',headers:{host:'owner.example.com'}});
 const res=new EventEmitter();Object.assign(res,{headersSent:false,writableEnded:false,headers:{},setHeader(k,v){this.headers[k]=v;},writeHead(status,headers){this.status=status;this.headersSent=true;Object.assign(this.headers,headers);},end(body){this.body=JSON.parse(body);this.writableEnded=true;}});
 await handler(req,res);
 assert.equal(res.status,['primaryHealthy','primary502MirrorHealthy'].includes(mode)?200:503);
 if(res.status===200)assert.deepEqual(res.body,{status:'ready'});
 else assert.equal(res.body.error.code,'owner_access_unavailable');
 assert.equal(paid,0);assert.equal(calls.length,mode==='bothUnavailable'?3:mode==='primary502MirrorHealthy'?2:1);
});
