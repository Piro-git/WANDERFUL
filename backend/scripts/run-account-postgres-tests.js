// Disposable local-only test cluster for the Apple account lane. Never accepts
// a remote database URL.
import { execFile } from "node:child_process";
import { mkdtemp, rm } from "node:fs/promises";
import { createServer } from "node:net";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";

const exec = promisify(execFile);
const directory = await mkdtemp(join(tmpdir(), "wanderful-account-pg-"));
const socket = createServer();
await new Promise((resolve, reject) => { socket.once("error", reject); socket.listen(0, "127.0.0.1", resolve); });
const { port } = socket.address();
await new Promise((resolve) => socket.close(resolve));
let started = false;
try {
  await exec("initdb", ["-D", directory, "-A", "trust", "-U", "account_test_admin", "--no-locale", "-E", "UTF8"]);
  await exec("pg_ctl", ["-D", directory, "-l", join(directory, "postgres.log"), "-o", `-h 127.0.0.1 -p ${port} -k ${directory}`, "-w", "start"]);
  started = true;
  const cwd = fileURLToPath(new URL("../", import.meta.url));
  // Roles belong to the whole cluster, so the outing database follows the account database.
  for (const [database, file, variable] of [
    ["account_test", "test/appleAccountPostgres.test.js", "ACCOUNT_TEST_POSTGRES_URL"],
    ["outings_test", "test/sharedOutingsPostgres.test.js", "OUTINGS_TEST_POSTGRES_URL"]
  ]) {
    if (database === "outings_test") await exec("dropdb", ["-h", "127.0.0.1", "-p", String(port), "-U", "account_test_admin", "account_test"]);
    await exec("createdb", ["-h", "127.0.0.1", "-p", String(port), "-U", "account_test_admin", database]);
    const { stdout } = await exec(process.execPath, ["--test", file], {
      cwd, env: { ...process.env, [variable]: `postgresql://account_test_admin@127.0.0.1:${port}/${database}` }, maxBuffer: 2_000_000
    });
    process.stdout.write(stdout);
  }
} catch (error) {
  process.stderr.write(error.stdout ?? "Disposable account database test failed.\n");
  process.stderr.write(error.stderr ?? String(error));
  process.exitCode = 1;
} finally {
  if (started) await exec("pg_ctl", ["-D", directory, "-m", "immediate", "-w", "stop"]);
  await rm(directory, { recursive: true, force: true });
}
