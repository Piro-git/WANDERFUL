import test from 'node:test';
import assert from 'node:assert/strict';
import {circuitFixture} from './helpers/circuitFixture.js';
import {createDynamicItineraryRouter} from '../src/dynamicResearch/routing.js';
import {BIKE_ROUTE_PATH_DETAILS} from '../src/routing/routeValidation.js';
import {sanitizeCampaignReplay} from '../src/ownerAccess/campaignReplay.js';

// A biking itinerary requests the cycling details and the whole validation chain keeps them:
// provider request, candidate evaluation and the measured path handed to selection.
function bikeDetails(count) {
  const last=count-1;
  return {road_class:[[0,last,'cycleway']],surface:[[0,last,'asphalt']],smoothness:[[0,last,'good']],track_type:[[0,last,'missing']],
    bike_network:[[0,last,'regional']],get_off_bike:[[0,last,false]],max_speed:[[0,last,null]],urban_density:[[0,last,'rural']]};
}

test('a biking itinerary keeps the cycling path details through candidate validation', async () => {
  const f=circuitFixture();
  const requests=[];
  const route=createDynamicItineraryRouter({provider:{route:async request=>{
    requests.push(request);
    const response=f.response(request.points);
    response.paths[0].details=bikeDetails(response.paths[0].points.coordinates.length);
    return response;
  }}});
  // A point-to-point ride over the synthetic network: anchor (node 1) to node 3.
  const request={...f.request,end:f.coords[3],intent:{...f.request.intent,activityType:'biking',routeType:'pointToPoint',targetDistanceKm:null,bikeType:'road'}};
  const measured=await route({request,places:[]});
  assert.equal(measured.accepted,true,JSON.stringify({reason:measured.reasonCode}));
  assert.equal(requests[0].profile,'bike');
  assert.deepEqual(requests[0].includePathDetails,['surface','road_class',...BIKE_ROUTE_PATH_DETAILS]);
  for(const name of BIKE_ROUTE_PATH_DETAILS)assert.ok(Array.isArray(measured.path.details[name]),name);
  assert.equal(measured.path.details.bike_network[0][2],'regional');
});

test('hiking itineraries keep their unchanged detail request', async () => {
  const f=circuitFixture();
  const requests=[];
  const route=createDynamicItineraryRouter({provider:{route:async request=>{requests.push(request);return f.response(request.points);}}});
  const request={...f.request,end:f.coords[3],intent:{...f.request.intent,routeType:'pointToPoint',targetDistanceKm:null}};
  const measured=await route({request,places:[]});
  assert.equal(measured.accepted,true,measured.reasonCode);
  assert.deepEqual(requests[0].includePathDetails,['surface','road_class','hike_rating']);
});
