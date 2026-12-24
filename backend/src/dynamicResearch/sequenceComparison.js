import {highlightSequences} from './highlightSequences.js';
import {hikingProfile,improvesHike} from './hikingQuality.js';
import {hikingOverlap} from './hikingRetrace.js';
import {pavedBounds,hikingWayBounds} from './wayShares.js';
import {sameName} from './wishCoverage.js';
import {placeFame} from './knownHighlights.js';

// Do not trade a stop the user chose, or one fulfilling a wish, for a
// geometrically convenient candidate. Keep the order of those commitments.
export function competingStops({request,selected,coverage,places,required,failed,checked,attempted,trip}) {
  const pinned=new Set(required);
  for(const item of coverage.items)if(item.status==='on_route'&&item.place?.role==='stop')pinned.add(item.place.id);
  for(const p of selected)if(request.understanding?.mustVisitPlaces?.some(n=>sameName(n,p.name)))pinned.add(p.id);
  // A smoother way is no reason to give up a sight that people travel for.
  if(trip)for(const p of selected)if(placeFame(p)>0)pinned.add(p.id);
  const fixed=selected.filter(p=>pinned.has(p.id)).map(p=>p.id);
  if(fixed.length!==pinned.size||fixed.length===(trip?.maximumStops??3))return null;
  const pool=[...places.values()].filter(p=>checked.has(p.id));
  const alternatives=highlightSequences(request,pool,failed,pinned,attempted,trip);
  const ids=alternatives.find(list=>list.length>=selected.length&&
    list.filter(id=>pinned.has(id)).every((id,i)=>id===fixed[i])&&
    list.some(id=>!selected.some(p=>p.id===id)));
  return ids?.map(id=>structuredClone(places.get(id)));
}

// A different set of optional highlights must earn its place before review.
// Compare both unshaped routes with the same provider. Unknown pavement on
// the contender counts against it. A better percentage cannot hide extra km.
export function betterSequence(request,original,trial,forestRequested,forest) {
  const before=hikingProfile(original,request,true),after=hikingProfile(trial,request,true);
  if(!before||!after||!Number.isFinite(before.repeat)||!Number.isFinite(after.repeat))return false;
  const old=original.statistics,next=trial.statistics;
  if(!old||!next||after.longest>before.longest+1||
    !Number.isFinite(old.distanceMeters)||!Number.isFinite(next.distanceMeters))return false;
  if(Number.isFinite(old.elevationGainMeters)&&(!Number.isFinite(next.elevationGainMeters)||
    next.elevationGainMeters>old.elevationGainMeters*1.15))return false;
  const a=pavedBounds(original.path),b=pavedBounds(trial.path);
  if(!a||!b||b.max>a.min+1e-6||b.max*next.distanceMeters>a.min*old.distanceMeters+1)return false;
  const x=hikingWayBounds(original.path),y=hikingWayBounds(trial.path);
  if(y.street.max>x.street.max+1e-6||y.street.min>x.street.min+1e-6||y.street.min*next.distanceMeters>x.street.min*old.distanceMeters+1||
    y.trail.min+1e-6<x.trail.min)return false;
  const first=hikingOverlap(original),second=hikingOverlap(trial);
  if(!first||!second||second.meters>first.meters+1)return false;
  return improvesHike(before,after,original,trial,forestRequested,forest,r=>r===original?first:second);
}
