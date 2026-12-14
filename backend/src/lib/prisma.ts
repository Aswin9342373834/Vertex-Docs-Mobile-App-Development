import { PrismaClient } from "@prisma/client";

declare global {
  // eslint-disable-next-line no-var
  var __prisma: PrismaClient | undefined;
}

/**
 * Ensures Supabase Session Pooler (pool_size=15) is never exhausted by unbounded
 * per-worker Prisma pools when running on Render or local development.
 */
export function buildPooledDatasourceUrl(rawUrl?: string): string | undefined {
  if (!rawUrl || !rawUrl.trim()) return undefined;
  try {
    const parsed = new URL(rawUrl);
    if (!parsed.searchParams.has("connection_limit")) {
      const requested = Number.parseInt(
        process.env.PRISMA_CONNECTION_LIMIT || "3",
        10
      );
      const safeLimit = Number.isFinite(requested)
        ? Math.min(Math.max(requested, 1), 5)
        : 3;
      parsed.searchParams.set("connection_limit", String(safeLimit));
    }
    if (!parsed.searchParams.has("pool_timeout")) {
      parsed.searchParams.set("pool_timeout", "20");
    }
    return parsed.toString();
  } catch {
    return rawUrl;
  }
}

const datasourceUrl = buildPooledDatasourceUrl(process.env.DATABASE_URL);

export const prisma =
  global.__prisma ||
  new PrismaClient({
    ...(datasourceUrl ? { datasourceUrl } : {}),
    log:
      process.env.NODE_ENV === "development"
        ? ["query", "error", "warn"]
        : ["error"],
  });

global.__prisma = prisma;
