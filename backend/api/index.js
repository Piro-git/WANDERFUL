import pg from "pg";
import {createVercelPrivateOwnerHandler,isPrivateOwnerPath} from '../src/ownerAccess/vercelOwnerRuntime.js';
import { accountLaneEnabled, createVercelAccountHandler, isAccountPath } from "../src/accounts/vercelAccountRuntime.js";
import { prepareVercelDatabaseCA, requireVerifiedDatabaseTLS } from "../src/operations/vercelDatabaseCA.js";
import { createIntentRequestHandler } from "../src/server.js";
import { createOperationalLogger } from "../src/operations/operationalEvents.js";
import { createPersonalTestHandler, personalTestEnabled } from "../src/personalTest/personalTestService.js";
import { createAppAttestRuntime } from "../src/appAttest/appAttestRuntime.js";
import { PostgresAppAttestRepository } from "../src/appAttest/postgresAppAttestRepository.js";
import {
  evaluateProductionConfiguration,
  httpServerConfiguration
} from "../src/operations/productionConfiguration.js";
import {
  createOperationalState,
  createRuntimePools,
  probeRequiredPools
} from "../src/operations/serviceLifecycle.js";

// Vercel invokes this module directly rather than the standalone service
// lifecycle. Keep the production admission gate at this edge so a partially
// configured deployment cannot accidentally accept protected requests.
export function createVercelHandler(options = {}) {
  const env = options.env ?? process.env;
  const productionConfiguration = evaluateProductionConfiguration(env);
  const operationalState = createOperationalState();
  const logger = options.logger ?? createOperationalLogger();
  let runtime;
  let admission;

  async function admit() {
    if (productionConfiguration.decision !== "ready") return false;
    // Vercel can run concurrent requests in one instance. Share an in-flight
    // probe, but never cache a successful result across subsequent requests.
    if (admission) return admission;
    admission = (async () => {
      try {
        if (!runtime) {
          requireVerifiedDatabaseTLS(env);
          prepareVercelDatabaseCA(env);
          const owned = [];
          try {
            const pools = createRuntimePools(env, options.PoolClass ?? pg.Pool, owned,
              () => operationalState.setDependencyReady(false));
            const appAttestRepository = new PostgresAppAttestRepository({ pool: pools.appSecurity });
            const appAttestRuntime = createAppAttestRuntime({ env, appAttestRepository });
            if (!appAttestRuntime.verifier || appAttestRuntime.repository?.isDurable !== true) {
              throw new Error("production_runtime_unavailable");
            }
            const handler = (options.createApplicationHandler ?? createIntentRequestHandler)({
              env, operationalState, appAttestRuntime, appAttestRepository, logger,
              // The connection comes from Vercel's proxy. Vercel sets this header itself.
              edgeIdentityResolver: (request) => {
                const address = request.headers["x-real-ip"];
                return typeof address === "string" && address !== "" ? address : undefined;
              },
              // Accounts are served by their own lane and database role below. The
              // app-security role has no access to account tables.
              appleAccountRuntime: {},
              postgresPool: pools.outdoorEvidence,
              outdoorResearchPool: pools.outdoorResearch,
              outdoorResearchCancellationPool: pools.outdoorResearchCancellation
            });
            runtime = { pools, handler };
          } catch (error) {
            await Promise.allSettled(owned.map((pool) => pool.end()));
            throw error;
          }
        }
        await probeRequiredPools(runtime.pools.required,
          httpServerConfiguration(env).headersTimeoutMs, options);
        operationalState.setDependencyReady(true);
        operationalState.markStarted();
        return true;
      } catch {
        operationalState.setDependencyReady(false);
        return false;
      }
    })();
    try {
      return await admission;
    } finally {
      admission = undefined;
    }
  }

  return async function vercelHandler(request, response) {
    // Health probes may add query parameters. Match only the path without
    // decoding or rewriting the URL passed to the protected application.
    const healthPath = typeof request.url === "string" ? request.url.split("?", 1)[0] : undefined;
    if (request.method === "GET" && isLivenessPath(healthPath)) {
      return sendJson(response, 200, { status: "live" });
    }
    const admitted = await admit();
    if (request.method === "GET" && isReadinessPath(healthPath)) {
      const ready = admitted && operationalState.isReady();
      return sendJson(response, ready ? 200 : 503, {
        status: ready ? "ready" : "not_ready"
      });
    }
    if (!admitted || !operationalState.isAccepting()) {
      return sendJson(response, 503, {
        error: {
          code: "service_unavailable",
          message: "The service is temporarily unavailable."
        }
      });
    }
    return runtime.handler(request, response);
  };
}

export function createVercelEntrypoint(options={}){
  const env=options.env??process.env;
  const planningHandler=createPlanningEntrypoint(options);
  if(!accountLaneEnabled(env)||env.OWNER_ACCESS_CAMPAIGN_ENABLED==='true')return planningHandler;
  const accountHandler=createVercelAccountHandler({...options,env,logger:options.accountLogger});
  return (request,response)=>isAccountPath(request.url)
    ?accountHandler(request,response):planningHandler(request,response);
}

function createPlanningEntrypoint(options){
  // Personal iPhone test lane replaces the public App Attest/database runtime
  // entirely while enabled. It never falls through to another authenticator.
  if(personalTestEnabled(options.env??process.env)){
    const personalHandler=createPersonalTestHandler({env:options.env??process.env});
    return (request,response)=>{
      const path=typeof request.url==="string"?request.url.split("?",1)[0]:undefined;
      if(request.method==="GET"&&isLivenessPath(path))return sendJson(response,200,{status:"live"});
      return personalHandler(request,response);
    };
  }
  const publicHandler=createVercelHandler(options);
  const ownerHandler=createVercelPrivateOwnerHandler(options);
  const campaignEnabled=(options.env??process.env).OWNER_ACCESS_CAMPAIGN_ENABLED==='true';
  return (request,response)=>{
    if(isPrivateOwnerPath(request.url))return ownerHandler(request,response);
    if(campaignEnabled)return sendJson(response,404,{error:{code:'not_found',message:'Not found.'}});
    return publicHandler(request,response);
  };
}

export default createVercelEntrypoint();

function isLivenessPath(url) {
  return url === "/healthz" || url === "/health/live";
}

function isReadinessPath(url) {
  return url === "/readyz" || url === "/health/ready";
}

function sendJson(response, statusCode, payload) {
  const serialized = JSON.stringify(payload);
  response.writeHead(statusCode, {
    "Cache-Control": "no-store",
    "Content-Type": "application/json; charset=utf-8",
    "Content-Length": Buffer.byteLength(serialized, "utf8"),
    "X-Content-Type-Options": "nosniff"
  });
  response.end(serialized);
}
