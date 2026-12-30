import {readBoundedProviderBody} from './graphHopperProvider.js';
import {RouteError, routeError} from './routeErrors.js';
import {validateResearchGuidedRoutePathV1} from '../routeResearch/routedAlternativesContract.js';

export const MAX_HIKING_FORKS=8;
// openrouteservice counts a request once whatever its points, so a planned loop
// can be held with more of them. Start, two turns and end complete the 25 points
// of a route request.
export const MAX_LOOP_PINS=21;
// Start, end and the six stops of a trip over several days.
const MAX_HIKING_POINTS=8;
const routingNames = Object.freeze({
  graphhopper: 'GraphHopper', openrouteservice: 'openrouteservice', geoapify: 'Geoapify'
});
export const routingName = (id = 'graphhopper') => Object.hasOwn(routingNames,id) ? routingNames[id] : undefined;

// Selection is server-owned. Old clients and non-hiking profiles keep their original
// provider. No silent retries with a second recipient or stitching across services.
export function hikingProviderFor({env, request, provider, fetchImpl = fetch, callBudget, onPrivateReplay}) {
  // Loops may use another service.
  const id = (request?.intent?.routeType === 'loop' && env.DYNAMIC_HIKING_LOOP_PROVIDER) ||
    env.DYNAMIC_HIKING_PROVIDER || 'graphhopper';
  if (id === 'graphhopper' || callBudget || onPrivateReplay || request?.intent?.activityType !== 'hiking' ||
      !request.clientFeatures?.includes('hiking_providers') ||
      request.understanding?.companions?.some(c => c === 'wheelchair' || c === 'stroller')) return provider;
  const ors = id === 'openrouteservice';
  if (!ors && id !== 'geoapify') throw routeError('configuration_missing');
  const key = (ors ? env.OPENROUTESERVICE_API_KEY : env.GEOAPIFY_API_KEY)?.trim();
  if (!key) throw routeError('configuration_missing');
  // One request. `read` turns the checked JSON into the shared route format.
  async function send(query, signal, read, options) {
      const timeout = AbortSignal.timeout(20000);
      const active = signal ? AbortSignal.any([signal, timeout]) : timeout;
      try {
        active.throwIfAborted();
        const {url, init} = ors ? orsRequest(query, key, options) : geoRequest(query, key);
        const response = await fetchImpl(url, {...init, signal: active, redirect: 'error'});
        const bytes = await readBoundedProviderBody(response, response.ok ? 2097152 : 8192, active);
        active.throwIfAborted();
        if (!response.ok) {
          if (response.status === 429) throw routeError('routing_rate_limited');
          if ([401,403].includes(response.status)) throw routeError('configuration_missing');
          if (ors && [400,404].includes(response.status)) {
            const code = JSON.parse(bytes.toString()).error?.code;
            if ([2009,2010].includes(code)) throw routeError('route_not_found',
              {providerReason: code === 2010 ? 'point_not_found' : 'connection_not_found'});
          }
          throw routeError('routing_unavailable');
        }
        return read(JSON.parse(new TextDecoder('utf-8', {fatal:true}).decode(bytes)));
      } catch (error) {
        if (signal?.aborted) throw routeError('request_cancelled');
        if (timeout.aborted) throw routeError('route_timed_out');
        // A transport error may contain a request URL with a credential.
        throw error instanceof RouteError ? error : routeError('routing_unavailable');
      }
  }
  return {
    id,
    async route(query, {signal,shapingIndices=[]} = {}) {
      // Internal, zero-based intermediate indices. Never forwarded as API options.
      if(!Array.isArray(shapingIndices)||shapingIndices.length>(ors?MAX_LOOP_PINS+2:MAX_HIKING_FORKS)||
        new Set(shapingIndices).size!==shapingIndices.length||
        shapingIndices.some(i=>!Number.isInteger(i)||i<0||i>=query.points.length-2))throw routeError('invalid_request');
      if (query.profile !== 'foot' || query.algorithm || query.points.length < 2 || query.points.length > MAX_HIKING_POINTS+shapingIndices.length) throw routeError('invalid_request');
      return send(query, signal, data => normalizeHikingRoute(id, data, query.points.length, shapingIndices));
    },
    // Up to three ways between two points, to change part of a finished route.
    ...(ors ? {async alternatives(query, {signal} = {}) {
      if (query.profile !== 'foot' || query.points.length !== 2) throw routeError('invalid_request');
      return send(query, signal, data => {
        if (!Array.isArray(data?.features) || !data.features.length || data.features.length > 3) throw routeError('routing_unavailable');
        // The way records of a second or third proposal can be out of order. Its line
        // and heights still count; the finished route is measured in full anyway.
        return data.features.map(feature => {
          const read = properties => normalizeHikingRoute(id, {...data, features:[{...feature, properties}]}, 2).paths[0];
          try { return read(feature.properties); } catch { return read({...feature.properties, extras:{}}); }
        });
      }, {alternative_routes:{target_count:3, weight_factor:1.8, share_factor:0.6}});
    }} : {})
  };
}

function orsRequest(query, key, options = {}) {
  const url = new URL('https://api.heigit.org/openrouteservice/v2/directions/foot-hiking/geojson');
  const body = JSON.stringify({coordinates: query.points.map(p => [p.longitude,p.latitude]),
    language: query.locale, elevation: true, instructions: true,
    extra_info: ['surface','waytype','traildifficulty'], ...options});
  return {url, init:{method:'POST', headers:{Authorization:key, 'Content-Type':'application/json'}, body}};
}

function geoRequest(query, key) {
  const url = new URL('https://api.geoapify.com/v1/routing');
  url.search = new URLSearchParams({waypoints:query.points.map(p => [p.latitude,p.longitude].join(',')).join('|'),
    lang:query.locale, mode:'hike', details:'route_details,elevation,instruction_details', format:'geojson', apiKey:key});
  return {url, init:{method:'GET'}};
}

const check = ok => { if (!ok) throw routeError('routing_unavailable'); };
const milliseconds = seconds => {
  check(Number.isFinite(seconds) && seconds >= 0);
  return Math.round(seconds * 1000);
};
const line = coordinates => ({type:'LineString',coordinates});
function maneuver(text, distance, seconds, interval, sign, name) {
  check(typeof text === 'string' && text.trim().length > 0 && Number.isFinite(distance) && distance >= 0);
  return {text:text.trim(), distance, time:milliseconds(seconds), interval, sign,
    ...(typeof name === 'string' && name.trim() && name !== '-' ? {street_name:name.trim()} : {})};
}

// ORS extra-info codes group several OSM classes. Keep ambiguous classes
// coarse and never infer minor roads or access from missing data.
const orsSurface = {1:'paved',2:'unpaved',3:'asphalt',4:'concrete',6:'metal',7:'wood',8:'compacted',
  10:'gravel',11:'dirt',12:'ground',13:'ice',14:'paving_stones',15:'sand',17:'grass',18:'grass_paver'};
// Code 1 is a state road. The foot profile never enters a motorway, so on a hike
// it is a primary or trunk road, often just the few metres to cross it.
const orsWay = {1:'primary',2:'road',3:'road',4:'path',5:'track',6:'cycleway',7:'footway',8:'steps'};
const orsSigns = [-2,2,-3,3,-1,1,0,6,-6,-98,4,0,-7,7];
function intervals(rows, last, translate) {
  const result = [];
  let previous = 0;
  for (const [a,b,code] of rows ?? []) {
    check(Number.isInteger(a) && Number.isInteger(b) && a >= previous && b >= a && b <= last && Number.isInteger(code));
    previous = b;
    if (b === a) continue;
    const value = translate(code);
    if (value !== undefined) result.push([a,b,value]);
  }
  return result;
}

// openrouteservice walks 5 km/h whatever the climb: one hour for 4.8 km with
// 440 m of ascent. Use the formula of hiking signposts (DIN 33466) instead:
// 4 km/h, 300 m up or 500 m down an hour, and half of the shorter of both times.
export function hikingSeconds(meters, up, down) {
  const flat = meters/4000, climb = up/300+down/500;
  return (Math.max(flat,climb)+Math.min(flat,climb)/2)*3600;
}

// Both services read each point of the line from a coarse elevation model. Every
// small error on a slope counts as another climb: 1,633 m on a tour for which
// Komoot shows 1,340 m, and openrouteservice errs more. Average the heights over
// about 225 m of the way. The first and the last height stay, so ascent minus
// descent is still the difference between both ends.
const HEIGHT_STEP=25,HEIGHT_REACH=4;
export function settleHeights(coordinates) {
  check(coordinates.length>=2&&coordinates.every(c=>c.length===3&&c.every(Number.isFinite)));
  const along=[0];
  for(let i=1;i<coordinates.length;i++) {
    const [a,b]=[coordinates[i-1],coordinates[i]],turn=Math.abs(b[0]-a[0]),radians=Math.PI/180;
    along.push(along[i-1]+6371008.8*radians*Math.hypot(b[1]-a[1],
      Math.min(turn,360-turn)*Math.cos((a[1]+b[1])/2*radians)));
  }
  const steps=Math.max(1,Math.round(along.at(-1)/HEIGHT_STEP)),size=along.at(-1)/steps,sums=[0];
  for(let i=0,k=1;i<=steps;i++) {
    const at=Math.min(i*size,along.at(-1));
    while(k<along.length-1&&along[k]<at)k++;
    const span=along[k]-along[k-1],share=span?Math.min(1,(at-along[k-1])/span):0;
    sums.push(sums[i]+coordinates[k-1][2]+share*(coordinates[k][2]-coordinates[k-1][2]));
  }
  const mean=i=>{const reach=Math.min(HEIGHT_REACH,i,steps-i);return (sums[i+reach+1]-sums[i-reach])/(2*reach+1);};
  let ascend=0,descend=0;
  const settled=coordinates.map(([longitude,latitude,height],i)=>{
    if(!size||i===0||i===coordinates.length-1)return [longitude,latitude,height];
    const at=Math.min(steps-1,Math.floor(along[i]/size)),share=Math.min(1,along[i]/size-at);
    return [longitude,latitude,mean(at)+share*(mean(at+1)-mean(at))];
  });
  for(let i=1;i<settled.length;i++) {
    const change=settled[i][2]-settled[i-1][2];
    ascend+=Math.max(0,change);descend+=Math.max(0,-change);
  }
  return {coordinates:settled,ascend,descend};
}

// Whether the line bends by less than 30 degrees at this point.
function straightOn(coords, at) {
  const [a,b,c]=[at-1,at,at+1].map(i=>coords[i]),scale=Math.cos(b[1]*Math.PI/180);
  const [u,v]=[[a,b],[b,c]].map(([p,q])=>[((q[0]-p[0]+540)%360-180)*scale,q[1]-p[1]]);
  return u[0]*v[0]+u[1]*v[1]>Math.cos(Math.PI/6)*Math.hypot(...u)*Math.hypot(...v);
}

function readORS({geometry,properties:p}, count,shapingIndices=[]) {
  const {coordinates:coords,ascend,descend} = settleHeights(geometry.coordinates), indexes = p.way_points;
  check(geometry.type === 'LineString' && indexes.length === count && indexes[0] === 0 &&
    indexes.at(-1) === coords.length - 1 && p.segments.length === count - 1 &&
    indexes.every((n,i) => Number.isInteger(n) && (!i || n > indexes[i-1])));
  check([p.summary.distance,p.summary.duration].every(n => Number.isFinite(n) && n >= 0));
  const walking = hikingSeconds(p.summary.distance,ascend,descend);
  const pace = p.summary.duration ? walking/p.summary.duration : 1;
  const instructions = [];
  for (const [i,segment] of p.segments.entries()) {
    let previous = indexes[i];
    for (const step of segment.steps) {
      const [a,b] = step.way_points;
      check(a === previous && b >= a && b <= indexes[i+1] && Number.isInteger(step.type));
      previous = b;
      const sign = step.type === 10 && i < count - 2 ? 5 : orsSigns[step.type] ?? 99;
      if(sign===5&&shapingIndices.includes(i)) {
        check(a===b&&step.distance===0&&step.duration===0);
        continue;
      }
      const next = maneuver(step.instruction, step.distance, step.duration*pace, [a,b], sign, step.name);
      // Nobody stops at an internal point. Straight on, there is nothing to announce.
      if(step.type===11&&shapingIndices.includes(i-1)&&straightOn(coords,a)) {
        const before=instructions.at(-1);
        before.distance+=next.distance;before.time+=next.time;before.interval[1]=b;
        if(before.street_name!==next.street_name)delete before.street_name;
        continue;
      }
      instructions.push(next);
    }
    check(previous === indexes[i+1]);
  }
  const last = coords.length - 1;
  const details = {
    surface: intervals(p.extras?.surface?.values, last, code => orsSurface[code]),
    road_class: intervals(p.extras?.waytype?.values, last, code => {
      // A way under construction may be closed.
      if (code === 10) throw routeError('route_not_found');
      return orsWay[code];
    }),
    hike_rating: intervals(p.extras?.traildifficulty?.values, last, n => n >= 1 && n <= 6 ? n : undefined)
  };
  return {points:line(coords), snapped_waypoints:line(indexes.map(i => coords[i])),
    distance:p.summary.distance, time:milliseconds(walking), ascend, descend,
    instructions, details};
}

const geoSurface = new Map(['paved','paved_rough','paved_smooth','compacted','gravel','dirt']
  .map(s => [s,s.startsWith('paved') ? 'paved' : s]));
const geoRoads = new Set(['motorway','trunk','primary','secondary','tertiary','unclassified','residential']);
const geoSigns = new Map([['Left',-2],['Right',2],['SlightLeft',-1],['SlightRight',1],
  ['SharpLeft',-3],['SharpRight',3],['Straight',0],['StartAt',0],['StartAtLeft',0],['StartAtRight',0],
  ['TurnAroundLeft',-8],['TurnAroundRight',8],['StayLeft',-7],['StayRight',7],['Roundabout',6]]);
function readGeoapify({geometry,properties:p}, count,shapingIndices=[]) {
  check((p.mode === undefined || p.mode === 'hike') && geometry.type === 'MultiLineString' && geometry.coordinates.length === count - 1 &&
    p.legs.length === count - 1);
  const coords = [], snaps = [0], instructions = [], details = {surface:[],road_class:[],hike_rating:[]};
  for (const [i,leg] of p.legs.entries()) {
    const points = geometry.coordinates[i], offset = Math.max(0,coords.length - 1);
    check(points.length >= 2 && leg.elevation.length === points.length);
    check(Number.isFinite(leg.elevation[0]));
    if (i) check(points[0][0] === coords[offset][0] && points[0][1] === coords[offset][1]);
    for (let j = i ? 1 : 0; j < points.length; j++) {
      const elevation = leg.elevation[j];
      check(Number.isFinite(elevation));
      coords.push([points[j][0],points[j][1],elevation]);
    }
    snaps.push(coords.length - 1);
    let previous = 0, current;
    for (const step of leg.steps) {
      const {from_index:a,to_index:b,instruction} = step;
      check(Number.isInteger(a) && Number.isInteger(b) && a >= previous && b >= a && b < points.length);
      // A leg can have continuous geometry but a gap in its step records.
      // Do not extend an instruction or a road classification over that gap.
      if (a > previous) current = undefined;
      previous = b;
      const interval = [a + offset,b + offset];
      if (step.surface === 'impassable') throw routeError('route_not_found');
      if (instruction?.text?.trim()) {
        const sign = instruction.type?.startsWith('Destination') ? (i === count - 2 ? 4 : 5) : geoSigns.get(instruction.type) ?? 99;
        if(sign===5&&shapingIndices.includes(i)) {
          check(a===b&&step.distance===0&&step.time===0);
          current=undefined;
          continue;
        }
        current = maneuver(instruction.text, step.distance, step.time, interval, sign, step.name);
        instructions.push(current);
      } else if (current) {
        // With route_details the service splits a maneuver at surface changes.
        // Keep its measured totals without fabricating a new turn or road name.
        check(Number.isFinite(step.distance) && step.distance >= 0);
        current.interval[1] = interval[1];
        current.distance += step.distance;
        current.time += milliseconds(step.time);
        if (current.street_name !== step.name) delete current.street_name;
      }
      if (a === b) continue;
      if (geoSurface.has(step.surface)) details.surface.push([...interval,geoSurface.get(step.surface)]);
      if (geoRoads.has(step.road_class)) details.road_class.push([...interval,step.road_class]);
    }
    check(previous === points.length - 1);
  }
  const {coordinates,ascend,descend} = settleHeights(coords);
  return {points:line(coordinates), snapped_waypoints:line(snaps.map(i => coordinates[i])), distance:p.distance,
    time:milliseconds(p.time), ascend, descend, instructions, details};
}

export function normalizeHikingRoute(id, payload, count,shapingIndices=[]) {
  check(['openrouteservice','geoapify'].includes(id) && count >= 2 && payload.features?.length === 1);
  if (id === 'openrouteservice' && payload.metadata?.query?.profile !== undefined) {
    check(payload.metadata.query.profile === 'foot-hiking');
  }
  const path = (id === 'openrouteservice' ? readORS : readGeoapify)(payload.features[0], count,shapingIndices);
  const {snapped_waypoints, ...fields} = path;
  check(Number.isFinite(path.ascend) && Number.isFinite(path.descend));
  check(path.instructions.length && path.points.coordinates.every(c => c.length === 3 && Number.isFinite(c[2])));
  return {provider:id, paths:[{...validateResearchGuidedRoutePathV1(fields), snapped_waypoints}]};
}
