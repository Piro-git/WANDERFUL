import test from 'node:test';
import assert from 'node:assert/strict';
import {replayCoverage} from '../evaluation/routeQualityBench/coverageFixture.js';
import {routeApproach} from '../src/dynamicResearch/wishCoverage.js';
import {WATERFALL_APPROACH_MAX_METERS,waterfallApproachOffset,waterfallApproachText} from '../src/dynamicResearch/waterfallApproach.js';

const outcomes=new Map((await replayCoverage()).map(row=>[row.id,row]));

test('worldwide replay retains the Harz control and routes sourced stops in the expected fixtures',()=>{
  assert.equal(outcomes.size,22);
  assert.equal([...outcomes.values()].filter(row=>row.route==='accepted').length,14);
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
  assert.deepEqual(outcomes.get('kyoto-hike').wishes,['viewpoint=on_route:-']);
  assert.equal(outcomes.get('kyoto-hike').review,'quality_model/complete');
});

test('Stubai still routes mapped waterfalls when staged URL readback is invalid',()=>{
  const row=outcomes.get('stubai-waterfalls');
  assert.equal(row.route,'accepted');
  assert.equal(row.webResearch,'unavailable');
  assert.deepEqual(row.routeAttempts,['accepted']);
  assert.deepEqual(row.wishes,['waterfall=on_route:-']);
  assert.ok(row.stops.every(kind=>kind==='waterfall'));
});

test('Yosemite recovers with other mapped stops or explains why the waterfall loop could not be checked',()=>{
  const recovered=outcomes.get('yosemite-unreachable-falls');
  const rejected=outcomes.get('yosemite-unreachable-falls-no-alternatives');
  for(const row of [recovered,rejected]) {
    const {waypointFailures,backtrackingEvidence,targetEvidence}=row.routingEvidence;
    assert.deepEqual(waypointFailures.map(f=>Math.round(f.distanceMeters)),[234,835]);
    assert.ok(waypointFailures.every(f=>f.thresholdMeters===100&&f.role==='stop'));
    assert.ok(backtrackingEvidence.ratio>=0.78&&backtrackingEvidence.ratio<=0.90);
    assert.equal(backtrackingEvidence.threshold,0.45);
    assert.equal(targetEvidence.kind,'poi_entity_coordinate');
  }
  assert.equal(recovered.route,'accepted');
  assert.deepEqual(recovered.routeAttempts,['waypoint_snap_exceeded','accepted']);
  assert.equal(recovered.webResearch,'initial_search_with_verified_reads');
  assert.ok(recovered.stops.length>=2&&recovered.stops.every(kind=>kind==='viewpoint'));
  assert.deepEqual(recovered.wishes,['waterfall=not_on_route:routing_failed']);
  assert.equal(rejected.route,'rejected');
  assert.deepEqual(rejected.routeAttempts,['waypoint_snap_exceeded']);
  assert.equal(rejected.failure,'route_stops_unreachable');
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

test('Yosemite uses the mapped trail junction near the waterfall and leaves the wish open',()=>{
  const row=outcomes.get('yosemite-waterfall-approach');
  assert.equal(row.route,'accepted');
  assert.deepEqual(row.routeAttempts,['waypoint_snap_exceeded','accepted']);
  assert.deepEqual(row.routingEvidence.waypointFailures.map(f=>Math.round(f.distanceMeters)),[234,835]);
  assert.equal(row.routingEvidence.targetEvidence.kind,'poi_entity_coordinate');
  assert.deepEqual(row.wishes,['waterfall=not_on_route:routing_failed']);
  assert.equal(row.review,'quality_model/partial');
  const [point]=row.stopPlaces;
  assert.equal(point.id,'osm:node:100');
  assert.equal(point.source.url,'https://www.openstreetmap.org/node/100');
  assert.equal(point.category,'named_place');
  assert.deepEqual(row.shapingTargets,['osm:node:103']);
  assert.match(point.name,/mapped trail junction/i);
  const [visit]=row.stopVisits;
  assert.equal(visit.targetKind,'waterfall_approach');
  assert.equal(visit.placeId,point.id);
  assert.equal(visit.poiVisitConfirmed,false);
  assert.deepEqual(visit.targetCoordinate,point.coordinate);
  const [wish]=row.wishCoverage.items;
  assert.equal(wish.place.id,'wikidata:Q10');
  assert.equal(wish.place.role,'candidate');
  assert.deepEqual(wish.approach,{reason:'nearest_reachable_point',placeId:point.id,straightLineOffsetMeters:234});
  assert.ok(row.limitations.some(line=>/234 m.*Fixture entity waterfall 1.*waterfall itself is not on the route/.test(line)));
});

test('a repair for a second wish remeasures the circuit and preserves the waterfall approach',()=>{
  const row=outcomes.get('yosemite-waterfall-approach-with-viewpoint');
  assert.equal(row.route,'accepted');
  assert.deepEqual(row.routeAttempts,['waypoint_snap_exceeded','accepted','accepted']);
  assert.deepEqual(row.wishes,['waterfall=not_on_route:routing_failed','viewpoint=on_route:-']);
  assert.equal(row.wishCoverage.items[0].approach.straightLineOffsetMeters,234);
  assert.deepEqual(row.stops.sort(),['named_place','viewpoint']);
  assert.ok(row.stopVisits.some(visit=>visit.targetKind==='waterfall_approach'&&visit.poiVisitConfirmed===false));
});

test('Yosemite rejects a retraced approach and never substitutes a named required waterfall',()=>{
  const retraced=outcomes.get('yosemite-waterfall-approach-backtracking');
  assert.ok(retraced.routeAttempts.includes('excessive_backtracking'));
  assert.equal(retraced.route,'accepted');
  assert.ok(retraced.stops.every(kind=>kind==='viewpoint'));
  assert.ok(!retraced.wishCoverage.items[0].approach);
  const required=outcomes.get('yosemite-waterfall-required-stop');
  assert.equal(required.route,'rejected');
  assert.deepEqual(required.routeAttempts,['waypoint_snap_exceeded']);
  assert.equal(required.failure,'required_place_unreachable');
  const distant=outcomes.get('yosemite-waterfall-approach-out-of-range');
  assert.deepEqual(distant.routingEvidence.waypointFailures.map(f=>Math.round(f.distanceMeters)),[689,846]);
  assert.deepEqual(distant.routeAttempts,['waypoint_snap_exceeded']);
  assert.equal(distant.failure,'route_stops_unreachable');
});

test('waterfall approach applies the measured cap before rounding and localizes the limitation',()=>{
  const falls={latitude:0,longitude:0};
  const dueNorth=meters=>({latitude:meters/6_371_000*180/Math.PI,longitude:0});
  assert.equal(WATERFALL_APPROACH_MAX_METERS,600);
  assert.equal(waterfallApproachOffset(falls,dueNorth(99.9)),null);
  assert.ok(waterfallApproachOffset(falls,dueNorth(100.1))>100);
  assert.ok(waterfallApproachOffset(falls,dueNorth(599.9))<600);
  assert.equal(waterfallApproachOffset(falls,dueNorth(600.1)),null);
  assert.match(waterfallApproachText('de','Fixture Falls',234),/234 m Luftlinie von Fixture Falls.*Wasserfall selbst liegt nicht auf der Route/);
});

test('wish coverage measures the short route segment across the date line',()=>{
  const coordinates=[[179.999,0],[-179.999,0]];
  assert.ok(routeApproach(coordinates,{latitude:0,longitude:180}).distance<1);
  assert.ok(routeApproach(coordinates,{latitude:0,longitude:0}).distance>19_000_000);
});
