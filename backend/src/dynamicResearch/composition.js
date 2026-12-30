import {forestSnapshot} from './forestSnapshot.js';
import {createHighlightLookup} from './nearbyHighlights.js';
import {createStagedGenerateContentWebResearch} from './stagedGenerateContentWebResearch.js';
import {createGenericConditionLookup,createGeminiConditionExtraction} from './genericConditions.js';
import {createSourceDocumentLookup} from './sourceDocuments.js';
import {createGeminiQualityReview} from './quality.js';
import {createGeminiGuideNarrator} from './guideStory.js';
import {hikingProviderFor} from '../routing/hikingProviders.js';
import {createAccessLookup,createNearbyAccessLookup,createOverpassCache} from './access.js';
import {createForestLookup,createSurroundingsLookup} from './forestAreas.js';
import {createConditionLookup} from './conditionSources.js';
import {createGeminiWebResearch} from './webResearch.js';
import {createPlaceSources} from './placeSources.js';
import {stopLimit} from './hikingTrip.js';
import {selfHostedPlaceSource} from './places.js';
import {geoapifyPlaceSource} from './geoapifyPlaces.js';
import {createArchivedPlaceResolver} from './archivedPlaces.js';
import {junctionArchive,placeArchive,walkArchive} from './junctionArchive.js';
import {createArchivedSights} from './knownHighlights.js';
import {createLoopSights} from './loopSights.js';
import {watersideTiles,woodlandTiles} from './woodlandTiles.js';
import {withMappedDifficulty} from './pathDifficulty.js';
import {junctionSnapshot} from './junctionSnapshot.js';
import {archivedNearbyTargets,createLoopJunctionLookup,unknownAccess} from './access.js';
import {createTrailwayLookup} from './trailways.js';
import {createReturnLookup} from './loopReturns.js';
import {createStageTownLookup} from './stageTowns.js';
import {createStartChooser} from './openStart.js';
import {createLinkedPlaceReader} from './placeMedia.js';
import {createGeminiResearchInteraction} from './gemini.js';
import {createDynamicItineraryRouter} from './routing.js';
import {createDynamicCircuitRouter} from './circuitRouting.js';
import {createLegAlternativeProbe,createLoopExtensionProbe} from './legRepair.js';
import {createOverpassSourceFetch,OVERPASS_SOURCE_ENDPOINTS} from '../ownerAccess/overpassSourceFetch.js';

// One validated-answer cache per underlying fetch, shared across requests of this
// server instance. The public lane always uses the same global fetch below, so its
// requests share one cache; a caller-supplied fetch (owner lane, tests) gets its own.
const globalFetch=(url,init)=>globalThis.fetch(url,init);
const overpassCaches=new WeakMap();
const overpassCacheFor=base=>{let cache=overpassCaches.get(base);if(!cache){cache=createOverpassCache();overpassCaches.set(base,cache);}return cache;};

// Public Overpass reads (access, nearby paths, place search without a self-hosted
// copy) switch once to the listed replica when the primary answers 502/503/504,
// refuses the connection or stays silent for 2.5 s, which leaves the replica time
// inside the shortest (5 s nearby) read budget. Healthy primaries answer these
// queries well below that. Every other request passes through unchanged.
export const OVERPASS_PRIMARY_WAIT_MS=2500;
// When a read finds neither instance answering, later reads through the same fetch (the
// public lane shares one across requests) answer "unavailable" at once for a short pause
// instead of each waiting out the same outage. The lookups are optional: routing goes on
// without their hints, as it does after a real failed read. The first read after the
// pause asks the source again.
export const OVERPASS_OUTAGE_PAUSE_MS=120000;
const OUTAGE_STATUSES=new Set([502,503,504]);
const overpassPauses=new WeakMap();
const overpassPauseFor=base=>{let pause=overpassPauses.get(base);if(!pause){pause={until:0};overpassPauses.set(base,pause);}return pause;};
export function withOverpassFailover(fetchImpl,{now=Date.now}={}) {
  const overpass=createOverpassSourceFetch({fetchImpl,primaryTimeoutMs:OVERPASS_PRIMARY_WAIT_MS,totalTimeoutMs:8000});
  const pause=overpassPauseFor(fetchImpl);
  return async(url,init={})=>{
    if(!(String(url)===OVERPASS_SOURCE_ENDPOINTS[0]&&init.method==='POST'&&typeof init.body==='string'))return fetchImpl(url,init);
    init.signal?.throwIfAborted();
    if(now()<pause.until)return new Response('',{status:503});
    const started=now();
    try {
      const response=await overpass(url,init);
      // The primary's 502-504 already switched to the replica, so this status is the replica's.
      if(OUTAGE_STATUSES.has(response?.status))pause.until=now()+OVERPASS_OUTAGE_PAUSE_MS;
      return response;
    } catch(error) {
      // Past the primary's wait the replica was asked too. A caller that cancels earlier
      // says nothing about the source.
      if(!init.signal?.aborted||now()-started>=OVERPASS_PRIMARY_WAIT_MS)pause.until=now()+OVERPASS_OUTAGE_PAUSE_MS;
      throw error;
    }
  };
}
import {selectedPlanningConfiguration} from '../llmPlanning/adapters/selectedIntentPlanningAdapter.js';

export function selectedWebResearchFactory(env){
 if(env.DYNAMIC_WEB_RESEARCH_PROTOCOL===undefined||env.DYNAMIC_WEB_RESEARCH_PROTOCOL==='interactions')return createGeminiWebResearch;
 if(env.DYNAMIC_WEB_RESEARCH_PROTOCOL==='generate_content')return createStagedGenerateContentWebResearch;
 throw new TypeError('research_configuration_missing');
}

export function createCurrentInformationDependency({env,fetchImpl,observeResearchResponse,publicFetchImpl,directSourceReads=false,logger}) {
  // This lookup discovers links from Search grounding and fetches the pages
  // automatically. Keep it out of both public planning and saved-route checks.
  // The independent, geographically bounded condition registry remains active.
  if(env.TRAILMIND_RELEASE_STAGE==='public')return undefined;
  const config=selectedPlanningConfiguration(env);
  if(config.provider!=='google')throw new TypeError('research_configuration_missing');
  const webFactory=selectedWebResearchFactory(env);
  const useDirectReads=directSourceReads&&webFactory===createStagedGenerateContentWebResearch;
  const researchOptions={apiKey:config.apiKey,model:config.model,fetchImpl,observeResponse:observeResearchResponse,logger,phase:'currentInformation'};
  return createGenericConditionLookup({
    ...(useDirectReads
      ?{discoverSourceURLs:webFactory({...researchOptions,discoveryOnly:true})}
      :{researchWeb:webFactory(researchOptions)}),
    extractConditions:createGeminiConditionExtraction({apiKey:config.apiKey,model:config.model,fetchImpl,logger}),
    publicFetchImpl,userAgent:env.DYNAMIC_RESEARCH_USER_AGENT
  });
}

const isAccessOutage=error=>['provider_unavailable','timed_out','rate_limited','provider_rejected','configuration_missing'].includes(error?.code);

export function createDynamicDependencies({callBudget,request,env,fetchImpl:requestFetch,provider,webResearchEnabled=false,observeResearchResponse,publicFetchImpl,onPrivateReplay,logger,
  overpassFailover=true,interactivePlanning=!callBudget&&overpassFailover}) {
  const config=selectedPlanningConfiguration(env);
  // The public lane passes no fetch; it then uses the global one, with the same failover.
  const baseFetch=requestFetch??globalFetch,overpassCache=overpassCacheFor(baseFetch);
  const fetchImpl=overpassFailover?withOverpassFailover(baseFetch):baseFetch;
  // Published woodland tiles first, then the older single regional file.
  const terrain={base:env.DYNAMIC_HIKING_TERRAIN_ARCHIVE,fetchImpl:baseFetch};
  const woodland=interactivePlanning?[woodlandTiles(terrain),forestSnapshot(env.DYNAMIC_HIKING_FOREST_SNAPSHOT)].filter(Boolean):[];
  const archive=interactivePlanning?junctionArchive({base:env.DYNAMIC_HIKING_JUNCTIONS_ARCHIVE,fetchImpl:baseFetch}):undefined;
  const hiking=interactivePlanning&&!callBudget&&request?.intent?.activityType==='hiking';
  const archivedPlaces=hiking?createArchivedPlaceResolver({base:env.DYNAMIC_HIKING_PLACES_ARCHIVE,fetchImpl:baseFetch}):undefined;
  if(config.provider!=='google')throw new TypeError('research_configuration_missing');
  // Explicit descriptive client identification is required before any public source request.
  const userAgent=env.DYNAMIC_RESEARCH_USER_AGENT;
  // Initial interactive grounding is opt-in until a bounded trial shows search and
  // source verification can deliver evidence inside the planner's phase limits.
  // The app requests the web_and_map contract even when web evidence is
  // unavailable. Do not feed Search results to the public planner or reader.
  const publicRelease=env.TRAILMIND_RELEASE_STAGE==='public';
  const skipInitialWebResearch=webResearchEnabled&&(publicRelease||
    (interactivePlanning&&env.DYNAMIC_INTERACTIVE_WEB_RESEARCH_ENABLED!=='true'));
  const sourceReader=createLinkedPlaceReader({fetchImpl,userAgent});
  const selected=hikingProviderFor({env,request,provider,fetchImpl,callBudget,onPrivateReplay});
  const route=createDynamicItineraryRouter({provider:hiking?withMappedDifficulty(selected,terrain):selected,onPrivateReplay});
  // Only the walking services accept the extra points of a trail way.
  const trailways=hiking&&selected!==provider?createTrailwayLookup({walks:walkArchive(terrain),archive}):undefined;
  // Only openrouteservice follows a planned loop point by point for one request.
  const loopReturns=hiking&&selected?.id==='openrouteservice'?createReturnLookup({walks:walkArchive(terrain)}):undefined;
  const freeRoutes=hiking&&selected?.id==='openrouteservice'&&!callBudget;
  // Loops are compared on the published tiles alone, without further public reads.
  const starts=hiking&&archive?createStartChooser({fetchImpl,userAgent,woods:woodlandTiles(terrain),walks:walkArchive(terrain),
    junctions:createLoopJunctionLookup({fetchImpl:async()=>{throw new Error('tiles_only');},userAgent,archive,walks:walkArchive(terrain)})}):undefined;
  const surroundings=hiking?createSurroundingsLookup({woods:woodlandTiles(terrain),water:watersideTiles(terrain)}):undefined;
  // Repair probes stitch GraphHopper-specific segments and must never cross providers.
  const repairs=selected===provider?{
    legAlternatives:createLegAlternativeProbe({provider}),loopExtension:createLoopExtensionProbe({provider})
  }:{};
  const sources=createPlaceSources({fetchImpl,userAgent,selfHosted:selfHostedPlaceSource(env),geoapify:geoapifyPlaceSource(env),
    ...(hiking?{archivedSights:createArchivedSights({places:placeArchive({base:env.DYNAMIC_HIKING_PLACES_ARCHIVE,fetchImpl:baseFetch}),walks:walkArchive(terrain)})}:{})}),access=createAccessLookup({fetchImpl,userAgent,cache:overpassCache});
  // Set when the public access source refused or timed out in this request; the
  // nearby lookup reads the same source and is then not asked again.
  let accessOutage=false;
  const trailLines=new Map();
  const nearby=createNearbyAccessLookup({fetchImpl,userAgent,cache:overpassCache});
  // The private verification lanes retain their protocol and time allowances.
  return {
    ...(callBudget?{callBudget}:{}),
    ...(interactivePlanning?{planHikingTrips:true,phaseMaximumMs:{web:20000,currentInformation:14000,quality:15000,evidence:3000,narration:3000}}:{}),
    ...(skipInitialWebResearch ? {skipInitialWebResearch:true} : {}),
    ...(webResearchEnabled&&!skipInitialWebResearch ? {researchWeb:selectedWebResearchFactory(env)({apiKey:config.apiKey,model:config.model,fetchImpl,observeResponse:observeResearchResponse,logger})} : {}),
    ...(webResearchEnabled&&!publicRelease ? {currentInformation:createCurrentInformationDependency({env,fetchImpl,observeResearchResponse,publicFetchImpl,directSourceReads:interactivePlanning,logger})} : {}),
    ...(!publicRelease ? {sourceDocuments:createSourceDocumentLookup({fetchImpl,userAgent,publicFetchImpl})} : {}),
    async access(input,options){
      // Geoapify does not publish the OSM version that access evidence is
      // pinned to, so its records keep access unknown.
      const mapped=input.places.filter(p=>p.source?.provider==='openstreetmap'&&p.source.distributor===undefined);
      let checked=[];
      // Path access needs the full public Overpass graph. When that gateway is
      // refusing or overloaded, access stays explicitly unknown instead of
      // failing a plan whose places came from the self-hosted copy.
      // After an outage in this request, later checks stay unknown without another wait.
      try{checked=mapped.length&&!accessOutage&&sources.state()!=='named_fallback'?await access({...input,places:mapped},{...options,trailLines}):[];}
      catch(error){if(options?.signal?.aborted||!isAccessOutage(error))throw error;accessOutage=true;}
      return input.places.map(p=>checked.find(c=>c.placeId===p.id)??unknownAccess(p,'source_unavailable'));
    },
    // Junctions around stops that are not on a mapped path, for loop shaping only.
    // Outages are tolerated by the planner; the itinerary is then routed as before.
    trailLines,
    nearbyAccess:(input,options)=>nearby(input,{...options,trailLines}),
    accessSourceState:()=>accessOutage?'unavailable':'available',
    conditions:createConditionLookup({fetchImpl,userAgent}),
    ...(interactivePlanning?{forestLookup:createForestLookup({fetchImpl,userAgent,snapshots:woodland}),...(woodland.length?{localForest:true}:{})}:{}),
    reviewPlan:createGeminiQualityReview({apiKey:config.apiKey,model:config.model,fetchImpl,logger}),
    // Optional rewording of the guide story; off unless explicitly enabled. Every
    // narration is checked against the fact pack, and the application text stays the fallback.
    ...(env.GUIDE_STORY_NARRATION==='gemini'?{narrateGuide:createGeminiGuideNarrator({apiKey:config.apiKey,model:config.model,fetchImpl,logger})}:{}),
    interact:createGeminiResearchInteraction({apiKey:config.apiKey,model:config.model,fetchImpl,logger,maximumStops:hiking?stopLimit(request):3}),
    protectHikingHighlights:interactivePlanning,
    search:sources.search,
    resolve:hiking?(input,options)=>sources.resolve(input,{...options,hiking,archivedPlaces}):sources.resolve,
    placeSourceState:sources.state,
    unavailablePlaceKinds:sources.unavailableKinds,
    isOutsidePlaceCopy:sources.isOutsideCopy,
    ...(hiking&&env.DYNAMIC_HIKING_PLACES_ARCHIVE?{highlightLookup:createHighlightLookup({
      base:env.DYNAMIC_HIKING_PLACES_ARCHIVE,fetchImpl:baseFetch})}:{}),
    ...(archive?{archivedNearby:archivedNearbyTargets(archive)}:{}),
    ...(trailways?{trailways}:{}),
    ...(loopReturns?{loopReturns}:{}),
    ...(starts?{starts}:{}),
    ...(surroundings?{surroundings}:{}),
    ...(hiking?{stageTowns:createStageTownLookup({fetchImpl,userAgent})}:{}),
    ...(interactivePlanning?{loopJunctions:createLoopJunctionLookup({fetchImpl,userAgent,cache:overpassCache,archive,walks:walkArchive(terrain),
      ...(hiking?{sights:createLoopSights({base:env.DYNAMIC_HIKING_PLACES_ARCHIVE,fetchImpl:baseFetch})}:{}),
      snapshot:junctionSnapshot(env.DYNAMIC_HIKING_JUNCTIONS_FILE)})}:{}),
    enrich:sourceReader.enrich,
    photo:sourceReader.photo,
    route,
    routeCandidates:createDynamicCircuitRouter({route,...repairs,...(loopReturns?{loopReturns}:{})}),
    // Measured variants from the same research; set to "disabled" to deliver the primary route only.
    routeVariants:env.DYNAMIC_RESEARCH_ROUTE_VARIANTS!=='disabled',
    // Opt-in: a route the application selects itself when the planning model cannot finish.
    // On openrouteservice's free quota a hike gets it, with two routes for each proposal, unless it is switched off.
    applicationFallback:env.DYNAMIC_RESEARCH_APPLICATION_FALLBACK==='enabled'||freeRoutes&&env.DYNAMIC_RESEARCH_APPLICATION_FALLBACK!=='disabled',
    ...(freeRoutes?{fallbackRoutes:2}:{})
  };
}
