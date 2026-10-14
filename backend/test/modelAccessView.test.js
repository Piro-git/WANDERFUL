import test from 'node:test';
import assert from 'node:assert/strict';
import {mappedAccessModelContext,qualityModelContext} from '../src/dynamicResearch/modelAccessView.js';
const source={id:'osm:way:70',url:'https://www.openstreetmap.org/way/70',version:2,updatedAt:'2020-01-01T00:00:00Z',snapshotAt:'2026-10-14T00:00:00Z',retrievedAt:'2026-10-14T00:01:00Z',nodeIds:[1,2,3],access:'permissive',activityAccess:'yes'};
const target={kind:'poi',osmId:'osm:node:1',coordinate:{latitude:40,longitude:-105},relationship:'same_osm_node',straightLineOffsetMeters:0,remainingWalkMeters:null,poiVisitConfirmed:false};
const place=(id=1)=>({id:`osm:node:${id}`,name:'Mapped '+id,category:'viewpoint',coordinate:{latitude:40,longitude:-105},source:{provider:'openstreetmap',url:`https://www.openstreetmap.org/node/${id}`,version:1},facts:[{code:'mapped_category',value:'viewpoint'}],limitations:['No current access guarantee.'],access:{schemaVersion:1,placeId:`osm:node:${id}`,state:'documented',reason:'mapped_point_connected',checkedAt:'2026-10-14T00:01:00Z',evidence:[structuredClone(source)],target:{...structuredClone(target),osmId:`osm:node:${id}`}}});

test('shared topology is referenced once with complete source identity and permission metadata',()=>{
 const original=[place(),place(2)],before=structuredClone(original),v=mappedAccessModelContext(original);
 assert.equal(v.accessSources.length,1);assert.deepEqual(v.access[0].access.evidenceRefs,v.access[1].access.evidenceRefs);
 const {nodeIds,...metadata}=source;assert.deepEqual(v.accessSources[0],{ref:'access-source-1',...metadata});
 for(let i=0;i<2;i++){const {evidence,...assessment}=original[i].access;assert.deepEqual(v.access[i].access,{...assessment,evidenceRefs:['access-source-1']});}
 assert.deepEqual(original,before);assert.ok(!JSON.stringify(v).includes('nodeIds'));
});

test('changed versions, permission and topology remain separate observations of the same ID',()=>{
 const records=[place(),place(2),place(3),place(4)];records[1].access.evidence[0].version++;records[2].access.evidence[0].activityAccess='no';records[3].access.evidence[0].nodeIds=[4,5,6];
 const v=mappedAccessModelContext(records);assert.equal(v.accessSources.length,4);assert.equal(new Set(v.access.map(p=>p.access.evidenceRefs[0])).size,4);assert.deepEqual(records[3].access.evidence[0].nodeIds,[4,5,6]);
});

for(const [state,reason] of [['unknown','source_identity_changed'],['unknown','conditional_access'],['unknown','source_unavailable'],['excluded','explicit_access_restriction']])test('model retains conservative access assessment: '+reason,()=>{
 const p=place();Object.assign(p.access,{state,reason,target:null});const v=mappedAccessModelContext([p]);assert.equal(v.access[0].access.state,state);assert.equal(v.access[0].access.reason,reason);assert.equal(v.access[0].access.target,null);assert.equal(v.accessSources[0].activityAccess,'yes');
});

test('mapped entrance stays distinct from source center and never becomes a confirmed visit',()=>{
 const p=place();p.id=p.access.placeId='osm:way:8';p.coordinate={latitude:40.003,longitude:-105.002};p.access.reason='mapped_entrance_connected';p.access.target={...target,kind:'entrance',relationship:'entrance_node_on_poi_boundary',straightLineOffsetMeters:370};
 const v=mappedAccessModelContext([p]);assert.deepEqual(v.access[0].access.target,p.access.target);assert.equal(v.access[0].access.target.poiVisitConfirmed,false);assert.equal(v.access[0].access.target.remainingWalkMeters,null);assert.notDeepEqual(v.access[0].access.target.coordinate,p.coordinate);
});

test('quality receives all semantic evidence while validation retains full immutable context',()=>{
 const selected=[place()],other=place(2);const request={prompt:'Original request',intent:{routeType:'pointToPoint'},constraints:{maximumDistanceKm:12,hardAvoidances:['majorRoads']},requiredPlaceIds:[selected[0].id]};
 const context={request,selectedPlaces:selected,consideredPlaces:[...selected,other],discoveredPlaces:[...selected,other],webResearch:{blocks:[{source:'untrusted but retained',text:'Full source evidence'}]},localConditions:{notices:[{state:'unknown',reason:'uncertain'}]},stopVisits:[{placeId:selected[0].id,poiVisitConfirmed:false}],limitations:['Check current conditions.'],canRevise:false};
 const before=structuredClone(context),v=qualityModelContext(context);
 for(const key of ['request','webResearch','localConditions','stopVisits','limitations','canRevise'])assert.deepEqual(v[key],context[key]);
 for(const key of ['selectedPlaces','consideredPlaces','discoveredPlaces'])for(let i=0;i<context[key].length;i++){const {access,...full}=context[key][i],{access:model,...projected}=v[key][i];assert.deepEqual(projected,full);assert.equal(model.state,access.state);assert.deepEqual(model.target,access.target);assert.ok(model.evidenceRefs.every(ref=>v.accessSources.some(s=>s.ref===ref)));}
 assert.deepEqual(context,before);assert.deepEqual(context.selectedPlaces[0].access.evidence[0].nodeIds,[1,2,3]);assert.ok(!JSON.stringify(v).includes('nodeIds'));
});


test('cumulative model snapshots keep existing source refs stable as new candidates are added',()=>{
 const first=place(),second=place(2);second.access.evidence.push({...source,id:'osm:way:71',url:'https://www.openstreetmap.org/way/71'});
 const before=mappedAccessModelContext([first]),after=mappedAccessModelContext([first,second]);
 assert.deepEqual(after.access[0],before.access[0]);assert.deepEqual(after.accessSources[0],before.accessSources[0]);assert.equal(after.accessSources.length,2);
});
