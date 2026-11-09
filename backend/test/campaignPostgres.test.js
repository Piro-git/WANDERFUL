import test from 'node:test';
import assert from 'node:assert/strict';
import pg from 'pg';
import {generateKeyPairSync,sign,randomBytes} from 'node:crypto';
import {readFileSync,writeFileSync,readdirSync,rmSync} from 'node:fs';
import {createServer,request as httpRequest} from 'node:http';
import {fileURLToPath} from 'node:url';
import {createVercelEntrypoint} from '../api/index.js';
import {OWNER_CA_FINGERPRINT} from '../src/ownerAccess/vercelOwnerRuntime.js';
import {ownerKeyId,canonicalOwnerSessionClientData} from '../src/ownerAccess/ownerAccessEndpoint.js';
import {digest,CAMPAIGN_CONFIGURATION} from '../src/ownerAccess/campaignManifest.js';
import {verifyCampaignSourceProof} from '../src/ownerAccess/campaignSourceProof.js';
import {runCampaignHTTP} from '../scripts/campaign-http.js';
import {activationSQL,phoneApprovalSQL,stopSQL} from '../scripts/campaign-package.js';
import {replayCampaignCapture} from '../src/ownerAccess/campaignReplay.js';
import {circuitFixture} from './helpers/circuitFixture.js';

const url=process.env.CAMPAIGN_TEST_POSTGRES_URL;
test('real local PostgreSQL + actual Vercel/P256 HTTP composition, strict claims/budgets/gate/replay; all external providers synthetic',{skip:!url},async t=>{
  const local=new URL(url);assert.equal(local.hostname,'127.0.0.1');assert.equal(local.pathname,'/campaign_test');
  const operator=new pg.Pool({connectionString:url,max:4});let runtime,server;const handlerPools=[];
  const root=fileURLToPath(new URL('../',import.meta.url)),proofFile=new URL('../.campaign-source-proof.json',import.meta.url);
  const previousProof=(()=>{try{return readFileSync(proofFile);}catch{return null;}})();
  t.after(async()=>{if(server){server.closeAllConnections();await new Promise(yes=>server.close(yes));}for(const p of handlerPools)if(!p.ending)await p.end();if(runtime)await runtime.end();await operator.end();if(previousProof)writeFileSync(proofFile,previousProof);else rmSync(proofFile,{force:true});});
  await operator.query('CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role');
  await operator.query(readFileSync(new URL('../src/ownerAccess/003_private_owner_bootstrap_20261005.sql',import.meta.url),'utf8'));
  await operator.query(`CREATE SCHEMA wanderful_owner_budget_v1; CREATE TABLE wanderful_owner_budget_v1.route_acceptance(phase text,google_used integer,graphhopper_used integer);
    INSERT INTO wanderful_owner_budget_v1.route_acceptance SELECT 'fixture-'||i,CASE WHEN i=1 THEN 76 ELSE 0 END,CASE WHEN i=1 THEN 28 ELSE 0 END FROM generate_series(1,17) i;
    GRANT USAGE ON SCHEMA wanderful_owner_budget_v1 TO wanderful_owner_runtime; GRANT SELECT ON wanderful_owner_budget_v1.route_acceptance TO wanderful_owner_runtime;`);
  await operator.query(readFileSync(new URL('../src/ownerAccess/campaignLedger.sql',import.meta.url),'utf8'));
  const pair=generateKeyPairSync('ec',{namedCurve:'prime256v1'}),spki=pair.publicKey.export({format:'der',type:'spki'}),keyId=ownerKeyId(spki);
  await operator.query("INSERT INTO wanderful_owner_v1.owners VALUES('owner:campaign_fixture_01',NULL)");
  await operator.query("INSERT INTO wanderful_owner_v1.keys VALUES($1,'owner:campaign_fixture_01',$2,NULL)",[keyId,spki]);
  local.username='wanderful_owner_runtime';runtime=new pg.Pool({connectionString:local.href,max:2});
  // Fixture provenance hashes current local source; fake commit IDs are not a
  // historical or deployed source assertion. Production generator requires Git.
  const paths=[],walk=d=>{for(const e of readdirSync(new URL('../'+d+'/',import.meta.url),{withFileTypes:true}))e.isDirectory()?walk(d+'/'+e.name):paths.push(d+'/'+e.name);};walk('src');walk('api');paths.push('package.json','package-lock.json');
  const proof={schemaVersion:1,commit:'a'.repeat(40),backendTree:'b'.repeat(40),files:paths.sort().map(path=>({path,sha256:digest(readFileSync(new URL('../'+path,import.meta.url),'utf8'))}))};writeFileSync(proofFile,JSON.stringify(proof));
  const source=verifyCampaignSourceProof(root,proof),f=circuitFixture(),prompt='Synthetic loop via the named ridge.';
  const intent={prompt,locale:'en',userLocationHint:null};
  const plan={schemaVersion:3,parserSource:'remoteAI',researchMode:'web_and_map',locationName:'Synthetic start',prompt,locale:'en',anchor:f.request.anchor,end:null,intent:f.request.intent,
    preferences:{desiredFeatures:['viewpoint'],avoidFeatures:[],targetDurationMinutes:null,distanceOrigin:'prompt',preferenceOrigin:'prompt'},constraints:{maximumDistanceKm:null,maximumDurationMinutes:null,maximumElevationGainMeters:null,hardAvoidances:[]}};
  const origin='https://campaign-fixture.vercel.app',expiresAt=new Date(Date.now()+1200000).toISOString();
  const manifest={schemaVersion:2,campaignId:'workflow-integration-fixture-20261014',configurationSHA256:digest(CAMPAIGN_CONFIGURATION),source,deployment:{projectId:'prj_s58Xlu24J4AkuvUIjDaX5Uc454R7',deploymentId:'dpl_fixture',url:origin},native:{commit:'c'.repeat(40),bundleId:'com.piroscheibe.wanderful.local',version:'1.0',buildNumber:'1'},origin,keyId,expiresAt,input:{intentSHA256:digest(intent),promptSHA256:digest(prompt),constraintsSHA256:digest(plan.constraints),locale:'en'},baseline:{rows:17,google:76,graphhopper:28},limits:{google:20,graphhopper:6,runMs:180000,totalMs:360000,http:{google:10,graphhopper:3},phone:{google:10,graphhopper:3}}};
  const env={NODE_ENV:'production',OWNER_ACCESS_ENABLED:'true',OWNER_ACCESS_DYNAMIC_RESEARCH_ENABLED:'true',OWNER_ACCESS_CAMPAIGN_ENABLED:'true',OWNER_ACCESS_CAMPAIGN_ID:manifest.campaignId,
    OWNER_ACCESS_KEY_ID:keyId,OWNER_ACCESS_TEST_EXPIRES_AT:'2000-01-01T00:00:00.000Z',DYNAMIC_RESEARCH_USER_AGENT:'Wanderful synthetic campaign',AI_PROVIDER:'google',GOOGLE_MODEL:'gemini-3.8-flash',GOOGLE_API_KEY:'SYNTHETIC_GOOGLE_SECRET',GRAPHHOPPER_API_KEY:'SYNTHETIC_GH_SECRET',
    VERCEL_ENV:'preview',VERCEL_URL:'campaign-fixture.vercel.app',VERCEL_PROJECT_ID:manifest.deployment.projectId,VERCEL_DEPLOYMENT_ID:manifest.deployment.deploymentId,
    OWNER_ACCESS_DATABASE_URL:'postgresql://wanderful_owner_runtime.mbvzwsrtqcrwhvykugcd:synthetic@aws-0-eu-central-1.pooler.supabase.com:5432/postgres?sslmode=verify-full&sslrootcert=/tmp/wanderful-app-attest-ca.pem',APP_ATTEST_DATABASE_CA_PEM:readFileSync(new URL('./fixtures/supabase-public-ca-20261005.pem',import.meta.url),'utf8'),APP_ATTEST_DATABASE_CA_SHA256:OWNER_CA_FINGERPRINT};
  let paid=0,abortRouting=false;const call=(name,args)=>({type:'function_call',id:randomBytes(8).toString('hex'),name,arguments:args});
  const fixtureFetch=async(url,init)=>{
    const u=new URL(url),body=init.body?JSON.parse(u.hostname==='overpass-api.de'?'{}':init.body):{};
    if(['generativelanguage.googleapis.com','graphhopper.com'].includes(u.hostname)){
      const ledger=(await operator.query('SELECT attempts,google_used,graphhopper_used FROM wanderful_owner_campaign_v1.runs WHERE campaign_id=$1 AND state=$2',[manifest.campaignId,'running'])).rows[0];
      assert.equal(ledger.attempts.at(-1).outcome,'pending');assert.equal(ledger.google_used+ledger.graphhopper_used,ledger.attempts.length);paid++;
    }
    if(u.hostname==='generativelanguage.googleapis.com'){
      if(body.response_format)return Response.json({status:'completed',steps:[{type:'model_output',content:[{type:'text',text:JSON.stringify({activityType:'hiking',routeType:'loop',startLocationQuery:'Synthetic start',endLocationQuery:null,regionQuery:null,targetDistanceKm:plan.intent.targetDistanceKm,targetDurationMinutes:null,difficulty:null,desiredFeatures:['viewpoint'],avoidFeatures:[],transportMode:'walking',confidence:0.9})}]}]});
      const text='Synthetic ridge is mapped; current access remains unverified.',sourceURL='https://park.example.org/ridge';
      if(u.pathname.endsWith(':generateContent')){const read=!!body.tools[0].urlContext;return Response.json({candidates:[{finishReason:'STOP',content:{role:'model',parts:[{text}]},groundingMetadata:{...(read?{}:{webSearchQueries:['Synthetic query']}),groundingChunks:[{web:{uri:sourceURL,title:'Fixture source'}}],groundingSupports:[{segment:{partIndex:0,startIndex:0,endIndex:text.length,text},groundingChunkIndices:[0]}]},...(read?{urlContextMetadata:{urlMetadata:[{retrievedUrl:sourceURL,urlRetrievalStatus:'URL_RETRIEVAL_STATUS_SUCCESS'}]}}:{})}]});}
      if(body.tools.some(t=>t.name==='extract_local_conditions'))return Response.json({steps:[call('extract_local_conditions',{notices:[]})]});
      if(body.tools.some(t=>t.name==='review_route_quality'))return Response.json({steps:[call('review_route_quality',{decision:'partial',summary:'Synthetic measured loop.',remainingWishes:['Access unverified.'],evidenceIds:[f.places[0].id]})]});
      return Response.json({status:'requires_action',steps:[call('route_itinerary',{placeIds:[f.places[0].id],requiredPlaceIds:[]})]});
    }
    if(u.hostname==='graphhopper.com'){
      if(abortRouting)throw Object.assign(Error('SYNTHETIC_GH_SECRET should never enter capture'),{name:'AbortError'});
      return Response.json(f.response(body.points.map(([longitude,latitude])=>({latitude,longitude}))));
    }
    if(u.hostname==='overpass-api.de'){
      const query=new URLSearchParams(init.body).get('data');if(query==='[out:json][timeout:5];node(0);out;')return Response.json({osm3s:{timestamp_osm_base:new Date().toISOString()},elements:[]});
      const elements=query.includes('->.pois')?f.elements:f.places.map(p=>({type:'node',id:Number(p.id.split(':').at(-1)),lat:p.coordinate.latitude,lon:p.coordinate.longitude,version:1,timestamp:new Date().toISOString(),tags:{name:p.name,tourism:'viewpoint',wikimedia_commons:'File:Fixture.jpg'}}));
      return Response.json({osm3s:{timestamp_osm_base:new Date().toISOString()},elements});
    }
    if(u.hostname==='commons.wikimedia.org')return Response.json({query:{pages:[{title:'File:Fixture.jpg',imageinfo:[{thumburl:'https://upload.wikimedia.org/wikipedia/commons/thumb/a/ab/Fixture.jpg/800px-Fixture.jpg',mime:'image/jpeg',extmetadata:{LicenseShortName:{value:'CC BY 4.0'},LicenseUrl:{value:'https://creativecommons.org/licenses/by/4.0/'},Artist:{value:'Synthetic photographer'}}}]}]}});
    if(u.hostname==='upload.wikimedia.org')return new Response(null,{status:200,headers:{'content-type':'image/jpeg'}});
    assert.fail('Unexpected fixture provider '+u.hostname);
  };
  const makeHandler=e=>createVercelEntrypoint({env:e,PoolClass:class{constructor(){const p=new pg.Pool({connectionString:local.href,max:2});handlerPools.push(p);return p;}},fetchImpl:fixtureFetch,publicFetchImpl:async()=>new Response('<html><p>Synthetic source; no current access guarantee.</p></html>',{headers:{'content-type':'text/html'}})});
  let handler=makeHandler(env);
  server=createServer((req,res)=>handler(req,res));await new Promise(yes=>server.listen(0,'127.0.0.1',yes));
  const localFetch=async(url,init={})=>new Promise((yes,no)=>{
    const u=new URL(url),req=httpRequest(`http://127.0.0.1:${server.address().port}${u.pathname}`,{method:init.method??'GET',headers:{...init.headers,host:u.host}},res=>{
      let text='';res.on('data',b=>text+=b);res.on('end',()=>yes(new Response(text||null,{status:res.statusCode,headers:res.headers})));
    });req.on('error',no);init.signal?.addEventListener('abort',()=>req.destroy(),{once:true});req.end(init.body);
  });
  assert.equal((await localFetch(origin+'/healthz')).status,404);
  assert.equal((await localFetch(origin+'/api/llm-plan-route',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify(plan)})).status,404);assert.equal(paid,0);
  assert.equal((await localFetch(origin+'/api/private-owner/readyz')).status,503);assert.equal(paid,0);
  // Two concurrent operator activations: exactly one transaction wins. Failed
  // activation rolls back its own connection; no clock or claim is renewed.
  const activate=async()=>{const c=await operator.connect();try{await c.query(activationSQL(manifest,'d'.repeat(64)));}catch(e){await c.query('ROLLBACK');throw e;}finally{c.release();}};
  const activationRace=await Promise.allSettled([activate(),activate()]);assert.equal(activationRace.filter(x=>x.status==='fulfilled').length,1);
  assert.equal((await localFetch(origin+'/api/private-owner/readyz')).status,200);
  const epochBefore=(await operator.query("SELECT armed_at,expires_at FROM wanderful_owner_campaign_v1.runs WHERE campaign_id=$1 AND stage='http'",[manifest.campaignId])).rows[0];
  handler=makeHandler({...env,OWNER_ACCESS_TEST_EXPIRES_AT:new Date(Date.now()+86_400_000).toISOString()});
  assert.equal((await localFetch(origin+'/api/private-owner/readyz')).status,200); // cold factory ignores conflicting legacy environment
  const epochAfter=(await operator.query("SELECT armed_at,expires_at FROM wanderful_owner_campaign_v1.runs WHERE campaign_id=$1 AND stage='http'",[manifest.campaignId])).rows[0];assert.deepEqual(epochAfter,epochBefore);
  await assert.rejects(()=>runtime.query("UPDATE wanderful_owner_campaign_v1.runs SET expires_at=expires_at+interval '1 second' WHERE campaign_id=$1",[manifest.campaignId]));
  const badChallenge=await (await localFetch(origin+'/api/owner-access/challenge',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({keyId})})).json();
  const badProof=await localFetch(origin+'/api/owner-access/route-session',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({keyId,challengeId:badChallenge.challengeId,sessionNonce:randomBytes(32).toString('base64url'),signature:randomBytes(64).toString('base64url')})});
  assert.equal(badProof.status,401);assert.equal(paid,0);
  const deviceSigner=async c=>sign('sha256',Buffer.from(c.clientData,'base64url'),{key:pair.privateKey,dsaEncoding:'ieee-p1363'}).toString('base64url');
  const result=await runCampaignHTTP({manifest,intent,plan,signWithExistingDevice:deviceSigner,fetchImpl:localFetch});assert.equal(result.pass,true);
  const http=(await operator.query("SELECT * FROM wanderful_owner_campaign_v1.runs WHERE stage='http'")).rows[0];assert.equal(http.state,'passed');assert.equal(http.graphhopper_used,1);assert.equal(http.google_used,8);
  assert.equal(http.plan_sha256,digest(plan));assert.equal(http.intent_projection.startLocationQuery,'Synthetic start');assert.equal(http.intent_result_sha256.length,64);
  assert.ok(!JSON.stringify(http.capture).includes('SYNTHETIC_GOOGLE_SECRET'));assert.ok(!JSON.stringify(http.capture).includes('SYNTHETIC_GH_SECRET'));assert.ok(!JSON.stringify(http.capture).includes(prompt));
  const replay=await replayCampaignCapture(http.capture);assert.equal(replay.results.length,1);assert.equal(replay.results[0].accepted,true);
  assert.equal((await localFetch(origin+'/api/private-owner/readyz')).status,503); // phone stays locked after HTTP pass
  await assert.rejects(()=>runtime.query("UPDATE wanderful_owner_campaign_v1.runs SET armed_at=clock_timestamp(),approval_sha256=$1 WHERE stage='phone'",['e'.repeat(64)]));
  await assert.rejects(()=>runtime.query("UPDATE wanderful_owner_campaign_v1.runs SET google_used=0 WHERE stage='http'"));
  await assert.rejects(()=>runtime.query('TRUNCATE wanderful_owner_campaign_v1.runs'));
  await operator.query(phoneApprovalSQL(manifest,'e'.repeat(64),http));
  assert.equal((await localFetch(origin+'/api/private-owner/readyz')).status,200);
  // A real signed session and two actual ingress requests race for the one
  // phone intent claim. Then a provider abort tests capture through this mount.
  const openSession=async()=>{
    const challenge=await (await localFetch(origin+'/api/owner-access/challenge',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({keyId})})).json(),nonce=randomBytes(32);
    const data=canonicalOwnerSessionClientData({origin,keyId,challengeId:challenge.challengeId,challenge:Buffer.from(challenge.challenge,'base64url'),sessionNonce:nonce});
    const signature=sign('sha256',data,{key:pair.privateKey,dsaEncoding:'ieee-p1363'}).toString('base64url');
    const normal=await (await localFetch(origin+'/api/owner-access/route-session',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({keyId,challengeId:challenge.challengeId,sessionNonce:nonce.toString('base64url'),signature})})).json();return normal.routeSessionToken;
  };
  await assert.rejects(()=>runtime.query("UPDATE wanderful_owner_campaign_v1.runs SET google_used=11 WHERE stage='phone'"));
  const token=await openSession();
  const before=paid;
  const post=(path,body,token)=>localFetch(origin+path,{method:'POST',headers:{'content-type':'application/json',authorization:`TrailMindRouteSession ${token}`,'x-trailmind-request-id':crypto.randomUUID()},body:JSON.stringify(body)});
  const claims=await Promise.all([post('/api/private-owner/parse-intent',intent,token),post('/api/private-owner/parse-intent',intent,token)]);
  assert.equal(claims.filter(r=>r.status===200).length,1);assert.equal(paid,before+1);
  const planToken=await openSession(),beforePlan=paid;
  for(const changed of [{...plan,constraints:{...plan.constraints,maximumDistanceKm:99}},{...plan,intent:{...plan.intent,activityType:'biking'}},{...plan,locationName:'Wrong start'},{...plan,prompt:prompt+' changed'}]){
    assert.notEqual((await post('/api/private-owner/llm-plan-route',changed,planToken)).status,200);assert.equal(paid,beforePlan);
  }
  const unbound=(await operator.query("SELECT plan_sha256,plan_request_id FROM wanderful_owner_campaign_v1.runs WHERE stage='phone'")).rows[0];assert.equal(unbound.plan_sha256,null);assert.equal(unbound.plan_request_id,null);
  const foreignToken=randomBytes(32).toString('base64url'),foreignPair=generateKeyPairSync('ec',{namedCurve:'prime256v1'}),foreignSPKI=foreignPair.publicKey.export({format:'der',type:'spki'}),foreignKey=ownerKeyId(foreignSPKI);
  await operator.query("INSERT INTO wanderful_owner_v1.owners VALUES('owner:foreign_fixture_01',NULL)");
  await operator.query("INSERT INTO wanderful_owner_v1.keys VALUES($1,'owner:foreign_fixture_01',$2,NULL)",[foreignKey,foreignSPKI]);
  const {hashOpaqueValue}=await import('../src/appAttest/clientData.js');
  // Existing valid foreign session state is synthetic, not a device proof.
  await operator.query("INSERT INTO wanderful_owner_v1.sessions(token_hash,key_id,installation_id,expires_at,remaining_cost) VALUES($1,$2,'owner:foreign_fixture_01',clock_timestamp()+interval '120 seconds',12)",[hashOpaqueValue(foreignToken),foreignKey]);
  assert.notEqual((await post('/api/private-owner/llm-plan-route',plan,foreignToken)).status,200);assert.equal(paid,beforePlan);
  abortRouting=true;
  const alternatePlan={...plan,anchor:{latitude:plan.anchor.latitude+0.001,longitude:plan.anchor.longitude}};
  const concurrentPlans=await Promise.all([post('/api/private-owner/llm-plan-route',plan,planToken),post('/api/private-owner/llm-plan-route',alternatePlan,planToken)]);
  assert.equal(concurrentPlans.every(r=>r.status!==200),true);
  assert.equal((await localFetch(origin+'/api/private-owner/readyz')).status,503);
  const phone=(await operator.query("SELECT * FROM wanderful_owner_campaign_v1.runs WHERE stage='phone'")).rows[0];assert.equal(phone.state,'unknown');assert.equal(phone.google_used,4);assert.equal(phone.graphhopper_used,1);
  assert.ok([digest(plan),digest(alternatePlan)].includes(phone.plan_sha256));assert.equal(phone.installation_id,'owner:campaign_fixture_01');
  await assert.rejects(()=>runtime.query("UPDATE wanderful_owner_campaign_v1.runs SET plan_sha256=NULL WHERE stage='phone'"));
  await assert.rejects(()=>runtime.query("UPDATE wanderful_owner_campaign_v1.runs SET intent_projection='{}'::jsonb WHERE stage='phone'"));
  assert.equal(phone.attempts.at(-1).outcome,'unknown');assert.ok(!JSON.stringify(phone.capture).includes('SYNTHETIC_GH_SECRET'));
  const partial=await replayCampaignCapture(phone.capture);assert.equal(partial.partialEvidence,true);assert.equal(partial.results.length,0);
  const stopped=paid;assert.notEqual((await post('/api/private-owner/llm-plan-route',plan,token)).status,200);assert.equal(paid,stopped);
  assert.deepEqual((await operator.query('SELECT count(*)::int AS rows,sum(google_used)::int AS google,sum(graphhopper_used)::int AS graphhopper FROM wanderful_owner_budget_v1.route_acceptance')).rows[0],manifest.baseline);
  const rollbackManifest={...manifest,campaignId:'workflow-rollback-fixture-20261015'};
  await operator.query(activationSQL(rollbackManifest,'f'.repeat(64)));
  await assert.rejects(()=>runtime.query("UPDATE wanderful_owner_campaign_v1.runs SET state='failed',finished_at=clock_timestamp() WHERE campaign_id=$1",[rollbackManifest.campaignId]));
  await operator.query(stopSQL(rollbackManifest));
  const rollback=(await operator.query('SELECT state,result,google_used,graphhopper_used FROM wanderful_owner_campaign_v1.runs WHERE campaign_id=$1',[rollbackManifest.campaignId])).rows;
  assert.equal(rollback.length,2);assert.ok(rollback.every(r=>r.state==='failed'&&r.result.reason==='operator_stopped'&&r.google_used===0&&r.graphhopper_used===0));
  await assert.rejects(()=>runtime.query("UPDATE wanderful_owner_campaign_v1.runs SET state='pending',result=NULL WHERE campaign_id=$1",[rollbackManifest.campaignId]));
  await operator.query(stopSQL(manifest)); // terminal existing rows remain untouched
  assert.equal((await operator.query("SELECT plan_sha256 FROM wanderful_owner_campaign_v1.runs WHERE stage='phone' AND campaign_id=$1",[manifest.campaignId])).rows[0].plan_sha256,phone.plan_sha256);
  const insertEpoch=async(m,{armed=false}={})=>operator.query(`INSERT INTO wanderful_owner_campaign_v1.runs(campaign_id,stage,manifest_sha256,manifest,key_id,expires_at,approval_sha256,armed_at)
    SELECT $1,stage,$2,$3::jsonb,$4,$5::timestamptz,CASE WHEN stage='http' AND $6 THEN $7::text ELSE NULL END,
      CASE WHEN stage='http' AND $6 THEN $5::timestamptz-interval '20 minutes' ELSE NULL END FROM (VALUES('http'),('phone')) stages(stage)`,[m.campaignId,digest(m),JSON.stringify(m),keyId,m.expiresAt,armed,'f'.repeat(64)]);
  const prepared={...manifest,campaignId:'workflow-prepared-fixture-20261015'};await insertEpoch(prepared);
  const expiredEpoch={...manifest,campaignId:'workflow-expired-fixture-20261015',expiresAt:new Date(Date.now()-1000).toISOString()};await insertEpoch(expiredEpoch,{armed:true});
  const mismatched={...manifest,campaignId:'workflow-wrong-deployment-fixture-20261015',deployment:{...manifest.deployment,deploymentId:'dpl_other'}};await insertEpoch(mismatched,{armed:true});
  for(const m of [prepared,expiredEpoch,mismatched,{...manifest,campaignId:'workflow-missing-fixture-20261015'}]){
    handler=makeHandler({...env,OWNER_ACCESS_CAMPAIGN_ID:m.campaignId,OWNER_ACCESS_TEST_EXPIRES_AT:new Date(Date.now()+1_200_000).toISOString()});
    assert.equal((await localFetch(origin+'/api/private-owner/readyz')).status,503);
    assert.equal((await localFetch(origin+'/api/owner-access/challenge',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({keyId})})).status,503);
  }
  assert.equal(paid,stopped); // no old environment/legacy grant fallback
  // All prior campaigns share one ceiling, across keys, terminal states and
  // concurrent reservations. These calls hit only this disposable localhost DB.
  const {PostgresOwnerRepository}=await import('../src/ownerAccess/postgresOwnerRepository.js');
  const {admitCampaign,reserveCampaignProvider,finishCampaignAttempt}=await import('../src/ownerAccess/campaignBudget.js');
  // HTTP composition is finished; release its pools before the two-client race.
  for(const pool of handlerPools)if(!pool.ending)await pool.end();
  const budgetRepository=new PostgresOwnerRepository({pool:runtime});
  const originalRuns=(await operator.query('SELECT row_to_json(r) AS row FROM wanderful_owner_campaign_v1.runs r ORDER BY campaign_id,stage')).rows;
  const totals=async()=>(await operator.query('SELECT sum(google_used)::int AS google,sum(graphhopper_used)::int AS graphhopper FROM wanderful_owner_campaign_v1.runs')).rows[0];
  assert.deepEqual(await totals(),{google:12,graphhopper:2});
  const newCampaigns=[];
  const budgetRun=async(label,foreign=false)=>{
    const m={...manifest,campaignId:'workflow-global-budget-fixture-'+label,keyId:foreign?foreignKey:keyId};newCampaigns.push(m.campaignId);
    await operator.query(activationSQL(m,'f'.repeat(64)));
    const campaign={campaignId:m.campaignId,configurationSHA256:m.configurationSHA256,source:m.source,origin:m.origin,keyId:m.keyId,expiresAt:Date.parse(m.expiresAt),
      projectId:m.deployment.projectId,deploymentURL:m.deployment.url,deploymentID:m.deployment.deploymentId};
    await budgetRepository.transaction(c=>admitCampaign(c,{cost:3,requestId:crypto.randomUUID(),installationId:foreign?'owner:foreign_fixture_01':'owner:campaign_fixture_01',
      planning:{campaign,inputSHA256:m.input.intentSHA256}},null));
    return {campaign,stage:'http'};
  };
  const reserve=(run,provider)=>budgetRepository.transaction(c=>reserveCampaignProvider(c,{...run,provider}));
  const finish=(run,attemptId,unknown=false)=>budgetRepository.transaction(c=>finishCampaignAttempt(c,{...run,attemptId,...(unknown?{unknown:true}:{httpStatus:200})}));
  const charge=async(run,provider,unknown=false)=>finish(run,await reserve(run,provider),unknown);
  const historicalUnknown=await budgetRun('unknown');await charge(historicalUnknown,'google',true);
  const unknownBefore=(await operator.query('SELECT row_to_json(r) AS row FROM wanderful_owner_campaign_v1.runs r WHERE campaign_id=$1 ORDER BY stage',[historicalUnknown.campaign.campaignId])).rows;
  assert.equal(unknownBefore[0].row.google_used,1);assert.equal(unknownBefore[0].row.state,'unknown');
  await assert.rejects(()=>runtime.query("UPDATE wanderful_owner_campaign_v1.runs SET google_used=0 WHERE campaign_id=$1 AND stage='http'",[historicalUnknown.campaign.campaignId]));
  const a=await budgetRun('a'),b=await budgetRun('b',true),c=await budgetRun('c');
  for(let i=0;i<6;i++)await charge(a,'google');
  assert.deepEqual(await totals(),{google:19,graphhopper:2});
  const race=async(runs,provider,unknown=false)=>{
    const results=await Promise.allSettled(runs.map(run=>reserve(run,provider)));
    assert.equal(results.filter(x=>x.status==='fulfilled').length,1);
    assert.equal(results.filter(x=>x.status==='rejected'&&x.reason.code==='route_session_exhausted').length,1);
    const winner=results.findIndex(x=>x.status==='fulfilled');await finish(runs[winner],results[winner].value,unknown);
  };
  await race([a,b],'google');assert.deepEqual(await totals(),{google:20,graphhopper:2});
  for(const run of [a,b])await assert.rejects(()=>reserve(run,'google'),{code:'route_session_exhausted'});
  for(let i=0;i<3;i++)await charge(a,'graphhopper');
  assert.deepEqual(await totals(),{google:20,graphhopper:5});
  await race([b,c],'graphhopper',true);assert.deepEqual(await totals(),{google:20,graphhopper:6});
  for(const provider of ['google','graphhopper'])for(const run of [a,b,c])await assert.rejects(()=>reserve(run,provider),{code:'route_session_exhausted'});
  assert.deepEqual(await totals(),{google:20,graphhopper:6});
  assert.deepEqual((await operator.query('SELECT row_to_json(r) AS row FROM wanderful_owner_campaign_v1.runs r WHERE NOT(campaign_id=ANY($1::text[])) ORDER BY campaign_id,stage',[newCampaigns])).rows,originalRuns);
  assert.deepEqual((await operator.query('SELECT row_to_json(r) AS row FROM wanderful_owner_campaign_v1.runs r WHERE campaign_id=$1 ORDER BY stage',[historicalUnknown.campaign.campaignId])).rows,unknownBefore);
  assert.equal(paid,stopped); // The budget regression itself makes no provider call.
});
