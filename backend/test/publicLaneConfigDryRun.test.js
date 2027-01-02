import test from 'node:test';
import {fileURLToPath} from 'node:url';
import assert from 'node:assert/strict';
import {readFileSync, mkdtempSync, writeFileSync, rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {execFileSync, spawnSync} from 'node:child_process';
import {createHash, generateKeyPairSync, randomBytes} from 'node:crypto';
import {ACCOUNT_DATABASE_ROLE} from '../src/accounts/vercelAccountRuntime.js';
import {OWNER_CA_FINGERPRINT, OWNER_POOLER_HOST, OWNER_PROJECT_REF} from '../src/ownerAccess/vercelOwnerRuntime.js';
import {DEFAULT_ENV_FILE, LAUNCH_PLANS_PER_DAY, SUBMISSION_HIKING_KEYS, SUBMISSION_REQUIRED_KEYS,
  parseEnvFile, runPublicLaneChecks, formatReport, main} from '../scripts/check-public-lane-config.js';

const example = () => parseEnvFile(readFileSync(DEFAULT_ENV_FILE, 'utf8'));
const failing = (env) => runPublicLaneChecks(env).filter((item) => item.status === 'fail').map((item) => item.id);
const run = (env) => { let out = ''; const code = main([writeTemp(env)], (text) => { out += text; }); return {code, out}; };
let directory;
test.before(() => { directory = mkdtempSync(join(tmpdir(), 'public-lane-dry-run-')); });
test.after(() => { rmSync(directory, {recursive: true, force: true}); });
const writeTemp = (env, name = 'case.env') => {
  const file = join(directory, name);
  writeFileSync(file, Object.entries(env).filter(([, value]) => value !== undefined).map(([key, value]) => `${key}=${value}`).join('\n'));
  return file;
};

test('the committed example is a complete fake set and passes without printing values', () => {
  const env = example();
  assert.equal(env.APP_ATTEST_ALLOWED_VALIDATION_CATEGORIES, '2,4');
  assert.deepEqual(failing(env), []);
  let out = '';
  assert.equal(main([], (text) => { out += text; }), 0);
  assert.match(out, /RESULT ready/);
  for (const value of Object.values(env)) if (/FAKE|fake/.test(value)) assert.ok(!out.includes(value), 'value leaked into output');
  assert.ok(!/FAKE|fakeprojectref|example\.invalid/.test(out));
  // Only fake placeholders: no real-looking key material or hosts.
  const text = readFileSync(DEFAULT_ENV_FILE, 'utf8');
  assert.ok(!/AIza|sk-|eyJ|supabase\.co|vercel\.app/.test(text));
});

test('each required key missing blocks the lane with a named failing check', () => {
  const required = [
    'NODE_ENV','TRAILMIND_RELEASE_STAGE','TRAILMIND_RUNTIME_PROFILE','ROUTE_PROVIDER_ENABLED','INTENT_PROVIDER_ENABLED','LLM_FIRST_PLANNING_ENABLED',
    'DYNAMIC_RESEARCH_ENABLED','DYNAMIC_WEB_RESEARCH_ENABLED','PREPARATION_AI_ENABLED','INTENT_ALLOW_INSECURE_LOCAL_PARSING','INTENT_ALLOW_DETERMINISTIC_MOCK','APP_ATTEST_ALLOW_IN_MEMORY',
    'AI_PROVIDER','GOOGLE_API_KEY','GRAPHHOPPER_API_KEY','DYNAMIC_RESEARCH_USER_AGENT','DYNAMIC_RESEARCH_BUDGET_APPROVAL_ID','DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT',
    'APP_ATTEST_APP_ID_PREFIX','APP_ATTEST_BUNDLE_ID','APP_ATTEST_ENVIRONMENT','APP_ATTEST_ALLOWED_VALIDATION_CATEGORIES','APP_ATTEST_ALLOWED_BUNDLE_VERSIONS',
    'APP_ATTEST_DATABASE_URL','TRAILMIND_APPLICATION_SCHEMA','APP_ATTEST_RUNTIME_ROLE','APP_ATTEST_CONTROL_ROLE','APP_ATTEST_OPERATOR_ROLE',
    'ROUTE_GLOBAL_MAX_COST','APP_ATTEST_INSTALLATION_MAX_COST','INTENT_GLOBAL_MAX_COST','APP_ATTEST_INTENT_INSTALLATION_MAX_COST',
    'ROUTE_GLOBAL_WINDOW_SECONDS','APP_ATTEST_INSTALLATION_WINDOW_SECONDS','INTENT_GLOBAL_WINDOW_SECONDS','APP_ATTEST_INTENT_INSTALLATION_WINDOW_SECONDS',
    'ROUTE_GLOBAL_MAX_CONCURRENCY','INTENT_GLOBAL_MAX_CONCURRENCY'
  ];
  for (const key of required) {
    const env = example();
    delete env[key];
    assert.notDeepEqual(failing(env), [], `${key} missing must block`);
    const {code, out} = run(env);
    assert.equal(code, 1);
    assert.match(out, /RESULT blocked/);
  }
});

test('public-lane specific mistakes are named', () => {
  assert.deepEqual(failing({...example(), DYNAMIC_INTERACTIVE_WEB_RESEARCH_ENABLED: 'true'}), ['public_lane.search_grounding_disabled']);
  for (const disabled of ['false', '1', 'TRUE', '']) {
    assert.deepEqual(failing({...example(), PREPARATION_AI_ENABLED: disabled}), ['public_lane.packing_suggestions_enabled']);
  }
  assert.ok(failing({...example(), TRAILMIND_RELEASE_STAGE: 'closed_beta'}).includes('public_lane.release_stage_public'));
  assert.ok(failing({...example(), PERSONAL_TEST_ENABLED: 'true'}).includes('public_lane.personal_test_lane_disabled'));
  assert.ok(failing({...example(), OWNER_ACCESS_CAMPAIGN_ENABLED: 'true'}).includes('public_lane.owner_access_campaign_not_blocking'));
  assert.ok(failing({...example(), APP_ATTEST_RUNTIME_ROLE: 'postgres'}).includes('database.roles_distinct_and_not_privileged'));
  assert.ok(failing({...example(), APP_ATTEST_CONTROL_ROLE: 'app_security_runtime_role'}).includes('database.roles_distinct_and_not_privileged'));
  assert.ok(failing({...example(), APP_ATTEST_RUNTIME_ROLE: 'someone_else'}).includes('database.url_user_matches_runtime_role'));
  const url = example().APP_ATTEST_DATABASE_URL;
  assert.ok(failing({...example(), APP_ATTEST_DATABASE_URL: url.replace('sslmode=verify-full', 'sslmode=require')}).includes('database.url_verified_tls_shape'));
  assert.ok(failing({...example(), APP_ATTEST_DATABASE_URL: url.replace(':5432', ':6543')}).includes('database.url_session_mode_port_and_database'));
  assert.ok(failing({...example(), DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT: '5001'}).includes('production_configuration.dynamic_research_configuration'));
  assert.ok(failing({...example(), ROUTE_GLOBAL_MAX_COST: '2412'}).includes('production_configuration.dynamic_research_configuration'));
});

test('1000 plans per day with higher concurrency is accepted, and the shell environment is ignored', () => {
  const env = {...example(), DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT: '1000', ROUTE_GLOBAL_MAX_COST: '12000', INTENT_GLOBAL_MAX_COST: '12000',
    DYNAMIC_RESEARCH_CONCURRENCY_CEILING: '4', ROUTE_GLOBAL_MAX_CONCURRENCY: '4', INTENT_GLOBAL_MAX_CONCURRENCY: '4'};
  assert.deepEqual(failing(env), []);
  const saved = process.env.GOOGLE_API_KEY;
  process.env.GOOGLE_API_KEY = 'shell-value-must-not-matter';
  try {
    const broken = example(); delete broken.GOOGLE_API_KEY;
    assert.ok(failing(broken).length > 0);
  } finally { if (saved === undefined) delete process.env.GOOGLE_API_KEY; else process.env.GOOGLE_API_KEY = saved; }
});

test('parser errors never echo file content', () => {
  const secretLine = 'GOOGLE_API_KEY = real-secret-value';
  assert.throws(() => parseEnvFile(`A=1\n${secretLine}\n`), (error) => error.message === 'env_file_line_2_malformed');
  assert.throws(() => parseEnvFile('A=1\nA=2\n'), (error) => error.message === 'env_file_line_2_duplicate_key');
  const file = join(directory, 'bad.env');
  writeFileSync(file, `${secretLine}\n`);
  let out = '';
  assert.equal(main([file], (text) => { out += text; }), 1);
  assert.ok(!out.includes('real-secret-value'));
  let missing = '';
  assert.equal(main([join(directory, 'nope.env')], (text) => { missing += text; }), 1);
  assert.match(missing, /env_file_unreadable/);
});

test('the command line exits 0 for the example and 1 for a broken file', () => {
  const script = fileURLToPath(new URL('../scripts/check-public-lane-config.js', import.meta.url));
  assert.equal(spawnSync(process.execPath, [script], {env: {PATH: process.env.PATH}}).status, 0);
  const env = example(); delete env.GRAPHHOPPER_API_KEY;
  const result = spawnSync(process.execPath, [script, writeTemp(env, 'cli.env')], {env: {PATH: process.env.PATH}, encoding: 'utf8'});
  assert.equal(result.status, 1);
  assert.match(result.stdout, /FAIL production_configuration\.provider_configuration/);
});

test('a database CA pair is validated when present', (t) => {
  let pem;
  try {
    const key = join(directory, 'ca.key'); const crt = join(directory, 'ca.crt');
    execFileSync('openssl', ['req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-keyout', key, '-out', crt, '-days', '2', '-subj', '/CN=fake-dry-run-ca',
      '-addext', 'basicConstraints=critical,CA:TRUE'], {stdio: 'ignore'});
    pem = readFileSync(crt, 'utf8').trim();
  } catch { t.skip('openssl unavailable'); return; }
  const fingerprint = createHash('sha256').update(Buffer.from(pem.replace(/-----[A-Z ]+-----|\s/g, ''), 'base64')).digest('hex');
  const withCa = {...example(), APP_ATTEST_DATABASE_CA_PEM: pem, APP_ATTEST_DATABASE_CA_SHA256: fingerprint};
  const report = runPublicLaneChecks(withCa);
  assert.equal(report.find((item) => item.id === 'database.ca_material').status, 'pass');
  assert.equal(runPublicLaneChecks({...withCa, APP_ATTEST_DATABASE_CA_SHA256: '0'.repeat(64)}).find((item) => item.id === 'database.ca_material').status, 'fail');
  assert.equal(formatReport(report).failed, 0);
});

test('env files from vercel env pull keep multi-line values and drop inline comments', () => {
  const parsed = parseEnvFile('PEM="line one\\nline two"\nRAW=\'keep\\nas is\'\nLIMIT=200 # owner note\nHASH=a#b\n');
  assert.equal(parsed.PEM, 'line one\nline two');
  assert.equal(parsed.RAW, 'keep\\nas is');
  assert.equal(parsed.LIMIT, '200');
  assert.equal(parsed.HASH, 'a#b');
});

test('submission checks require an explicit file and reject the planning example without exposing it', () => {
  for (const args of [['--submission'], ['--submission', DEFAULT_ENV_FILE, 'extra'], ['--unknown']]) {
    assert.equal(main(args, () => {}), 1);
  }
  let output = '';
  assert.equal(main(['--submission', DEFAULT_ENV_FILE], text => { output += text; }), 1);
  for (const id of ['no_example_values', 'app_attest_identity', 'apple_account_identity',
                    'apple_account_database', 'apple_account_runtime']) {
    assert.ok(output.includes('FAIL submission.' + id));
  }
  assert.doesNotMatch(output, /FAKE|fakeprojectref|fake-pooler|example\.invalid/);
});

// A complete launch configuration. Every secret is generated here and worthless.
const product = JSON.parse(readFileSync(new URL('../../scripts/release-contract.json', import.meta.url))).product;
const secret = () => randomBytes(32).toString('base64url');
const disclosed = {privacyPages: ['GraphHopper and openrouteservice', 'GraphHopper und openrouteservice']};
function launchConfiguration() {
  const sample = example();
  const databaseURL = role => {
    const url = new URL(sample.APP_ATTEST_DATABASE_URL);
    Object.assign(url, {hostname: OWNER_POOLER_HOST, username: role + '.' + OWNER_PROJECT_REF, password: secret()});
    return url.href;
  };
  const units = String(LAUNCH_PLANS_PER_DAY * 12);
  return {
    ...sample, APP_ATTEST_APP_ID_PREFIX: 'TESTTEAM12', APP_ATTEST_BUNDLE_ID: product.bundle_identifier,
    APP_ATTEST_ALLOWED_BUNDLE_VERSIONS: [product.marketing_version, product.build_number, '98'].join(','),
    APP_ATTEST_DATABASE_URL: databaseURL('app_security_runtime_role'), APP_ATTEST_DATABASE_POOL_MAX: '4',
    APP_ATTEST_DATABASE_CA_PEM: readFileSync(new URL('./fixtures/supabase-public-ca-20261005.pem', import.meta.url), 'utf8'),
    APP_ATTEST_DATABASE_CA_SHA256: OWNER_CA_FINGERPRINT,
    APP_ATTEST_CONTROL_ROLE: 'pruner_role', APP_ATTEST_OPERATOR_ROLE: 'migration_role',
    GOOGLE_API_KEY: secret(), GOOGLE_MODEL: 'gemini-3.8-flash', GRAPHHOPPER_API_KEY: secret(), GEOAPIFY_API_KEY: secret(),
    OPENROUTESERVICE_API_KEY: secret(), DYNAMIC_HIKING_PROVIDER: 'openrouteservice',
    DYNAMIC_HIKING_TERRAIN_ARCHIVE: 'https://maps.test/terrain/regions.json',
    DYNAMIC_HIKING_JUNCTIONS_ARCHIVE: 'https://maps.test/junctions/regions.json',
    DYNAMIC_HIKING_PLACES_ARCHIVE: 'https://maps.test/places/regions.json',
    DYNAMIC_RESEARCH_USER_AGENT: 'Wanderful/1.0 (https://getwanderful.app/support)',
    DYNAMIC_RESEARCH_BUDGET_APPROVAL_ID: 'offline-configuration-test',
    DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT: String(LAUNCH_PLANS_PER_DAY), ROUTE_GLOBAL_MAX_COST: units, INTENT_GLOBAL_MAX_COST: units,
    DYNAMIC_RESEARCH_CONCURRENCY_CEILING: '4', ROUTE_GLOBAL_MAX_CONCURRENCY: '4', INTENT_GLOBAL_MAX_CONCURRENCY: '4',
    ROUTE_GLOBAL_LEASE_TTL_SECONDS: '180', PLAN_TALK_ANSWERS_PER_DAY: '300', SHARED_OUTINGS_ENABLED: 'false',
    APP_ATTEST_CHALLENGE_EDGE_MAXIMUM: '1000', APP_ATTEST_REGISTRATION_EDGE_MAXIMUM: '1000',
    APP_ATTEST_ROUTE_SESSION_EDGE_MAXIMUM: '1000', APP_ATTEST_ROUTE_SESSION_KEY_MAXIMUM: '60',
    APPLE_ACCOUNT_ENABLED: 'true', APPLE_ACCOUNT_CLIENT_ID: product.bundle_identifier,
    APPLE_ACCOUNT_CLIENT_IDS: product.bundle_identifier, APPLE_ACCOUNT_DATABASE_URL: databaseURL(ACCOUNT_DATABASE_ROLE),
    APPLE_ACCOUNT_TEAM_ID: 'TESTTEAM12', APPLE_ACCOUNT_KEY_ID: 'TESTKEY123',
    APPLE_ACCOUNT_PRIVATE_KEY: generateKeyPairSync('ec', {namedCurve: 'prime256v1'}).privateKey.export({type: 'pkcs8', format: 'pem'}),
    APPLE_ACCOUNT_ENCRYPTION_KEY: secret(), APPLE_ACCOUNT_SUBJECT_HASH_KEY: secret(), APPLE_ACCOUNT_SESSION_HASH_KEY: secret()
  };
}
const submissionFailures = (env, options = disclosed) => runPublicLaneChecks(env, {submission: true, ...options})
  .filter(item => item.status !== 'pass').map(item => item.id);

test('a complete launch configuration passes and every missing or empty key fails by name', () => {
  const env = launchConfiguration();
  assert.deepEqual(submissionFailures(env), []);
  const keys = [...SUBMISSION_REQUIRED_KEYS, ...SUBMISSION_HIKING_KEYS];
  assert.equal(new Set(keys).size, keys.length);
  // The launch sets exactly these keys, so nothing in the configuration is unchecked.
  assert.deepEqual(Object.keys(env).sort(), [...keys].sort());
  for (const key of keys) {
    for (const value of [undefined, ' ']) {
      const broken = {...env, [key]: value};
      if (value === undefined) delete broken[key];
      assert.ok(submissionFailures(broken).includes('submission.missing.' + key), key);
    }
  }
  // GraphHopper needs neither the openrouteservice key nor the hosted maps.
  const fallback = {...env, DYNAMIC_HIKING_PROVIDER: 'graphhopper'};
  for (const key of SUBMISSION_HIKING_KEYS) delete fallback[key];
  assert.deepEqual(submissionFailures(fallback), []);
});

test('the routing service of the launch must be named on both public privacy pages', () => {
  const env = launchConfiguration();
  const id = 'submission.disclosed_routing_provider';
  assert.deepEqual(submissionFailures(env, {privacyPages: ['openrouteservice', 'GraphHopper']}), [id]);
  assert.deepEqual(submissionFailures({...env, DYNAMIC_HIKING_PROVIDER: 'graphhopper'}, {privacyPages: ['GraphHopper', 'GraphHopper']}), []);
  // Geoapify is disclosed for place search, not for paths.
  for (const selection of [{DYNAMIC_HIKING_LOOP_PROVIDER: 'geoapify'}, {DYNAMIC_HIKING_PROVIDER: 'geoapify'}]) {
    assert.deepEqual(submissionFailures({...env, ...selection}, {privacyPages: ['GraphHopper openrouteservice Geoapify', 'GraphHopper openrouteservice Geoapify']}), [id]);
  }
  assert.deepEqual(submissionFailures({...env, DYNAMIC_HIKING_PROVIDER: 'unknown'}, disclosed), ['production_configuration.hiking_provider', id]);
});

test('V1 checks tie App Attest, Apple account configuration and isolated database roles to the candidate', () => {
  const env = launchConfiguration();
  const failed = overrides => submissionFailures({...env, ...overrides});
  assert.deepEqual(failed({APP_ATTEST_ALLOWED_VALIDATION_CATEGORIES: '4,2'}), []);
  for (const categories of ['1,2', '2', '4', '2,3,4', '2,4,5']) {
    assert.deepEqual(failed({APP_ATTEST_ALLOWED_VALIDATION_CATEGORIES: categories}),
      ['submission.app_attest_distribution']);
  }
  const database = env.APP_ATTEST_DATABASE_URL;
  for (const [overrides, id] of [
    [{APP_ATTEST_ALLOWED_BUNDLE_VERSIONS: 'wrong'}, 'app_attest_bundle_versions'],
    [{APP_ATTEST_ALLOWED_BUNDLE_VERSIONS: product.build_number}, 'app_attest_bundle_versions'],
    [{APP_ATTEST_ALLOWED_BUNDLE_VERSIONS: product.marketing_version}, 'app_attest_bundle_versions'],
    [{APP_ATTEST_BUNDLE_ID: 'com.example.test'}, 'app_attest_identity'],
    [{APP_ATTEST_APP_ID_PREFIX: 'OTHERTEAM1'}, 'app_attest_identity'],
    [{APP_ATTEST_DATABASE_URL: database.replace(OWNER_PROJECT_REF, 'otherproject')}, 'app_attest_database'],
    [{APP_ATTEST_DATABASE_URL: database.replace(OWNER_POOLER_HOST, 'pooler.test')}, 'app_attest_database'],
    [{APP_ATTEST_CONTROL_ROLE: 'app_security_control_role'}, 'app_attest_database'],
    [{APP_ATTEST_OPERATOR_ROLE: 'app_security_operator_role'}, 'app_attest_database'],
    [{DYNAMIC_RESEARCH_DAILY_REQUEST_LIMIT: '300', ROUTE_GLOBAL_MAX_COST: '3600', INTENT_GLOBAL_MAX_COST: '3600'}, 'launch_budget'],
    [{ROUTE_GLOBAL_MAX_COST: '30'}, 'launch_budget'],
    [{APP_ATTEST_INSTALLATION_MAX_COST: '360'}, 'launch_budget'],
    [{PLAN_TALK_ANSWERS_PER_DAY: '0'}, 'chat_budget'],
    [{PLAN_TALK_ANSWERS_PER_DAY: '1001'}, 'chat_budget'],
    [{GOOGLE_MODEL: 'gemini-3-pro'}, 'supported_model'],
    [{DYNAMIC_RESEARCH_MAX_GENERATIONS: '4'}, 'no_leftover_throttles'],
    [{DYNAMIC_RESEARCH_MAX_CURRENT_INFORMATION_GENERATIONS: '1'}, 'no_leftover_throttles'],
    [{APP_ATTEST_CHALLENGE_EDGE_MAXIMUM: '20'}, 'session_rate_limits'],
    [{APP_ATTEST_ROUTE_SESSION_EDGE_MAXIMUM: '1001'}, 'session_rate_limits'],
    [{APP_ATTEST_ROUTE_SESSION_KEY_MAXIMUM: '10'}, 'session_rate_limits'],
    [{ROUTE_GLOBAL_LEASE_TTL_SECONDS: '90'}, 'session_rate_limits'],
    [{SHARED_OUTINGS_ENABLED: 'true'}, 'features_outside_v1_disabled'],
    [{DYNAMIC_HIKING_STARTS: 'enabled'}, 'features_outside_v1_disabled'],
    [{NODE_TLS_REJECT_UNAUTHORIZED: '0'}, 'features_outside_v1_disabled'],
    [{DYNAMIC_HIKING_PLACES_ARCHIVE: 'http://maps.test/places/regions.json'}, 'hiking_archives'],
    [{APPLE_ACCOUNT_CLIENT_IDS: product.bundle_identifier + ',other'}, 'apple_account_identity'],
    [{APPLE_ACCOUNT_ENABLED: 'false'}, 'apple_account_identity'],
    [{APPLE_ACCOUNT_DATABASE_URL: database}, 'apple_account_database'],
    [{APPLE_ACCOUNT_PRIVATE_KEY: 'invalid'}, 'apple_account_runtime'],
    [{APPLE_ACCOUNT_SESSION_HASH_KEY: env.APPLE_ACCOUNT_ENCRYPTION_KEY}, 'apple_account_runtime']
  ]) assert.ok(failed(overrides).includes('submission.' + id), id);
  const report = formatReport(runPublicLaneChecks(env, {submission: true, ...disclosed})).text;
  for (const value of [env.APPLE_ACCOUNT_PRIVATE_KEY, env.GOOGLE_API_KEY, new URL(database).password, OWNER_POOLER_HOST]) {
    assert.ok(!report.includes(value));
  }
});
