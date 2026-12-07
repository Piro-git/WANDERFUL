export const DEFAULT_OPENROUTER_MODEL = "openai/gpt-4o-mini";
export const DEFAULT_GOOGLE_MODEL = "gemini-3.8-flash";
export const DEFAULT_INTENT_PROVIDER_TIMEOUT_MS = 24_000;
export const MAX_INTENT_PROVIDER_TIMEOUT_MS = 30_000;
export const DEFAULT_INTENT_PROVIDER_HEDGE_DELAY_MS = 10_000;
export const MIN_INTENT_PROVIDER_HEDGE_DELAY_MS = 1_000;
export const MAX_INTENT_PROVIDER_HEDGE_DELAY_MS = 20_000;

export const OPENROUTER_CHAT_COMPLETIONS_URL =
  "https://openrouter.ai/api/v1/chat/completions";
export const GOOGLE_INTERACTIONS_URL =
  "https://generativelanguage.googleapis.com/v1beta/interactions";

export const UNDERSTANDING_COMPANIONS = Object.freeze([
  "children",
  "dog",
  "seniors",
  "stroller",
  "wheelchair",
  "beginners"
]);

// Kinds of mapped places a user can wish to see on the way. Shared with place
// discovery and the wish check; overnight stays are handled separately.
export const WISH_KINDS = Object.freeze([
  "viewpoint",
  "peak",
  "waterfall",
  "lake",
  "hut",
  "landmark",
  "castle",
  "cave",
  "gorge",
  "rock",
  "food",
  "swimming",
  "spring"
]);

// Specific mapped-feature wishes in the research contract's vocabulary. The
// model never fills these: they are derived from understanding.wishKinds and
// requiredWishKinds, so a wish is stated once. Requested experiences only;
// whether a route reaches one is decided later from routed geometry and
// mapped evidence, never by the intent parser.
export const EXPERIENCE_VALUES = Object.freeze([
  "viewpoint",
  "waterfall",
  "peak",
  "lake",
  "alpineHut"
]);

// Response fields the application derives after the model answered. They are
// part of the parse-intent response but not of the schema the model fills.
export const DERIVED_INTENT_FIELDS = Object.freeze([
  "mustHaveExperiences",
  "preferredExperiences",
  "maxElevationGainMeters"
]);

export const intentJsonSchema = {
  type: "object",
  additionalProperties: false,
  required: [
    "activityType",
    "routeType",
    "startLocationQuery",
    "endLocationQuery",
    "regionQuery",
    "targetDistanceKm",
    "targetDurationMinutes",
    "durationDays",
    "startSuggestion",
    "difficulty",
    "desiredFeatures",
    "avoidFeatures",
    "transportMode",
    "bikeType",
    "bikeAssist",
    "rawPrompt",
    "parserSource",
    "confidence",
    "understanding"
  ],
  properties: {
    activityType: {
      anyOf: [
        { type: "string", enum: ["hiking", "trailRunning", "biking"] },
        { type: "null" }
      ]
    },
    routeType: {
      anyOf: [
        { type: "string", enum: ["loop", "pointToPoint"] },
        { type: "null" }
      ]
    },
    startLocationQuery: {
      anyOf: [{ type: "string", maxLength: 160 }, { type: "null" }]
    },
    endLocationQuery: {
      anyOf: [{ type: "string", maxLength: 160 }, { type: "null" }]
    },
    regionQuery: {
      anyOf: [{ type: "string", maxLength: 160 }, { type: "null" }]
    },
    targetDistanceKm: {
      anyOf: [{ type: "number", minimum: 0.1, maximum: 300 }, { type: "null" }]
    },
    targetDurationMinutes: {
      anyOf: [{ type: "number", minimum: 5, maximum: 10080 }, { type: "null" }]
    },
    // Days of a trip the user plainly asks to spread over several days. Null for
    // an outing of one day or less. The app plans such a trip with its multi-day flow.
    durationDays: {
      anyOf: [{ type: "number", minimum: 2, maximum: 30 }, { type: "null" }]
    },
    // A start (and, for a journey or multi-day trip, an end) the model suggests when the user
    // names only an area and no start. A suggestion, never the user's own place: the app shows
    // it as suggested, and real research and routing check what is actually there.
    startSuggestion: {
      anyOf: [
        {
          type: "object",
          additionalProperties: false,
          required: ["startLocationQuery", "endLocationQuery", "reason"],
          properties: {
            startLocationQuery: { type: "string", maxLength: 160 },
            endLocationQuery: { anyOf: [{ type: "string", maxLength: 160 }, { type: "null" }] },
            reason: { anyOf: [{ type: "string", maxLength: 160 }, { type: "null" }] }
          }
        },
        { type: "null" }
      ]
    },
    difficulty: {
      anyOf: [
        { type: "string", enum: ["easy", "moderate", "hard"] },
        { type: "null" }
      ]
    },
    desiredFeatures: {
      type: "array",
      maxItems: 12,
      items: {
        type: "string",
        enum: ["viewpoint", "forest", "water", "quiet", "sunset", "lowRepeat", "loop"]
      }
    },
    avoidFeatures: {
      type: "array",
      maxItems: 12,
      items: {
        type: "string",
        enum: ["majorRoads", "steepClimbs", "crowds", "repeatedPath"]
      }
    },
    transportMode: {
      anyOf: [
        { type: "string", enum: ["walking", "cycling"] },
        { type: "null" }
      ]
    },
    bikeType: {
      anyOf: [
        { type: "string", enum: ["touring", "road", "gravel", "mtb"] },
        { type: "null" }
      ]
    },
    bikeAssist: { anyOf: [{ type: "boolean" }, { type: "null" }] },
    rawPrompt: { type: "string", maxLength: 1000 },
    parserSource: { type: "string", enum: ["remoteAI"] },
    confidence: { type: "number", minimum: 0, maximum: 1 },
    understanding: {
      type: "object",
      additionalProperties: false,
      required: [
        "summary",
        "mustVisitPlaces",
        "companions",
        "wishes",
        "wishKinds",
        "requiredWishKinds",
        "namedTrails",
        "maximumDistanceKm",
        "maximumDurationMinutes",
        "maximumElevationGainMeters"
      ],
      properties: {
        summary: { anyOf: [{ type: "string", maxLength: 200 }, { type: "null" }] },
        mustVisitPlaces: {
          type: "array",
          maxItems: 3,
          items: { type: "string", maxLength: 80 }
        },
        companions: {
          type: "array",
          maxItems: 6,
          items: {
            type: "string",
            enum: UNDERSTANDING_COMPANIONS
          }
        },
        wishes: {
          type: "array",
          maxItems: 6,
          items: { type: "string", maxLength: 60 }
        },
        wishKinds: {
          type: "array",
          maxItems: 8,
          items: { type: "string", enum: WISH_KINDS }
        },
        // The wishKinds the user stated as a requirement ("unbedingt", "must").
        requiredWishKinds: {
          type: "array",
          maxItems: 8,
          items: { type: "string", enum: WISH_KINDS }
        },
        namedTrails: {
          type: "array",
          maxItems: 3,
          items: { type: "string", maxLength: 80 }
        },
        maximumDistanceKm: {
          anyOf: [{ type: "number", minimum: 0.5, maximum: 100 }, { type: "null" }]
        },
        maximumDurationMinutes: {
          anyOf: [{ type: "number", minimum: 10, maximum: 1440 }, { type: "null" }]
        },
        maximumElevationGainMeters: {
          anyOf: [{ type: "number", minimum: 10, maximum: 5000 }, { type: "null" }]
        }
      }
    }
  }
};

export const responseFormat = {
  type: "json_schema",
  json_schema: {
    name: "trailmind_adventure_intent",
    strict: true,
    schema: intentJsonSchema
  }
};

export const googleResponseFormat = {
  type: "text",
  mime_type: "application/json",
  schema: intentJsonSchema
};
