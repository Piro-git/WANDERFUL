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
