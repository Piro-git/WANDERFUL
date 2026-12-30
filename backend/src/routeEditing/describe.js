import {applySurroundings} from '../dynamicResearch/hikingQuality.js';
import {buildGuideFacts,routeGuide} from '../dynamicResearch/guideStory.js';
import {createHighlightLookup,nearbyHighlights} from '../dynamicResearch/nearbyHighlights.js';

// What the detail page shows beside the line: the story of the way, the share of
// woods and water, and places close by. It is told again for the changed route
// from the same measured facts as after planning. Whatever cannot be read stays out.
export function createEditDescription({env,fetchImpl=globalThis.fetch}) {
  const lookup=env.DYNAMIC_HIKING_PLACES_ARCHIVE?createHighlightLookup({base:env.DYNAMIC_HIKING_PLACES_ARCHIVE,fetchImpl}):undefined;
  return async(request,result,{signal}={})=>{
    const {path,points,geometryProvider,surroundings}=result,added=new Map((result.places??[]).map(p=>[p.id,p]));
    const stops=points.filter(p=>p.kind==='stop'&&p.id&&(added.has(p.id)||p.name)).map(p=>added.get(p.id)??
      {id:p.id,name:p.name,category:p.category??'named_place',coordinate:{latitude:p.latitude,longitude:p.longitude},source:{provider:p.id.split(':')[0]==='wikidata'?'wikidata':'openstreetmap'}});
    const statistics={distanceMeters:path.distance,durationSeconds:path.time/1000,elevationGainMeters:path.ascend??null};
    const intent={routeType:request.routeType,activityType:request.activityType};
    const facts=buildGuideFacts({request:{intent,locationName:points[0].name,endLocationName:points.at(-1).name},
      coverage:{language:request.locale,items:[]},geometryProvider,path,statistics,selectedPlaces:stops});
    const worth=share=>share>=0.1?share:null;
    if(facts&&surroundings)applySurroundings(facts,{forest:worth(surroundings.forest),water:worth(surroundings.water),stretches:surroundings.stretches});
    const guide=facts?routeGuide(facts).guide:null;
    let nearby={};
    if(lookup&&request.activityType==='hiking') {
      const timeout=AbortSignal.timeout(2500);
      const found=await lookup(path.points.coordinates,{signal:signal?AbortSignal.any([signal,timeout]):timeout,wide:true}).catch(()=>[]);
      signal?.throwIfAborted();
      try {nearby=nearbyHighlights({intent,clientFeatures:['trail_highlights']},undefined,{statistics,path},stops,found,new Set());} catch {}
    }
    return {...(guide?{guide}:{}),...nearby,...(surroundings?.stretches?.length?{stretches:surroundings.stretches}:{})};
  };
}
