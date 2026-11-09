// Planning + the separate public-image HEAD check share the 120s acceptance
// target. This does not cover device enrolment, intent, geocoding or native UI.
// These are upper bounds and reservations, not a claim of measured live speed.
export const PLANNING_TIME=Object.freeze({acceptanceTargetMs:120000,plannerMaximumMs:115000,
  finalizationReserveMs:45000,qualityAndMediaReserveMs:25000,mediaAndReturnReserveMs:11000,
  responseReserveMs:1000,photoVerificationMs:5000});

export function reservedTimeForPhase(phase,totalMs,{reviewPending,currentInformationPending}) {
  const early=['web','model','search','resolve','route','access'].includes(phase);
  const requested=early&&(reviewPending||currentInformationPending)?PLANNING_TIME.finalizationReserveMs:
    phase==='currentInformation'?PLANNING_TIME.qualityAndMediaReserveMs:
    phase==='quality'||phase==='evidence'?PLANNING_TIME.mediaAndReturnReserveMs:0;
  // Short injected test/caller budgets retain the same ordering of reserves.
  return Math.min(requested,Math.floor(totalMs*requested/PLANNING_TIME.plannerMaximumMs));
}
