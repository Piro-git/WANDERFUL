import {walkArchive} from './junctionArchive.js';
import {walkGraph,sacScale} from './walkingLoops.js';
import {pathProfile} from './wishCoverage.js';
import {pointAt} from './forestAreas.js';

// The request asks for gentle terrain: stated difficulty, avoidance or companions on wheels.
export const wantsGentle=request=>request.intent?.difficulty==='easy'||
  [...(request.preferences?.avoidFeatures??[]),...(request.constraints?.hardAvoidances??[])].some(f=>/^steep\s?climbs$/i.test(String(f).trim()))||
  (request.understanding?.companions??[]).some(c=>c==='stroller'||c==='wheelchair');

// The highest SAC rating a loop may contain when the application picked its
// turns. Harder mountain paths stay the walker's decision, alpine ones always.
export const automaticSacLimit=request=>wantsGentle(request)?1:request.intent?.difficulty==='hard'?3:2;
export const highestSac=path=>Math.max(0,...(Array.isArray(path?.details?.hike_rating)?path.details.hike_rating:[])
  .map(row=>row?.[2]).filter(v=>Number.isInteger(v)&&v>=0&&v<=6));

// Follow a measured line through the shared nodes of the mapped network. A
// connection counts only if both ends and its length agree. Parts that cannot be
// followed stay unknown. No rating never means that a path is easy.
export function ratedSections(path,graph) {
  const profile=pathProfile(path?.points?.coordinates);
  if(!profile||!graph)return null;
  const cell=p=>[Math.round((p.longitude+180)*1e5),Math.round((p.latitude+90)*1e5)],index=new Map();
  for(const [i,node] of graph.nodes.entries())index.set(cell(node.coordinate).join(),i);
  const visited=[],sections=[];
  let followed=0;
  for(const [at,point] of profile.points.entries()) {
    const [x,y]=cell(point);
    let node;
    for(const dx of [0,-1,1])for(const dy of [0,-1,1])node??=index.get((x+dx)+','+(y+dy));
    if(node===undefined||visited.at(-1)?.node===node)continue;
    // A nearby node of another way can sit between two nodes of this one.
    for(const last of visited.slice(-4).reverse()) {
      const meters=profile.along[at]-profile.along[last.at];
      const edge=graph.nodes[last.node].edges.map(id=>graph.edges[id])
        .filter(e=>(e.a===last.node?e.b:e.a)===node&&Math.abs(e.meters-meters)<=Math.max(4,meters*0.03))
        .sort((a,b)=>Math.abs(a.meters-meters)-Math.abs(b.meters-meters)||b.kind-a.kind)[0];
      if(!edge)continue;
      followed+=meters;
      const rating=sacScale(edge.kind),previous=sections.at(-1);
      if(rating&&previous?.[2]===rating&&previous[1]===last.at)previous[1]=at;
      else if(rating)sections.push([last.at,at,rating]);
      break;
    }
    visited.push({at,node});
  }
  return {sections,followed:followed/profile.along.at(-1)};
}

// Geoapify reports no path rating. Add the mapped one to its measured route, so
// the existing notice and the limit for automatic loops can see it. A missing or
// stale archive leaves the route as it was.
export function withMappedDifficulty(provider,options) {
  const read=walkArchive(options);
  if(!read||provider?.id!=='geoapify')return provider;
  return {...provider,async route(query,config={}) {
    const response=await provider.route(query,config);
    for(const path of response.paths) {
      if(path.details?.hike_rating?.length)continue;
      try {
        const profile=pathProfile(path.points.coordinates),length=profile.along.at(-1),count=Math.min(48,Math.max(2,Math.ceil(length/500)));
        const anchors=Array.from({length:count},(_,i)=>pointAt(profile,length*(i+0.5)/count));
        const found=ratedSections(path,walkGraph(await read({anchors,radius:length/count/2+50,signal:config.signal})));
        if(found?.sections.length)path.details={...path.details,hike_rating:found.sections};
      } catch(error) {
        if(config.signal?.aborted)throw error;
      }
    }
    return response;
  }};
}
