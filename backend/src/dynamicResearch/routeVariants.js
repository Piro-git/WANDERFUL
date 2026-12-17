import {routingName} from '../routing/hikingProviders.js';
import {distanceMeters,validCoordinate} from './places.js';
import {buildCircuitCandidates,circuitShapingPlaces} from './circuitRouting.js';
import {matchesKind,requestedWishKinds,requiredWishKinds,sameName} from './wishCoverage.js';

// Route variants reuse the same researched place registry after the primary route
// has passed geometry, conditions and the quality review. They never add a model
// turn, never relax router validation and are never quality-reviewed themselves.
// Labels compare measured routing statistics only.
export const VARIANT_LIMITS=Object.freeze({alternatives:2,attempts:3,maximumPhaseMs:8000,minimumPhaseMs:1500,
  responseMarginMs:2000,overlapToleranceMeters:40,identicalOverlapRatio:0.9,distanceStepRatio:0.1,
  elevationStepMeters:50,elevationStepRatio:0.2,easierMaximumDistanceRatio:1.05});
export const VARIANT_KINDS=Object.freeze(['alternate_circuit','fewer_stops','more_stops']);
export const VARIANT_LABELS=Object.freeze(['closest_match','shorter','longer','more_elevation','easier']);
export const variantReviewLimitation = provider => 'This variant was measured by ' + routingName(provider) +
  ' and checked against the same limits, but it was not separately quality-reviewed.';
export const VARIANT_REVIEW_LIMITATION = variantReviewLimitation('graphhopper');

const keyOf=stops=>JSON.stringify(stops.map(p=>p.id));
const reverseKeyOf=stops=>JSON.stringify(stops.map(p=>p.id).reverse());
const chord=points=>points.slice(1).reduce((sum,p,i)=>sum+distanceMeters(points[i],p),0);

// Ordered candidate itineraries, at most one per kind. Coordinates are only
// selection hints; GraphHopper must measure every candidate.
export function variantCandidates({request,selected,registered,primaryCoverage,failedPlaces=new Map(),accessChecked=new Set(),requiredPlaceIds=new Set(),attemptedKeys=new Set()}) {
  const loop=request.intent.routeType==='loop';
  const end=loop?request.anchor:request.end;
  const seen=new Set(attemptedKeys);
  if(loop)for(const key of attemptedKeys){try{seen.add(JSON.stringify(JSON.parse(key).reverse()));}catch{}}
  seen.add(keyOf(selected));if(loop)seen.add(reverseKeyOf(selected));
  const fresh=stops=>stops.length<=3&&!seen.has(keyOf(stops))&&!(loop&&seen.has(reverseKeyOf(stops)));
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

  const optional=selected.filter(p=>!requiredPlaceIds.has(p.id));
  if(optional.length&&selected.length-1>=(loop?1:0)) {
    const base=perimeter(selected);
    const options=optional.map(p=>selected.filter(q=>q.id!==p.id))
      .filter(fresh).map(stops=>({stops,saving:base-perimeter(stops)}))
      .sort((a,b)=>b.saving-a.saving||keyOf(a.stops).localeCompare(keyOf(b.stops)));
    if(options.length)out.push(take('fewer_stops',options[0].stops));
  }

  if(selected.length<3) {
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
      options.push({stops,length,priority:priority(place),preferred:categories.has(place.category)});
    }
    options.sort((a,b)=>b.priority-a.priority||Number(b.preferred)-Number(a.preferred)||a.length-b.length||keyOf(a.stops).localeCompare(keyOf(b.stops)));
    if(options.length)out.push(take('more_stops',options[0].stops));
  }
  return out.filter(c=>[...requiredPlaceIds].every(id=>c.stops.some(p=>p.id===id)));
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

export function nearlyIdenticalPaths(a,b) {
  return pathOverlap(a,b)>=VARIANT_LIMITS.identicalOverlapRatio&&pathOverlap(b,a)>=VARIANT_LIMITS.identicalOverlapRatio;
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
