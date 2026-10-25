import test from 'node:test';
import assert from 'node:assert/strict';
import {createDynamicPlaceSearch,createNamedPlaceResolver,selfHostedPlaceSource} from '../src/dynamicResearch/places.js';

const source = {url: 'https://fixture.supabase.co/', key: 'sb_publishable_fixture_key_0000'};
const anchor = {latitude: 51.8667, longitude: 10.6833};
const now = Date.parse('2026-10-25T12:00:00Z');
const payload = elements => ({version: 0.6, osm3s: {timestamp_osm_base: '2026-10-24T20:20:51Z'}, elements});
const viewpoint = {type: 'node', id: 911019100, version: 6, timestamp: '2020-11-12T12:42:20Z', lat: 51.8417948, lon: 10.6577728,
  tags: {name: 'Aussichtspunkt Paternosterklippe', tourism: 'viewpoint'}};

test('self-hosted source is configured only by a complete https URL and key', () => {
  assert.equal(selfHostedPlaceSource({}), null);
  assert.deepEqual(selfHostedPlaceSource({OSM_PLACES_SUPABASE_URL: 'https://fixture.supabase.co', OSM_PLACES_SUPABASE_KEY: source.key}), source);
  for (const env of [{OSM_PLACES_SUPABASE_URL: 'https://fixture.supabase.co'}, {OSM_PLACES_SUPABASE_KEY: source.key},
    {OSM_PLACES_SUPABASE_URL: 'http://fixture.supabase.co', OSM_PLACES_SUPABASE_KEY: source.key},
    {OSM_PLACES_SUPABASE_URL: 'https://fixture.supabase.co/rest', OSM_PLACES_SUPABASE_KEY: source.key}]) {
    assert.throws(() => selfHostedPlaceSource(env), {message: 'research_configuration_missing'});
  }
});

test('category search calls the Supabase RPC with numeric bounds and parses the Overpass-shaped answer', async () => {
  const calls = [];
  const fetchImpl = async (url, init) => {
    calls.push({url: String(url), init});
    return Response.json(payload([viewpoint]));
  };
  const search = createDynamicPlaceSearch({fetchImpl, userAgent: 'Fixture/1.0', now: () => now, selfHosted: source});
  const places = await search({anchor, radiusMeters: 6000, kinds: ['viewpoint', 'peak']});
  assert.equal(calls.length, 1);
  assert.equal(calls[0].url, 'https://fixture.supabase.co/rest/v1/rpc/osm_place_search');
  assert.equal(calls[0].init.headers.apikey, source.key);
  const body = JSON.parse(calls[0].init.body);
  assert.deepEqual(Object.keys(body).sort(), ['east', 'kinds', 'north', 'per_kind', 'south', 'west']);
  assert.deepEqual(body.kinds, ['viewpoint', 'peak']);
  assert.equal(body.per_kind, 40);
  assert.ok(body.south < anchor.latitude && body.north > anchor.latitude && body.west < anchor.longitude && body.east > anchor.longitude);
  assert.equal(places.length, 1);
  assert.equal(places[0].id, 'osm:node:911019100');
  assert.equal(places[0].category, 'viewpoint');
  assert.equal(places[0].source.snapshotAt, '2026-10-24T20:20:51.000Z');
});

test('named resolution sends only the exact name and still rejects stale snapshots', async () => {
  let body;
  const resolve = createNamedPlaceResolver({fetchImpl: async (_url, init) => { body = JSON.parse(init.body); return Response.json(payload([viewpoint])); },
    userAgent: 'Fixture/1.0', now: () => now, selfHosted: source});
  const result = await resolve({anchor, radiusMeters: 6000, name: 'Aussichtspunkt Paternosterklippe'});
  assert.equal(body.place_name, 'Aussichtspunkt Paternosterklippe');
  assert.equal(result.state, 'resolved');
  const stale = createDynamicPlaceSearch({fetchImpl: async () => Response.json({...payload([viewpoint]), osm3s: {timestamp_osm_base: '2026-10-01T00:00:00Z'}}),
    userAgent: 'Fixture/1.0', now: () => now, selfHosted: source});
  await assert.rejects(stale({anchor, radiusMeters: 6000, kinds: ['viewpoint']}), {code: 'invalid_place_evidence'});
});
