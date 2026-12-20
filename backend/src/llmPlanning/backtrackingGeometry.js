// Metric v2: union of reverse-direction, coincident great-circle arc intervals.
// 2 cm is numerical geometry tolerance, NOT a road-width/map-matching radius.
// Distinct parallel paths and isolated intersections are not shared arc evidence.
// Each traversal contributes its covered length once, including both directions.
const R=6371000, TOLERANCE=0.02, CELL=100, MAX_PIECES=100000, MAX_PAIRS=1000000;
export const BACKTRACKING_METRIC_VERSION='reverse_arc_length_v2';
const dot=(a,b)=>a[0]*b[0]+a[1]*b[1]+a[2]*b[2];
const cross=(a,b)=>[a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]];
const scale=(a,n)=>a.map(x=>x*n);
const norm=a=>Math.hypot(...a);
const unit=p=>{const lat=p.latitude*Math.PI/180,lon=p.longitude*Math.PI/180;return [Math.cos(lat)*Math.cos(lon),Math.cos(lat)*Math.sin(lon),Math.sin(lat)];};
const position=(a,t,angle)=>a.map((v,i)=>v*Math.cos(angle)+t[i]*Math.sin(angle));
const angle=(a,b)=>Math.atan2(norm(cross(a,b)),dot(a,b));
const unavailable=()=>({complete:false,reasonCode:'backtracking_evidence_unavailable'});

export const measureBacktracking=coordinates=>measureSharedArcs(coordinates,true);
// A hard repeatedPath constraint also excludes retraversing an arc in the same direction.
export const measureRepeatedPath=coordinates=>measureSharedArcs(coordinates,false);
// Internal planning only. Capture the location of overlap without changing
// the public evidence schema or approximating it from provider distances.
export function reverseRuns(coordinates) {
 const runs=[];
 const evidence=measureSharedArcs(coordinates,true,runs);
 return evidence.complete?{runs,meters:evidence.repeatedLengthMeters}:null;
}
function measureSharedArcs(coordinates,reverseOnly,runs) {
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
  const n=scale(cross(a,b),1/norm(cross(a,b))),t=cross(n,a),count=Math.ceil(length/CELL);
  if(pieces.length+count>MAX_PIECES||total+length>1e7)return unavailable();
  total+=length;
  for(let j=0;j<count;j++) {
   const start=position(a,t,arc*j/count),end=position(a,t,arc*(j+1)/count),len=length/count;
   const piece={a:start,b:end,n,t:cross(n,start),length:len,intervals:[]};
   // Arc sagitta keeps the broad-phase box conservative (also near poles/dateline).
   const pad=TOLERANCE+len*len/(8*R)+0.001;
   const lo=start.map((v,k)=>Math.floor((Math.min(v,end[k])*R-pad)/CELL));
   const hi=start.map((v,k)=>Math.floor((Math.max(v,end[k])*R+pad)/CELL));
   const cells=[],candidates=new Set();
   for(let x=lo[0];x<=hi[0];x++)for(let y=lo[1];y<=hi[1];y++)for(let z=lo[2];z<=hi[2];z++) {
    const key=`${x},${y},${z}`;cells.push(key);
    for(const index of grid.get(key)??[])candidates.add(index);
   }
   for(const index of candidates) {
    if(++comparisons>MAX_PAIRS)return unavailable();
    const other=pieces[index];
    // Opposite normals mean opposite travel direction on the same great circle.
    // Endpoint-to-plane tests exclude offset paths/crossings. Symmetric tests
    // prevent a tiny segment lying near a long crossing arc from proving overlap.
    const direction=dot(piece.n,other.n);
    if(reverseOnly?direction>-0.9999999999:Math.abs(direction)<0.9999999999)continue;
    if([dot(piece.a,other.n),dot(piece.b,other.n),dot(other.a,piece.n),dot(other.b,piece.n)].some(d=>Math.abs(d)*R>TOLERANCE))continue;
    addOverlap(piece,other);addOverlap(other,piece);
   }
   const index=pieces.length;pieces.push(piece);
   for(const key of cells){if(!grid.has(key))grid.set(key,[]);grid.get(key).push(index);}
  }
 }
 if(total<=0)return unavailable();
 let repeated=0,offset=0;
 for(const piece of pieces) {
  const intervals=piece.intervals.sort((a,b)=>a[0]-b[0]);let end=0;
  for(const [from,to] of intervals){
   repeated+=Math.max(0,to-Math.max(end,from));end=Math.max(end,to);
   if(runs){
    const last=runs.at(-1);
    if(last&&offset+from<=last.end+1e-5)last.end=Math.max(last.end,offset+to);
    else runs.push({start:offset+from,end:offset+to});
   }
  }
  offset+=piece.length;
 }
 repeated=Math.min(total,repeated);
 return {complete:true,metricVersion:reverseOnly?BACKTRACKING_METRIC_VERSION:'shared_arc_length_v1',totalLengthMeters:total,repeatedLengthMeters:repeated,ratio:repeated/total,
  work:{pieces:pieces.length,comparisons}};
}
function addOverlap(target,other) {
 const progress=p=>Math.atan2(dot(p,target.t),dot(p,target.a))*R;
 const x=progress(other.a),y=progress(other.b),from=Math.max(0,Math.min(x,y)),to=Math.min(target.length,Math.max(x,y));
 // Intersections without a positive shared arc contribute zero. Do not trim a
 // fixed tolerance off every interval: that would reintroduce density dependence.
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
