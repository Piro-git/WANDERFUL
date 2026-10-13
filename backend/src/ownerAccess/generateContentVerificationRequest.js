import {createHash} from 'node:crypto';
import {PROTOCOL_PUBLIC_REQUEST} from './protocolVerificationRequest.js';
import {buildWebResearchInput} from '../dynamicResearch/webResearch.js';
import {generateContentResearchBody} from '../dynamicResearch/generateContentWebResearch.js';
export const GENERATE_PUBLIC_REQUEST=PROTOCOL_PUBLIC_REQUEST;
export const GENERATE_INITIAL_BODY=JSON.stringify(generateContentResearchBody([{role:'user',parts:[{text:buildWebResearchInput(GENERATE_PUBLIC_REQUEST)}]}]));
export const GENERATE_INPUT_SHA256=createHash('sha256').update(GENERATE_INITIAL_BODY).digest('hex');
