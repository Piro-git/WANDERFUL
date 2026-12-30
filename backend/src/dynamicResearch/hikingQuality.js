import {hikingOverlap} from './hikingRetrace.js';
import {connectionCosts} from './trailNetwork.js';
import {remainingUnchecked} from './guideStory.js';
import {CIRCUIT_LIMITS,circuitShapingPlaces,routeCharacter} from './circuitRouting.js';
import {pointAt} from './forestAreas.js';
import {distanceMeters} from './places.js';
import {hikingWayBounds,pavedBounds} from './wayShares.js';
import {km,pathProfile,routeApproach,routeStopPositions,surroundingWish} from './wishCoverage.js';

// Multi-day trips may use incomplete data to locate a documented street.
// Other trips retain the complete-classification requirement.
export function hikingProfile(measured,request,allowPartial=false) {
  const character=routeCharacter(measured,request);
  if(character.street===null&&!allowPartial)return null;
  const ways=hikingWayBounds(measured.path);
  if(!ways)return null;
  const {longest,midpoint}=ways;
  const weak=longest>=500||ways.street.min>=0.25;
  const profile=pathProfile(measured.path.points.coordinates);
  if(!profile)return null;
  return {...character,allowPartial,trail:ways.trail.min,longest,
    ...(character.street===null?{bounds:ways}:{}),
    weak:weak?{along:midpoint,coordinate:pointAt(profile,midpoint)}:null};
}

// Keep the first accepted route unless the gain is measurable and does not
// trade off another measured preference, an easy grade or the requested size.
export function improvesHike(before,after,original,trial,forestRequested,forest,overlapFor=hikingOverlap) {
  if(!before||!after)return false;
  // Compare the best plausible original to the worst plausible detour.
  // Never publish these internal limits as measured percentages.
  if(before.bounds)before={...before,street:before.bounds.street.min,trail:before.bounds.trail.max};
  const classifiedRun=after.longest;
  if(after.bounds)after={...after,street:after.bounds.street.max,longest:after.bounds.maximumRun};
  const old=original.statistics,next=trial.statistics;
  if(!(old?.distanceMeters>0&&next?.distanceMeters>0&&next.distanceMeters<=old.distanceMeters*1.15))return false;
  if(Number.isFinite(old.durationSeconds)&&!(next.durationSeconds>0&&next.durationSeconds<=old.durationSeconds*1.15))return false;
  for(const key of ['builtWays','paved','repeat','gainPerKm','deviation']) {
    if(Number.isFinite(before[key])&&(!Number.isFinite(after[key])||after[key]>before[key]+1e-6))return false;
  }

  if(forestRequested&&(!forest||forest[1]<=0||forest[1]<forest[0]))return false;
  if(before.allowPartial&&Number.isFinite(before.repeat)&&(before.repeat>0||after.repeat>0)) {
    const a=overlapFor(original),b=overlapFor(trial);
    if(!a||!b||b.meters>a.meters+1)return false;
    if(a.meters-b.meters>=500&&after.repeat<before.repeat&&classifiedRun<=before.longest+1) {
      const was=hikingWayBounds(original.path),now=hikingWayBounds(trial.path);
      const oldSurface=pavedBounds(original.path),newSurface=pavedBounds(trial.path);
      const noMore=(x,y)=>y<=x+1e-6&&y*next.distanceMeters<=x*old.distanceMeters+1;
      if(was&&now&&noMore(was.street.min,now.street.min)&&noMore(was.street.max,now.street.max)&&
        now.trail.min>=was.trail.min&&(!oldSurface||(newSurface&&noMore(oldSurface.min,newSurface.min)&&
        noMore(oldSurface.max,newSurface.max))))return true;
    }
  }
  // Some providers only classify streets, leaving every other way unknown.
  // Count all unknown trial surface as paved and unknown original as unpaved. This proves less pavement,
  // never that an unclassified way is a trail or in woodland.
  if(before.allowPartial&&before.bounds?.street.max>=1-1e-6&&after.bounds?.street.max>=1-1e-6) {
    const a=pavedBounds(original.path)?.min,b=pavedBounds(trial.path)?.max;
    return Number.isFinite(a)&&Number.isFinite(b)&&a-b>=0.02&&a*old.distanceMeters-b*next.distanceMeters>=500&&
      after.bounds.street.min*next.distanceMeters<=before.street*old.distanceMeters&&
      before.longest-after.bounds.longest>=500;
  }
  if(!Number.isFinite(after.street)||after.street>before.street+1e-6||
    after.trail+1e-6<before.trail||after.longest>before.longest+1)return false;
  // On a long journey a substantial street bypass can be well below
  // five percentage points. A longer path alone must not dilute the share.
  if(before.allowPartial) {
    const saved=old.distanceMeters*before.street-next.distanceMeters*after.street;
    if(saved < -1)return false;
    if(saved>=500&&before.longest-after.longest>=500)return true;
  }
  return before.street-after.street>=0.05||after.trail-before.trail>=0.1||
    (forestRequested&&forest[1]-forest[0]>=0.125);
}

// The same highlights joined by mapped trails instead of roads. Real trails can
// be a little longer and climb a little more, so those have a small allowance.
// Documented streets, pavement and walking a way twice must not grow.
export function betterTrailway(original,trial,{gentle=false,forest=null}={}) {
  const [a,b]=[original,trial].map(route=>{
    const meters=route.statistics?.distanceMeters,details=route.path?.details?.road_class;
    // A route on paths alone can come without any road record.
    const ways=hikingWayBounds(route.path)??(Array.isArray(details)&&!details.length?{street:{min:0},trail:{min:0},longest:0}:null);
    return {meters,ways,paved:pavedBounds(route.path)?.min*meters,repeat:hikingOverlap(route)?.meters};
  });
  if(![a,b].every(r=>r.meters>0&&r.ways&&Number.isFinite(r.repeat))||b.meters>a.meters*1.15)return false;
  const within=(key,factor,extra=0)=>{
    const [x,y]=[original,trial].map(r=>r.statistics[key]);
    return !Number.isFinite(x)||(Number.isFinite(y)&&y<=x*factor+extra);
  };
  if(!within('durationSeconds',1.2)||!within('elevationGainMeters',gentle?1.05:1.2,gentle?0:50))return false;
  if(forest&&!(forest[1]>0&&forest[1]>=forest[0]-1/24-1e-9))return false;
  if(b.repeat>a.repeat+100||b.ways.longest>a.ways.longest+100||(Number.isFinite(a.paved)&&!(b.paved<=a.paved+100)))return false;
  const saved=a.ways.street.min*a.meters-b.ways.street.min*b.meters;
  const enough=Math.max(300,Math.min(1000,a.meters*0.05));
  return saved>=enough||(saved>=-100&&a.repeat-b.repeat>=enough*2);
}

export function detourStops({registered,selected,request,measured,weak,attempted,excluded=new Map()}) {
  const coordinates=measured.path.points.coordinates;
  const positions=routeStopPositions(coordinates,selected);
  if(!positions||positions.some(p=>p.along===null))return null;
  const index=positions.filter(p=>p.along<weak.along).length;
  const existing=[request.anchor,...selected.map(p=>p.coordinate),request.end].filter(Boolean);
  const choices=circuitShapingPlaces(registered,'hiking')
    .filter(p=>p.trailJunction&&!excluded.has(p.id)&&!selected.some(s=>s.id===p.id)&&existing.every(c=>distanceMeters(c,p.coordinate)>100))
    .map(p=>({p,distance:distanceMeters(weak.coordinate,p.coordinate)})).filter(c=>c.distance<=800)
    .sort((a,b)=>a.distance-b.distance||a.p.id.localeCompare(b.p.id)).slice(0,CIRCUIT_LIMITS.targets);
  for(const {p} of choices) {
    const stops=[...selected.slice(0,index),p,...selected.slice(index)];
    const key=JSON.stringify(stops.map(s=>s.id));
    if(!attempted.has(key)&&routeApproach(coordinates,p.coordinate)?.distance>100)return {stops,key,junction:p};
  }
  return null;
}

// The middle probe supplies nearby junctions between the two flank probes.
// One bounded archive read, never a fabricated waypoint.
export function corridorProbes(measured,before) {
  const middle={coordinate:before.weak.coordinate};
  if(before.longest<1600)return [middle];
  const profile=pathProfile(measured.path.points.coordinates);
  const offset=Math.min(1500,before.longest/4);
  return [middle,...[-offset,offset].map(delta=>({coordinate:pointAt(profile,before.weak.along+delta)}))];
}

export function pairedDetour({registered,selected,request,measured,weak,attempted,excluded,probes,network}) {
  if(probes.length!==3||!network?.size)return null;
  const coordinates=measured.path.points.coordinates;
  const positions=routeStopPositions(coordinates,selected);
  if(!positions||positions.some(p=>p.along===null||p.distance>100))return null;
  const existing=[request.anchor,...selected.map(p=>p.coordinate),request.end];
  const [,a,b]=probes.map(p=>p.coordinate);
  const wrap=d=>((d+540)%360)-180;
  const scale=111320*Math.cos(a.latitude*Math.PI/180);
  const dx=wrap(b.longitude-a.longitude)*scale,dy=(b.latitude-a.latitude)*110540;
  const length=Math.hypot(dx,dy);
  if(length<500)return null;
  const project=c=>{
    const x=wrap(c.longitude-a.longitude)*scale,y=(c.latitude-a.latitude)*110540;
    return {along:(x*dx+y*dy)/length,offset:(dx*y-dy*x)/length};
  };
  const forks=circuitShapingPlaces(registered,'hiking').filter(p=>p.trailJunction&&!excluded.has(p.id)&&
    !selected.some(s=>s.id===p.id)&&existing.every(c=>distanceMeters(c,p.coordinate)>100));
  const near=anchor=>forks.map(p=>({p,d:distanceMeters(anchor,p.coordinate)})).filter(x=>x.d<=800)
    .sort((x,y)=>x.d-y.d||x.p.id.localeCompare(y.p.id)).slice(0,CIRCUIT_LIMITS.targets)
    .map(x=>({...x,pos:routeApproach(coordinates,x.p.coordinate)})).filter(x=>x.pos?.distance>100);
  const starts=near(a),ends=near(b);
  let best=null;
  for(const x of starts) {
    if(Math.abs(project(x.p.coordinate).offset)<30)continue;
    const costs=connectionCosts(network,x.p.id,project);
    for(const y of ends) {
      const cost=costs.get(y.p.id),span=y.pos.along-x.pos.along;
      if(!Number.isFinite(cost)||cost>span*1.6||x.p.id===y.p.id||
        x.pos.along>=weak.along||y.pos.along<=weak.along||span<500||
        positions.some(p=>p.along>=x.pos.along&&p.along<=y.pos.along))continue;
      const index=positions.filter(p=>p.along<weak.along).length;
      const junctions=[x.p,y.p];
      const stops=[...selected.slice(0,index),...junctions,...selected.slice(index)];
      const key=JSON.stringify(stops.map(p=>p.id)),score=x.d+y.d+Math.max(0,cost-span);
      if(!attempted.has(key)&&(!best||score<best.score))best={stops,key,junctions,score};
    }
  }
  return best;
}

export function withShapingEvidence(original,trial,junction) {
  const junctions=Array.isArray(junction)?junction:[junction];
  const hidden=new Set(junctions.map(p=>p.id));
  const shapingTargets=junctions.map(({id,coordinate,source,access})=>({id,coordinate,source,
    pathSources:access.evidence.filter(e=>e.id!==id).map(({nodeIds,...record})=>record)}));
  const checks=trial.waypointChecks?.filter(c=>!hidden.has(trial.stopVisits[c.waypointIndex-1]?.placeId))
    .map((c,waypointIndex)=>({...c,waypointIndex}));
  return {...trial,stopVisits:trial.stopVisits.filter(v=>!hidden.has(v.placeId)),
    ...(checks?{waypointChecks:checks}:{}),
    circuitEvidence:{strategy:'sourced_via_circuits_v1',candidateCount:(original.circuitEvidence?.candidateCount??1)+1,
      omittedPlaceIds:original.circuitEvidence?.omittedPlaceIds??[],shapingTargets}};
}

// `waterWished` tells that this walk was meant to lead along the water.
export function applySurroundings(facts,{forest=null,water=null,waterWished=false,stretches=[]}) {
  const percent=share=>share>0&&share<=1?Math.round(100*share):0;
  if(facts&&waterWished&&water!==null&&water<0.05&&!facts.stops.some(s=>['lake','waterfall','swimming'].includes(s.category)))
    facts.open.push(facts.language==='de'?'Wasser (auf dieser Strecke liegt kaum kartiertes Wasser)':'water (hardly any mapped water lies along this route)');
  if(!facts||!percent(forest)&&!percent(water))return;
  if(percent(forest))facts.forestPercent=percent(forest);
  const woods=stretches.filter(s=>s.kind==='forest').sort((a,b)=>(b.toMeters-b.fromMeters)-(a.toMeters-a.fromMeters))[0];
  if(woods)facts.woods={from:km(facts.language,woods.fromMeters),to:km(facts.language,woods.toMeters)};
  if(percent(water))facts.waterPercent=percent(water);
  facts.unchecked=remainingUnchecked(facts.unchecked,forest,water);
  if(!facts.providers.includes('openstreetmap'))facts.providers.push('openstreetmap');
}

// Compare accepted loops with identical stops. The woodland lookup samples
// 24 positions per path. Require three more hits or a material walking gain.
// A missing classification cannot count as a better surface or shorter road.
export function betterForestLoop(request,original,trial,forest) {
  if(!Array.isArray(forest)||forest.length!==2||!forest.every(v=>Number.isFinite(v)&&v>=0&&v<=1)||
    !forest[1]||forest[0]-forest[1]>0.125+1e-9)return false;
  const [a,b]=[original,trial].map(route=>{
    const distance=route.statistics?.distanceMeters;
    // A route on paths alone can come without a single road record. That is as
    // unknown as a gap in partial records, with the same worst case.
    const blank=route.geometryProvider==='geoapify'&&route.path?.details?.road_class?.length===0;
    const ways=hikingWayBounds(route.path)??(blank?{street:{min:0,max:1},trail:{min:0,max:1},longest:0,maximumRun:distance}:null);
    return {distance,character:routeCharacter(route,request),ways,
      paved:pavedBounds(route.path),repeat:hikingOverlap(route)?.meters};
  });
  if(![a,b].every(x=>Number.isFinite(x.distance)&&x.distance>0&&Number.isFinite(x.repeat))||
    b.distance>a.distance*1.15||b.repeat>a.repeat+50)return false;
  for(const key of ['durationSeconds','elevationGainMeters']) {
    const old=original.statistics[key],next=trial.statistics[key];
    if(Number.isFinite(old)&&(!Number.isFinite(next)||next>old*1.15))return false;
  }
  const saved=a.repeat-b.repeat;
  const wishes=[...(request.preferences?.desiredFeatures??[]),...(request.understanding?.wishes??[])];
  const forestOnly=forest[1]>=0.5&&a.ways&&b.ways&&a.paved&&b.paved&&
    wishes.length>0&&wishes.every(w=>surroundingWish(w)==='forest')&&
    !request.preferences?.avoidFeatures?.length&&!request.constraints?.hardAvoidances?.length;
  // Walking a quarter of a loop twice is felt more than a few samples of
  // woodland or a few hundred metres of distance. A real circuit then wins,
  // inside the accepted distance range and the street and surface limits below.
  const realLoop=forestOnly&&a.repeat>=a.distance*0.25&&b.repeat<=b.distance*0.1&&saved>=Math.max(750,a.distance*0.2);
  for(const [key,margin] of [['deviation',realLoop?0.15:0.03],['repeat',0.01],['gainPerKm',0],['builtWays',0.03]]) {
    const x=a.character[key],y=b.character[key];
    if(Number.isFinite(x)&&(!Number.isFinite(y)||y>x+margin))return false;
  }
  // Unclassified ways grow with the length of a route. For a real circuit do
  // not read the extra distance as an extra street.
  const unknown=100+(realLoop?Math.max(0,b.distance-a.distance):0);
  if(a.ways&&(!b.ways||b.ways.longest>a.ways.longest+100||
    b.ways.maximumRun>a.ways.maximumRun+unknown||b.ways.trail.min<a.ways.trail.min-0.03||
    b.ways.street.min*b.distance>a.ways.street.min*a.distance+100||
    b.ways.street.max*b.distance>a.ways.street.max*a.distance+unknown))return false;
  // One sample is a coarse distinction. For a forest-only request,
  // permit that trade only for a much less repetitive, closer loop.
  const cleanerLoop=realLoop||(forestOnly&&forest[0]-forest[1]<=1/24+1e-9&&saved>=Math.max(500,a.distance*0.15)&&
    b.character.deviation!==null&&b.character.deviation<a.character.deviation);
  if(forest[1]<forest[0]&&!cleanerLoop)return false;
  const pavementMargin=cleanerLoop?Math.min(500,saved*0.2):100;
  if(a.paved&&(!b.paved||b.paved.max*b.distance>a.paved.min*a.distance+pavementMargin))return false;
  return forest[1]-forest[0]>=0.125||a.repeat-b.repeat>=300||
    (a.ways&&b.ways&&(a.ways.longest-b.ways.maximumRun>=500||b.ways.trail.min-a.ways.trail.max>=0.1))||
    (a.paved&&b.paved&&a.paved.min*a.distance-b.paved.max*b.distance>=500)||false;
}
