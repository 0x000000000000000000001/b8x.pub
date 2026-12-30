import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { copyFileSync, existsSync, mkdirSync, mkdtempSync, readFileSync, readlinkSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { after, test } from "node:test";

const temporary = mkdtempSync(join(tmpdir(), "b8x-octopurs-bin-"));
const bin = fileURLToPath(new URL("../", import.meta.url));
after(() => rmSync(temporary, { recursive: true, force: true }));
let sequence = 0;

function createFixture({ inDocker = "1", manifestTargets = {}, targetEnv = null } = {}) {
  const root = join(temporary, String(sequence++));
  const commands = join(root, "commands");
  mkdirSync(commands, { recursive: true });
  mkdirSync(join(root, "bin/_lib"), { recursive: true });
  mkdirSync(join(root, "run/bak/js/output"), { recursive: true });
  mkdirSync(join(root, "run/bak/js/.spago/p/prelude-1.0.0"), { recursive: true });
  writeFileSync(join(root, "run/bak/js/spago.js.yaml"), "package: {}\n");
  writeFileSync(join(root, "run/bak/js/spago.lock"), "{}\n");
  symlinkSync("run/bak/js/spago.js.yaml", join(root, "spago.yaml"));
  symlinkSync("run/bak/js/spago.lock", join(root, "spago.lock"));
  symlinkSync("run/bak/js/.spago", join(root, ".spago"));
  symlinkSync("run/bak/js/output", join(root, "output"));
  writeFileSync(join(root, "octopurs.toml"), "[project]\nname = \"b8x-fixture\"\n");

  if (targetEnv !== null) {
    mkdirSync(join(root, "env/dev"), { recursive: true });
    writeFileSync(join(root, "env/dev/target.env"), targetEnv);
  }

  for (const [entry, target] of Object.entries(manifestTargets)) {
    const dir = join(root, ".octopurs/entries", entry);
    mkdirSync(dir, { recursive: true });
    writeFileSync(
      join(dir, "build-manifest.json"),
      JSON.stringify(
        {
          workers: [{ Target: target, Command: target, Args: [], IsOrchestrator: true }],
        },
        null,
        2,
      ).replace(/\{\n\s+"Target":[\s\S]*?\n\s+\}/, `{ "Target": "${target}", "Command": "${target}", "Args": [], "IsOrchestrator": true }`),
    );
  }

  for (const file of ["api", "b", "build", "t", "test", "run", "target"]) {
    copyFileSync(join(bin, file), join(root, "bin", file));
  }
  copyFileSync(join(bin, "_lib/octopurs.sh"), join(root, "bin/_lib/octopurs.sh"));

  writeFileSync(
    join(root, "bin/_lib/shared.sh"),
    `child_bin() { local command="$1"; shift; "$ROOT_DIR/bin/$command" "$@"; }\nindocker() { echo "$FIXTURE_IN_DOCKER"; }\nwrn() { echo -e "$1" >&2; }\n`,
  );

  const trace = join(root, "calls.jsonl");
  const stubs = [
    ["octopurs", join(commands, "octopurs")],
    ["spago", join(commands, "spago")],
    ["conf", join(root, "bin/conf")],
    ["container", join(root, "bin/docker/container/command/docker.container.command")],
  ];
  for (const [name, location] of stubs) {
    mkdirSync(dirname(location), { recursive: true });
    writeFileSync(
      location,
      `#!${process.execPath}
const fs = require("node:fs");
const entry = {
  command: ${JSON.stringify(name)},
  args: process.argv.slice(2),
  env: {
    OCTO_SINGLE_TARGET: process.env.OCTO_SINGLE_TARGET ?? null,
    OCTO_RUN_DIR: process.env.OCTO_RUN_DIR ?? null,
    CARGO_TARGET_DIR: process.env.CARGO_TARGET_DIR ?? null,
    OCTOPURS_WORKER_CACHE_DIR: process.env.OCTOPURS_WORKER_CACHE_DIR ?? null,
  },
};
fs.appendFileSync(process.env.TRACE, JSON.stringify(entry) + "\\n");
process.exit(Number(process.env["FAIL_" + ${JSON.stringify(name.toUpperCase())}] ?? 0));
`,
      { mode: 0o755 },
    );
  }

  return {
    root,
    invoke(entry, args = [], extraEnv = {}) {
      writeFileSync(trace, "");
      const env = {
        ...process.env,
        ROOT_DIR: root,
        TRACE: trace,
        PATH: `${commands}:/usr/bin:/bin`,
        FIXTURE_IN_DOCKER: inDocker,
        OCTOPURS_BIN: join(commands, "octopurs"),
        BUILD: "0",
        WATCH: "0",
        CLEAN: "0",
        CLEAN_DBS: "0",
        ...extraEnv,
      };
      if (!("OCTO_SINGLE_TARGET" in extraEnv)) delete env.OCTO_SINGLE_TARGET;
      if (!("CARGO_TARGET_DIR" in extraEnv)) delete env.CARGO_TARGET_DIR;
      if (!("OCTOPURS_WORKER_CACHE_DIR" in extraEnv)) delete env.OCTOPURS_WORKER_CACHE_DIR;
      const result = spawnSync(join(root, "bin", entry), args, { cwd: root, encoding: "utf8", env });
      const raw = existsSync(trace) ? readFileSync(trace, "utf8").trim() : "";
      const calls = raw ? raw.split("\n").map(JSON.parse) : [];
      return { ...result, calls };
    },
  };
}

test("octopurs build defaults to --release --all-entries followed by conf", () => {
  const f = createFixture();
  const res = f.invoke("b");
  assert.equal(res.status, 0, res.stderr);
  assert.deepEqual(
    res.calls.map(({ command, args }) => ({ command, args })),
    [
      { command: "spago", args: ["fetch"] },
      { command: "octopurs", args: ["build", f.root, "--release", "--all-entries"] },
      { command: "conf", args: [] },
    ],
  );
  assert.match(res.stdout, /Done!/);

  // Second run skips spago fetch because spago.lock hash is stamped.
  const second = f.invoke("b", ["-d", "-m", "Api"]);
  assert.equal(second.status, 0, second.stderr);
  assert.deepEqual(
    second.calls.map(({ command, args }) => ({ command, args })),
    [
      { command: "octopurs", args: ["build", f.root, "--dev", "--entry", "api"] },
      { command: "conf", args: [] },
    ],
  );

  // Unknown module names pass through as --main.
  const custom = f.invoke("b", ["--main", "Custom.Entry"]);
  assert.equal(custom.status, 0, custom.stderr);
  assert.deepEqual(custom.calls[0].args, ["build", f.root, "--release", "--main", "Custom.Entry"]);
});

test("octopurs clean wipes .octopurs before building", () => {
  const f = createFixture({ manifestTargets: { api: "js" } });
  assert.equal(existsSync(join(f.root, ".octopurs/entries/api/build-manifest.json")), true);
  const res = f.invoke("b", ["-c", "-m", "Api"]);
  assert.equal(res.status, 0, res.stderr);
  assert.equal(existsSync(join(f.root, ".octopurs")), false);
  const octoCall = res.calls.find((c) => c.command === "octopurs");
  assert.deepEqual(octoCall.args, ["build", f.root, "--release", "--entry", "api"]);
  assert.equal(octoCall.env.CARGO_TARGET_DIR, join(f.root, "var/cache/octopurs/cargo-target"));
  assert.equal(octoCall.env.OCTOPURS_WORKER_CACHE_DIR, join(f.root, "var/cache/octopurs/workers"));
});

test("octopurs build supports --entries for prod/group entry selection", () => {
  const f = createFixture();
  const res = f.invoke("b", ["--entries", "prod"]);
  assert.equal(res.status, 0, res.stderr);
  const octoCall = res.calls.find((c) => c.command === "octopurs");
  assert.deepEqual(octoCall.args, ["build", f.root, "--release", "--entries", "prod"]);
  assert.ok(res.calls.some((c) => c.command === "conf"));
});

test("octopurs native single-target build skips browser ui entry and skips JS conf", () => {
  const f = createFixture();
  const res = f.invoke("b", ["-t", "go"]);
  assert.equal(res.status, 0, res.stderr);
  const octoCalls = res.calls.filter((c) => c.command === "octopurs");
  assert.deepEqual(
    octoCalls.map((c) => c.args),
    ["api", "worker", "projection", "ping", "logic", "codegen", "tmp", "test"].map((entry) => [
      "build",
      f.root,
      "--release",
      "--entry",
      entry,
      "--single-target",
      "go",
    ]),
  );
  assert.ok(!res.calls.some((c) => c.command === "conf"));
});

test("octopurs watch mode invokes octopurs dev with entry and optional single-target", () => {
  const f = createFixture();
  const res = f.invoke("b", ["-w", "-m", "Worker", "-t", "rust"]);
  assert.equal(res.status, 0, res.stderr);
  const octoCall = res.calls.find((c) => c.command === "octopurs");
  assert.deepEqual(octoCall.args, ["dev", f.root, "--entry", "worker", "--single-target", "rust"]);
  assert.ok(!res.calls.some((c) => c.command === "conf"));
});

test("bin/t builds only the test entry via octopurs and forwards single-target to run", () => {
  const inDockerFixture = createFixture({ inDocker: "1", manifestTargets: { test: "go" } });
  const inRes = inDockerFixture.invoke("t", ["-b", "-d", "-t", "go", "--", "--filter", "smoke"]);
  assert.equal(inRes.status, 0, inRes.stderr);
  const octoCalls = inRes.calls.filter((c) => c.command === "octopurs");
  assert.deepEqual(octoCalls[0].args, ["build", inDockerFixture.root, "--dev", "--entry", "test", "--single-target", "go"]);
  assert.deepEqual(octoCalls[1].args, ["serve", "--cli", inDockerFixture.root, "--entry", "test", "--", "Test", "--filter", "smoke"]);
  assert.equal(octoCalls[1].env.OCTO_SINGLE_TARGET, "go");

  const hostFixture = createFixture({ inDocker: "0", manifestTargets: { test: "js" } });
  const hostRes = hostFixture.invoke("t", ["-t", "js", "suite"]);
  assert.equal(hostRes.status, 0, hostRes.stderr);
  assert.deepEqual(hostRes.calls, [
    {
      command: "container",
      args: ["-c", "api-cli", "--", "./bin/run --single-target js Test suite"],
      env: { OCTO_SINGLE_TARGET: null, OCTO_RUN_DIR: null, CARGO_TARGET_DIR: null, OCTOPURS_WORKER_CACHE_DIR: null },
    },
  ]);
});

test("bin/run routes long-running vs CLI entries, adjusts Go/PHP argv, and errors clearly on missing builds", () => {
  const f = createFixture({
    inDocker: "1",
    manifestTargets: { api: "js", test: "js", ping: "php" },
  });

  const apiRes = f.invoke("run", ["Api", "--port", "9000"]);
  assert.equal(apiRes.status, 0, apiRes.stderr);
  assert.deepEqual(apiRes.calls[0].args, ["serve", f.root, "--entry", "api", "--", "--port", "9000"]);
  assert.equal(apiRes.calls[0].env.OCTO_RUN_DIR, "/tmp/octopurs-api");

  const jsTestRes = f.invoke("run", ["Test", "--only", "foo"]);
  assert.equal(jsTestRes.status, 0, jsTestRes.stderr);
  assert.deepEqual(jsTestRes.calls[0].args, ["serve", "--cli", f.root, "--entry", "test", "--", "--only", "foo"]);

  const phpPingRes = f.invoke("run", ["Ping", "hello"]);
  assert.equal(phpPingRes.status, 0, phpPingRes.stderr);
  assert.deepEqual(phpPingRes.calls[0].args, ["serve", "--cli", f.root, "--entry", "ping", "--", "Ping", "hello"]);

  const notBuilt = f.invoke("run", ["Worker"]);
  assert.equal(notBuilt.status, 1);
  assert.match(notBuilt.stderr, /not built yet.*bin\/b -m Worker/);

  const unknown = f.invoke("run", ["NoSuchEntry"]);
  assert.equal(unknown.status, 1);
  assert.match(unknown.stderr, /Unknown entry 'NoSuchEntry'/);
});

test("bin/api forwards flags to bin/run Api", () => {
  const f = createFixture({ inDocker: "1", manifestTargets: { api: "js" } });
  const res = f.invoke("api", ["-t", "go"]);
  assert.equal(res.status, 0, res.stderr);
  assert.deepEqual(res.calls[0].args, ["serve", f.root, "--entry", "api"]);
  assert.equal(res.calls[0].env.OCTO_SINGLE_TARGET, "go");
  assert.equal(res.calls[0].env.OCTO_RUN_DIR, "/tmp/octopurs-api");
});

test("bin/target updates env/dev/target.env without swapping symlinks and rejects invalid targets", () => {
  const f = createFixture();
  for (const lang of ["go", "erlang"]) {
    const res = f.invoke("target", [lang]);
    assert.equal(res.status, 0, res.stderr);
    assert.equal(readFileSync(join(f.root, "env/dev/target.env"), "utf8"), `TARGET=auto\nOCTO_SINGLE_TARGET=${lang}\n`);
    assert.equal(readlinkSync(join(f.root, "spago.yaml")), "run/bak/js/spago.js.yaml");
  }

  const persisted = f.invoke("b", ["-m", "Test"]);
  assert.equal(persisted.status, 0, persisted.stderr);
  assert.deepEqual(
    persisted.calls.find((c) => c.command === "octopurs").args,
    ["build", f.root, "--release", "--entry", "test", "--single-target", "erlang"],
  );

  // Explicit CLI -t overrides persisted OCTO_SINGLE_TARGET.
  const overridden = f.invoke("b", ["-m", "Test", "-t", "js"]);
  assert.equal(overridden.status, 0, overridden.stderr);
  assert.deepEqual(
    overridden.calls.find((c) => c.command === "octopurs").args,
    ["build", f.root, "--release", "--entry", "test", "--single-target", "js"],
  );

  // Switching back to auto clears OCTO_SINGLE_TARGET.
  const autoRes = f.invoke("target", ["auto"]);
  assert.equal(autoRes.status, 0, autoRes.stderr);
  assert.equal(readFileSync(join(f.root, "env/dev/target.env"), "utf8"), "TARGET=auto\n");
  const afterAuto = f.invoke("b", ["-m", "Test"]);
  assert.equal(afterAuto.status, 0, afterAuto.stderr);
  assert.deepEqual(afterAuto.calls.find((c) => c.command === "octopurs").args, ["build", f.root, "--release", "--entry", "test"]);

  const invalid = f.invoke("target", ["cobol"]);
  assert.equal(invalid.status, 1);
  assert.match(invalid.stderr, /Usage: bin\/target/);
});
