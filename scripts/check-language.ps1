<#
.SYNOPSIS
  jqit:language — the deterministic register checker. Fail-closed. Runs on Windows PowerShell 5.1
  and pwsh 7.

  ONE optional dependency, added by C128: the en-AU rule calls scripts/spell-check.mjs, which needs
  Node and the skill's node_modules (`npm ci` in the skill folder). Everything else still runs with
  none. When the engine cannot start, the check WARNS and falls back to the old American-spelling
  regex list rather than passing quietly - see Invoke-JqitSpellCheck.

.DESCRIPTION
  Enforces exactly the fourteen gated rule classes in references/deterministic-subset.md, for one
  persona. Everything judged (passive voice, reading level, noun clusters, tone) is deliberately
  absent — see that file for why each exclusion is deliberate rather than unfinished.

  The `executive` persona (C153) adds four structural rules of its own — [headline], [details-line],
  [bullet-length], [narrative] — on top of that shared fourteen, because an overview document's own
  SHAPE is gated, not only its sentences. See Test-JqitExecutiveShape.

  Two modes:
    Working-tree  -Path <files>              scan whole files
    CI / diff     -Path <files> -Base <ref>  scan added lines; executive headline and Details use the whole file

  The persona is NEVER guessed. An unknown or absent -Persona is a hard failure, because applying
  the wrong register is the defect this whole skill exists to prevent.

.EXAMPLE
  pwsh -File check-language.ps1 -Persona enterprise -Path docs/deliverable.md -ListText

.EXAMPLE
  pwsh -File check-language.ps1 -Persona game -Path 'index.html','src/ui.js' -Base origin/main -ListText

.EXAMPLE
  pwsh -File check-language.ps1 -Persona executive -Path DASHBOARD.md -ListText

.EXAMPLE
  pwsh -File check-language.ps1 -Persona enterprise -Layer security -Path docs/page.md -ListText
  ( the security layer, references/layers/security.md, loaded on top of the register. It adds words to refuse and changes no sentence rule.)

.EXAMPLE
  pwsh -File check-language.ps1 -Persona enterprise -Layer security -Prompt
  ( prints the copy-the-prompt text of a public register through make-prompt.ps1 and checks no file. Only enterprise, executive and concise have a prompt.)

.EXAMPLE
  pwsh -File check-language.ps1 -Persona executive -MorningBrief -Path morning-brief.md -ListText
  (the morning brief in the shape of governance's versioned template: four sections, the five-bone table,
  the six-column ladder and the rest - see references/executive.md, "The morning brief")

.EXAMPLE
  pwsh -File check-language.ps1 -Persona executive -MorningBrief -Prep morning-brief-prep.md -Governance <governance clone> -Path morning-brief.md -ListText
  (the same, every non-green row of the prep file must be named in its ladder column, and the brief's first
  line must name the template version that governance origin/main holds, read with git show)

.NOTES
  Exit 0 = clean (warnings may still be printed). Exit 1 = at least one FAIL, or a usage error.
  Dot-source with -AsLibrary to get the functions without running (the selftest does this).
#>
[CmdletBinding()]
param(
    [string]   $Persona,
    [string]   $Layer,
    [string[]] $Path,
    [string]   $Base,
    [string]   $Glossary,
    [string]   $Prep,
    [string]   $Governance,
    [string]   $MeasuredBones,
    [switch]   $WarnOnly,
    [switch]   $MorningBrief,
    [switch]   $RequireReadout,
    [switch]   $ListText,
    [switch]   $Prompt,
    [switch]   $AsLibrary
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------------------------
# The register table. One entry per persona. These values come from the verdict table; a
# change here is a change to a shipped register and belongs in a PR that says so.
# ---------------------------------------------------------------------------------------------
function Get-JqitLanguageRegister {
    param([string] $Name)

    $registers = @{
        enterprise = @{
            SentenceCap      = 25
            ParagraphCap     = 6
            MessageWordTarget= 0
            MessageWordCap   = 0
            HeadingCase      = 'title'
            DashSeverity     = 'fail'
            SemicolonSeverity= 'fail'
            EmojiSeverity    = 'fail'
            DoubleNegation   = $false
            ExecutiveShape   = $false
            Banned           = @(
                '\bdelv(e|es|ing)\b', '\btapestr(y|ies)\b', '\bunwavering\b', '\bunparalleled\b',
                '\bmeticulous(ly)?\b', '\bseamless(ly)?\b', '\bboasts?\b', '\bnestled\b',
                '\bgame-?changer\b', '\bcutting-edge\b', '\bever-evolving\b',
                '\bfast-paced (world|digital)\b', "\bin today's\b", '\ba testament to\b',
                '\bplays? a (vital|pivotal|crucial) role\b', '\brich cultural (heritage|tapestry)\b',
                '\bin the heart of\b', "\bit'?s (important to note|worth noting)\b",
                '\bit is (important to note|worth noting)\b', '\bin conclusion\b',
                "\blet'?s dive\b", '\bunlock (the|your)\b', '\bunleash\b', '\belevate your\b',
                '\bempowers? you to\b', '\bharness (the|its) power\b', '\brevolutionis\w*\b',
                '\brevolutioniz\w*\b', '\bin the realm of\b',
                '\bnavigat(e|ing) the complexit(y|ies)\b', '\btreasure trove\b',
                "\bwhether you'?re a\b", '\blook no further\b', '\bseamless integration\b',
                '\bmore than just a\b', '\bexperts (believe|argue|say)\b',
                '\bindustry reports? (suggest|show)\b', '\bobservers have cited\b',
                '\bat this point in time\b', '\bdue to the fact that\b', '\bin order to\b'
            )
        }
        game = @{
            SentenceCap      = 25
            ParagraphCap     = 4
            MessageWordTarget= 0
            MessageWordCap   = 0
            HeadingCase      = 'sentence'
            DashSeverity     = 'warn'
            SemicolonSeverity= 'warn'
            EmojiSeverity    = 'warn'
            DoubleNegation   = $false
            ExecutiveShape   = $false
            Banned           = @(
                # The documented player-rejection list. Every entry is a recorded failure, not taste.
                '\ba sense of pride and accomplishment\b',
                '\bnever fun for (anybody|anyone)\b',
                "\bwe'?re listening to the feedback\b",
                '\blistening to the feedback of (players|the community)\b',
                '\badding more value\b', '\breinforce the value\b',
                '\bsunsett?ing\b', '\bgames as a service\b',
                '\bwe (understand|know) (that )?(price|change)\w* (increase|rise)?s? (are|is) never\b',
                # The generic tells that survive into this register.
                '\bdelv(e|es|ing)\b', '\btapestr(y|ies)\b', '\bunwavering\b', '\bunparalleled\b',
                '\bmeticulous(ly)?\b', '\bseamless(ly)?\b', '\bboasts?\b', '\bnestled\b',
                '\bgame-?changer\b', '\bcutting-edge\b', '\bever-evolving\b',
                '\ba testament to\b', '\bin conclusion\b', "\blet'?s dive\b",
                '\blook no further\b', "\bwhether you'?re a\b", '\bmore than just a\b',
                '\bhonestly\?', "\bhere'?s the thing\b", "\blet'?s be honest\b",
                '\bat this point in time\b', '\bdue to the fact that\b'
                # NOTE: 'unlock (the|your)' is deliberately ABSENT here. It is a literal game
                # mechanic ("Unlock the floating island") and the old humanizer-gate fired on it.
                # That false positive is the shape this register exists to stop.
            )
        }
        young = @{
            SentenceCap      = 12
            ParagraphCap     = 3
            MessageWordTarget= 0
            MessageWordCap   = 0
            HeadingCase      = 'sentence'
            DashSeverity     = 'fail'
            SemicolonSeverity= 'fail'
            EmojiSeverity    = 'warn'
            DoubleNegation   = $true
            ExecutiveShape   = $false
            Banned           = @(
                '\bdelv(e|es|ing)\b', '\btapestr(y|ies)\b', '\bunwavering\b', '\bunparalleled\b',
                '\bmeticulous(ly)?\b', '\bseamless(ly)?\b', '\bboasts?\b', '\bnestled\b',
                '\bcutting-edge\b', '\bever-evolving\b', '\ba testament to\b',
                '\bin conclusion\b', "\blet'?s dive\b", '\blook no further\b',
                '\bmore than just a\b', '\bat this point in time\b', '\bdue to the fact that\b',
                '\bin order to\b', '\bin the event that\b', '\bhas the ability to\b',
                '\butilis(e|es|ing|ation)\b', '\bcommence(s|d)?\b', '\bpersonalised suggestions\b',
                '\brecommendation engine\b'
            )
        }
        # C122. Who reads it: a colleague, partner or client in a chat channel (Teams, Slack, SMS, a
        # short email reply, a GitHub comment) - someone who reads it once on a phone. Semicolons and
        # parentheses are the owner's own ruling (they keep a packed sentence to ONE sentence, and the
        # canonical fixture uses both) - so, uniquely among the four registers, SemicolonSeverity is
        # 'off' rather than fail/warn: Test-JqitPunctuation below skips the semicolon check entirely
        # when it sees that value. MessageWordCap is a NEW rule class no other persona gates (a whole-
        # message cap, not a per-sentence or per-paragraph one) - see Test-JqitMessageLength.
        concise = @{
            SentenceCap      = 30
            ParagraphCap     = 4
            MessageWordTarget= 120
            MessageWordCap   = 200
            HeadingCase      = 'sentence'
            DashSeverity     = 'fail'
            SemicolonSeverity= 'off'
            EmojiSeverity    = 'fail'
            DoubleNegation   = $false
            ExecutiveShape   = $false
            Banned           = @(
                '\bdelv(e|es|ing)\b', '\btapestr(y|ies)\b', '\bunwavering\b', '\bunparalleled\b',
                '\bmeticulous(ly)?\b', '\bseamless(ly)?\b', '\bboasts?\b', '\bnestled\b',
                '\bgame-?changer\b', '\bcutting-edge\b', '\bever-evolving\b',
                '\bfast-paced (world|digital)\b', "\bin today's\b", '\ba testament to\b',
                '\bplays? a (vital|pivotal|crucial) role\b', '\brich cultural (heritage|tapestry)\b',
                '\bin the heart of\b', "\bit'?s (important to note|worth noting)\b",
                '\bit is (important to note|worth noting)\b', '\bin conclusion\b',
                "\blet'?s dive\b", '\bunlock (the|your)\b', '\bunleash\b', '\belevate your\b',
                '\bempowers? you to\b', '\bharness (the|its) power\b', '\brevolutionis\w*\b',
                '\brevolutioniz\w*\b', '\bin the realm of\b',
                '\bnavigat(e|ing) the complexit(y|ies)\b', '\btreasure trove\b',
                "\bwhether you'?re a\b", '\blook no further\b', '\bseamless integration\b',
                '\bmore than just a\b', '\bexperts (believe|argue|say)\b',
                '\bindustry reports? (suggest|show)\b', '\bobservers have cited\b',
                '\bat this point in time\b', '\bdue to the fact that\b', '\bin order to\b',
                # Banned HARDEST (owner brief): these pad a chat message worse than any deliverable.
                '\bhonestly\b', '\bto be honest\b', "\bI'?ll be honest\b", "\blet'?s be (honest|real)\b",
                '\bmoving on to\b', '\bturning to\b', '\bwith that (said|being said)\b',
                '\bhope this helps\b', '\blooking forward to (hearing|your)\b',
                "\bplease (do not|don'?t) hesitate\b", '\bthanks again\b',
                '\bany questions,? (please|feel free)\b'
            )
        }
        # C150/C153. Who reads it: the owner reading an overview document (dashboard, morning brief,
        # readycheck summary), and a client board/audit-and-risk committee (a client's board
        # pack) - owner ruling 2026-09-05 17:5x, verbatim: "language -executive use same as executive
        # outputstyle." ONE body, no variants. ParagraphCap=2 governs prose OUTSIDE a bullet or table
        # - bullets are excluded from that count in Invoke-JqitLanguageScan (ExecutiveShape below),
        # because the mandated body IS bullets and small tables, never a prose paragraph. The headline
        # (line 1, bold, one sentence, 30-word cap) and the Details: marker are structural rules with
        # no per-line analogue elsewhere in this file - see Test-JqitExecutiveShape.
        executive = @{
            SentenceCap      = 20
            ParagraphCap     = 2
            MessageWordTarget= 0
            MessageWordCap   = 0
            HeadingCase      = 'title'
            DashSeverity     = 'fail'
            SemicolonSeverity= 'fail'
            EmojiSeverity    = 'fail'
            DoubleNegation   = $false
            ExecutiveShape   = $true
            HeadlineWordCap  = 30
            BulletCharCap    = 240
            Banned           = @(
                '\bdelv(e|es|ing)\b', '\btapestr(y|ies)\b', '\bunwavering\b', '\bunparalleled\b',
                '\bmeticulous(ly)?\b', '\bseamless(ly)?\b', '\bboasts?\b', '\bnestled\b',
                '\bgame-?changer\b', '\bcutting-edge\b', '\bever-evolving\b',
                '\bfast-paced (world|digital)\b', "\bin today's\b", '\ba testament to\b',
                '\bplays? a (vital|pivotal|crucial) role\b', '\brich cultural (heritage|tapestry)\b',
                '\bin the heart of\b', "\bit'?s (important to note|worth noting)\b",
                '\bit is (important to note|worth noting)\b', '\bin conclusion\b',
                "\blet'?s dive\b", '\bunlock (the|your)\b', '\bunleash\b', '\belevate your\b',
                '\bempowers? you to\b', '\bharness (the|its) power\b', '\brevolutionis\w*\b',
                '\brevolutioniz\w*\b', '\bin the realm of\b',
                '\bnavigat(e|ing) the complexit(y|ies)\b', '\btreasure trove\b',
                "\bwhether you'?re a\b", '\blook no further\b', '\bseamless integration\b',
                '\bmore than just a\b', '\bexperts (believe|argue|say)\b',
                '\bindustry reports? (suggest|show)\b', '\bobservers have cited\b',
                '\bat this point in time\b', '\bdue to the fact that\b', '\bin order to\b'
            )
        }
        # Decisions of 2026-11-22. Who reads it: the owner, in chat and in the documents we write
        # for ourselves, never a client deliverable (Invoke-JqitLanguageCheck refuses it on a client file). The rules
        # are the owner's own text (evals/fixtures/eli5-owner-text.md): "small words, short sentences, short
        # paragraphs, one instruction or idea per sentence". The numbers here are the checkable half of that text:
        # 20 words is ASD-STE100's own ceiling for a procedure sentence, and 4 sentences is a short paragraph.
        # There is NO whole-message cap, on purpose: "only return what is actually necessary" never cuts an error
        # report, failing test output, a security warning or a confirmation, so a length gate would fight the register.
        # A semicolon joins two ideas in one sentence, so it fails here. Active voice and word choice are judgement
        # rows, like every register's passive-voice check.
        eli5 = @{
            SentenceCap      = 20
            ParagraphCap     = 4
            MessageWordTarget= 0
            MessageWordCap   = 0
            HeadingCase      = 'sentence'
            DashSeverity     = 'fail'
            SemicolonSeverity= 'fail'
            EmojiSeverity    = 'fail'
            DoubleNegation   = $false
            ExecutiveShape   = $false
            Banned           = @(
                '\bdelv(e|es|ing)\b', '\btapestr(y|ies)\b', '\bunwavering\b', '\bunparalleled\b',
                '\bmeticulous(ly)?\b', '\bseamless(ly)?\b', '\bboasts?\b', '\bnestled\b',
                '\bgame-?changer\b', '\bcutting-edge\b', '\bever-evolving\b',
                '\bfast-paced (world|digital)\b', "\bin today's\b", '\ba testament to\b',
                '\bplays? a (vital|pivotal|crucial) role\b', '\brich cultural (heritage|tapestry)\b',
                '\bin the heart of\b', "\bit'?s (important to note|worth noting)\b",
                '\bit is (important to note|worth noting)\b', '\bin conclusion\b',
                "\blet'?s dive\b", '\bunlock (the|your)\b', '\bunleash\b', '\belevate your\b',
                '\bempowers? you to\b', '\bharness (the|its) power\b', '\brevolutionis\w*\b',
                '\brevolutioniz\w*\b', '\bin the realm of\b',
                '\bnavigat(e|ing) the complexit(y|ies)\b', '\btreasure trove\b',
                "\bwhether you'?re a\b", '\blook no further\b', '\bseamless integration\b',
                '\bmore than just a\b', '\bexperts (believe|argue|say)\b',
                '\bindustry reports? (suggest|show)\b', '\bobservers have cited\b',
                '\bat this point in time\b', '\bdue to the fact that\b', '\bin order to\b'
            )
        }
    }

    if ([string]::IsNullOrWhiteSpace($Name)) { return $null }
    $key = $Name.Trim().ToLowerInvariant()
    # (architect decision of 2026-12-10): 'simple' is the public name of the eli5 register (ruling of 2026-12-10); it resolves to eli5, so every eli5 rule applies
    $alias = @{ simple = 'eli5' }
    if ($alias.ContainsKey($key)) { $key = $alias[$key] }
    if (-not $registers.ContainsKey($key)) { return $null }

    $r = $registers[$key].Clone()
    $r['Name'] = $key
    return $r
}

function Get-JqitLanguagePersonaNames { @('enterprise', 'game', 'young', 'concise', 'executive', 'eli5') }

# the one plain line both the checker and the prompt generator say. The utility ships no library and reads none by default; the place where a user would keep their own is documented in
# references/own-library.md and nothing in this release reads it, so the line is the same whether that place is absent, empty or holds a file.
function Get-JqitOwnLibraryLine { 'No library is in use: this utility ships none and reads none by default (references/own-library.md).' }

# the layers. A layer is a file under references/layers/ that adds glossary words on top of a register (it changes no sentence rule). The allow-list is the only
# source of a layer's file name: the path is built from the allow-list's own entry, never from the typed text, so no typed value can reach another file.
function Get-JqitLanguageLayerNames { @('security') }

function Resolve-JqitLanguageLayer {
    <# Returns @{ Ok; Name; Reason; Avoid } for a -Layer value. An empty value is no layer (Ok, no words). Anything not on the allow-list, exactly (case and all), is refused before any file is read. #>
    param([string] $Value)
    if ([string]::IsNullOrEmpty($Value)) { return @{ Ok = $true; Name = ''; Reason = ''; Avoid = @() } }
    $name = $null
    foreach ($n in (Get-JqitLanguageLayerNames)) { if ($Value -ceq $n) { $name = $n; break } }
    if ($null -eq $name) {
        # the typed value is echoed as plain printable text only, cut short, so it cannot start a workflow command on a new line
        $shown = ($Value -replace '[^\x20-\x7E]', '?')
        if ($shown.Length -gt 40) { $shown = $shown.Substring(0, 40) + '...' }
        return @{ Ok = $false; Name = ''; Avoid = @(); Reason = ("check-language: unknown layer '{0}'. Pass one of: {1}" -f $shown, ((Get-JqitLanguageLayerNames) -join ' | ')) }
    }
    $rel = "references/layers/$name.md"
    $file = Join-Path (Split-Path -Parent $PSScriptRoot) $rel
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
        return @{ Ok = $false; Name = $name; Avoid = @(); Reason = "check-language: the layer file $rel is missing (not found beside the checker). A layer that cannot be read is refused, never skipped: a run that asked for it must not pass without it." }
    }
    $layerText = Get-Content -LiteralPath $file -Raw -Encoding UTF8
    $avoid = @(Get-JqitGlossaryAvoidList -Text $layerText)
    if ($avoid.Count -eq 0) {
        return @{ Ok = $false; Name = $name; Avoid = @(); Reason = "check-language: the layer file $rel holds no term with an _Avoid_ line, so it would check nothing. Refusing a layer that reads as empty." }
    }
    # the evidence words are checked with the markers the same file lists for them; a word the file lists no markers for is not checked
    $evidence = @(Get-JqitGlossaryEvidenceList -Text $layerText)
    return @{ Ok = $true; Name = $name; Reason = ''; Avoid = $avoid; Acronyms = @(Get-JqitGlossaryAcronyms -Text $layerText); Evidence = $evidence }
}

# ---------------------------------------------------------------------------------------------
# Prose extraction. The rule governs the words WE write, not the tokens a platform reserves, so
# code and metadata are removed before any rule runs.
# ---------------------------------------------------------------------------------------------
function Remove-JqitNonProse {
    param([string] $Text)
    if ($null -eq $Text) { return '' }

    $t = $Text
    # YAML frontmatter at the very top.
    $t = [regex]::Replace($t, '(?s)\A---\r?\n.*?\r?\n---\r?\n', '')
    # Fenced code blocks.
    $t = [regex]::Replace($t, '(?s)```.*?```', ' ')
    $t = [regex]::Replace($t, '(?s)~~~.*?~~~', ' ')
    # Inline code spans.
    $t = [regex]::Replace($t, '`[^`]*`', ' ')
    # Markdown link/image TARGETS, keeping the visible label.
    $t = [regex]::Replace($t, '!?\[([^\]]*)\]\([^)]*\)', '$1')
    # Bare URLs.
    $t = [regex]::Replace($t, 'https?://\S+', ' ')
    # HTML tags with their attributes.
    $t = [regex]::Replace($t, '<[^>]+>', ' ')
    return $t
}

function Test-JqitLineIsProse {
    param([string] $Line)
    if ($null -eq $Line) { return $false }
    $s = $Line.Trim()
    if ($s -eq '') { return $false }
    if ($s -match '^\|') { return $false }            # a table row is data
    if ($s -match '^\s*(-{3,}|={3,})\s*$') { return $false }
    return $true
}

function Get-JqitLanguageOkCarryLines {
    <#
    .SYNOPSIS
    C292: a `<!-- language-ok -->` marker's own exemption, precomputed once per $Records array so
    every scan site (Invoke-JqitLanguageScan and both Test-JqitExecutiveShape loops) reads the SAME
    answer and cannot drift against each other.

    .DESCRIPTION
    Two shapes, deliberately different:
      - STANDALONE: the marker sits alone on its own line (the whole TRIMMED line is exactly
        `<!-- language-ok -->`, nothing else on it). This carries FORWARD over the block that
        follows it -- every line up to and INCLUDING the next blank line -- because the marker's
        natural position is the line right AFTER an owner quotation, not beside it, and the old
        per-line-only rule protected nothing but a blank line when placed there (qa17's measurement).
      - INLINE: the marker text appears alongside other content on the line (a table row, a trailing
        comment, prose). This keeps TODAY's meaning -- exempts only that one line, no carry.

    Returns a HashSet[int] of exempt line INDEXES into $Records (0-based, matching a `for` loop over
    the same array) -- a caller checks `$exempt.Contains($i)` in place of the old `$raw -match
    'language-ok'` per-line test.
    #>
    param([object[]]$Records)
    $set = [System.Collections.Generic.HashSet[int]]::new()
    $carrying = $false
    for ($i = 0; $i -lt $Records.Count; $i++) {
        $raw = [string]$Records[$i].Text
        if ($carrying) {
            [void]$set.Add($i)
            if ([string]::IsNullOrWhiteSpace($raw)) { $carrying = $false }
            continue
        }
        # C377: a standalone marker carries a REASON too (`<!-- language-ok: some reason -->` or
        # `<!-- language-ok some reason -->`), not only the bare form - the marker's own STANDALONE
        # position is what earns carry-forward, and a reason does not change that position.
        if ($raw.Trim() -match '^<!--\s*language-ok(\s*:?\s*[^>]*)?\s*-->$') {
            [void]$set.Add($i)
            $carrying = $true
        } elseif ($raw -match 'language-ok') {
            [void]$set.Add($i)
        }
    }
    # PowerShell unrolls an IEnumerable returned from a function -- an EMPTY set (the common case: no
    # language-ok marker in the file at all) would otherwise emit zero objects and a caller's own
    # variable assignment would silently become $null. -NoEnumerate keeps the set itself as the one
    # output object, empty or not (the same trap and the same fix as C285's generated-block set).
    Write-Output -NoEnumerate $set
}

# ---------------------------------------------------------------------------------------------
# Rules. Each returns zero or more findings: @{ Rule; Severity; Message }.
# ---------------------------------------------------------------------------------------------
$script:JqitAmericanisms = @(
    @{ Pattern = '\b\w{3,}iz(e|es|ed|ing|ation|ations|er|ers)\b'; Hint = 'use -ise/-isation (en-AU)' },
    @{ Pattern = '\bcolor(s|ed|ing|ful)?\b';                      Hint = 'colour' },
    @{ Pattern = '\bcenter(s|ed|ing)?\b';                         Hint = 'centre' },
    @{ Pattern = '\bbehavior(s|al)?\b';                           Hint = 'behaviour' },
    @{ Pattern = '\bcatalog(s|ed|ing)?\b';                        Hint = 'catalogue' },
    @{ Pattern = '\bdialog(s)?\b';                                Hint = 'dialogue' },
    @{ Pattern = '\bgray(s|ed|ish)?\b';                           Hint = 'grey' },
    @{ Pattern = '\bhonor(s|ed|able)?\b';                         Hint = 'honour' },
    @{ Pattern = '\blicense[sd]?\b(?!\s+(to|the|it|them|this))';   Hint = 'licence (noun) / license (verb)' }
)

function Test-JqitAmericanSpelling {
    <#
      THE FALLBACK, NOT THE GATE (C128, 2026-09-04). This list of nine regexes was the estate's only
      en-AU check until the Australian dictionary arrived in scripts/spell-check.mjs. It is kept, and
      kept deliberately, for the one case where the dictionary cannot run - no Node, or the skill's
      node_modules missing - because a check that silently stops checking is worse than a weak one.
      When the dictionary runs, this does not: see Invoke-JqitLanguageCheck, which passes
      -SkipAmericanSpelling and reports the dictionary's findings under the same 'en-AU' rule name so
      every persona's output keeps its shape.
    #>
    param([string] $Line)
    $out = @()
    foreach ($a in $script:JqitAmericanisms) {
        $m = [regex]::Match($Line, $a.Pattern, 'IgnoreCase')
        if ($m.Success) {
            # 'dialog' is a reserved platform token in code contexts; those lines are already gone.
            $out += @{ Rule = 'en-AU'; Severity = 'fail'
                       Message = ("American spelling '{0}' - {1}" -f $m.Value, $a.Hint) }
        }
    }
    return $out
}

# ---------------------------------------------------------------------------------------------
# The en-AU dictionary check (C128). Three states, never a silent pass: it ran and found nothing,
# it ran and found something, or it could not run at all.
# ---------------------------------------------------------------------------------------------
function Get-JqitSpellCheckScript {
    <# The engine sits beside this file. Resolved once so the selftest can point somewhere else. #>
    if ($env:JQIT_SPELLCHECK_SCRIPT) { return $env:JQIT_SPELLCHECK_SCRIPT }
    return (Join-Path $PSScriptRoot 'spell-check.mjs')
}

function Get-JqitSpellCheckNode {
    if ($env:JQIT_SPELLCHECK_NODE) { return $env:JQIT_SPELLCHECK_NODE }
    return 'node'
}

function Invoke-JqitSpellCheck {
    <#
      Runs the dictionary over a set of files and returns
        @{ Ran = $true|$false; Reason = '<why not>'; Findings = @( @{File;Line;Rule;Severity;Message} ) }
      Ran=$false is the caller's cue to warn once and fall back to the regex list. It is NEVER
      turned into a pass here, because the decision belongs to the caller: CI treats it as a failed
      job, a working-tree run treats it as a degraded one.
    #>
    param([string[]] $Files)

    $script = Get-JqitSpellCheckScript
    if (-not (Test-Path -LiteralPath $script)) {
        return @{ Ran = $false; Reason = "engine not found at $script"; Findings = @() }
    }
    $node = Get-JqitSpellCheckNode

    $argv = @($script, '--json') + $Files
    try {
        # 2>$null would hide the reason the engine refused; stderr is captured and reported instead.
        $errFile = [System.IO.Path]::GetTempFileName()
        $raw = & $node @argv 2>$errFile
        $code = $LASTEXITCODE
        $stderr = ''
        if (Test-Path -LiteralPath $errFile) {
            $stderr = (Get-Content -LiteralPath $errFile -Raw -ErrorAction SilentlyContinue -Encoding UTF8)
            Remove-Item -LiteralPath $errFile -Force -ErrorAction SilentlyContinue
        }
    } catch {
        return @{ Ran = $false; Reason = "could not start '$node' ($($_.Exception.Message))"; Findings = @() }
    }

    if ($code -eq 2) {
        $why = 'exit 2'
        if ($stderr) { $why = ($stderr -split "`r?`n" | Where-Object { $_ } | Select-Object -First 1) }
        return @{ Ran = $false; Reason = $why; Findings = @() }
    }
    if ($code -ne 0 -and $code -ne 1) {
        return @{ Ran = $false; Reason = "engine exited $code"; Findings = @() }
    }

    $text = ($raw -join "`n")
    if ([string]::IsNullOrWhiteSpace($text)) {
        return @{ Ran = $false; Reason = 'engine produced no JSON'; Findings = @() }
    }
    try { $parsed = $text | ConvertFrom-Json } catch {
        return @{ Ran = $false; Reason = "engine output was not JSON ($($_.Exception.Message))"; Findings = @() }
    }

    $out = @()
    foreach ($f in @($parsed.findings)) {
        if ($null -eq $f) { continue }
        $hint = 'not in the Australian dictionary'
        if ($f.suggestion) { $hint = ("did you mean '{0}'" -f $f.suggestion) }

        # A capitalised unknown word mid-sentence is a NAME, and a dictionary cannot judge a name -
        # it only knows it has not seen one. Measured on a client's meeting-actions document,
        # 2026-09-04: 34 findings, all 34 of them names or library names, zero American spellings.
        # Failing a document because a client is called Tamsin teaches people to merge past the
        # gate. So a name is a WARNING that says "add it to the word list if it is right", and the
        # rule that blocks a merge stays the one the gate is actually for.
        if ($f.kind -eq 'proper-noun') {
            $out += @{
                File = $f.file; Line = [int]$f.line
                Rule = 'en-AU-name'; Severity = 'warn'
                Message = ("'{0}' is not in the dictionary and looks like a name - add it to the repo's cspell.json if it is correct" -f $f.word)
            }
            continue
        }
        $out += @{
            File = $f.file; Line = [int]$f.line
            Rule = 'en-AU'; Severity = 'fail'
            Message = ("'{0}' - {1}" -f $f.word, $hint)
        }
    }
    return @{ Ran = $true; Reason = ''; Findings = $out }
}

function Add-JqitCompiledRules {
    <#
     the checker's read of the compiled rule set (compile-rules.ps1). Each testable rule of this register
    (or of all registers) becomes one banned pattern, marked with its entry id as a regex comment, so a refusal
    names the rule as compiled-<id>. With no set at the path the checker runs as before and says so in one line.
    Returns { Count; Reason }. The set path is the caller's (the JQIT_RULES_COMPILED setting, or the skill's own
    assets folder beside this script).
    #>
    param($Register, [string] $SetPath)
    if ([string]::IsNullOrWhiteSpace($SetPath) -or -not (Test-Path -LiteralPath $SetPath -PathType Leaf)) {
        Write-Host 'check-language: no compiled rule set beside the checker, so it runs with its own rules only.'
        return [pscustomobject]@{ Count = 0; Reason = 'no compiled set' }
    }
    try { $doc = [System.IO.File]::ReadAllText($SetPath) | ConvertFrom-Json } catch { return [pscustomobject]@{ Count = 0; Reason = 'compiled set unreadable' } }
    $name = [string]$Register['Name']
    $n = 0
    foreach ($t in @($doc.testable)) {
        if ($t.register -ne 'all' -and $t.register -ne $name) { continue }
        $Register['Banned'] = @($Register['Banned']) + ('(?#{0})(?<!\w){1}(?!\w)' -f $t.id, [regex]::Escape([string]$t.phrase))
        $n++
    }
    return [pscustomobject]@{ Count = $n; Reason = '' }
}

function Test-JqitBannedPhrase {
    param([string] $Line, [string[]] $Patterns)
    $out = @()
    foreach ($p in $Patterns) {
        $m = [regex]::Match($Line, $p, 'IgnoreCase')
        if ($m.Success) {
            # a compiled rule's pattern carries its entry id as (?#e-...), so the rule is named by that id
            $ruleName = 'banned-phrase'
            if ($p -match '^\(\?#(e-[0-9a-f]{12})\)') { $ruleName = 'compiled-' + $Matches[1] }
            $out += @{ Rule = $ruleName; Severity = 'fail'
                       Message = ("banned phrase '{0}' (pattern {1})" -f $m.Value, $p) }
            break   # one finding per line is enough to send it back
        }
    }
    return $out
}

function Test-JqitPunctuation {
    param([string] $Line, $Register)
    $out = @()
    if ($Line -match '[—–]' -or $Line -match '\s--\s') {
        $out += @{ Rule = 'dash'; Severity = $Register.DashSeverity
                   Message = 'em or en dash - use a comma, a colon, a full stop, or parentheses' }
    }
    if ($Line -match ';' -and $Register.SemicolonSeverity -ne 'off') {
        $out += @{ Rule = 'semicolon'; Severity = $Register.SemicolonSeverity
                   Message = 'semicolon - use a comma, or split the sentence (ASD-STE100 rule 8.1)' }
    }
    if ($Line -match '[“”‘’]') {
        $out += @{ Rule = 'curly-quote'; Severity = 'fail'
                   Message = 'curly quotation mark - use straight quotes' }
    }
    return $out
}

function Get-JqitAllowedStatusGlyphs {
    # C125: readycheck's executive headline and Details bullets print a tick, a cross and a
    # warning triangle as STATUS, not decoration - the fold's own status vocabulary, same family
    # as the enterprise "⬤ green" legend the emoji rule already exempts. Without this, `concise`'s
    # EmojiSeverity = 'fail' would reject the headline readycheck's own script generates, on the
    # one register the owner asked it to run under. Exempted everywhere, not just `concise`: a
    # status glyph is never emoji in ANY register.
    return @([string][char]0x2705, [string][char]0x274C, [string][char]0x26A0)
}

function Test-JqitEmoji {
    param([string] $Line, $Register)
    # Deliberately narrow: pictographic ranges only. Never the symbols the enterprise register uses
    # as a semantic legend, and never arrows or maths signs.
    $pattern = '[\uD83C-\uDBFF][\uDC00-\uDFFF]|[☀-⛿✀-➿]'
    $stripped = $Line
    foreach ($g in (Get-JqitAllowedStatusGlyphs)) { $stripped = $stripped.Replace($g, '') }
    if ($stripped -match $pattern) {
        return @(@{ Rule = 'emoji'; Severity = $Register.EmojiSeverity
                    Message = 'emoji in prose' })
    }
    return @()
}

function Get-JqitSentences {
    param([string] $Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return @() }
    $parts = [regex]::Split($Text, '(?<=[.!?])\s+')
    return @($parts | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' })
}

function Measure-JqitWords {
    param([string] $Sentence)
    if ([string]::IsNullOrWhiteSpace($Sentence)) { return 0 }
    return @([regex]::Matches($Sentence, "[A-Za-z0-9][A-Za-z0-9'`-]*")).Count
}

function Test-JqitSentenceLength {
    param([string] $Line, $Register)
    $out = @()
    # A heading, a list marker or a table row is not a sentence for cap purposes.
    $body = [regex]::Replace($Line.Trim(), '^(\#{1,6}\s+|[-*+]\s+|\d+\.\s+|>\s*)', '')
    if ($Line.Trim() -match '^\#{1,6}\s') { return $out }
    foreach ($s in (Get-JqitSentences -Text $body)) {
        $n = Measure-JqitWords -Sentence $s
        if ($n -gt $Register.SentenceCap) {
            $out += @{ Rule = 'sentence-length'; Severity = 'fail'
                       Message = ("sentence is {0} words, cap is {1}" -f $n, $Register.SentenceCap) }
        }
    }
    return $out
}

# C405c: a heading that states a finding (an action/assertion title) is body prose, not a label, so
# Test-JqitHeadingCase below must not fire heading-case on one. TUNED discriminator, measured: the
# brief's original design let the verb list alone exempt a heading, with no digit required - that
# broke the pre-existing "## This is a sentence case heading right here" selftest case (contains
# "is", no finding) AND would have needed a separate interrogative-word exclusion to keep
# "## How a residual rating on this assessment was reached" (contains "was", no finding) firing.
# Requiring a DIGIT alongside the verb removes both false positives in one move, with no word-list
# carve-out needed: a verb alone is too common in ordinary prose to be the signal; a verb attached to
# a number is what makes "7 decisions requested" or "have not been assessed" read as a finding.
$script:JqitActionTitleVerbs = 'is','are','was','were','have','has','carry','carries','remain','remains','requested','modelled','returned','patched','assessed'

function Test-JqitHeadingCase {
    param([string] $Line, $Register)
    if ($Line -notmatch '^\s*(\#{1,6})\s+(.+?)\s*$') { return @() }
    $text = $Matches[2]
    $text = [regex]::Replace($text, '[*_`]', '')
    $words = @(@([regex]::Matches($text, "[A-Za-z][A-Za-z'’-]*")) | ForEach-Object { $_.Value })
    if (@($words).Count -lt 2) { return @() }

    $small = 'a','an','and','of','on','in','to','or','the','vs','per','with','if','for','at','by','from','as','but','nor'

    # C405c: the action-title detector - a heading that trips it states a finding, so it is exempt
    # from heading-case and surfaces as a visible, never-fail 'heading-assertion' info row instead.
    $hasDigit     = $text -match '\d'
    $endsFullStop = $text.TrimEnd() -match '\.$'
    $hasVerb      = @($words | ForEach-Object { $_.ToLowerInvariant() } | Where-Object { $script:JqitActionTitleVerbs -contains $_ }).Count -gt 0
    if (($hasDigit -and @($words).Count -ge 6) -or $endsFullStop -or ($hasDigit -and $hasVerb)) {
        return @(@{ Rule = 'heading-assertion'; Severity = 'info'
                    Message = 'heading reads as an action title (a finding sentence) - exempt from heading-case' })
    }

    if ($Register.HeadingCase -eq 'title') {
        for ($i = 0; $i -lt @($words).Count; $i++) {
            $w = @($words)[$i]
            if ($w -cmatch '^[A-Z0-9]+$') { continue }                 # an acronym is left alone
            $isEdge  = ($i -eq 0 -or $i -eq (@($words).Count - 1))
            $isSmall = ($small -contains $w.ToLowerInvariant())
            if ($isSmall -and -not $isEdge) { continue }               # small words stay lower
            if ($w -cnotmatch '^[A-Z]') {
                return @(@{ Rule = 'heading-case'; Severity = 'fail'
                            Message = ("heading is not Title Case - '{0}' should be capitalised" -f $w) })
            }
        }
    }
    else {
        # Sentence case: only the first word is required to be capitalised; later words may be
        # capitalised only if they could be a proper noun, which a script cannot know. So the
        # check is narrow on purpose - it fires when EVERY word is capitalised, which is the
        # unambiguous Title-Case tell.
        $cappable = @($words | Where-Object { $_ -cnotmatch '^[A-Z0-9]+$' -and $_.Length -gt 0 })
        if (@($cappable).Count -ge 3) {
            $allCapped = @($cappable | Where-Object { $_ -cmatch '^[A-Z]' }).Count -eq @($cappable).Count
            $anySmall  = @($cappable | Where-Object { $small -contains $_.ToLowerInvariant() }).Count -gt 0
            if ($allCapped -and $anySmall) {
                return @(@{ Rule = 'heading-case'; Severity = 'fail'
                            Message = 'heading is Title Case - this register uses sentence case' })
            }
        }
    }
    return @()
}

function Test-JqitPersonMixing {
    param([string] $Text)
    # a 'My' that begins a JQiT product name is part of the name, not a first-person word.
    # Only these whole product names are taken out; any other 'My' still counts as first person.
    $productNames = @('My Secure by Design', 'My Language Gate', 'My Agentic Fleet')
    $scan = $Text
    foreach ($name in $productNames) {
        $scan = [regex]::Replace($scan, ("\b{0}\b" -f [regex]::Escape($name)), ' ', 'IgnoreCase')
    }
    $hasFirst  = [regex]::IsMatch($scan, "\b(my|me)\b", 'IgnoreCase')
    $hasSecond = [regex]::IsMatch($Text, "\b(you|your|yours)\b", 'IgnoreCase')
    if ($hasFirst -and $hasSecond) {
        return @(@{ Rule = 'person-mixing'; Severity = 'fail'
                    Message = "mixes 'me/my' with 'you/your' in the same block" })
    }
    return @()
}

function Test-JqitDoubleNegation {
    param([string] $Line)
    $neg = "\b(not|no|never|none|nothing|cannot|can't|don't|doesn't|didn't|won't|isn't|aren't|wasn't|weren't|haven't|hasn't|hadn't|shouldn't|wouldn't|couldn't|without|neither|nor)\b"
    $out = @()
    foreach ($s in (Get-JqitSentences -Text $Line)) {
        $c = @([regex]::Matches($s, $neg, 'IgnoreCase')).Count
        if ($c -ge 2) {
            $out += @{ Rule = 'double-negation'; Severity = 'fail'
                       Message = ("{0} negations in one sentence - say what to do instead" -f $c) }
        }
    }
    return $out
}

function Get-JqitGlossaryAvoidList {
    <# Parses a CONTEXT.md-shaped glossary into @{ Term = 'Patch group'; Avoid = @('cohort','batch') } #>
    param([string] $Text)
    $out = @()
    if ([string]::IsNullOrWhiteSpace($Text)) { return $out }
    $lines = $Text -split "`r?`n"
    $term = $null
    foreach ($line in $lines) {
        $m = [regex]::Match($line, '^\s*\*\*(?<t>[^*]+)\*\*\s*:\s*$')
        if ($m.Success) { $term = $m.Groups['t'].Value.Trim(); continue }
        $a = [regex]::Match($line, '^\s*_Avoid_\s*:\s*(?<v>.+?)\s*$')
        if ($a.Success -and $term) {
            # an HTML comment on the line (a language-ok marker) is not part of a word
            $value = [regex]::Replace($a.Groups['v'].Value, 's*<!--.*?-->', '')
            $words = @($value -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' })
            if (@($words).Count -gt 0) { $out += @{ Term = $term; Avoid = $words } }
            $term = $null
        }
    }
    return $out
}

function Get-JqitGlossaryAcronyms {
    param([string] $Text)
    foreach ($m in [regex]::Matches($Text, '(?m)^\s*\*\*(?<term>[^*\r\n]+?)\s+\((?<short>[A-Za-z][A-Za-z0-9]+)\)\*\*\s*:\s*\r?$')) {
        @{ Term = $m.Groups['term'].Value; Short = $m.Groups['short'].Value }
    }
}

# the words that are allowed only beside the fact that backs them. The three are named here and nowhere else, so a layer file cannot add a word: another word needs its own change.
function Get-JqitEvidenceWordNames { @('encrypted', 'independent', 'verified') }

function Get-JqitGlossaryEvidenceList {
    <# Parses a layer file's evidence section into @{ Word = 'encrypted'; Markers = @('TLS', ...) }: a **word**: line, then an _Evidence_: line of comma-separated markers. Only the three evidence words are read. #>
    param([string] $Text)
    $out = @()
    if ([string]::IsNullOrWhiteSpace($Text)) { return $out }
    $word = $null
    foreach ($line in ($Text -split "`r?`n")) {
        $m = [regex]::Match($line, '^\s*\*\*(?<t>[^*]+)\*\*\s*:\s*$')
        if ($m.Success) { $word = $m.Groups['t'].Value.Trim(); continue }
        $e = [regex]::Match($line, '^\s*_Evidence_\s*:\s*(?<v>.+?)\s*$')
        if ($e.Success -and $word) {
            if ((Get-JqitEvidenceWordNames) -ccontains $word) {
                $value = [regex]::Replace($e.Groups['v'].Value, '\s*<!--.*?-->', '')
                $markers = @($value -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' })
                if ($markers.Count -gt 0) { $out += @{ Word = $word; Markers = $markers } }
            }
            $word = $null
        }
    }
    return $out
}

function Test-JqitEvidenceWords {
    <# One line of prose. A window is the sentence that holds the word and the sentence after it (the first sentence of the next line when the word's sentence is the last on its line). A word with none of its markers in its window is a glossary finding that names the word and the sentence. #>
    param([string] $Text, [string] $NextText = '', $EvidenceList)
    $out = @()
    $sentences = @(Get-JqitSentences -Text $Text)
    $nextSentences = @(Get-JqitSentences -Text $NextText)
    for ($i = 0; $i -lt $sentences.Count; $i++) {
        $following = if ($i + 1 -lt $sentences.Count) { $sentences[$i + 1] } elseif ($nextSentences.Count -gt 0) { $nextSentences[0] } else { '' }
        $window = $sentences[$i] + ' ' + $following
        foreach ($entry in $EvidenceList) {
            if (-not [regex]::IsMatch($sentences[$i], ('\b{0}\b' -f [regex]::Escape($entry.Word)), 'IgnoreCase')) { continue }
            $backed = $false
            foreach ($marker in $entry.Markers) {
                if ([regex]::IsMatch($window, ('(?<![\p{L}\p{N}_])' + [regex]::Escape($marker) + '(?![\p{L}\p{N}_])'), 'IgnoreCase')) { $backed = $true; break }
            }
            if ($backed) { continue }
            # the sentence is echoed as plain printable text only, cut short, so it cannot start a workflow command or run a message long
            $shown = ($sentences[$i] -replace '[^\x20-\x7E]', '?')
            if ($shown.Length -gt 120) { $shown = $shown.Substring(0, 120) + '...' }
            $out += @{ Rule = 'glossary'; Severity = 'fail'
                       Message = ("evidence word '{0}' has no evidence in its sentence or the next one - name the fact that backs it. Sentence: {1}" -f $entry.Word, $shown) }
        }
    }
    return $out
}

function Test-JqitGlossaryAvoid {
    param([string] $Line, $AvoidList)
    $out = @()
    foreach ($entry in $AvoidList) {
        foreach ($w in $entry.Avoid) {
            if ([regex]::IsMatch($Line, ('\b{0}\b' -f [regex]::Escape($w)), 'IgnoreCase')) {
                $out += @{ Rule = 'glossary'; Severity = 'fail'
                           Message = ("'{0}' is on the glossary's Avoid list - use '{1}'" -f $w, $entry.Term) }
            }
        }
    }
    return $out
}

function Get-JqitFirstProseIndex {
    # the index of the first PROSE record: fenced lines, language-ok carried lines and non-prose lines do not count.
    # Null when the records hold no prose. Shared by Test-JqitExecutiveShape and the diff scan's own first prose line.
    param([Parameter(Mandatory)] $Records)
    $recs = @($Records)
    $languageOkLines = Get-JqitLanguageOkCarryLines -Records $recs
    $inFence = $false
    for ($i = 0; $i -lt $recs.Count; $i++) {
        $raw = $recs[$i].Text
        if ($raw -match '^\s*(```|~~~)') { $inFence = -not $inFence; continue }
        if ($inFence) { continue }
        if ($languageOkLines.Contains($i)) { continue }
        $t = Remove-JqitNonProse -Text $raw
        if (Test-JqitLineIsProse -Line $t) { return $i }
    }
    return $null
}

function Get-JqitFirstProseLine {
    # the real line number of a whole file's first prose line, or null when it has none.
    param([Parameter(Mandatory)] $Records)
    $recs = @($Records)
    $idx = Get-JqitFirstProseIndex -Records $recs
    if ($null -eq $idx) { return $null }
    return $recs[$idx].Line
}

# ---------------------------------------------------------------------------------------------
# executive-only structural rules (C153): [headline], [details-line], [bullet-length], [narrative].
# Kept out of the per-line pipeline above because each one needs context a single line does not
# carry - which line is first, a two-line lookahead, or a multi-line bullet span (LEARNINGS L2/L7
# on why a per-line regex cannot see a multi-line shape). Only called when ExecutiveShape is set.
# ---------------------------------------------------------------------------------------------
function Test-JqitExecutiveShape {
    param(
        [Parameter(Mandatory)] $Records,
        [Parameter(Mandatory)] $Register
    )
    $out = @()
    $recs = @($Records)
    # A morning brief has no headline + Details: pair: its summary block is held to the rung-block
    # rules in Test-JqitMorningBrief (a 12-word bullet is stricter than the two-line bullet cap).
    if ($Register.ContainsKey('MorningBrief') -and $Register['MorningBrief']) { return $out }
    $languageOkLines = Get-JqitLanguageOkCarryLines -Records $recs

    # [headline]: the first PROSE line across the whole scan (mirrors how message-length already
    # anchors on the first prose line rather than per-file) must be **bold**, one sentence, and no
    # more than HeadlineWordCap words.
    # a diff scan carries only its added lines, so a bullet added mid-page would be read as the
    # headline. The headline and Details rules judge the record only when it IS the document's own first
    # prose line (DocFirstProseLine, set by the scan from the whole file). A whole-file record has no key.
    $headlineIdx = Get-JqitFirstProseIndex -Records $recs
    if ($null -eq $headlineIdx) { return $out }

    $headlineRec   = $recs[$headlineIdx]
    $diffRecord    = ($headlineRec -is [System.Collections.IDictionary]) -and $headlineRec.Contains('DocFirstProseLine')
    $judgeHeadline = (-not $diffRecord) -or ($headlineRec['DocFirstProseLine'] -eq $headlineRec.Line)

    if ($judgeHeadline) {
        $headlineText = (Remove-JqitNonProse -Text $headlineRec.Text).Trim()

        if ($headlineText -notmatch '^\*\*(.+?)\*\*\s*$') {
            $out += [pscustomobject]@{
                File = $headlineRec.File; Line = $headlineRec.Line
                Rule = 'headline'; Severity = 'fail'
                Message = 'the first line must be bold (**...**), one sentence - this is the executive summary'
                Text = $headlineText
            }
        } else {
            $inner = $Matches[1]
            $sentCount = @(Get-JqitSentences -Text $inner).Count
            if ($sentCount -ne 1) {
                $out += [pscustomobject]@{
                    File = $headlineRec.File; Line = $headlineRec.Line
                    Rule = 'headline'; Severity = 'fail'
                    Message = ("headline is {0} sentence(s), must be exactly one" -f $sentCount)
                    Text = $headlineText
                }
            }
            $n = Measure-JqitWords -Sentence $inner
            if ($n -gt $Register.HeadlineWordCap) {
                $out += [pscustomobject]@{
                    File = $headlineRec.File; Line = $headlineRec.Line
                    Rule = 'headline'; Severity = 'fail'
                    Message = ("headline is {0} words, cap is {1}" -f $n, $Register.HeadlineWordCap)
                    Text = $headlineText
                }
            }
        }

        # [details-line]: a line reading EXACTLY 'Details:' within two lines after the headline.
        $found = $false
        for ($j = $headlineIdx + 1; $j -lt [Math]::Min($headlineIdx + 3, $recs.Count); $j++) {
            if ($recs[$j].Text.Trim() -eq 'Details:') { $found = $true; break }
        }
        if (-not $found) {
            $out += [pscustomobject]@{
                File = $headlineRec.File; Line = $headlineRec.Line
                Rule = 'details-line'; Severity = 'fail'
                Message = "no line reading exactly 'Details:' within two lines after the headline"
                Text = ''
            }
        }
    }

    # [bullet-length]: a bullet is at most two physical lines; a wrapped continuation line counts by
    # characters, cap BulletCharCap. A bullet 'continues' while the next line is neither blank, a new
    # marker, nor a heading.
    $inFence = $false
    for ($i = 0; $i -lt $recs.Count; $i++) {
        $raw = $recs[$i].Text
        if ($raw -match '^\s*(```|~~~)') { $inFence = -not $inFence; continue }
        if ($inFence) { continue }
        if ($languageOkLines.Contains($i)) { continue }
        if ($raw -notmatch '^\s*([-*+]|\d+\.)\s+') { continue }

        $lineCount = 1
        $charCount = $raw.TrimEnd().Length
        $k = $i + 1
        while ($k -lt $recs.Count) {
            $next = $recs[$k].Text
            if ([string]::IsNullOrWhiteSpace($next)) { break }
            if ($next -match '^\s*([-*+]|\d+\.)\s+') { break }
            if ($next -match '^\s*(\#{1,6})\s') { break }
            $lineCount++
            $charCount += $next.TrimEnd().Length
            $k++
        }
        if ($lineCount -gt 2 -or $charCount -gt $Register.BulletCharCap) {
            $out += [pscustomobject]@{
                File = $recs[$i].File; Line = $recs[$i].Line
                Rule = 'bullet-length'; Severity = 'fail'
                Message = ("bullet runs {0} line(s) / {1} character(s), cap is two lines / {2} characters" -f $lineCount, $charCount, $Register.BulletCharCap)
                Text = $raw.Trim()
            }
        }
    }

    # [narrative]: a WARNING, not a failure - a heading naming a working-log section is a filing
    # decision (link out to the log) only the author can make, never a hard gate on a heading name.
    $narrativeNames = @('Session log', 'Narrative', 'History', 'Gotchas')
    foreach ($rec in $recs) {
        if ($rec.Text -match '^\s*\#{1,6}\s+(.+?)\s*$') {
            $headingText = ([regex]::Replace($Matches[1], '[*_`]', '')).Trim()
            if ($narrativeNames -contains $headingText) {
                $out += [pscustomobject]@{
                    File = $rec.File; Line = $rec.Line
                    Rule = 'narrative'; Severity = 'warn'
                    Message = ("heading '{0}' reads as history, not an overview - link out to a log file instead" -f $headingText)
                    Text = $rec.Text.Trim()
                }
            }
        }
    }

    return $out
}

# ---------------------------------------------------------------------------------------------
# The morning-brief rules: -Persona executive -MorningBrief. The brief follows ONE versioned template, governance
# docs/templates/morning-brief-template.md (v0.2 and after; owner, 21 October 2026: "ensure the template is being used in every
# morning brief ... ensure we're using the latest template every day"), so this gate judges the template's own shape:
#   - the first line names the template and its version, and that version is the one on governance main;
#   - four `##` sections in a fixed order and no appendix (the estate health lives on the dashboard);
#   - section 1: a High-level summary of two or three bullets, the five-bone table, and the six-column ladder
#     (P, C (2a), C (2b), U, Q, S) whose every status is a code-span lozenge;
#   - every non-green row of the prep file (-Prep) is named in its ladder column, with a remediation there;
#   - section 2 (a) to (d), section 3's count line and table, section 4's four-column Actions table and the Since block;
#   - no `{{...}}` placeholder is left: the Azure helper's and the lead's are owed by design on a freshly rendered brief.
# Only the High-level summary bullets are judged for words (a brief's tables are generated cells the register has no
# business reading); the whole file is judged for shape.
# Template v0.4 (owner, 22 October 2026) changes the shape, and the brief's own template line picks the rules: a brief naming v0.4 or later is judged by the v0.4
# rules (six named bones and the six-row ladder in ONE layout, "Description | Status | Risk | Remediation"; remediation per row; a Rationale that opens with a bone
# name or Delete and never an engineering tag; bullets in cells, no paragraph in a table, no sentence over 20 words, a lozenge first on its own line); a brief
# naming v0.3 is still judged by the v0.3 rules for one release (Get-JqitMorningBriefAcceptedOlder).
# ---------------------------------------------------------------------------------------------
function Get-JqitMorningBriefLozenges { return @('🟢 ON TRACK', '🟡 AT RISK', '🔴 OFF TRACK') }

# The ladder's six columns, in the template's order. Key is what a prep row's rung tag resolves to; Name is the table's header cell.
function Get-JqitMorningBriefRungs {
    return @(
        @{ Key = 'P';  Name = 'P' },
        @{ Key = '2a'; Name = 'C (2a)' },
        @{ Key = '2b'; Name = 'C (2b)' },
        @{ Key = 'U';  Name = 'U' },
        @{ Key = 'Q';  Name = 'Q' },
        @{ Key = 'S';  Name = 'S' }
    )
}

# The five bones of the target state, in the template's order (v0.2 and v0.3 only; v0.4 names six bones, below).
function Get-JqitMorningBriefBones { return @('a', 'b', 'c', 'd', 'e') }

# Template v0.4 (owner, 22 October 2026): the six bones of the v5 subtitle, in the template's order. The letters a to e stay in task files; they never reach the brief.
# Template v0.5 (owner, 22 October 2026,): the second bone is named Scalable, not Hybrid. The brief's own template version picks the name: v0.4 keeps Hybrid, v0.5 and
# later (and a version that does not parse) expects Scalable.
function Get-JqitMorningBriefBoneNames {
    param([string] $Version = '')
    $second = 'Scalable'
    if ($Version) { try { if (([version]$Version) -lt ([version]'0.5')) { $second = 'Hybrid' } } catch { $second = 'Scalable' } }
    return @('Cross-platform', $second, 'Anytime', 'Anywhere', 'Any device', 'Foundation')
}

# The versions of the template a brief may name when governance main holds the key's version: the one release before it is still checked by its own rules
# (v0.3 shape under v0.4 rules for one release, owner ruling 22 October 2026; v0.4 under v0.5 the same way).
function Get-JqitMorningBriefAcceptedOlder { return @{ '0.4' = @('0.3'); '0.5' = @('0.4'); '0.6' = @('0.5'); '5.0.0' = @('0.10') } } # v0.7 accepts no older release: its shape is a different one; 5.0.0 ( the document version moved, the layout did not) accepts a brief rendered on 0.10

function Test-JqitMorningBriefShapeV4 {
    <# True when a brief of this template version is judged by the v0.4 rules (version 0.4 and after). A version that does not parse is judged by the newest rules. #>
    param([string] $Version)
    try { return ([version]$Version) -ge ([version]'0.4') } catch { return $true }
}

function Test-JqitMorningBriefShapeV6 {
    <# True when a brief of this template version is judged by the v0.6 rules (the two audit tables in sections 3 and 4;). A version that does not parse is judged by the newest rules. #>
    param([string] $Version)
    try { return ([version]$Version) -ge ([version]'0.6') } catch { return $true }
}

function Get-JqitMorningBriefLozengeRx {
    <# The three lozenges as one pattern: a code span holding the dashboard's dot and words. A no-break space (U+00A0) between the circle and the words, or
       between the words, is accepted too, so a lozenge can be made unbreakable (template v0.4). -Audit gives the three audit lozenges instead (template v0.6,
       the two audit tables only): PASS green, DEVIATE amber, FAILED red. #>
    param([switch] $Audit)
    $s = '[ ' + [char]0x00A0 + ']'
    if ($Audit) { return ('`(?:🟢' + $s + 'PASS|🟡' + $s + 'DEVIATE|🔴' + $s + 'FAILED)`') }
    return ('`(?:🟢' + $s + 'ON' + $s + 'TRACK|🟡' + $s + 'AT' + $s + 'RISK|🔴' + $s + 'OFF' + $s + 'TRACK)`')
}

function ConvertTo-JqitMorningBriefRungKey {
    <# A prep row's trailing rung tag as a ladder column key. UX is the old name of U; Q&S, the old joint tag, reads as Q. #>
    param([string] $Tag)
    if ($Tag -ceq 'UX') { return 'U' }
    if ($Tag -ceq 'Q&S') { return 'Q' }
    return $Tag
}

# Four required sections and nothing after them: the appendix moved to the dashboard's Estate health block.
# Template v0.6 replaces Decisions and Actions with Design Assurance and Build Assurance, so the brief's own template version picks the four.
function Get-JqitMorningBriefSectionKeys {
    param([string] $Version = '')
    if ($Version -and (Test-JqitMorningBriefShapeV6 -Version $Version)) { return @('Executive Summary', 'Rate Card', 'Design Assurance', 'Build Assurance') }
    return @('Executive Summary', 'Rate Card', 'Decisions', 'Actions')
}

function Read-JqitMorningBriefTemplate {
    <# The one source of the brief's shape: governance docs/templates/morning-brief-template.md as git holds it on -Ref (origin/main), read with
       git show at call time and never from a copy. { Ok; Reason; Text; Version; Layout; Ref }. Version comes from the front matter's `version:` line; Layout from its
       `layout:` line, empty when the template has none.
       Not Ok (and Reason says why) when the clone is missing, git cannot show the file, or the file carries no usable version: the caller fails
       loudly and never falls back to a built-in shape. #>
    param([Parameter(Mandatory)] [string] $Governance, [string] $Ref = 'origin/main')
    $res = [ordered]@{ Ok = $false; Reason = ''; Text = ''; Version = ''; Layout = ''; Ref = $Ref }
    if (-not (Test-Path -LiteralPath $Governance -PathType Container)) { $res.Reason = 'the governance clone is not at ' + $Governance; return [pscustomobject]$res }
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = 'git'
    # an argument list, never a quoted string: a governance root that ends in a backslash must not break the quoting
    foreach ($a in @('-C', $Governance, 'show', ($Ref + ':docs/templates/morning-brief-template.md'))) { [void]$psi.ArgumentList.Add($a) }
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    $psi.StandardOutputEncoding = New-Object System.Text.UTF8Encoding($false)
    try {
        $p = [System.Diagnostics.Process]::Start($psi)
        $errTask = $p.StandardError.ReadToEndAsync()
        $text = $p.StandardOutput.ReadToEnd()
        $p.WaitForExit()
        $err = [string]$errTask.Result
    } catch {
        $res.Reason = 'git could not run: ' + ($_.Exception.Message -replace '\s+', ' ')
        return [pscustomobject]$res
    }
    if ($p.ExitCode -ne 0) {
        $res.Reason = ('git show {0}:docs/templates/morning-brief-template.md failed: {1}' -f $Ref, (($err -replace '\s+', ' ').Trim()))
        return [pscustomobject]$res
    }
    $text = $text.TrimStart([char]0xFEFF)
    # the template's own content is screened before anything is built from it (read 1 of 2, M1): a size cap (the real file is about 9 KB) and no control character
    # but tab, CR and LF, because its lines reach the brief and the owner's preview
    if ($text.Length -gt 65536) {
        $res.Reason = 'the template is larger than 64 KiB ({0} characters): refused' -f $text.Length
        return [pscustomobject]$res
    }
    if ($text -cmatch '[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]') {
        $res.Reason = 'the template carries a control character other than tab, CR and LF: refused'
        return [pscustomobject]$res
    }
    $fm = [regex]::Match($text, '(?s)\A---\r?\n(?<f>.*?)\r?\n---\r?\n')
    $ver = if ($fm.Success) { [regex]::Match($fm.Groups['f'].Value, '(?m)^version:\s*(?<v>\S+)\s*$') } else { $null }
    if ($null -eq $ver -or -not $ver.Success -or $ver.Groups['v'].Value -notmatch '^\d+(\.\d+)*$') {
        $res.Reason = 'the template has no usable "version:" line in its front matter'
        return [pscustomobject]$res
    }
    # the layout number is the format of the brief's body, a number the document version never moves; empty when the template carries NO layout key.
    # A key that is there but cannot be read is a finding that names the layout line, never "no layout line" (read M1: a silent fallback renders another layout as layout 1):
    # the key is found with a loose pattern first, then the whole line must be the key, one run of ASCII digits and spaces (the version line's own tolerance; no comment, no
    # second token, no space before the colon), and a second layout key is refused.
    # the loose pass also names a quoted key ("layout": 2 is the same key to a YAML reader), and the strict pass then refuses it; a CR before the line end is tolerated, as on the version line
    $layKeys = @([regex]::Matches($fm.Groups['f'].Value, '(?m)^["'']?layout["'']?\s*:'))
    $layVal = ''
    if ($layKeys.Count -gt 1) {
        $res.Reason = 'the template has more than one "layout:" line in its front matter'
        return [pscustomobject]$res
    }
    if ($layKeys.Count -eq 1) {
        $lay = [regex]::Match($fm.Groups['f'].Value, '(?m)^layout:[ \t]*(?<v>[0-9]+)[ \t\r]*$')
        if (-not $lay.Success) {
            $res.Reason = 'the template has a "layout:" line in its front matter that cannot be read as one whole number (digits only, no comment, no second word, no space before the colon)'
            return [pscustomobject]$res
        }
        $layVal = $lay.Groups['v'].Value
    }
    $res.Ok = $true
    $res.Text = $text
    $res.Version = $ver.Groups['v'].Value
    $res.Layout = $layVal
    return [pscustomobject]$res
}

# The service names the generated rows carry (the prep file's checks). A non-green rung names its failing check, and
# the executive register's machinery ban (hooks, readycheck, orchestrator ...) would otherwise refuse the very word.
function Get-JqitMorningBriefCheckNames {
    return @(
        'orchestrator always-on', 'blocked overnight', 'account switches', 'runners', 'Linux CI load', 'memory',
        'Milestone 3', 'cleanup', 'daily readycheck', 'PAM sessions', 'held plugins', 'host acknowledgements',
        'hooks', 'fleet', 'credit', 'CI-pause pilot'
    )
}

function ConvertTo-JqitMorningBriefKey {
    <# Lower-case, no markup, single spaces, no closing full stop or colon: the shape two texts are compared in. #>
    param([string] $Text)
    $t = ([string]$Text) -replace '[*`]', ''
    $t = ($t -replace '\s+', ' ').Trim().TrimEnd('.', ':', ' ')
    return $t.ToLowerInvariant()
}

function Get-JqitMorningBriefServices {
    <# The generated rows' services: Canon (the name the summary uses), Aliases (the prep file's heading or label, lower case) and the
       default rung (mode-morning-report.md, "Default rung for each generated row"; account pool joins account switches on 2b). #>
    return @(
        @{ Canon = 'orchestrator always-on'; Aliases = @('orchestrator always-on'); Key = 'P' },
        @{ Canon = 'blocked overnight'; Aliases = @('blocked overnight'); Key = 'P' },
        @{ Canon = 'memory'; Aliases = @('memory'); Key = 'P' },
        @{ Canon = 'cleanup'; Aliases = @('cleanup'); Key = 'P' },
        @{ Canon = 'host acknowledgements'; Aliases = @('host acknowledgements'); Key = 'P' },
        @{ Canon = 'hooks'; Aliases = @('hooks'); Key = 'P' },
        @{ Canon = 'fleet'; Aliases = @('fleet'); Key = 'P' },
        @{ Canon = 'credit'; Aliases = @('credit'); Key = 'P' },
        @{ Canon = 'CI-pause pilot'; Aliases = @('ci-pause pilot'); Key = 'P' },
        @{ Canon = 'Milestone 3'; Aliases = @('milestone 3'); Key = '2a' },
        @{ Canon = 'account switches'; Aliases = @('account switches'); Key = '2b' },
        @{ Canon = 'account pool'; Aliases = @('account pool'); Key = '2b' },
        @{ Canon = 'runners'; Aliases = @('runner usage', 'runners'); Key = '2b' },
        @{ Canon = 'Linux CI load'; Aliases = @('linux ci load'); Key = '2b' },
        @{ Canon = 'daily readycheck'; Aliases = @('daily readycheck'); Key = 'Q' },
        @{ Canon = 'PAM sessions'; Aliases = @('pam sessions'); Key = 'S' },
        @{ Canon = 'held plugins'; Aliases = @('held plugins'); Key = 'S' }
    )
}

function Resolve-JqitMorningBriefService {
    <# The service a prep heading, table label or line label names (longest alias that the text starts with), or $null. #>
    param([string] $Label)
    $l = (([string]$Label) -replace '[*`]', '').Trim().ToLowerInvariant()
    $best = $null; $bestLen = 0
    foreach ($s in (Get-JqitMorningBriefServices)) {
        foreach ($a in $s.Aliases) {
            if ($l.StartsWith($a) -and $a.Length -gt $bestLen) { $best = $s; $bestLen = $a.Length }
        }
    }
    return $best
}

function Get-JqitMorningBriefWordSeverity {
    <# The generator's own words, read as the brief's mapping reads them (GREEN, PASS, yes -> ON TRACK; AMBER, planned-only, needs-you,
       not measured, failed to collect -> AT RISK; RED, FAIL, no -> OFF TRACK). 0, 1 or 2; -1 when the text carries none of them. #>
    param([string] $Text)
    $t = [string]$Text
    if ($t -cmatch '\[RED\]|OFF TRACK|\bFAIL\b|\bRED\b|\bready for the next switch on every host - no\b') { return 2 }
    if ($t -cmatch '\[AMBER\]|AT RISK|\bAMBER\b|planned-only|\bneeds you [1-9]|\bnot measured\b|\bnot started\b|\bfailed to collect\b') { return 1 }
    if ($t -cmatch '\[GREEN\]|ON TRACK|\bGREEN\b|\bPASS\b|\bverdict: green\b|\bready for the next switch on every host - yes\b|\bno held plugin updates\b|\bmemory is current\b|\bno overnight denials\b|\bno account switches\b|\bno PAM sessions\b|\breturned nothing\b|\bprinted nothing\b|\bno alarm open\b') { return 0 }
    return -1
}

function Get-JqitMorningBriefPrepRows {
    <# The generated rows a prep file carries, read three ways: a table row `Check | status | Reading` (status a lozenge or the generator's
       word), a `## <service>` section (the heading names the service, the section's words give the status), and a plain `name: RED ...`
       line outside any such section. Each row: Name, Names (what the summary may call it), Severity (0, 1, 2, or -1 when no word classifies it)
       and Key (an explicit trailing rung tag when there is one, else the service's default rung, else $null). #>
    param([string] $Text)
    $rows = New-Object System.Collections.ArrayList
    $lines = @(([string]$Text) -split "`r?`n")
    $tagRx = '\[(P|2a|2b|UX|U|Q&S|Q|S)\]\s*$'
    $svcRow = {
        param($Svc, [string] $Display, [int] $Sev, [string] $Tag, [string] $Source)
        $key = if ($Tag) { ConvertTo-JqitMorningBriefRungKey -Tag $Tag } elseif ($Svc) { [string]$Svc.Key } else { $null }
        $names = @($Display); if ($Svc) { $names += [string]$Svc.Canon }
        [pscustomobject]@{ Name = $Display; Names = @($names | Where-Object { $_ } | Select-Object -Unique); Severity = $Sev; Key = $key; Source = $Source }
    }
    $section = $null; $sectionSvc = $null; $sectionLines = @()
    $flush = {
        if ($null -ne $sectionSvc) {
            $body = @($sectionLines | Where-Object { $_ -notmatch '^\s*\|?[\s:|-]+\|?\s*$' })
            $ll = @($body | Where-Object { $_ -match '^\s*Linux CI load:' })
            $body = @($body | Where-Object { $_ -notmatch '^\s*Linux CI load:' })
            # the audit-row block is the render's data for sections 3 and 4 of template v0.6, not a reading of the section: its words (pass, failed) never set a status
            $body = @($body | Where-Object { $_ -notmatch '^\s*audit-rows?:' })
            $text = ($body -join "`n")
            if ((($text -replace ('[' + [char]0x200B + [char]0x200C + [char]0x200D + [char]0xFEFF + [char]0 + ']'), '').Trim()).Length -gt 0) {
                $tag = ''
                foreach ($b in $body) { $m = [regex]::Match($b, $tagRx); if ($m.Success) { $tag = $m.Groups[1].Value; break } }
                [void]$rows.Add((& $svcRow $sectionSvc $section (Get-JqitMorningBriefWordSeverity -Text $text) $tag 'section'))
            }
            foreach ($l in $ll) {
                $lsvc = Resolve-JqitMorningBriefService -Label 'Linux CI load'
                $m = [regex]::Match($l, $tagRx)
                [void]$rows.Add((& $svcRow $lsvc 'Linux CI load' (Get-JqitMorningBriefWordSeverity -Text $l) $(if ($m.Success) { $m.Groups[1].Value } else { '' }) 'line'))
            }
        }
    }
    foreach ($line in $lines) {
        if ($line -match '^##\s+(?:\d+\.\s*)?(.+?)\s*$') {
            & $flush
            $section = $Matches[1]
            $sectionSvc = Resolve-JqitMorningBriefService -Label $section
            $sectionLines = @()
            continue
        }
        if ($null -ne $sectionSvc) { $sectionLines += $line; continue }
        # outside any service section: a status table row, or a `name: STATUS` line
        if ($line -match '^\s*\|') {
            $cells = @($line.Trim().Trim('|').Split('|') | ForEach-Object { $_.Trim() })
            if ($cells.Count -lt 3) { continue }
            $status = ($cells[1] -replace '[*`]', '') -replace '^[^A-Za-z]+', ''
            $sev = if ($status -match '^(OFF TRACK|RED|FAIL|no)\b') { 2 } elseif ($status -match '^(AT RISK|AMBER|planned-only|needs-you|not measured)\b') { 1 } elseif ($status -match '^(ON TRACK|GREEN|PASS|yes)\b') { 0 } else { -2 }
            if ($sev -eq -2) { continue }
            $m = [regex]::Match($cells[2], $tagRx)
            $name = ($cells[0] -replace '[*`]', '').Trim()
            [void]$rows.Add((& $svcRow (Resolve-JqitMorningBriefService -Label $name) $name $sev $(if ($m.Success) { $m.Groups[1].Value } else { '' }) 'table'))
            continue
        }
        $pl = [regex]::Match($line, '^\s*(?:[-*]\s+)?([A-Za-z][\w .&/-]{1,40}?):\s*(RED|AMBER|GREEN|FAIL|PASS)\b')
        if ($pl.Success) {
            $name = $pl.Groups[1].Value.Trim()
            $m = [regex]::Match($line, $tagRx)
            [void]$rows.Add((& $svcRow (Resolve-JqitMorningBriefService -Label $name) $name (Get-JqitMorningBriefWordSeverity -Text $pl.Groups[2].Value) $(if ($m.Success) { $m.Groups[1].Value } else { '' }) 'line'))
        }
    }
    & $flush
    return @($rows)
}

# The names a summary bullet must never carry: the executive says "the fleet", "a worker", "the start
# gate". Written from the lead skill's own vocabulary - function names, file names, lane and hook words.
function Get-JqitMorningBriefBannedNames {
    return @(
        '\b(Get|Set|Invoke|Test|New|Measure|Read|Write)-Jqit\w*',
        '\b[\w.-]+\.(ps1|psm1|json|jsonl|mjs)\b',
        '\bseat[- ](ops|tick|record)\b', '\bmodeltune\b', '\breadycheck\b', '\bselftest\b', '\bworktree\b',
        '\blanes?\b', '\bhooks?\b', '\bsuite lock\b', '\bPermissionRequest\b', '\bgolden-config\b',
        '\bdecisionMode\b', '\bsessionMeasure\b', '\borchestrator\b', '\bwatchdog\b'
    )
}

function Get-JqitMorningBriefSections {
    <# Level-2 headings outside a fence, in file order: Key (one of the six, or $null), Title, Index. #>
    param([Parameter(Mandatory)] $Records)
    $recs = @($Records)
    $inFence = $false
    $out = @()
    for ($i = 0; $i -lt $recs.Count; $i++) {
        $raw = [string]$recs[$i].Text
        if ($raw -match '^\s*(```|~~~)') { $inFence = -not $inFence; continue }
        if ($inFence) { continue }
        if ($raw -match '^##\s+(?:\d+\.\s*)?(.+?)\s*$') {
            $title = $Matches[1]
            $key = $null
            # every heading any template version names is a keyed section here; which four a brief must hold is the version's (Test-JqitMorningBrief)
            foreach ($k in @('Executive Summary', 'Rate Card', 'Decisions', 'Actions', 'Design Assurance', 'Build Assurance')) {
                if ($title -match ('(?i)^' + [regex]::Escape($k) + '\b')) { $key = $k; break }
            }
            $out += [pscustomobject]@{ Key = $key; Title = $title; Index = $i }
        }
    }
    return $out
}

function Get-JqitMorningBriefBlock {
    <# The records strictly between a section's heading and the next level-2 heading ($null section = empty). #>
    param([Parameter(Mandatory)] $Records, [Parameter(Mandatory)] $Sections, [Parameter(Mandatory)] [string] $Key)
    $recs = @($Records)
    $secs = @($Sections)
    for ($s = 0; $s -lt $secs.Count; $s++) {
        if ($secs[$s].Key -ne $Key) { continue }
        $from = $secs[$s].Index + 1
        $to = if ($s + 1 -lt $secs.Count) { $secs[$s + 1].Index - 1 } else { $recs.Count - 1 }
        if ($to -lt $from) { return @() }
        return @($recs[$from..$to])
    }
    return @()
}

function Get-JqitMorningLeadRecordsV7 {
    <# The records the register judges for prose in a v0.7 or later brief: each line of each filled cell of the Risks table, each line for the owner under the summary line of section 3 and of section 4, and each filled Action
       cell of their findings tables - the lead's words, one record for each line, bullets and bold marks left as written. A line holding a placeholder is not prose and is left out; the placeholder rules fail it. #>
    param([Parameter(Mandatory)] $Records, [Parameter(Mandatory)] $Sections)
    $recs = @($Records)
    $out = New-Object System.Collections.Generic.List[object]
    $addLines = {
        param($Rec, [string] $Cell, [string] $Kind = 'prose')
        foreach ($ln in @($Cell -split '<br>')) {
            $x = $ln.Trim() -replace '^\s*[•*+-]\s+', ''
            # every line is one bullet of the lead's words: the scan's paragraph rule restarts at a bullet, so one-line acts and bullets that end in a full stop are not run together into a paragraph
            if ($x -and $x -notmatch '\{\{') { $out.Add([pscustomobject]@{ File = $Rec.File; Line = $Rec.Line; Text = ('- ' + $x); Kind = $Kind }) }
        }
    }
    $sum = @(Get-JqitMorningBriefBlock -Records $recs -Sections $Sections -Key 'Executive Summary')
    $rt = Get-JqitMorningBriefTable -Records $sum -Header @('Risk', 'Impact', 'Mitigation', 'Owner', 'Due')
    # the Owner and Due cells name roles and dates, not prose: they go to the register scan but not to the machinery-vocabulary check
    if ($rt.Found) { foreach ($row in $rt.Rows) { $ci = -1; foreach ($c in @($row.Cells)) { $ci++; & $addLines $row.Rec ([string]$c) $(if ($ci -ge 3) { 'owner' } else { 'prose' }) } } }
    foreach ($key in 'Design Assurance', 'Build Assurance') {
        $ab = @(Get-JqitMorningBriefBlock -Records $recs -Sections $Sections -Key $key)
        $tbl = Get-JqitMorningBriefTable -Records $ab -Header @('Finding', 'Count', 'Status', 'Action')
        $stop = $(if ($tbl.Found) { $tbl.Header.Line } else { [int]::MaxValue })
        foreach ($rec in $ab) {
            $t = [string]$rec.Text
            if ($rec.Line -ge $stop) { break }
            if ($t -match '^\s*$' -or $t -match '^\s*(?:\{\{n\}\}|\d+) (?:design|building) decisions? since the last brief') { continue }
            & $addLines $rec $t
        }
        if ($tbl.Found) { foreach ($row in $tbl.Rows) { if ($row.Cells.Count -eq 4) { & $addLines $row.Rec ([string]$row.Cells[3]) } } }
    }
    return $out.ToArray()
}

function Get-JqitMorningSummaryBodyRecords {
    <# The records the register judges for prose: the bullets under "High-level summary" in section 1 (the lead's words), and nothing
       else. The bone and ladder tables are generated or filled cells, judged for shape by Test-JqitMorningBrief. A placeholder
       bullet is not prose and is left out; the placeholder rules already fail it. #>
    param([Parameter(Mandatory)] $Records)
    $secs = @(Get-JqitMorningBriefSections -Records $Records)
    # template v0.7 and later has no High-level summary: the lead's words are in the Risks table, the lines for the owner under the section 3 and 4 summaries and the findings' Action cells, and the register judges those
    $first = @($Records | Select-Object -First 1)
    $vm = $(if ($first.Count -gt 0) { [regex]::Match([string]$first[0].Text, '^<!-- template: morning-brief v(\S+) -->$') } else { $null })
    if ($null -ne $vm -and $vm.Success) {
        $isNew = $false
        try { $isNew = ([version]$vm.Groups[1].Value) -ge ([version]'0.7') } catch { $isNew = $true }
        if ($isNew) { return @(Get-JqitMorningLeadRecordsV7 -Records $Records -Sections $secs) }
    }
    $block = @(Get-JqitMorningBriefBlock -Records $Records -Sections $secs -Key 'Executive Summary')
    $out = @()
    $in = $false
    foreach ($rec in $block) {
        $t = [string]$rec.Text
        if ($t -match '^\*\*High-level summary\*\*') { $in = $true; continue }
        if ($in -and $t -match '^\*\*') { break }
        if ($in -and $t -match '^\s*[-*+]\s+' -and $t -notmatch '\{\{') { $out += $rec }
    }
    return $out
}

function Measure-JqitMorningSummaryWords {
    <# Words in the High-level summary bullets, lozenges (code spans) excluded. 0 when there are none. #>
    param([Parameter(Mandatory)] $Records)
    $n = 0
    foreach ($rec in @(Get-JqitMorningSummaryBodyRecords -Records $Records)) {
        $t = Remove-JqitNonProse -Text ([string]$rec.Text)
        $n += (Measure-JqitWords -Sentence $t)
    }
    return $n
}

function Split-JqitMorningBriefRow {
    <# A Markdown table row as its trimmed cells (an empty cell stays), or $null when the line is not a table row. #>
    param([string] $Text)
    $t = ([string]$Text).Trim()
    if ($t -notmatch '^\|') { return $null }
    $inner = $t.Substring(1)
    if ($inner.EndsWith('|')) { $inner = $inner.Substring(0, $inner.Length - 1) }
    $cells = @($inner.Split('|') | ForEach-Object { $_.Trim() })
    return , $cells
}

function Get-JqitMorningBriefTable {
    <# In a record list, the first table whose header cells equal -Header: { Found; Header (the record); Rows } where each row is { Rec; Cells }.
       The rows run from under the separator line to the first line that is not a table row. #>
    param([Parameter(Mandatory)] $Records, [Parameter(Mandatory)] [AllowEmptyString()] [string[]] $Header)
    $recs = @($Records)
    for ($i = 0; $i -lt $recs.Count; $i++) {
        $cells = Split-JqitMorningBriefRow -Text ([string]$recs[$i].Text)
        if ($null -eq $cells -or $cells.Count -ne $Header.Count) { continue }
        $same = $true
        for ($c = 0; $c -lt $Header.Count; $c++) { if ($cells[$c] -cne $Header[$c]) { $same = $false; break } }
        if (-not $same) { continue }
        $rows = @()
        $j = $i + 1
        if ($j -lt $recs.Count) {
            $sep = Split-JqitMorningBriefRow -Text ([string]$recs[$j].Text)
            if ($null -ne $sep -and @($sep | Where-Object { $_ -match '^:?-{3,}:?$' }).Count -eq $sep.Count) { $j++ }
        }
        while ($j -lt $recs.Count) {
            $rc = Split-JqitMorningBriefRow -Text ([string]$recs[$j].Text)
            if ($null -eq $rc) { break }
            $rows += [pscustomobject]@{ Rec = $recs[$j]; Cells = $rc }
            $j++
        }
        return [pscustomobject]@{ Found = $true; Header = $recs[$i]; Rows = $rows }
    }
    return [pscustomobject]@{ Found = $false; Header = $null; Rows = @() }
}

function Get-JqitMorningBriefCellSeverity {
    <# A status cell as 0 (ON TRACK), 1 (AT RISK), 2 (OFF TRACK) when it is exactly one code-span lozenge, else -1. #>
    param([string] $Cell)
    $c = ([string]$Cell).Trim().Replace([string][char]0x00A0, ' ')
    if ($c -ceq '`🟢 ON TRACK`') { return 0 }
    if ($c -ceq '`🟡 AT RISK`') { return 1 }
    if ($c -ceq '`🔴 OFF TRACK`') { return 2 }
    return -1
}

function Get-JqitMorningBriefRuleCommentPattern {
    <# The one pattern for a rule or fill-point comment line of template 0.10 part F ("<!-- rule N.N: ... -->" and "<!-- fill: ... -->"): alone on its line, spaces, tabs and no-break spaces before it, exactly one "-->" and it is the end of the line.
       The check strips lines that match it before it judges the brief, and the delivery strips the same lines from the owner's copy, so what the check does not read is exactly what the owner is not shown. #>
    return '^[ \t\u00A0]*<!--\s*(?:rule \d+\.\d+|fill)\b(?:(?!-->).)*-->\s*$'
}

function Get-JqitMorningBriefCellVendor {
    <# The vendor a tuning-table cell belongs to, read from the model name in it: a Claude family (Haiku, Sonnet, Opus, Fable) is Claude; Luna, Terra, a gpt- model or the word Codex is Codex; anything else is ''. #>
    param([string] $Cell)
    if ($Cell -match '(?i)\b(?:Haiku|Sonnet|Opus|Fable)\b') { return 'Claude' }
    if ($Cell -match '(?i)\b(?:Luna|Terra|Codex)\b|(?i)\bgpt-\S+') { return 'Codex' }
    return ''
}

function Get-JqitMorningBriefJobVendors {
    <# The vendors that had at least one job, read from the prep text and the readout text it names: a Claude cell line "- <class> . <cell> . tasks N . ..." with N above 0 is Claude; a row of the readout's
       "Tuning table, Claude and Codex" ("| Vendor | ... | Tasks | ...") with Tasks above 0 is that row's vendor. #>
    param([string] $Text)
    $seen = New-Object System.Collections.Generic.List[string]
    $taskCol = -1
    foreach ($line in @(([string]$Text) -split "`r?`n")) {
        $m = [regex]::Match($line, '^\s*[-*]\s+.+? \S+ tasks (?<n>[0-9]{1,9}) \S+ ')
        if ($m.Success -and [int]$m.Groups['n'].Value -gt 0 -and $seen -cnotcontains 'Claude') { $seen.Add('Claude'); continue }
        $cells = Split-JqitMorningBriefRow -Text $line
        if ($null -eq $cells) { $taskCol = -1; continue }
        if ($cells.Count -ge 4 -and $cells[0] -ceq 'Vendor') { $taskCol = [array]::FindIndex(@($cells), [Predicate[string]]{ param($x) $x -cmatch '^Tasks(?: over 7 days(?: plus the overnight window from [0-9]{4}-[0-9]{2}-[0-9]{2})?)?$' }); continue }
        if ($taskCol -lt 0 -or $cells.Count -le $taskCol -or $cells[0] -match '^:?-{3,}:?$') { continue }
        if ($cells[$taskCol] -match '^[0-9]{1,9}$' -and [int]$cells[$taskCol] -gt 0 -and $cells[0] -and $seen -cnotcontains $cells[0]) { $seen.Add($cells[0]) }
    }
    return $seen.ToArray()
}

function Test-JqitMorningBriefShapeV7 {
    <# True when a brief of this template version is judged by the v0.7 rules (; owner ruling of 2026-11-13): the Executive Summary is the progress block and the Risks table, the Rate Card is accounts, the model rate
       card with its tuning table and the runner pools, and sections 3 and 4 are summaries by finding. A version that does not parse is judged by the newest rules. #>
    param([string] $Version)
    try { return ([version]$Version) -ge ([version]'0.7') } catch { return $true }
}

function Test-JqitMorningBriefBlockV13 {
    <# (template v0.13; the owner's approved shape of 22 November, review draft v0.8): the problems of one progress fence, as plain sentences, an empty list when it holds the approved block. The block is bar 1 (the heading
       "Initiative: <name>, ...", its bar, one row for each phase and ONE history line), bar 2 ("Phase n, the next release", its bar and the release gate as ONE line), "Fleet productivity" (the occupancy heading with its bar, or
       "Fleet occupancy: not measured" and no bar; the ready tasks; one line for each fast track against the previous brief) and each fast track as "FTn: <name>", its bar and one line. The Open work bar, the lifecycle lines,
       the " - tasks done +n (N hours)" suffix and the "Fast track 1:" heading are gone. #>
    param([string[]] $Lines)
    $p = New-Object System.Collections.Generic.List[string]
    $ls = @($Lines | ForEach-Object { ([string]$_).TrimEnd() })
    $barRx = '^[' + [char]0x2588 + [char]0x2591 + ']{20} \d{1,3}% ' + [char]0x00B7 + ' \d+/\d+ tasks$'
    # (c), ruling 2026-12-17 (narrow): a bar slot may hold the exact token "not measured" in place of a bar, because no prep line holds that bar's figure. Nothing else is accepted in its place.
    $isBar = { param([string] $s) return (($s -cmatch $barRx) -or ($s -ceq 'not measured')) }
    $occRx = '^[' + [char]0x2588 + [char]0x2591 + ']{20} \d{1,3}% ' + [char]0x00B7 + ' average \d+(?:\.\d+)? live ' + [char]0x00B7 + ' peak \d+$'
    $dot = [string][char]0x00B7
    $idx = { param([string] $Rx) $r = New-Object System.Collections.Generic.List[int]; for ($i = 0; $i -lt $ls.Count; $i++) { if ($ls[$i] -cmatch $Rx) { $r.Add($i) } }; return @($r.ToArray()) }
    $bad = @($ls | Where-Object { $_ -cmatch '^Open work\b' -or $_ -cmatch '^(?:Enters|Placed|Waiting|Leaves|Freshness): ' -or $_ -cmatch ' - tasks done (?:[+-]\d+|not measured) \(' -or $_ -cmatch '^Fast track \d+:' -or $_ -cmatch '^Phase \d+/\d+' -or $_ -cmatch '^Productivity: ' })
    if ($bad.Count -gt 0) { $p.Add('the block carries a line that left it (the Open work bar, a lifecycle line, a tasks-done suffix, a "Fast track 1:" heading or a Productivity line)') }
    $init = @(& $idx '^Initiative: \S.*$')
    $phase = @(& $idx '^Phase \d+, the next release$')
    $fleet = @(& $idx '^Fleet productivity$')
    if ($init.Count -ne 1 -or $init[0] -ne 0) { $p.Add('the block opens with one line "Initiative: <name>, <n> phases" (bar 1)') }
    elseif ($ls.Count -lt 2 -or -not (& $isBar $ls[1])) { $p.Add('bar 1 has its bar line under the Initiative heading ("<bar> n% ' + $dot + ' done/total tasks")') }
    # (c): a phase row is "· done/total - Pn", or "· not measured - Pn" where no prep line holds it; any other line of that shape is a near miss and fires
    $rowRx = '^' + $dot + ' (?:\d+/\d+|not measured) - P\d+$'
    if ((@(& $idx $rowRx).Count -lt 1) -or (@($ls | Where-Object { $_ -cmatch ('^' + $dot + ' .* - P\d+$') -and $_ -cnotmatch $rowRx }).Count -gt 0)) { $p.Add('bar 1 has one row for each phase ("' + $dot + ' done/total - Pn")') }
    if (@(& $idx ('^' + $dot + ' (?:\d+|not measured) done earlier - .+, not counted$')).Count -ne 1) { $p.Add('bar 1 has ONE history line "' + $dot + ' N done earlier - <label>, not counted"') }
    if ($phase.Count -ne 1) { $p.Add('the block has one bar 2 headed "Phase n, the next release"') }
    else {
        if ($phase[0] + 1 -ge $ls.Count -or -not (& $isBar $ls[$phase[0] + 1])) { $p.Add('bar 2 has its bar line under its heading') }
        if (@(& $idx ('^' + $dot + ' release gate - (?:\d+ of \d+ rows green ' + $dot + ' \d+ not yet measured|not measured)$')).Count -ne 1) { $p.Add('bar 2 has the release gate as ONE line "' + $dot + ' release gate - g of m rows green ' + $dot + ' k not yet measured"') }
    }
    if ($fleet.Count -ne 1) { $p.Add('the block has one "Fleet productivity" part') }
    else {
        $heads = @(& $idx '^Fleet occupancy \(cap \d+ workers\)$')
        $none = @(& $idx '^Fleet occupancy: not measured(?: \(.+\))?$')
        if ($heads.Count -eq 1 -and $none.Count -eq 0) {
            if ($heads[0] + 1 -ge $ls.Count -or $ls[$heads[0] + 1] -cnotmatch $occRx) { $p.Add('the occupancy heading has its bar line under it ("<bar> n% ' + $dot + ' average x live ' + $dot + ' peak p")') }
        } elseif ($heads.Count -eq 0 -and $none.Count -eq 1) {
            if (@($ls | Where-Object { $_ -cmatch ('average \d+(?:\.\d+)? live ' + $dot + ' peak') }).Count -gt 0) { $p.Add('a morning with no occupancy reading prints "Fleet occupancy: not measured" and no bar') }
        } else { $p.Add('the Fleet productivity part has the occupancy heading and bar, or "Fleet occupancy: not measured" with no bar, and not both') }
        $readyN = @(& $idx ('^' + $dot + ' (?:\d+ ready tasks? in the queue|ready tasks in the queue: not measured)$')).Count
        if (($heads.Count -eq 1 -and $readyN -ne 1) -or $readyN -gt 1) { $p.Add('the Fleet productivity part has ONE line "' + $dot + ' N ready tasks in the queue" under the occupancy bar') }
        # (c): the closed figure and the previous brief delta may each read "not measured" (exact token, no prep line holds them)
        $ftRx = '^' + $dot + ' FT\d+ - (?:\d+(?:\.\d+)?|not measured) dev-days closed in the last 24 h ' + $dot + ' previous brief(?: \d+(?:\.\d+)?(?: ' + $dot + ' (?:' + [char]0x25B2 + '|' + [char]0x25BC + ') \d+%| ' + $dot + ' no change)?|: no figure|: not measured)$'
        foreach ($ln in @($ls | Where-Object { $_ -cmatch ('^' + $dot + ' FT\d+ ') })) { if ($ln -cnotmatch $ftRx) { $p.Add('a fast track line of Fleet productivity reads "' + $dot + ' FTn - D dev-days closed in the last 24 h ' + $dot + ' previous brief P ' + $dot + ' ' + [char]0x25B2 + ' C%", or "previous brief: no figure"') } }
    }
    foreach ($fi in @(& $idx '^FT\d+: \S.*$')) {
        if ($fi + 2 -ge $ls.Count -or -not (& $isBar $ls[$fi + 1]) -or $ls[$fi + 2] -cnotmatch ('^' + $dot + ' (?:\d+(?:\.\d+)?|not measured) dev-days left ' + $dot + ' (?:\d+ tasks? unsized|not measured unsized)$')) { $p.Add('a fast track is its name "FTn: <name>", its bar line and ONE line "' + $dot + ' D dev-days left ' + $dot + ' U tasks unsized"') }
    }
    if ($init.Count -eq 1 -and $phase.Count -eq 1 -and $phase[0] -lt $init[0]) { $p.Add('the parts read out of order: bar 1, bar 2, Fleet productivity, the fast tracks') }
    if ($phase.Count -eq 1 -and $fleet.Count -eq 1 -and $fleet[0] -lt $phase[0]) { $p.Add('the parts read out of order: bar 1, bar 2, Fleet productivity, the fast tracks') }
    return @($p.ToArray() | Select-Object -Unique)
}

function Test-JqitMorningBriefV7 {
    <# The v0.7 rules, added beside the shared ones (template, placeholders, section order, lozenge shape, cell prose), which still judge a v0.7 brief. A v0.7 brief is not judged by the bones, ladder, names-check,
       services, worker-cap, audit-row or Since rules, because the content they judge is gone from the template; each of the rules below judges the content that took its place. Rule families:
       summary-shape, brief-progress, brief-risks, brief-rate-card, brief-accounts-notes, brief-model-card, brief-runner-pools, brief-dates, brief-not-measured, brief-no-pointer, brief-decisions, brief-ends, brief-target. #>
    param([Parameter(Mandatory)] $Recs, [Parameter(Mandatory)] $Secs, [Parameter(Mandatory)] [scriptblock] $Add, [string] $LozRx, [string] $AuditRx, [string] $ShapeVer = '0.9', $Register = @{})
    $out = @()
    $recs = @($Recs); $secs = @($Secs)
    # template 0.10 (; decisions of 2026-11-14, the rules page section 4): the strict rules below apply to a brief that declares 0.10 or later; an older brief is judged by the rules it was written under
    $v10 = $false
    try { $v10 = ([version]$ShapeVer) -ge ([version]'0.10') } catch { $v10 = $true }
    # template 0.13 (; decisions of 2026-11-23): the owner's approved shape of 22 November - the progress block, the Actions table, the tuning table by Model; a brief that declares 0.13 or later is judged by these rules
    $v13 = $false
    # a brief that names a major of 1 or more (the one-version scheme, v5.0.0 today) keeps the shape rules it was judged by; only a 0.x brief at 0.13 or later takes the new ones
    try { $v13 = ((([version]$ShapeVer) -ge ([version]'0.13')) -and (([version]$ShapeVer).Major -eq 0)) } catch { $v13 = $false }
    $nb = [string][char]0x00A0
    # the records that are brief text: outside the generator hints block, and (for the line rules) outside a fence
    $vis = New-Object System.Collections.Generic.List[object]
    $visNoFence = New-Object System.Collections.Generic.List[object]
    $inHints = $false; $inFence = $false
    for ($i = 0; $i -lt $recs.Count; $i++) {
        $t = [string]$recs[$i].Text
        if ($t -match '^\s*<!--\s*generator hints') { $inHints = $true }
        if ($inHints) { if ($t -match '-->\s*$') { $inHints = $false }; continue }
        $vis.Add($recs[$i])
        if ($t -match '^\s*(```|~~~)') { $inFence = -not $inFence; continue }
        if (-not $inFence) { $visNoFence.Add($recs[$i]) }
    }
    $hintLines = New-Object 'System.Collections.Generic.HashSet[int]'
    # the data rows of the scheduled tasks table; their Schedule and Status cells are judged by the table's own rule, not by the dates and not-measured rules below
    $schedLines = New-Object 'System.Collections.Generic.HashSet[int]'
    foreach ($sr in @(Get-JqitScheduledTasksTableRecords -Records $recs)) { [void]$schedLines.Add([int]$sr.Line) }
    $inH = $false
    foreach ($r in $recs) {
        if (([string]$r.Text) -match '^\s*<!--\s*generator hints') { $inH = $true }
        if ($inH) { [void]$hintLines.Add([int]$r.Line); if (([string]$r.Text) -match '-->\s*$') { $inH = $false } }
    }
    $blockOf = { param([string] $Key) @(Get-JqitMorningBriefBlock -Records $recs -Sections $secs -Key $Key | Where-Object { -not $hintLines.Contains([int]$_.Line) }) }
    $rowsOf = { param($Block, [string[]] $Header) Get-JqitMorningBriefTable -Records $Block -Header $Header }

    # ---- Section 1: the High-level progress label and its content, then the Risks table (items 2 and 3)
    $s1 = & $blockOf 'Executive Summary'
    $sumTxt = @($s1 | ForEach-Object { [string]$_.Text })
    foreach ($old in @('High-level summary', 'Alignment with the target state', 'The ladder')) {
        $hit = @($s1 | Where-Object { [string]$_.Text -match ('^\*\*' + [regex]::Escape($old)) } | Select-Object -First 1)
        if ($hit.Count -gt 0) { $out += & $Add $hit[0] 'summary-shape' 'fail' ('section 1 of template v0.7 has no "{0}": it is the High-level progress and the Risks table' -f $old) }
    }
    $progAt = -1; $riskAt = -1
    for ($i = 0; $i -lt $sumTxt.Count; $i++) {
        if ($progAt -lt 0 -and $sumTxt[$i] -match '^\*\*High-level progress\*\*') { $progAt = $i }
        if ($riskAt -lt 0 -and $sumTxt[$i] -match '^\*\*Risks\*\*\s*$') { $riskAt = $i }
    }
    if ($progAt -lt 0 -or $riskAt -lt 0 -or $progAt -gt $riskAt) {
        $out += & $Add $(if ($s1.Count -gt 0) { $s1[0] } else { $null }) 'summary-shape' 'fail' 'section 1 reads "High-level progress" then "Risks" (two bold labels, in that order)'
    } else {
        $label = $sumTxt[$progAt]
        $hoursM = [regex]::Match($label, '^\*\*High-level progress\*\* \((?:last (?<h>\d+(?:\.\d+)?) hours, since the previous brief|since the previous brief: not measured)\)\s*$')
        if (-not $hoursM.Success) {
            $out += & $Add $s1[$progAt] 'brief-progress' 'fail' 'the label reads "High-level progress (last N hours, since the previous brief)", with N the actual hours (or "(since the previous brief: not measured)" when it could not be read)'
        }
        $region = $(if ($riskAt - $progAt -gt 1) { ($sumTxt[($progAt + 1)..($riskAt - 1)] -join "`n").Trim() } else { '' })
        # decisions of 2026-11-13: one block for each initiative that moved - a bold name linked to the dashboard with "phase n of m" and one fence, the dashboard's Initiative block, its Phase block ( or, on the governance page, its Open work block) with
        # the heading extended by " - tasks done +n (N hours)", and (only when that repository lists a fast track) "Fast track 1: <name> - tasks done +n (N hours)" with three dashboard lines. The render draws no bar of its own.
        $block = '\*\*\[[^\]]+\]\(https://[^)]+\)\*\* - phase \d+ of \d+\n\n```\n[^`]*?```'
        $okRegion = ($region -ceq 'No initiative moved since the previous brief.') -or ($region -match '^Not measured: .+') -or ($region -match ('^(?:' + $block + '\n*)+$'))
        if (-not $okRegion) {
            $out += & $Add $s1[$progAt] 'brief-progress' 'fail' 'under the label comes one block for each initiative that moved (a bold name linked to the dashboard with "phase n of m", then the dashboard fence), or the one sentence "No initiative moved since the previous brief."'
        } else {
            foreach ($fm in [regex]::Matches($region, '```\n([^`]*?)```')) {
                $fl = @($fm.Groups[1].Value -split "`n")
                if ($v13) {
                    # the approved block, part by part (the render draws bar 1, bar 2, the occupancy bar and each fast track by one rule)
                    foreach ($bp in @(Test-JqitMorningBriefBlockV13 -Lines $fl)) { $out += & $Add $s1[$progAt] 'brief-progress' 'fail' ('the progress block of template 0.13: ' + $bp) }
                    continue
                }
                $ext =@($fl | Where-Object { $_ -cmatch '^(?:Initiative|Phase \d+/\d+|Open work)\b.* - tasks done (?:[+-]\d+|not measured) \((?<h>\d+(?:\.\d+)?) hours\)$' })
                if ($ext.Count -ne 1) { $out += & $Add $s1[$progAt] 'brief-progress' 'fail' 'each fence has its Phase heading, Open work heading or, with no active block, Initiative heading extended by " - tasks done +n (N hours)", once' }
                if (@($fl | Where-Object { $_ -cmatch '^(?:done|added|dev-days left|unattended ready)\s' }).Count -gt 0) { $out += & $Add $s1[$progAt] 'brief-progress' 'fail' 'the render draws no bar of its own: no done, added, dev-days left or unattended ready line - every bar is the dashboard''s' }
                if (@($fl | Where-Object { $_ -cmatch '^Fast track 1: ' -and $_ -cnotmatch '^Fast track 1: (?:.+ - tasks done (?:[+-]\d+|not measured) \(\d+(?:\.\d+)? hours\)|not measured: \S.*)$' }).Count -gt 0) { $out += & $Add $s1[$progAt] 'brief-progress' 'fail' 'the track part reads "Fast track 1: <name> - tasks done +n (N hours)", or "Fast track 1: not measured: <why>"' }
                if ($hoursM.Success -and $hoursM.Groups['h'].Success) {
                    foreach ($hm in [regex]::Matches($fm.Groups[1].Value, '\((\d+(?:\.\d+)?) hours\)')) {
                        if ($hm.Groups[1].Value -cne $hoursM.Groups['h'].Value) { $out += & $Add $s1[$progAt] 'brief-progress' 'fail' ('the label says {0} hours and a heading says {1}' -f $hoursM.Groups['h'].Value, $hm.Groups[1].Value) }
                    }
                }
            }
            if ($region -match '(?m)^Since the last brief') { $out += & $Add $s1[$progAt] 'brief-progress' 'fail' 'the Since the last brief block is gone: its figures sit on the dashboard headings' }
        }
        $rb = @($s1 | Select-Object -Skip $riskAt)
        $rt = & $rowsOf $rb @('Risk', 'Impact', 'Mitigation', 'Owner', 'Due')
        if (-not $rt.Found) {
            $out += & $Add $s1[$riskAt] 'brief-risks' 'fail' 'the Risks table is missing or its header is not "Risk | Impact | Mitigation | Owner | Due"'
        } else {
            if ($rt.Rows.Count -gt 7) { $out += & $Add $rt.Header 'brief-risks' 'fail' ('the Risks table has {0} rows: seven at most' -f $rt.Rows.Count) }
            foreach ($row in $rt.Rows) {
                if ([string]$row.Rec.Text -match '\{\{') { continue }
                if ($row.Cells.Count -ne 5 -or @($row.Cells | Where-Object { [string]::IsNullOrWhiteSpace($_) }).Count -gt 0) { $out += & $Add $row.Rec 'brief-risks' 'fail' 'a Risks row has five cells, none empty'; continue }
                foreach ($d in @($row.Cells[4] -split '<br>' | ForEach-Object { $_.Trim() } | Where-Object { $_ })) {
                    if ($d -cnotmatch '^\d{2}/\d{2}/\d{4}$') { $out += & $Add $row.Rec 'brief-risks' 'fail' ('a Risks due date is DD/MM/YYYY, one to a line: "{0}"' -f $d) }
                }
            }
        }
        if ($v13) {
            # (template 0.13, page rule 3.5; the owner's request of 2026-11-22): straight after the Risks table, the label "Actions", one table "# | Action | Rationale | Recommendation" with numbered rows, and under it the one quick-response line
            $lastRisk13 = $(if ($rt.Found -and $rt.Rows.Count -gt 0) { [int]$rt.Rows[$rt.Rows.Count - 1].Rec.Line } elseif ($rt.Found) { [int]$rt.Header.Line } else { [int]$s1[$riskAt].Line })
            $after13 = @($rb | Where-Object { [int]$_.Line -gt $lastRisk13 -and -not [string]::IsNullOrWhiteSpace([string]$_.Text) })
            $act13 = & $rowsOf $after13 @('#', 'Action', 'Rationale', 'Recommendation')
            if ($after13.Count -lt 2 -or ([string]$after13[0].Text).Trim() -cne '**Actions**' -or -not $act13.Found -or [int]$act13.Header.Line -ne [int]$after13[1].Line) {
                $out += & $Add $(if ($after13.Count -gt 0) { $after13[0] } else { $s1[$riskAt] }) 'brief-owner-actions' 'fail' 'straight after the Risks table comes the label "**Actions**" and one table headed "# | Action | Rationale | Recommendation": every act that is the owner''s own, numbered from 1, or the one row for his dashboard tasks (page rule 3.5)'
            } elseif ($act13.Rows.Count -eq 0) {
                $out += & $Add $act13.Header 'brief-owner-actions' 'fail' 'the Actions table has at least one row: with nothing else, the one row is the owner''s dashboard tasks'
            } else {
                $n13 = 0
                foreach ($row in $act13.Rows) {
                    $n13++
                    if ([string]$row.Rec.Text -match '\{\{') { $out += & $Add $row.Rec 'brief-action-cell' 'fail' 'an Actions row still holds its placeholder: the architect writes every row before delivery (page rules 3.2 and 3.5)'; continue }
                    if ($row.Cells.Count -ne 4 -or @($row.Cells | Where-Object { [string]::IsNullOrWhiteSpace($_) }).Count -gt 0) { $out += & $Add $row.Rec 'brief-owner-actions' 'fail' 'an Actions row has four cells (#, Action, Rationale, Recommendation), none empty'; continue }
                    if ([string]$row.Cells[0] -cne [string]$n13) { $out += & $Add $row.Rec 'brief-owner-actions' 'fail' ('the Actions rows are numbered 1, 2, 3 in order: row {0} reads "{1}"' -f $n13, $row.Cells[0]) }
                }
                $lastAct = [int]$act13.Rows[$act13.Rows.Count - 1].Rec.Line
                $under13 = @($after13 | Where-Object { [int]$_.Line -gt $lastAct } | Select-Object -First 1)
                if ($under13.Count -eq 0 -or ([string]$under13[0].Text).Trim() -cnotmatch '^Quick response: answer by row number, and yes takes the recommendation\. For example: `[^`]+`$') {
                    $out += & $Add $(if ($under13.Count -gt 0) { $under13[0] } else { $act13.Header }) 'brief-owner-actions' 'fail' 'under the Actions table comes the one line "Quick response: answer by row number, and yes takes the recommendation. For example: `3 yes, 5 yes`" (page rule 3.5)'
                }
            }
        } elseif ($v10) {
            # page 3.5: straight after the Risks table, the label "Actions on you" and one table "Action | Why | Due" of every act that is the owner's own; with none, one row says so
            $lastRisk =$(if ($rt.Found -and $rt.Rows.Count -gt 0) { [int]$rt.Rows[$rt.Rows.Count - 1].Rec.Line } elseif ($rt.Found) { [int]$rt.Header.Line } else { [int]$s1[$riskAt].Line })
            $afterRisks = @($rb | Where-Object { [int]$_.Line -gt $lastRisk -and -not [string]::IsNullOrWhiteSpace([string]$_.Text) })
            $actT = & $rowsOf $afterRisks @('Action', 'Why', 'Due')
            if ($afterRisks.Count -lt 2 -or ([string]$afterRisks[0].Text).Trim() -cne '**Actions on you**' -or -not $actT.Found -or [int]$actT.Header.Line -ne [int]$afterRisks[1].Line) {
                $out += & $Add $(if ($afterRisks.Count -gt 0) { $afterRisks[0] } else { $s1[$riskAt] }) 'brief-owner-actions' 'fail' 'straight after the Risks table comes the label "**Actions on you**" and one table headed "Action | Why | Due": every act that is the owner''s own, or one row that says there is none (page rule 3.5)'
            } elseif ($actT.Rows.Count -eq 0) {
                $out += & $Add $actT.Header 'brief-owner-actions' 'fail' 'the Actions on you table has at least one row: with no act for the owner, one row says so'
            } else {
                foreach ($row in $actT.Rows) {
                    if ([string]$row.Rec.Text -match '\{\{') { $out += & $Add $row.Rec 'brief-action-cell' 'fail' 'an Actions on you row still holds its placeholder: the architect writes every row before delivery (page rules 3.2 and 3.5)'; continue }
                    if ($row.Cells.Count -ne 3 -or @($row.Cells | Where-Object { [string]::IsNullOrWhiteSpace($_) }).Count -gt 0) { $out += & $Add $row.Rec 'brief-owner-actions' 'fail' 'an Actions on you row has three cells (Action, Why, Due), none empty'; continue }
                    foreach ($d in @($row.Cells[2] -split '<br>' | ForEach-Object { $_.Trim() } | Where-Object { $_ })) {
                        if ($d -cnotmatch '^\d{2}/\d{2}/\d{4}$' -and $d -cne 'your call') { $out += & $Add $row.Rec 'brief-owner-actions' 'fail' ('an Actions on you Due is DD/MM/YYYY or "your call", one to a line: "{0}"' -f $d) }
                    }
                }
            }
        }
    }

    # ---- Section 2, the Rate Card: (a) accounts and credits, (b) the model rate card and its tuning table, (c) the runner pools (items 4, 5 and 6)
    $rate = & $blockOf 'Rate Card'
    if (@($secs | Where-Object { $_.Key -eq 'Rate Card' }).Count -gt 0) {
        $mark = @{}
        foreach ($pair in @(@('a', '^\(a\) Accounts and credits\.$'), @('b', '^\(b\) Model rate card\.$'), @('c', '^\(c\) Runner pools\.$'))) {
            $hit = @($rate | Where-Object { ([string]$_.Text).Trim() -match $pair[1] } | Select-Object -First 1)
            if ($hit.Count -eq 0) { $out += & $Add $null 'brief-rate-card' 'fail' ('the Rate Card has no "({0})" part in the template''s wording' -f $pair[0]) } else { $mark[$pair[0]] = $hit[0] }
        }
        if ($mark.Count -eq 3 -and (($mark['a'].Line -gt $mark['b'].Line) -or ($mark['b'].Line -gt $mark['c'].Line))) { $out += & $Add $mark['a'] 'brief-rate-card' 'fail' 'the Rate Card parts read out of order: (a), (b), (c)' }
        # the accounts table: template 0.9 adds the Login expires column (decision of 2026-11-13); 0.7 and 0.8 have five columns
        $acct = & $rowsOf $rate @('Resource', 'Total', 'Expiry', 'Login expires', 'Spent', 'Verdict')
        $six = $acct.Found
        if (-not $six) { $acct = & $rowsOf $rate @('Resource', 'Total', 'Expiry', 'Spent', 'Verdict') }
        $wantSix = $true
        try { $wantSix = ([version]$ShapeVer) -ge ([version]'0.9') } catch { $wantSix = $true }
        if ($acct.Found -and $six -ne $wantSix) { $out += & $Add $acct.Header 'brief-rate-card' 'fail' $(if ($wantSix) { 'template 0.9 has the Login expires column: the accounts table is "Resource | Total | Expiry | Login expires | Spent | Verdict"' } else { 'the Login expires column is template 0.9''s: a brief that declares an earlier version has the five-column accounts table' }) }
        $nCells = $(if ($six) { 6 } else { 5 }); $vi = $nCells - 1
        $redLoz = '`' + [string][char]::ConvertFromUtf32(0x1F534) + [string][char]0x00A0 + 'OFF' + [string][char]0x00A0 + 'TRACK`'
        $timeRx = '^(?:\d+ h left|\d+ d \d+ h left|\d+ d left|\d+ d \d+ h ago|renews in \d+ d|n/a|not measured: \S.*)$'
        $timeHours = { param([string] $T) $m = [regex]::Match($T, '^(?:(?<d>\d+) d )?(?:(?<h>\d+) h )?left$'); if (-not $m.Success) { return -1 }; $d = $(if ($m.Groups['d'].Success) { [int]$m.Groups['d'].Value } else { 0 }); $h = $(if ($m.Groups['h'].Success) { [int]$m.Groups['h'].Value } else { 0 }); return ($d * 24 + $h) }
        if (-not $acct.Found) {
            $out += & $Add $null 'brief-rate-card' 'fail' $(if ($six) { 'part (a) has no table headed "Resource | Total | Expiry | Login expires | Spent | Verdict"' } else { 'part (a) has no table headed "Resource | Total | Expiry | Spent | Verdict"' })
        } else {
            if ($acct.Rows.Count -eq 0 -or $acct.Rows[0].Cells[0] -cne 'Azure startup credit') { $out += & $Add $acct.Header 'brief-rate-card' 'fail' 'part (a) opens with the "Azure startup credit" row' }
            foreach ($row in $acct.Rows) {
                if ($row.Cells.Count -ne $nCells) { $out += & $Add $row.Rec 'brief-rate-card' 'fail' ('a part (a) row must have {0} cells' -f $nCells); continue }
                $name = [string]$row.Cells[0]
                $isAcct = ($name -cmatch '^[^\s@|{]+@[^\s@|]+$')
                if ($name -cnotmatch '^(?:Azure startup credit|pool-[abc]|GitHub Actions(?:<br>.*)?)$' -and -not $isAcct -and $name -notmatch '\{\{') {
                    $out += & $Add $row.Rec 'brief-rate-card' 'fail' ('"{0}" is not a row of the accounts table: the Azure startup credit, each Claude subscription, pool-a, pool-b, pool-c and GitHub Actions, no other row' -f $name)
                }
                $verdict = [string]$row.Cells[$vi]
                if ($verdict -notmatch '\{\{' -and $verdict -cnotmatch ('^' + $LozRx + '(?:<br>|$)') -and $verdict -cnotmatch '^not measured: \S') {
                    $out += & $Add $row.Rec 'brief-rate-card' 'fail' ('"{0}": the Verdict cell opens with a lozenge in a code span, or reads "not measured: <why>" with no lozenge' -f $name)
                }
                if ($verdict -cmatch '^not measured' -and $verdict -match $LozRx) { $out += & $Add $row.Rec 'brief-not-measured' 'fail' ('"{0}": a cell with no measured check prints "not measured: <why>" and carries no lozenge' -f $name) }
                if ([string]$row.Rec.Text -match '\{\{') { continue }
                foreach ($ci in 1, 2, 3) {
                    if ($ci -eq 3 -and -not $six) { continue }
                    if ([string]$row.Cells[$ci] -cmatch '(?<!<br>)\([^)]*\)') { $out += & $Add $row.Rec 'brief-accounts-notes' 'fail' ('"{0}": a bracketed note sits on its own line under the main text (<br>(...)), not after it' -f $name); break }
                }
                if ($six) {
                    # the time rule (decision -399): no date in Total, Expiry or Login expires; a time ahead is "N h left" or "N d N h left", a date-only time "N d left", a time behind "N d N h ago", a refilling pool "renews in N d"
                    foreach ($ci in 1, 2, 3) {
                        $cv = [string]$row.Cells[$ci]
                        $plain = [regex]::Replace($cv, '<br>\([^)]*\)', ' ')
                        # a month is a whole word here, so a count such as "48 decisions" is not read as a date
                        if ($plain -match '\b\d{2}/\d{2}/\d{4}\b' -or $plain -match '\b\d{1,2} (?:January|February|March|April|May|June|July|August|September|October|November|December|Sept|Jan|Feb|Mar|Apr|Jun|Jul|Aug|Sep|Oct|Nov|Dec)\b' -or $plain -match '\b\d{4}-\d{2}-\d{2}\b' -or $plain -cmatch '\b(?:Mon|Tue|Wed|Thu|Fri|Sat|Sun)(?:day)?\b' -or $plain -match '\b\d{1,2}:\d{2}\b') {
                            $out += & $Add $row.Rec 'brief-time-rule' 'fail' ('"{0}": no date or clock time is printed in Total, Expiry or Login expires - "N h left", "N d N h left", "N d left", "N d N h ago" or "renews in N d"' -f $name)
                        }
                    }
                    $ex = [string]$row.Cells[2]
                    if ($ex -cnotmatch $timeRx) { $out += & $Add $row.Rec 'brief-time-rule' 'fail' ('"{0}": the Expiry cell is a time by the time rule, "n/a" or "not measured: <why>": "{1}"' -f $name, $ex) }
                    $lg = [string]$row.Cells[3]
                    if (-not $isAcct) {
                        if ($lg -cne 'n/a') { $out += & $Add $row.Rec 'brief-time-rule' 'fail' ('"{0}": Login expires is "n/a" for every row but a Claude subscription' -f $name) }
                    } else {
                        $bul = [string][char]0x2022
                        foreach ($b in @($lg -split '<br>' | ForEach-Object { $_.Trim() } | Where-Object { $_ })) {
                            $bm = [regex]::Match($b, ('^' + $bul + ' (?<host>[^:`{]+): (?<rest>.+)$'))
                            if (-not $bm.Success) { $out += & $Add $row.Rec 'brief-time-rule' 'fail' ('"{0}": a login is one bullet "<bullet> <host>: <time left>" for each host: "{1}"' -f $name, $b); continue }
                            $rest = $bm.Groups['rest'].Value
                            if ($rest -ceq ('EXPIRED ' + $redLoz)) { continue }
                            if ($rest -cmatch '^not measured: \S') { if ($rest -match '`') { $out += & $Add $row.Rec 'brief-not-measured' 'fail' ('"{0}": a login with no measured check prints "not measured: <why>" and carries no lozenge: "{1}"' -f $name, $b) }; continue }
                            $hasLoz = $rest.StartsWith($redLoz + ' ')
                            $t = $(if ($hasLoz) { $rest.Substring($redLoz.Length + 1) } else { $rest })
                            $hrs = & $timeHours $t
                            if ($hrs -lt 0) { $out += & $Add $row.Rec 'brief-time-rule' 'fail' ('"{0}": a login reads "N d N h left", "N h left", "EXPIRED" with the red lozenge, or "not measured: <why>": "{1}"' -f $name, $b); continue }
                            if ($hrs -lt 72 -and -not $hasLoz) { $out += & $Add $row.Rec 'brief-time-rule' 'fail' ('"{0}": a login with under three days left carries the red lozenge before the time: "{1}"' -f $name, $b) }
                            if ($hrs -ge 72 -and $hasLoz) { $out += & $Add $row.Rec 'brief-time-rule' 'fail' ('"{0}": the red lozenge is for a login under three days: "{1}"' -f $name, $b) }
                        }
                        if ([string]::IsNullOrWhiteSpace($lg) -or $lg -ceq 'n/a') { $out += & $Add $row.Rec 'brief-time-rule' 'fail' ('"{0}": a Claude subscription row has a login bullet for each host that holds one' -f $name) }
                    }
                }
            }
            $poolNames = @($acct.Rows | Where-Object { $_.Cells[0] -cmatch '^pool-[abc]$' } | ForEach-Object { $_.Cells[0] })
            if ($poolNames.Count -gt 0 -and ($poolNames -join ',') -cne ((@('pool-a', 'pool-b', 'pool-c') | Where-Object { $poolNames -contains $_ }) -join ',')) { $out += & $Add $acct.Header 'brief-rate-card' 'fail' 'pool-a, pool-b and pool-c in that order' }
        }
        if ($mark.ContainsKey('b') -and $mark.ContainsKey('c')) {
            $partB = @($rate | Where-Object { $_.Line -gt $mark['b'].Line -and $_.Line -lt $mark['c'].Line })
            $partBTxt = @($partB | ForEach-Object { [string]$_.Text })
            $hosts = @($partBTxt | Where-Object { $_ -match '^\*\*Host: \S.*\*\*\s*$' })
            $named = @($partBTxt | Where-Object { $_ -match '^Not rendered: ' })
            if ($hosts.Count -eq 0 -and $named.Count -eq 0) { $out += & $Add $mark['b'] 'brief-model-card' 'fail' 'part (b) prints the Model x Effort table of each host under a "**Host: <name>**" label, or names the part not rendered' }
            $tuneKey = $(if ($v13) { 'Model' } else { 'Cell' })
            $tt = & $rowsOf $partB @($tuneKey, 'Decided of done', 'First-pass', 'Streak of 5', 'State')
            if (-not $tt.Found -and @($partBTxt | Where-Object { $_ -match '^Tuning table: not rendered - \S' }).Count -eq 0) {
                $out += & $Add $mark['b'] 'brief-model-card' 'fail' ('part (b) has the tuning table "{0} | Decided of done | First-pass | Streak of 5 | State", or names it not rendered' -f $tuneKey)
            }
            if ($v13 -and $tt.Found) {
                # (the owner's request of 2026-11-22): the tuning table is by Model - the rate card's rows in the card's order, then one row for each Codex model that had a cell
                $cardHdr13 = @($partB | Where-Object { $c13 = Split-JqitMorningBriefRow -Text ([string]$_.Text); $null -ne $c13 -and $c13[0] -match '^Model\s+\S+\s+Effort$' } | Select-Object -First 1)
                if ($cardHdr13.Count -gt 0) {
                    $cardLabels = New-Object System.Collections.Generic.List[string]
                    foreach ($rec13 in @($partB | Where-Object { $_.Line -gt $cardHdr13[0].Line })) {
                        $rc13 = Split-JqitMorningBriefRow -Text ([string]$rec13.Text)
                        if ($null -eq $rc13) { break }
                        if (@($rc13 | Where-Object { $_ -match '^:?-{3,}:?$' }).Count -eq $rc13.Count) { continue }
                        $cardLabels.Add([string]$rc13[0])
                    }
                    $tuneNames = @($tt.Rows | Where-Object { [string]$_.Rec.Text -notmatch '\{\{' } | ForEach-Object { [string]$_.Cells[0] })
                    $mismatch = ($tuneNames.Count -lt $cardLabels.Count)
                    for ($k13 = 0; $k13 -lt [math]::Min($cardLabels.Count, $tuneNames.Count); $k13++) { if ($tuneNames[$k13] -cne $cardLabels[$k13]) { $mismatch = $true } }
                    for ($k13 = $cardLabels.Count; $k13 -lt $tuneNames.Count; $k13++) { if ((Get-JqitMorningBriefCellVendor -Cell $tuneNames[$k13]) -cne 'Codex') { $mismatch = $true } }
                    if ($mismatch) { $out += & $Add $tt.Header 'brief-model-card' 'fail' 'the tuning rows are the rate card''s rows in the card''s order, then one row for each Codex model that had a cell: no work-class row and no other order' }
                }
            }
            foreach ($row in @($tt.Rows)) {
                if ([string]$row.Rec.Text -match '\{\{') { continue }
                $fullFigures = ($row.Cells.Count -eq 5 -and $row.Cells[1] -cmatch '^\d+ of \d+$' -and $row.Cells[3] -cmatch '^\d+ of 5$' -and $row.Cells[2] -cmatch '^\d+%$')
                if ($v10) {
                    # template 0.10 (page rule 2.7): a tuning row is its full figures, or "n/a" in all four figure columns (a cell with jobs and no decided figure yet, every Codex cell today); nothing in between
                    $allNa = ($row.Cells.Count -eq 5 -and @($row.Cells[1..4] | Where-Object { $_ -ceq 'n/a' }).Count -eq 4)
                    $fullFigures = ($fullFigures -and -not [string]::IsNullOrWhiteSpace($row.Cells[4]) -and $row.Cells[4] -cne 'n/a')
                    if (-not ($allNa -or $fullFigures)) { $out += & $Add $row.Rec 'brief-model-card' 'fail' 'a tuning row reads its full figures (the cell, "n of n" decided of done, a first-pass percentage, "n of 5" for the streak, and its state) or "n/a" in all four figure columns: no sentence, no blank, no mixture' }
                } elseif (-not $fullFigures) {
                    $out += & $Add $row.Rec 'brief-model-card' 'fail' 'a tuning row reads: the cell, "n of n" decided of done, a first-pass percentage, "n of 5" for the streak, and its state'
                }
            }
            if ($v10) {
                # page 3.5: part (b) is the host label, the card table, the tuning table and the proposals line, in that order, and nothing else
                $kinds = New-Object System.Collections.Generic.List[string]; $badRec = $null; $inTbl = $false; $afterProp = $false; $labelNames = @(); $propLine = ''; $propBullets = 0
                foreach ($rec in $partB) {
                    $t = [string]$rec.Text
                    if ([string]::IsNullOrWhiteSpace($t)) { $inTbl = $false; continue }
                    if ($t -match '\{\{') { $inTbl = $false; continue }
                    if ($t -match '^\s*\|') {
                        if (-not $inTbl) {
                            $inTbl = $true
                            $hc = Split-JqitMorningBriefRow -Text $t
                            $kinds.Add($(if ($null -ne $hc -and $hc[0] -match '^Model\s+\S+\s+Effort$') { 'card' } elseif ($null -ne $hc -and $hc[0] -ceq $tuneKey) { 'tuning' } else { 'other-table' }))
                            if ($kinds[$kinds.Count - 1] -ceq 'other-table' -and $null -eq $badRec) { $badRec = $rec }
                        }
                        continue
                    }
                    $inTbl = $false
                    $lm = [regex]::Match($t, '^\*\*Host: (?<n>(?:none|[A-Za-z0-9][A-Za-z0-9._-]*(?:(?:, | and )[A-Za-z0-9][A-Za-z0-9._-]*)*))\*\*\s*$')
                    if ($lm.Success) { $kinds.Add('label'); $labelNames = @($lm.Groups['n'].Value -split ', | and ' | Where-Object { $_ }); continue }
                    if ($t -match '^Tuning proposals today:') { $kinds.Add('proposals'); $afterProp = $true; $propLine = $t; continue }
                    if ($afterProp -and $t -match '^\s*[-*+]\s+\S') { $propBullets++; continue }
                    $kinds.Add('text'); if ($null -eq $badRec) { $badRec = $rec }
                }
                if (($kinds -join ',') -cne 'label,card,tuning,proposals') {
                    $out += & $Add $(if ($null -ne $badRec) { $badRec } else { $mark['b'] }) 'brief-rate-card-text' 'fail' 'part (b) is the host label naming every host, ONE card table, the tuning table and the proposals line, in that order: no sentence above, between or under them, no note and no second table (page rule 3.7)'
                }
                # the proposals line with no proposal (0, or not measured) carries nothing under it: a sentence there is the statement the owner removed. With proposals the count rule of brief-model-card holds.
                if ($propBullets -gt 0 -and $propLine -match '^Tuning proposals today: (?:0+\b|not measured)') { $out += & $Add $mark['b'] 'brief-rate-card-text' 'fail' 'a line under "Tuning proposals today: 0" is a statement in the rate card part: with no proposal nothing stands under the line (page rule 3.7)' }
                # page 3.5 and 2.7: a card cell holds figures or "n/a" and nothing else; the Host column holds host names or "none"
                $figRx = '^\d[\d,]*(?:\.\d+)?[xh%]?(?:\s*[+=/]\s*\d[\d,]*(?:\.\d+)?[xh%]?)*$'
                $hostRx = '^(?:none|[A-Za-z0-9][A-Za-z0-9._-]*(?:(?:, | and )[A-Za-z0-9][A-Za-z0-9._-]*)*)$'
                $cardHdr = @($partB | Where-Object { $c0 = Split-JqitMorningBriefRow -Text ([string]$_.Text); $null -ne $c0 -and $c0[0] -match '^Model\s+\S+\s+Effort$' } | Select-Object -First 1)
                if ($cardHdr.Count -gt 0) {
                    $hdrCells = Split-JqitMorningBriefRow -Text ([string]$cardHdr[0].Text)
                    if ($hdrCells.Count -lt 3 -or $hdrCells[$hdrCells.Count - 1] -cne 'Host') {
                        $out += & $Add $cardHdr[0] 'brief-card-cell' 'fail' 'the card table ends with a Host column: the host names whose telemetry fed the row, or "none" (page rule 3.7)'
                    } else {
                        $started = $false
                        foreach ($rec in @($partB | Where-Object { $_.Line -gt $cardHdr[0].Line })) {
                            $rc = Split-JqitMorningBriefRow -Text ([string]$rec.Text)
                            if ($null -eq $rc) { break }
                            if (@($rc | Where-Object { $_ -match '^:?-{3,}:?$' }).Count -eq $rc.Count) { continue }
                            if ([string]$rec.Text -match '\{\{') { continue }
                            if ($rc.Count -ne $hdrCells.Count) { $out += & $Add $rec 'brief-card-cell' 'fail' ('a card row has {0} cells, like its header' -f $hdrCells.Count); continue }
                            if ($rc[0] -match '\((?:~|est\.)\)') { $out += & $Add $rec 'brief-card-cell' 'fail' ('"{0}": no note mark on a model label' -f $rc[0]) }
                            for ($ci = 1; $ci -lt $rc.Count - 1; $ci++) {
                                $cv = ([string]$rc[$ci]).Replace('**', '')
                                $cv = [regex]::Replace($cv, '\best\.\s*', '')
                                $cv = $cv.Trim()
                                if ($cv -cne 'n/a' -and $cv -cnotmatch $figRx) { $out += & $Add $rec 'brief-card-cell' 'fail' ('"{0}": a card cell holds figures or "n/a" and nothing else - no sentence, no note, no "insufficient data"' -f $rc[$ci]); break }
                            }
                            $hc = [string]$rc[$rc.Count - 1]
                            if ($hc -cnotmatch $hostRx) { $out += & $Add $rec 'brief-card-cell' 'fail' ('"{0}": the Host cell holds host names or "none"' -f $hc) }
                            elseif ($hc -cne 'none' -and $labelNames.Count -gt 0 -and @($hc -split ', | and ' | Where-Object { $labelNames -cnotcontains $_ }).Count -gt 0) { $out += & $Add $rec 'brief-card-cell' 'fail' ('"{0}": the Host cell names only hosts the host label names, or "none"' -f $hc) }
                        }
                    }
                }
                # page 2.6: every vendor that had a job in the prep has a row in the tuning table (a Claude cell, a Codex cell)
                if ($Register.ContainsKey('MorningPrep') -and $Register['MorningPrep']) {
                    $srcText = [string]$Register['MorningPrep'] + "`n" + $(if ($Register.ContainsKey('MorningReadout') -and $Register['MorningReadout']) { [string]$Register['MorningReadout'] } else { '' })
                    if (([string]$Register['MorningPrep']) -match '(?m)^Full readout with the lane tables:\s*\S' -and -not ($Register.ContainsKey('MorningReadout') -and $Register['MorningReadout']) -and ([string]$Register['MorningPrep']) -notmatch '(?m)^### Tuning table, Claude and Codex') {
                        $out += & $Add $mark['b'] 'brief-tuning-vendor' $(if ($Register.ContainsKey('MorningReadoutRequired') -and $Register['MorningReadoutRequired']) { 'fail' } else { 'warn' }) 'the prep names a full readout and the readout is not beside it (morning-ratecard-<date>.md in the prep''s own folder): the vendors that had jobs cannot be read, so the vendor rule was not applied'
                    }
                    $have = @($tt.Rows | Where-Object { [string]$_.Rec.Text -notmatch '\{\{' } | ForEach-Object { Get-JqitMorningBriefCellVendor -Cell ([string]$_.Cells[0]) })
                    foreach ($vn in @(Get-JqitMorningBriefJobVendors -Text $srcText)) {
                        $key = $(if ($vn -match '^(?i)claude$') { 'Claude' } elseif ($vn -match '^(?i)codex$') { 'Codex' } else { $vn })
                        if ($have -cnotcontains $key -and @($tt.Rows | Where-Object { ([string]$_.Cells[0]) -match ('(?i)\b' + [regex]::Escape($vn) + '\b') }).Count -eq 0) {
                            $out += & $Add $(if ($tt.Found) { $tt.Header } else { $mark['b'] }) 'brief-tuning-vendor' 'fail' ('the prep holds jobs of vendor "{0}" and the tuning table has no row for it: a row for every cell of every vendor that had a job, with "n/a" in the four figure columns where nothing is decided yet (page rule 2.6)' -f $vn)
                        }
                    }
                }
            }
            $propIdx = -1
            for ($i = 0; $i -lt $partB.Count; $i++) { if ([string]$partB[$i].Text -match '^Tuning proposals today:') { $propIdx = $i; break } }
            if ($propIdx -lt 0) { $out += & $Add $mark['b'] 'brief-model-card' 'fail' 'part (b) ends with the line "Tuning proposals today: n"' }
            else {
                $pt = [string]$partB[$propIdx].Text
                $pm = [regex]::Match($pt, '^Tuning proposals today: (?:(?<n>[0-9]+)(?<zero>, nothing crossed a threshold)?|not measured: \S.*)\s*$')
                if (-not $pm.Success) { $out += & $Add $partB[$propIdx] 'brief-model-card' 'fail' 'the line reads "Tuning proposals today: n" (each proposal on a line under it), "0, nothing crossed a threshold", or "not measured: <why>"' }
                elseif ($pm.Groups['n'].Success) {
                    $n = [int]$pm.Groups['n'].Value
                    $lines = @($partB | Select-Object -Skip ($propIdx + 1) | Where-Object { ([string]$_.Text) -match '^\s*[-*+]\s+\S' })
                    if ($n -eq 0 -and -not $pm.Groups['zero'].Success) { $out += & $Add $partB[$propIdx] 'brief-model-card' 'fail' 'no proposal reads "0, nothing crossed a threshold"' }
                    if ($n -gt 0 -and $lines.Count -ne $n) { $out += & $Add $partB[$propIdx] 'brief-model-card' 'fail' ('the line says {0} proposal(s) and {1} stand under it, one on each line' -f $n, $lines.Count) }
                }
            }
        }
        if ($mark.ContainsKey('c')) {
            $partC = @($rate | Where-Object { $_.Line -gt $mark['c'].Line })
            $partCTxt = @($partC | ForEach-Object { [string]$_.Text })
            if (@($partCTxt | Where-Object { $_ -match '^Current mode: \*\*\S.*\*\*\s*$' }).Count -ne 1) { $out += & $Add $mark['c'] 'brief-runner-pools' 'fail' 'part (c) opens with one line "Current mode: **<mode>**", the mode in bold' }
            $pt = & $rowsOf $partC @('Pool', 'Jobs (24 h)', 'Peak concurrency', 'Queue p95', 'Health (runners online)')
            if (-not $pt.Found) { $out += & $Add $mark['c'] 'brief-runner-pools' 'fail' 'part (c) has the table "Pool | Jobs (24 h) | Peak concurrency | Queue p95 | Health (runners online)"' }
            else {
                $names = @($pt.Rows | ForEach-Object { $_.Cells[0] })
                $filled = @($pt.Rows | Where-Object { [string]$_.Rec.Text -notmatch '\{\{' })
                if ($filled.Count -gt 0 -and ($names -join '|') -cne 'Deploy|Linux CI|Windows CI') { $out += & $Add $pt.Header 'brief-runner-pools' 'fail' ('the runner pools rows are Deploy, Linux CI, Windows CI in that order, the pool names with no bracketed label: "{0}"' -f ($names -join ', ')) }
                foreach ($row in $filled) {
                    if ($row.Cells.Count -ne 5) { $out += & $Add $row.Rec 'brief-runner-pools' 'fail' 'a runner pools row has five cells'; continue }
                    for ($ci = 1; $ci -lt 5; $ci++) {
                        $cv = [string]$row.Cells[$ci]
                        if ([string]::IsNullOrWhiteSpace($cv)) { $out += & $Add $row.Rec 'brief-runner-pools' 'fail' 'Runner pools: a cell is blank - write the figure, or "not measured: <why>"' }
                        elseif ($ci -eq 4 -and $cv -cnotmatch '^(?:\d+ of \d+ runners online|not measured: \S.*)$') { $out += & $Add $row.Rec 'brief-runner-pools' 'fail' 'Health reads "n of m runners online" or "not measured: <why>"' }
                        elseif ($cv -match '^(?i)not measured' -and $cv -cnotmatch '^not measured: \S') { $out += & $Add $row.Rec 'brief-not-measured' 'fail' 'a "not measured" cell is followed by a colon and the reason' }
                        elseif ($v10 -and $ci -ge 2 -and $cv -cmatch '^not measured: \S') {
                            # template 0.10 (decision of 2026-11-14, page rule 2.5): "not measured" is only for a read that was tried and failed, and it names what failed; a pool that ran no job reads "no jobs in the last 24 hours"
                            if ($row.Cells[1] -cmatch '^0$') { $out += & $Add $row.Rec 'brief-runner-pools' 'fail' ('{0}: a pool that ran no job reads "no jobs in the last 24 hours", never "not measured" (that is for a read that was tried and failed)' -f $row.Cells[0]) }
                            elseif ($cv -cnotmatch '(?i)\b(?:fail(?:ed|s|ure)?|could not|cannot|can''t|refused|errors?|errored|timed out|timeout|unavailable|not available|denied|unreachable|no access|missing|did not|unreadable|not read)\b') { $out += & $Add $row.Rec 'brief-runner-pools' 'fail' ('{0}: "not measured" names the failure of a read that was tried ("not measured: the queue read failed"), not a reason that is no failure: "{1}"' -f $row.Cells[0], $cv) }
                        }
                    }
                    if ($v10 -and $row.Cells[1] -cmatch '^0$' -and $row.Cells[3] -cne 'no jobs in the last 24 hours' -and $row.Cells[3] -cnotmatch '^not measured') {
                        $out += & $Add $row.Rec 'brief-runner-pools' 'fail' ('{0}: a pool with no job reads "no jobs in the last 24 hours" in its Queue p95 cell' -f $row.Cells[0])
                    }
                }
                $lastRow = $(if ($pt.Rows.Count -gt 0) { $pt.Rows[$pt.Rows.Count - 1].Rec } else { $pt.Header })
                $after = @($partC | Where-Object { $_.Line -gt $lastRow.Line -and -not [string]::IsNullOrWhiteSpace([string]$_.Text) })
                if ($after.Count -gt 0) { $out += & $Add $after[0] 'brief-runner-pools' 'fail' 'nothing is printed under the runner pools table' }
            }
        }
    }

    # ---- Sections 3 and 4: the summary line, the line for the owner, and the findings table (items 7 and 8)
    foreach ($as in @(@{ Key = 'Design Assurance'; Num = 3; Noun = 'design' }, @{ Key = 'Build Assurance'; Num = 4; Noun = 'building' })) {
        if (@($secs | Where-Object { $_.Key -eq $as.Key }).Count -eq 0) { continue }
        $ab = & $blockOf $as.Key
        $countRx = '^(?<n>\{\{n\}\}|\d+) ' + $as.Noun + ' decisions? since the last brief: (?:(?<p>\{\{n\}\}|\d+) pass, (?<d>\{\{n\}\}|\d+) deviate, (?<f>\{\{n\}\}|\d+) failed|\{\{[^}]*\}\})\.\s*$'
        $cl = @($ab | Where-Object { ([string]$_.Text) -match $countRx } | Select-Object -First 1)
        if ($cl.Count -eq 0) { $out += & $Add $null 'brief-decisions' 'fail' ('section {0} has no summary line: "n {1} decisions since the last brief: n pass, n deviate, n failed."' -f $as.Num, $as.Noun) }
        $tbl = & $rowsOf $ab @('Finding', 'Count', 'Status', 'Action')
        if (-not $tbl.Found) { $out += & $Add $null 'brief-decisions' 'fail' ('section {0} has no table headed "Finding | Count | Status | Action"' -f $as.Num); continue }
        if ($cl.Count -gt 0) {
            $between = @($ab | Where-Object { $_.Line -gt $cl[0].Line -and $_.Line -lt $tbl.Header.Line -and -not [string]::IsNullOrWhiteSpace([string]$_.Text) })
            if ($between.Count -eq 0) { $out += & $Add $cl[0] 'brief-decisions' 'fail' ('section {0}: the summary line is followed by "Nothing needs your act today." or the acts, one line each' -f $as.Num) }
        }
        $seenF = @{}; $sum = 0; $byStatus = @{ pass = 0; deviate = 0; failed = 0 }; $rank = @{ failed = 0; deviate = 1; pass = 2 }; $lastRank = -1; $anyPlace = $false; $passRecs = @()
        foreach ($row in $tbl.Rows) {
            if ($row.Cells.Count -ne 4) { $out += & $Add $row.Rec 'brief-decisions' 'fail' 'a findings row has four cells: Finding, Count, Status, Action'; continue }
            if ([string]$row.Rec.Text -match '\{\{') { $anyPlace = $true }
            $f = [string]$row.Cells[0]
            if ([string]::IsNullOrWhiteSpace($f)) { $out += & $Add $row.Rec 'brief-decisions' 'fail' 'a findings row names its finding' }
            elseif ($seenF.ContainsKey($f)) { $out += & $Add $row.Rec 'brief-decisions' 'fail' ('one row for each finding, not for each decision: "{0}" is a row twice' -f $f) }
            else { $seenF[$f] = $true }
            if ($row.Cells[1] -cnotmatch '^\d+$') { $out += & $Add $row.Rec 'brief-decisions' 'fail' 'the Count cell is a whole number' } else { $sum += [int]$row.Cells[1] }
            if ([string]::IsNullOrWhiteSpace($row.Cells[3])) { $out += & $Add $row.Rec 'brief-decisions' 'fail' $(if ($v10) { 'the Action cell is empty: the architect writes every Action cell before delivery (page rule 3.2)' } else { 'the Action cell is not empty ("not reviewed" until the architect has read the finding)' }) }
            elseif ($v10 -and ([string]$row.Cells[3] -match '\{\{' -or [string]$row.Cells[3] -match '(?i)^\s*(?:[*+•-]\s*)?(?:\*\*)?not reviewed(?:\*\*)?\s*\.?\s*$')) {
                # template 0.10 (page rules 3.2 and 3.3): the render leaves each Action cell to the architect as a placeholder, and a brief that still holds one, or a pasted "not reviewed", is refused for that cell by its own rule
                $out += & $Add $row.Rec 'brief-action-cell' 'fail' 'the Action cell is still a placeholder or reads only "not reviewed": the architect writes every Action cell of sections 3 and 4 before delivery, from the prep''s own detail for that row'
            }
            $st = ([string]$row.Cells[2]).Trim().Replace($nb, ' ')
            $sm = [regex]::Match($st, '^`(?<w>🟢 PASS|🟡 DEVIATE|🔴 FAILED)`$')
            if ($sm.Success) {
                $w = @{ '🟢 PASS' = 'pass'; '🟡 DEVIATE' = 'deviate'; '🔴 FAILED' = 'failed' }[$sm.Groups['w'].Value]
                if ($w -ceq 'pass') { $passRecs += @($row.Rec) }
                if ($row.Cells[1] -match '^\d+$') { $byStatus[$w] += [int]$row.Cells[1] }
                if ($rank[$w] -lt $lastRank) { $out += & $Add $row.Rec 'brief-decisions' 'fail' 'the findings run failed first, then deviate, then pass' }
                $lastRank = [math]::Max($lastRank, $rank[$w])
            } elseif ($st -notmatch '\{\{') {
                $out += & $Add $row.Rec 'brief-decisions' 'fail' 'the Status cell is exactly one audit lozenge in a code span: `🟢 PASS`, `🟡 DEVIATE` or `🔴 FAILED`'
            } elseif ($as.Num -eq 3) { $out += & $Add $row.Rec 'brief-decisions' 'fail' 'in the design section the Status is the generator''s and the daily read''s audit lozenge, never a placeholder' }
        }
        if ($v10 -and $passRecs.Count -gt 1) {
            $out += & $Add $passRecs[1] 'brief-pass-row' 'fail' ('section {0} has {1} PASS rows: one row for each failed or deviate finding and ONE row for the passing decisions with their count (page rule 3.4)' -f $as.Num, $passRecs.Count)
        }
        if ($cl.Count -gt 0 -and -not $anyPlace) {
            $lm = [regex]::Match([string]$cl[0].Text, $countRx)
            $want = @{ n = $sum; p = $byStatus.pass; d = $byStatus.deviate; f = $byStatus.failed }
            foreach ($g in 'n', 'p', 'd', 'f') {
                $v = $lm.Groups[$g].Value
                if ($v -match '^\d+$' -and [int]$v -ne $want[$g]) { $out += & $Add $cl[0] 'brief-decisions' 'fail' ('the section {0} summary line says {1} for "{2}" but the findings count {3}' -f $as.Num, $v, $(switch ($g) { 'n' { 'decisions' } 'p' { 'pass' } 'd' { 'deviate' } 'f' { 'failed' } }), $want[$g]) }
            }
        } elseif ($cl.Count -gt 0) {
            $lm = [regex]::Match([string]$cl[0].Text, $countRx)
            if ($lm.Groups['n'].Value -match '^\d+$' -and [int]$lm.Groups['n'].Value -ne $sum) { $out += & $Add $cl[0] 'brief-decisions' 'fail' ('the section {0} summary line says {1} decisions but the findings count {2}' -f $as.Num, $lm.Groups['n'].Value, $sum) }
        }
        foreach ($rec in $ab) {
            $t = [string]$rec.Text
            if ($t -match '^\*\*Totals\*\*' -or $t -match '^Rows:' -or $t -match 'Reply by row' -or $t -match '^\*\*Since ') { $out += & $Add $rec 'brief-ends' 'fail' 'the brief ends at the findings table: no Totals line, no "Rows:" paragraph, no "Reply by row" line and no Since block' }
        }
    }
    # the machinery vocabulary the v0.6 gate refuses in a summary bullet is refused in the lead's words here too: the Risks cells, the lines for the owner and the Action cells (a check's own name, as the prep writes it, is allowed)
    $bannedNames = @(Get-JqitMorningBriefBannedNames)
    $checkNames = @(Get-JqitMorningBriefCheckNames)
    foreach ($lead in @(Get-JqitMorningLeadRecordsV7 -Records $recs -Sections $secs | Where-Object { $_.Kind -cne 'owner' })) {
        $nameText = [regex]::Replace([string]$lead.Text, $LozRx, ' ')
        foreach ($cn in $checkNames) { $nameText = [regex]::Replace($nameText, [regex]::Escape($cn), ' ', 'IgnoreCase') }
        foreach ($pat in $bannedNames) {
            $mm = [regex]::Match($nameText, $pat, 'IgnoreCase')
            if ($mm.Success) { $out += & $Add $lead 'summary-names' 'fail' ('"{0}" is machinery vocabulary: say "the fleet", "a worker" or "the start gate"' -f $mm.Value); break }
        }
    }
    foreach ($rec in $visNoFence.ToArray()) {
        $t = [string]$rec.Text
        if ($t -match '^\|\s*(?:Bone|Ladder)\s*\|') { $out += & $Add $rec 'summary-shape' 'fail' 'the bones table, the ladder table and the scorecards are gone from template v0.7: the Risks table stands in their place' }
        if ($t -match '^\(d\)' -or $t -match '^\|\s*Service\s*\|' -or $t -match '^\(c\) Worker cap') { $out += & $Add $rec 'brief-ends' 'fail' 'the Azure services table, the worker cap part and the readout link are gone from the brief' }
        if ($t -match 'morning-ratecard-\d{4}-\d{2}-\d{2}' -or $t -match '(?i)full readout') { $out += & $Add $rec 'brief-no-pointer' 'fail' 'the brief never points to another file for a table the owner needs: the table is printed in the brief' }
        if ($t -cmatch '\b(?:bone|plumbing) [a-e]\b') { $out += & $Add $rec 'brief-target' 'fail' 'the brief names an engineering tag ("bone a to e" or "plumbing a to e"): name the bone, never the tag' }
        # rule 11: every date in a table is DD/MM/YYYY, every time DD/MM/YYYY HH:MM AEST (local Melbourne time), and a reset shows its date and time, never a weekday
        if ($t -match '^\s*\|' -and $t -notmatch '^\s*\|\s*:?-') {
            $tc = $t
            if ($schedLines.Contains([int]$rec.Line)) { $sc = Split-JqitMorningBriefRow -Text $t; if ($sc.Count -eq 5) { $tc = '| ' + (@($sc[0], $sc[1], $sc[3]) -join ' | ') + ' |' } }
            $cells = [regex]::Replace($tc, '\{\{.*?\}\}', ' ')
            $okTimes = [regex]::Replace($cells, '\b\d{2}/\d{2}/\d{4} \d{2}:\d{2} AEST\b', ' ')
            # an entry id (a date, a # and a host tag, e.g.) is a name, not a date; a bare ISO date still fires
            $okTimes = [regex]::Replace($okTimes, '\b\d{4}-\d{2}-\d{2}#[A-Za-z0-9-]+', ' ')
            # a month is a whole word here too, so "48 decisions" or "3 markets" is not a date
            if ($okTimes -cmatch '\b(?:Mon|Tue|Wed|Thu|Fri|Sat|Sun)(?:day)?\b' -or $okTimes -match '\b\d{1,2} (?:January|February|March|April|May|June|July|August|September|October|November|December|Sept|Jan|Feb|Mar|Apr|Jun|Jul|Aug|Sep|Oct|Nov|Dec)\b' -or $okTimes -match '\b\d{4}-\d{2}-\d{2}\b' -or $okTimes -match '(?<![\d/.])\b\d{1,2}:\d{2}\b(?!\d)') {
                $out += & $Add $rec 'brief-dates' 'fail' 'every date in a table is DD/MM/YYYY and every time is DD/MM/YYYY HH:MM AEST, local Melbourne time; a reset shows its date and time, never a weekday'
            }
        }
        if ($t -match '^\s*\|' -and $t -notmatch '^\s*\|\s*:?-') {
            $nmCells = Split-JqitMorningBriefRow -Text $t
            if ($schedLines.Contains([int]$rec.Line) -and @($nmCells).Count -eq 5) { $nmCells = @($nmCells[0], $nmCells[1], $nmCells[3]) }
            foreach ($cell in $nmCells) {
                if ($cell -match '^(?i)not measured' -and $cell -cnotmatch '^not measured: \S') { $out += & $Add $rec 'brief-not-measured' 'fail' 'a "not measured" cell is followed by a colon and the reason' ; break }
            }
        }
    }
    return $out
}

function Get-JqitMorningBriefNightlyPathRecords {
    param($Records)
    $inside = $false
    foreach ($rec in $Records) {
        $line = [string]$rec.Text
        if ($line -match '^\s*\*\*Nightly suites\*\*\s*$') { $inside = $true; continue }
        if ($inside -and $line -match '^\s*(?:##\s|\*\*[^*]+\*\*\s*$)') { break }
        if ($inside -and $line -match '(?i)(?:[\w.-]+[/\\])+[\w.-]+\.[a-z0-9]+\b') { $rec }
    }
}

function Get-JqitScheduledTasksTableRecords {
    # (decision of 2026-11-25): the data rows of the ONE table whose header is exactly Task, Description, Schedule, Host, Status - found by that header,
    # never by a heading above it and never by a similar header (a table with other headers is not this table). The header and the separator row are not data rows.
    param($Records)
    $rows = New-Object System.Collections.Generic.List[object]
    $inTable = $false
    foreach ($rec in @($Records)) {
        $cells = Split-JqitMorningBriefRow -Text ([string]$rec.Text)
        if ($null -eq $cells) { $inTable = $false; continue }
        if ($cells.Count -eq 5 -and $cells[0] -ceq 'Task' -and $cells[1] -ceq 'Description' -and $cells[2] -ceq 'Schedule' -and $cells[3] -ceq 'Host' -and $cells[4] -ceq 'Status') { $inTable = $true; continue }
        if ($inTable -and @($cells | Where-Object { $_ -match '^:?-{3,}:?$' }).Count -ne $cells.Count) { $rows.Add($rec) }
    }
    return $rows.ToArray()
}

function Test-JqitScheduledTasksBrief {
    # Inspect only the scheduled-tasks table (found by its header), never unrelated prose or other tables.
    param([Parameter(Mandatory)][string]$Text)
    $lines = @($Text -split "`r?`n")
    $recs = @(for ($i = 0; $i -lt $lines.Count; $i++) { [pscustomobject]@{ Line = $i + 1; Text = $lines[$i] } })
    $rows = @(Get-JqitScheduledTasksTableRecords -Records $recs)
    $unread = 0
    foreach ($r in $rows) {
        $cells = Split-JqitMorningBriefRow -Text ([string]$r.Text)
        if ($cells.Count -eq 5 -and ([string]$cells[4]).Replace([string][char]0x00A0, ' ') -match '\bNOT MEASURED\b') { $unread++ }
    }
    $count = 0
    if ($rows.Count -gt 0) {
        $last = [int]$rows[$rows.Count - 1].Line
        foreach ($r in @($recs | Where-Object { [int]$_.Line -gt $last })) {
            if ([string]$r.Text -match '^\s*([1-9][0-9]*) other scheduled jobs need attention\b') { $count = [int]$Matches[1]; break }
        }
    }
    return [pscustomobject]@{ Unread = $unread; AttentionCount = $count }
}

function Test-JqitScheduledTasksTableRows {
    # (decision of 2026-11-25): the table's own rule, as strict as the general ones it stands in for.
    # Status: a lozenge in a code span (green for SUCCEEDED, red for FAILED, DID NOT RUN, NO SCHEDULE and NOT MEASURED), then one second line - a full date and time (DD/MM/YYYY HH:MM) for SUCCEEDED, FAILED and DID NOT RUN, and for
    # SUCCEEDED and FAILED read from the scheduler's exit code alone (the job writes no result record) that date and time then ", no result record" ( decision of 2026-12-04; RAN is retired and fails);
    # the fixed words "never scheduled", or "not running; last start" with a full date and time, for NO SCHEDULE; the reason in plain words for NOT MEASURED. Any other text fails.
    # Schedule: a recurring schedule in plain words; blank or "not measured" fails (a schedule not known reads "no schedule", an always-on container reads "always on").
    param($Records, [Parameter(Mandatory)][scriptblock]$Add)
    $out = @()
    $green = [char]::ConvertFromUtf32(0x1F7E2); $red = [char]::ConvertFromUtf32(0x1F534)
    $when = '\d{2}/\d{2}/\d{4} \d{2}:\d{2}'
    foreach ($rec in @($Records)) {
        $cells = Split-JqitMorningBriefRow -Text ([string]$rec.Text)
        if ($null -eq $cells -or $cells.Count -ne 5) { $out += & $Add $rec 'brief-scheduled-tasks-status' 'fail' 'a scheduled tasks row has five cells: Task, Description, Schedule, Host, Status'; continue }
        if ([string]::IsNullOrWhiteSpace($cells[2]) -or $cells[2] -match '(?i)not measured') {
            $out += & $Add $rec 'brief-scheduled-tasks-schedule' 'fail' 'a Schedule cell is a recurring schedule in plain words and never says "not measured": a schedule that is not known reads "no schedule", an always-on service reads "always on"'
        }
        $status = ([string]$cells[4]).Replace([string][char]0x00A0, ' ')
        $m = [regex]::Match($status, '^`(?<loz>' + $green + '|' + $red + ') (?<word>SUCCEEDED|FAILED|DID NOT RUN|NO SCHEDULE|NOT MEASURED)`(?:<br>(?<second>[^<]*))?$')
        if (-not $m.Success) {
            $out += & $Add $rec 'brief-scheduled-tasks-status' 'fail' 'a Status cell is a lozenge in a code span with one of five words (SUCCEEDED, FAILED, DID NOT RUN, NO SCHEDULE or NOT MEASURED), then one second line'
            continue
        }
        $word = $m.Groups['word'].Value; $second = $m.Groups['second'].Value.Trim()
        $wantLoz = $(if ($word -ceq 'SUCCEEDED') { $green } else { $red })
        if ($m.Groups['loz'].Value -cne $wantLoz) {
            $out += & $Add $rec 'brief-scheduled-tasks-status' 'fail' ('the lozenge of a {0} Status cell is {1}: green for SUCCEEDED, red for the other four words' -f $word, $(if ($word -ceq 'SUCCEEDED') { 'green' } else { 'red' }))
            continue
        }
        $secondOk = switch ($word) {
            'NO SCHEDULE' { $second -cmatch '^(?:never scheduled|not running; last start ' + $when + ')$' }
            'NOT MEASURED' { -not [string]::IsNullOrWhiteSpace($second) }
            'DID NOT RUN' { $second -cmatch ('^' + $when + '$') }
            default { $second -cmatch ('^' + $when + '(?:, no result record)?$') }
        }
        if (-not $secondOk) {
            $out += & $Add $rec 'brief-scheduled-tasks-status' 'fail' ('the second line of a {0} Status cell is {1}' -f $word, $(switch ($word) { 'NO SCHEDULE' { '"never scheduled", or "not running; last start" and a full date and time' } 'NOT MEASURED' { 'the reason it could not be read, in plain words' } 'DID NOT RUN' { 'a full date and time, DD/MM/YYYY HH:MM' } default { 'a full date and time, DD/MM/YYYY HH:MM, with ", no result record" after it only where the exit code alone was read' } }))
        }
    }
    return $out
}

function Test-JqitMorningBrief {
    param([Parameter(Mandatory)] $Records, [Parameter(Mandatory)] $Register)
    $out = @()
    $recs = @($Records)
    $file = if ($recs.Count -gt 0) { $recs[0].File } else { '' }
    $add = {
        param($Rec, [string] $Rule, [string] $Severity, [string] $Message)
        [pscustomobject]@{
            File = $(if ($Rec) { $Rec.File } else { $file }); Line = $(if ($Rec) { $Rec.Line } else { 1 })
            Rule = $Rule; Severity = $Severity; Message = $Message; Text = $(if ($Rec) { ([string]$Rec.Text).Trim() } else { '' })
        }
    }
    $dot = [string][char]0x00B7
    $secs = @(Get-JqitMorningBriefSections -Records $recs)
    $summaryIdx = @($secs | Where-Object { $_.Key -eq 'Executive Summary' } | ForEach-Object { $_.Index })
    $scheduled = Test-JqitScheduledTasksBrief -Text ((@($recs | ForEach-Object { [string]$_.Text })) -join "`n")
    if ($scheduled.Unread -gt 0) {
        $out += & $add $(if ($recs.Count -gt 0) { $recs[0] } else { $null }) 'brief-scheduled-tasks-unread' 'fail' 'a listed scheduled task is NOT MEASURED'
    }
    # the one table headed Task, Description, Schedule, Host, Status is judged by its own rule (decision of 2026-11-25); the general cell rules below leave its Schedule and Status cells to it
    $out += @(Test-JqitScheduledTasksTableRows -Records @(Get-JqitScheduledTasksTableRecords -Records $recs) -Add $add)
    $schedCellLines = New-Object 'System.Collections.Generic.HashSet[int]'
    foreach ($sr in @(Get-JqitScheduledTasksTableRecords -Records $recs)) { [void]$schedCellLines.Add([int]$sr.Line) }

    # ---- [brief-template]: line 1 is `<!-- template: morning-brief v<version> -->` and the version is the one on governance main
    # (owner, 21 October 2026). A brief built from any other version, or with no template line, is a defect.
    $tplText = if ($recs.Count -gt 0) { ([string]$recs[0].Text).Trim() } else { '' }
    $tplM = [regex]::Match($tplText, '^<!-- template: morning-brief v(\S+) -->$')
    # the shape the brief is judged by: the version its own template line names (v0.3 is still judged by the v0.3 rules for one release), else the one on governance main
    $shapeVer = if ($tplM.Success) { $tplM.Groups[1].Value } elseif ($Register.ContainsKey('MorningTemplateVersion') -and $Register['MorningTemplateVersion']) { [string]$Register['MorningTemplateVersion'] } else { '0.4' }
    try { $nightlyV14 = ([version]$shapeVer) -ge [version]'0.14' } catch { $nightlyV14 = $true }
    if ($nightlyV14) {
        foreach ($pathRec in @(Get-JqitMorningBriefNightlyPathRecords -Records $recs)) {
            $out += & $add $pathRec 'brief-nightly-path' 'fail' 'the Nightly suites block must not list suite file paths'
        }
    }
    $v4 = Test-JqitMorningBriefShapeV4 -Version $shapeVer
    $v6 = Test-JqitMorningBriefShapeV6 -Version $shapeVer
    $v7 = Test-JqitMorningBriefShapeV7 -Version $shapeVer
    if (-not $tplM.Success) {
        $out += & $add $(if ($recs.Count -gt 0) { $recs[0] } else { $null }) 'brief-template' 'fail' 'the first line is not the template line "<!-- template: morning-brief v<version> -->": a brief with no template line is a defect'
    } elseif ($Register.ContainsKey('MorningTemplateError') -and $Register['MorningTemplateError']) {
        $out += & $add $recs[0] 'brief-template' 'fail' ('the template on governance main could not be read ({0}): the brief''s version is not confirmed' -f $Register['MorningTemplateError'])
    } elseif ($Register.ContainsKey('MorningTemplateVersion') -and $Register['MorningTemplateVersion']) {
        $mainVer = [string]$Register['MorningTemplateVersion']
        $olderOk = @(); $accepted = Get-JqitMorningBriefAcceptedOlder; if ($accepted.ContainsKey($mainVer)) { $olderOk = @($accepted[$mainVer]) }
        if ($tplM.Groups[1].Value -cne $mainVer -and $olderOk -cnotcontains $tplM.Groups[1].Value) {
            $out += & $add $recs[0] 'brief-template' 'fail' ('the brief names template v{0} but governance main holds v{1}: render it again from the latest template' -f $tplM.Groups[1].Value, $Register['MorningTemplateVersion'])
        }
    } else {
        $out += & $add $recs[0] 'brief-template' 'warn' 'no governance template was given (-Governance): the brief''s template version was not compared with governance main'
    }

    # ---- placeholders. Every `{{...}}` the template prints is filled by its owner: the generator at render, the Azure helper, the lead.
    # A line the Azure helper owns fails brief-fill-azure, a line the lead owns fails brief-lead-remediation (both are owed by design on a freshly
    # rendered brief), and one only the generator owns fails brief-generator-gap (the render left it: a defect). The generator hints block is for the
    # lead and goes before print. A brief with neither the azure-filled stamp nor a stamp placeholder was edited by hand: it fails as well.
    $inHints = $false
    $azCtx = $false
    $stampLine = $false
    $stampFilled = $false
    foreach ($rec in $recs) {
        $t = [string]$rec.Text
        if (-not $inHints -and $t -match '^\s*<!--\s*generator hints') {
            $out += & $add $rec 'brief-lead-remediation' 'fail' 'the generator hints block is still in the brief: it is for the lead, who deletes it before print'
            $inHints = $true
        }
        if ($inHints) {
            if ($t.Trim() -eq '-->' -or $t -match '-->\s*$') { $inHints = $false }
            continue
        }
        # v0.7: part (c), the runner pools, is the Azure helper's (it needs the Azure CLI); part (b) is the model rate card and is not
        if ($v7) { if ($t -match '^\(c\)') { $azCtx = $true } elseif ($t -match '^##') { $azCtx = $false } }
        elseif ($t -match '^\(b\)') { $azCtx = $true } elseif ($t -match '^\(c\)') { $azCtx = $false }
        if ($t -match '^\s*<!--\s*azure-filled:') {
            $stampLine = $true
            if ($t -notmatch '\{\{') { $stampFilled = $true }
        }
        if ($t -notmatch '\{\{') { continue }
        $isAzure = $azCtx -or $t -match 'Azure helper' -or $t -match '^\|\s*Azure startup credit\b' -or $t -match '^\s*<!--\s*azure-filled:'
        # v0.6: the audit lozenge placeholder reads "generator and the daily AADG read, never the lead"; the words "never the lead" do not make it the lead's
        $tg = $t.Replace('never the lead', '')
        $generatorOnly = ($tg -match ':\s*generator(?:\s+and the daily AADG read,?)?\s*\}\}') -and ($tg -notmatch ':[^{}]*\blead\b[^{}]*\}\}') -and ($tg -notmatch '\{\{lead\}\}')
        $ph = [regex]::Match($t, '\{\{.*?\}\}').Value
        if ($ph.Length -gt 50) { $ph = $ph.Substring(0, 50) + '...' }
        if ($isAzure) {
            $out += & $add $rec 'brief-fill-azure' 'fail' ('the Azure helper''s placeholder is still here ({0}): it is filled before the lead judges and before the brief prints' -f $ph)
        } elseif ($generatorOnly) {
            $out += & $add $rec 'brief-generator-gap' 'fail' ('the render left a generator placeholder ({0}): the generator fills it at render time' -f $ph)
        } else {
            $out += & $add $rec 'brief-lead-remediation' 'fail' ('the lead''s placeholder is still here ({0}): the lead fills it before the brief prints' -f $ph)
        }
    }
    if (-not $stampLine) {
        $out += & $add $null 'brief-fill-azure' 'fail' 'no azure-filled stamp: the brief carries neither the filled stamp nor its placeholder, so the Azure block was deleted rather than filled'
    }

    # ---- [brief-order]: four sections, fixed order, the summary first, nothing machinery before it.
    if ($summaryIdx.Count -eq 0) {
        $out += & $add $null 'brief-order' 'fail' 'no "Executive Summary" section: the brief opens with it'
    } else {
        $first = $summaryIdx[0]
        foreach ($s in $secs) {
            if ($s.Index -lt $first) {
                $out += & $add $recs[$s.Index] 'brief-order' 'fail' ('a section ("{0}") sits before the Executive Summary: the summary comes first' -f $s.Title)
            }
        }
        $inFence = $false
        for ($i = 0; $i -lt $first; $i++) {
            if ($recs[$i].Text -match '^\s*(```|~~~)') { $inFence = -not $inFence; continue }
            if (-not $inFence -and $recs[$i].Text -match '^\s*\|') {
                $out += & $add $recs[$i] 'brief-order' 'fail' 'a table row sits before the Executive Summary: the summary comes first, and machinery rows live on the dashboard'
                break
            }
        }
    }
    $seen = @($secs | Where-Object { $null -ne $_.Key } | ForEach-Object { $_.Key })
    $expected = @(Get-JqitMorningBriefSectionKeys -Version $shapeVer)
    $missing = @($expected | Where-Object { $seen -notcontains $_ })
    foreach ($m in $missing) { $out += & $add $null 'brief-order' 'fail' ('section "{0}" is missing: the brief has four sections, in a fixed order' -f $m) }
    # [brief-no-appendix] (owner, 17 October 2026): the estate health lives on the dashboard, so the brief carries no appendix.
    foreach ($s in @($secs | Where-Object { $null -eq $_.Key -and $_.Title -match '(?i)^Appendix\b' })) {
        $out += & $add $recs[$s.Index] 'brief-no-appendix' 'fail' ('"{0}" is not a section of the brief: the estate health lives in the dashboard''s Estate health block, and a failing check is named in its ladder column' -f $s.Title)
    }
    if ($missing.Count -eq 0 -and ($seen -join '|') -ne ($expected -join '|')) {
        $out += & $add $null 'brief-order' 'fail' ('sections read "{0}", the fixed order is "{1}"' -f ($seen -join ' > '), ($expected -join ' > '))
    }

    # ---- [brief-lozenge] (owner: "I don't like word, just keep the status ball"): a status is one code-span lozenge with the dashboard's dot and
    # words, three only. A status word or a status circle outside a valid lozenge is a defect, wherever it sits.
    $lozRx = Get-JqitMorningBriefLozengeRx
    # template v0.6: the three audit lozenges (PASS, DEVIATE, FAILED) stand in the table rows of the two audit sections and nowhere else
    $auditRx = Get-JqitMorningBriefLozengeRx -Audit
    $auditIdx = New-Object 'System.Collections.Generic.HashSet[int]'
    if ($v6) {
        for ($s = 0; $s -lt $secs.Count; $s++) {
            if ($secs[$s].Key -cne 'Design Assurance' -and $secs[$s].Key -cne 'Build Assurance') { continue }
            $to = if ($s + 1 -lt $secs.Count) { $secs[$s + 1].Index - 1 } else { $recs.Count - 1 }
            for ($i = $secs[$s].Index; $i -le $to; $i++) { [void]$auditIdx.Add($i) }
        }
    }
    $inHints = $false
    $inFence = $false
    $recNo = -1
    foreach ($rec in $recs) {
        $recNo++
        $t = [string]$rec.Text
        if ($t -match '^\s*<!--\s*generator hints') { $inHints = $true }
        if ($inHints) { if ($t -match '-->\s*$') { $inHints = $false }; continue }
        if ($t -match '^\s*(```|~~~)') { $inFence = -not $inFence; continue }
        if ($inFence -or $t -match '^\s*<!--') { continue }
        # the Status cell of the scheduled tasks table carries its own lozenges (green SUCCEEDED, red for the other four words), judged by Test-JqitScheduledTasksTableRows
        $tl = $t
        if ($schedCellLines.Contains([int]$rec.Line)) { $sc = Split-JqitMorningBriefRow -Text $t; if ($sc.Count -eq 5) { $tl = '| ' + (@($sc[0], $sc[1], $sc[2], $sc[3]) -join ' | ') + ' |' } }
        $rest = [regex]::Replace($tl, $lozRx, ' ')
        if ($auditIdx.Contains($recNo) -and $t -match '^\s*\|') { $rest = [regex]::Replace($rest, $auditRx, ' ') }
        if ($rest -cmatch 'ON TRACK|AT RISK|OFF TRACK|[🟢🟡🔴]') {
            $out += & $add $rec 'brief-lozenge' 'fail' 'a status is one lozenge in a code span with its circle and words (`🟢 ON TRACK`, `🟡 AT RISK` or `🔴 OFF TRACK`): here the dot or the words stand outside one, or the pair is not one of the three'
        }
    }

    # ---- Section 1: the High-level summary, the bone table and the ladder.
    $ladderSev = @{}      # Key -> severity of the column's Status cell
    $ladderHappened = @{} # Key -> the What happened cell
    $ladderRemed = @{}    # Key -> the Remediation cell
    $ladderRec = @{}      # Key -> the Status row record
    $rungs = @(Get-JqitMorningBriefRungs)
    if ($summaryIdx.Count -gt 0 -and -not $v7) {
        $block = @(Get-JqitMorningBriefBlock -Records $recs -Sections $secs -Key 'Executive Summary')
        $bodyRecs = @($block | Where-Object { [string]$_.Text -notmatch '^\s*$' })
        $leads = @($bodyRecs | Where-Object { [string]$_.Text -match '^\*\*' } | ForEach-Object { ([string]$_.Text -replace '^\*\*(.+?)\*\*.*$', '$1').Trim() })
        $wantLeads = @('High-level summary', 'Alignment with the target state', 'The ladder')
        $leadsShort = @($leads | ForEach-Object { $l = $_; $hit = $wantLeads | Where-Object { $l.StartsWith($_) } | Select-Object -First 1; if ($hit) { $hit } else { $l } })
        if (($leadsShort -join '|') -ne ($wantLeads -join '|')) {
            $out += & $add $recs[$summaryIdx[0]] 'summary-shape' 'fail' ('section 1 reads "{0}", the template''s order is "{1}"' -f ($leadsShort -join ' > '), ($wantLeads -join ' > '))
        }

        # the High-level summary bullets: two or three, one sentence and 12 words at most each, no machinery names
        $hsStart = -1
        for ($i = 0; $i -lt $block.Count; $i++) { if ([string]$block[$i].Text -match '^\*\*High-level summary\*\*') { $hsStart = $i; break } }
        if ($hsStart -ge 0) {
            $bullets = @()
            for ($i = $hsStart + 1; $i -lt $block.Count; $i++) {
                $raw = [string]$block[$i].Text
                if ($raw -match '^\*\*') { break }
                if ([string]::IsNullOrWhiteSpace($raw)) { continue }
                if ($raw -match '^\s*[-*+]\s+(.+)$') { $bullets += [pscustomobject]@{ Rec = $block[$i]; Text = [string]$Matches[1] }; continue }
                $out += & $add $block[$i] 'summary-shape' 'fail' 'the High-level summary is bullets only: no prose paragraph here'
            }
            $real = @($bullets | Where-Object { $_.Text -notmatch '\{\{' })
            $placeholderLeft = ($bullets.Count -ne $real.Count)
            if (-not $placeholderLeft -and ($bullets.Count -lt 2 -or $bullets.Count -gt 3)) {
                $out += & $add $block[$hsStart] 'summary-bullet-count' 'fail' ('the High-level summary has {0} bullet(s): two or three' -f $bullets.Count)
            }
            $banned = @(Get-JqitMorningBriefBannedNames)
            $checkNames = @(Get-JqitMorningBriefCheckNames)
            if ($Register.ContainsKey('MorningPrep') -and $Register['MorningPrep']) {
                $checkNames += @(Get-JqitMorningBriefPrepRows -Text ([string]$Register['MorningPrep']) | ForEach-Object { $_.Names })
            }
            foreach ($b in $real) {
                $body = (Remove-JqitNonProse -Text $b.Text).Trim()
                $words = Measure-JqitWords -Sentence $body
                $sentences = @(Get-JqitSentences -Text $body).Count
                if ($words -gt 12 -or $sentences -gt 1) {
                    $out += & $add $b.Rec 'summary-bullet-words' 'fail' ('summary bullet is {0} words in {1} sentence(s): one sentence, 12 words at most' -f $words, $sentences)
                }
                $nameText = [regex]::Replace($b.Text, $lozRx, ' ')
                foreach ($cn in $checkNames) { $nameText = [regex]::Replace($nameText, [regex]::Escape($cn), ' ', 'IgnoreCase') }
                foreach ($pat in $banned) {
                    $mm = [regex]::Match($nameText, $pat, 'IgnoreCase')
                    if ($mm.Success) {
                        $out += & $add $b.Rec 'summary-names' 'fail' ('"{0}" is machinery vocabulary: say "the fleet", "a worker" or "the start gate"' -f $mm.Value)
                        break
                    }
                }
                if ($body -match '\d+(\.\d+)?\s?%|\d+\.\d+|[$]\s?\d|\bUSD\s?\d') {
                    $out += & $add $b.Rec 'summary-numbers' 'warn' 'a figure in a summary bullet: numbers live in the tables below, the bullet says the outcome'
                }
            }
        }

        if ($v4) {
        # ---- template v0.4 (owner, 22 October 2026): the six-bone table and the ladder share ONE layout, "<row> | Description | Status | Risk | Remediation". A status is
        # one lozenge; the cell never repeats "(lead's judgement)", because the line above the table says it once. Risk and Remediation are bullets (brief-cell-prose
        # judges them below); an on-track row's Remediation reads "None needed.".
        $remCheck = {
            param($Rec, [string] $Label, [int] $Sev, [string] $Rem)
            if ($Sev -lt 0 -or $Rem -match '\{\{') { return }
            $isNone = ($Rem.Trim().TrimEnd('.') -ceq 'None needed')
            if ($Sev -eq 0 -and -not $isNone) {
                & $add $Rec 'brief-remediation' 'fail' ('{0} is on track and carries a remediation: an on-track row''s Remediation reads "None needed."' -f $Label)
            }
            if ($Sev -gt 0 -and ($isNone -or [string]::IsNullOrWhiteSpace($Rem))) {
                & $add $Rec 'brief-remediation' 'fail' ('{0} is not on track and has no remediation: bullets with who and when, after the 72-hour recall' -f $Label)
            }
        }
        $boneHeader = @('Bone', 'Description', 'Status', 'Risk', 'Remediation')
        $boneTable = Get-JqitMorningBriefTable -Records $block -Header $boneHeader
        if (-not $boneTable.Found) {
            $out += & $add $recs[$summaryIdx[0]] 'brief-bones' 'fail' 'the bones table is missing or its header is not "Bone | Description | Status | Risk | Remediation"'
        } else {
            $bonesWant = @(Get-JqitMorningBriefBoneNames -Version $shapeVer)
            $bonesGot = @($boneTable.Rows | ForEach-Object { $_.Cells[0] })
            if (($bonesGot -join '|') -cne ($bonesWant -join '|')) {
                $out += & $add $boneTable.Header 'brief-bones' 'fail' ('the bones table has the rows "{0}": it has six, in this order: {1}' -f ($bonesGot -join ', '), ($bonesWant -join ', '))
            }
            foreach ($row in $boneTable.Rows) {
                if ($row.Cells.Count -ne 5) { $out += & $add $row.Rec 'brief-bones' 'fail' 'a bones row must have five cells'; continue }
                $bs = Get-JqitMorningBriefCellSeverity -Cell $row.Cells[2]
                if ($bs -lt 0 -and $row.Cells[2] -notmatch '\{\{') {
                    $out += & $add $row.Rec 'brief-bones' 'fail' ('{0}: the Status cell is exactly one lozenge in a code span' -f $row.Cells[0])
                }
                if ([string]::IsNullOrWhiteSpace($row.Cells[1])) { $out += & $add $row.Rec 'brief-bones' 'fail' ('{0}: the Description is empty' -f $row.Cells[0]) }
                if ([string]::IsNullOrWhiteSpace($row.Cells[3])) { $out += & $add $row.Rec 'brief-bones' 'fail' ('{0}: the Risk cell is empty' -f $row.Cells[0]) }
                $out += @(& $remCheck $row.Rec $row.Cells[0] $bs $row.Cells[4])
            }
        }
        $ladderHeader = @('Ladder', 'Description', 'Status', 'Risk', 'Remediation')
        $ladder = Get-JqitMorningBriefTable -Records $block -Header $ladderHeader
        if (-not $ladder.Found) {
            $out += & $add $recs[$summaryIdx[0]] 'brief-ladder' 'fail' 'the ladder is missing or its header is not "Ladder | Description | Status | Risk | Remediation"'
        } else {
            $rowNames = @($ladder.Rows | ForEach-Object { $_.Cells[0] })
            $rungWant = @($rungs | ForEach-Object { $_.Name })
            if (($rowNames -join '|') -cne ($rungWant -join '|')) {
                $out += & $add $ladder.Header 'brief-ladder' 'fail' ('the ladder has the rows "{0}": it has {1}, in this order' -f ($rowNames -join ', '), ($rungWant -join ', '))
            }
            foreach ($row in $ladder.Rows) {
                if ($row.Cells.Count -ne 5) { $out += & $add $row.Rec 'brief-ladder' 'fail' ('the ladder row "{0}" must have five cells' -f $row.Cells[0]); continue }
                $rung = @($rungs | Where-Object { $_.Name -ceq $row.Cells[0] } | Select-Object -First 1)
                if ($rung.Count -eq 0) { continue }
                $k = $rung[0].Key
                $sev = Get-JqitMorningBriefCellSeverity -Cell $row.Cells[2]
                if ($sev -lt 0 -and $row.Cells[2] -notmatch '\{\{') {
                    $out += & $add $row.Rec 'brief-ladder' 'fail' ('{0}: the Status cell is exactly one lozenge in a code span' -f $row.Cells[0])
                }
                $ladderRec[$k] = $row.Rec
                $ladderSev[$k] = $sev
                $ladderHappened[$k] = $row.Cells[3]
                $ladderRemed[$k] = $row.Cells[4]
                if ([string]::IsNullOrWhiteSpace($row.Cells[3])) { $out += & $add $row.Rec 'brief-ladder' 'fail' ('{0}: the Risk cell is empty' -f $row.Cells[0]) }
                $out += @(& $remCheck $row.Rec $row.Cells[0] $sev $row.Cells[4])
            }
        }
        } else {
        # the five-bone table
        $boneHeader = @('Bone', 'What it is', 'Status', 'Where it stands')
        $boneTable = Get-JqitMorningBriefTable -Records $block -Header $boneHeader
        if (-not $boneTable.Found) {
            $out += & $add $recs[$summaryIdx[0]] 'brief-bones' 'fail' 'the target-state table is missing or its header is not "Bone | What it is | Status | Where it stands"'
        } else {
            $bonesWant = @(Get-JqitMorningBriefBones)
            $bonesGot = @($boneTable.Rows | ForEach-Object { $_.Cells[0] })
            if (($bonesGot -join '|') -ne ($bonesWant -join '|')) {
                $out += & $add $boneTable.Header 'brief-bones' 'fail' ('the target-state table has the rows "{0}": it has five, a to e, in order' -f ($bonesGot -join ', '))
            }
            foreach ($row in $boneTable.Rows) {
                if ($row.Cells.Count -ne 4) { $out += & $add $row.Rec 'brief-bones' 'fail' 'a target-state row must have four cells'; continue }
                # template rule 5: a measured status is exactly one lozenge; a status that is the lead's judgement says so, "<lozenge> (lead's judgement)"
                $boneStatus = $row.Cells[2] -replace "\s*\(lead's judgement\)\s*$", ''
                if ((Get-JqitMorningBriefCellSeverity -Cell $boneStatus) -lt 0 -and $row.Cells[2] -notmatch '\{\{') {
                    $out += & $add $row.Rec 'brief-bones' 'fail' ("bone {0}: the Status cell is one lozenge in a code span, followed by (lead's judgement) when it is not a measured check" -f $row.Cells[0])
                }
                # read 1 of 2, M2: a bare lozenge reads as a measured status, so it is allowed only on a bone a generated check measured (the set the caller passes); on any other
                # bone the cell must say it is the lead's judgement. With no set given (library use) this is not judged.
                if ($Register.ContainsKey('MorningMeasuredBones') -and $row.Cells[2] -notmatch '\{\{' -and $row.Cells[2] -cmatch '^`' -and $row.Cells[2] -notmatch "\(lead's judgement\)\s*$" -and (@($Register['MorningMeasuredBones']) -cnotcontains [string]$row.Cells[0])) {
                    $out += & $add $row.Rec 'brief-bones' 'fail' ("bone {0}: no generated check measured it, so its Status is the lead's judgement and says so: the lozenge followed by (lead's judgement)" -f $row.Cells[0])
                }
                if ([string]::IsNullOrWhiteSpace($row.Cells[3])) {
                    $out += & $add $row.Rec 'brief-bones' 'fail' ('bone {0}: "Where it stands" is empty' -f $row.Cells[0])
                }
            }
        }

        # the ladder
        $ladderHeader = @('') + @($rungs | ForEach-Object { $_.Name })
        $ladder = Get-JqitMorningBriefTable -Records $block -Header $ladderHeader
        if (-not $ladder.Found) {
            $out += & $add $recs[$summaryIdx[0]] 'brief-ladder' 'fail' ('the ladder is missing or its header is not "| | {0} |"' -f (@($rungs | ForEach-Object { $_.Name }) -join ' | '))
        } else {
            $rowNames = @($ladder.Rows | ForEach-Object { ($_.Cells[0] -replace '[*`]', '').Trim() })
            if (($rowNames -join '|') -ne 'Status|What happened|Remediation') {
                $out += & $add $ladder.Header 'brief-ladder' 'fail' ('the ladder has the rows "{0}": it has Status, What happened and Remediation, in that order' -f ($rowNames -join ', '))
            }
            foreach ($row in $ladder.Rows) {
                $rn = ($row.Cells[0] -replace '[*`]', '').Trim()
                if ($row.Cells.Count -ne $ladderHeader.Count) { $out += & $add $row.Rec 'brief-ladder' 'fail' ('the ladder''s {0} row must have six column cells' -f $rn); continue }
                for ($c = 0; $c -lt $rungs.Count; $c++) {
                    $k = $rungs[$c].Key
                    $cell = $row.Cells[$c + 1]
                    if ($rn -ceq 'Status') {
                        $ladderRec[$k] = $row.Rec
                        $sev = Get-JqitMorningBriefCellSeverity -Cell $cell
                        if ($sev -lt 0 -and $cell -notmatch '\{\{') {
                            $out += & $add $row.Rec 'brief-ladder' 'fail' ('column {0}: the Status cell is exactly one lozenge in a code span' -f $rungs[$c].Name)
                        }
                        $ladderSev[$k] = $sev
                    } elseif ($rn -ceq 'What happened') { $ladderHappened[$k] = $cell }
                    elseif ($rn -ceq 'Remediation') { $ladderRemed[$k] = $cell }
                }
            }
            # [brief-remediation]: "None needed." on a column that is on track, and a real action on every column that is not
            foreach ($r in $rungs) {
                $k = $r.Key
                if (-not ($ladderSev.ContainsKey($k) -and $ladderRemed.ContainsKey($k))) { continue }
                $sev = [int]$ladderSev[$k]
                $rem = [string]$ladderRemed[$k]
                if ($sev -lt 0 -or $rem -match '\{\{') { continue }
                $isNone = ($rem.Trim().TrimEnd('.') -ceq 'None needed')
                if ($sev -eq 0 -and -not $isNone) {
                    $out += & $add $ladderRec[$k] 'brief-remediation' 'fail' ('column {0} is on track and carries a remediation: an on-track column reads "None needed."' -f $r.Name)
                }
                if ($sev -gt 0 -and ($isNone -or [string]::IsNullOrWhiteSpace($rem))) {
                    $out += & $add $ladderRec[$k] 'brief-remediation' 'fail' ('column {0} is not on track and has no remediation: one action with who and when, after the 72-hour recall' -f $r.Name)
                }
                if ($sev -gt 0 -and -not $isNone -and -not [string]::IsNullOrWhiteSpace($rem) -and $rem -notmatch '\([^()]*,[^()]*\)') {
                    $out += & $add $ladderRec[$k] 'brief-remediation' 'warn' ('column {0}: a remediation reads "action (who, when)"' -f $r.Name)
                }
            }
        }

        }

        # ---- [brief-names-check]: every non-green row of the prep file is named in the ladder column that carries its tag.
        if ($Register.ContainsKey('MorningPrep')) {
            $prepRows = @(Get-JqitMorningBriefPrepRows -Text ([string]$Register['MorningPrep']))
            if ($prepRows.Count -eq 0) {
                $out += & $add $null 'brief-names-check' 'fail' 'the -Prep file carries no data row (no table row with a status, no ## section of a known service with words under it, no "name: RED" line; headings, blanks, zero-width characters and NUL bytes are not rows): the failing checks cannot be compared, so the brief is refused'
            }
            foreach ($row in $prepRows) {
                if ([int]$row.Severity -lt 0) {
                    $out += & $add $null 'brief-names-check' 'warn' ('the prep row "{0}" carries none of the generator''s status words (GREEN, AMBER, RED, PASS, FAIL, yes, no, not measured, failed to collect ...): read it by hand' -f $row.Name)
                    continue
                }
                if ([int]$row.Severity -eq 0) { continue }
                $k = $row.Key
                if (-not $k) {
                    $out += & $add $recs[$summaryIdx[0]] 'brief-names-check' 'fail' ('non-green prep row "{0}" carries no ladder tag and names no service with a default column: end its line with [P], [2a], [2b], [U], [Q] or [S]' -f $row.Name)
                    continue
                }
                $colSev = if ($ladderSev.ContainsKey($k)) { [int]$ladderSev[$k] } else { -1 }
                $where = if ($ladderRec.ContainsKey($k)) { $ladderRec[$k] } else { $recs[$summaryIdx[0]] }
                if ($colSev -lt [int]$row.Severity) {
                    $out += & $add $where 'brief-names-check' 'fail' ('check "{0}" reads {1} in the prep file but ladder column {2} does not' -f $row.Name, $(if ([int]$row.Severity -eq 2) { 'OFF TRACK' } else { 'AT RISK or worse' }), $k)
                    continue
                }
                $cellText = (([string]$ladderHappened[$k]) + ' ' + ([string]$ladderRemed[$k]))
                $named = @($row.Names | Where-Object { $cellText.IndexOf([string]$_, [System.StringComparison]::OrdinalIgnoreCase) -ge 0 })
                if ($named.Count -eq 0 -and $cellText -notmatch '\{\{') {
                    $out += & $add $where 'brief-names-check' 'fail' ('ladder column {0} does not name the failing check "{1}": "What happened" or "Remediation" says it' -f $k, $row.Name)
                }
                $rem = if ($ladderRemed.ContainsKey($k)) { [string]$ladderRemed[$k] } else { '' }
                if ($rem -notmatch '\{\{' -and ([string]::IsNullOrWhiteSpace($rem) -or $rem.Trim().TrimEnd('.') -ceq 'None needed')) {
                    $out += & $add $where 'brief-names-check' 'fail' ('ladder column {0} has no remediation for the failing check "{1}"' -f $k, $row.Name)
                }
            }
        } else {
            $out += & $add $null 'brief-names-check' 'warn' 'no -Prep file given: the failing checks were not compared with the prep file''s generated rows'
        }
    }

    # ---- Section 2, Rate Card: (a) accounts and credits, (b) Azure services, (c) worker cap, (d) the readout link.
    $rate = @(Get-JqitMorningBriefBlock -Records $recs -Sections $secs -Key 'Rate Card')
    if (@($secs | Where-Object { $_.Key -eq 'Rate Card' }).Count -gt 0 -and -not $v7) {
        $mark = @{}
        foreach ($pair in @(@('a', '^\(a\) Accounts and credits\.'), @('b', '^\(b\) Azure services, Cost Management for\b'), @('c', '^\(c\) Worker cap\.'), @('d', '^\(d\) Model rate card and tuning:'))) {
            $hit = @($rate | Where-Object { [string]$_.Text -match $pair[1] } | Select-Object -First 1)
            if ($hit.Count -eq 0) { $out += & $add $null 'brief-rate-card' 'fail' ('the Rate Card has no "({0})" part in the template''s wording' -f $pair[0]) } else { $mark[$pair[0]] = $hit[0] }
        }
        if ($mark.Count -eq 4 -and (($mark['a'].Line -gt $mark['b'].Line) -or ($mark['b'].Line -gt $mark['c'].Line) -or ($mark['c'].Line -gt $mark['d'].Line))) {
            $out += & $add $mark['a'] 'brief-rate-card' 'fail' 'the Rate Card parts read out of order: (a), (b), (c), (d)'
        }
        $acct = Get-JqitMorningBriefTable -Records $rate -Header @('Resource', 'Total', 'Expiry', 'Spent', 'Verdict')
        if (-not $acct.Found) {
            $out += & $add $null 'brief-rate-card' 'fail' 'part (a) has no table headed "Resource | Total | Expiry | Spent | Verdict"'
        } else {
            if ($acct.Rows.Count -eq 0 -or $acct.Rows[0].Cells[0] -cne 'Azure startup credit') {
                $out += & $add $acct.Header 'brief-rate-card' 'fail' 'part (a) opens with the "Azure startup credit" row'
            }
            foreach ($row in $acct.Rows) {
                if ($row.Cells.Count -ne 5) { $out += & $add $row.Rec 'brief-rate-card' 'fail' 'a part (a) row must have five cells'; continue }
                if ($row.Cells[4] -notmatch '\{\{' -and $row.Cells[4] -notmatch $lozRx) {
                    $out += & $add $row.Rec 'brief-rate-card' 'fail' ('"{0}": the Verdict cell opens with a lozenge in a code span' -f $row.Cells[0])
                }
            }
        }
        # ---- [brief-runner-pools] (template v0.3, owner 21 October 2026): the Runner pools table - found by its header (first cell Pool) - has one row per pool, and every
        # cell is a figure or "not measured: <why>": never blank, never a bare guess. A template that carries the table and a brief that lost it fails too.
        $poolHdrRec = @($rate | Where-Object { [string]$_.Text -match '^\|\s*Pool\s*\|' } | Select-Object -First 1)
        $tplHasPools = ($Register.ContainsKey('MorningTemplateText') -and [string]$Register['MorningTemplateText'] -match '(?m)^\|\s*Pool\s*\|')
        if ($poolHdrRec.Count -eq 0) {
            if ($tplHasPools) { $out += & $add $null 'brief-runner-pools' 'fail' 'the template has a Runner pools table (a header row starting "Pool") and the brief has none' }
        } else {
            $poolHc = Split-JqitMorningBriefRow -Text ([string]$poolHdrRec[0].Text)
            $poolTable = Get-JqitMorningBriefTable -Records $rate -Header $poolHc
            if ($poolTable.Rows.Count -eq 0) { $out += & $add $poolHdrRec[0] 'brief-runner-pools' 'fail' 'the Runner pools table has no row: one row per pool' }
            foreach ($row in $poolTable.Rows) {
                if ([string]$row.Rec.Text -match '\{\{') { continue }
                if ($row.Cells.Count -ne $poolHc.Count) { $out += & $add $row.Rec 'brief-runner-pools' 'fail' ('a Runner pools row has {0} cells, the header has {1}' -f $row.Cells.Count, $poolHc.Count); continue }
                for ($ci = 0; $ci -lt $row.Cells.Count; $ci++) {
                    $cv = [string]$row.Cells[$ci]
                    if ([string]::IsNullOrWhiteSpace($cv)) {
                        $out += & $add $row.Rec 'brief-runner-pools' 'fail' ('Runner pools, "{0}": the cell is blank - write the figure, or "not measured: <why>"' -f $poolHc[$ci])
                    } elseif ($cv -match '^(?i)not measured' -and $cv -cnotmatch '^not measured: \S') {
                        $out += & $add $row.Rec 'brief-runner-pools' 'fail' ('Runner pools, "{0}": "not measured" is followed by a colon and the reason' -f $poolHc[$ci])
                    } elseif ($ci -gt 0 -and $cv -match '^(?i)(n/?a|tbd|tbc|unknown|none|nil|-+|\?+|about\b.*|approx.*|around\b.*|roughly\b.*|maybe\b.*|probably\b.*)$') {
                        # read 1 of 2, L1: a placeholder word or an estimate is not a figure
                        $out += & $add $row.Rec 'brief-runner-pools' 'fail' ('Runner pools, "{0}": "{1}" is not a figure - write the figure, or "not measured: <why>"' -f $poolHc[$ci], $cv)
                    }
                }
            }
        }
        $svc = @($rate | Where-Object { [string]$_.Text -match '^\|\s*Service\s*\|' })
        if ($svc.Count -eq 0) { $out += & $add $null 'brief-rate-card' 'fail' 'part (b) has no services table headed "Service | <date> | Recommendation"' }
        $cap = @()
        if ($mark.ContainsKey('c') -and $mark.ContainsKey('d')) {
            $cap = @($rate | Where-Object { $_.Line -gt $mark['c'].Line -and $_.Line -lt $mark['d'].Line -and [string]$_.Text -match '^\s*[-*+]\s+' })
        }
        if ($mark.ContainsKey('c') -and $mark.ContainsKey('d')) {
            if ($cap.Count -ne 3 -or [string]$cap[$cap.Count - 1].Text -notmatch '^\s*[-*+]\s+Advice:') {
                $out += & $add $mark['c'] 'brief-rate-card' 'fail' 'part (c) is three bullets, the last starting "Advice:"'
            }
        }
    }

    # the Since block closes the last section of every version: the heading, then the Merged and Still running bullets or the one nothing line
    $checkSince = {
        param($act)
        $res = @()
        $sinceIdx = -1
        for ($i = 0; $i -lt $act.Count; $i++) { if ([string]$act[$i].Text -match '^\*\*Since ') { $sinceIdx = $i; break } }
        if ($sinceIdx -lt 0) {
            $res += & $add $null 'brief-since' 'fail' 'the last section ends with the Since block: "**Since hh:mm**"'
        } else {
            $sm = [regex]::Match([string]$act[$sinceIdx].Text, '^\*\*Since (?<t>\{\{[^}]*\}\}|\d{2}:\d{2})\*\*\s*$')
            if (-not $sm.Success) { $res += & $add $act[$sinceIdx] 'brief-since' 'fail' 'the Since heading is "**Since hh:mm**", the prep time' }
            $tail = @($act | Select-Object -Skip ($sinceIdx + 1) | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_.Text) })
            $merged = @($tail | Where-Object { [string]$_.Text -match '^\s*[-*+]\s+Merged:' })
            $running = @($tail | Where-Object { [string]$_.Text -match '^\s*[-*+]\s+Still running:' })
            $nothing = @($tail | Where-Object { [string]$_.Text -match '^Since \d{2}:\d{2}: nothing new since the prep\.' })
            if (-not (($merged.Count -eq 1 -and $running.Count -eq 1) -or $nothing.Count -eq 1)) {
                $res += & $add $act[$sinceIdx] 'brief-since' 'fail' 'the Since block holds a "- Merged:" bullet and a "- Still running:" bullet, or the one line "Since hh:mm: nothing new since the prep."'
            }
        }
        return $res
    }

    # ---- Sections 3 and 4 of template v0.6 (; owner rulings of 2026-11-05): the two audit tables, Design Assurance and Build Assurance. Each is a counts
    # line, the five-column table (#, the decision, Design Alignment, Status, Actions), a totals line; the counts, the totals and the Status lozenges of the rows agree. The generator
    # owns the population and the Status (a placeholder left in a row fails the placeholder rules, and the row is judged once it is filled); the lead owns the Actions cell, which opens
    # with a bold Yes, No, Hold, Noted or Run, or is None. The brief closes with the reply form "Reply by row" (rule brief-actions) and the Since block.
    if ($v6 -and -not $v7) {
        $auditSecs = @(
            @{ Key = 'Design Assurance'; Num = 3; Noun = 'design'; Head = @('#', 'Design Decision', 'Design Alignment', 'Status', 'Actions') },
            @{ Key = 'Build Assurance'; Num = 4; Noun = 'building'; Head = @('#', 'Building Decision', 'Design Alignment', 'Status', 'Actions') }
        )
        foreach ($as in $auditSecs) {
            if (@($secs | Where-Object { $_.Key -eq $as.Key }).Count -eq 0) { continue }
            $ablock = @(Get-JqitMorningBriefBlock -Records $recs -Sections $secs -Key $as.Key)
            $countRx = '^\s*(?<n>\{\{n\}\}|\d+) ' + $as.Noun + ' decisions? since the last brief(?: \([^)]*\))?: (?<p>\{\{n\}\}|\d+) pass, (?<d>\{\{n\}\}|\d+) deviate, (?<f>\{\{n\}\}|\d+) failed\. (?<r>\{\{n\}\}|\d+) rows? needs? you\.\s*$'
            $countLine = @($ablock | Where-Object { [string]$_.Text -match $countRx } | Select-Object -First 1)
            $totalRx = '^\*\*Totals\*\*: (?<n>\{\{n\}\}|\d+) decisions? ' + [regex]::Escape($dot) + ' (?<p>\{\{n\}\}|\d+) pass ' + [regex]::Escape($dot) + ' (?<d>\{\{n\}\}|\d+) deviate ' + [regex]::Escape($dot) + ' (?<f>\{\{n\}\}|\d+) failed\.'
            $totalLine = @($ablock | Where-Object { [string]$_.Text -match $totalRx } | Select-Object -First 1)
            if ($countLine.Count -eq 0) {
                $out += & $add $null 'brief-decisions' 'fail' ('section {0} has no count line: "n {1} decisions since the last brief: n pass, n deviate, n failed. n rows need you."' -f $as.Num, $as.Noun)
            }
            if ($totalLine.Count -eq 0) {
                $out += & $add $null 'brief-decisions' 'fail' ('section {0} has no totals line: "**Totals**: n decisions {1} n pass {1} n deviate {1} n failed."' -f $as.Num, $dot)
            }
            $at = Get-JqitMorningBriefTable -Records $ablock -Header $as.Head
            if (-not $at.Found) {
                $out += & $add $null 'brief-decisions' 'fail' ('section {0} has no table headed "{1}"' -f $as.Num, ($as.Head -join ' | '))
                continue
            }
            $got = @{ pass = 0; deviate = 0; failed = 0 }
            $rowsTotal = 0
            $unfilled = $false
            $auditWords = @{ '🟢 PASS' = 'pass'; '🟡 DEVIATE' = 'deviate'; '🔴 FAILED' = 'failed' }
            foreach ($row in $at.Rows) {
                if ($row.Cells.Count -ne 5) { $out += & $add $row.Rec 'brief-decisions' 'fail' 'an audit row has five cells: #, the decision, Design Alignment, Status, Actions'; continue }
                if ([string]$row.Rec.Text -match '\{\{') { $unfilled = $true; continue }
                $rowsTotal++
                if ($row.Cells[0] -cnotmatch ('^' + $as.Num + '\.\d+$')) {
                    $out += & $add $row.Rec 'brief-decisions' 'fail' ('the first cell of a section {0} row is its number, "{0}.n", so the owner can reply by row: "{1}"' -f $as.Num, $row.Cells[0])
                }
                if ([string]::IsNullOrWhiteSpace($row.Cells[1]) -or [string]::IsNullOrWhiteSpace($row.Cells[2])) {
                    $out += & $add $row.Rec 'brief-decisions' 'fail' 'an audit row has the decision and its Design Alignment, neither empty'
                }
                $st = ([string]$row.Cells[3]).Trim().Replace([string][char]0x00A0, ' ')
                $stM = [regex]::Match($st, '^`(?<w>🟢 PASS|🟡 DEVIATE|🔴 FAILED)`$')
                if (-not $stM.Success) {
                    $out += & $add $row.Rec 'brief-decisions' 'fail' 'the Status cell is exactly one audit lozenge in a code span: `🟢 PASS`, `🟡 DEVIATE` or `🔴 FAILED`'
                } else { $got[$auditWords[$stM.Groups['w'].Value]]++ }
                if ($row.Cells[4] -cnotmatch '^(?:\*\*(?:Yes|No|Hold|Noted|Run\b[^*]*)\*\*|None)(?:<br>|$)') {
                    $out += & $add $row.Rec 'brief-decisions' 'fail' 'the Actions cell opens with a bold Yes, No, Hold, Noted or Run, or is None'
                }
                # template rule 10: no engineering tag reaches the brief, the audit tables included
                if (([string]$row.Cells[1] + ' ' + [string]$row.Cells[2]) -cmatch '\b(?:bone|plumbing) [a-e]\b') {
                    $out += & $add $row.Rec 'brief-target' 'fail' 'a decision or its Design Alignment names an engineering tag ("bone a to e" or "plumbing a to e"): name the bone, never the tag'
                }
            }
            if (-not $unfilled) {
                $tbl = @{ n = $rowsTotal; p = $got.pass; d = $got.deviate; f = $got.failed }
                foreach ($pair in @(@('count line', $countLine), @('totals line', $totalLine))) {
                    if ($pair[1].Count -eq 0) { continue }
                    $lm = [regex]::Match([string]$pair[1][0].Text, $(if ($pair[0] -ceq 'count line') { $countRx } else { $totalRx }))
                    foreach ($g in 'n', 'p', 'd', 'f') {
                        $v = $lm.Groups[$g].Value
                        if ($v -match '^\d+$' -and [int]$v -ne $tbl[$g]) {
                            $out += & $add $pair[1][0] 'brief-decisions' 'fail' ('the section {0} {1} says {2} for "{3}" but its table holds {4}' -f $as.Num, $pair[0], $v, $(switch ($g) { 'n' { 'decisions' } 'p' { 'pass' } 'd' { 'deviate' } 'f' { 'failed' } }), $tbl[$g])
                        }
                    }
                }
                if ($countLine.Count -gt 0) {
                    $rm = [regex]::Match([string]$countLine[0].Text, $countRx).Groups['r'].Value
                    if ($rm -match '^\d+$' -and [int]$rm -ne ($got.deviate + $got.failed)) {
                        $out += & $add $countLine[0] 'brief-decisions' 'fail' ('the section {0} count line says {1} row(s) need you but the table holds {2} deviate and {3} failed' -f $as.Num, $rm, $got.deviate, $got.failed)
                    }
                }
            }
        }
        $lastBlock = @(Get-JqitMorningBriefBlock -Records $recs -Sections $secs -Key 'Build Assurance')
        if (@($secs | Where-Object { $_.Key -eq 'Build Assurance' }).Count -gt 0) {
            if (@($lastBlock | Where-Object { [string]$_.Text -match 'Reply by row' }).Count -eq 0) {
                $out += & $add $null 'brief-actions' 'fail' 'section 4 closes its table with the reply form: Reply by row, in the form "3.4 hold, 4.2 yes".'
            }
            $out += & $checkSince $lastBlock
        }
    }

    # ---- Section 3, Decisions: the count line, then the lead's own and changed decisions as a table.
    $dec = @(Get-JqitMorningBriefBlock -Records $recs -Sections $secs -Key 'Decisions')
    if (-not $v6 -and @($secs | Where-Object { $_.Key -eq 'Decisions' }).Count -gt 0) {
        $countLine = @($dec | Where-Object { [string]$_.Text -match '^\s*(?:\{\{n\}\}|\d+) of (?:\{\{n\}\}|\d+) overnight decisions? agreed\.' -or [string]$_.Text -match '^\s*No overnight decisions\.' } | Select-Object -First 1)
        if ($countLine.Count -eq 0) {
            $out += & $add $null 'brief-decisions' 'fail' 'section 3 has no count line: "n of n overnight decisions agreed. n lead decisions." or "No overnight decisions."'
        }
        $none = ($countLine.Count -gt 0 -and [string]$countLine[0].Text -match '^\s*No overnight decisions\.')
        $dt = Get-JqitMorningBriefTable -Records $dec -Header @('#', 'Lead decision', 'Why it matters')
        if (-not $none) {
            if (-not $dt.Found) {
                $out += & $add $null 'brief-decisions' 'fail' 'section 3 has no table headed "# | Lead decision | Why it matters"'
            } else {
                foreach ($row in $dt.Rows) {
                    if ($row.Cells.Count -ne 3 -or @($row.Cells | Where-Object { [string]::IsNullOrWhiteSpace($_) }).Count -gt 0) {
                        $out += & $add $row.Rec 'brief-decisions' 'fail' 'a decision row has three cells, none empty: the id, the decision and why it matters'
                    }
                }
            }
        }
    }

    # ---- Section 4, Actions: the count line, the four-column table and the Since block.
    $act = @(Get-JqitMorningBriefBlock -Records $recs -Sections $secs -Key 'Actions')
    if (-not $v6 -and @($secs | Where-Object { $_.Key -eq 'Actions' }).Count -gt 0) {
        $claim = @($act | Where-Object { [string]$_.Text -match '^\s*(?:\{\{n\}\}|\d+) items? needs? you\.' } | Select-Object -First 1)
        $rationale = if ($v4) { 'Rationale (bone ' + $dot + ' P C U Q S)' } else { 'Rationale (target ' + $dot + ' P C U Q S)' }
        $at = Get-JqitMorningBriefTable -Records $act -Header @('#', 'Action', $rationale, 'Recommendation')
        if ($claim.Count -eq 0) {
            $out += & $add $null 'brief-actions' 'fail' 'section 4 opens with "n items need you. Rationale reads: ..."'
        } elseif ([string]$claim[0].Text -notmatch 'Rationale reads:') {
            $out += & $add $claim[0] 'brief-actions' 'fail' 'the opening line says how the Rationale column reads ("Rationale reads: the bone it serves (or Delete), then the ladder ...")'
        } elseif ($v4 -and [string]$claim[0].Text -notmatch 'Rationale reads:.*\bbone\b.*\bladder\b') {
            $out += & $add $claim[0] 'brief-actions' 'fail' 'the opening line reads "n items need you. Rationale reads: the bone it serves (or Delete), then the ladder (P, C 2a, C 2b, U, Q, S); a reading not named is none."'
        }
        if (-not $at.Found) {
            $out += & $add $null 'brief-actions' 'fail' ('the Actions table has the four columns "# | Action | {0} | Recommendation"' -f $rationale)
        } else {
            $claimed = -1
            if ($claim.Count -gt 0) { $cm = [regex]::Match([string]$claim[0].Text, '^\s*(\d+) items? needs? you\.'); if ($cm.Success) { $claimed = [int]$cm.Groups[1].Value } }
            $filled = 0
            foreach ($row in $at.Rows) {
                if ($row.Cells.Count -ne 4) { $out += & $add $row.Rec 'brief-actions' 'fail' 'an Actions row has four cells: #, Action, Rationale, Recommendation'; continue }
                if ($row.Rec.Text -match '\{\{') { continue }
                $filled++
                if ($row.Cells[0] -notmatch '^\d+$') { $out += & $add $row.Rec 'brief-actions' 'fail' 'the first cell of an Actions row is its number' }
                if ([string]::IsNullOrWhiteSpace($row.Cells[1])) { $out += & $add $row.Rec 'brief-actions' 'fail' 'an Actions row has an empty Action cell' }
                if ($v4) {
                    # template v0.4 rule 10: the Rationale cell opens with the bone the item serves (or Delete), then the dot and the readings that are not none; the engineering tags never reach the brief
                    $boneAlt = (@(Get-JqitMorningBriefBoneNames -Version $shapeVer | ForEach-Object { [regex]::Escape($_) }) + 'Delete') -join '|'
                    if ($row.Cells[2] -cnotmatch ('^(?:' + $boneAlt + ') ' + [regex]::Escape($dot) + ' \S')) {
                        $tagNote = if ($row.Cells[2] -cmatch '^(?:bone|plumbing) [a-e]\b|^[a-e] ') { ' (an engineering tag, a to e, is not for the owner: name the bone)' } else { '' }
                        $out += & $add $row.Rec 'brief-target' 'fail' ('the Rationale cell opens with one of the six bone names or Delete, then {0} and the readings that are not none{1}: "{2}"' -f $dot, $tagNote, $row.Cells[2])
                    } elseif ($row.Cells[2] -cmatch '\b(?:bone|plumbing) [a-e]\b') {
                        # read 1 of 2, L1: the opening was right but the cell names an engineering tag further on
                        $out += & $add $row.Rec 'brief-target' 'fail' ('the Rationale cell names an engineering tag ("bone a to e" or "plumbing a to e") after its opening: name the bone, never the tag, anywhere in the cell: "{0}"' -f $row.Cells[2])
                    }
                    if ($row.Cells[1] -cnotmatch '^\*\*[^*]+\*\*(?:<br>|$)') {
                        $out += & $add $row.Rec 'brief-actions' 'fail' 'the Action cell opens with one bold line, then bullets (**the owner item**<br>• what it is<br>• why now<br>• what changes)'
                    }
                } elseif ($row.Cells[2] -cnotmatch ('^(?:bone [a-e]|plumbing [a-e]|delete) ' + [regex]::Escape($dot) + ' \S')) {
                    $out += & $add $row.Rec 'brief-target' 'fail' ('the Rationale cell opens with a target tag, "bone a to e", "plumbing a to e" or "delete", then {0} and the readings that are not none: "{1}"' -f $dot, $row.Cells[2])
                }
                if ($row.Cells[3] -cnotmatch '^\*\*(?:Yes|No|Hold|Defer|Noted)\*\*') {
                    $out += & $add $row.Rec 'brief-actions' 'fail' 'the Recommendation cell opens with a bold Yes, No, Hold, Defer or Noted'
                }
            }
            if ($claimed -ge 0 -and $at.Rows.Count -gt 0 -and @($at.Rows | Where-Object { $_.Rec.Text -match '\{\{' }).Count -eq 0 -and $filled -ne $claimed) {
                $out += & $add $claim[0] 'brief-actions' 'fail' ('the opening line says {0} item(s) need the owner but the table has {1} row(s)' -f $claimed, $filled)
            }
        }
        if (@($act | Where-Object { [string]$_.Text -match '^Reply in the form "1 yes, 2 hold"\.' }).Count -eq 0) {
            $out += & $add $null 'brief-actions' 'fail' 'section 4 closes its table with the line: Reply in the form "1 yes, 2 hold".'
        }
        $out += & $checkSince $act
    }
    # ---- [brief-cell-prose] and the lozenge position (template v0.4 rule 9, owner, 22 October 2026): every table in the brief is in the executive register. A cell with
    # more than one fact is bullets ("• " items joined by <br>); a cell with two or more sentences and no bullet is a paragraph in a table; no sentence in a cell runs
    # over 20 words; a lozenge stands first in its cell, on its own line (lozenge<br>• ...), and is never split across lines. A row still holding a placeholder is judged
    # once it is filled.
    # template v0.7: the v0.7 rules judge the content that took the place of the bones, the ladder, the services, the worker cap and the audit rows
    if ($v7) { $out += @(Test-JqitMorningBriefV7 -Recs $recs -Secs $secs -Add $add -LozRx $lozRx -AuditRx $auditRx -ShapeVer $shapeVer -Register $Register) }
    if ($v4) {
        $cellInHints = $false
        $cellInFence = $false
        $sentenceSplit = '(?<=[.!?])\s+(?=[A-Z0-9*`"(])'
        $cellRecNo = -1
        $hostPending = $false
        $tableKind = ''
        $loginCol = -1
        foreach ($rec in $recs) {
            $cellRecNo++
            $t = [string]$rec.Text
            if ($t -match '^\s*<!--\s*generator hints') { $cellInHints = $true }
            if ($cellInHints) { if ($t -match '-->\s*$') { $cellInHints = $false }; continue }
            if ($t -match '^\s*(```|~~~)') { $cellInFence = -not $cellInFence; continue }
            # v0.7: the Model x Effort table of each host is "printed in full" (item 5, rule 13): the readout's own cells are not rewritten, so the cell register does not judge that one table
            # Only a table whose header starts "Model" under a "**Host: <name>**" label is exempt, and the exemption ends at the blank line after it, so the tuning table that follows is judged.
            if ($v7) {
                if ($t -match '^\*\*Host: \S') { $hostPending = $true; continue }
                if ($t -notmatch '^\s*\|') { $tableKind = ''; if (-not [string]::IsNullOrWhiteSpace($t)) { $hostPending = $false } }
                elseif ($hostPending -and $t -match '^\|\s*Model\s+\S+\s+Effort\s*\|') { $tableKind = 'model'; $hostPending = $false; continue }
                elseif ($tableKind -ceq 'model') { continue }
            }
            if ($t -notmatch '^\s*\|') { $loginCol = -1 }
            if ($cellInFence -or $t -notmatch '^\s*\|' -or $t -match '\{\{') { continue }
            $rowCells = Split-JqitMorningBriefRow -Text $t
            # v0.9: a login bullet carries its own red lozenge before the time (decision -399), so the Login expires column of the accounts table is judged by the time rule and not by the lozenge-first rule
            if ($v7 -and $null -ne $rowCells -and $rowCells.Count -ge 5 -and $rowCells[0] -ceq 'Resource') { $tableKind = 'accounts'; $loginCol = [array]::IndexOf(@($rowCells), 'Login expires') }
            elseif ($v7 -and $null -ne $rowCells -and $rowCells.Count -ge 5 -and $rowCells[0] -ceq 'Risk' -and $rowCells[3] -ceq 'Owner') { $tableKind = 'risks' }
            # (template 0.22): the Dynamic list moves table of sections 3, 4 and 5 is judged by its own rules, not as prose (header: List | Move | Evidence | Decider | Status)
            if ($v7 -and $null -ne $rowCells -and $rowCells.Count -eq 5 -and $rowCells[0] -ceq 'List' -and $rowCells[1] -ceq 'Move' -and $rowCells[3] -ceq 'Decider') { $tableKind = 'dynamic' }
            if ($null -eq $rowCells -or @($rowCells | Where-Object { $_ -match '^:?-{3,}:?$' }).Count -eq $rowCells.Count) { continue }
            # a data row of that table (not its header) has no sentence or word count, and its Decider cell is Orchestrator or Architect (summary-names)
            $dynData = ($tableKind -ceq 'dynamic' -and $rowCells.Count -eq 5 -and -not ($rowCells[0] -ceq 'List' -and $rowCells[3] -ceq 'Decider'))
            if ($dynData -and $rowCells[3] -cnotin @('Orchestrator', 'Architect')) { $out += & $add $rec 'summary-names' 'fail' ('the Decider cell of a Dynamic list moves row names the decider Orchestrator or Architect, not "{0}"' -f $rowCells[3]) }
            # in the two audit tables of v0.6 the audit lozenges are lozenges too (the same position rule); anywhere else only the three ladder ones are
            $cellLozRx = if ($auditIdx.Contains($cellRecNo)) { '(?:' + $lozRx + '|' + $auditRx + ')' } else { $lozRx }
            $cellIx = -1
            foreach ($cell in $rowCells) {
                $cellIx++
                # the scheduled tasks table's Schedule and Status cells are read by the table's own rule (Test-JqitScheduledTasksTableRows)
                if ($schedCellLines.Contains([int]$rec.Line) -and @($rowCells).Count -eq 5 -and ($cellIx -eq 2 -or $cellIx -eq 4)) { continue }
                $lozCount = [regex]::Matches($cell, $cellLozRx).Count
                if ($lozCount -gt 0 -and -not ($loginCol -ge 0 -and $cellIx -eq $loginCol) -and ($lozCount -ne 1 -or $cell -cnotmatch ('^' + $cellLozRx + '(?:<br>|$)'))) {
                    $out += & $add $rec 'brief-lozenge' 'fail' 'a lozenge stands first in its cell, on its own line (lozenge<br>• ...), one to a cell and never split across lines'
                }
                $plain = [regex]::Replace($cell, $cellLozRx, ' ')
                $parts = @($plain -split '<br>' | ForEach-Object { ($_ -replace '^\s*•\s*', '' -replace '\*\*', '' -replace '`', '').Trim() } | Where-Object { $_ })
                # v0.7 rule 12: in the accounts table a bracketed note on its own line under the main text is a note, not a second sentence - but its words still count against the 20-word limit
                $partsForSentences = $(if ($v7 -and $tableKind -ceq 'accounts') { @($parts | Where-Object { $_ -notmatch '^\([^()]*\)$' }) } else { $parts })
                $sentTotal = 0
                $longWords = 0
                foreach ($part in $parts) {
                    $sents = @($part -split $sentenceSplit | Where-Object { $_.Trim() })
                    if ($partsForSentences -contains $part) { $sentTotal += $sents.Count }
                    foreach ($s in $sents) {
                        $w = @($s -split '\s+' | Where-Object { $_ }).Count
                        if ($w -gt $longWords) { $longWords = $w }
                    }
                }
                # v0.7: in the Risks table only, the Owner and Due cells are lists, one to a line, with no sentence in them (the template says so): a list is not a paragraph
                $listLike = ($v7 -and $tableKind -ceq 'risks' -and ($cellIx -eq 3 -or $cellIx -eq 4) -and @($parts | Where-Object { $_ -match '[.!?:]' -or @($_ -split '\s+' | Where-Object { $_ }).Count -gt 8 }).Count -eq 0)
                if ($sentTotal -ge 2 -and -not $plain.Contains('• ') -and -not $listLike -and -not $dynData) {
                    $out += & $add $rec 'brief-cell-prose' 'fail' ('a table cell holds {0} sentences and no bullet: more than one fact is bullets ("• " items joined by <br>), never a paragraph in a table. A sentence ends at a full stop, question mark or exclamation mark followed by a capital letter, a digit or an opening mark, so an abbreviation such as "e.g. The" or "approx. 5" counts as a sentence end: write it out in words' -f $sentTotal)
                } elseif ($longWords -gt 20 -and -not $dynData) {
                    $out += & $add $rec 'brief-cell-prose' 'fail' ('a sentence in a table cell runs {0} words: 20 at most (a sentence ends at a full stop, question mark or exclamation mark followed by a capital letter, a digit or an opening mark, so an abbreviation inside the cell can split or join sentences wrongly: write it out in words)' -f $longWords)
                }
            }
        }
    }
    return $out
}

# ---------------------------------------------------------------------------------------------
# The scan
# ---------------------------------------------------------------------------------------------
function Invoke-JqitLanguageScan {
    <# Scans a set of @{ File; Line; Text } records. Pure - no I/O - so the selftest can drive it. #>
    param(
        [Parameter(Mandatory)] $Records,
        [Parameter(Mandatory)] $Register,
        $AvoidList = @(),
        $Acronyms = @(),
        # the evidence words of a layer (Get-JqitGlossaryEvidenceList); empty for a run with no layer, which leaves the scan as it was
        $Evidence = @(),
        [switch] $SkipAmericanSpelling,
        # in a diff scan of an executive file, [headline] and [details-line] come from the WHOLE file
        # (Invoke-JqitLanguageCheck passes them in as StructureFindings); the sentence rules keep the added lines.
        [switch] $DiffExecutive,
        [hashtable] $HeadlineLines = @{},
        $StructureFindings = @()
    )
    $findings = @()
    # N-morning-brief-executive-shape: a morning brief is judged whole for order, the remediation lists and the
    # checks it names (Test-JqitMorningBrief), but only its Executive Summary block is judged for prose.
    $briefFindings = @()
    if ($Register.ContainsKey('MorningBrief') -and $Register['MorningBrief']) {
        # template 0.10 part F (decision of 2026-11-14): the rules of the template ride in the brief as one-line comments ("<!-- rule 3.4: ... -->" and "<!-- fill: ... -->"); the check counts none of them as text of the brief
        $ruleCommentRx = Get-JqitMorningBriefRuleCommentPattern
        $Records = @($Records | Where-Object { [string]$_.Text -cnotmatch $ruleCommentRx })
        $briefFindings = @(Test-JqitMorningBrief -Records $Records -Register $Register)
        $Records = @(Get-JqitMorningSummaryBodyRecords -Records $Records)
    }
    $paraCount = 0
    $paraFile  = $null
    $paraStart = 0
    $inFence   = $false
    $totalWords = 0
    $firstFile  = $null
    $firstLine  = 0

    # C191 (guardi): a directly quoted client answer is exempted, and the gate says how many
    # spans it skipped rather than silently narrowing its own coverage. Four EXPLICIT marks only -
    # never a bare quote character, which would silence our own quoted headings estate-wide:
    #   (a) a Markdown blockquote block (`>` lines, contiguous)
    #   (b) a fenced code block (already exempted above for a different reason; now also counted)
    #   (c) a line carrying the `<!-- client-text -->` marker - the WHOLE line, table rows included
    #   (d) an inline `<q>...</q>` span - only the span, not the rest of the line
    $script:JqitLastQuoteSpans = 0
    $script:JqitLastQuoteLines = 0
    $inQuoteRun = $false
    $languageOkLines = Get-JqitLanguageOkCarryLines -Records $Records
    $recIdx = -1
    $acronymSeen = @{}

    foreach ($rec in $Records) {
        $recIdx++
        $raw = $rec.Text

        # A fenced code block spans LINES, and the scan sees one line at a time — so the fence has
        # to be tracked as state here. Stripping fences inside Remove-JqitNonProse only ever caught
        # a block that opened and closed on the same line, which is not how anybody writes one.
        if ($raw -match '^\s*(```|~~~)') {
            if (-not $inFence) { $script:JqitLastQuoteSpans++ }
            $inFence = -not $inFence
            $script:JqitLastQuoteLines++
            $paraCount = 0
            continue
        }
        if ($inFence) { $script:JqitLastQuoteLines++; continue }

        # C292: a standalone `<!-- language-ok -->` marker carries forward over the block that
        # follows it (Get-JqitLanguageOkCarryLines above) - an inline marker still exempts only its
        # own line, same as before.
        if ($languageOkLines.Contains($recIdx)) { continue }

        # (a) blockquote, (c) the client-text marker - both exempt the WHOLE line, and a contiguous
        # run of either counts as ONE span (mixing the two kinds still starts a new span, which is
        # the conservative, honest count rather than one that guesses two authors meant one quote).
        if ($raw -match '^\s*>' -or $raw -match 'client-text') {
            if (-not $inQuoteRun) { $script:JqitLastQuoteSpans++; $inQuoteRun = $true }
            $script:JqitLastQuoteLines++
            $paraCount = 0
            continue
        }
        $inQuoteRun = $false

        # (d) an inline <q>...</q> span exempts only itself - the rest of the line still answers to
        # every rule below, so a client quote embedded in OUR OWN sentence does not hide our words.
        $rawForProse = $raw
        $qSpans = @([regex]::Matches($raw, '<q\b[^>]*>[\s\S]*?</q>', 'IgnoreCase'))
        if ($qSpans.Count -gt 0) {
            $script:JqitLastQuoteSpans += $qSpans.Count
            $script:JqitLastQuoteLines++
            $rawForProse = [regex]::Replace($raw, '<q\b[^>]*>[\s\S]*?</q>', ' ', 'IgnoreCase')
        }

        $text = Remove-JqitNonProse -Text $rawForProse
        if (-not (Test-JqitLineIsProse -Line $text)) {
            $paraCount = 0; continue
        }

        # [headline] carries its own word cap (Test-JqitExecutiveShape), checked against the first
        # prose line only - captured here, before $firstFile is set, so the generic body sentence
        # cap below is not ALSO applied to it (a headline within its own allowance would otherwise
        # double-fail the shorter body cap).
        # in a diff scan the headline is the whole file's first prose line, which may not be an added line.
        $isHeadlineLine = ($Register.ExecutiveShape -and $(if ($DiffExecutive) {
            $HeadlineLines.ContainsKey($rec.File) -and $HeadlineLines[$rec.File] -eq $rec.Line
        } else { $null -eq $firstFile }))
        if ($null -eq $firstFile) { $firstFile = $rec.File; $firstLine = $rec.Line }
        foreach ($s in (Get-JqitSentences -Text $text)) { $totalWords += (Measure-JqitWords -Sentence $s) }

        $hits = @()
        foreach ($entry in $Acronyms) {
            $key = $rec.File + "`n" + $entry.Short
            if ($acronymSeen.ContainsKey($key)) { continue }
            $shortPattern = '(?<![\p{L}\p{N}_])' + [regex]::Escape($entry.Short) + '(?![\p{L}\p{N}_])'
            $shortMatch = [regex]::Match($text, $shortPattern)
            if (-not $shortMatch.Success) { continue }
            $acronymSeen[$key] = $true
            $prefix = $text.Substring(0, $shortMatch.Index)
            $expanded = [regex]::Escape($entry.Term) + '\s*\(\s*$'
            if ($prefix -notmatch $expanded -or $text.Substring($shortMatch.Index + $shortMatch.Length) -notmatch '^\s*\)') {
                $hits += @{ Rule = 'acronym-first-use'; Severity = 'fail'; Message = ("'{0}' needs its full term '{1}' at first use" -f $entry.Short, $entry.Term) }
            }
        }
        if (-not $SkipAmericanSpelling) { $hits += Test-JqitAmericanSpelling -Line $text }
        $hits += Test-JqitBannedPhrase     -Line $text -Patterns $Register.Banned
        $hits += Test-JqitPunctuation      -Line $text -Register $Register
        $hits += Test-JqitEmoji            -Line $text -Register $Register
        if (-not $isHeadlineLine) { $hits += Test-JqitSentenceLength -Line $text -Register $Register }
        # P80 (checker-scope-covers-the-document): a leading `#` is a heading only in a Markdown
        # file - in a script/config file (.ps1, .py, .sh, .psm1, .yml, .yaml, .toml, .ini) it is a
        # comment, and scoring it against heading-case rules is a false positive by construction.
        $fileExt = [System.IO.Path]::GetExtension($rec.File).ToLowerInvariant()
        if ($fileExt -in '.md', '.markdown') {
            $hits += Test-JqitHeadingCase  -Line $text -Register $Register
        }
        $hits += Test-JqitPersonMixing     -Text $text
        if ($Register.DoubleNegation) { $hits += Test-JqitDoubleNegation -Line $text }
        if ($AvoidList -and @($AvoidList).Count -gt 0) {
            $hits += Test-JqitGlossaryAvoid -Line $text -AvoidList $AvoidList
        }
        if ($Evidence -and @($Evidence).Count -gt 0) {
            # the next sentence may open the next line of the same paragraph: a consecutive prose line, never a blank line, a heading, a fence or a quote
            $nextText = ''
            if ($recIdx + 1 -lt @($Records).Count) {
                $nextRec = @($Records)[$recIdx + 1]
                if ($nextRec.File -eq $rec.File -and [int]$nextRec.Line -eq ([int]$rec.Line + 1) -and [string]$nextRec.Text -notmatch '^\s*(```|~~~|>|\#{1,6}\s)' -and [string]$nextRec.Text -notmatch 'client-text') {
                    $nextProse = Remove-JqitNonProse -Text ([string]$nextRec.Text)
                    if (Test-JqitLineIsProse -Line $nextProse) { $nextText = $nextProse }
                }
            }
            $hits += Test-JqitEvidenceWords -Text $text -NextText $nextText -EvidenceList $Evidence
        }

        foreach ($h in $hits) {
            $findings += [pscustomobject]@{
                File = $rec.File; Line = $rec.Line
                Rule = $h.Rule;  Severity = $h.Severity; Message = $h.Message
                Text = $text.Trim()
            }
        }

        # Paragraph length, counted across consecutive prose lines. Only a part that ENDS in terminal
        # punctuation counts as a sentence here (L7): a hard-wrapped paragraph in HTML or Markdown
        # source puts one sentence across several physical lines, and each unterminated fragment
        # used to count as a sentence of its own, so a three-sentence <p> wrapped over three lines
        # reported as six. Sentence-length stays per line - a fragment can only be UNDER-counted there.
        if ($text.Trim() -match '^\#{1,6}\s') { $paraCount = 0; continue }
        # `executive`'s body is bullets and small tables, never a prose paragraph (C150) - a bullet
        # is its own unit, governed by [bullet-length] in Test-JqitExecutiveShape, not the paragraph
        # cap. Without this a clean multi-bullet Details: block would fail its own mandated shape.
        if ($Register.ExecutiveShape -and $text.Trim() -match '^([-*+]|\d+\.)\s+') { $paraCount = 0; continue }
        if ($paraCount -eq 0) { $paraFile = $rec.File; $paraStart = $rec.Line }
        $paraCount += @(Get-JqitSentences -Text $text | Where-Object { $_ -match '[.!?]["'')\]]*$' }).Count
        if ($paraCount -gt $Register.ParagraphCap) {
            $findings += [pscustomobject]@{
                File = $paraFile; Line = $paraStart
                Rule = 'paragraph-length'; Severity = 'fail'
                Message = ("paragraph reaches {0} sentences, cap is {1}" -f $paraCount, $Register.ParagraphCap)
                Text = $text.Trim()
            }
            $paraCount = 0
        }
        # In HTML source the paragraph boundary is the closing block tag, not a blank line (L7). Two
        # <p> elements on consecutive lines are two paragraphs, and a heading closes its own.
        if ($raw -match '</(p|h[1-6]|li|dt|dd|td|th|blockquote|figcaption|summary)>\s*$') { $paraCount = 0 }
    }

    if ($Register.ExecutiveShape) {
        # in a diff scan the structure rules come from StructureFindings (the whole file), never from the added lines.
        if ($DiffExecutive) { $findings += $StructureFindings }
        $shape = @(Test-JqitExecutiveShape -Records $Records -Register $Register)
        if ($DiffExecutive) { $shape = @($shape | Where-Object { $_.Rule -notin @('headline', 'details-line') }) }
        $findings += $shape
    }
    $findings += $briefFindings

    # A whole-message word cap, gated only for a persona that sets one (concise) - every other
    # register leaves MessageWordCap/MessageWordTarget unset, so neither branch ever fires for them
    # (a missing hashtable key reads as $null, which is falsy here). Two thresholds, seat ruling
    # 2026-09-04: over the TARGET is a WARNING (exit 0, trim before sending), over the CAP is a
    # FAILURE - the target alone never blocks, matching how every other "target" figure in this file
    # (e.g. enterprise's own sentence target) is guidance rather than a gate.
    if ($Register.MessageWordCap -and $totalWords -gt $Register.MessageWordCap) {
        $findings += [pscustomobject]@{
            File = $firstFile; Line = $firstLine
            Rule = 'message-length'; Severity = 'fail'
            Message = ("message is {0} words, cap is {1}" -f $totalWords, $Register.MessageWordCap)
            Text = ''
        }
    } elseif ($Register.MessageWordTarget -and $totalWords -gt $Register.MessageWordTarget) {
        $findings += [pscustomobject]@{
            File = $firstFile; Line = $firstLine
            Rule = 'message-length-target'; Severity = 'warn'
            Message = ("over the concise target of {0} words ({1}) - trim before sending" -f $Register.MessageWordTarget, $totalWords)
            Text = ''
        }
    }
    return $findings
}

function Get-JqitRecordsFromFile {
    param([string] $File)
    $out = @()
    $n = 0
    foreach ($line in (Get-Content -LiteralPath $File -Encoding UTF8 -ErrorAction Stop)) {
        $n++
        $out += @{ File = $File; Line = $n; Text = $line }
    }
    return $out
}

function Get-JqitRecordsFromDiff {
    <# Added lines only, with their NEW-file line numbers, from `git diff -U0 <base>...HEAD -- <file>`. #>
    param([string] $File, [string[]] $DiffLines)
    $out = @()
    $n = 0
    foreach ($line in $DiffLines) {
        if ($line -match '^@@ -\d+(?:,\d+)? \+(\d+)') { $n = [int]$Matches[1]; continue }
        if ($line -like '+++*') { continue }
        if ($line.StartsWith('+')) {
            $out += @{ File = $File; Line = $n; Text = $line.Substring(1) }
            $n++
        }
    }
    return $out
}

# ---------------------------------------------------------------------------------------------
# Entry point
# ---------------------------------------------------------------------------------------------
function Resolve-JqitRealPath {
    # The final target of a path: every link on it (a junction or symbolic link, at any depth, a chain of several hops) followed until no
    # link is left. Returns $null when it cannot be settled (a link loop, more than 32 hops, or a path the file system will not describe, such as one
    # ending in::$DATA), and the caller fails closed. an error while following the path is the same $null, never a crash.
    param([string] $Full)
    try {
        return (Resolve-JqitRealPathCore -Full $Full)
    } catch {
        return $null
    }
}

function Resolve-JqitRealPathCore {
    param([string] $Full)
    $cur = $Full
    for ($hop = 0; $hop -lt 32; $hop++) {
        $root = [System.IO.Path]::GetPathRoot($cur)
        if (-not $root) { return $cur }
        $parts = @($cur.Substring($root.Length) -split '[\\/]+' | Where-Object { $_ -ne '' })
        $prefix = $root
        $changed = $false
        for ($i = 0; $i -lt $parts.Count; $i++) {
            $prefix = Join-Path $prefix $parts[$i]
            if (-not (Test-Path -LiteralPath $prefix)) { break }
            $item = Get-Item -LiteralPath $prefix -Force -ErrorAction SilentlyContinue
            if ($item -and ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
                $t = [string]@($item.Target)[0]
                if (-not $t) { return $null }
                if (-not [System.IO.Path]::IsPathRooted($t)) { $t = Join-Path (Split-Path -Parent $prefix) $t }
                $t = [System.IO.Path]::GetFullPath($t)
                $remaining = @($parts | Select-Object -Skip ($i + 1))
                $cur = $t
                foreach ($r in $remaining) { $cur = Join-Path $cur $r }
                $changed = $true
                break
            }
        }
        if (-not $changed) { return $cur }
    }
    return $null
}

function Test-JqitClientsSharePath {
    param([string] $Path)
    return $false
}

function Test-JqitClientPath {
    param([string[]] $Paths)
    foreach ($p in @($Paths)) {
        if (Test-JqitClientsSharePath -Path ([string]$p)) { return $true }
        $cands = New-Object System.Collections.Generic.List[string]
        $cands.Add([string]$p)
        $full = $null
        try { $full = [System.IO.Path]::GetFullPath([string]$p) } catch { $full = $null }
        # a path the file system will not make absolute cannot be judged by its real path; it fails closed as client, like a link loop
        if (-not $full) { return $true }
        if ($full) {
            $cands.Add($full)
            $real = Resolve-JqitRealPath -Full $full
            if ($null -eq $real) { return $true }
            $cands.Add($real)
        }
        foreach ($c in $cands) {
            if (Test-JqitClientsSharePath -Path $c) { return $true }
            $segs = @($c -split '[\\/]+')
            for ($i = 0; $i -lt $segs.Count; $i++) {
                # a colon past the drive letter names a stream or another form of the folder (copies::$INDEX_ALLOCATION opens as copies): the path is judged client
                if ($segs[$i].Contains(':') -and -not ($i -eq 0 -and $segs[$i] -match '^[A-Za-z]:$')) { return $true }
                if ($segs[$i] -ieq 'copies') { return $true }
                if ($segs[$i] -ieq 'lens' -and $i -gt 0 -and $segs[$i - 1] -like 'run-*') { return $true }
            }
        }
    }
    return $false
}

# ---------------------------------------------------------------------------------------------
# The star prompt. After an INTERACTIVE check that finished with exit 0, the prompt shows
# Open GitHub and a close control, inline under the result lines, every time. It is printed
# AFTER the result lines, never inside them, so the checker's own output stays byte for byte the
# same. It never runs in CI, never in a non-interactive run, makes no network call and stores
# nothing. The link comes from the link map, never typed here. Until the map has the entry,
# Get-JqitStarPromptLink returns nothing and the prompt stays off.
# ---------------------------------------------------------------------------------------------
function Get-JqitStarPromptText {
    # The owner's words, word for word. No "we", "us" or "our".
    return @{
        Title = 'Enjoying My Language Gate?'
        Body  = 'My Language Gate is open source. If it helped today, a GitHub star helps other developers find it.'
        Open  = 'Open GitHub'
        Close = 'Close'
    }
}

function Get-JqitStarPromptLink {
    # The product link is read from the jqit.com.au link map. No map entry exists for
    # My Language Gate yet, so this returns nothing and the prompt stays off.
    return ''
}

function Test-JqitStarInteractive {
    # True only for a person at a terminal: no CI variable, no redirected output or input, and a
    # user session. The defaults read the real process; a selftest passes its own values.
    param(
        [bool] $CiSet = ([bool]($env:CI -or $env:GITHUB_ACTIONS)),
        [bool] $OutputRedirected = ([Console]::IsOutputRedirected),
        [bool] $InputRedirected = ([Console]::IsInputRedirected),
        [bool] $UserInteractive = ([Environment]::UserInteractive)
    )
    if ($CiSet) { return $false }
    if ($OutputRedirected) { return $false }
    if ($InputRedirected) { return $false }
    return $UserInteractive
}

function Test-JqitStarTopLevel {
    # True only when this script is the top-level script of the process: no other script file sits
    # above it in the call stack. A caller that runs the checker in-process (a script that calls it
    # with & or a dot) is not top level, so the prompt never fires there. Frames with no script
    # file (the console itself) do not count.
    param(
        [object[]] $Frames = $null,
        [string] $Self = ''
    )
    # Read inside the body: a default value runs before this function has its own stack frame.
    if ($null -eq $Frames) { $Frames = @(Get-PSCallStack) }
    if (-not $Self) { $Self = [string]$MyInvocation.MyCommand.ScriptBlock.File }
    foreach ($f in $Frames) {
        $name = [string]$f.ScriptName
        if ($name -and $name -ne $Self) { return $false }
    }
    return $true
}

function Read-JqitStarChoice {
    # Waits a short time for one key: O opens (prints the link), any other key closes it. No key in
    # the time means no choice. Nothing is stored either way. It never blocks for long.
    param([int] $Seconds = 15)
    try {
        $end = (Get-Date).AddSeconds($Seconds)
        while ((Get-Date) -lt $end) {
            if ([Console]::KeyAvailable) {
                $key = [Console]::ReadKey($true)
                if ($key.KeyChar -eq 'o' -or $key.KeyChar -eq 'O') { return 'open' }
                return 'close'
            }
            Start-Sleep -Milliseconds 200
        }
    } catch {
        return 'none'
    }
    return 'none'
}

function Invoke-JqitStarPrompt {
    # Returns one status: skipped (not interactive), in-process (called by another script),
    # no-link (no map entry yet), shown, or error. Its text goes to the host only when it is shown.
    # It stores nothing, so there is no state file to read, write or damage.
    param(
        [string] $Link = (Get-JqitStarPromptLink),
        [bool] $Interactive = (Test-JqitStarInteractive),
        [bool] $TopLevel = (Test-JqitStarTopLevel),
        [scriptblock] $ReadChoice = { Read-JqitStarChoice }
    )
    if (-not $Interactive) { return 'skipped' }
    if (-not $TopLevel) { return 'in-process' }
    if ([string]::IsNullOrWhiteSpace($Link)) { return 'no-link' }
    # Any error here ends the prompt quietly with the status 'error', and the checker keeps its own exit code.
    try {
        $words = Get-JqitStarPromptText
        Write-Host ''
        Write-Host $words.Title
        Write-Host $words.Body
        Write-Host ('  [O] {0}      [C] {1}' -f $words.Open, $words.Close)
        $choice = & $ReadChoice
        if ($choice -eq 'open') {
            Write-Host ('Open this link in a browser: {0}' -f $Link)
        }
        return 'shown'
    } catch {
        return 'error'
    }
}

function Invoke-JqitLanguageCheck {
    param([string] $Persona, [string[]] $Path, [string] $Base, [string] $Glossary, [switch] $WarnOnly, [switch] $MorningBrief, [string] $Prep, [string] $Governance, [string] $MeasuredBones, [switch] $RequireReadout, [switch] $ListText, [string] $Layer)

    # 1. The persona is never guessed.
    $register = Get-JqitLanguageRegister -Name $Persona
    if ($null -eq $register) {
        $names = (Get-JqitLanguagePersonaNames) -join ' | '
        if ([string]::IsNullOrWhiteSpace($Persona)) {
            Write-Host "::error::check-language: no -Persona given. This never defaults - applying the wrong register is the defect it exists to prevent. Pass one of: $names"
        } else {
            Write-Host "::error::check-language: unknown persona '$Persona'. Pass one of: $names"
        }
        return 1
    }
    # the layer is judged right after the persona, before any path or file of the run is read. An unknown or path-like name, or a layer file that cannot be read, refuses the run.
    $layerResolved = Resolve-JqitLanguageLayer -Value $Layer
    if (-not $layerResolved.Ok) {
        Write-Host "::error::$($layerResolved.Reason)"
        return 1
    }
    if ($MorningBrief) {
        if ($register.Name -ne 'executive' -or $Base) {
            Write-Host "::error::check-language: -MorningBrief is the executive register's own mode and reads the whole file: pass -Persona executive, and no -Base."
            return 1
        }
        $register['MorningBrief'] = $true
        if ($Prep) {
            if (-not (Test-Path -LiteralPath $Prep -PathType Leaf)) {
                Write-Host "::error::check-language: -Prep file not found: $Prep. A check that cannot read the prep file reports green on a brief that may omit a failing check."
                return 1
            }
            $register['MorningPrep'] = (Get-Content -LiteralPath $Prep -Raw -Encoding UTF8)
            $register['MorningReadoutRequired'] = [bool]$RequireReadout
            # the day's readout beside the prep ("morning-ratecard-<date>.md" in the same folder, and no other path): its vendor table is where the Codex jobs are counted
            $readoutPath = Join-Path (Split-Path -Parent (Resolve-Path -LiteralPath $Prep).Path) (([System.IO.Path]::GetFileName($Prep)) -replace '^morning-brief-prep-', 'morning-ratecard-')
            if ([System.IO.Path]::GetFileName($readoutPath) -match '^morning-ratecard-\d{4}-\d{2}-\d{2}\.md$' -and (Test-Path -LiteralPath $readoutPath -PathType Leaf)) {
                $register['MorningReadout'] = (Get-Content -LiteralPath $readoutPath -Raw -Encoding UTF8)
            }
        }
        # The bones a generated check measures (a comma list, empty when none): the gate requires the lead's-judgement label on every other bone's Status (template rule 5).
        $register['MorningMeasuredBones'] = @(([string]$MeasuredBones -split ',') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        # The template version the brief must name: the one on governance main, read with git show at gate time (never a copy).
        if ($Governance) {
            $tpl = Read-JqitMorningBriefTemplate -Governance $Governance
            if ($tpl.Ok) { $register['MorningTemplateVersion'] = $tpl.Version; $register['MorningTemplateText'] = $tpl.Text } else { $register['MorningTemplateError'] = $tpl.Reason }
        }
    } elseif ($Prep -or $Governance) {
        Write-Host "::error::check-language: -Prep and -Governance belong to -MorningBrief: pass both."
        return 1
    }

    # 1b. the compiled rule set (JQIT_RULES_COMPILED names another file, for a test). No set: the checker runs as before, and says so.
    $compiledPath = if ($env:JQIT_RULES_COMPILED) { $env:JQIT_RULES_COMPILED } else { Join-Path $PSScriptRoot '../assets/rules-compiled.json' }
    $compiledRead = Add-JqitCompiledRules -Register $register -SetPath $compiledPath
    if ($compiledRead.Count -eq 0) { Write-Host (Get-JqitOwnLibraryLine) }

    # 2. A gate scanning nothing is a false green.
    if ($null -eq $Path -or @($Path | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }).Count -eq 0) {
        Write-Host "::error::check-language: no -Path given. A gate that scans nothing reports green, which is worse than no gate."
        return 1
    }

    $files = @()
    foreach ($p in $Path) {
        if ([string]::IsNullOrWhiteSpace($p)) { continue }
        if (Test-Path -LiteralPath $p -PathType Leaf) { $files += (Resolve-Path -LiteralPath $p).Path; continue }
        $expanded = @(Get-ChildItem -Path $p -File -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
        if (@($expanded).Count -gt 0) { $files += $expanded }
        elseif ($Base -and $register.ExecutiveShape -and -not $MorningBrief -and -not [System.Management.Automation.WildcardPattern]::ContainsWildcardCharacters($p)) {
            Write-Host "::error::check-language: cannot read whole changed file '$p'. Refusing to pass."
            return 1
        }
    }
    $files = @($files | Sort-Object -Unique)

    $listRefusal = 'check-language: client work prints counts only, so -ListText is refused for it (path withheld). Run it without -ListText for the counts.'
    if ($ListText -and (Test-JqitClientPath -Paths @($Path))) {
        Write-Host $listRefusal
        return 2
    }

    if (@($files).Count -eq 0) {
        # the path is named only behind -ListText; without it the message is withheld (a client folder keeps its own wording, as on main).
        if (-not $ListText) {
            $withheld = if (Test-JqitClientPath -Paths @($Path)) { 'client folder: path withheld' } else { 'path withheld' }
            Write-Host "check-language: no files matched ($withheld) - nothing to judge."
            return 0
        }
        Write-Host "check-language: no files matched ($($Path -join ', ')) - nothing to judge."
        return 0
    }

    # judged once, on the paths as given and on the files they expanded to (a wildcard is expanded here, after the paths were given).
    # this path test no longer chooses between text and counts (the list flag does, for every path). It still refuses -Persona eli5 below and keeps the
    # client-folder wording of the counts line, as on main.
    $clientRun = Test-JqitClientPath -Paths (@($Path) + @($files))

    # Decision of 2026-11-22 item 6: `eli5` is for chat and our own working documents, never a client
    # deliverable, so a client file is refused rather than judged. The line names no path and no file, for the same
    # reason the client counts-only output does.
    if ($register.Name -eq 'eli5' -and $clientRun) {
        Write-Host "::error::check-language: -Persona eli5 is refused on a client file (path withheld). It is the register of our own chat and working documents, never a client deliverable: a client's copy carries the repo's own register (enterprise, game or young)."
        return 1
    }
    # the expanded files are judged too (a wildcard is expanded after the paths were given)
    if ($ListText -and $clientRun) {
        Write-Host $listRefusal
        return 2
    }

    $avoid = @()
    if ($Glossary -and (Test-Path -LiteralPath $Glossary)) {
        $avoid = Get-JqitGlossaryAvoidList -Text (Get-Content -LiteralPath $Glossary -Raw -Encoding UTF8)
    }
    # the layer's words join the glossary's. They are glossary findings, and no sentence rule reads them.
    if ($layerResolved.Avoid.Count -gt 0) { $avoid = @($avoid) + @($layerResolved.Avoid) }

    $records = @()
    # an executive file in diff mode is judged for its structure (headline, Details line) on the WHOLE file, read here;
    # its added lines are judged for sentences only.
    $structureFindings = @()
    $headlineLines = @{}
    $diffExecutive = [bool]($Base -and $register.ExecutiveShape -and -not $MorningBrief)
    foreach ($f in $files) {
        if ($Base) {
            $rel = Resolve-Path -LiteralPath $f -Relative
            $diff = @(& git diff -U0 "$Base...HEAD" -- $rel 2>$null)
            if ($LASTEXITCODE -ne 0) {
                Write-Host "::error::check-language: git diff failed against base '$Base'. Refusing to pass on an unreadable diff."
                return 1
            }
            if ($diffExecutive) {
                try { $whole = @(Get-JqitRecordsFromFile -File $f) }
                catch {
                    Write-Host "::error::check-language: cannot read whole changed file '$rel'. Refusing to pass."
                    return 1
                }
                foreach ($rec in $whole) { $rec.File = $rel }
            } else {
                $whole = @(Get-JqitRecordsFromFile -File $f)
            }
            # the document's own first prose line, read from the whole file, rides on each added record, so the
            # headline and Details rules judge a diff scan only when its added lines include that line (Test-JqitExecutiveShape).
            $docFirstLine = Get-JqitFirstProseLine -Records $whole
            foreach ($added in @(Get-JqitRecordsFromDiff -File $rel -DiffLines $diff)) {
                $added['DocFirstProseLine'] = $docFirstLine
                $records += $added
            }
            if ($diffExecutive -and $diff.Count -gt 0) {
                # the structure rules judge the whole file; a file with no prose at all cannot pass as an executive file.
                $shape = @()
                if ($whole.Count -gt 0) { $shape = @(Test-JqitExecutiveShape -Records $whole -Register $register) }
                $structureFindings += @($shape | Where-Object { $_.Rule -in @('headline', 'details-line') })
                if ($null -ne $docFirstLine) { $headlineLines[$rel] = $docFirstLine }
                else {
                    $structureFindings += [pscustomobject]@{ File = $rel; Line = 1; Rule = 'headline'; Severity = 'fail'; Message = 'the first line must be bold (**...**), one sentence - this is the executive summary'; Text = '' }
                    $structureFindings += [pscustomobject]@{ File = $rel; Line = 1; Rule = 'details-line'; Severity = 'fail'; Message = "no line reading exactly 'Details:' within two lines after the headline"; Text = '' }
                }
            }
        } else {
            $records += Get-JqitRecordsFromFile -File $f
        }
    }

    if (@($records).Count -eq 0 -and @($structureFindings).Count -eq 0) {
        Write-Host "check-language [$($register.Name)]: no added prose in $($files.Count) file(s) - nothing to judge."
        return 0
    }

    # ------------------------------------------------------------------------------------------
    # The en-AU rule, dictionary first (C128). The records are rebuilt into one temp file per source
    # file, each line at its ORIGINAL line number and every gap left blank, so the engine's findings
    # come back with line numbers that already point at the real file - no offset table to get wrong,
    # and the diff mode and the working-tree mode need no separate handling.
    # ------------------------------------------------------------------------------------------
    $spell = @{ Ran = $false; Reason = 'not attempted'; Findings = @() }
    $tempDir = $null
    try {
        $byFile = @{}
        foreach ($rec in $records) {
            if (-not $byFile.ContainsKey($rec.File)) { $byFile[$rec.File] = @{} }
            $byFile[$rec.File][[int]$rec.Line] = $rec.Text
        }
        $tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("jqit-spell-" + [guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $tempDir -Force
        $tempToReal = @{}
        $tempFiles = @()
        $i = 0
        foreach ($orig in $byFile.Keys) {
            $lines = $byFile[$orig]
            $max = 0
            foreach ($k in $lines.Keys) { if ($k -gt $max) { $max = $k } }
            $buf = New-Object 'string[]' $max
            for ($n = 0; $n -lt $max; $n++) { $buf[$n] = '' }
            foreach ($k in $lines.Keys) { $buf[$k - 1] = [string]$lines[$k] }
            # The extension decides how the engine reads it, so a .md source stays Markdown.
            $ext = [System.IO.Path]::GetExtension($orig)
            if ([string]::IsNullOrWhiteSpace($ext)) { $ext = '.txt' }
            $tmp = Join-Path $tempDir ("f{0}{1}" -f $i, $ext)
            $i++
            # UTF-8 without a BOM: a BOM becomes a stray character on the first word of line 1.
            [System.IO.File]::WriteAllText($tmp, ($buf -join "`n"), (New-Object System.Text.UTF8Encoding $false))
            $tempToReal[$tmp] = $orig
            $tempFiles += $tmp
        }
        if ($tempFiles.Count -gt 0) {
            $spell = Invoke-JqitSpellCheck -Files $tempFiles
            foreach ($f in $spell.Findings) {
                $resolved = $f.File
                foreach ($t in $tempToReal.Keys) {
                    if ($f.File -eq $t -or $f.File -like ("*" + [System.IO.Path]::GetFileName($t))) {
                        $resolved = $tempToReal[$t]; break
                    }
                }
                $f.File = $resolved
            }
        }
    } finally {
        if ($tempDir -and (Test-Path -LiteralPath $tempDir)) {
            Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    if (-not $spell.Ran) {
        # C226 (qa10, 2026-09-07 21:4x/22:4x): a bare exit code reads as "nothing found" to a reader
        # in a hurry, and roughly two thirds of US/AU pairs are caught only by this dictionary half -
        # so the fallback line says DICTIONARY NOT RUN, never lets the regex-only result pass as clean.
        if ($clientRun) { Write-Host "  warn  [en-AU] DICTIONARY NOT RUN - regex fallback only (reason withheld for a client folder)" }
        elseif (-not $ListText) { Write-Host "  warn  [en-AU] DICTIONARY NOT RUN - regex fallback only (reason withheld; -ListText prints it)" }
        else { Write-Host ("  warn  [en-AU] DICTIONARY NOT RUN - regex fallback only ({0})" -f $spell.Reason) }
    }

    $acronyms = if ($layerResolved.Name -eq 'security') { @($layerResolved.Acronyms) } else { @() }
    $evidence = if ($layerResolved.Name -eq 'security') { @($layerResolved.Evidence) } else { @() }
    $findings = @()
    if (@($records).Count -gt 0) {
        $findings += @(Invoke-JqitLanguageScan -Records $records -Register $register -AvoidList $avoid -Acronyms $acronyms -Evidence $evidence `
                        -SkipAmericanSpelling:$spell.Ran -DiffExecutive:$diffExecutive -HeadlineLines $headlineLines -StructureFindings $structureFindings)
    } else {
        # no added prose, but the whole file's structure is still judged (a deletion or a link-only change).
        $findings += $structureFindings
        $script:JqitLastQuoteSpans = 0
        $script:JqitLastQuoteLines = 0
    }
    if ($spell.Ran) {
        foreach ($f in $spell.Findings) {
            $findings += [pscustomobject]@{
                File = $f.File; Line = $f.Line
                Rule = $f.Rule; Severity = $f.Severity; Message = $f.Message
                Text = ''
            }
        }
    }
    $fails = @($findings | Where-Object { $_.Severity -eq 'fail' })
    $warns = @($findings | Where-Object { $_.Severity -eq 'warn' })
    $infos = @($findings | Where-Object { $_.Severity -eq 'info' })

    # the text a finding flags is printed only behind -ListText. The console gets counts and rule ids only, for every path, because a
    # worker (a model session) reads the console and a client's copy can sit anywhere a path pattern does not know; a person (or a caller
    # that reads the lines, such as the language gate) passes -ListText when a finding has to be read.
    if (-not $ListText) {
        $byRule = @{}
        foreach ($f in $findings) {
            $id = [string]$f.Rule
            if ($id -notmatch '^[a-z][a-z0-9-]{1,47}$') { $id = 'other' }
            $byRule[$id] = 1 + $(if ($byRule.ContainsKey($id)) { $byRule[$id] } else { 0 })
        }
        $countsLabel = if ($clientRun) { 'client folder, counts only' } else { 'counts only; -ListText prints the findings' }
        Write-Host ("check-language [{0}] ({1}): {2} finding(s), {3} warning(s) in {4} file(s)" -f $register.Name, $countsLabel, $fails.Count, $warns.Count, $files.Count)
        foreach ($k in @($byRule.Keys | Sort-Object)) { Write-Host ("  rule {0} {1}" -f $k, $byRule[$k]) }
        if ($fails.Count -gt 0 -and -not $WarnOnly) { return 1 }
        return 0
    }

    # C191: said even when it is zero - a gate that skips something and stays silent invites the
    # next reader to wonder whether it ran at all.
    Write-Host ("check-language [{0}]: skipped {1} client-quoted spans ({2} lines)" -f $register.Name, $script:JqitLastQuoteSpans, $script:JqitLastQuoteLines)

    # C405c: heading-assertion is 'info' - never a warn or a fail, but printed so an action title that
    # correctly stayed silent on heading-case is a visible pass, not a silent one.
    foreach ($i in $infos) {
        Write-Host ("  info  {0}:{1}  [{2}]  {3}" -f $i.File, $i.Line, $i.Rule, $i.Message)
    }
    foreach ($w in $warns) {
        Write-Host ("  warn  {0}:{1}  [{2}]  {3}" -f $w.File, $w.Line, $w.Rule, $w.Message)
    }
    foreach ($f in $fails) {
        Write-Host ("  FAIL  {0}:{1}  [{2}]  {3}" -f $f.File, $f.Line, $f.Rule, $f.Message)
        Write-Host ("::error file={0},line={1}::[{2}] {3} - run /jqit:language -{4} on this text, or mark a deliberate use with 'language-ok' on the line" -f $f.File, $f.Line, $f.Rule, $f.Message, $register.Name)
    }

    if ($fails.Count -gt 0) {
        if ($WarnOnly) {
            Write-Host "check-language [$($register.Name)]: $($fails.Count) finding(s), $($warns.Count) warning(s) - reported only (-WarnOnly)."
            return 0
        }
        Write-Host "x check-language [$($register.Name)]: $($fails.Count) finding(s) in $($files.Count) file(s)."
        return 1
    }

    Write-Host "OK check-language [$($register.Name)]: $($files.Count) file(s), $($warns.Count) warning(s), no failures."
    return 0
}

if (-not $AsLibrary -and $MyInvocation.InvocationName -ne '.' -and $Prompt) {
    # -Prompt prints one public register's prompt through make-prompt.ps1 and checks no file. No checker rule changes.
    if ($Path -or $Base -or $Glossary -or $MorningBrief -or $Prep -or $Governance) {
        Write-Host '::error::check-language: -Prompt prints a prompt and checks no file. Pass -Persona (and -Layer) with it, and no -Path or other checking option.'
        exit 1
    }
    & (Join-Path $PSScriptRoot 'make-prompt.ps1') -Persona $Persona -Layer $Layer
    exit $LASTEXITCODE
}
if (-not $AsLibrary -and $MyInvocation.InvocationName -ne '.') {
    $checkExit = Invoke-JqitLanguageCheck -Persona $Persona -Path $Path -Base $Base -Glossary $Glossary -WarnOnly:$WarnOnly -MorningBrief:$MorningBrief -Prep $Prep -Governance $Governance -MeasuredBones $MeasuredBones -RequireReadout:$RequireReadout -ListText:$ListText -Layer $Layer
    # The star line comes after the result lines, and only after a check that finished with exit 0.
    if ($checkExit -eq 0) {
        try { $null = Invoke-JqitStarPrompt } catch { $null = $_ }
    }
    exit $checkExit
}
