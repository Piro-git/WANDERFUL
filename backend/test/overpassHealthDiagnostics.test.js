import test from 'node:test';
import assert from 'node:assert/strict';
import {EventEmitter} from 'node:events';
import {assertOverpassSourceReady,OVERPASS_SOURCE_ENDPOINTS} from '../src/ownerAccess/overpassSourceFetch.js';
import {createPrivatePlanningLogger} from '../src/ownerAccess/privatePlanningDiagnostics.js';
import {createOwnerRequestHandler} from '../src/ownerAccess/ownerService.js';
const SECRET='SYNTHETIC_PRIVATE_HEADER_QUERY_BODY_TOKEN';
const healthy=()=>Response.json({osm3s:{timestamp_osm_base:new Date().toISOString()},elements:[]});
const response=()=>Object.assign(new EventEmitter(),{headersSent:false,writableEnded:false,headers:{},setHeader(k,v){this.headers[k]=v;},writeHead(status){this.status=status;this.headersSent=true;},end(body){this.body=JSON.parse(body);this.writableEnded=true;}});
test('private readyz logs primary502 then replica200 with closed fields; observer errors preserve success',async()=>{
 const rows=[],logger=createPrivatePlanningLogger({info:x=>rows.push(x)});let calls=0;
 const repository={isDurable:true,async readiness(){},async campaignReadiness(){return {manifestSHA256:'a'.repeat(64),stage:'http'};},async consumePlanningProviderAttempt(){assert.fail('paid during health');}};
 const configuration={origin:'https://owner.example.com',dynamic:{keyId:'synthetic',origin:'https://owner.example.com',expiresAt:Date.now()+600000,campaign:{source:{commit:'b'.repeat(40),backendTree:'c'.repeat(40)}},providerEnv:{DYNAMIC_RESEARCH_USER_AGENT:'Offline fixture'}}};
 const handler=createOwnerRequestHandler({repository,configuration,privatePrefix:true,logger,fetchImpl:async(url)=>{assert.equal(String(url),OVERPASS_SOURCE_ENDPOINTS[calls]);return ++calls===1?new Response(SECRET,{status:502}):healthy();}});
 const req=Object.assign(new EventEmitter(),{method:'GET',url:'/api/private-owner/readyz',headers:{host:'owner.example.com'}}),res=response();
 await handler(req,res);assert.equal(res.status,200);assert.deepEqual(res.body,{status:'ready'});assert.equal(calls,2);
 assert.deepEqual(rows.map(({durationMs,...x})=>x),[{event:'owner_source_health',endpoint:'primary',httpStatus:502},{event:'owner_source_health',endpoint:'replica',httpStatus:200}]);
 for(const row of rows){assert.ok(Number.isSafeInteger(row.durationMs)&&row.durationMs>=0);assert.deepEqual(Object.keys(row).sort(),['durationMs','endpoint','event','httpStatus']);}
 logger.info({event:'owner_source_health',endpoint:'primary',durationMs:1,httpStatus:200,url:SECRET,query:SECRET,body:SECRET,headers:SECRET});
 assert.deepEqual(rows.at(-1),{event:'owner_source_health',endpoint:'primary',durationMs:1,httpStatus:200});
 const n=rows.length;logger.info({event:'owner_source_health',endpoint:SECRET,durationMs:1,outcome:'timeout'});logger.info({event:'owner_source_health',endpoint:'primary',durationMs:1,outcome:SECRET});assert.equal(rows.length,n);assert.ok(!JSON.stringify(rows).includes(SECRET));
 let unobservedCalls=0;await assertOverpassSourceReady({userAgent:'Offline fixture',fetchImpl:async()=>++unobservedCalls===1?new Response('',{status:502}):healthy(),onPrivateHealth(){throw Error(SECRET);}});assert.equal(unobservedCalls,2);
});
test('private health timeout logs only endpoint enum, outcome and duration even if fetch ignores abort',async t=>{
 t.mock.timers.enable({apis:['setTimeout']});
 const rows=[],logger=createPrivatePlanningLogger({info:x=>rows.push(x)});let calls=0;
 const work=assertOverpassSourceReady({userAgent:'Offline fixture',fetchImpl:async()=>{calls++;return new Promise(()=>{});},onPrivateHealth:x=>logger.info({...x,message:SECRET,url:SECRET})});
 const rejected=assert.rejects(work,{code:'timed_out'});await Promise.resolve();t.mock.timers.tick(10000);await rejected;
 assert.equal(calls,1);assert.equal(rows.length,1);const [{durationMs,...row}]=rows;assert.deepEqual(row,{event:'owner_source_health',endpoint:'primary',outcome:'timeout'});assert.ok(Number.isSafeInteger(durationMs)&&durationMs>=0);assert.ok(!JSON.stringify(rows).includes(SECRET));
});
