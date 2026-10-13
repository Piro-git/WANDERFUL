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
  if(!value||!['poi_node','poi_way_center','poi_relation_center','mapped_entrance','endpoint'].includes(value.kind)||
    !['unknown','documented','excluded','not_applicable'].includes(value.accessState)||
    !Number.isFinite(value.sourceOffsetMeters)||value.sourceOffsetMeters<0||value.sourceOffsetMeters>100000||
    value.poiVisitConfirmed!==false)return null;
  return {kind:value.kind,accessState:value.accessState,sourceOffsetMeters:value.sourceOffsetMeters,poiVisitConfirmed:false};
}
