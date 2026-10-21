import {createStagedGenerateContentWebResearch} from './stagedGenerateContentWebResearch.js';
import {createGenericConditionLookup,createGeminiConditionExtraction} from './genericConditions.js';
import {createSourceDocumentLookup} from './sourceDocuments.js';
import {createGeminiQualityReview} from './quality.js';
import {createAccessLookup} from './access.js';
import {createConditionLookup} from './conditionSources.js';
import {createGeminiWebResearch} from './webResearch.js';
import {createDynamicPlaceSearch,createNamedPlaceResolver} from './places.js';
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
  return {
    ...(callBudget?{callBudget}:{}),
    ...(webResearchEnabled ? {researchWeb:selectedWebResearchFactory(env)({apiKey:config.apiKey,model:config.model,fetchImpl,observeResponse:observeResearchResponse})} : {}),
    ...(webResearchEnabled ? {currentInformation:createCurrentInformationDependency({env,fetchImpl,observeResearchResponse,publicFetchImpl})} : {}),
    sourceDocuments:createSourceDocumentLookup({fetchImpl,userAgent,publicFetchImpl}),
    access:createAccessLookup({fetchImpl,userAgent}),
    conditions:createConditionLookup({fetchImpl,userAgent}),
    reviewPlan:createGeminiQualityReview({apiKey:config.apiKey,model:config.model,fetchImpl}),
    interact:createGeminiResearchInteraction({apiKey:config.apiKey,model:config.model,fetchImpl}),
    search:createDynamicPlaceSearch({fetchImpl,userAgent}),
    resolve:createNamedPlaceResolver({fetchImpl,userAgent}),
    enrich:sourceReader.enrich,
    photo:sourceReader.photo,
    route,
    routeCandidates:createDynamicCircuitRouter({route})
  };
}
