import test from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {assertDynamicResearchBudget, dynamicResearchConcurrencyCeiling, dynamicResearchCostCeiling, MAXIMUM_DAILY_DYNAMIC_RESEARCH_REQUESTS} from '../src/operations/dynamicResearchBudget.js';
import {createRouteSessionAuthorizer, createIntentSessionAuthorizer} from '../src/appAttest/routeSessionAuthorizer.js';

const start = Date.parse('2026-09-09T12:00:00.000Z');
const settings = () => ({
  NODE_ENV:'production', DYNAMIC_RESEARCH_ENABLED:'true',
  DYNAMIC_RESEARCH_BUDGET_APPROVAL_ID:'release-wave-20260915',
  DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT:'1',
  ROUTE_GLOBAL_MAX_COST:'12', APP_ATTEST_INSTALLATION_MAX_COST:'12',
  ROUTE_GLOBAL_WINDOW_SECONDS:'86400', APP_ATTEST_INSTALLATION_WINDOW_SECONDS:'86400',
  ROUTE_PROVIDER_ENABLED:'true', INTENT_PROVIDER_ENABLED:'true'
});
const request = () => ({headers:{authorization:`TrailMindRouteSession ${Buffer.alloc(32,1).toString('base64url')}`,'x-trailmind-request-id':randomUUID()},cost:12});

test('durable release budget requires an explicit daily cap backed by cost windows', () => {
  assert.doesNotThrow(()=>assertDynamicResearchBudget(settings()));
  for (const changes of [
    {DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT:undefined},
    {DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT:String(MAXIMUM_DAILY_DYNAMIC_RESEARCH_REQUESTS+1)},
    {DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT:'0'},
    {DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT:'1.5'},
    {DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT:''},
    {ROUTE_GLOBAL_MAX_COST:'13'},
    {APP_ATTEST_INSTALLATION_MAX_COST:'24'},
    {ROUTE_GLOBAL_WINDOW_SECONDS:'3600'}
  ]) assert.throws(()=>assertDynamicResearchBudget({...settings(),...changes}));
  assert.doesNotThrow(()=>assertDynamicResearchBudget({DYNAMIC_RESEARCH_ENABLED:'false'}));
});

test('the daily request limit is an operator choice up to a hard bound; cost keys must stay within it',()=>{
  assert.equal(MAXIMUM_DAILY_DYNAMIC_RESEARCH_REQUESTS,5000);
  // Former production ceiling still validates exactly as before.
  const ten={DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT:'10',ROUTE_GLOBAL_MAX_COST:'120',APP_ATTEST_INSTALLATION_MAX_COST:'120'};
  assert.doesNotThrow(()=>assertDynamicResearchBudget({...settings(),...ten}));
  assert.throws(()=>assertDynamicResearchBudget({...settings(),...ten,ROUTE_GLOBAL_MAX_COST:'132'}));
  // 200 and 1000 plans a day, and the hard maximum.
  for (const [limit,cost] of [[200,2400],[1000,12000],[5000,60000]]) {
    const env={...settings(),DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT:String(limit),ROUTE_GLOBAL_MAX_COST:String(cost),APP_ATTEST_INSTALLATION_MAX_COST:'120'};
    assert.doesNotThrow(()=>assertDynamicResearchBudget(env));
    assert.equal(assertDynamicResearchBudget(env).dailyRequestLimit,limit);
    assert.throws(()=>assertDynamicResearchBudget({...env,ROUTE_GLOBAL_MAX_COST:String(cost+12)}));
    assert.throws(()=>assertDynamicResearchBudget({...env,ROUTE_GLOBAL_MAX_COST:String(cost-1)}));
  }
});

test('cost and concurrency ceilings keep their former values unless the operator raises them',()=>{
  for (const limit of ['1','2','10']) assert.equal(dynamicResearchCostCeiling({DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT:limit}),120);
  assert.equal(dynamicResearchCostCeiling({DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT:'200'}),2400);
  assert.equal(dynamicResearchCostCeiling({DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT:'5000'}),60000);
  for (const value of [undefined,'0','5001','abc','']) assert.throws(()=>dynamicResearchCostCeiling({DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT:value}));
  assert.equal(dynamicResearchConcurrencyCeiling({}),2);
  assert.equal(dynamicResearchConcurrencyCeiling({DYNAMIC_RESEARCH_CONCURRENCY_CEILING:'4'}),4);
  assert.equal(dynamicResearchConcurrencyCeiling({DYNAMIC_RESEARCH_CONCURRENCY_CEILING:'20'}),20);
  for (const value of ['0','21','2.5','many']) assert.throws(()=>dynamicResearchConcurrencyCeiling({DYNAMIC_RESEARCH_CONCURRENCY_CEILING:value}));
  // Empty means unset, like the other optional integers.
  assert.equal(dynamicResearchConcurrencyCeiling({DYNAMIC_RESEARCH_CONCURRENCY_CEILING:''}),2);
});

for (const [scope, factory, leaseMs] of [['route',createRouteSessionAuthorizer,180000],['intent',createIntentSessionAuthorizer,60000]]) {
  test(`${scope}: a running process rejects expiry before repository/provider admission`,async()=>{
    let now = start;
    let consumed = 0;
    let released = 0;
    const repository = {isDurable:true,async consumeRouteAccess(){consumed++;return {installationId:'fixture',leaseId:'fixture',remainingCost:0};},async releaseRouteLease(){released++;}};
    const authorizer=factory({env:settings(),repository,now:()=>now});
    const access=await authorizer.authorize(request());
    assert.equal(consumed,1);
    now = start+3600000-leaseMs;
    const renewed=await authorizer.authorize(request());
    await renewed.release();
    now = start+86400000;
    const restarted=factory({env:settings(),repository,now:()=>now});
    const afterDay=await restarted.authorize(request());
    await afterDay.release();
    assert.equal(consumed,3);
    await access.release();
    assert.equal(released,3);
  });
}
