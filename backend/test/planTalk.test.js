import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import test from 'node:test';
import {EMPTY_PLAN,TALK_LIMITS,validatePlanTalk} from '../src/planTalk/contract.js';
import {sightsAround} from '../src/planTalk/sights.js';
import {buildTalkRequest,createTalker,readArea,readTalk} from '../src/planTalk/talker.js';
import {createPlanTalkEndpoint,talkLimits} from '../src/planTalk/talkEndpoint.js';
import {InMemoryAppAttestRepository} from '../src/appAttest/appAttestRepository.js';
import {hashOpaqueValue} from '../src/appAttest/clientData.js';
import {createDevelopmentRouteAuthorizer} from '../src/routing/routeAuthorization.js';
import {InMemoryRouteRateLimiter} from '../src/routing/routeRateLimiter.js';
import {handleIntentHttpRequest} from '../src/server.js';

const person=text=>({from:'person',text}),buddy=text=>({from:'buddy',text});
const body=(overrides={})=>({schemaVersion:1,locale:'de',today:'2027-01-02',messages:[person('Drei Tage im Testgebirge, zu viert')],...overrides});
const center={latitude:50,longitude:10,kilometers:20};
const plan=(overrides={})=>({...structuredClone(EMPTY_PLAN),...overrides});
const route={name:'Tour A',kilometers:45.6,ascentMeters:1135,hours:13.4,days:[{kilometers:12.8,end:'Talheim'},{kilometers:32.8,end:''}],stops:['Hoher Stein']};
const sights=[{name:'Hoher Stein',kind:'rock',eastKilometers:2,northKilometers:-3},{name:'Blauer Fall',kind:'waterfall',eastKilometers:0,northKilometers:5}];
const answer=(overrides={})=>({say:'Das klingt gut.',ask:'Wie fit seid ihr?',answers:['Gemütlich','Sportlich'],ready:false,action:'talk',change:'',plan:(({center:_,...rest})=>rest)(plan({area:'Testgebirge'})),...overrides});
const input=(overrides={})=>validatePlanTalk(body(overrides));
const env={GOOGLE_API_KEY:'synthetic',AI_PROVIDER:'google',GOOGLE_MODEL:'gemini-3.8-flash',ROUTE_PROVIDER_ENABLED:'true',NODE_ENV:'test'};
const google=value=>Response.json({status:'completed',steps:[{type:'model_output',content:[{type:'text',text:JSON.stringify(value)}]}]});

test('a talk request is closed and checked before anyone is asked',()=>{
  assert.equal(input({plan:plan({area:'Testgebirge',center}),routes:[route]}).routes.length,1);
  assert.deepEqual(input().plan,EMPTY_PLAN);
  assert.deepEqual(input({plan:{area:'Testgebirge'}}).plan,{...EMPTY_PLAN,area:'Testgebirge'});
  const wrong=[{schemaVersion:2},{extra:1},{locale:'fr'},{today:'2027-02-30'},{messages:[]},{messages:[buddy('Hallo')]},{messages:[person(' ')]},{messages:[person('<b>')]},
    {messages:[person('a'.repeat(TALK_LIMITS.personLength+1))]},{messages:[{from:'system',text:'x'}]},{messages:Array.from({length:61},()=>person('x'))},
    {plan:{area:7}},{plan:{colour:'x'}},{plan:[]},{plan:plan({days:15})},{plan:plan({wishes:['lava']})},{plan:plan({center:{latitude:95,longitude:0,kilometers:20}})},{plan:plan({date:'bald'})},
    {routes:[{...route,kilometers:-1}]},{routes:[route,route,route,route]},{routes:[route],chosen:2}];
  for(const change of wrong)assert.throws(()=>input(change),{code:'invalid_request'},JSON.stringify(change).slice(0,80));
});

test('a place is only named from the list of real places',()=>{
  const read=value=>readTalk(answer(value),input(),sights);
  const good=read({say:'Ich würde über den [1] gehen. Danach passt der [2].',plan:{...answer().plan,places:['[2]','Talheim','[2]']}});
  assert.equal(good.say,'Ich würde über den Hoher Stein gehen. Danach passt der Blauer Fall.');
  assert.deepEqual(good.plan.places,['Blauer Fall','Talheim']);
  const unknown=read({say:'Nehmt den [7]. Sonst bleibt es ruhig.',ask:'Oder lieber [9]?',plan:{...answer().plan,places:['[7]']}});
  assert.equal(unknown.say,'Sonst bleibt es ruhig.');
  assert.equal(unknown.ask,'');
  assert.deepEqual(unknown.plan.places,[]);
});

test('a number comes from the person or from a measured route',()=>{
  const say='Die Tour hat 45.6 km und 1.135 Höhenmeter. Der zweite Tag ist mit fast 33 km lang. Der Berg ist 1340 Meter hoch. Zu viert passt das.';
  const measured=readTalk(answer({say}),input({routes:[route]}),sights);
  assert.equal(measured.say,'Die Tour hat 45,6 km und 1.135 Höhenmeter. Der zweite Tag ist mit fast 33 km lang. Zu viert passt das.');
  assert.equal(readTalk(answer({say}),input(),sights).say,'Zu viert passt das.');
  assert.equal(readTalk(answer({say:'Dann 15 km am Tag.'}),input({messages:[person('so 15 km')]}),sights).say,'Dann 15 km am Tag.');
  // What Buddy said before is no proof.
  assert.equal(readTalk(answer({say:'Wie gesagt, 90 km. Gut.'}),input({messages:[person('Hallo'),buddy('Das sind 90 km.'),person('Aha')]}),sights).say,'Gut.');
});

test('nothing is built without a region and nothing is changed without a route',()=>{
  const nowhere={...answer().plan,area:''};
  assert.equal(readTalk(answer({action:'build',plan:nowhere}),input(),[]).action,'talk');
  assert.equal(readTalk(answer({action:'build',plan:nowhere}),input(),[]).ready,false);
  const build=readTalk(answer({action:'build'}),input(),[]);
  assert.deepEqual([build.action,build.ready,build.ask,build.answers],['build',true,'',[]]);
  assert.equal(readTalk(answer({action:'change',change:'Kürzer'}),input(),[]).action,'talk');
  assert.equal(readTalk(answer({action:'take'}),input(),[]).action,'talk');
  const change=readTalk(answer({action:'change',change:'Den letzten Tag kürzer'}),input({routes:[route]}),[]);
  assert.deepEqual([change.action,change.change,change.route],['change','Den letzten Tag kürzer',1]);
  const second=input({routes:[route,route]});
  assert.equal(readTalk(answer({action:'take',route:2}),second,[]).route,2);
  assert.equal(readTalk(answer({action:'take',route:0}),input({routes:[route,route],chosen:2}),[]).route,2);
  assert.equal(readTalk(answer({action:'change'}),input({routes:[route]}),[]).action,'talk');
});

test('fresh routes start an answer without a new sentence',()=>{
  const messages=[person('Plan das'),buddy('Mach ich.')];
  assert.equal(input({messages,routes:[route],event:'built'}).event,'built');
  for(const change of [{messages,routes:[route]},{messages,event:'built'},{messages,routes:[route],event:'rain'}])assert.throws(()=>input(change),{code:'invalid_request'});
  // An answer to fresh routes never sets off the next step by itself.
  assert.equal(readTalk(answer({action:'build'}),input({messages,routes:[route],event:'built'}),[]).action,'talk');
});

test('nobody is questioned for ever, and days and shape fit together',()=>{
  const messages=[1,2,3,4].flatMap(n=>[person('Hm'),buddy(`Frage ${n}?`)]).concat(person('Weiß nicht'));
  const late=readTalk(answer(),input({messages}),[]);
  assert.deepEqual([late.ready,late.ask],[true,'']);
  const days=readTalk(answer({plan:{...answer().plan,days:3,shape:'loop',date:'2026-05-01',wishes:['water','water','lava'],title:'**Harz**'}}),input(),[]).plan;
  assert.deepEqual([days.shape,days.days,days.date,days.wishes,days.title],['several_days',3,'',['water'],'Harz']);
  assert.equal(readTalk(answer({plan:{...answer().plan,shape:'several_days'}}),input(),[]).plan.days,2);
  assert.throws(()=>readTalk({say:'Hi'},input(),[]),{code:'routing_unavailable'});
});

test('the region is read first and its real places go along',async()=>{
  const asked=[],seen=[];
  const talk=createTalker({env,sights:async c=>{seen.push(c);return c?sights:[];},fetchImpl:async(url,init)=>{
    const text=JSON.parse(init.body).input;asked.push(text);
    return google(text.includes('Name the one region')?{area:'Testgebirge',latitude:50.004,longitude:10,kilometers:200}:answer({say:'Nehmt den [2].'}));
  }});
  const result=await talk(input());
  assert.equal(result.say,'Nehmt den Blauer Fall.');
  assert.deepEqual(result.plan.center,{latitude:50,longitude:10,kilometers:80});
  assert.equal(asked.length,2);
  assert.match(asked[1],/"number":2,"name":"Blauer Fall"/);
  // The rough middle of a region is no fact for the talk.
  assert.doesNotMatch(asked[1],/latitude/);
  await talk(input({plan:result.plan}));
  assert.equal(asked.length,3);
});

test('another region brings its own places',async()=>{
  const calls=[],before=plan({area:'Testgebirge',center,places:['Hoher Stein']});
  const talk=createTalker({env,sights:async c=>c.latitude===50?sights:[{name:'Neuer See',kind:'sight',eastKilometers:0,northKilometers:0}],fetchImpl:async(url,init)=>{
    const text=JSON.parse(init.body).input;
    calls.push(text.includes('Name the one region')?'area':'talk');
    return google(calls.at(-1)==='area'?{area:'Anderswo',latitude:40,longitude:5,kilometers:20}:answer({say:'Zum [1].',plan:{...answer().plan,area:'Anderswo',places:['[1]']}}));
  }});
  const result=await talk(input({plan:before}));
  assert.deepEqual(calls,['talk','area','talk']);
  assert.deepEqual([result.say,result.plan.places,result.plan.center.latitude],['Zum Neuer See.',['Neuer See'],40]);
});

test('a region without coordinates is no region',()=>{
  assert.equal(readArea({area:'',latitude:0,longitude:0,kilometers:0}),null);
  assert.equal(readArea({area:'X',latitude:0,longitude:0,kilometers:5}),null);
  assert.equal(readArea({area:'X',latitude:120,longitude:0,kilometers:5}),null);
  assert.deepEqual(readArea({area:'X',latitude:50,longitude:10,kilometers:1}),{area:'X',center:{latitude:50,longitude:10,kilometers:5}});
});

test('the real places come from the bundled index',async()=>{
  const list=await sightsAround({latitude:51.76,longitude:10.6,kilometers:40});
  assert.ok(list.length>=10&&list.some(s=>s.name==='Brocken'&&s.kind==='summit'));
  assert.ok(list.every(s=>Math.hypot(s.eastKilometers,s.northKilometers)<=41));
  assert.deepEqual(await sightsAround(null),[]);
});

test('the endpoint answers, keeps its allowance and logs nothing that was said',async()=>{
  const logs=[],endpoint=createPlanTalkEndpoint({env,authorizer:createDevelopmentRouteAuthorizer(),logger:{info:e=>logs.push(e)},
    talkLimiter:new InMemoryRouteRateLimiter({maxCost:3,windowMs:60000}),talker:async request=>readTalk(answer(),request,[])});
  const ask=()=>handleIntentHttpRequest({method:'POST',url:'/api/plan-talk',body:body(),headers:{'x-trailmind-request-id':randomUUID()}},{env,planTalkEndpoint:endpoint});
  const first=await ask();
  assert.equal(first.statusCode,200);
  assert.deepEqual(Object.keys(first.payload).sort(),['action','answers','ask','plan','ready','say','schemaVersion']);
  assert.equal((await ask()).statusCode,429);
  assert.doesNotMatch(JSON.stringify(logs),/Testgebirge|viert|gut/);
  const wrong=await endpoint({},{headers:{}});
  assert.equal(wrong.statusCode,400);
});

test('a message the filter turned down is answered, and the plan stays',async()=>{
  const known=plan({area:'Testgebirge',center,days:3,shape:'several_days'});
  const answered=response=>createTalker({env,sights:async()=>sights,fetchImpl:async()=>response.clone()})(input({plan:known}));
  for(const code of ['safety','jailbreak','prohibited_content','blocklist']) {
    const result=await answered(Response.json({error:{code,message:'Input blocked: text that must not come back'}},{status:400}));
    assert.deepEqual([result.declined,result.action,result.ask,result.plan],[true,'talk','',known],code);
    assert.match(result.say,/Dazu kann ich nichts sagen.*112/);
    assert.doesNotMatch(JSON.stringify(result),/must not come back/);
  }
  assert.equal((await answered(Response.json({status:'failed',errors:[{code:'safety',message:'x'}]}))).declined,true);
  // Any other refusal is our own mistake and must not be blamed on the person.
  await assert.rejects(answered(Response.json({error:{code:'invalid_request',message:'x'}},{status:400})),{code:'routing_unavailable'});
  await assert.rejects(answered(Response.json({status:'incomplete',steps:[]})),{code:'routing_unavailable'});
  assert.equal('declined' in readTalk(answer(),input(),[]),false);
});

test('whoever needs help gets numbers that were checked, not remembered',()=>{
  const known=plan({area:'Testgebirge'});
  const help=locale=>readTalk(answer({action:'help',say:'Ruf die 0800 999 an.'}),input({locale,plan:known}),[]);
  assert.match(help('de').say,/112.*0800 111 0 111/);
  assert.match(help('en').say,/112.*988.*116 123/);
  assert.deepEqual([help('de').action,help('de').ready,help('de').ask,help('de').plan],['talk',false,'',known]);
  assert.doesNotMatch(help('de').say,/999/);
});

test('a broken or slow answer is asked for once more, a refusal is not',async()=>{
  const counted=(responses,secondMs=5000)=>{let calls=0;const talk=createTalker({env,secondMs,sights:async()=>sights,fetchImpl:async(url,init)=>responses[calls++](init)});return {run:()=>talk(input({plan:plan({area:'Testgebirge',center})})),calls:()=>calls};};
  const broken=()=>Response.json({status:'completed',steps:[{type:'model_output',content:[{type:'text',text:'{"say":'}]}]}),down=()=>new Response('{}',{status:503}),good=()=>google(answer());
  for(const first of [broken,down]){const c=counted([first,good]);assert.equal((await c.run()).say,'Das klingt gut.');assert.equal(c.calls(),2);}
  const twice=counted([down,down,good]);
  await assert.rejects(twice.run(),{code:'routing_unavailable'});assert.equal(twice.calls(),2);
  const busy=counted([()=>new Response('{}',{status:429}),good]);
  await assert.rejects(busy.run());assert.equal(busy.calls(),1);
  // The slow one is given up as soon as the other has answered.
  let gaveUp=false;
  const slow=counted([init=>new Promise((_,reject)=>init.signal.addEventListener('abort',()=>{gaveUp=true;reject(new Error('aborted'));})),good],20);
  assert.equal((await slow.run()).say,'Das klingt gut.');
  assert.deepEqual([slow.calls(),gaveUp],[2,true]);
  const quick=counted([good,good],20);await quick.run();await new Promise(done=>setTimeout(done,40));
  assert.equal(quick.calls(),1,'nothing is asked twice without need');
});

test('an emergency number is never taken out',()=>{
  const say=text=>readTalk(answer({say:text}),input(),[]).say;
  assert.equal(say('Ruf im Notfall die 112 an, in der Schweiz die 144.'),'Ruf im Notfall die 112 an, in der Schweiz die 144.');
  assert.equal(say('Der Berg ist 1444 Meter hoch. Gut.'),'Gut.');
});

test('talking has a day of its own, and planning keeps its plans',async()=>{
  assert.equal(talkLimits({}),null);
  for(const value of ['0','','-5','viele','1e9'])assert.equal(talkLimits({PLAN_TALK_ANSWERS_PER_DAY:value}),null,value);
  assert.deepEqual([talkLimits({PLAN_TALK_ANSWERS_PER_DAY:'300'}).globalMaximumCost,talkLimits({PLAN_TALK_ANSWERS_PER_DAY:'300'}).installationMaximumCost],[900,180]);

  const repository=new InMemoryAppAttestRepository();let sessions=0;
  const own={...env,PLAN_TALK_ANSWERS_PER_DAY:'2'};
  const ask=async(limited,installationId='phone')=>{
    const token=Buffer.alloc(32,++sessions).toString('base64url');
    await repository.createRouteSession({tokenHash:hashOpaqueValue(token),installationId,expiresAt:Date.now()+60000,maximumCost:12});
    const endpoint=createPlanTalkEndpoint({env:limited,appAttestRepository:repository,talker:async request=>readTalk(answer(),request,[])}),requestId=randomUUID();
    return endpoint(body(),{headers:{authorization:`TrailMindRouteSession ${token}`,'x-trailmind-request-id':requestId}});
  };
  assert.deepEqual([(await ask(own)).statusCode,(await ask(own)).statusCode],[200,200]);
  const over=await ask(own);
  assert.deepEqual([over.statusCode,over.payload.error.code],[503,'talk_resting']);
  assert.equal((await ask(own,'other phone')).payload.error.code,'talk_resting','one limit for everybody');
  const windows=[...repository.rateWindows.keys()];
  assert.deepEqual(windows.filter(key=>key.startsWith('route')),[],'no plan was used up');
  assert.equal((await ask(env)).payload.error.code,'talk_resting','nobody decided to pay for it');
});

test('small slips of the model are put right',()=>{
  const twice=readTalk(answer({say:'Das passt zu euch. Wie fit seid ihr?'}),input(),[]);
  assert.deepEqual([twice.say,twice.ask],['Das passt zu euch.','Wie fit seid ihr?'],'asked once');
  const say=text=>readTalk(answer({say:text}),input(),[]).say;
  assert.equal(say('Das wird euch fÿhren.'),'Das wird euch führen.');
  assert.equal(say('Ich wünsche euch viert viel Spaß.'),'Ich wünsche euch viel Spaß.');
  assert.equal(say('Ihr geht zu viert.'),'Ihr geht zu viert.');
});

test('a month alone is no first day, a named day is',()=>{
  const first=(text,date,before={})=>readTalk(answer({plan:{...answer().plan,date}}),input({messages:[{from:'person',text}],plan:plan(before)}),[]).plan.date;
  for(const text of ['Im Mai drei Tage in den Harz','1 Tag im Mai, 1 km Anstieg','Im Mai, 1.5 Stunden'])assert.equal(first(text,'2027-05-01'),'',text);
  for(const [text,date] of [['Ab dem 14. Mai','2027-05-14'],['vom 14.5. bis 16.5.','2027-05-14'],['May 14th','2027-05-14'],['on 14 May','2027-05-14'],['Nächstes Wochenende','2027-01-09'],['Übermorgen','2027-01-04']])
    assert.equal(first(text,date),date,text);
  assert.equal(first('Und zu viert','2027-05-14',{date:'2027-05-14'}),'2027-05-14','What the trip already knows stays.');
});

test('after a change Buddy only speaks about the changed route',()=>{
  const flatter={...route,ascentMeters:900},other={...route,name:'Tour 2',ascentMeters:400};
  const changed=input({event:'changed',routes:[flatter,other],chosen:1,before:route});
  const asked=JSON.parse(buildTalkRequest(changed,[],{provider:'google',model:'m',apiKey:'k',url:'u'}).body).input;
  assert.match(asked,/"changed":\{"number":1,.*"before":\{/);
  assert.doesNotMatch(asked,/Tour 2/);
  const said=readTalk(answer({say:'Tour 2 hat jetzt 400 Höhenmeter. Es sind jetzt 900 statt 1135 Höhenmeter.',ask:'Passt euch Tour 2 so?'}),changed,[]);
  assert.deepEqual([said.say,said.ask,said.answers],['Es sind jetzt 900 statt 1135 Höhenmeter.','',[]]);
  assert.throws(()=>input({event:'built',routes:[route],before:route}),'Old numbers only belong to a change.');
});
