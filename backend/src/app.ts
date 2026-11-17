import express, { Application, Request, Response, NextFunction } from "express";
import cors from "cors";
import helmet from "helmet";
import multer from "multer";
import { healthRouter } from "./routes/health.routes";
import { authRouter } from "./routes/auth.routes";
import { documentRouter } from "./routes/document.routes";
import { pdfRouter } from "./routes/pdf.routes";
import { storageRouter } from "./routes/storage.routes";
import { subscriptionRouter } from "./routes/subscription.routes";
import { aiRouter } from "./routes/ai.routes";
import { paymentRouter } from "./modules/payments/payment.routes";
import { profileRouter } from "./routes/profile.routes";
import { teamRouter } from "./routes/team.routes";
import { signatureRouter } from "./routes/signature.routes";
import { signatureRequestRouter } from "./routes/signature-request.routes";
import { workflowRouter } from "./routes/workflow.routes";
import { assistantRouter } from "./modules/assistant/assistant.routes";
import { ocrRouter } from "./routes/ocr.routes";
import { env } from "./config/environment";
import { AppError } from "./errors/app-error";
import { UsageLimitError } from "./errors/usage-limit-error";
import { ZodError } from "zod";

export const app: Application = express();

// Security middlewares
app.use(helmet());

const corsOrigin =
  env.CORS_ORIGIN === "*"
    ? "*"
    : env.CORS_ORIGIN.split(",").map((o) => o.trim());

app.use(
  cors({
    origin: corsOrigin,
    methods: ["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
    allowedHeaders: ["Content-Type", "Authorization"],
  })
);

// Structured request logging (suppressing health checks to avoid log pollution)
app.use((req: Request, res: Response, next: NextFunction) => {
  const start = Date.now();
  res.on("finish", () => {
    const duration = Date.now() - start;
    if (req.path !== "/api/health" && process.env.NODE_ENV !== "test") {
      console.log(
        `[${new Date().toISOString()}] ${req.method} ${req.originalUrl || req.path} -> ${res.statusCode} (${duration}ms)`
      );
    }
  });
  next();
});

// Body parsing
app.use(
  express.json({
    limit: "10mb",
    verify: (req: any, _res: any, buf: Buffer) => {
      req.rawBody = buf;
    },
  })
);
app.use(express.urlencoded({ extended: true, limit: "10mb" }));

// Root welcome route
app.get("/", (_req: Request, res: Response) => {
  res.send(`
    <!DOCTYPE html>
    <html>
    <head>
      <meta name="viewport" content="width=device-width, initial-scale=1.0">
      <title>Vertex Docs Mobile App Download</title>
      <style>
        body { font-family: system-ui, sans-serif; background: #0f172a; color: #f8fafc; text-align: center; padding: 40px 20px; }
        .card { background: #1e293b; max-width: 480px; margin: 0 auto; padding: 32px; border-radius: 16px; box-shadow: 0 10px 25px rgba(0,0,0,0.5); }
        h1 { color: #818cf8; font-size: 24px; margin-bottom: 8px; }
        p { color: #94a3b8; font-size: 15px; margin-bottom: 24px; line-height: 1.5; }
        .btn { display: inline-block; background: #6366f1; color: white; text-decoration: none; font-weight: bold; padding: 14px 28px; border-radius: 10px; font-size: 16px; transition: background 0.2s; }
        .btn:hover { background: #4f46e5; }
        .badge { display: inline-block; background: #334155; color: #38bdf8; padding: 4px 12px; border-radius: 20px; font-size: 13px; margin-bottom: 20px; }
      </style>
    </head>
    <body>
      <div class="card">
        <h1>Vertex Docs Mobile</h1>
        <div class="badge">Version 1.0.0 (Release Build)</div>
        <p>Download the latest Vertex Docs APK with Razorpay integration and cloud vault storage directly to your phone.</p>
        <a href="/apk" class="btn">📥 Download APK (63.4 MB)</a>
      </div>
    </body>
    </html>
  `);
});

// Direct APK download route
app.get(["/apk", "/download", "/vertex-docs.apk"], (_req: Request, res: Response) => {
  const apkPath = "D:\\intern\\Intern app\\vertex-docs-release.apk";
  res.download(apkPath, "vertex-docs-release.apk");
});

// API Routes
app.use("/api/health", healthRouter);
app.use("/api/auth", authRouter);
app.use("/api/documents", documentRouter);
app.use("/api/pdf", pdfRouter);
app.use("/api/storage", storageRouter);
app.use("/api/subscription", subscriptionRouter);
app.use("/api/payments", paymentRouter);
app.use("/api/ai", aiRouter);
app.use("/api/profile", profileRouter);
app.use("/api/teams", teamRouter);
app.use("/api/signatures", signatureRouter);
app.use("/api/signature-requests", signatureRequestRouter);
app.use("/api/workflows", workflowRouter);
app.use("/api/assistant", assistantRouter);
app.use("/api/ocr", ocrRouter);

// 404 handler
app.use((_req: Request, res: Response) => {
  res.status(404).json({
    error: "NotFound",
    message: "The requested route does not exist",
  });
});

// Centralized error handler
app.use((err: Error, _req: Request, res: Response, _next: NextFunction) => {
  if (err instanceof UsageLimitError) {
    res.status(429).json({
      error: err.errorType,
      code: err.code,
      message: err.message,
      limitType: err.limitType,
      used: err.used,
      limit: err.limit,
      resetAt: err.resetAt,
      upgradeAvailable: err.upgradeAvailable,
    });
    return;
  }

  if (err instanceof AppError) {
    res.status(err.statusCode).json({
      error: err.errorType,
      message: err.message,
    });
    return;
  }

  if (err instanceof ZodError) {
    res.status(400).json({
      error: "BadRequest",
      message:
        err.issues.map((i) => `${i.path.join(".")}: ${i.message}`).join(", ") ||
        "Validation failed",
      errors: err.issues.map((i) => ({
        field: i.path.join("."),
        message: i.message,
      })),
    });
    return;
  }

  if (err instanceof multer.MulterError) {
    if (err.code === "LIMIT_FILE_SIZE") {
      res.status(400).json({
        error: "BadRequest",
        message: "File size exceeds the 25MB limit",
      });
      return;
    }
    if (err.code === "LIMIT_FILE_COUNT") {
      res.status(400).json({
        error: "BadRequest",
        message: "Maximum 20 files allowed per merge request",
      });
      return;
    }
    res.status(400).json({
      error: "BadRequest",
      message: err.message || "File upload error",
    });
    return;
  }

  console.error("Unhandled Error:", err);
  res.status(500).json({
    error: "InternalServerError",
    message: process.env.NODE_ENV === "development" ? err.message : "An unexpected error occurred",
  });
});
