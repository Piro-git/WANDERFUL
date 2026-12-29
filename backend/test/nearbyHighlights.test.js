import {test} from 'node:test';
import assert from 'node:assert/strict';
import {nearbyHighlights} from '../src/dynamicResearch/nearbyHighlights.js';
import {planDynamicResearch} from '../src/dynamicResearch/planner.js';

const anchor={latitude:51,longitude:10},end={latitude:51,longitude:10.5};
const request={prompt:'Dreitägige Wanderung',anchor,end,intent:{activityType:'hiking',routeType:'pointToPoint'},
  understanding:{mustVisitPlaces:[],wishes:[],companions:[],wishKinds:['peak']}};
const place=i=>({id:'osm:node:'+i,name:'Hill '+i,coordinate:{latitude:51,longitude:10+i/100},
  category:i===9?'peak':'viewpoint',source:{provider:'openstreetmap',url:'https://www.openstreetmap.org/node/'+i}});
const all=Array.from({length:48},(_,i)=>place(i+1));
const measured={accepted:true,statistics:{distanceMeters:35000},limitations:[],
  path:{points:{coordinates:[[10,51],[10.5,51]]}}};

test('measured distance and multi-day budgets include all routed highlights without filling quotas',()=>{
  const stops=all.slice(0,3);
  for(const [km,days,count] of [[5,null,3],[15,null,5],[30,null,7],[45,3,12],[120,7,28]]) {
    const route={...measured,statistics:{distanceMeters:km*1000}};
    const extra=nearbyHighlights(request,days,route,stops,[...all].reverse(),new Map()).nearbyHighlights??[];
    assert.equal(extra.length+stops.length,count);
    assert.ok(extra.every((p,i)=>!i||extra[i-1].coordinate.longitude<p.coordinate.longitude));
    if(count>3)assert.ok(extra.some(p=>p.category==='peak'));
  }
  assert.deepEqual(nearbyHighlights(request,7,measured,stops,stops,new Map()),{});
});

test('rejects far, duplicate, excluded, failed, shaping and unresolved mandatory places',()=>{
  const far={...place(5),coordinate:{latitude:51.001,longitude:10.05}};
  const records=[place(1),{...place(2),name:'Hill 1'},place(3),place(4),far,
    {...place(6),access:{state:'excluded'}},place(7),{...place(8),routingRole:'shaping'},place(9)];
  const trip={...request,understanding:{...request.understanding,mustVisitPlaces:['Hill 4']}};
  const r=nearbyHighlights(trip,3,{...measured,circuitEvidence:{shapingTargets:[place(7)]}},[place(1)],records,new Set([place(3).id]));
  assert.deepEqual(r.nearbyHighlights.map(p=>p.name),['Hill 9']);
  assert.deepEqual(nearbyHighlights({...request,intent:{activityType:'biking'}},3,measured,[],all,new Map()),{});
});

test('additional map records never consume routing points or become visits, even on archive failure',async()=>{
  for(const offline of [false,true]) {
    const stops=all.slice(0,3),ids=stops.map(p=>p.id);
    let calls=0;
    const r=await planDynamicResearch(request,{planHikingTrips:true,search:async()=>stops,
      highlightLookup:async()=>{if(offline)throw Error('offline');return all;},
      interact:async()=>({steps:[{type:'function_call',name:'route_itinerary',id:'r',arguments:{placeIds:ids,requiredPlaceIds:ids}}]}),
      route:async({places})=>{calls++;assert.deepEqual(places.map(p=>p.id),ids);
        return {...measured,stopVisits:ids.map(placeId=>({placeId,targetReached:true}))};}});
    assert.equal(calls,1);
    assert.equal(r.nearbyHighlights?.length,offline?undefined:9);
    assert.deepEqual(r.stopVisits.map(v=>v.placeId),ids);
    assert.deepEqual(r.places.map(p=>p.id),ids);
  }
});

test('a client that shows the distance also gets places a short detour away, areas and somewhere to eat',()=>{
  const wide={...request,clientFeatures:['hiking_providers','trail_highlights']},trip={...measured,statistics:{distanceMeters:15000}};
  const at=(i,category,north,type='node')=>({...place(i),id:`osm:${type}:${i}`,name:category+' '+i,category,
    coordinate:{latitude:51+north/111195,longitude:10+i/100},source:{provider:'openstreetmap',url:`https://www.openstreetmap.org/${type}/${i}`}});
  const records=[at(2,'viewpoint',150),at(4,'castle',250,'way'),at(6,'food',200),at(8,'food',20),at(10,'food',20),at(12,'spring',40),at(14,'lake',350,'way'),at(16,'campsite',10)];
  assert.deepEqual(nearbyHighlights(wide,null,trip,[],records,new Map()).nearbyHighlights.map(p=>p.name),['viewpoint 2','castle 4','food 8','food 10','spring 12']);
  assert.deepEqual(nearbyHighlights(request,null,trip,[],records,new Map()),{});
  const forged={...at(2,'castle',10,'way'),source:{provider:'openstreetmap',url:'https://www.openstreetmap.org/node/2'}};
  assert.deepEqual(nearbyHighlights(wide,null,trip,[],[forged],new Map()),{});
});
