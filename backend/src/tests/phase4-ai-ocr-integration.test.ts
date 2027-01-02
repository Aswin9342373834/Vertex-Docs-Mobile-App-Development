import assert from "node:assert/strict";
import http from "node:http";
import { app } from "../app";
import { AiClient } from "../lib/ai-client";
import { AiService } from "../services/ai.service";
import { DocumentService } from "../services/document.service";
import { prisma } from "../lib/prisma";
import { AppError } from "../errors/app-error";

async function run() {
  const origFetch = globalThis.fetch;
  const origGetBuffer = DocumentService.getDocumentBuffer;
  const origTransaction = prisma.$transaction;

  try {
    // 1. AiClient.processOcr sends X-Internal-Secret & X-User-Id and returns validated payload
    let capturedHeaders: Record<string, string> = {};
    globalThis.fetch = (async (_url: any, init: any) => {
      capturedHeaders = init?.headers || {};
      return new Response(
        JSON.stringify({
          document_id: "doc-ocr-1",
          text: "Extracted OCR text",
          page_count: 1,
          chunks: [
            {
              chunk_index: 0,
              page_number: 1,
              heading: "OCR Extracted Content",
              content: "<!-- page: 1 -->\nExtracted OCR text",
              token_count: 3,
              is_ocr: true,
              embedding: null,
            },
          ],
        }),
        { status: 200, headers: { "Content-Type": "application/json" } }
      );
    }) as any;

    const ocrRes = await AiClient.processOcr("user-1", {
      document_id: "doc-ocr-1",
      file_base64: Buffer.from("%PDF-1.4").toString("base64"),
      file_name: "sample.pdf",
      language: "eng+tam",
    });
    assert.equal(ocrRes.document_id, "doc-ocr-1");
    assert.equal(ocrRes.text, "Extracted OCR text");
    assert.ok(capturedHeaders["X-Internal-Secret"], "Must forward X-Internal-Secret");
    assert.equal(capturedHeaders["X-User-Id"], "user-1");

    // 2. AiClient.processOcr maps 501 (missing Tesseract) cleanly
    globalThis.fetch = (async () =>
      new Response(JSON.stringify({ detail: "Tesseract not installed" }), {
        status: 501,
        headers: { "Content-Type": "application/json" },
      })) as any;
    await assert.rejects(
      () =>
        AiClient.processOcr("user-1", {
          document_id: "doc-ocr-2",
          file_base64: Buffer.from("%PDF-1.4").toString("base64"),
        }),
      (err: any) => err instanceof AppError && err.statusCode === 501
    );

    // 3. AiClient.queryRag sanitizes internal URLs and handles timeouts cleanly
    globalThis.fetch = (async () => {
      const err: any = new Error("connect ECONNREFUSED http://internal-ai:8000/rag/query");
      throw err;
    }) as any;
    await assert.rejects(
      () =>
        AiClient.queryRag("user-1", {
          conversation_id: "c-1",
          document_id: "d-1",
          question: "What is this?",
          chunks: [],
        }),
      (err: any) =>
        err instanceof AppError &&
        err.statusCode === 503 &&
        !err.message.includes("http://internal-ai:8000")
    );

    globalThis.fetch = (async () => {
      const err: any = new Error("The operation timed out");
      err.name = "TimeoutError";
      throw err;
    }) as any;
    await assert.rejects(
      () =>
        AiClient.queryRag("user-1", {
          conversation_id: "c-1",
          document_id: "d-1",
          question: "Timeout test",
          chunks: [],
        }),
      (err: any) => err instanceof AppError && err.statusCode === 504
    );

    // 4. AiService.runDocumentOcr enforces supported formats and stores chunks only for owner
    (DocumentService as any).getDocumentBuffer = async () => ({
      buffer: Buffer.from("plain text"),
      fileName: "notes.txt",
      originalName: "notes.txt",
      mimeType: "text/plain",
    });
    await assert.rejects(
      () => AiService.runDocumentOcr("user-1", "doc-txt"),
      (err: any) => err instanceof AppError && err.statusCode === 400
    );

    let savedUserId = "";
    (DocumentService as any).getDocumentBuffer = async () => ({
      buffer: Buffer.from("%PDF-1.4\n%Test"),
      fileName: "scan.pdf",
      originalName: "scan.pdf",
      mimeType: "application/pdf",
    });
    globalThis.fetch = (async () =>
      new Response(
        JSON.stringify({
          document_id: "doc-pdf-1",
          text: "Authorized OCR text",
          page_count: 1,
          chunks: [
            {
              chunk_index: 0,
              page_number: 1,
              heading: "OCR Extracted Content",
              content: "<!-- page: 1 -->\nAuthorized OCR text",
              token_count: 3,
              is_ocr: true,
              embedding: null,
            },
          ],
        }),
        { status: 200, headers: { "Content-Type": "application/json" } }
      )) as any;

    (prisma as any).$transaction = async (fn: any) => {
      const tx = {
        documentChunk: {
          deleteMany: async () => ({ count: 0 }),
          createMany: async ({ data }: any) => {
            savedUserId = data[0].userId;
            return { count: data.length };
          },
        },
      };
      return fn(tx);
    };

    const serviceRes = await AiService.runDocumentOcr("user-owner-1", "doc-pdf-1");
    assert.equal(serviceRes.totalChunks, 1);
    assert.equal(savedUserId, "user-owner-1");

    // 5. POST /api/ai/documents/:id/ocr requires Bearer auth
    globalThis.fetch = origFetch;
    const server = http.createServer(app);
    await new Promise<void>((resolve) => server.listen(0, resolve));
    const { port } = server.address() as { port: number };
    try {
      const unauth = await fetch(
        `http://localhost:${port}/api/ai/documents/11111111-1111-4111-8111-111111111111/ocr`,
        { method: "POST" }
      );
      assert.equal(unauth.status, 401, "Unauthenticated OCR route must return 401");
    } finally {
      await new Promise<void>((resolve) => server.close(() => resolve()));
    }

    console.log("ALL PHASE 4 AI & OCR INTEGRATION TESTS PASSED (5/5)");
  } finally {
    globalThis.fetch = origFetch;
    (DocumentService as any).getDocumentBuffer = origGetBuffer;
    (prisma as any).$transaction = origTransaction;
  }
}

run().catch((err) => {
  console.error("Phase 4 integration test failed:", err);
  process.exit(1);
});
