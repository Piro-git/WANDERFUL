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
    {createGraphHopperGeocodingAdapter},{distanceMeters},{RouteError},{measuredStreetShare},
    {createLinkedPlaceReader}]=await Promise.all([
    read('dynamicResearch/placeSources'),read('dynamicResearch/planner'),read('dynamicResearch/routing'),
    read('llmPlanning/adapters/graphHopperGeocodingAdapter'),read('dynamicResearch/places'),
    read('routing/routeErrors'),read('dynamicResearch/circuitRouting'),read('dynamicResearch/placeMedia')
  ]);
  return Promise.all(loadCases(casesURL).map(async testCase=>{
    const {anchor,fixture,expect}=testCase;
    const {scenario,countryCode,name}=fixture;
    const point=(lat=0,lon=0)=>({latitude:anchor.latitude+lat,longitude:anchor.longitude+lon});
    const coordinates=loopSteps.map(([lat,lon])=>point(lat,lon));
    const oneWay=expect.routeType==='pointToPoint';
    // Test only: nodes lie on the finite synthetic circuit or one-way path.
    const primaryKind=expect.wishKinds[0];
    const kind=scenario==='other_highlight'?'rock':primaryKind;
    const stopCoordinates=oneWay?[point(0.0125,0.0125)]:[coordinates[1],coordinates[2],coordinates[3]];
    const elements=stopCoordinates.map((p,i)=>({
      type:'node',id:i+10,version:1,timestamp,lat:p.latitude,lon:p.longitude,
      tags:{...tagsByKind[kind],name:`Fixture ${kind} ${i+1}`,
        ...(scenario==='regional'&&i===0?{image:'File:Coverage fixture.jpg'}:{})}
    }));
    const requests=[];
    const response=(records=[])=>Response.json({osm3s:{timestamp_osm_base:timestamp},elements:records});
    const fixtureFetch=async (url,init)=>{
      const host=new URL(url).hostname;
      requests.push(host);
      if(host==='fixture.supabase.co')return response(scenario==='regional'?elements:[]);
      if(host==='overpass-api.de') {
        if(['unavailable','mixed'].includes(scenario))return new Response(null,{status:503});
        const query=new URLSearchParams(init.body).get('data');
        const requested=Object.entries(tagsByKind[kind]).every(([key,value])=>query.includes(`["${key}"="${value}"]`));
        return response(requested&&!['empty','regional'].includes(scenario)?elements:[]);
      }
      if(host==='query.wikidata.org') {
        if(['unavailable','mixed'].includes(scenario))return new Response(null,{status:503});
        return new Response(JSON.stringify({head:{vars:['item']},results:{bindings:[]}}),
          {headers:{'content-type':'application/sparql-results+json'}});
      }
      if(host==='api.geoapify.com') {
        if(scenario==='unavailable')return new Response(null,{status:503});
        const body=JSON.parse(init.body);
        const known=kind==='viewpoint'&&body.categories.includes('tourism.attraction.viewpoint');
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
        ...(!['regional','no_key'].includes(scenario)?{geoapify:{apiKey:'fixture-only'}}:{})});
      const photo=createLinkedPlaceReader({fetchImpl:fixtureFetch,userAgent:'Coverage fixtures'});
      const line=points=>({type:'LineString',coordinates:points.map(p=>[p.longitude,p.latitude])});
      const mockProvider={route:async routeRequest=>{
        if(scenario==='no_path')throw new RouteError('route_not_found',{providerReason:'point_not_found'});
        let path=oneWay?[routeRequest.points[0],...routeRequest.points.slice(1,-1),routeRequest.points.at(-1)]:coordinates;
        if(!oneWay&&routeRequest.points[1]?.longitude===anchor.longitude)path=[...path].reverse();
        if(scenario==='bad_snap')path=[point(-0.0011),point(0.0003,0.0003),...path.slice(1)];
        const distance=path.slice(1).reduce((sum,p,i)=>sum+distanceMeters(path[i],p),0);
        const time=Math.round(distance*(routeRequest.profile==='bike'?260:900));
        return {provider:'graphhopper',snapped_waypoints:line(routeRequest.points),paths:[{distance,time,ascend:100,descend:100,
          points:line(path),instructions:[{text:'Synthetic route',distance,time,interval:[0,path.length-1],sign:0}],
          details:{road_class:[[0,path.length-1,'path']],surface:[[0,path.length-1,'compacted']]}}]};
      }};
      const route=createDynamicItineraryRouter({provider:mockProvider,now});
      let found=[],turn=0;
      const request=researchRequest({...testCase,anchor:start.coordinate},{...expect,
        startLocationQuery:name,targetDistanceKm:null,understanding:{wishKinds:expect.wishKinds}},{researchMode:'mapped_places'});
      const plan=await planDynamicResearch(request,{
        search:async(...args)=>{
          found=await sources.search(...args);
          result.found.push(...found.map(p=>p.name));
          return found;
        },
        placeSourceState:sources.state,unavailablePlaceKinds:sources.unavailableKinds,isOutsidePlaceCopy:sources.isOutsideCopy,
        resolve:sources.resolve,enrich:photo.enrich,photo:photo.photo,
        route:async(...args)=>{
          const measured=await route(...args);
          result.routeAttempts.push(measured.reasonCode??'accepted');
          return measured;
        },
        reviewPlan:async()=>scenario==='review_failure'?{unexpected:true}:
          {decision:'complete',summary:'Synthetic fixture assessment.',evidenceIds:[],remainingWishes:[]},
        interact:async()=>{
          if(turn++||scenario==='other_highlight'||!found.length)return {steps:[]};
          return {steps:[{type:'function_call',name:'route_itinerary',id:'fixture-route',arguments:{placeIds:found.map(p=>p.id).sort()}}]};
        }
      },{now});
      result.route='accepted';
      result.streetShare=measuredStreetShare(plan.path);
      result.photo=plan.places.some(p=>p.photo)?'licensed':'missing';
      result.review=`${plan.qualityReview?.reviewedBy}/${plan.qualityReview?.decision}`;
      result.wishes=plan.wishCoverage.items.map(i=>`${i.wish}=${i.status}:${i.reason??'-'}`);
    } catch(error) {
      if(result.geocode==='not_run')result.geocode=error.code??'failure';
      else {
        result.route='rejected';
        result.failure=error.publicResearchReason??error.code??'failure';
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
