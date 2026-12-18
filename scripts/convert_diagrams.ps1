<#
.SYNOPSIS
    Converts all Talentra Mermaid (.mmd) diagrams into individual high-resolution
    PDFs and builds diagrams/pdf/Talentra_Complete_Database_Diagrams.pdf.

.EXAMPLE
    .\scripts\convert_diagrams.ps1
#>

[CmdletBinding()]
param(
    [ValidateSet("playwright", "mmdc")]
    [string]$Engine = "playwright",
    [switch]$SkipCombined
)

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectRoot = Split-Path -Parent $ScriptDir
$ConverterScript = Join-Path $ScriptDir "convert_mermaid_to_pdf.py"

if (-not (Get-Command python -ErrorAction SilentlyContinue)) {
    Write-Error "Python was not found on PATH. Install Python 3.10+ and retry."
}

$PythonArgs = @($ConverterScript, "--project-root", $ProjectRoot, "--engine", $Engine)
if ($SkipCombined) {
    $PythonArgs += "--skip-combined"
}

Write-Host "Running Talentra Mermaid-to-PDF conversion ($Engine)..." -ForegroundColor Cyan
& python @PythonArgs
if ($LASTEXITCODE -ne 0) {
    Write-Error "Diagram conversion finished with errors (exit code $LASTEXITCODE)."
}

Write-Host "Done. PDFs saved under diagrams/pdf/." -ForegroundColor Green
