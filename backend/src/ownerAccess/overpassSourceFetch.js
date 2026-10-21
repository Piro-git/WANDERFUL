// Public OSM instances listed at https://wiki.openstreetmap.org/wiki/Overpass_API.
// One request-local switch on an explicit gateway/service failure. No timer,
// same-endpoint retry, arbitrary mirror, credentials or paid-provider fallback.
import {fetchBoundedJson} from '../llmPlanning/adapters/providerHttp.js';
import {PLACE_LIMITS} from '../dynamicResearch/places.js';
export const OVERPASS_SOURCE_ENDPOINTS=Object.freeze([
  'https://overpass-api.de/api/interpreter',
  'https://overpass.private.coffee/api/interpreter'
]);
const unavailable=()=>{throw Error('owner_provider_unavailable');};
export function createOverpassSourceFetch({fetchImpl}) {
  let endpoint=OVERPASS_SOURCE_ENDPOINTS[0];
  return async(url,init={})=>{
    if(String(url)!==OVERPASS_SOURCE_ENDPOINTS[0]||init.method!=='POST'||typeof init.body!=='string')unavailable();
    const headers=new Headers(init.headers);
    if([...headers.keys()].some(k=>!['accept','content-type','user-agent'].includes(k)))unavailable();
    const send=()=>{
      init.signal?.throwIfAborted();
      return fetchImpl(new URL(endpoint),{...init,headers,credentials:'omit',redirect:'error'});
    };
    const response=await send();
    if(endpoint===OVERPASS_SOURCE_ENDPOINTS[0]&&[502,503,504].includes(response?.status)) {
      try{void response.body?.cancel()?.catch(()=>{});}catch{}
      init.signal?.throwIfAborted();
      endpoint=OVERPASS_SOURCE_ENDPOINTS[1];
      return send();
    }
    return response;
  };
}
// Fixed empty public query: no user location, prompt, URL parameter or credentials.
// This is only the existing campaign readyz gate, before any Native paid request.
export const OVERPASS_HEALTH_QUERY='[out:json][timeout:5];node(0);out;';
export async function assertOverpassSourceReady({fetchImpl,signal,userAgent,now=Date.now}) {
  const payload=await fetchBoundedJson({
    url:new URL(OVERPASS_SOURCE_ENDPOINTS[0]),fetchImpl:createOverpassSourceFetch({fetchImpl}),signal,
    init:{method:'POST',headers:{Accept:'application/json','Content-Type':'application/x-www-form-urlencoded','User-Agent':userAgent},body:new URLSearchParams({data:OVERPASS_HEALTH_QUERY}).toString()},
    deadlineMs:10000,maximumAttempts:1,maximumResponseBytes:4096,maximumErrorResponseBytes:1024,
    setTimeoutImpl:setTimeout,clearTimeoutImpl:clearTimeout
  });
  const snapshot=Date.parse(payload?.osm3s?.timestamp_osm_base),observed=now();
  if(!Number.isFinite(snapshot)||snapshot>observed+300000||observed-snapshot>PLACE_LIMITS.maximumSnapshotAgeMs||payload?.remark||!Array.isArray(payload?.elements)||payload.elements.length!==0)unavailable();
  return true;
}
