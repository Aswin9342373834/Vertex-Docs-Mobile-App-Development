#!/usr/bin/env node
/**
 * Non-destructive staging health & security smoke-check script.
 * Usage:
 *   BACKEND_URL=https://... AI_SERVICE_URL=https://... WEB_ADMIN_URL=https://... node scripts/staging-smoke-check.mjs
 */

const backendUrl = (process.env.BACKEND_URL || "").replace(/\/+$/, "");
const aiUrl = (process.env.AI_SERVICE_URL || "").replace(/\/+$/, "");
const adminUrl = (process.env.WEB_ADMIN_URL || "").replace(/\/+$/, "");

if (!backendUrl && !aiUrl && !adminUrl) {
  console.log("Usage: Set BACKEND_URL, AI_SERVICE_URL, and/or WEB_ADMIN_URL to run live staging checks.");
  process.exit(0);
}

async function check(label, url, expectedStatuses, options = {}) {
  const res = await fetch(url, { ...options, signal: AbortSignal.timeout(60000) });
  if (!expectedStatuses.includes(res.status)) {
    throw new Error(`${label} (${url}) returned HTTP ${res.status}, expected ${expectedStatuses.join("/")}`);
  }
  console.log(`[PASS] ${label}: HTTP ${res.status}`);
  return res;
}

async function main() {
  if (aiUrl) {
    const res = await check("AI Service /health", `${aiUrl}/health`, [200]);
    const body = await res.json();
    console.log(`       AI provider=${body.ai_provider || "unknown"} model=${body.chat_model || "unknown"}`);
    await check("AI Service /ocr rejects missing secret", `${aiUrl}/ocr`, [401, 403, 422], {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ document_id: "smoke-1" }),
    });
  }

  if (backendUrl) {
    const res = await check("Backend /api/health", `${backendUrl}/api/health`, [200]);
    const body = await res.json();
    console.log(`       Backend db=${body.database || body.status || "ok"}`);
    await check("Backend /api/admin/ai rejects unauthenticated", `${backendUrl}/api/admin/ai`, [401]);
    await check("Backend /api/documents rejects ?token= JWT", `${backendUrl}/api/documents?token=invalid`, [401]);
  }

  if (adminUrl) {
    const res = await check("Web Admin /", `${adminUrl}/`, [200]);
    const html = await res.text();
    if (!html.includes("<div") && !html.includes("<!doctype html")) {
      throw new Error("Web Admin root did not return valid HTML");
    }
  }

  console.log("ALL STAGING SMOKE CHECKS PASSED");
}

main().catch((err) => {
  console.error("[FAIL]", err.message);
  process.exit(1);
});
