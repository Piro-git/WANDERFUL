import test from 'node:test';
import assert from 'node:assert/strict';
import {junctionCircuits} from '../src/dynamicResearch/circuitRouting.js';
import {distanceMeters} from '../src/dynamicResearch/places.js';
import {loopNetworks,connectedTurns} from '../src/dynamicResearch/loopTopology.js';

const request=anchor=>({anchor,allowJunctionLoop:true,intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:5},
  understanding:{wishes:['forest'],mustVisitPlaces:[],companions:[]}});
function turns(anchor) {
  const rad=Math.PI/180;
  const points=[];
  for(const d of [780,980,1250,1510,1720])for(let i=0;i<16;i++) {
    const a=rad*(i*22.5+10);
    const latitude=anchor.latitude+d*Math.cos(a)/111200;
    const longitude=(anchor.longitude+d*Math.sin(a)/(111200*Math.cos(rad*anchor.latitude))+540)%360-180;
    points.push({id:d+'-'+i,trailJunction:true,coordinate:{latitude,longitude}});
  }
  return points;
}
const perimeter=(anchor,[a,b])=>distanceMeters(anchor,a.coordinate)+distanceMeters(a.coordinate,b.coordinate)+distanceMeters(b.coordinate,anchor);

for(const anchor of [{latitude:-33,longitude:18},{latitude:0,longitude:179.999},{latitude:67,longitude:-151}]) {
  test('measured misses adapt the next loop without moving the anchor at '+JSON.stringify(anchor),()=>{
    const r=request(anchor),p=turns(anchor);
    const [first]=junctionCircuits(r,p);
    const size=perimeter(anchor,first.stops);
    for(const distance of [3500,7300,6454]) {
      const history=[{...first,distance,perimeter:size}];
      const [next]=junctionCircuits(r,p,history);
      const delta=perimeter(anchor,next.stops)-size;
      assert.ok(distance<5000?delta>100:delta< -100);
      assert.ok(next.stops.every(x=>p.includes(x)));
      assert.equal(junctionCircuits(r,[...p].reverse(),history)[0].key,next.key);
    }
    const [retry]=junctionCircuits(r,p,[{...first,retrace:true}]);
    assert.ok(retry.stops.every(x=>first.stops.every(y=>distanceMeters(x.coordinate,y.coordinate)>600)));
    assert.equal(r.intent.targetDistanceKm,5);
  });
}

test('connected turns get a chance even when dense sectors contain closer unconnected turns',()=>{
  const anchor={latitude:45,longitude:10},r=request(anchor),p=turns(anchor);
  const graph=new Map(p.map(point=>[point.id,{coordinate:point.coordinate,edges:new Map()}]));
  const origin={coordinate:anchor,edges:new Map()};
  graph.set('start',origin);
  for(const point of p)loopNetworks.set(point,graph);
  const ids=['980-1','980-5'];
  for(const id of ids) {
    origin.edges.set(id,1000);
    graph.get(id).edges.set('start',1000);
  }
  assert.equal(connectedTurns(anchor,p).size,3);
  assert.deepEqual(new Set(junctionCircuits(r,p)[0].stops.map(x=>x.id)),new Set(ids));
  origin.edges.clear();
  assert.ok(junctionCircuits(r,p).length);
});
