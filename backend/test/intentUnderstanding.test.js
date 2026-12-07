import assert from "node:assert/strict";
import { describe, it } from "node:test";
import { parseIntentEndpoint, sanitizeIntent, sanitizeUnderstanding } from "../src/parseIntent.js";
import { DEFAULT_GOOGLE_MODEL, DERIVED_INTENT_FIELDS, intentJsonSchema } from "../src/intentSchema.js";
import { validateDynamicRequest } from "../src/dynamicResearch/contract.js";
import { createLLMFirstPlanningEndpoint } from "../src/llmPlanning/llmFirstPlanningEndpoint.js";

const prompt = "Rundtour von Ilsenburg über die Ilsefälle auf den Brocken mit Hund, max 20 km, gern mit Einkehr";

function modelOutput(overrides = {}) {
  return {
    activityType: "hiking",
    routeType: "loop",
    startLocationQuery: "Ilsenburg",
    endLocationQuery: null,
    regionQuery: null,
    targetDistanceKm: 20,
    targetDurationMinutes: null,
    difficulty: null,
    desiredFeatures: ["water"],
    avoidFeatures: [],
    transportMode: "walking",
    rawPrompt: prompt,
    parserSource: "remoteAI",
    confidence: 0.9,
    understanding: {
      summary: "Rundwanderung ab Ilsenburg über die Ilsefälle zum Brocken, höchstens 20 km, mit Hund und Einkehr.",
      mustVisitPlaces: ["Ilsefälle", "Brocken"],
      companions: ["dog"],
      wishes: ["Einkehr"],
      maximumDistanceKm: 20,
      maximumDurationMinutes: null,
      maximumElevationGainMeters: null
    },
    ...overrides
  };
}

describe("intent understanding", () => {
  it("asks Gemini 3.8 for the understanding block and returns it to the app", async () => {
    const calls = [];
    const intent = await parseIntentEndpoint(
      { prompt, locale: "de" },
      {
        env: { AI_PROVIDER: "google", GOOGLE_API_KEY: "offline-test-key" },
        fetchImpl: async (url, init) => {
          calls.push(JSON.parse(init.body));
          return new Response(JSON.stringify({
            status: "completed",
            steps: [{ type: "model_output", content: [{ type: "text", text: JSON.stringify(modelOutput()) }] }]
          }), {
            headers: { "Content-Type": "application/json" }
          });
        }
      }
    );

    assert.equal(DEFAULT_GOOGLE_MODEL, "gemini-3.8-flash");
    assert.equal(calls[0].model, "gemini-3.8-flash");
    assert.ok(calls[0].response_format.schema.required.includes("understanding"));
    assert.match(calls[0].input, /mustVisitPlaces/);
    assert.deepEqual(intent.understanding.mustVisitPlaces, ["Ilsefälle", "Brocken"]);
    assert.deepEqual(intent.understanding.companions, ["dog"]);
    assert.deepEqual(intent.understanding.wishes, ["Einkehr"]);
    assert.equal(intent.understanding.maximumDistanceKm, 20);
    assert.match(intent.understanding.summary, /Ilsefälle/);
  });

  it("bounds, cleans and de-duplicates every understanding value", () => {
    const understanding = sanitizeUnderstanding(
      {
        summary: "Runde mit <script>\u0007Hund",
        mustVisitPlaces: ["Brocken", "brocken ", "Ilsenburg", "Ilsefälle", "Plessenburg", "Extra"],
        companions: ["dog", "cat", "dog", "children"],
        wishes: ["Einkehr", "einkehr", "x".repeat(61), 4],
        maximumDistanceKm: 500,
        maximumDurationMinutes: 180,
        maximumElevationGainMeters: "600"
      },
      { startLocationQuery: "Ilsenburg" }
    );

    assert.equal(understanding.summary, "Runde mit script Hund");
    assert.deepEqual(understanding.mustVisitPlaces, ["Brocken", "Ilsefälle", "Plessenburg"]);
    assert.deepEqual(understanding.companions, ["dog", "children"]);
    assert.deepEqual(understanding.wishes, ["Einkehr"]);
    assert.equal(understanding.maximumDistanceKm, null);
    assert.equal(understanding.maximumDurationMinutes, 180);
    assert.equal(understanding.maximumElevationGainMeters, null);
    assert.deepEqual(sanitizeUnderstanding("not an object"), {
      summary: null, mustVisitPlaces: [], companions: [], wishes: [], wishKinds: [], requiredWishKinds: [], namedTrails: [],
      maximumDistanceKm: null, maximumDurationMinutes: null, maximumElevationGainMeters: null
    });
  });

  it("keeps only listed wish kinds and trail names the user actually wrote", () => {
    const understanding = sanitizeUnderstanding(
      {
        mustVisitPlaces: ["Heinrich-Heine-Weg", "Brocken"],
        wishKinds: ["waterfall", "castle", "waterfall", "forest", "scenic", 7],
        namedTrails: ["Heinrich-Heine-Weg", "heinrich-heine-weg", "Harzer Hexenstieg", "Goetheweg"]
      },
      {},
      "Über den Heinrich-Heine-Weg auf den Brocken, mit Wasserfall und Burgruine"
    );
    assert.deepEqual(understanding.wishKinds, ["waterfall", "castle"]);
    // Invented trails are dropped; a named trail is never also a destination.
    assert.deepEqual(understanding.namedTrails, ["Heinrich-Heine-Weg"]);
    assert.deepEqual(understanding.mustVisitPlaces, ["Brocken"]);
  });

  it("derives wish kinds for realistic German and English requests", () => {
    const kinds = (text, wishKinds = []) =>
      sanitizeIntent(modelOutput({ rawPrompt: text, understanding: { ...modelOutput().understanding, mustVisitPlaces: [], wishKinds } }), text, {})
        .understanding.wishKinds;
    // The model's reading is primary; the deterministic net only adds unambiguous words.
    assert.deepEqual(kinds("Ich möchte im Harz über den Brocken wandern und noch einen Wasserfall sehen"), ["waterfall"]);
    assert.deepEqual(kinds("Rundtour ab Thale mit Aussicht, Burgruine und gern einer Einkehr am Ende"), ["viewpoint", "castle", "food"]);
    assert.deepEqual(kinds("Wanderung zur Baumannshöhle und durch die Bodeschlucht"), ["cave", "gorge"]);
    assert.deepEqual(kinds("A loop from Keswick with a waterfall, a summit and a pub for lunch"), ["waterfall", "peak", "food"]);
    assert.deepEqual(kinds("Hike near Ambleside where we can swim in a lake", ["lake"]), ["lake", "swimming"]);
    // Place names and verbs that only look like wishes stay untouched.
    assert.deepEqual(kinds("Von Essen nach Baden-Baden durch Ilsenburg"), []);
    assert.deepEqual(kinds("I want to see Wernigerode in spring"), []);
  });

  it("returns the Brocken-and-waterfall request as a destination plus a waterfall kind", () => {
    const text = "Ich möchte im Harz über den Brocken wandern und noch einen Wasserfall sehen";
    const intent = sanitizeIntent(modelOutput({
      routeType: "loop", startLocationQuery: null, regionQuery: "Harz", targetDistanceKm: null, desiredFeatures: ["water"], rawPrompt: text,
      understanding: { summary: "Wanderung im Harz über den Brocken mit einem Wasserfall unterwegs.", mustVisitPlaces: ["Brocken"], companions: [], wishes: [],
        wishKinds: ["waterfall"], namedTrails: [], maximumDistanceKm: null, maximumDurationMinutes: null, maximumElevationGainMeters: null }
    }), text, {});
    assert.equal(intent.regionQuery, "Harz");
    assert.deepEqual(intent.understanding.mustVisitPlaces, ["Brocken"]);
    assert.deepEqual(intent.understanding.wishKinds, ["waterfall"]);
    assert.deepEqual(intent.desiredFeatures, ["water"]);
  });

  it("keeps the target inside a stated maximum and defaults the activity to hiking", () => {
    const intent = sanitizeIntent(
      modelOutput({
        activityType: null,
        targetDistanceKm: 25,
        targetDurationMinutes: 300,
        understanding: { ...modelOutput().understanding, maximumDurationMinutes: 240 }
      }),
      "Was Schönes ab Ilsenburg, höchstens 20 km und 4 Stunden",
      { parserSource: "remoteAI" }
    );

    assert.equal(intent.activityType, "hiking");
    assert.equal(intent.targetDistanceKm, 20);
    assert.equal(intent.targetDurationMinutes, 240);
  });

  it("adds companions the model missed from plain wording without matching compounds", () => {
    const companions = (text) => sanitizeIntent(modelOutput({ understanding: undefined }), text, {}).understanding.companions;
    assert.deepEqual(companions("Runde mit Kinderwagen und Hund ab Goslar"), ["stroller", "dog"]);
    assert.deepEqual(companions("A walk with my grandma and the kids"), ["children", "seniors"]);
    assert.deepEqual(companions("Runde am Hundsbach beim Kindergarten"), []);
  });

  it("keeps the deterministic local parser shape compatible", async () => {
    const intent = await parseIntentEndpoint(
      { prompt: "Entspannte Rundwanderung um Schierke mit Hund", locale: "de" },
      { env: { NODE_ENV: "test", INTENT_ALLOW_DETERMINISTIC_MOCK: "true" } }
    );
    assert.equal(intent.parserSource, "localRuleBased");
    assert.equal(intent.understanding.summary, null);
    assert.deepEqual(intent.understanding.companions, ["dog"]);
    // The model's schema plus the fields the application derives from it. Bike fields
    // exist only on biking intents, the day count only on multi-day intents, a start
    // suggestion only on requests that name an area but no start.
    const bikeFields = ["bikeType", "bikeAssist"];
    assert.deepEqual(
      Object.keys(intent).sort(),
      [...intentJsonSchema.required, ...DERIVED_INTENT_FIELDS].filter((key) => ![...bikeFields, "durationDays", "startSuggestion"].includes(key)).sort()
    );
    const ride = await parseIntentEndpoint(
      { prompt: "Gravel-Runde ab Potsdam, 60 km", locale: "de" },
      { env: { NODE_ENV: "test", INTENT_ALLOW_DETERMINISTIC_MOCK: "true" } }
    );
    assert.equal(ride.activityType, "biking");
    assert.equal(ride.bikeType, "gravel");
    assert.equal(ride.bikeAssist, false);
    assert.deepEqual(
      Object.keys(ride).sort(),
      [...intentJsonSchema.required, ...DERIVED_INTENT_FIELDS].filter((key) => !["durationDays", "startSuggestion"].includes(key)).sort()
    );
  });
});

describe("research request understanding", () => {
  const request = {
    schemaVersion: 3, parserSource: "remoteAI", prompt, anchor: { latitude: 51.86, longitude: 10.68 }, end: null,
    intent: { activityType: "hiking", routeType: "loop", targetDistanceKm: 20, difficulty: null },
    constraints: { maximumDistanceKm: 20, maximumDurationMinutes: null, maximumElevationGainMeters: null, hardAvoidances: [] }
  };
  const understanding = { summary: "Rundwanderung ab Ilsenburg.", mustVisitPlaces: ["Brocken"], companions: ["dog"], wishes: ["Einkehr"] };

  it("is optional and accepted only in its bounded shape", () => {
    assert.doesNotThrow(() => validateDynamicRequest(request));
    assert.deepEqual(validateDynamicRequest({ ...request, understanding }).understanding, understanding);
    // wishKinds and namedTrails are optional, so older clients stay valid.
    const extended = { ...understanding, wishKinds: ["food", "waterfall"], namedTrails: ["Heinrich-Heine-Weg"] };
    assert.deepEqual(validateDynamicRequest({ ...request, understanding: extended }).understanding, extended);
    for (const invalid of [
      { ...understanding, wishKinds: ["scenic"] },
      { ...understanding, wishKinds: ["food", "food"] },
      { ...understanding, wishKinds: "food" },
      { ...understanding, namedTrails: ["A", "B", "C", "D"] },
      { ...understanding, namedTrails: ["<b>Weg</b>"] }
    ]) {
      assert.throws(() => validateDynamicRequest({ ...request, understanding: invalid }), { code: "invalid_request" });
    }
    const { summary: _summary, ...withoutSummary } = understanding;
    assert.doesNotThrow(() => validateDynamicRequest({ ...request, understanding: withoutSummary }));
    for (const invalid of [
      { ...understanding, extra: true },
      { ...understanding, companions: ["cat"] },
      { ...understanding, companions: ["dog", "dog"] },
      { ...understanding, mustVisitPlaces: ["A", "B", "C", "D"] },
      { ...understanding, wishes: ["<b>Einkehr</b>"] },
      { ...understanding, summary: "x".repeat(201) },
      { mustVisitPlaces: [], companions: [] }
    ]) {
      assert.throws(() => validateDynamicRequest({ ...request, understanding: invalid }), { code: "invalid_request" });
    }
  });

  it("reaches the planning model with explicit instructions", async () => {
    const inputs = [];
    const calls = [["search_places", { radiusMeters: 4000, kinds: ["viewpoint"] }], ["route_itinerary", { placeIds: ["osm:node:1"] }]];
    let turn = 0;
    const endpoint = createLLMFirstPlanningEndpoint({
      env: {
        NODE_ENV: "test", LLM_FIRST_PLANNING_ENABLED: "true", INTENT_PROVIDER_ENABLED: "true", ROUTE_PROVIDER_ENABLED: "true",
        DYNAMIC_RESEARCH_ENABLED: "true", DYNAMIC_RESEARCH_BUDGET_APPROVAL_ID: "offline-fixture-only", DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT: "2",
        ROUTE_GLOBAL_MAX_COST: "24", APP_ATTEST_INSTALLATION_MAX_COST: "24",
        ROUTE_GLOBAL_WINDOW_SECONDS: "86400", APP_ATTEST_INSTALLATION_WINDOW_SECONDS: "86400"
      },
      logger: { info: () => {} },
      dynamicResearchDependencies: {
        interact: async (history) => {
          inputs.push(JSON.stringify(history[0]));
          const [name, args] = calls[turn++];
          return { steps: [{ type: "function_call", id: `c${turn}`, name, arguments: args }] };
        },
        search: async () => [{ id: "osm:node:1", name: "Mapped hill", category: "viewpoint", coordinate: { latitude: 51.87, longitude: 10.68 }, source: { provider: "openstreetmap" } }],
        enrich: async () => null,
        route: async () => ({ accepted: true, geometryProvider: "graphhopper", statistics: { distanceMeters: 18000 }, limitations: [] })
      },
      authorizer: { authorize: async () => ({ authorized: true, limitsConsumed: true, rateLimitKey: "offline", release: async () => {} }) }
    });

    const result = await endpoint({ ...request, understanding });
    assert.equal(result.statusCode, 200);
    const firstInput = JSON.parse(JSON.parse(inputs[0]).content[0].text);
    assert.deepEqual(firstInput.understanding, understanding);
    assert.match(firstInput.understandingInstruction, /resolve_named_place/);
    assert.match(firstInput.understandingInstruction, /companions/);
  });
});
