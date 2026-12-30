import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  copyFileSync,
  existsSync,
  lstatSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  readlinkSync,
  rmSync,
  statSync,
  symlinkSync,
  utimesSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { after, test } from "node:test";

const temporary = mkdtempSync(join(tmpdir(), "b8x-octopurs-stage-"));
const stageLib = fileURLToPath(new URL("../_lib/octopurs-stage.sh", import.meta.url));
after(() => rmSync(temporary, { recursive: true, force: true }));
let sequence = 0;

function createFixture({ withLive = true, buildScript = null } = {}) {
  const root = join(temporary, String(sequence++));
  mkdirSync(join(root, "bin/_lib"), { recursive: true });
  mkdirSync(join(root, "src/App"), { recursive: true });
  mkdirSync(join(root, "test/App"), { recursive: true });
  mkdirSync(join(root, "env/_shared"), { recursive: true });
  mkdirSync(join(root, "public"), { recursive: true });
  mkdirSync(join(root, "run/bak/js/.spago/p/prelude-1.0.0"), { recursive: true });

  writeFileSync(join(root, "octopurs.toml"), 'target = "js"\n[entries]\napi = "Inter.Api.Main"\nprojection = "Inter.Cli.Projection.Main"\n');
  writeFileSync(join(root, "run/bak/js/spago.js.yaml"), "package: {}\n");
  writeFileSync(join(root, "run/bak/js/spago.lock"), "{}\n");
  writeFileSync(join(root, "src/App/Main.purs"), "module App.Main where\n");
  writeFileSync(join(root, "test/App/Spec.purs"), "module App.Spec where\n");
  symlinkSync("run/bak/js/spago.js.yaml", join(root, "spago.yaml"));
  symlinkSync("run/bak/js/spago.lock", join(root, "spago.lock"));
  symlinkSync("run/bak/js/.spago", join(root, ".spago"));

  copyFileSync(stageLib, join(root, "bin/_lib/octopurs-stage.sh"));

  if (withLive) {
    for (const entry of ["api", "projection"]) {
      const dir = join(root, ".octopurs/entries", entry);
      mkdirSync(dir, { recursive: true });
      writeFileSync(join(dir, "build-manifest.json"), JSON.stringify({ version: "v1", entry }));
    }
  }

  const defaultBuildScript = `#!/usr/bin/env bash
set -euo pipefail
# Verify live .octopurs is still intact during the entire staged build!
if [ "\${EXPECT_LIVE_DURING_BUILD:-0}" = "1" ]; then
  test -f "${root}/.octopurs/entries/projection/build-manifest.json"
  grep -q '"v1"' "${root}/.octopurs/entries/projection/build-manifest.json"
fi
# Verify src/ and test/ are real directories (not root symlinks) so Go filepath.WalkDir traverses them.
test -d "$ROOT_DIR/src" && test ! -L "$ROOT_DIR/src"
test -d "$ROOT_DIR/test" && test ! -L "$ROOT_DIR/test"
# Verify spago.yaml preserves relative target run/bak/js/spago.js.yaml
test "$(readlink "$ROOT_DIR/spago.yaml")" = "run/bak/js/spago.js.yaml"
# Verify persistent Cargo and worker caches point to the live project_dir (not the ephemeral stage dir)
test "$CARGO_TARGET_DIR" = "${root}/var/cache/octopurs/cargo-target"
test "$OCTOPURS_WORKER_CACHE_DIR" = "${root}/var/cache/octopurs/workers"

if [ "\${SIMULATE_BUILD_FAIL:-0}" = "1" ]; then
  mkdir -p "$ROOT_DIR/.octopurs/entries/api"
  echo "simulated compiler failure" >&2
  exit 1
fi

if [ "\${SIMULATE_EMPTY_BUILD:-0}" = "1" ]; then
  mkdir -p "$ROOT_DIR/.octopurs/entries/api"
  exit 0
fi

for entry in api projection; do
  mkdir -p "$ROOT_DIR/.octopurs/entries/$entry"
  printf '{"version":"v2","entry":"%s"}\\n' "$entry" > "$ROOT_DIR/.octopurs/entries/$entry/build-manifest.json"
done
`;

  writeFileSync(join(root, "bin/build"), buildScript ?? defaultBuildScript, { mode: 0o755 });
  return root;
}

function runBash(root, script, extraEnv = {}) {
  return spawnSync("bash", ["-euo", "pipefail", "-c", `. "${join(root, "bin/_lib/octopurs-stage.sh")}"\n${script}`], {
    cwd: root,
    encoding: "utf8",
    env: { ...process.env, ...extraEnv },
  });
}

test("staged clean build keeps live .octopurs untouched during compile, swaps atomically, and preserves old inode in .octopurs.prev", () => {
  const root = createFixture({ withLive: true });
  const oldInode = statSync(join(root, ".octopurs")).ino;

  // Leave a stale staging directory behind (simulating a previous SIGKILL) to verify cleanup.
  mkdirSync(join(root, ".octopurs.stage/stale"), { recursive: true });

  const res = runBash(root, `octopurs_staged_clean_build "${root}" -c`, {
    EXPECT_LIVE_DURING_BUILD: "1",
  });
  assert.equal(res.status, 0, res.stderr);

  // Live .octopurs now has v2 manifests and a fresh inode.
  const newInode = statSync(join(root, ".octopurs")).ino;
  assert.notEqual(newInode, oldInode);
  assert.match(readFileSync(join(root, ".octopurs/entries/projection/build-manifest.json"), "utf8"), /"v2"/);
  assert.match(readFileSync(join(root, ".octopurs/entries/api/build-manifest.json"), "utf8"), /"v2"/);

  // Previous inode is preserved intact in .octopurs.prev with .retired stamp for draining containers.
  assert.equal(statSync(join(root, ".octopurs.prev")).ino, oldInode);
  assert.match(readFileSync(join(root, ".octopurs.prev/entries/projection/build-manifest.json"), "utf8"), /"v1"/);
  assert.equal(existsSync(join(root, ".octopurs.prev/.retired")), true);

  // Staging workspace was cleaned up.
  assert.equal(existsSync(join(root, ".octopurs.stage")), false);
});

test("failed staged clean build cleans up staging dir and leaves live .octopurs completely untouched", () => {
  const root = createFixture({ withLive: true });
  const oldInode = statSync(join(root, ".octopurs")).ino;

  const res = runBash(root, `octopurs_staged_clean_build "${root}" -c`, {
    EXPECT_LIVE_DURING_BUILD: "1",
    SIMULATE_BUILD_FAIL: "1",
  });
  assert.equal(res.status, 1);

  assert.equal(statSync(join(root, ".octopurs")).ino, oldInode);
  assert.match(readFileSync(join(root, ".octopurs/entries/projection/build-manifest.json"), "utf8"), /"v1"/);
  assert.equal(existsSync(join(root, ".octopurs.stage")), false);
  assert.equal(existsSync(join(root, ".octopurs.prev")), false);
});

test("publish refuses an empty staged build without build-manifest.json and preserves live .octopurs", () => {
  const root = createFixture({ withLive: true });
  const oldInode = statSync(join(root, ".octopurs")).ino;

  const res = runBash(root, `octopurs_staged_clean_build "${root}" -c`, {
    SIMULATE_EMPTY_BUILD: "1",
  });
  assert.equal(res.status, 1);
  assert.match(res.stderr, /produced no entry build-manifest\.json/);

  assert.equal(statSync(join(root, ".octopurs")).ino, oldInode);
  assert.match(readFileSync(join(root, ".octopurs/entries/projection/build-manifest.json"), "utf8"), /"v1"/);
  assert.equal(existsSync(join(root, ".octopurs.stage")), false);
});

test("staged clean build publishes cleanly on a fresh host with no pre-existing .octopurs", () => {
  const root = createFixture({ withLive: false });
  assert.equal(existsSync(join(root, ".octopurs")), false);

  const res = runBash(root, `octopurs_staged_clean_build "${root}" -c`);
  assert.equal(res.status, 0, res.stderr);

  assert.match(readFileSync(join(root, ".octopurs/entries/projection/build-manifest.json"), "utf8"), /"v2"/);
  assert.equal(existsSync(join(root, ".octopurs.stage")), false);
  assert.equal(existsSync(join(root, ".octopurs.prev")), false);
});

test("octopurs_stage_prepare preserves relative spago symlinks and materializes real src/test dirs", () => {
  const root = createFixture({ withLive: false });
  const stage = join(root, ".octopurs.stage");
  const res = runBash(root, `octopurs_stage_prepare "${root}" "${stage}"`);
  assert.equal(res.status, 0, res.stderr);

  assert.equal(lstatSync(join(stage, "src")).isDirectory(), true);
  assert.equal(lstatSync(join(stage, "test")).isDirectory(), true);
  assert.equal(readlinkSync(join(stage, "spago.yaml")), "run/bak/js/spago.js.yaml");
  assert.equal(readlinkSync(join(stage, "spago.lock")), "run/bak/js/spago.lock");
  assert.equal(readlinkSync(join(stage, ".spago")), "run/bak/js/.spago");
  assert.equal(existsSync(join(stage, "src/App/Main.purs")), true);
  assert.equal(existsSync(join(stage, "test/App/Spec.purs")), true);
});

test("octopurs_stage_gc_prev keeps fresh .octopurs.prev for draining containers and deletes it once past threshold", () => {
  const root = createFixture({ withLive: true });
  const swapRes = runBash(root, `octopurs_staged_clean_build "${root}" -c`);
  assert.equal(swapRes.status, 0, swapRes.stderr);
  assert.equal(existsSync(join(root, ".octopurs.prev/.retired")), true);

  // Freshly retired: must NOT be deleted yet.
  const freshGc = runBash(root, `octopurs_stage_gc_prev "${root}" 15`);
  assert.equal(freshGc.status, 0, freshGc.stderr);
  assert.equal(existsSync(join(root, ".octopurs.prev")), true);

  // Backdate .retired to 20 minutes ago: must be reclaimed.
  const twentyMinAgo = new Date(Date.now() - 20 * 60 * 1000);
  utimesSync(join(root, ".octopurs.prev/.retired"), twentyMinAgo, twentyMinAgo);

  const expiredGc = runBash(root, `octopurs_stage_gc_prev "${root}" 15`);
  assert.equal(expiredGc.status, 0, expiredGc.stderr);
  assert.equal(existsSync(join(root, ".octopurs.prev")), false);
});
