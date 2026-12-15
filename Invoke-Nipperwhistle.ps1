<#
.SYNOPSIS
    PowerShell wrapper for the Nipper v2 CLI.

.DESCRIPTION
    Accepts an input file or directory and an output report path, then runs
    Nipper with the report settings from a JSON config file.

.EXAMPLE
    .\Invoke-Nipper.ps1
    Prompts for the input and output paths.

.EXAMPLE
    .\Invoke-Nipper.ps1 -InputPath "C:\configs\asa.txt" -OutputPath "C:\reports\asa.html"
#>
[CmdletBinding()]
param(
    [string]$InputPath,
    [string]$OutputPath,
    [string]$ConfigPath = (Join-Path $PSScriptRoot 'nipper-config.json')
)

function Get-NipperConfig {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        throw "Config file not found: $Path"
    }
    return Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json
}

function Read-InputPath {
    while ($true) {
        $p = (Read-Host 'Enter path to a device configuration file or directory').Trim('"')
        if (Test-Path -LiteralPath $p) {
            return (Resolve-Path -LiteralPath $p).Path
        }
        Write-Warning "Path not found: $p"
    }
}

function Read-OutputPath {
    param([string]$Default)
    $p = (Read-Host "Enter output report path (default: $Default)").Trim('"')
    if ([string]::IsNullOrWhiteSpace($p)) { $p = $Default }
    if ([System.IO.Path]::GetExtension($p) -eq '') { $p += '.html' }
    $dir = Split-Path -Path $p -Parent
    if ($dir -and -not (Test-Path -LiteralPath $dir)) {
        throw "Output directory does not exist: $dir"
    }
    return $p
}

# Turns config "reports" entries into --<name>=on|off flags.
function Get-ReportArguments {
    param($Config)
    $result = @()
    if ($Config.reports) {
        foreach ($report in $Config.reports.PSObject.Properties) {
            $state = if ($report.Value) { 'on' } else { 'off' }
            $result += "--$($report.Name)=$state"
        }
    }
    return $result
}

# Passes through any extra raw Nipper flags listed in the config.
# Add new input types or options here as they are needed.
function Get-ExtraArguments {
    param($Config)
    if ($Config.extraArguments) { return @($Config.extraArguments) }
    return @()
}

# ---- Main ----

$config = Get-NipperConfig -Path $ConfigPath

$nipper = if ($config.nipperPath) { $config.nipperPath } else { 'nipper' }
if (-not (Get-Command -Name $nipper -ErrorAction SilentlyContinue)) {
    throw "Nipper executable not found: $nipper (set nipperPath in the config file)"
}

if (-not $InputPath) {
    $InputPath = Read-InputPath
} elseif (-not (Test-Path -LiteralPath $InputPath)) {
    throw "Input not found: $InputPath"
}
$InputPath = (Resolve-Path -LiteralPath $InputPath).Path

if (-not $OutputPath) {
    $default = Join-Path (Get-Location) ("nipper-audit-{0}.html" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
    $OutputPath = Read-OutputPath -Default $default
}

$nipperArgs = @("--input=$InputPath") +
              (Get-ReportArguments -Config $config) +
              (Get-ExtraArguments -Config $config) +
              @("--output=$OutputPath")

Write-Host "Running: $nipper $($nipperArgs -join ' ')" -ForegroundColor Cyan

& $nipper @nipperArgs

if ($LASTEXITCODE -ne 0) {
    throw "Nipper exited with code $LASTEXITCODE"
}

Write-Host "Report written to: $OutputPath" -ForegroundColor Green
