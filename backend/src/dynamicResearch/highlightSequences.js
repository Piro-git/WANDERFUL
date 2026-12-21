import {distanceMeters,validCoordinate} from './places.js';
import {matchesKind,requestedWishKinds,requiredWishKinds,sameName} from './wishCoverage.js';

// A documented approach ending at the target is a weak signal only. The
// evidence includes a sample of ways, so it cannot establish a dead end.
function approachEndsHere(access) {
  const node=Number(access?.target?.osmId?.split(':')[2]);
  if(access?.state!=='documented'||!Number.isSafeInteger(node))return false;
  const neighbours=new Set();
  for(const way of access.evidence??[])if(way.id?.startsWith('osm:way:')&&Array.isArray(way.nodeIds)) {
    way.nodeIds.forEach((id,i)=>{
      if(id===node)for(const n of [way.nodeIds[i-1],way.nodeIds[i+1]])if(n&&n!==node)neighbours.add(n);
    });
  }
  return neighbours.size===1;
}

// Small ordered comparisons from the existing registry. Never replace a
// model selection, drop a mandatory visit or submit a chord to the router.
export function highlightSequences(request,places,failed,requiredIds,attempted) {
  const {anchor,end}=request;
  const direct=distanceMeters(anchor,end);
  if(direct<500)return [];
  const maximum=(request.constraints?.maximumDistanceKm??Infinity)*1000;
  const wishes=requestedWishKinds(request),required=[...requiredWishKinds(request)];
  const available=places.filter(p=>p.source&&!failed.has(p.id)&&p.access?.state!=='excluded'&&
    p.routingRole!=='shaping'&&p.access?.reason!=='source_identity_changed');
  const fixed=new Set(requiredIds);
  for(const name of request.understanding?.mustVisitPlaces??[]) {
    const matches=available.filter(p=>sameName(p.name,name));
    if(matches.some(p=>fixed.has(p.id)))continue;
    if(matches.length!==1)return [];
    fixed.add(matches[0].id);
  }
  if(fixed.size>3)return [];
  const pool=[];
  for(const p of available) {
    const t=p.access?.state==='documented'&&p.access.target?.kind==='entrance'?p.access.target.coordinate:null;
    const point=validCoordinate(t)?t:p.coordinate;
    const a=distanceMeters(anchor,point),b=distanceMeters(point,end);
    const progress=(a*a+direct*direct-b*b)/(2*direct*direct);
    const mandatory=fixed.has(p.id);
    const serves=k=>matchesKind(k,p.category);
    if(a+b>maximum||Math.min(a,b)<100)continue;
    if(!mandatory&&(!wishes.some(serves)&&!['peak','rock','viewpoint','waterfall','lake','gorge','cave','spring','castle','landmark'].includes(p.category)))continue;
    if(!mandatory&&(progress<0||progress>1))continue;
    pool.push({id:p.id,point,progress,category:p.category,serves,mandatory,spur:approachEndsHere(p.access),
      priority:mandatory?0:required.some(serves)?1:wishes.some(serves)?2:3,extra:a+b-direct});
  }
  if(pool.filter(p=>p.mandatory).length!==fixed.size)return [];
  // Bound the cubic comparison while keeping each wish and each region represented.
  pool.sort((a,b)=>a.priority-b.priority||a.extra-b.extra||a.id.localeCompare(b.id));
  const shortlist=new Set(pool.filter(p=>p.mandatory));
  for(const k of wishes)for(const p of pool.filter(p=>p.serves(k)).slice(0,2))shortlist.add(p);
  for(let i=0;i<3;i++)for(const p of pool.filter(p=>Math.min(2,Math.floor(p.progress*3))===i).slice(0,4))shortlist.add(p);
  const ordered=[...shortlist].sort((a,b)=>a.progress-b.progress||a.id.localeCompare(b.id));
  const best=new Map();
  // Do not fill spare slots at the cost of a long excursion. Measure the
  // optional additions against the outline through the fixed stops alone.
  const baseline=[anchor,...ordered.filter(p=>p.mandatory).map(p=>p.point),end];
  const fixedLength=baseline.slice(1).reduce((sum,p,i)=>sum+distanceMeters(baseline[i],p),0);
  const ceiling=Math.min(maximum,fixedLength+direct*0.25);
  function visit(stops,start) {
    if(stops.length>=2&&stops.filter(p=>p.mandatory).length===fixed.size&&required.every(k=>stops.some(p=>p.serves(k)))) {
      const ids=stops.map(p=>p.id);
      const points=[anchor,...stops.map(p=>p.point),end];
      let length=0,crowding=0;
      for(let i=1;i<points.length;i++) {
        const d=distanceMeters(points[i-1],points[i]);
        length+=d;
        crowding+=Math.max(0,0.12-d/direct);
      }
      if(length<=ceiling&&!attempted.has(JSON.stringify(ids))) {
        const covered=wishes.filter(k=>stops.some(p=>p.serves(k))).length;
        const spread=stops.reduce((s,p,i)=>s+Math.abs(p.progress-(i+1)/(stops.length+1)),0);
        const score=(length-direct)/direct+crowding+0.12*spread+0.08*stops.filter(p=>p.spur).length-
          0.02*new Set(stops.map(p=>p.category)).size;
        const prev=best.get(ids.length);
        if(!prev||covered>prev.covered||(covered===prev.covered&&score<prev.score))
          best.set(ids.length,{ids,covered,score});
      }
    }
    if(stops.length===3)return;
    for(let i=start;i<ordered.length;i++) {
      const p=ordered[i];
      if(stops.some(q=>!(q.mandatory&&p.mandatory)&&distanceMeters(q.point,p.point)<150))continue;
      visit([...stops,p],i+1);
    }
  }
  visit([],0);
  return [...best.values()].sort((a,b)=>b.covered-a.covered||
    (a.score-0.09*a.ids.length)-(b.score-0.09*b.ids.length)).map(x=>x.ids);
}
