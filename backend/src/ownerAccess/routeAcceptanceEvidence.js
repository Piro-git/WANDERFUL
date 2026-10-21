import {validateWebResearchEnvelope} from '../dynamicResearch/webResearch.js';
import {PLANNING_TIME} from '../dynamicResearch/planningTime.js';
export function routeAcceptanceEvidence(payload,{intent,planElapsedMs,photoChecks=[]}={}){
 const route=payload?.route;let valid=false;
 try{validateWebResearchEnvelope(route.webResearch);valid=payload.schemaVersion===3&&payload.state==='routed'&&route.accepted===true&&route.geometryProvider==='graphhopper'&&route.plannerSource==='gemini_tools'&&route.qualityReview?.schemaVersion===1&&['complete','partial'].includes(route.qualityReview.decision)&&route.path?.points?.coordinates?.length>=2&&Number.isFinite(route.statistics?.distanceMeters)&&route.statistics.distanceMeters>0;}catch{}
 const photos=(route?.places??[]).filter(p=>p.photo&&typeof p.photo.url==='string'&&typeof p.photo.credit==='string'&&p.photo.credit&&typeof p.photo.licenseURL==='string'&&p.photo.licenseURL.startsWith('https://creativecommons.org/')&&p.photo.placeSourceURL);
 const hasLicensedPlacePhoto=photos.length>0;
 // Keep the historical receipt field for readers; it measures the acceptance
 // target and is NOT the iPhone URLSession transport deadline.
 const acceptance={sourceAndGeometryValidated:valid,hasLicensedPlacePhoto,licensedPlacePhotoCount:photos.length,placesWithoutPhoto:(route?.places??[]).filter(p=>!p.photo).length,remoteIntent:intent?.parserSource==='remoteAI',planWithinNativeDeadline:Number.isFinite(planElapsedMs)&&planElapsedMs>=0&&planElapsedMs<PLANNING_TIME.acceptanceTargetMs,photoReachabilityVerified:photoChecks.some(c=>c.status===200&&c.isImage===true&&photos.some(p=>p.photo.url===c.url))};
 return {acceptance,pass:valid&&hasLicensedPlacePhoto&&acceptance.remoteIntent&&acceptance.planWithinNativeDeadline&&acceptance.photoReachabilityVerified};
}

// Public image reachability only. Metadata identity/license was already validated
// by placeMedia; never send provider credentials or follow a redirect.
export async function checkAcceptancePhotos(payload,{fetchImpl=globalThis.fetch,signal,userAgent}={}) {
 const photos=(payload?.route?.places??[]).flatMap(p=>p.photo?[p.photo]:[]).slice(0,3);
 return Promise.all(photos.map(async photo=>{
  if(signal?.aborted)return {url:photo.url,status:null,isImage:false};
  let u;try{u=new URL(photo.url);}catch{return {url:null,status:null,isImage:false};}
  if(u.protocol!=='https:'||u.port||u.username||u.password||u.hash||!['upload.wikimedia.org','thumb.wikimedia.org'].includes(u.hostname)||!u.pathname.startsWith('/wikipedia/commons/'))return {url:u.href,status:null,isImage:false};
  try{
   const deadline=AbortSignal.timeout(PLANNING_TIME.photoVerificationMs);
   const response=await fetchImpl(u,{method:'HEAD',redirect:'error',signal:signal?AbortSignal.any([signal,deadline]):deadline,headers:{'User-Agent':userAgent??'Wanderful route acceptance'}});
   const result={url:u.href,status:response.status,isImage:/^image\/(jpeg|png|webp)(;|$)/.test(response.headers.get('content-type')??'')};
   await response.body?.cancel();return result;
  }catch{return {url:u.href,status:null,isImage:false};}
 }));
}
