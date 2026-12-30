import {fetchBoundedJson} from '../llmPlanning/adapters/providerHttp.js';
import {circuitShapingPlaces} from './circuitRouting.js';
import {parseKnownHighlights} from './knownHighlights.js';
import {automaticSacLimit,wantsGentle} from './pathDifficulty.js';
import {distanceMeters,safeLabel,validCoordinate} from './places.js';
import {ROAD,STREET,WALKWAY,STEPS,joinNetwork,reach,walkGraph,walkingLoops} from './walkingLoops.js';
import {sameName,surroundingWish} from './wishCoverage.js';
import {explicitDeparture} from '../parseIntent.js';

// Where a loop begins when the user named only an area ("near Lüneburg", "in the
// Harz"). The middle of a town is a poor start for a walk in the woods, and a town
// far from the wished summit makes a day tour far too long. Only named public
// places where people can arrive are proposed: stops, stations, car parks,
// trailheads and villages. Nothing here states that a bus runs or a space is free.
// The client says with `open_start` that the start is not the user's own choice.
export const OPEN_START=Object.freeze({feature:'open_start',radiusMeters:6000,gridMeters:800,lines:48,spacingMeters:700,
  // Share of woodland around a start, and of a planned loop, that make a move worth it.
  aroundWood:0.15,aroundGain:0.1,loopWood:0.5,goodWood:0.75,goodStreets:0.12,minimumGain:0.2,perKilometer:0.03,
  sampled:10,compared:4,networkMeters:2000,walkMeters:2000,townShare:0.6,
  // A place this far away on foot makes a day out too long. Preferred is about 10 km
  // there and back, which leaves room for another way home. Nearer is better than farther.
  sightMeters:60000,sightRadius:9000,dayMeters:18000,idealMeters:10000,shortestMeters:3000,
  joinMeters:150,villageMeters:300,stationMeters:1500,budgetMs:6000,requestMs:3500,responseBytes:262144,places:400});

export const opensStart=request=>request.clientFeatures?.includes(OPEN_START.feature)===true&&
  request.intent.activityType==='hiking'&&request.intent.routeType==='loop';
const wantsForest=request=>[...(request.preferences?.desiredFeatures??[]),...(request.understanding?.wishes??[])]
  .some(f=>surroundingWish(f)==='forest');
// Without any other wish a walk "near" a town is meant for the country around it.
const wantsNature=request=>!request.understanding?.wishKinds?.length&&!request.understanding?.wishes?.length&&
  !request.preferences?.desiredFeatures?.length;

const query=body=>'[out:json][timeout:6][maxsize:33554432];('+body+`);out tags center ${OPEN_START.places};`;
// Villages, stations and car parks from which a sight can be a day out.
export function buildDayStartQuery({latitude,longitude}) {
  const near=`(around:${OPEN_START.sightRadius},${latitude.toFixed(3)},${longitude.toFixed(3)})`;
  return query(`node${near}["place"~"^(town|village|hamlet)$"]["name"];node${near}["railway"~"^(station|halt)$"]["name"];`+
    `node${near}["highway"="trailhead"]["name"];nwr${near}["amenity"="parking"]["name"];`);
}
// Places to arrive beside the woods. Each line joins neighbouring wooded points of the
// search grid, so the public map service never lists a whole town.
export const buildWoodQuery=lines=>query(lines.map(line=>`nwr(around:${OPEN_START.gridMeters*0.6},`+
  line.map(p=>p.latitude.toFixed(3)+','+p.longitude.toFixed(3)).join(',')+
  ')["name"][~"^(highway|railway|amenity)$"~"^(bus_stop|trailhead|station|halt|parking)$"];').join(''));
function searchGrid(center) {
  const {gridMeters,radiusMeters}=OPEN_START,rows=[],steps=Math.floor(radiusMeters/gridMeters);
  for(let y=-steps;y<=steps;y++) {
    const row=[];
    for(let x=-steps;x<=steps;x++)if(Math.hypot(x,y)<=steps)row.push({
      latitude:center.latitude+y*gridMeters/111195,
      longitude:(center.longitude+x*gridMeters/(111195*Math.cos(center.latitude*Math.PI/180))+540)%360-180});
    rows.push(row);
  }
  return rows;
}

const kindOf=tags=>tags.railway?'station':tags.highway==='bus_stop'?'bus_stop':tags.highway==='trailhead'?'trailhead':
  tags.amenity==='parking'&&!/^(private|customers|no|permit|employees|residents|delivery)$/.test(tags.access??'')?'parking':tags.place?'village':null;
export function readStarts(payload,now=Date.now()) {
  if(!Array.isArray(payload?.elements)||payload.remark)throw new TypeError('invalid_response');
  const snapshotAt=payload.osm3s?.timestamp_osm_base,age=now-Date.parse(snapshotAt);
  if(!(age>=-300000&&age<=7*86400000))throw new TypeError('invalid_response');
  const found=[];
  for(const e of payload.elements) {
    const coordinate={latitude:e?.lat??e?.center?.lat,longitude:e?.lon??e?.center?.lon},tags=e?.tags??{},kind=kindOf(tags);
    // A name in another script helps few readers when an English one is mapped.
    const name=safeLabel(/\p{Script=Latin}/u.test(tags.name??'')?tags.name:tags['name:en']??tags.name);
    if(!kind||!name||!validCoordinate(coordinate)||!['node','way','relation'].includes(e.type)||!Number.isSafeInteger(e.id)||e.id<=0||
      /(?<!\p{L})(?:privat|private|gesperrt|geschlossen|closed|tiefgarage|parkhaus|garage)(?!\p{L})/iu.test(name)||
      ['underground','multi-storey','rooftop'].includes(tags.parking))continue;
    // Both directions of a line share one stop name.
    if(found.some(p=>p.name===name&&distanceMeters(p.coordinate,coordinate)<400))continue;
    found.push({id:`osm:${e.type}:${e.id}`,name,kind,coordinate,snapshotAt,...(tags.place==='hamlet'?{small:true}:{})});
  }
  return found;
}

// Points in three rings around a place, rounded like the woodland tiles.
function around(center) {
  const points=[];
  for(const [meters,count] of [[300,6],[800,8],[1500,14]])for(let i=0;i<count;i++) {
    const turn=2*Math.PI*i/count,latitude=center.latitude+meters*Math.cos(turn)/111195;
    const longitude=(center.longitude+meters*Math.sin(turn)/(111195*Math.cos(center.latitude*Math.PI/180))+540)%360-180;
    points.push(latitude.toFixed(4)+','+longitude.toFixed(4));
  }
  return points;
}
// The start lies on the path network, so the router does not have to guess.
function onNetwork(graph,point,within) {
  let best=null,nearest=within;
  for(const [i,node] of graph.nodes.entries()) {
    if(!node.edges.some(id=>graph.edges[id].kind!==ROAD))continue;
    const d=distanceMeters(point,node.coordinate);
    if(d<nearest){nearest=d;best=i;}
  }
  return best;
}

// What a short walk from here offers: wooded trails, and streets or pavements.
async function surroundings(walks,point,signal) {
  const graph=walkGraph(await walks({anchors:[point],radius:OPEN_START.networkMeters,signal}));
  const from=graph?onNetwork(graph,point,OPEN_START.joinMeters):null;
  const tree=from===null?null:reach(graph,[[from,0]],OPEN_START.walkMeters,{left:400000},1);
  if(!tree)return null;
  let wood=0,built=0,total=0;
  const seen=new Set();
  for(const node of tree.meters.keys())for(const id of graph.nodes[node].edges)if(!seen.has(id)) {
    const e=graph.edges[id];
    seen.add(id);total+=e.meters;
    if([WALKWAY,STREET,ROAD,STEPS].includes(e.kind))built+=e.meters;else wood+=e.meters*e.wood;
  }
  // A few hundred metres of path alone say little.
  return total?{start:graph.nodes[from].coordinate,wooded:wood/(total+3000),built:built/total}:null;
}

const publicStart=(place,coordinate)=>({id:place.id,name:place.name,kind:place.kind,coordinate,
  source:{provider:'openstreetmap',url:'https://www.openstreetmap.org/'+place.id.slice(4).replace(':','/'),snapshotAt:place.snapshotAt}});

export function createStartChooser({fetchImpl=globalThis.fetch,userAgent,woods,walks,junctions,now=Date.now,
  loadKnown=()=>import('./knownHighlightsData.js').then(m=>parseKnownHighlights(m.default))}={}) {
  if(!woods||!walks||!junctions||!safeLabel(userAgent,200))return undefined;
  const read=async(data,signal)=>readStarts(await fetchBoundedJson({
    url:new URL('https://overpass-api.de/api/interpreter'),fetchImpl,signal,
    init:{method:'POST',headers:{Accept:'application/json','Content-Type':'application/x-www-form-urlencoded','User-Agent':userAgent},
      body:new URLSearchParams({data}).toString()},
    deadlineMs:OPEN_START.requestMs,maximumAttempts:1,maximumResponseBytes:OPEN_START.responseBytes,
    maximumErrorResponseBytes:8192,setTimeoutImpl:setTimeout,clearTimeoutImpl:clearTimeout}),now());

  // The best loop the mapped network offers from here. An estimate for comparison only.
  async function loopFrom(request,anchor,signal) {
    const kilometers=Math.min(20,Math.max(2,request.intent.targetDistanceKm??10));
    const routingTargets=await junctions({anchor,targetDistanceKm:kilometers},{signal}).catch(error=>{signal.throwIfAborted();return [];});
    const loops=walkingLoops({anchor,target:kilometers*1000,places:circuitShapingPlaces([{access:{routingTargets}}],'hiking'),wish:{forest:true},quick:true,
      maximum:(request.constraints?.maximumDistanceKm??Infinity)*1000,gentle:wantsGentle(request),maximumSac:automaticSacLimit(request)});
    return loops.map(({wood,street,traffic,repeat})=>({wood,cost:1-wood+street+traffic+2*repeat,
      good:wood>=OPEN_START.goodWood&&street+traffic<=OPEN_START.goodStreets})).sort((a,b)=>a.cost-b.cost)[0]??null;
  }

  // The edge of the woods near the named area.
  async function woodedStart(request,signal,until) {
    if(!wantsForest(request)&&!((await surroundings(walks,request.anchor,signal))?.built>=OPEN_START.townShare))return null;
    const present=await loopFrom(request,request.anchor,signal);
    if(present?.good)return null;
    const prompt=request.prompt;
    const onFoot=/(?<!\p{L})(?:ohne auto|kein auto|öffis?|öpnv|bus|bahn|zug|without a car|no car|by train|by bus|public transport)(?!\p{L})/iu.test(prompt);
    const grid=searchGrid(request.anchor),[here,...shares]=await woods([request.anchor,...grid.flat()].map(around),now(),signal)??[];
    if(shares.length!==grid.flat().length)return null;
    const least=Math.max(OPEN_START.aroundWood,here+OPEN_START.aroundGain),lines=[];
    let at=0;
    for(const row of grid) {
      let line=null;
      for(const p of row) {
        if(shares[at++]<least){line=null;continue;}
        if(!line)lines.push(line=[]);
        line.push(p);
      }
    }
    if(!lines.length)return null;
    const nearest=line=>Math.min(...line.map(p=>distanceMeters(request.anchor,p)));
    lines.sort((a,b)=>nearest(a)-nearest(b));
    const places=(await read(buildWoodQuery(lines.slice(0,OPEN_START.lines)),signal)).filter(p=>!(onFoot&&p.kind==='parking'));
    const found=places.length?await woods(places.map(p=>around(p.coordinate)),now(),signal):null;
    if(found?.length!==places.length)return null;
    const wooded=places.map((p,i)=>({...p,around:found[i]})).filter(p=>p.around>=least)
      .sort((a,b)=>b.around-a.around||a.id.localeCompare(b.id));
    const spread=[];
    for(const p of wooded)if(spread.length<OPEN_START.sampled&&spread.every(q=>distanceMeters(p.coordinate,q.coordinate)>OPEN_START.spacingMeters))spread.push(p);
    // How much wooded trail begins here, compared with everything within a short walk.
    const ranked=[];
    for(const p of spread) {
      if(now()>until)break;
      const near=await surroundings(walks,p.coordinate,signal);
      if(near)ranked.push({...p,...near});
    }
    ranked.sort((a,b)=>b.wooded-a.wooded);
    let best=null;
    for(const p of ranked.slice(0,OPEN_START.compared)) {
      if(now()>until)break;
      const loop=await loopFrom(request,p.start,signal);
      if(!loop||loop.wood<OPEN_START.loopWood)continue;
      const cost=loop.cost+OPEN_START.perKilometer*distanceMeters(request.anchor,p.coordinate)/1000;
      if(!best||cost<best.cost)best={cost,place:p};
      if(loop.good)break;
    }
    return best&&best.cost<=(present?.cost??Infinity)-OPEN_START.minimumGain?publicStart(best.place,best.place.start):null;
  }

  // Named sights whose position the bundled worldwide index knows.
  async function sightOf(request) {
    const [name,...others]=request.understanding?.mustVisitPlaces??[];
    if(!name||others.length)return null;
    return (await loadKnown()).filter(p=>sameName(p.name,name)&&distanceMeters(request.anchor,p.coordinate)<=OPEN_START.sightMeters)
      .sort((a,b)=>b.languages-a.languages)[0]??null;
  }
  // A start from which the sight makes a normal day out. Null when the present one does.
  async function dayStart(request,sight,signal) {
    const direct=distanceMeters(request.anchor,sight.coordinate);
    if(direct*3.2<=OPEN_START.dayMeters)return null;
    const [places,tiles]=await Promise.all([read(buildDayStartQuery(sight.coordinate),signal),
      walks({anchors:[sight.coordinate],radius:OPEN_START.sightRadius,signal})]);
    const graph=walkGraph(tiles),from=graph&&joinNetwork(graph,sight.coordinate,400);
    // Both ways are walked, and a climb costs the router more than its length.
    const tree=from?reach(graph,from,OPEN_START.dayMeters*1.6,{left:3000000},1,{home:true}):null;
    if(!tree)return null;
    const present=direct<=OPEN_START.sightRadius?onNetwork(graph,request.anchor,OPEN_START.villageMeters):null;
    const today=2*(tree.meters.get(present)??direct*1.5);
    if(today<=OPEN_START.dayMeters)return null;
    const options=places.flatMap(p=>{
      const node=onNetwork(graph,p.coordinate,p.kind==='village'?OPEN_START.villageMeters:OPEN_START.joinMeters),meters=2*(tree.meters.get(node)??Infinity);
      if(!(meters>=OPEN_START.shortestMeters&&meters<=Math.min(OPEN_START.dayMeters,today*0.8)))return [];
      // A village has a bus, parking and a name people know. With a railway station it is reached without a car.
      const byTrain=p.kind==='village'&&places.some(q=>q.kind==='station'&&distanceMeters(q.coordinate,p.coordinate)<=OPEN_START.stationMeters);
      const kind=(p.small?0.2:{village:0,station:0.05}[p.kind]??0.25)-(byTrain?0.15:0),off=(meters-OPEN_START.idealMeters)/OPEN_START.idealMeters;
      return [{p,node,meters,cost:(off>0?0.7*off:-0.2*off)+kind}];
    }).sort((a,b)=>a.cost-b.cost||a.p.id.localeCompare(b.p.id));
    const [best]=options;
    return best?{...publicStart(best.p,graph.nodes[best.node].coordinate),thereAndBackMeters:Math.round(best.meters/100)*100}:null;
  }

  const plain=request=>!request.understanding?.companions?.some(c=>['wheelchair','stroller'].includes(c));
  const guarded=async(work,signal)=>{
    const stop=AbortSignal.timeout(OPEN_START.budgetMs),bounded=signal?AbortSignal.any([signal,stop]):stop;
    // Optional. Without an answer the hike begins where the user's words lead.
    try{return await work(bounded);}catch(error){if(signal?.aborted)throw error;return null;}
  };
  const openLength=request=>request.preferences?.distanceOrigin!=='prompt'&&!(request.preferences?.targetDurationMinutes>0);
  return {
    // The start itself, when it is not the user's own choice.
    choose:(request,{signal}={})=>guarded(async bounded=>{
      if(!opensStart(request)||!plain(request)||request.understanding?.namedTrails?.length||
        explicitDeparture(request.prompt,request.locationName))return null;
      if(request.understanding?.mustVisitPlaces?.length) {
        const sight=openLength(request)?await sightOf(request):null;
        return sight?dayStart(request,sight,bounded):null;
      }
      return wantsForest(request)||wantsNature(request)?woodedStart(request,bounded,now()+OPEN_START.budgetMs*0.6):null;
    },signal),
    // A hint only, when the user's own start makes the day long.
    closer:(request,{signal}={})=>guarded(async bounded=>{
      if(opensStart(request)||request.intent.activityType!=='hiking'||request.intent.routeType!=='loop'||!plain(request)||!openLength(request))return null;
      const sight=await sightOf(request);
      return sight?dayStart(request,sight,bounded):null;
    },signal)
  };
}
