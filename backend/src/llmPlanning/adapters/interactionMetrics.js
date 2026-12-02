// Closed private projection only. No raw request, usage object or provider text.
const MODES=new Set(['provider_default','minimal','low','medium','high']);
const NUMBERS={requestBytes:[1,2097152],callDeadlineMs:[50,30000],remainingPlannerMs:[0,150000],effectiveDeadlineMs:[0,30000],inputTokens:[0,1048576],outputTokens:[0,65536],thoughtTokens:[0,65536]};
export function safeInteractionMetrics(value){
 const out={};if(!value||typeof value!=='object'||Array.isArray(value))return out;
 for(const [key,[min,max]] of Object.entries(NUMBERS)){const n=value[key];if(Number.isSafeInteger(n)&&n>=min&&n<=max)out[key]=n;}
 if(MODES.has(value.thinkingMode))out.thinkingMode=value.thinkingMode;
 return out;
}
export function interactionUsageMetrics(usage){
 if(!usage||typeof usage!=='object'||Array.isArray(usage))return {};
 return safeInteractionMetrics({inputTokens:usage.total_input_tokens,outputTokens:usage.total_output_tokens,thoughtTokens:usage.total_thought_tokens});
}

const USAGE_PHASES = new Set(['intent', 'web', 'currentInformation', 'quality', 'selection', 'narration']);
const USAGE_CALLS = new Set(['primary', 'hedge', 'early_retry', 'search', 'url_read', 'extract', 'review', 'turn', 'narrate']);
const USAGE_OUTCOMES = new Set(['response', 'aborted', 'no_response']);
const COST_FIELDS = {inputTokens:1048576, outputTokens:65536, thoughtTokens:65536, searchQueries:1200, searchCalls:60};
const countOrNull = (value, max) => Number.isSafeInteger(value) && value >= 0 && value <= max ? value : null;

// Keep exact counts because the operational event's generic counters are bucketed.
// Null means the provider did not disclose a trustworthy count, including on abort.
export function safeProviderUsageEvent(value) {
 const {provider, phase, call, outcome} = value;
 if (!['google', 'openrouter'].includes(provider) || !USAGE_PHASES.has(phase) ||
     !USAGE_CALLS.has(call) || !USAGE_OUTCOMES.has(outcome)) return undefined;
 return {provider, phase, call, outcome, ...Object.fromEntries(
  Object.entries(COST_FIELDS).map(([field, max]) => [field, countOrNull(value[field], max)])
 )};
}

function googleSearchCounts(payload, protocol) {
 if (protocol === 'generate_content') {
  const queries = payload?.candidates?.[0]?.groundingMetadata?.webSearchQueries;
  return {searchQueries:Array.isArray(queries) ? queries.length : null};
 }
 if (!Array.isArray(payload?.steps) || payload.steps.length > 60) return {};
 const calls = payload.steps.filter(step => step?.type === 'google_search_call');
 const lists = calls.map(step => step.arguments?.queries);
 return {searchCalls:calls.length, searchQueries:lists.every(q => Array.isArray(q) && q.length <= 20)
  ? lists.reduce((sum, q) => sum + q.length, 0) : null};
}

export function reportProviderUsage({logger, provider = 'google', phase, call, protocol, searchEnabled = false}, outcome, payload) {
 if (typeof logger?.info !== 'function') return;
 const usage = payload?.usage;
 const metadata = payload?.usageMetadata;
 const tokens = provider === 'openrouter'
  ? {inputTokens:usage?.prompt_tokens, outputTokens:usage?.completion_tokens, thoughtTokens:usage?.completion_tokens_details?.reasoning_tokens}
  : protocol === 'generate_content'
   ? {inputTokens:metadata?.promptTokenCount, outputTokens:metadata?.candidatesTokenCount, thoughtTokens:metadata?.thoughtsTokenCount}
   : interactionUsageMetrics(usage);
 const search = searchEnabled ? googleSearchCounts(payload, protocol) : {searchQueries:0, searchCalls:0};
 const safe = safeProviderUsageEvent({provider, phase, call, outcome, ...tokens, ...search});
 if (safe) try { logger.info({event:'provider_call_usage', ...safe}); } catch {}
}
