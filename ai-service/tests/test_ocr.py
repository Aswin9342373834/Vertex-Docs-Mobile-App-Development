import base64
import pymupdf
import pytest
from fastapi import HTTPException

from app.services.ocr import process_ocr_document


def _make_pdf(text: str = "") -> bytes:
    doc = pymupdf.open()
    page = doc.new_page()
    if text:
        page.insert_text((72, 72), text)
    data = doc.tobytes()
    doc.close()
    return data


def test_ocr_extracts_digital_pdf_text():
    pdf_bytes = _make_pdf("Vertex Docs Real OCR Integration Test Payload")
    res = process_ocr_document(
        document_id="doc-1",
        file_base64=base64.b64encode(pdf_bytes).decode("ascii"),
        force_ocr=False,
        language="eng",
    )
    assert res.document_id == "doc-1"
    assert res.page_count == 1
    assert "Vertex Docs Real OCR Integration Test Payload" in res.text
    assert res.chunks[0].is_ocr is False


def test_ocr_rejects_invalid_base64():
    with pytest.raises(HTTPException) as exc:
        process_ocr_document(
            document_id="doc-bad-b64",
            file_base64="!!!not-valid-base64!!!",
        )
    assert exc.value.status_code == 400
    assert "Invalid base64" in exc.value.detail


def test_ocr_rejects_unsupported_format():
    raw = b"plain text not a pdf or image"
    with pytest.raises(HTTPException) as exc:
        process_ocr_document(
            document_id="doc-txt",
            file_base64=base64.b64encode(raw).decode("ascii"),
        )
    assert exc.value.status_code == 400
    assert "Unsupported document format" in exc.value.detail


def test_ocr_rejects_oversized_payload():
    oversized_b64 = "A" * ((25 * 1024 * 1024 * 4) // 3 + 16)
    with pytest.raises(HTTPException) as exc:
        process_ocr_document(
            document_id="doc-big",
            file_base64=oversized_b64,
        )
    assert exc.value.status_code == 413


def test_ocr_processes_png_with_runner():
    png_header = b"\x89PNG\r\n\x1a\n" + b"\x00" * 16
    res = process_ocr_document(
        document_id="doc-png",
        file_base64=base64.b64encode(png_header).decode("ascii"),
        language="eng+tam",
        ocr_runner=lambda img, lang: f"Extracted ({lang})",
    )
    assert res.page_count == 1
    assert res.text == "Extracted (eng+tam)"
    assert res.chunks[0].is_ocr is True


def test_ocr_processes_jpeg_with_runner():
    jpeg_header = b"\xff\xd8\xff\xe0" + b"\x00" * 16
    res = process_ocr_document(
        document_id="doc-jpeg",
        file_base64=base64.b64encode(jpeg_header).decode("ascii"),
        language="eng+tam",
        ocr_runner=lambda img, lang: f"JPEG OCR ({lang})",
    )
    assert res.page_count == 1
    assert res.text == "JPEG OCR (eng+tam)"
    assert res.chunks[0].is_ocr is True
