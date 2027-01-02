import { describe, it, expect, vi, beforeEach } from "vitest";
import { render, screen, waitFor } from "@testing-library/react";
import { apiRequest, setStoredTokens } from "../api/client";
import { AiManagementPage } from "../pages/OpsPages";

describe("Phase 5 Admin Client & AI Monitoring", () => {
  beforeEach(() => {
    localStorage.clear();
    vi.restoreAllMocks();
  });

  it("deduplicates concurrent /auth/refresh calls via refreshInFlight", async () => {
    setStoredTokens("expired-access", "valid-refresh");
    let refreshCalls = 0;

    vi.stubGlobal(
      "fetch",
      vi.fn(async (url: string, init?: RequestInit) => {
        if (String(url).endsWith("/auth/refresh")) {
          refreshCalls++;
          return {
            ok: true,
            status: 200,
            json: async () => ({
              accessToken: "fresh-access",
              refreshToken: "fresh-refresh",
            }),
            text: async () =>
              JSON.stringify({
                accessToken: "fresh-access",
                refreshToken: "fresh-refresh",
              }),
          };
        }
        const auth = new Headers(init?.headers).get("Authorization");
        if (auth === "Bearer expired-access") {
          return {
            ok: false,
            status: 401,
            text: async () => JSON.stringify({ message: "Expired" }),
          };
        }
        return {
          ok: true,
          status: 200,
          text: async () => JSON.stringify({ ok: true }),
        };
      })
    );

    const [r1, r2] = await Promise.all([
      apiRequest("/admin/overview"),
      apiRequest("/admin/users"),
    ]);

    expect(r1.ok).toBe(true);
    expect(r2.ok).toBe(true);
    expect(refreshCalls).toBe(1);
  });

  it("renders Python AI Service, OCR, Gemini, and RAG monitoring cards honestly", async () => {
    vi.stubGlobal(
      "fetch",
      vi.fn(async () => ({
        ok: true,
        status: 200,
        text: async () =>
          JSON.stringify({
            data: {
              provider: "gemini",
              configuredModel: "qwen2.5:1.5b",
              tunnelEnabled: false,
              tunnelAccessMode: "private",
              ollama: { isOnline: false, processingLocation: "local", availableModels: [] },
              pythonAiService: {
                status: "OFFLINE",
                service: "vertex-ai-service",
                chatModel: null,
                error: "Python AI service unreachable",
              },
              geminiProvider: {
                configured: true,
                activeProvider: "gemini",
                model: "gemini-3.5-flash-lite",
              },
              ocrService: {
                status: "UNAVAILABLE",
                formats: ["PDF", "PNG", "JPEG"],
              },
              ragService: {
                status: "OFFLINE",
                indexedChunks: 12,
                activeConversations: 3,
              },
              metrics: {
                totalRequests: 5,
                successfulRequests: 4,
                failedRequests: 1,
                dailyRequests: 2,
                monthlyRequests: 5,
                consentedUsers: 3,
                nonConsentedUsers: 1,
              },
              topDailyUsers: [],
            },
          }),
      }))
    );

    render(<AiManagementPage />);

    await waitFor(() => {
      expect(screen.getByText("Python AI Service")).toBeInTheDocument();
      expect(screen.getByText("OCR Service")).toBeInTheDocument();
      expect(screen.getByText("Gemini Provider")).toBeInTheDocument();
      expect(screen.getByText("RAG Knowledge Index")).toBeInTheDocument();
      expect(screen.getByText("CONFIGURED")).toBeInTheDocument();
      expect(screen.getByText("UNAVAILABLE")).toBeInTheDocument();
      expect(screen.getByText("12 chunks • 3 chats")).toBeInTheDocument();
    });
  });
});
