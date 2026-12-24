import {distanceMeters,safeLabel} from './places.js';
import {matchesKind,requestedWishKinds,requiredWishKinds,sameName} from './wishCoverage.js';
import {waterfallApproachText,WATERFALL_APPROACH_KIND} from './waterfallApproach.js';

export const matchesName=(a,b)=>a===b||sameName(a,b);

// Only identities established for explicit user names can acquire priority.
// Never infer that two same-name records are interchangeable.
export function namedHikingStops(request,checked,places,failed) {
  const ids=new Set();
  const end=request.intent.routeType==='loop'?request.anchor:request.end;
  const max=request.constraints?.maximumDistanceKm;
  for(const {state,placeId} of checked.values()) {
    const p=places.get(placeId);
    if(state!=='resolved'||!p||failed.has(p.id)||p.access?.state==='excluded')continue;
    // Leave provably infeasible stops to the explicit outside_distance
    // explanation instead of invalidating every candidate for this request.
    const target=p.access?.target?.kind==='entrance'?p.access.target.coordinate:p.coordinate;
    if(max>0&&distanceMeters(request.anchor,target)+distanceMeters(target,end)>max*1000)continue;
    ids.add(p.id);
  }
  return ids;
}

// Only change the application proposal. The signed model history is immutable.
// Keep the relative order of retained stops. A straight-line delta chooses
// insertion order only. All normal routing and hard limits still apply.
export function includeNamedStops(request,chosen,named,required,places,maximumStops=3) {
  const ids=[...chosen];
  const protectedIds=new Set([...required,...named]);
  const end=request.intent.routeType==='loop'?request.anchor:request.end;
  const length=order=>{
    const points=[request.anchor,...order.map(id=>places.get(id).coordinate),end];
    return points.slice(1).reduce((sum,p,i)=>sum+distanceMeters(points[i],p),0);
  };
  const wished=requestedWishKinds(request),mandatory=requiredWishKinds(request);
  const met=order=>wished.filter(k=>order.some(id=>matchesKind(k,places.get(id).category)));
  for(const id of named) {
    if(ids.includes(id))continue;
    if(ids.length===maximumStops) {
      // Preserve coverage of distinct categories, including those now met
      // by the named destination itself, before comparing detours.
      const options=ids.filter(candidate=>!protectedIds.has(candidate)).map(candidate=>{
        const remaining=ids.filter(x=>x!==candidate),covered=met([...remaining,id]);
        return {candidate,required:covered.filter(k=>mandatory.has(k)).length,all:covered.length,length:length(remaining)};
      }).sort((a,b)=>b.required-a.required||b.all-a.all||a.length-b.length);
      if(!options.length)return null;
      ids.splice(ids.indexOf(options[0].candidate),1);
    }
    const positions=Array.from({length:ids.length+1},(_,i)=>({i,length:length([...ids.slice(0,i),id,...ids.slice(i)])}));
    ids.splice(positions.sort((a,b)=>a.length-b.length)[0].i,0,id);
  }
  return ids;
}

// Optional suggestions are not user wishes. Only mention exact map records
// the planner proposed or resolved, never the entire discovery result or
// raw model text. Keep this separate from the model-written narration.
export function explainOmittedHighlights(told,{selected,coverage,measured,considered,places,failed,outcomes,displacedIds}) {
  if(!told?.guide)return told;
  const {guide}=told,de=guide.language==='de';
  const covered=new Set([...selected.map(p=>p.id),...coverage.items.map(i=>i.place?.id)]);
  const waterfall=new Map((measured.stopVisits??[]).filter(v=>v.targetKind===WATERFALL_APPROACH_KIND).map(v=>[v.waterfallId,v]));
  const proposals=new Set([...considered,...[...outcomes.values()].filter(o=>o.state==='resolved').map(o=>o.placeId)]);
  const notes=[],providers=new Set(guide.providers);
  for(const id of proposals) {
    const p=places.get(id);
    if(!p?.source||covered.has(id)||p.routingRole==='shaping')continue;
    const name=safeLabel(p.name);
    if(!name||name===id||coverage.items.some(i=>i.type==='place'&&matchesName(i.wish,name)))continue;
    const visit=waterfall.get(id);
    let note;
    if(visit)note=waterfallApproachText(guide.language,name,visit.straightLineOffsetMeters);
    else if(p.access?.state==='excluded')note=de?`Für „${name}“ schließen die Kartendaten den Zugang aus.`:`Map data excludes access to “${name}”.`;
    else if(failed.has(id))note=de?`Die berechnete Route konnte „${name}“ nicht als Stopp erreichen.`:`The calculated route could not reach “${name}” as a stop.`;
    else if(displacedIds.has(id))note=de?`Ein gewünschter Stopp hatte Vorrang vor „${name}“.`:`A requested stop took priority over “${name}”.`;
    else note=de?`„${name}“ wurde als möglicher Stopp geprüft und ist in dieser Variante nicht eingeplant.`:`“${name}” was considered as a possible stop and is left out of this itinerary.`;
    if(notes.includes(note))continue;
    notes.push(note);
    if(['openstreetmap','wikidata','geoapify'].includes(p.source.provider))providers.add(p.source.provider);
    if(p.source.distributor==='geoapify')providers.add('geoapify');
  }
  if(!notes.length)return told;
  // The app accepts at most ten sections, each with at most 480 characters.
  // Leave the entire existing wish explanation and the closing hints intact.
  let text='';
  for(const [i,note] of notes.entries()) {
    const next=[text,note].filter(Boolean).join(' ');
    if(next.length>440) {
      const n=notes.length-i;
      text+=de?` Weitere Vorschläge ohne Stopp (${n}).`:` Other omitted suggestions (${n}).`;
      break;
    }
    text=next;
  }
  const sections=[...guide.sections];
  sections.splice(sections.length-1,0,{kind:'open',text});
  return {...told,guide:{...guide,providers:[...providers],sections}};
}
