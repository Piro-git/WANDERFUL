// Offline dry run of the public App Store lane's backend configuration.
//
//   node scripts/check-public-lane-config.js [path/to/file.env]
//   node scripts/check-public-lane-config.js --submission path/to/file.env
//
// The steps around it are in docs/release/PUBLIC_LANE_CUTOVER_PLAN_V1.md.
//
// Default input: config/public-lane.example.env (fake placeholder values only).
// The environment is built from the file alone: process.env is never read, so
// real credentials in the shell cannot leak into or change the result. There is
// no network access, no database connection and no file is written. Output is
// one PASS/FAIL/SKIP line per check id plus a decision; values, key contents
// and parse-error line contents are never printed.
import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { accountDatabaseConfiguration } from "../src/accounts/vercelAccountRuntime.js";
import { createAppleAccountRuntime } from "../src/accounts/accountRuntime.js";
import { endpointConfiguration } from "../src/appAttest/appAttestEndpoint.js";
import { appAttestVerifierConfiguration } from "../src/appAttest/appAttestVerifier.js";
import { intentAuthorizationConfiguration, routeAuthorizationConfiguration } from "../src/appAttest/routeSessionAuthorizer.js";
import { evaluateProductionConfiguration } from "../src/operations/productionConfiguration.js";
import { OWNER_CA_FINGERPRINT, OWNER_POOLER_HOST, OWNER_PROJECT_REF } from "../src/ownerAccess/vercelOwnerRuntime.js";
import { personalTestEnabled } from "../src/personalTest/personalTestService.js";
import { prepareVercelDatabaseCA, requireVerifiedDatabaseTLS, VERCEL_DATABASE_CA_PATH } from "../src/operations/vercelDatabaseCA.js";
import { createRuntimePools } from "../src/operations/serviceLifecycle.js";
import { stagingDatabaseIdentityConfiguration } from "../src/operations/stagingDatabaseAdmission.js";

const here = dirname(fileURLToPath(import.meta.url));
export const DEFAULT_ENV_FILE = resolve(here, "../config/public-lane.example.env");

// Owner decision of 2027-01-02: 45 plans a day for everyone together, 12 units each.
// Route changes draw on the same units. The Buddy chat has a limit of its own.
// Changing it means changing this number and the cut-over plan together.
export const LAUNCH_PLANS_PER_DAY = 45;
const PLAN_COST = 12;
export const MAXIMUM_CHAT_ANSWERS_PER_DAY = 1000;

// Roles that exist in the production database. Admission needs all three names.
const LIVE_DATABASE_ROLES = {
  APP_ATTEST_RUNTIME_ROLE: "app_security_runtime_role",
  APP_ATTEST_CONTROL_ROLE: "pruner_role",
  APP_ATTEST_OPERATOR_ROLE: "migration_role"
};

// Every key the launch sets itself. Vercel still holds values from the earlier
// test lanes, and a key left out of the launch file would silently keep its old
// value there. So a missing key fails by name, even where the code has a default.
export const SUBMISSION_REQUIRED_KEYS = Object.freeze([
  "NODE_ENV", "TRAILMIND_RELEASE_STAGE", "TRAILMIND_RUNTIME_PROFILE", "TRAILMIND_APPLICATION_SCHEMA",
  "PERSONAL_TEST_ENABLED", "OWNER_ACCESS_CAMPAIGN_ENABLED", "SHARED_OUTINGS_ENABLED",
  "ROUTE_PROVIDER_ENABLED", "INTENT_PROVIDER_ENABLED", "PREPARATION_AI_ENABLED", "LLM_FIRST_PLANNING_ENABLED",
  "DYNAMIC_RESEARCH_ENABLED", "DYNAMIC_WEB_RESEARCH_ENABLED", "DYNAMIC_INTERACTIVE_WEB_RESEARCH_ENABLED",
  "OUTDOOR_EVIDENCE_PROVIDER_ENABLED", "OUTDOOR_RESEARCH_PLANNING_ENABLED", "OUTDOOR_ROUTABLE_HIGHLIGHT_ACCESS_ENABLED",
  "ROUTE_ALLOW_INSECURE_LOCAL_ROUTING", "INTENT_ALLOW_INSECURE_LOCAL_PARSING", "INTENT_ALLOW_DETERMINISTIC_MOCK",
  "OUTDOOR_RESEARCH_PLANNING_ALLOW_INSECURE_LOCAL", "APP_ATTEST_ALLOW_IN_MEMORY",
  "AI_PROVIDER", "GOOGLE_API_KEY", "GOOGLE_MODEL", "GRAPHHOPPER_API_KEY", "GEOAPIFY_API_KEY", "DYNAMIC_HIKING_PROVIDER",
  "DYNAMIC_RESEARCH_USER_AGENT", "DYNAMIC_RESEARCH_BUDGET_APPROVAL_ID", "DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT",
  "DYNAMIC_RESEARCH_CONCURRENCY_CEILING", "PLAN_TALK_ANSWERS_PER_DAY",
  "APP_ATTEST_APP_ID_PREFIX", "APP_ATTEST_BUNDLE_ID", "APP_ATTEST_ENVIRONMENT",
  "APP_ATTEST_ALLOWED_VALIDATION_CATEGORIES", "APP_ATTEST_ALLOWED_BUNDLE_VERSIONS",
  "APP_ATTEST_DATABASE_URL", "APP_ATTEST_DATABASE_CA_PEM", "APP_ATTEST_DATABASE_CA_SHA256", "APP_ATTEST_DATABASE_POOL_MAX",
  "APP_ATTEST_RUNTIME_ROLE", "APP_ATTEST_CONTROL_ROLE", "APP_ATTEST_OPERATOR_ROLE",
  "ROUTE_GLOBAL_MAX_COST", "ROUTE_GLOBAL_WINDOW_SECONDS", "ROUTE_GLOBAL_MAX_CONCURRENCY", "ROUTE_GLOBAL_LEASE_TTL_SECONDS",
  "APP_ATTEST_INSTALLATION_MAX_COST", "APP_ATTEST_INSTALLATION_WINDOW_SECONDS",
  "INTENT_GLOBAL_MAX_COST", "INTENT_GLOBAL_WINDOW_SECONDS", "INTENT_GLOBAL_MAX_CONCURRENCY",
  "APP_ATTEST_INTENT_INSTALLATION_MAX_COST", "APP_ATTEST_INTENT_INSTALLATION_WINDOW_SECONDS",
  "APP_ATTEST_CHALLENGE_EDGE_MAXIMUM", "APP_ATTEST_REGISTRATION_EDGE_MAXIMUM",
  "APP_ATTEST_ROUTE_SESSION_EDGE_MAXIMUM", "APP_ATTEST_ROUTE_SESSION_KEY_MAXIMUM",
  "APPLE_ACCOUNT_ENABLED", "APPLE_ACCOUNT_CLIENT_ID", "APPLE_ACCOUNT_CLIENT_IDS", "APPLE_ACCOUNT_TEAM_ID",
  "APPLE_ACCOUNT_KEY_ID", "APPLE_ACCOUNT_PRIVATE_KEY", "APPLE_ACCOUNT_DATABASE_URL",
  "APPLE_ACCOUNT_ENCRYPTION_KEY", "APPLE_ACCOUNT_SUBJECT_HASH_KEY", "APPLE_ACCOUNT_SESSION_HASH_KEY"
]);
// Needed in addition once hikes are routed by openrouteservice: its key, and the
// three hosted map archives its loops are planned on.
export const SUBMISSION_HIKING_KEYS = Object.freeze([
  "OPENROUTESERVICE_API_KEY", "DYNAMIC_HIKING_TERRAIN_ARCHIVE", "DYNAMIC_HIKING_JUNCTIONS_ARCHIVE", "DYNAMIC_HIKING_PLACES_ARCHIVE"
]);

// The built pages, as the sources also hold hidden sentences for later.
const readPrivacyPages = () => ["privacy.html", "datenschutz.html"].map(page =>
  readFileSync(resolve(here, "../../wanderful-landing-trail-buddy/site", page), "utf8"));

export function parseEnvFile(text) {
  const env = Object.create(null);
  const lines = text.split(/\r?\n/);
  for (let index = 0; index < lines.length; index += 1) {
    const line = lines[index].trim();
    if (line === "" || line.startsWith("#")) continue;
    const match = /^([A-Z][A-Z0-9_]*)=(.*)$/.exec(line);
    // Report the line number only: a malformed line may contain a real secret.
    if (!match) throw new Error(`env_file_line_${index + 1}_malformed`);
    if (Object.hasOwn(env, match[1])) throw new Error(`env_file_line_${index + 1}_duplicate_key`);
    let value = match[2];
    if (value.length >= 2 && (value[0] === '"' || value[0] === "'") && value.at(-1) === value[0]) {
      const quote = value[0];
      value = value.slice(1, -1);
      // `vercel env pull` writes multi-line values such as PEM certificates with \n escapes.
      if (quote === '"') value = value.replace(/\\n/g, "\n");
    } else {
      // An unquoted value ends at an inline comment, as in dotenv files.
      value = value.replace(/\s+#.*$/, "");
    }
    env[match[1]] = value;
  }
  return { ...env };
}

class StubPool {
  constructor() {}
  on() {}
  async end() {}
  async connect() { throw new Error("dry_run_has_no_database"); }
  async query() { throw new Error("dry_run_has_no_database"); }
}

const dryRunFileSystem = { writeFileSync() {}, renameSync() {}, rmSync() {} };

export function runPublicLaneChecks(env, { submission = false, privacyPages } = {}) {
  const checks = [];
  const add = (id, status) => checks.push({ id, status });
  const check = (id, operation) => {
    try {
      const outcome = operation();
      add(id, outcome === "skip" ? "skip" : "pass");
    } catch {
      add(id, "fail");
    }
  };

  // 1. The same gate the Vercel entrypoint applies to every cold start.
  const report = evaluateProductionConfiguration(env);
  for (const item of report.checks) add(`production_configuration.${item.id}`, item.status);

  // 2. Public-lane requirements that the generic gate deliberately allows to differ.
  check("public_lane.release_stage_public", () => {
    if (env.TRAILMIND_RELEASE_STAGE !== "public") throw new Error("stage");
  });
  check("public_lane.dynamic_research_profile_enabled", () => {
    if (env.DYNAMIC_RESEARCH_ENABLED !== "true" || env.TRAILMIND_RUNTIME_PROFILE !== "dynamic-research-v1") {
      throw new Error("profile");
    }
  });
  // The public iOS planning build offers optional packing suggestions on
  // verified hikes. A disabled endpoint would return 503 for every tap.
  check("public_lane.packing_suggestions_enabled", () => {
    if (env.PREPARATION_AI_ENABLED !== "true") throw new Error("preparation");
  });
  check("public_lane.search_grounding_disabled", () => {
    if (env.DYNAMIC_INTERACTIVE_WEB_RESEARCH_ENABLED === "true") throw new Error("grounding");
  });
  check("public_lane.personal_test_lane_disabled", () => {
    if (personalTestEnabled(env)) throw new Error("personal");
  });
  check("public_lane.owner_access_campaign_not_blocking", () => {
    if (env.OWNER_ACCESS_CAMPAIGN_ENABLED === "true") throw new Error("campaign");
  });

  // 3. Database URL / role shape (what startup checks before any connection).
  check("database.url_verified_tls_shape", () => requireVerifiedDatabaseTLS(env));
  check("database.url_session_mode_port_and_database", () => {
    const url = new URL(env.APP_ATTEST_DATABASE_URL);
    if ((url.port !== "" && url.port !== "5432") || url.pathname !== "/postgres" || !url.password) throw new Error("url");
  });
  check("database.roles_distinct_and_not_privileged", () => stagingDatabaseIdentityConfiguration(env));
  check("database.url_user_matches_runtime_role", () => {
    const { runtimeRole } = stagingDatabaseIdentityConfiguration(env);
    const user = decodeURIComponent(new URL(env.APP_ATTEST_DATABASE_URL).username).split(".", 1)[0].toLowerCase();
    if (user !== runtimeRole) throw new Error("role");
  });
  check("database.ca_material", () => {
    if (env.APP_ATTEST_DATABASE_CA_PEM === undefined && env.APP_ATTEST_DATABASE_CA_SHA256 === undefined) return "skip";
    if (new URL(env.APP_ATTEST_DATABASE_URL).searchParams.get("sslrootcert") !== VERCEL_DATABASE_CA_PATH) throw new Error("path");
    // Validates PEM/fingerprint/validity; the stub file system writes nothing.
    prepareVercelDatabaseCA(env, { fs: dryRunFileSystem });
  });
  check("database.runtime_pool_and_admission_probe_build", () => {
    createRuntimePools(env, StubPool, []);
  });

  // The generic gate accepts deliberately fake identities for offline development.
  // For a submission, also bind both independent services to the actual iOS build.
  if (submission) {
    const { product } = JSON.parse(readFileSync(resolve(here, "../../scripts/release-contract.json"), "utf8"));
    const openRouteService = [env.DYNAMIC_HIKING_PROVIDER, env.DYNAMIC_HIKING_LOOP_PROVIDER].includes("openrouteservice");
    for (const key of [...SUBMISSION_REQUIRED_KEYS, ...(openRouteService ? SUBMISSION_HIKING_KEYS : [])]) {
      if (!env[key]?.trim()) add(`submission.missing.${key}`, "fail");
    }
    // Both public privacy pages must name the service that gets the coordinates
    // of a hike. Geoapify is named there for place search only, never for paths.
    check("submission.disclosed_routing_provider", () => {
      const standard = env.DYNAMIC_HIKING_PROVIDER || "graphhopper";
      const pages = privacyPages ?? readPrivacyPages();
      for (const provider of new Set([standard, env.DYNAMIC_HIKING_LOOP_PROVIDER || standard])) {
        if (!["graphhopper", "openrouteservice"].includes(provider) ||
            !pages.every(page => page.toLowerCase().includes(provider))) throw new Error("routing_disclosure");
      }
    });
    check("submission.hiking_archives", () => {
      for (const key of SUBMISSION_HIKING_KEYS.slice(1)) {
        if (!env[key]) { if (openRouteService) throw new Error("archive"); continue; }
        const url = new URL(env[key]);
        if (url.protocol !== "https:" || url.username || url.search || url.hash) throw new Error("archive");
      }
    });
    // The research and condition steps accept this model only.
    check("submission.supported_model", () => {
      if (env.AI_PROVIDER !== "google" || env.GOOGLE_MODEL !== "gemini-3.8-flash") throw new Error("model");
    });
    check("submission.no_example_values", () => {
      if (Object.values(env).some(value => /FAKE-PLACEHOLDER|example[.]invalid|fakeprojectref|FAKE0TEAM0/i.test(value))) {
        throw new Error("example");
      }
    });
    check("submission.app_attest_identity", () => {
      const verifier = appAttestVerifierConfiguration(env);
      if (verifier.bundleId !== product.bundle_identifier || verifier.environment !== "production" ||
          !/^[A-Z0-9]{10}$/.test(verifier.appIdPrefix) || verifier.appIdPrefix !== env.APPLE_ACCOUNT_TEAM_ID) {
        throw new Error("identity");
      }
    });
    // Apple does not say whether the attested "bundle version" is the build number
    // or the marketing version. Listing only one of them could lock out every phone.
    check("submission.app_attest_bundle_versions", () => {
      const { allowedBundleVersions: versions } = appAttestVerifierConfiguration(env);
      if (!versions.includes(product.build_number) || !versions.includes(product.marketing_version)) throw new Error("versions");
    });
    // Both distribution channels use the same public host. A TestFlight-only
    // rehearsal can pass while a customer installation would be denied.
    check("submission.app_attest_distribution", () => {
      const { allowedValidationCategories: categories } = appAttestVerifierConfiguration(env);
      if (categories.length !== 2 || !categories.includes(2) || !categories.includes(4)) {
        throw new Error("distribution");
      }
    });
    check("submission.app_attest_database", () => {
      const url = new URL(env.APP_ATTEST_DATABASE_URL);
      if (url.hostname !== OWNER_POOLER_HOST || url.port !== "5432" ||
          decodeURIComponent(url.username) !== `${LIVE_DATABASE_ROLES.APP_ATTEST_RUNTIME_ROLE}.${OWNER_PROJECT_REF}` ||
          env.APP_ATTEST_DATABASE_CA_SHA256 !== OWNER_CA_FINGERPRINT || env.TRAILMIND_APPLICATION_SCHEMA !== "trailmind_app" ||
          Object.entries(LIVE_DATABASE_ROLES).some(([key, role]) => env[key] !== role)) throw new Error("database");
    });
    check("submission.launch_budget", () => {
      const units = LAUNCH_PLANS_PER_DAY * PLAN_COST;
      const device = Number(env.APP_ATTEST_INSTALLATION_MAX_COST);
      if (env.DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT !== String(LAUNCH_PLANS_PER_DAY) ||
          env.ROUTE_GLOBAL_MAX_COST !== String(units) || env.INTENT_GLOBAL_MAX_COST !== String(units) ||
          // One phone must not be able to use up the day for everyone.
          !(device >= PLAN_COST && device <= units / 2)) throw new Error("budget");
    });
    // Unset or 0 switches the chat off, and it belongs to version 1.0. An answer
    // costs about 0.6 US cents, so a slip of the keyboard must not allow thousands.
    check("submission.chat_budget", () => {
      const answers = env.PLAN_TALK_ANSWERS_PER_DAY ?? "";
      if (!/^[1-9]\d{0,3}$/.test(answers) || Number(answers) > MAXIMUM_CHAT_ANSWERS_PER_DAY) throw new Error("chat");
    });
    // The planner's own bounds are wider; these leftovers of an earlier test lane
    // would quietly weaken every plan of the public lane only.
    check("submission.no_leftover_throttles", () => {
      if (["DYNAMIC_RESEARCH_MAX_ROUTES", "DYNAMIC_RESEARCH_MAX_GENERATIONS", "DYNAMIC_RESEARCH_MAX_CURRENT_INFORMATION_GENERATIONS"]
        .some(key => env[key] !== undefined)) throw new Error("throttle");
    });
    // api/index.js passes no client address, so behind Vercel's proxy the "edge"
    // limits are shared by all users. One plan opens two sessions of two attempts.
    check("submission.session_rate_limits", () => {
      const limits = endpointConfiguration(env);
      routeAuthorizationConfiguration(env);
      intentAuthorizationConfiguration(env);
      if (limits.challengeEdgeMaximum < 300 || limits.registrationEdgeMaximum < 300 || limits.routeSessionEdgeMaximum < 300 ||
          limits.routeSessionKeyMaximum < 40 || limits.routeSessionMaximumCost < PLAN_COST) throw new Error("rate_limits");
    });
    check("submission.features_outside_v1_disabled", () => {
      if (env.PERSONAL_TEST_ENABLED !== "false" || env.OWNER_ACCESS_CAMPAIGN_ENABLED !== "false" ||
          env.SHARED_OUTINGS_ENABLED !== "false" || env.DYNAMIC_INTERACTIVE_WEB_RESEARCH_ENABLED !== "false" ||
          env.DYNAMIC_HIKING_STARTS || env.NODE_TLS_REJECT_UNAUTHORIZED) throw new Error("features");
    });
    check("submission.apple_account_identity", () => {
      if (env.APPLE_ACCOUNT_ENABLED !== "true" || env.APPLE_ACCOUNT_CLIENT_ID !== product.bundle_identifier ||
          env.APPLE_ACCOUNT_CLIENT_IDS !== product.bundle_identifier) throw new Error("client");
    });
    check("submission.apple_account_database", () => {
      if (!env.APP_ATTEST_DATABASE_CA_PEM) throw new Error("ca");
      accountDatabaseConfiguration(env, { fs: dryRunFileSystem });
    });
    check("submission.apple_account_runtime", () => {
      const keys = [env.APPLE_ACCOUNT_ENCRYPTION_KEY, env.APPLE_ACCOUNT_SUBJECT_HASH_KEY, env.APPLE_ACCOUNT_SESSION_HASH_KEY];
      if (new Set(keys).size !== 3 || keys.some(key => typeof key !== "string" ||
          Buffer.from(key, "base64url").length !== 32 || Buffer.from(key, "base64url").toString("base64url") !== key)) {
        throw new Error("keys");
      }
      const runtime = createAppleAccountRuntime({
        env, pool: new StubPool(), fetchImpl: async () => { throw new Error("dry_run_has_no_network"); }
      });
      if (!runtime) throw new Error("disabled");
    });
  }

  return checks;
}

export function formatReport(checks) {
  const failed = checks.filter((item) => item.status === "fail").length;
  const lines = checks.map((item) => `${item.status.toUpperCase().padEnd(4)} ${item.id}`);
  lines.push(failed === 0 ? "RESULT ready (no network or database was contacted)" : `RESULT blocked (${failed} failed)`);
  return { text: lines.join("\n") + "\n", failed };
}

export function main(argv = process.argv.slice(2), write = (text) => process.stdout.write(text)) {
  const submission = argv[0] === "--submission";
  const args = submission ? argv.slice(1) : argv;
  if (args.length > 1 || (submission && !args[0]) || args[0]?.startsWith("-")) {
    write("FAIL invalid_arguments\nRESULT blocked (1 failed)\n");
    return 1;
  }
  const file = args[0] === undefined ? DEFAULT_ENV_FILE : resolve(args[0]);
  let env;
  try {
    env = parseEnvFile(readFileSync(file, "utf8"));
  } catch (error) {
    const code = /^env_file_line_\d+_(malformed|duplicate_key)$/.test(error?.message ?? "") ? error.message : "env_file_unreadable";
    write(`FAIL ${code}\nRESULT blocked (1 failed)\n`);
    return 1;
  }
  write(submission ? "Submission configuration only. No live verification.\n" :
    "Planning configuration only. Use --submission with an explicit file for V1 accounts and build identity.\n");
  const { text, failed } = formatReport(runPublicLaneChecks(env, { submission }));
  write(text);
  return failed === 0 ? 0 : 1;
}

if (typeof process.argv[1] === "string" && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  process.exitCode = main();
}
