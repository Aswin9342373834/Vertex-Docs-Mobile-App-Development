const { PrismaClient } = require("@prisma/client");
const bcrypt = require("bcryptjs");

const DEFAULT_TARGET_EMAIL = "aswinmuthaiya111424205006@prathyusha.edu.in";
const RENDER_HEALTH_URL = "https://vertex-docs-mobile-app-development.onrender.com/api/health";

function sanitizeErrorMessage(err) {
  const raw = err && err.message ? String(err.message) : "Unexpected error";
  return raw.replace(/postgres(?:ql)?:\/\/\S+/gi, "[REDACTED_URI]");
}

function maskHostShape(hostname) {
  const host = (hostname || "").toLowerCase();
  if (!host) return "unknown";
  if (host === "localhost" || host === "127.0.0.1" || host === "::1") {
    return "local-loopback";
  }
  if (/^dpg-[a-z0-9-]+$/i.test(host)) {
    return "render-internal-host (no domain suffix)";
  }
  if (/\.render\.com$/i.test(host)) {
    return "render-external-host (*.render.com)";
  }
  return "remote-postgres-host";
}

function readAndClearInputs() {
  const databaseUrl = (process.env.DATABASE_URL || "").trim();
  const targetEmail = (process.env.DIAG_EMAIL || DEFAULT_TARGET_EMAIL).trim().toLowerCase();
  const testPassword = process.env.DIAG_PASSWORD;
  const hasTestPassword = typeof testPassword === "string" && testPassword.length > 0;

  delete process.env.DATABASE_URL;
  delete process.env.DIAG_EMAIL;
  delete process.env.DIAG_PASSWORD;

  if (!databaseUrl) {
    throw new Error("DATABASE_URL environment variable is required.");
  }

  let parsedUrl;
  try {
    parsedUrl = new URL(databaseUrl);
  } catch {
    throw new Error("DATABASE_URL is not a valid connection URI.");
  }

  if (!/^postgres(ql)?:$/i.test(parsedUrl.protocol)) {
    throw new Error("DATABASE_URL must use postgresql:// or postgres:// scheme.");
  }

  const schemaParam = parsedUrl.searchParams.get("schema");
  const sslMode = parsedUrl.searchParams.get("sslmode");

  return {
    databaseUrl,
    targetEmail,
    hasTestPassword,
    testPassword: hasTestPassword ? testPassword : null,
    urlInfo: {
      hostShape: maskHostShape(parsedUrl.hostname),
      portSpecified: Boolean(parsedUrl.port),
      urlDatabasePath: parsedUrl.pathname.replace(/^\//, "") || "(empty)",
      prismaSchemaParam: schemaParam || "(unset -> Prisma defaults to public)",
      effectivePrismaSchema: schemaParam || "public",
      sslModeParam: sslMode || "(unset)",
    },
  };
}

async function fetchLiveHealth() {
  try {
    const res = await fetch(RENDER_HEALTH_URL, {
      method: "GET",
      signal: AbortSignal.timeout(10000),
    });
    const text = await res.text();
    let json = null;
    try {
      json = JSON.parse(text);
    } catch {
      json = null;
    }
    const uptimeSeconds = typeof json?.uptimeSeconds === "number" ? json.uptimeSeconds : null;
    const bootTimeUtc =
      uptimeSeconds !== null ? new Date(Date.now() - uptimeSeconds * 1000).toISOString() : null;

    return {
      reachable: res.ok,
      httpStatus: res.status,
      status: json?.status || null,
      database: json?.database || null,
      databaseReady: Boolean(json?.databaseReady),
      migrationsApplied:
        typeof json?.migrationsApplied === "number" ? json.migrationsApplied : null,
      uptimeSeconds,
      estimatedContainerBootUtc: bootTimeUtc,
    };
  } catch (err) {
    return {
      reachable: false,
      error: sanitizeErrorMessage(err),
    };
  }
}

async function main() {
  const {
    databaseUrl,
    targetEmail,
    hasTestPassword,
    testPassword,
    urlInfo,
  } = readAndClearInputs();

  const prisma = new PrismaClient({
    datasources: {
      db: { url: databaseUrl },
    },
  });

  try {
    // 1. Database identity, active schema, and search_path (READ-ONLY SELECTs)
    const [sessionInfo] = await prisma.$queryRawUnsafe(`
      SELECT
        current_database() AS database_name,
        current_schema() AS current_schema,
        current_setting('search_path') AS search_path
    `);

    const nonSystemSchemas = await prisma.$queryRawUnsafe(`
      SELECT nspname AS schema_name
      FROM pg_namespace
      WHERE nspname NOT LIKE 'pg_%'
        AND nspname <> 'information_schema'
      ORDER BY nspname
    `);

    const authTablesAcrossSchemas = await prisma.$queryRawUnsafe(`
      SELECT table_schema, table_name
      FROM information_schema.tables
      WHERE table_name IN ('users', 'admin_login_history', 'admin_audit_logs', '_prisma_migrations')
      ORDER BY table_schema, table_name
    `);

    let migrationsFinishedCount = null;
    const hasPrismaMigrationsInActive = authTablesAcrossSchemas.some(
      (r) => r.table_schema === urlInfo.effectivePrismaSchema && r.table_name === "_prisma_migrations"
    );
    if (
      hasPrismaMigrationsInActive &&
      /^[a-zA-Z_][a-zA-Z0-9_]*$/.test(urlInfo.effectivePrismaSchema)
    ) {
      const migRows = await prisma.$queryRawUnsafe(`
        SELECT COUNT(*)::int AS count
        FROM "${urlInfo.effectivePrismaSchema}"."_prisma_migrations"
        WHERE finished_at IS NOT NULL
      `);
      migrationsFinishedCount = migRows?.[0]?.count ?? null;
    }

    let canInsertLoginHistory = null;
    const qualifiedLoginHistory = `${urlInfo.effectivePrismaSchema}.admin_login_history`;
    const hasLoginHistoryTable = authTablesAcrossSchemas.some(
      (r) => r.table_schema === urlInfo.effectivePrismaSchema && r.table_name === "admin_login_history"
    );
    if (hasLoginHistoryTable && /^[a-zA-Z_][a-zA-Z0-9_]*$/.test(urlInfo.effectivePrismaSchema)) {
      const privRows = await prisma.$queryRawUnsafe(
        `SELECT has_table_privilege(current_user, $1, 'INSERT') AS can_insert`,
        qualifiedLoginHistory
      );
      canInsertLoginHistory = Boolean(privRows?.[0]?.can_insert);
    }

    // 2. Exact Prisma query equivalent to AuthService.login -> users table
    const user = await prisma.user.findUnique({
      where: { email: targetEmail },
      select: {
        id: true,
        email: true,
        role: true,
        isActive: true,
        authProvider: true,
        passwordHash: true,
        useCustomPermissions: true,
        customPermissions: true,
        lastLoginAt: true,
        updatedAt: true,
        createdAt: true,
      },
    });

    const hasPasswordHash = Boolean(user?.passwordHash);
    const hashMatchesBcryptPattern = Boolean(
      user?.passwordHash && /^\$2[aby]\$\d{2}\$.{53}$/.test(user.passwordHash)
    );
    const hashCostFactor =
      hashMatchesBcryptPattern && user?.passwordHash ? user.passwordHash.slice(4, 6) : null;

    // 3. Safe end-to-end bcrypt & PowerShell-expansion checks (booleans only; never prints secret)
    let passwordDiagnostics = {
      passwordProvidedForCheck: hasTestPassword,
    };

    if (hasTestPassword && testPassword !== null) {
      const trimmed = testPassword.trim();
      const bcryptExact =
        hasPasswordHash && user?.passwordHash
          ? await bcrypt.compare(testPassword, user.passwordHash)
          : false;
      const bcryptTrimmed =
        hasPasswordHash && user?.passwordHash
          ? await bcrypt.compare(trimmed, user.passwordHash)
          : false;

      passwordDiagnostics = {
        passwordProvidedForCheck: true,
        loginSchemaMin1Valid: testPassword.length >= 1,
        lengthAtLeast8: testPassword.length >= 8,
        hasLeadingOrTrailingWhitespace: testPassword !== trimmed,
        containsDollarSign: testPassword.includes("$"),
        containsBacktick: testPassword.includes("`"),
        containsQuotes: testPassword.includes('"') || testPassword.includes("'"),
        bcryptMatchesExact: bcryptExact,
        bcryptMatchesTrimmed: bcryptTrimmed,
      };
    }

    // Check alternate schemas if multiple schemas contain `users`
    const otherUserSchemas = authTablesAcrossSchemas
      .filter(
        (r) =>
          r.table_name === "users" &&
          r.table_schema !== urlInfo.effectivePrismaSchema &&
          /^[a-zA-Z_][a-zA-Z0-9_]*$/.test(r.table_schema)
      )
      .map((r) => r.table_schema);

    const alternateSchemasReport = [];
    for (const altSchema of otherUserSchemas) {
      const altUsers = await prisma.$queryRawUnsafe(
        `SELECT role, is_active, (password_hash IS NOT NULL) AS has_hash, updated_at FROM "${altSchema}"."users" WHERE email = $1 LIMIT 1`,
        targetEmail
      );
      let altLoginHistoryCount = null;
      let altLatestAttemptAt = null;
      const hasAltHistory = authTablesAcrossSchemas.some(
        (r) => r.table_schema === altSchema && r.table_name === "admin_login_history"
      );
      if (hasAltHistory) {
        const altHist = await prisma.$queryRawUnsafe(
          `SELECT COUNT(*)::int AS total_rows, MAX(created_at) AS latest_attempt_at FROM "${altSchema}"."admin_login_history"`
        );
        altLoginHistoryCount = altHist?.[0]?.total_rows ?? null;
        altLatestAttemptAt = altHist?.[0]?.latest_attempt_at ?? null;
      }
      alternateSchemasReport.push({
        schema: altSchema,
        accountExists: altUsers.length > 0,
        role: altUsers[0]?.role || null,
        isActive: altUsers[0] ? Boolean(altUsers[0].is_active) : null,
        hasPasswordHash: altUsers[0] ? Boolean(altUsers[0].has_hash) : null,
        updatedAt: altUsers[0]?.updated_at || null,
        loginHistoryTotalRows: altLoginHistoryCount,
        loginHistoryLatestAt: altLatestAttemptAt,
      });
    }

    // 4. Inspect admin_login_history and admin_audit_logs
    const totalLoginHistoryRowsAllUsers = await prisma.adminLoginHistory.count();
    const latestAnyUserHistory = await prisma.adminLoginHistory.findFirst({
      orderBy: { createdAt: "desc" },
      select: {
        success: true,
        failureReason: true,
        createdAt: true,
      },
    });

    const targetLoginHistory = await prisma.adminLoginHistory.findMany({
      where: {
        email: {
          equals: targetEmail,
          mode: "insensitive",
        },
      },
      orderBy: { createdAt: "desc" },
      take: 10,
      select: {
        userId: true,
        email: true,
        role: true,
        success: true,
        failureReason: true,
        createdAt: true,
      },
    });

    const targetAuditLogs = await prisma.adminAuditLog.findMany({
      where: {
        actorEmail: {
          equals: targetEmail,
          mode: "insensitive",
        },
      },
      orderBy: { createdAt: "desc" },
      take: 5,
      select: {
        action: true,
        result: true,
        createdAt: true,
      },
    });

    // 5. Live production backend health comparison (non-credential)
    const liveBackendHealth = await fetchLiveHealth();

    const report = {
      connectionAndSchema: {
        ...urlInfo,
        postgresCurrentDatabase: sessionInfo?.database_name || null,
        postgresCurrentSchema: sessionInfo?.current_schema || null,
        postgresSearchPath: sessionInfo?.search_path || null,
        nonSystemSchemas: nonSystemSchemas.map((s) => s.schema_name),
        authTablesAcrossSchemas: authTablesAcrossSchemas.map(
          (t) => `${t.table_schema}.${t.table_name}`
        ),
        migrationsFinishedInActiveSchema: migrationsFinishedCount,
        canInsertAdminLoginHistory: canInsertLoginHistory,
      },
      targetAccountInActivePrismaSchema: {
        targetEmail,
        accountExists: Boolean(user),
        emailExactLowercaseMatch: user ? user.email === targetEmail : false,
        role: user?.role || null,
        isSuperAdmin: user?.role === "SUPER_ADMIN",
        isActive: user ? Boolean(user.isActive) : false,
        authProvider: user?.authProvider || null,
        hasPasswordHash,
        hashMatchesBcryptPattern,
        hashCostFactor,
        useCustomPermissions: user ? Boolean(user.useCustomPermissions) : false,
        customPermissionsCount: Array.isArray(user?.customPermissions)
          ? user.customPermissions.length
          : 0,
        lastLoginAt: user?.lastLoginAt || null,
        updatedAt: user?.updatedAt || null,
        createdAt: user?.createdAt || null,
        wouldAuthServiceLoginPassPrePasswordChecks: Boolean(
          user && user.passwordHash && user.isActive
        ),
      },
      alternateUserSchemas: alternateSchemasReport,
      passwordDiagnostics,
      loginHistoryAndAudit: {
        totalLoginHistoryRowsAllUsers,
        latestAnyUserAttempt: latestAnyUserHistory || null,
        targetLatest10Attempts: targetLoginHistory.map((row) => ({
          hasUserId: Boolean(row.userId),
          exactLowercaseEmailMatch: row.email === targetEmail,
          role: row.role,
          success: row.success,
          failureReason: row.failureReason,
          createdAt: row.createdAt,
        })),
        targetLatest5AuditLogs: targetAuditLogs,
      },
      liveBackendHealth,
    };

    console.log(JSON.stringify(report, null, 2));
  } finally {
    delete process.env.DATABASE_URL;
    delete process.env.DIAG_EMAIL;
    delete process.env.DIAG_PASSWORD;
    await prisma.$disconnect();
  }
}

main().catch((err) => {
  console.error(`[FAILED] ${sanitizeErrorMessage(err)}`);
  process.exitCode = 1;
});
