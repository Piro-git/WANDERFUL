import test from 'node:test';
import assert from 'node:assert/strict';
import {bikeAssistFromPrompt,bikeTypeFromPrompt,promptNamesCycling,resolvedBikeType} from '../src/routing/cycling/bikeType.js';
import {sanitizeIntent} from '../src/parseIntent.js';
import {validateDynamicRequest} from '../src/dynamicResearch/contract.js';

test('bike types come from the words the user wrote', () => {
  for(const [prompt,type] of [['Rennradrunde ab Girona, 80 km','road'],['60 km road ride loop from Boulder','road'],
    ['Gravel-Runde ab Potsdam','gravel'],['Gravel-Rennrad Tour','gravel'],['MTB-Runde ab Braunlage','mtb'],
    ['Mountainbike tour','mtb'],['Mit dem Trekkingrad an der Elbe','touring'],['Radtour um Münster',null],['Radreise an der Donau','touring'],
    ['40 km bike loop from Utrecht',null],['Mit dem Rad nach Pirna',null]])
    assert.equal(bikeTypeFromPrompt(prompt),type,prompt);
});

test('e-bikes are a modifier, not a type', () => {
  assert.equal(bikeAssistFromPrompt('E-Bike Tour ab Lindau'),true);
  assert.equal(bikeAssistFromPrompt('Pedelec-Runde'),true);
  assert.equal(bikeAssistFromPrompt('E-MTB Runde'),true);
  assert.equal(bikeTypeFromPrompt('E-MTB Runde'),'mtb');
  assert.equal(bikeAssistFromPrompt('Rennradrunde'),false);
});

test('cycling words are recognised without counting a Trekkingtour as a ride', () => {
  for(const prompt of ['Rennradrunde ab Girona','Gravel loop from Arnhem','mit dem Rad nach Pirna','E-Bike Tour','Velotour am See','cycling day'])
    assert.ok(promptNamesCycling(prompt),prompt);
  for(const prompt of ['Trekkingtour in den Alpen','Wanderung zum Brocken','Radweg-freie Wanderung'.replace('Radweg-freie ','')])
    assert.ok(!promptNamesCycling(prompt),prompt);
});

test('the prompt wins over the model and only biking keeps a bike type', () => {
  assert.equal(resolvedBikeType('biking','touring','Rennradrunde'),'road');
  assert.equal(resolvedBikeType('biking','gravel','40 km bike loop'),'gravel');
  assert.equal(resolvedBikeType('biking','fixie','40 km bike loop'),null);
  assert.equal(resolvedBikeType('hiking','road','Rennradrunde'),null);
});

const raw=(activityType,extra={})=>({activityType,routeType:'loop',startLocationQuery:'Girona',endLocationQuery:null,regionQuery:null,
  targetDistanceKm:80,targetDurationMinutes:null,difficulty:null,desiredFeatures:[],avoidFeatures:[],transportMode:null,
  rawPrompt:'x',parserSource:'remoteAI',confidence:0.9,understanding:{},...extra});

test('sanitized intents carry bikeType and bikeAssist only for biking', () => {
  const road=sanitizeIntent(raw('biking',{bikeType:'touring',bikeAssist:false}),'E-Rennradrunde ab Girona, 80 km');
  assert.equal(road.bikeType,'road');assert.equal(road.bikeAssist,true);
  const plain=sanitizeIntent(raw('biking',{bikeType:null,bikeAssist:null}),'Radrunde ab Girona, 80 km');
  assert.equal(plain.bikeType,null);assert.equal(plain.bikeAssist,false);
  const hike=sanitizeIntent(raw('hiking',{bikeType:'road',bikeAssist:true}),'Wanderung ab Girona');
  assert.ok(!('bikeType' in hike)&&!('bikeAssist' in hike));
});

const request=intent=>({schemaVersion:3,parserSource:'remoteAI',prompt:'Rennradrunde ab Girona',locale:'de',plannedStartAt:null,
  researchMode:'mapped_places',anchor:{latitude:41.98,longitude:2.82},end:null,
  intent:{activityType:'biking',routeType:'loop',targetDistanceKm:80,difficulty:null,...intent},
  constraints:{maximumDistanceKm:null,maximumDurationMinutes:null,maximumElevationGainMeters:null,hardAvoidances:[]}});

test('the research contract accepts the bike fields and keeps older clients valid', () => {
  assert.doesNotThrow(()=>validateDynamicRequest(request({})));
  assert.equal(validateDynamicRequest(request({bikeType:'gravel',bikeAssist:true})).intent.bikeType,'gravel');
  assert.doesNotThrow(()=>validateDynamicRequest(request({bikeType:null,bikeAssist:null})));
  assert.throws(()=>validateDynamicRequest(request({bikeType:'fixie'})));
  assert.throws(()=>validateDynamicRequest(request({bikeAssist:'yes'})));
  assert.throws(()=>validateDynamicRequest({...request({bikeType:'road'}),intent:{...request({}).intent,activityType:'hiking',bikeType:'road'}}));
});

test('a negated bike word names what the rider avoids, not the bike', () => {
  assert.equal(bikeTypeFromPrompt('Rennradrunde ab Köln, kein Gravel'), 'road');
  assert.equal(bikeTypeFromPrompt('Gravel tour without road bike traffic'), 'gravel');
  assert.equal(bikeTypeFromPrompt('MTB-freie Rennradtour'), 'road');
  assert.equal(bikeTypeFromPrompt('Radtour, keine Singletrails'), null);
  assert.equal(bikeTypeFromPrompt('MTB Tour, kein Asphalt'), 'mtb');
  assert.equal(promptNamesCycling('Wanderung ohne MTB-Strecken'), false);
  assert.equal(promptNamesCycling('Trekkingrad Tour ohne Schotter'), true);
  assert.equal(promptNamesCycling('Trekkingtour im Harz'), false);
});

test('a walk that mentions cycle paths or excludes bikes stays a walk', () => {
  assert.equal(promptNamesCycling('Wanderung am Elberadweg, 12 km'), false);
  assert.equal(promptNamesCycling('Spaziergang ohne Fahrradverkehr'), false);
  assert.equal(promptNamesCycling('Radtour an der Elbe'), true);
  assert.equal(bikeAssistFromPrompt('Radtour ohne E-Bike'), false);
  assert.equal(bikeAssistFromPrompt('E-Bike Tour im Allgäu'), true);
});
