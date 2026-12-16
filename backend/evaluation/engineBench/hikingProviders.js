import {buildGraphHopperRequest} from '../../src/routing/graphHopperProvider.js';
import {distanceMeters, validCoordinate} from '../../src/dynamicResearch/places.js';
import {routeApproach} from '../../src/dynamicResearch/wishCoverage.js';
import {measureBacktracking} from '../../src/llmPlanning/backtrackingGeometry.js';
import {loadEngineCases} from './engineBench.js';

// Compare path selection between identical, ordered public waypoints. No planner,
// stop optimisation, alternative selection, production endpoint or device data.
export const providers = Object.freeze({
  graphhopper: 'GRAPHHOPPER_API_KEY',
  geoapify: 'GEOAPIFY_API_KEY',
  openrouteservice: 'OPENROUTESERVICE_API_KEY'
});

export function hikingCases() {
  const cases = ['cases.json', 'cases-world.json']
    .flatMap(file => loadEngineCases(new URL(file, import.meta.url)))
    .filter(c => c.activityType === 'hiking');
  const crossing = cases.find(c => c.id === 'harz-ilsenburg-to-schierke-via-ilsefaelle');
  const summit = cases.find(c => c.id === 'harz-schierke-brocken-18').stops[0];
  return [
    { ...crossing, id: 'harz-ilsefaelle-brocken', stops: [...crossing.stops, summit] },
    // © OpenStreetMap contributors. Public path nodes, not a suggested hike.
    { id: 'lueneburg-tiergarten', routeType: 'pointToPoint',
      anchor: {latitude: 53.216993, longitude: 10.4239798}, // 961407063
      stops: [{id: 'osm:node:862858607', coordinate: {latitude: 53.217189, longitude: 10.4265077}}],
      end: {latitude: 53.2172533, longitude: 10.427241} }, // 862858606
    ...cases
  ];
}

const lonLat = p => [p.longitude, p.latitude];
const point = ([longitude, latitude]) => ({longitude, latitude});
const requireValid = condition => { if (!condition) throw new Error('invalid_route'); };

export function requestFor(provider, points, key) {
  switch (provider) {
    case 'graphhopper':
      return buildGraphHopperRequest(
        {profile: 'foot', points, locale: 'en', includePathDetails: ['surface', 'road_class', 'hike_rating']},
        {baseUrl: 'https://graphhopper.com/api/1', apiKey: key}, {unsimplifiedGeometry: true});
    case 'geoapify': {
      const url = new URL('https://api.geoapify.com/v1/routing');
      url.search = new URLSearchParams({
        waypoints: points.map(p => [p.latitude, p.longitude].join(',')).join('|'),
        mode: 'hike', details: 'route_details,elevation', format: 'geojson', apiKey: key
      });
      return {url, init: {method: 'GET'}};
    }
    case 'openrouteservice':
      return {
        url: new URL('https://api.heigit.org/openrouteservice/v2/directions/foot-hiking/geojson'),
        init: {method: 'POST', headers: {Authorization: key, 'Content-Type': 'application/json'},
          body: JSON.stringify({coordinates: points.map(lonLat), elevation: true, instructions: false,
            extra_info: ['surface', 'waytype', 'traildifficulty']})}
      };
    default: throw new Error('invalid_provider');
  }
}

// Only count explicit surface evidence. A dirt track can be outside a forest.
// ORS IDs: giscience.github.io/openrouteservice/api-reference/endpoints/directions/extra-info/surface
const paved = new Set(['paved', 'paved_smooth', 'paved_rough', 'asphalt', 'concrete', 'paving_stones', 'cobblestone']);
const unpaved = new Set(['unpaved', 'compacted', 'gravel', 'fine_gravel', 'dirt', 'ground', 'grass', 'sand']);
const orsPaved = new Set([1, 3, 4, 14]);
const orsUnpaved = new Set([2, 8, 10, 11, 12, 17]);

function readRoute(provider, payload) {
  if (provider === 'graphhopper') {
    const path = payload.paths[0];
    return {line: path.points.coordinates, snaps: (path.snapped_waypoints ?? payload.snapped_waypoints).coordinates,
      meters: path.distance, surfaces: path.details?.surface};
  }
  const {geometry, properties} = payload.features[0];
  if (provider === 'openrouteservice') {
    requireValid(geometry.type === 'LineString');
    const line = geometry.coordinates;
    const indexes = properties.way_points;
    requireValid(indexes[0] === 0 && indexes.at(-1) === line.length - 1 &&
      indexes.every((n,i) => Number.isInteger(n) && (!i || n > indexes[i-1])));
    return {line, snaps: indexes.map(i => line[i]), meters: properties.summary.distance,
      surfaces: properties.extras?.surface?.values};
  }
  requireValid(provider === 'geoapify' && geometry.type === 'MultiLineString');
  const line = [], snaps = [], surfaces = [];
  requireValid(geometry.coordinates.length === properties.legs.length);
  for (const [i, leg] of geometry.coordinates.entries()) {
    requireValid(leg.length >= 2);
    const offset = Math.max(0, line.length - 1);
    if (i === 0) snaps.push(leg[0]);
    else requireValid(distanceMeters(point(line.at(-1)), point(leg[0])) < 1);
    line.push(...leg.slice(i ? 1 : 0));
    snaps.push(leg.at(-1));
    for (const step of properties.legs[i].steps ?? []) {
      const {from_index: a, to_index: b, surface} = step;
      requireValid(Number.isInteger(a) && Number.isInteger(b) && a >= 0 && b >= a && b < leg.length);
      if (b > a) surfaces.push([offset + a, offset + b, surface]);
    }
  }
  return {line, snaps, meters: properties.distance, surfaces};
}

export function measureRoute(provider, payload, points) {
  const {line, snaps, meters, surfaces} = readRoute(provider, payload);
  requireValid(Number.isFinite(meters) && meters > 0 && line.length >= 2 &&
    line.length <= 100000 && snaps.length === points.length);
  const coords = line.map(point);
  requireValid(coords.every(validCoordinate));
  const offsets = snaps.map((snap,i) => distanceMeters(points[i], point(snap)));
  const lengths = coords.slice(1).map((p,i) => distanceMeters(coords[i],p));
  const total = lengths.reduce((a,b) => a+b, 0);
  requireValid(total > 0);
  // Test proximity to the actual line too. A reported snap is not evidence
  // that the returned route passed a highlight.
  const approach = points.map((p,i) => {
    if (i === 0) return distanceMeters(p, coords[0]);
    if (i === points.length - 1) return distanceMeters(p, coords.at(-1));
    return routeApproach(line, p).distance;
  });
  const pavedValues = provider === 'openrouteservice' ? orsPaved : paved;
  const unpavedValues = provider === 'openrouteservice' ? orsUnpaved : unpaved;
  let covered = 0, pavedMeters = 0, unpavedMeters = 0;
  for (const [from,to,value] of surfaces ?? []) {
    requireValid(Number.isInteger(from) && Number.isInteger(to) && from >= covered && to > from && to <= lengths.length);
    for (let i = from; i < to; i++) {
      if (pavedValues.has(value)) pavedMeters += lengths[i];
      if (unpavedValues.has(value)) unpavedMeters += lengths[i];
    }
    covered = to;
  }
  const repeat = measureBacktracking(coords);
  const share = length => Number((length / total).toFixed(4));
  return {
    state: [...offsets, ...approach].some(m => m > 100) ? 'waypoint_too_far' : 'measured',
    distanceMeters: Math.round(meters), waypointOffsetsMeters: offsets.map(Math.round),
    lineOffsetsMeters: approach.map(Math.round),
    pavedShare: share(pavedMeters), unpavedShare: share(unpavedMeters),
    unknownShare: share(Math.max(0, total - pavedMeters - unpavedMeters)),
    backtrackingShare: repeat.complete ? Number(repeat.ratio.toFixed(4)) : null
  };
}

export async function compareCase(route, provider, key, fetchImpl = fetch) {
  const points = [route.anchor, ...route.stops.map(s => s.coordinate), route.routeType === 'loop' ? route.anchor : route.end];
  const info = {case: route.id, provider, stops: route.stops.map(s => s.id)};
  if (!key) return {...info, state: 'missing_key'};
  // Keep raw errors, URLs, credentials and provider response bodies out of the report.
  try {
    const {url, init} = requestFor(provider, points, key);
    const response = await fetchImpl(url, {...init, redirect: 'error', signal: AbortSignal.timeout(20000)});
    if (!response.ok) {
      await response.body?.cancel();
      return {...info, state: 'provider_error', status: response.status};
    }
    const chunks = [];
    let bytes = 0;
    for await (const chunk of response.body) {
      bytes += chunk.length;
      if (bytes > 2097152) return {...info, state: 'response_too_large'};
      chunks.push(chunk);
    }
    try {
      return {...info, ...measureRoute(provider, JSON.parse(Buffer.concat(chunks).toString()), points)};
    } catch { return {...info, state: 'invalid_route'}; }
  } catch { return {...info, state: 'request_failed'}; }
}
