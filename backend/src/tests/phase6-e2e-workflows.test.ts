import assert from "node:assert/strict";
import http from "node:http";
import os from "node:os";
import path from "node:path";
import fs from "node:fs";
import { app } from "../app";
import { prisma } from "../lib/prisma";
import { signAccessToken } from "../utils/token";
import { DocumentService } from "../services/document.service";
import { DownloadTicketService } from "../services/download-ticket.service";
import { S3Service } from "../services/s3.service";
import { AiProviderManager } from "../lib/ai-provider";
import { OllamaService } from "../services/ollama.service";

class MemoryTicketStore {
  public rows = new Map<string, { userId: string; resourceType: string; resourceId: string; expiresAtMs: number }>();
  async purgeExpired() {}
  async insertTicket(_id: string, ticketHash: string, record: any, ttlSeconds: number) {
    this.rows.set(ticketHash, { ...record, expiresAtMs: Date.now() + ttlSeconds * 1000 });
  }
  async consumeByHash(ticketHash: string, resourceType: string, resourceId: string) {
    const row = this.rows.get(ticketHash);
    if (!row || row.resourceType !== resourceType || row.resourceId !== resourceId || row.expiresAtMs <= Date.now()) {
      return null;
    }
    this.rows.delete(ticketHash);
    return { userId: row.userId, resourceType: row.resourceType as any, resourceId: row.resourceId };
  }
}

async function run() {
  const store = new MemoryTicketStore();
  DownloadTicketService.setStoreForTesting(store);

  const origFetch = globalThis.fetch;
  const origUserFindUnique = prisma.user.findUnique;
  const origUserFindMany = prisma.user.findMany;
  const origUserCount = prisma.user.count;
  const origTotpCount = prisma.totpFactor.count;
  const origDocGetBuffer = DocumentService.getDocumentBuffer;
  const origDocGetById = DocumentService.getDocumentById;
  const origDocForDownload = DocumentService.getDocumentForDownload;
  const origS3ShouldUse = S3Service.shouldUseS3;
  const origTx = prisma.$transaction;
  const origConvFindFirst = prisma.aiConversation.findFirst;
  const origConvUpdate = prisma.aiConversation.update;
  const origConvCount = prisma.aiConversation.count;
  const origMsgCreate = prisma.aiMessage.create;
  const origMsgCount = prisma.aiMessage.count;
  const origChunkFindMany = prisma.documentChunk.findMany;
  const origChunkCount = prisma.documentChunk.count;
  const origDailyAgg = prisma.assistantDailyUsage.aggregate;
  const origDailyFindMany = prisma.assistantDailyUsage.findMany;
  const origOllamaStatus = OllamaService.getStatus;
  const origProviderStatus = AiProviderManager.getProviderStatus;

  const userId = "11111111-1111-4111-8111-111111111111";
  const otherId = "22222222-2222-4222-8222-222222222222";
  const adminId = "33333333-3333-4333-8333-333333333333";
  const docId = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
  const convId = "cccccccc-cccc-4ccc-8ccc-cccccccccccc";
  const tmpPdf = path.join(os.tmpdir(), `vdocs_p6_${Date.now()}.pdf`);
  fs.writeFileSync(tmpPdf, Buffer.from("%PDF-1.4\n%Phase6\n", "utf8"));

  (prisma.totpFactor as any).count = async () => 0;
  (prisma.user as any).findUnique = async ({ where }: any) => {
    const id = where?.id;
    if (id === userId || id === otherId) {
      return {
        id,
        email: id === userId ? "user@example.com" : "other@example.com",
        role: "USER",
        isActive: true,
        storagePlan: "PRO_MONTHLY",
        subscriptionStatus: "ACTIVE",
        subscriptionExpiresAt: new Date(Date.now() + 86400_000),
        subscriptionEndDate: new Date(Date.now() + 86400_000),
        useCustomPermissions: false,
        customPermissions: [],
      };
    }
    if (id === adminId) {
      return {
        id: adminId,
        email: "admin@example.com",
        role: "SUPER_ADMIN",
        isActive: true,
        storagePlan: "PRO_MONTHLY",
        subscriptionStatus: "ACTIVE",
        subscriptionExpiresAt: new Date(Date.now() + 86400_000),
        subscriptionEndDate: new Date(Date.now() + 86400_000),
        useCustomPermissions: false,
        customPermissions: [],
      };
    }
    return null;
  };

  const server = http.createServer(app);
  await new Promise<void>((resolve) => server.listen(0, resolve));
  const { port } = server.address() as { port: number };
  const baseUrl = `http://localhost:${port}/api`;

  try {
    const userJwt = signAccessToken({ id: userId, email: "user@example.com", role: "USER" });
    const otherJwt = signAccessToken({ id: otherId, email: "other@example.com", role: "USER" });
    const adminJwt = signAccessToken({ id: adminId, email: "admin@example.com", role: "SUPER_ADMIN" });

    // Workflow A & F: Unauthenticated rejected; regular user blocked from admin APIs
    const unauthHealth = await fetch(`${baseUrl}/admin/ai`);
    assert.equal(unauthHealth.status, 401);
    const userAdminRes = await fetch(`${baseUrl}/admin/ai`, {
      headers: { Authorization: `Bearer ${userJwt}` },
    });
    assert.equal(userAdminRes.status, 403);
    console.log("  [PASS] Workflow A & F: Auth & Admin RBAC barriers enforced (401/403)");

    // Workflow B: Document OCR (authorized owner succeeds; cross-user blocked)
    (DocumentService as any).getDocumentBuffer = async (reqDocId: string, reqUserId: string) => {
      if (reqDocId !== docId || reqUserId !== userId) {
        throw new Error("Forbidden");
      }
      return {
        buffer: Buffer.from("%PDF-1.4\n%Test"),
        fileName: "contract.pdf",
        originalName: "contract.pdf",
        title: "Contract",
      };
    };
    (prisma as any).$transaction = async (fn: any) =>
      fn({
        documentChunk: {
          deleteMany: async () => ({ count: 0 }),
          createMany: async ({ data }: any) => ({ count: data.length }),
        },
      });
    globalThis.fetch = (async (url: any, init: any) => {
      if (String(url).startsWith(baseUrl)) {
        return origFetch(url, init);
      }
      if (String(url).endsWith("/ocr")) {
        return new Response(
          JSON.stringify({
            document_id: docId,
            text: "Contract term is 12 months.",
            page_count: 1,
            chunks: [
              {
                chunk_index: 0,
                page_number: 1,
                heading: "Terms",
                content: "<!-- page: 1 -->\nContract term is 12 months.",
                token_count: 5,
                is_ocr: true,
                embedding: null,
              },
            ],
          }),
          { status: 200, headers: { "Content-Type": "application/json" } }
        );
      }
      if (String(url).endsWith("/rag/query")) {
        return new Response(
          JSON.stringify({
            answer: "The contract term is 12 months [Page 1].",
            citations: [{ page: 1, snippet: "Contract term is 12 months.", confidence: 0.95 }],
            model_name: "gemini-3.5-flash-lite",
            tokens_used: 32,
            grounded: true,
            retrieved_chunk_count: 1,
          }),
          { status: 200, headers: { "Content-Type": "application/json" } }
        );
      }
      if (String(url).endsWith("/health")) {
        return new Response(
          JSON.stringify({ status: "healthy", service: "vertex-ai-service", chat_model: "gemini-3.5-flash-lite" }),
          { status: 200, headers: { "Content-Type": "application/json" } }
        );
      }
      return origFetch(url, init);
    }) as any;

    const ocrRes = await fetch(`${baseUrl}/ai/documents/${docId}/ocr`, {
      method: "POST",
      headers: { Authorization: `Bearer ${userJwt}`, "Content-Type": "application/json" },
      body: JSON.stringify({ language: "eng" }),
    });
    assert.equal(ocrRes.status, 200);
    const ocrJson = (await ocrRes.json()) as any;
    assert.equal(ocrJson.data.totalChunks, 1);
    console.log("  [PASS] Workflow B: Document OCR pipeline verified end-to-end");

    // Workflow C: Grounded AI Chatbot Q&A with page citations
    (prisma.aiConversation as any).findFirst = async ({ where }: any) =>
      where.id === convId && where.userId === userId ? { id: convId, documentId: docId, document: { title: "Contract", fileName: "contract.pdf" } } : null;
    (prisma.documentChunk as any).findMany = async ({ where }: any) =>
      where.documentId === docId && where.userId === userId
        ? [{ id: "chk-1", chunkIndex: 0, pageNumber: 1, heading: "Terms", content: "Contract term is 12 months.", embeddingJson: null }]
        : [];
    (prisma.aiMessage as any).create = async ({ data }: any) => ({ id: "msg-1", ...data });
    (prisma.aiConversation as any).update = async () => ({ id: convId });

    const chatRes = await fetch(`${baseUrl}/ai/conversations/${convId}/messages`, {
      method: "POST",
      headers: { Authorization: `Bearer ${userJwt}`, "Content-Type": "application/json" },
      body: JSON.stringify({ content: "What is the contract term?" }),
    });
    assert.equal(chatRes.status, 200);
    const chatJson = (await chatRes.json()) as any;
    assert.equal(chatJson.data.grounded, true);
    assert.equal(chatJson.data.citations[0].page, 1);
    console.log("  [PASS] Workflow C: AI Chatbot grounded RAG with [Page 1] citation verified");

    // Workflow D: Single-use Download Ticket + ?token= rejection
    (DocumentService as any).getDocumentById = async (id: string, uid: string) => {
      if (id === docId && uid === userId) return { id: docId, userId, originalName: "contract.pdf" };
      throw new Error("Forbidden");
    };
    (DocumentService as any).getDocumentForDownload = async (id: string, uid: string) => {
      if (id !== docId || uid !== userId) throw new Error("Forbidden");
      return {
        document: { id: docId, originalName: "contract.pdf", mimeType: "application/pdf", fileSizeBytes: BigInt(16) },
        isS3: false,
        absoluteFilePath: tmpPdf,
      };
    };
    (S3Service as any).shouldUseS3 = () => false;

    const mintRes = await fetch(`${baseUrl}/documents/${docId}/download-ticket`, {
      method: "POST",
      headers: { Authorization: `Bearer ${userJwt}` },
    });
    assert.equal(mintRes.status, 201);
    const minted = (await mintRes.json()) as any;
    const dlRes = await fetch(`${baseUrl}/documents/${docId}/download?ticket=${encodeURIComponent(minted.ticket)}`);
    assert.equal(dlRes.status, 200);
    const replayRes = await fetch(`${baseUrl}/documents/${docId}/download?ticket=${encodeURIComponent(minted.ticket)}`);
    assert.equal(replayRes.status, 401);
    const legacyTokenRes = await fetch(`${baseUrl}/documents/${docId}/download?token=${encodeURIComponent(userJwt)}`);
    assert.equal(legacyTokenRes.status, 401);
    console.log("  [PASS] Workflow D: Single-use download ticket + ?token= rejection verified");

    // Workflow E: Admin operations & AI/OCR/Gemini/RAG telemetry
    (OllamaService as any).getStatus = async () => ({
      status: "offline",
      isOnline: false,
      modelAvailable: false,
      configuredModel: "qwen2.5:1.5b",
      availableModels: [],
      processingLocation: "local",
    });
    (AiProviderManager as any).getProviderStatus = async () => ({
      configured: true,
      activeProvider: "gemini",
      model: "gemini-3.5-flash-lite",
    });
    (prisma.aiMessage as any).count = async () => 10;
    (prisma.assistantDailyUsage as any).aggregate = async () => ({ _sum: { messagesCount: 4, summariesCount: 1, workflowsCount: 0 } });
    (prisma.user as any).count = async () => 5;
    (prisma.assistantDailyUsage as any).findMany = async () => [];
    (prisma.documentChunk as any).count = async () => 12;
    (prisma.aiConversation as any).count = async () => 3;

    const adminAiRes = await fetch(`${baseUrl}/admin/ai`, {
      headers: { Authorization: `Bearer ${adminJwt}` },
    });
    assert.equal(adminAiRes.status, 200);
    const adminAiJson = (await adminAiRes.json()) as any;
    assert.equal(adminAiJson.data.pythonAiService.status, "ONLINE");
    assert.equal(adminAiJson.data.ocrService.status, "AVAILABLE");
    assert.equal(adminAiJson.data.geminiProvider.configured, true);
    assert.equal(adminAiJson.data.ragService.indexedChunks, 12);
    console.log("  [PASS] Workflow E: Admin AI/OCR/Gemini/RAG monitoring verified");

    // Cross-user conversation check
    const crossChat = await fetch(`${baseUrl}/ai/conversations/${convId}/messages`, {
      method: "POST",
      headers: { Authorization: `Bearer ${otherJwt}`, "Content-Type": "application/json" },
      body: JSON.stringify({ content: "Leak check" }),
    });
    assert.equal(crossChat.status, 404);
    console.log("  [PASS] Workflow F: Cross-user AI conversation isolation verified (404)");

    console.log("\nALL PHASE 6 END-TO-END WORKFLOW TESTS PASSED (6/6)");
  } finally {
    await new Promise<void>((resolve) => server.close(() => resolve()));
    fs.rmSync(tmpPdf, { force: true });
    DownloadTicketService.resetStoreForTesting();
    globalThis.fetch = origFetch;
    (prisma.user as any).findUnique = origUserFindUnique;
    (prisma.user as any).findMany = origUserFindMany;
    (prisma.user as any).count = origUserCount;
    (prisma.totpFactor as any).count = origTotpCount;
    (DocumentService as any).getDocumentBuffer = origDocGetBuffer;
    (DocumentService as any).getDocumentById = origDocGetById;
    (DocumentService as any).getDocumentForDownload = origDocForDownload;
    (S3Service as any).shouldUseS3 = origS3ShouldUse;
    (prisma as any).$transaction = origTx;
    (prisma.aiConversation as any).findFirst = origConvFindFirst;
    (prisma.aiConversation as any).update = origConvUpdate;
    (prisma.aiConversation as any).count = origConvCount;
    (prisma.aiMessage as any).create = origMsgCreate;
    (prisma.aiMessage as any).count = origMsgCount;
    (prisma.documentChunk as any).findMany = origChunkFindMany;
    (prisma.documentChunk as any).count = origChunkCount;
    (prisma.assistantDailyUsage as any).aggregate = origDailyAgg;
    (prisma.assistantDailyUsage as any).findMany = origDailyFindMany;
    (OllamaService as any).getStatus = origOllamaStatus;
    (AiProviderManager as any).getProviderStatus = origProviderStatus;
  }
}

run().catch((err) => {
  console.error("Phase 6 E2E workflow test failed:", err);
  process.exit(1);
});
