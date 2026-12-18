<#
  Selftest for make-prompt.ps1. Fail-closed: exit 1 on any failure. pwsh 7 only. ASCII only.

  Everything here is made up: a made-up register file, a made-up rule table, a made-up library entry and made-up release folders, all in temp folders.
  No library, no real store and no network is read. The last line is "N assertions, F failures".

  Run it from a worktree, to a file, never through a pipe:
    pwsh -NoProfile -File plugins/jqit-skills/skills/language/scripts/make-prompt.selftest.ps1 > <log> 2>&1
#>
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$skillRoot = Split-Path -Parent $here
$makePrompt = Join-Path $here 'make-prompt.ps1'
$realChecker = Join-Path $here 'check-language.ps1'

# the same light-lock guard the checker's selftest takes (C315): this suite never runs beside another heavy run
. (Join-Path $here '../../../scripts/selftest-guard.ps1')
$lock = Invoke-JqitHeavyRunLock -Action Acquire -Holder "language-make-prompt-selftest ($env:COMPUTERNAME/$PID)" -Class (Get-JqitSuiteClass -Suite 'language')
if (-not $lock.Acquired) { Write-Host "`n$($lock.Reason)"; exit 1 }

$script:Pass = 0
$script:Fail = 0
function Check {
    param([bool] $Condition, [string] $Name)
    if ($Condition) { $script:Pass++; Write-Host "OK   $Name" }
    else            { $script:Fail++; Write-Host "FAIL $Name" }
}

$root = Join-Path ([System.IO.Path]::GetTempPath()) ('t3672-make-prompt-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $root -Force | Out-Null
$utf8 = [System.Text.UTF8Encoding]::new($false)
function Put { param([string] $Path, [string] $Text) New-Item -ItemType Directory -Path (Split-Path -Parent $Path) -Force | Out-Null; [System.IO.File]::WriteAllText($Path, $Text, $utf8) }

try {
    Write-Host "`n--- the prompt generator exists (red first: on clean main there is no generator) ---"
    Check (Test-Path -LiteralPath $makePrompt -PathType Leaf) 'make-prompt.ps1 exists beside the checker'
    if (-not (Test-Path -LiteralPath $makePrompt -PathType Leaf)) { Write-Host "$($script:Pass + $script:Fail) assertions, $($script:Fail) failures"; exit 1 }
    . $makePrompt -AsLibrary

    # ---- the made-up register: three testable rules (three banned patterns), a sentence cap, a heading case ---------------------------------
    $refs = Join-Path $root 'refs'
    Put (Join-Path $refs 'fixture.md') @'
# The `fixture` register

Who reads it: nobody. This preamble never crosses (it names an owner ruling).

## Sentence mechanics

| Mechanic | Value |
|---|---|
| Sentence cap | **12 words** (C313) |

## The pattern verdicts

Keep the fixture short.

## Worked example

SECRET-FIXTURE-TEXT must never reach a prompt.
'@
    Put (Join-Path $refs 'layers/security.md') @'
# Security layer

Classification: Internal

**Threat model**:
A made-up term.
_Avoid_: danger list, unhackable

**Control**:
Another made-up term.
_Avoid_: protection measure
'@
    $fixtureChecker = Join-Path $root 'fixture-checker.ps1'
    $fixtureTable = @'
param([switch] $AsLibrary)
. '__REAL__' -AsLibrary
function Get-JqitLanguageRegister {
    param([string] $Name)
    if ($Name -ne 'fixture') { return $null }
    $r = @{ SentenceCap = 12; ParagraphCap = 3; MessageWordTarget = 0; MessageWordCap = 0; HeadingCase = 'sentence'; DashSeverity = 'fail'; SemicolonSeverity = 'off'; EmojiSeverity = 'warn'
            DoubleNegation = $true; ExecutiveShape = $false; Banned = @('\bfoo(bar|baz)?\b', '\bquux\b', '\bzig zag\b'__EXTRA__) }
    $r['Name'] = 'fixture'
    return $r
}
'@
    Put $fixtureChecker (($fixtureTable -replace '__REAL__', $realChecker) -replace '__EXTRA__', '')
    $sections = @{ fixture = @('Sentence mechanics', 'The pattern verdicts') }
    $fixtureStyles = @{ fixture = 'Fixture Style' }
    $fx = New-JqitLanguagePrompt -Persona 'fixture' -Layer 'security' -ReferencesRoot $refs -CheckerScript $fixtureChecker -Sections $sections -StyleNames $fixtureStyles

    Write-Host "`n--- Done When 1: a prompt carries every rule the checker enforces for its register ---"
    $fxText = [string]$fx.Text
    Check ($fxText -match '\bfoo\b' -and $fxText -match '\bfoobar\b' -and $fxText -match '\bfoobaz\b') 'Done When 1: the first made-up rule (foo, foobar, foobaz) is in the prompt, every form of it'
    Check ($fxText -match '\bquux\b') 'Done When 1: the second made-up rule (quux) is in the prompt'
    Check ($fxText -match '\bzig zag\b') 'Done When 1: the third made-up rule (zig zag) is in the prompt'
    Check ($fxText -match '12 words or fewer' -and $fxText -match '3 sentences or fewer' -and $fxText -match 'sentence case') 'Done When 1: the sentence cap, the paragraph cap and the heading case are in the prompt'
    Check ($fxText -match 'danger list' -and $fxText -match 'unhackable' -and $fxText -match 'protection measure') 'Done When 1: every avoid word of the layer is in the prompt'
    Check ($fxText -match 'Only the checker' -and $fxText -match '(?i)cannot prove') 'Done When 1: the honest label is in the prompt (the prompt asks, only the checker proves)'
    Write-Host ("  made-up prompt length: {0} characters, {1} words" -f $fx.Length, $fx.Words)
    $miss0 = @(Test-JqitPromptParity -Persona 'fixture' -Prompt $fxText -Layer 'security' -ReferencesRoot $refs -CheckerScript $fixtureChecker)
    Check ($miss0.Count -eq 0) "Done When 1: the parity test finds no rule missing from the generated prompt ($($miss0 -join '; '))"
    # a rule dropped from the prompt fails the row (negative control: the test can fail)
    $dropped = $fxText -replace '\bquux\b', 'XXXX'
    $miss1 = @(Test-JqitPromptParity -Persona 'fixture' -Prompt $dropped -Layer 'security' -ReferencesRoot $refs -CheckerScript $fixtureChecker)
    Check ($miss1.Count -eq 1 -and $miss1[0] -match 'quux') "Done When 1 (negative control): a prompt with the quux rule removed fails the parity test and names it ($($miss1 -join '; '))"
    # a rule added to the made-up checker table and missing from the prompt fails the row
    $table2 = ($fixtureTable -replace '__REAL__', $realChecker) -replace '__EXTRA__', ", '\bnewword\b'"
    $checker2 = Join-Path $root 'fixture-checker-2.ps1'
    Put $checker2 $table2
    $miss2 = @(Test-JqitPromptParity -Persona 'fixture' -Prompt $fxText -Layer 'security' -ReferencesRoot $refs -CheckerScript $checker2)
    Check ($miss2.Count -eq 1 -and $miss2[0] -match 'newword') "Done When 1: a rule added to the made-up checker table and missing from the old prompt fails the row ($($miss2 -join '; '))"
    $fx2 = New-JqitLanguagePrompt -Persona 'fixture' -Layer 'security' -ReferencesRoot $refs -CheckerScript $checker2 -Sections $sections -StyleNames $fixtureStyles
    Check ($fx2.Text -match '\bnewword\b') 'Done When 1: the generator picks the added rule up with no change to the generator'
    # a key of the table that the generator has no line for fails closed
    $checker3 = Join-Path $root 'fixture-checker-3.ps1'
    Put $checker3 (($fixtureTable -replace '__REAL__', $realChecker) -replace "Banned = ", "BrandNewKey = 7; Banned = " -replace '__EXTRA__', '')
    $miss3 = @(Test-JqitPromptParity -Persona 'fixture' -Prompt $fxText -Layer '' -ReferencesRoot $refs -CheckerScript $checker3)
    Check ($miss3.Count -ge 1 -and ($miss3 -join ' ') -match 'BrandNewKey') "Done When 1: a key of the checker table with no prompt line is reported by name ($($miss3 -join '; '))"
    $threw3 = $false; try { $null = New-JqitLanguagePrompt -Persona 'fixture' -Layer '' -ReferencesRoot $refs -CheckerScript $checker3 -Sections $sections -StyleNames $fixtureStyles } catch { $threw3 = $true }
    Check $threw3 'Done When 1: the generator refuses to print a prompt that fails its own parity test'

    # the layer changes no sentence rule: the text before the layer section is the same with and without it
    $fxNo = New-JqitLanguagePrompt -Persona 'fixture' -Layer '' -ReferencesRoot $refs -CheckerScript $fixtureChecker -Sections $sections -StyleNames $fixtureStyles
    $cut = $fxText.IndexOf("`n## Security Terms")
    Check ($cut -gt 0 -and $fxText.Substring(0, $cut) -ceq ([string]$fxNo.Text).TrimEnd("`n") + "`n" -and $fxNo.Text -notmatch 'unhackable') "Done When 1: the text of the register is the same with and without the layer, and the layer's words only come with it"

    # what stays out: the preamble, the worked example, the scrubbed tag
    Check ($fxText -notmatch 'SECRET-FIXTURE-TEXT' -and $fxText -notmatch 'owner ruling' -and $fxText -notmatch '\(C313\)') 'Done When 1: a section that is not listed never reaches the prompt, and a provenance tag in a listed section is removed'
    # an internal marker in a listed section refuses the prompt
    $refs2 = Join-Path $root 'refs2'
    Put (Join-Path $refs2 'fixture.md') "# x`n`n## Sentence mechanics`n`nAn owner ruling of the made-up day decided this.`n"
    Put (Join-Path $refs2 'layers/security.md') (Get-Content -Raw -LiteralPath (Join-Path $refs 'layers/security.md'))
    $thrown = ''; try { $null = New-JqitLanguagePrompt -Persona 'fixture' -Layer '' -ReferencesRoot $refs2 -CheckerScript $fixtureChecker -Sections @{ fixture = @('Sentence mechanics') } -StyleNames $fixtureStyles } catch { $thrown = $_.Exception.Message }
    Check ($thrown -match '(?i)internal' -and $thrown -match 'ruling') "Done When 1: an internal marker inside a listed section refuses the prompt and names the marker ($thrown)"

    Write-Host "`n--- the three public registers, from the real files ---"
    $real = @{}
    foreach ($p in 'enterprise', 'executive', 'concise') {
        foreach ($l in '', 'security') {
            $r = New-JqitLanguagePrompt -Persona $p -Layer $l
            $real["$p/$l"] = $r
            $miss = @(Test-JqitPromptParity -Persona $p -Prompt ([string]$r.Text) -Layer $l)
            Check ($miss.Count -eq 0) "the $p prompt$(if ($l) { ' with the ' + $l + ' layer' }) carries every rule the checker enforces for it ($($miss -join '; '))"
            Write-Host ("  length: {0}{1}: {2} characters, {3} words" -f $p, $(if ($l) { " + $l" } else { '' }), $r.Length, $r.Words)
        }
    }
    $e = $real['enterprise/'].Text; $c = $real['concise/'].Text; $x = $real['executive/'].Text
    Check ($e -match '25 words or fewer' -and $e -match '6 sentences or fewer' -and $e -match 'Title Case' -and $e -match '\bdelve\b' -and $e -match '\bdelving\b') 'the enterprise prompt names its own caps, its heading case and its banned phrases'
    Check ($c -match '30 words or fewer' -and $c -match '200 words' -and $c -match '\bhonestly\b' -and $c -match '(?i)semicolons are allowed') 'the concise prompt names its own caps, its whole-message cap, its hardest banned phrases and its allowed semicolons'
    Check ($x -match '20 words or fewer' -and $x -match 'Details:' -and $x -match '(?i)headline') 'the executive prompt names its sentence cap, its headline and its Details line'
    $sec = $real['enterprise/security'].Text
    Check ($sec -match 'unhackable' -and $sec -match 'pen test' -and $e -notmatch 'unhackable') 'the security layer is only in the prompt that asks for it'
    $cutE = $sec.IndexOf("`n## Security Terms")
    Check ($cutE -gt 0 -and $sec.Substring(0, $cutE) -ceq ([string]$e).TrimEnd("`n") + "`n") 'a register''s sentence rules are the same with and without the layer'
    # row C (architect decision of 2026-12-09, item 5): the layer's heading reads Security Terms, so a prompt never names a layer (red first on clean main)
    $headTerms = [regex]::IsMatch($sec, '(?m)^## Security Terms\s*$')
    $layerHeads = @([regex]::Matches($sec, '(?im)^#{1,6} .*\blayer\b') | ForEach-Object { $_.Value })
    Check ($headTerms -and $layerHeads.Count -eq 0) " Done When 6: the security prompt carries the heading 'Security Terms' and no heading that names a layer (layer headings: $($layerHeads.Count))"

    Write-Host "`n--- row A: each public prompt names its style, and the word register is in none of them ---"
    $styleWords = @{ enterprise = 'Enterprise Style'; executive = 'Executive Style'; concise = 'Concise Style' }
    foreach ($p in 'enterprise', 'executive', 'concise') {
        foreach ($l in '', 'security') {
            $promptText = [string]$real["$p/$l"].Text
            $tag = "$p$(if ($l) { ' + ' + $l } else { '' })"
            Check ($promptText.StartsWith("You are writing in $($styleWords[$p]), in Australian English.")) "the $tag prompt opens with its public style name, $($styleWords[$p])"
            Check ($promptText.Contains("$($styleWords[$p]) covers every reply and every document of the chat.")) "the $tag prompt says the style covers every reply and every document of the chat"
            Check ($promptText -notmatch '(?i)register') "the $tag prompt holds the word register nowhere"
        }
    }

    # row B (architect decision of 2026-12-09 item 4): the young, game and simple styles are public too, so each of the six styles builds a prompt. Red first: on clean main the generator
    # refuses these three as not public registers, so every row of this block fails there.
    Write-Host "`n--- Done When 1 and 9: each of the six styles builds a prompt that names its style and carries every rule the checker enforces ---"
    $sixStyles = [ordered]@{ enterprise = 'Enterprise Style'; executive = 'Executive Style'; concise = 'Concise Style'; young = 'Young Readers Style'; game = 'Game Style'; eli5 = 'Simple Style' }
    $eliToken = 'eli' + '5'
    foreach ($p in 'young', 'game', 'eli5') {
        foreach ($l in '', 'security') {
            $tag = "$($sixStyles[$p])$(if ($l) { ' with the security layer' })"
            $built = $null; $builtErr = ''
            try { $built = New-JqitLanguagePrompt -Persona $p -Layer $l } catch { $builtErr = $_.Exception.Message }
            if ($builtErr) { Write-Host "  witness: $p refusal line: $builtErr" }
            Check ($null -ne $built -and ([string]$built.Text).StartsWith("You are writing in $($sixStyles[$p]), in Australian English.")) " Done When 1: the $tag prompt is built and opens with its public style name"
            if ($null -ne $built) {
                Write-Host ("  witness: {0}" -f (([string]$built.Text -split "`n")[0]))
                $miss = @(Test-JqitPromptParity -Persona $p -Prompt ([string]$built.Text) -Layer $l)
                Check ($miss.Count -eq 0) " Done When 9: the $tag prompt carries every rule the checker enforces for it ($($miss -join '; '))"
                Check (([string]$built.Text) -notmatch '(?i)register' -and ([string]$built.Text) -notmatch "(?i)$eliToken") " Done When 6: the $tag prompt holds neither the word register nor the string $('ELI' + '5')"
                $real["$p/$l"] = $built
            }
        }
    }
    Check ($real.Keys.Count -eq 12) " Done When 9: all six styles built a prompt with and without the security layer ($($real.Keys.Count) of 12)"

    # Done When 3: a leak is refused by the generator and never printed. The two refused strings are built from parts, so this file carries neither.
    Write-Host "`n--- Done When 3: a product name, the string ELI5 and an inside branch marker are refused or dropped, and the refusal never prints the line ---"
    $leakProduct = 'project' + '-r'
    $leakRefs = Join-Path $root 'refs-leak'
    Put (Join-Path $leakRefs 'layers/security.md') (Get-Content -Raw -LiteralPath (Join-Path $refs 'layers/security.md'))
    foreach ($leak in @(@{ Name = 'a product name'; Text = "Used in $leakProduct only."; Want = 'product name' }, @{ Name = 'the string ELI5'; Text = "The $('ELI' + '5') style is for tired readers."; Want = 'not public' })) {
        Put (Join-Path $leakRefs 'fixture.md') "# x`n`n## Sentence mechanics`n`n$($leak.Text)`n"
        $thrownLeak = ''; try { $null = New-JqitLanguagePrompt -Persona 'fixture' -Layer '' -ReferencesRoot $leakRefs -CheckerScript $fixtureChecker -Sections @{ fixture = @('Sentence mechanics') } -StyleNames $fixtureStyles } catch { $thrownLeak = $_.Exception.Message }
        Write-Host "  witness: refusal line for $($leak.Name): $thrownLeak"
        Check ($thrownLeak -match '(?i)internal' -and $thrownLeak -match $leak.Want -and $thrownLeak -notmatch [regex]::Escape($leak.Text) -and $thrownLeak -notmatch '(?i)tired readers|used in') " Done When 3: a section carrying $($leak.Name) is refused, the marker is named and the line is not printed"
    }
    $insB = 'jqit-ins' + 'ide-begin'; $insE = 'jqit-ins' + 'ide-end'
    $insideWord = 'ZORKINSIDE'
    Put (Join-Path $leakRefs 'fixture.md') ("# x`n`n## Sentence mechanics`n`nA public line.`n`n<!-- $insB -->`n$insideWord is $leakProduct and an owner ruling of a made-up day.`n<!-- $insE -->`n`nAnother public line.`n")
    $insideBuilt = $null; $insideErr = ''; try { $insideBuilt = New-JqitLanguagePrompt -Persona 'fixture' -Layer '' -ReferencesRoot $leakRefs -CheckerScript $fixtureChecker -Sections @{ fixture = @('Sentence mechanics') } -StyleNames $fixtureStyles } catch { $insideErr = $_.Exception.Message }
    Check ($null -ne $insideBuilt -and ([string]$insideBuilt.Text) -match 'A public line\.' -and ([string]$insideBuilt.Text) -match 'Another public line\.' -and ([string]$insideBuilt.Text) -notmatch $insideWord -and ([string]$insideBuilt.Text) -notmatch $insB) " Done When 3: a line inside an inside branch is dropped from the prompt with its markers, and the lines around it stay ($insideErr)"
    Put (Join-Path $leakRefs 'fixture.md') ("# x`n`n## Sentence mechanics`n`nA public line.`n`n<!-- $insB -->`n$insideWord only.`n")
    $openErr = ''; try { $null = New-JqitLanguagePrompt -Persona 'fixture' -Layer '' -ReferencesRoot $leakRefs -CheckerScript $fixtureChecker -Sections @{ fixture = @('Sentence mechanics') } -StyleNames $fixtureStyles } catch { $openErr = $_.Exception.Message }
    Check ($openErr -match '(?i)internal' -and $openErr -match '(?i)inside' -and $openErr -notmatch $insideWord) ' Done When 3: an inside branch that never closes is refused, so its lines never reach a prompt'

    Write-Host "`n--- what stays inside: a register with no public section list and internal text never reach a prompt ---"
    foreach ($held in 'nosuch') {
        $out = (& pwsh -NoProfile -File $makePrompt -Persona $held 2>&1 | ForEach-Object { "$_" }) -join "`n"; $code = $LASTEXITCODE
        Check ($code -ne 0 -and $out -match '(?i)not a public register' -and $out -notmatch '(?i)sentence') "the $held register is refused as not a public register (exit $code)"
    }
    $internal = @('Owner ruling', '\bC\d{3}[a-z]?\b', '\bT-\d{3,}\b', '\bW:\\', ('jqit-inter' + 'nal'), ('(?i)fly' + 'wheel'), 'compiled-', '\be-[0-9a-f]{12}\b', '\b\d{4}-\d{2}-\d{2}#', ('(?i)\.rem' + 'ember'), '(?i)lens run', '(?i)\bunlock sitting\b')
    foreach ($k in $real.Keys) {
        $hits = @($internal | Where-Object { ([string]$real[$k].Text) -cmatch $_ })
        Check ($hits.Count -eq 0) "the $k prompt carries no internal marker ($($hits -join ' | '))"
    }

    Write-Host "`n--- Done When 2: a library entry on the machine reaches no prompt and no page ---"
    $libDir = Join-Path $root 'library'
    $entryId = 'e-' + '0123456789ab'
    $entryRule = 'zorkword never appears'
    Put (Join-Path $libDir "$entryId.md") "Rule: $entryRule`n  Example: made up`n  Measured: made up`n"
    $compiled = Join-Path $libDir 'rules-compiled.json'
    Put $compiled (@{ testable = @(@{ id = $entryId; register = 'all'; phrase = 'zorkword' }) } | ConvertTo-Json -Depth 5)
    $params = @((Get-Command $makePrompt).ScriptBlock.Ast.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })
    Check ($params.Count -ge 3 -and @($params | Where-Object { $_ -ne 'AsLibrary' -and $_ -match '(?i)librar|compiled|entry|entries|learn|rules?$' }).Count -eq 0) "Done When 2: the generator takes no library argument at all (parameters: $($params -join ', '))"
    $prevCompiled = $env:JQIT_RULES_COMPILED; $env:JQIT_RULES_COMPILED = $compiled
    Push-Location $libDir
    try {
        $outFile = Join-Path $root 'lib-prompt.txt'
        $null = & pwsh -NoProfile -File $makePrompt -Persona enterprise -Layer security -OutFile $outFile 2>&1
        $promptText = [System.IO.File]::ReadAllText($outFile)
    } finally { Pop-Location; if ($null -eq $prevCompiled) { Remove-Item Env:JQIT_RULES_COMPILED -ErrorAction SilentlyContinue } else { $env:JQIT_RULES_COMPILED = $prevCompiled } }
    $idFound = $promptText.Contains($entryId); $ruleFound = $promptText.Contains('zorkword')
    Write-Host ("  searched the generated prompt ({0} characters) for the entry id '{1}': {2}; for its rule word 'zorkword': {3}" -f $promptText.Length, $entryId, $(if ($idFound) { 'FOUND' } else { 'not found' }), $(if ($ruleFound) { 'FOUND' } else { 'not found' }))
    Check ((-not $idFound) -and (-not $ruleFound) -and $promptText.Length -gt 1000) 'Done When 2: with a made-up library entry and a made-up compiled set on the machine (the setting pointed at it, the folder current), the prompt holds neither its id nor its rule'
    Check ($promptText -ceq [string]$real['enterprise/security'].Text) 'Done When 2: the prompt with the library on the machine is byte for byte the prompt without it'

    # the promotion's library-entry refusal: a made-up release folder
    $promoLib = Join-Path $here '../../../../../scripts/promotion/promote-lib.ps1'
    $markers = Join-Path $here '../../../../../scripts/promotion/wiring-markers.json'
    Check ((Test-Path -LiteralPath $promoLib) -and (Test-Path -LiteralPath $markers)) 'Done When 2: the promotion library and its list of wiring markers are beside this skill'
    if ((Test-Path -LiteralPath $promoLib) -and (Test-Path -LiteralPath $markers)) {
        . (Resolve-Path -LiteralPath $promoLib).ProviderPath
        $list = Read-PromotionWiringMarkers -Path (Resolve-Path -LiteralPath $markers).ProviderPath
        $relOk = Join-Path $root 'release-ok'
        foreach ($k in $real.Keys) { Put (Join-Path $relOk (($k -replace '/', '-') + '.txt')) ([string]$real[$k].Text) }
        $okRead = $null; $okErr = ''; try { $okRead = Test-PromotionWiringMarkers -Staging $relOk -Markers $list } catch { $okErr = $_.Exception.Message }
        Check ($null -ne $okRead -and $okRead.Files -eq $real.Count) "Done When 2: the release's wiring-marker read passes all $($real.Count) generated prompts ($okErr)"
        $relBad = Join-Path $root 'release-bad'
        Put (Join-Path $relBad 'prompt.txt') ([string]$real['enterprise/'].Text + "`n- $entryId`n")
        $badErr = ''; try { $null = Test-PromotionWiringMarkers -Staging $relBad -Markers $list } catch { $badErr = $_.Exception.Message }
        Check ($badErr -match "library-entry-id" -and $badErr -match 'prompt\.txt') "Done When 2: a prompt that did carry the entry id is refused by the release by name ($badErr)"
        $relBad2 = Join-Path $root 'release-bad2'
        Put (Join-Path $relBad2 'prompt.txt') ([string]$real['enterprise/'].Text + "`nRule: $entryRule`n  Example: made up`n")
        $badErr2 = ''; try { $null = Test-PromotionWiringMarkers -Staging $relBad2 -Markers $list } catch { $badErr2 = $_.Exception.Message }
        Check ($badErr2 -match 'library-rule-line') "Done When 2: a prompt that carried a rule line copied from the library is refused by name ($badErr2)"
        # the files this row adds to the public copy, and the SKILL.md after the release's disconnect step, carry no wiring marker (no library id, no compiled id, no library file)
        $stage = Join-Path $root 'release-skill'
        $pageDir = Join-Path $skillRoot 'page'
        $adds = @('scripts/make-prompt.ps1', 'scripts/make-prompt.selftest.ps1', 'references/own-library.md', 'references/layers/security.md', 'SKILL.md', 'page/build-page.mjs', 'page/page.selftest.mjs', 'page/language-prompts.html')
        foreach ($f in $adds) { if (Test-Path -LiteralPath (Join-Path $skillRoot $f)) { Put (Join-Path $stage $f) ([System.IO.File]::ReadAllText((Join-Path $skillRoot $f))) } }
        $disc = Invoke-PromotionDisconnect -Staging $stage
        $stageErr = ''; $stageRead = $null; try { $stageRead = Test-PromotionWiringMarkers -Staging $stage -Markers $list } catch { $stageErr = $_.Exception.Message }
        Check ($null -ne $stageRead -and $stageRead.Files -eq $adds.Count -and $disc.Branches -ge 1) "Done When 5: the public additions and the SKILL.md (after the disconnect step dropped $($disc.Branches) inside branch(es)) carry no wiring marker ($stageErr)"
        Check (-not (Test-Path -LiteralPath (Join-Path $stage ('references/take-' + 'step.md'))) -and -not (Get-ChildItem -LiteralPath $stage -Recurse -File | Where-Object { $_.Name -match '^(e-[0-9a-f]{12}|rules-compiled|library)\.' })) 'Done When 5: no library file and no compiled rule set is among the files read'
    }

    Write-Host "`n--- Done When 3: the empty place reads nothing by default ---"
    # a copy of the skill's scripts and references in three made-up skill roots: no own-library place, an empty one, and one holding a made-up library file
    $cases = @{}
    foreach ($case in 'absent', 'empty', 'filled') {
        $sr = Join-Path $root "skill-$case"
        New-Item -ItemType Directory -Path (Join-Path $sr 'scripts') -Force | Out-Null
        Copy-Item -LiteralPath $realChecker, $makePrompt, (Join-Path $here 'spell-check.mjs') -Destination (Join-Path $sr 'scripts')
        Copy-Item -LiteralPath (Join-Path $skillRoot 'references') -Destination $sr -Recurse
        if (Test-Path -LiteralPath (Join-Path $skillRoot 'assets')) { Copy-Item -LiteralPath (Join-Path $skillRoot 'assets') -Destination $sr -Recurse }
        if ($case -ne 'absent') { New-Item -ItemType Directory -Path (Join-Path $sr 'own-library') -Force | Out-Null }
        if ($case -eq 'filled') { Put (Join-Path $sr 'own-library/library.md') "**Zorkword**:`nA made-up term.`n_Avoid_: zorkword`n" }
        $cases[$case] = $sr
    }
    $sample = Join-Path $root 'sample.md'
    Put $sample "# A Made-Up Page`n`nThe page says zorkword once.`n"
    $oneLine = $null
    $checkOut = @{}; $promptOut = @{}; $promptHost = @{}
    foreach ($case in 'absent', 'empty', 'filled') {
        $sr = $cases[$case]
        $co = (& pwsh -NoProfile -File (Join-Path $sr 'scripts/check-language.ps1') -Persona enterprise -Path $sample 2>&1 | ForEach-Object { "$_" }) -join "`n"
        $checkOut[$case] = $co -replace [regex]::Escape($sample), '<sample>'
        $pf = Join-Path $root "p-$case.txt"
        $ph = (& pwsh -NoProfile -File (Join-Path $sr 'scripts/make-prompt.ps1') -Persona enterprise -OutFile $pf 2>&1 | ForEach-Object { "$_" }) -join "`n"
        $promptHost[$case] = $ph; $promptOut[$case] = [System.IO.File]::ReadAllText($pf)
    }
    $lineRx = '(?m)^No library is in use: this utility ships none and reads none by default \(references/own-library\.md\)\.$'
    foreach ($case in 'absent', 'empty', 'filled') {
        Check ($checkOut[$case] -match $lineRx) "Done When 3: the checker says in one plain line that no library is in use, own-library place $case"
        Check ($promptHost[$case] -match $lineRx) "Done When 3: the generator says the same line, own-library place $case"
    }
    $m = [regex]::Match($checkOut['absent'], $lineRx); if ($m.Success) { Write-Host "  the one line: $($m.Value)" }
    Check ($checkOut['absent'] -ceq $checkOut['empty'] -and $checkOut['absent'] -ceq $checkOut['filled']) 'Done When 3: the checker behaves the same with the place absent, empty and holding a library file (the whole output is identical)'
    Check ($promptOut['absent'] -ceq $promptOut['empty'] -and $promptOut['absent'] -ceq $promptOut['filled'] -and $promptHost['absent'] -ceq $promptHost['filled']) 'Done When 3: the generator behaves the same with the place absent, empty and holding a library file (the prompt and the output are identical)'
    Check ($checkOut['filled'] -notmatch '(?i)glossary' -and $promptOut['filled'] -notmatch 'zorkword') 'Done When 3: a library file a user adds there is not read: the made-up rule finds nothing and reaches no prompt'
    Check ((Get-JqitOwnLibraryLine) -ceq 'No library is in use: this utility ships none and reads none by default (references/own-library.md).') 'Done When 3: the one line is one function of the checker, shared by the checker and the generator'
    Check (-not (Test-Path -LiteralPath (Join-Path $skillRoot 'own-library'))) 'Done When 3: the utility ships no library file and no library folder of its own'
    Check (Test-Path -LiteralPath (Join-Path $skillRoot 'references/own-library.md') -PathType Leaf) 'Done When 3: the documented place is written down in references/own-library.md'
    $doc = if (Test-Path -LiteralPath (Join-Path $skillRoot 'references/own-library.md')) { [System.IO.File]::ReadAllText((Join-Path $skillRoot 'references/own-library.md')) } else { '' }
    Check ($doc -match '(?i)ships with no library' -and $doc -match '(?i)reads none' -and $doc -match 'own-library') 'Done When 3: the document says in plain words that the utility ships with no library and reads none by default, and names the place'

    Write-Host "`n--- the -Prompt switch of the checker prints the same prompt ---"
    $viaSwitch = (& pwsh -NoProfile -File $realChecker -Persona enterprise -Layer security -Prompt 2>$null | ForEach-Object { "$_" }) -join "`n"; $code = $LASTEXITCODE
    Check ($code -eq 0 -and $viaSwitch.TrimEnd("`n") -ceq ([string]$real['enterprise/security'].Text).TrimEnd("`n")) "check-language.ps1 -Prompt prints the generator's prompt for the register and layer (exit $code)"
    $held2 = (& pwsh -NoProfile -File $realChecker -Persona nosuch -Prompt 2>&1 | ForEach-Object { "$_" }) -join "`n"; $code2 = $LASTEXITCODE
    Check ($code2 -ne 0 -and $held2 -match '(?i)not a public register') "check-language.ps1 -Persona nosuch -Prompt is refused as not a public register (exit $code2)"
    $viaGame = (& pwsh -NoProfile -File $realChecker -Persona game -Prompt 2>$null | ForEach-Object { "$_" }) -join "`n"; $codeGame = $LASTEXITCODE
    Check ($codeGame -eq 0 -and $viaGame.TrimEnd("`n") -ceq ([string]$real['game/'].Text).TrimEnd("`n")) " check-language.ps1 -Persona game -Prompt prints the generator's Game Style prompt (exit $codeGame)"
    $none = (& pwsh -NoProfile -File $realChecker -Prompt 2>&1 | ForEach-Object { "$_" }) -join "`n"; $code3 = $LASTEXITCODE
    Check ($code3 -ne 0 -and $none -match '(?i)persona') "check-language.ps1 -Prompt with no -Persona is refused, never guessed (exit $code3)"
}
finally {
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
    Invoke-JqitHeavyRunLock -Action Release -Class (Get-JqitSuiteClass -Suite 'language') | Out-Null
}

Write-Host ("{0} assertions, {1} failures" -f ($script:Pass + $script:Fail), $script:Fail)
if ($script:Fail -gt 0) { exit 1 }
exit 0
