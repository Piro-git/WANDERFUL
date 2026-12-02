// Union of reverse-direction overlap intervals. Measure length on the sphere and
// match both great-circle arcs and straight geographic (GeoJSON) segments. A
// sparse line of constant latitude, for example, bows as a single great-circle
// arc but follows the same mapped line as a denser encoding in GeoJSON.
const R=6371000, RAD=Math.PI/180, TOLERANCE=0.02, CELL=100, MAX_PIECES=100000, MAX_PAIRS=1000000;
const ALIGNED=0.9999999999;
const wrap=degrees=>degrees-360*Math.round(degrees/360);
export const BACKTRACKING_METRIC_VERSION='reverse_arc_length_v2';
const dot=(a,b)=>a[0]*b[0]+a[1]*b[1]+a[2]*b[2];
const cross=(a,b)=>[a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]];
const scale=(a,n)=>a.map(x=>x*n);
const norm=a=>Math.hypot(...a);
const unit=p=>{const lat=p.latitude*RAD,lon=p.longitude*RAD;return [Math.cos(lat)*Math.cos(lon),Math.cos(lat)*Math.sin(lon),Math.sin(lat)];};
const position=(a,t,angle)=>a.map((v,i)=>v*Math.cos(angle)+t[i]*Math.sin(angle));
const angle=(a,b)=>Math.atan2(norm(cross(a,b)),dot(a,b));
const unavailable=()=>({complete:false,reasonCode:'backtracking_evidence_unavailable'});

export const measureBacktracking=coordinates=>measureSharedArcs(coordinates,true);
// A hard repeatedPath constraint also excludes retraversing an arc in the same direction.
export const measureRepeatedPath=coordinates=>measureSharedArcs(coordinates,false);
function measureSharedArcs(coordinates,reverseOnly) {
 if(!Array.isArray(coordinates)||coordinates.length<2||coordinates.length>200000)return unavailable();
 const pieces=[],grid=new Map();let total=0,comparisons=0;
 // Split long arcs only for a conservative spatial index. Matching and denominator
 // use actual arc length, never the number of original or subdivided vertices.
 for(let i=1;i<coordinates.length;i++) {
  const p=coordinates[i-1],q=coordinates[i];
  if(![p,q].every(v=>v&&Number.isFinite(v.latitude)&&Math.abs(v.latitude)<=90&&Number.isFinite(v.longitude)&&Math.abs(v.longitude)<=180))return unavailable();
  const a=unit(p),b=unit(q),arc=angle(a,b),length=arc*R;
  if(length<1e-6)continue; // coincident vertices; sub-micrometre numerical noise
  if(arc>=Math.PI-1e-8)return unavailable(); // ambiguous antipodal arc
  const n=scale(cross(a,b),1/norm(cross(a,b))),t=cross(n,a);
  const dLat=q.latitude-p.latitude,dLon=wrap(q.longitude-p.longitude);
  const angularSpan=(Math.abs(dLat)+Math.abs(dLon))*RAD;
  // Bound spatial-index padding for geographic segments even close to the poles.
  const count=Math.max(Math.ceil(length/CELL),Math.ceil(angularSpan/0.005));
  const geographicPoint=f=>({latitude:p.latitude+dLat*f,longitude:p.longitude+dLon*f});
  if(pieces.length+count>MAX_PIECES||total+length>1e7)return unavailable();
  total+=length;
  for(let j=0;j<count;j++) {
   const start=position(a,t,arc*j/count),end=position(a,t,arc*(j+1)/count),len=length/count;
   const geographic=[geographicPoint(j/count),geographicPoint((j+1)/count)];
   const piece={a:start,b:end,n,t:cross(n,start),length:len,geographic,intervals:[]};
   // The sagitta bounds deviation from each indexed chord. Both interpolations
   // use the same metre tolerance, which keeps distinct nearby paths separate.
   const cells=new Set();
   indexCells(cells,start,end,len*len/(8*R));
   indexCells(cells,...geographic.map(unit),R*(angularSpan/count)**2/8);
   const candidates=new Set();
   for(const key of cells)for(const index of grid.get(key)??[])candidates.add(index);
   for(const index of candidates) {
    if(++comparisons>MAX_PAIRS)return unavailable();
    const other=pieces[index];
    const direction=dot(piece.n,other.n);
    if((reverseOnly?direction<=-ALIGNED:Math.abs(direction)>=ALIGNED)&&
       [dot(piece.a,other.n),dot(piece.b,other.n),dot(other.a,piece.n),dot(other.b,piece.n)].every(d=>Math.abs(d)*R<=TOLERANCE)) {
     addArcOverlap(piece,other);
     addArcOverlap(other,piece);
    } else {
     const overlap=geographicOverlap(piece,other,reverseOnly);
     if(overlap) {
      addInterval(piece,...overlap.first);
      addInterval(other,...overlap.second);
     }
    }
   }
   const index=pieces.length;pieces.push(piece);
   for(const key of cells){if(!grid.has(key))grid.set(key,[]);grid.get(key).push(index);}
  }
 }
 if(total<=0)return unavailable();
 let repeated=0;
 for(const piece of pieces) {
  const intervals=piece.intervals.sort((a,b)=>a[0]-b[0]);let end=0;
  for(const [from,to] of intervals){repeated+=Math.max(0,to-Math.max(end,from));end=Math.max(end,to);}
 }
 repeated=Math.min(total,repeated);
 return {complete:true,metricVersion:reverseOnly?BACKTRACKING_METRIC_VERSION:'shared_arc_length_v1',totalLengthMeters:total,repeatedLengthMeters:repeated,ratio:repeated/total,
  work:{pieces:pieces.length,comparisons}};
}
function indexCells(cells,start,end,sagitta) {
 const pad=TOLERANCE+sagitta+0.001;
 const lo=start.map((v,k)=>Math.floor((Math.min(v,end[k])*R-pad)/CELL));
 const hi=start.map((v,k)=>Math.floor((Math.max(v,end[k])*R+pad)/CELL));
 for(let x=lo[0];x<=hi[0];x++)for(let y=lo[1];y<=hi[1];y++)for(let z=lo[2];z<=hi[2];z++)cells.add(`${x},${y},${z}`);
}

const arcProgress=(target,p)=>Math.atan2(dot(p,target.t),dot(p,target.a))*R;
function addArcOverlap(target,other) {
 addInterval(target,arcProgress(target,other.a),arcProgress(target,other.b));
}

function geographicOverlap(first,second,reverseOnly) {
 const [a,b]=first.geographic,[c,d]=second.geographic;
 const east=R*RAD*Math.cos((a.latitude+b.latitude+c.latitude+d.latitude)*RAD/4);
 const local=p=>[wrap(p.longitude-a.longitude)*east,(p.latitude-a.latitude)*R*RAD];
 const [bx,by]=local(b),[cx,cy]=local(c),[dx,dy]=local(d);
 const ex=dx-cx,ey=dy-cy;
 const firstLength=Math.hypot(bx,by),secondLength=Math.hypot(ex,ey);
 if(!firstLength||!secondLength)return null;
 const direction=(bx*ex+by*ey)/(firstLength*secondLength);
 if(reverseOnly?direction>-ALIGNED:Math.abs(direction)<ALIGNED)return null;
 const distance=(x,y,vx,vy,length)=>Math.abs(x*vy-y*vx)/length;
 if(distance(cx,cy,bx,by,firstLength)>TOLERANCE||distance(dx,dy,bx,by,firstLength)>TOLERANCE||
    distance(-cx,-cy,ex,ey,secondLength)>TOLERANCE||distance(bx-cx,by-cy,ex,ey,secondLength)>TOLERANCE)return null;
 const firstProgress=(x,y)=>(x*bx+y*by)*first.length/firstLength**2;
 const secondProgress=(x,y)=>((x-cx)*ex+(y-cy)*ey)*second.length/secondLength**2;
 return {first:[firstProgress(cx,cy),firstProgress(dx,dy)],second:[secondProgress(0,0),secondProgress(bx,by)]};
}

function addInterval(target,x,y) {
 const from=Math.max(0,Math.min(x,y)),to=Math.min(target.length,Math.max(x,y));
 if(to>from)target.intervals.push([from,to]);
}

// Closed minimal evidence: no provider stats, heights, coordinates or free text.
export function safeBacktrackingEvidence(value) {
 if(!value||value.metricVersion!==BACKTRACKING_METRIC_VERSION||![0.45,0.35].includes(value.threshold))return null;
 const {ratio,totalLengthMeters,repeatedLengthMeters,threshold}=value;
 if(!Number.isFinite(ratio)||ratio<0||ratio>1||!Number.isFinite(totalLengthMeters)||totalLengthMeters<10||totalLengthMeters>1e7||
  !Number.isFinite(repeatedLengthMeters)||repeatedLengthMeters<0||repeatedLengthMeters>totalLengthMeters||Math.abs(ratio-repeatedLengthMeters/totalLengthMeters)>1e-9)return null;
 return {metricVersion:BACKTRACKING_METRIC_VERSION,ratio,threshold,totalLengthMeters,repeatedLengthMeters};
}

export function safeBacktrackingFailure(value,routeType) {
 const evidence=safeBacktrackingEvidence(value);
 if(!evidence||evidence.ratio<=evidence.threshold)return null;
 if(routeType&&evidence.threshold!==(routeType==='loop'?0.45:0.35))return null;
 return evidence;
}
