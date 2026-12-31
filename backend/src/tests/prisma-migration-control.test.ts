import http from "http";
import {
  isPrismaMigrationsEnabled,
  runStartupMigrationsIfEnabled,
  startServer,
  StartupLogger,
} from "../startup";

function assert(condition: boolean, message: string): void {
  if (!condition) {
    throw new Error(`Assertion failed: ${message}`);
  }
}

function createCapturingLogger(): {
  logger: StartupLogger;
  infoLogs: string[];
  errorLogs: string[];
} {
  const infoLogs: string[] = [];
  const errorLogs: string[] = [];
  return {
    logger: {
      info: (msg) => infoLogs.push(msg),
      error: (msg) => errorLogs.push(msg),
    },
    infoLogs,
    errorLogs,
  };
}

async function runMigrationControlTests(): Promise<void> {
  console.log("=================================================");
  console.log("  Vertex Docs — Prisma Migration Control Tests");
  console.log("=================================================\n");

  let passed = 0;
  let failed = 0;

  async function runCase(name: string, fn: () => Promise<void> | void) {
    try {
      await fn();
      passed++;
      console.log(`  [PASS] ${name}`);
    } catch (err: any) {
      failed++;
      console.error(`  [FAIL] ${name}: ${err?.message || err}`);
    }
  }

  const originalFlag = process.env.RUN_PRISMA_MIGRATIONS;

  try {
    await runCase("1. Missing RUN_PRISMA_MIGRATIONS skips migrations", () => {
      delete process.env.RUN_PRISMA_MIGRATIONS;
      const { logger, infoLogs } = createCapturingLogger();
      let execCalls = 0;

      assert(isPrismaMigrationsEnabled() === false, "Expected unset flag to default to false");

      const result = runStartupMigrationsIfEnabled({
        cwd: "/tmp/backend",
        resolvePrismaCli: () => "/tmp/prisma/build/index.js",
        execFn: () => {
          execCalls++;
          return "should not run";
        },
        logger,
      });

      assert(result.executed === false, "Expected executed === false when flag is missing");
      assert(execCalls === 0, `Expected 0 execFn calls, got ${execCalls}`);
      assert(
        infoLogs.some((m) => m.includes("Skipping automatic Prisma migrations")),
        "Expected skip log message"
      );
    });

    await runCase("2. RUN_PRISMA_MIGRATIONS=false skips migrations and never logs secrets", () => {
      process.env.RUN_PRISMA_MIGRATIONS = "false";
      const { logger, infoLogs } = createCapturingLogger();
      let execCalls = 0;

      assert(isPrismaMigrationsEnabled("false") === false, "Expected 'false' to disable migrations");
      assert(isPrismaMigrationsEnabled("yes") === false, "Expected non-'true' string to stay false");

      const result = runStartupMigrationsIfEnabled({
        cwd: "/tmp/backend",
        resolvePrismaCli: () => "/tmp/prisma/build/index.js",
        execFn: () => {
          execCalls++;
          return "should not run";
        },
        logger,
      });

      assert(result.executed === false, "Expected executed === false when flag is 'false'");
      assert(execCalls === 0, `Expected 0 execFn calls, got ${execCalls}`);
      assert(
        infoLogs.some((m) => m.includes("RUN_PRISMA_MIGRATIONS=false")),
        "Expected explicit RUN_PRISMA_MIGRATIONS=false skip log"
      );
      assert(
        infoLogs.every((m) => !m.includes("postgresql://")),
        "Logs must never expose database connection strings"
      );
    });

    await runCase("3. RUN_PRISMA_MIGRATIONS=true executes migrations", () => {
      process.env.RUN_PRISMA_MIGRATIONS = "true";
      const { logger, infoLogs } = createCapturingLogger();
      const calls: Array<{ args: string[] }> = [];

      assert(isPrismaMigrationsEnabled("true") === true, "Expected 'true' to enable migrations");

      const result = runStartupMigrationsIfEnabled({
        cwd: "/tmp/backend",
        resolvePrismaCli: () => "/tmp/prisma/build/index.js",
        execFn: (_cmd, args) => {
          calls.push({ args });
          return "25 migrations found in prisma/migrations\nNo pending migrations to apply.";
        },
        logger,
      });

      assert(result.executed === true, "Expected executed === true when flag is 'true'");
      assert(calls.length === 1, `Expected 1 migration execution, got ${calls.length}`);
      assert(
        calls[0].args.join(" ") === "/tmp/prisma/build/index.js migrate deploy",
        `Unexpected prisma CLI args: ${calls[0].args.join(" ")}`
      );
      assert(
        infoLogs.some((m) => m.includes("RUN_PRISMA_MIGRATIONS=true")),
        "Expected explicit RUN_PRISMA_MIGRATIONS=true log"
      );
    });

    await runCase("4. Migration failure when RUN_PRISMA_MIGRATIONS=true prevents unsafe startup", () => {
      process.env.RUN_PRISMA_MIGRATIONS = "true";
      const { logger } = createCapturingLogger();
      let listenCalls = 0;
      let threw = false;

      const fakeApp = {
        listen: () => {
          listenCalls++;
          return {} as http.Server;
        },
      };

      try {
        startServer({
          app: fakeApp,
          port: 0,
          nodeEnv: "test",
          prismaClient: { $disconnect: async () => {} },
          runMigrations: () => {
            runStartupMigrationsIfEnabled({
              resolvePrismaCli: () => "/tmp/prisma/build/index.js",
              execFn: () => {
                throw new Error("Simulated migration error");
              },
              logger,
            });
          },
          registerSignals: false,
          logger,
        });
      } catch (err: any) {
        threw = err?.message === "Simulated migration error";
      }

      assert(threw, "Expected startup to fail when enabled migration throws");
      assert(listenCalls === 0, `Expected 0 listen calls on migration failure, got ${listenCalls}`);
    });

    await runCase("5. Startup succeeds and binds HTTP listener normally when migrations are skipped", async () => {
      process.env.RUN_PRISMA_MIGRATIONS = "false";
      const { logger, infoLogs } = createCapturingLogger();
      let listenCalls = 0;
      let closed = false;
      let disconnected = false;

      const fakeServer = {
        close: (cb?: () => void) => {
          closed = true;
          if (cb) cb();
          return fakeServer;
        },
      } as unknown as http.Server;

      const { shutdown } = startServer({
        app: {
          listen: (_port, _host, cb) => {
            listenCalls++;
            if (cb) cb();
            return fakeServer;
          },
        },
        port: 0,
        nodeEnv: "test",
        prismaClient: {
          $disconnect: async () => {
            disconnected = true;
          },
        },
        exit: () => {},
        registerSignals: false,
        logger,
      });

      assert(listenCalls === 1, `Expected server to listen once, got ${listenCalls}`);
      assert(
        infoLogs.some((m) => m.includes("Skipping automatic Prisma migrations")),
        "Expected startServer default path to skip migrations when RUN_PRISMA_MIGRATIONS=false"
      );

      await shutdown("SIGTERM");
      assert(closed, "Expected server.close() on shutdown");
      assert(disconnected, "Expected prismaClient.$disconnect() on shutdown");
    });
  } finally {
    if (originalFlag === undefined) {
      delete process.env.RUN_PRISMA_MIGRATIONS;
    } else {
      process.env.RUN_PRISMA_MIGRATIONS = originalFlag;
    }
  }

  console.log(`\nSummary: ${passed} passed, ${failed} failed`);
  if (failed > 0) process.exit(1);
}

runMigrationControlTests();
