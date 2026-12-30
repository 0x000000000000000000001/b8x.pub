import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { after, test } from "node:test";

const temporary = mkdtempSync(join(tmpdir(), "b8x-ctl-healthcheck-"));
const healthcheck = fileURLToPath(
  new URL("../../run/docker/_shared/file/_shared/bin/git/ctl/healthcheck.sh", import.meta.url),
);
after(() => rmSync(temporary, { recursive: true, force: true }));

function runHealthcheck(env) {
  return spawnSync("bash", [healthcheck], {
    encoding: "utf8",
    env: { ...process.env, ...env },
  });
}

test("rejects fresh .last_pull written by a previous container so start_period is preserved", () => {
  const trace = join(temporary, "prev-container.last_pull");
  const now = Math.floor(Date.now() / 1000);
  writeFileSync(
    trace,
    `LAST_PULL_CONTAINER_ID="old-container-id"\nLAST_PULL_ENDED_AT_TS="${now - 10}"\n`,
  );

  const res = runHealthcheck({
    CTL_TRACE_FILE: trace,
    CTL_CONTAINER_ID: "new-container-id",
    MAX_PULL_DURATION: "720",
  });
  assert.equal(res.status, 1);
});

test("succeeds once the current container writes a fresh .last_pull", () => {
  const trace = join(temporary, "same-container-fresh.last_pull");
  const now = Math.floor(Date.now() / 1000);
  writeFileSync(
    trace,
    `LAST_PULL_CONTAINER_ID="curr-container-id"\nLAST_PULL_ENDED_AT_TS="${now - 10}"\n`,
  );

  const res = runHealthcheck({
    CTL_TRACE_FILE: trace,
    CTL_CONTAINER_ID: "curr-container-id",
    MAX_PULL_DURATION: "720",
  });
  assert.equal(res.status, 0);
});

test("fails once the current container's .last_pull exceeds 15 + MAX_PULL_DURATION", () => {
  const trace = join(temporary, "same-container-stale.last_pull");
  const now = Math.floor(Date.now() / 1000);
  writeFileSync(
    trace,
    `LAST_PULL_CONTAINER_ID="curr-container-id"\nLAST_PULL_ENDED_AT_TS="${now - 740}"\n`,
  );

  const res = runHealthcheck({
    CTL_TRACE_FILE: trace,
    CTL_CONTAINER_ID: "curr-container-id",
    MAX_PULL_DURATION: "720",
  });
  assert.equal(res.status, 1);
});

test("fails on missing or incomplete .last_pull and passes when PAUSE=1", () => {
  const missing = runHealthcheck({
    CTL_TRACE_FILE: join(temporary, "does-not-exist"),
    CTL_CONTAINER_ID: "curr-container-id",
    MAX_PULL_DURATION: "720",
  });
  assert.equal(missing.status, 1);

  const emptyTrace = join(temporary, "empty.last_pull");
  writeFileSync(emptyTrace, `LAST_PULL_CONTAINER_ID="curr-container-id"\n`);
  const empty = runHealthcheck({
    CTL_TRACE_FILE: emptyTrace,
    CTL_CONTAINER_ID: "curr-container-id",
    MAX_PULL_DURATION: "720",
  });
  assert.equal(empty.status, 1);

  const paused = runHealthcheck({
    PAUSE: "1",
    CTL_TRACE_FILE: join(temporary, "does-not-exist"),
    CTL_CONTAINER_ID: "curr-container-id",
    MAX_PULL_DURATION: "720",
  });
  assert.equal(paused.status, 0);
});
