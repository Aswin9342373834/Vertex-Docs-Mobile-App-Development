const readline = require("readline");
const { PrismaClient } = require("@prisma/client");
const bcrypt = require("bcryptjs");

const TARGET_EMAIL = "aswinmuthaiya111424205006@prathyusha.edu.in";
const EXPECTED_DATABASE = "vertex_docs_production";
const BCRYPT_ROUNDS = 10;

function sanitizeErrorMessage(err) {
  const raw = err && err.message ? String(err.message) : "Unexpected error";
  return raw.replace(/postgres(?:ql)?:\/\/\S+/gi, "[REDACTED_URI]");
}

function promptConfirmation(question) {
  const rl = readline.createInterface({
    input: process.stdin,
    output: process.stdout,
  });
  return new Promise((resolve) => {
    rl.question(question, (answer) => {
      rl.close();
      resolve(String(answer || "").trim());
    });
  });
}

function validateInputs() {
  const databaseUrl = (process.env.DATABASE_URL || "").trim();
  const rawEmail = (process.env.RESET_ADMIN_EMAIL || "").trim().toLowerCase();
  const newPassword = process.env.RESET_ADMIN_PASSWORD || "";

  // Immediately clear sensitive env vars from process memory
  delete process.env.DATABASE_URL;
  delete process.env.RESET_ADMIN_EMAIL;
  delete process.env.RESET_ADMIN_PASSWORD;

  if (!databaseUrl) {
    throw new Error("DATABASE_URL environment variable is required.");
  }

  let parsedUrl;
  try {
    parsedUrl = new URL(databaseUrl);
  } catch {
    throw new Error("DATABASE_URL is not a valid connection URI.");
  }

  const host = (parsedUrl.hostname || "").toLowerCase();
  if (!host || host === "localhost" || host === "127.0.0.1" || host === "::1") {
    throw new Error("Refusing to execute against a local database host.");
  }

  if (rawEmail !== TARGET_EMAIL) {
    throw new Error(
      `RESET_ADMIN_EMAIL must match the exact target account (${TARGET_EMAIL}).`
    );
  }

  if (newPassword.length < 8 || newPassword.length > 128) {
    throw new Error("RESET_ADMIN_PASSWORD must be between 8 and 128 characters.");
  }

  return { databaseUrl, newPassword };
}

async function main() {
  if (!process.stdin.isTTY) {
    throw new Error("Interactive terminal (TTY) is required to confirm password reset.");
  }

  const { databaseUrl, newPassword } = validateInputs();

  const prisma = new PrismaClient({
    datasources: {
      db: { url: databaseUrl },
    },
  });

  try {
    // 1. Verify exact connected database identity before querying users
    const dbRows = await prisma.$queryRawUnsafe(
      "SELECT current_database() AS db_name"
    );
    const actualDb = dbRows && dbRows[0] ? String(dbRows[0].db_name || "") : "";
    if (actualDb !== EXPECTED_DATABASE) {
      throw new Error(
        `Connected database mismatch: expected '${EXPECTED_DATABASE}', got '${actualDb}'. Aborting.`
      );
    }

    // 2. Find exact Super Admin account and verify role + active state
    const existing = await prisma.user.findUnique({
      where: { email: TARGET_EMAIL },
      select: {
        id: true,
        email: true,
        role: true,
        isActive: true,
        useCustomPermissions: true,
        customPermissions: true,
      },
    });

    if (!existing) {
      throw new Error(`Account '${TARGET_EMAIL}' was not found in '${actualDb}'.`);
    }
    if (existing.role !== "SUPER_ADMIN") {
      throw new Error(
        `Account role is '${existing.role}', expected 'SUPER_ADMIN'. Aborting.`
      );
    }
    if (existing.isActive !== true) {
      throw new Error(`Account '${TARGET_EMAIL}' is not active. Aborting.`);
    }

    console.log("Database verified : vertex_docs_production");
    console.log(`Target account    : ${existing.email}`);
    console.log(`Role              : ${existing.role}`);
    console.log(`Active            : ${existing.isActive}`);

    const confirmation = await promptConfirmation(
      `Type YES to update only passwordHash for ${TARGET_EMAIL}: `
    );
    if (confirmation !== "YES") {
      throw new Error("Confirmation declined. No database records were modified.");
    }

    // 3. Hash new password with bcryptjs (10 rounds, matching backend password utility)
    const newHash = await bcrypt.hash(newPassword, BCRYPT_ROUNDS);

    // 4. Atomically update ONLY passwordHash and verify exactly 1 row was updated
    await prisma.$transaction(async (tx) => {
      const updateResult = await tx.user.updateMany({
        where: {
          id: existing.id,
          email: TARGET_EMAIL,
          role: "SUPER_ADMIN",
          isActive: true,
        },
        data: {
          passwordHash: newHash,
        },
      });

      if (updateResult.count !== 1) {
        throw new Error(
          `Expected exactly 1 updated user record, got ${updateResult.count}. Rolled back.`
        );
      }
    });

    // 5. Re-read account and verify new password + preserved user fields
    const reloaded = await prisma.user.findUnique({
      where: { id: existing.id },
      select: {
        id: true,
        email: true,
        role: true,
        isActive: true,
        useCustomPermissions: true,
        customPermissions: true,
        passwordHash: true,
      },
    });

    if (!reloaded || !reloaded.passwordHash) {
      throw new Error("Failed to reload updated Super Admin account for verification.");
    }

    if (
      reloaded.email !== existing.email ||
      reloaded.role !== "SUPER_ADMIN" ||
      reloaded.isActive !== true ||
      reloaded.useCustomPermissions !== existing.useCustomPermissions ||
      JSON.stringify(reloaded.customPermissions ?? null) !==
        JSON.stringify(existing.customPermissions ?? null)
    ) {
      throw new Error("Post-update account attribute verification failed.");
    }

    const passwordMatches = await bcrypt.compare(newPassword, reloaded.passwordHash);
    if (!passwordMatches) {
      throw new Error("Post-update bcryptjs.compare verification failed.");
    }

    console.log(
      `[SUCCESS] Updated and verified passwordHash for ${reloaded.email} in ${actualDb}. Role (${reloaded.role}), active status, and permissions were preserved.`
    );
  } finally {
    delete process.env.DATABASE_URL;
    delete process.env.RESET_ADMIN_EMAIL;
    delete process.env.RESET_ADMIN_PASSWORD;
    await prisma.$disconnect();
  }
}

main().catch((err) => {
  console.error(`[FAILED] ${sanitizeErrorMessage(err)}`);
  process.exitCode = 1;
});
