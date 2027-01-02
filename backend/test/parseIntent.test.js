import assert from "node:assert/strict";
import { describe, it } from "node:test";
import { parseIntentEndpoint, repairIntent, sanitizeIntent } from "../src/parseIntent.js";
import {
  GOOGLE_INTERACTIONS_URL,
  OPENROUTER_CHAT_COMPLETIONS_URL
} from "../src/intentSchema.js";

const googlePayload = text => ({status:"completed",steps:[{type:"model_output",content:[{type:"text",text}]}]});

describe("parseIntentEndpoint", () => {
  it("parses a German loop prompt with an explicit deterministic fixture", async () => {
    const intent = await parseIntentEndpoint(
      {
        prompt:
          "Ich will eine entspannte 15 km Rundwanderung um Schierke mit wenig gleicher Strecke zurück",
        locale: "de"
      },
      {
        env: {
          NODE_ENV: "test",
          INTENT_ALLOW_DETERMINISTIC_MOCK: "true"
        }
      }
    );

    assert.equal(intent.activityType, "hiking");
    assert.equal(intent.routeType, "loop");
    assert.equal(intent.startLocationQuery, "Schierke");
    assert.equal(intent.endLocationQuery, null);
    assert.equal(intent.targetDistanceKm, 15);
    assert.equal(intent.difficulty, "easy");
    assert.deepEqual(intent.avoidFeatures, ["repeatedPath"]);
    assert.equal(intent.parserSource, "localRuleBased");
    assert.ok(intent.confidence > 0.5);
  });

  it("repairs under-specified remoteAI loop output for pasted German round prompts", () => {
    const prompt = [
      "Ich will eine entspannte Runde bei Ilsenburg, ca. 3 Stunden",
      "Mach mir eine kurze Wanderung bei Lüneburg, eher easy"
    ].join("\n");

    const repaired = sanitizeIntent(
      repairIntent(
        {
          activityType: null,
          routeType: "loop",
          startLocationQuery: null,
          endLocationQuery: null,
          regionQuery: null,
          targetDistanceKm: null,
          targetDurationMinutes: null,
          difficulty: null,
          desiredFeatures: [],
          avoidFeatures: [],
          transportMode: null,
          rawPrompt: prompt,
          parserSource: "remoteAI",
          confidence: 0.42
        },
        prompt
      ),
      prompt
    );

    assert.equal(repaired.activityType, "hiking");
    assert.equal(repaired.routeType, "loop");
    assert.equal(repaired.startLocationQuery, "Ilsenburg");
    assert.equal(repaired.endLocationQuery, null);
    assert.equal(repaired.targetDurationMinutes, 180);
    assert.equal(repaired.difficulty, "easy");
    assert.equal(repaired.transportMode, "walking");
  });

  it("parses an English point-to-point prompt with an explicit deterministic fixture", async () => {
    const intent = await parseIntentEndpoint(
      {
        prompt: "Plan a hike from Ilsenburg to Schierke with forest paths",
        locale: "en"
      },
      {
        env: {
          NODE_ENV: "test",
          INTENT_ALLOW_DETERMINISTIC_MOCK: "true"
        }
      }
    );

    assert.equal(intent.activityType, "hiking");
    assert.equal(intent.routeType, "pointToPoint");
    assert.equal(intent.startLocationQuery, "Ilsenburg");
    assert.equal(intent.endLocationQuery, "Schierke");
    assert.deepEqual(intent.desiredFeatures, ["forest"]);
  });

  it("returns low confidence null locations for vague missing-location prompts", async () => {
    const intent = await parseIntentEndpoint(
      {
        prompt: "I want something beautiful and relaxed",
        locale: "en"
      },
      {
        env: {
          NODE_ENV: "test",
          INTENT_ALLOW_DETERMINISTIC_MOCK: "true"
        }
      }
    );

    assert.equal(intent.routeType, null);
    assert.equal(intent.startLocationQuery, null);
    assert.equal(intent.endLocationQuery, null);
    assert.ok(intent.confidence <= 0.35);
  });

  it("repairs a named regional day hike without a destination to a loop", () => {
    const prompt =
      "Ich will mit Freunden wandern gehen in der Sächsischen Schweiz. Wir wollen so entspannt einen Tag wandern gehen ohne Vorkenntnisse";

    const intent = sanitizeIntent(
      {
        activityType: "hiking",
        routeType: null,
        startLocationQuery: null,
        endLocationQuery: null,
        regionQuery: "Sächsische Schweiz",
        targetDistanceKm: null,
        targetDurationMinutes: null,
        difficulty: "easy",
        desiredFeatures: [],
        avoidFeatures: [],
        transportMode: "walking",
        rawPrompt: prompt,
        parserSource: "remoteAI",
        confidence: 0.9
      },
      prompt
    );

    assert.equal(intent.routeType, "loop");
    assert.equal(intent.startLocationQuery, "Sächsische Schweiz");
    assert.equal(intent.endLocationQuery, null);
    assert.equal(intent.regionQuery, "Sächsische Schweiz");
    assert.equal(intent.difficulty, "easy");
  });

  it("keeps desired features as preferences only", () => {
    const intent = sanitizeIntent(
      {
        activityType: "hiking",
        routeType: "loop",
        startLocationQuery: "Schierke",
        endLocationQuery: null,
        regionQuery: null,
        targetDistanceKm: 15,
        targetDurationMinutes: null,
        difficulty: null,
        desiredFeatures: ["viewpoint", "forest", "water"],
        avoidFeatures: [],
        transportMode: "walking",
        rawPrompt: "15 km loop around Schierke with views, forest and water",
        parserSource: "remoteAI",
        confidence: 0.9
      },
      "15 km loop around Schierke with views, forest and water"
    );

    assert.deepEqual(intent.desiredFeatures, ["viewpoint", "forest", "water"]);
    assert.equal("scenicQuality" in intent, false);
    assert.equal("waterAvailable" in intent, false);
  });

  it("rejects geometry fields from model output", () => {
    assert.throws(
      () =>
        sanitizeIntent(
          {
            activityType: "hiking",
            routeType: "loop",
            startLocationQuery: "Schierke",
            endLocationQuery: null,
            regionQuery: null,
            targetDistanceKm: 15,
            targetDurationMinutes: null,
            difficulty: null,
            desiredFeatures: [],
            avoidFeatures: [],
            transportMode: "walking",
            rawPrompt: "15 km loop around Schierke",
            parserSource: "remoteAI",
            confidence: 0.9,
            geometry: [[51.0, 10.0]]
          },
          "15 km loop around Schierke"
        ),
      (error) => error?.code === "invalid_provider_response"
    );
  });

  it("calls OpenRouter with JSON schema response format when key is configured", async () => {
    const fetchCalls = [];
    const fetchImpl = async (url, init) => {
      fetchCalls.push({ url, init });
      return jsonResponse({
        choices: [
          {
            message: {
              content: JSON.stringify({
                activityType: "hiking",
                routeType: "pointToPoint",
                startLocationQuery: "Ilsenburg",
                endLocationQuery: "Schierke",
                regionQuery: null,
                targetDistanceKm: null,
                targetDurationMinutes: null,
                difficulty: null,
                desiredFeatures: [],
                avoidFeatures: [],
                transportMode: "walking",
                rawPrompt: "Ilsenburg to Schierke",
                parserSource: "remoteAI",
                confidence: 0.8
              })
            }
          }
        ]
      });
    };

    const intent = await parseIntentEndpoint(
      { prompt: "Ilsenburg to Schierke", locale: "en" },
      {
        env: {
          OPENROUTER_API_KEY: "test-key",
          OPENROUTER_MODEL: "test/model"
        },
        fetchImpl
      }
    );

    assert.equal(intent.startLocationQuery, "Ilsenburg");
    assert.equal(fetchCalls.length, 1);
    assert.equal(fetchCalls[0].url, OPENROUTER_CHAT_COMPLETIONS_URL);

    const body = JSON.parse(fetchCalls[0].init.body);
    assert.equal(body.model, "test/model");
    assert.equal(body.response_format.type, "json_schema");
    assert.equal(body.response_format.json_schema.strict, true);
    assert.equal(body.provider.require_parameters, true);
    assert.equal(fetchCalls[0].init.headers.Authorization, "Bearer test-key");
  });

  it("repairs under-specified OpenRouter JSON before returning it to the app", async () => {
    const prompt = [
      "Ich will eine entspannte Runde bei Ilsenburg, ca. 3 Stunden",
      "Mach mir eine kurze Wanderung bei Lüneburg, eher easy"
    ].join("\n");
    const fetchImpl = async () => jsonResponse({
      choices: [
        {
          message: {
            content: JSON.stringify({
              activityType: null,
              routeType: "loop",
              startLocationQuery: null,
              endLocationQuery: null,
              regionQuery: null,
              targetDistanceKm: null,
              targetDurationMinutes: null,
              difficulty: null,
              desiredFeatures: [],
              avoidFeatures: [],
              transportMode: null,
              rawPrompt: prompt,
              parserSource: "remoteAI",
              confidence: 0.42
            })
          }
        }
      ]
    });

    const intent = await parseIntentEndpoint(
      { prompt, locale: "de" },
      {
        env: {
          OPENROUTER_API_KEY: "test-key",
          OPENROUTER_MODEL: "test/model"
        },
        fetchImpl
      }
    );

    assert.equal(intent.parserSource, "remoteAI");
    assert.equal(intent.activityType, "hiking");
    assert.equal(intent.routeType, "loop");
    assert.equal(intent.startLocationQuery, "Ilsenburg");
    assert.equal(intent.endLocationQuery, null);
    assert.equal(intent.targetDurationMinutes, 180);
    assert.equal(intent.difficulty, "easy");
  });

  it("repairs point-to-point remoteAI output with locations but missing activity", async () => {
    const prompt = "Lüneburg bis Bardowick";
    const fetchImpl = async () => jsonResponse({
      choices: [
        {
          message: {
            content: JSON.stringify({
              activityType: null,
              routeType: "pointToPoint",
              startLocationQuery: "Lüneburg",
              endLocationQuery: "Bardowick",
              regionQuery: null,
              targetDistanceKm: null,
              targetDurationMinutes: null,
              difficulty: null,
              desiredFeatures: [],
              avoidFeatures: [],
              transportMode: null,
              rawPrompt: prompt,
              parserSource: "remoteAI",
              confidence: 0.9
            })
          }
        }
      ]
    });

    const intent = await parseIntentEndpoint(
      { prompt, locale: "de" },
      {
        env: {
          OPENROUTER_API_KEY: "test-key",
          OPENROUTER_MODEL: "test/model"
        },
        fetchImpl
      }
    );

    assert.equal(intent.parserSource, "remoteAI");
    assert.equal(intent.activityType, "hiking");
    assert.equal(intent.routeType, "pointToPoint");
    assert.equal(intent.startLocationQuery, "Lüneburg");
    assert.equal(intent.endLocationQuery, "Bardowick");
    assert.equal(intent.transportMode, "walking");
  });

  it("uses Google Gemini as the primary provider when configured", async () => {
    const fetchCalls = [];
    const fetchImpl = async (url, init) => {
      fetchCalls.push({ url, init });
      return jsonResponse(googlePayload(JSON.stringify({
          activityType: "hiking",
          routeType: "loop",
          startLocationQuery: "Schierke",
          endLocationQuery: null,
          regionQuery: null,
          targetDistanceKm: 15,
          targetDurationMinutes: null,
          difficulty: "easy",
          desiredFeatures: [],
          avoidFeatures: ["repeatedPath"],
          transportMode: "walking",
          rawPrompt:
            "Ich will eine entspannte 15 km Rundwanderung um Schierke mit wenig gleicher Strecke zurück",
          parserSource: "remoteAI",
          confidence: 0.87
        })));
    };

    const intent = await parseIntentEndpoint(
      {
        prompt:
          "Ich will eine entspannte 15 km Rundwanderung um Schierke mit wenig gleicher Strecke zurück",
        locale: "de"
      },
      {
        env: {
          AI_PROVIDER: "google",
          GOOGLE_API_KEY: "google-test-key",
          GOOGLE_MODEL: "gemini-3.5-flash",
          OPENROUTER_API_KEY: "openrouter-test-key"
        },
        fetchImpl
      }
    );

    assert.equal(intent.routeType, "loop");
    assert.equal(intent.startLocationQuery, "Schierke");
    assert.equal(fetchCalls.length, 1);
    assert.equal(fetchCalls[0].url, GOOGLE_INTERACTIONS_URL);

    const body = JSON.parse(fetchCalls[0].init.body);
    assert.equal(body.model, "gemini-3.5-flash");
    assert.equal(body.store, false);
    assert.equal(body.response_format.mime_type, "application/json");
    assert.equal(fetchCalls[0].init.headers["x-goog-api-key"], "google-test-key");
    assert.equal(fetchCalls[0].init.headers.Authorization, undefined);
  });

  it("parses Google Gemini Interactions API model_output steps", async () => {
    const fetchImpl = async () => jsonResponse({
      status: "completed",
      steps: [
        { type: "thought", signature: "redacted" },
        {
          type: "model_output",
          content: [
            {
              type: "text",
              text: JSON.stringify({
                activityType: "hiking",
                routeType: "loop",
                startLocationQuery: "Schierke",
                endLocationQuery: null,
                regionQuery: null,
                targetDistanceKm: 15,
                targetDurationMinutes: null,
                difficulty: "easy",
                desiredFeatures: ["lowRepeat"],
                avoidFeatures: ["repeatedPath"],
                transportMode: "walking",
                rawPrompt:
                  "Ich will eine entspannte 15 km Rundwanderung um Schierke mit wenig gleicher Strecke zurück",
                parserSource: "remoteAI",
                confidence: 0.95
              })
            }
          ]
        }
      ]
    });

    const intent = await parseIntentEndpoint(
      {
        prompt:
          "Ich will eine entspannte 15 km Rundwanderung um Schierke mit wenig gleicher Strecke zurück",
        locale: "de"
      },
      {
        env: {
          AI_PROVIDER: "google",
          GOOGLE_API_KEY: "google-test-key",
          GOOGLE_MODEL: "gemini-3.5-flash"
        },
        fetchImpl
      }
    );

    assert.equal(intent.routeType, "loop");
    assert.equal(intent.startLocationQuery, "Schierke");
    assert.deepEqual(intent.avoidFeatures, ["repeatedPath"]);
  });

  it("gracefully handles malformed OpenRouter JSON", async () => {
    const fetchImpl = async () => jsonResponse({
      choices: [{ message: { content: "{not-json" } }]
    });

    await assert.rejects(
      () =>
        parseIntentEndpoint(
          { prompt: "Ilsenburg to Schierke" },
          { env: { OPENROUTER_API_KEY: "test-key" }, fetchImpl }
        ),
      (error) => error?.code === "invalid_provider_response"
    );
  });

  it("gracefully handles malformed Google Gemini JSON", async () => {
    const fetchImpl = async () => jsonResponse(googlePayload("{not-json"));

    await assert.rejects(
      () =>
        parseIntentEndpoint(
          { prompt: "Ilsenburg to Schierke" },
          {
            env: {
              AI_PROVIDER: "google",
              GOOGLE_API_KEY: "test-key",
              GOOGLE_MODEL: "gemini-3.5-flash"
            },
            fetchImpl
          }
        ),
      (error) => error?.code === "invalid_provider_response"
    );
  });
});

describe("intent meaning safeguards", () => {
  const remote = (prompt, overrides = {}) =>
    sanitizeIntent(
      {
        activityType: "hiking",
        routeType: "loop",
        startLocationQuery: "Schierke",
        endLocationQuery: null,
        regionQuery: null,
        targetDistanceKm: null,
        targetDurationMinutes: null,
        difficulty: null,
        desiredFeatures: [],
        avoidFeatures: [],
        transportMode: "walking",
        rawPrompt: prompt,
        parserSource: "remoteAI",
        confidence: 0.9,
        ...overrides
      },
      prompt
    );

  it("does not read the modal particle 'ruhig' or a wish for steep terrain as preferences", () => {
    const intent = remote("Runde bei Schierke, darf ruhig steil sein");
    assert.deepEqual(intent.desiredFeatures, []);
    assert.deepEqual(intent.avoidFeatures, []);
  });

  it("keeps a real quiet wish and a negated steep wish", () => {
    const intent = remote("ruhige Runde bei Schierke, nicht zu steil");
    assert.deepEqual(intent.desiredFeatures, ["quiet"]);
    assert.deepEqual(intent.avoidFeatures, ["steepClimbs"]);
  });

  it("does not turn an out-and-back request into repeated-path avoidance", () => {
    const intent = remote("Schierke zum Brocken hin und zurück");
    assert.deepEqual(intent.avoidFeatures, []);
  });

  it("keeps a must-have only when the prompt states a requirement", () => {
    const wish = remote("Runde mit Wasserfall", {
      mustHaveExperiences: ["waterfall"]
    });
    assert.deepEqual(wish.mustHaveExperiences, []);
    assert.deepEqual(wish.preferredExperiences, ["waterfall"]);

    const requirement = remote("Runde, unbedingt mit Wasserfall", {
      mustHaveExperiences: ["waterfall"],
      preferredExperiences: ["waterfall", "peak", "castle"]
    });
    assert.deepEqual(requirement.mustHaveExperiences, ["waterfall"]);
    assert.deepEqual(requirement.preferredExperiences, ["peak"]);
  });

  it("drops an elevation limit the user never wrote", () => {
    assert.equal(
      remote("Runde max 1.200 hm", { maxElevationGainMeters: 1200 })
        .maxElevationGainMeters,
      1200
    );
    assert.equal(
      remote("Runde mit Aussicht", { maxElevationGainMeters: 500 })
        .maxElevationGainMeters,
      null
    );
  });

  it("marks a wish kind as required only when the prompt states a requirement", () => {
    const understanding = { wishKinds: ["waterfall", "hut", "castle"], requiredWishKinds: ["waterfall"] };
    const requirement = remote("Runde, unbedingt mit Wasserfall, gern mit Hütte und Burg", { understanding });
    assert.deepEqual(requirement.understanding.requiredWishKinds, ["waterfall"]);
    // The research contract's fields follow from the same wishes.
    assert.deepEqual(requirement.mustHaveExperiences, ["waterfall"]);
    assert.deepEqual(requirement.preferredExperiences, ["alpineHut"]);

    const wish = remote("Runde mit Wasserfall, Hütte und Burg", { understanding });
    assert.deepEqual(wish.understanding.requiredWishKinds, []);
    assert.deepEqual(wish.mustHaveExperiences, []);
    assert.deepEqual(wish.preferredExperiences, ["waterfall", "alpineHut"]);
  });

  it("binds a requirement word to the clause of the wish", () => {
    const understanding = { wishKinds: ["waterfall", "lake"], requiredWishKinds: ["waterfall", "lake"] };
    const required = (prompt) => remote(prompt, { understanding }).understanding.requiredWishKinds;
    assert.deepEqual(required("Runde bei Schierke, muss unter 12 km bleiben, gern mit See und Wasserfall"), []);
    assert.deepEqual(required("Runde bei Schierke, unbedingt mit Wasserfall, gern See"), ["waterfall"]);
    assert.deepEqual(required("Runde, ich will unbedingt einen Wasserfall und einen See sehen"), ["waterfall", "lake"]);
  });

  it("never requires a kind that is not among the wishes", () => {
    const intent = remote("Runde bei Schierke, muss unter 12 km bleiben", {
      understanding: { wishKinds: [], requiredWishKinds: ["lake"] }
    });
    assert.deepEqual(intent.understanding.requiredWishKinds, []);
    assert.deepEqual(intent.mustHaveExperiences, []);
  });

  it("takes the stated climb limit from the understanding", () => {
    const intent = remote("Runde bei Schierke, max 600 hm", {
      understanding: { maximumElevationGainMeters: 600 }
    });
    assert.equal(intent.maxElevationGainMeters, 600);
  });

  it("returns empty experience fields when the provider omits them", () => {
    const intent = remote("15 km Runde bei Schierke");
    assert.deepEqual(intent.mustHaveExperiences, []);
    assert.deepEqual(intent.preferredExperiences, []);
    assert.equal(intent.maxElevationGainMeters, null);
  });
});

function jsonResponse(payload) {
  return new Response(JSON.stringify(payload), {
    headers: { "Content-Type": "application/json" }
  });
}

it("model locations the user never wrote are dropped; typos and added regions stay", async () => {
  const { groundedLocationOrNull, sanitizeIntent } = await import("../src/parseIntent.js");
  assert.equal(groundedLocationOrNull("Harz", "Ich möchte zum Brocken wandern"), null);
  assert.equal(groundedLocationOrNull("Ilsenburg, Harz", "von illsenburg zum Brocken"), "Ilsenburg, Harz");
  assert.equal(groundedLocationOrNull("Bad Harzburg", "von Harzburg auf den Brocken"), "Bad Harzburg");
  assert.equal(groundedLocationOrNull("Sächsische Schweiz", "Wanderung in der sächsischen Schweiz"), "Sächsische Schweiz");
  const intent = sanitizeIntent({ activityType: "hiking", routeType: "loop", startLocationQuery: "Harz",
    endLocationQuery: null, regionQuery: "Harz", desiredFeatures: [], avoidFeatures: [],
    understanding: { mustVisitPlaces: ["Brocken"] } }, "Ich möchte zum Brocken wandern");
  assert.equal(intent.startLocationQuery, null);
  assert.equal(intent.regionQuery, null);
  assert.deepEqual(intent.understanding.mustVisitPlaces, ["Brocken"]);
});
