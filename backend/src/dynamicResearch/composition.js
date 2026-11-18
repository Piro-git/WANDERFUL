import {createStagedGenerateContentWebResearch} from './stagedGenerateContentWebResearch.js';
import {createGenericConditionLookup,createGeminiConditionExtraction} from './genericConditions.js';
import {createSourceDocumentLookup} from './sourceDocuments.js';
import {createGeminiQualityReview} from './quality.js';
import {createGeminiGuideNarrator} from './guideStory.js';
import {createAccessLookup,createNearbyAccessLookup} from './access.js';
import {createConditionLookup} from './conditionSources.js';
import {createGeminiWebResearch} from './webResearch.js';
import {createPlaceSources} from './placeSources.js';
import {selfHostedPlaceSource} from './places.js';
import {geoapifyPlaceSource} from './geoapifyPlaces.js';
import {unknownAccess} from './access.js';
import {createLinkedPlaceReader} from './placeMedia.js';
import {createGeminiResearchInteraction} from './gemini.js';
import {createDynamicItineraryRouter} from './routing.js';
import {createDynamicCircuitRouter} from './circuitRouting.js';
import {selectedPlanningConfiguration} from '../llmPlanning/adapters/selectedIntentPlanningAdapter.js';

export function selectedWebResearchFactory(env){
 if(env.DYNAMIC_WEB_RESEARCH_PROTOCOL===undefined||env.DYNAMIC_WEB_RESEARCH_PROTOCOL==='interactions')return createGeminiWebResearch;
 if(env.DYNAMIC_WEB_RESEARCH_PROTOCOL==='generate_content')return createStagedGenerateContentWebResearch;
 throw new TypeError('research_configuration_missing');
}

export function createCurrentInformationDependency({env,fetchImpl,observeResearchResponse,publicFetchImpl}) {
  const config=selectedPlanningConfiguration(env);
  if(config.provider!=='google')throw new TypeError('research_configuration_missing');
  return createGenericConditionLookup({
    researchWeb:selectedWebResearchFactory(env)({apiKey:config.apiKey,model:config.model,fetchImpl,observeResponse:observeResearchResponse}),
    extractConditions:createGeminiConditionExtraction({apiKey:config.apiKey,model:config.model,fetchImpl}),
    publicFetchImpl,userAgent:env.DYNAMIC_RESEARCH_USER_AGENT
  });
}

const isAccessOutage=error=>['provider_unavailable','timed_out','rate_limited','provider_rejected','configuration_missing'].includes(error?.code);

export function createDynamicDependencies({callBudget,env,fetchImpl,provider,webResearchEnabled=false,observeResearchResponse,publicFetchImpl,onPrivateReplay}) {
  const config=selectedPlanningConfiguration(env);
  if(config.provider!=='google')throw new TypeError('research_configuration_missing');
  // Explicit descriptive client identification is required before any public source request.
  const userAgent=env.DYNAMIC_RESEARCH_USER_AGENT;
  const sourceReader=createLinkedPlaceReader({fetchImpl,userAgent});
  const route=createDynamicItineraryRouter({provider,onPrivateReplay});
  const sources=createPlaceSources({fetchImpl,userAgent,selfHosted:selfHostedPlaceSource(env),geoapify:geoapifyPlaceSource(env)}),access=createAccessLookup({fetchImpl,userAgent});
  // Set when the public access source refused or timed out in this request; the
  // nearby lookup reads the same source and is then not asked again.
  let accessOutage=false;
  return {
    ...(callBudget?{callBudget}:{}),
    ...(webResearchEnabled ? {researchWeb:selectedWebResearchFactory(env)({apiKey:config.apiKey,model:config.model,fetchImpl,observeResponse:observeResearchResponse})} : {}),
    ...(webResearchEnabled ? {currentInformation:createCurrentInformationDependency({env,fetchImpl,observeResearchResponse,publicFetchImpl})} : {}),
    sourceDocuments:createSourceDocumentLookup({fetchImpl,userAgent,publicFetchImpl}),
    async access(input,options){
      // Geoapify does not publish the OSM version that access evidence is
      // pinned to, so its records keep access unknown.
      const mapped=input.places.filter(p=>p.source?.provider==='openstreetmap'&&p.source.distributor===undefined);
      let checked=[];
      // Path access needs the full public Overpass graph. When that gateway is
      // refusing or overloaded, access stays explicitly unknown instead of
      // failing a plan whose places came from the self-hosted copy.
      try{checked=mapped.length&&sources.state()!=='named_fallback'?await access({...input,places:mapped},options):[];}
      catch(error){if(options?.signal?.aborted||!isAccessOutage(error))throw error;accessOutage=true;}
      return input.places.map(p=>checked.find(c=>c.placeId===p.id)??unknownAccess(p,'source_unavailable'));
    },
    // Junctions around stops that are not on a mapped path, for loop shaping only.
    // Outages are tolerated by the planner; the itinerary is then routed as before.
    nearbyAccess:createNearbyAccessLookup({fetchImpl,userAgent}),
    accessSourceState:()=>accessOutage?'unavailable':'available',
    conditions:createConditionLookup({fetchImpl,userAgent}),
    reviewPlan:createGeminiQualityReview({apiKey:config.apiKey,model:config.model,fetchImpl}),
    // Optional rewording of the guide story; off unless explicitly enabled. Every
    // narration is checked against the fact pack, and the application text stays the fallback.
    ...(env.GUIDE_STORY_NARRATION==='gemini'?{narrateGuide:createGeminiGuideNarrator({apiKey:config.apiKey,model:config.model,fetchImpl})}:{}),
    interact:createGeminiResearchInteraction({apiKey:config.apiKey,model:config.model,fetchImpl}),
    search:sources.search,
    resolve:sources.resolve,
    placeSourceState:sources.state,
    enrich:sourceReader.enrich,
    photo:sourceReader.photo,
    route,
    routeCandidates:createDynamicCircuitRouter({route}),
    // Measured variants from the same research; set to "disabled" to deliver the primary route only.
    routeVariants:env.DYNAMIC_RESEARCH_ROUTE_VARIANTS!=='disabled',
    // Opt-in: a route the application selects itself when the planning model cannot finish.
    applicationFallback:env.DYNAMIC_RESEARCH_APPLICATION_FALLBACK==='enabled'
  };
}
