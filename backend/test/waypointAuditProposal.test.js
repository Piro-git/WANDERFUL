import test from 'node:test';
import assert from 'node:assert/strict';
import {waypointAuditActivationSQL,WAYPOINT_AUDIT_GRANT_EXPIRES_AT} from '../src/ownerAccess/waypointAuditActivation.js';
import {ROUTE_ACCEPTANCE_INPUT_SHA256} from '../src/ownerAccess/routeAcceptanceRequest.js';
import {runReviewedRouteAcceptance} from '../scripts/runReviewedRouteAcceptance.js';
import {createPlanningCallBudget} from '../src/dynamicResearch/callBudget.js';
test('replacement activation binds only the unused phase to20:30Berlin and never updates older grants',()=>{
 const p={approvalSHA256:'a'.repeat(64),backendTree:'b'.repeat(40),inputSHA256:ROUTE_ACCEPTANCE_INPUT_SHA256,keyId:'K'.repeat(43),origin:'https://backend-zeta-amber-69.vercel.app'};
 assert.equal(WAYPOINT_AUDIT_GRANT_EXPIRES_AT,'2026-10-14T18:30:00.000Z');const sql=waypointAuditActivationSQL(p);assert.ok(!sql.includes('UPDATE'));assert.match(sql,/VALUES\('waypoint_audit'/);assert.match(sql,/2026-10-14T18:30:00.000Z/);assert.match(sql,/interval '9 minutes'/);
 for(const k of Object.keys(p))assert.throws(()=>waypointAuditActivationSQL({...p,[k]:"'; DROP TABLE x;--"}));
});
test('full worker refuses short window before DB or provider IO',async()=>{
 const env={WANDERFUL_ROUTE_ACCEPTANCE:'approved_waypoint_audit_once',VERCEL_ENV:'production',OWNER_ACCESS_ENABLED:'false',OWNER_ACCESS_SUPPLEMENT_ENABLED:'false',OWNER_ACCESS_FOLLOWUP_ENABLED:'false',GOOGLE_MODEL:'gemini-3.8-flash',GOOGLE_API_KEY:'synthetic',GRAPHHOPPER_API_KEY:'synthetic',WANDERFUL_ACCEPTANCE_INPUT_SHA256:ROUTE_ACCEPTANCE_INPUT_SHA256,WANDERFUL_ACCEPTANCE_EXPIRES_AT:new Date(Date.now()+269000).toISOString()};
 await assert.rejects(()=>runReviewedRouteAcceptance({env,Pool:class{constructor(){assert.fail('DB opened');}},fetchImpl:()=>assert.fail('provider called')}),{code:'acceptance_unavailable'});
});
test('12Google covers all bounded stages, including sequential names and one quality correction',async()=>{
 const b=createPlanningCallBudget({google:12,graphhopper:3,selection:4});b.reserveAttempt('google','intent');b.reserveAttempt('graphhopper','geocode');
 await b.run('initialResearch',()=>{b.reserveAttempt('google','search');b.reserveAttempt('google','read');});
 await b.run('selection',()=>{for(let n=0;n<3;n++)b.reserveAttempt('google','itinerary');});b.reserveAttempt('graphhopper','route');
 await b.run('currentInformation',()=>{b.reserveAttempt('google','search');b.reserveAttempt('google','read');b.reserveAttempt('google','conditions');});
 await b.run('quality',()=>b.reserveAttempt('google','quality'));assert.equal(b.canCorrect({currentInformationPending:false}),true);
 await b.run('selection',()=>b.reserveAttempt('google','itinerary'));b.reserveAttempt('graphhopper','route');await b.run('quality',()=>b.reserveAttempt('google','quality'));
 assert.equal(b.snapshot().used.google,12);assert.equal(b.snapshot().used.graphhopper,3);assert.equal(b.canCorrect({currentInformationPending:false}),false);
 await assert.rejects(()=>b.run('quality',()=>b.reserveAttempt('google','quality')));
});
