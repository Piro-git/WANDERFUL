import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { describe, it } from "node:test";
import {
  APP_ATTEST_INSTALLATION_RETENTION,
  APP_ATTEST_RETENTION_STATEMENTS
} from "../src/appAttest/postgresAppAttestRepository.js";
import {
  APP_ATTEST_RETENTION_JOB,
  appAttestRetentionScheduleSQL
} from "../src/appAttest/retentionSchedule.js";

const committedSchedule = new URL(
  "../../docs/operations/app-attest-retention/SCHEDULE_V1.sql",
  import.meta.url
);

describe("App Attest retention schedule", () => {
  it("keeps the committed production schedule in sync with the generator", async () => {
    assert.equal(await readFile(committedSchedule, "utf8"), appAttestRetentionScheduleSQL());
  });

  it("runs exactly the prune command's statements as the table owner", () => {
    const sql = appAttestRetentionScheduleSQL();
    const job = sql.split("$job$")[1].trim().split("\n");
    assert.deepEqual(job.slice(0, 2), [
      "SET ROLE trailmind_app_owner;",
      "SET search_path TO trailmind_app, pg_catalog;"
    ]);
    assert.deepEqual(
      job.slice(2),
      Object.values(APP_ATTEST_RETENTION_STATEMENTS)
        .map((statement) => `${statement.replace(/\s+/g, " ").trim()};`)
    );
    assert.match(sql, new RegExp(`cron\\.schedule\\(\\s*'${APP_ATTEST_RETENTION_JOB.name}',\\s*'17 3 \\* \\* \\*'`));
  });

  it("deletes installations unused for the period the privacy policy promises", () => {
    assert.equal(APP_ATTEST_INSTALLATION_RETENTION, "12 months");
    assert.match(
      APP_ATTEST_RETENTION_STATEMENTS.installations,
      /^DELETE FROM app_attest_keys\s+WHERE updated_at < clock_timestamp\(\) - interval '12 months'$/
    );
  });

  it("refuses to schedule when pg_cron would be visible to the web runtime role", () => {
    assert.match(
      appAttestRetentionScheduleSQL({ runtimeRole: "custom_runtime" }),
      /has_schema_privilege\('custom_runtime', 'cron', 'USAGE'\) THEN\s+RAISE EXCEPTION/
    );
  });

  it("rejects identifiers that are not plain lower-case names", () => {
    for (const options of [
      { schema: "trailmind_app; DROP TABLE x" },
      { ownerRole: "Owner" },
      { runtimeRole: "" },
      { schema: 7 }
    ]) {
      assert.throws(
        () => appAttestRetentionScheduleSQL(options),
        /retention_schedule_identifier_invalid/
      );
    }
  });
});
