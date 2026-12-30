import {archivedForks} from './access.js';
import {circuitShapingPlaces} from './circuitRouting.js';
import {distanceMeters} from './places.js';
import {ROAD,STREET,WALKWAY,joinNetwork,pathTo,reach,roadside,sacScale,walkGraph} from './walkingLoops.js';

// Between two highlights the router takes the cheapest way, which is often a
// road. Hikers prefer a trail of similar length. Find that trail in the mapped
// walking network and the few forks on it that make the router follow it.
// Everything here is a proposal. The router measures it, and the measured
// routes are compared before one is used.
export const TRAILWAY_LIMITS=Object.freeze({forks:8,settled:8000000,joinMeters:400,
  spacingMeters:150,minimumGain:200,longer:1.12,candidates:32});
// How much further a hiker goes to stay off each kind of way. A paved walkway is
// often the pavement of a road, so it is no trail either.
const DETOUR={[WALKWAY]:1.3,[STREET]:1.6,[ROAD]:2.5},OPEN_LAND=0.1;
// Weight of one metre along such a way, and of one extra metre.
const BURDEN={[WALKWAY]:0.3,[STREET]:0.6,[ROAD]:1},EXTRA_METER=0.35;
const detour=roadside(DETOUR,1),burden=roadside(BURDEN,0);
// A change has to be worth a routing call: 5% of the hike, 300 to 1,000 m.
const worthwhile=meters=>Math.max(300,Math.min(1000,meters*0.05));

const streets=(graph,path)=>path.reduce((sum,id)=>{
  const edge=graph.edges[id];
  return sum+burden(edge)*edge.meters;
},0);
const length=(graph,path)=>path.reduce((sum,id)=>sum+graph.edges[id].meters,0);

// Trees from one end and back from the other. Their sum gives the cheapest way
// through every junction without another search.
function connect(graph,from,to,limit,work,options) {
  const out=reach(graph,from,limit,work,1,options),home=out&&reach(graph,to,limit,work,1,{...options,home:true});
  if(!home)return null;
  let best=null,cost=Infinity;
  for(const [node,c] of out.cost) {
    const total=c+(home.cost.get(node)??Infinity);
    if(total<cost){cost=total;best=node;}
  }
  if(best===null)return null;
  const through=node=>[...pathTo(graph,out,node).reverse(),...pathTo(graph,home,node)];
  return {cost,through,direct:through(best),covers:node=>out.cost.has(node)&&home.cost.has(node)};
}
function junctionsOn(graph,path) {
  const nodes=[];
  for(let i=1;i<path.length;i++) {
    const {a,b}=graph.edges[path[i-1]],next=graph.edges[path[i]];
    nodes.push(a===next.a||a===next.b?a:b);
  }
  return nodes;
}

// `points` are start, highlights in order and destination. `usable` tells which
// junctions have checked map evidence. Returns forks with the leg they belong to.
export function trailwayForks(graph,{points,usable,maximum=TRAILWAY_LIMITS.forks,maximumSac=2,gentle=false}) {
  const work={left:TRAILWAY_LIMITS.settled};
  const joins=points.map(p=>joinNetwork(graph,p,TRAILWAY_LIMITS.joinMeters));
  if(points.length<2||joins.some(j=>!j))return null;
  const dislike=e=>detour(e)*(1+OPEN_LAND*(1-e.wood))*
    (sacScale(e.kind)>maximumSac||(gentle&&e.kind>ROAD)?20:1);
  const segments=[];
  for(let leg=0;leg<points.length-1;leg++) {
    const chord=distanceMeters(points[leg],points[leg+1]);
    const wanted=connect(graph,joins[leg],joins[leg+1],chord*8+4000,work,{dislike});
    if(!wanted)return null;
    // The router reaches every junction of the wanted way at no more than this cost.
    const limit=wanted.direct.reduce((sum,id)=>sum+Math.max(graph.edges[id].out,graph.edges[id].back),0)*1.05+2*TRAILWAY_LIMITS.joinMeters;
    const now=connect(graph,joins[leg],joins[leg+1],limit,work);
    if(!now)return null;
    segments.push({leg,from:joins[leg],to:joins[leg+1],limit,now,path:now.direct,
      ends:[points[leg],points[leg+1]],options:junctionsOn(graph,wanted.direct)});
  }
  const total=measured=>segments.reduce((sum,s)=>sum+measured(graph,s.path),0);
  const before={meters:total(length),streets:total(streets)};
  const propose=segment=>{
    const {now,path,ends,options}=segment,at=node=>graph.nodes[node].coordinate;
    const open=options.filter(n=>usable(graph.nodes[n].id)&&now.covers(n)&&
      ends.every(e=>distanceMeters(e,at(n))>TRAILWAY_LIMITS.spacingMeters));
    const step=Math.max(1,open.length/TRAILWAY_LIMITS.candidates);
    segment.best=null;
    for(let i=step/2;i<open.length;i+=step) {
      const node=open[Math.floor(i)],through=now.through(node);
      const gain=streets(graph,path)-streets(graph,through)-EXTRA_METER*(length(graph,through)-length(graph,path));
      if(gain>=TRAILWAY_LIMITS.minimumGain&&!(gain<=segment.best?.gain))segment.best={node,gain};
    }
  };
  segments.forEach(propose);
  let forks=0;
  while(forks<maximum) {
    const at=segments.reduce((best,s,i)=>s.best&&!(s.best.gain<=segments[best]?.best.gain)?i:best,-1);
    if(at<0)break;
    const {leg,from,to,limit,ends,options,best:{node}}=segments[at],join=[[node,0]],middle=graph.nodes[node].coordinate;
    const cut=options.indexOf(node);
    const halves=[[from,join,[ends[0],middle],options.slice(0,cut)],[join,to,[middle,ends[1]],options.slice(cut+1)]]
      .map(([a,b,e,o])=>({leg,from:a,to:b,limit,ends:e,options:o,now:connect(graph,a,b,limit,work)}));
    if(halves.some(h=>!h.now))break;
    for(const half of halves){half.path=half.now.direct;propose(half);}
    halves[1].fork=node;
    if(segments[at].fork!==undefined)halves[0].fork=segments[at].fork;
    segments.splice(at,1,...halves);
    forks++;
  }
  const after={meters:total(length),streets:total(streets)};
  if(!forks||before.streets-after.streets<worthwhile(before.meters)||after.meters>before.meters*TRAILWAY_LIMITS.longer)return null;
  return {forks:segments.filter(s=>s.fork!==undefined).map(s=>({id:graph.nodes[s.fork].id,leg:s.leg})),before,after};
}

// Positions along the straight lines between the points, close enough together
// that the circles read around them overlap.
function corridor(points,spacing) {
  const anchors=[points[0]];
  for(let i=1;i<points.length;i++) {
    const [a,b]=[points[i-1],points[i]],steps=Math.max(1,Math.ceil(distanceMeters(a,b)/spacing));
    const turn=(b.longitude-a.longitude+540)%360-180;
    for(let k=1;k<=steps;k++)anchors.push({latitude:a.latitude+(b.latitude-a.latitude)*k/steps,
      longitude:(a.longitude+turn*k/steps+540)%360-180});
  }
  return anchors;
}
export const CORRIDOR=Object.freeze({spacingMeters:3000,batch:3,parallel:4,maximumMeters:90000,radii:[4000,2500,1500]});

function corridorReader(points) {
  const anchors=corridor(points,CORRIDOR.spacingMeters),batches=[];
  for(let i=0;i<anchors.length;i+=CORRIDOR.batch)batches.push(anchors.slice(i,i+CORRIDOR.batch));
  // The first read also loads the shared index.
  return async read=>{
    const found=await read(batches[0]);
    for(let i=1;i<batches.length;i+=CORRIDOR.parallel)
      found.push(...(await Promise.all(batches.slice(i,i+CORRIDOR.parallel).map(read))).flat());
    return found;
  };
}
export async function corridorGraph(walks,points,{signal}={}) {
  const readAll=corridorReader(points);
  // A dense network can exceed the size limit. A narrower corridor may fit.
  for(const radius of CORRIDOR.radii) {
    const graph=walkGraph(await readAll(batch=>walks({anchors:batch,radius,signal})));
    if(graph)return graph;
  }
  return null;
}

// Reads the walking network and the checked forks along one itinerary. Only
// approximate map areas are requested, never the itinerary itself.
export function createTrailwayLookup({walks,archive}) {
  if(!walks||!archive)return undefined;
  const forksNear=archivedForks(archive);
  return async({points,maximumSac,gentle},{signal}={})=>{
    if(points.slice(1).reduce((sum,p,i)=>sum+distanceMeters(points[i],p),0)>CORRIDOR.maximumMeters)return null;
    const targets=corridorReader(points)(batch=>forksNear(batch,{signal,radius:CORRIDOR.radii[0]}));
    targets.catch(()=>{});
    const graph=await corridorGraph(walks,points,{signal});
    if(!graph)return null;
    const known=new Map(circuitShapingPlaces([{access:{routingTargets:await targets}}],'hiking')
      .filter(p=>p.trailJunction).map(p=>[p.id,p]));
    signal?.throwIfAborted();
    const found=trailwayForks(graph,{points,usable:id=>known.has(id),maximumSac,gentle});
    return found&&{...found,forks:found.forks.map(({id,leg})=>({leg,place:known.get(id)}))};
  };
}
