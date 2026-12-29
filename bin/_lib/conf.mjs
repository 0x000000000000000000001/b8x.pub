import { execFileSync } from "node:child_process";
import { existsSync, readFileSync, readdirSync, readlinkSync, realpathSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { parseEnv } from "node:util";

const configModules = ["Config.PublicConfig", "Config.InternalConfig"];

function envFiles(directory) {
  if (!existsSync(directory)) return [];
  return readdirSync(directory, { withFileTypes: true })
    .filter(entry => !entry.name.startsWith("."))
    .sort((left, right) => left.name.localeCompare(right.name))
    .flatMap(entry => {
      const path = join(directory, entry.name);
      return entry.isDirectory() ? envFiles(path) : entry.name.endsWith(".env") ? [path] : [];
    });
}

export function configEnvironment(root, inherited = process.env) {
  const environment = inherited.ENV || "dev";
  if (!/^[A-Za-z0-9_-]+$/.test(environment)) throw new Error("Invalid ENV name");
  const values = {};
  for (const directory of ["_shared", environment]) {
    for (const file of envFiles(join(root, "env", directory))) {
      Object.assign(values, parseEnv(readFileSync(file, "utf8")));
    }
  }
  Object.assign(values, inherited, { ENV: environment });
  if (!values.GIT_COMMIT) {
    try {
      values.GIT_COMMIT = execFileSync("git", ["rev-parse", "--short", "HEAD"], {
        cwd: root, encoding: "utf8", stdio: ["ignore", "pipe", "ignore"],
      }).trim();
    } catch {
      values.GIT_COMMIT = "unknown";
    }
  }
  return values;
}

// Templates contain quoted placeholders. Encode their values as JS strings so
// quotes, backslashes and newlines cannot alter the generated module's syntax.
// A template's explicit fallback handles an absent variable. Otherwise keep
// unknown placeholders, matching the existing CodeGen Config behavior.
export function interpolateConfig(template, environment) {
  return template.replace(/"\$([A-Z][A-Za-z0-9_]*)"/g, (original, name, offset) => {
    if (Object.hasOwn(environment, name)) return JSON.stringify(environment[name]);
    return /^\s*\|\|/.test(template.slice(offset + original.length)) ? '""' : original;
  });
}

function jsOutputRoots(root) {
  const roots = [];
  const octoSharedJs = join(root, ".octopurs", "shared", "js");
  if (existsSync(octoSharedJs)) roots.push(octoSharedJs);
  const legacyOutput = join(root, "output");
  if (existsSync(legacyOutput)) roots.push(legacyOutput);
  const octoEntries = join(root, ".octopurs", "entries");
  if (existsSync(octoEntries)) {
    for (const entry of readdirSync(octoEntries, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name))) {
      if (!entry.isDirectory()) continue;
      const jsDir = join(octoEntries, entry.name, "corefn", "js");
      if (existsSync(jsDir)) roots.push(jsDir);
    }
  }
  const octoDefaultJs = join(root, ".octopurs", "corefn", "js");
  if (existsSync(octoDefaultJs)) roots.push(octoDefaultJs);
  return roots;
}

export function generateConfig(root, environment = configEnvironment(root)) {
  // Read both templates before publishing any result.
  const rendered = configModules.map(moduleName => ({
    moduleName,
    content: interpolateConfig(readFileSync(join(root, "src", "_", "Config", `${moduleName.split(".")[1]}.js`), "utf8"), environment),
  }));
  const roots = jsOutputRoots(root);
  let written = 0;
  for (const outRoot of roots) {
    for (const { moduleName, content } of rendered) {
      const modDir = join(outRoot, moduleName);
      if (!existsSync(modDir)) continue;
      const targetPath = join(modDir, "foreign.js");
      let prev = null;
      try { prev = readFileSync(targetPath, "utf8"); } catch { /* file may not exist yet */ }
      if (prev !== content) {
        writeFileSync(targetPath, content);
      }
      console.log(`Generated ${targetPath}`);
      written++;
    }
  }
  if (written === 0) {
    throw new Error(`No compiled JS config modules found under ${join(root, "output")} or ${join(root, ".octopurs")}`);
  }
}

export function usesRuntimeConfig(root) {
  let target = "";
  try { target = readlinkSync(join(root, "spago.yaml")); }
  catch (error) { if (error.code !== "EINVAL" && error.code !== "ENOENT") throw error; }
  if (/run\/bak\/(go|php|rust)\//.test(target)) return true;
  if (/run\/bak\/js\//.test(target)) return false;
  return existsSync(join(root, "output", "go.mod")) || existsSync(join(root, "output", "composer.json"));
}

let isMain = false;
try { isMain = Boolean(process.argv[1]) && realpathSync(process.argv[1]) === fileURLToPath(import.meta.url); }
catch { /* Importing from node -e need not have an entry point on disk. */ }

if (isMain) {
  const root = resolve(process.env.ROOT_DIR || join(dirname(fileURLToPath(import.meta.url)), "../.."));
  try {
    if (usesRuntimeConfig(root)) console.log("Configuration is read from the environment at runtime.");
    else generateConfig(root);
  } catch (error) {
    console.error(`Configuration generation failed: ${error.message}`);
    process.exitCode = 1;
  }
}
