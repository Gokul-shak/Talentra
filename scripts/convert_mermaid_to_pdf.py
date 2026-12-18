#!/usr/bin/env python3
"""
Talentra — Mermaid (.mmd) to High-Resolution Vector PDF Converter & Assembler

Features:
- Recursively discovers all .mmd files inside diagrams/ without modifying sources.
- Renders each Mermaid diagram via headless Chromium (Playwright + Mermaid.js)
  or optional Mermaid CLI (mmdc) with white background and crisp vector SVG->PDF output.
- Dynamically sizes each PDF page to the exact diagram bounding box (with clean
  margins and header) so large ERDs never crop or shrink to unreadable sizes.
- Organizes outputs into diagrams/pdf/ (complete_erd.pdf, cross_module_erd.pdf,
  and diagrams/pdf/modules/<module>.pdf).
- Builds diagrams/pdf/Talentra_Complete_Database_Diagrams.pdf with a Cover Page,
  clickable Table of Contents with page numbers, and all diagrams in order.
- Validates every generated PDF (non-empty, dimensions, orientation, syntax check).
"""

from __future__ import annotations

import argparse
import datetime as dt
import html
import json
import re
import shutil
import subprocess
import sys
import urllib.request
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, List, Optional, Tuple

import pymupdf
from reportlab.lib import colors
from reportlab.lib.pagesizes import A4, landscape
from reportlab.lib.units import mm
from reportlab.pdfgen import canvas


MERMAID_CDN_URL = "https://cdn.jsdelivr.net/npm/mermaid@11/dist/mermaid.min.js"
MAX_PDF_DIM_PX = 13500.0  # Stay safely below PDF 200-inch (14400pt) viewer ceiling


@dataclass
class DiagramItem:
    source_path: Path
    output_path: Path
    title: str
    category: str  # "complete", "cross_module", "module", "other"
    sort_key: Tuple[int, str]


@dataclass
class ConversionResult:
    item: DiagramItem
    success: bool
    page_width_pt: float = 0.0
    page_height_pt: float = 0.0
    orientation: str = ""
    file_size_bytes: int = 0
    error: str = ""
    warnings: List[str] = None

    def __post_init__(self) -> None:
        if self.warnings is None:
            self.warnings = []


def ensure_mermaid_js(vendor_dir: Path) -> Path:
    """Return local cached mermaid.min.js, downloading once if missing."""
    vendor_dir.mkdir(parents=True, exist_ok=True)
    js_path = vendor_dir / "mermaid.min.js"
    if js_path.exists() and js_path.stat().st_size > 100_000:
        return js_path
    print(f"[INFO] Downloading Mermaid.js bundle to {js_path} ...")
    req = urllib.request.Request(
        MERMAID_CDN_URL,
        headers={"User-Agent": "Talentra-Diagram-Builder/1.0"},
    )
    with urllib.request.urlopen(req, timeout=60) as resp:
        data = resp.read()
    if len(data) < 100_000:
        raise RuntimeError("Downloaded mermaid.min.js appears incomplete.")
    js_path.write_bytes(data)
    return js_path


def normalize_module_output_name(stem: str) -> str:
    """Map '01_master_data' -> 'master_data', keeping custom names intact."""
    return re.sub(r"^\d+_", "", stem)


def format_title(stem: str, category: str) -> str:
    if category == "complete":
        return "Complete System ER Diagram (All 11 Modules)"
    if category == "cross_module":
        return "Cross-Module Relationships & Boundaries"
    clean = normalize_module_output_name(stem).replace("_", " ").title()
    if clean.lower() == "jobs applications":
        clean = "Jobs & Applications"
    elif clean.lower() == "subscriptions":
        clean = "Subscriptions, Wallet, Payments & Downloads"
    elif clean.lower() == "notifications":
        clean = "Notifications, Preferences & Community"
    elif clean.lower() == "licences":
        clean = "Licences, Seats, Devices & Sessions"
    elif clean.lower() == "sourcing":
        clean = "Sourcing & Consultant Requests"
    elif clean.lower() == "organisation":
        clean = "Organisation & Account"
    return f"Module ER Diagram: {clean}"


def discover_diagrams(diagrams_dir: Path, pdf_root: Path) -> List[DiagramItem]:
    """Recursively discover all .mmd files inside diagrams_dir."""
    mmd_files = sorted(diagrams_dir.rglob("*.mmd"))
    items: List[DiagramItem] = []

    for src in mmd_files:
        rel = src.relative_to(diagrams_dir)
        parts = rel.parts
        stem = src.stem

        if rel.as_posix() == "talentra_complete_erd.mmd":
            out = pdf_root / "complete_erd.pdf"
            items.append(DiagramItem(src, out, format_title(stem, "complete"), "complete", (0, stem)))
        elif rel.as_posix() == "cross_module_erd.mmd":
            out = pdf_root / "cross_module_erd.pdf"
            items.append(DiagramItem(src, out, format_title(stem, "cross_module"), "cross_module", (1, stem)))
        elif len(parts) >= 2 and parts[0] == "module_erds":
            mod_name = normalize_module_output_name(stem)
            out = pdf_root / "modules" / f"{mod_name}.pdf"
            # Preserve numeric prefix order if present, else sort alphabetically after numbered ones
            m_num = re.match(r"^(\d+)_", stem)
            order = int(m_num.group(1)) if m_num else 999
            items.append(DiagramItem(src, out, format_title(stem, "module"), "module", (2 + order, stem)))
        else:
            # Any future custom subdirectories preserve relative structure
            out = pdf_root / rel.with_suffix(".pdf")
            items.append(DiagramItem(src, out, format_title(stem, "other"), "other", (500, rel.as_posix())))

    items.sort(key=lambda x: x.sort_key)
    return items


def build_html_harness(mmd_code: str, title: str, mermaid_js_uri: str) -> str:
    escaped_code = html.escape(mmd_code)
    escaped_title = html.escape(title)
    return f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8" />
<title>{escaped_title}</title>
<style>
  @page {{
    margin: 0;
  }}
  * {{
    box-sizing: border-box;
  }}
  html, body {{
    margin: 0;
    padding: 0;
    background: #ffffff;
    font-family: "Segoe UI", Arial, Helvetica, sans-serif;
    color: #111827;
  }}
  #wrapper {{
    display: inline-block;
    padding: 28px 32px 32px 32px;
    background: #ffffff;
  }}
  #diagram-header {{
    margin: 0 0 14px 0;
    padding-bottom: 8px;
    border-bottom: 2px solid #e5e7eb;
    font-size: 18px;
    font-weight: 700;
    color: #0f172a;
    white-space: nowrap;
  }}
  #diagram-subtitle {{
    font-size: 12px;
    font-weight: 400;
    color: #475569;
    margin-left: 10px;
  }}
  .mermaid svg {{
    max-width: none !important;
    height: auto !important;
    background: #ffffff !important;
  }}
  #render-error {{
    color: #b91c1c;
    font-family: monospace;
    white-space: pre-wrap;
    display: none;
  }}
</style>
<script src="{mermaid_js_uri}"></script>
</head>
<body>
  <div id="wrapper">
    <div id="diagram-header">
      Talentra — {escaped_title}
      <span id="diagram-subtitle">PostgreSQL 19 Architecture</span>
    </div>
    <pre class="mermaid" id="mermaid-target">{escaped_code}</pre>
    <div id="render-error"></div>
  </div>
  <script>
    window.__renderDone = false;
    window.__renderError = null;
    (async () => {{
      try {{
        mermaid.initialize({{
          startOnLoad: false,
          theme: "default",
          securityLevel: "loose",
          maxTextSize: 500000,
          er: {{
            useMaxWidth: false,
            layoutDirection: "TB",
            minEntityWidth: 110,
            minEntityHeight: 65,
            entityPadding: 14,
            fontSize: 13
          }},
          flowchart: {{
            useMaxWidth: false,
            htmlLabels: true,
            curve: "basis",
            nodeSpacing: 45,
            rankSpacing: 65
          }},
          themeVariables: {{
            background: "#ffffff",
            primaryColor: "#f8fafc",
            primaryBorderColor: "#334155",
            primaryTextColor: "#0f172a",
            lineColor: "#334155",
            secondaryColor: "#eff6ff",
            tertiaryColor: "#f1f5f9"
          }}
        }});
        await mermaid.run({{ querySelector: "#mermaid-target" }});
        const svg = document.querySelector("#mermaid-target svg");
        if (!svg) {{
          throw new Error("Mermaid did not produce an SVG element.");
        }}
        window.__renderDone = true;
      }} catch (err) {{
        window.__renderError = String(err && err.stack ? err.stack : err);
        const errDiv = document.getElementById("render-error");
        errDiv.style.display = "block";
        errDiv.textContent = window.__renderError;
        window.__renderDone = true;
      }}
    }})();
  </script>
</body>
</html>
"""


def render_with_playwright(
    items: List[DiagramItem],
    mermaid_js_path: Path,
    scratch_dir: Path,
) -> List[ConversionResult]:
    from playwright.sync_api import sync_playwright

    results: List[ConversionResult] = []
    scratch_dir.mkdir(parents=True, exist_ok=True)
    mermaid_js_uri = mermaid_js_path.resolve().as_uri()

    with sync_playwright() as p:
        browser = p.chromium.launch(
            headless=True,
            args=["--no-sandbox", "--disable-gpu", "--disable-dev-shm-usage"],
        )
        context = browser.new_context(viewport={"width": 1920, "height": 1080}, device_scale_factor=2)

        for idx, item in enumerate(items, start=1):
            print(f"[{idx}/{len(items)}] Rendering {item.source_path.name} ...", flush=True)
            warnings: List[str] = []
            try:
                mmd_text = item.source_path.read_text(encoding="utf-8")
                if not mmd_text.strip():
                    raise ValueError("Source Mermaid file is empty.")

                html_file = scratch_dir / f"{item.source_path.stem}.html"
                html_file.write_text(
                    build_html_harness(mmd_text, item.title, mermaid_js_uri),
                    encoding="utf-8",
                )

                page = context.new_page()
                page.goto(html_file.resolve().as_uri(), wait_until="load")
                page.wait_for_function("window.__renderDone === true", timeout=60_000)

                render_err = page.evaluate("window.__renderError")
                if render_err:
                    page.close()
                    raise RuntimeError(f"Mermaid syntax/render error: {render_err}")

                # Check for Mermaid's inline error SVG text
                body_text = page.inner_text("#wrapper")
                if "Syntax error in text" in body_text or "Parse error" in body_text:
                    page.close()
                    raise RuntimeError(f"Mermaid parse error detected in output: {body_text[:200]}")

                dims = page.evaluate(
                    """() => {
                        const wrapper = document.getElementById("wrapper");
                        const svg = document.querySelector("#mermaid-target svg");
                        const wRect = wrapper.getBoundingClientRect();
                        const sRect = svg.getBoundingClientRect();
                        return {
                            wrapperW: Math.ceil(wRect.width),
                            wrapperH: Math.ceil(wRect.height),
                            svgW: Math.ceil(sRect.width),
                            svgH: Math.ceil(sRect.height)
                        };
                    }"""
                )

                w_px = max(float(dims["wrapperW"]), float(dims["svgW"]) + 64.0)
                h_px = max(float(dims["wrapperH"]), float(dims["svgH"]) + 64.0)

                # Enforce minimum readable page floor (A4 landscape width ~1122px)
                # while expanding freely up to MAX_PDF_DIM_PX to avoid shrinking large diagrams.
                scale = 1.0
                if max(w_px, h_px) > MAX_PDF_DIM_PX:
                    scale = MAX_PDF_DIM_PX / max(w_px, h_px)
                    warnings.append(
                        f"Diagram dimensions ({w_px:.0f}x{h_px:.0f}px) exceeded {MAX_PDF_DIM_PX:.0f}px ceiling; scaled vector output by {scale:.3f}x."
                    )

                pdf_w_px = max(1122.0, w_px * scale)
                pdf_h_px = max(794.0, h_px * scale)

                # Convert CSS pixels (96 dpi) to inches for Chromium page.pdf
                w_in = pdf_w_px / 96.0
                h_in = pdf_h_px / 96.0

                item.output_path.parent.mkdir(parents=True, exist_ok=True)
                page.pdf(
                    path=str(item.output_path),
                    width=f"{w_in:.2f}in",
                    height=f"{h_in:.2f}in",
                    scale=scale,
                    print_background=True,
                    margin={"top": "0in", "right": "0in", "bottom": "0in", "left": "0in"},
                )
                page.close()

                res = validate_single_pdf(item, warnings)
                results.append(res)
            except Exception as exc:
                results.append(
                    ConversionResult(
                        item=item,
                        success=False,
                        error=str(exc),
                        warnings=warnings,
                    )
                )

        browser.close()

    return results


def render_with_mmdc(items: List[DiagramItem], scratch_dir: Path) -> List[ConversionResult]:
    mmdc = shutil.which("mmdc")
    if not mmdc:
        raise RuntimeError("Mermaid CLI (mmdc) not found on PATH.")
    results: List[ConversionResult] = []
    cfg_path = scratch_dir / "puppeteer_config.json"
    cfg_path.parent.mkdir(parents=True, exist_ok=True)
    cfg_path.write_text(json.dumps({"args": ["--no-sandbox"]}), encoding="utf-8")

    for item in items:
        try:
            item.output_path.parent.mkdir(parents=True, exist_ok=True)
            cmd = [
                mmdc,
                "-i", str(item.source_path),
                "-o", str(item.output_path),
                "-b", "white",
                "-f",
                "-p", str(cfg_path),
            ]
            proc = subprocess.run(cmd, capture_output=True, text=True, timeout=120)
            if proc.returncode != 0:
                raise RuntimeError(proc.stderr.strip() or proc.stdout.strip() or "mmdc failed")
            results.append(validate_single_pdf(item, []))
        except Exception as exc:
            results.append(ConversionResult(item=item, success=False, error=str(exc)))
    return results


def validate_single_pdf(item: DiagramItem, warnings: List[str]) -> ConversionResult:
    if not item.output_path.exists():
        return ConversionResult(item=item, success=False, error="Output PDF was not created.")
    size = item.output_path.stat().st_size
    if size < 1000:
        return ConversionResult(item=item, success=False, error=f"Generated PDF is unexpectedly small ({size} bytes).")

    doc = pymupdf.open(str(item.output_path))
    try:
        if doc.page_count == 0:
            return ConversionResult(item=item, success=False, error="Generated PDF has 0 pages.")
        page = doc[0]
        rect = page.rect
        w_pt, h_pt = float(rect.width), float(rect.height)
        orientation = "Landscape" if w_pt >= h_pt else "Portrait"

        # Check non-empty rendered content by inspecting drawing/text presence
        text_content = page.get_text("text")
        drawings_count = len(page.get_drawings())
        if len(text_content.strip()) == 0 and drawings_count == 0:
            warnings.append("PDF page contains no extracted text or vector drawings.")

        if w_pt / h_pt > 6.0 or h_pt / w_pt > 6.0:
            warnings.append(
                f"Extreme aspect ratio ({w_pt:.0f}x{h_pt:.0f} pt); manual layout splitting or subgraphs may improve readability."
            )
    finally:
        doc.close()

    return ConversionResult(
        item=item,
        success=True,
        page_width_pt=w_pt,
        page_height_pt=h_pt,
        orientation=orientation,
        file_size_bytes=size,
        warnings=warnings,
    )


def create_cover_and_toc_pdf(
    cover_toc_path: Path,
    toc_entries: List[Tuple[int, str, str, int, float, float]],
    generated_at: str,
) -> int:
    """
    Create Cover Page + Table of Contents PDF using ReportLab (Landscape A4).
    toc_entries: [(index, title, category, start_page_1based, width_pt, height_pt), ...]
    Returns number of pages in cover+toc document.
    """
    page_w, page_h = landscape(A4)
    c = canvas.Canvas(str(cover_toc_path), pagesize=(page_w, page_h))

    # --- Page 1: Cover Page ---
    c.setFillColor(colors.white)
    c.rect(0, 0, page_w, page_h, stroke=0, fill=1)

    # Top accent bar
    c.setFillColor(colors.HexColor("#0F172A"))
    c.rect(0, page_h - 24 * mm, page_w, 24 * mm, stroke=0, fill=1)
    c.setFillColor(colors.HexColor("#2563EB"))
    c.rect(0, page_h - 26 * mm, page_w, 2 * mm, stroke=0, fill=1)

    c.setFillColor(colors.white)
    c.setFont("Helvetica-Bold", 12)
    c.drawString(22 * mm, page_h - 15 * mm, "TALENTRA  |  POSTGRESQL 19 DATABASE ARCHITECTURE")

    # Main cover title
    c.setFillColor(colors.HexColor("#0F172A"))
    c.setFont("Helvetica-Bold", 32)
    c.drawString(22 * mm, page_h - 68 * mm, "Talentra Database Architecture")

    c.setFillColor(colors.HexColor("#1E40AF"))
    c.setFont("Helvetica", 18)
    c.drawString(22 * mm, page_h - 80 * mm, "Complete Entity-Relationship & Cross-Module Diagram Compendium")

    # Summary box
    c.setFillColor(colors.HexColor("#F8FAFC"))
    c.setStrokeColor(colors.HexColor("#CBD5E1"))
    c.setLineWidth(1)
    c.roundRect(22 * mm, 42 * mm, page_w - 44 * mm, 64 * mm, 6, stroke=1, fill=1)

    c.setFillColor(colors.HexColor("#0F172A"))
    c.setFont("Helvetica-Bold", 12)
    c.drawString(30 * mm, 96 * mm, "Architecture Overview")

    bullets = [
        "Database Engine: PostgreSQL 19 (database: talentra, UTF-8, UTC timestamps)",
        "Bounded Modularity: 11 schemas (master_data, administration, organisation, profile, jobs_applications,",
        "    gig_marketplace, licences, sourcing, subscriptions, notifications, analytics)",
        "Scale: 118 relational & analytical star-schema tables, 332 foreign keys, 3 materialized views",
        f"Diagrams Included: {len(toc_entries)} vector ER & boundary diagrams (full-scale pages, zero cropping)",
        f"Generated: {generated_at}",
    ]
    c.setFont("Helvetica", 10.5)
    c.setFillColor(colors.HexColor("#334155"))
    y = 86 * mm
    for line in bullets:
        c.drawString(30 * mm, y, line)
        y -= 7.5 * mm

    c.setFillColor(colors.HexColor("#64748B"))
    c.setFont("Helvetica", 9)
    c.drawString(22 * mm, 16 * mm, "Talentra Database Design Hackathon Deliverable — Logical & Physical ERD Documentation")
    c.showPage()

    # --- Page 2+: Table of Contents ---
    rows_per_page = 16
    total_toc_pages = max(1, (len(toc_entries) + rows_per_page - 1) // rows_per_page)

    for toc_page_idx in range(total_toc_pages):
        c.setFillColor(colors.white)
        c.rect(0, 0, page_w, page_h, stroke=0, fill=1)

        c.setFillColor(colors.HexColor("#0F172A"))
        c.setFont("Helvetica-Bold", 20)
        c.drawString(22 * mm, page_h - 22 * mm, "Table of Contents")
        c.setStrokeColor(colors.HexColor("#2563EB"))
        c.setLineWidth(1.5)
        c.line(22 * mm, page_h - 26 * mm, page_w - 22 * mm, page_h - 26 * mm)

        # Column headers
        y_hdr = page_h - 36 * mm
        c.setFillColor(colors.HexColor("#F1F5F9"))
        c.rect(22 * mm, y_hdr - 3 * mm, page_w - 44 * mm, 9 * mm, stroke=0, fill=1)
        c.setFillColor(colors.HexColor("#0F172A"))
        c.setFont("Helvetica-Bold", 10)
        c.drawString(25 * mm, y_hdr, "#")
        c.drawString(36 * mm, y_hdr, "Diagram Title")
        c.drawString(168 * mm, y_hdr, "Scope")
        c.drawString(205 * mm, y_hdr, "Page Size (in)")
        c.drawRightString(page_w - 25 * mm, y_hdr, "Page")

        chunk = toc_entries[toc_page_idx * rows_per_page : (toc_page_idx + 1) * rows_per_page]
        y_row = y_hdr - 10 * mm
        c.setFont("Helvetica", 10)
        for idx, title, category, pg_num, w_pt, h_pt in chunk:
            c.setFillColor(colors.HexColor("#1E293B"))
            c.drawString(25 * mm, y_row, f"{idx:02d}")
            c.drawString(36 * mm, y_row, title[:72])
            c.setFillColor(colors.HexColor("#475569"))
            c.drawString(168 * mm, y_row, category.replace("_", " ").title())
            c.drawString(205 * mm, y_row, f"{w_pt/72.0:.1f} x {h_pt/72.0:.1f}")
            c.setFillColor(colors.HexColor("#1D4ED8"))
            c.setFont("Helvetica-Bold", 10)
            c.drawRightString(page_w - 25 * mm, y_row, str(pg_num))
            c.setFont("Helvetica", 10)
            c.setStrokeColor(colors.HexColor("#E2E8F0"))
            c.setLineWidth(0.5)
            c.line(22 * mm, y_row - 3 * mm, page_w - 22 * mm, y_row - 3 * mm)
            y_row -= 9.5 * mm

        c.setFillColor(colors.HexColor("#64748B"))
        c.setFont("Helvetica", 9)
        c.drawString(22 * mm, 14 * mm, "Note: Diagram pages use full-scale vector dimensions so all entity attributes and cardinalities remain legible.")
        c.showPage()

    c.save()
    return 1 + total_toc_pages


def build_combined_pdf(
    results: List[ConversionResult],
    combined_pdf_path: Path,
    scratch_dir: Path,
) -> Dict[str, object]:
    successful = [r for r in results if r.success]
    if not successful:
        raise RuntimeError("No valid diagram PDFs available to assemble combined PDF.")

    generated_at = dt.datetime.now().strftime("%Y-%m-%d %H:%M")

    # Calculate exact TOC page count first (pass 1)
    dummy_entries = [
        (i + 1, r.item.title, r.item.category, 3 + i, r.page_width_pt, r.page_height_pt)
        for i, r in enumerate(successful)
    ]
    cover_toc_path = scratch_dir / "_cover_toc.pdf"
    prefix_pages = create_cover_and_toc_pdf(cover_toc_path, dummy_entries, generated_at)

    # Pass 2: compute exact target page numbers accounting for multi-page diagrams
    toc_entries = []
    running_page = prefix_pages + 1
    for i, r in enumerate(successful):
        with pymupdf.open(str(r.item.output_path)) as d:
            p_count = d.page_count
        toc_entries.append((i + 1, r.item.title, r.item.category, running_page, r.page_width_pt, r.page_height_pt))
        running_page += p_count

    create_cover_and_toc_pdf(cover_toc_path, toc_entries, generated_at)

    combined = pymupdf.open()
    with pymupdf.open(str(cover_toc_path)) as front_doc:
        combined.insert_pdf(front_doc)

    # Insert each diagram PDF preserving native vector page size
    outline_toc = [
        [1, "Cover Page", 1],
        [1, "Table of Contents", 2],
    ]
    for (idx, title, _cat, target_page, _w, _h), res in zip(toc_entries, successful):
        with pymupdf.open(str(res.item.output_path)) as src_doc:
            combined.insert_pdf(src_doc)
        outline_toc.append([1, f"{idx:02d}. {title}", target_page])

    combined.set_toc(outline_toc)

    # Add clickable links from TOC rows to target pages
    page_w, page_h = landscape(A4)
    rows_per_page = 16
    y_start = page_h - 46 * mm
    for idx, _title, _cat, target_page, _w, _h in toc_entries:
        toc_idx = (idx - 1) // rows_per_page
        row_in_page = (idx - 1) % rows_per_page
        toc_page = combined[1 + toc_idx]
        y_top_rl = y_start - row_in_page * 9.5 * mm + 4 * mm
        y_bot_rl = y_top_rl - 8 * mm
        # PyMuPDF y=0 is top; ReportLab y=0 is bottom
        rect = pymupdf.Rect(22 * mm, page_h - y_top_rl, page_w - 22 * mm, page_h - y_bot_rl)
        toc_page.insert_link({
            "kind": pymupdf.LINK_GOTO,
            "from": rect,
            "page": target_page - 1,
            "to": pymupdf.Point(0, 0),
        })

    combined_pdf_path.parent.mkdir(parents=True, exist_ok=True)
    combined.save(str(combined_pdf_path), deflate=True, garbage=3)
    total_pages = combined.page_count
    combined.close()

    return {
        "path": str(combined_pdf_path),
        "pages": total_pages,
        "size_bytes": combined_pdf_path.stat().st_size,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Convert Talentra Mermaid (.mmd) ERDs into high-res PDFs.")
    parser.add_argument("--project-root", type=Path, default=Path(__file__).resolve().parent.parent)
    parser.add_argument("--engine", choices=["playwright", "mmdc"], default="playwright")
    parser.add_argument("--skip-combined", action="store_true")
    args = parser.parse_args()

    project_root: Path = args.project_root.resolve()
    diagrams_dir = project_root / "diagrams"
    pdf_root = diagrams_dir / "pdf"
    scratch_dir = project_root / "scripts" / ".build_tmp"

    if not diagrams_dir.exists():
        print(f"[ERROR] Diagrams directory not found: {diagrams_dir}", file=sys.stderr)
        return 1

    items = discover_diagrams(diagrams_dir, pdf_root)
    print(f"Discovered {len(items)} Mermaid (.mmd) file(s) under {diagrams_dir}", flush=True)
    if not items:
        print("[WARN] No .mmd files found. Nothing to convert.")
        return 0

    if args.engine == "playwright":
        mermaid_js_path = ensure_mermaid_js(project_root / "scripts" / "vendor")
        results = render_with_playwright(items, mermaid_js_path, scratch_dir)
    else:
        results = render_with_mmdc(items, scratch_dir)

    succeeded = [r for r in results if r.success]
    failed = [r for r in results if not r.success]

    print("\n=== Conversion & Validation Report ===")
    for r in results:
        rel_src = r.item.source_path.relative_to(project_root).as_posix()
        rel_out = r.item.output_path.relative_to(project_root).as_posix()
        if r.success:
            w_in = r.page_width_pt / 72.0
            h_in = r.page_height_pt / 72.0
            print(
                f"  [OK]   {rel_src} -> {rel_out} "
                f"({r.orientation}, {w_in:.1f}x{h_in:.1f} in, {r.file_size_bytes:,} bytes)"
            )
            for w in r.warnings:
                print(f"         [WARN] {w}")
        else:
            print(f"  [FAIL] {rel_src} -> {r.error}")

    combined_info = None
    if not args.skip_combined and succeeded:
        combined_path = pdf_root / "Talentra_Complete_Database_Diagrams.pdf"
        combined_info = build_combined_pdf(results, combined_path, scratch_dir)
        print(
            f"\n[OK] Combined PDF created: {combined_path.relative_to(project_root).as_posix()} "
            f"({combined_info['pages']} pages, {combined_info['size_bytes']:,} bytes)"
        )

    # Clean temporary HTML/cover scratch files
    if scratch_dir.exists():
        shutil.rmtree(scratch_dir, ignore_errors=True)

    print(f"\nSummary: {len(succeeded)}/{len(results)} diagrams converted successfully, {len(failed)} failed.")
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
