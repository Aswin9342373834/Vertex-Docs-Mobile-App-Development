import assert from "node:assert/strict";
import * as xlsx from "xlsx";
import { PDFDocument } from "pdf-lib";
import { PdfAdvancedService } from "../services/pdf-advanced.service";
import { AppError } from "../errors/app-error";

async function run() {
  // 1. Reject disguised/non-Excel payloads before xlsx.read()
  await assert.rejects(
    () => PdfAdvancedService.excelToPdf(Buffer.from("<script>alert(1)</script>")),
    (err: any) => err instanceof AppError && err.statusCode === 400
  );

  // 2. Reject empty and oversized (>25 MB) payloads
  await assert.rejects(
    () => PdfAdvancedService.excelToPdf(Buffer.alloc(0)),
    (err: any) => err instanceof AppError && err.statusCode === 400
  );
  await assert.rejects(
    () => PdfAdvancedService.excelToPdf(Buffer.alloc(25 * 1024 * 1024 + 1)),
    (err: any) => err instanceof AppError && err.statusCode === 413
  );

  // 3. Reject corrupted PK-prefixed payload without leaking SheetJS internal errors
  await assert.rejects(
    () => PdfAdvancedService.excelToPdf(Buffer.from([0x50, 0x4b, 0x03, 0x04, 0x00, 0xff])),
    (err: any) =>
      err instanceof AppError &&
      err.statusCode === 400 &&
      !err.message.toLowerCase().includes("typeerror") &&
      !err.message.toLowerCase().includes("stack")
  );

  // 4. Valid XLSX -> PDF conversion works
  const wb = xlsx.utils.book_new();
  const ws = xlsx.utils.aoa_to_sheet([
    ["Item", "Amount"],
    ["Audit", "100"],
  ]);
  xlsx.utils.book_append_sheet(wb, ws, "Summary");
  const validXlsx = xlsx.write(wb, { type: "buffer", bookType: "xlsx" }) as Buffer;

  const pdfRes = await PdfAdvancedService.excelToPdf(validXlsx);
  assert.equal(pdfRes.sheetCount, 1);
  assert.ok(pdfRes.pdfBuffer.subarray(0, 5).toString("utf8") === "%PDF-");

  // 5. Valid PDF -> XLSX & PDF -> PPTX (pptxgenjs) still work
  const pdfDoc = await PDFDocument.create();
  const page = pdfDoc.addPage([400, 400]);
  page.drawText("Name  Value\nAlpha  10");
  const pdfBuf = Buffer.from(await pdfDoc.save());

  const xlsxRes = await PdfAdvancedService.pdfToExcel(pdfBuf);
  assert.ok(xlsxRes.xlsxBuffer.length > 0);

  const pptxRes = await PdfAdvancedService.pdfToPowerpoint(pdfBuf);
  assert.ok(pptxRes.pptxBuffer.length > 0);

  console.log("ALL PHASE 9 DEPENDENCY SECURITY & COMPATIBILITY TESTS PASSED (5/5)");
}

run().catch((err) => {
  console.error("Phase 9 test failed:", err);
  process.exit(1);
});
