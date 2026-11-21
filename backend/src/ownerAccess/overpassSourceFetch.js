// Public OSM instances listed at https://wiki.openstreetmap.org/wiki/Overpass_API.
// One bounded switch for idempotent public reads; never a paid-provider retry.
import {fetchBoundedJson} from '../llmPlanning/adapters/providerHttp.js';
import {PLACE_LIMITS} from '../dynamicResearch/places.js';
export const OVERPASS_SOURCE_ENDPOINTS=Object.freeze([
  'https://overpass-api.de/api/interpreter',
  'https://overpass.private.coffee/api/interpreter'
]);
const TRANSIENT_CONNECTION_CODES=new Set(['ECONNRESET','ECONNREFUSED','EAI_AGAIN','ETIMEDOUT','UND_ERR_CONNECT_TIMEOUT','UND_ERR_HEADERS_TIMEOUT','UND_ERR_SOCKET']);
const unavailable=()=>{throw Error('owner_provider_unavailable');};
const timedOut=()=>Object.assign(new Error('overpass_read_timed_out'),{code:'timed_out'});
const aborted=()=>new DOMException('Overpass read cancelled','AbortError');
const discard=response=>{try{void response?.body?.cancel()?.catch(()=>{});}catch{}};
export function createOverpassSourceFetch({fetchImpl,primaryTimeoutMs=8000,totalTimeoutMs=30000,onPrivateHealth}) {
  if(typeof fetchImpl!=='function'||!Number.isInteger(primaryTimeoutMs)||primaryTimeoutMs<1||!Number.isInteger(totalTimeoutMs)||totalTimeoutMs<primaryTimeoutMs||totalTimeoutMs>30000)unavailable();
  let endpoint=OVERPASS_SOURCE_ENDPOINTS[0];
  return async(url,init={})=>{
    if(String(url)!==OVERPASS_SOURCE_ENDPOINTS[0]||init.method!=='POST'||typeof init.body!=='string')unavailable();
    const headers=new Headers(init.headers);
    if([...headers.keys()].some(k=>!['accept','content-type','user-agent'].includes(k)))unavailable();
    init.signal?.throwIfAborted();
    const total=new AbortController();let totalExpired=false,primaryExpired=false,lastController;
    const cancel=()=>total.abort();
    init.signal?.addEventListener('abort',cancel,{once:true});
    const totalTimer=setTimeout(()=>{totalExpired=true;total.abort();},totalTimeoutMs);
    const send=async selected=>{
      const child=lastController=new AbortController(),started=Date.now();let settled=false,phaseExpired=false,phaseTimer,rejectTotal;
      const forwardCaller=()=>child.abort();
      init.signal?.addEventListener('abort',forwardCaller,{once:true});
      child.signal.addEventListener('abort',()=>init.signal?.removeEventListener('abort',forwardCaller),{once:true});
      const report=detail=>{try{onPrivateHealth?.({event:'owner_source_health',endpoint:selected===OVERPASS_SOURCE_ENDPOINTS[0]?'primary':'replica',...detail,durationMs:Math.max(0,Date.now()-started)});}catch{}};
      const cancellation=new Promise((_,reject)=>{
        rejectTotal=()=>{child.abort();reject(init.signal?.aborted?aborted():timedOut());};
        total.signal.addEventListener('abort',rejectTotal,{once:true});
        if(total.signal.aborted)rejectTotal();
        if(selected===OVERPASS_SOURCE_ENDPOINTS[0])phaseTimer=setTimeout(()=>{primaryExpired=true;phaseExpired=true;child.abort();reject(timedOut());},primaryTimeoutMs);
      });
      const pending=Promise.resolve().then(()=>{child.signal.throwIfAborted();return fetchImpl(new URL(selected),{...init,headers,signal:child.signal,credentials:'omit',redirect:'error'});});
      // A transport that ignores abort cannot hold the caller or log late success.
      pending.then(response=>{if(settled)discard(response);},()=>{});
      try{
        const response=await Promise.race([pending,cancellation]);
        report(Number.isInteger(response?.status)&&response.status>=100&&response.status<=599?{httpStatus:response.status}:{outcome:'transport'});
        return response;
      }catch(error){
        child.abort();report({outcome:init.signal?.aborted?'aborted':phaseExpired||totalExpired?'timeout':'transport'});throw error;
      }finally{
        settled=true;clearTimeout(phaseTimer);total.signal.removeEventListener('abort',rejectTotal);
        // On success retain direct caller->body cancellation until the outer
        // bounded JSON reader finishes and aborts its signal.
      }
    };
    try{
      let response;
      // The switch is shared, but each read decides from the endpoint it actually
      // used: a concurrent read may have switched while this one waited on the primary.
      const used=endpoint;
      try{response=await send(used);}
      catch(error){
        if(used!==OVERPASS_SOURCE_ENDPOINTS[0]||total.signal.aborted||init.signal?.aborted||!(primaryExpired||TRANSIENT_CONNECTION_CODES.has(error?.cause?.code??error?.code)))throw error;
        endpoint=OVERPASS_SOURCE_ENDPOINTS[1];return await send(endpoint);
      }
      init.signal?.throwIfAborted();total.signal.throwIfAborted();
      if(used===OVERPASS_SOURCE_ENDPOINTS[0]&&[502,503,504].includes(response?.status)){
        lastController.abort();discard(response);endpoint=OVERPASS_SOURCE_ENDPOINTS[1];return await send(endpoint);
      }
      return response;
    }finally{clearTimeout(totalTimer);init.signal?.removeEventListener('abort',cancel);}
  };
}
// Fixed empty public query: no user location, prompt, URL parameter or credentials.
export const OVERPASS_HEALTH_QUERY='[out:json][timeout:5];node(0);out;';
export async function assertOverpassSourceReady({fetchImpl,signal,userAgent,now=Date.now,onPrivateHealth}) {
  let last,lastStarted;
  const observe=value=>{
    const safe=value.outcome==='aborted'&&!signal?.aborted?{...value,outcome:'timeout'}:value;
    last=safe;lastStarted=Date.now()-safe.durationMs;
    try{onPrivateHealth?.(safe);}catch{}
  };
  let payload;
  try{payload=await fetchBoundedJson({
    url:new URL(OVERPASS_SOURCE_ENDPOINTS[0]),fetchImpl:createOverpassSourceFetch({fetchImpl,primaryTimeoutMs:3000,totalTimeoutMs:10000,onPrivateHealth:observe}),signal,
    init:{method:'POST',headers:{Accept:'application/json','Content-Type':'application/x-www-form-urlencoded','User-Agent':userAgent},body:new URLSearchParams({data:OVERPASS_HEALTH_QUERY}).toString()},
    deadlineMs:10000,maximumAttempts:1,maximumResponseBytes:4096,maximumErrorResponseBytes:1024,
    setTimeoutImpl:setTimeout,clearTimeoutImpl:clearTimeout
  });}catch(error){
    if(last?.httpStatus&&(error?.code==='timed_out'||signal?.aborted))observe({event:'owner_source_health',endpoint:last.endpoint,outcome:error?.code==='timed_out'?'timeout':'aborted',durationMs:Math.max(0,Date.now()-lastStarted)});
    throw error;
  }
  const snapshot=Date.parse(payload?.osm3s?.timestamp_osm_base),observed=now();
  if(!Number.isFinite(snapshot)||snapshot>observed+300000||observed-snapshot>PLACE_LIMITS.maximumSnapshotAgeMs||payload?.remark||!Array.isArray(payload?.elements)||payload.elements.length!==0)unavailable();
  return true;
}
