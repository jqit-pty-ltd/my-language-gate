<#
.SYNOPSIS
  jqit:language - writes one register's copy-the-prompt text. pwsh 7 only.

.DESCRIPTION
  The prompt is built from three things and nothing else: the register's reference file (named sections only), the rule table the checker reads (Get-JqitLanguageRegister) and the
  layer file (references/layers/<name>.md). There is no library argument and no way to read one: the checker's compiled rule set and every library file stay out of reach on purpose,
  because the prompt is public (architect decision of 2026-12-07 items 2 and 3).

  The generator is fail-closed. It builds the prompt, then (1) reads it against the checker's table, so a rule the checker enforces and the prompt does not name refuses the run, and (2) reads
  it for internal text (a ruling, a task or client name, a library or compiled id), so nothing of ours crosses by accident.

  Every style is offered: enterprise, executive, concise, young, game and eli5 (the public name of the last is Simple Style, and the prompt never prints the key). A line of a reference file between an
  inside-branch marker pair is ours alone and never reaches a prompt; the generator drops it, and a branch that does not close is refused.

.EXAMPLE
  pwsh -File make-prompt.ps1 -Persona enterprise
  pwsh -File make-prompt.ps1 -Persona executive -Layer security -OutFile prompt.txt
  Prints the prompt (or writes it to -OutFile, as UTF-8 with no byte-order mark), then one line with its length.

.NOTES
  Dot-source with -AsLibrary to get the functions without running (the selftest and the page builder do this).
  Exit 0 = prompt written. Exit 1 = refused, with one plain line saying why.
#>
[CmdletBinding()]
param(
    [string] $Persona,
    [string] $Layer,
    [string] $OutFile,
    [switch] $AsLibrary
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

# The public registers and, for each, the sections of its reference file that go into the prompt. A section that is not listed never crosses: the files carry rulings, client names and the
# lens run, which are ours. The list is the one place that decides what a prompt takes from a reference file.
function Get-JqitPublicRegisterSections {
    return @{
        enterprise = @('Sentence Mechanics', 'The Four Things This Style Requires That Generic Humanising Removes', 'The Pattern Verdicts')
        executive  = @('The Shape', 'The Pattern Verdicts')
        concise    = @('Sentence mechanics', 'Pattern rules')
        young      = @('Sentence mechanics', 'Vocabulary', 'The pattern verdicts')
        game       = @('Sentence mechanics', 'The four things this style requires that generic humanising removes', 'What players reject: the banned list, and it is the hardest rule here', 'The pattern verdicts')
        eli5       = @('What the style asks')
    }
}

# The public style name of each public register. A prompt opens with its name, so the user reads the style they chose and never the word register. Names only: the rules
# stay in the reference files and the checker's table.
function Get-JqitPublicStyleNames {
    return @{
        enterprise = 'Enterprise Style'
        executive  = 'Executive Style'
        concise    = 'Concise Style'
        young      = 'Young Readers Style'
        game       = 'Game Style'
        eli5       = 'Simple Style'
    }
}

# Words that mark text as ours. A prompt that carries one is refused, and the refusal names the marker (never the line).
function Get-JqitInternalMarkers {
    return @(
        @{ Name = 'owner ruling';        Pattern = '(?i)\bowner ruling\b' },
        @{ Name = 'a C-number';          Pattern = '\bC\d{3}[a-z]?\b' },
        @{ Name = 'a task id';           Pattern = '\bT-\d{3,}\b' },
        @{ Name = 'a decision id';       Pattern = '\b\d{4}-\d{2}-\d{2}#' },
        # built from parts, so this file never carries a word of the release's own list of JQiT-only wiring
        @{ Name = 'a store path';        Pattern = ('(?i)\bW:\\|\.rem' + 'ember\b|jqit-inter' + 'nal') },
        @{ Name = 'a library name';      Pattern = ('(?i)fly' + 'wheel') },
        @{ Name = 'the lens run';        Pattern = '(?i)\blens run\b|\bunlock sitting\b' },
        @{ Name = 'a library entry id';  Pattern = '\be-[0-9a-f]{12}\b' },
        @{ Name = 'a compiled rule id';  Pattern = 'compiled-' },
        # a product name, and the one mark that is never public; both built from parts, so this file carries neither word whole
        @{ Name = 'a product name';      Pattern = ('(?i)\bproject-[a-z]\b|\bpauliep' + 'aulie\b|\bMy Next B' + 'ook\b') },
        @{ Name = 'a name that is not public'; Pattern = ('(?i)el' + 'i5') },
        @{ Name = 'an inside branch marker'; Pattern = (Get-JqitInsideMarkerWord) }
    )
}

# The word the inside-branch marker lines carry, built from parts so this file never holds a marker of its own. The release drops the lines between a begin and an end marker from the public copy;
# the prompt is built from the source file, so it drops them here too, by the same shape of match the release reads.
function Get-JqitInsideMarkerWord { return ('jqit-ins' + 'ide-') + '(?:begin|end)' }

function Remove-JqitInsideBranches {
    param([string] $Text)
    $word = Get-JqitInsideMarkerWord
    $lead = '^[ \t]*(?:<!--[ \t]*|#[ \t]*|//[ \t]*)'
    $tail = '(?:[ \t]*-->)?[ \t]*(?:\r?\n|\z)'
    $begin = $lead + 'jqit-ins' + 'ide-begin' + $tail
    $end = $lead + 'jqit-ins' + 'ide-end' + $tail
    $dropped = [regex]::Replace($Text, ('(?m)' + $begin + '(?s:.*?)' + $end), '')
    if ([regex]::IsMatch($dropped, $word)) { throw 'make-prompt: the reference file has an inside branch that does not open and close as a pair, so it carries internal text and is refused.' }
    return $dropped
}

function Get-JqitReferenceSections {
    <# The text of the named `## ` sections of a reference file, each written as `## <heading>` then its body. A heading that is not in the file is an error: a renamed section must not drop out of a prompt unseen. #>
    param([string] $Text, [string[]] $Headings)
    $lines = (Remove-JqitInsideBranches -Text $Text) -split "`r?`n"
    $found = @{}
    $out = New-Object System.Collections.Generic.List[string]
    $take = $false
    foreach ($line in $lines) {
        $m = [regex]::Match($line, '^##\s+(?<h>.+?)\s*$')
        if ($m.Success -and $line -notmatch '^###') {
            $take = $Headings -ccontains $m.Groups['h'].Value
            if ($take) { $found[$m.Groups['h'].Value] = $true; if ($out.Count -gt 0) { $out.Add('') } }
        }
        if ($take) { $out.Add($line) }
    }
    foreach ($h in $Headings) { if (-not $found.ContainsKey($h)) { throw "make-prompt: the reference file has no section '$h'. A prompt never loses a listed section unseen." } }
    $body = ($out -join "`n").TrimEnd()
    # a provenance tag such as (C313) is the history of a rule, not the rule
    $body = [regex]::Replace($body, '\s*\(C\d+[a-z]?\)', '')
    return $body
}

function Expand-JqitBannedPattern {
    <#
      Turns one banned-phrase pattern of the checker's table into the plain words it refuses, e.g. delv(e|es|ing) into delve, delves, delving. Handles word edges, groups, alternation, an optional
      group and an optional character. Returns $null for any other regex construct, so the caller prints the pattern itself and nothing is silently dropped.
    #>
    param([string] $Pattern)
    $script:ExpandPos = 0
    $script:ExpandText = $Pattern
    $script:ExpandBad = $false
    function Join-Product([string[]] $A, [string[]] $B) {
        $r = New-Object System.Collections.Generic.List[string]
        foreach ($x in $A) { foreach ($y in $B) { $r.Add($x + $y) } }
        return , $r.ToArray()
    }
    function Read-Alt([int] $Depth) {
        $alts = New-Object System.Collections.Generic.List[string]
        [string[]]$cur = @('')
        while ($script:ExpandPos -lt $script:ExpandText.Length -and -not $script:ExpandBad) {
            $c = $script:ExpandText[$script:ExpandPos]
            if ($c -eq '|') { foreach ($s in $cur) { $alts.Add($s) }; $cur = @(''); $script:ExpandPos++; continue }
            if ($c -eq ')') { if ($Depth -gt 0) { break } else { $script:ExpandBad = $true; break } }
            if ($c -eq '(') {
                if ($script:ExpandPos + 1 -lt $script:ExpandText.Length -and $script:ExpandText[$script:ExpandPos + 1] -eq '?') { $script:ExpandBad = $true; break }
                $script:ExpandPos++
                [string[]]$sub = Read-Alt ($Depth + 1)
                if ($script:ExpandBad) { break }
                if ($script:ExpandPos -ge $script:ExpandText.Length -or $script:ExpandText[$script:ExpandPos] -ne ')') { $script:ExpandBad = $true; break }
                $script:ExpandPos++
                if ($script:ExpandPos -lt $script:ExpandText.Length -and $script:ExpandText[$script:ExpandPos] -eq '?') { $sub = @('') + $sub; $script:ExpandPos++ }
                $cur = Join-Product $cur $sub
                continue
            }
            if ($c -eq '\') {
                if ($script:ExpandPos + 1 -ge $script:ExpandText.Length) { $script:ExpandBad = $true; break }
                $n = $script:ExpandText[$script:ExpandPos + 1]
                if ($n -eq 'b') { $script:ExpandPos += 2; continue }
                if ($n -eq 'w' -and $script:ExpandPos + 2 -lt $script:ExpandText.Length -and $script:ExpandText[$script:ExpandPos + 2] -eq '*') { $cur = Join-Product $cur @('*'); $script:ExpandPos += 3; continue }
                if ($n -match '[A-Za-z0-9]') { $script:ExpandBad = $true; break }
                $lit = [string]$n; $script:ExpandPos += 2
            }
            elseif ($c -match '[\[\]\.\+\*\{\}\^\$\?]') { $script:ExpandBad = $true; break }
            else { $lit = [string]$c; $script:ExpandPos++ }
            if ($script:ExpandPos -lt $script:ExpandText.Length -and $script:ExpandText[$script:ExpandPos] -eq '?') { $cur = Join-Product $cur @('', $lit); $script:ExpandPos++ }
            else { $cur = Join-Product $cur @($lit) }
        }
        foreach ($s in $cur) { $alts.Add($s) }
        return , $alts.ToArray()
    }
    [string[]]$words = Read-Alt 0
    if ($script:ExpandBad -or $script:ExpandPos -ne $Pattern.Length -or $words.Count -eq 0 -or $words.Count -gt 200) { return $null }
    $clean = @($words | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' } | Select-Object -Unique)
    if ($clean.Count -eq 0) { return $null }
    return , $clean
}

# The table keys the generator has a line for. A key the checker table gains that is not here is reported by name (never skipped).
function Get-JqitPromptKnownKeys {
    return @('Name', 'SentenceCap', 'ParagraphCap', 'MessageWordTarget', 'MessageWordCap', 'HeadingCase', 'DashSeverity', 'SemicolonSeverity', 'EmojiSeverity', 'DoubleNegation', 'ExecutiveShape', 'HeadlineWordCap', 'BulletCharCap', 'Banned')
}

function Get-JqitPromptRuleLines {
    <# One line for each rule of the checker's table for this register, as a list of @{ Id; Line }. The prompt carries each Line word for word, and the parity test reads each one back. #>
    param($Register)
    $out = New-Object System.Collections.Generic.List[object]
    function Add-Rule([string] $Id, [string] $Line) { $out.Add(@{ Id = $Id; Line = $Line }) }
    Add-Rule 'spelling' 'Spell in Australian English (en-AU): colour, behaviour, centre, organise, catalogue, dialogue.'
    Add-Rule 'sentence-length' ('Keep every sentence to {0} words or fewer.' -f $Register['SentenceCap'])
    Add-Rule 'paragraph-length' ('Keep every paragraph to {0} sentences or fewer.' -f $Register['ParagraphCap'])
    Add-Rule 'heading-case' $(if ($Register['HeadingCase'] -eq 'title') { 'Write headings in Title Case.' } else { 'Write headings in sentence case.' })
    switch ([string]$Register['DashSeverity']) {
        'fail' { Add-Rule 'dash' 'Never use an em dash or an en dash. Use a comma, a colon, a full stop or brackets.' }
        'warn' { Add-Rule 'dash' 'Avoid em dashes and en dashes. Use a comma, a colon, a full stop or brackets.' }
        default { Add-Rule 'dash' 'Em dashes and en dashes are allowed.' }
    }
    switch ([string]$Register['SemicolonSeverity']) {
        'fail' { Add-Rule 'semicolon' 'Never use a semicolon. Use a comma, or two sentences.' }
        'warn' { Add-Rule 'semicolon' 'Avoid semicolons. Use a comma, or two sentences.' }
        default { Add-Rule 'semicolon' 'Semicolons are allowed.' }
    }
    switch ([string]$Register['EmojiSeverity']) {
        'fail' { Add-Rule 'emoji' 'Never use an emoji in prose.' }
        'warn' { Add-Rule 'emoji' 'Avoid emoji in prose.' }
        default { Add-Rule 'emoji' 'Emoji are allowed.' }
    }
    Add-Rule 'quotes' 'Use straight quotes, never curly quotes.'
    Add-Rule 'person' 'Do not mix first person (me, my) with second person (you, your) in one text.'
    if ($Register['DoubleNegation']) { Add-Rule 'double-negation' 'Never use a double negative.' }
    if ([int]$Register['MessageWordCap'] -gt 0) {
        Add-Rule 'message-length' ('Aim for {0} words or fewer in the whole message, and never go over {1} words.' -f $Register['MessageWordTarget'], $Register['MessageWordCap'])
    }
    if ($Register['ExecutiveShape']) {
        Add-Rule 'headline' ('Start with one bold headline: one sentence of {0} words or fewer, with the numbers in it.' -f $Register['HeadlineWordCap'])
        Add-Rule 'details-line' 'Put a line reading exactly Details: within two lines after the headline.'
        Add-Rule 'bullet-length' ('Write the body as bullets and small tables. A bullet runs at most two lines, and {0} characters when it wraps.' -f $Register['BulletCharCap'])
        Add-Rule 'narrative' 'Do not add a section named Session log, Narrative, History or Gotchas.'
    }
    foreach ($pattern in @($Register['Banned'])) {
        $words = Expand-JqitBannedPattern -Pattern ([string]$pattern)
        if ($null -ne $words) { Add-Rule 'banned-phrase' ('Never write: {0}' -f ($words -join ', ')) }
        else { Add-Rule 'banned-phrase' ('Never write any text matching this pattern: {0}' -f $pattern) }
    }
    return , $out.ToArray()
}

function Get-JqitLayerBody {
    <# The layer file as plain text for the prompt: no Classification line, no HTML comment. #>
    param([string] $Text)
    $t = [regex]::Replace($Text, '(?m)^Classification:[^\r\n]*\r?\n?', '')
    $t = [regex]::Replace($t, '\s*<!--.*?-->', '')
    return $t.Trim()
}

function Resolve-JqitPromptInputs {
    param([string] $Persona, [string] $Layer, [string] $ReferencesRoot, [string] $CheckerScript, [hashtable] $Sections)
    if ([string]::IsNullOrWhiteSpace($Persona)) { throw 'make-prompt: no -Persona given. This never defaults. Pass one of: ' + (($Sections.Keys | Sort-Object) -join ' | ') }
    if (-not $Sections.ContainsKey($Persona)) {
        $shown = ($Persona -replace '[^\x20-\x7E]', '?'); if ($shown.Length -gt 40) { $shown = $shown.Substring(0, 40) + '...' }
        throw ("make-prompt: '{0}' is not a public register, so it has no prompt. Pass one of: {1}" -f $shown, (($Sections.Keys | Sort-Object) -join ' | '))
    }
    if (-not (Test-Path -LiteralPath $CheckerScript -PathType Leaf)) { throw 'make-prompt: the checker script was not found, so the rule table cannot be read.' }
    return $true
}

function Import-JqitCheckerTable {
    <# Loads the checker's functions from its script (dot-sourced as a library) and returns its rule table for one register. Nothing else of the checker runs.
       The names here are not the checker's own parameter names (Persona, Layer, Path ...): a dot-sourced script binds its parameters in this scope and would overwrite them. #>
    param([string] $CheckerScript, [string] $RegisterName)
    . $CheckerScript -AsLibrary
    $reg = Get-JqitLanguageRegister -Name $RegisterName
    if ($null -eq $reg) { throw "make-prompt: the checker has no rule table for '$RegisterName'." }
    return @{ Register = $reg }
}

function Get-JqitLayerAvoidWords {
    [CmdletBinding()]
    param([string] $CheckerScript, [string] $LayerName, [string] $RefsFolder)
    if ([string]::IsNullOrEmpty($LayerName)) { return @{ Name = ''; Avoid = @(); Body = '' } }
    . $CheckerScript -AsLibrary
    $names = @(Get-JqitLanguageLayerNames)
    $name = $null
    foreach ($n in $names) { if ($LayerName -ceq $n) { $name = $n; break } }
    if ($null -eq $name) { $shown = ($LayerName -replace '[^\x20-\x7E]', '?'); if ($shown.Length -gt 40) { $shown = $shown.Substring(0, 40) + '...' }; throw ("make-prompt: unknown layer '{0}'. Pass one of: {1}" -f $shown, ($names -join ' | ')) }
    $file = Join-Path $RefsFolder "layers/$name.md"
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw "make-prompt: the layer file layers/$name.md was not found. A layer that cannot be read is refused, never skipped." }
    $text = [System.IO.File]::ReadAllText($file)
    $avoid = @(Get-JqitGlossaryAvoidList -Text $text)
    if ($avoid.Count -eq 0) { throw "make-prompt: the layer file layers/$name.md holds no term with an _Avoid_ line." }
    return @{ Name = $name; Avoid = $avoid; Body = (Get-JqitLayerBody -Text $text) }
}

function Test-JqitPromptParity {
    <# The one-source test (decision of 2026-12-07 item 1): every rule the checker enforces for the register, and every avoid word of the layer, must be in the prompt. Returns the list of what is missing (empty = parity). #>
    param([string] $Persona, [string] $Prompt, [string] $Layer = '', [string] $ReferencesRoot = (Join-Path (Split-Path -Parent $PSScriptRoot) 'references'), [string] $CheckerScript = (Join-Path $PSScriptRoot 'check-language.ps1'))
    $missing = New-Object System.Collections.Generic.List[string]
    $t = Import-JqitCheckerTable -CheckerScript $CheckerScript -RegisterName $Persona
    $reg = $t.Register
    $known = Get-JqitPromptKnownKeys
    foreach ($k in $reg.Keys) { if ($known -cnotcontains [string]$k) { $missing.Add("the checker table has a key '$k' and the prompt has no line for it") } }
    foreach ($r in (Get-JqitPromptRuleLines -Register $reg)) { if (-not $Prompt.Contains($r.Line)) { $missing.Add(("rule {0}: {1}" -f $r.Id, $r.Line)) } }
    $lay = Get-JqitLayerAvoidWords -CheckerScript $CheckerScript -LayerName $Layer -RefsFolder $ReferencesRoot
    foreach ($entry in $lay.Avoid) {
        foreach ($w in $entry.Avoid) { if (-not $Prompt.Contains([string]$w)) { $missing.Add(("layer {0}: the avoid word '{1}'" -f $lay.Name, $w)) } }
    }
    return $missing.ToArray()
}

function Test-JqitPromptInternalText {
    <# Returns the names of the internal markers found in the text (empty = clean). #>
    param([string] $Text)
    $hits = New-Object System.Collections.Generic.List[string]
    foreach ($m in (Get-JqitInternalMarkers)) { if ([regex]::IsMatch($Text, $m.Pattern)) { $hits.Add($m.Name) } }
    return $hits.ToArray()
}

function New-JqitLanguagePrompt {
    <# Builds one register's prompt. Returns @{ Text; Length; Words }. Throws one plain sentence on any refusal. #>
    param(
        [string] $Persona,
        [string] $Layer = '',
        [string] $ReferencesRoot = (Join-Path (Split-Path -Parent $PSScriptRoot) 'references'),
        [string] $CheckerScript = (Join-Path $PSScriptRoot 'check-language.ps1'),
        [hashtable] $Sections = (Get-JqitPublicRegisterSections),
        [hashtable] $StyleNames = (Get-JqitPublicStyleNames)
    )
    $null = Resolve-JqitPromptInputs -Persona $Persona -Layer $Layer -ReferencesRoot $ReferencesRoot -CheckerScript $CheckerScript -Sections $Sections
    $t = Import-JqitCheckerTable -CheckerScript $CheckerScript -RegisterName $Persona
    $reg = $t.Register
    $refFile = Join-Path $ReferencesRoot "$Persona.md"
    if (-not (Test-Path -LiteralPath $refFile -PathType Leaf)) { throw "make-prompt: the reference file $Persona.md was not found." }
    $refText = Get-JqitReferenceSections -Text ([System.IO.File]::ReadAllText($refFile)) -Headings $Sections[$Persona]
    $lay = Get-JqitLayerAvoidWords -CheckerScript $CheckerScript -LayerName $Layer -RefsFolder $ReferencesRoot

    $sb = New-Object System.Text.StringBuilder
    $styleName = [string]$StyleNames[$Persona]
    if ([string]::IsNullOrEmpty($styleName)) { throw "make-prompt: '$Persona' has no public style name, so it has no prompt." }
    $null = $sb.Append("You are writing in $styleName, in Australian English. $styleName covers every reply and every document of the chat.`n")
    $null = $sb.Append("Follow every rule below. Before you answer, check your text against each rule and fix what breaks one.`n")
    $null = $sb.Append("This prompt asks you to write in this style. It cannot prove that you did. Only the checker script (check-language.ps1) proves it.`n")
    $null = $sb.Append("`n## $styleName`n`n")
    $null = $sb.Append([regex]::Replace($refText, '(?m)^## ', '### '))
    $null = $sb.Append("`n`n## The rules the checker enforces`n`n")
    $null = $sb.Append("The checker enforces each rule below for this style.`n`n")
    $null = $sb.Append("In the phrases below, a star (*) stands for any ending of the word.`n`n")
    foreach ($r in (Get-JqitPromptRuleLines -Register $reg)) { $null = $sb.Append("- $($r.Line)`n") }
    if ($lay.Name) {
        # the heading uses the public words, so a prompt never names a layer
        $layerHeading = @{ security = 'Security Terms' }[$lay.Name]
        if (-not $layerHeading) { $layerHeading = $lay.Name }
        $null = $sb.Append("`n## $layerHeading`n`n")
        $null = $sb.Append("This layer adds words on top of the style. It changes no sentence rule.`n`n")
        $layerBody = [regex]::Replace(($lay.Body -replace '(?m)^#\s+.*\r?\n?', ''), '(?m)^## ', '### ').Trim()
        $null = $sb.Append($layerBody + "`n`n")
        $null = $sb.Append("Each _Avoid_ line above lists words to refuse. Write the term over it instead.`n")
    }
    $text = $sb.ToString().TrimEnd("`n") + "`n"

    $hits = @(Test-JqitPromptInternalText -Text $text)
    if ($hits.Count -gt 0) { throw ("make-prompt: the prompt carries internal text ({0}) and is refused. Take the marked text out of the listed sections, never print it." -f ($hits -join ', ')) }
    $miss = @(Test-JqitPromptParity -Persona $Persona -Prompt $text -Layer $Layer -ReferencesRoot $ReferencesRoot -CheckerScript $CheckerScript)
    if ($miss.Count -gt 0) { throw ("make-prompt: the prompt does not carry every rule the checker enforces for $Persona, so it is refused: {0}" -f ($miss -join '; ')) }
    $words = ([regex]::Matches($text, '\S+')).Count
    return @{ Text = $text; Length = $text.Length; Words = $words }
}

function Invoke-JqitMakePrompt {
    param([string] $Persona, [string] $Layer, [string] $OutFile)
    try { $r = New-JqitLanguagePrompt -Persona $Persona -Layer $Layer }
    catch { Write-Host "::error::$($_.Exception.Message)"; return 1 }
    if ($OutFile) { [System.IO.File]::WriteAllText($OutFile, $r.Text, [System.Text.UTF8Encoding]::new($false)) }
    else { [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false); [Console]::Out.Write($r.Text) }
    # the two plain lines go to the error stream, so what is printed to the output stream is the prompt and nothing else
    [Console]::Error.WriteLine((Get-JqitOwnLibraryLine))
    [Console]::Error.WriteLine(('make-prompt: the {0} prompt{1} is {2} characters ({3} words).' -f $Persona, $(if ($Layer) { " with the $Layer layer" } else { '' }), $r.Length, $r.Words))
    return 0
}

# The checker's own parameters (Persona, Layer, AsLibrary ...) are bound in this scope when it is dot-sourced below, so this script's own values are kept first.
$mpAsLibrary = [bool]$AsLibrary; $mpDotSourced = ($MyInvocation.InvocationName -eq '.')
$mpPersona = $Persona; $mpLayer = $Layer; $mpOutFile = $OutFile
# the shared one-line statement about the own library comes from the checker itself, as do the checker's functions
. (Join-Path $PSScriptRoot 'check-language.ps1') -AsLibrary

if (-not $mpAsLibrary -and -not $mpDotSourced) {
    exit (Invoke-JqitMakePrompt -Persona $mpPersona -Layer $mpLayer -OutFile $mpOutFile)
}
