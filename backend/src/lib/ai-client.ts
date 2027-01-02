import { env } from "../config/environment";
import { AppError } from "../errors/app-error";

export interface ChunkItem {
  chunk_index: number;
  page_number: number;
  heading: string | null;
  content: string;
  token_count: number;
  is_ocr: boolean;
  embedding: number[] | null;
}

export interface IngestionResponse {
  document_id: string;
  user_id: string;
  page_count: number;
  total_chunks: number;
  ocr_required: boolean;
  chunks: ChunkItem[];
}

export interface ChunkCandidate {
  id: string;
  chunk_index: number;
  page_number: number;
  heading: string | null;
  content: string;
  embedding_json: string | null;
}

export interface Citation {
  page: number;
  snippet: string;
  confidence: number;
}

export interface RagQueryRequest {
  conversation_id: string;
  document_id: string;
  question: string;
  chunks: ChunkCandidate[];
}

export interface RagQueryResponse {
  answer: string;
  citations: Citation[];
  model_name: string;
  tokens_used: number;
  grounded: boolean;
  retrieved_chunk_count: number;
}

export interface OcrJobRequest {
  document_id: string;
  force_ocr?: boolean;
  language?: string;
  file_base64: string;
  file_name?: string;
}

export interface OcrJobResponse {
  document_id: string;
  text: string;
  page_count: number;
  chunks: ChunkItem[];
}

export class AiClient {
  private static readonly DEFAULT_TIMEOUT_MS = 45_000;
  private static readonly HEALTH_TIMEOUT_MS = 10_000;

  private static get baseUrl(): string {
    return env.AI_SERVICE_URL.replace(/\/+$/, "");
  }

  private static get internalSecret(): string {
    return env.INTERNAL_SERVICE_SECRET;
  }

  private static sanitizeClientError(err: any, fallback: string): string {
    const raw = err instanceof Error ? err.message : String(err || fallback);
    if (!raw) return fallback;
    let cleaned = raw;
    if (this.baseUrl) {
      cleaned = cleaned.split(this.baseUrl).join("[AI_SERVICE]");
    }
    if (this.internalSecret) {
      cleaned = cleaned.split(this.internalSecret).join("[REDACTED]");
    }
    cleaned = cleaned.replace(/https?:\/\/[^\s/]+/gi, "[INTERNAL_SERVICE]");
    return cleaned;
  }

  private static isTimeoutError(err: any): boolean {
    const name = err?.name || "";
    return name === "TimeoutError" || name === "AbortError";
  }

  /**
   * Health and connectivity check to the AI microservice.
   */
  public static async checkHealth(): Promise<{ status: string; service: string; has_openai: boolean }> {
    try {
      const response = await fetch(`${this.baseUrl}/health`, {
        method: "GET",
        headers: { Accept: "application/json" },
        signal: AbortSignal.timeout(this.HEALTH_TIMEOUT_MS),
      });
      if (!response.ok) {
        throw new Error(`AI service health returned status ${response.status}`);
      }
      return (await response.json()) as { status: string; service: string; has_openai: boolean };
    } catch (err: any) {
      if (this.isTimeoutError(err)) {
        throw new AppError(504, "AiServiceTimeout", "Vertex AI microservice health check timed out.");
      }
      throw new AppError(
        503,
        "AiServiceUnavailable",
        `Vertex AI microservice is currently unreachable: ${this.sanitizeClientError(err, "connection error")}`
      );
    }
  }

  /**
   * Ingests a PDF document via the AI microservice.
   */
  public static async ingestDocument(
    userId: string,
    documentId: string,
    fileBuffer: Buffer,
    fileName: string
  ): Promise<IngestionResponse> {
    try {
      const formData = new FormData();
      formData.append("document_id", documentId);
      const blob = new Blob([new Uint8Array(fileBuffer)], { type: "application/pdf" });
      formData.append("file", blob, fileName);

      const response = await fetch(`${this.baseUrl}/ingest`, {
        method: "POST",
        headers: {
          "X-Internal-Secret": this.internalSecret,
          "X-User-Id": userId,
        },
        body: formData,
        signal: AbortSignal.timeout(this.DEFAULT_TIMEOUT_MS),
      });

      if (!response.ok) {
        let errorDetail = `AI ingestion failed with HTTP ${response.status}`;
        try {
          const errJson: any = await response.json();
          if (errJson?.detail) {
            errorDetail = typeof errJson.detail === "string" ? errJson.detail : JSON.stringify(errJson.detail);
          }
        } catch {
          // Keep generic detail
        }
        throw new AppError(
          response.status === 413 ? 413 : 422,
          "AiIngestionError",
          errorDetail
        );
      }

      return (await response.json()) as IngestionResponse;
    } catch (err: any) {
      if (err instanceof AppError) throw err;
      if (this.isTimeoutError(err)) {
        throw new AppError(504, "AiServiceTimeout", "Vertex AI document ingestion timed out.");
      }
      throw new AppError(
        503,
        "AiServiceUnavailable",
        `Vertex AI microservice is currently unreachable: ${this.sanitizeClientError(err, "connection error")}`
      );
    }
  }

  /**
   * Executes a grounded RAG query against candidates.
   */
  public static async queryRag(
    userId: string,
    request: RagQueryRequest
  ): Promise<RagQueryResponse> {
    try {
      const response = await fetch(`${this.baseUrl}/rag/query`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "X-Internal-Secret": this.internalSecret,
          "X-User-Id": userId,
        },
        body: JSON.stringify(request),
        signal: AbortSignal.timeout(this.DEFAULT_TIMEOUT_MS),
      });

      if (!response.ok) {
        let errorDetail = `AI RAG query failed with HTTP ${response.status}`;
        try {
          const errJson: any = await response.json();
          if (errJson?.detail) {
            errorDetail = typeof errJson.detail === "string" ? errJson.detail : JSON.stringify(errJson.detail);
          }
        } catch {
          // Keep generic detail
        }
        throw new AppError(
          response.status >= 500 ? 502 : 400,
          "AiQueryError",
          errorDetail
        );
      }

      const data = (await response.json()) as RagQueryResponse;
      if (!data || typeof data.answer !== "string") {
        throw new AppError(502, "AiQueryError", "Invalid RAG response payload from AI service");
      }
      return data;
    } catch (err: any) {
      if (err instanceof AppError) throw err;
      if (this.isTimeoutError(err)) {
        throw new AppError(504, "AiServiceTimeout", "Vertex AI RAG query timed out.");
      }
      throw new AppError(
        503,
        "AiServiceUnavailable",
        `Vertex AI microservice is currently unreachable: ${this.sanitizeClientError(err, "connection error")}`
      );
    }
  }

  /**
   * Submits a base64-encoded PDF/PNG/JPEG payload to the Python AI service /ocr endpoint.
   */
  public static async processOcr(
    userId: string,
    request: OcrJobRequest
  ): Promise<OcrJobResponse> {
    if (!request.file_base64 || !request.file_base64.trim()) {
      throw new AppError(400, "BadRequest", "Document file_base64 payload is required for OCR.");
    }

    try {
      const response = await fetch(`${this.baseUrl}/ocr`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "X-Internal-Secret": this.internalSecret,
          "X-User-Id": userId,
        },
        body: JSON.stringify(request),
        signal: AbortSignal.timeout(this.DEFAULT_TIMEOUT_MS),
      });

      if (!response.ok) {
        let errorDetail = `AI OCR failed with HTTP ${response.status}`;
        try {
          const errJson: any = await response.json();
          if (errJson?.detail) {
            errorDetail = typeof errJson.detail === "string" ? errJson.detail : JSON.stringify(errJson.detail);
          }
        } catch {
          // Keep generic detail
        }
        const statusCode =
          response.status === 501
            ? 501
            : response.status === 413
              ? 413
              : response.status >= 500
                ? 502
                : 400;
        throw new AppError(statusCode, "AiOcrError", errorDetail);
      }

      const data = (await response.json()) as OcrJobResponse;
      if (!data || typeof data.text !== "string" || !Array.isArray(data.chunks)) {
        throw new AppError(502, "AiOcrError", "Invalid OCR response payload from AI service");
      }
      return data;
    } catch (err: any) {
      if (err instanceof AppError) throw err;
      if (this.isTimeoutError(err)) {
        throw new AppError(504, "AiServiceTimeout", "Vertex AI OCR request timed out.");
      }
      throw new AppError(
        503,
        "AiServiceUnavailable",
        `Vertex AI microservice is currently unreachable: ${this.sanitizeClientError(err, "connection error")}`
      );
    }
  }
}
