import {distanceMeters,validCoordinate} from './places.js';
import {matchesKind,requestedWishKinds,requiredWishKinds,sameName} from './wishCoverage.js';
import {placeFame} from './knownHighlights.js';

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
// `trip` describes several days: its straight-line reach, days and stop limit,
// and with a stated length the outline that should lead to it (`aimMeters`).
export function highlightSequences(request,places,failed,requiredIds,attempted,trip={}) {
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
  const maximumStops=trip.maximumStops??3,reach=trip.reachMeters??0;
  if(fixed.size>maximumStops)return [];
  const pool=[];
  for(const p of available) {
    const t=p.access?.state==='documented'&&p.access.target?.kind==='entrance'?p.access.target.coordinate:null;
    const point=validCoordinate(t)?t:p.coordinate;
    const a=distanceMeters(anchor,point),b=distanceMeters(point,end);
    const progress=(a*a+direct*direct-b*b)/(2*direct*direct);
    const mandatory=fixed.has(p.id);
    const serves=k=>matchesKind(k,p.category);
    // A known sight may lie beside, before or behind the direct line, as long as
    // the trip can reach it in the days available.
    const fame=a+b<=reach?placeFame(p):0;
    if(a+b>maximum||Math.min(a,b)<100)continue;
    if(!mandatory&&!fame&&(!wishes.some(serves)&&!['peak','rock','viewpoint','waterfall','lake','gorge','cave','spring','castle','landmark'].includes(p.category)))continue;
    if(!mandatory&&!fame&&(progress<0||progress>1))continue;
    pool.push({id:p.id,point,progress,category:p.category,serves,mandatory,fame,spur:approachEndsHere(p.access),
      priority:mandatory?0:required.some(serves)?1:wishes.some(serves)?2:3,extra:a+b-direct});
  }
  if(pool.filter(p=>p.mandatory).length!==fixed.size)return [];
  if(pool.some(p=>p.fame>0))return knownSequences({anchor,end,direct,pool,wishes,required,attempted,maximumStops,
    days:trip.days,reach:Math.min(reach,maximum),aim:trip.aimMeters});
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
  const aim=trip.aimMeters>0?trip.aimMeters:null;
  const ceiling=Math.min(maximum,Math.max(fixedLength+direct*0.25,(aim??0)*1.1));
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
        const score=(aim?2*Math.abs(length-aim)/aim:(length-direct)/direct)+crowding+0.12*spread+0.08*stops.filter(p=>p.spur).length-
          0.02*new Set(stops.map(p=>p.category)).size;
        const prev=best.get(ids.length);
        if(!prev||covered>prev.covered||(covered===prev.covered&&score<prev.score))
          best.set(ids.length,{ids,covered,score});
      }
    }
    if(stops.length===maximumStops)return;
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

// The sights people travel for decide a trip of several days; the direct line
// does not. Choose the most rewarding set the days can hold and visit it along
// the shortest order. Every weight below is a planning heuristic in steps of
// fame (see fameScore), measured on straight lines. The router has the last word.
const TRIP=Object.freeze({shortlist:12,wish:3,stop:1.3,detour:1.5,gap:0.8,spur:0.6,twin:0.25,twinMeters:1500,sameMeters:300,aim:15,aimSlack:0.05,plain:1.6});
function knownSequences({anchor,end,direct,pool,wishes,required,attempted,maximumStops,days,reach,aim}) {
  const order=(a,b)=>a.priority-b.priority||b.fame-a.fame||a.extra-b.extra||a.id.localeCompare(b.id);
  const chosen=pool.filter(p=>p.mandatory);
  const add=p=>{if(chosen.length<TRIP.shortlist&&!chosen.some(q=>q===p||distanceMeters(q.point,p.point)<TRIP.sameMeters))chosen.push(p);};
  for(const k of wishes)pool.filter(p=>p.serves(k)).sort(order).slice(0,2).forEach(add);
  [...pool].sort((a,b)=>b.fame-a.fame||order(a,b)).filter(p=>p.fame>0).forEach(add);
  // Few regions are dense with known sights. Ordinary highlights beside the way
  // then fill the days, so that a trip does not hang on a single one.
  const wanted=Math.min(maximumStops,Math.max(2,days??2)),sparse=chosen.length<wanted;
  if(sparse)for(let i=0;i<3;i++)
    pool.filter(p=>!p.fame&&!p.mandatory&&Math.max(0,Math.min(2,Math.floor(p.progress*3)))===i).sort(order).slice(0,2).forEach(add);
  const n=chosen.length,must=chosen.reduce((mask,p,i)=>p.mandatory?mask|1<<i:mask,0);
  const legs=chosen.map(p=>chosen.map(q=>distanceMeters(p.point,q.point)));
  const first=chosen.map(p=>distanceMeters(anchor,p.point)),last=chosen.map(p=>distanceMeters(p.point,end));
  // Shortest visiting order for every set of stops.
  const size=1<<n,cost=Array.from({length:size},()=>null),count=mask=>{let c=0;for(let m=mask;m;m&=m-1)c++;return c;};
  for(let mask=1;mask<size;mask++) {
    if(count(mask)>maximumStops)continue;
    cost[mask]=[];
    for(let i=0;i<n;i++) {
      if(!(mask&1<<i))continue;
      const rest=mask^1<<i;
      let best=rest?{meters:Infinity}:{meters:first[i],before:-1};
      for(let j=0;rest&&j<n;j++)if(rest&1<<j&&cost[rest][j].meters+legs[j][i]<best.meters)best={meters:cost[rest][j].meters+legs[j][i],before:j};
      cost[mask][i]=best;
    }
  }
  const outline=mask=>{
    let at=-1,meters=mask?Infinity:direct;
    for(let i=0;i<n;i++)if(mask&1<<i&&cost[mask][i].meters+last[i]<meters){meters=cost[mask][i].meters+last[i];at=i;}
    const stops=[];
    for(let m=mask,i=at;i>=0;){stops.unshift(chosen[i]);const before=cost[m][i].before;m^=1<<i;i=before;}
    return {stops,meters};
  };
  // Places the user named may need more than a usual day. Keep them in any case.
  const limit=Math.max(reach,must?outline(must).meters*1.05:0),spare=Math.max(1000,limit-direct,direct*0.15),day=limit/(days??1);
  const best=new Map();
  for(let mask=1;mask<size;mask++) {
    if(!cost[mask]||(mask&must)!==must)continue;
    const {stops,meters}=outline(mask);
    if(meters>limit||!required.every(k=>stops.some(p=>p.serves(k)))||attempted.has(JSON.stringify(stops.map(p=>p.id))))continue;
    const points=[anchor,...stops.map(p=>p.point),end];
    let score=TRIP.wish*wishes.filter(k=>stops.some(p=>p.serves(k))).length-TRIP.stop*stops.length-TRIP.detour*(meters-direct)/spare;
    // A stated length counts more than a direct way: too short is as wrong as too long.
    if(aim>0)score-=TRIP.aim*Math.max(0,Math.abs(meters-aim)/aim-TRIP.aimSlack);
    for(const p of stops) {
      const twin=stops.some(q=>q!==p&&(q.fame>p.fame||q.fame===p.fame&&q.id<p.id)&&distanceMeters(q.point,p.point)<TRIP.twinMeters);
      score+=p.fame*(twin?TRIP.twin:1);
    }
    if(sparse)score+=TRIP.plain*Math.min(stops.length,wanted);
    for(let i=1;i<points.length;i++) {
      const leg=distanceMeters(points[i-1],points[i]);
      score-=TRIP.gap*Math.max(0,leg/day-1);
      // Leaving a stop the way it was reached usually repeats the path.
      if(i>1) {
        const before=distanceMeters(points[i-2],points[i-1]),across=distanceMeters(points[i-2],points[i]);
        if((before**2+leg**2-across**2)/(2*before*leg)>0.82)score-=TRIP.spur;
      }
    }
    const previous=best.get(stops.length);
    if(!previous||score>previous.score)best.set(stops.length,{ids:stops.map(p=>p.id),score});
  }
  return [...best.values()].sort((a,b)=>b.score-a.score).slice(0,3).map(x=>x.ids);
}
