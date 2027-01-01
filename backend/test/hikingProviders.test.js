import test from 'node:test';
import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {compareCase, hikingCases, measureRoute, providers, requestFor} from '../evaluation/engineBench/hikingProviders.js';

const line = [[10,53], [10,53.001], [10,53.004]];
const points = line.map(([longitude,latitude]) => ({latitude,longitude}));
const example = {id: 'fixture', anchor: points[0], end: points[2],
  routeType: 'pointToPoint', stops: [{id: 'middle', coordinate: points[1]}]};
function fixtures() {
  const geoLeg = surface => ({steps: [{from_index: 0, to_index: 1, surface}]});
  return {
    graphhopper: {paths: [{distance: 445, points: {coordinates: line}, snapped_waypoints: {coordinates: line},
      details: {surface: [[0,1,'asphalt'],[1,2,'ground']]}}]},
    geoapify: {features: [{geometry: {type: 'MultiLineString', coordinates: [line.slice(0,2), line.slice(1)]},
      properties: {distance: 445, legs: [geoLeg('paved_smooth'), geoLeg('dirt')]}}]},
    openrouteservice: {features: [{geometry: {type: 'LineString', coordinates: line},
      properties: {summary: {distance: 445}, way_points: [0,1,2], extras: {surface: {values: [[0,1,3],[1,2,12]]}}}}]}
  };
}

test('same ordered stops, correct coordinate convention and hiking profile for each provider', () => {
  const gh = JSON.parse(requestFor('graphhopper',points,'fixture').init.body);
  assert.deepEqual(gh.points,line);
  assert.equal(gh.profile,'foot');
  const geo = requestFor('geoapify',points,'fixture').url.searchParams;
  assert.equal(geo.get('waypoints'),'53,10|53.001,10|53.004,10');
  assert.equal(geo.get('mode'),'hike');
  const ors = requestFor('openrouteservice',points,'fixture');
  assert.equal(ors.url.href,'https://api.heigit.org/openrouteservice/v2/directions/foot-hiking/geojson');
  assert.deepEqual(JSON.parse(ors.init.body).coordinates,line);
  assert.equal(ors.init.headers.Authorization,'fixture');
});

test('surface fractions weight meters, including subsequent Geoapify legs', () => {
  for (const [provider,data] of Object.entries(fixtures())) {
    assert.deepEqual(measureRoute(provider,data,points), {
      state: 'measured', distanceMeters: 445, waypointOffsetsMeters: [0,0,0], lineOffsetsMeters: [0,0,0],
      pavedShare: 0.25, unpavedShare: 0.75, unknownShare: 0, backtrackingShare: 0
    });
  }
});

test('surface gaps and unsupported values stay unknown, distant stops are disclosed', () => {
  const data = fixtures().openrouteservice;
  data.features[0].properties.extras.surface.values = [[1,2,0]];
  const result = measureRoute('openrouteservice',data,[points[0],points[2],points[2]]);
  assert.equal(result.unknownShare,1);
  assert.equal(result.state,'waypoint_too_far');
  assert.ok(result.waypointOffsetsMeters[1] > 100);
});

test('rejects missing stops, reversed indexes, disconnected geometry and overlapping details', () => {
  const f = fixtures();
  f.geoapify.features[0].geometry.coordinates[1][0] = [11,54];
  f.openrouteservice.features[0].properties.way_points = [0,2,1];
  f.graphhopper.paths[0].snapped_waypoints.coordinates = line.slice(0,2);
  for (const [name,data] of Object.entries(f)) assert.throws(() => measureRoute(name,data,points));
  const other = fixtures().graphhopper;
  other.paths[0].details.surface.push([0,2,'dirt']);
  assert.throws(() => measureRoute('graphhopper',other,points));
});

test('no fetch without key, one request, no redirect or sensitive diagnostics', async () => {
  for (const name of Object.keys(providers)) {
    let calls = 0;
    const fetchImpl = async (url,init) => {
      calls++;
      assert.equal(init.redirect,'error');
      return new Response('private fixture', {status:429});
    };
    assert.equal((await compareCase(example,name,'',fetchImpl)).state,'missing_key');
    assert.equal(calls,0);
    const result = await compareCase(example,name,'private fixture',fetchImpl);
    assert.deepEqual(result,{provider:name,case:'fixture',stops:['middle'],state:'provider_error',status:429});
    assert.equal(calls,1);
    const failed = await compareCase(example,name,'private fixture',async () => { throw Error('private fixture'); });
    assert.equal(failed.state,'request_failed');
    assert.ok(!JSON.stringify(failed).includes('private'));
    const ok = await compareCase(example,name,'fixture',async () => Response.json(fixtures()[name]));
    assert.equal(ok.state,'measured');
  }
});

test('closed cases cover the Tiergarten and the Brocken, offline by default', () => {
  const cases = hikingCases();
  assert.equal(new Set(cases.map(c => c.id)).size,cases.length);
  assert.deepEqual(cases[0].stops.map(s=>s.name),['Ilsefälle','Brocken']);
  const result = spawnSync(process.execPath,['scripts/compare-hiking-providers.js'],{
    cwd:new URL('../',import.meta.url),encoding:'utf8',env:{}
  });
  assert.equal(result.status,0);
  const rows = result.stdout.trim().split('\n').map(l=>JSON.parse(l));
  assert.equal(rows.length,6);
  assert.ok(rows.every(r=>r.state==='dry_run'));
});

test('a provider snap alone cannot prove a waypoint was visited', () => {
  const data = fixtures().graphhopper;
  data.paths[0].points.coordinates = [line[0], [10.01,53.001], line[2]];
  const result = measureRoute('graphhopper',data,points);
  assert.equal(result.state,'waypoint_too_far');
  assert.equal(result.waypointOffsetsMeters[1],0);
  assert.ok(result.lineOffsetsMeters[1] > 100);
});
