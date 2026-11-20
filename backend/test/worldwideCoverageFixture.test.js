import test from 'node:test';
import assert from 'node:assert/strict';
import {replayCoverage} from '../evaluation/routeQualityBench/coverageFixture.js';
import {routeApproach} from '../src/dynamicResearch/wishCoverage.js';

const outcomes=new Map((await replayCoverage()).map(row=>[row.id,row]));

test('worldwide replay retains the Harz control and routes sourced stops in the expected fixtures',()=>{
  assert.equal(outcomes.size,15);
  assert.equal([...outcomes.values()].filter(row=>row.route==='accepted').length,10);
  const harz=outcomes.get('harz-ilsenburg');
  assert.deepEqual(harz.sources,['fixture.supabase.co']);
  assert.equal(harz.photo,'licensed');
  assert.equal(harz.streetShare,0);
  for(const id of ['stubai-waterfalls','yosemite-valley','cape-peninsula']) {
    const row=outcomes.get(id);
    assert.ok(row.sources.includes('overpass-api.de'),id);
    assert.ok(!row.sources.includes('fixture.supabase.co'),id);
    assert.equal(row.route,'accepted',id);
    assert.equal(row.photo,'missing',id);
    assert.equal(row.review,'quality_model/complete',id);
  }
  assert.equal(outcomes.get('kyoto-hike').geocode,'resolved');
});

test('coverage replay distinguishes unavailable sources, a checked miss and unusable geometry',()=>{
  const lisbon=outcomes.get('lisbon-river-bike');
  assert.deepEqual(lisbon.wishes,['viewpoint=on_route:-','waterfall=not_checked:source_unavailable']);
  assert.equal(lisbon.review,'quality_model/partial');
  const rural=outcomes.get('aysen-rural');
  assert.deepEqual(rural.wishes,['waterfall=not_found:not_mapped_in_search_area']);
  assert.equal(rural.route,'accepted');
  assert.equal(rural.review,'quality_model/partial');
  assert.equal(outcomes.get('glen-nevis').review,'application/complete');
  for(const [id,reason] of [
    ['singapore-tropical','highlight_sources_unavailable'],['royal-national-park','loop_highlights_missing'],
    ['atacama-desert','route_point_not_found'],['banff-trailhead','route_anchor_not_reached']
  ])assert.equal(outcomes.get(id).failure,reason,id);
  assert.equal(outcomes.get('unknown-place').geocode,'no_results');
  assert.deepEqual(outcomes.get('unknown-place').sources,[]);
  assert.deepEqual(outcomes.get('unknown-place').routeAttempts,[]);
});

test('wish coverage measures the short route segment across the date line',()=>{
  const coordinates=[[179.999,0],[-179.999,0]];
  assert.ok(routeApproach(coordinates,{latitude:0,longitude:180}).distance<1);
  assert.ok(routeApproach(coordinates,{latitude:0,longitude:0}).distance>19_000_000);
});
