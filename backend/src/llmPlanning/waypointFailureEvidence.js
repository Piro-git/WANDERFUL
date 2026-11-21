// Closed numeric diagnostic: no IDs, coordinates, provider body or user text.
export function safeWaypointFailure(value, reasonCode) {
  if (!['waypoint_snap_exceeded', 'waypoint_not_reached', 'place_approach_too_far'].includes(reasonCode) || !value) return null;
  const {index, count, role, measurement, distanceMeters, thresholdMeters} = value;
  if (!Number.isInteger(count) || count < 2 || count > 5 ||
      !Number.isInteger(index) || index < 0 || index >= count ||
      role !== (index === 0 ? 'start' : index === count - 1 ? 'end' : 'stop') ||
      !['source_to_snap', 'snap_to_path', 'source_to_path'].includes(measurement) ||
      (reasonCode === 'waypoint_snap_exceeded' && measurement !== 'source_to_snap') ||
      (reasonCode === 'waypoint_not_reached' && measurement === 'source_to_snap') ||
      (reasonCode === 'place_approach_too_far' && thresholdMeters !== 100) ||
      !Number.isFinite(distanceMeters) || distanceMeters < 0 || distanceMeters > 21000000 ||
      !Number.isFinite(thresholdMeters) || thresholdMeters <= 0 || thresholdMeters > 150 ||
      distanceMeters <= thresholdMeters) return null;
  // Keep threshold comparisons lossless at the rejection boundary.
  return {index, count, role, measurement, distanceMeters, thresholdMeters};
}

// Private topology summary only: no source identity, coordinate, name or text.
export function safeWaypointTarget(value) {
  if(!value||!['poi_node','poi_way_center','poi_relation_center','poi_entity_coordinate','mapped_entrance','endpoint','waterfall_approach'].includes(value.kind)||
    !['unknown','documented','excluded','not_applicable'].includes(value.accessState)||
    !Number.isFinite(value.sourceOffsetMeters)||value.sourceOffsetMeters<0||value.sourceOffsetMeters>100000||
    value.poiVisitConfirmed!==false)return null;
  return {kind:value.kind,accessState:value.accessState,sourceOffsetMeters:value.sourceOffsetMeters,poiVisitConfirmed:false};
}

// Additional negative checks reuse the closed waypoint schema. An ordered failure
// measures the remaining path, not global absence. Never infer an unreachable ID from it.
export function safeWaypointFailures(value) {
  if(!Array.isArray(value)||value.length<1||value.length>5)return null;
  const out=[],indices=new Set();
  for(const row of value) {
    const reasonCode=row?.reasonCode;
    if(!['waypoint_snap_exceeded','waypoint_not_reached','waypoint_order_invalid','place_approach_too_far'].includes(reasonCode))return null;
    const evidence=safeWaypointFailure(row,reasonCode==='waypoint_order_invalid'?'waypoint_not_reached':reasonCode);
    if(!evidence||indices.has(evidence.index)||(out.length&&evidence.count!==out[0].count))return null;
    indices.add(evidence.index);out.push({reasonCode,...evidence});
  }
  return out;
}

// Request-local ordinal references only: no hash/encoding of a source identity.
export function safeSelectedStops(value,attempt) {
  if(!Number.isInteger(attempt)||attempt<1||attempt>5||!Array.isArray(value)||value.length>3)return null;
  const refs=new Set(),out=[];
  for(let i=0;i<value.length;i++) {
    const row=value[i];
    if(row?.index!==i+1||!Number.isInteger(row.ref)||row.ref<1||row.ref>15||refs.has(row.ref)||
      typeof row.required!=='boolean'||!Number.isInteger(row.introducedInAttempt)||row.introducedInAttempt<1||row.introducedInAttempt>attempt)return null;
    refs.add(row.ref);out.push({index:row.index,ref:row.ref,required:row.required,introducedInAttempt:row.introducedInAttempt});
  }
  return out;
}
