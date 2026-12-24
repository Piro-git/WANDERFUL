import {distanceMeters} from './places.js';

// Shared place kind strings for all search sources. places.js holds the
// Supabase/Overpass tag mapping; geoapifyPlaces.js and wikidataAreaPlaces.js
// hold their own mappings for the same strings.
export const HIGHLIGHT_PLACE_KINDS=Object.freeze(['viewpoint','peak','waterfall','lake','hut','landmark',
  'castle','cave','gorge','rock','food','swimming','spring']);
export const STAY_PLACE_KINDS=Object.freeze(['alpine_hut','wilderness_hut','campsite','emergency_shelter']);
export const ALL_PLACE_KINDS=Object.freeze([...HIGHLIGHT_PLACE_KINDS,...STAY_PLACE_KINDS]);
export const MERGE_LIMITS=Object.freeze({maximumPlaces:80,duplicateNameMeters:250});

const nameKey=s=>s.normalize('NFKC').toLocaleLowerCase('en').replace(/[^\p{L}\p{N}]+/gu,' ').trim();

// Groups arrive in precedence order: the versioned Supabase copy, then
// Geoapify's OSM records, then Wikidata items. A later record is dropped when it
// repeats an earlier OSM identity, an OSM wikidata link, or the same name of the
// same kind nearby. Each kind keeps an equal share, as in the Overpass search.
export function mergePlaceRecords(request,groups) {
  const perKind=Math.floor(MERGE_LIMITS.maximumPlaces/request.kinds.length);
  const kept=[],ids=new Set(),linked=new Set(),counts=new Map();
  for(const group of groups)for(const place of group??[]) {
    if(!request.kinds.includes(place.category)||ids.has(place.id))continue;
    if(place.source?.provider==='wikidata'&&linked.has(place.wikidataId))continue;
    if((counts.get(place.category)??0)>=perKind)continue;
    if(kept.some(other=>other.category===place.category&&nameKey(other.name)===nameKey(place.name)&&
      distanceMeters(other.coordinate,place.coordinate)<=MERGE_LIMITS.duplicateNameMeters))continue;
    kept.push(place);ids.add(place.id);
    if(place.wikidataId)linked.add(place.wikidataId);
    counts.set(place.category,(counts.get(place.category)??0)+1);
  }
  return kept;
}

// Known sights come first. They may lie outside the searched categories and
// carry the version that the other distributors leave out, so they replace a
// second record of the same place.
export function withKnownHighlights(known,places) {
  if(!known.length)return places;
  const same=(a,b)=>a.id===b.id||a.wikidataId&&a.wikidataId===b.wikidataId||
    nameKey(a.name)===nameKey(b.name)&&distanceMeters(a.coordinate,b.coordinate)<=MERGE_LIMITS.duplicateNameMeters;
  return [...known,...places.filter(p=>!known.some(k=>same(k,p)))].slice(0,MERGE_LIMITS.maximumPlaces);
}
