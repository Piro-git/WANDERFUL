import {randomUUID} from 'node:crypto';
import {AppAttestError,appAttestErrorResult} from '../appAttest/appAttestErrors.js';
import {providerFlagEnabled} from '../appAttest/routeSessionAuthorizer.js';
import {createArchivedPlaceResolver} from '../dynamicResearch/archivedPlaces.js';
import {boundsFor} from '../dynamicResearch/localConditions.js';
import {geoapifyPlaceSource} from '../dynamicResearch/geoapifyPlaces.js';
import {distanceMeters,selfHostedPlaceSource} from '../dynamicResearch/places.js';
import {createPlaceSources} from '../dynamicResearch/placeSources.js';
import {createDayEndSearch,createStageTownLookup} from '../dynamicResearch/stageTowns.js';
import {authorizeRouteRequest,createDefaultRouteAuthorizer} from '../routing/routeAuthorization.js';
import {RouteError,routeError,routeErrorResult} from '../routing/routeErrors.js';
import {InMemoryRouteRateLimiter} from '../routing/routeRateLimiter.js';
import {EDIT_LIMITS,editCost,validateRouteEdit} from './contract.js';
import {createEditDescription} from './describe.js';
import {createRouteEditor,EditKept} from './routeEditor.js';
import {createWordReader} from './words.js';

const DEADLINE_MS=75000;

// Looks a named place up around the present route only.
function placeResolver({env,fetchImpl}) {
  const userAgent=env.DYNAMIC_RESEARCH_USER_AGENT;
  if(!userAgent)return undefined;
  const sources=createPlaceSources({fetchImpl,userAgent,selfHosted:selfHostedPlaceSource(env),geoapify:geoapifyPlaceSource(env)}),
    archived=createArchivedPlaceResolver({base:env.DYNAMIC_HIKING_PLACES_ARCHIVE,fetchImpl});
  return async({name,locale,profile},{signal})=>{
    const [west,south,east,north]=boundsFor(profile.points,0),anchor={latitude:(south+north)/2,longitude:(west+east)/2};
    const radiusMeters=Math.round(Math.min(20000,distanceMeters(anchor,{latitude:north,longitude:east})+EDIT_LIMITS.placeRadiusMeters/2));
    return sources.resolve({anchor,radiusMeters,name,language:locale},{signal,archivedPlaces:archived,hiking:true});
  };
}

export function createRouteEditEndpoint(options={}) {
  const env=options.env??process.env,fetchImpl=options.fetchImpl??globalThis.fetch,logger=options.logger??{info(){}},now=options.now??Date.now;
  // Changing a route has its own allowance, apart from the one for new plans.
  const limiter=options.editLimiter??new InMemoryRouteRateLimiter({maxCost:120,windowMs:600000});
  let authorizer=options.authorizer,edit=options.routeEditor,describe=options.editDescription;
  return async(body,context={})=>{
    const headerID=context.headers?.['x-trailmind-request-id'],startedAt=now();
    const requestId=typeof headerID==='string'&&/^[0-9a-f-]{36}$/i.test(headerID)?headerID.toLowerCase():randomUUID();
    let authorization,kind,outcome,statusCode=500;
    try {
      if(!providerFlagEnabled(env.ROUTE_PROVIDER_ENABLED))throw new AppAttestError('authorization_unavailable');
      const request=validateRouteEdit(body),cost=editCost(request.edit.kind);
      kind=request.edit.kind;
      authorizer??=createDefaultRouteAuthorizer(env,options);
      authorization=await authorizeRouteRequest(authorizer,{...context,requestId,cost});
      if(!limiter.consume({key:authorization.rateLimitKey,cost}).allowed)
        throw routeError('routing_rate_limited',{statusCode:429,message:'Too many route changes. Please try again later.'});
      edit??=createRouteEditor({env,provider:options.provider,fetchImpl,
        words:createWordReader({env,fetchImpl,logger}),resolvePlace:placeResolver({env,fetchImpl}),
        ...(env.DYNAMIC_RESEARCH_USER_AGENT?{stageTowns:createStageTownLookup({fetchImpl,userAgent:env.DYNAMIC_RESEARCH_USER_AGENT}),
          findDayEnds:createDayEndSearch({fetchImpl,userAgent:env.DYNAMIC_RESEARCH_USER_AGENT})}:{})});
      describe??=createEditDescription({env,fetchImpl});
      const timeout=AbortSignal.timeout(DEADLINE_MS),signal=context.signal?AbortSignal.any([context.signal,timeout]):timeout;
      let result;
      try {result=await edit(request,{signal});}
      catch(error) {
        if(timeout.aborted&&!context.signal?.aborted)throw routeError('route_timed_out');
        throw error;
      }
      const {surroundings,...route}=result,told=await describe(request,result,{signal}).catch(error=>{if(signal.aborted)throw routeError('request_cancelled');return {};});
      statusCode=200;outcome='edited';
      return {statusCode,payload:{schemaVersion:1,state:'edited',...route,...told}};
    } catch(error) {
      if(error instanceof EditKept) {
        statusCode=200;outcome=error.reason;
        return {statusCode,payload:{schemaVersion:1,state:'kept',reason:error.reason,...(error.detail?{detail:error.detail}:{})}};
      }
      const result=error instanceof AppAttestError?appAttestErrorResult(error):routeErrorResult(error);
      statusCode=result.statusCode;outcome=result.payload.error.code;
      return result;
    } finally {
      try {await authorization?.release?.();} catch {}
      // Neither the sentence nor a place or coordinate is logged.
      try {logger.info({event:'route_edit_completed',requestId,kind,outcome,statusCode,durationMs:Math.max(0,now()-startedAt)});} catch {}
    }
  };
}
