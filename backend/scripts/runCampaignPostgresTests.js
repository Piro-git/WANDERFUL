// Ephemeral localhost-only cluster. No configured external URL is accepted.
import {mkdtemp,rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {promisify} from 'node:util';
import {execFile} from 'node:child_process';
import {createServer} from 'node:net';
const invoke=promisify(execFile),exec=(command,args,options={})=>invoke(command,args,{...options,env:{...(options.env??process.env),LC_ALL:'C',LANG:'C'}}),directory=await mkdtemp(join(tmpdir(),'wanderful-campaign-pg-'));
const socket=createServer();await new Promise((yes,no)=>{socket.once('error',no);socket.listen(0,'127.0.0.1',yes);});
const port=socket.address().port;await new Promise(yes=>socket.close(yes));let started=false;
try{
  await exec('initdb',['-D',directory,'-A','trust','-U','owner_test_operator','--no-locale','-E','UTF8']);
  await exec('pg_ctl',['-D',directory,'-l',join(directory,'postgres.log'),'-o',`-h 127.0.0.1 -p ${port} -k ${directory}`,'-w','start']);started=true;
  await exec('createdb',['-h','127.0.0.1','-p',String(port),'-U','owner_test_operator','campaign_test']);
  const result=await exec(process.execPath,['--test','test/campaignPostgres.test.js'],{env:{...process.env,CAMPAIGN_TEST_POSTGRES_URL:`postgresql://owner_test_operator@127.0.0.1:${port}/campaign_test`},maxBuffer:2_000_000});process.stdout.write(result.stdout);
}catch(error){process.stderr.write(error.stdout??'campaign_local_integration_failed\n');process.exitCode=1;}
finally{if(started)await exec('pg_ctl',['-D',directory,'-m','immediate','-w','stop']);await rm(directory,{recursive:true,force:true});}
