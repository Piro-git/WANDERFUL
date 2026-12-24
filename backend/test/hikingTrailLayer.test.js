import test from 'node:test';
import assert from 'node:assert/strict';
import {assessNearbyTargets,nearbyTrailLines} from '../src/dynamicResearch/access.js';

const now=Date.now(),timestamp=new Date(now).toISOString();
const node=id=>({type:'node',id,version:1,timestamp,lat:50,lon:10+id/1000});
const way=(id,nodes,tags={})=>({type:'way',id,version:2,timestamp,nodes,tags:{highway:'path',...tags}});
const read=(elements,activityType='hiking')=>{
  const trailLines=new Map();
  assessNearbyTargets([{id:'osm:node:1',coordinate:{latitude:50,longitude:10}}],
    {osm3s:{timestamp_osm_base:timestamp},elements},{now,activityType,trailLines});
  return trailLines;
};
test('nearby trails preserve real vertices and split at missing or blocked nodes',()=>{
  const lines=read([node(1),node(2),node(4),node(5),{...node(6),tags:{barrier:'gate'}},node(7),node(8),
    way(100,[1,2,3,4,5,6,7,8])]);
  assert.deepEqual([...lines.values()].map(l=>l.points.map(p=>p[0])),[[10.001,10.002],[10.004,10.005],[10.007,10.008]]);
  assert.equal(nearbyTrailLines(lines,[[10,50],[10.01,50]]).length,3);
  assert.deepEqual(nearbyTrailLines(lines,[[11,51],[11.01,51]]),[]);
});
test('private, conditional and street geometry never populate the hiking layer',()=>{
  const elements=[node(1),node(2),way(1,[1,2],{access:'private'}),way(2,[1,2],{foot:'no'}),
    way(3,[1,2],{'foot:conditional':'no @ night'}),way(4,[1,2],{highway:'residential'}),way(5,[1,2],{highway:'track'})];
  assert.deepEqual([...read(elements).keys()],['5.0']);
  assert.equal(read(elements,'biking').size,0);
});
test('large trail layers stay within both geometry budgets',()=>{
  const lines=read([...Array.from({length:20},(_,i)=>node(i+1)),...Array.from({length:150},(_,i)=>way(i+1,Array.from({length:20},(_,j)=>j+1)))]);
  const shown=nearbyTrailLines(lines,[[10,50],[10.01,50]]);
  assert.equal(shown.length,40);
  assert.equal(shown.flatMap(l=>l.points).length,800);
});
