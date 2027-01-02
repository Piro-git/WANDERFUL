import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {multiDayCountOrNull, parseIntentEndpoint, sanitizeIntent, statedDailyKilometers, statedDurationDays, statesSingleDay} from '../src/parseIntent.js';
import {intentJsonSchema} from '../src/intentSchema.js';
import {wantsRouteStays} from '../src/dynamicResearch/routeStays.js';

// The same day-hike prompts are pinned in TrailMindTests/TypedMultiDayTests.swift. Whatever day
// count the model returns, each must plan as on main or, at worst, ask "multi-day or day route?"
// once: the app asks whenever a day count meets one-day signals (a loop, <= 60 km, <= 12 h).
// Each entry: prompt, the model's route shape, and its target distance in km.
const DAY_HIKE_PROMPTS = [
  ['Wir sind 3 Tage im Harz, plane eine 12 km Runde ab Wernigerode', 'loop', 12],
  ['Ich habe 3 Tage Urlaub, heute eine 15 km Runde ab Ilsenburg', 'loop', 15],
  ['Seit 3 Tagen im Harz, heute 10 km Runde ab Schierke', 'loop', 10],
  ["We're in the Lake District for 4 days, 10 km loop from Ambleside", 'loop', 10],
  ['I hiked 3 days ago, today an easy 8 km loop from Boulder', 'loop', 8],
  ['Rundwanderung ab Ilsenburg, die letzten 2 Tage war es nass', 'loop', null],
  ['2-Tages-Ticket Bus, 10 km Runde ab Oberstdorf', 'loop', 10],
  ['15 km Runde ab Ilsenburg, wie wird das 3-Tage-Wetter?', 'loop', 15],
  ['Nach einem zweitägigen Festival eine entspannte 8 km Runde ab Bad Harzburg', 'loop', 8],
  ['In about 3 days, a hike from Keswick to Grasmere', 'pointToPoint', null],
  ['1.5 days hiking from Keswick to Grasmere', 'pointToPoint', null],
  ['Wir sind 3 Tage im Harz, plane eine Wanderung von Ilsenburg nach Schierke', 'pointToPoint', null],
  ['Ich habe 3 Tage Urlaub, heute von Ilsenburg zum Brocken', 'pointToPoint', null],
  ["We're in the Lake District for 4 days, hike from Ambleside to Grasmere", 'pointToPoint', null],
  ['Seit 3 Tagen im Harz, von Ilsenburg nach Schierke', 'pointToPoint', null],
  ['Wir haben 1,5 Tage, Wanderung von Ilsenburg nach Schierke', 'pointToPoint', null],
  ['Nach dem 3-Tage-Wetter: von Ilsenburg zum Brocken', 'pointToPoint', null],
  // Review round 3.
  ['2 Tage später wandern wir weiter jetzt will ich nur eine 12 km Runde ab Ilsenburg', 'loop', 12],
  ['I did a 3-day hike last week, give me an 8 km loop from Boulder', 'loop', 8],
  ['Check the 3-day hiking forecast and plan a 10 km loop from Keswick', 'loop', 10],
  ['1/2 days of hiking from Keswick to Grasmere', 'pointToPoint', null],
  ['In 3 Tagen eine 15 km Runde ab Ilsenburg', 'loop', 15]
];

// Genuine multi-day requests, pinned in TypedMultiDayTests.swift as well. Each reaches the
// multi-day flow, or the one question when the model also reads one-day signals.
const MULTI_DAY_PROMPTS = [
  ['Rennsteig in 3 Tagen wandern', 3],
  ['Zwei Übernachtungen, von Eisenach nach Blankenstein wandern', 3],
  ['A 4-day trek from Keswick to Fort William', 4],
  ['Weekend hut-to-hut loop in the Alps', 2],
  ['3 Tage von Eisenach nach Blankenstein wandern', 3],
  ['Mehrtägige Wanderung auf dem Rennsteig, 3 Tage', 3]
];

const raw = (prompt, extra = {}) => ({
  activityType: 'hiking', routeType: null, startLocationQuery: null, endLocationQuery: null, regionQuery: null,
  targetDistanceKm: null, targetDurationMinutes: null, difficulty: null, desiredFeatures: [], avoidFeatures: [],
  transportMode: null, rawPrompt: prompt, parserSource: 'remoteAI', confidence: 0.35,
  understanding: {namedTrails: ['Rennsteig']}, ...extra
});

test('the model schema carries a nullable day count of at least two days', () => {
  assert.ok(intentJsonSchema.required.includes('durationDays'));
  assert.deepEqual(intentJsonSchema.properties.durationDays,
    {anyOf: [{type: 'number', minimum: 2, maximum: 30}, {type: 'null'}]});
});

test('a multi-day reading is kept as whole days and only on multi-day intents', () => {
  const prompt = 'Mehrtägige Wanderung auf dem Rennsteig, 3 Tage';
  assert.equal(sanitizeIntent(raw(prompt, {durationDays: 3}), prompt).durationDays, 3);
  // Older readings without the field, single days and fractions leave the response unchanged.
  for (const durationDays of [undefined, null, 1, 0, 31, 2.6, 1e100, 'drei', Number.NaN]) {
    const intent = sanitizeIntent(raw(prompt, durationDays === undefined ? {} : {durationDays}), prompt);
    assert.ok(!('durationDays' in intent), String(durationDays));
  }
});

test('a stated single day wins over a model day count', () => {
  for (const prompt of ['Tagestour im Harz', 'Tageswanderung, 3 Tage Urlaub im Harz', 'A day hike near Boulder',
    '1-Tag Tour', 'one-day trip', 'Eintägige Tour ab Ilsenburg', 'eintagige Tour ab Ilsenburg', '3 Tagestouren im Harz']) {
    assert.equal(multiDayCountOrNull(3, prompt), null, prompt);
  }
  for (const prompt of ['3-day hike on the West Highland Way', 'Rennsteig in 3 Tagen wandern', 'two-day hike',
    'Mehrtägige Wanderung mit 1 Tag Pause von Eisenach nach Blankenstein', 'over multiple days in the Alps']) {
    assert.equal(multiDayCountOrNull(3, prompt), 3, prompt);
  }
});

// Pinned in TrailMindTests/TypedMultiDayTests.swift as well: a single-day word negated right
// before it ("keine Tagestour", "no day hike", "not a day trip") states no single day.
const NEGATED_SINGLE_DAY_PROMPTS = [
  'Mehrtägige Wanderung von Eisenach nach Blankenstein, keine Tagestour',
  'keine Tagestour', 'keine einfache Tagestour', 'Nicht als Tagestour, sondern 3 Tage', 'nicht eine Tagestour',
  'no day hike, 3 days', 'not a day trip', 'not an easy day hike', "isn't a day hike", 'isn’t a day hike',
  'rather than a day hike', 'instead of a day trip', 'not a one-day hike', 'not a day of hiking'
];
const STATED_SINGLE_DAY_PROMPTS = ['Tagestour', 'day hike', 'eine Tagestour bitte', '1 Tag wandern',
  'Eine nicht lange Tagestour', 'keine Tagestour, sondern eine Tagestour'];

test('a negated single-day word is no single-day statement', () => {
  for (const prompt of NEGATED_SINGLE_DAY_PROMPTS) {
    assert.equal(statesSingleDay(prompt), false, prompt);
    assert.equal(multiDayCountOrNull(3, prompt), 3, prompt);
  }
  for (const prompt of STATED_SINGLE_DAY_PROMPTS) {
    assert.equal(statesSingleDay(prompt), true, prompt);
    assert.equal(multiDayCountOrNull(3, prompt), null, prompt);
  }
  // The deterministic reader no longer stops at the negated word either.
  assert.equal(statedDurationDays('Mehrtägige Wanderung von Eisenach nach Blankenstein, keine Tagestour'), 2);
  assert.equal(statedDurationDays('3 Tage wandern, keine Tagestour'), 3);
  assert.equal(statedDurationDays('3 Tage wandern, eine Tagestour'), null);
});

test('"…, keine Tagestour" keeps the model day count; nothing else differs from the reading without it', () => {
  const prompt = 'Mehrtägige Wanderung von Eisenach nach Blankenstein, keine Tagestour';
  const model = raw(prompt, {routeType: 'pointToPoint', startLocationQuery: 'Eisenach', endLocationQuery: 'Blankenstein',
    understanding: {}});
  const trip = sanitizeIntent({...model, durationDays: 3}, prompt);
  assert.equal(trip.durationDays, 3);
  // Without the multi-day-only keys the output is the day-count-free (main) output, byte for byte.
  assert.equal(JSON.stringify(withoutMultiDayFields(trip)), JSON.stringify(sanitizeIntent({...model, durationDays: null}, prompt)));
});

test('the backend no longer second-guesses the model on day-hike wording; the one-day signals travel along', () => {
  for (const [prompt, routeType, targetDistanceKm] of DAY_HIKE_PROMPTS) {
    const intent = sanitizeIntent(raw(prompt, {routeType, targetDistanceKm, durationDays: 3, understanding: {}}), prompt);
    // Kept as the model read it: the app weighs it against the reading's one-day signals.
    assert.equal(intent.durationDays, 3, prompt);
    assert.equal(intent.routeType, routeType, prompt);
    assert.equal(intent.targetDistanceKm, targetDistanceKm, prompt);
    // A reading without a day count stays byte-identical to main (no durationDays key).
    assert.ok(!('durationDays' in sanitizeIntent(raw(prompt, {routeType, targetDistanceKm, understanding: {}}), prompt)), prompt);
  }
});

test('the deterministic reader never reads the round-3 day-hike wording as an outing length', () => {
  for (const prompt of ['2 Tage später wandern wir weiter jetzt will ich nur eine 12 km Runde ab Ilsenburg',
    'Check the 3-day hiking forecast and plan a 10 km loop from Keswick', '1/2 days of hiking from Keswick to Grasmere',
    '2/3 days of hiking', '2 / 3 days of hiking', '3-day hikes forecast', 'zwei Tage danach wandern wir weiter']) {
    assert.equal(statedDurationDays(prompt), null, prompt);
  }
  for (const [prompt] of DAY_HIKE_PROMPTS) {
    // "a 3-day hike" names an outing; the app's local reading only ever asks, never switches.
    if (prompt.startsWith('I did a 3-day hike')) continue;
    assert.equal(statedDurationDays(prompt), null, prompt);
  }
});

test('genuine multi-day requests keep the model count, including loop readings', () => {
  for (const [prompt, days] of MULTI_DAY_PROMPTS) {
    for (const routeType of ['loop', 'pointToPoint', null]) {
      assert.equal(sanitizeIntent(raw(prompt, {routeType, durationDays: days}), prompt).durationDays, days, `${prompt} ${routeType}`);
    }
  }
});

test('a multi-day loop keeps its trail-named start as on main; the trail endpoint is reported beside it', () => {
  const prompt = 'Rennsteig in 3 Tagen wandern';
  const intent = sanitizeIntent(raw(prompt, {routeType: 'loop', startLocationQuery: 'Rennsteig', durationDays: 3}), prompt);
  // The legacy reading is main's: older apps and the app's "Day route" answer keep the start.
  assert.equal(intent.startLocationQuery, 'Rennsteig');
  assert.deepEqual(intent.understanding.namedTrails, [], 'Deduplicated against the start, as on main.');
  // Only the app's multi-day flow reads this and asks for a real start instead.
  assert.deepEqual(intent.trailEndpoints, ['Rennsteig']);
  assert.equal(intent.durationDays, 3);
  // Without a day count neither multi-day field exists.
  const day = sanitizeIntent(raw(prompt, {routeType: 'loop', startLocationQuery: 'Rennsteig'}), prompt);
  assert.equal(day.startLocationQuery, 'Rennsteig');
  assert.ok(!('trailEndpoints' in day) && !('durationDays' in day));
  // A start that is no trail is never reported.
  const place = sanitizeIntent(raw('3 Tage von Eisenach nach Blankenstein wandern', {routeType: 'pointToPoint',
    startLocationQuery: 'Eisenach', endLocationQuery: 'Blankenstein', durationDays: 3}), '3 Tage von Eisenach nach Blankenstein wandern');
  assert.ok(!('trailEndpoints' in place));
});

test('an explicit one-day choice turns off the overnight research the words would ask for', () => {
  // The app appends these to the research prompt after "Day route" / "Plan a one-day route instead".
  for (const prompt of ['3 Tage von Eisenach nach Blankenstein wandern (ohne Übernachtung)',
    '3-day hike from Keswick to Grasmere (no overnight stay)']) {
    assert.equal(wantsRouteStays(prompt), false, prompt);
    assert.equal(wantsRouteStays(prompt.replace(/ \(.*\)$/, '')), true, prompt);
  }
});

const MODEL_READINGS = JSON.parse(readFileSync(new URL('./fixtures/multiDayModelReadings.json', import.meta.url), 'utf8'));
// parseIntentEndpoint output of origin/main 876927d (before durationDays existed) for the same
// model readings, generated once from main's own code and pinned here.
const MAIN_OUTPUT = JSON.parse(readFileSync(new URL('./fixtures/multiDayMainSanitizedIntents.json', import.meta.url), 'utf8'));
const MULTI_DAY_ONLY_FIELDS = ['durationDays', 'trailEndpoints'];

async function endpointReading(name) {
  const {prompt, model} = MODEL_READINGS[name];
  return parseIntentEndpoint({prompt, locale: name === 'goNoGo22' ? 'de' : 'en'}, {
    env: {AI_PROVIDER: 'google', GOOGLE_API_KEY: 'offline-test-key'},
    fetchImpl: async () => new Response(JSON.stringify({
      status: 'completed', steps: [{type: 'model_output', content: [{type: 'text', text: JSON.stringify(model)}]}]
    }), {headers: {'Content-Type': 'application/json'}})
  });
}

function withoutMultiDayFields(intent) {
  return Object.fromEntries(Object.entries(intent).filter(([key]) => !MULTI_DAY_ONLY_FIELDS.includes(key)));
}

test('multi-day readings are byte-identical to main apart from the multi-day-only fields', async () => {
  for (const name of ['goNoGo22', 'highLine']) {
    const intent = await endpointReading(name);
    // Same keys, same order, same values as main once the multi-day-only keys are taken out.
    assert.equal(JSON.stringify(withoutMultiDayFields(intent)), JSON.stringify(MAIN_OUTPUT[name]), name);
    // The same reading without a day count is main's output with no extra key at all.
    const {prompt, model} = MODEL_READINGS[name];
    assert.equal(JSON.stringify(sanitizeIntent({...model, durationDays: null}, prompt)), JSON.stringify(MAIN_OUTPUT[name]), name);
  }
});

test('go/no-go #22: main\'s start is kept and the trail endpoint is reported, so the multi-day flow asks for start and end', async () => {
  const intent = await endpointReading('goNoGo22');
  assert.equal(intent.startLocationQuery, 'Rennsteig');
  assert.equal(intent.endLocationQuery, null);
  assert.deepEqual(intent.understanding.namedTrails, []);
  assert.deepEqual(intent.trailEndpoints, ['Rennsteig']);
  assert.equal(intent.durationDays, 3);
  // The app's tests (PlannerViewModelTests, TypedMultiDayTests) decode this exact payload.
  const fixture = JSON.parse(readFileSync(new URL('./fixtures/goNoGo22SanitizedIntent.json', import.meta.url), 'utf8'));
  assert.deepEqual(intent, fixture);

  // An end that is only the trail is reported the same way and kept as on main.
  const prompt = MODEL_READINGS.goNoGo22.prompt;
  const end = sanitizeIntent(raw(prompt, {routeType: 'pointToPoint', startLocationQuery: null, endLocationQuery: 'Rennsteig', durationDays: 3}), prompt);
  assert.equal(end.endLocationQuery, 'Rennsteig');
  assert.deepEqual(end.trailEndpoints, ['Rennsteig']);
});

test('"starting at the High Line" on a 3-day stay keeps its start for older apps and the day route', async () => {
  const intent = await endpointReading('highLine');
  assert.equal(intent.startLocationQuery, 'High Line');
  assert.equal(intent.routeType, 'loop');
  assert.equal(intent.targetDistanceKm, 12);
  assert.equal(intent.durationDays, 3);
  assert.deepEqual(intent.trailEndpoints, ['High Line']);
  const fixture = JSON.parse(readFileSync(new URL('./fixtures/highLineSanitizedIntent.json', import.meta.url), 'utf8'));
  assert.deepEqual(intent, fixture);
});

test('a day hike keeps a trail-named start exactly as before', () => {
  const prompt = 'Rundwanderung auf dem Rennsteig, 12 km';
  const intent = sanitizeIntent(raw(prompt, {routeType: 'loop', startLocationQuery: 'Rennsteig'}), prompt);
  assert.equal(intent.startLocationQuery, 'Rennsteig');
  assert.deepEqual(intent.understanding.namedTrails, [], 'Deduplicated against the start, as on main.');
  assert.ok(!('durationDays' in intent));
  assert.ok(!('trailEndpoints' in intent));
});

test('the rule parser reads only plainly stated multi-day lengths', () => {
  const cases = [
    ['Mehrtägige Wanderung auf dem Rennsteig, 3 Tage', 3],
    ['drei Tage im Harz wandern', 3],
    ['3 Tage von Eisenach nach Blankenstein wandern', 3],
    ['Zweitägige Tour ab Oberstdorf', 2],
    ['3-tägige Wanderung', 3],
    ['3-Tage-Rundtour ab Oberstdorf', 3],
    ['Mehrtageswanderung von Eisenach nach Blankenstein', 2],
    ['Mehrtägige Wanderung mit 1 Tag Pause von Eisenach nach Blankenstein', 2],
    ['3-day hike on the West Highland Way', 3],
    ['hike for 5 days in the Lake District', 5],
    ['multi-day hike in the Dolomites', 2],
    ['multi-day trek in the Alps', 2],
    // Not a multi-day length the words alone prove.
    ['over multiple days in the Alps', null],
    ['Rennsteig in 3 Tagen wandern', null],
    ['In 3 Tagen eine Runde ab Ilsenburg', null],
    ['Hike in 3 days near Boulder', null],
    ['Wanderung in den nächsten 3 Tagen', null],
    ['A hike in the next 3 days', null],
    ['3 hours trail run', null],
    ['3 Stunden wandern', null],
    ['15 km Runde ab Ilsenburg', null],
    ['Tagestour, 20 km', null],
    ['A day hike near Boulder', null],
    ['1 day hike', null],
    ['eintagige Tour', null],
    ['3 Tagestouren im Harz', null],
    ['Wochenendwanderung im Harz', null],
    ['40 days on the trail', null],
    ['1.5-day hike', null]
  ];
  for (const [prompt, days] of cases) assert.equal(statedDurationDays(prompt), days, prompt);
});

test('the deterministic local intent carries the day count', async () => {
  const env = {NODE_ENV: 'test', INTENT_ALLOW_DETERMINISTIC_MOCK: 'true'};
  const trip = await parseIntentEndpoint({prompt: 'Mehrtägige Wanderung von Eisenach nach Blankenstein, 3 Tage', locale: 'de'}, {env});
  assert.equal(trip.durationDays, 3);
  const day = await parseIntentEndpoint({prompt: 'Entspannte Rundwanderung um Schierke, 3 Stunden', locale: 'de'}, {env});
  assert.ok(!('durationDays' in day));
});

test('a length for each day is the length of the whole trip', () => {
  const km = (prompt, days, extra = {}) => sanitizeIntent(raw(prompt, {durationDays: days, ...extra}), prompt);
  // The wish of a talk with Buddy. The model took the 15 km for all three days.
  const talked = '3-tägige Wanderung in der Region Harz. Über Brocken und Wurmberg, etwa 15 km am Tag, Übernachtung im Hotel';
  assert.equal(km(talked, 3, {targetDistanceKm: 15}).targetDistanceKm, 45);
  assert.equal(km(talked, 3, {targetDistanceKm: 45}).targetDistanceKm, 45, 'never twice');
  assert.equal(km('Zwei Tage wandern im Harz, 10-15 km pro Tag', 2, {targetDistanceKm: 12.5}).targetDistanceKm, 25);
  assert.equal(km('3-day hike in the Lake District, 12.5 km a day', 3, {targetDistanceKm: 12.5}).targetDistanceKm, 37.5);
  const limited = km('3 Tage wandern im Harz, höchstens 15 km am Tag', 3, {targetDistanceKm: 15, understanding: {maximumDistanceKm: 15}});
  assert.deepEqual([limited.targetDistanceKm, limited.understanding.maximumDistanceKm], [45, 45]);
  const both = km('3 Tage wandern im Harz, 15 km am Tag, insgesamt höchstens 40 km', 3, {targetDistanceKm: 15, understanding: {maximumDistanceKm: 40}});
  assert.deepEqual([both.targetDistanceKm, both.understanding.maximumDistanceKm], [40, 40]);
  // More than a plan may be long: the days alone set the size.
  assert.equal(km('6 Tage wandern in den Alpen, 20 km am Tag', 6, {targetDistanceKm: 20}).targetDistanceKm, null);
  // Nothing else changes.
  assert.equal(km('3 Tage wandern im Harz, insgesamt 50 km', 3, {targetDistanceKm: 50}).targetDistanceKm, 50);
  assert.equal(km('3 Tage wandern im Harz, 12 km am Tag 2', 3, {targetDistanceKm: 50}).targetDistanceKm, 50);
  assert.equal(km('Runde im Harz, etwa 15 km am Tag', null, {targetDistanceKm: 15}).targetDistanceKm, 15);
  assert.equal(statedDailyKilometers('Tagesetappen von etwa 18 km').kilometers, 18);
  assert.equal(statedDailyKilometers('jeden Tag 15 bis 20 Kilometer').upper, 20);
  assert.equal(Math.round(statedDailyKilometers('three days, 10 miles a day').kilometers), 16);
  for (const prompt of ['15 km', 'am Tag der Arbeit 15 km Runde', '115 km Radtour', 'nach 2 km Tagesziel']) assert.equal(statedDailyKilometers(prompt), null, prompt);
});
