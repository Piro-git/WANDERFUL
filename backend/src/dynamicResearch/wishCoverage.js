import {WISH_KINDS} from '../intentSchema.js';
import {distanceMeters,validCoordinate,safeLabel} from './places.js';
import {WATERFALL_APPROACH_KIND,waterfallApproachText} from './waterfallApproach.js';

// Deterministic check of what the user asked to see against the measured route.
// Only mapped source records and GraphHopper geometry are used: a category is a
// mapped fact, never a promise of scenery, access, opening hours or safety.
export const WISH_COVERAGE_LIMITS=Object.freeze({kinds:8,places:3,trails:3,onRouteMeters:100,candidates:3});
const KINDS=new Set(WISH_KINDS);
const LEGACY_WATERFALL_WISHES=new Set(['waterfall','waterfalls','wasserfall','wasserfälle']);
// A wished kind is met by these mapped categories. Kept narrow on purpose: an
// alpine hut is not evidence of food, so `food` needs a mapped food record.
const SATISFIES=Object.freeze({hut:['hut','alpine_hut','wilderness_hut']});
export const matchesKind=(kind,category)=>(SATISFIES[kind]??[kind]).includes(category);

const STOPWORDS=new Set(['der','die','das','den','dem','des','the','am','an','zum','zur','zu','bei','beim']);
export function foldedName(value) {
  if(typeof value!=='string')return '';
  return value.normalize('NFKC').toLocaleLowerCase('de').replace(/ä/g,'ae').replace(/ö/g,'oe').replace(/ü/g,'ue').replace(/ß/g,'ss')
    .normalize('NFKD').replace(/\p{M}+/gu,'').split(/[^\p{L}\p{N}]+/u).filter(w=>w&&!STOPWORDS.has(w)).join(' ');
}
// Exact identity after spelling folding only. "Kleiner Brocken" is not "Brocken".
export const sameName=(a,b)=>{const x=foldedName(a);return x.length>=3&&x===foldedName(b);};

// Explicit kinds from the intent step; older apps only send desired features
// (sometimes as display labels). "water" is ambiguous and never becomes a kind.
export function requestedWishKinds(request) {
  const explicit=Array.isArray(request?.understanding?.wishKinds)?request.understanding.wishKinds:[];
  const legacy=(Array.isArray(request?.preferences?.desiredFeatures)?request.preferences.desiredFeatures:[])
    .map(f=>typeof f==='string'?f.trim().toLowerCase():'').map(f=>f==='views'?'viewpoint':f);
  const restated=request?.understanding?.wishes;
  const hasWaterfallWish=Array.isArray(restated)&&restated.some(wish=>typeof wish==='string'&&LEGACY_WATERFALL_WISHES.has(wish.trim().toLowerCase()));
  return [...new Set([...explicit,...legacy,...(hasWaterfallWish?['waterfall']:[])].filter(k=>KINDS.has(k)))].slice(0,WISH_COVERAGE_LIMITS.kinds);
}
// A plain wish for the woods or the water around the way, in the user's own words
// ("durch den Wald", "am Wasser entlang"). It names no place, and the map can measure it.
const SURROUNDINGS=Object.freeze([['forest','wald|wälder|waldwege|forest|forests|woods|woodland'],['water','wasser|water']]
  .map(([wish,words])=>[wish,new RegExp(`^(?:(?:gern|gerne|viel|möglichst|durch|im|in|am|an|mit|den|dem|das|der|die|lots of|much|through|along|by|past|near|with|the)\\s+)*(?:${words})(?:\\s+(?:entlang|vorbei))?$`,'iu')]));
export const surroundingWish=text=>SURROUNDINGS.find(([,pattern])=>pattern.test(String(text).trim()))?.[0]??null;
// The saved profile tells what someone usually likes. It may shape a walk. Unlike a
// wish for this walk, it never forces a place into it.
export const withoutProfileWishes=request=>request?.preferences?.preferenceOrigin==='saved_profile'
  ?{...request,preferences:{...request.preferences,desiredFeatures:[]}}:request;
// Kinds the user stated as a requirement: a marked subset of the wished kinds.
export function requiredWishKinds(request) {
  const wished=new Set(requestedWishKinds(request));
  const required=Array.isArray(request?.understanding?.requiredWishKinds)?request.understanding.requiredWishKinds:[];
  return new Set(required.filter(k=>wished.has(k)));
}
const texts=(list,count)=>[...new Set((Array.isArray(list)?list:[]).map(x=>safeLabel(x,80)).filter(Boolean))].slice(0,count);

// The prompt's language for the guide text; the app locale breaks a tie.
export function promptLanguage(request) {
  const text=` ${(request?.prompt??'').toLocaleLowerCase('de')} `;
  const count=words=>words.reduce((n,w)=>n+(text.match(new RegExp(`(?<![\\p{L}])${w}(?![\\p{L}])`,'gu'))?.length??0),0);
  const de=count(['und','ich','möchte','über','mit','nach','von','zum','zur','eine?','einen','der','die','das','wandern','wanderung','rundwanderung','gern','noch','sehen','auf'])+(/[äöüß]/.test(text)?2:0);
  const en=count(['and','i','want','would','like','with','from','to','the','a','an','hike','walk','loop','around','over','through','please']);
  return de>en?'de':en>de?'en':request?.locale==='de'?'de':'en';
}

// Cumulative distance along the measured path, with point-to-segment projection
// so sparse vertices cannot hide a place next to a long straight segment.
export function pathProfile(coordinates) {
  if(!Array.isArray(coordinates)||coordinates.length<2)return null;
  const points=coordinates.map(p=>({longitude:p?.[0],latitude:p?.[1]}));
  if(points.some(p=>!validCoordinate(p)))return null;
  const along=[0];
  for(let i=1;i<points.length;i++)along.push(along[i-1]+distanceMeters(points[i-1],points[i]));
  return {points,along};
}
function segmentApproach(profile,i,target) {
  const a=profile.points[i],b=profile.points[i+1];
  const k=Math.cos(target.latitude*Math.PI/180)*111320,m=110540;
  const wrapLongitude=value=>((value+540)%360)-180;
  const ax=wrapLongitude(a.longitude-target.longitude)*k,ay=(a.latitude-target.latitude)*m;
  const bx=ax+wrapLongitude(b.longitude-a.longitude)*k,by=(b.latitude-target.latitude)*m;
  const dx=bx-ax,dy=by-ay,len=dx*dx+dy*dy;
  const t=len>0?Math.max(0,Math.min(1,-(ax*dx+ay*dy)/len)):0;
  return {distance:Math.hypot(ax+t*dx,ay+t*dy),along:profile.along[i]+t*(profile.along[i+1]-profile.along[i])};
}
// First approach within the on-route radius at or after `fromAlong`, taking the
// closest point of that approach; otherwise the closest point overall.
export {approach as profileApproach};
function approach(profile,target,fromAlong=0) {
  let best=null,window=null;
  for(let i=0;i<profile.points.length-1;i++) {
    const s=segmentApproach(profile,i,target);
    if(!best||s.distance<best.distance)best=s;
    if(profile.along[i+1]<fromAlong)continue;
    if(s.distance<=WISH_COVERAGE_LIMITS.onRouteMeters) {if(!window||s.distance<window.distance)window=s;}
    else if(window)break;
  }
  return window??best;
}
const visitTarget=p=>p.access?.state==='documented'&&p.access?.target?.kind==='entrance'&&validCoordinate(p.access.target.coordinate)?p.access.target.coordinate:p.coordinate;
// Measured position of each selected stop in visit order (km along the path and
// distance from it), with the same projection the wish check uses.
export function routeStopPositions(coordinates,selectedPlaces) {
  const profile=pathProfile(coordinates);
  if(!profile)return null;
  let from=0;
  return selectedPlaces.map(place=>{
    const a=validCoordinate(visitTarget(place))?approach(profile,visitTarget(place),from):null;
    if(a&&a.distance<=WISH_COVERAGE_LIMITS.onRouteMeters)from=a.along;
    return {place,along:a?.along??null,distance:a?.distance??null};
  });
}
// Same position for any mapped place (passed places such as a mapped café).
export function routeApproach(coordinates,coordinate) {
  const profile=pathProfile(coordinates);
  return profile&&validCoordinate(coordinate)?approach(profile,coordinate):null;
}
const placeView=(p,a,role)=>({id:p.id,name:p.name,category:p.category??null,role,
  alongRouteMeters:role==='candidate'||!a?null:Math.round(a.along),distanceFromRouteMeters:a?Math.round(a.distance):null});

// The largest measured length the request allows. Without an explicit size the
// frame is a planning heuristic (half again, at least 3 km more), not a claim.
export function allowedDistanceMeters(request,statistics) {
  const limits=[request?.constraints?.maximumDistanceKm,request?.intent?.targetDistanceKm&&request.intent.targetDistanceKm*1.3]
    .filter(x=>Number.isFinite(x)&&x>0).map(x=>x*1000);
  if(limits.length)return Math.min(...limits);
  const measured=statistics?.distanceMeters;
  return Number.isFinite(measured)&&measured>0?Math.max(measured*1.5,measured+3000):null;
}
// Walking distance is never shorter than the straight line, so this bound only
// rules out places that no route within the frame could reach.
function straightLineLowerBound(request,place) {
  const end=request.intent?.routeType==='loop'?request.anchor:request.end;
  return validCoordinate(end)?distanceMeters(request.anchor,place.coordinate)+distanceMeters(place.coordinate,end):2*distanceMeters(request.anchor,place.coordinate);
}
function candidateReason(request,place,{failedPlaces,allowed,attempted}) {
  if(attempted?.has(place.id))return attempted.get(place.id);
  if(place.access?.state==='excluded')return 'access_excluded';
  if(failedPlaces?.has(place.id))return 'routing_failed';
  if(Number.isFinite(allowed)&&straightLineLowerBound(request,place)>allowed)return 'outside_distance';
  return 'not_included';
}

/**
 * One item per wished kind, named destination and named trail:
 * on_route (stop or passed within 100 m, with km along the measured route),
 * not_on_route (mapped nearby, with the reason), not_found (nothing returned
 * by the search / no unique match) or not_checked (not searched or not checkable).
 */
export function computeWishCoverage({request,selectedPlaces=[],path,places=[],failedPlaces=new Map(),searchedKinds=new Set(),
  resolutionOutcomes=new Map(),unavailableKinds=new Set(),categorySourceUnavailable=false,statistics,attempted=new Map(),stopVisits=[]}) {
  const profile=pathProfile(path);
  const allowed=allowedDistanceMeters(request,statistics);
  const selectedIds=new Set(selectedPlaces.map(p=>p.id));
  // A ride that stops at the nearest rideable point does not reach the stop itself.
  const approached=new Set(stopVisits.filter(v=>v?.targetKind==='bike_network_point').map(v=>v.placeId));
  const waterfallApproaches=new Map(stopVisits.filter(v=>v?.targetKind===WATERFALL_APPROACH_KIND).map(v=>[v.waterfallId,v]));
  const stops=[];let from=0;
  for(const place of selectedPlaces) {
    const a=profile&&validCoordinate(visitTarget(place))?approach(profile,visitTarget(place),from):null;
    if(a&&a.distance<=WISH_COVERAGE_LIMITS.onRouteMeters)from=a.along;
    stops.push({place,a});
  }
  const others=places.filter(p=>p&&!selectedIds.has(p.id)&&validCoordinate(p.coordinate));
  const nearest=new Map();
  const near=p=>{if(!profile)return null;if(!nearest.has(p.id))nearest.set(p.id,approach(profile,p.coordinate));return nearest.get(p.id);};
  const passed=p=>{const a=near(p);return a&&a.distance<=WISH_COVERAGE_LIMITS.onRouteMeters?a:null;};
  const byRoute=(x,y)=>(near(x)?.distance??Infinity)-(near(y)?.distance??Infinity)||x.id.localeCompare(y.id);
  const settle=(base,matching)=>{
    const stop=stops.find(s=>matching(s.place)&&!approached.has(s.place.id));
    if(stop)return {...base,status:'on_route',reason:null,place:placeView(stop.place,stop.a,'stop')};
    const pass=others.filter(p=>matching(p)&&p.access?.state!=='excluded'&&!failedPlaces.has(p.id)&&!waterfallApproaches.has(p.id)&&passed(p)).sort(byRoute)[0];
    if(pass)return {...base,status:'on_route',reason:null,place:placeView(pass,passed(pass),'passed')};
    // Reported with its measured distance, never offered again as a repair candidate.
    const short=stops.find(s=>matching(s.place)&&approached.has(s.place.id));
    if(short)return {...base,status:'not_on_route',reason:'routing_failed',place:placeView(short.place,near(short.place),'candidate'),candidateIds:[]};
    const waterfall=others.find(p=>matching(p)&&waterfallApproaches.has(p.id));
    if(waterfall) {
      const {placeId,straightLineOffsetMeters}=waterfallApproaches.get(waterfall.id);
      return {...base,status:'not_on_route',reason:'routing_failed',place:placeView(waterfall,near(waterfall),'candidate'),
        approach:{reason:'nearest_reachable_point',placeId,straightLineOffsetMeters},candidateIds:[]};
    }
    const candidates=others.filter(matching).sort(byRoute);
    if(!candidates.length)return null;
    // Prefer a candidate that could still be included over a ruled-out one.
    const reasons=candidates.map(p=>candidateReason(request,p,{failedPlaces,allowed,attempted}));
    const index=Math.max(0,reasons.indexOf('not_included'));
    return {...base,status:'not_on_route',reason:reasons[index],place:placeView(candidates[index],near(candidates[index]),'candidate'),
      candidateIds:candidates.filter((_,i)=>reasons[i]==='not_included').slice(0,WISH_COVERAGE_LIMITS.candidates).map(p=>p.id)};
  };
  // `required: true` marks what the user stated as a requirement. A requirement
  // that is not on the route is reported, never hidden and never invented.
  const items=[];
  const requiredKinds=requiredWishKinds(request);
  for(const kind of requestedWishKinds(request)) {
    const base={id:`kind:${kind}`,type:'kind',wish:kind,...(requiredKinds.has(kind)?{required:true}:{})};
    items.push(settle(base,p=>matchesKind(kind,p.category))??
      (searchedKinds.has(kind)?{...base,status:'not_found',reason:'not_mapped_in_search_area',place:null}
        :{...base,status:'not_checked',reason:unavailableKinds.has(kind)||categorySourceUnavailable?'source_unavailable':'not_searched',place:null}));
  }
  // Requested destinations: the user's own names, plus names the planner had to
  // treat as required but could not confirm, so a drop is never silent.
  const mustVisit=texts(request?.understanding?.mustVisitPlaces,WISH_COVERAGE_LIMITS.places);
  const unconfirmed=[...resolutionOutcomes.entries()].filter(([name,o])=>o.required&&o.state!=='resolved'&&!mustVisit.some(m=>m===name||sameName(m,name))).map(([name])=>name);
  // Reserve room for all explicit requests within the app's 16-item envelope.
  const trails=texts(request?.understanding?.namedTrails,WISH_COVERAGE_LIMITS.trails);
  const extraSlots=Math.min(WISH_COVERAGE_LIMITS.places,16-items.length-mustVisit.length-trails.length);
  [...mustVisit,...texts(unconfirmed,extraSlots)].forEach((name,i)=>{
    // A destination the user named is always a requirement.
    const base={id:`place:${i}`,type:'place',wish:name,required:true};
    const outcomes=[...resolutionOutcomes.entries()].filter(([query])=>query===name||sameName(query,name)).map(([,o])=>o);
    const resolvedIds=new Set(outcomes.filter(o=>o.state==='resolved').map(o=>o.placeId));
    const state=outcomes.at(-1)?.state;
    const settled=resolvedIds.size?settle(base,p=>resolvedIds.has(p.id)):
      state==='ambiguous'||state==='no_match_in_region'?null:settle(base,p=>sameName(p.name,name));
    if(settled)return items.push(settled);
    items.push(state==='ambiguous'||state==='no_match_in_region'?{...base,status:'not_found',reason:state==='ambiguous'?'ambiguous_match':'no_match',place:null}
      :{...base,status:'not_checked',reason:state==='unavailable'?'source_unavailable':'not_searched',place:null});
  });
  // Named trails: GraphHopper geometry carries no route relation, so following a
  // named trail cannot be confirmed here. Say so instead of implying it.
  trails.forEach((name,i)=>
    items.push({id:`trail:${i}`,type:'trail',wish:name,status:'not_checked',reason:'trail_not_checked',place:null}));
  return {schemaVersion:1,language:promptLanguage(request),allowedDistanceMeters:allowed===null?null:Math.round(allowed),items};
}

// Public, app-facing view: candidate IDs are planner-internal revision hints.
export function publicWishCoverage(coverage) {
  return {schemaVersion:1,language:coverage.language,items:coverage.items.map(({candidateIds,...item})=>item)};
}

// A new route can bypass a wish that was previously passed between stops.
// Only a newly met requirement may displace a preference, never a requirement.
export function improvesWishCoverage(before,after) {
  const fulfilled=new Set(after.items.filter(i=>i.status==='on_route').map(i=>i.id));
  const gained=before.items.filter(i=>i.status!=='on_route'&&fulfilled.has(i.id));
  const gainedRequired=gained.some(i=>i.required);
  return gained.length>0&&before.items.every(i=>i.status!=='on_route'||fulfilled.has(i.id)||(gainedRequired&&!i.required));
}

// Application-side wish repair: insert the closest still-possible candidate of each
// missing wish into the itinerary at the cheapest straight-line position (within
// the stop limit; an optional stop that serves no wish may give way). A candidate whose
// straight-line itinerary already exceeds the size frame cannot fit and is reported.
export function wishRevision(coverage,{request,selectedPlaces,places,requiredPlaceIds,maximumStops=3}) {
  // Requirements are repaired first: with few stops, a preference
  // must never take the place a requirement needs. On a hike a named
  // destination may itself meet a required category and save a stop.
  const hiking=request.intent?.activityType==='hiking';
  const priority=i=>hiking&&i.type==='place'?2:Number(i.required===true);
  const missing=coverage.items.filter(i=>i.status==='not_on_route'&&i.candidateIds?.length)
    .sort((a,b)=>priority(b)-priority(a));
  if(!missing.length)return null;
  const byId=new Map(places.map(p=>[p.id,p]));
  const end=request.intent?.routeType==='loop'?request.anchor:request.end;
  const length=stops=>{const points=[request.anchor,...stops.map(p=>p.coordinate),...(validCoordinate(end)?[end]:[])];let n=0;for(let i=1;i<points.length;i++)n+=distanceMeters(points[i-1],points[i]);return n;};
  const allowed=coverage.allowedDistanceMeters;
  const servedBy=required=>new Set(coverage.items.filter(i=>i.status==='on_route'&&i.place?.role==='stop'&&(!required||i.required===true)).map(i=>i.place.id));
  const serving=servedBy(false),servingRequired=servedBy(true);
  let itinerary=[...selectedPlaces];const inserted=[],tooFar=[];
  for(const wish of missing) {
    if(hiking&&wish.type==='kind'&&inserted.some(id=>matchesKind(wish.wish,byId.get(id).category)))continue;
    for(const id of wish.candidateIds) {
      const candidate=byId.get(id);
      if(!candidate||itinerary.some(p=>p.id===id))continue;
      let base=itinerary;
      if(base.length>=maximumStops) {
        // A stop that serves no wish gives way first. For a requirement, a stop
        // that only serves a preference may give way too; one that serves
        // another requirement never does.
        const free=p=>!requiredPlaceIds.has(p.id)&&!inserted.includes(p.id);
        let removable=base.filter(p=>free(p)&&!serving.has(p.id));
        if(!removable.length&&wish.required===true)removable=base.filter(p=>free(p)&&!servingRequired.has(p.id));
        if(!removable.length)break;
        const drop=removable.map(p=>[p,length(base.filter(q=>q!==p))]).sort((a,b)=>a[1]-b[1])[0][0];
        base=base.filter(p=>p!==drop);
      }
      const [order,meters]=Array.from({length:base.length+1},(_,i)=>[...base.slice(0,i),candidate,...base.slice(i)])
        .map(o=>[o,length(o)]).sort((a,b)=>a[1]-b[1])[0];
      if(Number.isFinite(allowed)&&meters>allowed){tooFar.push(id);continue;}
      itinerary=order;inserted.push(id);break;
    }
  }
  return {suggestedPlaceIds:inserted.length?itinerary.map(p=>p.id):null,insertedPlaceIds:inserted,tooFarPlaceIds:tooFar};
}

const LABELS=Object.freeze({
  de:{viewpoint:'Aussichtspunkt',peak:'Gipfel',waterfall:'Wasserfall',lake:'See',hut:'Hütte',landmark:'Denkmal',castle:'Burg oder Schloss',cave:'Höhle',gorge:'Schlucht',rock:'Felsen',food:'Einkehr',swimming:'Badestelle',spring:'Quelle',
    alpine_hut:'Hütte',wilderness_hut:'Hütte',campsite:'Zeltplatz',emergency_shelter:'Schutzhütte'},
  en:{viewpoint:'viewpoint',peak:'summit',waterfall:'waterfall',lake:'lake',hut:'hut',landmark:'monument',castle:'castle',cave:'cave',gorge:'gorge',rock:'rock formation',food:'place to eat',swimming:'swimming spot',spring:'spring',
    alpine_hut:'hut',wilderness_hut:'hut',campsite:'campsite',emergency_shelter:'shelter'}});
export const kindLabel=(language,kind)=>LABELS[language][kind]??null;
export const km=(language,meters)=>(meters/1000).toLocaleString(language==='de'?'de-DE':'en-GB',{minimumFractionDigits:1,maximumFractionDigits:1});
const clip=(text,max)=>text.length<=max?text:text.slice(0,max-1).trimEnd()+'…';
const wishName=(language,item)=>item.type==='kind'?kindLabel(language,item.wish)??item.wish:item.wish;
function placePhrase(language,item) {
  const p=item.place,label=kindLabel(language,p.category);
  const name=label&&!sameName(p.name,label)?`${p.name} (${label})`:p.name;
  if(!Number.isFinite(p.alongRouteMeters))return name;
  const off=p.distanceFromRouteMeters>25?(language==='de'?`, ca. ${p.distanceFromRouteMeters} m abseits`:`, about ${p.distanceFromRouteMeters} m off the path`):'';
  return language==='de'?`${name} bei km ${km(language,p.alongRouteMeters)}${off}`:`${name} at km ${km(language,p.alongRouteMeters)}${off}`;
}
const REASONS=Object.freeze({
  de:{outside_distance:'gefunden, aber zu weit für den Längenrahmen dieser Tour',routing_failed:'gefunden, aber auf kartierten Wegen nicht erreicht',
    access_excluded:'gefunden, Zugang laut Kartendaten ausgeschlossen',not_included:'gefunden, aber nicht in diese Route einbezogen',
    not_mapped_in_search_area:'bei der Kartensuche nicht gefunden',ambiguous_match:'in den Kartendaten nicht eindeutig gefunden',no_match:'in den Kartendaten nicht gefunden',
    source_unavailable:'Kartendaten waren gerade nicht verfügbar',not_searched:'nicht geprüft',trail_not_checked:'Wegverlauf wird nicht geprüft'},
  en:{outside_distance:'found, but too far for the size of this outing',routing_failed:'found, but not reached on mapped paths',
    access_excluded:'found, but access is excluded in the map data',not_included:'found, but not included in this route',
    not_mapped_in_search_area:'not found in the map search',ambiguous_match:'no unique match in the map data',no_match:'not found in the map data',
    source_unavailable:'map data was unavailable',not_searched:'not checked',trail_not_checked:'following the trail is not checked'}});
// Name and reason for each wish that is not on the route, from item fields only.
export function openWishParts(coverage) {
  const language=coverage.language==='de'?'de':'en';
  // An open requirement is named before open preferences.
  return coverage.items.filter(i=>i.status!=='on_route').sort((a,b)=>Number(b.required===true)-Number(a.required===true)).map(i=>{
    if(i.approach)return [wishName(language,i),waterfallApproachText(language,i.place.name,i.approach.straightLineOffsetMeters)];
    const reason=REASONS[language][i.reason]??REASONS[language].not_searched;
    return [wishName(language,i),i.place&&i.type==='kind'?`${i.place.name} ${reason}`:reason];
  });
}
export const openWishLines=coverage=>openWishParts(coverage).map(([name,reason])=>clip(`${name}: ${reason}`,240));
// Short guide text in the prompt's language from measured and mapped facts only.
export function guideText(coverage,{statistics,routeType}) {
  const language=coverage.language==='de'?'de':'en';
  const distance=statistics?.distanceMeters,ascent=statistics?.elevationGainMeters;
  const shape=routeType==='loop'?(language==='de'?'Rundtour':'Loop'):(language==='de'?'Strecke':'Route');
  const climb=Number.isFinite(ascent)?(language==='de'?` und ${Math.round(ascent).toLocaleString('de-DE')} Höhenmetern`:` with ${Math.round(ascent).toLocaleString('en-GB')} m of climbing`):'';
  const sentences=[language==='de'?`${shape} mit ${km(language,distance)} km${climb} (gemessen).`:`${shape} of ${km(language,distance)} km${climb} (measured).`];
  const on=coverage.items.filter(i=>i.status==='on_route');
  const seen=new Set(),phrases=[];
  for(const item of on){if(seen.has(item.place.id))continue;seen.add(item.place.id);phrases.push(placePhrase(language,item));}
  if(phrases.length)sentences.push((language==='de'?'Auf der Route: ':'On the route: ')+phrases.join(', ')+'.');
  const open=openWishParts(coverage).map(([name,reason])=>`${name} (${reason})`);
  if(open.length)sentences.push((language==='de'?'Noch offen: ':'Still open: ')+open.join(', ')+'.');
  const closing=language==='de'?'Kartierte Orte sind keine Garantie für Aussicht, Zugang oder Sicherheit; prüfe vor dem Start Wetter und Wegzustand.'
    :'Mapped places do not guarantee views, access or safety; check weather and trail conditions before you start.';
  let text=sentences[0];
  for(const sentence of sentences.slice(1)){const next=`${text} ${sentence}`;if(next.length+closing.length+1>600)break;text=next;}
  return clip(`${text} ${closing}`,600);
}
