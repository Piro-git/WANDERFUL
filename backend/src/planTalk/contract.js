import {safeLabel,validCoordinate} from '../dynamicResearch/places.js';
import {routeError} from '../routing/routeErrors.js';

// A conversation with Buddy before a big tour, and about its result. The app keeps the
// conversation and sends it along; the server stores nothing. What comes back is one short
// answer and the plan agreed so far. A route is only ever built by the usual planning.
export const PLAN_TALK_PATH='/api/plan-talk';
export const PLAN_TALK_COST=3;
export const TALK_LIMITS=Object.freeze({messages:60,remembered:18,personLength:600,buddyLength:900,places:8,wishes:5,answers:4,bodyBytes:65536});
// Something happened that nobody typed: fresh routes lie there, or one was changed.
export const EVENTS=Object.freeze(['built','changed']);
export const SHAPES=Object.freeze(['open','loop','one_way','several_days']);
export const ACTIVITIES=Object.freeze(['hiking','trailRunning','biking']);
export const EFFORTS=Object.freeze(['open','easy','moderate','hard']);
export const LODGINGS=Object.freeze(['open','hotel','hostel','hut','campsite']);
export const WISHES=Object.freeze(['forest','water','viewpoint','quiet','food']);
// `open` means nobody has said anything about it yet.
export const EMPTY_PLAN=Object.freeze({title:'',area:'',center:null,start:'',finish:'',shape:'open',activity:'hiking',days:0,kilometers:0,effort:'open',people:0,
  lodging:'open',wishes:Object.freeze([]),places:Object.freeze([]),note:'',date:''});

const plain=value=>value!==null&&typeof value==='object'&&!Array.isArray(value);
const only=(value,required,optional=[])=>plain(value)&&required.every(k=>Object.hasOwn(value,k))&&
  Object.keys(value).every(k=>required.includes(k)||optional.includes(k));
const text=(value,maximum)=>typeof value==='string'&&(value===''||safeLabel(value,maximum)!==null);
const between=(value,low,high)=>Number.isFinite(value)&&value>=low&&value<=high;
export const isDate=value=>/^20\d\d-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])$/.test(value)&&new Date(value+'T12:00:00Z').toISOString().slice(0,10)===value;
const list=(value,maximum,fits)=>Array.isArray(value)&&value.length<=maximum&&value.every(fits)&&new Set(value).size===value.length;

export const isPlan=plan=>only(plan,Object.keys(EMPTY_PLAN))&&text(plan.title,60)&&text(plan.area,80)&&
  (plan.center===null||only(plan.center,['latitude','longitude','kilometers'])&&validCoordinate(plan.center)&&between(plan.center.kilometers,5,80))&&
  text(plan.start,80)&&text(plan.finish,80)&&SHAPES.includes(plan.shape)&&ACTIVITIES.includes(plan.activity)&&Number.isInteger(plan.days)&&between(plan.days,0,14)&&
  between(plan.kilometers,0,100)&&EFFORTS.includes(plan.effort)&&Number.isInteger(plan.people)&&between(plan.people,0,20)&&LODGINGS.includes(plan.lodging)&&
  list(plan.wishes,TALK_LIMITS.wishes,w=>WISHES.includes(w))&&list(plan.places,TALK_LIMITS.places,p=>p!==''&&text(p,80))&&text(plan.note,160)&&
  (plan.date===''||typeof plan.date==='string'&&isDate(plan.date));

const isRoute=route=>only(route,['name','kilometers','ascentMeters','hours','days','stops'])&&text(route.name,120)&&between(route.kilometers,0.1,400)&&
  between(route.ascentMeters,0,30000)&&between(route.hours,0.1,300)&&
  Array.isArray(route.days)&&route.days.length<=14&&route.days.every(d=>only(d,['kilometers','end'])&&between(d.kilometers,0,200)&&text(d.end,120))&&
  Array.isArray(route.stops)&&route.stops.length<=8&&route.stops.every(s=>s!==''&&text(s,180));

export function validatePlanTalk(body) {
  const need=ok=>{if(!ok)throw routeError('invalid_request');};
  need(only(body,['schemaVersion','locale','today','messages'],['plan','routes','chosen','event','before'])&&body.schemaVersion===1&&['de','en'].includes(body.locale)&&
    typeof body.today==='string'&&isDate(body.today));
  const {messages,event=null}=body,plan={...EMPTY_PLAN,...plain(body.plan)?body.plan:{}},routes=body.routes??[],chosen=body.chosen??1,before=body.before??null;
  need(Array.isArray(messages)&&Array.isArray(routes)&&messages.length>0&&messages.length<=TALK_LIMITS.messages&&(event?EVENTS.includes(event)&&routes.length>0:messages.at(-1)?.from==='person')&&messages.every(m=>
    only(m,['from','text'])&&['person','buddy'].includes(m.from)&&typeof m.text==='string'&&m.text.trim()!==''&&
    m.text.length<=(m.from==='person'?TALK_LIMITS.personLength:TALK_LIMITS.buddyLength)&&!/[\u0000-\u0009\u000b-\u001f\u007f<>]/.test(m.text)));
  need((body.plan===undefined||plain(body.plan))&&isPlan(plan)&&routes.length<=3&&routes.every(isRoute)&&Number.isInteger(chosen)&&chosen>=1&&chosen<=Math.max(1,routes.length)&&
    // The numbers the changed route had before, so that nobody has to guess what the change brought.
    (before===null||event==='changed'&&isRoute(before)));
  return {locale:body.locale,today:body.today,messages:messages.map(({from,text})=>({from,text:text.trim()})),plan,routes,chosen,event,before};
}
