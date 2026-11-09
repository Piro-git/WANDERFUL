import {parseGenerateContentGrounding} from '../src/dynamicResearch/generateContentWebResearch.js';
import test from 'node:test';import assert from 'node:assert/strict';import {readFileSync} from 'node:fs';
import {routeAcceptanceEvidence,checkAcceptancePhotos} from '../src/ownerAccess/routeAcceptanceEvidence.js';
import {routeAcceptanceActivationSQL,routeAcceptancePhoneActivationSQL,routeAcceptanceContinuationSQL,routeAcceptanceCompletionSQL,routeAcceptanceSourceReadSQL,routeAcceptanceRevisionSQL,routeAcceptanceGeometrySQL,routeAcceptanceBuildConfiguration} from '../src/ownerAccess/routeAcceptanceActivation.js';
import {ROUTE_ACCEPTANCE_INPUT_SHA256} from '../src/ownerAccess/routeAcceptanceRequest.js';
import {routeAcceptanceConfiguration} from '../src/ownerAccess/routeAcceptanceBudget.js';
import {dynamicResearchExecutionLimits} from '../src/operations/dynamicResearchBudget.js';
import {runReviewedRouteAcceptance} from '../scripts/runReviewedRouteAcceptance.js';
const fixture=()=>JSON.parse(readFileSync(new URL('../../TrailMindTests/Fixtures/dynamic-research-offline.json',import.meta.url)));
const url='https://upload.wikimedia.org/wikipedia/commons/thumb/a/ab/Fixture.jpg/800px-Fixture.jpg';
test('acceptance requires checked route, sources, actual licensed place photo and image reachability',()=>{
 const p=fixture();assert.equal(routeAcceptanceEvidence(p).pass,false);
 const x={intent:{parserSource:'remoteAI'},planElapsedMs:1000,photoChecks:[{url,status:200,isImage:true}]};
 p.route.qualityReview={schemaVersion:1,decision:'complete'};
 p.route.places[0].photo={url,credit:'Fixture author',licenseURL:'https://creativecommons.org/licenses/by/4.0/',placeSourceURL:p.route.places[0].source.url};
 p.route.webResearch=parseGenerateContentGrounding({candidates:[{finishReason:'STOP',content:{role:'model',parts:[{text:'Synthetic source.'}]},groundingMetadata:{webSearchQueries:['Fixture'],groundingChunks:[{web:{uri:'https://example.org/source',title:'Source'}}],groundingSupports:[{groundingChunkIndices:[0]}]},urlContextMetadata:{urlMetadata:[{retrievedUrl:'https://example.org/source',urlRetrievalStatus:'URL_RETRIEVAL_STATUS_SUCCESS'}]}}]});
 assert.equal(routeAcceptanceEvidence(p,x).pass,true);
 for(const patch of [{photoChecks:[]},{intent:{parserSource:'localRuleBased'}},{planElapsedMs:120000},{planElapsedMs:-1}])assert.equal(routeAcceptanceEvidence(p,{...x,...patch}).pass,false);
 for(const mutate of [p=>p.state='failed',p=>p.route.accepted=false,p=>p.route.qualityReview.decision='reject',p=>p.route.webResearch=null,p=>p.route.statistics.distanceMeters=0,p=>p.route.places.forEach(v=>v.photo=null)]){const q=structuredClone(p);mutate(q);assert.equal(routeAcceptanceEvidence(q,x).pass,false);}
});
test('image checks use bounded public HEAD, no redirects/credentials, and reject foreign URLs/nonimages/abort',async()=>{
 let calls=0;const payload={route:{places:[{photo:{url}},{photo:{url:'https://evil.example/x'}}]}};
 const checks=await checkAcceptancePhotos(payload,{fetchImpl:async(u,i)=>{calls++;assert.equal(u.href,url);assert.equal(i.method,'HEAD');assert.equal(i.redirect,'error');assert.deepEqual(Object.keys(i.headers),['User-Agent']);return new Response(null,{headers:{'content-type':'text/html'}});}});assert.equal(calls,1);assert.equal(checks.some(c=>c.isImage),false);
 const controller=new AbortController();controller.abort();await checkAcceptancePhotos(payload,{signal:controller.signal,fetchImpl:()=>assert.fail('aborted fetch')});
});
test('activation generators reject changed source/identity, excess duration and unsafe interpolation',()=>{
 const now=Date.now(),p={approvalSHA256:'a'.repeat(64),backendTree:'b'.repeat(40),inputSHA256:ROUTE_ACCEPTANCE_INPUT_SHA256,keyId:'K'.repeat(43),origin:'https://backend-zeta-amber-69.vercel.app',expiresAt:now+300000,grantExpiresAt:now+3600000};
 assert.match(routeAcceptanceActivationSQL(p,{now}),/NULL,NULL/);
 for(const patch of [{backendTree:"';DROP TABLE x"},{inputSHA256:'f'.repeat(64)},{expiresAt:now+600001},{grantExpiresAt:now+86400001},{origin:'https://evil.example'}])assert.throws(()=>routeAcceptanceActivationSQL({...p,...patch},{now}));
 assert.throws(()=>routeAcceptancePhoneActivationSQL(p,{now}));assert.match(routeAcceptancePhoneActivationSQL({...p,phoneApprovalSHA256:'c'.repeat(64)},{now}),/activated_at IS NULL/);
});
test('normal build stays inert; selected one-off matches reviewed builder and absent opt-in performs no work',async()=>{
 const normal=JSON.parse(readFileSync(new URL('../vercel.json',import.meta.url))),selected=JSON.parse(readFileSync(new URL('../vercel.route-acceptance.json',import.meta.url)));
 assert.equal(normal.buildCommand,undefined);assert.equal(selected.buildCommand,routeAcceptanceBuildConfiguration.buildCommand);
 assert.deepEqual(await runReviewedRouteAcceptance({env:{},Pool:class{constructor(){assert.fail('database');}},fetchImpl:()=>assert.fail('network')}),{ran:false});
});
test('acceptance config and route cap fail closed without reviewed phone approval',()=>{
 assert.equal(routeAcceptanceConfiguration({},{}),undefined);assert.throws(()=>routeAcceptanceConfiguration({OWNER_ACCESS_ACCEPTANCE_ENABLED:'true'},{}));
 assert.equal(dynamicResearchExecutionLimits({DYNAMIC_RESEARCH_MAX_ROUTES:'3'}).routes,3);
 for(const v of ['0','6','NaN'])assert.throws(()=>dynamicResearchExecutionLimits({DYNAMIC_RESEARCH_MAX_ROUTES:v}));
});

test('continuation activation appends exactly one new phase and inherits rather than renews the old grant deadline',()=>{
 const now=Date.now(),p={approvalSHA256:'a'.repeat(64),backendTree:'b'.repeat(40),inputSHA256:ROUTE_ACCEPTANCE_INPUT_SHA256,keyId:'K'.repeat(43),origin:'https://backend-zeta-amber-69.vercel.app',expiresAt:now+300000};
 const sql=routeAcceptanceContinuationSQL(p,{now});assert.match(sql,/SELECT 'continuation'/);assert.match(sql,/grant_expires_at,clock_timestamp/);assert.ok(!sql.includes('UPDATE wanderful_owner_budget_v1.route_acceptance'));
 for(const patch of [{expiresAt:now+600001},{expiresAt:now+119999},{inputSHA256:'0'.repeat(64)},{backendTree:"';DROP TABLE x"}])assert.throws(()=>routeAcceptanceContinuationSQL({...p,...patch},{now}));
});

test('completion activation uses a new phase with inherited deadline and fixed input/source identity',()=>{
 const now=Date.now(),p={approvalSHA256:'a'.repeat(64),backendTree:'b'.repeat(40),inputSHA256:ROUTE_ACCEPTANCE_INPUT_SHA256,keyId:'K'.repeat(43),origin:'https://backend-zeta-amber-69.vercel.app',expiresAt:now+300000};
 const sql=routeAcceptanceCompletionSQL(p,{now});assert.match(sql,/SELECT 'completion'/);assert.match(sql,/FROM wanderful_owner_budget_v1.route_acceptance WHERE phase='continuation'/);assert.ok(!sql.includes('UPDATE'));
 for(const patch of [{expiresAt:now+600001},{expiresAt:now+119999},{backendTree:'bad'},{inputSHA256:'0'.repeat(64)}])assert.throws(()=>routeAcceptanceCompletionSQL({...p,...patch},{now}));
});

test('source-read activation only appends a fresh immutable identity and inherits completion deadline',()=>{
 const now=Date.now(),p={approvalSHA256:'a'.repeat(64),backendTree:'b'.repeat(40),keyId:'K'.repeat(43),origin:'https://backend-zeta-amber-69.vercel.app',inputSHA256:ROUTE_ACCEPTANCE_INPUT_SHA256,expiresAt:now+540000};
 const sql=routeAcceptanceSourceReadSQL(p,{now});assert.match(sql,/SELECT 'source_read'/);assert.match(sql,/WHERE phase='completion'/);assert.ok(!sql.includes('UPDATE'));
 for(const change of [{expiresAt:now+600001},{inputSHA256:'0'.repeat(64)},{keyId:'invalid'}])assert.throws(()=>routeAcceptanceSourceReadSQL({...p,...change},{now}));
});

test('revision activation appends one exact inherited grant and cannot mutate old rows',()=>{
 const now=Date.now(),p={approvalSHA256:'a'.repeat(64),backendTree:'b'.repeat(40),keyId:'k'.repeat(43),origin:'https://backend-zeta-amber-69.vercel.app',inputSHA256:ROUTE_ACCEPTANCE_INPUT_SHA256,expiresAt:now+540000};
 const sql=routeAcceptanceRevisionSQL(p,{now});assert.match(sql,/SELECT 'revision'/);assert.match(sql,/WHERE phase='source_read'/);assert.ok(!sql.includes('UPDATE'));assert.match(sql,/grant_expires_at,clock_timestamp\(\)/);
 for(const change of [{expiresAt:now+600001},{expiresAt:now+119999},{inputSHA256:'0'.repeat(64)},{keyId:'invalid'}])assert.throws(()=>routeAcceptanceRevisionSQL({...p,...change},{now}));
});

test('geometry activation is byte-stable before approval, inherits deadline and budgets full job rest',()=>{
 const p={approvalSHA256:'a'.repeat(64),backendTree:'b'.repeat(40),keyId:'k'.repeat(43),origin:'https://backend-zeta-amber-69.vercel.app',inputSHA256:ROUTE_ACCEPTANCE_INPUT_SHA256};
 const sql=routeAcceptanceGeometrySQL(p,{now:1});assert.equal(sql,routeAcceptanceGeometrySQL(p,{now:99999}));
 assert.match(sql,/SELECT 'geometry'/);assert.match(sql,/WHERE phase='revision'/);assert.ok(!sql.includes('UPDATE'));
 assert.match(sql,/interval '270 seconds'/);assert.match(sql,/LEAST\(grant_expires_at,date_trunc\('milliseconds',clock_timestamp\(\)\)\+interval '9 minutes'\)/);
 for(const patch of [{backendTree:"';DROP TABLE x"},{keyId:'bad'},{origin:'https://evil.example'},{inputSHA256:'0'.repeat(64)}])assert.throws(()=>routeAcceptanceGeometrySQL({...p,...patch}));
});

test('geometry worker refuses insufficient deployment remainder before opening DB or paid transport',async()=>{
 const env={WANDERFUL_ROUTE_ACCEPTANCE:'approved_geometry_once',VERCEL_ENV:'production',OWNER_ACCESS_ENABLED:'false',OWNER_ACCESS_SUPPLEMENT_ENABLED:'false',OWNER_ACCESS_FOLLOWUP_ENABLED:'false',GOOGLE_MODEL:'gemini-3.8-flash',GOOGLE_API_KEY:'offline',GRAPHHOPPER_API_KEY:'offline',WANDERFUL_ACCEPTANCE_INPUT_SHA256:ROUTE_ACCEPTANCE_INPUT_SHA256,WANDERFUL_ACCEPTANCE_EXPIRES_AT:new Date(Date.now()+260000).toISOString()};
 await assert.rejects(()=>runReviewedRouteAcceptance({env,Pool:class{constructor(){assert.fail('database opened');}},fetchImpl:()=>assert.fail('paid transport')}),{code:'acceptance_unavailable'});
});


test('selection activation keeps the reviewed9minute window and270s reserve byte-stable',async()=>{
 const {routeAcceptanceSelectionSQL}=await import('../src/ownerAccess/routeAcceptanceActivation.js');
 const {ROUTE_ACCEPTANCE_CAPS}=await import('../src/ownerAccess/routeAcceptanceBudget.js');
 const p={approvalSHA256:'a'.repeat(64),backendTree:'b'.repeat(40),keyId:'k'.repeat(43),origin:'https://backend-zeta-amber-69.vercel.app',inputSHA256:ROUTE_ACCEPTANCE_INPUT_SHA256};
 const sql=routeAcceptanceSelectionSQL(p,{now:1});assert.equal(sql,routeAcceptanceSelectionSQL(p,{now:100000}));
 assert.match(sql,/SELECT 'selection'/);assert.match(sql,/WHERE phase='geometry'/);assert.match(sql,/270 seconds/);assert.match(sql,/9 minutes/);assert.ok(!sql.includes('UPDATE'));
 assert.equal(ROUTE_ACCEPTANCE_CAPS.selectionGoogle,11);assert.equal(ROUTE_ACCEPTANCE_CAPS.selectionGraphHopper,3);assert.equal(ROUTE_ACCEPTANCE_CAPS.phoneGoogle,12);
 for(const patch of [{backendTree:"';DROP TABLE x"},{keyId:'bad'},{origin:'https://evil.example'},{inputSHA256:'0'.repeat(64)}])assert.throws(()=>routeAcceptanceSelectionSQL({...p,...patch}));
});

test('selection worker refuses a short deployment remainder before DB and transport',async()=>{
 const env={WANDERFUL_ROUTE_ACCEPTANCE:'approved_selection_once',VERCEL_ENV:'production',OWNER_ACCESS_ENABLED:'false',OWNER_ACCESS_SUPPLEMENT_ENABLED:'false',OWNER_ACCESS_FOLLOWUP_ENABLED:'false',GOOGLE_MODEL:'gemini-3.8-flash',GOOGLE_API_KEY:'offline',GRAPHHOPPER_API_KEY:'offline',WANDERFUL_ACCEPTANCE_INPUT_SHA256:ROUTE_ACCEPTANCE_INPUT_SHA256,WANDERFUL_ACCEPTANCE_EXPIRES_AT:new Date(Date.now()+260000).toISOString()};
 await assert.rejects(runReviewedRouteAcceptance({env,Pool:class{constructor(){assert.fail('DB must not open');}},fetchImpl:()=>assert.fail('paid IO')}),{code:'acceptance_unavailable'});
});

test('stage-budget activation keeps the reviewed9minute window and270s reserve byte-stable',async()=>{
 const {routeAcceptanceStageBudgetSQL}=await import('../src/ownerAccess/routeAcceptanceActivation.js');
 const {ROUTE_ACCEPTANCE_CAPS}=await import('../src/ownerAccess/routeAcceptanceBudget.js');
 const p={approvalSHA256:'a'.repeat(64),backendTree:'b'.repeat(40),keyId:'k'.repeat(43),origin:'https://backend-zeta-amber-69.vercel.app',inputSHA256:ROUTE_ACCEPTANCE_INPUT_SHA256};
 const sql=routeAcceptanceStageBudgetSQL(p,{now:1});assert.equal(sql,routeAcceptanceStageBudgetSQL(p,{now:100000}));
 assert.match(sql,/SELECT 'stage_budget'/);assert.match(sql,/WHERE phase='selection'/);assert.match(sql,/270 seconds/);assert.match(sql,/9 minutes/);assert.ok(!sql.includes('UPDATE'));
 assert.equal(ROUTE_ACCEPTANCE_CAPS.stageBudgetGoogle,11);assert.equal(ROUTE_ACCEPTANCE_CAPS.stageBudgetGraphHopper,3);assert.equal(ROUTE_ACCEPTANCE_CAPS.phoneGoogle,12);
 for(const patch of [{backendTree:"';DROP TABLE x"},{keyId:'bad'},{origin:'https://evil.example'},{inputSHA256:'0'.repeat(64)}])assert.throws(()=>routeAcceptanceStageBudgetSQL({...p,...patch}));
});

test('stage-budget worker refuses a short deployment remainder before DB and transport',async()=>{
 const env={WANDERFUL_ROUTE_ACCEPTANCE:'approved_stage_budget_once',VERCEL_ENV:'production',OWNER_ACCESS_ENABLED:'false',OWNER_ACCESS_SUPPLEMENT_ENABLED:'false',OWNER_ACCESS_FOLLOWUP_ENABLED:'false',GOOGLE_MODEL:'gemini-3.8-flash',GOOGLE_API_KEY:'offline',GRAPHHOPPER_API_KEY:'offline',WANDERFUL_ACCEPTANCE_INPUT_SHA256:ROUTE_ACCEPTANCE_INPUT_SHA256,WANDERFUL_ACCEPTANCE_EXPIRES_AT:new Date(Date.now()+260000).toISOString()};
 await assert.rejects(runReviewedRouteAcceptance({env,Pool:class{constructor(){assert.fail('DB must not open');}},fetchImpl:()=>assert.fail('paid IO')}),{code:'acceptance_unavailable'});
});

test('source-context activation keeps the reviewed9minute window and270s reserve byte-stable',async()=>{
 const {routeAcceptanceSourceContextSQL}=await import('../src/ownerAccess/routeAcceptanceActivation.js');
 const {ROUTE_ACCEPTANCE_CAPS}=await import('../src/ownerAccess/routeAcceptanceBudget.js');
 const p={approvalSHA256:'a'.repeat(64),backendTree:'b'.repeat(40),keyId:'k'.repeat(43),origin:'https://backend-zeta-amber-69.vercel.app',inputSHA256:ROUTE_ACCEPTANCE_INPUT_SHA256};
 const sql=routeAcceptanceSourceContextSQL(p,{now:1});assert.equal(sql,routeAcceptanceSourceContextSQL(p,{now:100000}));
 assert.match(sql,/SELECT 'source_context'/);assert.match(sql,/WHERE phase='stage_budget'/);assert.match(sql,/270 seconds/);assert.match(sql,/9 minutes/);assert.ok(!sql.includes('UPDATE'));
 assert.equal(ROUTE_ACCEPTANCE_CAPS.sourceContextGoogle,11);assert.equal(ROUTE_ACCEPTANCE_CAPS.sourceContextGraphHopper,3);assert.equal(ROUTE_ACCEPTANCE_CAPS.phoneGoogle,12);
 for(const patch of [{backendTree:"';DROP TABLE x"},{keyId:'bad'},{origin:'https://evil.example'},{inputSHA256:'0'.repeat(64)}])assert.throws(()=>routeAcceptanceSourceContextSQL({...p,...patch}));
});

test('source-context worker refuses a short deployment remainder before DB and transport',async()=>{
 const env={WANDERFUL_ROUTE_ACCEPTANCE:'approved_source_context_once',VERCEL_ENV:'production',OWNER_ACCESS_ENABLED:'false',OWNER_ACCESS_SUPPLEMENT_ENABLED:'false',OWNER_ACCESS_FOLLOWUP_ENABLED:'false',GOOGLE_MODEL:'gemini-3.8-flash',GOOGLE_API_KEY:'offline',GRAPHHOPPER_API_KEY:'offline',WANDERFUL_ACCEPTANCE_INPUT_SHA256:ROUTE_ACCEPTANCE_INPUT_SHA256,WANDERFUL_ACCEPTANCE_EXPIRES_AT:new Date(Date.now()+260000).toISOString()};
 await assert.rejects(runReviewedRouteAcceptance({env,Pool:class{constructor(){assert.fail('DB must not open');}},fetchImpl:()=>assert.fail('paid IO')}),{code:'acceptance_unavailable'});
});

test('itinerary-metrics activation keeps the reviewed9minute window and270s reserve byte-stable',async()=>{
 const {routeAcceptanceItineraryMetricsSQL}=await import('../src/ownerAccess/routeAcceptanceActivation.js');
 const {ROUTE_ACCEPTANCE_CAPS}=await import('../src/ownerAccess/routeAcceptanceBudget.js');
 const p={approvalSHA256:'a'.repeat(64),backendTree:'b'.repeat(40),keyId:'k'.repeat(43),origin:'https://backend-zeta-amber-69.vercel.app',inputSHA256:ROUTE_ACCEPTANCE_INPUT_SHA256};
 const sql=routeAcceptanceItineraryMetricsSQL(p,{now:1});assert.equal(sql,routeAcceptanceItineraryMetricsSQL(p,{now:100000}));
 assert.match(sql,/SELECT 'itinerary_metrics'/);assert.match(sql,/WHERE phase='source_context'/);assert.match(sql,/270 seconds/);assert.match(sql,/9 minutes/);assert.ok(!sql.includes('UPDATE'));
 assert.equal(ROUTE_ACCEPTANCE_CAPS.itineraryMetricsGoogle,11);assert.equal(ROUTE_ACCEPTANCE_CAPS.itineraryMetricsGraphHopper,3);assert.equal(ROUTE_ACCEPTANCE_CAPS.phoneGoogle,12);
 for(const patch of [{backendTree:"';DROP TABLE x"},{keyId:'bad'},{origin:'https://evil.example'},{inputSHA256:'0'.repeat(64)}])assert.throws(()=>routeAcceptanceItineraryMetricsSQL({...p,...patch}));
});

test('itinerary-metrics worker refuses a short deployment remainder before DB and transport',async()=>{
 const env={WANDERFUL_ROUTE_ACCEPTANCE:'approved_itinerary_metrics_once',VERCEL_ENV:'production',OWNER_ACCESS_ENABLED:'false',OWNER_ACCESS_SUPPLEMENT_ENABLED:'false',OWNER_ACCESS_FOLLOWUP_ENABLED:'false',GOOGLE_MODEL:'gemini-3.8-flash',GOOGLE_API_KEY:'offline',GRAPHHOPPER_API_KEY:'offline',WANDERFUL_ACCEPTANCE_INPUT_SHA256:ROUTE_ACCEPTANCE_INPUT_SHA256,WANDERFUL_ACCEPTANCE_EXPIRES_AT:new Date(Date.now()+260000).toISOString()};
 await assert.rejects(runReviewedRouteAcceptance({env,Pool:class{constructor(){assert.fail('DB must not open');}},fetchImpl:()=>assert.fail('paid IO')}),{code:'acceptance_unavailable'});
});

test('intent-contract activation keeps the reviewed9minute window and270s reserve byte-stable',async()=>{
 const {routeAcceptanceIntentContractSQL}=await import('../src/ownerAccess/routeAcceptanceActivation.js');
 const {ROUTE_ACCEPTANCE_CAPS}=await import('../src/ownerAccess/routeAcceptanceBudget.js');
 const p={approvalSHA256:'a'.repeat(64),backendTree:'b'.repeat(40),keyId:'k'.repeat(43),origin:'https://backend-zeta-amber-69.vercel.app',inputSHA256:ROUTE_ACCEPTANCE_INPUT_SHA256};
 const sql=routeAcceptanceIntentContractSQL(p,{now:1});assert.equal(sql,routeAcceptanceIntentContractSQL(p,{now:100000}));
 assert.match(sql,/SELECT 'intent_contract'/);assert.match(sql,/WHERE phase='itinerary_metrics'/);assert.match(sql,/270 seconds/);assert.match(sql,/9 minutes/);assert.ok(!sql.includes('UPDATE'));
 assert.equal(ROUTE_ACCEPTANCE_CAPS.intentContractGoogle,11);assert.equal(ROUTE_ACCEPTANCE_CAPS.intentContractGraphHopper,3);assert.equal(ROUTE_ACCEPTANCE_CAPS.phoneGoogle,12);
 for(const patch of [{backendTree:"';DROP TABLE x"},{keyId:'bad'},{origin:'https://evil.example'},{inputSHA256:'0'.repeat(64)}])assert.throws(()=>routeAcceptanceIntentContractSQL({...p,...patch}));
});

test('intent-contract worker refuses a short deployment remainder before DB and transport',async()=>{
 const env={WANDERFUL_ROUTE_ACCEPTANCE:'approved_intent_contract_once',VERCEL_ENV:'production',OWNER_ACCESS_ENABLED:'false',OWNER_ACCESS_SUPPLEMENT_ENABLED:'false',OWNER_ACCESS_FOLLOWUP_ENABLED:'false',GOOGLE_MODEL:'gemini-3.8-flash',GOOGLE_API_KEY:'offline',GRAPHHOPPER_API_KEY:'offline',WANDERFUL_ACCEPTANCE_INPUT_SHA256:ROUTE_ACCEPTANCE_INPUT_SHA256,WANDERFUL_ACCEPTANCE_EXPIRES_AT:new Date(Date.now()+260000).toISOString()};
 await assert.rejects(runReviewedRouteAcceptance({env,Pool:class{constructor(){assert.fail('DB must not open');}},fetchImpl:()=>assert.fail('paid IO')}),{code:'acceptance_unavailable'});
});

test('route-correction activation keeps the reviewed9minute window and270s reserve byte-stable',async()=>{
 const {routeAcceptanceRouteCorrectionSQL}=await import('../src/ownerAccess/routeAcceptanceActivation.js');
 const {ROUTE_ACCEPTANCE_CAPS}=await import('../src/ownerAccess/routeAcceptanceBudget.js');
 const p={approvalSHA256:'a'.repeat(64),backendTree:'b'.repeat(40),keyId:'k'.repeat(43),origin:'https://backend-zeta-amber-69.vercel.app',inputSHA256:ROUTE_ACCEPTANCE_INPUT_SHA256};
 const sql=routeAcceptanceRouteCorrectionSQL(p,{now:1});assert.equal(sql,routeAcceptanceRouteCorrectionSQL(p,{now:100000}));
 assert.match(sql,/SELECT 'route_correction'/);assert.match(sql,/WHERE phase='intent_contract'/);assert.match(sql,/270 seconds/);assert.match(sql,/9 minutes/);assert.ok(!sql.includes('UPDATE'));
 assert.equal(ROUTE_ACCEPTANCE_CAPS.routeCorrectionGoogle,11);assert.equal(ROUTE_ACCEPTANCE_CAPS.routeCorrectionGraphHopper,3);assert.equal(ROUTE_ACCEPTANCE_CAPS.phoneGoogle,12);
 for(const patch of [{backendTree:"';DROP TABLE x"},{keyId:'bad'},{origin:'https://evil.example'},{inputSHA256:'0'.repeat(64)}])assert.throws(()=>routeAcceptanceRouteCorrectionSQL({...p,...patch}));
});

test('route-correction worker refuses a short deployment remainder before DB and transport',async()=>{
 const env={WANDERFUL_ROUTE_ACCEPTANCE:'approved_route_correction_once',VERCEL_ENV:'production',OWNER_ACCESS_ENABLED:'false',OWNER_ACCESS_SUPPLEMENT_ENABLED:'false',OWNER_ACCESS_FOLLOWUP_ENABLED:'false',GOOGLE_MODEL:'gemini-3.8-flash',GOOGLE_API_KEY:'offline',GRAPHHOPPER_API_KEY:'offline',WANDERFUL_ACCEPTANCE_INPUT_SHA256:ROUTE_ACCEPTANCE_INPUT_SHA256,WANDERFUL_ACCEPTANCE_EXPIRES_AT:new Date(Date.now()+260000).toISOString()};
 await assert.rejects(runReviewedRouteAcceptance({env,Pool:class{constructor(){assert.fail('DB must not open');}},fetchImpl:()=>assert.fail('paid IO')}),{code:'acceptance_unavailable'});
});
