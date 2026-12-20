#!/usr/bin/env pwsh
# internal-scan-clean.selftest.ps1 - fixture witness for the Internal-scan clean-up: the language skill's shipped text must hold no Internal-level finding, and the words list must stay off the public copy.
# Fixtures only: an invented client list (made-up names), the invented Acme Widgets profile (read, never changed), a stand-in key scanner that finds nothing, and fake trees under one
# random scratch folder removed in finally. The scan itself is the repo's own declassification-scan.ps1, run with -Level Internal. No real client list, profile or host is read.
# Prints PASS/FAIL per check and a closing 'N assertions, F failures'. Exit 1 on any failure. ASCII only. pwsh 7 only.
$ErrorActionPreference = 'Stop'
$script:Total = 0; $script:Fail = 0
function Check([bool]$Ok, [string]$Msg) {
    $script:Total++
    if ($Ok) { Write-Host "PASS  $Msg" } else { $script:Fail++; Write-Host "FAIL  $Msg" }
}
$SkillDir = Split-Path $PSScriptRoot -Parent
$RepoDir = (Resolve-Path (Join-Path $SkillDir '..\..\..\..')).ProviderPath
$ScanPath = Join-Path $RepoDir 'scripts\declassification\declassification-scan.ps1'
$TargetsPath = Join-Path $RepoDir 'scripts\promotion\promotion-targets.json'
$AcmePath = Join-Path $RepoDir 'scripts\estate-profile\acme-widgets.profile.json'
$Base = Join-Path ([System.IO.Path]::GetTempPath()) ('t4304-scan-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$Utf8 = New-Object System.Text.UTF8Encoding($false)

function PutText([string]$Path, [string]$Text) {
    $d = Split-Path $Path -Parent
    if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Force $d | Out-Null }
    [System.IO.File]::WriteAllText($Path, $Text, $Utf8)
}
# A fixture tree: one readme that is always clean, plus the files the row plants.
function New-Tree([string]$Name, [hashtable]$Files) {
    $root = Join-Path $Base $Name
    PutText (Join-Path $root 'docs\readme.md') "A harmless readme.`nNothing estate-specific is written here.`n"
    foreach ($k in $Files.Keys) { PutText (Join-Path $root $k) $Files[$k] }
    $root
}
function Run-Scan([string]$Root, [string]$ClientList, [string]$KeyScanner) {
    $out = & pwsh -NoProfile -File $ScanPath -Root $Root -Profile $AcmePath -ClientList $ClientList -KeyScanner $KeyScanner -Level Internal -ExemptionsPath (Join-Path $Base 'no-such-exemptions.json') 2>&1 | Out-String
    [pscustomobject]@{ Out = $out; Code = $LASTEXITCODE }
}

try {
    New-Item -ItemType Directory -Force $Base | Out-Null

    # ---- the stand-ins: an invented client list, and a key scanner that finds nothing (a JSON report of [] and exit 0) ----
    $clientList = Join-Path $Base 'clients.json'
    PutText $clientList '{ "clients": [ "Zephyr Freight", "Quill Marine Supplies" ] }'
    $stub = Join-Path $Base 'fake-gitleaks.ps1'
    PutText $stub @'
param()
$rep = ''
foreach ($a in $args) { if ($a -like '--report-path=*') { $rep = $a.Substring(14) } }
[System.IO.File]::WriteAllText($rep, '[]'); exit 0
'@

    # ---- the exclude: the words list is kept off the public copy (red until the entry is added) ----
    $targets = Get-Content -LiteralPath $TargetsPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $lang = $targets.targets.'my-language-gate'
    $excl = if ($null -ne $lang) { @($lang.exclude) } else { @() }
    Check ($excl -ccontains 'assets/words-jqit.txt') 'the my-language-gate exclude list keeps assets/words-jqit.txt off the public copy'

    # ---- the positive control: a fixture client name in a file is an Internal finding, so the scan really reads the list ----
    $dirty = New-Tree 'dirty' @{ 'notes\brief.md' = "A plain line that names Zephyr Freight in it.`n" }
    $r1 = Run-Scan -Root $dirty -ClientList $clientList -KeyScanner $stub
    Check ($r1.Code -eq 1) 'the scan at -Level Internal finds a fixture client name (positive control, exit 1)'

    # ---- the clean tree: generic text with no client name passes at the same level ----
    $clean = New-Tree 'clean' @{ 'notes\brief.md' = "A plain line that names a generic customer in it.`n" }
    $r2 = Run-Scan -Root $clean -ClientList $clientList -KeyScanner $stub
    Check ($r2.Code -eq 0) 'the scan at -Level Internal passes a tree of generic text (exit 0)'
}
finally {
    if (Test-Path -LiteralPath $Base) { Remove-Item -LiteralPath $Base -Recurse -Force -ErrorAction SilentlyContinue }
}

Write-Host "$($script:Total) assertions, $($script:Fail) failures"
if ($script:Fail -gt 0) { exit 1 }
exit 0
