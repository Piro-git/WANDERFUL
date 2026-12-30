import {legBoundaries} from './legRepair.js';
import {distanceMeters} from './places.js';
import {CORRIDOR,corridorGraph} from './trailways.js';
import {MAX_LOOP_PINS} from '../routing/hikingProviders.js';
import {ROAD,STREET,WALKWAY,pathTo,pinsAlong,reach,roadside,sacScale,walkGraph} from './walkingLoops.js';

// A router joins the stops of a loop by the cheapest way, so it often comes back
// the way it went. Keep its measured line, take the leg that repeats most and
// find another way for it in the mapped walking network. The router then
// measures that proposal, and the better of both routes stays.
export const RETURN_LIMITS=Object.freeze({settled:8000000,turns:24,
  minimumRepeat:300,maximumRepeat:0.45,growth:1.5,extraMeters:2000,pinMeters:300,reachMeters:9000});
// What one more metre on a way already walked may cost in other metres.
const AGAIN=[1.5,2.5,4,10];
const detour=roadside({[WALKWAY]:1.15,[STREET]:1.4,[ROAD]:2.2},1);

const point=([longitude,latitude])=>({longitude,latitude});
const cell=p=>[Math.round((p.longitude+180)*1e5),Math.round((p.latitude+90)*1e5)];
// Lays a measured line over the network. Both come from OpenStreetMap, so the
// line passes the same nodes. Returns the node of every stop and the connections
// each leg follows. Parts the network does not know are added to it, and the
// connection a stop lies on is cut there. The network belongs to this request.
export function layOver(graph,coordinates,bounds) {
  const index=new Map(graph.nodes.map((node,i)=>[cell(node.coordinate).join(),i])),work={left:RETURN_LIMITS.settled};
  const find=c=>{
    const [x,y]=cell(point(c));
    for(const dx of [0,-1,1])for(const dy of [0,-1,1]) {
      const node=index.get((x+dx)+','+(y+dy));
      if(node!==undefined)return node;
    }
  };
  const link=(a,b,meters,like={})=>{
    const id=graph.edges.push({kind:0,wood:0.5,traffic:0,...like,a,b,meters,out:Math.max(1,meters),back:Math.max(1,meters)})-1;
    graph.nodes[a].edges.push(id);graph.nodes[b].edges.push(id);
    return id;
  };
  const stops=bounds.map(i=>{
    const known=find(coordinates[i]);
    if(known!==undefined)return known;
    const node=graph.nodes.push({id:'stop:'+i,coordinate:point(coordinates[i]),edges:[]})-1;
    index.set(cell(point(coordinates[i])).join(),node);
    return node;
  });
  const legs=bounds.slice(1).map((end,leg)=>{
    const used=new Set(),visited=[{node:stops[leg],along:0}];
    let along=0;
    for(let i=bounds[leg]+1;i<=end;i++) {
      along+=distanceMeters(point(coordinates[i-1]),point(coordinates[i]));
      const node=i===end?stops[leg+1]:find(coordinates[i]);
      if(node===undefined||visited.at(-1).node===node)continue;
      // A nearby node of another way can sit between two nodes of this one.
      const known=visited.slice(-4).reverse().some(last=>{
        const meters=along-last.along,slack=Math.max(6,meters*0.03);
        const tree=reach(graph,[[last.node,0]],meters+slack,work,0,{until:node});
        if(!(Math.abs((tree?.meters.get(node)??Infinity)-meters)<=slack))return false;
        for(const id of pathTo(graph,tree,node))used.add(id);
        return true;
      });
      if(!known)used.add(link(visited.at(-1).node,node,along-visited.at(-1).along));
      visited.push({node,along});
    }
    return used;
  });
  // A stop on the way between two junctions: the line knows one side of it.
  for(const stop of new Set(stops))if(graph.nodes[stop].id.startsWith('stop:'))for(const id of [...graph.nodes[stop].edges]) {
    const {a,b,meters}=graph.edges[id],near=a===stop?b:a,here=graph.nodes[stop].coordinate;
    let best=null;
    for(const other of graph.nodes[near].edges) {
      const e=graph.edges[other],far=e.a===near?e.b:e.a,rest=e.meters-meters;
      if(other===id||far===stop||rest<5)continue;
      const spare=rest-distanceMeters(here,graph.nodes[far].coordinate);
      if(spare>=-10&&spare<=30+rest*0.4&&!(spare>=best?.spare))best={other,far,rest,spare};
    }
    if(!best)continue;
    const {kind,wood}=graph.edges[best.other];
    Object.assign(graph.edges[id],{kind,wood});
    if(!graph.nodes[stop].edges.some(e=>[graph.edges[e].a,graph.edges[e].b].includes(best.far)))link(stop,best.far,best.rest,{kind,wood});
    for(const end of [near,best.far])graph.nodes[end].edges=graph.nodes[end].edges.filter(e=>e!==best.other);
  }
  return {stops,legs};
}

const length=(graph,ids)=>[...ids].reduce((sum,id)=>sum+graph.edges[id].meters,0);

// `points` are the start, the stops in order and the start again. Returns the leg
// to replace and the connections of its new way, or null to leave the route alone.
export function returnWay(graph,{coordinates,bounds,points,distance,target=null,maximum=Infinity,maximumSac=2,gentle=false}) {
  const {stops,legs:walked}=layOver(graph,coordinates,bounds),meters=bounds.slice(1).map((end,i)=>{
    let sum=0;
    for(let k=bounds[i]+1;k<=end;k++)sum+=distanceMeters(point(coordinates[k-1]),point(coordinates[k]));
    return sum;
  });
  const again=walked.map((own,i)=>[...own].filter(id=>walked.some((other,k)=>k!==i&&other.has(id))));
  const repeated=again.map(ids=>length(graph,ids)),most=Math.max(...repeated);
  const short=target!==null&&distance<target*0.85;
  if(most<RETURN_LIMITS.minimumRepeat&&!short)return null;
  // Of equal legs the last one, usually the way home.
  const leg=most<RETURN_LIMITS.minimumRepeat?meters.length-1:repeated.findLastIndex(m=>m>=most*0.95);
  const taken=new Set(walked.flatMap((own,i)=>i===leg?[]:[...own])),others=distance-meters[leg];
  const work={left:RETURN_LIMITS.settled};
  const longest=Math.min(maximum,target===null?Math.max(distance*RETURN_LIMITS.growth,distance+RETURN_LIMITS.extraMeters):target*1.2)-others;
  if(!(longest>0))return null;
  const feel=(e,streets)=>detour(e)**streets*(1+0.1*(1-e.wood))*(sacScale(e.kind)>maximumSac||(gentle&&e.kind>ROAD)?20:1);
  const search=(from,to,used,factor,{home=false,streets=1}={})=>{
    const edges=new Set([...used].map(id=>graph.edges[id]));
    // Climbs and unloved ways cost up to several times their length.
    const tree=reach(graph,[[from,0]],longest*4,work,1,{home,dislike:e=>feel(e,streets)*(edges.has(e)?factor:1),...(to===null?{}:{until:to})});
    if(to===null||!tree)return tree;
    return tree.cost.has(to)?pathTo(graph,tree,to).reverse():null;
  };
  const [from,to]=[stops[leg],stops[leg+1]];
  let best=null;
  const consider=path=>{
    if(!path?.length)return;
    const own=new Set(),sum={meters:0,again:0,street:0,traffic:0,open:0};
    for(const id of path) {
      const e=graph.edges[id];
      sum.meters+=e.meters;
      if(taken.has(id)||own.has(id))sum.again+=e.meters;
      if(e.kind===STREET)sum.street+=e.meters;
      sum.traffic+=e.meters*e.traffic;
      sum.open+=e.meters*(1-e.wood);
      own.add(id);
    }
    const total=others+sum.meters;
    if(sum.meters>longest||(target!==null&&total<target*0.8))return;
    // Counts both directions, as the route check does. A shared stretch near the start or
    // up to a summit is normal, so the price grows with its share. The check rejects 45%.
    const repeat=2*sum.again/total;
    const cost=(target===null?0.6*Math.max(0,total-distance)/distance:Math.abs(total-target)/target)+
      2.5*repeat**2+10*Math.max(0,repeat-0.35)+(0.5*sum.street+1.5*sum.traffic+0.15*sum.open)/total;
    if(!best||cost<best.cost)best={leg,path,cost,meters:total,again:sum.again};
  };
  for(const factor of AGAIN)for(const streets of [1,2])consider(search(from,to,taken,factor,{streets}));
  // Too short for the asked distance: walk out to a turn that makes up for it.
  if(target!==null&&(!best||best.meters<target*0.92)) {
    const out=search(from,null,taken,AGAIN[1]),home=search(to,null,taken,AGAIN[1],{home:true});
    if(out&&home) {
      const bins=new Map(),centre=points[leg];
      for(const [node,cost] of out.cost) {
        if(!home.cost.has(node)||graph.nodes[node].edges.length<3)continue;
        const total=others+out.meters.get(node)+home.meters.get(node),off=Math.abs(total-target)/target;
        if(off>0.12)continue;
        const {latitude,longitude}=graph.nodes[node].coordinate;
        const east=((longitude-centre.longitude+540)%360-180)*Math.cos(latitude*Math.PI/180);
        const part=out.meters.get(node)/(out.meters.get(node)+home.meters.get(node));
        const bin=(Math.floor((Math.atan2(east,latitude-centre.latitude)/Math.PI+1)*8)%16)*3+Math.min(2,Math.floor(part*3));
        const rank=(cost+home.cost.get(node))/(total-others)+off;
        if(!(rank>=bins.get(bin)?.rank))bins.set(bin,{node,rank});
      }
      for(const {node} of [...bins.values()].sort((a,b)=>a.rank-b.rank).slice(0,RETURN_LIMITS.turns)) {
        const first=pathTo(graph,out,node).reverse();
        const second=search(node,to,new Set([...taken,...first]),AGAIN[1]);
        if(second)consider([...first,...second]);
        if(work.left<0)break;
      }
    }
  }
  // A loop the route check would reject is not worth a request.
  return best&&2*best.again/best.meters<RETURN_LIMITS.maximumRepeat?best:null;
}

// Reads the walking network around the loop and turns the found way into points
// for each leg. Only approximate map areas are requested, never the route itself.
export function createReturnLookup({walks}) {
  if(!walks)return undefined;
  return async({path,points,target=null,...options},{signal}={})=>{
    const bounds=legBoundaries(path,points.length);
    if(!bounds||points.slice(1).reduce((sum,p,i)=>sum+distanceMeters(points[i],p),0)>CORRIDOR.maximumMeters)return null;
    const [start]=points,radius=Math.min(RETURN_LIMITS.reachMeters,(target??0)*0.45);
    let graph=null;
    if(radius>CORRIDOR.radii[0]&&points.every(p=>distanceMeters(start,p)<radius-1000))
      graph=await walks({anchors:[start],radius,signal}).then(walkGraph).catch(()=>null);
    graph??=await corridorGraph(walks,points,{signal});
    signal?.throwIfAborted();
    const found=graph&&returnWay(graph,{...options,points,bounds,target,coordinates:path.points.coordinates,distance:path.distance});
    if(!found)return null;
    // The other legs keep the way the router chose for them.
    const pins=points.slice(1).map((_,i)=>i===found.leg?pinsAlong(graph,found.path,MAX_LOOP_PINS+4-points.length,RETURN_LIMITS.pinMeters):[]);
    return pins.some(p=>p.length)?{pins,meters:found.meters}:null;
  };
}
