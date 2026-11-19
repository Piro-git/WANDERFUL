import test from 'node:test';
import assert from 'node:assert/strict';
import {randomBytes,randomUUID} from 'node:crypto';
import {circuitFixture} from './helpers/circuitFixture.js';
import {createOwnerPhoneTestServer} from '../scripts/owner-phone-test-server.js';
import {createOwnerPhoneTestSession} from '../scripts/owner-phone-test-session.js';
import {createDynamicDependencies} from '../src/dynamicResearch/composition.js';
import {createGraphHopperProvider} from '../src/routing/graphHopperProvider.js';
import {createPlanningCallBudget} from '../src/dynamicResearch/callBudget.js';
import {validateNotice} from '../src/dynamicResearch/localConditions.js';
import {checkAcceptancePhotos,routeAcceptanceEvidence} from '../src/ownerAccess/routeAcceptanceEvidence.js';

// Actual loopback HTTP ingress/session checks and production provider adapters;
// every external response below is SYNTHETIC. No real App Attest/iPhone proof.
for(const mode of ['normal','standard_profile','spur','optional_unreachable','required_unreachable','hard_distance','no_photos','provider_error','data_gap','outside_harz','known_closure'])test(`whole offline HTTP composition: ${mode}`,async t=>{
  const f=circuitFixture({spur:mode!=='normal',missed:mode.includes('unreachable'),...(mode==='outside_harz'?{latitude:35.2,longitude:139.2}:{})});
  const prompt='Eine Runde ab meinem gewählten Ort mit namentlich bekannten Highlights und Fotos, falls verfügbar.';
  const parsed={activityType:'hiking',routeType:'loop',startLocationQuery:'Synthetic start',endLocationQuery:null,regionQuery:null,
    targetDistanceKm:f.request.intent.targetDistanceKm,targetDurationMinutes:null,difficulty:null,desiredFeatures:['viewpoint'],avoidFeatures:[],transportMode:'walking',rawPrompt:prompt,parserSource:'remoteAI',confidence:0.9};
  // Pins single-route provider accounting; variants are covered in routeVariants.test.js.
  const env={DYNAMIC_RESEARCH_ROUTE_VARIANTS:'disabled',NODE_ENV:'development',TRAILMIND_RELEASE_STAGE:'local',OWNER_PHONE_TEST_ENABLED:'true',OWNER_PHONE_RESEARCH_TEST_ENABLED:'true',
    DYNAMIC_RESEARCH_ENABLED:'true',DYNAMIC_WEB_RESEARCH_ENABLED:'true',DYNAMIC_WEB_RESEARCH_PROTOCOL:'generate_content',DYNAMIC_RESEARCH_USER_AGENT:'Wanderful offline workflow test',
    DYNAMIC_RESEARCH_BUDGET_APPROVAL_ID:'synthetic-fixture-only',DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT:'1',ROUTE_GLOBAL_MAX_COST:'12',APP_ATTEST_INSTALLATION_MAX_COST:'12',ROUTE_GLOBAL_WINDOW_SECONDS:'86400',APP_ATTEST_INSTALLATION_WINDOW_SECONDS:'86400',
    DYNAMIC_RESEARCH_MAX_ROUTES:['data_gap','known_closure'].includes(mode)?'1':'3',DYNAMIC_RESEARCH_MAX_GENERATIONS:'9',
    LLM_FIRST_PLANNING_ENABLED:'true',INTENT_PROVIDER_ENABLED:'true',ROUTE_PROVIDER_ENABLED:'true',OUTDOOR_RESEARCH_PLANNING_ENABLED:'true',OUTDOOR_ROUTABLE_HIGHLIGHT_ACCESS_ENABLED:'true',
    AI_PROVIDER:'google',GOOGLE_MODEL:'gemini-3.8-flash',GOOGLE_API_KEY:'offline-fixture',GRAPHHOPPER_API_KEY:'offline-fixture'};
  const budget=createPlanningCallBudget({google:10,graphhopper:4,selection:3});
  const source='https://park.example.org/ridge',text='Synthetic ridge is a named mapped highlight. Access and views remain unverified.';
  const photoURL='https://upload.wikimedia.org/wikipedia/commons/thumb/a/ab/Fixture.jpg/800px-Fixture.jpg';
  let selection=0,routes=0,reviews=0,commons=0;const stages=[],logs=[];
  const call=(id,name,args)=>({type:'function_call',id,name,arguments:args});
  const fixtureFetch=async(url,init)=>{
    const u=new URL(url);assert.equal(init.signal?.aborted,false);
    if(u.hostname==='generativelanguage.googleapis.com'){
      const body=JSON.parse(init.body);
      if(body.response_format){budget.reserveAttempt('google','intent');stages.push('intent');return Response.json({status:'completed',steps:[{type:'model_output',content:[{type:'text',text:JSON.stringify(parsed)}]}]});}
      if(u.pathname.endsWith(':generateContent')){
        const read=!!body.tools[0].urlContext;budget.reserveAttempt('google',read?'read':'search');stages.push(read?'read':'search');
        return Response.json({candidates:[{finishReason:'STOP',content:{role:'model',parts:[{text}]},groundingMetadata:{...(read?{}:{webSearchQueries:['Synthetic place query']}),groundingChunks:[{web:{uri:source,title:'Synthetic source'}}],groundingSupports:[{segment:{partIndex:0,startIndex:0,endIndex:text.length,text},groundingChunkIndices:[0]}]},...(read?{urlContextMetadata:{urlMetadata:[{retrievedUrl:source,urlRetrievalStatus:'URL_RETRIEVAL_STATUS_SUCCESS'}]}}:{})}]});
      }
      if(body.tools.some(tool=>tool.name==='extract_local_conditions')){
        budget.reserveAttempt('google','conditions');stages.push('conditions');return Response.json({steps:[call('c','extract_local_conditions',{notices:[]})]});
      }
      if(body.tools.some(tool=>tool.name==='review_route_quality')){
        budget.reserveAttempt('google','quality');reviews++;stages.push('quality');
        const context=JSON.parse(body.input[0].content[0].text);
        assert.ok(context.webResearch.routeEvidence);assert.ok(context.localConditions.sources.length);
        assert.equal(context.selectedPlaces.length,1);assert.equal(context.selectedPlaces[0].id,f.places.at(-1).id);
        if(mode==='optional_unreachable')assert.ok(context.excludedAlternatives.some(p=>p.placeId===f.places[0].id&&p.reason==='final_geometry_did_not_reach_target'));
        return Response.json({steps:[call('q','review_route_quality',{decision:'partial',summary:'Synthetic checked route. Some preferences remain unverified.',remainingWishes:['Current access and views remain unverified.'],evidenceIds:[f.places.at(-1).id]})]});
      }
      budget.reserveAttempt('google','itinerary');selection++;stages.push('selection');
      assert.ok(body.input.some(s=>s.type==='user_input'&&s.content?.[0]?.text.includes('groundedResearch')));
      return Response.json({status:'requires_action',steps:[{type:'thought',signature:'synthetic-opaque-signature'},call('r'+selection,'route_itinerary',{
        placeIds:f.places.map(p=>p.id),requiredPlaceIds:mode==='required_unreachable'?[f.places[0].id]:[]})]});
    }
    if(u.hostname==='overpass-api.de'){
      const query=new URLSearchParams(init.body).get('data');
      const elements=query.includes('->.pois')&&mode!=='data_gap'?f.elements:f.places.map(p=>({type:'node',id:Number(p.id.split(':').at(-1)),lat:p.coordinate.latitude,lon:p.coordinate.longitude,
        version:1,timestamp:new Date().toISOString(),tags:{name:p.name,tourism:'viewpoint',wikimedia_commons:'File:Fixture.jpg'}}));
      return Response.json({osm3s:{timestamp_osm_base:new Date().toISOString()},elements});
    }
    if(u.hostname==='graphhopper.com'){
      budget.reserveAttempt('graphhopper','route');routes++;stages.push('route');
      if(mode==='provider_error')return Response.json({message:'Synthetic outage'},{status:503});
      const body=JSON.parse(init.body);
      assert.equal(body.algorithm,undefined);
      assert.equal(body.way_point_max_distance,0);
      if (mode==='standard_profile' && routes>1) {
        assert.equal(body['ch.disable'],undefined);
        assert.equal(body.custom_model,undefined);
      } else {
        assert.equal(body['ch.disable'],true);
        assert.ok(body.custom_model.priority.some(rule=>rule.if.includes('FOOTWAY')));
        if (mode==='standard_profile') return Response.json({message:'custom_model is not available for this package'},{status:403});
      }
      return Response.json(f.response(body.points.map(([longitude,latitude])=>({latitude,longitude}))));
    }
    if(u.hostname==='commons.wikimedia.org'){
      commons++;stages.push('media');return Response.json({query:{pages:mode==='no_photos'?[]:[{title:'File:Fixture.jpg',imageinfo:[{thumburl:photoURL,mime:'image/jpeg',extmetadata:{LicenseShortName:{value:'CC BY 4.0'},LicenseUrl:{value:'https://creativecommons.org/licenses/by/4.0/'},Artist:{value:'Synthetic photographer'}}}]}]}});
    }
    if(u.hostname==='upload.wikimedia.org'){assert.equal(init.method,'HEAD');return new Response(null,{status:200,headers:{'content-type':'image/jpeg'}});}
    assert.fail('Unexpected external fixture request '+u.hostname);
  };
  const deps=createDynamicDependencies({env,callBudget:budget,fetchImpl:fixtureFetch,provider:createGraphHopperProvider({env,fetchImpl:fixtureFetch}),webResearchEnabled:true,
    publicFetchImpl:async()=>new Response(`<html><main><p>${text}</p></main></html>`,{headers:{'content-type':'text/html'}})});
  if(mode==='known_closure'){
    const source={id:'synthetic-park',name:'Synthetic official park',url:'https://park.example.org/closures',authority:'official'};
    deps.conditions=async({area})=>{
      const now=Date.now(),stamp=new Date(now).toISOString(),{latitude:a,longitude:b}=f.request.anchor;
      return {area,checkedAt:stamp,sources:[{...source,state:'checked'}],notices:[validateNotice({id:'synthetic-closure',eventId:'synthetic-closure',title:'Synthetic path closure',kind:'closure',status:'active',areaLabel:'Synthetic area',
        publishedAt:stamp,retrievedAt:stamp,validFrom:new Date(now-1000).toISOString(),validUntil:new Date(now+3600000).toISOString(),restrictionArea:true,
        geometry:{type:'Polygon',coordinates:[[[b-0.01,a-0.01],[b+0.05,a-0.01],[b+0.05,a+0.05],[b-0.01,a+0.05],[b-0.01,a-0.01]]]},action:'Avoid closed paths.'},source)]};
    };
  }
  const token=randomBytes(32).toString('base64url'),session=createOwnerPhoneTestSession({token,expiresAt:Date.now()+60000,env});
  const server=createOwnerPhoneTestServer({env,session,fetchImpl:fixtureFetch,dynamicResearchDependencies:deps,logger:{info:v=>logs.push(v)}});
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  t.after(async()=>{server.closeAllConnections();await new Promise(resolve=>server.close(resolve));});
  const post=(path,body,authorized=true)=>fetch(`http://127.0.0.1:${server.address().port}${path}`,{method:'POST',headers:{'content-type':'application/json',...(authorized?{authorization:`TrailMindRouteSession ${token}`} :{}),'x-trailmind-request-id':randomUUID()},body:JSON.stringify(body)});
  const invalid=await post('/api/parse-intent',{prompt,locale:'en',userLocationHint:null},false);assert.equal(invalid.status,401);assert.equal(stages.length,0);
  const intentResponse=await post('/api/parse-intent',{prompt,locale:'en',userLocationHint:null});assert.equal(intentResponse.status,200);assert.equal((await intentResponse.json()).parserSource,'remoteAI');
  const body={schemaVersion:3,parserSource:'remoteAI',researchMode:'web_and_map',locationName:'Synthetic start',prompt,anchor:f.request.anchor,end:null,locale:'en',
    intent:f.request.intent,preferences:{desiredFeatures:['viewpoint'],avoidFeatures:[],targetDurationMinutes:null,distanceOrigin:'prompt',preferenceOrigin:'prompt'},
    constraints:{maximumDistanceKm:mode==='hard_distance'?4:null,maximumDurationMinutes:null,maximumElevationGainMeters:null,hardAvoidances:[]}};
  const response=await post('/api/llm-plan-route',body),payload=await response.json();
  if(['required_unreachable','hard_distance','provider_error','data_gap','known_closure'].includes(mode)){
    assert.notEqual(response.status,200);assert.ok(payload.error.code);assert.equal(reviews,0);assert.equal(commons,0);assert.ok(routes<=3);
    assert.equal(payload.error.code,mode==='provider_error'?'routing_unavailable':'research_no_acceptable_route');
    assert.equal(selection,1);assert.equal(routes,mode==='hard_distance'?0:1);
    if(mode==='known_closure')assert.equal(logs.at(-1).diagnosticRouteReason,'active_official_restriction');
    if(mode==='hard_distance')assert.equal(logs.at(-1).diagnosticRouteReason,'hard_constraint_exceeded');
    if(mode==='data_gap')assert.equal(logs.at(-1).diagnosticRouteReason,'excessive_backtracking');
    t.diagnostic(JSON.stringify({kind:'synthetic_failure_contract',mode,code:payload.error.code,selection,routes,completion:logs.at(-1)}));return;
  }
  assert.equal(response.status,200,JSON.stringify({payload,stages,logs,budget:budget.snapshot()}));assert.equal(selection,1);assert.equal(routes,['optional_unreachable','standard_profile'].includes(mode)?2:1);assert.equal(reviews,1);
  assert.equal(payload.route.places.length,1);assert.equal(payload.route.places[0].id,f.places.at(-1).id);assert.equal(payload.route.metrics.backtrackingRatio<=0.45,true);
  assert.equal(payload.route.circuitEvidence.shapingTargets.length,2);assert.equal(payload.route.places[0].access.routingTargets,undefined);
  assert.equal(payload.route.qualityReview.decision,'partial');assert.ok(stages.indexOf('conditions')<stages.indexOf('quality'));
  const checks=await checkAcceptancePhotos(payload,{fetchImpl:fixtureFetch});
  // Duration is an injected acceptance input, never a real latency claim.
  assert.equal(routeAcceptanceEvidence(payload,{intent:{parserSource:'remoteAI'},planElapsedMs:1,photoChecks:checks}).pass,mode!=='no_photos');
  if(mode==='no_photos')assert.equal(payload.route.places[0].photo,null);
  else {assert.equal(payload.route.places[0].photo.credit,'Synthetic photographer');assert.equal(payload.route.places[0].photo.licenseURL,'https://creativecommons.org/licenses/by/4.0/');}
  assert.ok(budget.snapshot().used.google<=10);assert.ok(budget.snapshot().used.graphhopper<=4);
});
