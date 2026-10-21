import {createStagedGenerateContentWebResearch} from './stagedGenerateContentWebResearch.js';
import {createGenericConditionLookup,createGeminiConditionExtraction} from './genericConditions.js';
import {createSourceDocumentLookup} from './sourceDocuments.js';
import {createGeminiQualityReview} from './quality.js';
import {createAccessLookup} from './access.js';
import {createConditionLookup} from './conditionSources.js';
import {createGeminiWebResearch} from './webResearch.js';
import {createPlaceSources} from './placeSources.js';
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

export function createDynamicDependencies({callBudget,env,fetchImpl,provider,webResearchEnabled=false,observeResearchResponse,publicFetchImpl,onPrivateReplay}) {
  const config=selectedPlanningConfiguration(env);
  if(config.provider!=='google')throw new TypeError('research_configuration_missing');
  // Explicit descriptive client identification is required before any public source request.
  const userAgent=env.DYNAMIC_RESEARCH_USER_AGENT;
  const sourceReader=createLinkedPlaceReader({fetchImpl,userAgent});
  const route=createDynamicItineraryRouter({provider,onPrivateReplay});
  const sources=createPlaceSources({fetchImpl,userAgent}),access=createAccessLookup({fetchImpl,userAgent});
  return {
    ...(callBudget?{callBudget}:{}),
    ...(webResearchEnabled ? {researchWeb:selectedWebResearchFactory(env)({apiKey:config.apiKey,model:config.model,fetchImpl,observeResponse:observeResearchResponse})} : {}),
    ...(webResearchEnabled ? {currentInformation:createCurrentInformationDependency({env,fetchImpl,observeResearchResponse,publicFetchImpl})} : {}),
    sourceDocuments:createSourceDocumentLookup({fetchImpl,userAgent,publicFetchImpl}),
    async access(input,options){
      const mapped=input.places.filter(p=>p.source?.provider==='openstreetmap');
      const checked=mapped.length&&sources.state()!=='named_fallback'?await access({...input,places:mapped},options):[];
      return input.places.map(p=>checked.find(c=>c.placeId===p.id)??unknownAccess(p,'source_unavailable'));
    },
    conditions:createConditionLookup({fetchImpl,userAgent}),
    reviewPlan:createGeminiQualityReview({apiKey:config.apiKey,model:config.model,fetchImpl}),
    interact:createGeminiResearchInteraction({apiKey:config.apiKey,model:config.model,fetchImpl}),
    search:sources.search,
    resolve:sources.resolve,
    placeSourceState:sources.state,
    enrich:sourceReader.enrich,
    photo:sourceReader.photo,
    route,
    routeCandidates:createDynamicCircuitRouter({route})
  };
}
