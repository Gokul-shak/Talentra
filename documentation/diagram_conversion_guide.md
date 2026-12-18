# Talentra — Diagram Conversion Guide (Mermaid `.mmd` to PDF)

This guide explains how to convert all Talentra Mermaid Entity Relationship Diagrams (`.mmd`) into individual high-resolution vector PDFs and assemble the combined `Talentra_Complete_Database_Diagrams.pdf` compendium.

---

## 1. Prerequisites & Dependency Installation

The conversion pipeline uses Python 3.10+ with **Playwright (Chromium)** + **Mermaid.js**, **PyMuPDF (`fitz`)**, and **ReportLab** to render crisp, white-background vector PDFs sized dynamically to each diagram's natural bounding box (preventing cropped connectors or unreadable shrunk text).

Install the required Python packages once:

```powershell
pip install pymupdf reportlab playwright
python -m playwright install chromium
```

> **Optional Alternative Engine (`@mermaid-js/mermaid-cli`):**
> If you have Node.js installed and prefer Mermaid CLI (`mmdc`), install it globally with `npm install -g @mermaid-js/mermaid-cli` and pass `-Engine mmdc` to the PowerShell helper.

---

## 2. Running the Conversion

### Option A: One-Command PowerShell Helper (Recommended in VS Code)

From the repository root:

```powershell
.\scripts\convert_diagrams.ps1
```

Optional flags:
- `-SkipCombined` — Generate only the individual module/system PDFs without rebuilding the combined compendium.
- `-Engine mmdc` — Use `mmdc` instead of the default Playwright Chromium vector renderer.

### Option B: Direct Python Execution

```powershell
python scripts/convert_mermaid_to_pdf.py
```

---

## 3. Output Locations

Running the script automatically creates `diagrams/pdf/` and generates:

```text
diagrams/pdf/
├── complete_erd.pdf                         # From diagrams/talentra_complete_erd.mmd
├── cross_module_erd.pdf                     # From diagrams/cross_module_erd.mmd
├── Talentra_Complete_Database_Diagrams.pdf  # Combined presentation PDF (Cover + TOC + all diagrams)
└── modules/
    ├── master_data.pdf                      # From diagrams/module_erds/01_master_data.mmd
    ├── administration.pdf                   # From diagrams/module_erds/02_administration.mmd
    ├── organisation.pdf                     # From diagrams/module_erds/03_organisation.mmd
    ├── profile.pdf                          # From diagrams/module_erds/04_profile.mmd
    ├── jobs_applications.pdf                # From diagrams/module_erds/05_jobs_applications.mmd
    ├── gig_marketplace.pdf                  # From diagrams/module_erds/06_gig_marketplace.mmd
    ├── licences.pdf                         # From diagrams/module_erds/07_licences.mmd
    ├── sourcing.pdf                         # From diagrams/module_erds/08_sourcing.mmd
    ├── subscriptions.pdf                    # From diagrams/module_erds/09_subscriptions.mmd
    ├── notifications.pdf                    # From diagrams/module_erds/10_notifications.mmd
    └── analytics.pdf                        # From diagrams/module_erds/11_analytics.mmd
```

---

## 4. Regenerating PDFs After Editing or Adding Mermaid Files

1. Edit any `.mmd` file inside `diagrams/` (or add a new `.mmd` file under `diagrams/module_erds/` or any subfolder).
2. Re-run `.\scripts\convert_diagrams.ps1`.
3. The script recursively discovers all `.mmd` files, never modifies `.mmd` sources, refreshes all corresponding PDFs, and rebuilds `Talentra_Complete_Database_Diagrams.pdf` with updated page numbers and clickable Table of Contents links.

---

## 5. How the Combined PDF Is Built

`scripts/convert_mermaid_to_pdf.py` automatically compiles `diagrams/pdf/Talentra_Complete_Database_Diagrams.pdf` with:
1. **Cover Page** — *Talentra Database Architecture*.
2. **Clickable Table of Contents** — Lists every diagram, scope, full-scale page dimensions, and exact page number.
3. **Complete System ER Diagram** — Inserted at full readable vector scale.
4. **Cross-Module Relationship Diagram** — Inserted on its own dedicated page.
5. **All Module ER Diagrams** — Each module begins on its own dedicated page with PDF outline bookmarks.
