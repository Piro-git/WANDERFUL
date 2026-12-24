import {placeArchive} from './junctionArchive.js';
import {pointAt} from './forestAreas.js';
import {distanceMeters,safeLabel,validCoordinate,parseNamedPlace} from './places.js';
import {placeFame} from './knownHighlights.js';
import {foldedName,pathProfile,profileApproach,requestedWishKinds} from './wishCoverage.js';

const categories=new Set(['viewpoint','peak','rock','castle','lake','gorge','cave','waterfall','landmark']);

// A presentation budget, never a quota or a limit on mandatory routing.
export function highlightLimit(meters,days) {
  if(days>=2)return Math.min(28,days*4);
  return meters<=6000?3:meters<=18000?5:7;
}

// Optional proximity evidence. No changes to routing, wish coverage or stop IDs.
export function nearbyHighlights(request,days,measured,stops,registry,failed) {
  if(request.intent.activityType!=='hiking')return {};
  const meters=measured.statistics?.distanceMeters;
  if(!(meters>0))return {};
  const limit=highlightLimit(meters,days);
  if(stops.length>=limit)return {};
  const profile=pathProfile(measured.path?.points?.coordinates);
  if(!profile)return {};
  const wishes=new Set(requestedWishKinds(request)),candidates=[];
  const names=new Set([...stops.map(p=>p.name),...(request.understanding?.mustVisitPlaces??[])].map(foldedName));
  const excluded=new Set([...stops,...(measured.circuitEvidence?.shapingTargets??[])].map(p=>p.id));
  const chosen=[...stops];
  for(const p of registry) {
    if(!categories.has(p.category)||p.routingRole==='shaping'||failed.has(p.id)||excluded.has(p.id)||
      p.access?.state==='excluded'||!safeLabel(p.name)||names.has(foldedName(p.name))||
      p.source?.provider!=='openstreetmap'||!/^osm:node:[1-9]\d*$/.test(p.id)||
      p.source.url!=='https://www.openstreetmap.org/node/'+p.id.slice(9)||!validCoordinate(p.coordinate))continue;
    const pos=profileApproach(profile,p.coordinate);
    if(!pos||pos.distance>50)continue;
    candidates.push({p,...pos,preferred:wishes.has(p.category),fame:placeFame(p)});
  }
  // Take one per stretch before filling remaining slots. A dense cluster near
  // the start must not crowd out later days. Sort the final list by progress.
  const selected=[],bins=new Set();
  candidates.sort((a,b)=>Number(b.preferred)-Number(a.preferred)||b.fame-a.fame||a.distance-b.distance||a.p.id.localeCompare(b.p.id));
  for(const fill of [false,true])for(const c of candidates) {
    if(chosen.length>=limit)break;
    const bin=Math.min(limit-1,Math.floor(c.along/profile.along.at(-1)*limit));
    const {p}=c;
    if((!fill&&bins.has(bin))||names.has(foldedName(p.name))||chosen.some(s=>s.id===p.id||
      (s.wikidataId&&s.wikidataId===p.wikidataId)||distanceMeters(s.coordinate,p.coordinate)<150))continue;
    chosen.push(p);selected.push(c);names.add(foldedName(p.name));bins.add(bin);
  }
  if(!selected.length)return {};
  return {nearbyHighlights:selected.sort((a,b)=>a.along-b.along).map(({p:{id,name,category,coordinate,source}})=>
    ({id,name,category,coordinate,source}))};
}

// Reuse the optional regional name tiles for stretches the initial search
// missed. The archive only receives tile ranges. Check proximity separately
// for each measured geometry and never feed these records into visit coverage.
export function createHighlightLookup({base,fetchImpl,now=Date.now}) {
  const read=placeArchive({base,fetchImpl,now});
  if(!read)return undefined;
  return async(coordinates,{signal}={})=>{
    const profile=pathProfile(coordinates);
    if(!profile)return [];
    const length=profile.along.at(-1);
    const count=Math.min(48,Math.ceil(length/2000));
    const anchors=Array.from({length:count},(_,i)=>pointAt(profile,length*(i+0.5)/count));
    const {elements,osm3s}=await read({anchors,radius:1200,signal,assess:tile=>tile.elements.filter(e=>
      e.type==='node'&&e.tags?.name&&!['no','private'].includes(e.tags.access)&&
      !['no','private'].includes(e.tags.foot)&&e.tags.disused!=='yes'&&e.tags.abandoned!=='yes')});
    const result=[];
    for(const element of elements) {
      const anchor={latitude:element.lat,longitude:element.lon};
      if(!safeLabel(element.tags.name)||!validCoordinate(anchor)||!anchors.some(a=>distanceMeters(a,anchor)<1200))continue;
      const match=parseNamedPlace({osm3s,elements:[element]},
        {anchor,name:element.tags.name,radiusMeters:250},now());
      if(match.place&&categories.has(match.place.category))result.push(match.place);
      if(result.length>=240)break;
    }
    return result;
  };
}
