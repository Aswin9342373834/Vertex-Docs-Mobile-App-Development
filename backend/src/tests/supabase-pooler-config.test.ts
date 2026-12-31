import assert from "node:assert/strict";
import {
  buildMigrationDatasourceUrl,
  buildPooledDatasourceUrl,
  describeDatabaseTarget,
} from "../lib/prisma";

function run() {
  // 1. Supabase Transaction Pooler (:6543) preserves URL-encoded password and sets pgbouncer=true + sslmode=require
  const txPoolerUrl =
    "postgresql://postgres.projref123:p%40ss%23word%2F1@aws-0-ap-south-1.pooler.supabase.com:6543/postgres";
  const pooled = buildPooledDatasourceUrl(txPoolerUrl)!;
  const parsedPooled = new URL(pooled);
  assert.equal(parsedPooled.port, "6543");
  assert.equal(parsedPooled.username, "postgres.projref123");
  assert.equal(parsedPooled.password, "p%40ss%23word%2F1");
  assert.equal(parsedPooled.searchParams.get("pgbouncer"), "true");
  assert.equal(parsedPooled.searchParams.get("sslmode"), "require");
  assert.equal(parsedPooled.searchParams.get("connection_limit"), "3");

  // 2. Migration URL converts Supabase :6543?pgbouncer=true fallback into Session Pooler :5432
  const migFromTx = buildMigrationDatasourceUrl("", pooled)!;
  const parsedMig = new URL(migFromTx);
  assert.equal(parsedMig.port, "5432");
  assert.equal(parsedMig.username, "postgres.projref123");
  assert.equal(parsedMig.password, "p%40ss%23word%2F1");
  assert.equal(parsedMig.searchParams.has("pgbouncer"), false);
  assert.equal(parsedMig.searchParams.get("sslmode"), "require");

  // 3. Explicit Session Pooler DIRECT_URL (:5432) is preserved
  const explicitSessionUrl =
    "postgresql://postgres.projref123:p%40ss@aws-0-ap-south-1.pooler.supabase.com:5432/postgres?sslmode=require";
  const migExplicit = buildMigrationDatasourceUrl(explicitSessionUrl, txPoolerUrl)!;
  const parsedExplicit = new URL(migExplicit);
  assert.equal(parsedExplicit.port, "5432");
  assert.equal(parsedExplicit.searchParams.get("sslmode"), "require");

  // 4. IPv6-only direct Supabase DIRECT_URL falls back to IPv4 pooler DATABASE_URL on :5432
  const directIpv6Url =
    "postgresql://postgres:secretPass123@db.projref123.supabase.co:5432/postgres";
  const migFromDirectFallback = buildMigrationDatasourceUrl(directIpv6Url, txPoolerUrl)!;
  const parsedFallback = new URL(migFromDirectFallback);
  assert.equal(parsedFallback.hostname, "aws-0-ap-south-1.pooler.supabase.com");
  assert.equal(parsedFallback.port, "5432");
  assert.equal(parsedFallback.searchParams.has("pgbouncer"), false);

  // 5. describeDatabaseTarget returns only host, port, and connectionType (never secrets)
  const diagDirect = describeDatabaseTarget(directIpv6Url);
  assert.deepEqual(diagDirect, {
    host: "db.projref123.supabase.co",
    port: "5432",
    connectionType: "supabase-direct-ipv6",
  });
  assert.equal(JSON.stringify(diagDirect).includes("secretPass123"), false);

  const diagTx = describeDatabaseTarget(pooled);
  assert.deepEqual(diagTx, {
    host: "aws-0-ap-south-1.pooler.supabase.com",
    port: "6543",
    connectionType: "supabase-transaction-pooler",
  });

  const diagSession = describeDatabaseTarget(explicitSessionUrl);
  assert.deepEqual(diagSession, {
    host: "aws-0-ap-south-1.pooler.supabase.com",
    port: "5432",
    connectionType: "supabase-session-pooler",
  });

  console.log("ALL SUPABASE POOLER & MIGRATION URL TESTS PASSED (5/5)");
}

run();
