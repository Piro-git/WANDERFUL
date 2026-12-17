import {placeArchive} from './junctionArchive.js';
import {buildNamedPlaceSearch,distanceMeters,parseNamedPlace,placeNameMatch,PLACE_LIMITS} from './places.js';

// Only public spatial cells leave the backend. Apply the name, aliases and
// exact radius locally. Reconcile all matching cells together so crossing a
// tile boundary cannot turn two different summits into a unique match.
export function createArchivedPlaceResolver({base,fetchImpl,now=Date.now}={}) {
  const read=placeArchive({base,fetchImpl,now});
  if(!read)return undefined;
  return async(request,{signal}={})=>{
    buildNamedPlaceSearch(request);
    signal?.throwIfAborted();
    try {
      const result=await read({anchors:[request.anchor],radius:request.radiusMeters,signal,
        assess:({elements})=>{
          if(!Array.isArray(elements)||elements.length>=6000)throw new Error('invalid_place_tile');
          const found=[];
          for(const item of elements) {
            const point=item.type==='node'?item:item.center;
            if(distanceMeters(request.anchor,{latitude:point.lat,longitude:point.lon})>request.radiusMeters)continue;
            if(!placeNameMatch(request.name,item.tags,{allowTypo:false}))continue;
            found.push(item);
            if(found.length===PLACE_LIMITS.maximumNamedPlaces)break;
          }
          return found;
        }});
      signal?.throwIfAborted();
      if(result.elements.length>=PLACE_LIMITS.maximumNamedPlaces)return {state:'ambiguous'};
      if(!result.elements.length)return null;
      // Do not turn a closed record into a routing target or silently drop
      // one side of an ambiguous match. Leave access checks to normal sources.
      if(result.elements.some(({tags})=>['no','private'].includes(tags.access)||
        tags.disused==='yes'||tags.abandoned==='yes'))return null;
      const match=parseNamedPlace(result,request,now());
      return match.state==='no_match_in_region'?null:match;
    } catch {
      signal?.throwIfAborted();
      return null;
    }
  };
}
