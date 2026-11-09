// Closed lexical observations only: no URL, hostname, text, hash or inferred cause.
// This module never fetches or resolves a URL. A public-looking URL is not proof
// of reachability, content support or the destination behind a redirect.
function diagnosticURLContext(urls) {
 if(!Array.isArray(urls)||urls.length<1||urls.length>3||new Set(urls).size!==urls.length)return null;
 const rows=[];
 for(const value of urls){
  if(typeof value!=='string'||value.length>4096)return null;
  let u;try{u=new URL(value);}catch{return null;}
  if(u.href!==value||u.protocol!=='https:'||u.username||u.password||u.port||!u.hostname.includes('.')||/^\d+(?:\.\d+){3}$/.test(u.hostname)||u.hostname.startsWith('[')||/(?:^|\.)(?:localhost|local|internal|invalid|test)$/.test(u.hostname))return null;
  rows.push({value,groundingRedirect:u.hostname==='vertexaisearch.cloud.google.com'&&u.pathname.startsWith('/grounding-api-redirect/')&&u.pathname.length>'/grounding-api-redirect/'.length,query:!!u.search,fragment:!!u.hash,long:value.length>2048});
 }
 return rows;
}
export function summarizeDiagnosticURLs(urls){
 const rows=diagnosticURLContext(urls);if(!rows)return {state:'unknown'};
 const groundingRedirectCount=rows.filter(r=>r.groundingRedirect).length;
 return Object.freeze({state:'classified',count:rows.length,groundingRedirectCount,otherHTTPSCount:rows.length-groundingRedirectCount,withQueryCount:rows.filter(r=>r.query).length,withFragmentCount:rows.filter(r=>r.fragment).length,over2048CharactersCount:rows.filter(r=>r.long).length});
}
export function requestedURLLiteralEvidence(message,urls){
 const rows=diagnosticURLContext(urls);if(!rows)return {};
 const comparable=typeof message==='string'&&message.length<=8192;
 // Exact substring observations, NOT attribution of an error to a URL. The
 // provider may quote a URL in unrelated prose; no surrounding prose is retained.
 const matched=comparable?rows.filter(r=>message.includes(r.value)):[];
 return {diagnosticProviderRequestURLCount:rows.length,diagnosticProviderURLMatchState:comparable?'compared':'unknown',...(comparable?{diagnosticProviderRequestURLLiteralMatchCount:matched.length,diagnosticProviderGroundingRedirectLiteralMatchCount:matched.filter(r=>r.groundingRedirect).length}:{})};
}

export const validDiagnosticURLContext=urls=>diagnosticURLContext(urls)!==null;
