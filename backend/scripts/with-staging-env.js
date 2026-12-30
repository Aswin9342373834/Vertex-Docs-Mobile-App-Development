const path = require("path");
const { spawnSync } = require("child_process");
const dotenv = require("dotenv");

const stagingEnvPath = path.resolve(__dirname, "../.env.staging");
const result = dotenv.config({ path: stagingEnvPath, override: true });

if (result.error) {
  console.error(`[Staging] Failed to load ${stagingEnvPath}: ${result.error.message}`);
  process.exit(1);
}

const dbUrl = process.env.DATABASE_URL || "";
if (!/^postgresql:\/\/[^/]+@(localhost|127\.0\.0\.1)(:\d+)?\/vertex_docs_staging(\?|$)/.test(dbUrl)) {
  console.error("[Staging] ABORT: DATABASE_URL must target vertex_docs_staging on localhost/127.0.0.1.");
  process.exit(1);
}

const args = process.argv.slice(2);
if (args.length === 0) {
  console.error("[Staging] Usage: node scripts/with-staging-env.js <command> [args...]");
  process.exit(1);
}

const [cmd, ...cmdArgs] = args;
const child = spawnSync(cmd, cmdArgs, {
  stdio: "inherit",
  env: process.env,
  shell: process.platform === "win32",
});

if (child.error) {
  console.error(`[Staging] Command failed: ${child.error.message}`);
  process.exit(1);
}

process.exit(child.status ?? 1);
