import {placeArchive} from './junctionArchive.js';
import {placeKindTags} from './places.js';

// Sights a loop without stops can pass on the way. They only decide between loops
// that are about equally good: no sight pulls a loop through a town.
const KINDS=Object.freeze(['viewpoint','peak','rock','waterfall','gorge','cave','castle']);
const MOST=200;

// Named sights around a start from the published place names.
export function createLoopSights({base,fetchImpl,now=Date.now}={}) {
  const read=placeArchive({base,fetchImpl,now});
  if(!read)return undefined;
  const kinds=KINDS.map(kind=>[kind,placeKindTags(kind)]);
  const kindOf=tags=>kinds.find(([,options])=>options.some(all=>all.every(([key,value])=>tags[key]===value)))?.[0];
  return async({anchor,radius,signal})=>{
    const {elements}=await read({anchors:[anchor],radius,signal,assess:tile=>tile.elements.filter(e=>
      e.tags?.name&&!['no','private'].includes(e.tags.access)&&kindOf(e.tags))});
    return elements.map(e=>({kind:kindOf(e.tags),latitude:e.lat??e.center?.lat,longitude:e.lon??e.center?.lon}))
      .filter(s=>Number.isFinite(s.latitude)&&Number.isFinite(s.longitude)).slice(0,MOST);
  };
}
