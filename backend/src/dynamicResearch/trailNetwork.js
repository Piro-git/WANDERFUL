import {distanceMeters,validCoordinate} from './places.js';

// One checked archive generation. Tiles repeat complete ways but only store
// coordinates for shared nodes. Unlisted shape nodes can never join two ways.
// Edge lengths are chords for ranking only, never route geometry or statistics.
export function trailNetworkBuilder() {
  const nodes=new Map(),ways=new Map();
  let snapshot,refs=0;
  function collect(parsed) {
    snapshot??=parsed.snapshot;
    if(snapshot!==parsed.snapshot)throw Error('mixed_trail_snapshot');
    for(const node of parsed.records.values())if(node.type==='node') {
      const coordinate={latitude:node.lat,longitude:node.lon};
      const tags=node.tags??{},access=tags.foot??tags.access;
      const usable=validCoordinate(coordinate)&&!tags.barrier&&!tags['foot:conditional']&&!tags['access:conditional']&&
        (access===undefined||['yes','permissive','designated'].includes(access));
      const prior=nodes.get(node.id);
      if(prior&&(prior.version!==node.version||prior.usable!==usable||
        prior.coordinate.latitude!==node.lat||prior.coordinate.longitude!==node.lon))throw Error('mixed_trail_node');
      nodes.set(node.id,{coordinate,usable,version:node.version});
    }
    for(const way of parsed.ways) {
      if(way.nodes.length>500||way.tags?.['disused:highway'])continue;
      const prior=ways.get(way.id);
      if(prior) {
        if(prior.version!==way.version||prior.nodes.length!==way.nodes.length||
          prior.nodes.some((id,i)=>way.nodes[i]!==id))throw Error('mixed_trail_way');
        continue;
      }
      refs+=way.nodes.length;
      if(refs>200000)throw Error('trail_network_limit');
      ways.set(way.id,way);
    }
  }
  function finish() {
    const graph=new Map();
    for(const [id,n] of nodes)if(n.usable)graph.set('osm:node:'+id,{coordinate:n.coordinate,edges:new Map()});
    for(const way of ways.values()) {
      if(way.nodes.some(id=>nodes.get(id)?.usable===false))continue;
      let previous;
      for(const id of way.nodes) {
        const key='osm:node:'+id,node=graph.get(key);
        if(!node)continue;
        if(previous&&previous!==key) {
          const other=graph.get(previous),meters=distanceMeters(node.coordinate,other.coordinate);
          node.edges.set(previous,meters);
          other.edges.set(key,meters);
        }
        previous=key;
      }
    }
    return graph;
  }
  return {collect,finish};
}

// Bounded relaxation from one entrance to all exits. Keep the chain on the
// same side of the street corridor and penalise reversals along its axis.
export function connectionCosts(graph,start,project) {
  const origin=graph?.get(start);
  if(!origin)return new Map();
  const sign=Math.sign(project(origin.coordinate).offset);
  const costs=new Map([[start,0]]);
  let frontier=new Set([start]),remaining=30000;
  for(let step=0;step<40&&frontier.size;step++) {
    const next=new Set();
    for(const id of frontier) {
      const node=graph.get(id),from=project(node.coordinate);
      for(const [key,meters] of node.edges) {
        if(--remaining<0)return new Map();
        const to=project(graph.get(key).coordinate);
        if(sign*to.offset<30||Math.abs(to.offset)>1200)continue;
        const cost=costs.get(id)+meters+2*Math.max(0,from.along-to.along);
        if(cost>6000||cost>=(costs.get(key)??Infinity))continue;
        costs.set(key,cost);next.add(key);
      }
    }
    frontier=next;
  }
  return costs;
}
