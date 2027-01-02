import {createSurroundingsLookup} from '../dynamicResearch/forestAreas.js';
import {watersideTiles,woodlandTiles} from '../dynamicResearch/woodlandTiles.js';
import {distanceMeters} from '../dynamicResearch/places.js';
import {automaticSacLimit,highestSac} from '../dynamicResearch/pathDifficulty.js';
import {measureBacktracking} from '../llmPlanning/backtrackingGeometry.js';
import {validateResearchGuidedRoutePathV1} from '../routeResearch/routedAlternativesContract.js';
import {hikingProviderFor,hikingSeconds,MAX_HIKING_FORKS,MAX_LOOP_PINS} from '../routing/hikingProviders.js';
import {routeError,RouteError} from '../routing/routeErrors.js';
import {BIKE_ROUTE_PATH_DETAILS,validateRouteRequest} from '../routing/routeValidation.js';
import {EDIT_LIMITS,FEWER_DAYS} from './contract.js';
import {beside,bulges,lineProfile,openings,pinsFor,positionsOn,reversed,shortcuts} from './shaping.js';

// A GraphHopper free plan takes five points for a route. Their own way between the
// same stops comes back unchanged, so nothing has to be held there.
const GRAPHHOPPER_POINTS=5;
const REQUEST_POINTS=25;
const ON_ROUTE_METERS=100;
// A point set by hand means "along here" and moves to the nearest way.
const SNAP_METERS=350;
// Two days never end at the same spot.
const DAY_APART_METERS=1000;
// One day less on the same way, as long as the days stay this short. A loop may ask a little more.
const SAME_WAY_DAY_METERS=20000;
const LOOP_DAY_METERS=28000;
const latLon=c=>({longitude:c[0],latitude:c[1]});
const isNight=p=>p.kind==='night';
const nightsOf=request=>request.points.filter(isNight);
// The change is not possible or would not help. The present route stays.
export class EditKept extends Error {
  constructor(reason,detail){super(reason);this.name='EditKept';this.reason=reason;this.detail=detail;}
}

function graphHopperAlternatives(provider,activityType) {
  return async(query,{signal}={})=>{
    const response=await provider.route(validateRouteRequest({profile:query.profile,routeType:'pointToPoint',points:query.points,
      algorithm:'alternative_route',alternativeRoute:{maxPaths:3,maxWeightFactor:1.8,maxShareFactor:0.6},locale:query.locale,
      includeElevation:true,includeInstructions:true,includePathDetails:pathDetails(activityType)}),{signal,unsimplifiedGeometry:true});
    return response.paths;
  };
}
const pathDetails=activityType=>['surface','road_class',...(activityType==='biking'?BIKE_ROUTE_PATH_DETAILS:['hike_rating'])];

export function createRouteEditor({env,provider:graphHopper,fetchImpl=globalThis.fetch,words,resolvePlace,stageTowns,findDayEnds}) {
  const terrain={base:env.DYNAMIC_HIKING_TERRAIN_ARCHIVE,fetchImpl};
  const woods=woodlandTiles(terrain),surroundings=createSurroundingsLookup({woods,water:watersideTiles(terrain)});

  return async function edit(request,{signal}={}) {
    // Runs use the same paths as hikes. Rides keep their own profile.
    const provider=hikingProviderFor({env,provider:graphHopper,fetchImpl,request:{clientFeatures:['hiking_providers'],
      intent:{activityType:request.activityType==='biking'?'biking':'hiking',routeType:request.routeType}}});
    const service={provider,id:provider.id??'graphhopper',
      alternatives:provider.alternatives??(provider.id?null:graphHopperAlternatives(provider,request.activityType))};
    if(request.edit.kind!=='words')return withTowns(request,await run(service,request,request.edit,signal),signal);
    if(!words)throw new EditKept('words_unavailable');
    // The model names commands only. Every number and every metre of the line is measured afterwards.
    const wishes=await words({text:request.edit.text,locale:request.locale,
      stops:request.points.filter(p=>p.kind==='stop').map(p=>p.name??''),
      ...(nightsOf(request).length?{nights:nightsOf(request).map(p=>p.name??'')}:{})},{signal});
    if(!wishes.length)throw new EditKept('not_understood');
    let current=request,result=null;
    const applied=[],kept=[];
    for(const wish of wishes) {
      try {
        const next=await run(service,current,wish,signal);
        result={...next,places:[...(result?.places??[]),...(next.places??[])]};
        applied.push(wish.kind);
        current=following(current,next);
      } catch(error) {
        if(!(error instanceof EditKept))throw error;
        kept.push({kind:wish.kind,reason:error.reason,...(error.detail?{detail:error.detail}:{})});
      }
    }
    if(!result)throw new EditKept(kept[0].reason,kept[0].detail);
    return {...await withTowns(request,result,signal),applied,...(kept.length?{kept}:{})};
  };

  // What is known about the ends of the days on the changed line. Optional: without
  // it the days still end where the points say.
  async function townsAt(request,coordinates,signal) {
    const ends=nightsOf(request).map((p,i)=>({day:i+1,lineIndex:p.lineIndex,...(p.town?{id:p.town}:{})}));
    return ends.length&&stageTowns?stageTowns({coordinates,days:ends.length+1,ends},{signal}).catch(()=>null):null;
  }
  async function withTowns(request,result,signal) {
    const towns=nightsOf(request).length?await townsAt(result,result.path.points.coordinates,signal):null;
    signal?.throwIfAborted();
    return towns?{...result,stageTowns:towns}:result;
  }

  async function run(service,request,wish,signal) {
    if(wish.kind==='reverse') {
      const turned=reversed(request);
      return routed(service,{...request,...turned},{applied:['reverse'],signal});
    }
    if(wish.kind==='points')return routed(service,request,{applied:['points'],signal});
    if(wish.kind==='without_stop') {
      const index=request.points.map((p,i)=>p.kind==='stop'?i:-1).filter(i=>i>=0)[wish.stop-1];
      if(index===undefined)throw new EditKept('stop_not_found');
      return routed(service,withoutStop(request,index),{applied:['without_stop'],signal});
    }
    if(wish.kind==='via_place')return viaPlace(service,request,wish,signal);
    if(wish.kind==='day_end')return dayEnd(service,request,wish,signal);
    if(wish.kind==='day_shorter'||wish.kind==='day_longer')return dayLength(service,request,wish,signal);
    if(wish.kind===FEWER_DAYS)return fewerDays(service,request,signal);
    return command(service,request,wish.kind,signal);
  }

  async function placeNamed(request,profile,name,signal) {
    if(!resolvePlace)throw new EditKept('place_not_found',name);
    const found=await resolvePlace({name,locale:request.locale,profile},{signal});
    if(found.state==='ambiguous')throw new EditKept('place_unclear',name);
    if(found.state!=='resolved')throw new EditKept('place_not_found',name);
    return found.place;
  }

  // One day ends at a place that is named. The way goes there when it does not already.
  async function dayEnd(service,request,wish,signal) {
    const profile=lineProfile(request.line),[from,to]=daySpan(request,profile,wish.day,wish.name);
    const reached=place=>{
      let lineIndex=-1,nearest=Infinity,anywhere=Infinity;
      profile.points.forEach((p,i)=>{
        const d=distanceMeters(p,place.coordinate);
        anywhere=Math.min(anywhere,d);
        if(profile.along[i]>=from&&profile.along[i]<=to&&d<nearest){nearest=d;lineIndex=i;}
      });
      return {place,lineIndex,nearest,anywhere};
    };
    // A village or lodging with this name next to the day in question. Any other place after that.
    const places=await findDayEnds?.({name:wish.name,points:profile.points,radiusMeters:EDIT_LIMITS.placeRadiusMeters},{signal}).catch(()=>[])??[];
    signal?.throwIfAborted();
    const {place,lineIndex,nearest,anywhere}=places.map(reached).filter(r=>r.nearest<=EDIT_LIMITS.placeRadiusMeters)
      .sort((a,b)=>Number(b.place.kind==='place')-Number(a.place.kind==='place')||a.nearest-b.nearest)[0]
      ??reached(await placeNamed(request,profile,wish.name,signal)),{coordinate}=place;
    if(anywhere>EDIT_LIMITS.placeRadiusMeters)throw new EditKept('place_too_far',wish.name);
    // The place lies on the way of another day.
    if(lineIndex<0||nearest>3*anywhere+1000)throw new EditKept('day_order',wish.name);
    const town=/^osm:(node|way|relation):/.test(place.id??'')?place.id:undefined;
    return routed(service,withNight(request,wish.day,{...(nearest<=ON_ROUTE_METERS?profile.points[lineIndex]:{...coordinate,moved:true}),
      lineIndex,name:place.name,...(town?{town}:{})}),{applied:[wish.kind],signal});
  }

  // One day gets shorter or longer: it ends or starts at another village on the way.
  // The line itself stays as it is.
  async function dayLength(service,request,wish,signal) {
    const nights=nightsOf(request),profile=lineProfile(request.line);
    if(!nights.length||wish.day>nights.length+1)throw new EditKept('not_understood');
    const found=await townsAt(request,request.line,signal);
    signal?.throwIfAborted();
    const ends=[0,...nights.map(p=>profile.along[p.lineIndex]),profile.length],lengthOf=day=>ends[day]-ends[day-1],sign=wish.kind==='day_shorter'?-1:1;
    const bestFor=day=>(found?.options??[]).flatMap(option=>{
      if(option.day!==day&&option.day!==day-1)return [];
      const [from,to]=daySpan(request,profile,option.day),change=(option.day===day?option.alongMeters-ends[day]:ends[day-1]-option.alongMeters)*sign/lengthOf(day);
      return option.alongMeters>=from&&option.alongMeters<=to&&change>=0.08?[{option,off:Math.abs(change-0.2)}]:[];
    }).sort((a,b)=>a.off-b.off)[0]?.option;
    // Nobody said which day: the longest one gets shorter, the shortest one longer.
    const asked=wish.day?[wish.day]:nights.map((_,i)=>i+1).concat(nights.length+1).sort((a,b)=>(lengthOf(a)-lengthOf(b))*sign);
    const best=asked.map(bestFor).find(Boolean);
    if(!best)throw new EditKept('no_other_day_end');
    const lineIndex=indexAt(profile,best.alongMeters);
    return routed(service,withNight(request,best.day,{...profile.points[lineIndex],lineIndex,name:best.name,town:best.id}),{applied:[wish.kind],signal});
  }

  // The tour takes one day less. A short one keeps its way and is split anew. On a longer
  // one the days stay as long as they are, and it ends where the last night was.
  async function fewerDays(service,request,signal) {
    const nights=nightsOf(request),days=nights.length,profile=lineProfile(request.line),loop=request.routeType==='loop';
    if(days<2||loop&&profile.length/days>LOOP_DAY_METERS)throw new EditKept('no_fewer_days');
    if(!loop&&profile.length/days>SAME_WAY_DAY_METERS) {
      const last=request.points.indexOf(nights.at(-1)),{latitude,longitude,lineIndex,name}=nights.at(-1);
      return routed(service,{...request,line:request.line.slice(0,lineIndex+1),openLegs:[],
        points:[...request.points.slice(0,last),{latitude,longitude,kind:'end',lineIndex,...(name?{name}:{})}]},{applied:[FEWER_DAYS],signal});
    }
    const found=stageTowns?await stageTowns({coordinates:request.line,days},{signal}).catch(()=>null):null;
    signal?.throwIfAborted();
    const even=Array.from({length:days-1},(_,i)=>({alongMeters:profile.length*(i+1)/days}));
    const towns=even.map((share,i)=>found?.towns.find(t=>t.day===i+1)??share);
    const apart=[0,...towns.map(t=>t.alongMeters),profile.length].every((at,i,all)=>!i||at-all[i-1]>=DAY_APART_METERS);
    const points=request.points.filter(p=>!isNight(p));
    for(const [i,{alongMeters,id,name}] of (apart?towns:even).entries()) {
      const lineIndex=indexAt(profile,alongMeters);
      points.splice(points.findIndex((p,n)=>n>0&&p.lineIndex>=lineIndex),0,
        {...profile.points[lineIndex],kind:'night',id:`night-${i+1}`,lineIndex,...(name?{name}:{}),...(id?{town:id}:{})});
    }
    return routed(service,{...request,points,openLegs:[]},{applied:[FEWER_DAYS],signal});
  }

  async function viaPlace(service,request,wish,signal) {
    const profile=lineProfile(request.line),place=await placeNamed(request,profile,wish.name,signal),{coordinate}=place;
    if(request.points.some(p=>distanceMeters(p,coordinate)<60))throw new EditKept('already_there',wish.name);
    if(request.points.filter(p=>p.kind==='stop').length>=EDIT_LIMITS.stops)throw new EditKept('too_many_points');
    let lineIndex=0,nearest=Infinity;
    profile.points.forEach((p,i)=>{const d=distanceMeters(p,coordinate);if(d<nearest){nearest=d;lineIndex=i;}});
    if(nearest>EDIT_LIMITS.placeRadiusMeters)throw new EditKept('place_too_far',wish.name);
    // The end lies on the last point of the line, so there is always a place in the order.
    const position=request.points.findIndex((p,i)=>i>0&&p.lineIndex>=lineIndex),points=[...request.points];
    points.splice(position,0,{latitude:coordinate.latitude,longitude:coordinate.longitude,kind:'stop',lineIndex,moved:true,id:place.id});
    const openLegs=request.openLegs.map(i=>i>=position?i+1:i);
    return {...await routed(service,{...request,points,openLegs},{applied:['via_place'],signal}),places:[place]};
  }

  // Replace part of the way between two stops. The service proposes the ways, the
  // measured difference decides, and the complete route is asked for once more.
  async function command(service,request,goal,signal) {
    const profile=lineProfile(request.line),{before}=request;
    const marks=goal==='woods'?await woodMarks(profile,signal):null;
    if(goal==='woods'&&!marks)throw new EditKept('woods_unknown');
    const share=marks&&marks.filter(Boolean).length/marks.length;
    const limit=Math.max(before.hikeRating??0,automaticSacLimit({intent:{}}));
    const overlap=retraced(request.line);
    const helps=(path,forest)=>{
      if(goal==='shorter')return path.distance<=0.95*before.distanceMeters&&path.distance>=0.4*before.distanceMeters;
      if(goal==='longer')return path.distance>=1.05*before.distanceMeters&&path.distance<=1.7*before.distanceMeters;
      if(goal==='flatter')return path.ascend<=before.ascentMeters-Math.max(20,0.05*before.ascentMeters)&&path.distance<=1.35*before.distanceMeters;
      return Number.isFinite(forest)&&forest>=share+0.04&&path.distance<=1.35*before.distanceMeters;
    };
    const usable=result=>result&&highestSac(result.path)<=limit&&retraced(result.path.points.coordinates)<=Math.max(0.25,overlap+0.1)&&
      helps(result.path,result.surroundings?.forest);
    // Each attempt is one complete, measured route. The first that keeps the wish is taken.
    // A much longer way is only the answer when no other attempt comes closer.
    let best=null;
    const off=result=>Math.abs(result.path.distance/before.distanceMeters-1.25);
    for await(const [change,options] of attempts()) {
      const result=await routed(service,change,{applied:[goal],signal,...options}).catch(notReached);
      if(!usable(result))continue;
      if(goal!=='longer'||off(result)<=0.12)return result;
      if(!best||off(result)<off(best))best=result;
    }
    if(best)return best;
    throw new EditKept('no_better_way');

    async function* attempts() {
      const opened=goal==='longer'?[]:openings({line:request.line,profile,points:request.points,goal,marks}).slice(0,goal==='shorter'?1:2);
      if(service.alternatives)for(const {cut,path} of await ways(opened))yield [request,{cut,pins:throughPins(path,cut)}];
      if(goal==='longer')for(const {cut,coordinate} of bulges({profile,points:request.points,extra:0.15*before.distanceMeters}).slice(0,4))
        yield [request,{cut,pins:[middlePin(cut,coordinate)]}];
      if(goal==='woods')for(const {cut,coordinate} of await nearbyWoods(profile,opened,signal))yield [request,{cut,pins:[middlePin(cut,coordinate)]}];
      if(goal==='shorter'||goal==='flatter') {
        yield [{...request,openLegs:request.points.slice(1).map((_,i)=>i)},{}];
        // The last way: past a stop. It is missing in the answer, and the app says so.
        for(const {from,to,without} of shortcuts({line:request.line,profile,points:request.points,goal}))
          yield [[...without].reverse().reduce(withoutPoint,{...request,openLegs:[]}),{cut:{from,to}}];
      }
    }

    // The service's own proposals for a stretch, best first.
    async function ways(cuts) {
      const candidates=[];
      for(const cut of cuts) {
        let paths;
        try {paths=await service.alternatives({profile:request.activityType==='biking'?'bike':'foot',points:[pointOn(profile,cut.from),pointOn(profile,cut.to)],locale:request.locale},{signal});}
        catch(error) {
          if(error instanceof RouteError&&error.code==='route_not_found')continue;
          throw error;
        }
        const old=before.distanceMeters*(cut.to-cut.from)/profile.length;
        for(const path of paths) {
          if(highestSac(path)>limit)continue;
          const distance=before.distanceMeters-old+path.distance;
          const gain=goal==='shorter'?-Math.abs(distance-0.8*before.distanceMeters)
            :goal==='flatter'?climbOf(request.line,profile,cut)-path.ascend
            :await openMeters(path,signal,marks,profile,cut);
          const possible=goal==='shorter'?distance<=0.95*before.distanceMeters:gain>(goal==='flatter'?15:150);
          if(possible&&distance<=1.4*before.distanceMeters)candidates.push({cut,path,gain});
        }
      }
      return candidates.sort((a,b)=>b.gain-a.gain).slice(0,2);
    }
  }

  // Wooded spots beside the open stretches, nearest first.
  async function nearbyWoods(profile,cuts,signal) {
    const spots=cuts.slice(0,2).flatMap(cut=>[0.35,0.65].flatMap(share=>[-1000,-700,-400,400,700,1000].map(offset=>({cut,offset,coordinate:beside(profile,cut,share,offset)}))));
    if(!spots.length)return [];
    const around=({latitude,longitude})=>[[0,0],[150,0],[-150,0],[0,150],[0,-150]].map(([x,y])=>
      (latitude+y/111195).toFixed(4)+','+(longitude+x/111195/Math.cos(latitude*Math.PI/180)).toFixed(4));
    const marks=(await woods([spots.flatMap(s=>around(s.coordinate))],Date.now,signal,{marks:true}).catch(()=>null))?.[0];
    if(!marks)return [];
    return spots.map((s,i)=>({...s,wooded:marks.slice(i*5,i*5+5).filter(Boolean).length}))
      .filter(s=>s.wooded>=4).sort((a,b)=>Math.abs(a.offset)-Math.abs(b.offset)||b.wooded-a.wooded).slice(0,2);
  }

  async function routed(service,request,{applied,signal,cut,pins:own=[]}) {
    const {provider,id}=service,profile=lineProfile(request.line),{points}=request;
    // Points nobody has to be told about on the way.
    const shaped=p=>p.kind==='via'||isNight(p),fixed=points.filter(p=>!shaped(p)).length;
    const vias=points.length-fixed,budget=id==='graphhopper'?GRAPHHOPPER_POINTS-points.length
      :Math.max(0,Math.min(REQUEST_POINTS-points.length,(id==='openrouteservice'?MAX_LOOP_PINS+2:MAX_HIKING_FORKS)-vias));
    if(id==='graphhopper'&&budget<0||fixed>8)throw new EditKept('too_many_points');
    if(own.length&&budget<1)throw new EditKept('no_better_way');
    // Fewer points of the new way when the service takes only a few.
    const count=Math.min(own.length,Math.max(1,Math.floor(budget/3)));
    const extra=Array.from({length:count},(_,i)=>own[Math.floor((i+0.5)*own.length/count)]);
    const legs=pinsFor({profile,points,openLegs:request.openLegs,cuts:cut?[cut]:[],budget,extra});
    // A stop that did not move is passed exactly where the route passes it now.
    // Its own spot can lie beside the way.
    const targets=points.map(p=>p.moved?p:profile.points[p.lineIndex]);
    if(request.routeType==='loop')targets[targets.length-1]=targets[0];
    const all=[targets[0]],silent=[],indexes=[0];
    for(const [i,pins] of legs.entries()) {
      for(const pin of pins){silent.push(all.length-1);all.push(pin);}
      if(shaped(points[i+1]))silent.push(all.length-1);
      indexes.push(all.push(targets[i+1])-1);
    }
    const loop=request.routeType==='loop'&&all.length>=3;
    const query=validateRouteRequest({profile:request.activityType==='biking'?'bike':'foot',routeType:loop?'loop':'pointToPoint',
      points:all.map(({latitude,longitude})=>({latitude,longitude})),locale:request.locale,includeElevation:true,includeInstructions:true,
      includePathDetails:pathDetails(request.activityType)});
    let response;
    try {response=await provider.route(query,{signal,unsimplifiedGeometry:true,...(id==='graphhopper'?{}:{shapingIndices:silent})});}
    catch(error) {
      if(error instanceof RouteError&&error.code==='route_not_found')throw new EditKept(error.providerReason==='point_not_found'?'no_way_there':'no_connection');
      throw error;
    }
    const {snapped_waypoints:reached,...fields}=response.paths[0],path=validateResearchGuidedRoutePathV1(fields),coordinates=path.points.coordinates;
    const snapped=(reached??response.snapped_waypoints)?.coordinates;
    if(!Array.isArray(snapped)||snapped.length!==all.length||coordinates.some(c=>c.length!==3||!Number.isFinite(c[2])))throw routeError('routing_unavailable');
    if(request.activityType==='trailRunning'&&id!=='graphhopper')atOwnPace(path,request.before);
    if(path.distance<200)throw new EditKept('no_connection');
    if(path.distance>EDIT_LIMITS.maximumMeters)throw routeError('route_distance_limit');
    // A point the network does not reach must not look as if the route went there.
    const missed=indexes.findIndex((n,i)=>distanceMeters(targets[i],latLon(snapped[n]))>(points[i].moved&&points[i].kind!=='stop'?SNAP_METERS:ON_ROUTE_METERS));
    if(missed>=0)throw new EditKept(points[missed].kind==='start'||points[missed].kind==='end'?'no_way_there':'point_off_paths');
    const positions=positionsOn(coordinates,indexes.map(n=>snapped[n]));
    const around=request.activityType==='hiking'?await surroundings?.({points:{coordinates}},{signal}).catch(()=>null):null;
    signal?.throwIfAborted();
    return {geometryProvider:id,path,applied,
      points:points.map((p,i)=>({latitude:p.latitude,longitude:p.longitude,kind:p.kind,lineIndex:positions[i],
        ...(p.id===undefined?{}:{id:p.id}),...(p.name===undefined?{}:{name:p.name}),...(p.category===undefined?{}:{category:p.category}),...(p.town===undefined?{}:{town:p.town}),
        ...(shaped(p)||p.moved&&p.kind!=='stop'?latLon(snapped[indexes[i]]):{})})),
      ...(around?{surroundings:around}:{})};
  }

  async function woodMarks(profile,signal) {
    if(!woods)return null;
    const count=Math.max(1,Math.ceil(profile.length/50));
    if(count>1000)return null;
    const keys=Array.from({length:count},(_,i)=>{const p=pointOn(profile,profile.length*(i+0.5)/count);return p.latitude.toFixed(4)+','+p.longitude.toFixed(4);});
    return (await woods([keys],Date.now,signal,{marks:true}).catch(()=>null))?.[0]??null;
  }
  // Metres in the woods gained by taking this way instead of the present stretch.
  async function openMeters(path,signal,marks,profile,cut) {
    const own=await woodMarks(lineProfile(path.points.coordinates),signal);
    if(!own)return -1;
    const step=profile.length/marks.length,present=marks.slice(Math.floor(cut.from/step),Math.ceil(cut.to/step)).filter(m=>m===false).length*step;
    return present-own.filter(m=>m===false).length*path.distance/own.length;
  }
}

const pointOn=(profile,meters)=>{
  const target=Math.min(profile.length,Math.max(0,meters)),i=Math.max(1,profile.along.findIndex(d=>d>=target));
  const a=profile.points[i-1],b=profile.points[i],span=profile.along[i]-profile.along[i-1],share=span?(target-profile.along[i-1])/span:0;
  return {latitude:a.latitude+(b.latitude-a.latitude)*share,longitude:a.longitude+(b.longitude-a.longitude)*share};
};
const indexAt=(profile,meters)=>profile.along.reduce((near,along,i)=>Math.abs(along-meters)<Math.abs(profile.along[near]-meters)?i:near,0);
const notReached=error=>{if(error instanceof EditKept)return null;throw error;};
const middlePin=(cut,coordinate)=>({leg:cut.leg,order:0,along:(cut.from+cut.to)/2,coordinate});
function throughPins(path,cut,count=8) {
  const profile=lineProfile(path.points.coordinates);
  return Array.from({length:count},(_,k)=>({leg:cut.leg,order:k,along:cut.from+(cut.to-cut.from)*(k+1)/(count+1),
    coordinate:pointOn(profile,profile.length*(k+1)/(count+1))}));
}
function climbOf(line,profile,{from,to}) {
  let climb=0;
  for(let i=1;i<line.length;i++) {
    if(profile.along[i]<=from||profile.along[i-1]>=to||line[i][2]===null||line[i-1][2]===null)continue;
    climb+=Math.max(0,line[i][2]-line[i-1][2]);
  }
  return climb;
}
const retraced=coordinates=>{const m=measureBacktracking(coordinates.map(latLon));return m.complete?m.ratio:1;};
// The hiking service times a walk. A run keeps the pace its route had before.
function atOwnPace(path,{distanceMeters:meters,ascentMeters,durationSeconds}) {
  if(!durationSeconds)return;
  const pace=Math.min(2,Math.max(0.2,durationSeconds/hikingSeconds(meters,ascentMeters,ascentMeters)));
  path.time=Math.round(path.time*pace);
  for(const step of path.instructions)step.time=Math.round(step.time*pace);
}
// The stretch of the line on which a day may end: between the days next to it.
function daySpan(request,profile,day,name) {
  const ends=[0,...nightsOf(request).map(p=>profile.along[p.lineIndex]),profile.length];
  const span=[ends[day-1]+DAY_APART_METERS,ends[day+1]-DAY_APART_METERS];
  if(!(span[1]>span[0]))throw new EditKept('day_order',name);
  return span;
}
// The same route with another end for one day. The points stay in the order of the walk.
function withNight(request,day,night) {
  const old=request.points.indexOf(nightsOf(request)[day-1]),points=request.points.filter((_,i)=>i!==old);
  const position=points.findIndex((p,i)=>i>0&&p.lineIndex>=night.lineIndex);
  points.splice(position,0,{...night,kind:'night'});
  // Which legs were free is only known to the app before a change by words.
  return {...request,points,openLegs:[]};
}
const withoutPoint=(request,index)=>({...request,points:request.points.filter((_,i)=>i!==index)});
// The way to a stop that is no longer wanted is free.
function withoutStop(request,index) {
  return {...withoutPoint(request,index),
    openLegs:[...new Set([...request.openLegs.filter(i=>i<index-1),index-1,...request.openLegs.filter(i=>i>index).map(i=>i-1)])]};
}
// The next command starts from the route the one before it returned.
function following(request,result) {
  return {...request,line:result.path.points.coordinates,points:result.points,openLegs:[],
    before:{distanceMeters:result.path.distance,ascentMeters:result.path.ascend,durationSeconds:result.path.time/1000,hikeRating:Math.max(request.before.hikeRating??0,highestSac(result.path))}};
}
