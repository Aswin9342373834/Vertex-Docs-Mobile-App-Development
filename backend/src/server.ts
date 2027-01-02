import { app } from "./app";
import { env } from "./config/environment";
import {
  connectWithRetry,
  describeDatabaseTarget,
  disconnectPrisma,
} from "./lib/prisma";
import { runStartupMigrationsIfEnabled } from "./startup";

async function startServer(): Promise<void> {
  const runtimeTarget = describeDatabaseTarget(process.env.DATABASE_URL);
  console.log(
    `[Vertex Docs Backend] Runtime database target: host=${runtimeTarget.host}, port=${runtimeTarget.port}, type=${runtimeTarget.connectionType}`
  );
  if (runtimeTarget.connectionType === "supabase-direct-ipv6") {
    console.error(
      "[Vertex Docs Backend] Warning: DATABASE_URL points to IPv6-only db.<project-ref>.supabase.co; use Supabase Transaction Pooler (*.pooler.supabase.com:6543) on Render."
    );
  }

  const connected = await connectWithRetry({
    maxAttempts: 3,
    baseDelayMs: 500,
    maxDelayMs: 3000,
  });

  if (!connected) {
    console.error(
      "[Vertex Docs Backend] FATAL: Database unreachable at startup; aborting server startup before listening."
    );
    await disconnectPrisma().catch(() => {});
    process.exit(1);
  }

  try {
    runStartupMigrationsIfEnabled({ enabled: env.RUN_PRISMA_MIGRATIONS });
  } catch (error: any) {
    console.error("[Vertex Docs Backend] FATAL: Migration execution failed:", error?.message || error);
    await disconnectPrisma().catch(() => {});
    process.exit(1);
  }

  const server = app.listen(env.PORT, "0.0.0.0", () => {
    console.log(`[Vertex Docs Backend] Server listening on http://0.0.0.0:${env.PORT}`);
    console.log(`[Vertex Docs Backend] Health check: http://localhost:${env.PORT}/api/health`);
    console.log(`[Vertex Docs Backend] Environment: ${env.NODE_ENV}`);
  });

  let isShuttingDown = false;

  const gracefulShutdown = async (signal: string) => {
    if (isShuttingDown) return;
    isShuttingDown = true;

    console.log(`\n[Vertex Docs Backend] Received ${signal}. Closing server gracefully...`);

    // Stop accepting new connections
    server.close(async () => {
      console.log("[Vertex Docs Backend] HTTP server closed.");
      try {
        await disconnectPrisma();
        console.log("[Vertex Docs Backend] Database connection pool closed.");
      } catch (e) {
        console.error("[Vertex Docs Backend] Error disconnecting Prisma:", e);
      }
      process.exit(0);
    });

    // Force termination if graceful drain exceeds 10 seconds
    setTimeout(() => {
      console.error("[Vertex Docs Backend] Could not close connections in time, forcefully shutting down");
      process.exit(1);
    }, 10000).unref();
  };

  process.on("SIGINT", () => gracefulShutdown("SIGINT"));
  process.on("SIGTERM", () => gracefulShutdown("SIGTERM"));
}

startServer().catch((err) => {
  console.error("[Vertex Docs Backend] Fatal startup error:", err);
  process.exit(1);
});
