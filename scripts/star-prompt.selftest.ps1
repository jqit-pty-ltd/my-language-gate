<#
  Selftest for the star prompt in check-language.ps1. Fail-closed: exit 1 on any failure.
  Runs on Windows PowerShell 5.1 and pwsh 7 with no external dependencies.

  The one rule (the architect's single star-card rule, the same for every product): after each
  successful interactive run the prompt shows Open GitHub and a close control, every time, inline
  under the result lines. It stores nothing, never shows in CI or in an automated run, and makes
  no network call.

  Every row runs on a made-up link and a made-up local app data folder. The file is pure ASCII on purpose.
#>
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $here 'check-language.ps1') -AsLibrary

# The machine-wide heavy-run lock, as the language selftest takes it. This suite is light.
. (Join-Path $here '../../../scripts/selftest-guard.ps1')
$JqitStarHeavyLock = Invoke-JqitHeavyRunLock -Action Acquire -Holder "star-prompt-selftest ($env:COMPUTERNAME/$PID)" -Class (Get-JqitSuiteClass -Suite 'language')
if (-not $JqitStarHeavyLock.Acquired) {
    Write-Host "`n$($JqitStarHeavyLock.Reason)"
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

# One made-up local app data folder per run. The prompt must leave it empty.
$scratch = Join-Path ([System.IO.Path]::GetTempPath()) ('claude\star-prompt-selftest-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$fakeAppData = Join-Path $scratch 'LocalAppData'
New-Item -ItemType Directory -Force -Path $fakeAppData | Out-Null
$realAppData = $env:LOCALAPPDATA
$env:LOCALAPPDATA = $fakeAppData

# A made-up link. It is never a real address, and the product never types one.
$testLink = 'https://example.invalid/my-language-gate'

# Runs the prompt once and returns the status (the last line) and the printed text (the rest).
function Invoke-StarRun {
    param(
        [string] $Link = $testLink,
        [bool] $Interactive = $true,
        [string] $Choice = 'close',
        [bool] $TopLevel = $true
    )
    $reader = { param() $Choice }.GetNewClosure()
    $lines = @(Invoke-JqitStarPrompt -Link $Link -Interactive $Interactive -TopLevel $TopLevel -ReadChoice $reader 6>&1 | ForEach-Object { "$_" })
    $status = [string]$lines[-1]
    $text = ''
    if ($lines.Count -gt 1) { $text = ($lines[0..($lines.Count - 2)] -join "`n") }
    return [pscustomobject]@{ Status = $status; Text = $text }
}

function Get-FakeAppDataFiles {
    return @(Get-ChildItem -LiteralPath $fakeAppData -Recurse -Force -ErrorAction SilentlyContinue)
}

# The checker's result lines of the same run as the golden test below: the checker's own output must not move.
$cleanFile = Join-Path $scratch 'clean.md'
Set-Content -LiteralPath $cleanFile -Encoding ASCII -Value 'A short plain sentence about the checker.'
# The dictionary warning appears only where the skill's node_modules are missing, so both sides drop that one line.
$goldenLines = @(
    'check-language: no compiled rule set beside the checker, so it runs with its own rules only.',
    'No library is in use: this utility ships none and reads none by default (references/own-library.md).',
    'check-language [enterprise] (counts only; -ListText prints the findings): 0 finding(s), 0 warning(s) in 1 file(s)'
)

Write-Host "`n--- star prompt: Open GitHub and a close control after an interactive success ---"
$r1 = Invoke-StarRun -Choice 'close'
Check ($r1.Status -eq 'shown') 'an interactive run that finished shows the star prompt'
Check ($r1.Text -match 'Open GitHub' -and $r1.Text -match '\[C\] Close') 'the prompt offers Open GitHub and a close control'
Check ($r1.Text -notmatch 'Later') 'the prompt offers no Later choice'
$r1Absent = Invoke-StarRun -Link ''
Check ($r1Absent.Status -eq 'no-link' -and $r1Absent.Text -eq '') 'with no link from the link map the prompt prints nothing and stays off'
$entrySource = Get-Content -Raw -LiteralPath (Join-Path $here 'check-language.ps1')
Check ($entrySource -match 'if \(\$checkExit -eq 0\)') 'the entry point calls the prompt only when the check exits 0 (absent on an error)'

Write-Host "`n--- star prompt: shown every time, and stores nothing ---"
$again1 = Invoke-StarRun -Choice 'close'
$again2 = Invoke-StarRun -Choice 'close'
Check ($again1.Status -eq 'shown' -and $again2.Status -eq 'shown') 'a second run on the same made-up folder shows the prompt again'
$rOpen = Invoke-StarRun -Choice 'open'
Check ($rOpen.Status -eq 'shown' -and $rOpen.Text.Contains('Open this link in a browser: ' + $testLink)) 'Open GitHub prints the link from the link map'
$rOpenAgain = Invoke-StarRun -Choice 'open'
Check ($rOpenAgain.Status -eq 'shown') 'after Open GitHub the prompt still shows on the next run'
Check (@(Get-FakeAppDataFiles).Count -eq 0) 'the made-up local app data folder stays empty: no file is written'
$goneNames = @('Get-JqitStarState', 'Set-JqitStarState', 'Test-JqitStarDue', 'Get-JqitStarStatePath')
$stillThere = @($goneNames | Where-Object { $null -ne (Get-Command -Name $_ -CommandType Function -ErrorAction SilentlyContinue) })
Check ($stillThere.Count -eq 0) 'the state reader, state writer, due test and state path are all gone'

Write-Host "`n--- star prompt: never in CI and never in a non-interactive or automated run ---"
Check (-not (Test-JqitStarInteractive -CiSet $true -OutputRedirected $false -InputRedirected $false -UserInteractive $true)) 'the CI variable set means not interactive'
Check (-not (Test-JqitStarInteractive -CiSet $false -OutputRedirected $true -InputRedirected $false -UserInteractive $true)) 'redirected output means not interactive'
Check (-not (Test-JqitStarInteractive -CiSet $false -OutputRedirected $false -InputRedirected $true -UserInteractive $true)) 'redirected input means not interactive'
Check (-not (Test-JqitStarInteractive -CiSet $false -OutputRedirected $false -InputRedirected $false -UserInteractive $false)) 'no interactive user means not interactive'
Check ((Test-JqitStarInteractive -CiSet $false -OutputRedirected $false -InputRedirected $false -UserInteractive $true)) 'a person at a terminal is interactive'
$rCi = Invoke-StarRun -Interactive (Test-JqitStarInteractive -CiSet $true -OutputRedirected $false -InputRedirected $false -UserInteractive $true)
Check ($rCi.Status -eq 'skipped' -and $rCi.Text -eq '') 'a CI run prints nothing'
$rAuto = Invoke-StarRun -Interactive $false
Check ($rAuto.Status -eq 'skipped' -and $rAuto.Text -eq '' -and @(Get-FakeAppDataFiles).Count -eq 0) 'an automated run prints nothing and writes nothing'

Write-Host "`n--- star prompt: only when the checker is the top-level script ---"
$selfPath = 'C:\kit\check-language.ps1'
$framesTop = @([pscustomobject]@{ ScriptName = $selfPath }, [pscustomobject]@{ ScriptName = $selfPath }, [pscustomobject]@{ ScriptName = '' })
$framesCaller = @([pscustomobject]@{ ScriptName = $selfPath }, [pscustomobject]@{ ScriptName = $selfPath }, [pscustomobject]@{ ScriptName = 'C:\kit\promote-lib.ps1' }, [pscustomobject]@{ ScriptName = '' })
Check (Test-JqitStarTopLevel -Frames $framesTop -Self $selfPath) 'a checker run from the console, with no other script above it, is top level'
Check (-not (Test-JqitStarTopLevel -Frames $framesCaller -Self $selfPath)) 'a checker called in-process by another script is not top level'
$inProc = @(Invoke-JqitStarPrompt -Link $testLink -Interactive $true -TopLevel $false -ReadChoice { throw 'the key must not be read in-process' } 6>&1 | ForEach-Object { "$_" })
Check ($inProc.Count -eq 1 -and $inProc[0] -eq 'in-process' -and @(Get-FakeAppDataFiles).Count -eq 0) 'an in-process call prints nothing, reads no key and writes nothing'

Write-Host "`n--- star prompt: the checker's output stays byte for byte the same ---"
$goldenRun = @(& pwsh -NoProfile -File (Join-Path $here 'check-language.ps1') -Persona enterprise -Path $cleanFile 2>&1 | ForEach-Object { "$_" } | Where-Object { $_ -notmatch 'DICTIONARY NOT RUN' })
$goldenSame = ($goldenRun.Count -eq $goldenLines.Count)
if ($goldenSame) { for ($i = 0; $i -lt $goldenLines.Count; $i++) { if ($goldenRun[$i] -ne $goldenLines[$i]) { $goldenSame = $false } } }
Check $goldenSame 'a non-interactive checker run prints exactly the golden result lines, with no star line'
$afterLines = @(Invoke-JqitLanguageCheck -Persona 'enterprise' -Path @($cleanFile) -ListText:$false 6>&1 | ForEach-Object { "$_" })
$starLines = @(Invoke-JqitStarPrompt -Link $testLink -Interactive $true -TopLevel $true -ReadChoice { 'close' } 6>&1 | ForEach-Object { "$_" })
$joined = ($afterLines + $starLines) -join "`n"
$resultAt = $joined.IndexOf('check-language [enterprise]')
$starAt = $joined.IndexOf('Enjoying My Language Gate?')
Check ($resultAt -ge 0 -and $starAt -gt $resultAt) 'an interactive run prints the star line after the result lines, not inside them'

Write-Host "`n--- star prompt: the words are the owner's words ---"
$words = Get-JqitStarPromptText
Check ($words.Title -ceq 'Enjoying My Language Gate?') 'the title is the owner''s words exactly'
Check ($words.Body -ceq 'My Language Gate is open source. If it helped today, a GitHub star helps other developers find it.') 'the body sentence is the owner''s words exactly'
Check ($words.Open -ceq 'Open GitHub' -and $words['Close'] -ceq 'Close') 'the two choices are Open GitHub and Close'
$allWords = ($words.Title + ' ' + $words.Body + ' ' + $words.Open + ' ' + $words['Close'])
Check ($allWords -notmatch '(?i)\b(we|us|our)\b') 'the prompt strings carry no we, us or our'

Write-Host "`n--- star prompt: local only, no network call, link from the map ---"
Check ($entrySource -notmatch 'github\.com/jqit') 'the checker types no product link (the link comes from the link map, never typed)'
Check ((Get-JqitStarPromptLink) -eq '') 'the shipped default link is empty, so the prompt stays off'
$offLines = @(Invoke-JqitStarPrompt -Interactive $true -TopLevel $true -ReadChoice { throw 'the key must not be read while the prompt is off' } 6>&1 | ForEach-Object { "$_" })
Check ($offLines.Count -eq 1 -and $offLines[0] -eq 'no-link' -and @(Get-FakeAppDataFiles).Count -eq 0) 'with the shipped default link the prompt prints nothing, reads no key and writes nothing'
Check ($entrySource -match '(?s)if \(\$checkExit -eq 0\) \{\s*try \{ \$null = Invoke-JqitStarPrompt \} catch') 'the entry point swallows any error of the prompt and keeps the check exit code'

Write-Host "`n--- star line page and skill: the same one rule ---"
$skillText = Get-Content -Raw -LiteralPath (Join-Path $here '../SKILL.md')
Check ($skillText -match '\(references/star-line\.md\)') 'the skill links the star line page'
$starPage = Get-Content -Raw -LiteralPath (Join-Path $here '../references/star-line.md')
$pageHasWords = $starPage.Contains($words.Title) -and $starPage.Contains($words.Body) -and $starPage.Contains($words.Open) -and $starPage.Contains($words['Close'])
Check $pageHasWords 'the star line page holds the same words as the checker'
Check ($starPage -match 'after each successful interactive run' -and $starPage -match 'stores nothing' -and $starPage -match 'never shows in CI') 'the star line page holds the one rule: after each successful interactive run, stores nothing, never in CI'
Check ($starPage -notmatch 'Later|once a day|7 days') 'the star line page names no Later choice, no once-a-day rule and no 7-day wait'
Check ($starPage -notmatch '(?i)\b(we|us|our)\b') 'the star line page carries no we, us or our'

Write-Host ""
if ($script:Fail -gt 0) {
    Write-Host "x star-prompt selftest:$($script:Fail) failure(s), $($script:Pass) passed."
    exit 1
}
Write-Host "OK star-prompt selftest: $($script:Pass) assertions passed."
exit 0
} finally {
    $env:LOCALAPPDATA = $realAppData
    Invoke-JqitHeavyRunLock -Action Release -Class (Get-JqitSuiteClass -Suite 'language') | Out-Null
    Remove-Item -LiteralPath $scratch -Recurse -Force -ErrorAction SilentlyContinue
}
