import {placeArchive} from './junctionArchive.js';
import {pointAt} from './forestAreas.js';
import {distanceMeters,safeLabel,validCoordinate,parseNamedPlace} from './places.js';
import {placeFame} from './knownHighlights.js';
import {foldedName,pathProfile,profileApproach,requestedWishKinds} from './wishCoverage.js';

const categories=new Set(['viewpoint','peak','rock','castle','lake','gorge','cave','waterfall','landmark']);
// A client that shows how far a place lies beside the way also gets places a
// short detour away, mapped areas, springs and somewhere to eat.
export const TRAIL_HIGHLIGHTS=Object.freeze({feature:'trail_highlights',besideMeters:300,onWayMeters:50,food:2});
export const showsTrailHighlights=request=>request.clientFeatures?.includes(TRAIL_HIGHLIGHTS.feature)===true;
const extras=new Set(['hut','spring','food']);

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
  const wide=showsTrailHighlights(request);
  const profile=pathProfile(measured.path?.points?.coordinates);
  if(!profile)return {};
  const wishes=new Set(requestedWishKinds(request)),candidates=[];
  const names=new Set([...stops.map(p=>p.name),...(request.understanding?.mustVisitPlaces??[])].map(foldedName));
  const excluded=new Set([...stops,...(measured.circuitEvidence?.shapingTargets??[])].map(p=>p.id));
  const chosen=[...stops];
  for(const p of registry) {
    if(!(categories.has(p.category)||wide&&extras.has(p.category))||p.routingRole==='shaping'||failed.has(p.id)||excluded.has(p.id)||
      p.access?.state==='excluded'||!safeLabel(p.name)||names.has(foldedName(p.name))||
      p.source?.provider!=='openstreetmap'||!(wide?/^osm:(?:node|way|relation):[1-9]\d*$/:/^osm:node:[1-9]\d*$/).test(p.id)||
      p.source.url!=='https://www.openstreetmap.org/'+p.id.slice(4).replace(':','/')||!validCoordinate(p.coordinate))continue;
    const pos=profileApproach(profile,p.coordinate);
    if(!pos||pos.distance>(wide?TRAIL_HIGHLIGHTS.besideMeters:TRAIL_HIGHLIGHTS.onWayMeters))continue;
    candidates.push({p,...pos,preferred:wishes.has(p.category),food:p.category==='food',fame:placeFame(p)});
  }
  // Take one per stretch before filling remaining slots. A dense cluster near
  // the start must not crowd out later days. Sort the final list by progress.
  const selected=[],bins=new Set();
  candidates.sort((a,b)=>Number(b.preferred)-Number(a.preferred)||Number(a.food)-Number(b.food)||b.fame-a.fame||a.distance-b.distance||a.p.id.localeCompare(b.p.id));
  for(const fill of [false,true])for(const c of candidates) {
    if(chosen.length>=limit)break;
    const bin=Math.min(limit-1,Math.floor(c.along/profile.along.at(-1)*limit));
    const {p}=c;
    if((!fill&&bins.has(bin))||c.food&&selected.filter(s=>s.food).length>=TRAIL_HIGHLIGHTS.food||names.has(foldedName(p.name))||chosen.some(s=>s.id===p.id||
      (s.wikidataId&&s.wikidataId===p.wikidataId)||distanceMeters(s.coordinate,p.coordinate)<150))continue;
    chosen.push(p);selected.push(c);names.add(foldedName(p.name));bins.add(bin);
  }
  if(!selected.length)return {};
  return {nearbyHighlights:selected.sort((a,b)=>a.along-b.along).map(({p:{id,name,category,coordinate,source}})=>
    ({id,name,category,coordinate,source}))};
}

// A mapped name alone says nothing. A pond or an entry somebody described
// elsewhere (Wikipedia, Wikidata) and tagged as a sight does.
// Memorials stay out: most are stumbling stones for victims, not highlights.
function withNotableCategory(place,tags) {
  if(place.category!=='named_place')return place;
  if(tags.natural==='water')return {...place,category:'lake'};
  const described=!!(tags.wikidata||tags.wikipedia);
  const sight=tags.historic&&tags.historic!=='memorial'||['attraction','museum'].includes(tags.tourism)||['tower','lighthouse','windmill','watermill'].includes(tags.man_made);
  return described&&sight?{...place,category:'landmark'}:place;
}

// Reuse the optional regional name tiles for stretches the initial search
// missed. The archive only receives tile ranges. Check proximity separately
// for each measured geometry and never feed these records into visit coverage.
export function createHighlightLookup({base,fetchImpl,now=Date.now}) {
  const read=placeArchive({base,fetchImpl,now});
  if(!read)return undefined;
  return async(coordinates,{signal,wide=false}={})=>{
    const profile=pathProfile(coordinates);
    if(!profile)return [];
    const length=profile.along.at(-1);
    const count=Math.min(48,Math.ceil(length/2000));
    const anchors=Array.from({length:count},(_,i)=>pointAt(profile,length*(i+0.5)/count));
    const {elements,osm3s}=await read({anchors,radius:1200,signal,assess:tile=>tile.elements.filter(e=>
      (wide||e.type==='node')&&e.tags?.name&&!['no','private'].includes(e.tags.access)&&
      !['no','private'].includes(e.tags.foot)&&e.tags.disused!=='yes'&&e.tags.abandoned!=='yes')});
    const result=[];
    for(const element of elements) {
      const anchor={latitude:element.lat??element.center?.lat,longitude:element.lon??element.center?.lon};
      if(!safeLabel(element.tags.name)||!validCoordinate(anchor)||!anchors.some(a=>distanceMeters(a,anchor)<1200))continue;
      const match=parseNamedPlace({osm3s,elements:[element]},
        {anchor,name:element.tags.name,radiusMeters:250},now());
      const place=match.place&&wide?withNotableCategory(match.place,element.tags):match.place;
      if(place&&(categories.has(place.category)||wide&&extras.has(place.category)))result.push(place);
      if(result.length>=240)break;
    }
    return result;
  };
}
