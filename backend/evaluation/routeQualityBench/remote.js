import {randomUUID} from 'node:crypto';
import {readFileSync} from 'node:fs';

// The bench against a deployed backend through its personal test lane: the same
// bearer token and endpoints the owner's personal iPhone build uses. Provider keys
// stay on the server. The token is read from the local, gitignored
// PersonalTest.xcconfig and is never printed, logged or written anywhere.
const TOKEN_PATTERN=/^[A-Za-z0-9_-]{43}$/;

export function personalTestAccess(path) {
  const values={};
  for(const raw of readFileSync(path,'utf8').split('\n')) {
    const line=raw.trim();
    if(!line||line.startsWith('//'))continue;
    const match=/^([A-Z0-9_]+)\s*=\s*(.*)$/.exec(line);
    // xcconfig writes "https:/$()/host" so "//" is not read as a comment.
    if(match)values[match[1]]=match[2].replace(/\$\(\)/g,'').trim();
  }
  let origin;
  try{const url=new URL(values.WANDERFUL_PERSONAL_TEST_BACKEND_URL??'');if(url.protocol!=='https:'||url.username||url.password)throw 0;origin=url.origin;}
  catch{throw new TypeError('personal_test_backend_url_invalid');}
  const token=values.WANDERFUL_PERSONAL_TEST_TOKEN??'';
  if(!TOKEN_PATTERN.test(token))throw new TypeError('personal_test_token_invalid');
  return {origin,token};
}

async function post(access,path,body,{signal,fetchImpl}) {
  const response=await fetchImpl(new URL(path,access.origin),{method:'POST',redirect:'error',signal,
    headers:{'content-type':'application/json',accept:'application/json',authorization:`TrailMindRouteSession ${access.token}`,'x-trailmind-request-id':randomUUID()},
    body:JSON.stringify(body)});
  let payload=null;
  try{payload=await response.json();}catch{/* non-JSON errors keep the status code only */}
  if(!response.ok) {
    const code=typeof payload?.error?.code==='string'?payload.error.code:`http_${response.status}`;
    throw Object.assign(new Error(code),{code});
  }
  return payload;
}

export function remoteBenchClients(access,{fetchImpl=globalThis.fetch,intentTimeoutMs=30000}={}) {
  return {
    parseIntent:async input=>{
      const controller=new AbortController(),timer=setTimeout(()=>controller.abort(),intentTimeoutMs);
      try{return await post(access,'/api/parse-intent',input,{signal:controller.signal,fetchImpl});}finally{clearTimeout(timer);}
    },
    plan:async(request,{signal})=>{
      const payload=await post(access,'/api/llm-plan-route',request,{signal,fetchImpl});
      if(payload?.schemaVersion!==3||payload.state!=='routed'||!payload.route)throw Object.assign(new Error('invalid_response'),{code:'invalid_response'});
      return payload.route;
    }
  };
}
