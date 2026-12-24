#!/usr/bin/env node
// Builds backend/src/dynamicResearch/knownHighlightsData.js: mapped natural
// sights, viewpoints and castles worldwide with the number of Wikipedia
// languages that describe them. Run it by hand every few months:
//
//   node backend/scripts/build-known-highlights.js /path/to/private-cache
//
// Sources: OpenStreetMap (ODbL) through the public QLever endpoint, Wikidata
// (CC0) through its query service. No key is needed. Finished steps are kept in
// the cache directory (about 60 MB), so an interrupted run can continue. Both
// services limit query time; the script waits as long as they ask for.
// The index only proposes places. The planner reads each proposal again from
// OpenStreetMap before it can become a stop.
import {existsSync,mkdirSync,readFileSync,writeFileSync} from 'node:fs';
import {join} from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';

const QLEVER='https://qlever.dev/api/osm-planet',WDQS='https://query.wikidata.org/sparql';
const AGENT='hiking-place-research/1.0';
export const MINIMUM_LANGUAGES=3;
// Wikipedias written largely by bots describe almost every mapped hill.
const BOT_WIKIS=['ceb','sv','war','arz','azb','ce','tt','zh-min-nan','vo','min'];
const TAGS={natural:['peak','volcano','hill','cave_entrance','cliff','rock','stone','bare_rock','arch','gorge','geyser','hot_spring'],
  waterway:['waterfall'],tourism:['viewpoint','attraction'],historic:['castle','ruins'],man_made:['tower']};
const NATURAL=new Set([...TAGS.natural,'waterfall']);
export const KIND_CODES={peak:'p',volcano:'v',hill:'h',cave_entrance:'c',cliff:'f',rock:'r',stone:'r',bare_rock:'r',arch:'a',gorge:'g',
  geyser:'y',hot_spring:'y',waterfall:'w',viewpoint:'o',attraction:'s',castle:'b',ruins:'b',tower:'t'};
// Subclass trees that decide whether a linked item is the mapped feature itself
// and not a town, a species or a person that shares the tag.
const TREES={landform:'Q271669',naturalObject:'Q35145263',mountain:'Q8502',rock:'Q736917',waterfall:'Q34038',cave:'Q35509',spring:'Q124714',geyser:'Q83471',
  canyon:'Q150784',viewpoint:'Q6017969',fort:'Q57821',castle:'Q23413',ruins:'Q109607',palace:'Q16560',tower:'Q1440300',
  settlement:'Q486972',administrative:'Q56061',protected:'Q473972',lake:'Q23397',watercourse:'Q355304',valley:'Q39816',island:'Q23442',range:'Q46831'};

const pause=ms=>new Promise(resolve=>setTimeout(resolve,ms));
async function post(url,{body,type,accept}) {
  for(let attempt=0;attempt<8;attempt++) {
    const response=await fetch(url,{method:'POST',redirect:'error',signal:AbortSignal.timeout(180000),
      headers:{Accept:accept,'Content-Type':type,'User-Agent':AGENT},body}).catch(error=>({ok:false,status:error.name,text:async()=>''}));
    const text=await response.text();
    if(response.ok){await pause(1500);return text;}
    const seconds=response.status===429?Number(response.headers.get('retry-after'))||Number(/retry in (\d+)\s*s/.exec(text)?.[1])||65:10*(attempt+1);
    console.log(`  ${new URL(url).host} ${response.status}, waiting ${seconds} s`);
    await pause((seconds+2)*1000);
  }
  throw new Error('source_unavailable');
}
const wikidata=async query=>JSON.parse(await post(WDQS,{body:new URLSearchParams({query}),type:'application/x-www-form-urlencoded',accept:'application/sparql-results+json'})).results.bindings;
const qid=value=>/entity\/(Q[1-9]\d*)$/.exec(value??'')?.[1]??null;

async function osmElements() {
  const rows=[];
  for(const [key,values] of Object.entries(TAGS))for(const type of ['node','way','relation']) {
    const text=await post(QLEVER,{accept:'text/tab-separated-values',type:'application/sparql-query',body:`
      PREFIX osmkey: <https://www.openstreetmap.org/wiki/Key:> PREFIX rk: <https://osm2rdf.cs.uni-freiburg.de/rdf/key#>
      PREFIX osm2rdf: <https://osm2rdf.cs.uni-freiburg.de/rdf#> PREFIX geo: <http://www.opengis.net/ont/geosparql#>
      PREFIX geof: <http://www.opengis.net/def/function/geosparql/>
      SELECT ?s ?v ?q ?p ?a ?n WHERE { ?s osmkey:${key} ?v . VALUES ?v { ${values.map(v=>`"${v}"`).join(' ')} }
        ?s a <https://www.openstreetmap.org/${type}> ; rk:wikidata ?q ; osmkey:name ?n ; geo:hasGeometry/geo:asWKT ?w .
        ${key==='man_made'?'?s <https://www.openstreetmap.org/wiki/Key:tower:type> "observation" .':''}
        OPTIONAL { ?s osm2rdf:area ?a } BIND(${type==='node'?'?w':'geof:centroid(?w)'} AS ?p) }`});
    let count=0;
    for(const line of text.split('\n').slice(1)) {
      const [s,v,q,p,a,n]=line.split('\t');
      const id=/org\/(node|way|relation)\/(\d+)>$/.exec(s),item=/entity\/(Q[1-9]\d*)>$/.exec(q??''),point=/POINT\(([-\d.]+) ([-\d.]+)\)/.exec(p??'');
      if(!id||!item||!point||!n)continue;
      rows.push({type:id[1],id:Number(id[2]),kind:v.replaceAll('"',''),item:item[1],longitude:Number(point[1]),latitude:Number(point[2]),
        ...(a?{area:Number(a)}:{}),name:n.replace(/^"|"(?:@[\w-]+)?$/g,'')});count++;
    }
    console.log(`  ${key} ${type}: ${count}`);
  }
  return rows;
}
async function batches(items,size,query,read) {
  const rows=[];
  for(let i=0;i<items.length;i+=size) {
    rows.push(...(await wikidata(query(items.slice(i,i+size).map(q=>'wd:'+q).join(' ')))).map(read));
    if(i/size%10===0)console.log(`  ${Math.min(items.length,i+size)} of ${items.length}`);
  }
  return rows;
}
const steps={
  elements:osmElements,
  linked:read=>batches([...new Set(read('elements').map(e=>e.item))],4000,
    values=>`SELECT ?item WHERE { VALUES ?item { ${values} } ?item wikibase:sitelinks ?n FILTER(?n>=${MINIMUM_LANGUAGES}) }`,r=>qid(r.item.value)),
  languages:read=>batches(read('linked'),1500,values=>`SELECT ?item (COUNT(?site) AS ?n) WHERE { VALUES ?item { ${values} }
    ?article schema:about ?item ; schema:isPartOf ?site . FILTER(CONTAINS(STR(?site),".wikipedia."))
    FILTER(?site NOT IN (${BOT_WIKIS.map(w=>`<https://${w}.wikipedia.org/>`).join(',')})) } GROUP BY ?item`,r=>[qid(r.item.value),Number(r.n.value)]),
  items:read=>batches(read('languages').filter(([,n])=>n>=MINIMUM_LANGUAGES).map(([q])=>q),3000,values=>`SELECT ?item
    (GROUP_CONCAT(DISTINCT STRAFTER(STR(?type),"entity/");separator=" ") AS ?types) (SAMPLE(?point) AS ?at) WHERE { VALUES ?item { ${values} }
    OPTIONAL { ?item wdt:P31 ?type } OPTIONAL { ?item wdt:P625 ?point } } GROUP BY ?item`,r=>{
      const point=/Point\(([-\d.eE]+) ([-\d.eE]+)\)/.exec(r.at?.value??'');
      return [qid(r.item.value),(r.types?.value??'').split(' ').filter(Boolean),...(point?[Number(point[2]),Number(point[1])]:[])];}),
  trees:async()=>{
    const result={};
    for(const [name,root] of Object.entries(TREES))result[name]=(await wikidata(`SELECT ?c WHERE { ?c wdt:P279* wd:${root} }`)).map(r=>qid(r.c.value)).filter(Boolean);
    return result;
  }
};

const kilometres=(a,b)=>{
  const rad=Math.PI/180,x=Math.sin((b.latitude-a.latitude)*rad/2)**2+Math.cos(a.latitude*rad)*Math.cos(b.latitude*rad)*Math.sin((b.longitude-a.longitude)*rad/2)**2;
  return 12742*Math.asin(Math.min(1,Math.sqrt(x)));
};
// Pure selection, so its rules can be tested without the sources.
export function selectHighlights({elements,languages,items,trees}) {
  const known=new Map(languages),item=new Map(items.map(([q,types,latitude,longitude])=>[q,{types,at:latitude===undefined?null:{latitude,longitude}}]));
  const union=(...names)=>new Set(names.flatMap(name=>trees[name]??[]));
  const mountain=union('mountain'),scenic=union('landform','naturalObject','rock','waterfall','cave','spring','geyser','viewpoint');
  // Areas and lines are no destination of their own, although the class tree counts them as landforms.
  for(const type of union('lake','watercourse','valley','island','range'))if(!mountain.has(type))scenic.delete(type);
  for(const type of [...mountain,...union('canyon'),'Q207326','Q618123','Q581776','Q193475'])scenic.add(type); // summit, geographical feature, boulder, menhir
  const palace=union('palace'),fortified=new Set([...union('fort','castle','ruins'),'Q751876'].filter(type=>!palace.has(type)));
  const tower=new Set([...union('tower'),'Q12518','Q39715','Q44844','Q107393743','Q947103']);
  const place=union('settlement','administrative','protected');
  const fits=(kind,types)=>{
    const any=set=>types.some(type=>set.has(type));
    if(NATURAL.has(kind))return any(scenic)||any(fortified);
    if(kind==='viewpoint')return any(scenic)||any(fortified)||any(tower);
    if(kind==='attraction')return any(scenic)&&!any(place);
    if(kind==='tower')return any(tower);
    return any(fortified)&&!any(union('settlement'));
  };
  const best=new Map();
  for(const e of elements) {
    const count=known.get(e.item),entity=item.get(e.item),name=e.name.trim();
    if(!(count>=MINIMUM_LANGUAGES)||!entity||!KIND_CODES[e.kind]||!name||name.length>120||/[\u0000-\u001f\u007f<>`\\]|\$\{/.test(name))continue;
    // A tag that points to something kilometres away describes another thing. A
    // very large area has no useful centre.
    if(entity.at&&kilometres(entity.at,e)>3||e.area>90000||!fits(e.kind,entity.types))continue;
    const order=(NATURAL.has(e.kind)?0:e.kind==='viewpoint'?2:4)+(e.type==='node'?0:1)+(entity.at?Math.min(0.9,kilometres(entity.at,e)/4):0);
    const other=best.get(e.item);
    if(!other||order<other.order||order===other.order&&e.id<other.e.id)best.set(e.item,{e,order,count,name});
  }
  return [...best.values()].map(({e,count,name})=>({id:`${e.type[0]}${e.id}`,kind:KIND_CODES[e.kind],latitude:e.latitude,longitude:e.longitude,languages:count,item:e.item,name}))
    .sort((a,b)=>Math.floor(a.latitude)-Math.floor(b.latitude)||a.longitude-b.longitude||a.id.localeCompare(b.id));
}
export function renderHighlights(list,date) {
  const lines=list.map(p=>[p.id,p.kind,p.latitude.toFixed(4),p.longitude.toFixed(4),p.languages,p.item,p.name].join('|'));
  return `// Generated by backend/scripts/build-known-highlights.js on ${date}. Do not edit by hand.
// ${list.length} places. Positions, names and kinds © OpenStreetMap contributors, ODbL 1.0
// (https://www.openstreetmap.org/copyright). Links and language counts from Wikidata, CC0.
// OSM type and id | kind | latitude | longitude | Wikipedia languages | Wikidata item | name
export default \`
${lines.join('\n')}
\`;
`;
}

if(process.argv[1]&&import.meta.url===pathToFileURL(process.argv[1]).href) {
  const cache=process.argv[2];
  if(!cache){console.error('Usage: node backend/scripts/build-known-highlights.js /path/to/private-cache');process.exit(2);}
  mkdirSync(cache,{recursive:true});
  const file=name=>join(cache,`${name}.json`),read=name=>JSON.parse(readFileSync(file(name),'utf8'));
  for(const [name,run] of Object.entries(steps))if(!existsSync(file(name))) {
    console.log(name);
    const result=await run(read);
    if(!(Array.isArray(result)?result.length:Object.values(result).every(list=>list.length)))throw new Error(`empty_step_${name}`);
    writeFileSync(file(name),JSON.stringify(result));
  }
  const list=selectHighlights({elements:read('elements'),languages:read('languages'),items:read('items'),trees:read('trees')});
  // A broken source must not replace the index with a fragment.
  if(list.length<20000)throw new Error(`unexpected_highlight_count_${list.length}`);
  const target=fileURLToPath(new URL('../src/dynamicResearch/knownHighlightsData.js',import.meta.url));
  writeFileSync(target,renderHighlights(list,new Date().toISOString().slice(0,10)));
  console.log(`${list.length} places written`);
}
