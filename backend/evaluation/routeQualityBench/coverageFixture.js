// Credential-free comparison. Place and route payloads here are synthetic;
// approximate anchors identify only the geography the fixture exercises.
import {pathToFileURL} from 'node:url';
import {resolve} from 'node:path';
import {loadCases,researchRequest} from './bench.js';

const casesURL=new URL('./coverageCases.json',import.meta.url);
const localBackend=new URL('../../',import.meta.url);
const timestamp='2026-11-19T12:00:00.000Z';
const now=()=>Date.parse(timestamp);
const tagsByKind={viewpoint:{tourism:'viewpoint'},waterfall:{waterway:'waterfall'},rock:{natural:'rock'}};
const loopSteps=[[0,0],[0,0.025],[0.025,0.025],[0.025,0],[0,0]];
const countryNames=new Intl.DisplayNames(['en'],{type:'region'});

export async function replayCoverage(backend=localBackend) {
  const read=path=>import(new URL(`src/${path}.js`,backend));
  const [{createPlaceSources},{planDynamicResearch},{createDynamicItineraryRouter},
    {createGraphHopperGeocodingAdapter},{distanceMeters},{RouteError},{measuredStreetShare,createDynamicCircuitRouter},
    {createLinkedPlaceReader},{createStagedGenerateContentWebResearch},{createNearbyAccessLookup}]=await Promise.all([
    read('dynamicResearch/placeSources'),read('dynamicResearch/planner'),read('dynamicResearch/routing'),
    read('llmPlanning/adapters/graphHopperGeocodingAdapter'),read('dynamicResearch/places'),
    read('routing/routeErrors'),read('dynamicResearch/circuitRouting'),read('dynamicResearch/placeMedia'),
    read('dynamicResearch/stagedGenerateContentWebResearch'),read('dynamicResearch/access')
  ]);
  return Promise.all(loadCases(casesURL).map(async testCase=>{
    const {anchor,fixture,expect}=testCase;
    const {scenario,countryCode,name}=fixture;
    const badWeb=scenario==='invalid_web', missedFalls=scenario.startsWith('unreachable_falls');
    const approachFixture=scenario.startsWith('unreachable_falls_approach');
    const distantFalls=scenario.endsWith('_out_of_range');
    const mixedWishes=scenario.endsWith('_approach_mixed');
    const noAlternatives=distantFalls||scenario==='unreachable_falls_no_alternatives';
    const point=(lat=0,lon=0)=>({latitude:anchor.latitude+lat,longitude:anchor.longitude+lon});
    const coordinates=loopSteps.map(([lat,lon])=>point(lat*(missedFalls?0.96:1),lon*(missedFalls?0.96:1)));
    const oneWay=expect.routeType==='pointToPoint';
    // Test only: nodes lie on the finite synthetic circuit or one-way path.
    const primaryKind=expect.wishKinds[0];
    const kind=scenario==='other_highlight'?'rock':missedFalls?'viewpoint':primaryKind;
    const stopCoordinates=oneWay?[point(0.0125,0.0125)]:[coordinates[1],coordinates[2],coordinates[3]];
    const viewpoint=point(0.026);
    const elements=(mixedWishes?[viewpoint]:stopCoordinates).map((p,i)=>({
      type:'node',id:i+10,version:1,timestamp,lat:p.latitude,lon:p.longitude,
      tags:{...tagsByKind[kind],name:`Fixture ${kind} ${i+1}`,
        ...(scenario==='regional'&&i===0?{image:'File:Coverage fixture.jpg'}:{})}
    }));
    const requests=[];
    const offTrail=distantFalls?[point(-0.006196,0.024),point(0.024,0.033624)]:[point(-0.0021,0.024),point(0.024,0.0335)];
    const returnJunction=point(0.004,0.024);
    const junctions=[...stopCoordinates,returnJunction].map((p,i)=>({type:'node',id:100+i,version:1,timestamp,lat:p.latitude,lon:p.longitude}));
    const trailWays=junctions.flatMap(({id},i)=>[0,1].map((side)=>({type:'way',id:200+2*i+side,version:1,timestamp,
      nodes:[id,300+2*i+side],tags:{highway:'path'}})));
    const entityRows=offTrail.map((p,i)=>Object.fromEntries(Object.entries({
      item:'http://www.wikidata.org/entity/Q'+(10+i),en:'Fixture entity waterfall '+(i+1),
      lat:String(p.latitude),lon:String(p.longitude),prec:'0.0001',globe:'http://www.wikidata.org/entity/Q2',
      rev:'1',mod:timestamp,links:'1',types:'http://www.wikidata.org/entity/Q34038'
    }).map(([key,value])=>[key,{value}])));
    const citedURL='https://park.example.org/waterfalls';
    const researchFetch=async(_url,init)=>{
      const isRead=JSON.parse(init.body).tools[0].urlContext!==undefined;
      if(isRead&&!badWeb) {
        return Response.json({candidates:[{finishReason:'STOP',content:{role:'model',parts:[{text:'Read completed.'}]},
          urlContextMetadata:{urlMetadata:[{retrievedUrl:citedURL,urlRetrievalStatus:'URL_RETRIEVAL_STATUS_SUCCESS'}]}}]});
      }
      if(isRead) {
        // A plausible page_result_invalid response. Only the reason was observed
        // live, so this deliberately uses a synthetic unrequested redirect.
        return Response.json({candidates:[{finishReason:'STOP',content:{role:'model',parts:[{text:'Unverified fixture read.'}]},
          urlContextMetadata:{urlMetadata:[{retrievedUrl:citedURL+'/redirect',urlRetrievalStatus:'URL_RETRIEVAL_STATUS_SUCCESS'}]}}]});
      }
      return Response.json({candidates:[{finishReason:'STOP',content:{role:'model',parts:[{text:'Fixture discovery text.'}]},
        groundingMetadata:{webSearchQueries:['fixture query'],groundingChunks:[{web:{uri:citedURL,title:'Fixture source'}}]}}]});
    };
    const response=(records=[])=>Response.json({osm3s:{timestamp_osm_base:timestamp},elements:records});
    const fixtureFetch=async (url,init)=>{
      const host=new URL(url).hostname;
      requests.push(host);
      if(host==='fixture.supabase.co')return response(scenario==='regional'?elements:[]);
      if(host==='overpass-api.de') {
        if(['unavailable','mixed'].includes(scenario))return new Response(null,{status:503});
        const query=new URLSearchParams(init.body).get('data');
        if(approachFixture&&query.includes('node(w.paths)->.all'))return response([...junctions,...trailWays]);
        const requested=Object.entries(tagsByKind[kind]).every(([key,value])=>query.includes(`["${key}"="${value}"]`));
        return response(requested&&!noAlternatives&&!['empty','regional'].includes(scenario)?elements:[]);
      }
      if(host==='query.wikidata.org') {
        if(['unavailable','mixed'].includes(scenario))return new Response(null,{status:503});
        const query=new URLSearchParams(init.body).get('query');
        return new Response(JSON.stringify({head:{vars:['item']},results:{bindings:missedFalls&&query.includes('wd:Q34038')?entityRows:[]}}),
          {headers:{'content-type':'application/sparql-results+json'}});
      }
      if(host==='api.geoapify.com') {
        if(scenario==='unavailable')return new Response(null,{status:503});
        const body=JSON.parse(init.body);
        const known=!noAlternatives&&kind==='viewpoint'&&body.categories.includes('tourism.attraction.viewpoint');
        return Response.json({type:'FeatureCollection',features:known?elements.map(e=>({type:'Feature',properties:{
          lat:e.lat,lon:e.lon,datasource:{sourcename:'openstreetmap',raw:{...e.tags,osm_type:'n',osm_id:e.id}}
        }})):[]});
      }
      if(host==='commons.wikimedia.org')return Response.json({query:{pages:[{title:'File:Coverage fixture.jpg',imageinfo:[{
        mime:'image/jpeg',thumburl:'https://upload.wikimedia.org/wikipedia/commons/thumb/a/ab/Coverage_fixture.jpg/800px-Coverage_fixture.jpg',
        extmetadata:{Artist:{value:'Fixture photographer'},LicenseShortName:{value:'CC BY 4.0'},
          LicenseUrl:{value:'https://creativecommons.org/licenses/by/4.0/'}}
      }]}]}});
      throw new Error('unexpected_fixture_request');
    };
    const hits=scenario==='missing'?[]:[{name,countrycode:countryCode.toLowerCase(),
      ...(scenario==='country'?{}:{country:countryNames.of(countryCode)}),point:{lat:anchor.latitude,lng:anchor.longitude}}];
    const geocode=createGraphHopperGeocodingAdapter({configuration:{baseUrl:new URL('https://geocoder.invalid/api/1'),
      apiKey:'fixture-only',deadlineMs:1000,maximumResponseBytes:8192,maximumErrorResponseBytes:1024,maximumAttempts:1},
      fetchImpl:async()=>Response.json({hits})});
    const result={id:testCase.id,geocode:'not_run',sources:[],found:[],routeAttempts:[],route:'not_run',
      streetShare:null,photo:null,review:null,wishes:[],failure:null};
    try {
      const query=`${name}, ${scenario==='country'?countryCode:countryNames.of(countryCode)}`;
      const [start]=await geocode(query,{locale:testCase.locale,userLocationHint:'Harz, Germany'});
      if(!start){result.geocode='no_results';return result;}
      result.geocode='resolved';
      const sources=createPlaceSources({fetchImpl:fixtureFetch,userAgent:'Coverage fixtures',now,
        selfHosted:{url:'https://fixture.supabase.co/',key:'fixture-only'},
        ...(!['regional','no_key','invalid_web'].includes(scenario)?{geoapify:{apiKey:'fixture-only'}}:{})});
      const photo=createLinkedPlaceReader({fetchImpl:fixtureFetch,userAgent:'Coverage fixtures'});
      const line=points=>({type:'LineString',coordinates:points.map(p=>[p.longitude,p.latitude])});
      const mockProvider={route:async routeRequest=>{
        if(scenario==='no_path')throw new RouteError('route_not_found',{providerReason:'point_not_found'});
        let path=oneWay?[routeRequest.points[0],...routeRequest.points.slice(1,-1),routeRequest.points.at(-1)]:coordinates;
        let snapped=routeRequest.points;
        if(missedFalls&&routeRequest.points.some(p=>offTrail.some(q=>distanceMeters(p,q)<1))) {
          const [a,b,c]=coordinates;
          // 234 m and 835 m snaps (689 m and 846 m in the out-of-range case).
          path=[a,point(0.006),point(0.005,0.006),a,b,c,b,a];
          snapped=[a,...routeRequest.points.slice(1,-1).map(p=>distanceMeters(p,offTrail[0])<1?b:
            distanceMeters(p,offTrail[1])<1?c:p),a];
        } else if(approachFixture&&routeRequest.points.some(p=>distanceMeters(p,returnJunction)<1)) {
          const [a,b,c,d]=coordinates;
          if(scenario.endsWith('_backtracking'))path=[a,b,returnJunction,c,returnJunction,b,a];
          else path=[a,b,returnJunction,c,d,a];
          if(distanceMeters(routeRequest.points[1],returnJunction)<1)path.reverse();
        }
        if(mixedWishes&&routeRequest.points.some(p=>distanceMeters(p,viewpoint)<1)) {
          const [a,b,c]=coordinates;
          path=[a,b,returnJunction,c,viewpoint,a];
        }
        if(!oneWay&&routeRequest.points[1]?.longitude===anchor.longitude)path=[...path].reverse();
        if(scenario==='bad_snap')path=[point(-0.0011),point(0.0003,0.0003),...path.slice(1)];
        const distance=path.slice(1).reduce((sum,p,i)=>sum+distanceMeters(path[i],p),0);
        const time=Math.round(distance*(routeRequest.profile==='bike'?260:900));
        return {provider:'graphhopper',snapped_waypoints:line(snapped),paths:[{distance,time,ascend:100,descend:100,
          points:line(path),instructions:[{text:'Synthetic route',distance,time,interval:[0,path.length-1],sign:0}],
          details:{road_class:[[0,path.length-1,'path']],surface:[[0,path.length-1,'compacted']]}}]};
      }};
      const route=createDynamicItineraryRouter({provider:mockProvider,now});
      let found=[],turn=0;
      const request=researchRequest({...testCase,anchor:start.coordinate},{...expect,
        startLocationQuery:name,targetDistanceKm:badWeb||missedFalls?10:null,
        ...(badWeb||missedFalls?{desiredFeatures:['Water'],understanding:{wishes:[badWeb?'Wasserfall':'waterfalls'],
          ...(mixedWishes?{wishKinds:expect.wishKinds}:{}),
          ...(scenario.endsWith('_required')?{mustVisitPlaces:['Fixture entity waterfall 1']}:{})}}:
          {understanding:{wishKinds:expect.wishKinds}})},
        {researchMode:badWeb||missedFalls?'web_and_map':'mapped_places'});
      const measuredRoute=async(...args)=>{
        const measured=await route(...args);
        result.routeAttempts.push(measured.reasonCode??'accepted');
        if(missedFalls&&(!approachFixture||!result.routingEvidence))result.routingEvidence={...(result.routingEvidence??{}),
          ...(measured.waypointFailures?{waypointFailures:measured.waypointFailures}:{}),
          ...(measured.backtrackingEvidence?{backtrackingEvidence:measured.backtrackingEvidence}:{}),
          ...(measured.targetEvidence?{targetEvidence:measured.targetEvidence}:{})};
        return measured;
      };
      const plan=await planDynamicResearch(request,{
        ...(badWeb||missedFalls?{researchWeb:createStagedGenerateContentWebResearch({
          apiKey:'fixture-only',model:'gemini-3.8-flash',fetchImpl:researchFetch})}:{}),
        search:async(...args)=>{
          found=await sources.search(...args);
          result.found.push(...found.map(p=>p.name));
          return found;
        },
        placeSourceState:sources.state,unavailablePlaceKinds:sources.unavailableKinds,isOutsidePlaceCopy:sources.isOutsideCopy,
        resolve:sources.resolve,enrich:photo.enrich,photo:photo.photo,
        route:measuredRoute,
        ...(approachFixture?{nearbyAccess:createNearbyAccessLookup({fetchImpl:fixtureFetch,userAgent:'Coverage fixtures',now})}:{}),
        ...(missedFalls?{routeCandidates:createDynamicCircuitRouter({route:measuredRoute})}:{}),
        reviewPlan:async()=>scenario==='review_failure'?{unexpected:true}:
          {decision:'complete',summary:'Synthetic fixture assessment.',evidenceIds:[],remainingWishes:[]},
        interact:async history=>{
          if(badWeb&&JSON.stringify(history).includes('Fixture discovery text.'))throw new Error('unverified_web_reached_selection');
          if(turn++||scenario==='other_highlight'||!found.length)return {steps:[]};
          const placeIds=found.filter(p=>!mixedWishes||p.category==='waterfall').map(p=>p.id).sort();
          return {steps:[{type:'function_call',name:'route_itinerary',id:'fixture-route',arguments:{placeIds,
            ...(scenario.endsWith('_required')?{requiredPlaceIds:[placeIds[0]]}:{})}}]};
        }
      },{now});
      result.route='accepted';
      result.streetShare=measuredStreetShare(plan.path);
      result.photo=plan.places.some(p=>p.photo)?'licensed':'missing';
      result.review=`${plan.qualityReview?.reviewedBy}/${plan.qualityReview?.decision}`;
      result.wishes=plan.wishCoverage.items.map(i=>`${i.wish}=${i.status}:${i.reason??'-'}`);
      if(badWeb||missedFalls) {
        result.webResearch=plan.webResearch?.provenance.answerStage??plan.webResearchStatus;
        result.stops=plan.places.map(p=>p.category);
      }
      if(approachFixture) {
        result.wishCoverage=plan.wishCoverage;
        result.limitations=plan.limitations;
        result.stopVisits=plan.stopVisits;
        result.stopPlaces=plan.places;
        result.shapingTargets=plan.circuitEvidence?.shapingTargets.map(p=>p.id);
      }
    } catch(error) {
      if(result.geocode==='not_run')result.geocode=error.code??'failure';
      else {
        result.route='rejected';
        result.failure=error.publicResearchReason??error.code??'failure';
        if(error.privateResearchValidationReason)result.webValidation=error.privateResearchValidationReason;
      }
    } finally {
      result.sources=[...new Set(requests)].filter(host=>host!=='commons.wikimedia.org');
    }
    return result;
  }));
}

if(process.argv[1]&&import.meta.url===pathToFileURL(resolve(process.argv[1])).href) {
  const backend=process.argv[2]?pathToFileURL(resolve(process.argv[2])+'/'):localBackend;
  console.log(JSON.stringify(await replayCoverage(backend),null,2));
}
