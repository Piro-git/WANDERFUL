import {distanceMeters} from './places.js';

// Keep topology request-local and out of public evidence and provider payloads.
export const loopNetworks=new WeakMap();
export const loopConnectors=new WeakMap();

// Overlay only for scoring. Keep trail membership, access and routing targets intact.
function withLinks(nodes) {
  const links=loopConnectors.get(nodes);
  if(!links)return nodes;
  const graph=new Map(nodes);
  function attach(a,b,meters) {
    if(graph.get(a)===nodes.get(a))graph.set(a,{...nodes.get(a),edges:new Map(nodes.get(a).edges)});
    const edges=graph.get(a).edges;
    if(!nodes.get(a).edges.has(b)&&meters<(edges.get(b)??Infinity))edges.set(b,meters);
  }
  for(const way of links.values()) {
    let a,offset;
    for(const [i,id] of way.nodes.entries()) {
      const b='osm:node:'+id,end=way.connectorOffsets[i];
      if(!nodes.has(b))continue;
      if(a&&a!==b&&end>offset&&distanceMeters(nodes.get(a).coordinate,nodes.get(b).coordinate)<=end-offset+1) {
        attach(a,b,end-offset);attach(b,a,end-offset);
      }
      a=b;offset=end;
    }
  }
  return graph;
}

function loopOrigin(anchor,places) {
  const nodes=loopNetworks.get(places[0]);
  if(!nodes||nodes.size>6000||places.some(p=>loopNetworks.get(p)!==nodes||!nodes.has(p.id)))return null;
  const turns=new Set(places.map(p=>p.id));
  let start,nearest=100;
  for(const [id,node] of nodes) {
    if(loopConnectors.has(nodes)&&!node.edges.size&&!turns.has(id))continue;
    const distance=distanceMeters(anchor,node.coordinate);
    if(distance<nearest||(distance===nearest&&id<start)){nearest=distance;start=id;}
  }
  if(!start)return null;
  return {start,nodes};
}

// The filtered graph may omit usable links. Membership gives priority,
// never permission and never a reason to discard other turns.
export function connectedTurns(anchor,places) {
  const origin=loopOrigin(anchor,places);
  if(!origin)return new Set();
  const {start,nodes}=origin,seen=new Set([start]);
  for(const id of seen)for(const next of nodes.get(id).edges.keys())seen.add(next);
  return seen;
}

// Only rank existing proposals. A shared node on two sourced ways can
// connect them. A crossing on the map or a nearby coordinate cannot.
export function loopRanks(anchor,places,pairs,target,allowLinks=false) {
  const preferred=new Map();
  if(!pairs.length||places.length>1200)return preferred;
  const origin=loopOrigin(anchor,places);
  if(!origin)return preferred;
  const {start}=origin,nodes=allowLinks?withLinks(origin.nodes):origin.nodes;
  // Estimate three shortest legs in the partial graph. Chords between
  // junctions are lower bounds, never displayed or used for navigation.
  const trees=new Map();
  let budget=600000;
  function leg(from,to) {
    if(!trees.has(from)) {
      const tree=new Map([[from,{cost:0}]]),pending=new Set([from]);
      while(pending.size) {
        const id=pending.values().next().value;
        pending.delete(id);
        for(const [next,length] of nodes.get(id).edges) {
          if(--budget<0)return null;
          const cost=tree.get(id).cost+length;
          if(cost>target||cost>=(tree.get(next)?.cost??Infinity))continue;
          tree.set(next,{cost,parent:id});
          pending.add(next);
        }
      }
      trees.set(from,tree);
    }
    const tree=trees.get(from);
    if(!tree.has(to))return null;
    const edges=[];
    for(let id=to;id!==from;id=tree.get(id).parent)edges.push([id,tree.get(id).parent]);
    return {cost:tree.get(to).cost,edges};
  }
  for(const pair of pairs) {
    const [a,b]=pair.stops.map(p=>p.id);
    const legs=[leg(start,a),leg(a,b),leg(b,start)];
    if(budget<0)return new Map();
    if(legs.includes(null))continue;
    const length=legs.reduce((s,l)=>s+l.cost,0);
    if(length>target*1.1||length<target*0.65)continue;
    const visited=new Set();
    let repeated=0,connectorMeters=0;
    for(const {edges} of legs)for(const [x,y] of edges) {
      const key=x<y?x+'|'+y:y+'|'+x;
      if(!origin.nodes.get(x).edges.has(y))connectorMeters+=nodes.get(x).edges.get(y);
      if(visited.has(key))repeated+=nodes.get(x).edges.get(y);
      visited.add(key);
    }
    if(connectorMeters>Math.min(180,target*0.04))continue;
    // A likely out-and-back should lose to an unknown pair, but remains eligible.
    if(repeated>=length*0.4)preferred.set(pair,-2);
    // Use coarse bands. Distinguish the least repetitive candidates
    // even when a shared approach is unavoidable in this partial graph.
    if(repeated<=length*0.35)preferred.set(pair,4-Math.floor((repeated/length+0.05)*10)-(connectorMeters?1:0));
  }
  return preferred;
}
