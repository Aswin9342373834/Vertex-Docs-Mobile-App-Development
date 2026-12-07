import { PrismaClient } from "@prisma/client";

declare global {
  // eslint-disable-next-line no-var
  var __prisma: PrismaClient | undefined;
}

export const prisma =
  global.__prisma ||
  new PrismaClient({
    log:
      process.env.NODE_ENV === "development"
        ? ["query", "error", "warn"]
        : ["error"],
  });

if (process.env.NODE_ENV !== "production") {
  global.__prisma = prisma;
}

export type DatabaseErrorCategory = "connectivity" | "auth" | "schema" | "unknown";

export interface DatabaseConnectionState {
  connected: boolean;
  isReconnecting: boolean;
  lastConnectedAt: string | null;
  lastFailureAt: string | null;
  lastErrorCategory: DatabaseErrorCategory | null;
  consecutiveFailures: number;
}

export interface RetryOptions {
  maxAttempts?: number;
  baseDelayMs?: number;
  maxDelayMs?: number;
}

const TRANSIENT_PRISMA_CODES = new Set(["P1001", "P1002", "P1008", "P1017", "P2024"]);
const AUTH_PRISMA_CODES = new Set(["P1000", "P1010"]);
const SCHEMA_PRISMA_CODES = new Set(["P2021", "P2022"]);

const TRANSIENT_MESSAGE_PATTERNS = [
  "can't reach database server",
  "connection timed out",
  "connection terminated unexpectedly",
  "server has closed the connection",
  "socket closed",
  "econnreset",
  "econnrefused",
  "enotfound",
  "etimedout",
  "ehostunreach",
  "eai_again",
  "rcode_refused",
  "dns operation refused",
  "terminating connection due to administrator command",
  "the database system is starting up",
  "timed out fetching a new connection from the connection pool",
];

const state: DatabaseConnectionState = {
  connected: false,
  isReconnecting: false,
  lastConnectedAt: null,
  lastFailureAt: null,
  lastErrorCategory: null,
  consecutiveFailures: 0,
};

let inFlightConnect: Promise<boolean> | null = null;
let backgroundReconnectTimer: NodeJS.Timeout | null = null;
let isShuttingDown = false;

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function computeBackoffMs(attempt: number, baseDelayMs: number, maxDelayMs: number): number {
  const exp = Math.min(maxDelayMs, baseDelayMs * Math.pow(2, attempt - 1));
  const jitter = Math.floor(Math.random() * Math.min(250, exp * 0.2));
  return Math.min(maxDelayMs, exp + jitter);
}

export function classifyDatabaseError(error: unknown): DatabaseErrorCategory {
  if (!error || typeof error !== "object") return "unknown";
  const err = error as { code?: string; message?: string };
  const code = typeof err.code === "string" ? err.code : "";
  const msg = typeof err.message === "string" ? err.message.toLowerCase() : "";

  if (TRANSIENT_PRISMA_CODES.has(code)) return "connectivity";
  if (AUTH_PRISMA_CODES.has(code)) return "auth";
  if (SCHEMA_PRISMA_CODES.has(code)) return "schema";

  if (TRANSIENT_MESSAGE_PATTERNS.some((pattern) => msg.includes(pattern))) {
    return "connectivity";
  }
  if (msg.includes("authentication failed") || msg.includes("password authentication")) {
    return "auth";
  }
  if (msg.includes("does not exist") && (msg.includes("relation") || msg.includes("table") || msg.includes("column"))) {
    return "schema";
  }
  return "unknown";
}

export function isTransientDatabaseError(error: unknown): boolean {
  return classifyDatabaseError(error) === "connectivity";
}

export function markDatabaseConnected(): void {
  state.connected = true;
  state.isReconnecting = false;
  state.lastConnectedAt = new Date().toISOString();
  state.lastErrorCategory = null;
  state.consecutiveFailures = 0;
  stopBackgroundReconnect();
}

export function markDatabaseDisconnected(error: unknown): DatabaseErrorCategory {
  const category = classifyDatabaseError(error);
  state.connected = false;
  state.lastFailureAt = new Date().toISOString();
  state.lastErrorCategory = category;
  state.consecutiveFailures += 1;
  return category;
}

export function getDatabaseConnectionState(): DatabaseConnectionState {
  return { ...state };
}

/**
 * Establishes and verifies a database connection using bounded exponential backoff.
 * Concurrent callers share the same in-flight connection attempt to prevent connection leaks.
 */
export async function connectWithRetry(options: RetryOptions = {}): Promise<boolean> {
  if (isShuttingDown) return false;
  if (inFlightConnect) return inFlightConnect;

  const maxAttempts = Math.max(1, options.maxAttempts ?? 4);
  const baseDelayMs = Math.max(100, options.baseDelayMs ?? 500);
  const maxDelayMs = Math.max(baseDelayMs, options.maxDelayMs ?? 8000);

  inFlightConnect = (async () => {
    for (let attempt = 1; attempt <= maxAttempts; attempt++) {
      if (isShuttingDown) return false;
      try {
        await prisma.$connect();
        await prisma.$queryRaw`SELECT 1`;
        markDatabaseConnected();
        return true;
      } catch (error: unknown) {
        const category = markDatabaseDisconnected(error);
        const msg = error instanceof Error ? error.message.split("\n")[0] : String(error);
        console.warn(
          `[Prisma] Connection attempt ${attempt}/${maxAttempts} failed (${category}): ${msg}`
        );

        if (category !== "connectivity" || attempt === maxAttempts || isShuttingDown) {
          return false;
        }

        await prisma.$disconnect().catch(() => {});
        const delayMs = computeBackoffMs(attempt, baseDelayMs, maxDelayMs);
        await sleep(delayMs);
      }
    }
    return false;
  })().finally(() => {
    inFlightConnect = null;
  });

  return inFlightConnect;
}

/**
 * Executes an idempotent database operation with bounded retry on transient connectivity failures
 * (such as Neon cold starts or brief network drops).
 */
export async function executeWithRetry<T>(
  operation: () => Promise<T>,
  options: RetryOptions = {}
): Promise<T> {
  const maxAttempts = Math.max(1, options.maxAttempts ?? 3);
  const baseDelayMs = Math.max(100, options.baseDelayMs ?? 400);
  const maxDelayMs = Math.max(baseDelayMs, options.maxDelayMs ?? 4000);

  let lastError: unknown;

  for (let attempt = 1; attempt <= maxAttempts; attempt++) {
    try {
      const result = await operation();
      markDatabaseConnected();
      return result;
    } catch (error: unknown) {
      lastError = error;
      const category = markDatabaseDisconnected(error);

      if (category !== "connectivity" || attempt === maxAttempts || isShuttingDown) {
        throw error;
      }

      const delayMs = computeBackoffMs(attempt, baseDelayMs, maxDelayMs);
      await prisma.$disconnect().catch(() => {});
      await sleep(delayMs);
      await prisma.$connect().catch(() => {});
    }
  }

  throw lastError;
}

/**
 * Schedules a single-flight bounded background reconnection loop when connectivity is lost.
 * Automatically stops once connected or after maxAttempts.
 */
export function scheduleBackgroundReconnect(
  maxAttempts = 8,
  baseDelayMs = 2000,
  maxDelayMs = 30000
): void {
  if (isShuttingDown || state.isReconnecting || backgroundReconnectTimer) {
    return;
  }

  state.isReconnecting = true;
  let attempt = 0;

  const scheduleNext = () => {
    if (isShuttingDown || attempt >= maxAttempts) {
      state.isReconnecting = false;
      backgroundReconnectTimer = null;
      return;
    }

    attempt += 1;
    const delayMs = computeBackoffMs(attempt, baseDelayMs, maxDelayMs);

    backgroundReconnectTimer = setTimeout(async () => {
      backgroundReconnectTimer = null;
      if (isShuttingDown) {
        state.isReconnecting = false;
        return;
      }

      const ok = await connectWithRetry({ maxAttempts: 1 });
      if (ok) {
        console.log(`[Prisma] Background database reconnection succeeded on attempt ${attempt}.`);
        return;
      }

      scheduleNext();
    }, delayMs);

    backgroundReconnectTimer.unref();
  };

  scheduleNext();
}

export function stopBackgroundReconnect(): void {
  if (backgroundReconnectTimer) {
    clearTimeout(backgroundReconnectTimer);
    backgroundReconnectTimer = null;
  }
  state.isReconnecting = false;
}

export async function disconnectPrisma(): Promise<void> {
  isShuttingDown = true;
  stopBackgroundReconnect();
  await prisma.$disconnect();
}

