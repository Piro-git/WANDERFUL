import {open} from 'node:fs/promises';
import {ACCESS_LIMITS} from './access.js';

// Optional operator-mounted Overpass JSON for a local trial or a small service
// area. Only server configuration supplies the path. Do not retain raw data,
// user prompts or a route history. A missing or stale extract is never required.
export function junctionSnapshot(file) {
  if(!file)return undefined;
  return async({signal}={})=>{
    signal?.throwIfAborted();
    const handle=await open(file,'r');
    try {
      const stat=await handle.stat();
      if(!stat.isFile()||stat.size<1||stat.size>ACCESS_LIMITS.responseBytes)return null;
      const buffer=Buffer.alloc(stat.size);
      const {bytesRead}=await handle.read(buffer,0,stat.size,0);
      signal?.throwIfAborted();
      return bytesRead===stat.size?JSON.parse(buffer.toString('utf8')):null;
    } finally {await handle.close();}
  };
}
