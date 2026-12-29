import {hikingWayBounds} from './wayShares.js';
import {prefersTrailWays} from './routing.js';
import {routingName} from '../routing/hikingProviders.js';
import {distanceMeters,validCoordinate} from './places.js';
import {buildCircuitCandidates,circuitShapingPlaces} from './circuitRouting.js';
import {matchesKind,requestedWishKinds,requiredWishKinds,sameName} from './wishCoverage.js';
import {COMFORT,committedStops,fartherTrip,outline,shorterTrip} from './tripComfort.js';

// Route variants reuse the same researched place registry after the primary route
// has passed geometry, conditions and the quality review. They never add a model
// turn, never relax router validation and are never quality-reviewed themselves.
// Labels compare measured routing statistics only.
export const VARIANT_LIMITS=Object.freeze({alternatives:2,attempts:3,maximumPhaseMs:8000,minimumPhaseMs:1500,
  responseMarginMs:2000,overlapToleranceMeters:40,identicalOverlapRatio:0.9,tripOverlapRatio:0.8,distanceStepRatio:0.1,
  elevationStepMeters:50,elevationStepRatio:0.2,easierMaximumDistanceRatio:1.05});
export const VARIANT_KINDS=Object.freeze(['alternate_circuit','fewer_stops','more_stops']);
export const VARIANT_LABELS=Object.freeze(['closest_match','shorter','longer','more_elevation','easier']);
export const variantReviewLimitation = provider => 'This variant was measured by ' + routingName(provider) +
  ' and checked against the same limits, but it was not separately quality-reviewed.';
export const VARIANT_REVIEW_LIMITATION = variantReviewLimitation('graphhopper');

const keyOf=stops=>JSON.stringify(stops.map(p=>p.id));
const reverseKeyOf=stops=>JSON.stringify(stops.map(p=>p.id).reverse());
const chord=points=>points.slice(1).reduce((sum,p,i)=>sum+distanceMeters(points[i],p),0);

// Coordinates only guide the order of attempts. The router measures every path.
const highlights=new Set(['viewpoint','waterfall','lake','gorge','rock','peak']);
export function variantCandidates({request,multiDay=false,selected,registered,primaryCoverage,failedPlaces=new Map(),accessChecked=new Set(),requiredPlaceIds=new Set(),attemptedKeys=new Set(),maximumStops=3,trip}) {
  const loop=request.intent.routeType==='loop';
  const end=loop?request.anchor:request.end;
  const seen=new Set(attemptedKeys);
  if(loop)for(const key of attemptedKeys){try{seen.add(JSON.stringify(JSON.parse(key).reverse()));}catch{}}
  seen.add(keyOf(selected));if(loop)seen.add(reverseKeyOf(selected));
  const fresh=stops=>stops.length<=maximumStops&&!seen.has(keyOf(stops))&&!(loop&&seen.has(reverseKeyOf(stops)));
  const take=(kind,stops)=>{seen.add(keyOf(stops));if(loop)seen.add(reverseKeyOf(stops));return {kind,stops};};
  const perimeter=stops=>chord([request.anchor,...stops.map(p=>p.coordinate),end]);
  const out=[];

  if(loop&&selected.length) {
    const shaping=circuitShapingPlaces(registered.filter(p=>!failedPlaces.has(p.id)),request.intent.activityType);
    if(shaping.length) {
      const circuit=buildCircuitCandidates({request,places:selected,shapingPlaces:shaping,failedIds:new Set(failedPlaces.keys())})
        .find(c=>fresh(c.stops));
      if(circuit)out.push(take('alternate_circuit',circuit.stops));
    }
  }

  const pinned=multiDay?committedStops({request,selected,coverage:primaryCoverage,required:requiredPlaceIds}):new Set(requiredPlaceIds);
  // A shorter trip over several days keeps two highlights, or one for each day
  // when the primary has more to give up. It never becomes a bare connection.
  const fewest=multiDay?Math.max(1,Math.min(selected.length-1,Math.max(2,trip?.days??2))):0;
  if(multiDay&&selected.length) {
    const options={request,selected,pinned,places:registered,failed:failedPlaces,checked:accessChecked,attempted:seen,trip:{maximumStops,...trip}};
    if(trip?.farther) {
      const farther=fartherTrip(options);
      if(farther&&fresh(farther))out.push({...take('more_stops',farther),farther:true});
    }
    const shorter=shorterTrip({...options,budget:outline(request,selected)*COMFORT.shorterShare,minimum:fewest});
    if(shorter&&fresh(shorter))out.push(take('fewer_stops',shorter));
  }
  const optional=selected.filter(p=>!pinned.has(p.id));
  if(optional.length&&selected.length-1>=(multiDay?fewest:loop?1:0)) {
    const base=perimeter(selected);
    const options=optional.map(p=>selected.filter(q=>q.id!==p.id))
      .filter(fresh).map(stops=>({stops,saving:base-perimeter(stops)}))
      .sort((a,b)=>b.saving-a.saving||keyOf(a.stops).localeCompare(keyOf(b.stops)));
    if(options.length)out.push(take('fewer_stops',options[0].stops));
  }

  if(selected.length<maximumStops) {
    const target=request.intent.targetDistanceKm;
    const maximumChord=Math.min(Number.isFinite(target)&&target>0?target*1300:Infinity,
      request.constraints?.maximumDistanceKm!=null?request.constraints.maximumDistanceKm*1000:Infinity);
    const selectedIds=new Set(selected.map(p=>p.id));
    const categories=new Set(selected.map(p=>p.category).filter(Boolean));
    const pool=registered.filter(p=>!selectedIds.has(p.id)&&!failedPlaces.has(p.id)&&accessChecked.has(p.id)&&
      p.access?.state!=='excluded'&&validCoordinate(p.coordinate));
    // Use the one extra-stop attempt for a missing wish before duplicating a stop type.
    const hiking=request.intent.activityType==='hiking';
    const required=requiredWishKinds(request);
    const reached=new Set(primaryCoverage?.items.filter(i=>i.status==='on_route').map(i=>i.id));
    const missing=requestedWishKinds(request).filter(kind=>!reached.has(`kind:${kind}`)&&!selected.some(p=>matchesKind(kind,p.category)));
    const names=(request.understanding?.mustVisitPlaces??[]).filter((name,i)=>!reached.has(`place:${i}`)&&!selected.some(p=>sameName(p.name,name))&&
      registered.filter(p=>sameName(p.name,name)).length===1);
    const priority=place=>{
      if(!hiking)return 0;
      if(names.some(name=>sameName(place.name,name)))return 3;
      const matches=missing.filter(kind=>matchesKind(kind,place.category));
      return matches.some(kind=>required.has(kind))?2:matches.length?1:0;
    };
    const options=[];
    for(const place of pool)for(let index=0;index<=selected.length;index++) {
      const stops=[...selected.slice(0,index),place,...selected.slice(index)];
      if(!fresh(stops))continue;
      const length=perimeter(stops);
      if(length>maximumChord)continue;
      const rank=priority(place);
      if(multiDay&&(!place.source||place.routingRole==='shaping'||(!rank&&!highlights.has(place.category))))continue;
      options.push({stops,length,priority:rank,preferred:multiDay?!categories.has(place.category):categories.has(place.category),id:place.id});
    }
    options.sort((a,b)=>b.priority-a.priority||Number(b.preferred)-Number(a.preferred)||a.length-b.length||keyOf(a.stops).localeCompare(keyOf(b.stops)));
    if(options.length) {
      out.push(take('more_stops',options[0].stops));
      if(multiDay&&out.length===1) {
        const second=options.find(option=>option.id!==options[0].id);
        if(second)out.push(take('more_stops',second.stops));
      }
    }
  }
  return out.filter(c=>[...requiredPlaceIds].every(id=>c.stops.some(p=>p.id===id)));
}

// A ranking heuristic, never a duration estimate or a claim about scenery.
// As in stage balancing, 100 m of ascent counts like 1 km on the flat.
// Keep the effort limits separate from the preference for trails. Only
// flexible hikes may exchange a modest increase in effort for better ways.
const minimumDifferenceMeters=500,maximumExtraRatio=1.35,maximumFartherRatio=1.5;
const streetHeavyMinimum=2/3,qualityStep=0.125,qualityEffortMargin=0.15;

export function flexibleHike(request) {
  const {intent,preferences}=request;
  return prefersTrailWays(request)&&intent.difficulty!=='easy'&&
    (preferences?.distanceOrigin==='planner_suggestion'||
      (!Number.isFinite(intent.targetDistanceKm)&&!Number.isFinite(preferences?.targetDurationMinutes)));
}

function tripCost(measured) {
  const {distanceMeters:distance,elevationGainMeters:gain}=measured.statistics;
  if(!Number.isFinite(distance)||distance<=0)return null;
  return {distance,gain,ways:hikingWayBounds(measured.path),repeat:measured.metrics?.backtrackingRatio};
}
const fulfilled=coverage=>(coverage?.items??[]).filter(i=>i.status==='on_route').length;
const share=value=>Number.isFinite(value)&&value>=0&&value<=1;

// Only a non-overlapping part of two intervals can establish a difference.
// In particular, less complete data never earns credit for avoiding streets.
function extraStreetMeters(a,b) {
  if(!a.ways||!b.ways)return 0;
  return Math.max(0,a.distance*a.ways.street.min-b.distance*b.ways.street.max);
}

function betterWalkingEvidence(a,b) {
  if(share(a.forest)&&share(b.forest)&&Math.abs(a.forest-b.forest)>=qualityStep)return a.forest>b.forest;
  if(!a.ways||!b.ways)return false;
  return a.ways.trail.min-b.ways.trail.max>=qualityStep||
    b.ways.street.min-a.ways.street.max>=qualityStep;
}

export function selectMultiDayVariant(request,primary,items,{primaryCoverage,forestShares}={}) {
  const base=tripCost(primary);
  if(!base)return [];
  const flexible=flexibleHike(request),options=[];
  for(const [index,item] of items.entries()) {
    const next=tripCost(item.measured);
    if(!next)continue;
    const compact=item.kind==='fewer_stops';
    // The trip with the region's best-known sight. Its extra length is the point.
    if(item.farther) {
      if(next.distance-base.distance>=minimumDifferenceMeters&&next.distance<=base.distance*maximumFartherRatio)
        options.push({item,cost:0,wishes:fulfilled(item.coverage),ways:next.ways,effort:next.distance});
      continue;
    }
    const delta=next.distance-base.distance;
    if((compact?-delta:delta)<minimumDifferenceMeters)continue;
    const wishes=fulfilled(item.coverage);
    // A predominantly street-based shortcut isn't a useful default hiking
    // option. Keep explicit targets and newly fulfilled wishes eligible.
    if(flexible&&next.ways?.street.min>=streetHeavyMinimum&&wishes<=fulfilled(primaryCoverage))continue;
    const climb=[base.gain,next.gain].every(v=>Number.isFinite(v)&&v>=0);
    const effort=cost=>cost.distance+(climb?10*cost.gain:0);
    const repeat=share(base.repeat)&&share(next.repeat)?next.distance*next.repeat-base.distance*base.repeat:0;
    const cost=effort(next)-effort(base)+extraStreetMeters(next,base)-extraStreetMeters(base,next)+repeat;
    if(compact) {
      if(cost>=0)continue;
    } else {
      const limit=effort(base)*maximumExtraRatio;
      if(next.distance>base.distance*maximumExtraRatio||effort(next)>limit||effort(base)+cost>limit)continue;
    }
    options.push({item,cost,wishes,ways:next.ways,forest:forestShares?.[index],effort:effort(next)});
  }
  options.sort((a,b)=>b.wishes-a.wishes||Number(!!b.item.farther)-Number(!!a.item.farther)||a.cost-b.cost);
  if(!options.length)return [];
  if(options[0].item.farther)return [options[0].item];
  const [best,other]=options;
  // At most two accepted alternatives. Never trade away an explicit wish or
  // an actual shortcut just to add a stop on the longer side of the primary.
  if(flexible&&other&&other.wishes===best.wishes&&other.item.kind===best.item.kind&&
    other.effort<=best.effort*(1+qualityEffortMargin)&&other.cost-best.cost<=best.effort*qualityEffortMargin&&
    betterWalkingEvidence(other,best))return [other.item];
  return [best.item];
}

// Share of path a's length that lies within toleranceMeters of path b.
// Both paths are GraphHopper [longitude, latitude(, elevation)] coordinates.
export function pathOverlap(a,b,toleranceMeters=VARIANT_LIMITS.overlapToleranceMeters) {
  if(!Array.isArray(a)||!Array.isArray(b)||a.length<2||b.length<2)return 0;
  const rad=Math.PI/180,latitude=a[0][1]*rad,scale=6371000;
  const xy=p=>[p[0]*rad*scale*Math.cos(latitude),p[1]*rad*scale];
  const step=toleranceMeters/2,cell=toleranceMeters,grid=new Map();
  const add=([x,y])=>{const k=`${Math.floor(x/cell)}:${Math.floor(y/cell)}`;(grid.get(k)??grid.set(k,[]).get(k)).push([x,y]);};
  const densify=(points,visit)=>{for(let i=1;i<points.length;i++){const p=xy(points[i-1]),q=xy(points[i]);
    const length=Math.hypot(q[0]-p[0],q[1]-p[1]),n=Math.max(1,Math.ceil(length/step));
    for(let s=0;s<n;s++)visit([p[0]+(q[0]-p[0])*(s+0.5)/n,p[1]+(q[1]-p[1])*(s+0.5)/n],length/n);
    if(i===points.length-1)visit(q,0);}};
  b.forEach((p,i)=>{if(i===0)add(xy(p));});densify(b,point=>add(point));
  const near=([x,y])=>{const cx=Math.floor(x/cell),cy=Math.floor(y/cell);
    for(let dx=-1;dx<=1;dx++)for(let dy=-1;dy<=1;dy++)for(const [px,py] of grid.get(`${cx+dx}:${cy+dy}`)??[])
      if(Math.hypot(px-x,py-y)<=toleranceMeters)return true;return false;};
  let total=0,covered=0;
  densify(a,(point,weight)=>{total+=weight;if(near(point))covered+=weight;});
  return total>0?covered/total:0;
}

export function nearlyIdenticalPaths(a,b,threshold=VARIANT_LIMITS.identicalOverlapRatio) {
  return pathOverlap(a,b)>=threshold&&pathOverlap(b,a)>=threshold;
}

// Labels from measured statistics only: the primary route may only be the
// closest match; each variant is compared with the primary route.
export function variantLabels(primary,variants,targetDistanceKm) {
  const finite=x=>typeof x==='number'&&Number.isFinite(x);
  const labels={primary:[],variants:variants.map(()=>[])};
  const all=[primary,...variants];
  if(finite(targetDistanceKm)&&targetDistanceKm>0&&variants.length&&all.every(s=>finite(s.distanceMeters))) {
    const gaps=all.map(s=>Math.abs(s.distanceMeters-targetDistanceKm*1000));
    const best=Math.min(...gaps),index=gaps.indexOf(best);
    if(gaps.filter(g=>g===best).length===1)(index===0?labels.primary:labels.variants[index-1]).push('closest_match');
  }
  const climb=(more,base)=>finite(more)&&finite(base)&&more-base>=Math.max(VARIANT_LIMITS.elevationStepMeters,base*VARIANT_LIMITS.elevationStepRatio);
  variants.forEach((s,i)=>{
    const out=labels.variants[i];
    if(finite(s.distanceMeters)&&finite(primary.distanceMeters)&&primary.distanceMeters>0) {
      const ratio=s.distanceMeters/primary.distanceMeters;
      if(ratio<=1-VARIANT_LIMITS.distanceStepRatio)out.push('shorter');
      if(ratio>=1+VARIANT_LIMITS.distanceStepRatio)out.push('longer');
      if(climb(s.elevationGainMeters,primary.elevationGainMeters))out.push('more_elevation');
      if(climb(primary.elevationGainMeters,s.elevationGainMeters)&&ratio<=VARIANT_LIMITS.easierMaximumDistanceRatio)out.push('easier');
    }
  });
  return labels;
}

export function preservesOnRouteWishes(primaryCoverage,variantCoverage) {
  const fulfilled=new Set((variantCoverage?.items??[]).filter(i=>i.status==='on_route').map(i=>i.id));
  return (primaryCoverage?.items??[]).every(i=>i.status!=='on_route'||fulfilled.has(i.id));
}
