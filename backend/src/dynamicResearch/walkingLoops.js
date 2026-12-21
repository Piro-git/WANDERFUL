import {distanceMeters} from './places.js';

// Request-local walking network from published map tiles. It only decides which
// turns are worth a routing call. Lengths, geometry and access always come from
// the router, and nothing here is shown to the user.
export const walkGraphs=new WeakMap();

// Way kinds written by scripts/osm-junctions/build_terrain.py: trail, paved or
// urban walkway, quiet street, busy road, steps, graded mountain path.
// The router's own preferences are unknown and hills are not in these tiles. A
// loop is therefore checked as if the router took the shortest way, preferred
// trails, or preferred firm and level ways. It has to work in every case.
const ROUTERS=[[1,1,1,1,1.1,2],[1,1.1,1.5,2,1.3,1.5],[1.3,1,1,1,1.4,4]];
const KINDS=ROUTERS[0].length,STREET=2,ROAD=3,STEPS=4,DIFFICULT=5;
export const WALK_LIMITS=Object.freeze({nodes:60000,edges:160000,turns:96,settled:2500000,startMeters:250});

export function walkGraph(tiles) {
  const index=new Map(),nodes=[],edges=[],seen=new Set();
  for(const tile of tiles) {
    const local=tile.nodes.map(([id,x,y])=>{
      if(!index.has(id)) {
        index.set(id,nodes.length);
        nodes.push({id:'osm:node:'+id,coordinate:{latitude:y/1e5-90,longitude:x/1e5-180},edges:[]});
      }
      return index.get(id);
    });
    for(const [i,j,meters,kind,wood] of tile.edges) {
      const a=local[i],b=local[j];
      if(a===undefined||b===undefined||!(meters>0)||!Number.isInteger(kind)||kind<0||kind>=KINDS||!(wood>=0&&wood<=9))return null;
      // Both tiles of a crossing edge repeat it.
      const key=Math.min(a,b)+'|'+Math.max(a,b)+'|'+meters+'|'+kind;
      if(seen.has(key))continue;
      seen.add(key);
      nodes[a].edges.push(edges.length);
      nodes[b].edges.push(edges.length);
      edges.push({a,b,meters,kind,wood:wood/9});
      if(nodes.length>WALK_LIMITS.nodes||edges.length>WALK_LIMITS.edges)return null;
    }
  }
  return edges.length?{nodes,edges,plans:new Map(),index:new Map(nodes.map((n,i)=>[n.id,i]))}:null;
}

// Dijkstra with a binary heap. The caller supplies a shared work budget.
function reach(graph,from,limit,usable,work,weights) {
  const cost=new Map([[from,0]]),via=new Map(),done=new Set(),heap=[[0,from]];
  const push=item=>{
    let i=heap.push(item)-1;
    while(i) {
      const up=(i-1)>>1;
      if(heap[up][0]<=heap[i][0])break;
      [heap[up],heap[i]]=[heap[i],heap[up]];i=up;
    }
  };
  const pop=()=>{
    const top=heap[0],last=heap.pop();
    if(heap.length) {
      heap[0]=last;
      for(let i=0;;) {
        let next=2*i+1;
        if(next>=heap.length)break;
        if(next+1<heap.length&&heap[next+1][0]<heap[next][0])next++;
        if(heap[i][0]<=heap[next][0])break;
        [heap[next],heap[i]]=[heap[i],heap[next]];i=next;
      }
    }
    return top;
  };
  while(heap.length) {
    const [so,at]=pop();
    if(done.has(at))continue;
    done.add(at);
    for(const id of graph.nodes[at].edges) {
      if(--work.left<0)return null;
      const edge=graph.edges[id];
      if(!usable(edge))continue;
      const to=edge.a===at?edge.b:edge.a,next=so+edge.meters*weights[edge.kind];
      if(next>limit||next>=(cost.get(to)??Infinity))continue;
      cost.set(to,next);via.set(to,id);push([next,to]);
    }
  }
  return {from,cost,via};
}
function pathTo(graph,tree,to) {
  const path=[];
  for(let at=to;at!==tree.from;) {
    const id=tree.via.get(at),edge=graph.edges[id];
    path.push(id);
    at=edge.a===at?edge.b:edge.a;
  }
  return path;
}

function measure(graph,legs) {
  const walked=new Set();
  let meters=0,repeat=0,wood=0,street=0,road=0;
  for(const id of legs.flat()) {
    const e=graph.edges[id];
    meters+=e.meters;wood+=e.meters*e.wood;
    if(e.kind===STREET)street+=e.meters;
    if(e.kind===ROAD)road+=e.meters;
    if(walked.has(id))repeat+=e.meters;
    walked.add(id);
  }
  return {meters,walked,repeat:repeat/meters,wood:wood/meters,street:street/meters,road:road/meters};
}

// Every pair of turns, as the three legs each assumed router would connect.
function proposals(graph,anchor,turns,target,gentle) {
  const key=[anchor.latitude,anchor.longitude,target,gentle,turns.length,turns[0]?.id].join();
  if(graph.plans.has(key))return graph.plans.get(key);
  const usable=e=>!gentle||(e.kind!==STEPS&&e.kind!==DIFFICULT),work={left:WALK_LIMITS.settled};
  let start=-1,nearest=WALK_LIMITS.startMeters;
  for(const [i,node] of graph.nodes.entries()) {
    if(!node.edges.some(id=>usable(graph.edges[id])))continue;
    const d=distanceMeters(anchor,node.coordinate);
    if(d<nearest){nearest=d;start=i;}
  }
  const homes=start<0?[null]:ROUTERS.map(w=>reach(graph,start,target*0.8,usable,work,w));
  let found=[];
  if(!homes.includes(null)) {
    // Spread the search over directions and distances before comparing pairs.
    const bins=new Map();
    for(const p of turns) {
      const node=graph.index.get(p.id),away=homes[0].cost.get(node)/target;
      if(!(away>=0.14&&away<=0.5)||homes.some(h=>!h.cost.has(node)))continue;
      const east=((p.coordinate.longitude-anchor.longitude+540)%360-180)*Math.cos(anchor.latitude*Math.PI/180);
      const sector=Math.floor((Math.atan2(east,p.coordinate.latitude-anchor.latitude)/Math.PI+1)*8)%16;
      const bin=sector*3+(away<0.25?0:away<0.36?1:2);
      const around=graph.nodes[node].edges.map(id=>graph.edges[id]);
      // Several long arms, preferably through mapped woodland.
      const appeal=around.reduce((s,e)=>s+Math.min(e.meters,200)*(e.kind===0?1:0.3)*(1+e.wood),0);
      bins.set(bin,[...bins.get(bin)??[],{p,node,appeal}]);
    }
    const chosen=[...bins.values()].flatMap(list=>list.sort((a,b)=>b.appeal-a.appeal||a.p.id.localeCompare(b.p.id))
      .slice(0,2)).slice(0,WALK_LIMITS.turns);
    for(const [i,a] of chosen.entries()) {
      const trees=ROUTERS.map(w=>reach(graph,a.node,target*0.9,usable,work,w));
      // Out of budget. A partly compared set would favour some directions.
      if(trees.includes(null)){found=[];break;}
      const out=homes.map(h=>pathTo(graph,h,a.node));
      for(const b of chosen.slice(i+1)) {
        const direct=homes[0].cost.get(a.node)+(trees[0].cost.get(b.node)??Infinity)+homes[0].cost.get(b.node);
        if(direct>target*1.4||direct<target*0.6||trees.some(t=>!t.cost.has(b.node)))continue;
        const cases=ROUTERS.map((_,r)=>measure(graph,[out[r],pathTo(graph,trees[r],b.node),pathTo(graph,homes[r],b.node)]));
        const mean=k=>cases.reduce((s,c)=>s+c[k],0)/cases.length;
        found.push({stops:[a.p,b.p],cases,meters:mean('meters'),repeat:Math.max(...cases.map(c=>c.repeat)),
          spread:(Math.max(...cases.map(c=>c.meters))-Math.min(...cases.map(c=>c.meters)))/target,
          wood:mean('wood'),street:mean('street'),road:mean('road')});
      }
    }
  }
  graph.plans.set(key,found);
  return found;
}

const sharedPart=(graph,{cases:[a]},{cases:[b]})=>{
  let meters=0;
  for(const id of a.walked)if(b.walked.has(id))meters+=graph.edges[id].meters;
  return meters/a.meters;
};

// Up to three different loops, best first. Empty when the tiles do not reach a
// sensible loop, so the caller can use its earlier estimate.
export function walkingLoops({anchor,target,places,maximum=Infinity,gentle=false,forest=false,history=[]}) {
  const graph=walkGraphs.get(places[0]);
  if(!graph)return [];
  const all=proposals(graph,anchor,places.filter(p=>p.trailJunction&&graph.index.has(p.id)),target,gentle);
  const tried=history.map(h=>all.find(c=>c.stops.every((p,i)=>p.id===h.stops[i]?.id)));
  // Learn from the last measured length how far this estimate is off here.
  const last=history.findLastIndex((h,i)=>h.distance>0&&tried[i]);
  const scale=last<0?1:Math.max(0.8,Math.min(1.25,history[last].distance/tried[last].meters));
  const ranked=[];
  for(const loop of all) {
    const meters=loop.meters*scale,off=Math.abs(meters-target)/target;
    if(off>0.2||meters>maximum||loop.repeat>0.3||tried.includes(loop))continue;
    const again=Math.max(0,...tried.map((t,i)=>t?sharedPart(graph,loop,t)*(history[i].retrace?0.6:0.25):0));
    ranked.push({loop,cost:off+2*loop.repeat+loop.spread+0.5*loop.street+loop.road+(forest?0.6:0.15)*(1-loop.wood)+again});
  }
  ranked.sort((a,b)=>a.cost-b.cost||a.loop.stops[0].id.localeCompare(b.loop.stops[0].id)||
    a.loop.stops[1].id.localeCompare(b.loop.stops[1].id));
  const result=[];
  for(const {loop} of ranked) {
    if(result.some(other=>sharedPart(graph,loop,other)>0.5))continue;
    result.push(loop);
    if(result.length===3)break;
  }
  return result;
}
