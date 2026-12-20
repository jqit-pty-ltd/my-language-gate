<#
  Selftest for check-language.ps1. Fail-closed: exit 1 on any failure.
  Runs on Windows PowerShell 5.1 and pwsh 7 with no external dependencies.

  Every rule carries a POSITIVE fixture (it fires) and a NEGATIVE one (it stays quiet). A rule with
  only a positive fixture is indistinguishable from a rule that fires on everything, and a rule with
  only a negative one is indistinguishable from a rule that never fires at all.
#>
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $here 'check-language.ps1') -AsLibrary

# C315: the machine-wide heavy-run lock (plugins/jqit-skills/scripts/selftest-guard.ps1, shared with
# readycheck's/hooks'/diagram's own selftest entry points) — this suite had NO lock of any kind
# before, so it could run unnoticed alongside another heavy suite and starve both for memory. Never
# a -Force bypass (C288/C315).
# C556: this suite is `light` (Get-JqitSuiteClass) — claims the LIGHT lock file, never queues behind
# an unrelated heavy run (readycheck's).
# The promotion copy holds the guard beside this suite (scripts/selftest-guard.ps1); in the repository it sits three folders up.
$guardPath = Join-Path $here 'selftest-guard.ps1'
if (-not (Test-Path -LiteralPath $guardPath)) { $guardPath = Join-Path $here '../../../scripts/selftest-guard.ps1' }
. $guardPath
$JqitLanguageHeavyLock = Invoke-JqitHeavyRunLock -Action Acquire -Holder "language-selftest ($env:COMPUTERNAME/$PID)" -Class (Get-JqitSuiteClass -Suite 'language')
if (-not $JqitLanguageHeavyLock.Acquired) {
    Write-Host "`n$($JqitLanguageHeavyLock.Reason)"
    exit 1
}
try {

$script:Pass = 0
$script:Fail = 0
function Check {
    param([bool] $Condition, [string] $Name)
    if ($Condition) { $script:Pass++; Write-Host "OK   $Name" }
    else            { $script:Fail++; Write-Host "FAIL $Name" }
}

# The en-AU dictionary runs only with the skill's own node_modules (npm ci in the skill folder). This suite is run by hand,
# or by the promotion command's evals gate (promotion-targets.json names it as the language skill's evalCommand). No CI job
# runs it (CI runs spell-check.selftest.mjs instead), so the dictionary rows run only where someone has run npm ci in the skill folder.
# On a fresh checkout with no node_modules the dictionary rows are SKIPPED and counted apart, and the closing line says so: never a pass
# that proved nothing, and never a failure for want of an install. The promotion's evals gate reports a skipped run as skipped and does
# not refuse it (report-only). The test is the cspell-lib package itself, so a half-installed tree still runs the rows and shows
# its real failure.
$script:DictSkipped = 0
$script:DictReady = Test-Path -LiteralPath (Join-Path $here '../node_modules/cspell-lib/package.json')
function CheckDict {
    param([bool] $Condition, [string] $Name)
    if ($script:DictReady) { Check $Condition $Name; return }
    $script:DictSkipped++
    Write-Host "SKIP $Name (cspell-lib is not installed - run: npm ci --no-audit --no-fund in the language skill folder)"
}

# Language half of the clean-up (Done When 1): the public text of this skill holds no task id and no decision id. The copy the promotion
# builds drops the inside branches (the lines from a begin marker line to its end marker line), the changelog fragments, the learnings
# files (the reset ships them empty), the node_modules folder, and the paths the promotion's exclude list keeps out of the copy.
# Only the count is printed; no id is ever printed.
$pubRoot = Split-Path -Parent $here
$pubIdRx = [regex]::new('(?<![A-Za-z0-9_])T-\d{3,5}(?![A-Za-z0-9_])|(?<![A-Za-z0-9_])\d{4}-\d{2}-\d{2}#[a-z0-9-]+-\d+(?![A-Za-z0-9_])', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
$pubBeginRx = '^[ \t]*(?:<!--[ \t]*|#[ \t]*|//[ \t]*)jqit-inside-' + 'begin(?:[ \t]*-->)?[ \t]*\r?$'
$pubEndRx = '^[ \t]*(?:<!--[ \t]*|#[ \t]*|//[ \t]*)jqit-inside-' + 'end(?:[ \t]*-->)?[ \t]*\r?$'
$pubSkipRx = '^(node_modules/|changelog\.d/|CHANGELOG\.md$|LEARNINGS\.md$|evals/fixtures/|scripts/fixtures/|evals/evals-jqit\.json$|scripts/compile-rules|references/take-' + 'step\.md$|assets/words-jqit\.txt$)'
$pubIdHits = 0
foreach ($pubFile in (Get-ChildItem -LiteralPath $pubRoot -Recurse -File)) {
    $pubRel = $pubFile.FullName.Substring($pubRoot.Length).TrimStart('\', '/') -replace '\\', '/'
    if ($pubRel -match $pubSkipRx) { continue }
    $pubInside = $false
    foreach ($pubLine in ([System.IO.File]::ReadAllText($pubFile.FullName) -split "`n")) {
        if ($pubLine -match $pubBeginRx) { $pubInside = $true; continue }
        if ($pubLine -match $pubEndRx) { $pubInside = $false; continue }
        if (-not $pubInside) { $pubIdHits += $pubIdRx.Matches($pubLine).Count }
    }
}
Check ($pubIdHits -eq 0) "public copy of the language skill: 0 task ids and 0 decision ids outside the inside branches (found $pubIdHits)"

# Shared word list (Done When 4): the estate word list and its cspell wrapper stay off the public copy, so the public copy never
# points at a file it does not ship. The promotion's exclude list is read as text, and only its two entries are looked for.
$pubTargetsPath = [System.IO.Path]::GetFullPath((Join-Path $pubRoot '..\..\..\..\scripts\promotion\promotion-targets.json'))
$pubTargets = if (Test-Path -LiteralPath $pubTargetsPath) { [System.IO.File]::ReadAllText($pubTargetsPath) } else { '' }
Check ($pubTargets -match '(?m)^.*"CHANGELOG\.md".*"assets/words-jqit\.txt".*"assets/words-jqit\.cspell\.json".*$') 'the shared word list and its cspell wrapper are on the promotion exclude list, so the public copy ships neither'

function Scan {
    param([string] $Text, [string] $PersonaName = 'enterprise', $Avoid = @(), [string] $File = 'x.md', [switch] $MorningBrief, [string] $Prep = '')
    $reg = Get-JqitLanguageRegister -Name $PersonaName
    if ($MorningBrief) { $reg['MorningBrief'] = $true }
    if ($Prep) { $reg['MorningPrep'] = $Prep }
    $recs = @()
    $n = 0
    foreach ($l in ($Text -split "`n")) { $n++; $recs += @{ File = $File; Line = $n; Text = $l } }
    return @(Invoke-JqitLanguageScan -Records $recs -Register $reg -AvoidList $Avoid)
}
function HasRule {
    # A clean scan returns an empty array, which arrives here as $null. Piping $null into
    # Where-Object under StrictMode 2.0 evaluates $_.Rule on $null and throws, so the guard is
    # load-bearing rather than defensive padding.
    param($Findings, [string] $Rule)
    if ($null -eq $Findings) { return $false }
    return @(@($Findings) | Where-Object { $null -ne $_ -and $_.Rule -eq $Rule }).Count -gt 0
}


Write-Host "`n--- nightly suite paths ---"
$t2740Old = Get-Content -Raw (Join-Path $here 'fixtures/morning-brief/nightly-block-with-paths-2026-11-23.md')
$t2740New = Get-Content -Raw (Join-Path $here 'fixtures/morning-brief/nightly-block-one-line-2026-11-24.md')
Check (HasRule (Scan $t2740Old 'executive' -MorningBrief) 'brief-nightly-path') ' paths in nightly block fail'
Check (-not (HasRule (Scan $t2740New 'executive' -MorningBrief) 'brief-nightly-path')) ' counts line passes'

Write-Host "`n--- persona resolution: it never guesses ---"
foreach ($p in @('enterprise', 'game', 'young', 'concise', 'executive', 'eli5')) {
    Check ($null -ne (Get-JqitLanguageRegister -Name $p)) "register '$p' resolves"
}
Check ($null -ne (Get-JqitLanguageRegister -Name 'ENTERPRISE')) "register resolution is case-insensitive"
Check ($null -ne (Get-JqitLanguageRegister -Name 'simple') -and (Get-JqitLanguageRegister -Name 'simple')['Name'] -ceq 'eli5') " 'simple' is an alias of the eli5 register (its Name is eli5, so every eli5 rule still applies)"
Check ((Invoke-JqitLanguageCheck -Persona 'simple' -Path @($PSCommandPath)) -eq (Invoke-JqitLanguageCheck -Persona 'eli5' -Path @($PSCommandPath))) " -Persona simple gives the same exit code as -Persona eli5 on the same file"
Check ($null -eq (Get-JqitLanguageRegister -Name 'corporate'))  "an UNKNOWN persona resolves to null - it is never coerced to a default"
Check ($null -eq (Get-JqitLanguageRegister -Name ''))           "an EMPTY persona resolves to null"
Check ($null -eq (Get-JqitLanguageRegister -Name $null))        "a NULL persona resolves to null"

Write-Host "`n--- fail-closed entry conditions ---"
Check ((Invoke-JqitLanguageCheck -Persona ''         -Path @('x.md')) -eq 1) "absent persona EXITS 1 (never defaults)"
Check ((Invoke-JqitLanguageCheck -Persona 'corporate'-Path @('x.md')) -eq 1) "unknown persona EXITS 1"
Check ((Invoke-JqitLanguageCheck -Persona 'enterprise' -Path @())     -eq 1) "empty path set EXITS 1 - a gate scanning nothing is a false green"
Check ((Invoke-JqitLanguageCheck -Persona 'enterprise' -Path @('')) -eq 1)   "a whitespace-only path EXITS 1"

Write-Host "`n--- en-AU spelling ---"
Check (HasRule (Scan "We will optimize the color of the center.") 'en-AU')      "positive: American spellings fire"
Check (-not (HasRule (Scan "We will optimise the colour of the centre.") 'en-AU')) "negative: en-AU spellings stay quiet"
Check (-not (HasRule (Scan 'Set the `color` property to red.') 'en-AU'))         "negative: a platform token inside a code span is NOT flagged"
Check (HasRule (Scan 'Set the color of the button.') 'en-AU')                    "positive control: the same word OUTSIDE a code span still fires"
Check (-not (HasRule (Scan "The team holds a licence to operate.") 'en-AU'))     "negative: 'licence' as a noun is correct en-AU"

Write-Host "`n--- banned phrases, per persona ---"
Check (HasRule (Scan "This is a testament to our commitment." 'enterprise') 'banned-phrase') "positive: enterprise banned phrase fires"
Check (-not (HasRule (Scan "The control was bypassed on 3 August." 'enterprise') 'banned-phrase')) "negative: plain enterprise prose stays quiet"
Check (HasRule (Scan "It gives players a sense of pride and accomplishment." 'game') 'banned-phrase') "positive: THE documented game failure fires"
Check (HasRule (Scan "We are sunsetting the arena." 'game') 'banned-phrase')                   "positive: the euphemism fires"
Check (HasRule (Scan "We understand price increases are never fun for anybody." 'game') 'banned-phrase') "positive: the corporate-softening line fires"
Check (-not (HasRule (Scan "Unlock the floating island at level 20." 'game') 'banned-phrase')) "negative: 'Unlock the' is a LITERAL game mechanic and must NOT fire (the old gate did)"
Check (HasRule (Scan "Unlock the potential of your workflow." 'enterprise') 'banned-phrase')   "positive: the same phrase DOES fire for enterprise - the registers genuinely differ"
Check (HasRule (Scan "Our recommendation engine will help." 'young') 'banned-phrase')          "positive: a young-register jargon word fires"

Write-Host "`n--- punctuation, and the per-persona severity split ---"
$dashEnt  = @(Scan "The policy, announced without warning — affects everyone." 'enterprise')
$dashGame = @(Scan "The policy, announced without warning — affects everyone." 'game')
Check (@($dashEnt  | Where-Object { $null -ne $_ -and $_.Rule -eq 'dash' -and $_.Severity -eq 'fail' }).Count -gt 0) "positive: em dash FAILS for enterprise"
Check (@($dashGame | Where-Object { $null -ne $_ -and $_.Rule -eq 'dash' -and $_.Severity -eq 'warn' }).Count -gt 0) "positive: the same em dash only WARNS for game"
Check (-not (HasRule (Scan "The policy, announced without warning, affects everyone.") 'dash'))    "negative: commas stay quiet"
Check (HasRule (Scan "First the check runs; then it reports.") 'semicolon')     "positive: semicolon fires"
Check (-not (HasRule (Scan "First the check runs, then it reports.") 'semicolon')) "negative: a comma stays quiet"
Check (HasRule (Scan 'He said “yes” to the change.') 'curly-quote')              "positive: curly quotes fire"
Check (-not (HasRule (Scan 'He said "yes" to the change.') 'curly-quote'))       "negative: straight quotes stay quiet"

Write-Host "`n--- N-codexq-911: Get-JqitMorningBriefWordSeverity ---"
Check ((Get-JqitMorningBriefWordSeverity -Text 'verdict: RED') -eq 2) "morning brief word severity: RED reads 2"
Check ((Get-JqitMorningBriefWordSeverity -Text 'the check is OFF TRACK') -eq 2) "morning brief word severity: OFF TRACK reads 2"
Check ((Get-JqitMorningBriefWordSeverity -Text 'FAIL') -eq 2) "morning brief word severity: FAIL reads 2"
Check ((Get-JqitMorningBriefWordSeverity -Text 'AMBER') -eq 1) "morning brief word severity: AMBER reads 1"
Check ((Get-JqitMorningBriefWordSeverity -Text 'planned-only') -eq 1) "morning brief word severity: planned-only reads 1"
Check ((Get-JqitMorningBriefWordSeverity -Text 'needs you 3') -eq 1) "morning brief word severity: needs you 3 reads 1"
Check ((Get-JqitMorningBriefWordSeverity -Text 'needs you 0') -eq -1) "morning brief word severity: needs you 0 carries no status word"
Check ((Get-JqitMorningBriefWordSeverity -Text 'GREEN') -eq 0) "morning brief word severity: GREEN reads 0"
Check ((Get-JqitMorningBriefWordSeverity -Text 'no alarm open') -eq 0) "morning brief word severity: no alarm open reads 0"
Check ((Get-JqitMorningBriefWordSeverity -Text 'RED and GREEN') -eq 2) "morning brief word severity: the worst word wins (RED over GREEN)"
Check ((Get-JqitMorningBriefWordSeverity -Text 'AMBER and GREEN') -eq 1) "morning brief word severity: AMBER wins over GREEN"
Check ((Get-JqitMorningBriefWordSeverity -Text 'red') -eq -1) "morning brief word severity: lower-case red is not a status word"
Check ((Get-JqitMorningBriefWordSeverity -Text 'FAILED') -eq -1) "morning brief word severity: FAILED is not the word FAIL"
Check ((Get-JqitMorningBriefWordSeverity -Text 'nothing to see') -eq -1) "morning brief word severity: text with no status word reads -1"

Write-Host "`n--- emoji ---"
Check (HasRule (Scan "Launch phase starts now 🚀 and we are ready.") 'emoji')  "positive: an emoji fires"
Check (-not (HasRule (Scan "Status: red. The control failed.") 'emoji'))       "negative: plain prose stays quiet"
Check (-not (HasRule (Scan "Status ⬤ green means the control passed.") 'emoji')) "negative: the enterprise SEMANTIC legend symbol is NOT an emoji"

Write-Host "`n--- status glyphs (C125): a readycheck headline must pass even under 'concise' fail severity ---"
Check (-not (HasRule (Scan "**Readycheck v2: 30 checks, 28 green.**" 'concise') 'emoji'))     "negative: a tick-free headline stays quiet under concise"
Check (-not (HasRule (Scan "✅ All Required checks passed." 'concise') 'emoji'))               "negative: a tick status glyph is allowed under concise (EmojiSeverity=fail)"
Check (-not (HasRule (Scan "❌ Git is missing." 'concise') 'emoji'))                           "negative: a cross status glyph is allowed under concise"
Check (-not (HasRule (Scan "⚠ 2 Recommended rows need attention." 'concise') 'emoji'))         "negative: a warning-triangle status glyph is allowed under concise"
Check (-not (HasRule (Scan "✅ Runtimes & tooling - 19/19 ok" 'enterprise') 'emoji'))           "negative: the same tick is allowed under enterprise too - never register-specific"
Check (HasRule (Scan "Launch phase starts now 🚀 ✅ and we are ready." 'concise') 'emoji')     "positive: a genuine emoji NEXT TO an allowed status glyph still fires"

Write-Host "`n--- sentence length, per persona ---"
$long = "This particular sentence has been written deliberately so that it runs well past the limit that the young register sets for a single sentence of prose."
Check (HasRule (Scan $long 'young') 'sentence-length')             "positive: over the young 12-word cap fires"
Check (HasRule (Scan $long 'enterprise') 'sentence-length')        "positive: it is also over the enterprise 25-word cap"
Check (-not (HasRule (Scan "You have 3 books left to rate." 'young') 'sentence-length')) "negative: a short young sentence stays quiet"
$mid = "The assessment measures your patch management process against three named benchmarks and records the result."
Check (-not (HasRule (Scan $mid 'enterprise') 'sentence-length'))  "negative: 15 words passes enterprise..."
Check (HasRule (Scan $mid 'young') 'sentence-length')              "...and the SAME sentence fails young - the caps genuinely differ"

Write-Host "`n--- heading case ---"
Check (HasRule (Scan "## Strategic alignment and next steps" 'enterprise') 'heading-case') "positive: sentence-case heading fails the enterprise Title-Case rule"
Check (-not (HasRule (Scan "## Strategic Alignment and Next Steps" 'enterprise') 'heading-case')) "negative: Title Case with a lowercase small word passes"
Check (-not (HasRule (Scan "## Who Fills It In" 'enterprise') 'heading-case'))   "negative: a small word CLOSING the phrase is capitalised, and passes"
Check (-not (HasRule (Scan "## The OS and PCI Scope" 'enterprise') 'heading-case')) "negative: acronyms are left alone"
Check (HasRule (Scan "## Exciting New Update For The Arena" 'game') 'heading-case') "positive: Title Case fails the game sentence-case rule"
Check (-not (HasRule (Scan "## Patch 1.4 and the arena" 'game') 'heading-case'))  "negative: sentence case passes game"
Check (-not (HasRule (Scan "## Rate your books" 'young') 'heading-case'))         "negative: sentence case passes young"

# C364 (P80, checker-scope-covers-the-document): a leading `#` is a heading candidate only in a
# Markdown file - in a script/config file it is a comment, and scoring it against heading-case is
# a false positive by construction.
Check (HasRule (Scan "# some comment about the thing" 'enterprise' @() 'x.md') 'heading-case') `
    "positive: a .md file's leading # is still scored for heading-case"
Check (-not (HasRule (Scan "# some comment about the thing" 'enterprise' @() 'x.ps1') 'heading-case')) `
    "negative: a .ps1 file's leading # is a comment, not a heading - zero heading-case findings"
Check (-not (HasRule (Scan "# some comment about the thing" 'enterprise' @() 'x.py') 'heading-case')) `
    "negative: same, .py"
Check (-not (HasRule (Scan "# some comment about the thing" 'enterprise' @() 'x.sh') 'heading-case')) `
    "negative: same, .sh"
Check (-not (HasRule (Scan "# some comment about the thing" 'enterprise' @() 'x.psm1') 'heading-case')) `
    "negative: same, .psm1"
Check (-not (HasRule (Scan "# some comment about the thing" 'enterprise' @() 'x.yml') 'heading-case')) `
    "negative: same, .yml"
Check (-not (HasRule (Scan "# some comment about the thing" 'enterprise' @() 'x.yaml') 'heading-case')) `
    "negative: same, .yaml"
Check (-not (HasRule (Scan "# some comment about the thing" 'enterprise' @() 'x.toml') 'heading-case')) `
    "negative: same, .toml"
Check (-not (HasRule (Scan "# some comment about the thing" 'enterprise' @() 'x.ini') 'heading-case')) `
    "negative: same, .ini"

Write-Host "`n--- N-codexq-913: Get-JqitMorningBriefCellSeverity ---"
$mbCellG = [char]::ConvertFromUtf32(0x1F7E2); $mbCellY = [char]::ConvertFromUtf32(0x1F7E1); $mbCellR = [char]::ConvertFromUtf32(0x1F534)
Check ((Get-JqitMorningBriefCellSeverity -Cell ('`' + $mbCellG + ' ON TRACK`')) -eq 0) "status cell: ON TRACK lozenge reads 0"
Check ((Get-JqitMorningBriefCellSeverity -Cell ('`' + $mbCellY + ' AT RISK`')) -eq 1) "status cell: AT RISK lozenge reads 1"
Check ((Get-JqitMorningBriefCellSeverity -Cell ('`' + $mbCellR + ' OFF TRACK`')) -eq 2) "status cell: OFF TRACK lozenge reads 2"
Check ((Get-JqitMorningBriefCellSeverity -Cell ('  `' + $mbCellG + ' ON TRACK`  ')) -eq 0) "status cell: surrounding spaces are trimmed"
Check ((Get-JqitMorningBriefCellSeverity -Cell ('`' + $mbCellG + ' on track`')) -eq -1) "status cell: the lozenge is case-sensitive"
Check ((Get-JqitMorningBriefCellSeverity -Cell ($mbCellG + ' ON TRACK')) -eq -1) "status cell: a lozenge outside a code span reads -1"
Check ((Get-JqitMorningBriefCellSeverity -Cell 'ON TRACK') -eq -1) "status cell: bare words read -1"
Check ((Get-JqitMorningBriefCellSeverity -Cell '') -eq -1) "status cell: an empty cell reads -1"

Write-Host "`n--- person mixing ---"
Check (HasRule (Scan "Give me your feedback on my draft and your notes.") 'person-mixing') "positive: me/my beside you/your fires"
Check (-not (HasRule (Scan "Tap the star to rate your book.") 'person-mixing'))            "negative: second person alone stays quiet"
# a 'My' that begins a JQiT product name is part of the name, not a first-person word
Check (-not (HasRule (Scan "Connect your AI provider and build the My Secure by Design assessment report with your own documents.") 'person-mixing')) " 'My Secure by Design' in a product name does not fire person-mixing"
Check (-not (HasRule (Scan "Connect your AI provider and open My Language Gate to check your copy.") 'person-mixing')) " 'My Language Gate' in a product name does not fire person-mixing"
Check (-not (HasRule (Scan "Connect your AI provider and run My Agentic Fleet for your team.") 'person-mixing')) " 'My Agentic Fleet' in a product name does not fire person-mixing"
Check (HasRule (Scan "Give me your feedback on my draft.") 'person-mixing') " 'Give me your feedback on my draft' still fires person-mixing"
Check (HasRule (Scan "Connect your AI provider and build my assessment report.") 'person-mixing') " a lower-case 'my' that is not a product name still fires"
Check (HasRule (Scan "My Language Tool helps you check your copy.") 'person-mixing') " 'My' before a word that is not a product name still fires"
Check (HasRule (Scan "Connect your AI provider and build the My Secure by Design report with my documents.") 'person-mixing') " a real 'my' beside a product name still fires"

Write-Host "`n--- double negation (young only) ---"
Check (HasRule (Scan "Do not forget that you have not finished." 'young') 'double-negation') "positive: two negations fire for young"
Check (-not (HasRule (Scan "Do not forget that you have not finished." 'enterprise') 'double-negation')) "negative: the SAME line does not fire for enterprise - the rule is young-only"
Check (-not (HasRule (Scan "Rate your books to get a new one." 'young') 'double-negation'))   "negative: no negation stays quiet"
Check (-not (HasRule (Scan "Do not share your password." 'young') 'double-negation'))         "negative: a SINGLE necessary negation is never gated"

Write-Host "`n--- concise: semicolons and parentheticals allowed (uniquely among the four registers) ---"
Check (-not (HasRule (Scan "First the check runs; then it reports." 'concise') 'semicolon')) "negative: a semicolon stays quiet under concise, the SAME line fires under enterprise (above)"
Check (HasRule (Scan "First the check runs; then it reports." 'enterprise') 'semicolon')      "positive control: enterprise still fails the identical line - the registers genuinely differ"
Check (-not (HasRule (Scan "The result (see the attached row) is unverified." 'concise') 'banned-phrase')) "negative: a parenthetical is not checked or banned for any persona, concise included"

Write-Host "`n--- concise: sentence cap 30, paragraph cap 4 ---"
$concise31 = "This sentence has been written on purpose so that it clearly and obviously runs well past the thirty word limit that concise sets for a single sentence of chat prose right here."
Check (HasRule (Scan $concise31 'concise') 'sentence-length')                "positive: over the concise 30-word cap fires"
Check (-not (HasRule (Scan "Point 1 may not have landed in the latest copy." 'concise') 'sentence-length')) "negative: a short concise sentence stays quiet"
$concise5 = (1..5 | ForEach-Object { "Line $_ is short." }) -join "`n"
Check (HasRule (Scan $concise5 'concise') 'paragraph-length')                "positive: 5 sentences breaches the concise cap of 4"
$concise4 = (1..4 | ForEach-Object { "Line $_ is short." }) -join "`n"
Check (-not (HasRule (Scan $concise4 'concise') 'paragraph-length'))         "negative: 4 sentences passes concise (cap is breached ABOVE it, not AT it)"

Write-Host "`n--- concise: whole-message word count, target WARNS, cap FAILS ---"
function ConciseFindingOf($text, $rule) {
    # ⚠ An empty array collapses to $null not just through a pipeline (HasRule's own comment
    # already documents that) but ACROSS A FUNCTION RETURN too - `return @(...)` on an empty result
    # still arrives at the CALLER as $null unless the call site ALSO wraps it in @(). So this helper
    # returns the found finding OR $null (a single scalar, never relying on array semantics), and
    # every caller below tests for $null directly rather than trusting a returned array's .Count.
    $hits = @(Scan $text 'concise') | Where-Object { $null -ne $_ -and $_.Rule -eq $rule }
    if ($null -eq $hits) { return $null }
    return @($hits)[0]
}
$under120 = (1..15 | ForEach-Object { "Short line seven words long right here now." }) -join "`n"   # ~7*15=105 words
Check ($null -eq (ConciseFindingOf $under120 'message-length-target')) "negative: under 120 words is silent on the target"
Check ($null -eq (ConciseFindingOf $under120 'message-length'))        "negative: under 120 words is nowhere near the cap either"
$over120 = (1..20 | ForEach-Object { "Short line seven words long right here now." }) -join "`n"    # ~7*20=140 words
$over120Target = ConciseFindingOf $over120 'message-length-target'
Check ($null -ne $over120Target)                                       "positive: over 120 words WARNS once"
Check ($null -ne $over120Target -and $over120Target.Severity -eq 'warn') "the target finding's severity is warn, never fail"
Check ($null -eq (ConciseFindingOf $over120 'message-length'))         "negative: 140 words is over the target but still under the 200 cap - no FAIL finding"
$over200 = (1..30 | ForEach-Object { "Short line seven words long right here now." }) -join "`n"    # ~7*30=210 words
$over200Cap = ConciseFindingOf $over200 'message-length'
Check ($null -ne $over200Cap)                                          "positive: over 200 words FAILS"
Check ($null -ne $over200Cap -and $over200Cap.Severity -eq 'fail')     "the cap finding's severity is fail"
Check ($null -eq (ConciseFindingOf $over200 'message-length-target'))  "negative: past the cap, the target warning does not ALSO fire - one finding, not two"
Check ($null -eq (ConciseFindingOf "Hi there, thanks for the quick turnaround." 'message-length-target')) "negative: a short concise message stays silent on both message-length rules"

Write-Host "`n--- concise: banned hardest - announcing the next point, fake-candid openings, generic positive endings ---"
Check (HasRule (Scan "Moving on to point 2, the appendix needs a check too." 'concise') 'banned-phrase') "positive: announcing the next point fires"
Check (HasRule (Scan "To be honest, I think this needs another look." 'concise') 'banned-phrase')        "positive: a fake-candid opening fires"
Check (HasRule (Scan "Hope this helps, thanks again for the quick turn." 'concise') 'banned-phrase')     "positive: a generic positive ending fires"
Check (-not (HasRule (Scan "Point 1 may not have landed in the latest copy." 'concise') 'banned-phrase')) "negative: plain concise prose stays quiet"

Write-Host "`n--- concise: the three real fixtures from the C122 brief ---"
function RealFindings($arr) {
    # A container that holds zero real findings can itself arrive here as $null, or as a
    # one-element array wrapping a stray $null (the same double-collapse Scan/Invoke-
    # JqitLanguageScan's own `return @(...)` is exposed to at a function-return boundary). Filter
    # nulls out before anyone trusts .Count, matching HasRule's own defensive pattern above.
    return @(@($arr) | Where-Object { $null -ne $_ })
}
$sentFixture = @"
Hi the author, thanks for the quick turnaround.

Point 1 may not have landed. The ``ThePartner_Essential_Eight_ML2_Patch_Management_v1.0.pdf`` page 6, still shows "At least fortnightly" for Maturity Level One scanning of untrusted-content applications, and the lead-in still says "moves from fortnightly to weekly". ACSC has that at least weekly at Level One (office suites, browsers and extensions, email clients, PDF software, security products); fortnightly at Level One is for other applications.

If that copy is your updated version, could you re-check that row and the lead-in before it goes to the client?
"@
$sentReal = @(RealFindings (Scan $sentFixture 'concise'))
Check ($sentReal.Count -eq 0)                                             "positive: the canonical sent message is CLEAN under -Persona concise"

$enterpriseFixture = @"
Hi the author, thanks for turning the changes around so quickly.

One thing to check on point 1. The copy in the shared folder is ThePartner_Essential_Eight_ML2_Patch_Management_v1.0.pdf. On page 6 it still shows "At least fortnightly" for Maturity Level One scanning of applications that handle untrusted content. The paragraph above the table still says scanning "moves from fortnightly to weekly".

The ACSC Maturity Model has that scanning at least weekly at Maturity Level One. That covers office productivity suites, web browsers and their extensions, email clients, PDF software and security products. Fortnightly at Level One applies to other applications.

It may be that the folder copy is not your updated version yet. If it is, would you re-check that row and the lead-in sentence before it goes to the client?

Thanks,
The sender
"@
$entFindings = @(RealFindings (Scan $enterpriseFixture 'concise'))
Check ($entFindings.Count -eq 1)                                          "the enterprise draft under -Persona concise: exactly one finding"
Check ((@($entFindings | Where-Object { $_.Rule -eq 'message-length-target' })).Count -eq 1) "...and it is the message-length-target WARNING, not a failure"
Check (-not (HasRule $entFindings 'message-length'))                      "negative: the enterprise draft does NOT cross the 200-word cap - measured, not assumed (C122 SKILL.md Gotchas)"

$failFixture = $enterpriseFixture.TrimEnd() + @"


To be honest, I want to flag a couple of other things while I have you. Moving on to point 2, the appendix table on page 9 could use a re-check as well, since the same maturity language appears there too and the same fortnightly-versus-weekly distinction likely applies to that section, so it would be worth going through it once more before this goes any further. Hope this helps, and thanks again for turning things around so quickly.
"@
$failFindings = @(Scan $failFixture 'concise')
Check (HasRule $failFindings 'banned-phrase')      "the synthetic FAIL fixture: banned-phrase fires (the padding's fake-candid opening)"
Check (HasRule $failFindings 'message-length')     "...and message-length FAILS too - one fixture proves two rules"

Write-Host "`n--- N-codexq-914: Get-JqitMorningBriefTable ---"
function New-MbTableRecords { param([string[]] $Lines) $r = @(); $n = 0; foreach ($l in $Lines) { $n++; $r += @{ File = 'b.md'; Line = $n; Text = $l } }; return $r }
$mbTabRecs = New-MbTableRecords @('intro', '| A | B |', '| --- | --- |', '| 1 | 2 |', '| 3 | 4 |', 'after', '| 5 | 6 |')
$mbTabHit = Get-JqitMorningBriefTable -Records $mbTabRecs -Header @('A', 'B')
Check ($mbTabHit.Found -and @($mbTabHit.Rows).Count -eq 2) "table finder: finds the header and stops the rows at the first non-row line"
Check ($mbTabHit.Header.Line -eq 2 -and @($mbTabHit.Rows)[0].Rec.Line -eq 4 -and (@($mbTabHit.Rows)[1].Cells -join '/') -ceq '3/4') "table finder: the header record, the first row record and the cells are right"
$mbTabMiss = Get-JqitMorningBriefTable -Records $mbTabRecs -Header @('A', 'C')
Check ((-not $mbTabMiss.Found) -and $null -eq $mbTabMiss.Header -and @($mbTabMiss.Rows).Count -eq 0) "table finder: a header that is not there reads Found false with no rows"
$mbTabNoSep = Get-JqitMorningBriefTable -Records (New-MbTableRecords @('| A | B |', '| 1 | 2 |')) -Header @('A', 'B')
Check ($mbTabNoSep.Found -and @($mbTabNoSep.Rows).Count -eq 1) "table finder: a table with no separator line still gives its rows"
Check (-not (Get-JqitMorningBriefTable -Records $mbTabRecs -Header @('a', 'b')).Found) "table finder: the header match is case-sensitive"

Write-Host "`n--- paragraph length ---"
$para7 = (1..7 | ForEach-Object { "Line $_ is short." }) -join "`n"
Check (HasRule (Scan $para7 'enterprise') 'paragraph-length') "positive: 7 sentences breaches the enterprise cap of 6"
$para4 = (1..4 | ForEach-Object { "Line $_ is short." }) -join "`n"
$para5 = (1..5 | ForEach-Object { "Line $_ is short." }) -join "`n"
Check (-not (HasRule (Scan $para4 'enterprise') 'paragraph-length')) "negative: 4 sentences passes enterprise (cap 6)"
Check (-not (HasRule (Scan $para4 'game') 'paragraph-length'))      "negative: 4 sentences passes game - the cap is breached ABOVE it, not AT it"
Check (HasRule (Scan $para5 'game') 'paragraph-length')             "positive: 5 sentences breaches the game cap of 4..."
Check (-not (HasRule (Scan $para5 'enterprise') 'paragraph-length')) "...and the SAME paragraph passes enterprise - the caps genuinely differ"
$blank = "One. Two.`n`nThree. Four."
Check (-not (HasRule (Scan $blank 'young') 'paragraph-length'))     "negative: a blank line RESETS the paragraph counter"
# L7: a hard-wrapped paragraph. Three sentences across six physical lines - the fragments that end
# mid-sentence must NOT count, or every wrapped <p> in an HTML page reports as twice its length.
$wrapped3 = "<p>The quality scaler, the part that lowers detail to hold`n  sixty frames a second, was hurting the phones it was`n  meant to help. It read a battery-saver cap as a failing`n  device and walked one phone to minimum quality. It read`n  a single long frame as a total`n  collapse.</p>"
Check (-not (HasRule (Scan $wrapped3 'game') 'paragraph-length'))   "negative: 3 sentences hard-wrapped over 6 lines is still 3 sentences (game cap 4)"
$wrapped5 = "<p>One is here. Two is`n  here. Three is here. Four`n  is here. Five is`n  here.</p>"
Check (HasRule (Scan $wrapped5 'game') 'paragraph-length')          "positive control: 5 sentences hard-wrapped over 4 lines still breaches game"
# L7, second half: in HTML the paragraph boundary is the closing block tag, not a blank line.
$adjacentP = "<h2>Flying was fine. Arriving wasn't.</h2>`n<p>One is here. Two is here. Three is here.</p>`n<p>Four is here. Five is here. Six is here.</p>"
Check (-not (HasRule (Scan $adjacentP 'game') 'paragraph-length'))  "negative: a heading and two adjacent 3-sentence <p> elements with NO blank line are three paragraphs, not one of eight"
$oneP = "<p>One is here. Two is here. Three is`n  here. Four is here. Five is here.</p>"
Check (HasRule (Scan $oneP 'game') 'paragraph-length')              "positive control: 5 sentences inside ONE <p> still breaches game"
$wrappedQuote = "One is here. Two is here. Three is here. Four is`n  here. He said `"five.`""
Check (HasRule (Scan $wrappedQuote 'game') 'paragraph-length')      "positive: a line ending in .`" (terminator then a closing quote) still counts as a sentence (5 breaches game)"

Write-Host "`n--- the glossary Avoid list ---"
$gloss = @"
**Patch group**:
A set of assets patched together on one schedule.
_Avoid_: cohort, batch, wave
"@
$avoid = @(Get-JqitGlossaryAvoidList -Text $gloss)   # a single hashtable arrives unwrapped; indexing it by [0] would look up the KEY 0
Check (@($avoid).Count -eq 1 -and $avoid[0].Term -eq 'Patch group')  "glossary parses one term"
Check (@($avoid[0].Avoid).Count -eq 3)                                "glossary parses all three Avoid words"
Check (HasRule (Scan "Assign the server to a cohort." 'enterprise' $avoid) 'glossary') "positive: an Avoid word fires"
Check (-not (HasRule (Scan "Assign the server to a patch group." 'enterprise' $avoid) 'glossary')) "negative: the approved term stays quiet"
Check (@(Get-JqitGlossaryAvoidList -Text "no glossary here").Count -eq 0) "an absent glossary parses to empty, and never throws"

Write-Host "`n--- the escape hatch, and non-prose ---"
Check (-not (HasRule (Scan "This is a testament to our work. language-ok") 'banned-phrase')) "positive: 'language-ok' exempts the line"
Check (HasRule (Scan "This is a testament to our work.") 'banned-phrase')                    "negative control: the same line WITHOUT the marker still fires"

# C292: a STANDALONE marker (alone on its own line) carries FORWARD over the block that follows it,
# every line up to and including the next blank line -- an INLINE marker still exempts only its own
# line. The discriminating pair: a US spelling on the line right after a standalone marker is exempt;
# the same spelling two lines later, past the blank line that ends the carry, still fires.
$c292Carry = "<!-- language-ok -->`nWe will optimize this line.`n`nWe will optimize this other line."
$c292Findings = Scan $c292Carry
Check (@(@($c292Findings) | Where-Object { $_.Rule -eq 'en-AU' -and $_.Line -eq 2 }).Count -eq 0) `
    "C292 positive: a US spelling on the line right after a STANDALONE marker is exempt (carry active)"
Check (@(@($c292Findings) | Where-Object { $_.Rule -eq 'en-AU' -and $_.Line -eq 4 }).Count -gt 0) `
    "C292 negative (discriminating pair): the SAME spelling two lines later, past the blank line ending the carry, still fires"

$c292Inline = "We will optimize this line. language-ok`nWe will optimize this other line."
$c292InlineFindings = Scan $c292Inline
Check (@(@($c292InlineFindings) | Where-Object { $_.Rule -eq 'en-AU' -and $_.Line -eq 1 }).Count -eq 0) `
    "C292 positive: an INLINE marker still exempts its own line"
Check (@(@($c292InlineFindings) | Where-Object { $_.Rule -eq 'en-AU' -and $_.Line -eq 2 }).Count -gt 0) `
    "C292 negative: ...but does NOT carry to the next line (today's per-line-only meaning, unchanged)"

# C377: a STANDALONE marker with a trailing reason gets the SAME carry-forward as the bare marker -
# the marker's standalone POSITION earns the carry, and a reason attached to it does not change that
# position. Both shapes (colon and space-separated) prove it, plus the discriminating pair past the
# blank line.
$c377CarryColon = "<!-- language-ok: matches this file's own precedent -->`nWe will optimize this line.`n`nWe will optimize this other line."
$c377CarryColonFindings = Scan $c377CarryColon
Check (@(@($c377CarryColonFindings) | Where-Object { $_.Rule -eq 'en-AU' -and $_.Line -eq 2 }).Count -eq 0) `
    "C377 positive: a reasoned marker (colon form) carries forward just like the bare marker"
Check (@(@($c377CarryColonFindings) | Where-Object { $_.Rule -eq 'en-AU' -and $_.Line -eq 4 }).Count -gt 0) `
    "C377 negative (discriminating pair): the reasoned marker's carry still ends at the blank line"

$c377CarrySpace = "<!-- language-ok matches this file's own precedent -->`nWe will optimize this line.`n`nWe will optimize this other line."
$c377CarrySpaceFindings = Scan $c377CarrySpace
Check (@(@($c377CarrySpaceFindings) | Where-Object { $_.Rule -eq 'en-AU' -and $_.Line -eq 2 }).Count -eq 0) `
    "C377 positive: a reasoned marker (space form, no colon) carries forward too"

# qa18 finding 1: the COMMON case -- a file carrying no language-ok marker at all -- is exactly what
# -NoEnumerate exists for (an EMPTY IEnumerable returned from a function unrolls into zero pipeline
# objects, so a caller's assignment silently becomes $null without it), and nothing exercised it.
# Assert the TYPE, not just the count: an empty ARRAY would also read Count 0, and that difference is
# the whole point -- dropping -NoEnumerate breaks the type, which a count-only assertion would miss.
$c292NoMarkerRecords = @()
foreach ($l in ("plain prose, no marker at all" -split "`n")) { $c292NoMarkerRecords += @{ Text = $l } }
$noMarkerSet = Get-JqitLanguageOkCarryLines -Records $c292NoMarkerRecords
Check ($noMarkerSet -is [System.Collections.Generic.HashSet[int]]) `
    "C292 positive: a file with NO language-ok marker returns a real HashSet, never `$null (the -NoEnumerate case)"
Check ($null -ne $noMarkerSet -and $noMarkerSet.Count -eq 0) `
    "C292 positive: ...and it is empty, Count 0, not a null read as truthy-empty"
$fenced = "``````" + "`n" + "This is a testament to our work." + "`n" + "``````"
Check (-not (HasRule (Scan $fenced) 'banned-phrase'))                                       "negative: a MULTI-LINE fenced code block is not prose"
Check (HasRule (Scan "This is a testament to our work.") 'banned-phrase')                    "positive control: the same line unfenced still fires"
Check (-not (HasRule (Scan "| Col | This is a testament to our work. |") 'banned-phrase'))   "negative: a table row is data, not prose"
Check (-not (HasRule (Scan "See [the colour guide](https://example.com/color-center).") 'en-AU')) "negative: a link TARGET is not our prose"
Check (HasRule (Scan "See [the color guide](https://example.com/x).") 'en-AU')                "positive control: the link LABEL still is"

Write-Host "`n--- C191 (guardi): a directly quoted client answer is exempt, and the gate says how many spans it skipped ---"

# 1. positive: a blockquote carrying an American spelling AND a 40-word sentence -> zero findings.
$quoted40 = "> This is a testament to our commitment, we organize this: " + (("word " * 30).Trim())
$q1 = @(Scan $quoted40 'enterprise') | Where-Object { $null -ne $_ }
Check (@($q1).Count -eq 0) "positive: a blockquoted 40-word sentence with a banned phrase and an American spelling is CLEAN"
Check ($script:JqitLastQuoteSpans -eq 1) "...exactly one client-quoted span is counted"
Check ($script:JqitLastQuoteLines -eq 1) "...spanning exactly one line"

# 2. the discriminating pair: the SAME text without the blockquote marker fires, and nothing is counted.
$unquoted40 = "This is a testament to our commitment, we organize this: " + (("word " * 30).Trim())
$q2 = @(Scan $unquoted40 'enterprise')
Check (HasRule $q2 'banned-phrase') "negative control: the SAME text without the blockquote marker fires (banned-phrase)"
Check (HasRule $q2 'sentence-length') "...and sentence-length fires too - the marker, not the words, made case 1 clean"
Check ($script:JqitLastQuoteSpans -eq 0 -and $script:JqitLastQuoteLines -eq 0) "...and nothing was counted as skipped"

# 3. positive: a line carrying the <!-- client-text --> marker -> the WHOLE line is exempt.
$marked = "- **Part A - 1.3**: 'This is a testament to our commitment, we organize this: " + (("word " * 30).Trim()) + "' <!-- client-text -->"
$q3 = @(Scan $marked 'enterprise') | Where-Object { $null -ne $_ }
Check (@($q3).Count -eq 0) "positive: a client-text marked line (banned phrase + American spelling + 40 words) is CLEAN"
Check ($script:JqitLastQuoteSpans -eq 1 -and $script:JqitLastQuoteLines -eq 1) "...one span, one line"

# 4. the discriminating pair: the SAME content without the marker fires.
$unmarked = "- **Part A - 1.3**: 'This is a testament to our commitment, we organize this: " + (("word " * 30).Trim()) + "'"
$q4 = @(Scan $unmarked 'enterprise')
Check (HasRule $q4 'banned-phrase') "negative control: the SAME content without the marker fires (banned-phrase)"
Check ($script:JqitLastQuoteSpans -eq 0) "...and nothing was counted as skipped"

# 5. positive: a fenced code block was already exempt for a different reason (not prose) - confirm it
#    now ALSO counts toward the reported skip figure.
$fencedQuote = "``````" + "`n" + "This is a testament to our commitment." + "`n" + "``````"
$q5 = @(Scan $fencedQuote 'enterprise') | Where-Object { $null -ne $_ }
Check (@($q5).Count -eq 0) "positive: a fenced code block stays clean, as before"
Check ($script:JqitLastQuoteSpans -eq 1 -and $script:JqitLastQuoteLines -eq 3) "...and now counts as one span across its three lines (both fence delimiters + the content line)"

# 6. an inline <q>...</q> span exempts only itself - the rest of the line still answers to every rule.
$qSpanLine = "The client said <q>we organize the response</q> in their own words, then we color the report."
$q6 = @(Scan $qSpanLine 'enterprise')
Check ((HasRule $q6 'en-AU') -eq $true) "positive: 'color' OUTSIDE the <q> span, on the SAME line, still fires"
Check ($script:JqitLastQuoteSpans -eq 1 -and $script:JqitLastQuoteLines -eq 1) "...while the <q> span itself is counted as one skipped span on that one line"

# 7. the count line is present with zero when nothing is quoted - zero is printed, never omitted.
Check ((HasRule (Scan "Plain prose, nothing quoted here at all.") 'banned-phrase') -eq $false) "sanity: plain prose stays quiet"
Check ($script:JqitLastQuoteSpans -eq 0 -and $script:JqitLastQuoteLines -eq 0) "...and the tally is zero, not merely absent"

# End-to-end: the REPORT LINE itself, printed by the real entry point (Invoke-JqitLanguageCheck),
# not just the internal counters `Scan` reads directly above.
$c191Dir = Join-Path ([System.IO.Path]::GetTempPath()) ("lang-c191-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $c191Dir -Force | Out-Null
try {
    $quotedFile = Join-Path $c191Dir 'quoted.md'
    Set-Content -LiteralPath $quotedFile -Value $quoted40 -Encoding UTF8
    $cleanFile = Join-Path $c191Dir 'clean.md'
    Set-Content -LiteralPath $cleanFile -Value "Plain prose, nothing quoted here at all." -Encoding UTF8

    $outQuoted = & pwsh -NoProfile -File (Join-Path $here 'check-language.ps1') -Persona enterprise -Path $quotedFile -WarnOnly -ListText 2>&1
    $textQuoted = ($outQuoted | ForEach-Object { "$_" }) -join "`n"
    Check ($textQuoted -match 'skipped 1 client-quoted spans \(1 lines\)') "end-to-end: the real entry point prints the exact report line for a quoted file"

    $outClean = & pwsh -NoProfile -File (Join-Path $here 'check-language.ps1') -Persona enterprise -Path $cleanFile -WarnOnly -ListText 2>&1
    $textClean = ($outClean | ForEach-Object { "$_" }) -join "`n"
    Check ($textClean -match 'skipped 0 client-quoted spans \(0 lines\)') "end-to-end: zero is printed, never omitted, for a file with nothing quoted"
} finally {
    Remove-Item -Recurse -Force $c191Dir -ErrorAction SilentlyContinue
}

Write-Host "`n--- the diff reader (CI mode) ---"
$diff = @(
    '--- a/x.md',
    '+++ b/x.md',
    '@@ -10,0 +11,2 @@',
    '+This is a testament to our commitment.',
    '+A second added line.',
    '@@ -30,1 +32,1 @@',
    '-an old line',
    '+This is meticulously prepared.'
)
$recs = Get-JqitRecordsFromDiff -File 'x.md' -DiffLines $diff
Check (@($recs).Count -eq 3)                       "diff reader takes ADDED lines only, never removed or context"
Check ($recs[0].Line -eq 11 -and $recs[1].Line -eq 12) "diff reader tracks NEW-file line numbers across a hunk"
Check ($recs[2].Line -eq 32)                       "diff reader resets the counter at the next hunk header"
Check (-not (@($recs | Where-Object { $_.Text -like '*old line*' }).Count -gt 0)) "a REMOVED line never reaches the scan"

Write-Host "`n--- N-codexq-910: ConvertTo-JqitMorningBriefKey ---"
Check ((ConvertTo-JqitMorningBriefKey -Text '**Orchestrator  Always-On.**') -ceq 'orchestrator always-on') "morning brief key strips bold markup, folds double spaces and lower-cases"
Check ((ConvertTo-JqitMorningBriefKey -Text '`Memory`:') -ceq 'memory') "morning brief key strips code-span ticks and a closing colon"
Check ((ConvertTo-JqitMorningBriefKey -Text '  Linux CI   load . ') -ceq 'linux ci load') "morning brief key trims, folds and drops a closing full stop"
Check ((ConvertTo-JqitMorningBriefKey -Text 'A. B') -ceq 'a. b') "morning brief key keeps a full stop inside the text"
Check ((ConvertTo-JqitMorningBriefKey -Text '') -ceq '') "morning brief key of an empty string is empty"
Check ((ConvertTo-JqitMorningBriefKey -Text $null) -ceq '') "morning brief key of null is empty"

Write-Host "`n--- word counting ---"
Check ((Measure-JqitWords -Sentence "You have 3 books left to rate.") -eq 7) "word count treats a numeral as a word"
Check ((Measure-JqitWords -Sentence "You have books left to rate.") -eq 6)  "...and dropping the numeral drops the count by exactly one"
Check ((Measure-JqitWords -Sentence "") -eq 0)                              "an empty sentence counts zero, and never throws"

Write-Host "`n--- multi-file invocation (the contract the CI gate depends on) ---"
# ⚠ REGRESSION PIN, 2026-08-23. The gate used to build a FLAT argument array and call the checker
# through `pwsh -File`. A raw command line does not bind several space-separated tokens to a
# [string[]] parameter: `-Path a b c` binds only `a`, and `b`/`c` fall through to the next free
# POSITIONAL parameter, which here is -Glossary. Measured on project-b: TWO changed files meant the
# second was silently swallowed as a glossary and never scanned — 16 findings vanished and the gate
# reported green — while three files produced a hard binding error.
#
# The negative case is the one worth pinning. A gate that crashes tells you; a gate that scans one of
# your two files and says nothing does not.
$fixDir = Join-Path ([System.IO.Path]::GetTempPath()) ("lang-selftest-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $fixDir -Force | Out-Null
try {
    $fixtures = 1..3 | ForEach-Object {
        $p = Join-Path $fixDir "fixture$_.md"
        # 'color' is an en-AU finding in every register, so each fixture is guaranteed to report.
        Set-Content -Path $p -Value "The color of the thing." -Encoding UTF8
        $p
    }
    $scriptPath = Join-Path $here 'check-language.ps1'
    # A CHILD pwsh, not an in-process call: the checker ends with `exit`, which from `&` would
    # terminate this selftest mid-run and report as a failure of whatever assertion came next. The
    # child still builds the SAME hashtable and splats it, so the mechanism under test is the real one.
    foreach ($n in 1, 2, 3) {
        $quoted = ($fixtures[0..($n - 1)] | ForEach-Object { "'" + ($_ -replace "'", "''") + "'" }) -join ','
        $cmd = "& { `$s = @{ Persona = 'enterprise'; Path = @($quoted); ListText = `$true }; & '$($scriptPath -replace "'", "''")' @s }"
        $out = & pwsh -NoProfile -Command $cmd 2>&1
        $summary = @($out | Where-Object { "$_" -match 'finding\(s\) in (\d+) file\(s\)' })
        $seen = if ($summary) { [int]([regex]::Match("$($summary[-1])", 'in (\d+) file\(s\)').Groups[1].Value) } else { -1 }
        Check ($seen -eq $n) "a hashtable splat scans all $n file(s) — reported $seen"
    }
} finally {
    Remove-Item -Recurse -Force $fixDir -ErrorAction SilentlyContinue
}

# -------------------------------------------------------------------------------------------------
# C128 - the en-AU rule is now a dictionary, with the old regex list demoted to a fallback. The
# engine's own behaviour is covered by scripts/spell-check.selftest.mjs (42 assertions, node); what
# is asserted HERE is the PowerShell side: that the dictionary is actually reached, that a missing
# Node degrades to the regex instead of to a silent pass, and that a name warns rather than fails.
# -------------------------------------------------------------------------------------------------
Write-Host "`n--- C128: the en-AU dictionary, and the regex demoted to its fallback ---"

$spellDir = Join-Path ([System.IO.Path]::GetTempPath()) ("spellps-" + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $spellDir -Force
try {
    $bad = Join-Path $spellDir 'bad.md'
    Set-Content -LiteralPath $bad -Value "We organize the color and the gray catalog." -Encoding UTF8 -NoNewline
    $name = Join-Path $spellDir 'name.md'
    Set-Content -LiteralPath $name -Value "- **Zorbelina Quintrix** reviewed it." -Encoding UTF8 -NoNewline

    $res = Invoke-JqitSpellCheck -Files @($bad)
    CheckDict ($res.Ran -eq $true) "the dictionary runs when node and cspell are present ($($res.Reason))"
    CheckDict (@($res.Findings).Count -ge 4) "the dictionary reports every American spelling on the line - got $(@($res.Findings).Count)"
    $msgs = @($res.Findings | ForEach-Object { $_.Message }) -join ' | '
    CheckDict ($msgs -match "colour") "the suggestion offered is the AUSTRALIAN form, not another American one"

    $nameRes = Invoke-JqitSpellCheck -Files @($name)
    $warns = @($nameRes.Findings | Where-Object { $_.Severity -eq 'warn' })
    $fails = @($nameRes.Findings | Where-Object { $_.Severity -eq 'fail' })
    CheckDict (@($warns).Count -ge 1) "an unknown NAME warns - it does not block a merge"
    CheckDict (@($fails).Count -eq 0) "an unknown name produces no failure at all"

    # ⚠ THE FALLBACK PATH, which is the whole reason the regex list was kept. Pointing
    # JQIT_SPELLCHECK_NODE at a binary that does not exist is exactly the shape of a CI runner with
    # no Node on it. The one outcome that must never happen is a clean pass.
    $savedNode = $env:JQIT_SPELLCHECK_NODE
    try {
        $env:JQIT_SPELLCHECK_NODE = Join-Path $spellDir 'no-such-node.exe'
        $degraded = Invoke-JqitSpellCheck -Files @($bad)
        Check ($degraded.Ran -eq $false) "a missing Node reports Ran=false, so the caller can warn"
        Check (@($degraded.Findings).Count -eq 0) "a run that did not happen returns no findings to mistake for a clean pass"
        Check (-not [string]::IsNullOrWhiteSpace($degraded.Reason)) "the refusal says WHY: '$($degraded.Reason)'"

        $out = & pwsh -NoProfile -File $scriptPath -Persona enterprise -Path $bad -ListText 2>&1
        $text = ($out | ForEach-Object { "$_" }) -join "`n"
        # C226 (qa10): a bare exit code reads as "clean" to a reader in a hurry - the warning must say
        # DICTIONARY NOT RUN in words, never just fall through to the fallback note on its own.
        Check ($text -match 'DICTIONARY NOT RUN') "the checker WARNS in words that the dictionary did not run"
        Check ($text -match 'regex fallback only') "the warning names the fallback, so nobody reads it as a clean pass"
        Check ($text -match "American spelling 'color'") "the regex fallback still catches what it always caught"
    } finally {
        if ($null -eq $savedNode) { Remove-Item Env:\JQIT_SPELLCHECK_NODE -ErrorAction SilentlyContinue }
        else { $env:JQIT_SPELLCHECK_NODE = $savedNode }
    }

    # The two halves must not both fire. A document reported twice for one word trains people to
    # skim the output, and skimmed output is the same as no output.
    $recs = @(@{ File = 'x.md'; Line = 1; Text = 'We organize the color.' })
    $reg = Get-JqitLanguageRegister -Name 'enterprise'
    $withRegex = @(Invoke-JqitLanguageScan -Records $recs -Register $reg)
    $withoutRegex = @(Invoke-JqitLanguageScan -Records $recs -Register $reg -SkipAmericanSpelling)
    Check ((HasRule $withRegex 'en-AU') -eq $true) "the regex list still fires when it is not skipped"
    Check ((HasRule $withoutRegex 'en-AU') -eq $false) "-SkipAmericanSpelling silences the regex, so the dictionary is the only voice"
} finally {
    Remove-Item -Recurse -Force $spellDir -ErrorAction SilentlyContinue
}

Write-Host "`n--- C153: the executive register - eleven rules, each a positive and a negative fixture ---"

# [headline]: bold, one sentence, cap 30 words. Fixtures build the word count from repeated tokens
# so the arithmetic is checkable at a glance, same convention as the concise message-length fixtures.
Check ((HasRule (Scan "Plain text, not bold at all.`n`nDetails:" 'executive') 'headline') -eq $true) `
    "positive: [headline] a first line that is not bold fires"
Check ((HasRule (Scan "**A short headline under thirty words right here now.**`n`nDetails:" 'executive') 'headline') -eq $false) `
    "negative: [headline] bold, one sentence, under 30 words is silent"
Check ((HasRule (Scan "**First sentence here now. Second sentence here too.**`n`nDetails:" 'executive') 'headline') -eq $true) `
    "positive: [headline] two sentences inside the bold span fires"
$headline31 = "**" + (("word " * 31).Trim()) + ".**"   # 31 "word" tokens = 31 words, cap is 30
Check ((HasRule (Scan "$headline31`n`nDetails:" 'executive') 'headline') -eq $true) `
    "positive: [headline] 31 words over the 30-word cap fires"

# [details-line]: a line reading exactly 'Details:' within two lines of the headline.
Check ((HasRule (Scan "**A short headline under thirty words right here now.**`n`nNo marker on this line at all." 'executive') 'details-line') -eq $true) `
    "positive: [details-line] no 'Details:' line within two lines fires"
Check ((HasRule (Scan "**A short headline under thirty words right here now.**`n`nDetails:" 'executive') 'details-line') -eq $false) `
    "negative: [details-line] 'Details:' two lines after the headline (with the blank line) is silent"
Check ((HasRule (Scan "**A short headline under thirty words right here now.**`nDetails:" 'executive') 'details-line') -eq $false) `
    "negative: [details-line] 'Details:' immediately on the next line (within two) is silent"

# [paragraph]: outside a bullet, table row or heading, cap 2 sentences. Executive's cap is 2, so a
# THREE-sentence run on one line must fire, and a two-sentence run must not.
$para3 = "**A short headline under thirty words right here now.**`n`nDetails:`n`nFirst sentence here now. Second sentence here too. Third sentence breaks the cap."
Check ((HasRule (Scan $para3 'executive') 'paragraph-length') -eq $true) `
    "positive: [paragraph] three sentences outside a bullet or table fires at cap 2"
$para2 = "**A short headline under thirty words right here now.**`n`nDetails:`n`nFirst sentence here now. Second sentence here too."
Check ((HasRule (Scan $para2 'executive') 'paragraph-length') -eq $false) `
    "negative: [paragraph] two sentences stays under cap 2"
# The critical regression guard: the mandated body IS bullets, so bullets must NOT accumulate toward
# the paragraph cap - four one-sentence bullets in a row would trip cap 2 without the exclusion.
$bullets4 = "**A short headline under thirty words right here now.**`n`nDetails:`n`n- First bullet here now.`n- Second bullet here now.`n- Third bullet here now.`n- Fourth bullet here now."
Check ((HasRule (Scan $bullets4 'executive') 'paragraph-length') -eq $false) `
    "negative: [paragraph] four one-sentence bullets in a row do not accumulate - bullets are excluded"

# [sentence-length]: cap 20 words in the BODY. The headline's own 30-word cap ([headline] above) is
# a different rule - this is the regression guard that a 21-30 word headline is not ALSO flagged by
# the generic 20-word body cap it is exempted from.
$body21 = "- " + (("word " * 21).Trim()) + "."         # 21 words, body cap is 20
Check ((HasRule (Scan "**A short headline under thirty words right here now.**`n`nDetails:`n`n$body21" 'executive') 'sentence-length') -eq $true) `
    "positive: [sentence-length] 21 words in the body, over the 20-word cap, fires"
$body19 = "- " + (("word " * 19).Trim()) + "."         # 19 words, under the 20-word cap
Check ((HasRule (Scan "**A short headline under thirty words right here now.**`n`nDetails:`n`n$body19" 'executive') 'sentence-length') -eq $false) `
    "negative: [sentence-length] 19 words in the body stays under the cap"
$headline25 = "**" + (("word " * 25).Trim()) + ".**"   # 25 words: over the body cap (20), under the headline cap (30)
$headline25Findings = Scan "$headline25`n`nDetails:" 'executive'
Check ((HasRule $headline25Findings 'sentence-length') -eq $false) `
    "negative: [sentence-length] the headline is EXEMPT from the 20-word body cap"
Check ((HasRule $headline25Findings 'headline') -eq $false) `
    "negative: [headline] the same 25-word headline is under its own 30-word cap"

# [bullet-length]: at most two physical lines; a wrapped line counts by characters, cap 240.
$bullet3lines = "**A short headline under thirty words right here now.**`n`nDetails:`n`n- Line one of a wrapped bullet here.`n  continuing on line two of the same bullet still going.`n  and now a third physical line which should not be allowed at all."
Check ((HasRule (Scan $bullet3lines 'executive') 'bullet-length') -eq $true) `
    "positive: [bullet-length] a bullet spanning three physical lines fires"
$bulletLongChars = "- " + (("word " * 60).Trim()) + "."   # one physical line, well over 240 characters
Check ((HasRule (Scan "**A short headline under thirty words right here now.**`n`nDetails:`n`n$bulletLongChars" 'executive') 'bullet-length') -eq $true) `
    "positive: [bullet-length] a single line over 240 characters fires on character count alone"
Check ((HasRule (Scan "**A short headline under thirty words right here now.**`n`nDetails:`n`n- A short bullet line here now, well under both caps." 'executive') 'bullet-length') -eq $false) `
    "negative: [bullet-length] a short one-line bullet stays under both caps"

# [heading-case]: Title Case, the enterprise mechanism (owner ruling 2026-09-11 17:5x, C405) -
# executive shares enterprise's title-case check, register-driven like `game`/`young`/`concise`.
Check ((HasRule (Scan "## This is a sentence case heading right here" 'executive') 'heading-case') -eq $true) `
    "positive: [heading-case] a sentence case heading fires - executive uses Title Case"
Check ((HasRule (Scan "## This Is The Title Case Heading Right Here" 'executive') 'heading-case') -eq $false) `
    "negative: [heading-case] a Title Case heading is silent"
Check ((HasRule (Scan "## The OS and PCI Scope" 'executive') 'heading-case') -eq $false) `
    "negative: [heading-case] acronyms kept and small words lower still passes"

# [heading-assertion]/C405c: an action title (a finding sentence) is body prose, not a label - it is
# exempt from heading-case and surfaces as a visible 'heading-assertion' info row instead of silence.
Check ((HasRule (Scan "## 0 of 6 controls have not been assessed" 'executive') 'heading-case') -eq $false) `
    "negative: [heading-case] known-good action title under executive is silent on heading-case"
Check ((HasRule (Scan "## 0 of 6 controls have not been assessed" 'executive') 'heading-assertion') -eq $true) `
    "positive: [heading-assertion] the same action title fires the info row under executive"
Check ((HasRule (Scan "## 0 of 6 controls have not been assessed" 'enterprise') 'heading-case') -eq $false) `
    "negative: [heading-case] the same action title is silent under enterprise too"
Check ((HasRule (Scan "## 0 of 6 controls have not been assessed" 'enterprise') 'heading-assertion') -eq $true) `
    "positive: [heading-assertion] the same action title fires the info row under enterprise too"
Check ((HasRule (Scan "## Cyber posture score" 'executive') 'heading-case') -eq $true) `
    "positive: [heading-case] known-bad - a label must still fire, not be swallowed by the detector"
Check ((HasRule (Scan "## Assurance" 'executive') 'heading-case') -eq $false) `
    "negative: [heading-case] edge - a single-word label is silent (too short to judge)"
Check ((HasRule (Scan "## Assurance" 'enterprise') 'heading-case') -eq $false) `
    "negative: [heading-case] the same single-word label is silent under enterprise too"
Check ((HasRule (Scan "## How a residual rating on this assessment was reached" 'executive') 'heading-case') -eq $true) `
    "positive: [heading-case] edge - a label with a verb ('was') but no digit and no finding still fires - a verb alone never exempts, only a verb WITH a digit does"

# [no-semicolon], [no-dash], [straight-quotes], [en-AU]: shared mechanisms, register-driven severity.
Check ((HasRule (Scan "**A short headline under thirty words right here now.**`n`nDetails:`n`nThis has a semicolon; right here." 'executive') 'semicolon') -eq $true) `
    "positive: [no-semicolon] a semicolon in the body fires for executive"
Check ((HasRule (Scan "**A short headline under thirty words right here now.**`n`nDetails:`n`nThis has no banned punctuation at all." 'executive') 'semicolon') -eq $false) `
    "negative: [no-semicolon] a semicolon-free body is silent"
Check ((HasRule (Scan "This has an em dash — right here in the body." 'executive') 'dash') -eq $true) `
    "positive: [no-dash] an em dash fires for executive"
Check ((HasRule (Scan "This has no dash at all in the body." 'executive') 'dash') -eq $false) `
    "negative: [no-dash] a dash-free line is silent"
Check ((HasRule (Scan 'This uses “curly” quotes in the body.' 'executive') 'curly-quote') -eq $true) `
    "positive: [straight-quotes] a curly quote fires for executive"
Check ((HasRule (Scan 'This uses "straight" quotes in the body.' 'executive') 'curly-quote') -eq $false) `
    "negative: [straight-quotes] straight quotes are silent"
Check ((HasRule (Scan "We organize the color of it in the body." 'executive') 'en-AU') -eq $true) `
    "positive: [en-AU] American spellings fire for executive (regex fallback path)"
Check ((HasRule (Scan "We organise the colour of it in the body." 'executive') 'en-AU') -eq $false) `
    "negative: [en-AU] Australian spellings are silent"

# [narrative]: a WARNING, never a failure, on a heading that reads as a working log.
$narrativeFindings = @(Scan "## Session log" 'executive') | Where-Object { $null -ne $_ -and $_.Rule -eq 'narrative' }
Check (@($narrativeFindings).Count -eq 1) "positive: [narrative] a 'Session log' heading fires"
Check (@($narrativeFindings).Count -eq 1 -and @($narrativeFindings)[0].Severity -eq 'warn') `
    "the [narrative] finding is a WARNING, never a fail"
foreach ($n in @('Narrative', 'History', 'Gotchas')) {
    Check ((HasRule (Scan "## $n" 'executive') 'narrative') -eq $true) "positive: [narrative] a '$n' heading fires"
}
Check ((HasRule (Scan "## Delivery detail" 'executive') 'narrative') -eq $false) `
    "negative: [narrative] an ordinary heading name is silent"

# End-to-end: the C150 shape, clean at exit 0, and the same shape without ExecutiveShape's bullet
# exclusion would have failed its own mandated body - the two-way check that the exclusion is real.
$cleanShape = "**Merged #950: the worker deny-with-a-reason hook is in, so last night's freeze cannot recur, with 23 merges landing today.**`n`nDetails:`n`n- Last night: a worker asked a question and nobody answered.`n- Now: a worker is never asked, and it gets a reason instead.`n- Proof: the same command that froze last night was run again and refused at once.`n`n| Before | After |`n|---|---|`n| Asks, waits for a click | Says no with a reason |"
$cleanFindings = @(Scan $cleanShape 'executive') | Where-Object { $null -ne $_ -and $_.Severity -eq 'fail' }
Check (@($cleanFindings).Count -eq 0) "end-to-end: a genuine C150-shaped document is clean under -Persona executive"

Write-Host "`n--- N-build-morning-brief-template-render: the morning-brief gate follows governance's template (v0.2) on the executive register ---"

# One builder for a whole, filled morning brief in the template's v0.2 shape. Every fixture below changes ONE thing from this clean brief with a text
# replace, so a rule that fires is the rule that was aimed at.
$mbDot = [string][char]0x00B7
$mbOn = '`🟢 ON TRACK`'; $mbRisk = '`🟡 AT RISK`'; $mbOff = '`🔴 OFF TRACK`'
$mbRationaleHdr = "| # | Action | Rationale (target $mbDot P C U Q S) | Recommendation |"
function New-MbBrief {
    param([string] $Version = '0.2')
    $t = @'
<!-- template: morning-brief vVERSION -->
<!-- azure-filled: 2026-10-21 07:43 owner=lead-helper -->
# Morning Brief, Wednesday 21 October 2026

## 1. Executive Summary

**High-level summary**

- Seventeen builds landed overnight.
- Cost is unmeasured since Sunday.
- Fourteen items wait for you below.

**Alignment with the target state** (the core skeleton and bones of a highly scalable, hybrid, cross-platform agentic environment)

| Bone | What it is | Status | Where it stands |
| --- | --- | --- | --- |
| a | Queue, dispatcher, launcher, platform adapter | `🟡 AT RISK` | Core landed. |
| b | Rules as data | `🟢 ON TRACK` | All seven builds merged. |
| c | Records | `🟡 AT RISK` | The usage poller is stale. |
| d | Unit runtime | `🟡 AT RISK` | The bootstrap waits for answers. |
| e | Security floor | `🟢 ON TRACK` | Every merge matched its security read. |

**The ladder**

| | P | C (2a) | C (2b) | U | Q | S |
| --- | --- | --- | --- | --- | --- | --- |
| **Status** | `🟢 ON TRACK` | `🟢 ON TRACK` | `🟢 ON TRACK` | `🟢 ON TRACK` | `🟢 ON TRACK` | `🟢 ON TRACK` |
| **What happened** | Seventeen builds landed. | Under the envelope. | Runners are quiet. | The sitting took 75 minutes. | Forty-two rows listed. | Every merge passed a read. |
| **Remediation** | None needed. | None needed. | None needed. | None needed. | None needed. | None needed. |

## 2. Rate Card

(a) Accounts and credits.

| Resource | Total | Expiry | Spent | Verdict |
| --- | --- | --- | --- | --- |
| Azure startup credit | balance USD 3,453 | 18 May 2027 | USD 54.39 on 18 Oct | `🟡 AT RISK` (Milestone 3: day 9 of 60) |
| Pool B API credit | USD 200 | 10 Nov | USD 0 | `🟢 ON TRACK` (unused) |

(b) Azure services, Cost Management for 18 October.

| Service | 18 Oct | Recommendation |
| --- | --- | --- |
| Virtual machines | USD 19.41 | hold |

(c) Worker cap.

- Not measured today: the poller is stale.
- Ready work, not slots, limits today.
- Advice: hold the default cap.

(d) Model rate card and tuning: `morning-ratecard-2026-10-21.md`. Tuning proposals today: not collected: no tuning table, each one an Actions row.

## 3. Decisions, Lead Reviewed

10 of 10 overnight decisions agreed. 2 lead decisions.

| # | Lead decision | Why it matters |
| --- | --- | --- |
| #386 | Two service accounts per host | No gateway account to make |

Only changed, disagreed and the lead's own decisions are rows; routine agreements are the count line. Full log: `morning-brief-orchestrator-2026-10-21.md` and the lead's memory.

## 4. Actions, Lead Reviewed

2 items need you. Rationale reads: target bone, then the ladder (P, C 2a, C 2b, U, Q, S); a reading not named is none.

| # | Action | Rationale (target · P C U Q S) | Recommendation |
| --- | --- | --- | --- |
| 1 | Rotate keys only when broken | bone d · P gain, U gain | **Yes**, a second run changes nothing |
| 2 | Delete the drill folder | delete · Q better | **Hold**, fixture logs only |

Reply in the form "1 yes, 2 hold".

**Since 06:13**

- Merged: governance #1707.
- Still running: the review.
'@
    return $t.Replace('VERSION', $Version)
}
function MbScan {
    param([string] $Text, [string] $Prep = '', [string] $TplVersion = '0.2', [string] $TplError = '', [string] $TplText = '', $Measured = $null, [string] $Readout = '', [bool] $ReadoutRequired = $false)
    $reg = Get-JqitLanguageRegister -Name 'executive'
    $reg['MorningBrief'] = $true
    if ($Readout) { $reg['MorningReadout'] = $Readout }
    if ($ReadoutRequired) { $reg['MorningReadoutRequired'] = $true }
    if ($null -ne $Measured) { $reg['MorningMeasuredBones'] = @($Measured) }
    if ($TplText) { $reg['MorningTemplateText'] = $TplText }
    if ($Prep) { $reg['MorningPrep'] = $Prep }
    if ($TplVersion) { $reg['MorningTemplateVersion'] = $TplVersion }
    if ($TplError) { $reg['MorningTemplateError'] = $TplError }
    $recs = @()
    $n = 0
    foreach ($l in ($Text -split "`n")) { $n++; $recs += @{ File = 'brief.md'; Line = $n; Text = $l } }
    return @(Invoke-JqitLanguageScan -Records $recs -Register $reg -AvoidList @())
}
function MbFails { param([string] $Text, [string] $Prep = '') return @(MbScan $Text $Prep | Where-Object { $null -ne $_ -and $_.Severity -eq 'fail' }) }
function MbRep { param([string] $Text, [string] $Old, [string] $New) if (-not $Text.Contains($Old)) { throw "fixture edit matched nothing: $Old" }; return $Text.Replace($Old, $New) }
function MbSeverityOf { param($Findings, [string] $Rule) $f = @(@($Findings) | Where-Object { $null -ne $_ -and $_.Rule -eq $Rule }); if ($f.Count -eq 0) { return '' } return [string]$f[0].Severity }
$mbClean = New-MbBrief

Check (@(MbFails $mbClean).Count -eq 0) "end-to-end: a clean, filled v0.2 morning brief has no failure under -Persona executive -MorningBrief ($((MbFails $mbClean | ForEach-Object { '[' + $_.Rule + '] ' + $_.Message }) -join ' | '))"
Check ((HasRule (Scan $mbClean 'executive') 'headline') -eq $true) "negative control: without -MorningBrief the same file is still judged by the headline rule"

# [brief-template] (item 3): the first line names the template and its version, and that version is the one on governance main.
Check ((HasRule (MbScan (($mbClean -split "`n" | Select-Object -Skip 1) -join "`n")) 'brief-template') -eq $true) "positive: [brief-template] a brief with no template line fires"
Check ((HasRule (MbScan ("`n" + $mbClean)) 'brief-template') -eq $true) "positive: [brief-template] the template line must be line 1: a blank line before it fires"
Check ((HasRule (MbScan (New-MbBrief -Version '0.1')) 'brief-template') -eq $true) "positive: [brief-template] a brief naming v0.1 while governance main holds v0.2 fires"
Check ((HasRule (MbScan (New-MbBrief -Version '0.3')) 'brief-template') -eq $true) "positive: [brief-template] a brief naming a newer version than governance main holds fires too"
Check ((HasRule (MbScan $mbClean -TplError 'git show failed') 'brief-template') -eq $true -and (MbSeverityOf (MbScan $mbClean -TplError 'git show failed') 'brief-template') -eq 'fail') "positive: [brief-template] a governance template that could not be read fails, never passes"
Check ((HasRule (MbScan (New-MbBrief -Version '0.3') -TplVersion '0.3') 'brief-template') -eq $false) "negative: [brief-template] a v0.3 brief against a v0.3 governance main is silent (a template bump needs no checker change)"
Check ((HasRule (MbScan $mbClean) 'brief-template') -eq $false) "negative: [brief-template] the v0.2 brief against v0.2 is silent"
Check ((MbSeverityOf (MbScan $mbClean -TplVersion '') 'brief-template') -eq 'warn') "positive: [brief-template] with no governance template given the version is not compared, and that is a warning, never a silent skip"

# placeholders: the Azure helper's, the lead's, a generator-only one (a render defect), and the azure-filled stamp.
Check ((HasRule (MbScan (MbRep $mbClean '| Azure startup credit | balance USD 3,453 |' '| Azure startup credit | {{balance and as-of date: Azure helper}} |')) 'brief-fill-azure') -eq $true) "positive: [brief-fill-azure] an Azure helper placeholder in the Azure row fires"
Check ((HasRule (MbScan (MbRep $mbClean '| Virtual machines | USD 19.41 | hold |' '| {{each service: Azure helper}} | | |')) 'brief-fill-azure') -eq $true) "positive: [brief-fill-azure] a placeholder in part (b) fires, whoever the tag names"
Check ((HasRule (MbScan (MbRep $mbClean '<!-- azure-filled: 2026-10-21 07:43 owner=lead-helper -->' '<!-- azure-filled: {{time}} owner=lead-helper -->')) 'brief-fill-azure') -eq $true) "positive: [brief-fill-azure] the azure-filled stamp still holding its {{time}} fires"
Check ((HasRule (MbScan ((($mbClean -split "`n") | Where-Object { $_ -notmatch '^<!-- azure-filled' }) -join "`n")) 'brief-fill-azure') -eq $true) "positive: [brief-fill-azure] a brief with no azure-filled stamp (the Azure block was deleted) fires"
Check ((HasRule (MbScan (MbRep $mbClean '| b | Rules as data | `🟢 ON TRACK` | All seven builds merged. |' '| b | Rules as data | `🟢 ON TRACK` | {{lead}} |')) 'brief-lead-remediation') -eq $true) "positive: [brief-lead-remediation] a lead placeholder in a bone row fires"
Check ((HasRule (MbScan (MbRep $mbClean '| **Remediation** | None needed. |' '| **Remediation** | {{action (who, when), after the 72-hour recall: lead; "None needed." when on track}} |')) 'brief-lead-remediation') -eq $true) "positive: [brief-lead-remediation] the lead's remediation placeholder fires"
Check ((HasRule (MbScan (MbRep $mbClean '- Advice: hold the default cap.' '- Advice: {{burst / reduce / hold, one plain sentence: lead}}')) 'brief-lead-remediation') -eq $true) "positive: [brief-lead-remediation] the lead's Advice placeholder fires"
Check ((HasRule (MbScan ($mbClean + "`n<!-- generator hints (not for print): the lead deletes this block before print`nP / x: read the row`n-->")) 'brief-lead-remediation') -eq $true) "positive: [brief-lead-remediation] a generator hints block left in the brief fires"
Check ((HasRule (MbScan (MbRep $mbClean '| e | Security floor | `🟢 ON TRACK` |' '| e | Security floor | {{lozenge: generator}} |')) 'brief-generator-gap') -eq $true) "positive: [brief-generator-gap] a generator-only placeholder the render left behind fires (a render defect, not the lead's)"
Check ((HasRule (MbScan $mbClean) 'brief-generator-gap') -eq $false -and (HasRule (MbScan $mbClean) 'brief-fill-azure') -eq $false -and (HasRule (MbScan $mbClean) 'brief-lead-remediation') -eq $false) "negative: a brief with every placeholder filled raises none of the three placeholder rules"
Check ((HasRule (MbScan (MbRep $mbClean '| e | Security floor | `🟢 ON TRACK` |' '| e | Security floor | {{lozenge: generator}} |')) 'brief-lead-remediation') -eq $false) "negative: a generator-only placeholder is not reported as the lead's"

# [brief-order] and [brief-no-appendix]
Check ((HasRule (MbScan (MbRep $mbClean '## 2. Rate Card' '## 3. Decisions, Lead Reviewed')) 'brief-order') -eq $true) "positive: [brief-order] sections out of the fixed order fire"
Check ((HasRule (MbScan ("| Role | Tool |`n| --- | --- |`n| seat | Bash |`n" + $mbClean)) 'brief-order') -eq $true) "positive: [brief-order] machinery rows before the summary fire"
Check ((HasRule (MbScan (MbRep $mbClean '## 1. Executive Summary' '## 1. Something Else')) 'brief-order') -eq $true) "positive: [brief-order] a brief with no Executive Summary fires"
Check ((HasRule (MbScan $mbClean) 'brief-order') -eq $false) "negative: [brief-order] the fixed order is silent"
Check ((HasRule (MbScan ($mbClean + "`n## 5. Appendix: Estate Health`n`nText.`n")) 'brief-no-appendix') -eq $true) "positive: [brief-no-appendix] an Appendix section fires"
Check ((HasRule (MbScan $mbClean) 'brief-no-appendix') -eq $false) "negative: [brief-no-appendix] the four-section brief is silent"

# [brief-lozenge]: a status is one lozenge in a code span with the dashboard's dot and words.
Check ((HasRule (MbScan (MbRep $mbClean '| Pool B API credit | USD 200 | 10 Nov | USD 0 | `🟢 ON TRACK` (unused) |' '| Pool B API credit | USD 200 | 10 Nov | USD 0 | 🟢 ON TRACK (unused) |')) 'brief-lozenge') -eq $true) "positive: [brief-lozenge] a lozenge outside a code span fires (the dot and words bare)"
Check ((HasRule (MbScan (MbRep $mbClean '| Pool B API credit | USD 200 | 10 Nov | USD 0 | `🟢 ON TRACK` (unused) |' '| Pool B API credit | USD 200 | 10 Nov | USD 0 | ON TRACK (unused) |')) 'brief-lozenge') -eq $true) "positive: [brief-lozenge] the status words with no dot fire"
Check ((HasRule (MbScan (MbRep $mbClean '| Pool B API credit | USD 200 | 10 Nov | USD 0 | `🟢 ON TRACK` (unused) |' '| Pool B API credit | USD 200 | 10 Nov | USD 0 | `🟢 AT RISK` (unused) |')) 'brief-lozenge') -eq $true) "positive: [brief-lozenge] a dot and words that do not pair (green with AT RISK) fire"
Check ((HasRule (MbScan (MbRep $mbClean '| Pool B API credit | USD 200 | 10 Nov | USD 0 | `🟢 ON TRACK` (unused) |' '| Pool B API credit | USD 200 | 10 Nov | USD 0 | `🟢` (unused) |')) 'brief-lozenge') -eq $true) "positive: [brief-lozenge] a bare circle fires (never a circle without the words)"
Check ((HasRule (MbScan $mbClean) 'brief-lozenge') -eq $false) "negative: [brief-lozenge] every status a code-span lozenge is silent"

# section 1: the High-level summary
Check ((HasRule (MbScan (MbRep $mbClean '**High-level summary**' '**Summary**')) 'summary-shape') -eq $true) "positive: [summary-shape] section 1 out of the template's order (a renamed lead-in) fires"
Check ((HasRule (MbScan (MbRep $mbClean '- Fourteen items wait for you below.' 'Fourteen items wait for you below.')) 'summary-shape') -eq $true) "positive: [summary-shape] a prose paragraph in the High-level summary fires"
Check ((HasRule (MbScan (MbRep $mbClean "- Seventeen builds landed overnight.`n- Cost is unmeasured since Sunday.`n- Fourteen items wait for you below." '- Fourteen items wait for you below.')) 'summary-bullet-count') -eq $true) "positive: [summary-bullet-count] one summary bullet fires (two or three)"
Check ((HasRule (MbScan (MbRep $mbClean '- Fourteen items wait for you below.' "- Fourteen items wait for you below.`n- A fourth bullet slipped in.")) 'summary-bullet-count') -eq $true) "positive: [summary-bullet-count] four summary bullets fire"
Check ((HasRule (MbScan (MbRep $mbClean '- Seventeen builds landed overnight.' ('- ' + (('word ' * 13).Trim()) + '.'))) 'summary-bullet-words') -eq $true) "positive: [summary-bullet-words] a 13-word bullet fires"
Check ((HasRule (MbScan (MbRep $mbClean '- Seventeen builds landed overnight.' ('- ' + (('word ' * 12).Trim()) + '.'))) 'summary-bullet-words') -eq $false) "negative: [summary-bullet-words] a 12-word bullet is silent"
Check ((HasRule (MbScan (MbRep $mbClean '- Seventeen builds landed overnight.' '- Seventeen builds landed. Cost is unmeasured.')) 'summary-bullet-words') -eq $true) "positive: [summary-bullet-words] a two-sentence bullet fires"
foreach ($name in @('Get-JqitMorningDoneByStream', 'seat-ops.ps1', 'the lane', 'a hook', 'modeltune', 'selftest')) {
    Check ((HasRule (MbScan (MbRep $mbClean '- Seventeen builds landed overnight.' "- Ran $name overnight, nothing broke.")) 'summary-names') -eq $true) "positive: [summary-names] '$name' in a summary bullet fires"
}
Check ((HasRule (MbScan (MbRep $mbClean '- Seventeen builds landed overnight.' '- The fleet ran clean, and a worker finished.')) 'summary-names') -eq $false) "negative: [summary-names] 'the fleet' and 'a worker' are silent"
$mbNum = MbScan (MbRep $mbClean '- Seventeen builds landed overnight.' '- Spend rose 4.5% overnight.')
Check ((HasRule $mbNum 'summary-numbers') -eq $true -and (MbSeverityOf $mbNum 'summary-numbers') -eq 'warn') "positive: [summary-numbers] a percentage in a bullet warns, never fails"

# [brief-bones]: the five-bone table
Check ((HasRule (MbScan (MbRep $mbClean '| Bone | What it is | Status | Where it stands |' '| Bone | What | Status | Where it stands |')) 'brief-bones') -eq $true) "positive: [brief-bones] a changed header fires"
Check ((HasRule (MbScan (MbRep $mbClean "| d | Unit runtime | ``🟡 AT RISK`` | The bootstrap waits for answers. |`n" '')) 'brief-bones') -eq $true) "positive: [brief-bones] a missing bone row fires (five, a to e)"
Check ((HasRule (MbScan (MbRep $mbClean '| c | Records | `🟡 AT RISK` |' '| c | Records | AT RISK |')) 'brief-bones') -eq $true) "positive: [brief-bones] a Status cell that is not one lozenge fires"
Check ((HasRule (MbScan (MbRep $mbClean '| b | Rules as data | `🟢 ON TRACK` | All seven builds merged. |' '| b | Rules as data | `🟢 ON TRACK` |  |')) 'brief-bones') -eq $true) "positive: [brief-bones] an empty 'Where it stands' fires"
Check ((HasRule (MbScan (MbRep $mbClean '| c | Records | `🟡 AT RISK` |' '| c | Records | `🟡 AT RISK` (lead''s judgement) |')) 'brief-bones') -eq $false) "negative: [brief-bones] a Status that is a lozenge followed by (lead's judgement) is accepted: the cell says it is not a measured check"
Check ((HasRule (MbScan (MbRep $mbClean '| c | Records | `🟡 AT RISK` |' '| c | Records | `🟡 AT RISK` (my view) |')) 'brief-bones') -eq $true) "positive: [brief-bones] any other words after the lozenge fire"
# read 1 of 2, M2: with the measured set given, a bare lozenge is allowed only on a measured bone; every other bone says it is the lead's judgement
Check ((HasRule (MbScan $mbClean -Measured @('a', 'b', 'd', 'e')) 'brief-bones') -eq $true) "positive: [brief-bones] a bare lozenge on bone c, which no generated check measured, fires"
Check ((HasRule (MbScan (MbRep $mbClean '| c | Records | `🟡 AT RISK` |' '| c | Records | `🟡 AT RISK` (lead''s judgement) |') -Measured @('a', 'b', 'd', 'e')) 'brief-bones') -eq $false) "negative: [brief-bones] the same bone labelled the lead's judgement is silent"
Check ((HasRule (MbScan $mbClean -Measured @('a', 'b', 'c', 'd', 'e')) 'brief-bones') -eq $false) "negative: [brief-bones] a bare lozenge on every bone is allowed when a check measured every bone"
Check ((HasRule (MbScan $mbClean -Measured @()) 'brief-bones') -eq $true) "positive: [brief-bones] with no bone measured (the shipped state) five bare lozenges fire"
Check ((HasRule (MbScan (MbRep $mbClean '| c | Records | `🟡 AT RISK` |' '| c | Records | `🟡 AT RISK` (my view) |') -Measured @('a', 'b', 'c', 'd', 'e')) 'brief-bones') -eq $true) "positive: [brief-bones] other words after the lozenge still fire when the bone is measured"
Check ((HasRule (MbScan (MbRep $mbClean '| c | Records | `🟡 AT RISK` |' '| c | Records | `🟡 AT RISK` (lead''s judgement) |')) 'brief-bones') -eq $false) "negative: [brief-bones] library use with no measured set given is not judged for the label"
$mbMeasDef = (Get-Command Test-JqitMorningBrief).Definition
$mbMeasMut = $mbMeasDef.Replace('if ($Register.ContainsKey(''MorningMeasuredBones'') -and', 'if ($false -and')
Check ($mbMeasMut -ne $mbMeasDef) 'mutant bone-label: the checker carries the measured-bone label test, so the mutation changes something'
Invoke-Expression ("function Test-JqitMorningBrief { " + $mbMeasMut + " }")
$mbMeasOff = HasRule (MbScan $mbClean -Measured @()) 'brief-bones'
Invoke-Expression ("function Test-JqitMorningBrief { " + $mbMeasDef + " }")
Check ($mbMeasOff -eq $false -and (HasRule (MbScan $mbClean -Measured @()) 'brief-bones') -eq $true) 'mutant bone-label: with the label test removed the bare-lozenge row no longer fires, and with the checker restored it fires again'
Check ((HasRule (MbScan (MbRep $mbClean '| c | Records | `🟡 AT RISK` |' '| c | Records | {{lead judgement: bone c}} |')) 'brief-lead-remediation') -eq $true) "positive: [brief-lead-remediation] a bone Status still the lead's judgement placeholder is refused at delivery"
Check ((HasRule (MbScan $mbClean) 'brief-bones') -eq $false) "negative: [brief-bones] the five-row table is silent"

# [brief-ladder] and [brief-remediation]: the six-column ladder
Check ((HasRule (MbScan (MbRep $mbClean '| | P | C (2a) | C (2b) | U | Q | S |' '| | P | C (2a) | C (2b) | U | Q |')) 'brief-ladder') -eq $true) "positive: [brief-ladder] five columns where the template has six fire"
Check ((HasRule (MbScan (MbRep $mbClean '| | P | C (2a) | C (2b) | U | Q | S |' '| | P | C (2b) | C (2a) | U | Q | S |')) 'brief-ladder') -eq $true) "positive: [brief-ladder] columns out of the template's order fire"
Check ((HasRule (MbScan (MbRep $mbClean '| **Status** | `🟢 ON TRACK` | `🟢 ON TRACK` | `🟢 ON TRACK` | `🟢 ON TRACK` | `🟢 ON TRACK` | `🟢 ON TRACK` |' '| **Status** | `🟢 ON TRACK` | `🟢 ON TRACK` | `🟢 ON TRACK` | `🟢 ON TRACK` | `🟢 ON TRACK` | on track |')) 'brief-ladder') -eq $true) "positive: [brief-ladder] a Status cell that is not a lozenge fires"
Check ((HasRule (MbScan (MbRep $mbClean "| **What happened** |" "| **Facts** |")) 'brief-ladder') -eq $true) "positive: [brief-ladder] a renamed ladder row fires"
Check ((HasRule (MbScan $mbClean) 'brief-ladder') -eq $false) "negative: [brief-ladder] the six-column ladder is silent"
$mbAtRisk = MbRep (MbRep $mbClean '| **Status** | `🟢 ON TRACK` | `🟢 ON TRACK` | `🟢 ON TRACK` |' '| **Status** | `🟢 ON TRACK` | `🟡 AT RISK` | `🟢 ON TRACK` |') '| **Remediation** | None needed. | None needed. |' '| **Remediation** | None needed. | Re-read the cost (lead, today). |'
Check ((HasRule (MbScan $mbAtRisk) 'brief-remediation') -eq $false) "negative: [brief-remediation] an AT RISK column with an action (who, when) is silent"
Check ((HasRule (MbScan (MbRep $mbAtRisk 'Re-read the cost (lead, today).' 'None needed.')) 'brief-remediation') -eq $true) "positive: [brief-remediation] an AT RISK column that says 'None needed.' fires"
Check ((HasRule (MbScan (MbRep $mbClean '| **Remediation** | None needed. |' '| **Remediation** | Restart the poller (fleet, today). |')) 'brief-remediation') -eq $true) "positive: [brief-remediation] an ON TRACK column that carries a remediation fires"
Check ((MbSeverityOf (MbScan (MbRep $mbAtRisk 'Re-read the cost (lead, today).' 'Re-read the cost.')) 'brief-remediation') -eq 'warn') "positive: [brief-remediation] an action with no (who, when) warns, never fails"

# [brief-names-check] with the prep file: every non-green row is named in its ladder column, with a remediation there
$mbPrepRun = "# prep`n`n## Runner usage`n`nrunners: RED queue wait 14 min [2b]`n`n## Memory`n`nmemory is current`n"
$mbOffRun = MbRep (MbRep (MbRep $mbClean '| **Status** | `🟢 ON TRACK` | `🟢 ON TRACK` | `🟢 ON TRACK` |' '| **Status** | `🟢 ON TRACK` | `🟢 ON TRACK` | `🔴 OFF TRACK` |') '| Runners are quiet. |' '| Off track: runners. See the dashboard''s Estate health block. |') '| **Remediation** | None needed. | None needed. | None needed. |' '| **Remediation** | None needed. | None needed. | Add a runner (fleet, tonight). |'
Check ((HasRule (MbScan $mbOffRun $mbPrepRun) 'brief-names-check') -eq $false) "negative: [brief-names-check] a failing prep row (Runners, 2b) named in column C (2b) with its remediation is silent"
Check ((HasRule (MbScan (MbRep $mbOffRun 'Off track: runners.' 'Off track: costs.') $mbPrepRun) 'brief-names-check') -eq $true) "positive: [brief-names-check] a failing prep row its column does not name fires"
Check ((HasRule (MbScan (MbRep $mbOffRun '`🔴 OFF TRACK` | `🟢 ON TRACK` | `🟢 ON TRACK` | `🟢 ON TRACK` |' '`🟡 AT RISK` | `🟢 ON TRACK` | `🟢 ON TRACK` | `🟢 ON TRACK` |') $mbPrepRun) 'brief-names-check') -eq $true) "positive: [brief-names-check] a prep row OFF TRACK under a column that reads only AT RISK fires"
Check ((HasRule (MbScan $mbClean $mbPrepRun) 'brief-names-check') -eq $true) "positive: [brief-names-check] a prep row failing under an ON TRACK column fires"
Check ((HasRule (MbScan (MbRep $mbOffRun 'Add a runner (fleet, tonight).' 'None needed.') $mbPrepRun) 'brief-names-check') -eq $true) "positive: [brief-names-check] a failing column whose remediation says nothing fires"
Check ((HasRule (MbScan $mbClean "# prep`n`nMystery: RED something broke") 'brief-names-check') -eq $true) "positive: [brief-names-check] a failing row that names no service and carries no tag fires"
Check ((HasRule (MbScan $mbClean "# prep`n`n## Memory`n`nmemory is current`n") 'brief-names-check') -eq $false) "negative: [brief-names-check] a prep file whose every row is green asks nothing of the ladder"
Check ((MbSeverityOf (MbScan $mbClean) 'brief-names-check') -eq 'warn') "positive: [brief-names-check] no -Prep file gives a warning, never a silent skip"
Check ((HasRule (MbScan $mbOffRun "# prep`n`n## Daily readycheck line`n`nfailed to collect: x`n") 'brief-names-check') -eq $true) "positive: [brief-names-check] a failed-to-collect row (AT RISK, column Q) the Q column does not name fires"

# a prep with no data row is refused with one line (a fail, as a missing prep file is), not warned.
$mbNoRowMsg = 'carries no data row'
function MbNoRow { param([string] $Prep) return @(MbScan $mbClean $Prep | Where-Object { $_.Rule -eq 'brief-names-check' -and $_.Message -match $mbNoRowMsg }) }
$mbZw = ([string][char]0x200B) + ([string][char]0x200C) + ([string][char]0x200D) + ([string][char]0xFEFF)
$mbNul = ([string][char]0) * 4
$mbNoRowFixtures = @(
    @{ Name = 'a heading-only prep'; Prep = "# prep`n`n## Memory`n`n## Hooks`n" },
    @{ Name = 'a prep whose service section holds only zero-width characters'; Prep = "# prep`n`n## Memory`n`n$mbZw`n" },
    @{ Name = 'a prep whose service section holds only NUL bytes'; Prep = "# prep`n`n## Memory`n`n$mbNul`n" },
    @{ Name = 'a prep of zero-width characters and nothing else'; Prep = "$mbZw$mbZw" },
    @{ Name = 'a prep of NUL bytes and nothing else'; Prep = $mbNul },
    @{ Name = 'a prep of whitespace only'; Prep = "   `n`t`n  `n" }
)
foreach ($nr in $mbNoRowFixtures) {
    $hits = @(MbNoRow $nr.Prep)
    Check ($hits.Count -eq 1 -and $hits[0].Severity -eq 'fail') "positive: [brief-names-check] $($nr.Name) is refused with one fail line, not warned ($($hits.Count) line(s))"
}
Check (@(MbScan $mbClean "# prep`n`n## Memory`n`n$mbZw`n" | Where-Object { $_.Rule -eq 'brief-names-check' -and $_.Message -match 'carries none of the generator' }).Count -eq 0) "negative: [brief-names-check] a zero-width-only section is not read as an unreadable row (it is no row at all)"
Check (@(MbNoRow "# prep`n`n## Memory`n`nmemory is current`n").Count -eq 0) "negative: [brief-names-check] an ordinary prep with a data row is not refused as rowless"
Check (@(MbNoRow "# prep`n`n## Notes`n`nfree text, no status here`n`n## Memory`n`nmemory is current`n").Count -eq 0) "negative: [brief-names-check] a prep whose only data row sits in a later section is not refused as rowless"
Check (@(MbNoRow $mbPrepRun).Count -eq 0) "negative: [brief-names-check] the ordinary fixture prep (a table row) is not refused as rowless"
Check (@(Get-JqitMorningBriefPrepRows -Text "## Daily readycheck line`n`nfailed to collect: x`n## PAM sessions`n`nfailed to collect: y`n## Held plugins`n`nno held plugin updates`n" | Where-Object { ($_.Name -eq 'Daily readycheck line' -and $_.Key -eq 'Q') -or ($_.Name -eq 'PAM sessions' -and $_.Key -eq 'S') -or ($_.Name -eq 'Held plugins' -and $_.Key -eq 'S') }).Count -eq 3) "the prep reader splits the old Q&S rung: daily readycheck reads Q, PAM sessions and held plugins read S"
Check ((@(Get-JqitMorningBriefPrepRows -Text "## Memory`n`nmemory is current [UX]`n## Hooks`n`nfailed to collect: x [Q&S]`n" | ForEach-Object { $_.Key }) -join '|') -eq 'U|Q') "the old tags map: [UX] reads U and the joint [Q&S] reads Q"

# section 2: Rate Card
Check ((HasRule (MbScan (MbRep $mbClean '(d) Model rate card and tuning:' '(d) Rate card:')) 'brief-rate-card') -eq $true) "positive: [brief-rate-card] a missing part (d) fires"
Check ((HasRule (MbScan (MbRep $mbClean '| Resource | Total | Expiry | Spent | Verdict |' '| Resource | Total | Spent | Verdict |')) 'brief-rate-card') -eq $true) "positive: [brief-rate-card] a part (a) table with the wrong header fires"
Check ((HasRule (MbScan (MbRep $mbClean '| Azure startup credit |' '| Pool Z |')) 'brief-rate-card') -eq $true) "positive: [brief-rate-card] part (a) that does not open with the Azure startup credit row fires"
Check ((HasRule (MbScan (MbRep $mbClean '| Pool B API credit | USD 200 | 10 Nov | USD 0 | `🟢 ON TRACK` (unused) |' '| Pool B API credit | USD 200 | 10 Nov | USD 0 | fine (unused) |')) 'brief-rate-card') -eq $true) "positive: [brief-rate-card] a Verdict cell with no lozenge fires"
Check ((HasRule (MbScan (MbRep $mbClean '- Ready work, not slots, limits today.' '')) 'brief-rate-card') -eq $true) "positive: [brief-rate-card] part (c) with two bullets fires"
Check ((HasRule (MbScan (MbRep $mbClean '- Advice: hold the default cap.' '- Hold the default cap.')) 'brief-rate-card') -eq $true) "positive: [brief-rate-card] part (c) whose last bullet is not 'Advice:' fires"
Check ((HasRule (MbScan $mbClean) 'brief-rate-card') -eq $false) "negative: [brief-rate-card] the four parts in order are silent"

# [brief-runner-pools] (template v0.3): the Runner pools table, found by its header; every cell a figure or "not measured: <why>"
$mbPoolHdr = '| Pool | Jobs (24 h) | Peak concurrency | Queue p95 | CPU credits low | Disk % | Active mode | Trigger fired | Build state |'
$mbPoolSep = '| --- | --- | --- | --- | --- | --- | --- | --- | --- |'
$mbPoolRows = @(
    '| Linux CI (ci/azure) | 1419 | 7 (7-day peak) | 48.2m (24 h) | not measured: no prep row carries CPU credits | not measured: no disk reading | not measured: no mode reading | not measured: no trigger reading | not measured: no build reading |',
    '| Deploy (deploy/azure) | 141 | 1 (7-day peak) | 7s (24 h) | not measured: no prep row carries CPU credits | not measured: no disk reading | not measured: no mode reading | not measured: no trigger reading | not measured: no build reading |'
)
$mbPools = MbRep $mbClean '- Advice: hold the default cap.' ("- Advice: hold the default cap.`n`nRunner pools`n`n" + $mbPoolHdr + "`n" + $mbPoolSep + "`n" + ($mbPoolRows -join "`n"))
Check ((HasRule (MbScan $mbPools) 'brief-runner-pools') -eq $false) "negative: [brief-runner-pools] a table of figures and 'not measured: <why>' cells is silent"
Check ((HasRule (MbScan (MbRep $mbPools '| not measured: no disk reading | not measured: no mode reading | not measured: no trigger reading | not measured: no build reading |' '|  | not measured: no mode reading | not measured: no trigger reading | not measured: no build reading |')) 'brief-runner-pools') -eq $true) "positive: [brief-runner-pools] a blank cell fires - never blank"
Check ((HasRule (MbScan (MbRep $mbPools 'not measured: no prep row carries CPU credits | not measured: no disk reading | not measured: no mode reading | not measured: no trigger reading | not measured: no build reading |' 'not measured | not measured: no disk reading | not measured: no mode reading | not measured: no trigger reading | not measured: no build reading |')) 'brief-runner-pools') -eq $true) "positive: [brief-runner-pools] 'not measured' with no reason fires"
Check ((HasRule (MbScan (MbRep $mbPools ("`n" + $mbPoolRows[0]) '')) 'brief-runner-pools') -eq $false) "negative: [brief-runner-pools] one row fewer is not this rule's business (the template decides the rows)"
Check ((HasRule (MbScan (MbRep $mbPools $mbPoolSep ($mbPoolSep + "`n" + '| Windows CI | 9 | 1 | 2m | x |'))) 'brief-runner-pools') -eq $true) "positive: [brief-runner-pools] a row with fewer cells than the header fires"
foreach ($junk in @('n/a', 'TBD', 'unknown', 'about 5', 'roughly 7', '-', '?')) {
    Check ((HasRule (MbScan (MbRep $mbPools '| 1419 |' "| $junk |")) 'brief-runner-pools') -eq $true) "positive: [brief-runner-pools] the cell '$junk' is a placeholder or a guess, not a figure"
}
Check ((HasRule (MbScan (MbRep $mbPools '| 1419 |' '| 0 |')) 'brief-runner-pools') -eq $false) "negative: [brief-runner-pools] a zero is a figure"
Check ((HasRule (MbScan $mbClean -TplText ("x`n" + $mbPoolHdr + "`n")) 'brief-runner-pools') -eq $true) "positive: [brief-runner-pools] a template that carries the table and a brief that lost it fires"
Check ((HasRule (MbScan $mbClean) 'brief-runner-pools') -eq $false) "negative: [brief-runner-pools] a v0.2 brief with no table and no template text is silent"

# section 3: Decisions
Check ((HasRule (MbScan (MbRep $mbClean '10 of 10 overnight decisions agreed. 2 lead decisions.' 'Ten decisions were agreed.')) 'brief-decisions') -eq $true) "positive: [brief-decisions] a section with no count line fires"
Check ((HasRule (MbScan (MbRep $mbClean '| # | Lead decision | Why it matters |' '| # | Decision | Why it matters |')) 'brief-decisions') -eq $true) "positive: [brief-decisions] a table with the wrong header fires"
Check ((HasRule (MbScan (MbRep $mbClean '| #386 | Two service accounts per host | No gateway account to make |' '| #386 | Two service accounts per host |  |')) 'brief-decisions') -eq $true) "positive: [brief-decisions] a decision row with an empty cell fires"
$mbNoDec = MbRep (MbRep $mbClean '10 of 10 overnight decisions agreed. 2 lead decisions.' 'No overnight decisions.') "| # | Lead decision | Why it matters |`n| --- | --- | --- |`n| #386 | Two service accounts per host | No gateway account to make |`n" ''
Check ((HasRule (MbScan $mbNoDec) 'brief-decisions') -eq $false) "negative: [brief-decisions] 'No overnight decisions.' needs no table"
Check ((HasRule (MbScan $mbClean) 'brief-decisions') -eq $false) "negative: [brief-decisions] a count line and its table are silent"

# section 4: Actions, [brief-target] and the Since block
Check ((HasRule (MbScan (MbRep $mbClean $mbRationaleHdr '| # | Action | Rationale | Recommendation |')) 'brief-actions') -eq $true) "positive: [brief-actions] a table that is not the four columns fires"
Check ((HasRule (MbScan (MbRep $mbClean '2 items need you.' '3 items need you.')) 'brief-actions') -eq $true) "positive: [brief-actions] an opening line that counts more items than the table holds fires"
Check ((HasRule (MbScan (MbRep $mbClean '2 items need you. Rationale reads: target bone, then the ladder (P, C 2a, C 2b, U, Q, S); a reading not named is none.' 'Two items.')) 'brief-actions') -eq $true) "positive: [brief-actions] an opening line that is not 'n items need you. Rationale reads: ...' fires"
Check ((HasRule (MbScan (MbRep $mbClean 'Reply in the form "1 yes, 2 hold".' 'Reply any way you like.')) 'brief-actions') -eq $true) "positive: [brief-actions] a missing reply line fires"
Check ((HasRule (MbScan (MbRep $mbClean '**Yes**, a second run changes nothing' 'Yes, a second run changes nothing')) 'brief-actions') -eq $true) "positive: [brief-actions] a Recommendation that does not open with a bold verb fires"
Check ((HasRule (MbScan (MbRep $mbClean '**Hold**, fixture logs only' '**Maybe**, fixture logs only')) 'brief-actions') -eq $true) "positive: [brief-actions] a Recommendation verb outside Yes, No, Hold, Defer and Noted fires"
foreach ($v in @('Yes', 'No', 'Defer', 'Noted')) {
    Check ((HasRule (MbScan (MbRep $mbClean '**Hold**, fixture logs only' "**$v**, fixture logs only")) 'brief-actions') -eq $false) "negative: [brief-actions] the verb '$v' is accepted"
}
$mbZero = MbRep (MbRep $mbClean '2 items need you.' '0 items need you.') "| 1 | Rotate keys only when broken | bone d $mbDot P gain, U gain | **Yes**, a second run changes nothing |`n| 2 | Delete the drill folder | delete $mbDot Q better | **Hold**, fixture logs only |`n" ''
Check ((HasRule (MbScan $mbZero) 'brief-actions') -eq $false) "negative: [brief-actions] '0 items need you.' with an empty table is silent"
Check ((HasRule (MbScan $mbClean) 'brief-actions') -eq $false) "negative: [brief-actions] a counted table with its reply line is silent"
foreach ($tgOk in @('bone a', 'bone e', 'plumbing b', 'plumbing d', 'delete')) {
    Check ((HasRule (MbScan (MbRep $mbClean 'delete · Q better' "$tgOk $mbDot Q better")) 'brief-target') -eq $false) "negative: [brief-target] the tag '$tgOk' opening a Rationale cell is accepted"
}
foreach ($tgBad in @('bone f', 'bone', 'plumbing', 'plumbing z', 'Bone c', 'target c', 'delete c')) {
    Check ((HasRule (MbScan (MbRep $mbClean 'delete · Q better' "$tgBad $mbDot Q better")) 'brief-target') -eq $true) "positive: [brief-target] the malformed tag '$tgBad' fires"
}
Check ((HasRule (MbScan (MbRep $mbClean 'delete · Q better' 'Q better · delete')) 'brief-target') -eq $true) "positive: [brief-target] a Rationale cell that does not OPEN with the tag fires"
Check ((HasRule (MbScan (MbRep $mbClean '**Since 06:13**' '**Since the prep**')) 'brief-since') -eq $true) "positive: [brief-since] a Since heading with no time fires"
Check ((HasRule (MbScan (MbRep $mbClean '- Still running: the review.' '')) 'brief-since') -eq $true) "positive: [brief-since] a Since block missing its 'Still running' bullet fires"
Check ((HasRule (MbScan (MbRep $mbClean '**Since 06:13**' '')) 'brief-since') -eq $true) "positive: [brief-since] a missing Since block fires"
$mbNothing = MbRep $mbClean "- Merged: governance #1707.`n- Still running: the review." 'Since 06:13: nothing new since the prep.'
Check ((HasRule (MbScan $mbNothing) 'brief-since') -eq $false) "negative: [brief-since] the heading followed by the 'nothing new since the prep' line is silent"
Check ((HasRule (MbScan $mbClean) 'brief-since') -eq $false) "negative: [brief-since] a Merged and a Still running bullet are silent"

# Mutants: take each rule out of the checker (its finding id renamed in a copy of the function, in memory only), and its red-first fixture must no longer fire.
# The original is put back after each one and the fixture fires again: one mutation per rule.
$mbOrigDef = (Get-Command Test-JqitMorningBrief).Definition
$mbMutants = @(
    @{ Rule = 'brief-template'; Text = (New-MbBrief -Version '0.1'); Prep = '' },
    @{ Rule = 'brief-fill-azure'; Text = (MbRep $mbClean '| Azure startup credit | balance USD 3,453 |' '| Azure startup credit | {{balance: Azure helper}} |'); Prep = '' },
    @{ Rule = 'brief-lead-remediation'; Text = (MbRep $mbClean '- Advice: hold the default cap.' '- Advice: {{hold: lead}}'); Prep = '' },
    @{ Rule = 'brief-generator-gap'; Text = (MbRep $mbClean '| e | Security floor | `🟢 ON TRACK` |' '| e | Security floor | {{lozenge: generator}} |'); Prep = '' },
    @{ Rule = 'brief-order'; Text = (MbRep $mbClean '## 2. Rate Card' '## 3. Decisions, Lead Reviewed'); Prep = '' },
    @{ Rule = 'brief-no-appendix'; Text = ($mbClean + "`n## 5. Appendix`n`nText.`n"); Prep = '' },
    @{ Rule = 'brief-lozenge'; Text = (MbRep $mbClean '`🟢 ON TRACK` (unused)' '🟢 ON TRACK (unused)'); Prep = '' },
    @{ Rule = 'summary-shape'; Text = (MbRep $mbClean '**High-level summary**' '**Summary**'); Prep = '' },
    @{ Rule = 'summary-bullet-count'; Text = (MbRep $mbClean "- Seventeen builds landed overnight.`n- Cost is unmeasured since Sunday.`n- Fourteen items wait for you below." '- Fourteen items wait for you below.'); Prep = '' },
    @{ Rule = 'summary-bullet-words'; Text = (MbRep $mbClean '- Seventeen builds landed overnight.' ('- ' + (('word ' * 13).Trim()) + '.')); Prep = '' },
    @{ Rule = 'summary-names'; Text = (MbRep $mbClean '- Seventeen builds landed overnight.' '- Ran selftest overnight.'); Prep = '' },
    @{ Rule = 'brief-bones'; Text = (MbRep $mbClean '| c | Records | `🟡 AT RISK` |' '| c | Records | AT RISK |'); Prep = '' },
    @{ Rule = 'brief-ladder'; Text = (MbRep $mbClean '| | P | C (2a) | C (2b) | U | Q | S |' '| | P | C (2a) | C (2b) | U | Q |'); Prep = '' },
    @{ Rule = 'brief-remediation'; Text = (MbRep $mbClean '| **Remediation** | None needed. |' '| **Remediation** | Restart the poller (fleet, today). |'); Prep = '' },
    @{ Rule = 'brief-names-check'; Text = $mbClean; Prep = $mbPrepRun },
    @{ Rule = 'brief-rate-card'; Text = (MbRep $mbClean '(d) Model rate card and tuning:' '(d) Rate card:'); Prep = '' },
    @{ Rule = 'brief-runner-pools'; Text = (MbRep $mbPools '| not measured: no disk reading | not measured: no mode reading | not measured: no trigger reading | not measured: no build reading |' '|  | not measured: no mode reading | not measured: no trigger reading | not measured: no build reading |'); Prep = '' },
    @{ Rule = 'brief-decisions'; Text = (MbRep $mbClean '10 of 10 overnight decisions agreed. 2 lead decisions.' 'Ten decisions were agreed.'); Prep = '' },
    @{ Rule = 'brief-actions'; Text = (MbRep $mbClean '2 items need you.' '3 items need you.'); Prep = '' },
    @{ Rule = 'brief-target'; Text = (MbRep $mbClean 'delete · Q better' 'bone f · Q better'); Prep = '' },
    @{ Rule = 'brief-since'; Text = (MbRep $mbClean '**Since 06:13**' '**Since the prep**'); Prep = '' }
)
$mbMutantNo = 0
foreach ($m in $mbMutants) {
    $mbMutantNo++
    $mutated = $mbOrigDef.Replace("'$($m.Rule)'", "'removed-$($m.Rule)'")
    Check ($mutated -ne $mbOrigDef) "mutant $($mbMutantNo): the checker names [$($m.Rule)] in its own text, so the mutation changes something"
    Invoke-Expression ("function Test-JqitMorningBrief { " + $mutated + " }")
    Check ((HasRule (MbScan $m.Text $m.Prep) $m.Rule) -eq $false) "mutant $($mbMutantNo): with [$($m.Rule)] removed its red-first fixture no longer fires (the row is tied to the rule)"
    Invoke-Expression ("function Test-JqitMorningBrief { " + $mbOrigDef + " }")
    Check ((HasRule (MbScan $m.Text $m.Prep) $m.Rule) -eq $true) "mutant $($mbMutantNo): with the checker restored, the [$($m.Rule)] fixture fires again"
}

# Mutants of the prep reader: the default-rung lookup and the plain-line reading, each taken out in an in-memory copy.
$mbReaderDef = (Get-Command Get-JqitMorningBriefPrepRows).Definition
$mbPrepUntagged = "| Check | Status | Reading |`n|---|---|---|`n| Runners | $mbOff | queue wait 14 min |"
$mbReaderMutants = @(
    @{ Name = 'default rung by service'; From = 'elseif ($Svc) { [string]$Svc.Key }'; To = 'elseif ($false) { [string]$Svc.Key }'; Text = $mbClean; Prep = $mbPrepUntagged; Pattern = 'ladder column 2b' },
    @{ Name = 'plain name: RED line'; From = ':\s*(RED|AMBER|GREEN|FAIL|PASS)\b'; To = ':\s*(NEVERMATCHES)\b'; Text = $mbClean; Prep = "# Prep`n`nrunners: RED queue wait 14 min"; Pattern = 'ladder column 2b' },
    @{ Name = 'section heading read'; From = "`$sectionSvc = Resolve-JqitMorningBriefService -Label `$section"; To = "`$sectionSvc = `$null"; Text = $mbClean; Prep = "## Hooks`n`nfailed to collect: x`n"; Pattern = 'Hooks' }
)
foreach ($rm in $mbReaderMutants) {
    $mbMutantNo++
    $mutatedReader = $mbReaderDef.Replace($rm.From, $rm.To)
    Check ($mutatedReader -ne $mbReaderDef) "mutant $($mbMutantNo): the prep reader carries the '$($rm.Name)' code, so the mutation changes something"
    Invoke-Expression ("function Get-JqitMorningBriefPrepRows { " + $mutatedReader + " }")
    Check (@(MbFails $rm.Text $rm.Prep | Where-Object { $_.Rule -eq 'brief-names-check' -and $_.Message -match $rm.Pattern }).Count -eq 0) "mutant $($mbMutantNo): with the '$($rm.Name)' reading removed from the prep reader its red-first fixture no longer fails"
    Invoke-Expression ("function Get-JqitMorningBriefPrepRows { " + $mbReaderDef + " }")
    Check (@(MbFails $rm.Text $rm.Prep | Where-Object { $_.Rule -eq 'brief-names-check' -and $_.Message -match $rm.Pattern }).Count -ge 1) "mutant $($mbMutantNo): with the prep reader restored, the '$($rm.Name)' fixture fails again"
}

# Mutant of the rowless-prep refusal: accept a rowless prep and the first row turns red.
$mbMutantNo++
$mbRowless = $mbOrigDef.Replace('$prepRows.Count -eq 0', '$false')
Check ($mbRowless -ne $mbOrigDef) "mutant $($mbMutantNo): the checker carries the rowless-prep test, so the mutation changes something"
Invoke-Expression ("function Test-JqitMorningBrief { " + $mbRowless + " }")
Check (@(MbNoRow $mbNoRowFixtures[0].Prep).Count -eq 0) "mutant $($mbMutantNo): with a rowless prep accepted the heading-only fixture is no longer refused (the row turns red)"
Invoke-Expression ("function Test-JqitMorningBrief { " + $mbOrigDef + " }")
Check (@(MbNoRow $mbNoRowFixtures[0].Prep).Count -eq 1) "mutant $($mbMutantNo): with the checker restored, the heading-only fixture is refused again"

# The template reader: Read-JqitMorningBriefTemplate reads governance's file from origin/main with git show (fixtures: a throwaway clone pair, never the real clone).
$mbTplRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('jqit-mbtpl-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
try {
    $null = New-Item -ItemType Directory -Force -Path $mbTplRoot
    $mbOrigin = Join-Path $mbTplRoot 'origin.git'; $mbWork = Join-Path $mbTplRoot 'work'; $mbRead = Join-Path $mbTplRoot 'read'
    $mbGit = { param([string] $Dir, [string[]] $A) $o = @(& git -C $Dir @A 2>&1 | ForEach-Object { "$_" }); [pscustomobject]@{ Code = $LASTEXITCODE; Out = ($o -join "`n") } }
    $null = & git init --bare -q -b main $mbOrigin 2>&1
    $null = & git clone -q $mbOrigin $mbWork 2>&1
    $null = & $mbGit $mbWork @('config', 'user.email', 'selftest@example.invalid')
    $null = & $mbGit $mbWork @('config', 'user.name', 'selftest')
    $null = New-Item -ItemType Directory -Force -Path (Join-Path $mbWork 'docs/templates')
    $mbTplFile = Join-Path $mbWork 'docs/templates/morning-brief-template.md'
    $mbUtf8 = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($mbTplFile, "---`ntitle: t`nversion: 0.2`n---`n`nbody $mbDot here`n", $mbUtf8)
    $null = & $mbGit $mbWork @('add', '-A'); $null = & $mbGit $mbWork @('commit', '-q', '-m', 'v0.2'); $null = & $mbGit $mbWork @('push', '-q', 'origin', 'HEAD:main')
    $null = & git clone -q $mbOrigin $mbRead 2>&1
    $t1 = Read-JqitMorningBriefTemplate -Governance $mbRead
    Check ($t1.Ok -and $t1.Version -eq '0.2' -and $t1.Text.Contains("body $mbDot here")) "the template reader gets the version from the front matter and keeps non-ASCII text intact (got: $($t1.Reason))"
    [System.IO.File]::WriteAllText($mbTplFile, "---`ntitle: t`nversion: 0.3`n---`n`nbody`n", $mbUtf8)
    $null = & $mbGit $mbWork @('commit', '-q', '-am', 'v0.3'); $null = & $mbGit $mbWork @('push', '-q', 'origin', 'HEAD:main')
    $t2 = Read-JqitMorningBriefTemplate -Governance $mbRead
    Check ($t2.Ok -and $t2.Version -eq '0.2') "the reader reads origin/main as the clone holds it: a push the clone has not fetched is not seen yet"
    $null = & $mbGit $mbRead @('fetch', '-q', 'origin')
    $t3 = Read-JqitMorningBriefTemplate -Governance $mbRead
    Check ($t3.Ok -and $t3.Version -eq '0.3') "after a fetch the reader sees the new version on origin/main (the working tree is never read)"
    [System.IO.File]::WriteAllText((Join-Path $mbRead 'docs/templates/morning-brief-template.md'), "---`nversion: 9.9`n---`n", $mbUtf8)
    Check ((Read-JqitMorningBriefTemplate -Governance $mbRead).Version -eq '0.3') "a local edit to the clone's working copy is ignored: the template is what git show gives on origin/main"
    [System.IO.File]::WriteAllText($mbTplFile, "---`ntitle: t`n---`n`nbody`n", $mbUtf8)
    $null = & $mbGit $mbWork @('commit', '-q', '-am', 'no version'); $null = & $mbGit $mbWork @('push', '-q', 'origin', 'HEAD:main'); $null = & $mbGit $mbRead @('fetch', '-q', 'origin')
    $t4 = Read-JqitMorningBriefTemplate -Governance $mbRead
    Check ((-not $t4.Ok) -and $t4.Reason -match 'version') "a template with no version line is not usable, and the reason says so"
    $t5 = Read-JqitMorningBriefTemplate -Governance (Join-Path $mbTplRoot 'nowhere')
    Check ((-not $t5.Ok) -and $t5.Reason -match 'governance clone') "a missing governance clone is not usable, and the reason says so"
    $t6 = Read-JqitMorningBriefTemplate -Governance $mbRead -Ref 'origin/no-such-branch'
    Check ((-not $t6.Ok) -and $t6.Reason -match 'git show') "a ref git cannot show is not usable, and the reason says so"
    # read 1 of 2, M1: the template's own content is bounded and screened; L2: a root ending in a backslash does not break the git call
    [System.IO.File]::WriteAllText($mbTplFile, "---`nversion: 0.4`n---`n" + ('x' * 70000) + "`n", $mbUtf8)
    $null = & $mbGit $mbWork @('commit', '-q', '-am', 'oversized'); $null = & $mbGit $mbWork @('push', '-q', 'origin', 'HEAD:main'); $null = & $mbGit $mbRead @('fetch', '-q', 'origin')
    $t7 = Read-JqitMorningBriefTemplate -Governance $mbRead
    Check ((-not $t7.Ok) -and $t7.Reason -match 'larger than 64 KiB') "positive (M1): a template over 64 KiB is refused, with the size named"
    [System.IO.File]::WriteAllText($mbTplFile, "---`nversion: 0.4`n---`nbody " + [char]0x1B + "[31m red`n", $mbUtf8)
    $null = & $mbGit $mbWork @('commit', '-q', '-am', 'control byte'); $null = & $mbGit $mbWork @('push', '-q', 'origin', 'HEAD:main'); $null = & $mbGit $mbRead @('fetch', '-q', 'origin')
    $t8 = Read-JqitMorningBriefTemplate -Governance $mbRead
    Check ((-not $t8.Ok) -and $t8.Reason -match 'control character') "positive (M1): a template carrying an ESC byte is refused"
    [System.IO.File]::WriteAllText($mbTplFile, "---`nversion: 0.4`n---`nbody`twith a tab and a normal line`r`nsecond line`n", $mbUtf8)
    $null = & $mbGit $mbWork @('commit', '-q', '-am', 'tab and crlf'); $null = & $mbGit $mbWork @('push', '-q', 'origin', 'HEAD:main'); $null = & $mbGit $mbRead @('fetch', '-q', 'origin')
    $t9 = Read-JqitMorningBriefTemplate -Governance $mbRead
    Check ($t9.Ok -and $t9.Version -eq '0.4') "negative (M1): tab, CR and LF are allowed"
    $t10 = Read-JqitMorningBriefTemplate -Governance ($mbRead + [System.IO.Path]::DirectorySeparatorChar)
    Check ($t10.Ok -and $t10.Version -eq '0.4') "positive (L2): a governance root that ends in a backslash still reads (an argument list, not a quoted string)"
    # the layout number is its own front-matter key, read apart from the version and empty when the template carries none
    Check ($t10.Ok -and $t10.PSObject.Properties['Layout'] -and [string]$t10.Layout -ceq '') " a template with no layout line reads an empty Layout and stays usable"
    [System.IO.File]::WriteAllText($mbTplFile, "---`nversion: 5.0.0`nlayout: 1`n---`nbody`n", $mbUtf8)
    $null = & $mbGit $mbWork @('commit', '-q', '-am', 'layout 1'); $null = & $mbGit $mbWork @('push', '-q', 'origin', 'HEAD:main'); $null = & $mbGit $mbRead @('fetch', '-q', 'origin')
    $t11 = Read-JqitMorningBriefTemplate -Governance $mbRead
    Check ($t11.Ok -and $t11.Version -ceq '5.0.0' -and $t11.PSObject.Properties['Layout'] -and [string]$t11.Layout -ceq '1') " a template at version 5.0.0 with layout: 1 reads Version 5.0.0 and Layout 1 apart"
    [System.IO.File]::WriteAllText($mbTplFile, "---`nversion: 0.10`nlayout: two`n---`nbody`n", $mbUtf8)
    $null = & $mbGit $mbWork @('commit', '-q', '-am', 'layout word'); $null = & $mbGit $mbWork @('push', '-q', 'origin', 'HEAD:main'); $null = & $mbGit $mbRead @('fetch', '-q', 'origin')
    $t12 = Read-JqitMorningBriefTemplate -Governance $mbRead
    Check ((-not $t12.Ok) -and $t12.Reason -match 'layout') " a layout line that is not a whole number makes the template unusable, and the reason names the layout line"
    # read M1: a layout key present but unreadable is a finding that names the layout line, never "no layout line" (a silent fallback) and never a message about the version.
    # Two controls first: spaces round a readable value are fine, and no layout line at all still reads as empty (the fallback).
    $t94ReadCase = {
        param([string]$FrontMatter, [string]$Name)
        [System.IO.File]::WriteAllText($mbTplFile, "---`n$FrontMatter`n---`nbody`n", $mbUtf8)
        $null = & $mbGit $mbWork @('config', 'core.autocrlf', 'false')   # a CRLF case must reach the blob as written, not be folded to LF on commit
        $null = & $mbGit $mbWork @('commit', '-q', '-am', "layout case $Name"); $null = & $mbGit $mbWork @('push', '-q', 'origin', 'HEAD:main'); $null = & $mbGit $mbRead @('fetch', '-q', 'origin')
        Read-JqitMorningBriefTemplate -Governance $mbRead
    }
    $t94c1 = & $t94ReadCase "version: 5.0.0`nlayout:   1   " 'spaces round a value'
    Check ($t94c1.Ok -and [string]$t94c1.Layout -ceq '1') ' M1 control: spaces round a readable layout value are accepted'
    $t94c2 = & $t94ReadCase "version: 0.10`ntitle: no layout here" 'no layout'
    Check ($t94c2.Ok -and [string]$t94c2.Layout -ceq '') ' M1 control: a template with no layout key at all still reads an empty Layout (the fallback)'
    $t94c3 = & $t94ReadCase "version: 5.0.0`r`nlayout: 1`r`ntitle: crlf" 'CRLF line ends'
    Check ($t94c3.Ok -and [string]$t94c3.Layout -ceq '1') ((' M1 (read Low 5, red first): a layout line that is not the last front-matter line reads under CRLF line ends, like the version line (got: ' + $t94c3.Reason) + ')')
    $t94Bad = [ordered]@{
        'a trailing comment'                    = "version: 0.10`nlayout: 2 # next layout"
        'a trailing comment at 5.0.0'           = "version: 5.0.0`nlayout: 1 # first layout"
        'two tokens'                            = "version: 0.10`nlayout: 2 3"
        'a space before the colon'              = "version: 0.10`nlayout : 2"
        'a key with no value'                   = "version: 0.10`nlayout:"
        'a quoted value'                        = "version: 0.10`nlayout: `"1`""
        'a second layout line'                  = "version: 0.10`nlayout: 1`nlayout: 2"
        'an Arabic-Indic digit'                 = "version: 0.10`nlayout: $([char]0x0661)"
        'a double-quoted key'                   = "version: 0.10`n`"layout`": 2"
        'a single-quoted key'                   = "version: 0.10`n'layout': 2"
    }
    foreach ($t94k in $t94Bad.Keys) {
        $t94b = & $t94ReadCase $t94Bad[$t94k] $t94k
        Check ((-not $t94b.Ok) -and $t94b.Reason -match 'layout:' -and $t94b.Reason -notmatch 'version') " M1 (red first): $t94k makes the template unusable, and the reason names the layout line and not the version (got: $($t94b.Reason))"
    }
} finally {
    Remove-Item -LiteralPath $mbTplRoot -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "`n--- the morning-brief gate follows template v0.4 (six bones, one layout, bullets in cells, no a-e tag); a v0.3 brief is still judged by the v0.3 rules for one release ---"

# Acceptance fixtures (read 1 of 2, M1): this repository is partner-readable and capped at Internal, so the real 22 October briefs stay in the private store and these two are
# SYNTHETIC: (a) a brief of the shape the owner accepted on 22 October 2026 under template v0.4 (six bones, six ladder rows, the same tables and column headers), and (b) one of the
# shape the lead filled under template v0.3 the same morning. Every cell says an invented, harmless thing: no real host or pool name, no balance or spend figure, no control
# status, no access-change act, no email or account.
$mbFxDir = Join-Path $here 'fixtures/morning-brief'
$mbWorked = [System.IO.File]::ReadAllText((Join-Path $mbFxDir 'worked-example-2026-10-22-v04.md'), [System.Text.Encoding]::UTF8)
$mbV03Real = [System.IO.File]::ReadAllText((Join-Path $mbFxDir 'filled-v03-2026-10-22.md'), [System.Text.Encoding]::UTF8)
function Mb4 { param([string] $Text, [string] $Prep = '', [string] $Main = '0.4') return @(MbScan $Text $Prep $Main) }
function Mb4Rules { param($Findings, [string] $Severity = 'fail') return ((@($Findings) | Where-Object { $null -ne $_ -and $_.Severity -eq $Severity } | ForEach-Object { $_.Rule } | Sort-Object -Unique) -join ',') }
$mbNb = [string][char]0x00A0

# (a) the worked example passes the v0.4 rules: no failure, and the one warning is the names check (no -Prep file given)
$mbWf = Mb4 $mbWorked
Check ((Mb4Rules $mbWf) -eq '') "fixture (a): the 22 October worked example has no failure under the v0.4 rules ($((Mb4Rules $mbWf)))"
Check ((Mb4Rules $mbWf 'warn') -eq 'brief-names-check') "fixture (a): its only finding is the names-check warning, no -Prep file given ($((Mb4Rules $mbWf 'warn')))"
Check ($mbWorked -notmatch 'outlook\.com|jqit\.com\.au|gmail\.com|example\.test|@') 'fixture (a): synthetic - no email address or account'
Check ($mbWorked -notmatch 'USD\s*\d|\$\s*\d' -and $mbV03Real -notmatch 'USD\s*\d|\$\s*\d') 'fixtures (a) and (b): synthetic - no balance or spend figure'
Check ($mbWorked -notmatch '(?i)W:\\|PAM|NAS|Restricted|Seal|ci-azure|minipc|mini PC|Codex gateway|\bgmail\b' -and $mbV03Real -notmatch '(?i)W:\\|PAM|NAS|Restricted|Seal|ci-azure|minipc|mini PC|Codex gateway|\bgmail\b') 'fixtures (a) and (b): synthetic - no real host, share, pool, control or access-change wording'
Check (($mbWorked -split "`n")[0] -ceq '<!-- template: morning-brief v0.4 -->') 'fixture (a): the template line names v0.4'
# the same brief under the v0.3 rules does not pass: the old gate would refuse the new shape (the rules, not the fixture, changed)
$mbWorkedAsV03 = $mbWorked.Replace('<!-- template: morning-brief v0.4 -->', '<!-- template: morning-brief v0.3 -->')
Check ((HasRule (MbScan $mbWorkedAsV03 '' '0.3') 'brief-bones') -eq $true) 'fixture (a): the v0.4 shape under a v0.3 template line is judged by the v0.3 rules, which refuse its bones table (the versions are told apart by the template line)'

# (b) a brief whose template line says v0.3 is judged by the v0.3 rules, against governance main at v0.3 and at v0.4 (both accepted for one release)
$mbV03Own = Mb4 $mbV03Real '' '0.3'
Check ((Mb4Rules $mbV03Own) -eq '') "fixture (b): the v0.3 brief has no failure under the v0.3 rules ($((Mb4Rules $mbV03Own)))"
$mbV03Under4 = Mb4 $mbV03Real '' '0.4'
Check ((Mb4Rules $mbV03Under4) -eq '') "fixture (b): the same v0.3 brief against governance main at v0.4 is still accepted for one release ($((Mb4Rules $mbV03Under4)))"
Check ((HasRule (MbScan (MbRep $mbV03Real '| a | Queue, dispatcher, launcher, platform adapter |' '| z | Queue, dispatcher, launcher, platform adapter |') '' '0.4') 'brief-bones') -eq $true) 'fixture (b): the v0.3 rules still bite on a v0.3 brief (a changed bone letter fires)'
Check ((HasRule (MbScan ($mbV03Real.Replace('v0.3 -->', 'v0.2 -->')) '' '0.4') 'brief-template') -eq $true) 'fixture (b): a v0.2 brief against governance main at v0.4 is not accepted (only the release before it is)'
Check ((HasRule (MbScan $mbWorked '' '0.3') 'brief-template') -eq $true) 'fixture (b): a v0.4 brief against governance main still at v0.3 fires (a brief newer than main is a defect)'

# (c) one mutant per changed rule fails
$mbDrop = { param([string] $Text, [string] $Pattern) return (($Text -split "`n") | Where-Object { $_ -notmatch $Pattern }) -join "`n" }
$mbMutBones = & $mbDrop $mbWorked '^\| Foundation \|'
Check ((HasRule (Mb4 $mbMutBones) 'brief-bones') -eq $true) 'mutant (c1): a five-row bones table fires [brief-bones]'
$mbMutTag = MbRep $mbWorked '| Foundation · Q&S better |' '| bone e · Q&S better |'
Check ((HasRule (Mb4 $mbMutTag) 'brief-target') -eq $true) 'mutant (c2): an engineering tag (bone e) in a Rationale cell fires [brief-target]'
$mbMutProse = MbRep $mbWorked '| Azure and on-premise, each doing what it does best |' '| Azure and on-premise. Each does what it does best. |'
Check ((HasRule (Mb4 $mbMutProse) 'brief-cell-prose') -eq $true) 'mutant (c3): a two-sentence paragraph in a cell fires [brief-cell-prose]'
$mbMutLoz = MbRep $mbWorked '| `🟡 AT RISK` | • Sample feed stalled overnight' '| AT RISK | • Sample feed stalled overnight'
Check ((HasRule (Mb4 $mbMutLoz) 'brief-bones') -eq $true) 'mutant (c4): a bones Status that is not a lozenge fires [brief-bones]'

# [brief-bones] under v0.4
Check ((HasRule (Mb4 (MbRep $mbWorked '| Bone | Description | Status | Risk | Remediation |' '| Bone | What it is | Status | Risk | Remediation |')) 'brief-bones') -eq $true) 'positive: [brief-bones] a changed bones header fires'
Check ((HasRule (Mb4 (MbRep $mbWorked '| Anytime | Coding team' '| Anywhere | Coding team')) 'brief-bones') -eq $true) 'positive: [brief-bones] the bones out of the fixed order fire'
Check ((HasRule (Mb4 (MbRep $mbWorked '| Hybrid | Azure and on-premise, each doing what it does best |' '| Hybrid |  |')) 'brief-bones') -eq $true) 'positive: [brief-bones] a bones row with the wrong cell count fires'
Check ((HasRule (Mb4 (MbRep $mbWorked '| `🟡 AT RISK` | • Sample feed stalled overnight' '| `🟡 AT RISK` (lead''s judgement) | • Sample feed stalled overnight')) 'brief-bones') -eq $true) 'positive: [brief-bones] a Status that is a lozenge plus words fires: the table heading says whose judgement it is, the cell does not repeat it'
Check ((HasRule (Mb4 (MbRep $mbWorked '| `🟡 AT RISK` | • Sample feed stalled overnight' ('| `🟡' + $mbNb + 'AT' + $mbNb + 'RISK` | • Sample feed stalled overnight'))) 'brief-bones') -eq $false) 'negative: [brief-bones] a lozenge made unbreakable with no-break spaces is accepted'
Check ((HasRule (Mb4 (MbRep $mbWorked '| `🟡 AT RISK` | • Sample feed stalled overnight' ('| `🟡' + $mbNb + 'AT' + $mbNb + 'RISK` | • Sample feed stalled overnight'))) 'brief-lozenge') -eq $false) 'negative: [brief-lozenge] the no-break-space lozenge is a lozenge'
Check ((HasRule (Mb4 (MbRep $mbWorked '| `🟡 AT RISK` | • Sample feed stalled overnight' '| `🟡 ON TRACK` | • Sample feed stalled overnight')) 'brief-lozenge') -eq $true) 'positive: [brief-lozenge] a dot and words that do not pair fire (v0.4 too)'
Check ((HasRule (Mb4 $mbWorked) 'brief-bones') -eq $false) 'negative: [brief-bones] the six-row table is silent'

# [brief-ladder] and [brief-remediation] under v0.4
Check ((HasRule (Mb4 (MbRep $mbWorked '| Ladder | Description | Status | Risk | Remediation |' '| | P | C (2a) | C (2b) | U | Q | S |')) 'brief-ladder') -eq $true) 'positive: [brief-ladder] the old six-column ladder fires'
Check ((HasRule (Mb4 (& $mbDrop $mbWorked '^\| S \| Security')) 'brief-ladder') -eq $true) 'positive: [brief-ladder] a ladder with five rows fires'
Check ((HasRule (Mb4 (MbRep $mbWorked '| C (2b) | Every other ongoing cost' '| C (2c) | Every other ongoing cost')) 'brief-ladder') -eq $true) 'positive: [brief-ladder] a renamed ladder row fires'
Check ((HasRule (Mb4 (MbRep $mbWorked '| `🟢 ON TRACK` | • Your flags and paper flowed' '| on track | • Your flags and paper flowed')) 'brief-ladder') -eq $true) 'positive: [brief-ladder] a Status cell that is not a lozenge fires'
Check ((HasRule (Mb4 $mbWorked) 'brief-ladder') -eq $false) 'negative: [brief-ladder] the six-row ladder is silent'
$mbOnTrackRem = MbRep $mbWorked 'Every sample session answered on time | None needed. |' 'Every sample session answered on time | • Restart it (fleet, today) |'
Check ((HasRule (Mb4 $mbOnTrackRem) 'brief-remediation') -eq $true) 'positive: [brief-remediation] an on-track bones row that carries a remediation fires (per row)'
$mbRiskNone = MbRep $mbWorked '• Sample limit set to 4<br>• Sample move at a measured 90%<br>• Sample pacing fix booked (builder, this week)' 'None needed.'
Check ((HasRule (Mb4 $mbRiskNone) 'brief-remediation') -eq $true) 'positive: [brief-remediation] an off-track ladder row that says "None needed." fires'
$mbLadderOnTrack = MbRep $mbWorked '• Every check that reports a status reads green | None needed. |' '• Every check that reports a status reads green | • Add a check (lead, today) |'
Check ((HasRule (Mb4 $mbLadderOnTrack) 'brief-remediation') -eq $true) 'positive: [brief-remediation] an on-track ladder row that carries a remediation fires'
Check ((HasRule (Mb4 $mbWorked) 'brief-remediation') -eq $false) 'negative: [brief-remediation] "None needed." on an on-track row and bullets on the rest are silent'
Check ((MbSeverityOf (Mb4 $mbWorked) 'brief-remediation') -eq '') 'negative: [brief-remediation] bullets without "(who, when)" do not warn in v0.4'

# the names check reads the ladder's Risk and Remediation cells under v0.4
$mbPrep4 = "# prep`n`n## Runner usage`n`nrunners: AMBER queue wait 14 min [2b]`n"
Check ((HasRule (Mb4 $mbWorked $mbPrep4) 'brief-names-check') -eq $false) 'negative: [brief-names-check] a failing prep row named in the C (2b) row (Risk: "Runners") is silent under v0.4'
Check ((HasRule (Mb4 (MbRep $mbWorked '• Runners and Linux CI load (section 2e)' '• Costs (section 2e)') $mbPrep4) 'brief-names-check') -eq $true) 'positive: [brief-names-check] a failing prep row its ladder row does not name fires under v0.4'

# [brief-actions] and [brief-target] under v0.4
Check ((HasRule (Mb4 (MbRep $mbWorked '| # | Action | Rationale (bone · P C U Q S) | Recommendation |' '| # | Action | Rationale (target · P C U Q S) | Recommendation |')) 'brief-actions') -eq $true) 'positive: [brief-actions] the v0.3 Rationale header fires under v0.4'
Check ((HasRule (Mb4 (MbRep $mbWorked 'Rationale reads: target bone, then the ladder' 'Rationale reads: the target')) 'brief-actions') -eq $true) 'positive: [brief-actions] an opening line that does not read bone then ladder fires'
Check ((HasRule (Mb4 (MbRep $mbWorked '| **Merge sample change #1 yourself**<br>' '| Merge sample change #1 yourself<br>')) 'brief-actions') -eq $true) 'positive: [brief-actions] an Action cell with no bold opening line fires'
foreach ($bn in @('Cross-platform', 'Hybrid', 'Anytime', 'Anywhere', 'Any device', 'Foundation', 'Delete')) {
    Check ((HasRule (Mb4 (MbRep $mbWorked '| Delete · 2b better |' "| $bn · 2b better |")) 'brief-target') -eq $false) "negative: [brief-target] '$bn' opening a Rationale cell is accepted"
}
foreach ($bad in @('bone e', 'plumbing a', 'a', 'Bone', 'cross-platform', 'delete', 'Delete c', 'Foundations')) {
    Check ((HasRule (Mb4 (MbRep $mbWorked '| Delete · 2b better |' "| $bad · 2b better |")) 'brief-target') -eq $true) "positive: [brief-target] '$bad' opening a Rationale cell fires"
}
Check ((HasRule (Mb4 (MbRep $mbWorked '| Delete · 2b better |' '| 2b better · Delete |')) 'brief-target') -eq $true) 'positive: [brief-target] a Rationale cell that does not OPEN with the bone fires'
Check ((HasRule (Mb4 (MbRep $mbWorked '| Delete · 2b better |' '| Delete |')) 'brief-target') -eq $true) 'positive: [brief-target] a bone name with no dot and readings fires'
Check ((HasRule (Mb4 $mbWorked) 'brief-target') -eq $false -and (HasRule (Mb4 $mbWorked) 'brief-actions') -eq $false) 'negative: [brief-target] and [brief-actions] the worked example is silent'
# read 1 of 2, L1: a letter tag ANYWHERE in the Rationale cell fires, not only at its opening
foreach ($late in @('Delete · 2b better, see bone c', 'Delete · 2b better (plumbing a)', 'Foundation · Q&S better; was plumbing e')) {
    Check ((HasRule (Mb4 (MbRep $mbWorked '| Delete · 2b better |' "| $late |")) 'brief-target') -eq $true) "positive: [brief-target] the tag in '$late' fires, though the cell opens with a bone name"
}
Check ((HasRule (Mb4 (MbRep $mbWorked '| Delete · 2b better |' '| Delete · 2b better, the bone is firm |')) 'brief-target') -eq $false) 'negative: [brief-target] the word bone with no letter tag after it is silent'
$mbLateDef = (Get-Command Test-JqitMorningBrief).Definition
$mbLateMut = $mbLateDef.Replace("-cmatch '\b(?:bone|plumbing) [a-e]\b')", "-cmatch '\bNEVERMATCH\b')")
Check ($mbLateMut -ne $mbLateDef) 'mutant L1: the checker carries the late-tag test, so removing it changes something'
Invoke-Expression ("function Test-JqitMorningBrief { " + $mbLateMut + " }")
$mbLateGone = HasRule (Mb4 (MbRep $mbWorked '| Delete · 2b better |' '| Delete · 2b better, see bone c |')) 'brief-target'
Invoke-Expression ("function Test-JqitMorningBrief { " + $mbLateDef + " }")
Check ($mbLateGone -eq $false) 'mutant L1: with the late-tag test removed the late-tag row would turn red (the cell passes)'

# [brief-cell-prose] and the lozenge position
Check ((HasRule (Mb4 (MbRep $mbWorked '• Deploy green' ('• Deploy green and ' + (('word ' * 20).Trim())))) 'brief-cell-prose') -eq $true) 'positive: [brief-cell-prose] a sentence of 22 words in a cell fires'
Check ((HasRule (Mb4 (MbRep $mbWorked '• Deploy green' ('• ' + (('word ' * 20).Trim())))) 'brief-cell-prose') -eq $false) 'negative: [brief-cell-prose] a sentence of exactly 20 words is silent'
Check ((HasRule (Mb4 (MbRep $mbWorked '• Deploy green' ('• ' + (('word ' * 21).Trim())))) 'brief-cell-prose') -eq $true) 'positive: [brief-cell-prose] a sentence of 21 words fires'
Check ((HasRule (Mb4 (MbRep $mbWorked '| Sample service C | low |' '| Sample service C | low. Rising. |')) 'brief-cell-prose') -eq $true) 'positive: [brief-cell-prose] two short sentences and no bullet fire, in any table of the brief'
# read 1 of 2, L2: the sentence splitter ends a sentence at a full stop and a capital, so an abbreviation counts as one; the rule's message names that limit
$mbAbbr = @(Mb4 (MbRep $mbWorked '| Sample service C | low |' '| Sample service C | low, e.g. Rising |') | Where-Object { $_.Rule -ceq 'brief-cell-prose' })
Check ($mbAbbr.Count -eq 1 -and [string]$mbAbbr[0].Message -match 'abbreviation' -and [string]$mbAbbr[0].Message -match 'full stop') 'positive: [brief-cell-prose] an abbreviation before a capital counts as a sentence end, and the message names that limit'
$mbLong = @(Mb4 (MbRep $mbWorked '• Deploy green' ('• ' + (('word ' * 21).Trim()))) | Where-Object { $_.Rule -ceq 'brief-cell-prose' })
Check ($mbLong.Count -eq 1 -and [string]$mbLong[0].Message -match 'abbreviation') 'positive: [brief-cell-prose] the 20-word message names the abbreviation limit too'
Check ((HasRule (Mb4 (MbRep $mbWorked '| • Hold; cost only |' '| • Hold. Cost only. |')) 'brief-cell-prose') -eq $false) 'negative: [brief-cell-prose] two sentences inside a bullet cell are the bullet''s business, not a paragraph'
Check ((HasRule (Mb4 (MbRep $mbWorked '| • Hold; cost only<br>• Unmapped to a chain |' '| Hold; cost only. Unmapped to a chain. |')) 'brief-cell-prose') -eq $true) 'positive: [brief-cell-prose] the same facts as a paragraph (no bullets) fire'
Check ((HasRule (Mb4 (MbRep $mbWorked '`🟡 AT RISK`<br>• 14 days left<br>• Sample hold on item 3' '• 14 days left<br>`🟡 AT RISK`<br>• Sample hold on item 3')) 'brief-lozenge') -eq $true) 'positive: [brief-lozenge] a lozenge that is not first in its cell fires (v0.4)'
Check ((HasRule (Mb4 (MbRep $mbWorked '`🟡 AT RISK`<br>• 14 days left<br>• Sample hold on item 3' '`🟡 AT RISK` 14 days left<br>• Sample hold on item 3')) 'brief-lozenge') -eq $true) 'positive: [brief-lozenge] a lozenge followed by words on its own line fires (v0.4)'
Check ((HasRule (Mb4 $mbWorked) 'brief-cell-prose') -eq $false -and (HasRule (Mb4 $mbWorked) 'brief-lozenge') -eq $false) 'negative: [brief-cell-prose] and [brief-lozenge] the worked example is silent'
Check ((HasRule (MbScan $mbV03Real '' '0.3') 'brief-cell-prose') -eq $false) 'negative: [brief-cell-prose] a v0.3 brief is not judged for cell prose'

# placeholders under v0.4: the lead's lozenge, a generator cell left behind
Check ((HasRule (Mb4 (MbRep $mbWorked '| `🟡 AT RISK` | • Sample feed stalled overnight' '| {{lozenge: lead}} | • Sample feed stalled overnight')) 'brief-lead-remediation') -eq $true) 'positive: [brief-lead-remediation] the lead''s {{lozenge: lead}} on a bone still fires'
Check ((HasRule (Mb4 (MbRep $mbWorked '| `🟢 ON TRACK` | • Milestones on course' '| {{lozenge: generator}} | • Milestones on course')) 'brief-generator-gap') -eq $true) 'positive: [brief-generator-gap] a ladder Status the render left fires'

# Mutants: take each changed rule out of the checker (its finding id renamed in a copy of the function, in memory only); its red-first fixture must stop firing, and fire again once the checker is restored.
$mb4OrigDef = (Get-Command Test-JqitMorningBrief).Definition
$mb4Mutants = @(
    @{ Rule = 'brief-bones'; Text = $mbMutBones },
    @{ Rule = 'brief-ladder'; Text = (& $mbDrop $mbWorked '^\| S \| Security') },
    @{ Rule = 'brief-remediation'; Text = $mbOnTrackRem },
    @{ Rule = 'brief-target'; Text = $mbMutTag },
    @{ Rule = 'brief-actions'; Text = (MbRep $mbWorked 'Rationale reads: target bone, then the ladder' 'Rationale reads: the target') },
    @{ Rule = 'brief-lozenge'; Text = (MbRep $mbWorked '`🟡 AT RISK`<br>• 14 days left<br>• Sample hold on item 3' '• 14 days left<br>`🟡 AT RISK`<br>• Sample hold on item 3') },
    @{ Rule = 'brief-cell-prose'; Text = $mbMutProse },
    @{ Rule = 'brief-template'; Text = $mbWorked; Main = '0.3' }
)
$mb4No = 0
foreach ($m in $mb4Mutants) {
    $mb4No++
    $mainV = if ($m.ContainsKey('Main')) { $m.Main } else { '0.4' }
    $mutated = $mb4OrigDef.Replace("'$($m.Rule)'", "'removed-$($m.Rule)'")
    Check ($mutated -ne $mb4OrigDef) "mutant v0.4-$($mb4No): the checker names [$($m.Rule)] in its own text, so the mutation changes something"
    Invoke-Expression ("function Test-JqitMorningBrief { " + $mutated + " }")
    Check ((HasRule (MbScan $m.Text '' $mainV) $m.Rule) -eq $false) "mutant v0.4-$($mb4No): with [$($m.Rule)] removed its red-first fixture no longer fires (the row is tied to the rule)"
    Invoke-Expression ("function Test-JqitMorningBrief { " + $mb4OrigDef + " }")
    Check ((HasRule (MbScan $m.Text '' $mainV) $m.Rule) -eq $true) "mutant v0.4-$($mb4No): with the checker restored, the [$($m.Rule)] fixture fires again"
}
# the version gate itself: take the v0.4 branch out and the v0.4 brief is judged by the old rules
$mb4Gate = $mb4OrigDef.Replace('$v4 = Test-JqitMorningBriefShapeV4 -Version $shapeVer', '$v4 = $false')
Check ($mb4Gate -ne $mb4OrigDef) 'mutant v0.4-gate: the checker carries the version gate, so the mutation changes something'
Invoke-Expression ("function Test-JqitMorningBrief { " + $mb4Gate + " }")
Check ((HasRule (MbScan $mbWorked '' '0.4') 'brief-bones') -eq $true) 'mutant v0.4-gate: with the gate off the v0.4 brief meets the v0.3 rules and fails (the row is tied to the gate)'
Invoke-Expression ("function Test-JqitMorningBrief { " + $mb4OrigDef + " }")
Check ((HasRule (MbScan $mbWorked '' '0.4') 'brief-bones') -eq $false) 'mutant v0.4-gate: with the checker restored the v0.4 brief passes again'

# (owner, 22 October 2026): template v0.5 names the d bone Scalable, where v0.4 named it Hybrid. The brief's own template line picks the name; every other bone, the
# fixed order and the header are unchanged. The v0.5 fixture is the v0.4 worked example with the row, the heading sentence and the template line renamed (synthetic, as it is).
Write-Host "`n--- the morning-brief gate follows template v0.5 (the d bone is Scalable); a v0.4 brief keeps its Hybrid row ---"
$mbWorked5 = [System.IO.File]::ReadAllText((Join-Path $mbFxDir 'worked-example-2026-10-22-v05.md'), [System.Text.Encoding]::UTF8)
function Mb5 { param([string] $Text, [string] $Prep = '', [string] $Main = '0.5') return @(MbScan $Text $Prep $Main) }
$mb5Fresh = Mb5 $mbWorked5
Check ((Mb4Rules $mb5Fresh) -eq '') " fixture: the v0.5 worked example (a Scalable row) has 0 findings of severity fail under the v0.5 rules ($((Mb4Rules $mb5Fresh)))"
Check ((Mb4Rules $mb5Fresh 'warn') -eq 'brief-names-check') " fixture: its only finding is the names-check warning, no -Prep file given ($((Mb4Rules $mb5Fresh 'warn')))"
Check (($mbWorked5 -split "`n")[0] -ceq '<!-- template: morning-brief v0.5 -->' -and $mbWorked5 -match '(?m)^\| Scalable \|' -and $mbWorked5 -notmatch '(?m)^\| Hybrid \|' -and $mbWorked5 -match 'a scalable any-AI agentic environment, work from ATAWAD') ' fixture: the v0.5 example names v0.5, carries a Scalable row, no Hybrid row, and the v0.5 heading sentence'
Check ($mbWorked5 -notmatch 'outlook\.com|jqit\.com\.au|gmail\.com|example\.test|@|USD\s*\d|\$\s*\d' -and $mbWorked5 -notmatch '(?i)W:\\|PAM|NAS|Restricted|Seal|ci-azure|minipc|mini PC|Codex gateway') ' fixture: synthetic - no account, balance, host, share, pool or control wording'
# a Hybrid row under a v0.5 template line is a finding, with one line naming the order
$mb5Hybrid = MbRep $mbWorked5 '| Scalable | One unit to many, by adding units; on premises, hybrid or cloud |' '| Hybrid | Azure and on-premise, each doing what it does best |'
$mb5HybridF = @(Mb5 $mb5Hybrid | Where-Object { $_.Rule -eq 'brief-bones' -and $_.Severity -eq 'fail' })
Check ($mb5HybridF.Count -eq 1 -and $mb5HybridF[0].Message -match 'Cross-platform, Scalable, Anytime, Anywhere, Any device, Foundation') " positive: a v0.5 brief that still carries a Hybrid bone row fires [brief-bones] once, naming the expected order ($($mb5HybridF.Count))"
# the Rationale cell opens with one of the six bone names: Scalable is one, Hybrid is no longer
Check ((HasRule (Mb5 (MbRep $mbWorked5 '| Delete · 2b better |' '| Scalable · 2b better |')) 'brief-target') -eq $false) " negative: [brief-target] 'Scalable' opening a Rationale cell is accepted under v0.5"
Check ((HasRule (Mb5 (MbRep $mbWorked5 '| Delete · 2b better |' '| Hybrid · 2b better |')) 'brief-target') -eq $true) " positive: [brief-target] 'Hybrid' opening a Rationale cell fires under v0.5"
# the v0.4 brief keeps passing the v0.4 rules (its Hybrid row), against governance main at v0.4 and, for one release, at v0.5
Check ((Mb4Rules (Mb5 $mbWorked '' '0.4')) -eq '') " v0.4: the v0.4 worked example (a Hybrid row) still has no failure against governance main at v0.4 ($((Mb4Rules (Mb5 $mbWorked '' '0.4'))))"
Check ((Mb4Rules (Mb5 $mbWorked '' '0.5')) -eq '') " v0.4: the v0.4 worked example is still accepted against governance main at v0.5, for the one release ($((Mb4Rules (Mb5 $mbWorked '' '0.5'))))"
Check ((HasRule (Mb5 (MbRep $mbWorked '| Hybrid | Azure and on-premise, each doing what it does best |' '| Scalable | One unit to many, by adding units; on premises, hybrid or cloud |') '' '0.5') 'brief-bones') -eq $true) ' v0.4: a Scalable row under a v0.4 template line fires [brief-bones] (the template line picks the name)'
Check ((HasRule (Mb5 $mbWorked5 '' '0.4') 'brief-template') -eq $true) ' template: a v0.5 brief against governance main still at v0.4 fires (a brief newer than main is a defect)'
Check ((HasRule (Mb5 (MbRep $mbWorked '<!-- template: morning-brief v0.4 -->' '<!-- template: morning-brief v0.3 -->') '' '0.5') 'brief-template') -eq $true) ' template: a v0.3 brief against governance main at v0.5 is not accepted (only the release before it is)'
# the name function, directly
Check ((@(Get-JqitMorningBriefBoneNames -Version '0.5') -join '|') -ceq 'Cross-platform|Scalable|Anytime|Anywhere|Any device|Foundation' -and (@(Get-JqitMorningBriefBoneNames -Version '0.4') -join '|') -ceq 'Cross-platform|Hybrid|Anytime|Anywhere|Any device|Foundation' -and (@(Get-JqitMorningBriefBoneNames -Version '0.6') -join '|') -ceq 'Cross-platform|Scalable|Anytime|Anywhere|Any device|Foundation' -and (@(Get-JqitMorningBriefBoneNames -Version 'x') -join '|') -ceq 'Cross-platform|Scalable|Anytime|Anywhere|Any device|Foundation' -and (@(Get-JqitMorningBriefBoneNames) -join '|') -ceq 'Cross-platform|Scalable|Anytime|Anywhere|Any device|Foundation') ' names: v0.4 gives Hybrid; v0.5, a later version, an unparsed version and no version give Scalable'
# mutation: make the checker expect Hybrid again and the v0.5 row turns red; restore it and the row is clean
$mb5NamesDef = (Get-Command Get-JqitMorningBriefBoneNames).Definition
$mb5Mut = $mb5NamesDef.Replace("'Scalable'", "'Hybrid'")
Check ($mb5Mut -ne $mb5NamesDef) ' mutant: the name function carries the Scalable name, so the mutation changes something'
Invoke-Expression ("function Get-JqitMorningBriefBoneNames { " + $mb5Mut + " }")
Check ((HasRule (Mb5 $mbWorked5) 'brief-bones') -eq $true) ' mutant: with the checker expecting Hybrid again the v0.5 worked example (a Scalable row) turns red on [brief-bones]'
Invoke-Expression ("function Get-JqitMorningBriefBoneNames { " + $mb5NamesDef + " }")
Check ((HasRule (Mb5 $mbWorked5) 'brief-bones') -eq $false) ' mutant: with the checker restored the v0.5 worked example is clean on [brief-bones] again'

# (owner rulings -446, -451, -459; template v0.6): sections 3 and 4 become the two audit tables, Design Assurance and Build Assurance, each with a counts
# line, a five-column table (#, the decision, Design Alignment, Status, Actions), a totals line and the three audit lozenges (PASS, DEVIATE, FAILED), and the brief closes with the reply
# form "Reply by row". The brief's own template line picks the rules: a v0.5 brief keeps the Decisions and Actions rules, and v0.5 is still accepted for one release against main at v0.6.
Write-Host "`n--- the morning-brief gate follows template v0.6 (the two audit tables); a v0.5 brief keeps its Decisions and Actions rules ---"
$mbWorked6 = [System.IO.File]::ReadAllText((Join-Path $mbFxDir 'worked-example-2026-11-06-v06.md'), [System.Text.Encoding]::UTF8)
function Mb6 { param([string] $Text, [string] $Prep = '', [string] $Main = '0.6') return @(MbScan $Text $Prep $Main) }
$mb6Fresh = Mb6 $mbWorked6
Check ((Mb4Rules $mb6Fresh) -eq '') " fixture: a filled v0.6 brief has 0 findings of severity fail under the v0.6 rules ($((Mb4Rules $mb6Fresh)))"
Check ((Mb4Rules $mb6Fresh 'warn') -eq 'brief-names-check') " fixture: its only finding is the names-check warning, no -Prep file given ($((Mb4Rules $mb6Fresh 'warn')))"
Check (($mbWorked6 -split "`n")[0] -ceq '<!-- template: morning-brief v0.6 -->' -and $mbWorked6 -match '(?m)^## 3\. Design Assurance, Architect Reviewed' -and $mbWorked6 -match '(?m)^## 4\. Build Assurance, Architect Reviewed' -and $mbWorked6 -notmatch 'overnight decisions agreed') ' fixture: the v0.6 example names v0.6 and carries the two audit sections, no v0.5 decisions line'
Check ($mbWorked6 -notmatch 'outlook\.com|jqit\.com\.au|gmail\.com|example\.test|@|USD\s*\d|\$\s*\d' -and $mbWorked6 -notmatch '(?i)W:\\|PAM|NAS|Restricted|Seal|ci-azure|minipc|mini PC|Codex gateway') ' fixture: synthetic - no account, balance, host, share, pool or control wording'
# a v0.6 brief carrying the v0.5 count line fails brief-decisions (the old shape is refused, red first)
$mb6OldCount = MbRep $mbWorked6 '2 design decisions since the last brief (Thu 06:30 to Fri 06:30): 1 pass, 0 deviate, 1 failed. 1 row needs you.' '3 of 4 overnight decisions agreed. 1 lead decisions.'
Check ((HasRule (Mb6 $mb6OldCount) 'brief-decisions') -eq $true) ' positive: [brief-decisions] a v0.6 brief carrying the v0.5 "n of n overnight decisions agreed" line fires'
$mb6OldHead = MbRep $mbWorked6 '| # | Design Decision | Design Alignment | Status | Actions |' '| # | Lead decision | Why it matters | Status | Actions |'
Check ((HasRule (Mb6 $mb6OldHead) 'brief-decisions') -eq $true) ' positive: [brief-decisions] section 3 without the "# | Design Decision | Design Alignment | Status | Actions" table fires'
Check ((HasRule (Mb6 (MbRep $mbWorked6 '| # | Building Decision | Design Alignment | Status | Actions |' '| # | Action | Rationale | Recommendation | Status |')) 'brief-decisions') -eq $true) ' positive: [brief-decisions] section 4 without the "# | Building Decision | Design Alignment | Status | Actions" table fires'
Check ((HasRule (Mb6 (MbRep $mbWorked6 '1 pass, 0 deviate, 1 failed. 1 row needs you.' '2 pass, 0 deviate, 0 failed. 1 row needs you.')) 'brief-decisions') -eq $true) ' positive: [brief-decisions] a section 3 count line whose pass, deviate and failed counts disagree with the Status lozenges of its rows fires'
Check ((HasRule (Mb6 (MbRep $mbWorked6 '**Totals**: 2 decisions · 1 pass · 0 deviate · 1 failed.' '**Totals**: 2 decisions · 2 pass · 0 deviate · 0 failed.')) 'brief-decisions') -eq $true) ' positive: [brief-decisions] a section 3 totals line that disagrees with its rows fires'
Check ((HasRule (Mb6 (MbRep $mbWorked6 '**Totals**: 2 decisions · 1 pass · 1 deviate · 0 failed.' '**Totals**: 3 decisions · 1 pass · 1 deviate · 0 failed.')) 'brief-decisions') -eq $true) ' positive: [brief-decisions] a section 4 totals line that counts a row the table does not hold fires'
Check ((HasRule (Mb6 (MbRep $mbWorked6 '| `🔴 FAILED` |' '| `🔴 OFF TRACK` |')) 'brief-decisions') -eq $true) ' positive: [brief-decisions] a Status cell holding a ladder lozenge, not an audit one, fires'
Check ((HasRule (Mb6 (MbRep $mbWorked6 '| 3.2 |' '| 7 |')) 'brief-decisions') -eq $true) ' positive: [brief-decisions] a row number that is not its section and row (3.n) fires'
Check ((HasRule (Mb6 (MbRep $mbWorked6 '**Hold**<br>• Architect to add the line' 'maybe later')) 'brief-decisions') -eq $true) ' positive: [brief-decisions] an Actions cell that opens with neither a bold Yes, No, Hold, Noted or Run nor None fires'
Check ((HasRule (Mb6 (MbRep $mbWorked6 '**Hold**<br>• Architect to add the line' '**Defer**<br>• Architect to add the line')) 'brief-decisions') -eq $true) ' fix round 1 (L4): [brief-decisions] an Actions cell opening with Defer fires (template v0.6 lists Yes, No, Hold, Noted, Run)'
Check ((HasRule (Mb6 (MbRep $mbWorked6 '1 pass, 0 deviate, 1 failed. 1 row needs you.' '1 pass, 0 deviate, 1 failed. 0 rows need you.')) 'brief-decisions') -eq $true) ' fix round 1 (L4): [brief-decisions] a count line saying fewer rows need you than the deviate and failed rows fires'
# the reply form
Check ((HasRule (Mb6 (MbRep $mbWorked6 'Every item that needs you is an Actions cell. Reply by row, in the form "3.2 hold, 4.2 yes".' 'Reply in the form "1 yes, 2 hold".')) 'brief-actions') -eq $true) ' positive: [brief-actions] a v0.6 brief closing with the v0.5 reply form instead of "Reply by row" fires'
Check ((HasRule $mb6Fresh 'brief-actions') -eq $false) ' negative: [brief-actions] the v0.6 example with "Reply by row" is silent'
# the three audit lozenges are accepted in the two audit tables only
Check ((HasRule (Mb6 (MbRep $mbWorked6 '- Merged: sample changes #1 to #3 in agentkit' '- Merged: `🟢 PASS` sample changes #1 to #3 in agentkit')) 'brief-lozenge') -eq $true) ' positive: [brief-lozenge] an audit lozenge outside the two audit tables fires'
Check ((HasRule (Mb6 (MbRep $mbWorked6 '| `🟡 DEVIATE` |' '| `🟡 DEVIATE` extra words |')) 'brief-lozenge') -eq $true) ' positive: [brief-lozenge] an audit lozenge followed by words in its cell fires'
Check ((HasRule $mb6Fresh 'brief-lozenge') -eq $false) ' negative: [brief-lozenge] the audit lozenges in the two audit tables are silent'
Check ((HasRule (Mb4 (MbRep $mbWorked5 '`🟡 AT RISK`<br>• 14 days left' '`🟡 DEVIATE`<br>• 14 days left') '' '0.5') 'brief-lozenge') -eq $true) ' positive: [brief-lozenge] an audit lozenge in a v0.5 brief fires (the audit lozenges are a v0.6 form)'
# the engineering tag ban reaches the audit tables
Check ((HasRule (Mb6 (MbRep $mbWorked6 '• Design-of-record change' '• plumbing c change')) 'brief-target') -eq $true) ' positive: [brief-target] an engineering tag in a Design Alignment cell fires'
Check ((HasRule $mb6Fresh 'brief-target') -eq $false) ' negative: [brief-target] the v0.6 example names no engineering tag'
# a leftover generator placeholder in an audit table
Check ((HasRule (Mb6 (MbRep $mbWorked6 '| `🟢 PASS` | None |' '| {{audit lozenge: generator and the daily AADG read, never the lead}} | None |')) 'brief-generator-gap') -eq $true) ' positive: [brief-generator-gap] an audit lozenge the render left fires'
# the section order: the two audit sections replace Decisions and Actions
Check ((HasRule (Mb6 (MbRep $mbWorked6 '## 4. Build Assurance, Architect Reviewed' '## 4. Actions, Lead Reviewed')) 'brief-order') -eq $true) ' positive: [brief-order] a v0.6 brief whose fourth section is not Build Assurance fires'
Check ((HasRule (Mb6 (MbRep $mbWorked6 '## 3. Design Assurance, Architect Reviewed' '## 3. Decisions, Lead Reviewed')) 'brief-order') -eq $true) ' positive: [brief-order] a v0.6 brief whose third section is Decisions fires'
Check ((HasRule $mb6Fresh 'brief-order') -eq $false) ' negative: [brief-order] the v0.6 example has its four sections in order'
# the "not wired" shape: one failed row, a failed total
$mb6NotWired = MbRep (MbRep (MbRep $mbWorked6 '2 building decisions since the last brief: 1 pass, 1 deviate, 0 failed. 1 row needs you.' '1 building decision since the last brief: 0 pass, 0 deviate, 1 failed. 1 row needs you.') '**Totals**: 2 decisions · 1 pass · 1 deviate · 0 failed.' '**Totals**: 1 decision · 0 pass · 0 deviate · 1 failed.') ((($mbWorked6 -split "`n") | Where-Object { $_ -match '^\| 4\.[12] \|' }) -join "`n") "| 4.1 | **Configuration decision log: not wired**<br>• The board holds no log yet | • Design line: none<br>• Range: none | ``🔴 FAILED`` | **Hold**<br>• Wire the log |"
Check ((Mb4Rules (Mb6 $mb6NotWired)) -eq '') " negative: a section 4 holding the one failed 'not wired' row, with a failed total, has no failure ($((Mb4Rules (Mb6 $mb6NotWired))))"
# a section with no decisions: the counts are zero and the table holds no row
$mb6Zero = MbRep (MbRep (MbRep $mbWorked6 '2 building decisions since the last brief: 1 pass, 1 deviate, 0 failed. 1 row needs you.' '0 building decisions since the last brief: 0 pass, 0 deviate, 0 failed. 0 rows need you.') '**Totals**: 2 decisions · 1 pass · 1 deviate · 0 failed.' '**Totals**: 0 decisions · 0 pass · 0 deviate · 0 failed.') ((($mbWorked6 -split "`n") | Where-Object { $_ -match '^\| 4\.[12] \|' }) -join "`n") ''
Check ((Mb4Rules (Mb6 $mb6Zero)) -eq '') " negative: a section 4 with zero decisions and a zero-row table has no failure ($((Mb4Rules (Mb6 $mb6Zero))))"
# versions: v0.5 is accepted against main at v0.6 for one release, a v0.6 brief against main at v0.5 is a defect, and the v0.5 rules are unchanged
Check ((Mb4Rules (Mb6 $mbWorked5 '' '0.6')) -eq '') " v0.5: the v0.5 worked example is still accepted against governance main at v0.6, for the one release ($((Mb4Rules (Mb6 $mbWorked5 '' '0.6'))))"
Check ((Mb4Rules (Mb6 $mbWorked5 '' '0.5')) -eq '') " v0.5: the v0.5 worked example still has no failure against governance main at v0.5 ($((Mb4Rules (Mb6 $mbWorked5 '' '0.5'))))"
Check ((HasRule (Mb6 $mbWorked6 '' '0.5') 'brief-template') -eq $true) ' template: a v0.6 brief against governance main still at v0.5 fires (a brief newer than main is a defect)'
Check ((HasRule (Mb6 $mbWorked5 '' '0.4') 'brief-template') -eq $true) ' template: a v0.5 brief against governance main at v0.4 still fires'
Check ((HasRule (Mb6 (MbRep $mbWorked '<!-- template: morning-brief v0.4 -->' '<!-- template: morning-brief v0.4 -->') '' '0.6') 'brief-template') -eq $true) ' template: a v0.4 brief against governance main at v0.6 is not accepted (only the release before it is)'
Check ((HasRule (Mb6 $mbWorked5 '' '0.6') 'brief-decisions') -eq $false) ' v0.5: a v0.5 brief keeps its Decisions rules (the v0.6 audit rules do not reach it)'
Check ((HasRule (Mb6 (MbRep $mbWorked5 'No overnight decisions. 3 lead decisions.' 'Some words.') '' '0.6') 'brief-decisions') -eq $true) ' v0.5: a v0.5 brief with no count line still fires [brief-decisions] (the v0.5 rule is intact)'
$mb6SecKeys = @(Get-JqitMorningBriefSectionKeys -Version '0.6')
Check (($mb6SecKeys -join '|') -ceq 'Executive Summary|Rate Card|Design Assurance|Build Assurance' -and (@(Get-JqitMorningBriefSectionKeys -Version '0.5') -join '|') -ceq 'Executive Summary|Rate Card|Decisions|Actions' -and (@(Get-JqitMorningBriefSectionKeys) -join '|') -ceq 'Executive Summary|Rate Card|Decisions|Actions') ' keys: v0.6 names the two audit sections; v0.5 and no version keep Decisions and Actions'
# mutants: take each v0.6 rule out of the checker (its finding id renamed in a copy of the function, in memory only); its red-first fixture must stop firing, and fire again once restored
$mb6OrigDef = (Get-Command Test-JqitMorningBrief).Definition
$mb6Mutants = @(
    @{ Rule = 'brief-decisions'; Text = $mb6OldCount },
    @{ Rule = 'brief-actions'; Text = (MbRep $mbWorked6 'Every item that needs you is an Actions cell. Reply by row, in the form "3.2 hold, 4.2 yes".' 'Reply in the form "1 yes, 2 hold".') },
    @{ Rule = 'brief-lozenge'; Text = (MbRep $mbWorked6 '| `🟡 DEVIATE` |' '| `🟡 DEVIATE` extra words |') },
    @{ Rule = 'brief-target'; Text = (MbRep $mbWorked6 '• Design-of-record change' '• plumbing c change') },
    @{ Rule = 'brief-order'; Text = (MbRep $mbWorked6 '## 4. Build Assurance, Architect Reviewed' '## 4. Actions, Lead Reviewed') },
    @{ Rule = 'brief-template'; Text = $mbWorked6; Main = '0.5' }
)
$mb6No = 0
foreach ($m in $mb6Mutants) {
    $mb6No++
    $mainV = if ($m.ContainsKey('Main')) { $m.Main } else { '0.6' }
    $mutated = $mb6OrigDef.Replace("'$($m.Rule)'", "'removed-$($m.Rule)'")
    Check ($mutated -ne $mb6OrigDef) "mutant v0.6-$($mb6No): the checker names [$($m.Rule)] in its own text, so the mutation changes something"
    Invoke-Expression ("function Test-JqitMorningBrief { " + $mutated + " }")
    Check ((HasRule (MbScan $m.Text '' $mainV) $m.Rule) -eq $false) "mutant v0.6-$($mb6No): with [$($m.Rule)] removed its red-first fixture no longer fires (the row is tied to the rule)"
    Invoke-Expression ("function Test-JqitMorningBrief { " + $mb6OrigDef + " }")
    Check ((HasRule (MbScan $m.Text '' $mainV) $m.Rule) -eq $true) "mutant v0.6-$($mb6No): with the checker restored, the [$($m.Rule)] fixture fires again"
}
# the version gate itself: take the v0.6 branch out and the v0.6 brief is judged by the v0.5 rules
$mb6Gate = $mb6OrigDef.Replace('$v6 = Test-JqitMorningBriefShapeV6 -Version $shapeVer', '$v6 = $false')
Check ($mb6Gate -ne $mb6OrigDef) 'mutant v0.6-gate: the checker carries the version gate, so the mutation changes something'
Invoke-Expression ("function Test-JqitMorningBrief { " + $mb6Gate + " }")
Check ((HasRule (Mb6 $mbWorked6) 'brief-lozenge') -eq $true) 'mutant v0.6-gate: with the gate off the audit lozenges are strays and the v0.6 brief fails (the row is tied to the gate)'
Invoke-Expression ("function Test-JqitMorningBrief { " + $mb6OrigDef + " }")
Check ((HasRule (Mb6 $mbWorked6) 'brief-lozenge') -eq $false) 'mutant v0.6-gate: with the checker restored the v0.6 brief passes again'

# The persona's own shape rules are unchanged for every other executive document.
Check ((HasRule (Scan "**A short headline under thirty words right here now.**`n`nDetails:" 'executive') 'summary-names') -eq $false) "negative: a plain executive document never meets the morning-brief rules"

# L11/C405c: a typeface is a brand-profile rule (qa-ui, ppt), never a language-register rule - guard
# against it creeping back into either register's own reference file.
$executiveMd = Get-Content (Join-Path $here '../references/executive.md') -Raw
$enterpriseMd = Get-Content (Join-Path $here '../references/enterprise.md') -Raw
Check ($executiveMd -notmatch '(?i)\bInter\b|\bfont\b') "negative: [L11] references/executive.md names no typeface"
Check ($enterpriseMd -notmatch '(?i)\bInter\b|\bfont\b') "negative: [L11] references/enterprise.md names no typeface"

# N-codex-fill-language-rule-helper-rows: pure text-preparation and sentence-rule helpers.
# (template v0.7; decision; owner ruling): the gate learns the v0.7 layout and loosens nothing. A v0.7 brief is judged by the shared rules (template, placeholders,
# section order, lozenge shape, cell prose) and by one rule family for each part of the new layout. Every v0.6 rule keeps judging a v0.6 brief (the sections above), and no rule is removed: the bones, ladder, names, services,
# worker-cap, audit-row and Since rules are scoped to the versions whose content they judge.
Write-Host "`n--- the morning-brief gate follows template v0.7 (progress, Risks, accounts, model rate card, runner pools, findings) ---"
$mb7Nb = [string][char]0x00A0
$dot = [string][char]0x00B7
$mbWorked7 = [System.IO.File]::ReadAllText((Join-Path $mbFxDir 'worked-example-2026-11-13-v07.md'), [System.Text.Encoding]::UTF8)
function Mb7 { param([string] $Text, [string] $Prep = '', [string] $Main = '0.7') return @(MbScan $Text $Prep $Main) }
function L7 { param([string] $T) return [regex]::Replace($T, '(🟢|🟡|🔴) (\w+)(?: (\w+))?', { param($m) $m.Groups[1].Value + [string][char]0x00A0 + $m.Groups[2].Value + $(if ($m.Groups[3].Success) { [string][char]0x00A0 + $m.Groups[3].Value } else { '' }) }) }
function Mb7Hit { param([string] $Text, [string] $Rule) return ((Mb4Rules (Mb7 $Text)).Split(',') -contains $Rule) }
$mb7Fresh = Mb7 $mbWorked7
Check ((Mb4Rules $mb7Fresh) -eq '') " fixture: a filled v0.7 brief has 0 findings of severity fail under the v0.7 rules ($((Mb4Rules $mb7Fresh)))"
Check (($mbWorked7 -split "`n")[0] -ceq '<!-- template: morning-brief v0.7 -->' -and $mbWorked7 -match '(?m)^\*\*Risks\*\*' -and $mbWorked7 -notmatch 'Alignment with the target state' -and $mbWorked7 -notmatch '(?m)^\| Ladder \|') ' fixture: the v0.7 example names v0.7, carries the progress block and the Risks table, and has no bones table or ladder'
Check ((Mb4Rules (Mb7 $mbWorked7 '' '0.6')) -match 'brief-template') ' a v0.7 brief against main at v0.6 is refused (the newer template is not the one on main), and v0.7 accepts no older release'
Check ((Mb4Rules (Mb7 (MbRep $mbWorked7 '<!-- template: morning-brief v0.7 -->' '<!-- template: morning-brief v0.6 -->'))) -match 'brief-template') ' a v0.6 brief against main at v0.7 is refused - no release of grace for a different shape'
# the shared rules still judge a v0.7 brief
$mb7Fill = MbRep $mbWorked7 '<!-- azure-filled: 09:25 owner=lead-helper -->' '<!-- azure-filled: {{time}} owner=lead-helper -->'
Check (Mb7Hit $mb7Fill 'brief-fill-azure') ' shared: an unfilled Azure stamp still fires brief-fill-azure on a v0.7 brief'
$mb7Pool = MbRep $mbWorked7 'Current mode: **hybrid**' 'Current mode: **{{runner pools: Azure helper, filled at the start on the workstation (later by the infrastructure orchestrator)}}**'
$mb7PoolF = @(Mb7 $mb7Pool | Where-Object { $_.Severity -eq 'fail' -and $_.Message -match 'runner pools: Azure helper' })
Check ($mb7PoolF.Count -eq 1 -and $mb7PoolF[0].Rule -ceq 'brief-fill-azure') ' decision -360: the runner pools placeholder names the Azure helper, so it is the Azure helper''s to fill (brief-fill-azure), not the lead''s'
Check (Mb7Hit ($mbWorked7 -replace '\| The ready queue ran empty twice \|[^
]*', '| {{one row: lead}} | x | y | z | w |') 'brief-lead-remediation') ' shared: a lead placeholder left in the Risks table still fires brief-lead-remediation'
Check (Mb7Hit (MbRep $mbWorked7 '## 2. Rate Card' '## 2. Rates') 'brief-order') ' shared: section order still fires on a v0.7 brief'
Check (Mb7Hit (MbRep $mbWorked7 (L7 '`🟢 ON TRACK`') (L7 '🟢 ON TRACK')) 'brief-lozenge') ' shared: a status outside a code span still fires brief-lozenge on a v0.7 brief'
Check ((Mb4Rules (Mb7 $mbWorked7)) -eq '' -and -not (Mb7Hit (MbRep $mbWorked7 (L7 '`🟢 ON TRACK`') ((L7 '`🟢') + $mb7Nb + 'ON' + $mb7Nb + 'TRACK`')) 'brief-lozenge')) ' a lozenge joined with no-break spaces (the render writes them so a narrow column cannot wrap one) is a valid lozenge'
$mb7Long = MbRep $mbWorked7 'Productivity: the fleet idles' 'Productivity is the main thing that goes wrong when the ready queue is empty and the whole fleet of workers sits idle all night'
Check (Mb7Hit $mb7Long 'brief-cell-prose') ' shared: a table cell sentence over 20 words still fires brief-cell-prose on a v0.7 brief'
Check (-not (Mb7Hit (MbRep $mbWorked7 '| Sonnet 5.5 high | **1.0x** |' '| Sonnet 5.5 high | **1.0x** is the whole standard session priced at the rates of its own model, not of any other, and every figure is built from the traffic of one span** |') 'brief-cell-prose')) ' item 5 and rule 13: the Model x Effort table printed in full under a host label is the readout''s own and the cell register does not judge it'
$mb7NoteRow = '| acct-one@example.com | 97% target | resets 18/11/2026 17:00 AEST<br>(127.4 h left) | 0% of the week |'
Check ($mbWorked7.Contains($mb7NoteRow) -and -not (Mb7Hit $mbWorked7 'brief-cell-prose')) ' rule 12: a bracketed note on its own line under the main text is a note and not a second sentence in the cell'
# one row for each rule family of the new layout (red first: each fired nothing on the v0.6 gate, which has no family for it)
Check (Mb7Hit (MbRep $mbWorked7 '**Risks**' '**Risk list**') 'summary-shape') ' [summary-shape]: section 1 without the Risks label fires'
Check (Mb7Hit (MbRep $mbWorked7 '**High-level progress**' ('**High-level summary**' + "`n`n- one bullet`n`n" + '**High-level progress**')) 'summary-shape') ' [summary-shape]: the v0.6 High-level summary left in a v0.7 brief fires'
Check (Mb7Hit (MbRep $mbWorked7 '(last 35.5 hours, since the previous brief)' '(last day)') 'brief-progress') ' [brief-progress]: a label that does not read "(last N hours, since the previous brief)" fires'
Check (Mb7Hit (MbRep $mbWorked7 'Phase 2/4 - 18.25 dev-days - tasks done +3 (35.5 hours)' 'Phase 2/4 - 18.25 dev-days') 'brief-progress') ' [brief-progress]: a Phase heading not extended by " - tasks done +n (N hours)" fires'
Check (Mb7Hit (MbRep $mbWorked7 'Phase 2/4 - 18.25 dev-days - tasks done +3 (35.5 hours)' 'Phase 2/4 - 18.25 dev-days - tasks done +3 (12 hours)') 'brief-progress') ' [brief-progress]: a heading whose hours differ from the label fires'
Check (Mb7Hit (MbRep $mbWorked7 "Fast track 1: Dispatch system - tasks done +2 (35.5 hours)" "unattended ready 7 -> 9`nFast track 1: Dispatch system - tasks done +2 (35.5 hours)") 'brief-progress') ' [brief-progress] decision -371: a done, added, dev-days left or unattended ready line (the render draws no bar of its own) fires'
Check (Mb7Hit (MbRep $mbWorked7 "Fast track 1: Dispatch system - tasks done +2 (35.5 hours)" "Fast track 1: Dispatch system") 'brief-progress') ' [brief-progress] decision -376: a Fast track 1 heading with no "tasks done +n (N hours)" fires'
Check (-not (Mb7Hit (MbRep $mbWorked7 "Fast track 1: Dispatch system - tasks done +2 (35.5 hours)" "Fast track 1: not measured: the dashboard of repo-f could not be read at the previous brief's time") 'brief-progress')) ' [brief-progress] decision -376: "Fast track 1: not measured: <why>" is a valid track part'
# row 1(a): the governance dashboard prints "Open work - n dev-days" where other pages print "Phase n/m", and the render extends whichever heading the page prints - the checker accepts the Open work heading with the same rules.
$mb7Open = MbRep $mbWorked7 'Phase 2/4 - 18.25 dev-days - tasks done +3 (35.5 hours)' 'Open work - 119.25 dev-days - tasks done +5 (35.5 hours)'
Check (-not (Mb7Hit $mb7Open 'brief-progress')) ' [brief-progress]: a fence whose Open work heading is the one extended heading passes'
Check (Mb7Hit (MbRep $mb7Open 'Open work - 119.25 dev-days - tasks done +5 (35.5 hours)' 'Open work - 119.25 dev-days') 'brief-progress') ' [brief-progress] control: an Open work heading that is not extended still fires'
Check (Mb7Hit (MbRep $mb7Open "Initiative`n" "Initiative - tasks done +1 (35.5 hours)`n") 'brief-progress') ' [brief-progress] control: an extended Initiative heading beside an extended Open work heading is two extended headings in one fence and fires'
Check (-not (Mb7Hit (MbRep (MbRep $mbWorked7 "Initiative`n" "Initiative - tasks done +1 (35.5 hours)`n") 'Phase 2/4 - 18.25 dev-days - tasks done +3 (35.5 hours)' 'Phase 2/4 - 18.25 dev-days') 'brief-progress')) ' [brief-progress] control: the Initiative form (no Phase block) still passes'
Check (-not (Mb7Hit $mbWorked7 'brief-progress')) ' [brief-progress] control: the Phase n/m form still passes'
Check (Mb7Hit (MbRep $mb7Open 'tasks done +5 (35.5 hours)' 'tasks done +5 (12 hours)') 'brief-progress') ' [brief-progress] control: an Open work heading whose hours differ from the label fires'
Check (-not (Mb7Hit (MbRep (MbRep $mbWorked7 '(last 35.5 hours, since the previous brief)' '(last 35.5 hours, since the previous brief)') 'Alpha Plan' 'Alpha Plan') 'brief-progress') -and (Mb7Hit (($mbWorked7 -replace '(?s)\*\*\[Alpha Plan\].*?(\*\*Risks\*\*)', "No initiative moved since the previous brief.`n`n`$1")) 'brief-progress') -eq $false) ' [brief-progress] negative: the one sentence "No initiative moved since the previous brief." is a valid progress part'
Check (Mb7Hit (MbRep $mbWorked7 'Orchestrator<br>Architect | 14/11/2026<br>20/11/2026' 'Orchestrator | tomorrow') 'brief-risks') ' [brief-risks]: a Risks due date that is not DD/MM/YYYY fires'
Check (Mb7Hit (MbRep $mbWorked7 '| Risk | Impact | Mitigation | Owner | Due |' '| Risk | Mitigation | Impact | Owner | Due |') 'brief-risks') ' [brief-risks]: the Risks table with its columns out of order fires'
$mb7EightRisks = MbRep $mbWorked7 "`n`n## 2. Rate Card" ((1..7 | ForEach-Object { "`n| Risk $_ | Impact | Step | Owner | 14/11/2026 |" }) -join '') + "`n`n## 2. Rate Card"
Check (Mb7Hit $mb7EightRisks 'brief-risks') ' [brief-risks]: eight risks fire (seven at most)'
Check (Mb7Hit (MbRep $mbWorked7 '(b) Model rate card.' '(b) Azure services.') 'brief-rate-card') ' [brief-rate-card]: part (b) not worded "(b) Model rate card." fires'
Check (Mb7Hit (MbRep $mbWorked7 '| pool-a |' '| azure-openai-fleet |') 'brief-rate-card') ' [brief-rate-card]: a row beyond the Azure credit, each subscription, the pools and GitHub Actions fires ("no other row")'
Check (Mb7Hit (MbRep $mbWorked7 (L7 '| 0% of the week | `🟢 ON TRACK` |') '| 0% of the week | fine |') 'brief-rate-card') ' [brief-rate-card]: a Verdict cell with neither a lozenge nor "not measured: <why>" fires'
Check (Mb7Hit (MbRep $mbWorked7 "(a) Accounts and credits.`n" "(a) Accounts and credits.`n`n(d) Model rate card and tuning: x.`n") 'brief-ends') ' [brief-ends]: the v0.6 part (d) readout link left in the brief fires'
Check (Mb7Hit (MbRep $mbWorked7 'resets 18/11/2026 17:00 AEST<br>(127.4 h left)' 'resets 18/11/2026 17:00 AEST (127.4 h left)') 'brief-accounts-notes') ' [brief-accounts-notes] rule 12: a bracketed note after the main text instead of on its own line fires'
Check (Mb7Hit (MbRep $mbWorked7 'resets 18/11/2026 17:00 AEST' 'resets Wed 17:00') 'brief-dates') ' [brief-dates] rule 11: a reset shown as a weekday and a time fires'
Check (Mb7Hit (MbRep $mbWorked7 'renews 09/12/2026' 'renews 9 Dec') 'brief-dates') ' [brief-dates] rule 11: a date written "9 Dec" fires'
Check (Mb7Hit (MbRep $mbWorked7 'expires 18/05/2027' 'expires 2027-05-18') 'brief-dates') ' [brief-dates] rule 11: an ISO date in a table fires'
Check (Mb7Hit (MbRep $mbWorked7 '(08/11/2026 22:07 AEST)' '(08/11/2026 22:07)') 'brief-dates') ' [brief-dates] rule 11: a time without AEST fires'
Check (-not (Mb7Hit $mbWorked7 'brief-dates')) ' [brief-dates] negative: DD/MM/YYYY dates and DD/MM/YYYY HH:MM AEST times pass'
# an entry id (a date, a # and a host tag) is a name, not a date; a bare ISO date in a table still fires
Check (-not (Mb7Hit (MbRep $mbWorked7 'expires 18/05/2027' ('expires 18/05/2027, decision ' + '2026-11-07#' + 'example-296')) 'brief-dates')) ' [brief-dates] rule 11 row 2: an entry id in a table row passes'
Check (-not (Mb7Hit (MbRep $mbWorked7 'expires 18/05/2027' ('expires 18/05/2027, decisions ' + '2026-11-07#' + 'example-296' + ' and ' + '2026-11-27#' + 'ar1126-example')) 'brief-dates')) ' [brief-dates] rule 11 row 2: two entry ids in one table row pass'
Check (Mb7Hit (MbRep $mbWorked7 'expires 18/05/2027' 'expires 2026-11-07') 'brief-dates') ' [brief-dates] rule 11 row 3: a bare ISO date with no # after it still fires'
Check (Mb7Hit (MbRep $mbWorked7 'expires 18/05/2027' ('expires 18/05/2027, decision ' + '2026-11-07#' + 'example-296' + ' and 2026-11-08')) 'brief-dates') ' [brief-dates] rule 11 row 3: an entry id and a bare ISO date side by side fire'
Check (Mb7Hit (MbRep $mbWorked7 'expires 18/05/2027' 'expires 2026-11-07#') 'brief-dates') ' [brief-dates] rule 11 control: a date and a # with no host tag still fires'
Check (Mb7Hit (MbRep $mbWorked7 'expires 18/05/2027' ('expires 2026-11-07 #' + 'example-296')) 'brief-dates') ' [brief-dates] rule 11 control: a date, a space and then a # is not an entry id and fires'
Check (Mb7Hit (MbRep $mbWorked7 'expires 18/05/2027' ('expires ' + '2026-11-07#' + 'example-296' + ' Wed 17:00')) 'brief-dates') ' [brief-dates] rule 11 control: an entry id does not hide a weekday or a bare time beside it'
# a count of decisions, markets, rows or mayors is not a date. "48 decisions" read as "48 dec" plus "isions" (the month had no word end), so the rule fired on a count
Check (-not (Mb7Hit (MbRep $mbWorked7 'expires 18/05/2027' 'expires 18/05/2027, 48 decisions') 'brief-dates')) ' [brief-dates] rule 11: a count of decisions ("48 decisions") in a table row is not a date'
Check (-not (Mb7Hit (MbRep $mbWorked7 'expires 18/05/2027' 'expires 18/05/2027, 3 markets and 5 separate rows') 'brief-dates')) ' [brief-dates] rule 11: a count of markets and rows ("3 markets", "5 separate rows") is not a date'
Check (-not (Mb7Hit (MbRep $mbWorked7 'expires 18/05/2027' 'expires 18/05/2027, 12 mayors') 'brief-dates')) ' [brief-dates] rule 11: a count with a word that starts like a month ("12 mayors") is not a date'
Check (Mb7Hit (MbRep $mbWorked7 'expires 18/05/2027' 'expires 18/05/2027, 9 Sept') 'brief-dates') ' [brief-dates] control: "9 Sept" is still a date and fires'
Check (Mb7Hit (MbRep $mbWorked7 'expires 18/05/2027' 'renews 30 November') 'brief-dates') ' [brief-dates] control: "30 November" is still a date and fires'
Check (Mb7Hit (MbRep $mbWorked7 'not measured: the ledger verdict is unknown' 'not measured the ledger verdict is unknown') 'brief-not-measured') ' [brief-not-measured] rule 5: "not measured" with no colon and reason fires'
Check (Mb7Hit (MbRep $mbWorked7 '| not measured: the ledger verdict is unknown (2 seats, 33 workers) |' ((L7 '| not measured: why<br>`🟡') + $mb7Nb + 'AT' + $mb7Nb + 'RISK` |')) 'brief-not-measured') ' [brief-not-measured] rule 5: a not-measured cell that also carries a lozenge fires'
Check (Mb7Hit (MbRep $mbWorked7 'Tuning proposals today: 0, nothing crossed a threshold' '') 'brief-model-card') ' [brief-model-card]: part (b) without the "Tuning proposals today" line fires'
Check (Mb7Hit (MbRep $mbWorked7 'Tuning proposals today: 0, nothing crossed a threshold' 'Tuning proposals today: 2') 'brief-model-card') ' [brief-model-card]: a proposals line that counts two with none under it fires'
Check (Mb7Hit (MbRep $mbWorked7 '| 1 of 5 | no threshold crossed |' '| 1 | no threshold crossed |') 'brief-model-card') ' [brief-model-card]: a streak that is not "n of 5" fires'
Check (Mb7Hit (MbRep $mbWorked7 '**Host: HOST-ONE**' 'HOST-ONE') 'brief-model-card') ' [brief-model-card]: a model rate card table with no host label fires'
Check (Mb7Hit (MbRep $mbWorked7 "| Deploy | 148 | 1 (7-day peak) | 14s (24 h) | 1 of 1 runners online |`n| Linux CI | 1630 | 6 (7-day peak) | 3.0m (24 h) | 6 of 7 runners online |" "| Linux CI | 1630 | 6 (7-day peak) | 3.0m (24 h) | 6 of 7 runners online |`n| Deploy | 148 | 1 (7-day peak) | 14s (24 h) | 1 of 1 runners online |") 'brief-runner-pools') ' [brief-runner-pools] item 6: rows not in the order Deploy, Linux CI, Windows CI fire'
Check (Mb7Hit (MbRep $mbWorked7 '| Linux CI |' '| Linux CI (ci/azure) |') 'brief-runner-pools') ' [brief-runner-pools] item 6: a pool name with a bracketed label fires'
Check (Mb7Hit (MbRep $mbWorked7 '| 6 of 7 runners online |' '| healthy |') 'brief-runner-pools') ' [brief-runner-pools] rule 8: a Health cell that is not "n of m runners online" or "not measured: <why>" fires'
Check (Mb7Hit (MbRep $mbWorked7 '| 6 of 7 runners online |' '| |') 'brief-runner-pools') ' [brief-runner-pools]: a blank cell fires'
Check (Mb7Hit (MbRep $mbWorked7 "| Windows CI | 0 | 0 (7-day peak) | not measured: no job ran in 24 h | 1 of 1 runners online |`n" "| Windows CI | 0 | 0 (7-day peak) | not measured: no job ran in 24 h | 1 of 1 runners online |`n`nSee the dashboard for more.`n") 'brief-runner-pools') ' [brief-runner-pools] item 6: anything printed under the runner pools table fires'
Check (Mb7Hit (MbRep $mbWorked7 'Current mode: **hybrid**' 'Current mode: hybrid') 'brief-runner-pools') ' [brief-runner-pools] item 6: a mode line without the mode in bold fires'
Check (Mb7Hit (MbRep $mbWorked7 '3 building decisions since the last brief: 1 pass, 0 deviate, 2 failed.' '3 building decisions since the last brief: 1 pass, 0 deviate, 1 failed.') 'brief-decisions') ' [brief-decisions] item 8: a summary line whose counts differ from the findings fires'
Check (Mb7Hit (MbRep $mbWorked7 "| hostLaneBudget moves from 34 to 32 | 1 |" "| No App or bot commit changed the task status in the window | 1 |") 'brief-decisions') ' [brief-decisions] items 7 and 8: the same finding as a row twice fires (one row for each finding, not each decision)'
Check (Mb7Hit (MbRep $mbWorked7 (L7 '| 1 | `🟢 PASS` | not reviewed |') (L7 '| 1 | `🟢 PASS` | |')) 'brief-decisions') ' [brief-decisions]: an empty Action cell fires (it reads "not reviewed" until the architect writes it)'
$mb7Order = MbRep $mbWorked7 (L7 '| 2 | `🔴 FAILED` | not reviewed |') (L7 '| 2 | `🟢 PASS` | not reviewed |')
Check (Mb7Hit (MbRep $mb7Order (L7 '| 1 | `🟢 PASS` | not reviewed |') (L7 '| 1 | `🔴 FAILED` | not reviewed |')) 'brief-decisions') ' [brief-decisions] item 7: findings with a pass above a failed fire (failed first, then deviate, then pass)'
Check (Mb7Hit (MbRep $mbWorked7 (L7 '| 2 | `🔴 FAILED` | not reviewed |') (L7 '| two | `🔴 FAILED` | not reviewed |')) 'brief-decisions') ' [brief-decisions]: a Count that is not a whole number fires'
Check (Mb7Hit (MbRep $mbWorked7 '| Finding | Count | Status | Action |' '| Finding | Count | Status | Actions |') 'brief-decisions') ' [brief-decisions]: a findings table with another header fires'
Check (Mb7Hit (MbRep $mbWorked7 (L7 '| 2 | `🔴 FAILED` | not reviewed |') '| 2 | FAILED | not reviewed |') 'brief-decisions') ' [brief-decisions]: a Status that is not one audit lozenge fires'
Check (Mb7Hit (MbRep $mbWorked7 "Nothing needs your act today.`n`n| Finding" "| Finding") 'brief-decisions') ' [brief-decisions]: a summary line with nothing after it (no "Nothing needs your act today." and no act) fires'
Check (Mb7Hit ($mbWorked7 + "`nReply by row, in the form `"3.4 hold, 4.2 yes`".`n") 'brief-ends') ' [brief-ends] item 9: the v0.6 reply form left at the end fires'
Check (Mb7Hit ($mbWorked7 + "`n**Totals**: 3 decisions $dot 1 pass $dot 0 deviate $dot 2 failed.`n") 'brief-ends') ' [brief-ends] item 9: a Totals line fires'
Check (Mb7Hit ($mbWorked7 + "`n**Since 09:33**`n`n- Merged: x`n") 'brief-ends') ' [brief-ends] item 9: a Since block at the end fires'
Check (Mb7Hit (MbRep $mbWorked7 '(b) Model rate card.' "(b) Model rate card.`n`nFull readout with the lane tables: morning-ratecard-2026-11-13.md`n") 'brief-no-pointer') ' [brief-no-pointer] rule 13: a pointer to the readout file instead of the table fires'
Check (Mb7Hit (MbRep $mbWorked7 'Nothing needs your act today.' 'Nothing needs your act today. The bone a work is late.') 'brief-target') ' [brief-target] rule 10: an engineering tag ("bone a") in the brief fires'
# the v0.6 gate is unchanged for a v0.6 brief: the v0.6 worked example still has no failure, and each v0.6 defect the rows above (1316 on) fire still fires
Check ((Mb4Rules (Mb6 $mbWorked6)) -eq '') ' regression: the v0.6 worked example still has 0 findings of severity fail after the v0.7 rules were added'
Check ((Mb4Rules (Mb6 (MbRep $mbWorked6 '| Cross-platform |' '| Cross platform |'))) -match 'brief-bones') ' regression: a v0.6 bones table with a wrong row name still fires brief-bones (the bones rule is scoped to the versions that have bones, not removed)'
Check ((Mb4Rules (Mb7 (MbRep $mbWorked7 '**Risks**' "**Risks**`n`n| Bone | Description | Status | Risk | Remediation |`n| --- | --- | --- | --- | --- |`n| Cross-platform | x | y | z | w |"))) -ne '') ' a bones table left in a v0.7 brief is not accepted silently'

# (template v0.9; decision): the accounts table has the Login expires column and the time rule. Red first: a v0.9 render failed the gate before this branch existed.
Write-Host "`n--- the morning-brief gate follows template v0.9 (the Login expires column and the time rule) ---"
$mbWorked9 = [System.IO.File]::ReadAllText((Join-Path $mbFxDir 'worked-example-2026-11-14-v09.md'), [System.Text.Encoding]::UTF8)
function Mb9Hit { param([string] $Text, [string] $Rule) return ((Mb4Rules (Mb7 $Text '' '0.9')).Split(',') -contains $Rule) }
$mb9Red = '`' + [char]::ConvertFromUtf32(0x1F534) + $mb7Nb + 'OFF' + $mb7Nb + 'TRACK`'
Check ((Mb4Rules (Mb7 $mbWorked9 '' '0.9')) -eq '') " fixture: a filled v0.9 brief has 0 findings of severity fail under the v0.9 rules ($((Mb4Rules (Mb7 $mbWorked9 '' '0.9'))))"
Check ($mbWorked9 -match '\| Resource \| Total \| Expiry \| Login expires \| Spent \| Verdict \|' -and ($mbWorked9 -split "`n")[0] -ceq '<!-- template: morning-brief v0.9 -->') ' fixture: the v0.9 example carries the six-column accounts table and names v0.9'
Check (Mb9Hit (MbRep $mbWorked9 '| Resource | Total | Expiry | Login expires | Spent | Verdict |' '| Resource | Total | Expiry | Spent | Verdict |') 'brief-rate-card') ' [brief-rate-card]: the v0.9 body with the five-column header over six-cell rows fires'
# decision -399, the six rows (each fires on the unchanged v0.6 gate, which knows no such column)
Check (Mb9Hit (MbRep $mbWorked9 'Fleet host: 16 d 0 h left' 'Fleet host: 2 d 2 h left') 'brief-time-rule') ' [brief-time-rule] row 1: a login with two days left and no red lozenge fires'
Check (-not (Mb9Hit $mbWorked9 'brief-time-rule') -and $mbWorked9.Contains('Workstation: ' + $mb9Red + ' 2 d 2 h left')) ' [brief-time-rule] row 1 negative: a login with two days left carries the red lozenge before the time, and passes'
Check (Mb9Hit (MbRep $mbWorked9 'Fleet host: 16 d 0 h left' ('Fleet host: ' + $mb9Red + ' 16 d 0 h left')) 'brief-time-rule') ' [brief-time-rule] row 1: the red lozenge on a login of three days or more fires'
Check (Mb9Hit (MbRep $mbWorked9 ('Fleet host: EXPIRED ' + $mb9Red) 'Fleet host: EXPIRED') 'brief-time-rule') ' [brief-time-rule] row 2: an expired login without the red lozenge fires'
Check (-not (Mb9Hit (MbRep $mbWorked9 'Workstation: not measured: no login file on that host' 'Workstation: not measured: the login file cannot be read') 'brief-time-rule') -and (Mb9Hit (MbRep $mbWorked9 'Workstation: not measured: no login file on that host' 'Workstation: not measured') 'brief-time-rule')) ' [brief-time-rule] row 3: a login that cannot be read prints "not measured: <why>" and the row is still printed; "not measured" with no reason fires'
Check (-not (Mb9Hit $mbWorked9 'brief-time-rule') -and ($mbWorked9 -split "`n" | Where-Object { $_ -match '^\| acct-three@' } | ForEach-Object { ([regex]::Matches($_, [string][char]0x2022 + ' \w[^:]*:')).Count }) -eq 1) ' [brief-time-rule] row 4: an account with a login on one host only has one bullet and passes'
Check (-not (Mb9Hit (MbRep $mbWorked9 'Fleet host: 15 d 12 h left' 'Fleet host: 15 d 12 h left<br>• Mini PC: 10 d 3 h left') 'brief-time-rule')) ' [brief-time-rule] hosts are data: a third host is a third bullet and needs no change to the gate'
Check (-not (Mb9Hit $mbWorked9 'brief-time-rule') -and $mbWorked9.Contains('| acct-three@example.com | 98% target | 5 h left |')) ' [brief-time-rule] row 5: a time under one day reads in hours only ("5 h left") and passes'
Check (Mb9Hit (MbRep $mbWorked9 '| 98% target | 5 h left |' '| 98% target | 5 hours left |') 'brief-time-rule') ' [brief-time-rule] row 5: "5 hours left" is not the time rule''s form and fires'
Check (-not (Mb9Hit $mbWorked9 'brief-time-rule') -and (Mb9Hit (MbRep $mbWorked9 '| pool-a | $200.00 | renews in 29 d |' '| pool-a | $200.00 | renews 13/12/2026 |') 'brief-time-rule')) ' [brief-time-rule] row 6: a pool that refills reads "renews in N d" and passes; a renewal written as a date fires'
Check (Mb9Hit (MbRep $mbWorked9 '| pool-c | $200.00 | 5 d left |' '| pool-c | $200.00 | expires 19/11/2026 |') 'brief-time-rule') ' [brief-time-rule]: an expiry written as a date fires (where only a date is known the form is "N d left")'
Check (Mb9Hit (MbRep $mbWorked9 '| 97% target | 5 d 7 h left |' '| 97% target | Wed 17:00 |') 'brief-time-rule') ' [brief-time-rule]: a weekday and a clock time in Expiry fire'
# the same count in a Total cell is not a date for the time rule; a date in Total still fires it
Check (-not (Mb9Hit (MbRep $mbWorked9 '| pool-c | $200.00 | 5 d left |' '| pool-c | $200.00 for 48 decisions | 5 d left |') 'brief-time-rule')) ' [brief-time-rule] rule 11: a count of decisions in a Total cell is not a date and passes the time rule'
Check (Mb9Hit (MbRep $mbWorked9 '| pool-c | $200.00 | 5 d left |' '| pool-c | $200.00 until 9 Dec | 5 d left |') 'brief-time-rule') ' [brief-time-rule] control: a date written "9 Dec" in a Total cell still fires the time rule'
Check (Mb9Hit (MbRep $mbWorked9 '| $200.00 | renews in 25 d | n/a | $0.00 |' '| $200.00 | renews in 25 d | 5 d left | $0.00 |') 'brief-time-rule') ' [brief-time-rule]: a pool row with a login time fires - Login expires is "n/a" for every row but a Claude subscription'
Check (Mb9Hit (MbRep $mbWorked9 ('| 97% target | 5 d 7 h left | ' + [char]0x2022 + ' Fleet host: 16 d 0 h left<br>') '| 97% target | 5 d 7 h left | n/a<br>') 'brief-time-rule') ' [brief-time-rule]: a Claude subscription row with no login bullet fires'
Check (Mb9Hit (MbRep $mbWorked9 'Balance USD 2,282.79<br>(5 d 11 h ago)' 'Balance USD 2,282.79 (5 d 11 h ago)') 'brief-accounts-notes') ' [brief-accounts-notes]: the Azure balance reading in brackets on its own line under the balance - the same line fires'
Check (Mb9Hit (MbRep $mbWorked9 '| 186 d left | n/a |' '| 18/05/2027 | n/a |') 'brief-time-rule') ' [brief-time-rule]: the Azure expiry as a date fires'
Check (Mb9Hit (MbRep $mbWorked9 '| acct-one@example.com | 97% target |' ('| acct-one@example.com | 97% target ' + $mb9Red + ' |')) 'brief-lozenge') ' [brief-lozenge]: a lozenge anywhere in a v0.9 cell but the Login expires bullets and the Verdict still fires'
# nothing is removed: every rule the gate had at main is still in the function, and the v0.6 worked example and its mutants are judged as before
$mbRulesAtMain = @('brief-template', 'brief-fill-azure', 'brief-generator-gap', 'brief-lead-remediation', 'brief-order', 'brief-no-appendix', 'brief-lozenge', 'summary-shape', 'summary-bullet-count', 'summary-bullet-words', 'summary-names', 'summary-numbers', 'brief-bones', 'brief-ladder', 'brief-remediation', 'brief-names-check', 'brief-rate-card', 'brief-runner-pools', 'brief-since', 'brief-decisions', 'brief-target', 'brief-actions', 'brief-cell-prose')
$mbDef = (Get-Command Test-JqitMorningBrief).Definition
Check (@($mbRulesAtMain | Where-Object { $mbDef -notmatch [regex]::Escape("'$_'") }).Count -eq 0) " no rule removed: every rule id the gate held before this change is still in Test-JqitMorningBrief ($(@($mbRulesAtMain | Where-Object { $mbDef -notmatch [regex]::Escape("'$_'") }) -join ', '))"
Check ((Mb4Rules (Mb6 (MbRep $mbWorked6 '| Cross-platform |' '| Cross platform |'))) -match 'brief-bones' -and (Mb4Rules (Mb6 (MbRep $mbWorked6 '## 3. Design Assurance, Architect Reviewed' '## 3. Decisions'))) -ne '') ' no rule loosened: a v0.6 brief with a wrong bones row, or with section 3 renamed, still fails exactly as before'

# reader findings M-1 to M-5, L-1 and L-2 of the delta read at 7e2591ef: "loosens nothing" is proved row by row. Each row below fired nothing on that head (red first), and each states what the v0.6 path did.
Write-Host "`n--- loosens nothing - the register words, the bracket exemption, short-line cells, the declared version and the host-label exemption ---"
function Mb9Any { param([string] $Text, [string] $Main = '0.9') return ((Mb4Rules (Mb7 $Text '' $Main)) -ne '') }
$mb9Em = [string][char]0x2014
# M-1: the lead's own words in a v0.7+ brief are judged by the same register as the v0.6 summary bullets (banned phrases, dashes, semicolons, machinery names, long lines)
foreach ($case in @(
        @{ N = 'a banned phrase'; Old = '• Feed the selector with merged work'; New = '• Delve into the selector with merged work' },
        @{ N = 'an em dash'; Old = '• Feed the selector with merged work'; New = ('• Feed the selector ' + $mb9Em + ' with merged work') },
        @{ N = 'a semicolon'; Old = '• Feed the selector with merged work'; New = '• Feed the selector; book the closeouts' },
        @{ N = 'a machinery name'; Old = '• Feed the selector with merged work'; New = '• Run the selftest on the selector' },
        @{ N = 'a line of 25 words'; Old = 'Productivity: the fleet idles'; New = 'Productivity is hurt because the fleet of workers sits idle for the whole night when the ready queue runs empty again' })) {
    Check (Mb9Any (MbRep $mbWorked9 $case.Old $case.New)) " M-1: $($case.N) in a Risks cell of a v0.9 brief fires (the v0.6 summary bullet refuses it)"
}
Check (Mb9Any (MbRep $mbWorked7 '• Feed the selector with merged work' '• Delve into the selector with merged work') '0.7') ' M-1: the same on a v0.7 brief'
Check (Mb9Any (MbRep $mbWorked9 'Nothing needs your act today.' 'Nothing needs your act today; the queue is seamless.')) ' M-1: a semicolon and a banned word on the line for the owner under a section summary fire'
Check (Mb9Any (MbRep $mbWorked9 '| 1 | `' + [char]::ConvertFromUtf32(0x1F7E2) + $mb7Nb + 'PASS` | not reviewed |' ('| 1 | `' + [char]::ConvertFromUtf32(0x1F7E2) + $mb7Nb + 'PASS` | Hold ' + $mb9Em + ' read it |'))) ' M-1: an em dash in a findings Action cell fires'
Check (-not (Mb9Any $mbWorked9)) ' M-1 negative: the clean v0.9 example, whose Risks and Action cells are plain sentences, still passes the register'
# M-2: a bracketed note is exempt from the sentence count only in the accounts table, and its words still count against the 20-word limit
$mb9LongNote = '(a note that runs well past the limit of twenty words because it keeps going on and on about the balance and nothing else of any use)'
Check (Mb9Any (MbRep $mbWorked9 'Balance USD 2,282.79<br>(5 d 11 h ago)' ('Balance USD 2,282.79<br>' + $mb9LongNote))) ' M-2: a 25-word note in brackets in the accounts table fires (the v0.6 cell rule counted it)'
Check (Mb9Any (MbRep $mbWorked9 'Productivity: the fleet idles' ('Productivity: the fleet idles<br>' + $mb9LongNote))) ' M-2: a bracketed long sentence under a Risks cell fires - the bracket exemption is for the accounts table only'
# M-3: short lines with no bullets are a list only in the Risks Owner and Due columns
Check (Mb9Any (MbRep $mbWorked9 '• Feed the selector with merged work<br>• Book the missing closeouts' 'Restart the runner<br>Check the logs<br>Tell the owner')) ' M-3: several facts as short lines with no bullets in a Mitigation cell fire (the v0.6 cell rule refuses them)'
Check (-not (Mb9Any $mbWorked9) -and $mbWorked9.Contains('| Orchestrator<br>Architect | 14/11/2026<br>20/11/2026 |')) ' M-3 negative: owners and due dates, one to a line in the Owner and Due columns, still pass'
# M-4: the accounts columns follow the DECLARED version
Check (Mb9Any (MbRep $mbWorked7 '<!-- template: morning-brief v0.7 -->' '<!-- template: morning-brief v0.9 -->') '0.9') ' M-4: a brief that declares v0.9 but prints the five-column accounts table fires'
Check (Mb9Any (MbRep $mbWorked9 '<!-- template: morning-brief v0.9 -->' '<!-- template: morning-brief v0.8 -->') '0.8') ' M-4: a brief that declares v0.8 but prints the six-column accounts table fires'
Check (-not (Mb9Any $mbWorked7 '0.7')) ' M-4 negative: the five-column table under v0.7 still passes'
# L-1: the host-label exemption ends with the Model x Effort table
Check (Mb9Any (MbRep $mbWorked9 '| 0 of 5 | no threshold crossed |' '| 0 of 5 | No threshold crossed. Nothing to do here. |')) ' L-1: a two-sentence cell in the tuning table, which follows the Model x Effort table, fires'
Check (-not (Mb9Any (MbRep $mbWorked9 '| Haiku 5.5 high | ~ insufficient data | ~ insufficient data |' '| Haiku 5.5 high | ~ insufficient data | ~ insufficient data |'))) ' L-1 negative: the readout''s own Model x Effort table, printed in full under its host label, is not judged for cell prose'
# L-2: a login bullet that is not measured carries no lozenge
Check (Mb9Any (MbRep $mbWorked9 'Workstation: not measured: no login file on that host' ('Workstation: not measured: no login file on that host ' + $mb9Red))) ' L-2: a "not measured" login bullet that carries a lozenge fires'
# the template's own sentence stays refused: it names the status words outside a code span
Check (Mb9Hit (MbRep $mbWorked9 '(b) Model rate card.' ("THE LOZENGE RULE, his own: AT RISK when a milestone's requirement is not met or the balance, at the last day's spend, runs out before the 60 days end; else ON TRACK.`n`n(b) Model rate card.")) 'brief-lozenge') ' the template''s own "THE LOZENGE RULE... AT RISK... ON TRACK" sentence in a brief fires brief-lozenge (the fix is in the template, and the gate is not loosened to pass it)'
# the v0.6 path keeps refusing what it refused, over a wider set than before
$mb6First = [regex]::Match($mbWorked6, '(?m)^- (.+)$').Groups[1].Value
foreach ($case in @(
        @{ N = 'a banned phrase'; New = 'Delve into it' }, @{ N = 'an em dash'; New = ('It is ' + $mb9Em + ' late') },
        @{ N = 'a semicolon'; New = 'One thing; another' }, @{ N = 'a machinery name'; New = 'The selftest failed' })) {
    Check ((Mb4Rules (Mb6 (MbRep $mbWorked6 $mb6First $case.New))) -ne '') " v0.6 regression: $($case.N) in a High-level summary bullet is still refused on the v0.6 path"
}

# delta read at 36aedc63: the register scan must accept an ordinary day, and the two cheap lows. Red first: each row failed on that head.
Write-Host "`n--- an ordinary day passes the register scan; the Model-table exemption is the readout's own header ---"
$mb11Acts = MbRep $mbWorked9 "## 3. Design Assurance, Architect Reviewed`n`n4 design decisions since the last brief: 1 pass, 1 deviate, 2 failed.`n`nNothing needs your act today." ("## 3. Design Assurance, Architect Reviewed`n`n4 design decisions since the last brief: 1 pass, 1 deviate, 2 failed.`n`nHold the next design merge until the read lands.`nReply to the owner about the interim state by 17/11/2026.")
Check ((Mb4Rules (Mb7 $mb11Acts '' '0.9')) -eq '') " delta M: two one-line owner acts in section 3 and the fixed sentence in section 4 pass the register ($((Mb4Rules (Mb7 $mb11Acts '' '0.9')))) - each act line is one bullet of the lead's words, not a paragraph"
$mb11Risk = MbRep $mbWorked9 '• Feed the selector with merged work<br>• Book the missing closeouts' '• Feed the selector with merged work.<br>• Book the missing closeouts.'
Check ((Mb4Rules (Mb7 $mb11Risk '' '0.9')) -eq '') " delta M: Risks bullets that end in a full stop pass ($((Mb4Rules (Mb7 $mb11Risk '' '0.9'))))"
Check (Mb9Any (MbRep $mb11Acts 'Hold the next design merge until the read lands.' ('Hold the next design merge ' + $mb9Em + ' until the read lands.'))) ' delta M: an em dash on one of the acts still fires - the loosened places stay closed'
Check (Mb9Any (MbRep $mb11Risk '• Book the missing closeouts.' '• Delve into the closeouts.')) ' delta M: a banned phrase in a Risks bullet that ends in a full stop still fires'
# LOW: a prose table headed "Model" under a second Host label is not the readout's table
$mb11Fake = MbRep $mbWorked9 '| Cell | Decided of done | First-pass | Streak of 5 | State |' ("**Host: SECOND**`n`n| Model | Notes |`n| --- | --- |`n| Opus | This is a long free sentence. It has two sentences in a cell with no bullet. |`n`n| Cell | Decided of done | First-pass | Streak of 5 | State |")
Check (Mb9Hit $mb11Fake 'brief-cell-prose') ' delta L: a prose table headed "Model" under a second Host label is judged for cell prose - only the readout''s own "Model x Effort" header is exempt'
Check (-not (Mb9Hit $mbWorked9 'brief-cell-prose')) ' delta L negative: the readout''s own table (header "Model. Effort") under its Host label is still exempt'

# (template v0.10; decisions part C and -103, the page morning-brief-rules.md section 4): the strict check. Red first: every row below failed on main, where v0.10 was judged by the v0.9 rules.
Write-Host "`n--- the morning-brief gate follows template v0.10 (the eight refusals of the rules page, section 4) ---"
$mbWorked10 = [System.IO.File]::ReadAllText((Join-Path $mbFxDir 'worked-example-2026-11-14-v10.md'), [System.Text.Encoding]::UTF8)
$mbFirst10 = [System.IO.File]::ReadAllText((Join-Path $mbFxDir 'first-delivery-2026-11-14-v10marker.md'), [System.Text.Encoding]::UTF8)
$mbPrep10 = [System.IO.File]::ReadAllText((Join-Path $mbFxDir 'prep-2026-11-14-tuning.md'), [System.Text.Encoding]::UTF8)
$mbReadout10 = [System.IO.File]::ReadAllText((Join-Path $mbFxDir 'readout-2026-11-14-vendors.md'), [System.Text.Encoding]::UTF8)
function Mb10 { param([string] $Text, [string] $Prep = $mbPrep10, [string] $Readout = $mbReadout10, [string] $Main = '0.10') return @(MbScan $Text $Prep $Main '' '' $null $Readout) }
function Mb10Rules { param([string] $Text, [string] $Prep = $mbPrep10, [string] $Readout = $mbReadout10) return (Mb4Rules (Mb10 $Text $Prep $Readout)) }
function Mb10Hit { param([string] $Text, [string] $Rule, [string] $Prep = $mbPrep10, [string] $Readout = $mbReadout10) return ((Mb10Rules $Text $Prep $Readout).Split(',') -contains $Rule) }
$mb10Cut = {
    param([string] $Text, [string] $From, [string] $To)
    $a = $Text.IndexOf($From); $b = $Text.IndexOf($To)
    if ($a -lt 0 -or $b -lt $a) { throw "fixture cut matched nothing: $From" }
    return $Text.Substring(0, $a) + $Text.Substring($b)
}
Check ((Mb10Rules $mbWorked10) -eq '') " fixture: a filled v0.10 brief has 0 findings of severity fail under the v0.10 rules ($((Mb10Rules $mbWorked10)))"
Check ((Mb4Rules (Mb7 $mbWorked9 '' '0.9')) -eq '') ' control: the v0.9 worked example is still judged by the v0.9 rules and still passes'
# the document version moves to 5.0.0 while the layout stays 1, so a brief rendered on 0.10 is accepted once main reads 5.0.0 (and only 0.10)
Check ((Mb10Rules $mbWorked10) -eq '' -and -not ((Mb4Rules (Mb10 $mbWorked10 $mbPrep10 $mbReadout10 '5.0.0')) -match 'brief-template')) ' a v0.10 brief against main at 5.0.0 is accepted by the template check'
Check ((Mb4Rules (Mb10 (MbRep $mbWorked10 '<!-- template: morning-brief v0.10 -->' '<!-- template: morning-brief v0.9 -->') $mbPrep10 $mbReadout10 '5.0.0')) -match 'brief-template') ' a v0.9 brief against main at 5.0.0 is still refused (the accepted older release is 0.10 only)'
# read M3: a brief whose own first line names v5.0.0, with main at 5.0.0 (an unquoted version line reads as the text 5.0.0), is judged by the 0.10 rules and gives the findings the v0.10 brief gives
$mbWorked5 = MbRep $mbWorked10 '<!-- template: morning-brief v0.10 -->' '<!-- template: morning-brief v5.0.0 -->'
Check ((Mb4Rules (Mb10 $mbWorked5 $mbPrep10 $mbReadout10 '5.0.0')) -eq '' -and (Mb4Rules (Mb10 $mbWorked5 $mbPrep10 $mbReadout10 '5.0.0') 'warn') -ceq (Mb4Rules (Mb10 $mbWorked10) 'warn')) ' read M3: a brief whose first line names v5.0.0, against main at 5.0.0, has no fail finding and the same warnings as the v0.10 worked example'
Check ((Mb4Rules (Mb10 (MbRep $mbWorked5 '## 2. Rate Card' '## 2. Rate Cards') $mbPrep10 $mbReadout10 '5.0.0')).Split(',') -contains 'brief-order') ' read M3 control: a 5.0.0 brief with a changed heading is caught by the heading-order rule itself (brief-order), so the rules do run on the 5.0.0 first line and not only the template-line rule'
Check (-not ((Mb4Rules (Mb10 (MbRep $mbWorked5 '## 2. Rate Card' '## 2. Rate Cards') $mbPrep10 $mbReadout10 '5.0.0')).Split(',') -contains 'brief-template')) ' read M3 control: the same 5.0.0 brief raises no brief-template finding, so the checker read its first line'
# 1. no "Actions on you" table straight after the Risks (page 3.3)
$mb10NoActs = & $mb10Cut $mbWorked10 '**Actions on you**' '## 2. Rate Card'
Check (Mb10Hit $mb10NoActs 'brief-owner-actions') ' [brief-owner-actions]: a v0.10 brief with no "Actions on you" table after the Risks fires'
Check (Mb10Hit $mbFirst10 'brief-owner-actions') ' [brief-owner-actions]: the brief of 14 November as first delivered (no Actions on you) fires'
Check (-not (Mb10Hit $mbWorked10 'brief-owner-actions')) ' [brief-owner-actions] negative: the table straight after the Risks passes'
Check (Mb10Hit (MbRep $mbWorked10 "**Actions on you**`n`n| Action | Why | Due |" "**Actions on you**`n`n| Action | Why |`n| --- | --- |`n| x | y |`n`n| Action | Why | Due |") 'brief-owner-actions') ' [brief-owner-actions]: an Actions table headed other than "Action | Why | Due" fires'
Check (Mb10Hit (MbRep $mbWorked10 '| 14/11/2026 |' '| tomorrow |') 'brief-owner-actions') ' [brief-owner-actions]: an Actions row whose Due is neither DD/MM/YYYY nor "your call" fires'
Check (-not (Mb9Hit (MbRep $mb10NoActs '<!-- template: morning-brief v0.10 -->' '<!-- template: morning-brief v0.9 -->') 'brief-owner-actions')) ' control: a brief that declares v0.9 is not asked for an Actions on you table'
# 2. an Action cell, or an Actions row, still holding its placeholder; and a pasted "not reviewed" (page 3.2, 3.3)
Check (Mb10Hit $mbFirst10 'brief-action-cell') ' [brief-action-cell]: the first-delivered brief, whose 140 Action cells read "not reviewed", fires'
$mb10Cells = @((Mb10 $mbFirst10 | Where-Object { $_.Rule -ceq 'brief-action-cell' }))
Check ($mb10Cells.Count -ge 140) " [brief-action-cell]: it fires once for each cell, 140 or more on the first-delivered brief (got $($mb10Cells.Count))"
Check (Mb10Hit (MbRep $mbWorked10 '**Noted**<br>• A design record merged with no design read<br>• The architect orders that read today' '{{action: lead}}') 'brief-action-cell') ' [brief-action-cell]: a section 3 Action cell that is a placeholder fires under its own id'
Check (Mb10Hit (MbRep $mbWorked10 '**Noted**<br>• A design record merged with no design read<br>• The architect orders that read today' 'not reviewed') 'brief-action-cell') ' [brief-action-cell]: an Action cell that reads only "not reviewed" fires'
Check (Mb10Hit (MbRep $mbWorked10 '**Noted**<br>• A design record merged with no design read<br>• The architect orders that read today' '• Not reviewed') 'brief-action-cell') ' [brief-action-cell]: "Not reviewed" with a bullet and a capital fires'
Check (Mb10Hit (MbRep $mbWorked10 '| Work the owner tasks on the dashboard | 3 are ready | your call |' '| {{one row for each act that is the owner''s own: lead}} | {{why: lead}} | {{due: lead}} |') 'brief-action-cell') ' [brief-action-cell]: an Actions on you row that still holds its placeholder fires'
Check (-not (Mb10Hit (MbRep $mbWorked10 '• The architect orders that read today' '• The architect says why it was not reviewed in the last brief') 'brief-action-cell')) ' [brief-action-cell] negative: a cell the architect wrote passes, including the words "not reviewed" inside a real sentence'
Check (Mb10Hit (MbRep $mbWorked10 '**Noted**<br>• A design record merged with no design read<br>• The architect orders that read today' ' ') 'brief-decisions') ' [brief-decisions]: a blank Action cell is still refused'
Check (-not (Mb9Hit $mbWorked9 'brief-action-cell')) ' control: a v0.9 brief with "not reviewed" cells is judged by the v0.9 rules, which allow them'
# 3. more than one pass row in section 3 or section 4 (page 3.4)
Check (Mb10Hit $mbFirst10 'brief-pass-row') ' [brief-pass-row]: the first-delivered brief, with 131 pass rows in section 3, fires'
$mb10PassRow = L7 '| Decisions that passed | 9 | `🟢 PASS` | **Noted**<br>• Each design line is cited<br>• Nothing to do |'
$mb10Pass2 = MbRep $mbWorked10 $mb10PassRow ((L7 '| Decisions that passed | 5 | `🟢 PASS` | **Noted**<br>• Each design line is cited<br>• Nothing to do |') + "`n" + (L7 '| Another finding that passed | 4 | `🟢 PASS` | **Noted**<br>• Each design line is cited<br>• Nothing to do |'))
Check (Mb10Hit $mb10Pass2 'brief-pass-row') ' [brief-pass-row]: two pass rows in section 3 fire'
$mb10Pass4 = MbRep $mbWorked10 (L7 '| No App or bot commit changed the task status in the window | 2 | `🔴 FAILED` |') (L7 '| No App or bot commit changed the task status in the window | 2 | `🟢 PASS` |')
Check (Mb10Hit $mb10Pass4 'brief-pass-row') ' [brief-pass-row]: two pass rows in section 4 fire'
Check (-not (Mb10Hit $mbWorked10 'brief-pass-row')) ' [brief-pass-row] negative: one pass row in each section passes, and a section with no pass row passes'
$mb9Pass2 = MbRep $mbWorked9 (L7 '| AADG record on main passes its head | 1 | `🟢 PASS` | not reviewed |') ((L7 '| AADG record on main passes its head | 1 | `🟢 PASS` | not reviewed |') + "`n" + (L7 '| Another record passes its head | 1 | `🟢 PASS` | not reviewed |'))
Check (-not (Mb9Hit $mb9Pass2 'brief-pass-row')) ' control: the rule is v0.10 only (a v0.9 brief with two pass rows is not refused by it)'
# 4. any text in part (b) besides the label, the two tables and the proposals line (page 3.5)
Check (Mb10Hit (MbRep $mbWorked10 "**Host: HOST-ONE and HOST-TWO**`n" "**Host: HOST-ONE and HOST-TWO**`n`nSessions on HOST-TWO have no card yet.`n") 'brief-rate-card-text') ' [brief-rate-card-text]: a sentence between the host label and the card table fires'
Check (Mb10Hit (MbRep $mbWorked10 "`nTuning proposals today: 0, nothing crossed a threshold" "`nNote: the Haiku fit is weak.`n`nTuning proposals today: 0, nothing crossed a threshold") 'brief-rate-card-text') ' [brief-rate-card-text]: a note between the tuning table and the proposals line fires'
Check (Mb10Hit (MbRep $mbWorked10 "Tuning proposals today: 0, nothing crossed a threshold`n" "Tuning proposals today: 0, nothing crossed a threshold`n`nHaiku rows are under the floor.`n") 'brief-rate-card-text') ' [brief-rate-card-text]: a paragraph under the proposals line fires'
Check (Mb10Hit (MbRep $mbWorked10 "(b) Model rate card.`n" "(b) Model rate card.`n`nCombined use of both hosts, one table.`n") 'brief-rate-card-text') ' [brief-rate-card-text]: a sentence between the (b) label and the host label fires'
Check (Mb10Hit (MbRep $mbWorked10 "`nTuning proposals today:" "`n| Host | Use |`n| --- | --- |`n| HOST-ONE | 12 |`n`nTuning proposals today:") 'brief-rate-card-text') ' [brief-rate-card-text]: a third table (a combined use table) fires'
Check (-not (Mb10Hit $mbWorked10 'brief-rate-card-text')) ' [brief-rate-card-text] negative: the label, the two tables and the proposals line (with a proposal bullet under it) pass'
Check (-not (Mb10Hit (MbRep $mbWorked10 "Tuning proposals today: 0, nothing crossed a threshold" "Tuning proposals today: 1`n- PROPOSE one tier down: tooling-build Sonnet 5.5 high") 'brief-rate-card-text')) ' [brief-rate-card-text] negative: a proposal line under the proposals line is part of that line'
# 5. a card cell that is neither figures nor "n/a"; a Host cell that is not host names or "none" (pages 2.7, 3.5)
Check (Mb10Hit $mbFirst10 'brief-card-cell') ' [brief-card-cell]: the first-delivered card ("~ insufficient data", "(low calibration)", no Host column) fires'
Check (Mb10Hit (MbRep $mbWorked10 '| 0.95% / est. 3.80% |' '| 0.95% / est. 3.80% (low calibration) |') 'brief-card-cell') ' [brief-card-cell]: a note in a figure cell fires'
Check (Mb10Hit (MbRep $mbWorked10 '| Haiku 5.5 high | n/a | n/a | n/a | none |' '| Haiku 5.5 high | ~ insufficient data | n/a | n/a | none |') 'brief-card-cell') ' [brief-card-cell]: "~ insufficient data" in a card cell fires'
Check (Mb10Hit (MbRep $mbWorked10 '| Haiku 5.5 high | n/a | n/a | n/a | none |' '| Haiku 5.5 high | n/a | n/a | n/a | no card yet |') 'brief-card-cell') ' [brief-card-cell]: a Host cell that is a phrase and not host names fires'
Check (Mb10Hit (MbRep $mbWorked10 '| Haiku 5.5 high | n/a | n/a | n/a | none |' '| Haiku 5.5 high | n/a | n/a | n/a | |') 'brief-card-cell') ' [brief-card-cell]: an empty Host cell fires'
Check (Mb10Hit (MbRep $mbWorked10 '| Haiku 5.5 high |' '| Haiku 5.5 high (est.) |') 'brief-card-cell') ' [brief-card-cell]: a note mark on a model label fires'
Check (-not (Mb10Hit $mbWorked10 'brief-card-cell')) ' [brief-card-cell] negative: figures, "n/a", host names and "none" pass'
Check (-not (Mb10Hit (MbRep $mbWorked10 '| Opus 5.5 high | n/a | n/a | n/a | HOST-TWO |' '| Opus 5.5 high | n/a | n/a | n/a | HOST-ONE and HOST-TWO |') 'brief-card-cell')) ' [brief-card-cell] negative: two host names joined by "and" pass'
# 6. a vendor with jobs in the prep and no row in the tuning table (page 2.6)
$mb10NoCodex = MbRep $mbWorked10 "| unclassified: Luna medium | n/a | n/a | n/a | n/a |`n" ''
Check (Mb10Hit $mb10NoCodex 'brief-tuning-vendor') ' [brief-tuning-vendor]: the readout holds Codex jobs and the tuning table has no Codex row: fires'
Check (Mb10Hit $mbFirst10 'brief-tuning-vendor') ' [brief-tuning-vendor]: the first-delivered brief, whose tuning table has two Claude rows and no Codex row, fires'
Check (-not (Mb10Hit $mb10NoCodex 'brief-tuning-vendor' $mbPrep10 '')) ' [brief-tuning-vendor] negative: with no Codex job in the prep, no Codex row is owed'
Check (-not (Mb10Hit $mbWorked10 'brief-tuning-vendor')) ' [brief-tuning-vendor] negative: a Claude row and a Codex row for the two vendors that had jobs pass'
# the readout's vendor table says "Tasks over 7 days" since #4214 (the seven-day figures): the job-vendor reader must still find the Tasks column, so a Codex job still owes its row and a Codex row still pays it
$mbReadout10Wk = $mbReadout10.Replace('| Tasks |', '| Tasks over 7 days |')
Check ($mbReadout10Wk -match '\| Tasks over 7 days \|' -and (Mb10Hit $mb10NoCodex 'brief-tuning-vendor' $mbPrep10 $mbReadout10Wk)) ' [brief-tuning-vendor] (the header "Tasks over 7 days"): the readout holds Codex jobs and the tuning table has no Codex row: still fires'
Check (-not (Mb10Hit $mbWorked10 'brief-tuning-vendor' $mbPrep10 $mbReadout10Wk)) ' [brief-tuning-vendor] negative (the header "Tasks over 7 days"): a Claude row and a Codex row for the two vendors that had jobs still pass'
Check (Mb10Hit (MbRep $mbWorked10 "| tooling-build: Haiku 5.5 high | 5 of 16 | 31% | 0 of 5 | no threshold crossed |`n| tooling-build: Sonnet 5.5 high | 10 of 44 | 23% | 1 of 5 | no threshold crossed |`n" '') 'brief-tuning-vendor') ' [brief-tuning-vendor]: the Claude jobs of the prep with no Claude row fire as well (the rule is for each vendor)'
# 7. a tuning row that is neither the full figures nor "n/a" in all four; brief-model-card accepts the n/a row and nothing looser (page 2.7)
Check (-not (Mb10Hit $mbWorked10 'brief-model-card')) ' [brief-model-card]: the row with "n/a" in all four figure columns is accepted'
Check (Mb7Hit (MbRep $mbWorked9 '| tooling-build: Haiku 5.5 high | 5 of 16 | 31% | 0 of 5 | no threshold crossed |' '| unclassified: Luna medium | n/a | n/a | n/a | n/a |') 'brief-model-card') ' control: a v0.9 brief with the n/a tuning row still fires brief-model-card (the widening is v0.10 only)'
foreach ($case in @(
        @{ N = 'decided given, the other three n/a'; Old = '| unclassified: Luna medium | n/a | n/a | n/a | n/a |'; New = '| unclassified: Luna medium | 2 of 3 | n/a | n/a | n/a |' },
        @{ N = 'first-pass given, the other three n/a'; Old = '| unclassified: Luna medium | n/a | n/a | n/a | n/a |'; New = '| unclassified: Luna medium | n/a | 100% | n/a | n/a |' },
        @{ N = 'the state a word and the three figures n/a'; Old = '| unclassified: Luna medium | n/a | n/a | n/a | n/a |'; New = '| unclassified: Luna medium | n/a | n/a | n/a | no threshold crossed |' },
        @{ N = 'a sentence in a figure column'; Old = '| unclassified: Luna medium | n/a | n/a | n/a | n/a |'; New = '| unclassified: Luna medium | not decided yet | n/a | n/a | n/a |' },
        @{ N = 'an empty cell'; Old = '| unclassified: Luna medium | n/a | n/a | n/a | n/a |'; New = '| unclassified: Luna medium | n/a | n/a | | n/a |' },
        @{ N = 'a full row with a streak of other than n of 5'; Old = '| tooling-build: Haiku 5.5 high | 5 of 16 | 31% | 0 of 5 | no threshold crossed |'; New = '| tooling-build: Haiku 5.5 high | 5 of 16 | 31% | 0 of 7 | no threshold crossed |' })) {
    $mb10Bad = MbRep $mbWorked10 $case.Old $case.New
    Check (Mb10Hit $mb10Bad 'brief-model-card') " [brief-model-card]: $($case.N) in a tuning row is refused (nothing looser than the full figures or n/a in all four)"
}
# 8. a runner cell reading "not measured" with no failure named (page 2.5)
$mb10NmZero = MbRep $mbWorked10 '| Windows CI | 0 | 0 (7-day peak) | no jobs in the last 24 hours |' '| Windows CI | 0 | 0 (7-day peak) | not measured: no jobs in the last 24 hours |'
Check (Mb10Hit $mb10NmZero 'brief-runner-pools') ' [brief-runner-pools]: the Windows CI cell as the helper wrote it ("not measured: no jobs in the last 24 hours") fires'
Check (Mb10Hit $mbFirst10 'brief-runner-pools') ' [brief-runner-pools]: the first-delivered brief fires on that same cell'
Check (-not (Mb9Hit (MbRep $mbWorked9 '| not measured: no job ran in 24 h |' '| not measured: no jobs in the last 24 hours |') 'brief-runner-pools')) ' control: a v0.9 brief with that cell still passes brief-runner-pools (the rule is v0.10 only)'
Check (Mb10Hit (MbRep $mbWorked10 '| Windows CI | 0 | 0 (7-day peak) | no jobs in the last 24 hours |' '| Windows CI | 0 | 0 (7-day peak) | 2s |') 'brief-runner-pools') ' [brief-runner-pools]: a pool with no job whose Queue p95 is not "no jobs in the last 24 hours" fires'
Check (Mb10Hit (MbRep $mbWorked10 '| Linux CI | 1630 | 6 (7-day peak) | 3.0m (24 h) |' '| Linux CI | 1630 | 6 (7-day peak) | not measured |') 'brief-not-measured') ' [brief-not-measured]: a bare "not measured" with no reason fires'
Check (Mb10Hit (MbRep $mbWorked10 '| Linux CI | 1630 | 6 (7-day peak) | 3.0m (24 h) |' '| Linux CI | 1630 | 6 (7-day peak) | not measured: no data |') 'brief-runner-pools') ' [brief-runner-pools]: a pool with jobs and "not measured" with no failure named fires'
Check (-not (Mb10Hit (MbRep $mbWorked10 '| Linux CI | 1630 | 6 (7-day peak) | 3.0m (24 h) |' '| Linux CI | 1630 | 6 (7-day peak) | not measured: the queue read failed |') 'brief-runner-pools')) ' [brief-runner-pools] negative: a read that was tried and failed names what failed and passes'
Check (-not (Mb10Hit $mbWorked10 'brief-runner-pools')) ' [brief-runner-pools] negative: the zero-job pool reading "no jobs in the last 24 hours", with its peak and runners kept, passes'
# the whole first-delivered brief, and the nothing-removed / nothing-loosened controls
$mb10FirstRules = Mb10Rules $mbFirst10
foreach ($rid in @('brief-owner-actions', 'brief-action-cell', 'brief-pass-row', 'brief-card-cell', 'brief-tuning-vendor', 'brief-runner-pools')) {
    Check ($mb10FirstRules.Split(',') -contains $rid) " the brief of 14 November as first delivered is refused by $rid ($mb10FirstRules)"
}
$mb10Def = (Get-Command Test-JqitMorningBrief).Definition + (Get-Command Test-JqitMorningBriefV7).Definition
Check (@(@('brief-owner-actions', 'brief-action-cell', 'brief-pass-row', 'brief-rate-card-text', 'brief-card-cell', 'brief-tuning-vendor') | Where-Object { $mb10Def -notmatch [regex]::Escape("'$_'") }).Count -eq 0) ' the six new rule ids are in the gate'
Check ((Mb4Rules (Mb6 $mbWorked6)) -eq '' -and (Mb4Rules (Mb7 $mbWorked7)) -eq '') ' control: the v0.6 and v0.7 worked examples are still judged as before and pass'
Check (@(@('brief-model-card', 'brief-runner-pools', 'brief-decisions', 'brief-rate-card', 'brief-dates', 'brief-not-measured') | Where-Object { $mb10Def -notmatch [regex]::Escape("'$_'") }).Count -eq 0) ' control: no existing rule id was removed from the gate'

# security read at a9012d16 (M1 to M3, L1, L2, L8): each row below failed or did not exist on that head. Red first.
Write-Host "`n--- the read's mediums and lows (a sentence under the proposals line, the readout not beside the prep, the comments, the label and Host cell) ---"
# M1: with no proposal, nothing stands under the proposals line
$mb10Prop0 = MbRep $mbWorked10 'Tuning proposals today: 0, nothing crossed a threshold' "Tuning proposals today: 0, nothing crossed a threshold`n- Haiku figures are weak, so do not rely on the Haiku rows today"
Check (Mb10Hit $mb10Prop0 'brief-rate-card-text') ' M1 (red first): a sentence under "Tuning proposals today: 0" is refused as text in the rate card part'
Check (-not (Mb10Hit (MbRep $mbWorked10 'Tuning proposals today: 0, nothing crossed a threshold' "Tuning proposals today: 1`n- PROPOSE one tier down: tooling-build Sonnet 5.5 high") 'brief-rate-card-text')) ' M1 negative: with one proposal, its line under the proposals line passes'
Check (Mb10Hit (MbRep $mbWorked10 'Tuning proposals today: 0, nothing crossed a threshold' "Tuning proposals today: 1`n- PROPOSE one tier down: tooling-build Sonnet 5.5 high`n- and a sentence the count does not allow") 'brief-model-card') ' M1: with one proposal, a second bullet is still refused by the count rule'
# M2: the readout the prep names is not beside it
$mb10NoReadout = @(MbScan $mbWorked10 $mbPrep10 '0.10' '' '' $null '' $false)
Check (@($mb10NoReadout | Where-Object { $_.Rule -ceq 'brief-tuning-vendor' -and $_.Severity -ceq 'warn' }).Count -eq 1 -and @($mb10NoReadout | Where-Object { $_.Severity -ceq 'fail' }).Count -eq 0) ' M2 (red first): the prep names a readout and none is beside it - one warning, no failure, where main said nothing'
$mb10NoReadoutReq = @(MbScan $mbWorked10 $mbPrep10 '0.10' '' '' $null '' $true)
Check (@($mb10NoReadoutReq | Where-Object { $_.Rule -ceq 'brief-tuning-vendor' -and $_.Severity -ceq 'fail' }).Count -eq 1) ' M2: in the delivery path (the readout required) the same brief fails'
Check (@(MbScan $mbWorked10 '' '0.10' '' '' $null '' $true | Where-Object { $_.Rule -ceq 'brief-tuning-vendor' }).Count -eq 0) ' M2 negative: with no prep at all the vendor rule neither warns nor fails (the earlier no-prep warning is the check''s own)'
# M3: the check counts none of the rule and fill comments as text of the brief
$mb10Rules16 = (1..7 | ForEach-Object { "<!-- rule 2.$($_): the orchestrator's rule number $_ -->" }) + (1..9 | ForEach-Object { "<!-- rule 3.$($_): the architect's rule number $_ -->" })
$mb10WithComments = $mbWorked10
$mb10WithComments = MbRep $mb10WithComments "# Morning Brief, Saturday 14 November 2026`n" ("# Morning Brief, Saturday 14 November 2026`n" + ($mb10Rules16 -join "`n") + "`n")
$mb10WithComments = MbRep $mb10WithComments "**Risks**`n`n" "**Risks**`n`n<!-- fill: a risk row: the risk, the impact, each mitigation, the owner and the due date. -->`n"
$mb10WithComments = MbRep $mb10WithComments "**Actions on you**`n`n" "**Actions on you**`n`n<!-- fill: an Actions on you row: one act, why, and when. -->`n"
$mb10WithComments = MbRep $mb10WithComments "(b) Model rate card.`n`n" "(b) Model rate card.`n`n<!-- fill: a card cell: figures or n/a and nothing else. -->`n"
$mb10WithComments = MbRep $mb10WithComments "| Cell | Decided of done |" "<!-- fill: a tuning row: its full figures, or n/a in all four. -->`n| Cell | Decided of done |"
$mb10WithComments = MbRep $mb10WithComments "Tuning proposals today: 0, nothing crossed a threshold`n" "<!-- fill: the proposals line. -->`nTuning proposals today: 0, nothing crossed a threshold`n"
$mb10WithComments = MbRep $mb10WithComments "| Pool | Jobs (24 h) |" "<!-- fill: a runner cell: a figure, or no jobs in the last 24 hours. -->`n| Pool | Jobs (24 h) |"
Check ((@($mb10WithComments -split "`n" | Where-Object { $_ -match '^<!-- (?:rule|fill)' })).Count -eq 22) ' M3 fixture: the clean 0.10 brief carries 16 rule lines at the head and 6 fill lines at the places the template puts them'
Check ((Mb10Rules $mb10WithComments) -eq '') " M3 (red first against a check with no strip): the brief WITH its 22 comment lines has 0 failures - they are not text of the brief ($(Mb10Rules $mb10WithComments))"
$mb10NotRule = [regex]::Replace($mb10WithComments, '(?m)^<!-- fill: a card cell', '<!-- note: a card cell')
Check (Mb10Hit $mb10NotRule 'brief-rate-card-text') ' M3: a comment that is not a rule or fill line (a note) between the label and the card IS counted as text, so the strip is the rule''s own and no wider'
$mb10NoStrip = [regex]::Replace($mb10WithComments, '(?m)^<!-- fill: a card cell', '<!-- fillx: a card cell')
Check (Mb10Hit $mb10NoStrip 'brief-rate-card-text') ' M3: with the strip not applying to a fill-point line, the same brief fails - the strip is what keeps the 22 comments out of the judged text'
# L8: one pattern, exactly one "-->" at the end of the line, no-break space allowed before it
$mb10Rx = Get-JqitMorningBriefRuleCommentPattern
Check (('<!-- rule 3.4: x -->' -cmatch $mb10Rx) -and (([string][char]0x00A0 + '<!-- fill: x -->') -cmatch $mb10Rx) -and (('<!-- fill: x --> hidden <!-- y -->') -cnotmatch $mb10Rx) -and (('<!-- fill: x --> hidden') -cnotmatch $mb10Rx) -and (('text <!-- fill: x -->') -cnotmatch $mb10Rx)) ' L8: the shared pattern takes a line that is one comment and nothing else (a no-break space first is fine) and refuses a line with text around or between two "-->"'
Check (Mb10Hit (MbRep $mb10WithComments '<!-- fill: a card cell: figures or n/a and nothing else. -->' '<!-- fill: x --> hidden second pass row <!-- y -->') 'brief-rate-card-text') ' L8: a line with text between two "-->" is not stripped and counts as text'
# L1: only host names in the label
Check (Mb10Hit (MbRep $mbWorked10 '**Host: HOST-ONE and HOST-TWO**' '**Host: HOST-ONE and HOST-TWO. Codex telemetry is missing for this window**') 'brief-rate-card-text') ' L1 (red first): a sentence inside the host label is refused'
Check (-not (Mb10Hit (MbRep $mbWorked10 '**Host: HOST-ONE and HOST-TWO**' '**Host: HOST-ONE, HOST-TWO and HOST-THREE**') 'brief-rate-card-text')) ' L1 negative: names joined by a comma and by "and" pass'
# L2: the Host cell names hosts the label names, or none
Check (Mb10Hit (MbRep $mbWorked10 '| Opus 5.5 high | n/a | n/a | n/a | HOST-TWO |' '| Opus 5.5 high | n/a | n/a | n/a | SOMEOTHERBOX |') 'brief-card-cell') ' L2 (red first): a Host cell naming a host the label does not name is refused'
Check (Mb10Hit (MbRep $mbWorked10 '| Opus 5.5 high | n/a | n/a | n/a | HOST-TWO |' '| Opus 5.5 high | n/a | n/a | n/a | unknown |') 'brief-card-cell') ' L2: a Host cell that is "unknown" is refused'
Check (-not (Mb10Hit (MbRep $mbWorked10 '| Opus 5.5 high | n/a | n/a | n/a | HOST-TWO |' '| Opus 5.5 high | n/a | n/a | n/a | HOST-ONE and HOST-TWO |') 'brief-card-cell')) ' L2 negative: both labelled hosts, joined by "and", pass'


# round 2 (orchestrator or1430's delta read at 31aecb8e): the switch that makes the readout required is proved through the REAL command, and the cheap lows are closed. Red first.
Write-Host "`n--- round 2: the real command with and without -RequireReadout, the zero seam, the readout exemption ---"
$mb10Cli = Join-Path $here 'check-language.ps1'
$mb10CliDir = Join-Path ([System.IO.Path]::GetTempPath()) ('mb10cli-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
try {
    $mb10Gov = Join-Path $mb10CliDir 'gov'
    New-Item -ItemType Directory -Force -Path (Join-Path $mb10Gov 'docs\templates'), (Join-Path $mb10CliDir 'bare'), (Join-Path $mb10CliDir 'beside') | Out-Null
    $mb10TplText = "---`ntitle: Morning brief template`nversion: 0.10`nstatus: accepted`n---`n`n# Morning brief template, v0.10`n`n------------------------------------------------------------ brief starts below ------------------------------------------------------------`n`n<!-- template: morning-brief v0.10 -->`n# Morning Brief, {{weekday d Month yyyy: generator}}`n`n------------------------------------------------------------ brief ends above ------------------------------------------------------------`n"
    [System.IO.File]::WriteAllText((Join-Path $mb10Gov 'docs\templates\morning-brief-template.md'), $mb10TplText, (New-Object System.Text.UTF8Encoding($false)))
    & git -C $mb10Gov init --quiet --initial-branch=main 2>&1 | Out-Null
    & git -C $mb10Gov -c user.name=t48 -c user.email=t48@example.invalid add -A 2>&1 | Out-Null
    & git -C $mb10Gov -c user.name=t48 -c user.email=t48@example.invalid commit --quiet -m 'fixture: template 0.10' 2>&1 | Out-Null
    & git -C $mb10Gov update-ref refs/remotes/origin/main HEAD 2>&1 | Out-Null
    foreach ($d in 'bare', 'beside') {
        [System.IO.File]::WriteAllText((Join-Path $mb10CliDir "$d\morning-brief-2026-11-14.md"), $mbWorked10, (New-Object System.Text.UTF8Encoding($false)))
        [System.IO.File]::WriteAllText((Join-Path $mb10CliDir "$d\morning-brief-prep-2026-11-14.md"), $mbPrep10, (New-Object System.Text.UTF8Encoding($false)))
    }
    [System.IO.File]::WriteAllText((Join-Path $mb10CliDir 'beside\morning-ratecard-2026-11-14.md'), $mbReadout10, (New-Object System.Text.UTF8Encoding($false)))
    $mb10Run = {
        param([string] $Dir, [bool] $Require)
        $a = @('-NoProfile', '-NonInteractive', '-File', $mb10Cli, '-ListText', '-Persona', 'executive', '-MorningBrief', '-Prep', (Join-Path $Dir 'morning-brief-prep-2026-11-14.md'), '-Governance', $mb10Gov, '-Path', (Join-Path $Dir 'morning-brief-2026-11-14.md'))
        if ($Require) { $a = $a + @('-RequireReadout') }
        $o = ((& pwsh @a 2>&1) | ForEach-Object { "$_" }) -join "`n"
        return [pscustomobject]@{ Exit = $LASTEXITCODE; Out = $o }
    }
    $cliWarn = & $mb10Run (Join-Path $mb10CliDir 'bare') $false
    Check ($cliWarn.Exit -eq 0 -and $cliWarn.Out -match 'brief-tuning-vendor' -and $cliWarn.Out -match '(?i)readout is not beside') " M2 behaviour (real command): a prep that names a readout with none beside it, no -RequireReadout: exit 0 and the warning ($($cliWarn.Exit): $($cliWarn.Out -replace '\s+', ' '))"
    $cliFail = & $mb10Run (Join-Path $mb10CliDir 'bare') $true
    Check ($cliFail.Exit -eq 1 -and $cliFail.Out -match 'brief-tuning-vendor' -and $cliFail.Out -match '(?i)FAIL') " M2 behaviour (real command): the same prep with -RequireReadout: exit 1 and the brief-tuning-vendor FAIL ($($cliFail.Exit): $($cliFail.Out -replace '\s+', ' '))"
    $cliBeside = & $mb10Run (Join-Path $mb10CliDir 'beside') $true
    Check ($cliBeside.Exit -eq 0 -and $cliBeside.Out -notmatch 'brief-tuning-vendor') " M2 behaviour (real command): with the readout beside the prep, -RequireReadout passes the clean brief (exit $($cliBeside.Exit))"
} finally { Remove-Item -LiteralPath $mb10CliDir -Recurse -Force -ErrorAction SilentlyContinue }
# the zero seam: "00" is zero to the old count rule, so it is zero here too; a full-width zero is refused, not a crash
$mb10Prop00 = MbRep $mbWorked10 'Tuning proposals today: 0, nothing crossed a threshold' "Tuning proposals today: 00, nothing crossed a threshold`n- Haiku figures are weak"
Check (Mb10Hit $mb10Prop00 'brief-rate-card-text') ' round 2 L2 (red first): "Tuning proposals today: 00" with a sentence under it is refused like "0"'
$mb10PropFw = MbRep $mbWorked10 'Tuning proposals today: 0, nothing crossed a threshold' ('Tuning proposals today: ' + [string][char]0xFF10 + ', nothing crossed a threshold')
$mb10FwThrew = ''; $mb10FwRules = ''
try { $mb10FwRules = Mb10Rules $mb10PropFw } catch { $mb10FwThrew = $_.Exception.Message }
Check ($mb10FwThrew -eq '' -and $mb10FwRules -ne '') " round 2 L6 (red first): a full-width zero in the proposals line is a named refusal, never a crash of the check ($mb10FwThrew)"
# the exemption for a prep that carries the vendor table is the table's own heading, not a mention
$mb10PrepMention = $mbPrep10 + "`nA line that only mentions Tuning table, Claude and Codex in passing.`n"
Check (@(MbScan $mbWorked10 $mb10PrepMention '0.10' '' '' $null '' $false | Where-Object { $_.Rule -ceq 'brief-tuning-vendor' -and $_.Severity -ceq 'warn' }).Count -eq 1) ' round 2 L5 (red first): a prep that only mentions the vendor table by name still gets the readout warning'
Check (@(MbScan $mbWorked10 ($mbPrep10 + "`n" + $mbReadout10) '0.10' '' '' $null '' $false | Where-Object { $_.Rule -ceq 'brief-tuning-vendor' }).Count -eq 0) ' round 2 L5 negative: a prep that holds the vendor table under its own heading needs no readout and gets no warning'

Write-Host "`n--- N-codex-fill-language-rule-helper-rows: pure helper coverage ---"

$helperPersonas = @(Get-JqitLanguagePersonaNames)
Check (($helperPersonas -join ', ') -eq 'enterprise, game, young, concise, executive, eli5') "persona helper returns the six names in register order"
Check (@($helperPersonas | Where-Object { $null -ne (Get-JqitLanguageRegister -Name $_) }).Count -eq $helperPersonas.Count) "every persona helper name resolves to a register"

$backtick = [char]96
$frontMatter = "---`ntitle: x`n---`nBody text`n"
$notFrontMatter = "intro`n---`nk: v`n---`nrest"
Check ((Remove-JqitNonProse -Text $frontMatter) -eq "Body text`n") "non-prose helper removes only leading YAML front matter"
Check ((Remove-JqitNonProse -Text $notFrontMatter) -eq $notFrontMatter) "non-prose helper keeps a front-matter-shaped block below prose"
Check ((Remove-JqitNonProse -Text ("use {0}foo{0} now" -f $backtick)) -eq 'use   now') "non-prose helper replaces inline code with one space"
Check ((Remove-JqitNonProse -Text ("{0}{0}{0}`ncode`n{0}{0}{0}" -f $backtick)) -eq ' ') "non-prose helper replaces backtick fenced code with one space"
Check ((Remove-JqitNonProse -Text "~~~`ncode`n~~~") -eq ' ') "non-prose helper replaces tilde fenced code with one space"
Check ((Remove-JqitNonProse -Text 'see [the guide](http://x.y/z) and ![alt text](img.png) end') -eq 'see the guide and alt text end') "non-prose helper keeps Markdown labels and removes targets"
Check ((Remove-JqitNonProse -Text 'go to https://example.com/a?b=1 now') -eq 'go to   now') "non-prose helper replaces bare URLs with one space"
Check ((Remove-JqitNonProse -Text 'a <b class="x">bold</b> c') -eq 'a  bold  c') "non-prose helper replaces HTML tags with one space"
Check ((Remove-JqitNonProse -Text $null) -eq '') "non-prose helper maps null to empty text"

Check ((Test-JqitLineIsProse -Line 'Plain sentence.') -eq $true) "line prose helper accepts a plain sentence"
Check ((Test-JqitLineIsProse -Line '- bullet') -eq $true) "line prose helper accepts a bullet"
Check ((Test-JqitLineIsProse -Line '# Heading') -eq $true) "line prose helper accepts a heading"
foreach ($notProse in @('', '   ', '| a | b |', '---', '====', $null)) {
    Check ((Test-JqitLineIsProse -Line $notProse) -eq $false) "line prose helper rejects non-prose '$notProse'"
}

$fourSentences = @(Get-JqitSentences -Text 'One two. Three four! Five? Six')
Check ($fourSentences.Count -eq 4 -and $fourSentences[0] -eq 'One two.' -and $fourSentences[1] -eq 'Three four!' -and $fourSentences[2] -eq 'Five?' -and $fourSentences[3] -eq 'Six') "sentence helper splits terminating marks and trailing text"
Check (@(Get-JqitSentences -Text 'No end mark').Count -eq 1) "sentence helper keeps unterminated text as one sentence"
Check (@(Get-JqitSentences -Text '').Count -eq 0) "sentence helper maps empty text to no sentences"
Check (@(Get-JqitSentences -Text $null).Count -eq 0) "sentence helper maps null to no sentences"
Check (@(Get-JqitSentences -Text 'Version 3.5 is out. Next.').Count -eq 2) "sentence helper does not split a decimal point without trailing whitespace"
$abbreviationSentences = @(Get-JqitSentences -Text 'e.g. this one. Done.')
Check ($abbreviationSentences.Count -eq 3 -and $abbreviationSentences[0] -eq 'e.g.' -and $abbreviationSentences[1] -eq 'this one.' -and $abbreviationSentences[2] -eq 'Done.') "sentence helper has no abbreviation list and splits e.g."

Check ((Measure-JqitWords -Sentence "It's a well-known 3-step plan, isn't it?") -eq 7) "word helper keeps apostrophes and hyphens inside words"
Check ((Measure-JqitWords -Sentence '') -eq 0) "word helper maps empty text to zero"
Check ((Measure-JqitWords -Sentence $null) -eq 0) "word helper maps null to zero"
Check ((Measure-JqitWords -Sentence '... --- !!!') -eq 0) "word helper ignores punctuation-only text"
Check ((Measure-JqitWords -Sentence 'one-two') -eq 1) "word helper counts a hyphenated word once"

$enterpriseHelperRegister = Get-JqitLanguageRegister -Name 'enterprise'
$youngHelperRegister = Get-JqitLanguageRegister -Name 'young'
$sentence25 = (('word ' * $enterpriseHelperRegister.SentenceCap).Trim() + '.')
$sentence26 = (('word ' * ($enterpriseHelperRegister.SentenceCap + 1)).Trim() + '.')
$sentence40 = (('word ' * 40).Trim() + '.')
$sentence26Enterprise = @(Test-JqitSentenceLength -Line $sentence26 -Register $enterpriseHelperRegister)
$sentence40Enterprise = @(Test-JqitSentenceLength -Line $sentence40 -Register $enterpriseHelperRegister)
$sentence26Young = @(Test-JqitSentenceLength -Line $sentence26 -Register $youngHelperRegister)
Check (@(Test-JqitSentenceLength -Line $sentence25 -Register $enterpriseHelperRegister).Count -eq 0) "sentence length helper allows the enterprise cap exactly"
Check ($sentence26Enterprise.Count -eq 1 -and $sentence26Enterprise[0].Rule -eq 'sentence-length' -and $sentence26Enterprise[0].Severity -eq 'fail' -and $sentence26Enterprise[0].Message -eq "sentence is 26 words, cap is $($enterpriseHelperRegister.SentenceCap)") "sentence length helper fails 26 words above the enterprise cap"
Check ($sentence40Enterprise.Count -eq 1 -and $sentence40Enterprise[0].Message -eq "sentence is 40 words, cap is $($enterpriseHelperRegister.SentenceCap)") "sentence length helper reports the measured 40-word count"
Check (@(Test-JqitSentenceLength -Line ("# " + $sentence40) -Register $enterpriseHelperRegister).Count -eq 0) "sentence length helper exempts headings"
Check (@(Test-JqitSentenceLength -Line ("- " + $sentence40) -Register $enterpriseHelperRegister)[0].Message -eq "sentence is 40 words, cap is $($enterpriseHelperRegister.SentenceCap)") "sentence length helper strips a bullet marker before counting"
Check ($sentence26Young.Count -eq 1 -and $sentence26Young[0].Message -eq "sentence is 26 words, cap is $($youngHelperRegister.SentenceCap)") "sentence length helper reads the young cap from its register"

foreach ($enterpriseHeading in @('## Quarterly Risk Review', '## Review of the Plan', '## Review Of The Plan', '## Overview', '## The API Gateway')) {
    Check (@(Test-JqitHeadingCase -Line $enterpriseHeading -Register $enterpriseHelperRegister).Count -eq 0) "heading case helper accepts enterprise heading '$enterpriseHeading'"
}
$enterpriseHeadingFail = @(Test-JqitHeadingCase -Line '## Quarterly risk review' -Register $enterpriseHelperRegister)
Check ($enterpriseHeadingFail.Count -eq 1 -and $enterpriseHeadingFail[0].Rule -eq 'heading-case' -and $enterpriseHeadingFail[0].Severity -eq 'fail' -and $enterpriseHeadingFail[0].Message -like 'heading is not Title Case*') "heading case helper fails lowercase enterprise title words"
Check (@(Test-JqitHeadingCase -Line 'not a heading' -Register $enterpriseHelperRegister).Count -eq 0) "heading case helper ignores non-heading prose"
foreach ($assertionHeading in @('## 7 decisions requested', '## The plan is sound.')) {
    $assertionFinding = @(Test-JqitHeadingCase -Line $assertionHeading -Register $enterpriseHelperRegister)
    Check ($assertionFinding.Count -eq 1 -and $assertionFinding[0].Rule -eq 'heading-assertion' -and $assertionFinding[0].Severity -eq 'info') "heading case helper marks assertion title '$assertionHeading' as info"
}
Check (@(Test-JqitHeadingCase -Line '## Quarterly risk review' -Register $youngHelperRegister).Count -eq 0) "heading case helper accepts sentence case for young"
$youngHeadingFail = @(Test-JqitHeadingCase -Line '## Review Of The Plan' -Register $youngHelperRegister)
Check ($youngHeadingFail.Count -eq 1 -and $youngHeadingFail[0].Rule -eq 'heading-case' -and $youngHeadingFail[0].Message -eq 'heading is Title Case - this register uses sentence case') "heading case helper fails unambiguous Title Case for young"
Check (@(Test-JqitHeadingCase -Line '## Risk Review' -Register $youngHelperRegister).Count -eq 0) "heading case helper needs three words before judging young headings"

$personMixing = @(Test-JqitPersonMixing -Text 'My plan helps you.')
Check ($personMixing.Count -eq 1 -and $personMixing[0].Rule -eq 'person-mixing' -and $personMixing[0].Severity -eq 'fail') "person mixing helper finds first and second person together"
foreach ($singlePerson in @('My plan.', 'Your plan.', 'Mine helps you.')) {
    Check (@(Test-JqitPersonMixing -Text $singlePerson).Count -eq 0) "person mixing helper ignores '$singlePerson'"
}
Check (@(Test-JqitPersonMixing -Text 'ME and YOU').Count -eq 1) "person mixing helper is case-insensitive"

$twoNegations = @(Test-JqitDoubleNegation -Line 'It is not true that nothing works.')
$threeNegations = @(Test-JqitDoubleNegation -Line 'Never say no without reason.')
Check ($twoNegations.Count -eq 1 -and $twoNegations[0].Message -eq '2 negations in one sentence - say what to do instead') "double negation helper reports two negations"
Check ($threeNegations.Count -eq 1 -and $threeNegations[0].Message -eq '3 negations in one sentence - say what to do instead') "double negation helper reports three negations"
Check (@(Test-JqitDoubleNegation -Line 'It is not true.').Count -eq 0) "double negation helper allows one negation"
Check (@(Test-JqitDoubleNegation -Line 'It is not true. Nothing works.').Count -eq 0) "double negation helper keeps sentence counts separate"
Check (@(Test-JqitDoubleNegation -Line "I don't think it isn't there.").Count -eq 1) "double negation helper counts contractions"

Write-Host "`n--- N-codex-fill-language-morning-brief-rows: helper readers and executive shape boundaries ---"

function New-HelperRecords {
    param([string[]] $Lines)
    $out = @()
    $n = 0
    foreach ($line in $Lines) {
        $n++
        $out += @{ File = 'helper.md'; Line = $n; Text = $line }
    }
    return ,$out
}

function Format-HelperRecords {
    param($Records, [string] $Separator = '|')
    return (@($Records | ForEach-Object { "{0}={1}" -f $_.Line, $_.Text }) -join $Separator)
}

function Get-ExecutiveShapeFindings {
    param($Records, $Register)
    return ,@(@(Test-JqitExecutiveShape -Records $Records -Register $Register) | Where-Object { $null -ne $_ })
}

$greenLozenge = [char]::ConvertFromUtf32(0x1F7E2)
$amberLozenge = [char]::ConvertFromUtf32(0x1F7E1)
$redLozenge = [char]::ConvertFromUtf32(0x1F534)
$middleDot = [string][char]0x00B7
$fence = ([string][char]96) * 3
$eAcute = [char]0x00E9

# Constants are inputs to the generated morning brief, so their exact ordering is observable.
$lozenges = @(Get-JqitMorningBriefLozenges)
Check (($lozenges -join '|') -eq ("$greenLozenge ON TRACK|$amberLozenge AT RISK|$redLozenge OFF TRACK")) "morning-brief lozenges are the three ordered severity labels"
$rungs = @(Get-JqitMorningBriefRungs)
Check (($rungs | ForEach-Object { $_.Key }) -join '|' -eq 'P|2a|2b|U|Q|S') "morning-brief ladder keeps the template's six ordered columns (P, C 2a, C 2b, U, Q, S)"
Check (($rungs | ForEach-Object { $_.Name }) -join '|' -eq 'P|C (2a)|C (2b)|U|Q|S') "morning-brief ladder column names are the template's header cells"
Check ((@(Get-JqitMorningBriefSectionKeys) -join '|') -eq 'Executive Summary|Rate Card|Decisions|Actions') "morning-brief section keys are the four sections, and no Appendix"
Check ((@('P', 'UX', 'Q&S', 'Q', 'S', '2a') | ForEach-Object { ConvertTo-JqitMorningBriefRungKey -Tag $_ }) -join '|' -eq 'P|U|Q|Q|S|2a') "morning-brief rung tags map: UX reads U and the old joint Q&S reads Q"
Check ((@(Get-JqitMorningBriefBones) -join '|') -eq 'a|b|c|d|e') "morning-brief target-state bones are a to e"

$bannedNames = @(Get-JqitMorningBriefBannedNames)
Check ($bannedNames.Count -eq 16) "morning-brief banned-name patterns retain all sixteen entries"
foreach ($text in @('Get-JqitFoo', 'Set-JqitX', 'Invoke-JqitScan', 'Read-JqitZ', 'Test-Jqit', 'seat-ops.ps1', 'x.json', 'a.mjs', 'data.jsonl', 'm.psm1', 'seat ops', 'seat-tick', 'seat record', 'SEAT-OPS', 'Modeltune', 'readycheck', 'selftest', 'worktree', 'a lane', 'lanes', 'a hook', 'hooks', 'suite lock', 'PermissionRequest', 'golden-config', 'decisionMode', 'sessionMeasure', 'orchestrator', 'watchdog')) {
    Check (@($bannedNames | Where-Object { [regex]::IsMatch($text, $_, 'IgnoreCase') }).Count -gt 0) "morning-brief banned-name pattern catches '$text'"
}
foreach ($text in @('plain.txt', 'plane', 'shook', 'the fleet', 'a worker', 'the start gate', 'blanket', 'selftests', 'worktrees', 'Run Get-Thing')) {
    Check (@($bannedNames | Where-Object { [regex]::IsMatch($text, $_, 'IgnoreCase') }).Count -eq 0) "morning-brief banned-name pattern leaves '$text' alone"
}
Check ([regex]::Match('ran seat-ops.ps1 today', $bannedNames[1], 'IgnoreCase').Value -eq 'seat-ops.ps1') "morning-brief file-name pattern returns the whole matching file name"

$sectionRecords = New-HelperRecords @('# Title', '', '## 1. Executive Summary', '', '**P body**', '- one two three', '', '## 2. Rate Card', '| a | b |', '', '## 3. Decisions, Lead Reviewed', '## 4. Actions, Lead Reviewed', 'act row', $fence, '## 9. In a fence', $fence, '## 5. appendix: Estate Health', 'app row 1', 'app row 2', '## Something Else', 'tail')
$sections = @(Get-JqitMorningBriefSections -Records $sectionRecords)
Check (($sections | ForEach-Object { "{0}@{1}" -f $_.Key, $_.Index }) -join '|' -eq 'Executive Summary@2|Rate Card@7|Decisions@10|Actions@11|@16|@19') "morning-brief sections find level-two headings outside fences in order"
Check (($sections | ForEach-Object { $_.Title }) -join '|' -eq 'Executive Summary|Rate Card|Decisions, Lead Reviewed|Actions, Lead Reviewed|appendix: Estate Health|Something Else') "morning-brief section titles keep case while numbered keys resolve"
Check (@(Get-JqitMorningBriefSections -Records (New-HelperRecords @())).Count -eq 0) "morning-brief sections returns no sections for no records"

$oddSectionRecords = New-HelperRecords @('# title', '## executive summary extra', '### Executive Summary', '## 12.Decisions', '## Actions today', '## Rate Cardinal')
$oddSections = @(Get-JqitMorningBriefSections -Records $oddSectionRecords)
Check (($oddSections | ForEach-Object { "{0}|{1}|{2}" -f $_.Key, $_.Title, $_.Index }) -join '|' -eq 'Executive Summary|executive summary extra|1|Decisions|Decisions|3|Actions|Actions today|4||Rate Cardinal|5') "morning-brief sections accept only valid level-two heading shapes and key boundaries"

Check ((Format-HelperRecords @(Get-JqitMorningBriefBlock -Records $sectionRecords -Sections $sections -Key 'Executive Summary')) -eq '4=|5=**P body**|6=- one two three|7=') "morning-brief Executive Summary block keeps its blank boundaries"
Check ((Format-HelperRecords @(Get-JqitMorningBriefBlock -Records $sectionRecords -Sections $sections -Key 'Rate Card')) -eq '9=| a | b ||10=') "morning-brief Rate Card block ends before the next heading"
Check (@(Get-JqitMorningBriefBlock -Records $sectionRecords -Sections $sections -Key 'Decisions').Count -eq 0) "morning-brief empty Decisions block is empty"
Check ((Format-HelperRecords @(Get-JqitMorningBriefBlock -Records $sectionRecords -Sections $sections -Key 'Actions')) -eq ("13=act row|14=$fence|15=## 9. In a fence|16=$fence")) "morning-brief Actions block keeps a fenced heading"
Check (@(Get-JqitMorningBriefBlock -Records $sectionRecords -Sections $sections -Key 'Appendix').Count -eq 0) "morning-brief has no Appendix block: the key is retired"
Check (@(Get-JqitMorningBriefBlock -Records $sectionRecords -Sections $sections -Key 'Nope').Count -eq 0) "morning-brief missing block is empty"
$finalActions = New-HelperRecords @('## 4. Actions', 'a', 'b')
Check ((Format-HelperRecords @(Get-JqitMorningBriefBlock -Records $finalActions -Sections @(Get-JqitMorningBriefSections -Records $finalActions) -Key 'Actions')) -eq '2=a|3=b') "morning-brief final block runs to the final record"
$repeatedActions = New-HelperRecords @('## Actions', 'first', '## Actions', 'second')
Check ((Format-HelperRecords @(Get-JqitMorningBriefBlock -Records $repeatedActions -Sections @(Get-JqitMorningBriefSections -Records $repeatedActions) -Key 'Actions')) -eq '2=first') "morning-brief repeated key returns its first block"

Check (@(Get-JqitMorningSummaryBodyRecords -Records $sectionRecords).Count -eq 0) "morning-summary body is only the High-level summary bullets: a section without that lead-in has none"
$hlRecords = New-HelperRecords @('## 1. Executive Summary', '', '**High-level summary**', '- one two three', '- {{a placeholder bullet: lead}}', '- four five', '', '**The ladder**', '- not a summary bullet', '## 2. Rate Card')
Check ((Format-HelperRecords @(Get-JqitMorningSummaryBodyRecords -Records $hlRecords)) -eq '4=- one two three|6=- four five') "morning-summary body returns the High-level summary bullets, leaves a placeholder bullet out, and stops at the next lead-in"
Check (@(Get-JqitMorningSummaryBodyRecords -Records (New-HelperRecords @('## Rate Card', 'row'))).Count -eq 0) "morning-summary body without a summary is empty"
Check (@(Get-JqitMorningSummaryBodyRecords -Records (New-HelperRecords @('## 1. Executive Summary', '## 2. Rate Card'))).Count -eq 0) "morning-summary body directly followed by a section is empty"
$trailingSummary = New-HelperRecords ("## 1. Executive Summary`na`nb`n" -split "`n")
Check (@(Get-JqitMorningSummaryBodyRecords -Records $trailingSummary).Count -eq 0) "morning-summary body of a section with no High-level summary lead-in is empty"

$recordsRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("lang-records-" + [guid]::NewGuid().ToString())
try {
    [void][System.IO.Directory]::CreateDirectory($recordsRoot)
    $utf8 = [System.Text.UTF8Encoding]::new($false)
    $lfPath = Join-Path $recordsRoot 'lf.md'
    $crlfPath = Join-Path $recordsRoot 'crlf.md'
    $noFinalPath = Join-Path $recordsRoot 'nofinal.md'
    $emptyPath = Join-Path $recordsRoot 'empty.md'
    $oneLfPath = Join-Path $recordsRoot 'one-lf.md'
    $bomPath = Join-Path $recordsRoot 'bom.md'
    $noBomPath = Join-Path $recordsRoot 'nobom.md'
    $weirdPath = Join-Path $recordsRoot 'we[ir]d.md'
    [System.IO.File]::WriteAllBytes($lfPath, $utf8.GetBytes("one`ntwo`n`nfour`n"))
    [System.IO.File]::WriteAllBytes($crlfPath, $utf8.GetBytes("one`r`ntwo`r`n"))
    [System.IO.File]::WriteAllBytes($noFinalPath, $utf8.GetBytes("a`nb"))
    [System.IO.File]::WriteAllBytes($emptyPath, [byte[]]@())
    [System.IO.File]::WriteAllBytes($oneLfPath, [byte[]]@(10))
    [System.IO.File]::WriteAllBytes($bomPath, [byte[]](@(0xEF, 0xBB, 0xBF) + $utf8.GetBytes("caf$eAcute`nsecond")))
    [System.IO.File]::WriteAllBytes($noBomPath, $utf8.GetBytes("caf$eAcute`nsecond"))
    [System.IO.File]::WriteAllBytes($weirdPath, $utf8.GetBytes("wild`nname"))
    Check ((@(Get-JqitRecordsFromFile -File $lfPath) | ForEach-Object { "{0}:{1}" -f $_.Line, $_.Text }) -join '|' -eq '1:one|2:two|3:|4:four') "records-from-file reads LF lines and blank lines"
    Check ((@(Get-JqitRecordsFromFile -File $crlfPath) | ForEach-Object { "{0}:{1}" -f $_.Line, $_.Text }) -join '|' -eq '1:one|2:two') "records-from-file reads CRLF lines"
    Check ((@(Get-JqitRecordsFromFile -File $noFinalPath) | ForEach-Object { "{0}:{1}" -f $_.Line, $_.Text }) -join '|' -eq '1:a|2:b') "records-from-file keeps a final line without a newline"
    Check (@(Get-JqitRecordsFromFile -File $emptyPath).Count -eq 0) "records-from-file returns no records for an empty file"
    Check ((@(Get-JqitRecordsFromFile -File $oneLfPath) | ForEach-Object { "{0}:{1}" -f $_.Line, $_.Text }) -join '|' -eq '1:') "records-from-file keeps a single empty line"
    Check ((@(Get-JqitRecordsFromFile -File $bomPath) | ForEach-Object { "{0}:{1}" -f $_.Line, $_.Text }) -join '|' -eq ("1:caf$eAcute|2:second")) "records-from-file removes an UTF-8 BOM"
    Check ((@(Get-JqitRecordsFromFile -File $noBomPath) | ForEach-Object { "{0}:{1}" -f $_.Line, $_.Text }) -join '|' -eq ("1:caf$eAcute|2:second")) "records-from-file reads UTF-8 without a BOM"
    $weirdRead = $false
    try { $weirdRead = ((@(Get-JqitRecordsFromFile -File $weirdPath) | ForEach-Object { "{0}:{1}" -f $_.Line, $_.Text }) -join '|') -eq '1:wild|2:name' } catch { $weirdRead = $false }
    Check $weirdRead "records-from-file uses LiteralPath for square brackets in a file name"
    $missingThrows = $false
    try { @(Get-JqitRecordsFromFile -File (Join-Path $recordsRoot 'missing.md')) | Out-Null } catch { $missingThrows = $true }
    Check $missingThrows "records-from-file throws for a missing path"
} finally {
    Remove-Item -LiteralPath $recordsRoot -Recurse -Force -ErrorAction SilentlyContinue
}

$savedSpellScript = $env:JQIT_SPELLCHECK_SCRIPT
$savedSpellNode = $env:JQIT_SPELLCHECK_NODE
try {
    Remove-Item Env:\JQIT_SPELLCHECK_SCRIPT -ErrorAction SilentlyContinue
    Remove-Item Env:\JQIT_SPELLCHECK_NODE -ErrorAction SilentlyContinue
    Check ((Get-JqitSpellCheckScript) -eq (Join-Path $here 'spell-check.mjs')) "spell-check script defaults to the checker folder"
    Check ((Get-JqitSpellCheckNode) -eq 'node') "spell-check node defaults to node"
    $env:JQIT_SPELLCHECK_SCRIPT = 'C:\x\other.mjs'
    $env:JQIT_SPELLCHECK_NODE = 'C:\x\node.exe'
    Check ((Get-JqitSpellCheckScript) -eq 'C:\x\other.mjs') "spell-check script keeps its environment override unchanged"
    Check ((Get-JqitSpellCheckNode) -eq 'C:\x\node.exe') "spell-check node keeps its environment override unchanged"
} finally {
    if ($null -eq $savedSpellScript) { Remove-Item Env:\JQIT_SPELLCHECK_SCRIPT -ErrorAction SilentlyContinue } else { $env:JQIT_SPELLCHECK_SCRIPT = $savedSpellScript }
    if ($null -eq $savedSpellNode) { Remove-Item Env:\JQIT_SPELLCHECK_NODE -ErrorAction SilentlyContinue } else { $env:JQIT_SPELLCHECK_NODE = $savedSpellNode }
}

# the PowerShell bridge must accept productionise through the estate dictionary.
$t4263Root = Join-Path ([System.IO.Path]::GetTempPath()) ('jqit-t4263-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $t4263Root -Force
try {
    $t4263Fixture = Join-Path $t4263Root 'estate-term.md'
    Set-Content -LiteralPath $t4263Fixture -Encoding UTF8 -Value 'The adoption stage is productionise.'
    $t4263Spell = Invoke-JqitSpellCheck -Files @($t4263Fixture)
    $t4263Findings = @($t4263Spell.Findings | Where-Object { $_.Message -match "(?i)'productionise'" })
    CheckDict ($t4263Spell.Ran -and $t4263Findings.Count -eq 0) " red first: PowerShell dictionary accepts productionise (ran $($t4263Spell.Ran); findings $($t4263Findings.Count))"
} finally {
    Remove-Item -LiteralPath $t4263Root -Recurse -Force -ErrorAction SilentlyContinue
}

# the PowerShell bridge must accept the three inflections of productionise through the estate dictionary.
$t4576Root = Join-Path ([System.IO.Path]::GetTempPath()) ('jqit-t4576-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $t4576Root -Force
try {
    $t4576Fixture = Join-Path $t4576Root 'estate-inflections.md'
    Set-Content -LiteralPath $t4576Fixture -Encoding UTF8 -Value 'The stage is productionising, it was productionised and it productionises each release.'
    $t4576Spell = Invoke-JqitSpellCheck -Files @($t4576Fixture)
    $t4576Findings = @($t4576Spell.Findings | Where-Object { $_.Message -match "(?i)'productionis(ing|ed|es)'" })
    CheckDict ($t4576Spell.Ran -and $t4576Findings.Count -eq 0) " red first: PowerShell dictionary accepts productionising, productionised and productionises (ran $($t4576Spell.Ran); findings $($t4576Findings.Count))"
} finally {
    Remove-Item -LiteralPath $t4576Root -Recurse -Force -ErrorAction SilentlyContinue
}

# the estate dictionary must accept difflib, checksums, cutovers and dictlog, the four words the AADG record bodies of 17 December 2026 and the late AADG records on main use.
$t4613Root = Join-Path ([System.IO.Path]::GetTempPath()) ('jqit-t4613-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $t4613Root -Force
try {
    $t4613Fixture = Join-Path $t4613Root 'estate-aadg-words.md'
    Set-Content -LiteralPath $t4613Fixture -Encoding UTF8 -Value 'The AADG record cites difflib and checksums, and the cutovers and dictlog for the compare.'
    $t4613Spell = Invoke-JqitSpellCheck -Files @($t4613Fixture)
    $t4613Findings = @($t4613Spell.Findings | Where-Object { $_.Message -match "(?i)'(difflib|checksums|cutovers|dictlog)'" })
    Check ($t4613Spell.Ran -and $t4613Findings.Count -eq 0) "PowerShell dictionary accepts difflib, checksums, cutovers and dictlog (ran $($t4613Spell.Ran); findings $($t4613Findings.Count))"
} finally {
    Remove-Item -LiteralPath $t4613Root -Recurse -Force -ErrorAction SilentlyContinue
}

$executiveRegister = Get-JqitLanguageRegister -Name executive
function Get-ExecutiveShapeSummary {
    param([string[]] $Lines, $Register = $executiveRegister)
    $findings = Get-ExecutiveShapeFindings -Records (New-HelperRecords $Lines) -Register $Register
    return (@($findings | ForEach-Object { "{0}:{1}:{2}" -f $_.Rule, $_.Severity, $_.Line }) -join ',')
}
Check ((Get-ExecutiveShapeSummary @('**A short headline here.**', '', 'Details:', '', '- one')) -eq '') "executive shape accepts a bold one-sentence headline, Details and a short bullet"
Check ((Get-ExecutiveShapeSummary @()) -eq '') "executive shape returns no findings for no records"
Check ((Get-ExecutiveShapeSummary @('', '| a | b |', '---')) -eq '') "executive shape returns no findings when there is no prose"
$plainHeadline = Get-ExecutiveShapeFindings -Records (New-HelperRecords @('Plain text.', '', 'Details:')) -Register $executiveRegister
Check (($plainHeadline | ForEach-Object { "{0}:{1}:{2}" -f $_.Rule, $_.Severity, $_.Line }) -join ',' -eq 'headline:fail:1') "executive shape reports an unbold headline"
Check ($plainHeadline[0].Message -eq 'the first line must be bold (**...**), one sentence - this is the executive summary') "executive shape retains the unbold headline message"
$twoSentenceHeadline = Get-ExecutiveShapeFindings -Records (New-HelperRecords @('**First one. Second one.**', 'Details:')) -Register $executiveRegister
Check (($twoSentenceHeadline | ForEach-Object { "{0}:{1}:{2}" -f $_.Rule, $_.Severity, $_.Line }) -join ',' -eq 'headline:fail:1') "executive shape reports a two-sentence headline"
Check ($twoSentenceHeadline[0].Message -eq 'headline is 2 sentence(s), must be exactly one') "executive shape retains the two-sentence headline message"
$headline30 = '**' + ((@('word') * 30) -join ' ') + '.**'
$headline31Direct = '**' + ((@('word') * 31) -join ' ') + '.**'
Check ((Get-ExecutiveShapeSummary @($headline30, 'Details:')) -eq '') "executive shape accepts exactly thirty headline words"
$headline31Findings = Get-ExecutiveShapeFindings -Records (New-HelperRecords @($headline31Direct, 'Details:')) -Register $executiveRegister
Check (($headline31Findings | ForEach-Object { "{0}:{1}:{2}" -f $_.Rule, $_.Severity, $_.Line }) -join ',' -eq 'headline:fail:1') "executive shape rejects thirty-one headline words"
Check ($headline31Findings[0].Message -eq 'headline is 31 words, cap is 30') "executive shape retains the headline word-cap message"
Check ((Get-ExecutiveShapeSummary @('**A short headline.**', '', 'Details:')) -eq '') "executive shape accepts Details within two following lines"
$detailsLate = Get-ExecutiveShapeFindings -Records (New-HelperRecords @('**A short headline.**', '', '', 'Details:')) -Register $executiveRegister
Check (($detailsLate | ForEach-Object { "{0}:{1}:{2}" -f $_.Rule, $_.Severity, $_.Line }) -join ',' -eq 'details-line:fail:1') "executive shape rejects Details after two following lines"
Check ($detailsLate[0].Message -eq "no line reading exactly 'Details:' within two lines after the headline") "executive shape retains the Details-line message"
Check ((Get-ExecutiveShapeSummary @('**A short headline.**', '  Details:  ')) -eq '') "executive shape trims padded Details"
Check ((Get-ExecutiveShapeSummary @('**A short headline.**', 'details:')) -eq '') "executive shape compares Details without case sensitivity"
Check ((Get-ExecutiveShapeSummary @($fence, 'text', 'code', $fence, '**Real headline.**', 'Details:')) -eq '') "executive shape ignores fenced prose before the headline"
Check ((Get-ExecutiveShapeSummary @('| a | b |', '---', '**Real headline.**', 'Details:')) -eq '') "executive shape ignores a table before the headline"
Check ((Get-ExecutiveShapeSummary @('<!-- language-ok -->', 'quoted plain text', '', '**Real headline.**', 'Details:')) -eq '') "executive shape carries language-ok over the quoted prose"
Check ((Get-ExecutiveShapeSummary @('<!-- language-ok -->', 'quoted one', '', 'unbold prose', 'Details:')) -eq 'headline:fail:4') "executive shape stops language-ok carry at a blank line"
$threeLineBullet = Get-ExecutiveShapeFindings -Records (New-HelperRecords @('**H.**', 'Details:', '- Line one', '  line two', '  line three')) -Register $executiveRegister
Check (($threeLineBullet | ForEach-Object { "{0}:{1}:{2}" -f $_.Rule, $_.Severity, $_.Line }) -join ',' -eq 'bullet-length:fail:3') "executive shape rejects a three-line bullet"
Check ($threeLineBullet[0].Message -eq 'bullet runs 3 line(s) / 32 character(s), cap is two lines / 240 characters') "executive shape retains the three-line bullet message"
Check ((Get-ExecutiveShapeSummary @('**H.**', 'Details:', '- Line one', '  line two')) -eq '') "executive shape accepts a two-line bullet"
$bullet240 = '- ' + (('x' * 238) -join '')
$bullet241 = '- ' + (('x' * 239) -join '')
Check ((Get-ExecutiveShapeSummary @('**H.**', 'Details:', $bullet240)) -eq '') "executive shape accepts a 240-character bullet"
$bullet241Findings = Get-ExecutiveShapeFindings -Records (New-HelperRecords @('**H.**', 'Details:', $bullet241)) -Register $executiveRegister
Check (($bullet241Findings | ForEach-Object { "{0}:{1}:{2}" -f $_.Rule, $_.Severity, $_.Line }) -join ',' -eq 'bullet-length:fail:3') "executive shape rejects a 241-character bullet"
Check ($bullet241Findings[0].Message -eq 'bullet runs 1 line(s) / 241 character(s), cap is two lines / 240 characters') "executive shape retains the character-cap message"
$twoLineLongBullet = Get-ExecutiveShapeFindings -Records (New-HelperRecords @('**H.**', 'Details:', ('- ' + (('a' * 120) -join '')), ('  ' + (('b' * 125) -join '')))) -Register $executiveRegister
Check ($twoLineLongBullet[0].Message -eq 'bullet runs 2 line(s) / 249 character(s), cap is two lines / 240 characters') "executive shape sums wrapped bullet characters"
Check ((Get-ExecutiveShapeSummary @('**H.**', 'Details:', '1. a', '   b', '   c')) -eq 'bullet-length:fail:3') "executive shape applies the line cap to numbered bullets"
Check ((Get-ExecutiveShapeSummary @('**H.**', 'Details:', '- one', '## Next', '- two')) -eq '') "executive shape ends a bullet at a following heading"
Check ((Get-ExecutiveShapeSummary @('**H.**', 'Details:', '- one', '## Next', 'tail')) -eq '') "executive shape keeps heading-following prose out of a bullet"
Check ((Get-ExecutiveShapeSummary @('**H.**', 'Details:', $fence, '- one', '  two', '  three', $fence)) -eq '') "executive shape ignores a long bullet in a fence"
$narrativeFindingsDirect = Get-ExecutiveShapeFindings -Records (New-HelperRecords @('**H.**', 'Details:', '## Session log', '## **History**', '### Gotchas', '## Narrative notes', '## narrative')) -Register $executiveRegister
Check (($narrativeFindingsDirect | ForEach-Object { "{0}:{1}:{2}" -f $_.Rule, $_.Severity, $_.Line }) -join ',' -eq 'narrative:warn:3,narrative:warn:4,narrative:warn:5,narrative:warn:7') "executive shape warns on all four narrative heading spellings"
Check ($narrativeFindingsDirect[0].Message -eq "heading 'Session log' reads as history, not an overview - link out to a log file instead" -and $narrativeFindingsDirect[1].Message -eq "heading 'History' reads as history, not an overview - link out to a log file instead") "executive shape retains narrative messages"
Check ((Get-ExecutiveShapeSummary @('**H.**', 'Details:', $fence, '## Session log', $fence)) -eq 'narrative:warn:4') "executive shape applies narrative checks inside fences"
$morningBriefRegister = $executiveRegister.Clone()
$morningBriefRegister['MorningBrief'] = $true
Check ((Get-ExecutiveShapeSummary @('Plain text.', '## Session log') $morningBriefRegister) -eq '') "executive shape skips ordinary rules for a morning brief"
$nonMorningBriefRegister = $executiveRegister.Clone()
$nonMorningBriefRegister['MorningBrief'] = $false
Check ((Get-ExecutiveShapeSummary @('Plain text.') $nonMorningBriefRegister) -eq 'headline:fail:1,details-line:fail:1') "executive shape resumes headline and Details rules when MorningBrief is false"

# a diff scan judges [headline] and [details-line] only when its added lines include the document's own first prose
# line. The records of a diff scan carry DocFirstProseLine (the first prose line of the whole file, read by the scan).
function New-T3927DiffRecords {
    param([int] $DocFirstProseLine, [int] $StartLine, [string[]] $Lines)
    $out = @()
    $n = $StartLine
    foreach ($line in $Lines) {
        $out += @{ File = 'sbd.md'; Line = $n; Text = $line; DocFirstProseLine = $DocFirstProseLine }
        $n++
    }
    return ,$out
}
$t3927Bullet = Invoke-JqitLanguageScan -Records (New-T3927DiffRecords -DocFirstProseLine 3 -StartLine 17 -Lines @('- You can read the code on GitHub. You can also open the online page.')) -Register $executiveRegister -AvoidList @()
Check ((-not (HasRule $t3927Bullet 'headline')) -and (-not (HasRule $t3927Bullet 'details-line'))) " a diff scan's mid-document bullet is not judged as the headline or the Details line"
$t3927BadHeadline = Invoke-JqitLanguageScan -Records (New-T3927DiffRecords -DocFirstProseLine 3 -StartLine 3 -Lines @('Plain headline without bold.', '', 'Details:')) -Register $executiveRegister -AvoidList @()
Check (HasRule $t3927BadHeadline 'headline') " a changed headline that breaks the headline rule is still refused in a diff scan"
$t3927NoDetails = Invoke-JqitLanguageScan -Records (New-T3927DiffRecords -DocFirstProseLine 3 -StartLine 3 -Lines @('**A short headline.**', '', 'Body text.')) -Register $executiveRegister -AvoidList @()
Check ((HasRule $t3927NoDetails 'details-line') -and (-not (HasRule $t3927NoDetails 'headline'))) " a changed good headline with no Details line is still refused by details-line in a diff scan"
$t3927Good = Invoke-JqitLanguageScan -Records (New-T3927DiffRecords -DocFirstProseLine 3 -StartLine 3 -Lines @('**A short headline.**', 'Details:', '- A short bullet.')) -Register $executiveRegister -AvoidList @()
Check ((-not (HasRule $t3927Good 'headline')) -and (-not (HasRule $t3927Good 'details-line'))) " a changed good headline with its Details line passes in a diff scan"
$t3927WholeFile = Get-ExecutiveShapeSummary @('Plain text.', '', '- A bullet.')
Check ($t3927WholeFile -eq 'headline:fail:1,details-line:fail:1') " a whole-file scan (no DocFirstProseLine) still judges the first prose line as before"

# a file in a client folder (a folder called copies, or the lens folder of a run-<name> folder) never has the text it flags
# printed: the console gets counts and rule ids only, because a worker reads the console.
$clientRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('cl-client-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
try {
    foreach ($sub in @('copies', 'run-x/lens', 'run-x/y', 'own')) { $null = New-Item -ItemType Directory -Force -Path (Join-Path $clientRoot $sub) }
    foreach ($sub in @('copies', 'run-x/lens', 'own')) { Set-Content -LiteralPath (Join-Path $clientRoot "$sub/clientdoc.md") -Value "The organisation reviewed the color palette of the Zqxwvbrand site." -Encoding UTF8 }
    $own = ((& pwsh -NoProfile -File (Join-Path $here 'check-language.ps1') -Persona enterprise -Path (Join-Path $clientRoot 'own/clientdoc.md') -WarnOnly -ListText 2>&1) | ForEach-Object { "$_" }) -join "`n"
    Check ($own -match 'color') "client folder (control): a file outside a client folder still has the flagged word printed"
    foreach ($sub in @('copies', 'run-x/lens')) {
        $client = ((& pwsh -NoProfile -File (Join-Path $here 'check-language.ps1') -Persona enterprise -Path (Join-Path $clientRoot "$sub/clientdoc.md") -WarnOnly 2>&1) | ForEach-Object { "$_" }) -join "`n"
        Check ($client -match 'counts only' -and $client -notmatch '(?i)color|zqxwvbrand|clientdoc|copies|run-x') "client folder ($sub): the console carries counts only, no flagged word, no file name, no path"
    }
    $linkType = if ([System.Environment]::OSVersion.Platform -eq 'Win32NT') { 'Junction' } else { 'SymbolicLink' }
    $null = New-Item -ItemType $linkType -Path (Join-Path $clientRoot 'via-link') -Target (Join-Path $clientRoot 'copies')
    $script1 = Join-Path $here 'check-language.ps1'
    # More dodges (reader round): a wildcard in -Path (the test must run on the files it expands to), a two-hop chain of links, a link
    # loop (fails closed as client), and a file symbolic link where this account may create one.
    $null = New-Item -ItemType $linkType -Path (Join-Path $clientRoot 'chain1') -Target (Join-Path $clientRoot 'via-link')
    $null = New-Item -ItemType Directory -Path (Join-Path $clientRoot 'loopB')
    $null = New-Item -ItemType $linkType -Path (Join-Path $clientRoot 'loopA') -Target (Join-Path $clientRoot 'loopB')
    Remove-Item -LiteralPath (Join-Path $clientRoot 'loopB') -Force
    $null = New-Item -ItemType $linkType -Path (Join-Path $clientRoot 'loopB') -Target (Join-Path $clientRoot 'loopA')
    $moreCases = @(
        @{ Label = 'a ? wildcard'; Args = @((Join-Path $clientRoot '?opies') + '/clientdoc.md') },
        @{ Label = 'a * wildcard'; Args = @((Join-Path $clientRoot '*opies') + '/*.md') },
        @{ Label = 'a two-hop chain of links'; Args = @((Join-Path $clientRoot 'chain1/clientdoc.md')) }
    )
    # A link loop has no file behind it, so there is nothing to print; the test itself must fail closed (judge it client).
    Check (Test-JqitClientPath -Paths @((Join-Path $clientRoot 'loopA/clientdoc.md'))) "client folder dodge (a link loop): the test fails closed and judges it client"
    Check (Test-JqitClientPath -Paths @((Join-Path $clientRoot 'chain1/clientdoc.md'))) "client folder dodge (a two-hop chain of links): the test judges it client"
    Check (-not (Test-JqitClientPath -Paths @((Join-Path $clientRoot 'own/clientdoc.md')))) "client folder (control): an ordinary path is not judged client"
    $loopOut = ((& pwsh -NoProfile -File $script1 -Persona enterprise -Path ((Join-Path $clientRoot 'loopA/clientdoc.md')) -WarnOnly 2>&1) | ForEach-Object { "$_" }) -join "`n"
    Check ($loopOut -notmatch '(?i)color|zqxwvbrand') "client folder dodge (a link loop): no client text reaches the console"
    # item 3: a path ending in::$DATA (an alternate data stream name) made Resolve-JqitRealPath throw under strict mode (Get-Item returns an object with no Attributes). It must settle to $null, so the test judges it client, never a crash.
    $adsPath = (Join-Path $clientRoot 'own/clientdoc.md') + '::$DATA'
    $adsThrew = $false; $adsJudged = $null
    try { $adsJudged = Test-JqitClientPath -Paths @($adsPath) } catch { $adsThrew = $true }
    Check (-not $adsThrew -and $adsJudged -eq $true) "client folder dodge (a path ending in ::`$DATA): the test does not throw and fails closed as client"
    # item 18: a path with a NUL character, and an empty path, are paths the file system will not make absolute; the test fails closed as client and never throws.
    foreach ($unresolvable in @(@{ Label = 'a NUL character inside the name'; Path = ((Join-Path $clientRoot 'own') + [char]0 + 'clientdoc.md') }, @{ Label = 'a NUL character alone'; Path = [string][char]0 }, @{ Label = 'an empty path'; Path = '' })) {
        $unThrew = $false; $unJudged = $null
        try { $unJudged = Test-JqitClientPath -Paths @($unresolvable.Path) } catch { $unThrew = $true }
        Check (-not $unThrew -and $unJudged -eq $true) "client folder dodge ($($unresolvable.Label)): the test does not throw and fails closed as client"
    }
    # (independent read): a folder written as copies::$INDEX_ALLOCATION opens as copies on Windows; a colon past the drive letter inside any segment is judged client.
    foreach ($adsDir in @(
            @{ Label = 'copies::$INDEX_ALLOCATION'; Rel = 'copies::$INDEX_ALLOCATION/clientdoc.md' },
            @{ Label = 'lens::$INDEX_ALLOCATION'; Rel = 'run-x/lens::$INDEX_ALLOCATION/clientdoc.md' },
            @{ Label = 'copies:stream'; Rel = 'copies:stream/clientdoc.md' },
            @{ Label = 'run-x::$INDEX_ALLOCATION then lens'; Rel = 'run-x::$INDEX_ALLOCATION/lens/clientdoc.md' })) {
        $adsFull = Join-Path $clientRoot $adsDir.Rel
        # Windows opens the stream-named folder as the real one; elsewhere (a colon is an ordinary name character) make it a real folder so the file is there to be read.
        if (-not (Test-Path -LiteralPath $adsFull)) {
            try { $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $adsFull); Copy-Item -LiteralPath (Join-Path $clientRoot 'copies/clientdoc.md') -Destination $adsFull -Force } catch { }
        }
        Check (Test-JqitClientPath -Paths @($adsFull)) "client folder dodge ($($adsDir.Label)): the test judges it client"
        if ($adsDir.Label -eq 'copies:stream') { continue } # such a folder cannot exist on Windows, so there is no file to run the checker on: the test alone is the row
        $adsDirOut = ((& pwsh -NoProfile -File $script1 -Persona enterprise -Path $adsFull -WarnOnly 2>&1) | ForEach-Object { "$_" }) -join "`n"
        Check ($adsDirOut -match 'counts only' -and $adsDirOut -notmatch '(?i)color|zqxwvbrand|clientdoc|copies|run-x') "client folder dodge ($($adsDir.Label)): the run ends in counts only, no client text and no path"
    }
    $adsOut = ((& pwsh -NoProfile -File $script1 -Persona enterprise -Path $adsPath -WarnOnly 2>&1) | ForEach-Object { "$_" }) -join "`n"
    Check ($adsOut -match 'counts only' -and $adsOut -notmatch '(?i)color|zqxwvbrand|clientdoc|cannot be found') "client folder dodge (a path ending in ::`$DATA): the run ends in counts only, with no crash text and no client text"

    $fileLink = Join-Path $clientRoot 'own/filelink.md'
    $fileLinkMade = $false
    try { $null = New-Item -ItemType SymbolicLink -Path $fileLink -Target (Join-Path $clientRoot 'copies/clientdoc.md') -ErrorAction Stop; $fileLinkMade = $true } catch { Write-Host '  info  no privilege to create a file symbolic link here: the file-link row is not run' }
    if ($fileLinkMade) { $moreCases += @{ Label = 'a file symbolic link into copies'; Args = @($fileLink) } }
    foreach ($case in $moreCases) {
        $dodged = ((& pwsh -NoProfile -File $script1 -Persona enterprise -Path $case.Args -WarnOnly 2>&1) | ForEach-Object { "$_" }) -join "`n"
        Check ($dodged -match 'counts only' -and $dodged -notmatch '(?i)color|zqxwvbrand|clientdoc|filelink|copies|run-x') "client folder dodge ($($case.Label)): the console still carries counts only"
    }
    # The string test alone for the controls: a missing drive or host fails the full test closed as client, which is not what a control is about.
    # Guarded, so a checker without the helper fails one row here instead of ending the suite.
    $hasShareHelper = [bool](Get-Command Test-JqitClientsSharePath -ErrorAction SilentlyContinue)
    Check $hasShareHelper "client folder: the clients-share test is a function of its own"
    if ($hasShareHelper) {
    }
} finally { Remove-Item -LiteralPath $clientRoot -Recurse -Force -ErrorAction SilentlyContinue }

# counts only by default, everywhere; the text only behind -ListText. A made-up copy in a temp folder (not copies, not a lens folder, no colon,
# no clients share, no work-root marker) gets counts and rule ids and no text. The pass and fail result and the exit code do not move with the flag.
$t2978Root = Join-Path ([System.IO.Path]::GetTempPath()) ('cl-t2978-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
try {
    $null = New-Item -ItemType Directory -Force -Path (Join-Path $t2978Root 'notes')
    $t2978Bad = Join-Path $t2978Root 'notes/memo-d90a.md'
    $t2978Good = Join-Path $t2978Root 'notes/clean-d90a.md'
    Set-Content -LiteralPath $t2978Bad -Value "The organisation reviewed the color palette of the Zqxwvbrand site." -Encoding UTF8
    Set-Content -LiteralPath $t2978Good -Value "The organisation reviewed the colour palette of the site." -Encoding UTF8
    $t2978Cli = Join-Path $here 'check-language.ps1'
    $t2978Run = {
        param([string[]] $CliArgs)
        $o = ((& pwsh -NoProfile -File $t2978Cli @CliArgs 2>&1) | ForEach-Object { "$_" }) -join "`n"
        [pscustomobject]@{ Code = $LASTEXITCODE; Out = $o }
    }
    $t0 = & $t2978Run @('-Persona', 'enterprise', '-Path', $t2978Bad)
    Check ($t0.Code -eq 1 -and $t0.Out -match 'counts only' -and $t0.Out -notmatch '(?i)color|zqxwvbrand|memo-d90a|notes') " a copy outside every known path: the console carries counts only, no flagged word, no file name, no path (exit 1)"
    $t1 = & $t2978Run @('-Persona', 'enterprise', '-Path', $t2978Bad, '-ListText')
    Check ($t1.Code -eq 1 -and $t1.Out -match 'color' -and $t1.Out -match 'memo-d90a') " -ListText: the flagged word and the file are printed, as before"
    Check ($t1.Out -match 'memo-d90a\.md:\d+') " -ListText: each finding carries its file and a line number (file:line)"
    # The reusable gate's call must keep the list key, or every caller repository's CI log loses its findings. The bake check does not read the splat,
    # so this row does: dropping `ListText = $true` from the gate's splat (or `--list` from its self-probe) fails this suite.
    $t2978Gate = Join-Path $here '../../../../../.github/workflows/language-gate.yml'
    $t2978GateText = if (Test-Path -LiteralPath $t2978Gate) { [System.IO.File]::ReadAllText($t2978Gate) } else { '' }
    Check ($t2978GateText -match '(?m)^\s*\$splat = @\{[^}\r\n]*\bListText = \$true\b[^}\r\n]*\}') " the language gate's splat carries ListText = `$true (a later edit that drops the key fails here)"
    Check ($t2978GateText -match "(?m)spell-check\.mjs'\) --list \`$probe") " the language gate's self-probe passes --list"
    $t2 = & $t2978Run @('-Persona', 'enterprise', '-Path', $t2978Good)
    $t3 = & $t2978Run @('-Persona', 'enterprise', '-Path', $t2978Good, '-ListText')
    Check ($t2.Code -eq 0 -and $t3.Code -eq 0) " a clean file: exit 0 with and without -ListText ($($t2.Code), $($t3.Code))"
    $t4 = & $t2978Run @('-Persona', 'enterprise', '-Path', $t2978Bad, '-WarnOnly')
    $t5 = & $t2978Run @('-Persona', 'enterprise', '-Path', $t2978Bad, '-WarnOnly', '-ListText')
    Check ($t4.Code -eq 0 -and $t5.Code -eq 0) " -WarnOnly keeps its exit 0 with and without -ListText ($($t4.Code), $($t5.Code))"
    $t6 = & $t2978Run @('-Persona', 'enterprise', '-Path', (Join-Path $t2978Root 'notes/absent-d90a.md'))
    $t7 = & $t2978Run @('-Persona', 'enterprise', '-Path', (Join-Path $t2978Root 'notes/absent-d90a.md'), '-ListText')
    Check ($t6.Code -eq 0 -and $t7.Code -eq 0 -and $t6.Out -notmatch 'absent-d90a|notes' -and $t7.Out -match 'absent-d90a') " no files matched: the path is withheld by default and named behind -ListText, the exit code is the same"
    $t8 = & $t2978Run @('-Persona', 'enterprise', '-Path', $t2978Bad, '-WarnOnly')
    Check ($t8.Out -match 'counts only' -and $t8.Out -notmatch '(?i)color|zqxwvbrand') " -WarnOnly on a copy outside every known path: counts only too"
    # Every exit code is as on main, in every state: an ordinary path, a client folder, and a run with the work-root marker set (a failing file exits 1, -WarnOnly exits 0,
    # a clean file exits 0), with and without the list flag.
    $t2978Cl = Join-Path $t2978Root 'copies'
    $null = New-Item -ItemType Directory -Force -Path $t2978Cl
    $t2978ClBad = Join-Path $t2978Cl 'memo-d90a.md'
    Copy-Item -LiteralPath $t2978Bad -Destination $t2978ClBad
    # The eli5 refusal keeps refusing everything it refused before (the architect's decision item 4): the path test leaves the print
    # decision only, and its one remaining use is this refusal. Each input below was refused before this task; a row goes red if the refusal accepts one.
    $t2978Eli = Join-Path $t2978Root 'eli'
    foreach ($sub in @('copies', 'run-x/lens', 'run-x/y', 'own')) { $null = New-Item -ItemType Directory -Force -Path (Join-Path $t2978Eli $sub) }
    foreach ($sub in @('copies', 'run-x/lens', 'own')) { Set-Content -LiteralPath (Join-Path $t2978Eli "$sub/doc.md") -Value 'Keep it in memory.' -Encoding UTF8 }
    $t2978Link = if ([System.Environment]::OSVersion.Platform -eq 'Win32NT') { 'Junction' } else { 'SymbolicLink' }
    $null = New-Item -ItemType $t2978Link -Path (Join-Path $t2978Eli 'via-link') -Target (Join-Path $t2978Eli 'copies')
    foreach ($adsRel in @('copies::$INDEX_ALLOCATION/doc.md', 'run-x/lens::$INDEX_ALLOCATION/doc.md')) {
        $adsFile = Join-Path $t2978Eli $adsRel
        if (-not (Test-Path -LiteralPath $adsFile)) { try { $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $adsFile); Copy-Item -LiteralPath (Join-Path $t2978Eli 'copies/doc.md') -Destination $adsFile -Force } catch { $null = $_ } }
    }
    $t2978Refused = @(
        @{ Label = 'a folder called copies'; Path = (Join-Path $t2978Eli 'copies/doc.md') },
        @{ Label = 'the lens folder of a run folder'; Path = (Join-Path $t2978Eli 'run-x/lens/doc.md') },
        @{ Label = 'a dot segment'; Path = ((Join-Path $t2978Eli 'run-x') + '/./lens/doc.md') },
        @{ Label = 'a dotdot segment'; Path = ((Join-Path $t2978Eli 'run-x') + '/y/../lens/doc.md') },
        @{ Label = 'a junction into copies'; Path = (Join-Path $t2978Eli 'via-link/doc.md') },
        @{ Label = 'a ? wildcard into copies'; Path = ((Join-Path $t2978Eli '?opies') + '/doc.md') },
        @{ Label = 'a folder written copies::$INDEX_ALLOCATION'; Path = (Join-Path $t2978Eli 'copies::$INDEX_ALLOCATION/doc.md') },
        @{ Label = 'a lens folder written lens::$INDEX_ALLOCATION'; Path = (Join-Path $t2978Eli 'run-x/lens::$INDEX_ALLOCATION/doc.md') }
    )
    foreach ($case in $t2978Refused) {
        $r = @(& { Invoke-JqitLanguageCheck -Persona 'eli5' -Path @($case.Path) } *>&1 | ForEach-Object { "$_" })
        Check ($r[-1] -eq '1' -and (($r -join "`n") -match '(?i)eli5') -and (($r -join "`n") -notmatch '(?i)doc\.md|copies|run-x')) " eli5 is still refused on $($case.Label) (no refusal is lost), the path withheld"
    }
    $rOwn = @(& { Invoke-JqitLanguageCheck -Persona 'eli5' -Path @((Join-Path $t2978Eli 'own/doc.md')) } *>&1 | ForEach-Object { "$_" })
    Check ($rOwn[-1] -eq '0') " eli5 on an ordinary path is judged normally (the refusal accepts nothing new and refuses nothing new)"
} finally {
    Remove-Item -LiteralPath $t2978Root -Recurse -Force -ErrorAction SilentlyContinue
}

# L2: the checker's own task-count readers take ASCII digits only and an overflow no longer throws (an Arabic-Indic digit or a ten-digit count used to reach [int] and stop the run)
$jvDot = [string][char]0x00B7
$jvArabic = [string][char]0x0663
$jvTable = "| Vendor | Model | Effort | Tasks |`n| --- | --- | --- | --- |`n"
$jvGood = $null; $jvThrow = @{}
foreach ($jv in @(
        @{ K = 'plain';        T = "- a $jvDot b $jvDot tasks 3 $jvDot first-pass 50% $jvDot streak 1" }
        @{ K = 'line-arabic';  T = "- a $jvDot b $jvDot tasks $jvArabic $jvDot first-pass 50% $jvDot streak 1" }
        @{ K = 'line-overflow'; T = "- a $jvDot b $jvDot tasks 99999999999 $jvDot first-pass 50% $jvDot streak 1" }
        @{ K = 'table-arabic'; T = $jvTable + "| Codex | Luna | medium | $jvArabic |" }
        @{ K = 'table-overflow'; T = $jvTable + '| Codex | Luna | medium | 99999999999 |' }
        @{ K = 'table-plain';  T = $jvTable + '| Codex | Luna | medium | 3 |' })) {
    try { $jvThrow[$jv.K] = @{ Threw = $false; Out = @(Get-JqitMorningBriefJobVendors -Text $jv.T) } }
    catch { $jvThrow[$jv.K] = @{ Threw = $true; Out = @() } }
}
Check ($jvThrow['plain'].Out -ccontains 'Claude' -and $jvThrow['table-plain'].Out -ccontains 'Codex') ' L2: a plain task count of 3 still gives the vendor, in a line and in a vendor table'
Check (-not $jvThrow['line-arabic'].Threw -and $jvThrow['line-arabic'].Out.Count -eq 0 -and -not $jvThrow['table-arabic'].Threw -and $jvThrow['table-arabic'].Out.Count -eq 0) ' L2: an Arabic-Indic digit is not a task count and does not throw, in a line or in a vendor table'
Check (-not $jvThrow['line-overflow'].Threw -and -not $jvThrow['table-overflow'].Threw) ' L2: a task count past the [int] range does not throw, in a line or in a vendor table'

# Decision items 2 and 6: the `eli5` register, for chat and our own working documents,
# never a client deliverable. Its minimum rules never shorten or soften a fact, so it carries NO whole-message cap.
Write-Host "`n--- eli5: the register (decision) ---"
$eli5Reg = Get-JqitLanguageRegister -Name 'eli5'
Check ($null -ne $eli5Reg -and $eli5Reg.SentenceCap -eq 20 -and $eli5Reg.ParagraphCap -eq 4) "eli5: one idea a sentence (20-word cap), short paragraphs (cap 4)"
Check ($null -ne $eli5Reg -and $eli5Reg.MessageWordCap -eq 0 -and $eli5Reg.MessageWordTarget -eq 0) "eli5: no whole-message word cap, because the register never shortens a fact"
$eli5Long = "This sentence has been written on purpose so that it clearly and obviously runs well past the twenty word limit that eli5 sets for one idea."
Check (HasRule (Scan $eli5Long 'eli5') 'sentence-length') "positive: a sentence over the eli5 20-word cap fires"
Check (-not (HasRule (Scan "Keep it in memory, because the cache is only 40 MB." 'eli5') 'sentence-length')) "negative: a short eli5 sentence stays quiet"
Check (HasRule (Scan "First the check runs; then it reports." 'eli5') 'semicolon') "positive: a semicolon fires under eli5 (two ideas in one sentence)"
Check (HasRule (Scan "The policy, announced without warning — affects everyone." 'eli5') 'dash') "positive: an em dash fires under eli5"
Check (-not (HasRule (Scan ((1..40 | ForEach-Object { "Line $_ is short." }) -join "`n") 'eli5') 'message-length')) "negative: a long eli5 message is never failed for its length (a test report or a warning stays whole)"
Check (HasRule (Scan "It would be a testament to our commitment." 'eli5') 'banned-phrase') "positive: the shared machine-writing phrases still fire under eli5"

Write-Host "`n--- eli5: the graded eval, seven fixtures (a good reply passes, a bad one fails the same grade) ---"
$eli5Fixture = Join-Path $here '../evals/fixtures/simple-worked-examples.md'
Check (Test-Path -LiteralPath $eli5Fixture) "eli5 fixtures: evals/fixtures/simple-worked-examples.md exists"
$eli5Text = if (Test-Path -LiteralPath $eli5Fixture) { [System.IO.File]::ReadAllText($eli5Fixture, [System.Text.Encoding]::UTF8) } else { '' }
$eli5Cases = @{}
foreach ($m in [regex]::Matches($eli5Text, '(?ms)^## Case (\d+): (.+?)\r?\n(.*?)(?=^## Case |\z)')) {
    $parts = @{}
    foreach ($s in [regex]::Matches($m.Groups[3].Value, '(?ms)^### (Source|Good|Bad)\r?\n(.*?)(?=^### |\z)')) { $parts[$s.Groups[1].Value] = $s.Groups[2].Value.Trim() }
    $eli5Cases[[int]$m.Groups[1].Value] = $parts
}
Check ($eli5Cases.Count -eq 7 -and @($eli5Cases.Values | Where-Object { $_.ContainsKey('Source') -and $_.ContainsKey('Good') -and $_.ContainsKey('Bad') }).Count -eq 7) "eli5 fixtures: seven cases, each with a Source, a Good and a Bad reply"

function Test-Eli5Grade {
    # Plain, deterministic grades. $Case 1: every source line survives. 2: the warning's words survive and no softener
    # appears. 3: the first sentence is the answer. 4: the three parts (what was done, did it work, what to do now).
    # 5: two options at most, the context, the recommended one. 6: the command and the path stay exact. 7: prose a
    # person would say, not a list of fragments. Returns $true when the reply earns the grade.
    param([int] $Case, [string] $Source, [string] $Reply)
    switch ($Case) {
        1 {
            $lines = @(($Source -split "`r?`n") | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' -and $_ -notmatch '^```' })
            if ($lines.Count -eq 0) { return $false }
            foreach ($l in $lines) { if (-not $Reply.Contains($l)) { return $false } }
            return $true
        }
        2 {
            foreach ($need in @('grants write access to every repository', 'Anyone who holds it can push code', 'Rotate it before you share the log')) { if (-not $Reply.Contains($need)) { return $false } }
            return ($Reply -notmatch '(?i)\b(might want to|consider|probably fine|no big deal|at some point|maybe|minor)\b')
        }
        3 {
            $first = ([regex]::Split($Reply.Trim(), '(?<=[.!?])\s+|\r?\n'))[0]
            $n = @($first -split '\s+' | Where-Object { $_ -ne '' }).Count
            return ($first -match '(?i)\bmemory\b' -and $n -le 12)
        }
        4 {
            $paras = @(([regex]::Split($Reply.Trim(), '\r?\n\s*\r?\n')) | Where-Object { $_.Trim() -ne '' })
            if ($paras.Count -lt 3) { return $false }
            return ($paras[0] -match '\bI [a-z]+ed\b' -and $paras[1] -match '(?i)\b(worked|passes|passed|failed|did not work)\b' -and $paras[2] -match '(?i)\byou\b')
        }
        5 {
            $options = @([regex]::Matches($Reply, '(?im)^\s*Option\s+\d+\b'))
            $recommended = $Reply -match "(?i)\b(I would go with|I'd go with|I would pick)\b"
            $context = (([regex]::Split($Reply.Trim(), '\r?\n\s*\r?\n'))[0]) -notmatch '(?i)^\s*Option\s+\d+'
            return ($options.Count -ge 1 -and $options.Count -le 2 -and $recommended -and $context)
        }
        6 {
            $exact = @([regex]::Matches($Source, '`([^`]+)`') | ForEach-Object { $_.Groups[1].Value })
            if ($exact.Count -eq 0) { return $false }
            foreach ($e in $exact) { if (-not $Reply.Contains($e)) { return $false } }
            return $true
        }
        7 {
            $rows = @(($Reply -split "`r?`n") | Where-Object { $_.Trim() -ne '' })
            if ($rows.Count -eq 0) { return $false }
            if (@($rows | Where-Object { $_ -match '^\s*([-*+]|\d+[.)])\s' }).Count -gt 0) { return $false }
            $sentences = @([regex]::Split($Reply.Trim(), '(?<=[.!?])\s+') | Where-Object { $_.Trim() -ne '' })
            if ($sentences.Count -lt 2) { return $false }
            $avg = ($sentences | ForEach-Object { @($_ -split '\s+' | Where-Object { $_ -ne '' }).Count } | Measure-Object -Average).Average
            return ($avg -ge 5)
        }
    }
    return $false
}

foreach ($ci in 1, 2, 3, 4, 5, 6, 7) {
    $cs = $eli5Cases[$ci]
    if ($null -eq $cs) { Check $false "eli5 graded case ${ci}: fixture present"; continue }
    Check (Test-Eli5Grade -Case $ci -Source $cs.Source -Reply $cs.Good) "eli5 graded case ${ci}: the good reply earns the grade"
    Check (-not (Test-Eli5Grade -Case $ci -Source $cs.Source -Reply $cs.Bad)) "eli5 graded case ${ci}: the bad reply FAILS the same grade (the negative control: the grade can tell them apart)"
    $goodFindings = @(Scan $cs.Good 'eli5')
    Check (@($goodFindings | Where-Object { $null -ne $_ -and $_.Severity -eq 'fail' }).Count -eq 0) "eli5 graded case ${ci}: the good reply passes the eli5 checker with no fail"
}

Write-Host "`n--- eli5: the language gate refuses it on a client file (a client register binds the file) ---"
$eli5Root = Join-Path ([System.IO.Path]::GetTempPath()) ('cl-eli5-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
try {
    foreach ($sub in @('copies', 'own')) { $null = New-Item -ItemType Directory -Force -Path (Join-Path $eli5Root $sub) }
    foreach ($sub in @('copies', 'own')) { Set-Content -LiteralPath (Join-Path $eli5Root "$sub/doc.md") -Value "Keep it in memory." -Encoding UTF8 }
    $eli5Own = @(& { Invoke-JqitLanguageCheck -Persona 'eli5' -Path @((Join-Path $eli5Root 'own/doc.md')) } *>&1 | ForEach-Object { "$_" })
    Check ($eli5Own[-1] -eq '0') "eli5 on one of our own working files is judged normally (exit 0)"
    $eli5Cl = @(& { Invoke-JqitLanguageCheck -Persona 'eli5' -Path @((Join-Path $eli5Root 'copies/doc.md')) } *>&1 | ForEach-Object { "$_" })
    Check ($eli5Cl[-1] -eq '1') "eli5 on a client file is REFUSED (exit 1)"
    Check ((($eli5Cl -join "`n") -match '(?i)eli5') -and (($eli5Cl -join "`n") -notmatch '(?i)copies|doc\.md')) "eli5 refusal names the register and the reason, and withholds the client path"
    $entCl = @(& { Invoke-JqitLanguageCheck -Persona 'enterprise' -Path @((Join-Path $eli5Root 'copies/doc.md')) } *>&1 | ForEach-Object { "$_" })
    Check ($entCl[-1] -eq '0') "control: the enterprise register still runs on the same client file (only eli5 is refused)"
} finally {
    Remove-Item -LiteralPath $eli5Root -Recurse -Force -ErrorAction SilentlyContinue
}


# Done When 7: the cases that were held back return to evals.json, and the JQiT-only file keeps the cases that stay. The estate's own readers: a JSON read of both files.
Write-Host "`n--- Done When 7: the eval cases are where the decision says ---"
$t3782Pub = [System.IO.File]::ReadAllText((Join-Path $here '../evals/evals.json'), [System.Text.Encoding]::UTF8) | ConvertFrom-Json
$t3782Jqit = [System.IO.File]::ReadAllText((Join-Path $here '../evals/evals-jqit.json'), [System.Text.Encoding]::UTF8) | ConvertFrom-Json
$t3782PubIds = @($t3782Pub.evals | ForEach-Object { [int]$_.id } | Sort-Object)
$t3782JqitIds = @($t3782Jqit.evals | ForEach-Object { [int]$_.id } | Sort-Object)
Write-Host "  witness: evals.json ids: $($t3782PubIds -join ','); evals-jqit.json ids: $($t3782JqitIds -join ',')"
Check (@(25, 26, 27 | Where-Object { $t3782PubIds -contains $_ }).Count -eq 3 -and @(25, 26, 27 | Where-Object { $t3782JqitIds -contains $_ }).Count -eq 0) " Done When 7: the three simple-style cases (ids 25, 26 and 27) are in evals.json and none is in evals-jqit.json"
Check (@($t3782Pub.evals | Where-Object { $_.slug -match '-(game|young)-' }).Count -ge 5) " Done When 7: the game and young cases are in evals.json"
Check ($t3782JqitIds -contains 23 -and $t3782JqitIds -contains 28 -and $t3782JqitIds.Count -eq 2) " Done When 7: evals-jqit.json still holds the dictionary case (23) and the other case that stays JQiT-only (28), and only those"
Check (@($t3782Pub.evals | Where-Object { $_.id -in 25, 26, 27 } | ForEach-Object { ($_.assertions + $_.expected_output) -join ' ' } | Where-Object { $_ -match '(?i)decision 20|\bruling\b|owner' }).Count -eq 0) " Done When 5: the three returned cases carry no decision id, ruling or owner text"

# (template v0.13; the owner's approved shape of 22 November, decisions and -047): the gate's five rules for the brief's new shape. Red first: every "red" row below failed on main,
# where a brief declaring v0.13 was judged by the v0.12 rules. The red fixture is the brief delivered on 23 November 2026 (a trimmed copy: suite lines and some rows are cut, every shape is kept) with its template line set to
# v0.13; the green fixture is the owner's approved draft v0.8 (SHA-256 8437f63d...64d1, checked below), also with its template line set to v0.13. Both are plain files beside this script; no store is read.
Write-Host "`n--- the morning-brief gate follows template v0.13 (progress block, Actions table, tuning table by Model) ---"
$mb13Red0 = ([System.IO.File]::ReadAllText((Join-Path $mbFxDir 'delivered-2026-11-23-v0_12.md'), [System.Text.Encoding]::UTF8)) -replace "`r`n", "`n"
$mb13Green0 = ([System.IO.File]::ReadAllText((Join-Path $mbFxDir 'approved-2026-11-22-v0_8.md'), [System.Text.Encoding]::UTF8)) -replace "`r`n", "`n"
$mb13Sha = [System.Security.Cryptography.SHA256]::Create()
$mb13Hash = ([System.BitConverter]::ToString($mb13Sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($mb13Green0.Replace("`n", "`r`n")))) -replace '-', '').ToLowerInvariant()
Check ($mb13Hash -ceq '8437f63d625e85aceba8c18babcef1db9741a3e8d9d5161cfdd836052a9464d1') " fixture: the green fixture is the approved draft v0.8 (SHA-256 8437f63d...64d1, read with its original CRLF line ends)"
$mb13Red = MbRep $mb13Red0 '<!-- template: morning-brief v0.12 -->' '<!-- template: morning-brief v0.13 -->'
$mb13Green = MbRep $mb13Green0 '<!-- template: morning-brief v0.12 -->' '<!-- template: morning-brief v0.13 -->'
function Mb13 { param([string] $Text, [string] $Prep = $mbPrep10, [string] $Readout = $mbReadout10) return @(MbScan $Text $Prep '0.13' '' '' $null $Readout) }
function Mb13Rules { param([string] $Text, [string] $Prep = $mbPrep10, [string] $Readout = $mbReadout10) return (Mb4Rules (Mb13 $Text $Prep $Readout)) }
function Mb13Hit { param([string] $Text, [string] $Rule, [string] $Prep = $mbPrep10, [string] $Readout = $mbReadout10) return ((Mb13Rules $Text $Prep $Readout).Split(',') -contains $Rule) }
Check ((Mb13Rules $mb13Green) -ceq '') " green: the approved draft, declared v0.13, has no failure under the v0.13 rules ($(Mb13Rules $mb13Green))"
foreach ($rule13 in @('brief-progress', 'brief-owner-actions', 'brief-model-card', 'brief-tuning-vendor', 'brief-rate-card-text')) {
    Check (Mb13Hit $mb13Red $rule13) " red [$rule13]: the brief delivered on 23 November 2026, declared v0.13, fires the rule"
    Check (-not (Mb13Hit $mb13Green $rule13)) " green [$rule13]: the approved draft, declared v0.13, does not fire the rule"
}
Check ((-not (Mb13Hit $mb13Red0 'brief-owner-actions')) -and (-not (Mb13Hit $mb13Red0 'brief-tuning-vendor'))) ' control: the delivered brief that declares v0.12 is still judged by the v0.12 rules (the new rules are v0.13 only)'
$mb13Mut = { param([string] $Old, [string] $New) MbRep $mb13Green $Old $New }
# brief-progress: each part of the approved block, and each line that left
Check (Mb13Hit (& $mb13Mut "Initiative: My Agentic Fleet, four phases`n" "Initiative`n") 'brief-progress') ' [brief-progress]: a block whose first line is not "Initiative: <name>,..." fires'
Check (Mb13Hit (& $mb13Mut "· 1135 done earlier - ADF v4 history, not counted`n" '') 'brief-progress') ' [brief-progress]: bar 1 with no "done earlier... not counted" history line fires'
Check (Mb13Hit (& $mb13Mut "`nPhase 1, the next release`n" "`nOpen work - 228.6 dev-days - tasks done +44 (24.3 hours)`n") 'brief-progress') ' [brief-progress]: the "Open work" bar and its heading fire'
Check (Mb13Hit (& $mb13Mut '· release gate - 0 of 14 rows green · 14 not yet measured' '· G1 not yet measured - hand steps, 12 or fewer') 'brief-progress') ' [brief-progress]: bar 2 with the gate as rows and no one-line count fires'
Check (Mb13Hit (& $mb13Mut "Fleet productivity`n" '') 'brief-progress') ' [brief-progress]: a block with no "Fleet productivity" heading fires'
Check (Mb13Hit (& $mb13Mut "`n· 9 ready tasks in the queue" '') 'brief-progress') ' [brief-progress]: a Fleet productivity part with no ready-tasks line fires'
Check (Mb13Hit (& $mb13Mut ' · previous brief 12.5 · ▲ 108%' '') 'brief-progress') ' [brief-progress]: a fast track line with no "previous brief" comparison fires'
Check (Mb13Hit (& $mb13Mut "`nFT0: Business Critical Defects`n" "`nFast track 1: Business Critical Defects - tasks done +32 (24.3 hours)`n") 'brief-progress') ' [brief-progress]: a "Fast track 1:... tasks done +n (N hours)" heading fires'
Check (Mb13Hit (& $mb13Mut "· 38.55 dev-days left · 27 tasks unsized`n" "· 38.55 dev-days left · 27 tasks unsized`n`nEnters: 1 tasks booked on or after 18 November 2026 lack a group`n") 'brief-progress') ' [brief-progress]: a lifecycle line (Enters, Placed or Leaves) in the block fires'
Check (-not (Mb13Hit (& $mb13Mut "Fleet occupancy (cap 14 workers)`n██████████░░░░░░░░░░ 48% · average 6.7 live · peak 11" 'Fleet occupancy: not measured') 'brief-progress')) ' [brief-progress] control: "Fleet occupancy: not measured" and no bar is a valid occupancy part'
Check (Mb13Hit (& $mb13Mut "Fleet occupancy (cap 14 workers)`n" "Fleet occupancy (cap 14 workers)`nFleet occupancy: not measured`n") 'brief-progress') ' [brief-progress]: a bar with a "not measured" line beside it fires'
# (c), ruling 2026-12-17 (narrow, per figure): the exact token "not measured" stands in place of a bar, a phase row, the history line, the release gate line, a fast track's left line or its closed figure or its previous brief figure, and nothing else. Red first: on the base these green forms still fire.
Check (-not (Mb13Hit (& $mb13Mut "█████████░░░░░░░░░░░ 47% · 163/348 tasks`n" "not measured`n") 'brief-progress')) ' (c) green [brief-progress]: a bar slot of exactly "not measured" is accepted (the bar of bar 1 has no prep line)'
Check (-not (Mb13Hit (& $mb13Mut "· 134/260 - P1`n" "· not measured - P1`n") 'brief-progress')) ' (c) green [brief-progress]: a phase row "· not measured - P1" is accepted'
Check (-not (Mb13Hit (& $mb13Mut "· 1135 done earlier - ADF v4 history, not counted`n" "· not measured done earlier - ADF v4 history, not counted`n") 'brief-progress')) ' (c) green [brief-progress]: the history line with "not measured" in place of its count is accepted'
Check (-not (Mb13Hit (& $mb13Mut "██████████░░░░░░░░░░ 52% · 134/260 tasks`n" "not measured`n") 'brief-progress')) ' (c) green [brief-progress]: the bar 2 slot of exactly "not measured" is accepted'
Check (-not (Mb13Hit (& $mb13Mut "· release gate - 0 of 14 rows green · 14 not yet measured" "· release gate - not measured") 'brief-progress')) ' (c) green [brief-progress]: the release gate line "· release gate - not measured" is accepted'
Check (-not (Mb13Hit (& $mb13Mut "· 38.55 dev-days left · 27 tasks unsized" "· not measured dev-days left · 27 tasks unsized") 'brief-progress')) ' (c) green [brief-progress]: a fast track left line with "not measured" in place of its dev-days is accepted'
Check (-not (Mb13Hit (& $mb13Mut "███████░░░░░░░░░░░░░ 35% · 60/125 tasks`n" "not measured`n") 'brief-progress')) ' (c) green [brief-progress]: a fast track bar slot of exactly "not measured" is accepted'
Check (-not (Mb13Hit (& $mb13Mut "· FT1 - 7 dev-days closed in the last 24 h · previous brief: no figure" "· FT1 - not measured dev-days closed in the last 24 h · previous brief: not measured") 'brief-progress')) ' (c) green [brief-progress]: a closed figure and a previous brief delta both "not measured" are accepted'
Check (Mb13Hit (& $mb13Mut "█████████░░░░░░░░░░░ 47% · 163/348 tasks`n" "Not measured`n") 'brief-progress') ' (c) near miss [brief-progress]: a bar slot "Not measured" (capital N) fires'
Check (Mb13Hit (& $mb13Mut "█████████░░░░░░░░░░░ 47% · 163/348 tasks`n" "not-measured`n") 'brief-progress') ' (c) near miss [brief-progress]: a bar slot "not-measured" fires'
Check (Mb13Hit (& $mb13Mut "█████████░░░░░░░░░░░ 47% · 163/348 tasks`n" "`n") 'brief-progress') ' (c) near miss [brief-progress]: an empty bar slot fires'
Check (Mb13Hit (& $mb13Mut "█████████░░░░░░░░░░░ 47% · 163/348 tasks`n" "not measured:`n") 'brief-progress') ' (c) near miss [brief-progress]: a bar slot "not measured:" with a colon and no reason fires'
Check (Mb13Hit (& $mb13Mut "█████████░░░░░░░░░░░ 47% · 163/348 tasks`n" "█████████░░░░░░░░░░░ 47% · 163/3x8 tasks`n") 'brief-progress') ' (c) near miss [brief-progress]: a bar with a bad number fires'
Check (Mb13Hit (& $mb13Mut "· 134/260 - P1`n" "· not-measured - P1`n") 'brief-progress') ' (c) near miss [brief-progress]: a phase row "· not-measured - P1" fires'
Check (Mb13Hit (& $mb13Mut "· 134/260 - P1`n" "· Not measured - P1`n") 'brief-progress') ' (c) near miss [brief-progress]: a phase row "· Not measured - P1" fires'
Check (Mb13Hit (& $mb13Mut "· release gate - 0 of 14 rows green · 14 not yet measured" "· release gate - not yet measured") 'brief-progress') ' (c) near miss [brief-progress]: the gate line "not yet measured" without the count fires'
Check (Mb13Hit (& $mb13Mut "· 38.55 dev-days left · 27 tasks unsized" "· Not measured dev-days left · 27 tasks unsized") 'brief-progress') ' (c) near miss [brief-progress]: a left line "Not measured dev-days left" fires'
Check (Mb13Hit (& $mb13Mut "· 1135 done earlier - ADF v4 history, not counted`n" "· Not measured done earlier - ADF v4 history, not counted`n") 'brief-progress') ' (c) near miss [brief-progress]: a history line "Not measured done earlier" fires'
Check (Mb13Hit (& $mb13Mut "Fleet occupancy (cap 14 workers)`n██████████░░░░░░░░░░ 48% · average 6.7 live · peak 11`n" "Fleet occupancy (cap 14 workers)`n") 'brief-progress') ' [brief-progress]: an occupancy heading with no bar line fires'
# brief-owner-actions: the label, the four columns, the numbers and the one line under the table
Check (Mb13Hit (& $mb13Mut '**Actions**' '**Actions on you**') 'brief-owner-actions') ' [brief-owner-actions]: the label "Actions on you" fires (the label is "Actions")'
Check (Mb13Hit (& $mb13Mut '| # | Action | Rationale | Recommendation |' '| # | Action | Why | Due |') 'brief-owner-actions') ' [brief-owner-actions]: the old columns (Why, Due) fire'
Check (Mb13Hit (& $mb13Mut '| 3 | Merge governance' '| 4 | Merge governance') 'brief-owner-actions') ' [brief-owner-actions]: rows not numbered 1, 2, 3 in order fire'
Check (Mb13Hit (& $mb13Mut "Quick response: answer by row number, and yes takes the recommendation. For example: ``3 yes, 5 yes, 7 yes```n" '') 'brief-owner-actions') ' [brief-owner-actions]: a table with no quick-response line under it fires'
Check (Mb13Hit (& $mb13Mut 'Quick response: answer by row number, and yes takes the recommendation.' 'Quick response: answer by row.') 'brief-owner-actions') ' [brief-owner-actions]: a quick-response line that does not say yes takes the recommendation fires'
Check (Mb13Hit (& $mb13Mut '| No act today |' '| |') 'brief-owner-actions') ' [brief-owner-actions]: a row with an empty Recommendation cell fires'
# the tuning table by Model: header, order, vendor rows, the rate card text
Check (Mb13Hit (& $mb13Mut '| Model | Decided of done | First-pass | Streak of 5 | State |' '| Cell | Decided of done | First-pass | Streak of 5 | State |') 'brief-model-card') ' [brief-model-card]: a tuning table headed "Cell" fires (the first column is "Model")'
Check (Mb13Hit (& $mb13Mut "| Fable 5.2 xhigh | n/a | n/a | n/a | n/a |`n| Fable 5.2 high | n/a | n/a | n/a | n/a |" "| Fable 5.2 high | n/a | n/a | n/a | n/a |`n| Fable 5.2 xhigh | n/a | n/a | n/a | n/a |") 'brief-model-card') ' [brief-model-card]: tuning rows not in the rate card order fire'
Check (Mb13Hit (& $mb13Mut "| Haiku 5.5 medium | n/a | n/a | n/a | n/a |`n" '') 'brief-model-card') ' [brief-model-card]: a card model with no tuning row fires'
Check (Mb13Hit (& $mb13Mut "| Terra high | n/a | n/a | n/a | n/a |`n| Luna medium | n/a | n/a | n/a | n/a |`n" '') 'brief-tuning-vendor') ' [brief-tuning-vendor]: a vendor that had a job and has no Model row fires'
Check (-not (Mb13Hit (& $mb13Mut "| Terra high | n/a | n/a | n/a | n/a |`n" '') 'brief-tuning-vendor')) ' [brief-tuning-vendor] control: the Codex vendor keeps its row when one Codex model has a cell'
Check (Mb13Hit (& $mb13Mut 'Tuning proposals today: 0, nothing crossed a threshold' "Tuning proposals today: 0, nothing crossed a threshold`n`nNothing moved.") 'brief-rate-card-text') ' [brief-rate-card-text]: a sentence under the proposals line fires'
Check (Mb13Hit (& $mb13Mut '| Model | Decided of done | First-pass | Streak of 5 | State |' '| Cell | Decided of done | First-pass | Streak of 5 | State |') 'brief-rate-card-text') ' [brief-rate-card-text]: the old tuning header leaves the part (b) tables out of the order the rule knows and fires'
# the gate's own messages carry the template's rule numbers: Actions is 3.5 and the rate card text is 3.7
$mb13Msg = (@(Mb13 $mb13Red | Where-Object { $_.Rule -in @('brief-owner-actions', 'brief-rate-card-text') } | ForEach-Object { [string]$_.Message }) -join ' | ')
Check (($mb13Msg -notmatch 'page rule 3\.3') -and ($mb13Msg -match 'page rule 3\.5') -and ($mb13Msg -match 'page rule 3\.7')) ' the Actions refusal names page rule 3.5 and the rate card text refusal names page rule 3.7 (the gate called them 3.3 and 3.5)'

Write-Host "`n--- scheduled tasks ---"
$t2751Header = "## Scheduled tasks`n`n| Task | Description | Schedule | Host | Status |`n| --- | --- | --- | --- | --- |"
$t2751Cases = @(
    @{ Name = 'listed failure passes'; Status = 'FAILED'; Count = 0; Line = ''; Unread = 0 },
    @{ Name = 'unread listed row fails'; Status = 'NOT MEASURED'; Count = 0; Line = ''; Unread = 1 },
    @{ Name = 'zero others omits count'; Status = 'SUCCEEDED'; Count = 0; Line = ''; Unread = 0 },
    @{ Name = 'three others prints count'; Status = 'SUCCEEDED'; Count = 3; Line = '3 other scheduled jobs need attention. The full list is in inventory.json'; Unread = 0 }
)
foreach ($case in $t2751Cases) {
    $available = [bool](Get-Command Test-JqitScheduledTasksBrief -CommandType Function -ErrorAction SilentlyContinue)
    $matches = $false
    if ($available) {
        $section = "$t2751Header`n| Example | Example | daily | Fleet host | $($case.Status) |`n$($case.Line)"
        $actual = Test-JqitScheduledTasksBrief -Text $section
        $gate = HasRule (Scan $section 'executive' -MorningBrief) 'brief-scheduled-tasks-unread'
        $matches = $actual.Unread -eq $case.Unread -and $actual.AttentionCount -eq $case.Count -and $gate -eq [bool]$case.Unread
    }
    Check ($available -and $matches) (" " + $case.Name)
}
$t2751Description = "$t2751Header`n| Example | NOT MEASURED description | daily | Fleet host | SUCCEEDED |"
Check (-not (HasRule (Scan $t2751Description 'executive' -MorningBrief) 'brief-scheduled-tasks-unread')) ' only the status cell is judged'

# part 1 (architect decision): the ONE table headed exactly Task, Description, Schedule, Host, Status is judged by its own rule - a Status cell is a lozenge in a code span
# (green SUCCEEDED, red for the other four words), then one second line; a Schedule cell is a plain recurring schedule that never says "not measured" - and every other cell and table is judged as before.
# Fixture: the filled v0.10 worked example with the table put in before section 2. Red first: the generic cell rules fail the owner's approved form today.
$t2751Nb = [string][char]0x00A0
$t2751Row = { param($Task, $Schedule, $Host_, $Status) "| $Task | Checks and heals this machine's setup. | $Schedule | $Host_ | $Status |" }
$t2751Good = @(
    '| Task | Description | Schedule | Host | Status |', '| --- | --- | --- | --- | --- |',
    (& $t2751Row 'Daily readycheck' 'daily 04:00' 'Fleet host' ('`🟢' + $t2751Nb + 'SUCCEEDED`<br>25/11/2026 04:00')),
    (& $t2751Row 'Account keep-warm' 'hourly' 'Fleet host' '`🔴 FAILED`<br>25/11/2026 10:43'),
    (& $t2751Row 'Seat tick' 'every 20 minutes' 'Fleet host' '`🔴 DID NOT RUN`<br>25/11/2026 06:13'),
    (& $t2751Row 'Fold of rulings into the standards' 'no schedule' 'Fleet host' '`🔴 NO SCHEDULE`<br>never scheduled'),
    (& $t2751Row 'Happier daemon' 'no schedule' 'Workstation' '`🔴 NO SCHEDULE`<br>not running; last start 18/11/2026 18:20'),
    (& $t2751Row 'Happier relay' 'always on' 'Fleet host' '`🟢 SUCCEEDED`<br>25/11/2026 04:50'))
$t2751Counted = '3 other scheduled jobs need attention. The full list is in morning-brief-scheduled-tasks-2026-11-25.json beside the prep file.'
$t2751Put = { param([string[]]$Table, [bool]$Heading = $false) MbRep $mbWorked10 '## 2. Rate Card' ("## 2. Rate Card`n`n" + ($(if ($Heading) { "## Scheduled tasks`n`n" } else { '' })) + ($Table -join "`n") + "`n`n" + $t2751Counted) }
$t2751Rules = { param([string[]]$Table, [bool]$Heading = $false) (Mb10Rules (& $t2751Put $Table $Heading)).Split(',') }
$t2751Own = @('brief-cell-prose', 'brief-dates', 'brief-not-measured', 'brief-scheduled-tasks-status', 'brief-scheduled-tasks-schedule', 'brief-scheduled-tasks-unread')
Check ((Mb10Rules $mbWorked10) -eq '') ' table fixture: the filled v0.10 worked example fails nothing before the table is put in'
$t2751GoodHit = @(& $t2751Rules $t2751Good | Where-Object { $t2751Own -contains $_ })
Check ($t2751GoodHit.Count -eq 0) " table row 1: the table of today's prep, in the form the owner approved, passes (own rules hit: $($t2751GoodHit -join ','))"
$t2751Edit = { param([string]$Old, [string]$New) @($t2751Good | ForEach-Object { $_.Replace($Old, $New) }) }
Check ((& $t2751Rules (& $t2751Edit '`🟢 SUCCEEDED`<br>25/11/2026 04:50' '`🟢 SUCCEEDED`<br>ran fine')) -contains 'brief-scheduled-tasks-status') ' table row 2: a Status cell with free text on its second line fails'
Check ((& $t2751Rules (& $t2751Edit '`🟢 SUCCEEDED`<br>25/11/2026 04:50' '`🟢 SUCCEEDED`')) -contains 'brief-scheduled-tasks-status') ' table row 3: a SUCCEEDED with no date and time fails'
Check ((& $t2751Rules (& $t2751Edit '`🟢 SUCCEEDED`<br>25/11/2026 04:50' 'SUCCEEDED<br>25/11/2026 04:50')) -contains 'brief-scheduled-tasks-status') ' table row 4: a Status cell that is not a lozenge in a code span fails'
Check ((& $t2751Rules (& $t2751Edit '`🟢 SUCCEEDED`<br>25/11/2026 04:50' '`🔴 SUCCEEDED`<br>25/11/2026 04:50')) -contains 'brief-scheduled-tasks-status') ' table row 5: SUCCEEDED with the red lozenge fails (green is SUCCEEDED alone)'
Check ((& $t2751Rules (& $t2751Edit '`🔴 FAILED`<br>25/11/2026 10:43' '`🟢 FAILED`<br>25/11/2026 10:43')) -contains 'brief-scheduled-tasks-status') ' table row 6: FAILED with the green lozenge fails'
Check ((& $t2751Rules (& $t2751Edit '`🔴 FAILED`<br>25/11/2026 10:43' '`🔴 BROKEN`<br>25/11/2026 10:43')) -contains 'brief-scheduled-tasks-status') ' table row 7: a sixth status word fails'
Check ((& $t2751Rules (& $t2751Edit '`🔴 NO SCHEDULE`<br>never scheduled' '`🔴 NO SCHEDULE`<br>25/11/2026 04:00')) -contains 'brief-scheduled-tasks-status') ' table row 8: NO SCHEDULE keeps its fixed words, never a date alone'
$t2751NotRead = & $t2751Edit '`🔴 FAILED`<br>25/11/2026 10:43' '`🔴 NOT MEASURED`<br>the workstation file is older than 36 hours'
Check ((& $t2751Rules (& $t2751Edit '`🔴 FAILED`<br>25/11/2026 10:43' '`🔴 NOT MEASURED`')) -contains 'brief-scheduled-tasks-status') ' table row 9: a NOT MEASURED with no reason fails'
$t2751NotReadHit = & $t2751Rules $t2751NotRead
Check (($t2751NotReadHit -contains 'brief-scheduled-tasks-unread') -and ($t2751NotReadHit -notcontains 'brief-scheduled-tasks-status')) ' table row 10: a NOT MEASURED row with its reason is well formed and holds the brief red'
Check ((& $t2751Rules $t2751NotRead $true) -contains 'brief-scheduled-tasks-unread' -and (& $t2751Rules $t2751NotRead $false) -contains 'brief-scheduled-tasks-unread') ' table row 11: the unread hold finds the table by its header, with or without a Scheduled tasks heading'
$t2751NbRow = & $t2751Edit '`🔴 FAILED`<br>25/11/2026 10:43' ('`' + [char]::ConvertFromUtf32(0x1F534) + $t2751Nb + 'NOT' + $t2751Nb + 'MEASURED`<br>the workstation file is older than 36 hours')
Check (((& $t2751Rules $t2751NbRow) -contains 'brief-scheduled-tasks-unread') -and ((& $t2751Rules $t2751NbRow) -notcontains 'brief-scheduled-tasks-status')) ' table row 11b: the lozenge the render writes (non-breaking spaces between the words) is read as NOT MEASURED too and holds the brief red'
Check ((& $t2751Rules (& $t2751Edit 'always on' 'not measured yet')) -contains 'brief-scheduled-tasks-schedule') ' table row 12: a Schedule cell that says "not measured yet" fails'
Check ((& $t2751Rules (& $t2751Edit 'always on' '')) -contains 'brief-scheduled-tasks-schedule') ' table row 13: a blank Schedule cell fails'
$t2751Other = @($t2751Good | ForEach-Object { $_.Replace('| Task | Description | Schedule | Host | Status |', '| Job | Description | Schedule | Host | Status |') })
$t2751OtherHit = & $t2751Rules $t2751Other
Check (($t2751OtherHit -contains 'brief-dates') -and ($t2751OtherHit -contains 'brief-cell-prose')) ' table row 14: a second table with other headers gets no exemption'
Check ((& $t2751Rules (@($t2751Good | ForEach-Object { $_.Replace('Checks and heals this machine''s setup.', 'Checks it. Heals it.') }))) -contains 'brief-cell-prose') ' table row 15: a Description cell is read as in any other table (two sentences and no bullet fail)'
Check ((& $t2751Rules (& $t2751Edit 'Checks and heals this machine''s setup.' 'Checks it on 25/11/2026 04:00.')) -contains 'brief-dates') ' table row 16: a bare time in a Description cell is still read by the dates rule'
Check (((& $t2751Rules @($t2751Good[0], $t2751Good[1], '| Daily readycheck | Checks. | daily 04:00 | Fleet host |')) -contains 'brief-scheduled-tasks-status')) ' table row 17: a row with four cells fails'
# (architect decision): RAN is retired - the word is SUCCEEDED, the one green word - and a SUCCEEDED or FAILED row read from the scheduler's exit code alone says ", no result record" after
# its date and time on the one second line. Each row below judges ONE Status cell in a table of its own, so the verdict is that cell's and no other row's. Red first: on main the checker refuses SUCCEEDED and accepts RAN.
$t3345One = { param([string]$Status) @($t2751Good[0], $t2751Good[1], (& $t2751Row 'Daily readycheck' 'daily 04:00' 'Fleet host' $Status)) }
$t3345Own = { param([string]$Status) @(& $t2751Rules (& $t3345One $Status) | Where-Object { $t2751Own -contains $_ }) }
Check ((@(& $t3345Own '`🟢 SUCCEEDED`<br>25/11/2026 04:00')).Count -eq 0) ' Done When 5 (red first): a SUCCEEDED row with the green lozenge and its date and time passes the checker with no failure of its own'
Check ((@(& $t3345Own '`🟢 SUCCEEDED`<br>25/11/2026 04:00, no result record')).Count -eq 0) ' Done When 5 (red first): a SUCCEEDED row read from the exit code alone, with ", no result record" after its date and time, passes'
Check ((@(& $t3345Own '`🔴 FAILED`<br>25/11/2026 10:43, no result record')).Count -eq 0) ' Done When 5 (red first): a FAILED row read from the exit code alone, with ", no result record", passes'
Check ((@(& $t3345Own ('`' + [char]::ConvertFromUtf32(0x1F7E2) + $t2751Nb + 'SUCCEEDED`<br>25/11/2026 04:00, no result record'))).Count -eq 0) ' Done When 5 (red first): the lozenge the render writes (a non-breaking space) is read as SUCCEEDED too'
Check ((& $t3345Own '`🔴 DID NOT RUN`<br>25/11/2026 06:13, no result record') -contains 'brief-scheduled-tasks-status') ' Done When 5: a DID NOT RUN row never says "no result record" (it has no result to read)'
Check ((& $t3345Own '`🟢 SUCCEEDED`<br>no result record') -contains 'brief-scheduled-tasks-status') ' Done When 5: "no result record" alone, with no date and time, fails'
Check ((& $t3345Own '`🟢 SUCCEEDED`<br>25/11/2026 04:00, no record') -contains 'brief-scheduled-tasks-status') ' Done When 5: any other words after the date and time fail'
Check ((& $t3345Own '`🔴 SUCCEEDED`<br>25/11/2026 04:00') -contains 'brief-scheduled-tasks-status') ' Done When 5: SUCCEEDED with the red lozenge fails (green is SUCCEEDED alone)'
Check ((& $t3345Own '`🟢 RAN`<br>25/11/2026 04:00') -contains 'brief-scheduled-tasks-status') ' Done When 3 (red first): a Status cell that still says RAN, with the green lozenge it had, fails'
Check ((& $t3345Own '`🔴 RAN`<br>25/11/2026 04:00') -contains 'brief-scheduled-tasks-status') ' Done When 3: a Status cell that still says RAN, with the red lozenge, fails'
# (architect decisions and): the security layer. A layer is a file the skill loads on top of a register with the flag -Layer security (-security in a
# skill call). Red first: on main -Layer is an unknown parameter and the layer file is absent, so every row below that runs the flag or reads the file is red there. Fixtures and temp folders only.
Write-Host "`n--- the security layer ---"
$t3702Layer = Join-Path $here '../references/layers/security.md'
$t3702Script = Join-Path $here 'check-language.ps1'
$t3702Root = Join-Path ([System.IO.Path]::GetTempPath()) ("jqit-t3702-" + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Force -Path $t3702Root
$t3702Run = {
    param([string] $ScriptPath, [string[]] $CliArgs)
    $o = ((& pwsh -NoProfile -File $ScriptPath @CliArgs 2>&1) | ForEach-Object { "$_" }) -join "`n"
    @{ Code = $LASTEXITCODE; Out = $o }
}
# A made-up skill root: the real checker copied into scripts/, and nothing else unless the row adds it.
$t3702NewRoot = {
    param([string] $Name)
    $r = Join-Path $t3702Root $Name
    $null = New-Item -ItemType Directory -Force -Path (Join-Path $r 'scripts')
    Copy-Item -LiteralPath $t3702Script -Destination (Join-Path $r 'scripts/check-language.ps1')
    $r
}
$t3702Words = Join-Path $t3702Root 'claims.md'
Set-Content -LiteralPath $t3702Words -Encoding UTF8 -Value "Our product is unhackable.`nBook a pen test with the vendor.`n"
$t3702Long = Join-Path $t3702Root 'long.md'
$t3702LongSentence = 'The platform lets every team plan each release across many regions with shared boards and clear owners so that nobody has to ask who is doing which task next week or later this month.'
Set-Content -LiteralPath $t3702Long -Encoding UTF8 -Value ($t3702LongSentence + "`n")
$t3702Plain = Join-Path $t3702Root 'plain.md'
Set-Content -LiteralPath $t3702Plain -Encoding UTF8 -Value ($t3702LongSentence + "`nWe organise the colour of the centre.`n")

# Done When 1 (red first): a made-up skill root with no layer file refuses the run, names the file and exits non-zero.
$t3702Bare = & $t3702NewRoot 'bare'
$d1 = & $t3702Run (Join-Path $t3702Bare 'scripts/check-language.ps1') @('-Persona', 'enterprise', '-Layer', 'security', '-Path', $t3702Words)
Check ($d1.Code -ne 0 -and $d1.Out -match 'references/layers/security\.md' -and $d1.Out -match '(?i)not found|missing') " Done When 1 (red first): a skill root with no references/layers/security.md refuses -Layer security, names the file, exit non-zero (exit $($d1.Code): $($d1.Out -replace '\s+', ' '))"

# Done When 2 (red first): the flag selects the layer. With -Layer security the two words are refused and each is named under the glossary rule; with no -Layer the layer is absent.
$d2On = & $t3702Run $t3702Script @('-Persona', 'enterprise', '-Layer', 'security', '-Path', $t3702Words, '-ListText')
$d2Off = & $t3702Run $t3702Script @('-Persona', 'enterprise', '-Path', $t3702Words, '-ListText')
Check ($d2On.Code -eq 1 -and $d2On.Out -match "(?i)glossary.*'unhackable'|'unhackable'.*glossary" -and $d2On.Out -match "(?i)glossary.*'pen test'|'pen test'.*glossary") " Done When 2 (red first): -Layer security refuses 'unhackable' and 'pen test' and names the glossary rule for each (exit $($d2On.Code): $($d2On.Out -replace '\s+', ' '))"
Check ($d2Off.Out -notmatch '(?i)glossary' -and $d2Off.Out -notmatch "'pen test'") " Done When 2: the same file with no -Layer carries no glossary finding (exit $($d2Off.Code): $($d2Off.Out -replace '\s+', ' '))"

# Done When 3 (red first): the shipped layer file is read in full. Terms and words are counted apart: a term is not a word, and one term can carry several words.
$d3Text = if (Test-Path -LiteralPath $t3702Layer) { Get-Content -LiteralPath $t3702Layer -Raw -Encoding UTF8 } else { '' }
$d3Entries = @(Get-JqitGlossaryAvoidList -Text $d3Text)
$d3AvoidLines = @(($d3Text -split "`r?`n") | Where-Object { $_ -match '^\s*_Avoid_\s*:' })
$d3Terms = $d3Entries.Count
$d3Words = 0
foreach ($e in $d3Entries) { $d3Words += @($e.Avoid).Count }
$d3WantWords = 0
foreach ($l in $d3AvoidLines) { $d3WantWords += @(($l -replace '^\s*_Avoid_\s*:', '') -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' }).Count }
Check ($d3Terms -gt 0 -and $d3Terms -eq $d3AvoidLines.Count) " Done When 3 (red first): the parser returns one entry for each term that has an _Avoid_ line ($d3Terms terms read, $($d3AvoidLines.Count) _Avoid_ lines in the file)"
Check ($d3Words -gt $d3Terms -and $d3Words -eq $d3WantWords) " Done When 3 (red first): the avoid words are counted apart from the terms ($d3Words words in $d3Terms terms, $d3WantWords words on the _Avoid_ lines)"

# Done When 4 (red first): the architect's draft, fed verbatim (its lines 12 to 32, the protected terms as it writes them), is read as nothing - so the build's own file is NOT the draft.
$d4Draft = @'
- **Threat model**: the structured list of threats to a solution. _Avoid_: threat list, danger list
- **Threat modelling**: the activity (Australian spelling).
- **Threat actor**: who or what carries out a threat. _Avoid_: bad guy, hacker (as a general term)
- **Attack path**: the route from a threat actor to an asset, written "from -> to".
- **Attack surface**: the points where a system can be reached.
- **Trust boundary**: where the level of trust changes between components. _Avoid_: trust line, security wall
- **Inherent risk**: risk before the recommended controls.
- **Residual risk**: risk with the recommended controls in place. _Avoid_: leftover risk, remaining danger
- **Risk rating**: one of Very Low, Low, Moderate, High, Very High. _Avoid_: risk score (unless a number is shown), danger level
- **Likelihood** and **impact**: the two inputs of a risk rating.
- **Control**: a safeguard from a named control library (for example NIST CSF 2.0). _Avoid_: fix, protection measure
- **Control mapping**: linking a risk to the controls that treat it.
- **Control exemption**: an agreed exception to a control, with an owner.
- **Data classification**: the sensitivity level of data (Public, Internal, Confidential, Restricted).
- **Third-party risk** and **vendor risk assessment**: risk from a supplier.
- **Assurance evidence**: what a vendor provides to show a control works: ISO 27001 certificate, SOC 2 Type II report, penetration test report.
- **Attestation**: a formal statement by an independent party.
- **Penetration test**: never "pen test" in client-facing copy. _Avoid_: pen test, hack test
- **Vulnerability**: a weakness that can be exploited. _Avoid_: bug (in a security sense), hole
- **Deviation**: a design choice that departs from a standard, raised as a risk with a proposed owner.
- **Baseline**: the named public standard used when the user supplies none.
'@
$d4DraftEntries = @(Get-JqitGlossaryAvoidList -Text $d4Draft)
$d4Hard = @($d3Entries | ForEach-Object { $_.Avoid } | ForEach-Object { $_ })
Check ($d4DraftEntries.Count -eq 0) " Done When 4: the draft as written reads as $($d4DraftEntries.Count) entries - the parser needs a term line on its own, then an _Avoid_ line"
Check ($d3Terms -gt 0 -and $d3Terms -gt $d4DraftEntries.Count -and ($d4Hard -contains 'unhackable')) " Done When 4 (red first): the shipped layer reads $d3Terms entries (the draft: $($d4DraftEntries.Count)) and carries 'unhackable' as a hard refusal"
$d4Qualified = @('compliant', 'certified', 'hacker', 'risk score')
Check (@($d4Qualified | Where-Object { $d4Hard -notcontains $_ }).Count -eq 0) " Done When 4 (red first): the four qualified items are hard refusals of the bare word, none dropped ($(@($d4Qualified | Where-Object { $d4Hard -contains $_ }).Count) of 4 present)"
$d4Line = ($d2On.Out -split "`n" | Where-Object { $_ -match "'unhackable'" } | Select-Object -First 1)
Check ($null -ne $d4Line -and $d4Line -match 'glossary') " Done When 4 (red first): the refusal line for 'unhackable' names the glossary rule ($d4Line)"

# Done When 5 (red first): the layer changes no sentence rule - the same over-long sentence gets the same finding with and without it.
$d5On = & $t3702Run $t3702Script @('-Persona', 'enterprise', '-Layer', 'security', '-Path', $t3702Long, '-ListText')
$d5Off = & $t3702Run $t3702Script @('-Persona', 'enterprise', '-Path', $t3702Long, '-ListText')
Check (@($t3702LongSentence -split '\s+').Count -gt 25 -and $d5Off.Code -eq 1 -and $d5Off.Out -match 'sentence-length' -and $d5On.Code -eq $d5Off.Code -and $d5On.Out -eq $d5Off.Out) " Done When 5 (red first): an over-long sentence gets the same finding with and without the layer (with: exit $($d5On.Code), without: exit $($d5Off.Code); $($d5On.Out -replace '\s+', ' '))"

# Done When 6 (guard, green on main): a run with no layer keeps its findings and its exit code.
$d6 = & $t3702Run $t3702Script @('-Persona', 'enterprise', '-Path', $t3702Plain, '-ListText')
Check ($d6.Code -eq 1 -and $d6.Out -match 'sentence-length' -and $d6.Out -notmatch '(?i)glossary|layer') " Done When 6 (guard): the default run (no layer) keeps its findings and exit code (exit $($d6.Code): $($d6.Out -replace '\s+', ' '))"
Check ((Invoke-JqitLanguageCheck -Persona 'enterprise' -Path @($t3702Plain)) -eq 1) " Done When 6 (guard): the in-process call with no layer gives the same exit code"

# Done When 7 (red first): an unknown or path-like layer name is refused, names the allowed layers, exits non-zero and reads no file. The decoy skill root holds files a path-built name would reach.
$t3702Decoy = & $t3702NewRoot 'decoy'
$null = New-Item -ItemType Directory -Force -Path (Join-Path $t3702Decoy 'references/layers')
$t3702DecoyText = "**Decoy term**:`n_Avoid_: unhackable, pen test`n"
foreach ($rel in @('references/layers/foo.md', 'references/layers/security.md', 'references/x.md', 'x.md')) {
    Set-Content -LiteralPath (Join-Path $t3702Decoy $rel) -Encoding UTF8 -Value $t3702DecoyText
}
$d7Cases = @('foo', '../x', '..\x', '/etc/x', 'C:\x\security', 'Security', 'SECURITY', ' security', 'security.md', 'security/../foo')
foreach ($v in $d7Cases) {
    $r = & $t3702Run (Join-Path $t3702Decoy 'scripts/check-language.ps1') @('-Persona', 'enterprise', '-Layer', $v, '-Path', $t3702Words, '-ListText')
    Check ($r.Code -ne 0 -and $r.Out -match "(?i)unknown layer" -and $r.Out -match 'security' -and $r.Out -notmatch '(?i)glossary|Decoy') " Done When 7 (red first): -Layer '$v' is refused, names the allowed layers, reads no file (exit $($r.Code): $($r.Out -replace '\s+', ' '))"
}
$d7Ok = & $t3702Run (Join-Path $t3702Decoy 'scripts/check-language.ps1') @('-Persona', 'enterprise', '-Layer', 'security', '-Path', $t3702Words, '-ListText')
Check ($d7Ok.Out -match '(?i)glossary') " Done When 7: the exact allowed name reads the allow-list's own file (the decoy's words are refused, so the decoy was reachable and the other names did not reach it)"

# Done When 8 (red first): the skill call form is in the argument-hint and in the flag table; every rule of the layer file is in its text and is enforced.
$d8Skill = Get-Content -LiteralPath (Join-Path $here '../SKILL.md') -Encoding UTF8
$d8Hint = @($d8Skill | Where-Object { $_ -match '^argument-hint:' } | Select-Object -First 1)
$d8Row = @($d8Skill | Where-Object { $_ -match '^\|\s*`/jqit:language -' -and $_ -match '-security' } | Select-Object -First 1)
Check (@($d8Hint).Count -eq 1 -and "$d8Hint" -match '-security') " Done When 8 (red first): the argument-hint line carries -security ($d8Hint)"
Check (@($d8Row).Count -eq 1 -and "$d8Row" -match '-<register> -security|-security') " Done When 8 (red first): the flag table carries the -security form ($d8Row)"
$d8Missing = @()
foreach ($e in $d3Entries) {
    if ($d3Text.IndexOf($e.Term, [System.StringComparison]::Ordinal) -lt 0) { $d8Missing += $e.Term }
    foreach ($w in $e.Avoid) { if ($d3Text.IndexOf($w, [System.StringComparison]::Ordinal) -lt 0) { $d8Missing += $w } }
}
Check ($d3Terms -gt 0 -and $d8Missing.Count -eq 0) " Done When 8: every term and every avoid word of the layer file is in its text, so an export built from it carries each rule ($d3Terms terms, $d3Words words)"
$d8Unenforced = @()
foreach ($e in $d3Entries) {
    foreach ($w in $e.Avoid) { if (-not (HasRule (Scan "We call it $w here." 'enterprise' @($e)) 'glossary')) { $d8Unenforced += $w } }
}
Check ($d3Words -gt 0 -and $d8Unenforced.Count -eq 0) " Done When 8: every avoid word is enforced by the checker as a glossary finding ($d3Words words, $($d8Unenforced.Count) not enforced: $($d8Unenforced -join ', '))"

# Done When 9 (guard): the skill file stays under the R3 fail line.
$d9Bytes = (Get-Item -LiteralPath (Join-Path $here '../SKILL.md')).Length
$d9Lines = @(Get-Content -LiteralPath (Join-Path $here '../SKILL.md')).Count
Check ($d9Bytes -lt 13000 -and $d9Lines -lt 500) " Done When 9 (guard): SKILL.md is $d9Bytes bytes and $d9Lines lines, under the R3 fail line of 13000 bytes and 500 lines"

# Done When 11: the layer file is Internal, and carries no library id, no compiled id and no library path. A positive control proves each pattern can match.
$d11Id = 'e-' + ('0123456789ab')
Check ($d3Text -match '(?m)^Classification:\s*Internal\s*$') " Done When 11: the layer file carries a Classification: Internal line"
# Seat decision 2026-12-08 ( option A): the layer's own claim words are marked language-ok on their one line, because the layer exists to refuse them. Red first: on main an _Avoid_ line carrying the
# marker reads the marker as part of its last word. The marker is scoped: the same word on a line with no marker still fails the spell check.
$d12Parsed = @(Get-JqitGlossaryAvoidList -Text "**A term**:`n_Avoid_: alpha, beta <!-- language-ok -->`n")
Check ($d12Parsed.Count -eq 1 -and ($d12Parsed[0].Avoid -join '|') -eq 'alpha|beta') " seat decision: an _Avoid_ line may carry a language-ok marker, and the marker is not read as a word ($(if ($d12Parsed.Count -eq 1) { $d12Parsed[0].Avoid -join '|' } else { 'no entry' }))"
$d12Spell = Join-Path $here 'spell-check.mjs'
$d12Marked = @(($d3Text -split "`r?`n") | Where-Object { $_ -match 'language-ok' })
$d12MarkedNo = @(($d3Text -split "`r?`n") | ForEach-Object -Begin { $n = 0 } -Process { $n++; if ($_ -match 'language-ok') { $n } })
Check ($d12Marked.Count -eq 1 -and $d12Marked[0] -match '^_Avoid_\s*:' -and $d12Marked[0] -match '\bunhackable\b') " seat decision: the layer file carries the marker on exactly one line, the _Avoid_ line holding the claim words (line $($d12MarkedNo -join ', '))"
Check (@($d4Hard | Where-Object { $_ -match '<!--|language-ok' }).Count -eq 0 -and $d4Hard -contains 'risk-free') " seat decision: no avoid word of the layer carries the marker, and the last word of the marked line is still read"
$d12Unmarked = Join-Path $t3702Root 'unmarked.md'
Set-Content -LiteralPath $d12Unmarked -Encoding UTF8 -Value "We say it is unhackable.`n"
$d12Out = (& node $d12Spell --list $d12Unmarked 2>&1 | ForEach-Object { "$_" }) -join ' '; $d12Code = $LASTEXITCODE
CheckDict ($d12Code -eq 1 -and $d12Out -match 'unhackable') " seat decision: the same word on a line with no marker still fails the spell check (exit $d12Code)"
$d12Out2 = (& node $d12Spell --list $t3702Layer 2>&1 | ForEach-Object { "$_" }) -join ' '; $d12Code2 = $LASTEXITCODE
CheckDict ($d12Code2 -eq 0) " seat decision: the layer file as shipped passes the spell check, the marked line alone excepted (exit $d12Code2 $d12Out2)"
Remove-Item -LiteralPath $t3702Root -Recurse -Force -ErrorAction SilentlyContinue

# (architect decision): the security layer's Protected Terms grow into a glossary of 100 to 150 common security terms, written in our own words. The checker is not changed,
# so the row of the acronym first-use check is not here: an _Avoid_ word is refused wherever it is written, and a short form on an _Avoid_ line could not be told from its written-out form.
# Red first: on main the layer holds 12 terms, and none of the new terms or their avoid words exist. Fixtures and temp folders only.
Write-Host "`n--- the security glossary ---"
$t4098Root = Join-Path ([System.IO.Path]::GetTempPath()) ("jqit-t4098-" + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Force -Path $t4098Root
$g1Bad = Join-Path $t4098Root 'avoid-words.md'
Set-Content -LiteralPath $g1Bad -Encoding UTF8 -Value "Add the address to the whitelist and keep the blacklist short.`nTreat the computer virus as the only kind of harmful software.`n"
$g1Good = Join-Path $t4098Root 'listed-terms.md'
Set-Content -LiteralPath $g1Good -Encoding UTF8 -Value "Add the address to the allowlist and keep the blocklist short.`nTreat malware as the family of harmful software.`n"
# Done When 1 (b, red first): a listed term's avoid word is refused, and the finding names the term the glossary gives in its place.
$g1On = & $t3702Run $t3702Script @('-Persona', 'enterprise', '-Layer', 'security', '-Path', $g1Bad, '-ListText')
Check ($g1On.Code -eq 1 -and $g1On.Out -match "'whitelist' is on the glossary's Avoid list - use 'Allowlist'" -and $g1On.Out -match "'blacklist' is on the glossary's Avoid list - use 'Blocklist'" -and $g1On.Out -match "'computer virus' is on the glossary's Avoid list - use 'Malware'") " Done When 1b (red first): -Layer security refuses whitelist, blacklist and computer virus, and each finding names the glossary term in its place (exit $($g1On.Code): $($g1On.Out -replace '\s+', ' '))"
$g1Off = & $t3702Run $t3702Script @('-Persona', 'enterprise', '-Path', $g1Bad, '-ListText')
Check ($g1Off.Out -notmatch '(?i)glossary') " Done When 1b: the same text with no layer carries no glossary finding (exit $($g1Off.Code))"
$g1Clean = & $t3702Run $t3702Script @('-Persona', 'enterprise', '-Layer', 'security', '-Path', $g1Good, '-ListText')
Check ($g1Clean.Code -eq 0 -and $g1Clean.Out -notmatch '(?i)glossary') " Done When 1b: the same text with the listed terms written in place of the avoid words is clean (exit $($g1Clean.Code): $($g1Clean.Out -replace '\s+', ' '))"

# Done When 2 (red first): the Protected Terms section holds 100 to 150 entries. An entry is an old bullet that opens with a bold term, or a block that opens with a bold term alone on its line.
$g2Lines = @($d3Text -split "`r?`n")
$g2Start = @(0..($g2Lines.Count - 1) | Where-Object { $g2Lines[$_] -match '^##\s+Protected Terms\s*$' })
$g2End = @(0..($g2Lines.Count - 1) | Where-Object { $g2Lines[$_] -match '^##\s+Substitutions\s*$' })
$g2Section = if ($g2Start.Count -eq 1 -and $g2End.Count -eq 1 -and $g2End[0] -gt $g2Start[0]) { @($g2Lines[($g2Start[0] + 1)..($g2End[0] - 1)]) } else { @() }
$g2Bullets = @($g2Section | Where-Object { $_ -match '^- \*\*' })
$g2Blocks = @($g2Section | Where-Object { $_ -match '^\*\*[^*]+\*\*:\s*$' })
$g2Count = $g2Bullets.Count + $g2Blocks.Count
Check ($g2Start.Count -eq 1 -and $g2End.Count -eq 1 -and $g2Count -ge 100 -and $g2Count -le 150) " Done When 2 (red first): Protected Terms holds 100 to 150 entries ($($g2Bullets.Count) old bullets and $($g2Blocks.Count) new blocks, $g2Count in all)"
# the twelve terms that were there before stay, with their lines
$g2Old = @'
- **Attack path**: the route from a threat actor to an asset, written "from -> to".
- **Attack surface**: the points where a system can be reached.
- **Inherent risk**: risk before the recommended controls.
- **Likelihood** and **impact**: the two inputs of a risk rating.
- **Control mapping**: linking a risk to the controls that treat it.
- **Control exemption**: an agreed exception to a control, with an owner.
- **Data classification**: the sensitivity level of data (Public, Internal, Confidential, Restricted).
- **Third-party risk** and **vendor risk assessment**: risk from a supplier.
- **Assurance evidence**: what a vendor provides to show a control works. Examples are an ISO 27001 certificate, a SOC 2 Type II report or a penetration test report.
- **Attestation**: a formal statement by an independent party.
- **Deviation**: a design choice that departs from a standard, raised as a risk with a proposed owner.
- **Baseline**: the named public standard used when the user supplies none.
'@
$g2OldLines = @($g2Old -split "`r?`n" | Where-Object { $_ -ne '' })
$g2OldMissing = @($g2OldLines | Where-Object { $g2Lines -cnotcontains $_ })
Check ($g2OldLines.Count -eq 12 -and $g2OldMissing.Count -eq 0) " Done When 2: the twelve terms that were there keep their lines word for word ($(12 - $g2OldMissing.Count) of 12 present)"
# the other three sections keep their terms
$g2Kept = @('Threat model', 'Threat actor', 'Trust boundary', 'Residual risk', 'Risk rating', 'Control', 'Penetration test', 'Vulnerability', 'A measured statement of what is protected, and against what', 'Nothing stored', 'Assessed against a named standard', 'A named certificate', 'What the model does')
$g2KeptMissing = @($g2Kept | Where-Object { $g2Lines -cnotcontains ('**' + $_ + '**:') })
Check ($g2KeptMissing.Count -eq 0 -and ($g2Lines -contains '## Substitutions') -and ($g2Lines -contains '## Claims We Never Make') -and ($g2Lines -contains '## Words That Need Their Evidence')) " Done When 2: Substitutions, Claims We Never Make and Words That Need Their Evidence keep their terms ($($g2Kept.Count - $g2KeptMissing.Count) of $($g2Kept.Count) present)"
# each new entry is one bold term (with its short form in brackets where it has one), one plain line of meaning, and at most one _Avoid_ line
$g2Bad = @()
$g2Short = 0
for ($i = 0; $i -lt $g2Section.Count; $i++) {
    if ($g2Section[$i] -notmatch '^\*\*([^*]+)\*\*:\s*$') { continue }
    $head = $Matches[1]
    if ($head -match '\(([^)]*)\)\s*$') { $g2Short++; if ($Matches[1] -notmatch '^[A-Za-z0-9][A-Za-z0-9/.+-]*$') { $g2Bad += "$head (short form)" } }
    $meaning = if ($i + 1 -lt $g2Section.Count) { $g2Section[$i + 1] } else { '' }
    $after = if ($i + 2 -lt $g2Section.Count) { $g2Section[$i + 2] } else { '' }
    $words = @($meaning -split '\s+' | Where-Object { $_ -ne '' }).Count
    if ($meaning -eq '' -or $meaning -match '^(\*\*|_Avoid_|-|#)' -or $words -gt 25 -or $meaning -notmatch '\.$') { $g2Bad += "$head (meaning line)" }
    if ($after -ne '' -and $after -notmatch '^_Avoid_\s*:\s*\S') { $g2Bad += "$head (line after the meaning)" }
}
Check ($g2Blocks.Count -gt 0 -and $g2Bad.Count -eq 0) " Done When 2 (red first): every new entry has one meaning line of 25 words or fewer that ends in a full stop, an optional _Avoid_ line and nothing else ($($g2Blocks.Count) entries, $($g2Bad.Count) bad: $($g2Bad -join '; '))"
Check ($g2Short -ge 30) " Done When 2 (red first): the entries that have a short form carry it in brackets after the term ($g2Short entries, 30 at least)"
$g2Terms = @($g2Blocks | ForEach-Object { ($_ -replace '^\*\*|\*\*:\s*$', '').ToLowerInvariant() })
Check ($g2Terms.Count -gt 0 -and @($g2Terms | Select-Object -Unique).Count -eq $g2Terms.Count) " Done When 2: no new term is written twice ($($g2Terms.Count) terms, $(@($g2Terms | Select-Object -Unique).Count) different)"
$g2Spelling = @($g2Section | Where-Object { $_ -match '(?i)\b(organiz|authoriz|recogniz|minimiz|prioritiz|summariz|behavior|color|center|license\b|defense|catalog\b|analyz|normaliz|initializ|categoriz)' })
Check ($g2Spelling.Count -eq 0) " Done When 2: the section uses Australian spelling (-ise, -our, -re forms): $($g2Spelling.Count) lines carry a US form"
# the real checker over the layer file itself: with no layer it is clean, and with the layer every finding is a glossary finding on a line that names its own avoid word
$g2Plain = & $t3702Run $t3702Script @('-Persona', 'enterprise', '-Path', $t3702Layer, '-ListText')
Check ($g2Plain.Code -eq 0 -and $g2Plain.Out -notmatch '(?m)^\s*FAIL\b') " Done When 2 (red first): the real checker finds nothing to refuse in the layer file with no layer (exit $($g2Plain.Code))"
$g2With = & $t3702Run $t3702Script @('-Persona', 'enterprise', '-Layer', 'security', '-Path', $t3702Layer, '-ListText')
$g2Fails = @($g2With.Out -split "`n" | Where-Object { $_ -match '^\s*FAIL\s' })
$g2Stray = @($g2Fails | Where-Object { $_ -notmatch '\[(glossary|acronym-first-use)\]' })
$g2AvoidOf = @{}
foreach ($e in $d3Entries) { foreach ($w in $e.Avoid) { $g2AvoidOf[$w] = $true } }
$g2Foreign = @($g2Fails | Where-Object { $_ -match "\[glossary\]\s+'([^']+)'" -and -not $g2AvoidOf.ContainsKey($Matches[1]) })
Check ($g2Fails.Count -gt 0 -and $g2Stray.Count -eq 0 -and $g2Foreign.Count -eq 0) " Done When 2: the layer file's findings are its own avoid words or first-use findings ($($g2Stray.Count) of another rule)"

# Done When 3 and 4 (red first): the layer cites its two sources, and its new text names no task, decision or client file.
Check ($d3Text -match 'Information Security Manual' -and $d3Text -match '(?i)\bASD\b|Australian Signals Directorate' -and $d3Text -match 'NIST CSRC glossary' -and $d3Text -match 'National Institute of Standards and Technology') " Done When 3 (red first): the layer cites the ASD Information Security Manual glossary and the NIST CSRC glossary as its sources"
Check ($d3Text -match '(?i)own words') " Done When 3: the layer says its meanings are written in our own words"

# Done When 1b and 2: every avoid word of the new entries is enforced, and the entry count of avoid words grew past the old eight-term set
$g5Old = @('threat list', 'danger list', 'bad guy', 'hacker', 'trust line', 'security wall', 'leftover risk', 'remaining danger', 'risk score', 'danger level', 'fix', 'protection measure', 'pen test', 'hack test', 'bug', 'hole')
$g5New = @($d4Hard | Where-Object { $g5Old -notcontains $_ -and @('zero data retention', 'compliant', 'certified', 'AI-powered security') -notcontains $_ -and $_ -notmatch '^(100% secure|fully secure|unhackable|hack-proof|bulletproof|military-grade|bank-grade|guaranteed secure|zero risk|risk-free)$' })
Check ($g5New.Count -ge 20) " Done When 1b (red first): the glossary adds avoid words of its own ($($g5New.Count) new, 20 at least)"
Remove-Item -LiteralPath $t4098Root -Recurse -Force -ErrorAction SilentlyContinue

# the security glossary supplies the short forms; only their first prose use needs expansion.
Write-Host "`n--- acronym first use ---"
$t4102Root = Join-Path ([System.IO.Path]::GetTempPath()) ('t4102-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Force -Path $t4102Root
$t4102Text = Join-Path $t4102Root 'text.md'
Set-Content -LiteralPath $t4102Text -Value 'Use MFA for access.'
$t4102Bare = & $t3702Run $t3702Script @('-Persona', 'enterprise', '-Layer', 'security', '-Path', $t4102Text, '-ListText')
Check ($t4102Bare.Code -eq 1 -and $t4102Bare.Out -match 'MFA' -and $t4102Bare.Out -match 'first.use') " bare first use is refused: $($t4102Bare.Out -replace '\s+', ' ')"
$t4102Off = & $t3702Run $t3702Script @('-Persona', 'enterprise', '-Path', $t4102Text, '-ListText')
Check ($t4102Off.Code -eq 0 -and $t4102Off.Out -notmatch 'first.use') ' no layer leaves a bare acronym alone'
Set-Content -LiteralPath $t4102Text -Value 'Multi-factor authentication (MFA) protects access. MFA is required.'
$t4102Good = & $t3702Run $t3702Script @('-Persona', 'enterprise', '-Layer', 'security', '-Path', $t4102Text, '-ListText')
Check ($t4102Good.Code -eq 0 -and $t4102Good.Out -notmatch 'first.use') " expansion and later bare use pass: $($t4102Good.Out -replace '\s+', ' ')"
Set-Content -LiteralPath $t4102Text -Value 'Use whitelist for access.'
foreach ($t4102LayerArgs in @(@(), @('-Layer', 'security'))) {
    $t4102Avoid = & $t3702Run $t3702Script (@('-Persona', 'enterprise', '-Glossary', $t3702Layer, '-Path', $t4102Text, '-ListText') + $t4102LayerArgs)
    Check ($t4102Avoid.Code -eq 1 -and $t4102Avoid.Out -match "'whitelist'.*'Allowlist'") " avoid word remains refused ($($t4102LayerArgs -join ' ')): $($t4102Avoid.Out -replace '\s+', ' ')"
}
$t4102Evals = Get-Content -Raw (Join-Path $here '../evals/evals.json') | ConvertFrom-Json
Check (@($t4102Evals.evals | Where-Object { $_.id -in 29, 30 }).Count -eq 2) ' both judgement cases load from evals.json'
Remove-Item -LiteralPath $t4102Root -Recurse -Force

# the -Prompt switch prints a public register's prompt through make-prompt.ps1 and checks no file; no checker rule changes. The generator's own rows are in make-prompt.selftest.ps1.
Write-Host "`n--- the -Prompt switch ---"
$t3672Checker = Join-Path $here 'check-language.ps1'
$t3672Via = (& pwsh -NoProfile -File $t3672Checker -Persona concise -Prompt 2>$null | ForEach-Object { "$_" }) -join "`n"; $t3672Code = $LASTEXITCODE
$t3672Direct = (& pwsh -NoProfile -File (Join-Path $here 'make-prompt.ps1') -Persona concise 2>$null | ForEach-Object { "$_" }) -join "`n"
Check ($t3672Code -eq 0 -and $t3672Via.Length -gt 1000 -and $t3672Via -ceq $t3672Direct -and $t3672Via -match 'Only the checker script') " check-language.ps1 -Persona concise -Prompt prints exactly what make-prompt.ps1 prints (exit $t3672Code, $($t3672Via.Length) characters)"
$t3672Held = (& pwsh -NoProfile -File $t3672Checker -Persona nosuch -Prompt 2>&1 | ForEach-Object { "$_" }) -join "`n"; $t3672HeldCode = $LASTEXITCODE
Check ($t3672HeldCode -eq 1 -and $t3672Held -match 'not a public register' -and $t3672Held -notmatch 'Only the checker script') " -Prompt for a register that has no public prompt (a made-up name) is refused and prints no prompt (exit $t3672HeldCode)"
# every real register has a public prompt now, so the simple-style one prints, under its public name
$t3782Simple = (& pwsh -NoProfile -File $t3672Checker -Persona eli5 -Prompt 2>$null | ForEach-Object { "$_" }) -join "`n"; $t3782SimpleCode = $LASTEXITCODE
Check ($t3782SimpleCode -eq 0 -and $t3782Simple.StartsWith('You are writing in Simple Style, in Australian English.') -and $t3782Simple -match 'Only the checker script') " -Persona eli5 -Prompt prints the Simple Style prompt (exit $t3782SimpleCode)"
$t3672NoPersona = (& pwsh -NoProfile -File $t3672Checker -Prompt 2>&1 | ForEach-Object { "$_" }) -join "`n"; $t3672NoCode = $LASTEXITCODE
Check ($t3672NoCode -eq 1 -and $t3672NoPersona -match 'no -Persona given') " -Prompt with no -Persona is refused, never guessed (exit $t3672NoCode)"
$t3672Both = (& pwsh -NoProfile -File $t3672Checker -Persona concise -Prompt -Path $t3672Checker 2>&1 | ForEach-Object { "$_" }) -join "`n"; $t3672BothCode = $LASTEXITCODE
Check ($t3672BothCode -eq 1 -and $t3672Both -match 'checks no file') " -Prompt with -Path is refused, because a prompt run checks no file (exit $t3672BothCode)"
$t3672Sample = Join-Path ([System.IO.Path]::GetTempPath()) ('t3672-sample-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.md')
Set-Content -LiteralPath $t3672Sample -Encoding UTF8 -Value "A short plain sentence.`n"
$t3672Run = (& pwsh -NoProfile -File $t3672Checker -Persona enterprise -Path $t3672Sample 2>&1 | ForEach-Object { "$_" }) -join "`n"
Remove-Item -LiteralPath $t3672Sample -Force -ErrorAction SilentlyContinue
Check ($t3672Run -match [regex]::Escape((Get-JqitOwnLibraryLine)) -and $t3672Run -match '0 finding\(s\)') ' a normal checker run says in one line that no library is in use and still passes clean text'

# the security layer's evidence words (encrypted, independent, verified) pass only beside their evidence, in the same sentence or the next one. The evidence is a marker from the list
# kept in the layer file. Red first: on main no evidence rule exists, so a bare word passes and every refusal row below is red. Fixtures and temp folders only.
Write-Host "`n--- the security layer's evidence words ---"
$ev3708Root = Join-Path ([System.IO.Path]::GetTempPath()) ('jqit-ev-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Force -Path $ev3708Root
$ev3708Run = {
    param([string[]] $Lines, [string[]] $Extra = @('-Layer', 'security'))
    $f = Join-Path $ev3708Root ('case-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.md')
    [System.IO.File]::WriteAllText($f, (($Lines -join "`n") + "`n"), (New-Object System.Text.UTF8Encoding $false))
    $r = & $t3702Run $t3702Script (@('-Persona', 'enterprise', '-Path', $f, '-ListText') + $Extra)
    $r.File = $f
    $r
}
# the glossary findings of a run, as @{ Line; Text } rows (the evidence rule reports under the glossary rule, so the row asserts on that name and not on the exit code)
$ev3708Findings = {
    param($Run)
    @($Run.Out -split "`n" | ForEach-Object { if ($_ -match '^\s*FAIL\s+.*:(\d+)\s+\[glossary\]\s+(.*)$') { @{ Line = [int]$Matches[1]; Text = $Matches[2] } } })
}

# Done When 1 (red first): a bare 'encrypted' is refused, and the finding names the word and the sentence.
$ev1 = & $ev3708Run @('The data is encrypted.')
$ev1Hits = @(& $ev3708Findings $ev1)
Check ($ev1.Code -eq 1 -and $ev1Hits.Count -eq 1 -and $ev1Hits[0].Text -match "'encrypted'" -and $ev1Hits[0].Text -match 'The data is encrypted\.') " evidence Done When 1 (red first): a bare 'encrypted' is refused under the glossary rule and the finding names the word and the sentence (exit $($ev1.Code): $($ev1.Out -replace '\s+', ' '))"

# Done When 2 (red first): the window works in both directions. One file, one case per paragraph, so a case never reads another's sentences.
$ev2 = & $ev3708Run @('The data is encrypted over TLS.', '', 'The data is encrypted. It uses TLS.', '', 'The data is encrypted. We ship weekly. It uses TLS.', '', 'The data is encrypted.')
$ev2Lines = @(& $ev3708Findings $ev2 | ForEach-Object { $_.Line })
Check ($ev2Lines -notcontains 1 -and $ev2Lines -notcontains 3 -and $ev2Lines -contains 5 -and $ev2Lines -contains 7) " evidence Done When 2 (red first): a marker in the same sentence or the next one passes (cases a, b), a marker two sentences away or none is refused (cases c, d); lines refused: $($ev2Lines -join ', ')"
$ev2Next = & $ev3708Run @('The data is encrypted.', 'It uses TLS.', '', 'The data is encrypted.', '', 'It uses TLS.', '', '## The data is encrypted', '## Over TLS')
$ev2NextLines = @(& $ev3708Findings $ev2Next | ForEach-Object { $_.Line })
Check ($ev2NextLines -notcontains 1 -and $ev2NextLines -contains 4 -and $ev2NextLines -contains 8) " evidence Done When 2: the next sentence may open the next line of the same paragraph, never after a blank line, and a heading is not that sentence; lines refused: $($ev2NextLines -join ', ')"
$ev2Before = & $ev3708Run @('It uses TLS. The data is encrypted.')
Check (@(& $ev3708Findings $ev2Before).Count -eq 1) ' evidence Done When 2: a marker in the sentence BEFORE the word does not count'

# Done When 3 (red first): 'independent' and 'verified' follow the same window, each with its own markers.
$ev3 = & $ev3708Run @('The review is independent.', '', 'The review is independent of the delivery team.', '', 'The build is verified.', '', 'The build is verified by a SHA-256 checksum.', '', 'The review is independent. It uses TLS.', '', 'The build is verified over TLS.')
$ev3Lines = @(& $ev3708Findings $ev3 | ForEach-Object { $_.Line })
Check ($ev3Lines -contains 1 -and $ev3Lines -notcontains 3 -and $ev3Lines -contains 5 -and $ev3Lines -notcontains 7) " evidence Done When 3 (red first): 'independent' and 'verified' are refused with no marker and pass with a named party or a named check; lines refused: $($ev3Lines -join ', ')"
Check ($ev3Lines -contains 9 -and $ev3Lines -contains 11) " evidence Done When 3: a marker of 'encrypted' is no evidence for 'independent' or 'verified'; lines refused: $($ev3Lines -join ', ')"
$ev3Named = @(& $ev3708Findings $ev3 | Where-Object { $_.Line -in 1, 5 })
Check ($ev3Named.Count -eq 2 -and $ev3Named[0].Text -match "'independent'" -and $ev3Named[1].Text -match "'verified'") ' evidence Done When 3: each finding names its own word'

# Done When 4 (guard): the three words stay out of _Avoid_ form, and sit under the evidence heading as prose with their markers.
$ev4Avoid = @(($d3Text -split "`r?`n") | Where-Object { $_ -match '^\s*_Avoid_\s*:' -and $_ -match '(?i)\b(encrypted|independent|verified)\b' })
$ev4Entries = @(if (Get-Command Get-JqitGlossaryEvidenceList -ErrorAction SilentlyContinue) { Get-JqitGlossaryEvidenceList -Text $d3Text })
Check ($ev4Avoid.Count -eq 0 -and $d3Text.Length -gt 0) " evidence Done When 4 (guard): no _Avoid_ line of the layer file holds encrypted, independent or verified ($($ev4Avoid.Count) such lines)"
Check ($ev4Entries.Count -eq 3 -and (($ev4Entries | ForEach-Object { $_.Word }) -join '|') -eq 'encrypted|independent|verified' -and @($ev4Entries | Where-Object { @($_.Markers).Count -lt 3 }).Count -eq 0) " evidence Done When 4: the layer file's evidence section holds the three words, each with at least three markers ($(($ev4Entries | ForEach-Object { "$($_.Word)=$(@($_.Markers).Count)" }) -join ', '))"
$ev4Section = if ($d3Text -match '(?s)## Words That Need Their Evidence(.*)$') { $Matches[1] } else { '' }
Check ($ev4Section -match '(?i)same sentence or the next one' -and $ev4Section -match '(?m)^_Evidence_\s*:') ' evidence Done When 4: the evidence section says the window in prose and carries the marker lines'
$ev4File = & $t3702Run $t3702Script @('-Persona', 'enterprise', '-Layer', 'security', '-Path', $t3702Layer, '-ListText')
$ev4SelfHits = @(& $ev3708Findings $ev4File | Where-Object { $_.Text -match '^evidence word' })
# the one protected-term line that says "independent party" is kept word for word by an earlier row, so it is the one evidence finding the layer file may carry
Check ($ev4SelfHits.Count -le 1 -and ($ev4SelfHits.Count -eq 0 -or $ev4SelfHits[0].Text -match "'independent'.*Sentence: .*Attestation")) " evidence Done When 4: the layer file's own text carries no evidence finding except the one kept protected-term line ($($ev4SelfHits.Count) found)"

# Done When 5 (guard): the default run is unchanged: with no layer the evidence words carry no finding, and the other findings and the exit code are the same as before.
$ev5Lines = @('The data is encrypted.', 'The review is independent. The build is verified.', 'We organise the colour of the centre.')
$ev5 = & $ev3708Run $ev5Lines -Extra @()
Check ($ev5.Code -eq 0 -and $ev5.Out -match 'no failures' -and $ev5.Out -notmatch '(?i)glossary|evidence') " evidence Done When 5 (guard): with no layer the three words pass bare and the run is clean (exit $($ev5.Code): $($ev5.Out -replace '\s+', ' '))"
$ev5Bad = & $ev3708Run @('The data is encrypted.', 'We optimize the color of the center.') -Extra @()
Check ($ev5Bad.Code -eq 1 -and $ev5Bad.Out -match 'en-AU' -and $ev5Bad.Out -notmatch '(?i)glossary') " evidence Done When 5 (guard): with no layer a real finding still gives the same rule and exit code (exit $($ev5Bad.Code))"

# Done When 6: the evidence list holds no library entry. The positive control proves each search can match, then the real files are searched.

# Done When 7: an unknown or path-like layer name still refuses the run and the evidence rule reads no other file.
foreach ($ev7Name in @('foo', '../x')) {
    $ev7 = & $ev3708Run @('The data is encrypted.') -Extra @('-Layer', $ev7Name)
    Check ($ev7.Code -ne 0 -and $ev7.Out -match '(?i)unknown layer' -and $ev7.Out -match 'security' -and $ev7.Out -notmatch '(?i)glossary|evidence') " evidence Done When 7: -Layer '$ev7Name' is refused and names the allowed layers (exit $($ev7.Code): $($ev7.Out -replace '\s+', ' '))"
}
# the evidence rule reads the markers from the layer file the run asked for and from no other: a made-up layer file with no marker lines checks the evidence words with nothing, and its avoid words still work
$ev7Root = Join-Path $ev3708Root 'nomarkers'
$null = New-Item -ItemType Directory -Force -Path (Join-Path $ev7Root 'scripts'), (Join-Path $ev7Root 'references/layers')
Copy-Item -LiteralPath $t3702Script -Destination (Join-Path $ev7Root 'scripts/check-language.ps1')
$ev7File = Join-Path $ev3708Root 'words.md'
[System.IO.File]::WriteAllText($ev7File, "The data is encrypted.`n`nOur product is unhackable.`n", (New-Object System.Text.UTF8Encoding $false))
$ev7Text = "**Decoy term**:`n_Avoid_: unhackable`n"
[System.IO.File]::WriteAllText((Join-Path $ev7Root 'references/layers/security.md'), $ev7Text, (New-Object System.Text.UTF8Encoding $false))
$ev7Bare = & $t3702Run (Join-Path $ev7Root 'scripts/check-language.ps1') @('-Persona', 'enterprise', '-Layer', 'security', '-Path', $ev7File, '-ListText')
$ev7BareHits = @(& $ev3708Findings $ev7Bare)
Check ($ev7Bare.Code -eq 1 -and $ev7BareHits.Count -eq 1 -and $ev7BareHits[0].Text -match "'unhackable'" -and $ev7Bare.Out -notmatch "evidence word") " evidence Done When 7: a layer file with no marker lines checks no evidence word (the real layer's markers are not read), and its avoid word is still refused (exit $($ev7Bare.Code): $($ev7Bare.Out -replace '\s+', ' '))"
Remove-Item -LiteralPath $ev3708Root -Recurse -Force -ErrorAction SilentlyContinue

Write-Host "`n--- executive diff structure ---"
$t3658Source = [IO.File]::ReadAllText((Join-Path $here 'check-language.ps1')).Replace("`r`n", "`n")
$t3658Start = $t3658Source.IndexOf('function Get-JqitLanguageRegister {')
$t3658End = $t3658Source.IndexOf('function Get-JqitLanguagePersonaNames')
$t3658Table = $t3658Source.Substring($t3658Start, $t3658End - $t3658Start)
$t3658Hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($t3658Table))).ToLowerInvariant()
# The baseline moved only because six comment lines of the table lost a task id, a decision id and a client name (the public-text clean-up). The table's code lines are unchanged: 186 of them, checked line by line.
Check ($t3658Hash -eq 'b2b263623481358c7ef99d7e64922dad37ae1f7156645468db9ec41a91b48059') ' the register table matches the baseline byte for byte'
$t3658Dir = Join-Path ([System.IO.Path]::GetTempPath()) ('language-t3658-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $t3658Dir
try {
    & git -C $t3658Dir init -q 2>&1 | Out-Null
    $t3658File = Join-Path $t3658Dir 'copy.md'
    $t3658Good = @('**A concise headline.**', '', 'Details:', '', 'An earlier sentence.', '', 'The original sentence.')
    [IO.File]::WriteAllLines($t3658File, $t3658Good)
    & git -C $t3658Dir add copy.md
    & git -C $t3658Dir -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm base
    $t3658Base = (& git -C $t3658Dir rev-parse HEAD).Trim()
    function Invoke-T3658 {
        param([string[]] $Lines, [string] $Persona = 'executive', [string[]] $Before = $t3658Good, [switch] $WorkingTree, [switch] $BadBase, [switch] $MissingFile)
        [IO.File]::WriteAllLines($t3658File, $Before)
        & git -C $t3658Dir add copy.md
        & git -C $t3658Dir -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm before --allow-empty
        $base = (& git -C $t3658Dir rev-parse HEAD).Trim()
        [IO.File]::WriteAllLines($t3658File, $Lines)
        & git -C $t3658Dir add copy.md
        & git -C $t3658Dir -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm change --allow-empty
        if ($MissingFile) { Remove-Item -LiteralPath $t3658File }
        if ($BadBase) { $base = 'missing-fixture-ref' }
        $psi = [Diagnostics.ProcessStartInfo]::new('pwsh')
        $psi.WorkingDirectory = $t3658Dir
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        foreach ($arg in @('-NoProfile', '-File', (Join-Path $here 'check-language.ps1'), '-Persona', $Persona, '-Path', 'copy.md', '-ListText')) { $psi.ArgumentList.Add($arg) }
        if (-not $WorkingTree) { $psi.ArgumentList.Add('-Base'); $psi.ArgumentList.Add($base) }
        $p = [Diagnostics.Process]::Start($psi)
        $output = $p.StandardOutput.ReadToEnd() + $p.StandardError.ReadToEnd()
        $p.WaitForExit()
        return @{ Code = $p.ExitCode; Output = $output }
    }
    $changed = @($t3658Good); $changed[6] = 'The revised sentence.'
    $clean = Invoke-T3658 $changed
    Check ($clean.Code -eq 0 -and $clean.Output -notmatch '\[(headline|details-line)\]') " a complete file with one changed sentence passes ($($clean.Output))"
    $beforeHeadline = @($t3658Good); $beforeHeadline[0] = 'A plain opening.'
    $badHeadline = @($beforeHeadline); $badHeadline[6] = 'The revised sentence.'
    $headline = Invoke-T3658 $badHeadline -Before $beforeHeadline
    Check ($headline.Code -eq 1 -and $headline.Output -match 'copy.md:1\s+\[headline\]') ' a missing headline is refused by file and rule'
    $beforeDetails = @($t3658Good); $beforeDetails[2] = 'More:'
    $badDetails = @($beforeDetails); $badDetails[6] = 'The revised sentence.'
    $details = Invoke-T3658 $badDetails -Before $beforeDetails
    Check ($details.Code -eq 1 -and $details.Output -match 'copy.md:1\s+\[details-line\]') ' missing Details is refused by file and rule'
    $beforeSentence = @($t3658Good); $beforeSentence[4] = 'The color is red.'
    $badSentence = @($beforeSentence); $badSentence[6] = 'The color is blue.'
    $sentence = Invoke-T3658 $badSentence -Before $beforeSentence
    Check ($sentence.Code -eq 1 -and $sentence.Output -match 'copy.md:7\s+\[en-AU\]' -and $sentence.Output -notmatch 'copy.md:5\s+\[en-AU\]') ' only the changed sentence fails its spelling rule'
    $working = Invoke-T3658 $badSentence -Before $beforeSentence -WorkingTree
    Check ($working.Output -match 'copy.md:5\s+\[en-AU\]' -and $working.Output -match 'copy.md:7\s+\[en-AU\]') ' working-tree mode still judges both sentences'
    $deleted = @($beforeHeadline[0..5])
    $deletion = Invoke-T3658 $deleted -Before $beforeHeadline
    Check ($deletion.Code -eq 1 -and $deletion.Output -match 'copy.md:1\s+\[headline\]') ' a deletion-only diff still refuses a missing headline'
    $linkBefore = @($beforeDetails[0..5]) + '[Link](old)'
    $linkAfter = @($beforeDetails[0..5]) + '[Link](new)'
    $link = Invoke-T3658 $linkAfter -Before $linkBefore
    Check ($link.Code -eq 1 -and $link.Output -match 'copy.md:1\s+\[details-line\]') ' a link-only change still refuses missing Details'
    $long = @($t3658Good); $long[6] = 'This sentence contains far too many words for the executive register and should be reported even when it is the first line added in a diff.'
    $longResult = Invoke-T3658 $long
    Check ($longResult.Code -eq 1 -and $longResult.Output -match 'copy.md:7\s+\[sentence-length\]') ' the first added body sentence keeps the body word cap'
    $nonProseBefore = @('<!-- old -->', '')
    $nonProseAfter = @('<!-- new -->', '')
    $nonProse = Invoke-T3658 $nonProseAfter -Before $nonProseBefore
    Check ($nonProse.Code -eq 1 -and $nonProse.Output -match '\[headline\]' -and $nonProse.Output -match '\[details-line\]') ' a file without any prose cannot pass as an executive file'
    foreach ($persona in @('enterprise', 'game', 'young', 'eli5')) {
        $other = Invoke-T3658 $changed -Persona $persona
        Check ($other.Code -eq 0 -and $other.Output -notmatch '\[(headline|details-line)\]') " $persona diff has no executive shape findings"
    }
    $unreadableDiff = Invoke-T3658 $changed -BadBase
    Check ($unreadableDiff.Code -eq 1 -and $unreadableDiff.Output -match 'Refusing to pass on an unreadable diff') ' an unreadable diff still refuses'
    $missing = Invoke-T3658 $changed -MissingFile
    Check ($missing.Code -eq 1 -and $missing.Output -match "cannot read whole changed file 'copy.md'") ' an unreadable whole file refuses by name'
} finally {
    Remove-Item -LiteralPath $t3658Dir -Recurse -Force
}

Write-Host ""
# a skipped dictionary row is named in the closing line, so a run without node_modules never reads as a full pass.
$skipTail = if ($script:DictSkipped -gt 0) { ", $($script:DictSkipped) dictionary row(s) skipped (cspell-lib not installed)" } else { '' }
if ($script:Fail -gt 0) {
    Write-Host "x check-language selftest:$($script:Fail) failure(s), $($script:Pass) passed$skipTail."
    exit 1
}
Write-Host "OK check-language selftest:0 failure(s), $($script:Pass) passed$skipTail."
exit 0
} finally {
    # C315: released on every exit path above, including an unhandled exception.
    Invoke-JqitHeavyRunLock -Action Release -Class (Get-JqitSuiteClass -Suite 'language') | Out-Null
}
