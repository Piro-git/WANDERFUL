import {distanceMeters} from '../dynamicResearch/places.js';
import {pathProfile} from '../dynamicResearch/wishCoverage.js';
import {pointAt} from '../dynamicResearch/forestAreas.js';

// Everything here works on positions along the present line, in metres.
export function lineProfile(line) {
  const profile=pathProfile(line);
  return profile&&{...profile,length:profile.along.at(-1)};
}
export const at=(profile,meters)=>pointAt(profile,Math.min(profile.length,Math.max(meters,1e-6)));

// How far the line may move on either side of a point that was dragged or added.
// The rest of the route is held in place.
const reach=(profile,point)=>Math.max(500,1.5*distanceMeters(point,profile.points[point.lineIndex])+300);

// The parts of each leg that must stay as they are. `cuts` are stretches a
// command wants to replace.
export function heldRanges({profile,points,openLegs=[],cuts=[]}) {
  return points.slice(1).map((b,i)=>{
    const a=points[i],start=profile.along[a.lineIndex],end=profile.along[b.lineIndex],length=end-start;
    if(openLegs.includes(i)) {
      // Without its last stop a loop would shrink to its start. Both ends of the
      // walk stay then, and the route turns around earlier.
      if(distanceMeters(a,b)>=Math.max(500,0.15*length)||length<1500)return [];
      return [{from:start,to:start+0.25*length},{from:end-0.25*length,to:end}];
    }
    const from=start+(a.moved?reach(profile,a):0),to=end-(b.moved?reach(profile,b):0);
    let ranges=to>from?[{from,to}]:[];
    for(const cut of cuts)ranges=ranges.flatMap(r=>cut.to<=r.from||cut.from>=r.to?[r]:
      [{from:r.from,to:cut.from},{from:cut.to,to:r.to}].filter(x=>x.to-x.from>1));
    return ranges;
  });
}

// Points on the held parts: one where a held part ends in the open, the others
// spread evenly and as close together as the limit allows. Two points of one spot
// would make the routing service answer with an empty leg, so those are left out.
const APART=120;
export function pinsFor({profile,points,openLegs,cuts,budget,extra=[]}) {
  if(budget<=0)return points.slice(1).map(()=>[]);
  const legs=heldRanges({profile,points,openLegs,cuts});
  const place=spacing=>legs.map((ranges,i)=>{
    const a=points[i],b=points[i+1],start=profile.along[a.lineIndex],end=profile.along[b.lineIndex],row=[];
    for(const {from,to} of ranges) {
      if(from>start+1||a.moved)row.push({along:from});
      const between=Math.floor((to-from)/spacing);
      for(let k=1;k<=between;k++)row.push({along:from+(to-from)*k/(between+1)});
      if(to<end-1||b.moved)row.push({along:to});
    }
    // Points of a new stretch lie beside the line and keep their own order.
    for(const e of extra)if(e.leg===i)row.push(e);
    row.sort((x,y)=>x.along-y.along||(x.order??0)-(y.order??0));
    const kept=[];
    for(const pin of row) {
      const coordinate=pin.coordinate??at(profile,pin.along);
      if(kept.length&&distanceMeters(kept.at(-1),coordinate)<APART/2||[a,b].some(p=>distanceMeters(p,coordinate)<APART/2))continue;
      kept.push(coordinate);
    }
    return kept;
  });
  let spacing=300,placed=place(spacing);
  const longest=2*profile.length;
  while(placed.reduce((n,row)=>n+row.length,0)>budget&&spacing<longest){spacing*=1.12;placed=place(spacing);}
  return withinBudget(placed,budget);
}

// Never more than the routing service takes. Every second pin of the longest leg goes first.
function withinBudget(legs,budget) {
  const rows=legs.map(l=>[...l]);
  while(rows.reduce((n,r)=>n+r.length,0)>budget) {
    const longest=rows.reduce((best,r,i)=>r.length>rows[best].length?i:best,0),row=rows[longest];
    row.splice(Math.floor(row.length/2),1);
  }
  return rows;
}

export function reversed({line,points,openLegs=[]}) {
  const last=line.length-1;
  return {line:[...line].reverse(),openLegs:openLegs.map(i=>points.length-2-i),
    points:[...points].reverse().map(p=>({...p,lineIndex:last-p.lineIndex,
      kind:p.kind==='start'?'end':p.kind==='end'?'start':p.kind}))};
}

// Climb over a stretch of the line, in metres.
function climbs(line,profile) {
  const up=[0];
  for(let i=1;i<line.length;i++) {
    const change=line[i][2]===null||line[i-1][2]===null?0:line[i][2]-line[i-1][2];
    up.push(up[i-1]+Math.max(0,change));
  }
  const value=(row,meters)=>{
    let i=profile.along.findIndex(d=>d>=meters);
    if(i<0)i=row.length-1;
    if(i===0)return row[0];
    const share=(meters-profile.along[i-1])/Math.max(1e-9,profile.along[i]-profile.along[i-1]);
    return row[i-1]+(row[i]-row[i-1])*share;
  };
  const heights=line.map(p=>p[2]??0);
  return {ascent:(from,to)=>value(up,to)-value(up,from),height:meters=>value(heights,meters),total:up.at(-1)};
}

// Stretches between two fixed points that a command could replace, best first.
// A stretch never contains a stop, so no wish of the user gets lost.
export function openings({line,profile,points,goal,marks=null}) {
  const climb=climbs(line,profile),rows=[];
  for(let leg=0;leg<points.length-1;leg++) {
    const start=profile.along[points[leg].lineIndex],end=profile.along[points[leg+1].lineIndex],length=end-start;
    if(length<800)continue;
    const sizes=[...new Set([0.2,0.3,0.45,0.6].map(share=>Math.min(length,share*profile.length)).filter(s=>s>=800))];
    for(const size of sizes)for(let from=start;from+size<=end+1;from+=Math.max(200,size/4)) {
      const to=Math.min(end,from+size),chord=distanceMeters(at(profile,from),at(profile,to));
      if(chord<250)continue;
      const span=to-from;
      if(goal==='shorter') {
        const saved=span-1.15*chord,wanted=0.2*profile.length;
        if(saved>=0.06*profile.length)rows.push({leg,from,to,score:-Math.abs(saved-wanted)});
      } else if(goal==='flatter') {
        // Only the climb beyond the plain difference in height can be avoided.
        const avoidable=climb.ascent(from,to)-Math.max(0,climb.height(to)-climb.height(from));
        if(avoidable>=20&&span<=0.45*profile.length)rows.push({leg,from,to,score:avoidable-span/200});
      } else if(goal==='woods') {
        const step=profile.length/marks.length,open=marks.slice(Math.floor(from/step),Math.ceil(to/step)).filter(m=>m===false).length*step;
        if(open>=400)rows.push({leg,from,to,score:open-(span-open)*0.5});
      }
    }
  }
  rows.sort((a,b)=>b.score-a.score);
  const chosen=[];
  for(const row of rows) {
    const same=chosen.some(c=>c.leg===row.leg&&Math.min(c.to,row.to)-Math.max(c.from,row.from)>0.6*Math.min(c.to-c.from,row.to-row.from));
    if(!same)chosen.push(row);
    if(chosen.length===3)break;
  }
  return chosen;
}

// Ways straight across that leave out one or more stops, best first. The rest of
// the walk stays, so a loop remains a loop instead of going out and back.
export function shortcuts({line,profile,points,goal}) {
  const climb=climbs(line,profile),total=profile.length,step=Math.max(200,total/60),rows=[];
  const inner=points.slice(1,-1).map((p,i)=>({index:i+1,along:profile.along[p.lineIndex],stop:p.kind==='stop',night:p.kind==='night'}));
  for(let from=0;from<total;from+=step)for(let to=from+800;to<=total;to+=step) {
    const lost=inner.filter(p=>p.along>=from-1&&p.along<=to+1);
    // The places to sleep stay. Only their owner moves them.
    if(!lost.length||lost.some(p=>p.night))continue;
    const chord=distanceMeters(at(profile,from),at(profile,to));
    if(chord<300)continue;
    const length=(total-(to-from)+1.35*chord)/total,stops=lost.filter(p=>p.stop).length;
    const avoided=(climb.ascent(from,to)-Math.max(0,climb.height(to)-climb.height(from)))/Math.max(1,climb.total);
    const fit=goal==='flatter'?avoided>=0.12&&length>=0.6&&length<=1.1&&Math.abs(avoided-0.3)+Math.abs(length-0.9)
      :length>=0.55&&length<=0.92&&Math.abs(length-0.8);
    if(fit!==false)rows.push({from,to,without:lost.map(p=>p.index),score:0.25*stops+fit});
  }
  rows.sort((x,y)=>x.score-y.score);
  const chosen=[];
  for(const row of rows) {
    if(!chosen.some(c=>Math.min(c.to,row.to)-Math.max(c.from,row.from)>0.75*Math.max(c.to-c.from,row.to-row.from)))chosen.push(row);
    if(chosen.length===3)break;
  }
  return chosen;
}

// A place beside the line, seen from the middle of a stretch. Positive is right of the walk.
export function beside(profile,{from,to},share,offset) {
  const a=at(profile,from),b=at(profile,to),base=at(profile,from+(to-from)*share),scale=Math.cos(base.latitude*Math.PI/180);
  const x=(b.longitude-a.longitude)*scale,y=b.latitude-a.latitude,length=Math.hypot(x,y)||1;
  return {latitude:base.latitude-x/length*offset/111195,longitude:base.longitude+y/length*offset/111195/scale};
}

// Turning points for a longer way: the middle of a leg is pulled outwards, so far
// that the way grows by about `extra` metres on ordinary paths.
export function bulges({profile,points,extra}) {
  const middle={latitude:0,longitude:0};
  for(const p of profile.points){middle.latitude+=p.latitude/profile.points.length;middle.longitude+=p.longitude/profile.points.length;}
  const legs=points.slice(1).map((b,leg)=>({leg,start:profile.along[points[leg].lineIndex],end:profile.along[b.lineIndex]}))
    .filter(l=>l.end-l.start>=800).sort((x,y)=>(y.end-y.start)-(x.end-x.start)).slice(0,2);
  return legs.flatMap(({leg,start,end},rank)=>{
    const length=end-start,size=Math.min(length*0.6,Math.max(800,0.25*profile.length));
    const cut={leg,from:start+(length-size)/2,to:end-(length-size)/2},chord=distanceMeters(at(profile,cut.from),at(profile,cut.to));
    const reach=Math.sqrt(Math.max(400**2,((size+extra)/2.6)**2-(chord/2)**2));
    return [reach,-reach].map(offset=>{
      const coordinate=beside(profile,cut,0.5,offset);
      return {cut,coordinate,order:rank+(distanceMeters(coordinate,middle)<distanceMeters(at(profile,(cut.from+cut.to)/2),middle)?1.5:0)};
    });
  }).sort((x,y)=>x.order-y.order).map(({cut,coordinate})=>({cut,coordinate}));
}

// Where each requested point lies on the new line, in walking order.
export function positionsOn(coordinates,snapped) {
  const same=(a,b)=>Math.abs(a[0]-b[0])<1e-6&&Math.abs(a[1]-b[1])<1e-6,last=coordinates.length-1;
  let previous=0;
  return snapped.map((point,i)=>{
    if(i===0)return 0;
    if(i===snapped.length-1)return last;
    let found=-1;
    for(let k=previous;k<=last;k++)if(same(coordinates[k],point)){found=k;break;}
    if(found<0) {
      let nearest=Infinity;
      for(let k=previous;k<=last;k++) {
        const d=distanceMeters({longitude:coordinates[k][0],latitude:coordinates[k][1]},{longitude:point[0],latitude:point[1]});
        if(d<nearest-1e-9){nearest=d;found=k;}
      }
    }
    previous=found;
    return found;
  });
}
