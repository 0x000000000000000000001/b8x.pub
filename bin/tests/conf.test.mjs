import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { after, test } from "node:test";
import { configEnvironment, generateConfig, interpolateConfig, usesRuntimeConfig } from "../_lib/conf.mjs";

const temporary = mkdtempSync(join(tmpdir(), "b8x-config-"));
const script = fileURLToPath(new URL("../_lib/conf.mjs", import.meta.url));
after(() => rmSync(temporary, { recursive: true, force: true }));
function put(root, path, content) {
  const target = join(root, path);
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, content);
}
function fixture(name) {
  const root = join(temporary, name);
  for (const module of ["PublicConfig", "InternalConfig"]) {
    put(root, `src/_/Config/${module}.js`, 'export const value = "$VALUE";\n');
    put(root, `output/Config.${module}/foreign.js`, "previous");
  }
  put(root, "package.json", '{"type":"module"}');
  return root;
}

test("environment precedence is shared, selected environment, then inherited values", () => {
  const root = fixture("precedence");
  put(root, "env/_shared/one.env", "VALUE=shared\nSHARED=shared\nTIER=shared\n");
  put(root, "env/dev/nested/two.env", 'VALUE=dev\nTIER=dev\nQUOTED="a # b = c"\nLITERAL=$(echo never-executed)\n');
  put(root, "env/dev/.ignored.env", "SHARED=wrong\n");
  put(root, "env/prod/prod.env", "TIER=prod\n");
  const env = configEnvironment(root, { VALUE: "inherited", GIT_COMMIT: "test-commit" });
  assert.equal(env.ENV, "dev");
  assert.equal(env.VALUE, "inherited");
  assert.equal(env.TIER, "dev");
  assert.equal(env.SHARED, "shared");
  assert.equal(env.QUOTED, "a # b = c");
  assert.equal(env.LITERAL, "$(echo never-executed)");
  assert.equal(env.GIT_COMMIT, "test-commit");
  assert.equal(configEnvironment(root, { ENV: "prod", GIT_COMMIT: "test" }).TIER, "prod");
  assert.throws(() => configEnvironment(root, { ENV: "../prod" }), /Invalid ENV/);
});

test("interpolation preserves exact names and safely encodes arbitrary JS string values", async () => {
  const value = 'quote " slash \\ newline\n$OTHER';
  const source = 'export default ["$VALUE", "$DNS_LEVEL_2_a", "$EMPTY", "$UNKNOWN", "$OTHER"];';
  const rendered = interpolateConfig(source, { VALUE: value, DNS_LEVEL_2_a: "lowercase", EMPTY: "", OTHER: "other" });
  const module = await import(`data:text/javascript,${encodeURIComponent(rendered)}`);
  assert.deepEqual(module.default, [value, "lowercase", "", "$UNKNOWN", "other"]);
});

test("an absent optional variable uses the default already written in the template", async () => {
  const template = 'export default parseInt("$TIMEOUT" || "30000");';
  for (const [env, expected] of [[{}, 30000], [{ TIMEOUT: "" }, 30000], [{ TIMEOUT: "2000" }, 2000]]) {
    const module = await import(`data:text/javascript,${encodeURIComponent(interpolateConfig(template, env))}`);
    assert.equal(module.default, expected);
  }
});

test("generation publishes valid JS in both modules and can rerun with a different environment", async () => {
  const root = fixture("generate");
  generateConfig(root, { VALUE: 'one"\n' });
  for (const module of ["PublicConfig", "InternalConfig"]) {
    const source = readFileSync(join(root, `output/Config.${module}/foreign.js`), "utf8");
    assert.equal((await import(`data:text/javascript,${encodeURIComponent(source)}`)).value, 'one"\n');
    assert.equal(existsSync(join(root, `output/Config.${module}/foreign.php`)), false);
  }
  generateConfig(root, { VALUE: "two" });
  assert.match(readFileSync(join(root, "output/Config.PublicConfig/foreign.js"), "utf8"), /"two"/);
});

test("a missing template fails before overwriting either existing output", () => {
  const root = fixture("missing");
  rmSync(join(root, "src/_/Config/InternalConfig.js"));
  assert.throws(() => generateConfig(root, { VALUE: "secret-test-value" }), /ENOENT/);
  assert.equal(readFileSync(join(root, "output/Config.PublicConfig/foreign.js"), "utf8"), "previous");
  const result = spawnSync(process.execPath, [script], { env: { ...process.env, ROOT_DIR: root, ENV: "dev" }, encoding: "utf8" });
  assert.equal(result.status, 1);
  assert.match(result.stderr, /Configuration generation failed/);
  assert.ok(!result.stderr.includes("secret-test-value"));
});

test("Go and PHP standalone conf are no-ops; explicit JS overrides stale backend markers", () => {
  for (const target of ["go", "php"]) {
    const root = fixture(target);
    symlinkSync(`run/bak/${target}/spago.${target}.yaml`, join(root, "spago.yaml"));
    assert.equal(usesRuntimeConfig(root), true);
    const result = spawnSync(process.execPath, [script], { env: { ...process.env, ROOT_DIR: root }, encoding: "utf8" });
    assert.equal(result.status, 0);
    assert.equal(readFileSync(join(root, "output/Config.PublicConfig/foreign.js"), "utf8"), "previous");
  }
  const root = fixture("js");
  put(root, "output/go.mod", "module stale\n");
  assert.equal(usesRuntimeConfig(root), true);
  symlinkSync("run/bak/js/spago.js.yaml", join(root, "spago.yaml"));
  assert.equal(usesRuntimeConfig(root), false);
});

test("the CLI also runs through a symlinked entry point", () => {
  const root = fixture("symlink-entry");
  const entry = join(root, "linked-conf.mjs");
  symlinkSync(script, entry);
  const result = spawnSync(process.execPath, [entry], {
    env: { ...process.env, ROOT_DIR: root, ENV: "dev", VALUE: "via-symlink" }, encoding: "utf8",
  });
  assert.equal(result.status, 0);
  assert.match(readFileSync(join(root, "output/Config.PublicConfig/foreign.js"), "utf8"), /"via-symlink"/);
});

test("generation writes config modules into octopurs shared JS pool (.octopurs/shared/js)", () => {
  const root = join(temporary, "octopurs-shared-pool");
  for (const module of ["PublicConfig", "InternalConfig"]) {
    put(root, `src/_/Config/${module}.js`, 'export const value = "$VALUE";\n');
    put(root, `.octopurs/shared/js/Config.${module}/index.js`, "export const stub = 1;\n");
  }
  generateConfig(root, { VALUE: "from-shared-pool" });
  for (const module of ["PublicConfig", "InternalConfig"]) {
    assert.match(readFileSync(join(root, `.octopurs/shared/js/Config.${module}/foreign.js`), "utf8"), /"from-shared-pool"/);
  }
});
