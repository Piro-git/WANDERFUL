import {MAX_LOOP_PINS} from '../routing/hikingProviders.js';

// Request-local walking network from published map tiles. It only decides which
// turns are worth a routing call. Lengths, geometry and access always come from
// the router, and nothing here is shown to the user.
export const walkGraphs=new WeakMap();

// Way kinds written by scripts/osm-junctions/build_terrain.py: trail, paved or
// urban walkway, quiet street, busy road, steps, then paths rated SAC T2 to T6.
export const TRAIL=0,WALKWAY=1,STREET=2,ROAD=3,STEPS=4;
const KINDS=10;
export const sacScale=kind=>kind>STEPS?kind-3:null;
// The tiles estimate what each connection costs the router in both directions,
// from length, slope, stairs and path rating. The estimate is close but not
// exact, so a loop also has to work when those extras count for less or more.
const TRUST=[1,0.6,1.4];
// How much longer a way may be before a plain one replaces it, for a town pavement
// compared with a trail through the woods. A street counts a little more and a way beside
// traffic twice as much. The pins below hold the router to it.
export const DETOUR=0.6;
// Way costs a few percent apart are a coin toss for this estimate.
const TIE=0.9,CLOSE_CHECKS=24,QUICK_TURNS=48,FEW_TURNS=16,SIGHT_METERS=50;
// A loop that walks this part of its way twice gets a search for another way back, where
// one metre walked again counts like three.
const WALKED_TWICE=0.05,AGAIN=3,WAYS_BACK=16;
// Extra points that hold a router to the planned loop, in metres.
const PINS=Object.freeze({every:500,shortest:30,aside:20});
export const WALK_LIMITS=Object.freeze({nodes:130000,edges:180000,turns:96,settled:6000000,startMeters:250,islandMeters:3000});

// How much of a connection is a walk outdoors, from 0 for a town pavement to 1 for a
// trail through the woods or beside the water. A road with traffic beside it takes that
// away. A wish moves the weight towards the surroundings it names, a habit from the
// saved profile only a little.
const natureOf=({forest=false,water=false,habit=false}={})=>{
  const pull=!forest&&!water?0:habit?0.3:0.8;
  return e=>{
    const named=forest&&water?(e.wood+e.water)/2:forest?e.wood:e.water;
    return ((e.kind===TRAIL||e.kind>STEPS?0.5:0)+0.5*((1-pull)*Math.max(e.wood,e.water)+pull*named))*(1-e.traffic);
  };
};
// A path beside a road with traffic is hardly better than the road. Takes the weight
// of a way by its kind most of the way to the weight of a road.
export const roadside=(weights,plain)=>({kind,traffic})=>{
  const own=weights[kind]??plain;
  return own+Math.max(0,weights[ROAD]-own)*0.7*traffic;
};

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
    // Tiles without a roadside share still tell the roads themselves.
    for(const [i,j,meters,kind,wood,out,back,water=0,traffic=kind===ROAD?9:0] of tile.edges) {
      const a=local[i],b=local[j];
      if(a===undefined||b===undefined||!(meters>0)||!(out>0)||!(back>0)||!Number.isInteger(kind)||kind<0||kind>=KINDS||!(wood>=0&&wood<=9)||!(water>=0&&water<=9)||!(traffic>=0&&traffic<=9))return null;
      // Both tiles of a crossing edge repeat it.
      const key=Math.min(a,b)+'|'+Math.max(a,b)+'|'+meters+'|'+kind;
      if(seen.has(key))continue;
      seen.add(key);
      nodes[a].edges.push(edges.length);
      nodes[b].edges.push(edges.length);
      edges.push({a,b,meters,kind,wood:wood/9,water:water/9,traffic:traffic/9,out,back});
      if(nodes.length>WALK_LIMITS.nodes||edges.length>WALK_LIMITS.edges)return null;
    }
  }
  return edges.length?{nodes,edges,plans:new Map(),index:new Map(nodes.map((n,i)=>[n.id,i]))}:null;
}

// Dijkstra with a binary heap. The caller supplies a shared work budget. With
// `home`, the result holds the ways from every node back to the sources.
// A source is [node, metres already walked to it]. `dislike` scales the cost of a
// way beyond what the router charges, to find a route it would not choose itself.
export function reach(graph,sources,limit,work,trust,{home=false,useful,walked:used,until,dislike}={}) {
  const cost=new Map(sources),meters=new Map(sources),via=new Map(),done=new Set(),heap=[];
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
  for(const [node,walked] of sources)push([walked,node]);
  while(heap.length) {
    const [so,at]=pop();
    if(at===until)break;
    if(done.has(at))continue;
    done.add(at);
    for(const id of graph.nodes[at].edges) {
      if(--work.left<0)return null;
      const edge=graph.edges[id];
      const forward=edge.a===at,to=forward?edge.b:edge.a;
      const price=edge.meters+(((forward!==home)?edge.out:edge.back)-edge.meters)*trust;
      const next=so+price*(used?.has(id)?TIE:1)*(dislike?dislike(edge):1);
      if(next>limit||next>=(cost.get(to)??Infinity))continue;
      const walked=meters.get(at)+edge.meters;
      if(useful&&!useful(to,walked))continue;
      cost.set(to,next);meters.set(to,walked);via.set(to,id);push([next,to]);
    }
  }
  return {meters,via,cost,home};
}
export function pathTo(graph,tree,to) {
  const path=[];
  let at=to,effort=0;
  while(tree.via.has(at)) {
    const id=tree.via.get(at),edge=graph.edges[id];
    path.push(id);
    effort+=(edge.b===at)!==Boolean(tree.home)?edge.out:edge.back;
    at=edge.a===at?edge.b:edge.a;
  }
  // The junction where this way leaves its source, and what the router charges.
  path.source=at;path.effort=effort;
  return path;
}

// Metres of the connected ways each node belongs to.
function connectedMeters(graph) {
  const group=graph.nodes.map((_,i)=>i),meters=new Map();
  const root=i=>{while(group[i]!==i)i=group[i]=group[group[i]];return i;};
  for(const {a,b} of graph.edges)group[root(a)]=root(b);
  for(const e of graph.edges)meters.set(root(e.a),(meters.get(root(e.a))??0)+e.meters);
  return i=>meters.get(root(i))??0;
}
// Routers join the nearest point of a way, not the nearest junction. The tiles
// hold no shape between junctions, so only nearly straight connections qualify.
// Like the router, skip a path in a garden or yard that leads nowhere else.
export function joinNetwork(graph,anchor,within=WALK_LIMITS.startMeters) {
  const connected=connectedMeters(graph),most=graph.edges.reduce((m,e)=>Math.max(m,connected(e.a)),0),leads=i=>connected(i)>=Math.min(most,WALK_LIMITS.islandMeters);
  const east=111195*Math.cos(anchor.latitude*Math.PI/180);
  const flat=graph.nodes.map(({coordinate:c})=>[((c.longitude-anchor.longitude+540)%360-180)*east,(c.latitude-anchor.latitude)*111195]);
  let near=within,sources=null;
  for(const [i,node] of graph.nodes.entries()) {
    const d=Math.hypot(...flat[i]);
    if(node.edges.length&&d<near&&leads(i)){near=d;sources=[[i,0]];}
  }
  for(const {a,b,meters} of graph.edges) {
    const [x,y]=flat[a],[u,v]=[flat[b][0]-x,flat[b][1]-y],length=Math.hypot(u,v);
    if(!length||meters>length*1.2+5||!leads(a))continue;
    const part=Math.max(0,Math.min(1,-(x*u+y*v)/length**2)),d=Math.hypot(x+u*part,y+v*part);
    // Prefer the junction itself when it is about as near.
    if(d<near-5){near=d;sources=[[a,meters*part],[b,meters*(1-part)]];}
  }
  return sources;
}

function measure(graph,start,legs,nature) {
  const walked=new Set(),rest=new Map(start),[first,last]=[legs[0].source,legs.at(-1).source];
  // The part of a way between the start and its junction, out and home.
  let meters=rest.get(first)+rest.get(last),repeat=first===last?rest.get(first):0,wood=0,water=0,green=0,street=0,road=0,traffic=0,rated=0,roughest=0;
  for(const id of legs.flat()) {
    const e=graph.edges[id];
    meters+=e.meters;wood+=e.meters*e.wood;water+=e.meters*e.water;green+=e.meters*nature(e);
    if(e.kind===STREET)street+=e.meters;
    if(e.kind===ROAD)road+=e.meters;
    traffic+=e.meters*e.traffic;
    if(e.kind>STEPS)rated+=e.meters;
    roughest=Math.max(roughest,e.kind);
    if(walked.has(id))repeat+=e.meters;
    walked.add(id);
  }
  const effort=legs.reduce((sum,leg)=>sum+leg.effort,rest.get(first)+rest.get(last));
  return {meters,walked,effort,repeat:repeat/meters,wood:wood/meters,water:water/meters,nature:green/meters,street:street/meters,road:road/meters,traffic:traffic/meters,rated:rated/meters,roughest};
}

// Mean nature of all ways around a point, from squares of about 500 m. It leads the
// search to the woods or the river before single ways are compared. In a town the few
// ways beside the water disappear in that mean, so a wish for water counts them too.
function greenery(graph,nature,wish) {
  const squares=new Map(),of=c=>[Math.round(c.latitude*200),Math.round(c.longitude*200*Math.cos(Math.round(c.latitude)*Math.PI/180))];
  for(const e of graph.edges) {
    const key=of(graph.nodes[e.a].coordinate).join(),sum=squares.get(key)??[0,0,0];
    squares.set(key,[sum[0]+e.meters*nature(e),sum[1]+e.meters,sum[2]+e.meters*e.water]);
  }
  return coordinate=>{
    const [y,x]=of(coordinate);
    let green=0,meters=0,water=0;
    for(const dy of [-1,0,1])for(const dx of [-1,0,1]) {
      const sum=squares.get([y+dy,x+dx].join())??[0,0,0];
      green+=sum[0];meters+=sum[1];water+=sum[2];
    }
    return green/Math.max(1,meters)+(wish.water?Math.min(1,water/4000)*(wish.habit?0.1:0.7):0);
  };
}

// Notes on every connection which sights lie beside it. The tiles hold no bends, so a
// winding connection counts only near its ends.
export function markSights(graph,sights) {
  for(const [id,{kind,latitude,longitude}] of sights.entries()) {
    const east=111195*Math.cos(latitude*Math.PI/180);
    const flat=node=>{const c=graph.nodes[node].coordinate;return [((c.longitude-longitude+540)%360-180)*east,(c.latitude-latitude)*111195];};
    for(const edge of graph.edges) {
      const [x,y]=flat(edge.a);
      if(Math.hypot(x,y)>edge.meters+SIGHT_METERS)continue;
      const [u,v]=flat(edge.b),dx=u-x,dy=v-y,length=Math.hypot(dx,dy);
      const straight=length>0&&edge.meters<=length*1.2+5;
      const part=straight?Math.max(0,Math.min(1,-(x*dx+y*dy)/length**2)):Math.hypot(x,y)<=Math.hypot(u,v)?0:1;
      if(Math.hypot(x+dx*part,y+dy*part)<=SIGHT_METERS)(edge.sights??=[]).push({id,kind});
    }
  }
}

// Sights beside the way decide between loops that are about equally good. One the
// user usually likes counts more. Together they never outweigh woods or streets.
const sightValue=(sights,wish)=>Math.min(0.1,sights.reduce((sum,s)=>sum+(wish.kinds?.includes(s.kind)?0.06:0.02),0));
function passedSights(graph,ids) {
  const found=new Map();
  for(const id of ids)for(const sight of graph.edges[id].sights??[])found.set(sight.id,sight);
  return [...found.values()];
}

function summary(graph,cases) {
  const mean=k=>cases.reduce((s,c)=>s+c[k],0)/cases.length;
  // Where the way costs far more than its length, small errors in slope or
  // stairs decide whether the router uses it at all.
  return {cases,effort:cases[0].effort/cases[0].meters,meters:cases[0].meters,repeat:Math.max(...cases.map(c=>c.repeat)),
    wood:mean('wood'),water:mean('water'),nature:mean('nature'),street:mean('street'),road:mean('road'),traffic:mean('traffic'),
    rated:Math.max(...cases.map(c=>c.rated)),roughest:Math.max(...cases.map(c=>c.roughest)),
    steps:cases.some(c=>[...c.walked].some(id=>graph.edges[id].kind===STEPS))};
}

// Every ordered pair of turns, with the three legs the router would connect.
function proposals(graph,anchor,turns,target,{quick=false,wish={},detour=0}={}) {
  let trusted=quick?TRUST.slice(0,1):TRUST;
  const most=quick?QUICK_TURNS:WALK_LIMITS.turns;
  const key=[anchor.latitude,anchor.longitude,target,quick,detour,JSON.stringify(wish),...turns.map(p=>p.id)].join();
  if(graph.plans.has(key))return graph.plans.get(key);
  const work={left:WALK_LIMITS.settled},nature=natureOf(wish),dislike=detour?e=>1+detour*(1-nature(e)+e.traffic+(e.kind===STREET?0.3:0)):undefined;
  const start=joinNetwork(graph,anchor);
  // Climbs can cost more than twice their length.
  const near=(_,walked)=>walked<=target*0.8;
  const legs=!start?[null]:trusted.map(t=>{
    const limit=target*1.2*Math.max(1,t)*(1+detour);
    return {out:reach(graph,start,limit,work,t,{dislike,useful:near}),home:reach(graph,start,limit,work,t,{dislike,useful:near,home:true})};
  });
  const found=[];
  if(legs[0]&&legs.every(l=>l.out&&l.home)) {
    // Spread the search over directions and distances before comparing pairs.
    const bins=new Map(),green=greenery(graph,nature,wish);
    for(const p of turns) {
      const node=graph.index.get(p.id),away=legs[0].out.meters.get(node)/target;
      if(!(away>=0.14&&away<=0.5)||legs.some(l=>!l.out.meters.has(node)||!l.home.meters.has(node)))continue;
      const east=((p.coordinate.longitude-anchor.longitude+540)%360-180)*Math.cos(anchor.latitude*Math.PI/180);
      const sector=Math.floor((Math.atan2(east,p.coordinate.latitude-anchor.latitude)/Math.PI+1)*8)%16;
      const bin=sector*3+(away<0.25?0:away<0.36?1:2);
      const around=graph.nodes[node].edges.map(id=>graph.edges[id]);
      // Several long arms, preferably through mapped woodland or by the water.
      const appeal=green(p.coordinate)+sightValue(passedSights(graph,graph.nodes[node].edges),wish)+around.reduce((s,e)=>s+Math.min(e.meters,200)*nature(e),0)/4000;
      bins.set(bin,[...bins.get(bin)??[],{p,node,appeal}]);
    }
    // A city has far more ways than a forest. The budget lasts for fewer turns there,
    // so the ones in the greenest surroundings come first.
    let fit=Math.floor(work.left*0.8/((WALK_LIMITS.settled-work.left)/2));
    // In a large city more turns tell more than several estimates of the same way.
    if(fit<FEW_TURNS){fit*=trusted.length;trusted=trusted.slice(0,1);}
    const chosen=[...bins.values()].flatMap(list=>list.sort((a,b)=>b.appeal-a.appeal||a.p.id.localeCompare(b.p.id)).slice(0,2))
      .sort((a,b)=>b.appeal-a.appeal||a.p.id.localeCompare(b.p.id)).slice(0,Math.max(2,Math.min(most,fit)));
    for(const a of chosen) {
      // Stop where even the way home would make the loop far too long.
      const trees=trusted.map((t,r)=>reach(graph,[[a.node,0]],target*1.4*Math.max(1,t)*(1+detour),work,t,{dislike,useful:(node,walked)=>
        legs[r].out.meters.get(a.node)+walked+(legs[r].home.meters.get(node)??Infinity)<=target*1.4}));
      if(trees.includes(null))break;
      const out=legs.map(l=>pathTo(graph,l.out,a.node));
      for(const b of chosen) {
        if(a===b)continue;
        const direct=legs[0].out.meters.get(a.node)+(trees[0].meters.get(b.node)??Infinity)+legs[0].home.meters.get(b.node);
        if(direct>target*1.4||direct<target*0.6||trees.some(t=>!t.meters.has(b.node)))continue;
        const cases=trusted.map((_,r)=>measure(graph,start,[out[r],pathTo(graph,trees[r],b.node),pathTo(graph,legs[r].home,b.node)],nature));
        found.push({stops:[a.p,b.p],nodes:[a.node,b.node],start,natureOf:nature,dislike,first:out[0],
          spread:Math.max(...cases.map(c=>Math.abs(cases[0].meters-c.meters)))/target,...summary(graph,cases)});
      }
    }
  }
  graph.plans.set(key,found);
  return found;
}

// How much more of the loop would be walked twice if the router slightly
// preferred ways it has already used. Zero when no such near tie exists.
function tieRisk(graph,loop,target,work) {
  const [a,b]=loop.nodes;
  let used=new Set(loop.first),repeat=0;
  for(const [from,ends] of [[a,[[b,0]]],[b,loop.start]]) {
    const tree=reach(graph,[[from,0]],target*3,work,1,{walked:used,dislike:loop.dislike,...(ends.length===1?{until:ends[0][0]}:{})});
    const reached=ends.filter(([node])=>tree?.meters.has(node)).map(([node,rest])=>[tree.meters.get(node)+rest,node]).sort((x,y)=>x[0]-y[0]);
    if(!reached.length)return 0;
    const path=pathTo(graph,tree,reached[0][1]);
    for(const id of path)if(used.has(id))repeat+=graph.edges[id].meters;
    used=new Set([...used,...path]);
  }
  return Math.max(0,repeat/loop.meters-loop.cases[0].repeat);
}

// The same turns, with a second and third leg that avoid the ways already walked. Only
// the pins make a router go there, so this is no option for a loop without them.
function otherWayBack(graph,loop,target,work) {
  const [,b]=loop.nodes,used=new Set(loop.first.map(id=>graph.edges[id])),legs=[loop.first];
  const dislike=e=>(loop.dislike?.(e)??1)*(used.has(e)?AGAIN:1);
  for(const [from,home] of [[[[loop.nodes[0],0]],false],[loop.start,true]]) {
    const tree=reach(graph,from,target*4,work,1,{home,until:b,dislike});
    if(!tree?.cost.has(b))return null;
    const leg=pathTo(graph,tree,b);
    for(const id of leg)used.add(graph.edges[id]);
    legs.push(leg);
  }
  return {...loop,legs,...summary(graph,[measure(graph,loop.start,legs,loop.natureOf)])};
}

const sharedPart=(graph,{cases:[a]},{cases:[b]})=>{
  let meters=0;
  for(const id of a.walked)if(b.walked.has(id))meters+=graph.edges[id].meters;
  return meters/a.meters;
};

// Whether a loop over exactly these turns could pass the later checks. True when
// the network cannot answer. Spares routing calls on estimates it knows to fail.
export function plausibleLoop({anchor,target,stops}) {
  const graph=walkGraphs.get(stops[0]);
  if(!graph||!stops.every(p=>graph.index.has(p.id)))return true;
  const loop=proposals(graph,anchor,stops,target).find(l=>l.stops.every((p,i)=>p.id===stops[i].id));
  // The later check allows 45 % reverse overlap, which counts both directions.
  return Boolean(loop)&&loop.cases[0].repeat<0.25;
}

// The connections of the three legs in walking order.
function loopLegs(graph,{nodes:[a,b],start,dislike,legs},target) {
  if(legs)return [legs[0].toReversed(),legs[1].toReversed(),legs[2]];
  const work={left:WALK_LIMITS.settled},limit=target*3;
  const trees=[reach(graph,start,limit,work,1,{dislike,until:a}),reach(graph,[[a,0]],limit,work,1,{dislike,until:b}),reach(graph,start,limit,work,1,{dislike,home:true,until:b})];
  return trees.includes(null)?[[],[],[]]:
    [pathTo(graph,trees[0],a).reverse(),pathTo(graph,trees[1],b).reverse(),pathTo(graph,trees[2],b)];
}
// Points on a planned way about every 500 m. They let a router with other costs
// than the plan keep its ways instead of walking back the way it came. Each point
// lies in the middle of a nearly straight connection: there is nothing to turn
// into, and the map tiles hold no shape for bent ones. Where every connection is
// bent, a junction on the way stands in.
export function pinsAlong(graph,path,most,every=PINS.every) {
  const straight=[],junctions=[];
  let at=0;
  for(const [i,id] of path.entries()) {
    const edge=graph.edges[id],next=graph.edges[path[i+1]],[p,q]=[edge.a,edge.b].map(n=>graph.nodes[n].coordinate);
    const turn=(q.longitude-p.longitude+540)%360-180,chord=111195*Math.hypot(q.latitude-p.latitude,turn*Math.cos(p.latitude*Math.PI/180));
    // How far a way of this length can leave the straight line.
    const aside=Math.sqrt(Math.max(0,edge.meters**2-chord**2))/2;
    if(edge.meters>=PINS.shortest&&aside<=PINS.aside)
      straight.push({at:at+edge.meters/2,coordinate:{latitude:(p.latitude+q.latitude)/2,longitude:(p.longitude+turn/2+540)%360-180}});
    at+=edge.meters;
    if(next)junctions.push({at,coordinate:graph.nodes[[next.a,next.b].includes(edge.b)?edge.b:edge.a].coordinate});
  }
  const pins=[],count=Math.min(most,Math.ceil(at/every)-1),step=at/(count+1);
  for(let k=1;k<=count;k++) {
    const nearest=list=>list.filter(s=>Math.abs(s.at-k*step)<step/2).sort((x,y)=>Math.abs(x.at-k*step)-Math.abs(y.at-k*step))[0];
    const best=nearest(straight)??nearest(junctions);
    if(best)pins.push(best.coordinate);
  }
  return pins;
}
function loopPins(graph,legs) {
  const meters=legs.flat().reduce((sum,id)=>sum+graph.edges[id].meters,0);
  return legs.map(leg=>pinsAlong(graph,leg,MAX_LOOP_PINS,Math.max(PINS.every,meters/MAX_LOOP_PINS)));
}

// Up to three different loops, best first. Empty when the tiles do not reach a
// sensible loop, so the caller can use its earlier estimate. `quick` gives a
// coarser answer, good enough to compare two starts.
export function walkingLoops({anchor,target,places,maximum=Infinity,gentle=false,maximumSac=2,wish={},history=[],quick=false,detour=DETOUR}) {
  const graph=walkGraphs.get(places[0]);
  if(!graph)return [];
  const all=proposals(graph,anchor,places.filter(p=>p.trailJunction&&graph.index.has(p.id)),target,{quick,detour,wish});
  const tried=history.map(h=>all.find(c=>c.stops.every((p,i)=>p.id===h.stops[i]?.id)));
  // Learn from the last measured length how far this estimate is off here.
  const last=history.findLastIndex((h,i)=>h.distance>0&&tried[i]);
  const scale=last<0?1:Math.max(0.8,Math.min(1.25,history[last].distance/tried[last].meters));
  const price=(loop,repeat=loop.repeat)=>{
    const meters=loop.meters*scale,off=Math.abs(meters-target)/target;
    if(off>0.2||meters>maximum||repeat>0.3)return Infinity;
    // The router uses rated paths without saying so. Leave them out here.
    if(sacScale(loop.roughest)>maximumSac||(gentle&&loop.steps))return Infinity;
    const again=Math.max(0,...tried.map((t,i)=>t?sharedPart(graph,loop,t)*(history[i].retrace?0.6:0.25):0));
    // A few percent of the length or of the same way do not matter. More of either does.
    return off+3*Math.max(0,off-0.08)+2*repeat+4*Math.max(0,repeat-0.08)+loop.spread+0.8*loop.street+1.5*loop.traffic+2*loop.rated+
      Math.max(0,loop.effort-2)*0.3+((wish.forest||wish.water)&&!wish.habit?0.9:0.6)*(1-loop.nature)-sightValue(passedSights(graph,loop.cases[0].walked),wish)+again;
  };
  const open=all.filter(loop=>!tried.includes(loop)),ranked=open.map(loop=>({loop,cost:price(loop)}));
  // Good surroundings with one way in and out: see whether there is another way back.
  const back={left:WALK_LIMITS.settled};
  if(!quick)for(const {loop} of open.filter(loop=>loop.repeat>WALKED_TWICE).map(loop=>({loop,cost:price(loop,0)})).filter(entry=>entry.cost<Infinity)
    .sort((a,b)=>a.cost-b.cost||a.loop.stops[0].id.localeCompare(b.loop.stops[0].id)||a.loop.stops[1].id.localeCompare(b.loop.stops[1].id)).slice(0,WAYS_BACK)) {
    const other=otherWayBack(graph,loop,target,back);
    if(other&&other.repeat<loop.repeat)ranked.push({loop:other,cost:price(other)});
  }
  ranked.splice(0,Infinity,...ranked.filter(entry=>entry.cost<Infinity).sort((a,b)=>a.cost-b.cost||
    a.loop.stops[0].id.localeCompare(b.loop.stops[0].id)||a.loop.stops[1].id.localeCompare(b.loop.stops[1].id)));
  // The best few get a closer look, as a second search per loop is slow.
  const work={left:WALK_LIMITS.settled};
  if(!quick)for(const entry of ranked.slice(0,CLOSE_CHECKS))if(!entry.loop.legs)entry.cost+=tieRisk(graph,entry.loop,target,work);
  ranked.splice(0,CLOSE_CHECKS,...ranked.slice(0,CLOSE_CHECKS).sort((a,b)=>a.cost-b.cost));
  const result=[];
  for(const {loop} of ranked) {
    if(result.some(other=>sharedPart(graph,loop,other)>0.5))continue;
    const legs=()=>loopLegs(graph,loop,target);
    result.push({...loop,legs,pins:()=>loopPins(graph,legs())});
    if(result.length===3)break;
  }
  return result;
}
