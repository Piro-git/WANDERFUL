import {createHash} from 'node:crypto';
import {PROTOCOL_PUBLIC_REQUEST} from './protocolVerificationRequest.js';
// Fixed operator acceptance input only; never a product territory or a substitute
// for native user input. Intent/places/geometry are obtained from real providers.
export const ROUTE_ACCEPTANCE_INPUT=Object.freeze({prompt:PROTOCOL_PUBLIC_REQUEST.prompt,locale:'de'});
export const ROUTE_ACCEPTANCE_INPUT_SHA256=createHash('sha256').update(JSON.stringify(ROUTE_ACCEPTANCE_INPUT)).digest('hex');
