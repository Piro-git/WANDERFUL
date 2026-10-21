import {distanceMeters} from '../../src/dynamicResearch/places.js';
import {assessAccess} from '../../src/dynamicResearch/access.js';

// Synthetic finite path network, NOT a historical provider response. Every leg
// below is fixed test input. The test router assembles these supplied legs; no
// production code gets a graph, coordinates from the model, or invented paths.
export function circuitFixture({latitude=40,longitude=-105,spur=true,missed=false}={}) {
  const now=Date.now(),stamp=new Date(now).toISOString();
  const coords={1:{latitude,longitude},2:{latitude,longitude:longitude+0.025},
    3:{latitude:latitude+0.025,longitude:longitude+0.025},4:{latitude:latitude+0.025,longitude},
    5:{latitude,longitude:longitude+0.035}};
  const elements=Object.entries(coords).map(([id,c])=>({type:'node',id:Number(id),lat:c.latitude,lon:c.longitude,
    version:1,timestamp:stamp,tags:{}}));
  for(const [id,nodes] of [[10,[1,2]],[11,[2,3]],[12,[3,4]],[13,[4,1]],[14,[2,5]]])elements.push({type:'way',id,nodes,tags:{highway:'path',foot:'yes'},version:1,timestamp:stamp});
  const id=spur?5:3;
  const place={id:`osm:node:${id}`,name:'Synthetic ridge',coordinate:coords[id],category:'viewpoint',commonsFile:'Fixture.jpg',
    source:{provider:'openstreetmap',url:`https://www.openstreetmap.org/node/${id}`,version:1,license:'ODbL-1.0',snapshotAt:stamp,retrievedAt:stamp,updatedAt:stamp},facts:[],limitations:['Synthetic source fixture; current access unverified.']};
  const places=[place];
  if(missed)places.unshift({...place,id:'osm:node:6',name:'Synthetic optional missed target',coordinate:{latitude:latitude+0.0011,longitude:longitude+0.0125},commonsFile:null});
  const access=assessAccess(places,{osm3s:{timestamp_osm_base:stamp},elements},{now});
  places.forEach((p,i)=>p.access=access[i]);
  const legs={
    '1-2':[1,2],'1-3':[1,2,3],'1-4':[1,4],'1-5':[1,2,5],
    '2-3':[2,3],'2-4':[2,1,4],'2-5':[2,5],
    '3-4':[3,4],'3-5':[3,2,5],'4-5':[4,1,2,5]
  };
  const nodeID=point=>Number(Object.entries(coords).find(([,c])=>c.latitude===point.latitude&&c.longitude===point.longitude)?.[0]??6);
  const response=points=>{
    const ids=points.map(nodeID),path=[];
    for(let i=1;i<ids.length;i++){
      const a=ids[i-1]===6?2:ids[i-1],b=ids[i]===6?2:ids[i];
      const leg=a===b?[a]:(a<b?legs[`${a}-${b}`]:[...legs[`${b}-${a}`]].reverse());
      path.push(...leg.slice(i===1?0:1).map(id=>coords[id]));
    }
    const distance=path.slice(1).reduce((s,p,i)=>s+distanceMeters(path[i],p),0),time=Math.round(distance*1000);
    const geom=p=>({type:'LineString',coordinates:p.map(c=>[c.longitude,c.latitude])});
    return {provider:'graphhopper',snapped_waypoints:geom(ids.map(id=>coords[id===6?2:id])),paths:[{
      distance,time,ascend:100,descend:100,points:geom(path),instructions:[{text:'Synthetic path',distance,time,interval:[0,path.length-1],sign:0}],
      details:{road_class:[[0,path.length-1,'path']],surface:[],hike_rating:[]}}]};
  };
  const loop=[1,2,...(spur?[5,2]:[]),3,4,1].map(id=>coords[id]);
  const target=loop.slice(1).reduce((s,p,i)=>s+distanceMeters(loop[i],p),0)/1000;
  return {coords,elements,places,response,request:{prompt:'A loop with a real named highlight.',anchor:coords[1],end:null,
    intent:{activityType:'hiking',routeType:'loop',targetDistanceKm:target,difficulty:null},constraints:{hardAvoidances:[]},
    preferences:{desiredFeatures:['viewpoint']}}};
}
