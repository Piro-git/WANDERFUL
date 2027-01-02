import {distanceMeters,safeLabel,validCoordinate} from '../dynamicResearch/places.js';
import {routeError} from '../routing/routeErrors.js';

// Changes to a route that already exists. The app sends the line it shows, the
// ordered points on it and one change. The answer is always a complete route
// measured by the routing service, never a line the app put together itself.
export const ROUTE_EDIT_PATH='/api/edit-route';
export const EDIT_LIMITS=Object.freeze({linePoints:20000,points:14,stops:6,vias:6,nights:13,pointsWithNights:22,wordLength:300,
  bodyBytes:786432,maximumMeters:200000,placeRadiusMeters:10000});
export const EDIT_COMMANDS=Object.freeze(['shorter','longer','flatter','woods','reverse']);
// Only for a hike over several days.
export const FEWER_DAYS='fewer_days';
const KINDS=['points','words',...EDIT_COMMANDS,FEWER_DAYS];
const FIELDS=['schemaVersion','locale','activityType','routeType','line','points','openLegs','edit','before'];
// A night is where one day of a longer hike ends and the next one starts.
const POINT_KINDS=['start','stop','via','night','end'];
const plain=value=>value!==null&&typeof value==='object'&&!Array.isArray(value);
const only=(value,required,optional=[])=>plain(value)&&required.every(k=>Object.hasOwn(value,k))&&
  Object.keys(value).every(k=>required.includes(k)||optional.includes(k));

export function validateRouteEdit(body) {
  const need=ok=>{if(!ok)throw routeError('invalid_request');};
  need(only(body,['schemaVersion','locale','activityType','routeType','line','points','edit','before'],FIELDS)&&body.schemaVersion===1&&
    ['de','en'].includes(body.locale)&&['hiking','trailRunning','biking'].includes(body.activityType)&&
    ['loop','pointToPoint'].includes(body.routeType));
  const {line,points,edit,before}=body,openLegs=body.openLegs??[];
  need(Array.isArray(line)&&line.length>=2&&line.length<=EDIT_LIMITS.linePoints&&line.every(p=>Array.isArray(p)&&
    (p.length===2||p.length===3&&(p[2]===null||Number.isFinite(p[2])))&&validCoordinate({longitude:p[0],latitude:p[1]})));
  need(Array.isArray(points)&&points.length>=2&&points.length<=EDIT_LIMITS.pointsWithNights);
  for(const [i,p] of points.entries()) {
    need(only(p,['latitude','longitude','kind','lineIndex'],['moved','id','name','category','town'])&&validCoordinate(p)&&POINT_KINDS.includes(p.kind)&&
      (p.id===undefined||typeof p.id==='string'&&/^[A-Za-z0-9:_.-]{1,80}$/.test(p.id))&&(p.name===undefined||safeLabel(p.name,180))&&
      (p.category===undefined||typeof p.category==='string'&&/^[a-z_]{1,40}$/.test(p.category))&&
      (p.town===undefined||p.kind==='night'&&typeof p.town==='string'&&/^osm:(node|way|relation):[1-9][0-9]{0,18}$/.test(p.town))&&
      Number.isInteger(p.lineIndex)&&p.lineIndex>=0&&p.lineIndex<line.length&&(p.moved===undefined||typeof p.moved==='boolean')&&
      (p.kind==='start')===(i===0)&&(p.kind==='end')===(i===points.length-1)&&(!i||p.lineIndex>=points[i-1].lineIndex));
  }
  const count=kind=>points.filter(p=>p.kind===kind).length;
  const ids=points.flatMap(p=>p.id===undefined?[]:[p.id]);
  need(new Set(ids).size===ids.length);
  need(count('stop')<=EDIT_LIMITS.stops&&count('via')<=EDIT_LIMITS.vias&&count('night')<=EDIT_LIMITS.nights&&
    points.length-count('night')<=EDIT_LIMITS.points&&(!count('night')||body.activityType==='hiking'));
  if(body.routeType==='loop')need(distanceMeters(points[0],points.at(-1))<=1);
  need(Array.isArray(openLegs)&&openLegs.length<points.length&&new Set(openLegs).size===openLegs.length&&
    openLegs.every(i=>Number.isInteger(i)&&i>=0&&i<points.length-1));
  need(only(edit,['kind'],['text'])&&KINDS.includes(edit.kind)&&(edit.kind==='words')===(edit.text!==undefined));
  need(edit.kind!==FEWER_DAYS||count('night')>0);
  if(edit.kind==='words')need(typeof edit.text==='string'&&safeLabel(edit.text.trim(),EDIT_LIMITS.wordLength));
  need(only(before,['distanceMeters','ascentMeters'],['hikeRating','durationSeconds'])&&
    (before.durationSeconds===undefined||Number.isFinite(before.durationSeconds)&&before.durationSeconds>=10&&before.durationSeconds<=864000)&&
    Number.isFinite(before.distanceMeters)&&before.distanceMeters>=10&&before.distanceMeters<=EDIT_LIMITS.maximumMeters*2&&
    Number.isFinite(before.ascentMeters)&&before.ascentMeters>=0&&before.ascentMeters<=30000&&
    (before.hikeRating===undefined||Number.isInteger(before.hikeRating)&&before.hikeRating>=0&&before.hikeRating<=6));
  const crow=points.slice(1).reduce((sum,p,i)=>sum+distanceMeters(points[i],p),0);
  if(crow>EDIT_LIMITS.maximumMeters)throw routeError('route_distance_limit');
  return {locale:body.locale,activityType:body.activityType,routeType:body.routeType,
    line:line.map(p=>[p[0],p[1],p[2]??null]),
    // A loop ends exactly where it starts.
    points:points.map((p,i)=>({latitude:p.latitude,longitude:p.longitude,...(body.routeType==='loop'&&i===points.length-1
      ?{latitude:points[0].latitude,longitude:points[0].longitude}:{}),kind:p.kind,lineIndex:p.lineIndex,
      ...(p.moved?{moved:true}:{}),...(p.id===undefined?{}:{id:p.id}),...(p.name===undefined?{}:{name:p.name}),...(p.category===undefined?{}:{category:p.category}),
      ...(p.town===undefined?{}:{town:p.town})})),
    openLegs:[...openLegs],edit:edit.kind==='words'?{kind:'words',text:edit.text.trim()}:{kind:edit.kind},before:{...before}};
}

// One routing answer for a change by hand, up to five for a command. Words are
// read once by the language model and then run as one or two commands.
export const editCost=kind=>kind==='points'||kind==='reverse'?2:kind==='words'?6:4;
