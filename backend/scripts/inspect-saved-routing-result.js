import {readFile,stat} from 'node:fs/promises';
import {createHash} from 'node:crypto';
import {pathToFileURL} from 'node:url';
import {safePrivateProgress} from '../src/ownerAccess/privatePlanningDiagnostics.js';

// Read-only examination of an explicitly supplied saved result. Unknown fields,
// raw text, coordinates, IDs and authentication data never enter the output.
export function inspectSavedRoutingResult(value,sourceSHA256=null) {
  const diagnostic=(value.diagnostics??[]).find(d=>d.event==='llm_first_planning_completed');
  const progress=safePrivateProgress(diagnostic);
  const route=value.planningResponse?.route,path=route?.path;
  return {schemaVersion:1,sourceSHA256,kind:'recorded_measurements_not_geometry_replay',
    state:value.state==='routed'?'routed':'failed',
    planElapsedMs:Number.isFinite(value.planElapsedMs)?value.planElapsedMs:null,
    recordedAttempts:progress.diagnosticRouteAttempts??[],
    recordedPhaseDurations:progress.diagnosticPhaseDurations??{},
    inputAvailability:{originalPrompt:typeof value.intent?.rawPrompt==='string',resolvedStart:!!value.resolvedStart?.coordinate,
      selectedSourceRecords:Array.isArray(route?.places)&&route.places.length>0,providerRequest:false,
      documentedEntrance:!!route?.places?.some(p=>p.access?.target?.kind==='entrance'),providerSnaps:!!path?.snapped_waypoints,
      finalGeometry:!!path?.points?.coordinates},
    // A displayed path alone is not the original provider request + snaps.
    geometryReplayAvailable:false};
}
if(process.argv[1]&&import.meta.url===pathToFileURL(process.argv[1]).href) {
  const file=process.argv[2];
  if(!file||process.argv.length!==3)throw new Error('usage: node inspect-saved-routing-result.js SAVED_RESULT.json');
  const metadata=await stat(file);if(!metadata.isFile()||metadata.size>8_388_608)throw new Error('invalid_saved_result');
  const bytes=await readFile(file);
  process.stdout.write(JSON.stringify(inspectSavedRoutingResult(JSON.parse(bytes),createHash('sha256').update(bytes).digest('hex')),null,2)+'\n');
}
