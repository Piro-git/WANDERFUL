import {distanceMeters} from './places.js';

// The app plans every loop without a stated length around an assumed one, 10 km
// for a hike. A place the user named can lie too far away for that: then the
// place decides how long the loop is, not the assumption. The client says that it
// accepts such a loop, because it otherwise checks the length itself.
// A stated length or duration and every maximum stay binding.
export const OPEN_LOOP=Object.freeze({feature:'open_loop_length',winding:1.6,tolerance:1.2});

export function openLoopLength(request) {
  const {intent,preferences}=request;
  return intent.activityType==='hiking'&&intent.routeType==='loop'&&intent.targetDistanceKm>0&&
    ['planner_suggestion','saved_profile'].includes(preferences?.distanceOrigin)&&!(preferences?.targetDurationMinutes>0)&&
    request.clientFeatures?.includes(OPEN_LOOP.feature)===true;
}

// `named` are the places the user asked for, in the order they are visited. Paths
// wind, and a loop needs another way back, so it is longer than the straight lines.
export function withoutAssumedLength(request,named) {
  if(!openLoopLength(request)||!named.length)return request;
  const points=[request.anchor,...named.map(p=>p.coordinate),request.anchor];
  const straight=points.slice(1).reduce((sum,p,i)=>sum+distanceMeters(points[i],p),0);
  if(straight*OPEN_LOOP.winding<=request.intent.targetDistanceKm*1000*OPEN_LOOP.tolerance)return request;
  return {...request,intent:{...request.intent,targetDistanceKm:null}};
}
