import {randomUUID} from 'node:crypto';
import {AppAttestError,appAttestErrorResult} from '../appAttest/appAttestErrors.js';
import {providerFlagEnabled} from '../appAttest/routeSessionAuthorizer.js';
import {authorizeRouteRequest,createDefaultRouteAuthorizer} from '../routing/routeAuthorization.js';
import {routeError,routeErrorResult} from '../routing/routeErrors.js';
import {InMemoryRouteRateLimiter} from '../routing/routeRateLimiter.js';
import {PLAN_TALK_COST,validatePlanTalk} from './contract.js';
import {createTalker} from './talker.js';

const DEADLINE_MS=45000,DAY_MS=86400000,PER_PHONE=60;
// Talking has a day's allowance of its own, so it never uses up the plans. Nothing set means nobody
// decided to pay for it, and 0 turns talking off.
export function talkLimits(env) {
  const set=env.PLAN_TALK_ANSWERS_PER_DAY??'',answers=/^\d{1,5}$/.test(set)?Number(set):0;
  return answers?{allowance:'talk',installationMaximumCost:Math.min(answers,PER_PHONE)*PLAN_TALK_COST,installationWindowMs:DAY_MS,globalMaximumCost:answers*PLAN_TALK_COST,globalWindowMs:DAY_MS}:null;
}
// The app then says that talking is over for now and that planning still works.
const RESTING={statusCode:503,payload:{error:{code:'talk_resting',message:'Buddy is not available for a talk right now.'}}};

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
      if(!authorizer) {
        const limits=talkLimits(env);
        if(options.appAttestRepository&&!limits){statusCode=503;outcome='talk_resting';return RESTING;}
        authorizer=createDefaultRouteAuthorizer(env,{...options,limits});
      }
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
      // A short wait is a busy minute, a long one means the day is used up.
      const isOver=error instanceof AppAttestError&&error.code==='app_attest_rate_limited'&&error.retryAfterSeconds>600;
      statusCode=isOver?503:result.statusCode;outcome=isOver?'talk_resting':result.payload.error.code;
      return isOver?RESTING:result;
    } finally {
      try {await authorization?.release?.();} catch {}
      // Nothing of what was said is logged.
      try {logger.info({event:'plan_talk_completed',requestId,turn,outcome,statusCode,durationMs:Math.max(0,now()-startedAt)});} catch {}
    }
  };
}
