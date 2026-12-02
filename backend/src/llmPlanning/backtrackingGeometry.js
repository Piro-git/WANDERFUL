// Union of two reverse-direction overlap measures, divided by total length on the sphere:
// 1. Exact intervals: great-circle arcs and straight geographic (GeoJSON) segments that
//    coincide within 2 cm. A sparse line of constant latitude, for example, bows as a
//    single great-circle arc but follows the same mapped line as a denser encoding.
// 2. Corridor runs: the route resampled at a fixed spacing; sustained runs whose samples
//    lie within a few metres of another part of the route travelled the opposite way
//    (headings over a longer window). This keeps rounded coordinates and returns offset
//    by a few metres on the same corridor from hiding a retrace.
const R=6371000, RAD=Math.PI/180, TOLERANCE=0.02, CELL=100, MAX_PIECES=100000, MAX_PAIRS=1000000;
const ALIGNED=0.9999999999;
// Corridor: up to 4 m apart counts as the same corridor (rounding, snapping and offset
// returns); distinct paths 5.6 m apart stay separate. Headings are compared over 40 m and
// must differ by at least 150 degrees (or at most 30 for a same-direction repeat). Runs
// shorter than 50 m are incidental (crossings, switchback apexes, stop approaches); the
// exact measure still counts those. Each run is trimmed by the tolerance at both ends so
// a path that merely ends near another adds no length.
export const CORRIDOR=Object.freeze({toleranceMeters:4,spacingMeters:10,windowMeters:40,minimumRunMeters:50,
  oppositeCosine:Math.cos(150*Math.PI/180),sameCosine:Math.cos(30*Math.PI/180),sameDirectionGapMeters:80,
  maxSamples:100000,maxComparisons:2000000});
const wrap=degrees=>degrees-360*Math.round(degrees/360);
export const BACKTRACKING_METRIC_VERSION='reverse_corridor_length_v3';
// Evidence recorded before the corridor measure stays readable under its own version.
const ACCEPTED_METRIC_VERSIONS=new Set(['reverse_arc_length_v2',BACKTRACKING_METRIC_VERSION]);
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
 const pieces=[],segments=[],grid=new Map();let total=0,comparisons=0;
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
  segments.push({p,dLat,dLon,start:total,length});
  const offset=total;
  total+=length;
  for(let j=0;j<count;j++) {
   const start=position(a,t,arc*j/count),end=position(a,t,arc*(j+1)/count),len=length/count;
   const geographic=[geographicPoint(j/count),geographicPoint((j+1)/count)];
   const piece={a:start,b:end,n,t:cross(n,start),length:len,offset:offset+len*j,geographic,intervals:[]};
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
 const corridor=corridorRuns(segments,total,reverseOnly);
 if(!corridor)return unavailable();
 const intervals=corridor.runs;
 for(const piece of pieces)for(const [from,to] of piece.intervals)intervals.push([piece.offset+from,piece.offset+to]);
 intervals.sort((a,b)=>a[0]-b[0]);
 let repeated=0,end=0;
 for(const [from,to] of intervals){repeated+=Math.max(0,to-Math.max(end,from));end=Math.max(end,to);}
 repeated=Math.min(total,repeated);
 return {complete:true,metricVersion:reverseOnly?BACKTRACKING_METRIC_VERSION:'shared_corridor_length_v2',totalLengthMeters:total,repeatedLengthMeters:repeated,ratio:repeated/total,
  work:{pieces:pieces.length,comparisons,samples:corridor.samples,corridorComparisons:corridor.comparisons}};
}

// Along-route intervals of sustained corridor overlap, or null when the bounded work is
// exceeded (the caller then fails closed). Samples follow straight geographic segments,
// as the route is drawn; 3D Earth-centred chords measure their few-metre separations.
function corridorRuns(segments,total,reverseOnly) {
 const C=CORRIDOR,spacing=Math.max(C.spacingMeters,total/(C.maxSamples-1));
 const n=Math.floor(total/spacing)+1+(total%spacing>1e-9?1:0);
 const X=new Float64Array(3*n),S=new Float64Array(n);
 for(let i=0,k=0;i<n;i++) {
  const s=Math.min(total,i*spacing);
  while(k<segments.length-1&&segments[k].start+segments[k].length<s)k++;
  const g=segments[k],f=Math.min(1,Math.max(0,(s-g.start)/g.length));
  const v=unit({latitude:g.p.latitude+g.dLat*f,longitude:g.p.longitude+g.dLon*f});
  X[3*i]=v[0]*R;X[3*i+1]=v[1]*R;X[3*i+2]=v[2]*R;S[i]=s;
 }
 // Unit heading over the window, or none where the route turns back within it.
 const H=new Float64Array(3*n),valid=new Uint8Array(n),half=Math.max(1,Math.round(C.windowMeters/2/spacing));
 for(let i=0;i<n;i++) {
  const lo=Math.max(0,i-half),hi=Math.min(n-1,i+half);
  const d=[X[3*hi]-X[3*lo],X[3*hi+1]-X[3*lo+1],X[3*hi+2]-X[3*lo+2]],l=norm(d);
  if(hi>lo&&l>=0.5*(S[hi]-S[lo])){valid[i]=1;H[3*i]=d[0]/l;H[3*i+1]=d[1]/l;H[3*i+2]=d[2]/l;}
 }
 const cell=2*spacing,key=(x,y,z)=>`${x},${y},${z}`,grid=new Map(),cellOf=new Int32Array(3*n);
 for(let i=0;i<n;i++) {
  const c=[0,1,2].map(a=>Math.floor(X[3*i+a]/cell));cellOf.set(c,3*i);
  const k=key(...c);if(!grid.has(k))grid.set(k,[]);grid.get(k).push(i);
 }
 const matched=new Uint8Array(n),seen=new Int32Array(n).fill(-1),tol2=C.toleranceMeters**2;let comparisons=0;
 for(let i=0;i<n;i++) {
  if(!valid[i])continue;
  const px=X[3*i],py=X[3*i+1],pz=X[3*i+2];
  search:for(let dx=-1;dx<=1;dx++)for(let dy=-1;dy<=1;dy++)for(let dz=-1;dz<=1;dz++) {
   for(const j of grid.get(key(cellOf[3*i]+dx,cellOf[3*i+1]+dy,cellOf[3*i+2]+dz))??[])for(const m of [j-1,j]) {
    // Segment m joins samples m and m+1; the segments touching sample i are its own.
    if(m<0||m+1>=n||m===i||m===i-1||seen[m]===i)continue;
    seen[m]=i;
    if(++comparisons>C.maxComparisons)return null;
    const ax=X[3*m],ay=X[3*m+1],az=X[3*m+2],ux=X[3*m+3]-ax,uy=X[3*m+4]-ay,uz=X[3*m+5]-az;
    const len2=ux*ux+uy*uy+uz*uz,t=len2>0?Math.min(1,Math.max(0,((px-ax)*ux+(py-ay)*uy+(pz-az)*uz)/len2)):0;
    const ex=px-ax-t*ux,ey=py-ay-t*uy,ez=pz-az-t*uz;
    if(ex*ex+ey*ey+ez*ez>tol2)continue;
    const q=t<0.5?m:m+1;
    if(!valid[q])continue;
    const cosine=H[3*i]*H[3*q]+H[3*i+1]*H[3*q+1]+H[3*i+2]*H[3*q+2];
    if(cosine<=C.oppositeCosine||(!reverseOnly&&cosine>=C.sameCosine&&Math.abs(S[i]-S[q])>C.sameDirectionGapMeters)){matched[i]=1;break search;}
   }
  }
 }
 const runs=[];
 for(let i=0;i<n;i++) {
  if(!matched[i])continue;
  let j=i;while(j+1<n&&matched[j+1])j++;
  if(S[j]-S[i]>=C.minimumRunMeters)runs.push([S[i]+C.toleranceMeters,S[j]-C.toleranceMeters]);
  i=j;
 }
 return {runs,samples:n,comparisons};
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
 if(!value||!ACCEPTED_METRIC_VERSIONS.has(value.metricVersion)||![0.45,0.35].includes(value.threshold))return null;
 const {ratio,totalLengthMeters,repeatedLengthMeters,threshold}=value;
 if(!Number.isFinite(ratio)||ratio<0||ratio>1||!Number.isFinite(totalLengthMeters)||totalLengthMeters<10||totalLengthMeters>1e7||
  !Number.isFinite(repeatedLengthMeters)||repeatedLengthMeters<0||repeatedLengthMeters>totalLengthMeters||Math.abs(ratio-repeatedLengthMeters/totalLengthMeters)>1e-9)return null;
 return {metricVersion:value.metricVersion,ratio,threshold,totalLengthMeters,repeatedLengthMeters};
}

export function safeBacktrackingFailure(value,routeType) {
 const evidence=safeBacktrackingEvidence(value);
 if(!evidence||evidence.ratio<=evidence.threshold)return null;
 if(routeType&&evidence.threshold!==(routeType==='loop'?0.45:0.35))return null;
 return evidence;
}
