import {LLMPlanningAdapterError} from '../llmPlanning/adapters/adapterErrors.js';

// Request-local ceilings only. Durable authorization and charging remain in the worker.
// Sharing this object makes planner advice and the final transport guard use the
// same counters. No model-supplied value can increase a ceiling or release a hold.
export class PlanningCallLimitError extends LLMPlanningAdapterError {
  constructor(name,used,limit,reason='call_limit_reached',held=0) {
    super('research_budget_exhausted');
    this.privatePlannerReason=reason;
    this.privatePlannerBudget={name,used,held,limit};
  }
}
export function createPlanningCallBudget({google,graphhopper,selection}) {
  for(const value of [google,graphhopper,selection])if(!Number.isInteger(value)||value<1||value>16)throw new TypeError('invalid_call_budget');
  const caps=Object.freeze({google,graphhopper,intent:1,geocode:1,selection,initialResearch:2,currentInformation:3,quality:2,route:graphhopper-1});
  const used=Object.fromEntries(Object.keys(caps).map(k=>[k,0]));let stage=null;
  const exhausted=(name,reason,held=0)=>new PlanningCallLimitError(name,used[name],caps[name],reason,held);
  const snapshot=()=>({limits:{...caps},used:{...used},remaining:Object.fromEntries(Object.keys(caps).map(k=>[k,caps[k]-used[k]]))});
  return Object.freeze({
    snapshot,
    async run(next,work){
      if(!['selection','initialResearch','currentInformation','quality'].includes(next)||stage!==null)throw new TypeError('invalid_call_stage');
      stage=next;try{return await work();}finally{stage=null;}
    },
    // Reserve synchronously before durable reservation and HTTP. Failed durable
    // reservations terminate the job; never replenish or silently retry them.
    reserveAttempt(provider,phase){
      const expected=phase==='itinerary'?'selection':phase==='quality'?'quality':phase==='conditions'?'currentInformation':['search','read'].includes(phase)?stage:phase;
      if(!['intent','geocode','route','itinerary','search','read','conditions','quality'].includes(phase)||!['google','graphhopper'].includes(provider)||!Object.hasOwn(caps,expected)||provider!==(['route','geocode'].includes(expected)?'graphhopper':'google')||
        (['search','read'].includes(phase)&&!['initialResearch','currentInformation'].includes(stage))||
        (['itinerary','quality','conditions'].includes(phase)&&stage!==expected))throw new TypeError('invalid_call_stage');
      for(const key of [provider,expected])if(used[key]>=caps[key])throw exhausted(key,'call_limit_reached');
      used[provider]++;used[expected]++;
    },
    selectionContext({firstRoute,currentInformationPending,canCorrect}){
      const s=snapshot(),finalizationHold=(currentInformationPending?s.remaining.currentInformation:0)+1;
      const routeTurns=firstRoute&&canCorrect?2:1;
      if(s.remaining.selection<routeTurns)throw exhausted('selection','selection_route_reserve',routeTurns);
      if(s.remaining.google<finalizationHold+routeTurns)throw exhausted('google','finalization_reserve',finalizationHold+routeTurns);
      const allowLookups=s.remaining.selection>routeTurns&&s.remaining.google>finalizationHold+routeTurns;
      return {...s,allowLookups,reservedRouteTurns:routeTurns,reservedFinalizationGoogle:finalizationHold,
        instruction:allowLookups?'Batch all important missing source-backed names as sibling resolve_named_place calls in this ONE turn. Read every result next turn. Required destinations must remain selected; optional means discretionary, never a user-required destination.':'Only route selection fits now. Use the already disclosed evidence; do not omit an unresolved required destination to fit the budget. Additional lookup requests stop with an explicit local limit.',
        remainingCapacityIsNotAuthorization:true};
    },
    assertLookupAllowed(context){if(!context.allowLookups)throw exhausted('selection','selection_lookup_reserve',context.reservedRouteTurns);},
    canCorrect({currentInformationPending}){const s=snapshot();return s.remaining.selection>=1&&s.remaining.route>=1&&s.remaining.quality>=1&&s.remaining.google>=2+(currentInformationPending?s.remaining.currentInformation:0);}
  });
}
