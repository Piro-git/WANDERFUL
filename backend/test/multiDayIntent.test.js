import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {multiDayCountOrNull, parseIntentEndpoint, sanitizeIntent, statedDurationDays} from '../src/parseIntent.js';
import {intentJsonSchema} from '../src/intentSchema.js';

// The same day-hike prompts are pinned in TrailMindTests/TypedMultiDayTests.swift: each must
// plan a one-day route exactly as on main, whatever day count the model returns.
const DAY_HIKE_PROMPTS = [
  ['Wir sind 3 Tage im Harz, plane eine 12 km Runde ab Wernigerode', 'loop'],
  ['Ich habe 3 Tage Urlaub, heute eine 15 km Runde ab Ilsenburg', 'loop'],
  ['Seit 3 Tagen im Harz, heute 10 km Runde ab Schierke', 'loop'],
  ["We're in the Lake District for 4 days, 10 km loop from Ambleside", 'loop'],
  ['I hiked 3 days ago, today an easy 8 km loop from Boulder', 'loop'],
  ['Rundwanderung ab Ilsenburg, die letzten 2 Tage war es nass', 'loop'],
  ['2-Tages-Ticket Bus, 10 km Runde ab Oberstdorf', 'loop'],
  ['15 km Runde ab Ilsenburg, wie wird das 3-Tage-Wetter?', 'loop'],
  ['Nach einem zweitägigen Festival eine entspannte 8 km Runde ab Bad Harzburg', 'loop'],
  ['In about 3 days, a hike from Keswick to Grasmere', 'pointToPoint'],
  ['1.5 days hiking from Keswick to Grasmere', 'pointToPoint'],
  // The same contexts without a loop: only the words decide.
  ['Wir sind 3 Tage im Harz, plane eine Wanderung von Ilsenburg nach Schierke', 'pointToPoint'],
  ['Ich habe 3 Tage Urlaub, heute von Ilsenburg zum Brocken', 'pointToPoint'],
  ["We're in the Lake District for 4 days, hike from Ambleside to Grasmere", 'pointToPoint'],
  ['Seit 3 Tagen im Harz, von Ilsenburg nach Schierke', 'pointToPoint'],
  ['Wir haben 1,5 Tage, Wanderung von Ilsenburg nach Schierke', 'pointToPoint'],
  ['Nach dem 3-Tage-Wetter: von Ilsenburg zum Brocken', 'pointToPoint']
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

test('a model day count for a day hike is dropped: stays, the past, dates, weather, tickets and events', () => {
  for (const [prompt, routeType] of DAY_HIKE_PROMPTS) {
    const intent = sanitizeIntent(raw(prompt, {routeType, durationDays: 3, understanding: {}}), prompt);
    assert.ok(!('durationDays' in intent), prompt);
    assert.equal(statedDurationDays(prompt), null, prompt);
  }
});

test('the outing wording keeps a multi-day count, even for a loop reading or holiday context', () => {
  for (const prompt of ['Mehrtägige Wanderung auf dem Rennsteig, 3 Tage', 'Ich habe 3 Tage Urlaub und will 3 Tage auf dem Rennsteig wandern',
    '3-Tage-Rundtour ab Oberstdorf']) {
    assert.equal(sanitizeIntent(raw(prompt, {routeType: 'loop', durationDays: 3}), prompt).durationDays, 3, prompt);
  }
  // Without the outing wording a loop stays a day hike, as on main.
  const date = 'In 3 Tagen eine 15 km Runde ab Ilsenburg';
  assert.ok(!('durationDays' in sanitizeIntent(raw(date, {routeType: 'loop', durationDays: 3}), date)));
});

test('go/no-go #22: a trail-only start is cleared and the trail is kept, so the app asks for start and end', async () => {
  const prompt = 'Mehrtägige Wanderung auf dem Rennsteig, 3 Tage';
  // Session 4's reading: a loop starting at "Rennsteig", 432 minutes.
  const model = {
    activityType: 'hiking', routeType: 'loop', startLocationQuery: 'Rennsteig', endLocationQuery: null, regionQuery: null,
    targetDistanceKm: null, targetDurationMinutes: 432, durationDays: 3, difficulty: null, desiredFeatures: [], avoidFeatures: [],
    mustHaveExperiences: [], preferredExperiences: [], maxElevationGainMeters: null, transportMode: 'walking', rawPrompt: prompt,
    parserSource: 'remoteAI', confidence: 0.6,
    understanding: {summary: 'Dreitägige Wanderung auf dem Rennsteig.', mustVisitPlaces: [], companions: [], wishes: [], wishKinds: [],
      requiredWishKinds: [], namedTrails: ['Rennsteig'], maximumDistanceKm: null, maximumDurationMinutes: null, maximumElevationGainMeters: null}
  };
  const intent = await parseIntentEndpoint({prompt, locale: 'de'}, {
    env: {AI_PROVIDER: 'google', GOOGLE_API_KEY: 'offline-test-key'},
    fetchImpl: async () => new Response(JSON.stringify({
      status: 'completed', steps: [{type: 'model_output', content: [{type: 'text', text: JSON.stringify(model)}]}]
    }), {headers: {'Content-Type': 'application/json'}})
  });
  assert.equal(intent.startLocationQuery, null);
  assert.equal(intent.endLocationQuery, null);
  assert.deepEqual(intent.understanding.namedTrails, ['Rennsteig']);
  assert.equal(intent.durationDays, 3);
  // The app's test (TypedMultiDayTests) decodes this exact payload.
  const fixture = JSON.parse(readFileSync(new URL('./fixtures/goNoGo22SanitizedIntent.json', import.meta.url), 'utf8'));
  assert.deepEqual(intent, fixture);

  // An end that is only the trail is cleared the same way.
  const end = sanitizeIntent(raw(prompt, {routeType: 'pointToPoint', startLocationQuery: null, endLocationQuery: 'Rennsteig', durationDays: 3}), prompt);
  assert.equal(end.endLocationQuery, null);
  assert.deepEqual(end.understanding.namedTrails, ['Rennsteig']);
});

test('a day hike keeps a trail-named start exactly as before', () => {
  const prompt = 'Rundwanderung auf dem Rennsteig, 12 km';
  const intent = sanitizeIntent(raw(prompt, {routeType: 'loop', startLocationQuery: 'Rennsteig'}), prompt);
  assert.equal(intent.startLocationQuery, 'Rennsteig');
  assert.deepEqual(intent.understanding.namedTrails, [], 'Deduplicated against the start, as on main.');
  assert.ok(!('durationDays' in intent));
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
