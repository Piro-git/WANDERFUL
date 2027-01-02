import {randomUUID} from 'node:crypto';
import {AppAttestError,appAttestErrorResult} from '../appAttest/appAttestErrors.js';
import {providerFlagEnabled} from '../appAttest/routeSessionAuthorizer.js';
import {authorizeRouteRequest,createDefaultRouteAuthorizer} from '../routing/routeAuthorization.js';
import {routeError,routeErrorResult} from '../routing/routeErrors.js';
import {InMemoryRouteRateLimiter} from '../routing/routeRateLimiter.js';
import {PLAN_TALK_COST,validatePlanTalk} from './contract.js';
import {createTalker} from './talker.js';

const DEADLINE_MS=45000;

export function createPlanTalkEndpoint(options={}) {
  const env=options.env??process.env,fetchImpl=options.fetchImpl??globalThis.fetch,logger=options.logger??{info(){}},now=options.now??Date.now;
  // Talking has its own allowance: 40 answers in ten minutes.
  const limiter=options.talkLimiter??new InMemoryRouteRateLimiter({maxCost:120,windowMs:600000});
  let authorizer=options.authorizer,talk=options.talker;
  return async(body,context={})=>{
    const headerID=context.headers?.['x-trailmind-request-id'],startedAt=now();
    const requestId=typeof headerID==='string'&&/^[0-9a-f-]{36}$/i.test(headerID)?headerID.toLowerCase():randomUUID();
    let authorization,outcome,statusCode=500,turn;
    try {
      if(!providerFlagEnabled(env.ROUTE_PROVIDER_ENABLED))throw new AppAttestError('authorization_unavailable');
      const request=validatePlanTalk(body);
      turn=request.messages.length;
      authorizer??=createDefaultRouteAuthorizer(env,options);
      authorization=await authorizeRouteRequest(authorizer,{...context,requestId,cost:PLAN_TALK_COST});
      if(!limiter.consume({key:authorization.rateLimitKey,cost:PLAN_TALK_COST}).allowed)
        throw routeError('routing_rate_limited',{statusCode:429,message:'Too many messages. Please try again later.'});
      talk??=createTalker({env,fetchImpl,logger});
      const timeout=AbortSignal.timeout(DEADLINE_MS),signal=context.signal?AbortSignal.any([context.signal,timeout]):timeout;
      let result;
      try {result=await talk(request,{signal});}
      catch(error) {
        if(timeout.aborted&&!context.signal?.aborted)throw routeError('route_timed_out');
        throw error;
      }
      statusCode=200;outcome=result.action;
      return {statusCode,payload:{schemaVersion:1,...result}};
    } catch(error) {
      const result=error instanceof AppAttestError?appAttestErrorResult(error):routeErrorResult(error);
      statusCode=result.statusCode;outcome=result.payload.error.code;
      return result;
    } finally {
      try {await authorization?.release?.();} catch {}
      // Nothing of what was said is logged.
      try {logger.info({event:'plan_talk_completed',requestId,turn,outcome,statusCode,durationMs:Math.max(0,now()-startedAt)});} catch {}
    }
  };
}
