import test from 'node:test';
import assert from 'node:assert/strict';
import {planDynamicResearch,DYNAMIC_LIMITS} from '../src/dynamicResearch/planner.js';
import {reservedTimeForPhase} from '../src/dynamicResearch/planningTime.js';
import {createDynamicItineraryRouter} from '../src/dynamicResearch/routing.js';
import {safePrivateFailure,safePrivateProgress,createPrivatePlanningLogger} from '../src/ownerAccess/privatePlanningDiagnostics.js';
const degree=180/Math.PI/6371000,p=(x,y)=>({latitude:y*degree,longitude:x*degree});
const anchor=p(0,0),corners=[p(1000,0),p(1000,1000),p(0,1000)];
const places=corners.map((coordinate,i)=>({id:`osm:node:${i+1}`,name:`PRIVATE place ${i}`,coordinate,category:'viewpoint',source:{provider:'openstreetmap',url:`https://www.openstreetmap.org/node/${i+1}`}}));
const request={prompt:'PRIVATE route request',anchor,intent:{routeType:'loop',activityType:'hiking',targetDistanceKm:null,difficulty:null}};
const geo=points=>({type:'LineString',coordinates:points.map(p=>[p.longitude,p.latitude])});
const evidence={metricVersion:'reverse_arc_length_v2',ratio:1,threshold:0.45,totalLengthMeters:2000,repeatedLengthMeters:2000};
function fixtureResponse(points){const d=points.length===3?2000:4000,time=d*1000;return {provider:'graphhopper',paths:[{distance:d,time,ascend:123,descend:123,points:geo(points),instructions:[{text:'PRIVATE instruction',distance:d,time,interval:[0,points.length-1],sign:0}],details:{surface:[],road_class:[],hike_rating:[]}}],snapped_waypoints:geo(points)};}
const fc=(id,name,args)=>({type:'function_call',id,name,arguments:args});
async function correctedRun({terminal=false,late=false,corrupt=null}={}) {
 let turns=0,routes=0,time=0;const seen=[],diagnostics=[];
 const actualRouter=createDynamicItineraryRouter({provider:{route:async req=>fixtureResponse(req.points)}});
 const deps={search:async()=>{time+=20;return places;},interact:async history=>{
  time+=10;seen.push(structuredClone(history));turns++;
  return {steps:[turns===1?fc('s','search_places',{radiusMeters:5000,kinds:['viewpoint']}):fc('r'+turns,'route_itinerary',{placeIds:turns===2?[places[0].id]:places.map(p=>p.id)})]};
 },route:async input=>{routes++;time+=100;const result=await actualRouter(input);if(late)time=DYNAMIC_LIMITS.deadlineMs-reservedTimeForPhase('route',DYNAMIC_LIMITS.deadlineMs,{reviewPending:true,currentInformationPending:false})-500;return corrupt&&routes===1?{...result,backtrackingEvidence:corrupt}:result;},
 reviewPlan:async()=>{time+=40;return {decision:'complete',summary:'The measured circuit uses sourced places.',remainingWishes:[],evidenceIds:[]};}};
 let result,error;
 try{result=await planDynamicResearch(request,deps,{now:()=>time,limits:{...DYNAMIC_LIMITS,routes:terminal?1:2,deadlineMs:DYNAMIC_LIMITS.deadlineMs},onPrivateDiagnostic:value=>diagnostics.push(safePrivateProgress(value))});}catch(e){error=e;}
 return {result,error,routes,turns,seen,diagnostics};
}
test('actual validator/router feedback supports a meaningful two-attempt correction within unchanged budgets',async()=>{
 const run=await correctedRun();assert.equal(run.error,undefined);assert.equal(run.routes,2);assert.equal(run.turns,3);assert.equal(run.result.accepted,true);
 const row=run.seen[2].find(s=>s.type==='function_result'&&s.name==='route_itinerary'),feedback=JSON.parse(row.result[0].text);
 assert.equal(feedback.reasonCode,'excessive_backtracking');assert.equal(feedback.statistics,null);assert.ok(feedback.backtrackingEvidence.ratio>0.99);
 assert.equal(feedback.backtrackingEvidence.threshold,0.45);assert.match(feedback.revisionInstruction,/different spatial circuit/);assert.match(feedback.revisionInstruction,/Simply reversing/);
 assert.equal(feedback.remainingRouteAttempts,1);assert.ok(!JSON.stringify(feedback.backtrackingEvidence).includes('123'));
 assert.ok(!JSON.stringify(run.result).includes('diagnosticRouteAttempts'));assert.ok(!JSON.stringify(run.result).includes('reverse_arc_length_v2'));
 const d=run.diagnostics[0];assert.equal(d.diagnosticRouteAttempts.length,2);assert.equal(d.diagnosticRouteAttempts[0].reasonCode,'excessive_backtracking');assert.equal(d.diagnosticRouteAttempts[1].accepted,true);
 assert.equal(d.diagnosticPhaseDurations.route,200);assert.equal(d.diagnosticPhaseDurations.model,30);assert.equal(d.diagnosticPhaseDurations.search,20);assert.equal(d.diagnosticPhaseDurations.quality,40);
 const rows=[];createPrivatePlanningLogger({info:row=>rows.push(row)}).info({event:'llm_first_planning_completed',...d});assert.deepEqual(rows[0],{event:'llm_first_planning_completed',...d});assert.ok(!JSON.stringify(rows).includes('PRIVATE'));
});
test('terminal failure retains first attempt and public failure semantics; late revision spends no second route',async()=>{
 for(const options of [{terminal:true},{late:true}]) {
  const run=await correctedRun(options);assert.equal(run.error.code,'research_no_acceptable_route');assert.equal(run.routes,1);
  const d=safePrivateFailure(run.error);assert.equal(d.diagnosticRouteAttempts.length,1);assert.equal(d.diagnosticRouteAttempts[0].reasonCode,'excessive_backtracking');
  assert.equal(d.diagnosticRevisionBlockedBy,options.late?'deadline_insufficient':'routes_exhausted');
 }
});
test('untrusted mismatched/invalid metric fields never reach model feedback or private evidence',async()=>{
 for(const corrupt of [{...evidence,ratio:Infinity},{...evidence,threshold:0.35},{...evidence,ratio:0.2,repeatedLengthMeters:400},{...evidence,metricVersion:'PRIVATE'}]) {
  const run=await correctedRun({corrupt});const feedback=JSON.parse(run.seen[2].find(s=>s.type==='function_result'&&s.name==='route_itinerary').result[0].text);
  assert.equal(feedback.backtrackingEvidence,undefined);assert.equal(run.diagnostics[0].diagnosticRouteAttempts[0].backtrackingEvidence,undefined);
 }
});
test('both diagnostic boundaries strip unknown reason, coordinates, arbitrary phases, invalid numbers and excess rows',()=>{
 const row={attempt:1,accepted:false,reasonCode:'excessive_backtracking',durationMs:50,backtrackingEvidence:{...evidence,secret:'PRIVATE',coordinates:anchor},secret:'PRIVATE'};
 const d=safePrivateProgress({privatePlannerAttempts:[row,{...row,attempt:6},{...row,attempt:2,reasonCode:'PRIVATE',durationMs:Infinity}],privatePlannerPhaseDurations:{route:50,model:NaN,search:-1,PRIVATE:9}});
 assert.deepEqual(d,{diagnosticRouteAttempts:[{attempt:1,accepted:false,reasonCode:'excessive_backtracking',durationMs:50,backtrackingEvidence:evidence}],diagnosticPhaseDurations:{route:50}});
 const rows=[];const logger=createPrivatePlanningLogger({info:v=>rows.push(v)});logger.info({event:'llm_first_planning_completed',...d,diagnosticRouteAttempts:[row],diagnosticPhaseDurations:{route:50,PRIVATE:7}});
 assert.ok(!JSON.stringify(rows).includes('PRIVATE'));assert.equal(rows[0].diagnosticRouteAttempts[0].backtrackingEvidence.coordinates,undefined);
 assert.equal(safePrivateProgress({privatePlannerAttempts:Array(6).fill(row)}).diagnosticRouteAttempts,undefined);
});
test('geometry rejection forwards no unchecked elevation or provider distance statistics',async()=>{
 const router=createDynamicItineraryRouter({provider:{route:async req=>{const result=fixtureResponse(req.points);result.paths[0].distance=2500;result.paths[0].instructions[0].distance=2500;result.paths[0].ascend=999;return result;}}});
 const result=await router({request,places:[places[0]]});assert.equal(result.reasonCode,'excessive_backtracking');assert.equal(result.statistics,undefined);assert.ok(Math.abs(result.backtrackingEvidence.totalLengthMeters-2000)<1e-6);
 assert.equal(result.backtrackingEvidence.elevationGainMeters,undefined);assert.equal(result.backtrackingEvidence.distanceMeters,undefined);
});
test('provider failure still records the attempted route without raw error text',async()=>{
 let turns=0;const deps={search:async()=>places,interact:async()=>({steps:[++turns===1?fc('s','search_places',{radiusMeters:5000,kinds:['viewpoint']}):fc('r','route_itinerary',{placeIds:[places[0].id]})]}),route:async()=>{throw new Error('PRIVATE provider body');}};
 await assert.rejects(planDynamicResearch(request,deps),error=>{const d=safePrivateFailure(error);assert.equal(d.diagnosticRouteAttempts[0].reasonCode,'routing_failure');assert.ok(!JSON.stringify(d).includes('PRIVATE'));return true;});
});
