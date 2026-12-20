#!/usr/bin/env pwsh
# selftest-guard.ps1 -- C159 (summary-line capture judgement) + C160 (memory/lock guard), shared by
# every heavy selftest suite (readycheck, modeltune) and the qa-skills CI verifier that runs both.
# Dot-sourced only -- never invoked directly. Pure ASCII by design (rule 11): nothing here needs a
# BOM, and adding one to a file that does not need it fails the same ratchet from the other side.
#
# Why this exists (Workforce Standard v1.11, governance #241, measured 2026-09-06): the harness
# killed a readycheck selftest run for low memory (5.9GB free of 31.7GB) while three heavy suites
# competed for a 450MB telemetry export. The killed capture stopped mid-stream at 3,250 assertions
# with NO error text and NO summary line, and its count read as thirteen phantom failures on main --
# a clean sequential run was 3534/1. A count is believed only when the capture ends with the suite's
# own summary line; never on exit code alone, which a kill can still leave at 0.

# Exit code a heavy suite uses when it refuses to start (memory floor or lock held). Distinct from a
# real failure exit (1) so a wrapper can tell "did not run" apart from "ran and found problems"
# without re-parsing the printed reason.
$JqitSelftestGuardRefusedExit = 3
# Not an exit code any script here emits -- a label a JUDGE (qa-skills.ps1, or a person reading a
# capture) uses when a capture ran but did not end with its suite's own summary line. Exported for
# callers that want a single symbolic name rather than a magic number in their own message text.
$JqitSelftestKilledLabel = 'KILLED'

# ---- C159: progress heartbeat + capture judgement -------------------------------------------------

function Write-JqitSelftestProgress {
    # Called from inside a suite's own Check() every N assertions so a killed capture leaves a tell.
    # Goes to STDERR via [Console]::Error, never Write-Error -- the suites run with
    # $ErrorActionPreference = 'Stop' and Write-Error there would abort the very run this protects.
    #
    # C236: says "so far" explicitly -- this line moves only in hundreds (the cadence this function
    # is called at), so a PR that adds real assertions can still print the SAME rounded figure here.
    # Three sessions in one night quoted THIS line's number as if it were the suite's own total
    # ("4200/4200") when the real count (the suite's own closing line, see Write-JqitSelftestSummary
    # below) was 4,226/4,236/4,235. The word "total" belongs on the closing line only.
    param([Parameter(Mandatory)][int]$Count, [Parameter(Mandatory)][string]$Name)
    [Console]::Error.WriteLine("...progress: $Count checks so far, last: $Name")
}

function Write-JqitSelftestSummary {
    <#
    .SYNOPSIS
    C236: the ONE closing-line builder every heavy suite's own selftest.ps1 calls, on both the
    normal end-of-suite path (Passed/Failed) and the trap/unhandled-error path (Killed) -- so a
    reader (a worker, QA, or `Test-JqitSelftestCapture` below) always finds the real total on the
    SAME line shape, never a rounded progress marker standing in for it.

    .PARAMETER Reached
    The suite's own assertion counter's value AT THE POINT this is called -- on the killed path,
    that is whatever `Check()` had counted up to before the trap fired, never re-derived or guessed.

    .PARAMETER Failures
    How many of those assertions failed. 0 on both the Passed and Killed paths (a run an exception
    aborted before finishing is not the same claim as "every assertion that ran, passed").

    .PARAMETER Killed
    $true only on the trap/unhandled-error path -- an exception stopped the run before it reached
    its own last assertion, so "0 failures" would read as a clean pass when nothing of the sort was
    established past the reached count.

    .PARAMETER Skipped
    C381: how many assertions a machine-state gate (no node/git/winget, wrong OS, no governance
    clone beside this one) left un-run this pass -- a SEPARATE count from Killed, which means "an
    exception stopped the run", not "a gate chose not to run part of it". Two runs of the SAME sha
    can otherwise report different totals with neither one being wrong (a 4782 machine and a 4811
    machine, both honest, argued past each other for a day before this field existed) -- printing
    Reached AND Skipped side by side is what makes Reached itself comparable across machines again:
    Reached + Skipped is an invariant of the sha, even though Reached alone never was.
    #>
    param(
        [Parameter(Mandatory)][int]$Reached,
        [Parameter(Mandatory)][int]$Failures,
        [int]$Skipped = 0,
        [switch]$Killed
    )
    $killedCount = if ($Killed) { 1 } else { 0 }
    if ($Killed) {
        return "selftest: killed - $Reached assertions reached, $Skipped skipped, $Failures failures, $killedCount killed"
    }
    if ($Failures -eq 0) {
        return "selftest passed - $Reached assertions run, $Skipped skipped, $Failures failures, $killedCount killed"
    }
    return "selftest: $Failures failure(s) - $Reached assertions, $Skipped skipped, $Failures failures, $killedCount killed"
}

function Write-JqitSelftestVerdict {
    <#
    .SYNOPSIS
    C236: the ONE closing block every heavy suite's own selftest.ps1 calls (qa-skills.selftest.ps1,
    readycheck's own selftest.ps1) -- composes the real summary, verifies its own printed number
    against the real counter, and prints EXACTLY ONE terminal outcome, Write-Host'd (never returned
    as a string), so a caller cannot forget to print it or print a stale one composed earlier.
    Returns the exit code the caller should use; never calls `exit` itself, so a test can capture
    this function's own real stdout (Write-Host writes to the Information stream -- capture with
    `& { Write-JqitSelftestVerdict ... } 6>&1`) and inspect the return value separately, without
    ending the test process.

    .PARAMETER ClaimedReached
    What the composed summary line will CLAIM as its total -- this is the value a caller mutation
    (accidentally passing the wrong expression at the call site) would corrupt. A correct caller
    passes the SAME value here and in -RealReached; a test simulating that exact mutation class
    passes a DIFFERENT value here than in -RealReached.

    .PARAMETER RealReached
    The real Check() counter, read independently of whatever -ClaimedReached computed -- the ground
    truth this function verifies the composed line's own printed number against.

    .PARAMETER Failures
    The real failure count. C236 (qa13 SEND-BACK round 3, finding 1): on EITHER failure path (a real
    Check() failure, OR a caught ClaimedReached/RealReached mismatch), this function prints a
    FAILURE-SHAPED summary as its last line -- never the passing string composed earlier, which is
    exactly qa12's original defect reborn one level down (the process exits 1 while its own last
    printed line still read "passed", and a judge that trusts the summary line over the exit code
    -- C159, deliberately, because a kill can leave the exit code at 0 -- believed a clean pass).

    .PARAMETER Skipped
    C381: threaded straight through to `Write-JqitSelftestSummary` -- the count a caller's own
    machine-state gates left un-run this pass, so the printed line's Reached+Skipped is comparable
    across two machines even when Reached alone is not.
    #>
    param(
        [Parameter(Mandatory)][int]$ClaimedReached,
        [Parameter(Mandatory)][int]$RealReached,
        [Parameter(Mandatory)][int]$Failures,
        [int]$Skipped = 0,
        [string]$Prefix = '',
        [string]$PassedGlyph = '',
        [string]$FailedGlyph = ''
    )
    # Joins only the NON-EMPTY parts with a single space -- an empty -Prefix (readycheck's own call
    # shape) must never leave a double space where the prefix would have sat (measured live: it did,
    # and broke the very capture-matching this function exists to make reliable).
    $joinNonEmpty = { param([string[]]$Parts) ($Parts | Where-Object { $_ }) -join ' ' }
    $summary = Write-JqitSelftestSummary -Reached $ClaimedReached -Failures $Failures -Skipped $Skipped
    $printedTotal = if ($summary -match '(\d+) assertions') { [int]$Matches[1] } else { -1 }
    if ($printedTotal -ne $RealReached) {
        Write-Host (& $joinNonEmpty @($FailedGlyph, "C236 guard: the closing line's own printed total ($printedTotal) does not match the real Check() counter ($RealReached) -- a mutated -Reached argument or a broken Write-JqitSelftestSummary")) -ForegroundColor Red
        $failSummary = Write-JqitSelftestSummary -Reached $RealReached -Failures ([Math]::Max($Failures, 1)) -Skipped $Skipped
        Write-Host (& $joinNonEmpty @($FailedGlyph, $Prefix, $failSummary)) -ForegroundColor Red
        return 1
    }
    if ($Failures -gt 0) {
        Write-Host (& $joinNonEmpty @($FailedGlyph, $Prefix, $summary)) -ForegroundColor Red
        return 1
    }
    Write-Host (& $joinNonEmpty @($PassedGlyph, $Prefix, $summary)) -ForegroundColor Green
    return 0
}

function Get-JqitVariableCapacityWarnLine {
    <#
    .SYNOPSIS
    Pure: -Count/-Cap -> a WARN line once the scope's own variable count passes 75 percent of the
    5.1 cap, or $null below it. C547, the follow-on to C544 (which lifted the cap and started
    printing the plain count): a figure nobody reads drifts to the next kill, so the suite says so
    before it happens rather than after. Never a fail -- the caller Write-Host's this ABOVE the
    existing plain count line, which still prints unconditionally.
    #>
    param(
        [Parameter(Mandatory)][int]$Count,
        [Parameter(Mandatory)][int]$Cap
    )
    $threshold = [Math]::Floor($Cap * 0.75)
    if ($Count -le $threshold) { return $null }
    return "variables in scope: $Count of $Cap - over 75 percent, split the suite before the cap (C547)"
}

function Test-JqitSelftestCapture {
    # Pure: judges a captured run against its suite's own summary-line strings. Never trusts an exit
    # code alone -- a kill can leave one at 0, and a capture that stops mid-stream must never be read
    # as a count just because nothing downstream noticed.
    #
    # PassPattern/FailPattern are regexes matched against the LAST NON-EMPTY line only. C236/C381:
    # readycheck's and qa-skills' own selftest.ps1 now end with Write-JqitSelftestSummary's own
    # closing line -- "selftest passed - N assertions run, S skipped, F failures, K killed" or
    # "selftest: F failure(s) - N assertions, S skipped, F failures, K killed" -- so a caller reading
    # one of THOSE
    # captures passes 'selftest passed' / 'selftest:\s*\d+\s*failure\(s\)' (no trailing `$` -- the
    # real total that now follows on the same line would defeat an end-anchor). modeltune/worktree/
    # supervisor's own selftest.ps1 files are unchanged by C236 and still end in the bare phrase, so
    # a caller reading one of THOSE keeps the old trailing `$` anchor.
    param(
        # Mandatory carries an IMPLICIT ValidateNotNullOrEmpty which, for a [string[]], rejects an
        # empty STRING ELEMENT too, not just a null/empty array. AllowEmptyCollection() alone permits
        # only the latter. Every real selftest capture is full of blank lines (both suites' own final
        # "selftest passed" is preceded by a blank Write-Host line), so without AllowEmptyString()
        # this function throws on every real capture and can only ever run on a hand-built fixture
        # with no blank lines in it - measured live: qa03 fed a real 3645-line readycheck capture
        # (18 blank elements) through this exact call shape and it threw. Same trap documented in
        # guardi's Get-JqitBoardLargestSection: a mandatory [string[]] is not "any array", it is
        # "any array of non-empty strings" unless told otherwise.
        [Parameter(Mandatory)][AllowEmptyCollection()][AllowEmptyString()][string[]]$Lines,
        [Parameter(Mandatory)][string]$PassPattern,
        [Parameter(Mandatory)][string]$FailPattern
    )
    $nonEmpty = @($Lines | ForEach-Object { "$_" } | Where-Object { $_.Trim() -ne '' })
    $last = if ($nonEmpty.Count) { $nonEmpty[-1] } else { '' }
    if ($last -match $PassPattern) {
        return [PSCustomObject]@{ Believed = $true; Killed = $false; Passed = $true; FailureCount = 0 }
    }
    if ($last -match $FailPattern) {
        $n = 0
        if ($last -match '(\d+)\s*failure') { $n = [int]$Matches[1] }
        return [PSCustomObject]@{ Believed = $true; Killed = $false; Passed = ($n -eq 0); FailureCount = $n }
    }
    # MUTATION GUARD: reaching here means the last line matched NEITHER pattern -- the capture is
    # KILLED, never a count. Removing or loosening either pattern above (the summary check) is exactly
    # the defect this function exists to catch; qa-skills.selftest.ps1 pins this branch directly.
    $progressLines = @($nonEmpty | Where-Object { $_ -match '\.\.\.progress: (\d+) checks so far, last: (.+)$' })
    $afterN = 0; $lastAssertion = '(unknown -- no progress line in the capture)'
    if ($progressLines.Count) {
        $null = $progressLines[-1] -match '\.\.\.progress: (\d+) checks so far, last: (.+)$'
        $afterN = [int]$Matches[1]; $lastAssertion = $Matches[2]
    }
    return [PSCustomObject]@{
        Believed = $false; Killed = $true; Passed = $false; FailureCount = $null
        KilledAfter = $afterN; LastAssertion = $lastAssertion
        Message = "KILLED after $afterN assertions, last: $lastAssertion"
    }
}

# ---- C556: suite classes -- heavy vs light, so a light suite never queues behind a heavy one -------
#
# Measured 2026-09-15 (seat + w255 + w258, an hour of live contention): three light suites --
# modeltune's C553 run (85s, 250MB peak), a C533 5.1 leg, and the hooks suite (about a minute) --
# each lost most of an hour waiting behind the readycheck suite (5,500+ assertions, 650MB+ peak with
# real-process fixtures, 15-45 min). The heavy-run lock below (C315) exists to protect real memory
# contention on this machine, but a 250MB suite beside a 650MB one is not the collision it guards --
# treating every heavy selftest as one undifferentiated class made every light one wait out a run it
# was never actually at risk from.
#
# Two lock files, one function (both below): $JqitHeavyRunLockPath (C315's own, unchanged) for
# `heavy`, $JqitLightRunLockPath for `light` -- same file shape, same PID-liveness rule, same bounded
# wait, same pid-only release. So: one heavy suite at a time machine-wide (unchanged), one light
# suite at a time machine-wide (new -- keeps shared fixture paths from colliding among lights), and a
# light run never waits on a heavy one, nor a heavy on a light. The per-suite lock a few lines below
# (C159/C160, $JqitSuiteLockPath) gets the identical split via $JqitSuiteLockPathLight, so a light
# suite (modeltune) stops queueing behind a heavy one (readycheck) there too.
#
# $JqitSuiteClasses is the ONE registry both locks read, through Get-JqitSuiteClass. A suite NOT in
# the table reads `heavy` -- fail-safe: an unknown suite behaves exactly as every suite did before
# this change, never a silent (and unmeasured) light classification.
$JqitSuiteClasses = @{
    # Peak working set / wall-clock, measured 2026-09-15 (seat + w255 + w258 logs), this engine.
    readycheck = 'heavy'   # ~5,500-5,521 assertions, 650MB+ peak (real-process fixtures), 15-45 min
    hooks      = 'light'   # seconds long (w258 measured, incl. the PS 5.1 leg)
    modeltune  = 'light'   # 85s, 250MB peak (w255's C553 run)
    supervisor = 'light'   # seconds long
    language   = 'light'   # check-language.selftest.ps1, short-running
    'qa-pr'    = 'light'   # deterministic checklist suite, no real-process fixtures
    # C1032: a `selftest.ps1 -Component <id>` run of readycheck's suite claims the light locks, so a PR delta stops queuing
    # behind a full run. selftest.ps1 names itself 'readycheck' (heavy) instead when a component it runs is marked heavy.
    'readycheck-component' = 'light'
}

function Get-JqitSuiteClass {
    # A suite not in the table is `heavy` -- see the section header above for why fail-safe matters
    # here: an unmeasured suite gets the SAME behaviour it always had, never a silent light guess.
    param([Parameter(Mandatory)][string]$Suite)
    if ($JqitSuiteClasses.ContainsKey($Suite)) { return $JqitSuiteClasses[$Suite] }
    return 'heavy'
}

function Get-JqitSuiteMemoryClass {
    # K-18 b: the memory class a suite is admitted under when its caller names none. A readycheck component run is `selftest-component`;
    # otherwise the lock class decides -- a light suite is `selftest-scoped`, a heavy one (and any suite not in the table, fail-safe like
    # Get-JqitSuiteClass) is `selftest-full`. selftest.ps1 names its own class from its -Block / -Component / full mode.
    param([Parameter(Mandatory)][string]$Suite)
    if ($Suite -eq 'readycheck-component') { return 'selftest-component' }
    if ((Get-JqitSuiteClass -Suite $Suite) -eq 'light') { return 'selftest-scoped' }
    return 'selftest-full'
}

# ---- C160: memory floor + machine-wide suite lock --------------------------------------------------
#
# Release convention (C277): a lock is released either by DELETING the file (Exit-JqitSelftestLock,
# the normal script exit path) or by writing `status: IDLE` on its own line while leaving the file on
# disk (Release-JqitSuiteLock -- a hand release, or any caller that wants the record to stay visible).
# Get-JqitSuiteLockState treats `status: IDLE` (case-insensitive, trimmed) as free WHATEVER the file's
# mtime says -- never re-add a bare `Remove-Item`/`Set-Content` against this path outside those two
# functions, or a hand release stops being honoured the same way a deleted lock already is.

# C1037 (the owner's 30-minute rule, 2026-10-02 11:01; the seat's ruling A, 15:xx): in CI the machine-wide locks are keyed by the RUNNER SLOT, so
# the two slots a CI host carries - and the matrix legs that land on them - never exclude each other. The probe (c1037-probe.log: hooks beside a
# readycheck component, two readycheck components, serial against concurrent) found no shared fixture path that changed a result; what stays
# machine-wide in CI is the memory floor. Off CI nothing changes: no GITHUB_ACTIONS or no RUNNER_NAME reads the same file names as before.
# The slot also keys the temp root and the lane dirs - by the workflow (readycheck-selftest.yml points TEMP, TMP and the JQIT_*_DIR overrides at
# the slot's own runner temp), because those are environment, not guard code.
function Get-JqitCiSlot {
    param([string]$GithubActions = $env:GITHUB_ACTIONS, [string]$RunnerName = $env:RUNNER_NAME, [string]$Slots = $env:JQIT_CI_SLOTS)
    if ($GithubActions -ne 'true' -or [string]::IsNullOrEmpty($RunnerName)) { return [pscustomobject]@{ InCi = $false; Name = ''; Key = ''; Number = ''; Slots = 0 } }
    $m = 0
    # Unreadable or absent: a CI host carries two slots (measured 2026-10-02), so two is the least that is ever concurrent.
    if (-not [int]::TryParse($Slots, [ref]$m) -or $m -lt 1) { $m = 2 }
    $n = if ($RunnerName -match '(\d+)$') { $Matches[1] } else { '?' }
    return [pscustomobject]@{ InCi = $true; Name = $RunnerName; Key = ($RunnerName -replace '[^A-Za-z0-9._-]', '_'); Number = $n; Slots = $m }
}
$JqitCiSlot = Get-JqitCiSlot
$JqitSlotSuffix = if ($JqitCiSlot.InCi) { '-' + $JqitCiSlot.Key } else { '' }
$JqitSuiteLockPath = Join-Path $HOME "dev/jqit-suite-lock$JqitSlotSuffix.md"
# C556: the class-scoped twin -- a `light` suite (Get-JqitSuiteClass) claims THIS file instead, so it
# only ever queues behind another light suite, never a heavy one (readycheck's own run on this same
# path was the exact contention modeltune lost an hour to, 2026-09-15). Same file shape, same reader
# (Get-JqitSuiteLockState), same writer (Enter-JqitSelftestLock/Exit-JqitSelftestLock) -- only the
# path differs.
$JqitSuiteLockPathLight = Join-Path $HOME "dev/jqit-suite-lock-light$JqitSlotSuffix.md"
# K-18 b (CICD audit, owner 2026-10-04 11:08: "Start with technical best practice, and then measuring and
# fine tuning on the go"): the 2.0GB floor that stood here (C224, 2026-09-07) and the heavy-run claim's
# separate 4.5GB default are ONE memory admission rule now -- free minus the job class's budget must be at
# least the reserve -- defined in memory-admission.ps1, with every number in memory-admission.json. The
# measurement behind the reserve: 5.9GB free with THREE heavy suites running was killed (2026-09-06), and
# the harness reaps tool calls at about 5GB free (LEARNINGS #383), so the reserve starts at 5.0GB.
. (Join-Path $PSScriptRoot 'memory-admission.ps1')

function Get-JqitFreeMemoryGB {
    # Windows-only by domain, like the suites themselves (C:\ paths, MSI, registry) -- same accepted
    # gap as qa-skills.ps1's own Windows-only selftest block. Returns $null (never throws) off Windows
    # or if CIM is unavailable, so a caller can decide whether an unknown reading should still gate.
    try {
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
        return [math]::Round($os.FreePhysicalMemory / 1MB, 2)   # FreePhysicalMemory is reported in KB
    } catch { return $null }
}

function ConvertFrom-JqitLockUntil {
    # C238 (measured 2026-09-08) made this the ONE parse of a lock's `until:` string; C686 (supervisor
    # LEARNINGS #590) makes it the ONE parser in every sense: strict about shape, returning a
    # [DateTimeOffset] (an unambiguous instant) or $null -- never a guess. Both suite-lock readers go
    # through it: the state reader (Get-JqitSuiteLockState, line `$until = ConvertFrom-JqitLockUntil`)
    # and the request path (Enter-JqitSelftestLock / Request-JqitSelftestGuard), which reads that state
    # and renders its instant with Format-JqitLockUntil -- there is no second parse anywhere.
    #
    # ACCEPTED SHAPES (measured against the writer, Enter-JqitSelftestLock:
    # (Get-Date).ToUniversalTime().AddMinutes(n).ToString('o') -> '2026-09-20T16:44:39.5412806Z'):
    #   1. ISO-8601 with an explicit zone: 'Z' or '+hh:mm' / '-hh:mm' (the writer's own shape, and the
    #      same instant spelled with an offset). The zone is honoured; the result is that instant.
    #   2. LEGACY (C238's own fallback, kept): a culture-local date AND time with no zone, as a pre-C238
    #      writer or a hand-edited file left it (e.g. '21/09/2026 2:44:39 AM'). It is the writer's local
    #      clock digits, so it is read as local time and converted -- the writer's actual intent.
    # REFUSED, with a reason and a $null instant: a string with no date part (a bare time such as
    # '01:00:40' or '01:00:40 +10:00' -- the old parser silently put it on today's date, a guess that is
    # wrong across midnight and across a zone), and anything else that is not one of the two shapes above.
    #
    # -Reason [ref]: receives the refusal text when the result is $null and the input was non-empty. An
    # empty input is simply "no until" ($null, no reason) -- the mtime rule then applies, unchanged.
    param([string]$UntilRaw, [ref]$Reason)
    if (-not $UntilRaw) { return $null }
    $raw = $UntilRaw.Trim()
    $inv = [System.Globalization.CultureInfo]::InvariantCulture
    if ($raw -match '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?(Z|[+-]\d{2}:\d{2})$') {
        $dto = [DateTimeOffset]::MinValue
        if ([DateTimeOffset]::TryParse($raw, $inv, [System.Globalization.DateTimeStyles]::None, [ref]$dto)) { return $dto }
        if ($Reason) { $Reason.Value = "until '$raw' looks like ISO-8601 but does not parse as an instant" }
        return $null
    }
    # A date part is a d/m/y group with separators or a spelled month; without one it is a bare time.
    $hasDate = ($raw -match '\d{1,4}[/.\-]\d{1,2}[/.\-]\d{1,4}') -or ($raw -match '(?i)\b(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\b')
    if (-not $hasDate) {
        if ($Reason) { $Reason.Value = "until '$raw' is a bare time with no date -- refused rather than guessed onto today's date" }
        return $null
    }
    $styles = [System.Globalization.DateTimeStyles]::AssumeLocal -bor [System.Globalization.DateTimeStyles]::AdjustToUniversal
    $legacy = [datetime]::MinValue
    if ([datetime]::TryParse($raw, [System.Globalization.CultureInfo]::CurrentCulture, $styles, [ref]$legacy)) {
        return [DateTimeOffset]::new([datetime]::SpecifyKind($legacy, [DateTimeKind]::Utc))
    }
    if ($Reason) { $Reason.Value = "until '$raw' is not an ISO-8601 instant with a zone, nor a date and time -- refused rather than guessed" }
    return $null
}
function Format-JqitLockUntil {
    # C238: the ONE render used by every refusal message -- reads the SAME parsed UTC instant the
    # reclaim rule (Get-JqitSuiteLockState's $timeExpired) reads, never a second parse of the string.
    #
    # THE BUG this replaces: string-interpolating a [datetime] object directly (e.g. "until: $Until")
    # calls its parameterless ToString(), which prints the DateTime's own stored digits verbatim and
    # ignores .Kind entirely -- a Utc-kind instant renders as if those digits were already local,
    # silently stripping the machine's UTC offset (measured live: an AEST +10:00 machine printed a
    # claim's true local expiry as ten hours earlier, reading a live claim as nine-plus hours stale).
    # Converting to local time explicitly, with ToLocalTime(), is the fix -- .Kind decides HOW a
    # DateTime converts, but only a caller that actually calls ToLocalTime()/ToUniversalTime() benefits;
    # plain ToString() never does the conversion on its own.
    # Deliberately untyped (not [Nullable[datetime]]): PowerShell's own boolean coercion of a
    # Nullable[datetime] parameter is unreliable (measured live -- a HasValue=true instant still
    # tripped a "-not $param" null check), so this takes plain objects and tests with -eq $null instead.
    param($UntilUtc, $NowUtc)
    if ($null -eq $UntilUtc) { return 'unknown (unparseable until)' }
    $utc = if ($UntilUtc.Kind -eq [DateTimeKind]::Utc) { $UntilUtc } else { [datetime]::SpecifyKind($UntilUtc, [DateTimeKind]::Utc) }
    $now = if ($null -ne $NowUtc) { $NowUtc } else { (Get-Date).ToUniversalTime() }
    $local = $utc.ToLocalTime()
    $offset = [System.TimeZoneInfo]::Local.GetUtcOffset($local)
    $offsetSign = if ($offset -lt [timespan]::Zero) { '-' } else { '+' }
    $offsetStr = '{0}{1:hh\:mm}' -f $offsetSign, [timespan]::FromTicks([math]::Abs($offset.Ticks))
    $remainingMin = [math]::Round(($utc - $now).TotalMinutes)
    if ($remainingMin -le 0) {
        return "EXPIRED at $($local.ToString('HH:mm:ss')) $offsetStr -- reclaimable"
    }
    return "until $($local.ToString('HH:mm:ss')) $offsetStr (in $remainingMin min)"
}
function Format-JqitLockClaimed {
    # The time the holder took the lock, in the same local-clock-with-offset shape Format-JqitLockUntil gives the expiry, with its age.
    # -ClaimedUtc is the claim instant (a suite lock's own file time); $null reads as unknown, never a guess.
    param($ClaimedUtc, $NowUtc)
    if ($null -eq $ClaimedUtc) { return 'claim time unknown' }
    $utc = if ($ClaimedUtc.Kind -eq [DateTimeKind]::Utc) { $ClaimedUtc } else { [datetime]::SpecifyKind($ClaimedUtc, [DateTimeKind]::Utc) }
    $now = if ($null -ne $NowUtc) { $NowUtc } else { (Get-Date).ToUniversalTime() }
    $local = $utc.ToLocalTime()
    $offset = [System.TimeZoneInfo]::Local.GetUtcOffset($local)
    $offsetSign = if ($offset -lt [timespan]::Zero) { '-' } else { '+' }
    $offsetStr = '{0}{1:hh\:mm}' -f $offsetSign, [timespan]::FromTicks([math]::Abs($offset.Ticks))
    $ageMin = [math]::Max(0, [math]::Round(($now - $utc).TotalMinutes))
    return "claimed $($local.ToString('HH:mm:ss')) $offsetStr ($ageMin min ago)"
}

# C987: the identity of THIS CI job, as GitHub Actions sets it (run id / attempt / job id) -- written on a
# lock by its claimant and matched by the job's own final `if: always()` step, which frees a lock of its own job whose holder is proven dead. $null off CI, so a lock
# claimed by a person's own run carries no job line and no job step can ever release it.
function Get-JqitCiJobId {
    if ($env:GITHUB_RUN_ID -and $env:GITHUB_JOB) {
        $attempt = if ($env:GITHUB_RUN_ATTEMPT) { $env:GITHUB_RUN_ATTEMPT } else { '1' }
        return "$($env:GITHUB_RUN_ID)/$attempt/$($env:GITHUB_JOB)"
    }
    return $null
}

function Get-JqitSuiteLockState {
    # Pure given a file: reads the lock's owner/suite/until and says whether it is currently HELD.
    # Same shape as the existing jqit-subagent-ratelimit-lock.md convention: absent means free, a
    # claim past its `until:` (or with no `until:` and a stale mtime) is reclaimable -- a crashed
    # window, not a real hold.
    #
    # C277 (measured 2026-09-08, qa16): a hand-written `status: IDLE` release (Release-JqitSuiteLock,
    # below) blocked every suite for 30 minutes because this parser never read `status:` at all -- only
    # `until:`/mtime. `status: IDLE` (case-insensitive, trimmed) now means free WHATEVER the mtime says,
    # same as an `until:` already in the past. A lock with neither `until:` nor `status:` keeps the
    # plain 30-minute mtime rule unchanged.
    #
    # -NowUtc (C238b, measured 2026-09-08): injectable, defaulting to the real clock. Without it, a
    # selftest row that fixes `until:` to a specific instant and asserts Held=$true is a
    # TICKING-CLOCK TEST -- green when authored, red forever once real time passes that instant (98
    # passed / 97 passed+1 failure, measured identically on both engines, only the clock moved). The
    # fix is never a fixture computed relative to the real "now" (that reintroduces the same
    # dependence one layer up) -- it is letting the caller hold time still. Same untyped-param
    # pattern as Format-JqitLockUntil's own -NowUtc: PowerShell's boolean coercion of
    # [Nullable[datetime]] is unreliable, so this takes a plain object and checks with -eq $null.
    param([string]$LockPath = $JqitSuiteLockPath, $NowUtc)
    if (-not (Test-Path -LiteralPath $LockPath)) { return [PSCustomObject]@{ Held = $false; Expired = $false; PidGone = $false; PidReused = $false } }
    $text = Get-Content -LiteralPath $LockPath -Raw
    $owner = if ($text -match '(?m)^owner:\s*(.+)$') { $Matches[1].Trim() } else { '' }
    $suite = if ($text -match '(?m)^suite:\s*(.+)$') { $Matches[1].Trim() } else { '' }
    $untilRaw = if ($text -match '(?m)^until:\s*(.+)$') { $Matches[1].Trim() } else { '' }
    # C686: the ONE parser, called once. A refusal (a bare time, an unknown shape) leaves $until null and
    # surfaces as UntilRefusal below -- the mtime rule then decides Held exactly as it does for a lock
    # with no `until:` at all, and the request path names the refusal instead of trusting a guess.
    $untilWhy = $null
    $untilOffset = ConvertFrom-JqitLockUntil -UntilRaw $untilRaw -Reason ([ref]$untilWhy)
    $until = if ($null -ne $untilOffset) { $untilOffset.UtcDateTime } else { $null }
    $statusRaw = if ($text -match '(?m)^status:\s*(.+)$') { $Matches[1].Trim() } else { '' }
    $statusIdle = ($statusRaw -ieq 'IDLE')
    # PID liveness (C160 addendum, measured 2026-09-06): a hard kill (TaskStop, a harness kill) skips
    # the owning script's own `trap`/exit cleanup entirely, so its lock outlives the process for up to
    # `until:` - measured live on this PR, where a force-killed selftest run blocked the very next
    # locked run until cleared by hand. A lock whose recorded PID no longer belongs to any running
    # process is reclaimable ON THE SPOT, never waiting out the window. A lock with NO pid field (an
    # older writer, or a caller that never records one) is judged on `until:`/mtime alone, same as
    # before - an unknown PID is not evidence the owner is gone.
    $lockPidRaw = if ($text -match '(?m)^pid:\s*(\d+)\s*$') { $Matches[1] } else { '' }
    $lockPid = $null
    if ($lockPidRaw) { $lockPid = [int]$lockPidRaw }
    $pidGone = $false
    $pidReused = $false
    $mtime = (Get-Item -LiteralPath $LockPath).LastWriteTimeUtc
    if ($lockPid) {
        $holderProc = $null
        try { $holderProc = Get-Process -Id $lockPid -ErrorAction Stop } catch { $pidGone = $true }
        # C1037: Windows reuses a pid. A process that STARTED after the lock was written cannot be the one that wrote it, so a live pid is only the
        # holder when it was already running at the claim (found by the first matrix run: a pid reused 14 minutes after a finished leg held a lock for 20 s
        # and the next suite on that slot read NOT RUN). The lock file's mtime is the claim time; two seconds absorb the clock grain. This is the ONE
        # reused-pid rule (C987 first carried a second, a `started:` line compared with the live start time; the seat ruled C1037's the only one, qa03 on
        # #1726). A reused pid is also a gone holder, so PidReused is a subset of PidGone: the takeover note can say which it was.
        if (-not $pidGone -and $holderProc) {
            try { if ($holderProc.StartTime.ToUniversalTime() -gt $mtime.AddSeconds(2)) { $pidGone = $true; $pidReused = $true } } catch { $null = $_ }
        }
    }
    $nowUtc = if ($null -ne $NowUtc) { $NowUtc } else { (Get-Date).ToUniversalTime() }
    $timeExpired = if ($until) { $nowUtc -gt $until } else { ($nowUtc - $mtime).TotalMinutes -gt 30 }
    $expired = $statusIdle -or $timeExpired -or $pidGone -or $pidReused
    # C456 (supervisor LEARNINGS #348): a hand-written lock file that carries NONE of the five
    # recognised keys (owner:/suite:/until:/status:/pid:) is not a lock with an unnamed owner -- it
    # is not a lock file at all (qa29 wrote one by hand as prose; every field above parsed as empty,
    # so the state read Owner='' and every caller printed "held by ''", blocking every other run with
    # no way to tell a genuine-but-unnamed hold apart from garbage on disk). A lock legitimately
    # missing just ONE field (no `pid:`, an older writer -- see the comment above) is NOT malformed;
    # only the all-fields-empty case is, so this never fires on any real lock shape this file writes.
    $malformed = [string]::IsNullOrEmpty($owner) -and [string]::IsNullOrEmpty($suite) -and [string]::IsNullOrEmpty($untilRaw) -and [string]::IsNullOrEmpty($statusRaw) -and [string]::IsNullOrEmpty($lockPidRaw)
    $malformedFirstLine = $null
    if ($malformed) {
        $firstLine = ($text -split "`r?`n")[0]
        $malformedFirstLine = if ($null -ne $firstLine) { $firstLine.Trim() } else { '' }
    }
    return [PSCustomObject]@{ Held = -not $expired; Owner = $owner; Suite = $suite; Until = $until; UntilRefusal = $untilWhy; Pid = $lockPid; PidGone = $pidGone; PidReused = $pidReused; Expired = $expired; StatusIdle = $statusIdle; Malformed = $malformed; MalformedFirstLine = $malformedFirstLine; ClaimedAtUtc = $mtime }
}

function Test-JqitSuiteLockInherited {
    # N-suite-lock-inherited-claim (lead ruling D-L43): a suite run inside Invoke-JqitWithSuiteLock finds the lock HELD by its own wrapper.
    # The wrapper puts its pid in JQIT_SUITE_LOCK_HOLDER_PID, so the suite may inherit that claim: it proceeds, writes no lock, and releases nothing.
    # Inherited only when ALL of these hold: the lock is held; the env var is set and equals the lock's pid; that pid is not this process; and it is alive.
    # Any other held lock keeps today's refusal. Pure given its inputs: -ProcessAliveInvoke is the liveness test, so a fixture can pass a fake one.
    # Lead ruling D-L46: the env var is a HINT only. Inheritance also needs this process to DESCEND from the holder: the parent chain (-Chain,
    # from Get-JqitProcessChain) must contain the holder's pid AND start time, so a recycled pid cannot match. An empty chain never matches.
    param(
        $LockState,
        [string]$HolderPidEnv,
        $Chain,
        $LockHolder,
        [scriptblock]$ProcessAliveInvoke = { param($ProcessId) $null -ne (Get-Process -Id $ProcessId -ErrorAction SilentlyContinue) }
    )
    if ($null -eq $LockState -or -not $LockState.Held) { return $false }
    if ([string]::IsNullOrWhiteSpace($HolderPidEnv)) { return $false }
    if ($null -eq $LockState.Pid) { return $false }
    if ([string]$LockState.Pid -ne $HolderPidEnv.Trim()) { return $false }
    if ([int]$LockState.Pid -eq $PID) { return $false }
    if ($null -eq $LockHolder -or $null -eq $LockHolder.StartTime) { return $false }
    $descends = @($Chain | Where-Object { $null -ne $_ -and $null -ne $_.StartTime -and [int]$_.Pid -eq [int]$LockState.Pid -and [datetime]$_.StartTime -eq [datetime]$LockHolder.StartTime })
    if ($descends.Count -eq 0) { return $false }
    $alive = $ProcessAliveInvoke.Invoke([int]$LockState.Pid)
    return [bool](@($alive)[-1])
}

function Get-JqitProcessChain {
    # N-suite-lock-inherited-claim (lead ruling D-L46): the ancestors of -StartPid (this process by default), walked up at most -Depth (8) levels.
    # Each entry is { Pid; StartTime }, the start time read off the live process, so a recycled pid never matches a recorded holder.
    param([int]$StartPid = $PID, [int]$Depth = 8)
    $chain = @()
    $current = $StartPid
    for ($level = 0; $level -lt $Depth; $level++) {
        $cim = Get-CimInstance -ClassName Win32_Process -Filter "ProcessId=$current" -ErrorAction SilentlyContinue
        if (-not $cim -or -not $cim.ParentProcessId) { break }
        $parent = [int]$cim.ParentProcessId
        if ($parent -le 0 -or $parent -eq $current) { break }
        $proc = Get-Process -Id $parent -ErrorAction SilentlyContinue
        if (-not $proc) { break }
        $start = $null
        try { $start = $proc.StartTime } catch { $start = $null }
        $chain += [PSCustomObject]@{ Pid = $parent; StartTime = $start }
        $current = $parent
    }
    return ,$chain
}

# ---- The suite lock's history log -------------------------------------------------------------------------------------------
# The lock keeps no history: once released, nothing says who held it, for how long or while running what. Every claim, release, inherited claim,
# refusal and stale reclaim now appends ONE line of JSON to jqit-suite-lock-history.jsonl, beside the lock file (outside every repository).
# Record, never change: the log is written AFTER the decision it records, and any error in it is swallowed and counted
# (Get-JqitSuiteLockHistoryFailureCount) - it can never block, slow or fail a run. It holds names and process numbers only, never a brief, a
# transcript or a credential. suite-lock-history-report.ps1 reads it. JQIT_SUITE_LOCK_HISTORY_PATH points it elsewhere (a fixture's temp log).
# The four Lows of the fresh read: the log is bounded (a text field is cut to 200 characters when written; a log past 1 MB is moved to
# <log>.1 before the next line, replacing the last one), the override path is honoured only for a plain jqit-suite-lock-history*.jsonl file, and a write
# on the release or wait-claim path asks for no memory reading (the CIM query cost about 250 ms on the lock's path).
$Script:JqitSuiteLockHistoryFailures = 0
$Script:JqitSuiteLockHistoryFieldMax = 200
$Script:JqitSuiteLockHistoryMaxBytes = 1048576

function Test-JqitSuiteLockHistoryOverride {
    # The override is the fixture hook, so it is honoured only for a file named jqit-suite-lock-history*.jsonl that is not a link, in a folder that is not a link.
    # Any doubt (an unreadable attribute, a malformed path) refuses it: the log then stays beside the lock file.
    param([string]$Path)
    try {
        if ((Split-Path -Leaf $Path) -notlike 'jqit-suite-lock-history*.jsonl') { return $false }
        $reparse = [System.IO.FileAttributes]::ReparsePoint
        if (Test-Path -LiteralPath $Path) { if (([System.IO.File]::GetAttributes($Path) -band $reparse) -ne 0) { return $false } }
        # the folder and every ancestor above it: a link anywhere on the way sends the write somewhere the caller did not name
        $dir = Split-Path -Parent $Path
        while ($dir) {
            if (Test-Path -LiteralPath $dir) { if (([System.IO.File]::GetAttributes($dir) -band $reparse) -ne 0) { return $false } }
            $up = Split-Path -Parent $dir
            if (-not $up -or $up -ceq $dir) { break }
            $dir = $up
        }
        return $true
    } catch { return $false }
}

function Get-JqitSuiteLockHistoryPath {
    param([string]$LockPath = $JqitSuiteLockPath)
    if ($env:JQIT_SUITE_LOCK_HISTORY_PATH -and (Test-JqitSuiteLockHistoryOverride -Path $env:JQIT_SUITE_LOCK_HISTORY_PATH)) { return $env:JQIT_SUITE_LOCK_HISTORY_PATH }
    $dir = Split-Path -Parent $LockPath
    if (-not $dir) { $dir = '.' }
    return (Join-Path $dir 'jqit-suite-lock-history.jsonl')
}

function Get-JqitSuiteLockHistoryFailureCount { return [int]$Script:JqitSuiteLockHistoryFailures }

function Write-JqitSuiteLockHistory {
    # -Event: claimed, released, inherited, refused or reclaimed-as-stale. -Asked: the block or component the run was asked for (empty: a full run).
    # -HolderPid / -HolderOwner: on a refusal, the current holder; on a stale reclaim, the holder that was taken over.
    param(
        [Parameter(Mandatory)][string]$Event, [Parameter(Mandatory)][string]$LockPath,
        [string]$Suite = '', [string]$Asked = '', [string]$Owner = '', $OwnerPid = $null,
        $HolderPid = $null, [string]$HolderOwner = '', $HeldSeconds = $null, [string]$Reason = '',
        [Nullable[double]]$FreeMemoryGB
    )
    try {
        $free = if ($PSBoundParameters.ContainsKey('FreeMemoryGB')) { $FreeMemoryGB } else { Get-JqitFreeMemoryGB }
        $leaf = Split-Path -Leaf $LockPath
        $row = [ordered]@{
            ts = (Get-Date).ToUniversalTime().ToString('o'); event = $Event; lockFile = $leaf
            lockClass = $(if ($leaf -match '-light') { 'light' } else { 'heavy' })
            suite = $Suite; asked = $Asked; owner = $Owner; pid = $OwnerPid
            holderPid = $HolderPid; holderOwner = $HolderOwner; heldSeconds = $HeldSeconds; reason = $Reason; freeGB = $free
        }
        # A name can come from a lock file any process on the account may write, so no field is taken at its own length.
        foreach ($key in @($row.Keys)) { if ($row[$key] -is [string] -and $row[$key].Length -gt $Script:JqitSuiteLockHistoryFieldMax) { $row[$key] = $row[$key].Substring(0, $Script:JqitSuiteLockHistoryFieldMax) } }
        $text = (ConvertTo-Json -Compress -InputObject $row) + "`n"
        $path = Get-JqitSuiteLockHistoryPath -LockPath $LockPath
        $dir = Split-Path -Parent $path
        if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force -ErrorAction Stop | Out-Null }
        # A log past the size limit is moved whole to <log>.1 (replacing the last one); a run that loses the race to do it simply appends.
        try {
            $info = New-Object System.IO.FileInfo($path)
            if ($info.Exists -and $info.Length -ge $Script:JqitSuiteLockHistoryMaxBytes) { Move-Item -LiteralPath $path -Destination "$path.1" -Force -ErrorAction Stop }
        } catch { $null = $_ }
        # Two runs can write at the same moment; a short retry covers a sharing violation, and a third failure is counted, not raised.
        for ($try = 1; $true; $try++) {
            try { [System.IO.File]::AppendAllText($path, $text, (New-Object System.Text.UTF8Encoding($false))); break } catch { if ($try -ge 3) { throw }; Start-Sleep -Milliseconds 25 }
        }
    } catch {
        $Script:JqitSuiteLockHistoryFailures = [int]$Script:JqitSuiteLockHistoryFailures + 1
    }
}

function Get-JqitSuiteLockHeldReason {
    # The ONE wording of "the suite lock is held", for a state Get-JqitSuiteLockState read as held. Enter-JqitSelftestLock refuses with it, and so does the
    # early check (Get-JqitLockFirstRefusal) - the holder's name, suite and pid, and the time it took the lock, which is the lock file's own time.
    param([Parameter(Mandatory)]$State, [Parameter(Mandatory)][string]$LockPath)
    # C456: a malformed lock file (none of the five recognised keys present) is named as MALFORMED with its path and first line, never reported
    # as "held by ''" -- the shape that blocked qa29's own leg (supervisor LEARNINGS #348).
    if ($State.Malformed) { return "MALFORMED lock at ${LockPath}: $($State.MalformedFirstLine)" }
    $renderedUntil = Format-JqitLockUntil -UntilUtc $State.Until
    # C686: a record whose `until:` was refused (bare time, unknown shape) says so here, in the same line.
    $untilNote = if ($State.UntilRefusal) { "; until refused: $($State.UntilRefusal)" } else { '' }
    return "suite lock held by '$($State.Owner)' (suite: $($State.Suite), $(Format-JqitLockClaimed -ClaimedUtc $State.ClaimedAtUtc), $renderedUntil, pid: $($State.Pid))$untilNote"
}

function Enter-JqitSelftestLock {
    # Claims the lock unless it is already held and not expired. -Force claims regardless (a
    # forced-past claim is reported by the caller, never silent) -- writing OVER a held lock rather
    # than deleting it first, so the file's mtime always reflects the CURRENT claim.
    param(
        [Parameter(Mandatory)][string]$Owner, [Parameter(Mandatory)][string]$Suite,
        [int]$MinutesUntil = 45, [string]$LockPath = $JqitSuiteLockPath, [switch]$Force,
        [string]$Asked = '', [Nullable[double]]$FreeMemoryGB
    )
    $prior = $null
    $forcedOver = $null
    if ($Force) { try { $forcedState = Get-JqitSuiteLockState -LockPath $LockPath; if ($forcedState.Held) { $forcedOver = $forcedState } } catch { $null = $_ } }
    if (-not $Force) {
        $state = Get-JqitSuiteLockState -LockPath $LockPath
        if ($state.Held) {
            # C456: a malformed lock is named as MALFORMED (see Get-JqitSuiteLockHeldReason), never reported as "held by ''".
            return [PSCustomObject]@{ Claimed = $false; Reason = (Get-JqitSuiteLockHeldReason -State $state -LockPath $LockPath) }
        }
    }
    # C987: a lock whose holder is gone (dead pid) or replaced (the pid now belongs to another process) is
    # taken here, at once, and ONE line names the stale holder -- never a silent overwrite.
    $staleNote = $null
    if (-not $Force) {
        $prior = Get-JqitSuiteLockState -LockPath $LockPath
        if ($prior.PidGone -or $prior.PidReused) {
            $why = if ($prior.PidReused) { 'its pid now belongs to another process (reused)' } else { 'its holder process is gone' }
            $staleNote = "took over a stale suite lock from '$($prior.Owner)' (suite: $($prior.Suite), pid $($prior.Pid)): $why"
            Write-Host $staleNote
        }
    }
    $until = (Get-Date).ToUniversalTime().AddMinutes($MinutesUntil).ToString('o')
    $dir = Split-Path -Parent $LockPath
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    # Ascii, not utf8NoBOM: the latter is a pwsh-7-only encoding name and 5.1's -Encoding UTF8 always
    # writes a BOM. The content here (owner/suite names, an ISO timestamp, a pid) is always plain
    # ASCII, so Ascii is the one encoding both engines agree on.
    #
    # `pid:` is the CURRENT process's own OS process id ($PID, the automatic variable) -- always
    # recorded, independent of whatever human-readable string the caller passed as -Owner. It is what
    # lets Get-JqitSuiteLockState tell a genuinely crashed owner apart from one still legitimately
    # running, which the owner STRING alone cannot do (a caller may pass a name with no pid in it).
    #
    # C987: `job:` is the CI job identity (Get-JqitCiJobId), present only on a CI run. A pid is told from a reused one by the lock file's
    # own mtime (the claim time), so no start time is written.
    $lockText = "owner: $Owner`nsuite: $Suite`nuntil: $until`npid: $PID`n"
    $jobId = Get-JqitCiJobId
    if ($jobId) { $lockText += "job: $jobId`n" }
    $lockText | Set-Content -LiteralPath $LockPath -Encoding ascii
    # The history line is written after the claim, so it records the decision and never makes it. A reclaim covers a holder that is gone
    # (dead or reused pid) and one whose lease ran out; a hand-released (`status: IDLE`) or absent lock is a plain claim.
    $histKind = 'claimed'; $histWhy = ''; $histFrom = $null
    if ($prior -and $prior.Expired -and -not $prior.StatusIdle -and -not $prior.Malformed -and $prior.Owner) {
        $histKind = 'reclaimed-as-stale'; $histFrom = $prior
        $histWhy = if ($prior.PidReused) { 'pid-reused' } elseif ($prior.PidGone) { 'holder-gone' } else { 'lease-expired' }
    } elseif ($forcedOver) { $histFrom = $forcedOver; $histWhy = 'forced-over-holder' }
    $histArgs = @{ Event = $histKind; LockPath = $LockPath; Suite = $Suite; Asked = $Asked; Owner = $Owner; OwnerPid = $PID; Reason = $histWhy }
    if ($histFrom) { $histArgs.HolderPid = $histFrom.Pid; $histArgs.HolderOwner = $histFrom.Owner }
    if ($PSBoundParameters.ContainsKey('FreeMemoryGB')) { $histArgs.FreeMemoryGB = $FreeMemoryGB }
    Write-JqitSuiteLockHistory @histArgs
    return [PSCustomObject]@{ Claimed = $true; StaleNote = $staleNote }
}

function Exit-JqitSelftestLock {
    # Releases the lock ONLY if this owner still holds it -- never clears a claim another suite took
    # after ours expired and was reclaimed. Safe to call unconditionally on every exit path, including
    # from a `trap`, because an absent or foreign-owned lock is simply a no-op.
    #
    # C670 item 5 (measured incident, 2026-09-18: the suite lock held w359's hand-written markdown
    # note, readycheck's own structured owner:/suite:/until:/pid: block replaced it, then the FILE WAS
    # DELETED while w354's selftest -- pid 57300 -- was still running, and w359 nearly started a COM
    # run on top of it). Owner-STRING equality alone let a foreign process release a genuinely live
    # holder's lock: two callers can share the identical -Owner text (a fixed $env:JQIT_SELFTEST_OWNER
    # reused across retries, or a hand-typed name that happens to match another caller's), and Owner
    # equality alone said nothing about whether THIS process is the one that actually holds it.
    # -CallerPid (default $PID, the real automatic variable) must ALSO match the lock's own recorded
    # `pid:` before release -- the same one-layer-stricter rule Invoke-JqitHeavyRunLock's own
    # -Action Release already applies (its own doc comment: "ONLY when this process's own $PID is the
    # one recorded on it"). A lock with NO recorded pid at all (an older writer, or a hand-written note
    # with none of the five structured fields) has nothing to compare a pid against, so it keeps the
    # pre-existing Owner-only rule rather than refusing a release nothing can prove wrong.
    param([Parameter(Mandatory)][string]$Owner, [string]$LockPath = $JqitSuiteLockPath, [int]$CallerPid = $PID)
    if (-not (Test-Path -LiteralPath $LockPath)) { return }
    $state = Get-JqitSuiteLockState -LockPath $LockPath
    if ($state.Owner -ne $Owner) { return }
    if ($state.Pid -and $state.Pid -ne $CallerPid) { return }
    $heldSeconds = $null
    try { $heldSeconds = [math]::Round(((Get-Date).ToUniversalTime() - (Get-Item -LiteralPath $LockPath).LastWriteTimeUtc).TotalSeconds, 1) } catch { $null = $_ }
    Remove-Item -LiteralPath $LockPath -Force -ErrorAction SilentlyContinue
    Write-JqitSuiteLockHistory -Event 'released' -LockPath $LockPath -Suite $state.Suite -Owner $Owner -OwnerPid $state.Pid -HeldSeconds $heldSeconds -FreeMemoryGB $null
}

function Exit-JqitSuiteLockOfRun {
    # N-scoped-run-releases-own-lock (Haiku pilot rung 2; w08's side finding on #2172): a suite run releases the suite lock it claimed ITSELF at exit.
    # A scoped -Block run claimed it in Request-JqitSelftestGuard, and before this it left the lock file behind (its pid gone, so the next claimant took it over as stale).
    # An INHERITED claim (the wrapper's, D-L43/D-L46) is never released here: the wrapper owns it. A refused or absent guard released nothing, so nothing is released.
    param($Guard, [string]$Owner)
    if ($null -eq $Guard -or -not $Guard.Allowed) { return }
    if ($Guard.Inherited) { return }
    if (-not $Guard.LockPath) { return }
    Exit-JqitSelftestLock -Owner $Owner -LockPath $Guard.LockPath
}
function Release-JqitSuiteLock {
    # C277: the HAND release convention -- for a person (or a script that wants the lock file to
    # remain on disk as a visible record, rather than disappearing the way Exit-JqitSelftestLock's
    # Remove-Item does) to mark a lock free without deleting it. Writes `status: IDLE` as its own line
    # so Get-JqitSuiteLockState reads the file as free on the very next call, whatever the mtime says.
    # C670 item 5: same PID-checked ownership guard as Exit-JqitSelftestLock above -- a foreign-owned,
    # foreign-pid'd, or already-absent lock is a no-op. See that function's own header for the
    # measured incident this closes.
    param([Parameter(Mandatory)][string]$Owner, [string]$LockPath = $JqitSuiteLockPath, [int]$CallerPid = $PID)
    if (-not (Test-Path -LiteralPath $LockPath)) { return }
    $state = Get-JqitSuiteLockState -LockPath $LockPath
    if ($state.Owner -ne $Owner) { return }
    if ($state.Pid -and $state.Pid -ne $CallerPid) { return }
    $text = Get-Content -LiteralPath $LockPath -Raw
    if ($text -match '(?m)^status:\s*.+$') {
        $text = $text -replace '(?m)^status:\s*.+$', 'status: IDLE'
    } else {
        if ($text -and -not $text.EndsWith("`n")) { $text += "`n" }
        $text += "status: IDLE`n"
    }
    $heldSeconds = $null
    try { $heldSeconds = [math]::Round(((Get-Date).ToUniversalTime() - (Get-Item -LiteralPath $LockPath).LastWriteTimeUtc).TotalSeconds, 1) } catch { $null = $_ }
    $text | Set-Content -LiteralPath $LockPath -Encoding ascii
    Write-JqitSuiteLockHistory -Event 'released' -LockPath $LockPath -Suite $state.Suite -Owner $Owner -OwnerPid $state.Pid -HeldSeconds $heldSeconds -Reason 'hand-release' -FreeMemoryGB $null
}

function Wait-JqitSuiteLock {
    # N-wait-suite-lock-function (Haiku pilot rung 2): a lane waits for the suite lock INSIDE this one call, never with a loop of tool calls.
    # w33 measured the loop: 230,866 context tokens and USD 2.49 for one lane, ten times the day's typical lane.
    # The poll loop prints nothing. It returns one object:
    #   Acquired      $true with the lock taken by -Holder, $false at the timeout.
    #   WaitedSeconds whole seconds spent waiting (0 when the lock was free at once).
    #   HeldBy        -Holder when Acquired; otherwise the live holder that blocked us, named, never taken over.
    #   StaleNote     the one line Enter-JqitSelftestLock writes when it takes over a stale lock (holder pid gone), else $null.
    # Enter-JqitSelftestLock is called WITHOUT -Force, so a live holder's lock is refused and only retried: it is never removed here.
    # -TimeoutMinutes is a double so a fixture can wait a few seconds (0.05 = 3 s).
    param(
        [Parameter(Mandatory)][string]$Holder,
        [string]$Suite = 'lane-wait',
        [double]$TimeoutMinutes = 20,
        [double]$PollSeconds = 15,
        [int]$MinutesUntil = 45,
        [string]$LockPath = $JqitSuiteLockPath
    )
    $started = Get-Date
    $deadline = $started.AddMinutes($TimeoutMinutes)
    while ($true) {
        $claim = Enter-JqitSelftestLock -Owner $Holder -Suite $Suite -MinutesUntil $MinutesUntil -LockPath $LockPath -Asked $Suite -FreeMemoryGB $null
        $waited = [int][math]::Round(((Get-Date) - $started).TotalSeconds)
        if ($claim.Claimed) {
            return [PSCustomObject]@{ Acquired = $true; WaitedSeconds = $waited; HeldBy = $Holder; StaleNote = $claim.StaleNote }
        }
        if ((Get-Date) -ge $deadline) {
            # a malformed lock has no owner to name, so its refusal line stands in for the holder
            $state = Get-JqitSuiteLockState -LockPath $LockPath
            $heldBy = if ($state.Owner) { $state.Owner } else { $claim.Reason }
            # One refusal line per wait (the poll loop above is not logged), naming the holder that blocked it.
            Write-JqitSuiteLockHistory -Event 'refused' -LockPath $LockPath -Suite $Suite -Asked $Suite -Owner $Holder -OwnerPid $PID -HolderPid $state.Pid -HolderOwner ([string]$state.Owner) -Reason 'wait-timeout'
            return [PSCustomObject]@{ Acquired = $false; WaitedSeconds = $waited; HeldBy = $heldBy; StaleNote = $null }
        }
        Start-Sleep -Milliseconds ([int]($PollSeconds * 1000))
    }
}

function Invoke-JqitWithSuiteLock {
    # N-wait-suite-lock-function (Haiku pilot rung 2): waits for the suite lock with Wait-JqitSuiteLock, runs -ScriptBlock once the lock is ours,
    # and releases it in `finally`, so a block that throws still frees the lock for the next lane. At the timeout it throws ONE line naming the
    # live holder and runs nothing: the pilot's stop-and-relaunch rule (the lane writes a handoff and stops; it does not poll).
    # Lead ruling D-L46: -LockClass is REQUIRED (heavy or light, the suite's own vocabulary) and picks the lock file the suite reads for the same block.
    # -LockPath stays only as a fixture override (a temp file); production callers pass -LockClass alone.
    param(
        [Parameter(Mandatory)][scriptblock]$ScriptBlock,
        [Parameter(Mandatory)][ValidateSet('heavy', 'light')][string]$LockClass,
        [string]$Holder = "lane-pid-$PID",
        [double]$TimeoutMinutes = 20,
        [double]$PollSeconds = 15,
        [string]$Suite = 'lane-wait',
        [string]$LockPath
    )
    if (-not $PSBoundParameters.ContainsKey('LockPath')) {
        $LockPath = if ($LockClass -eq 'light') { $JqitSuiteLockPathLight } else { $JqitSuiteLockPath }
    }
    $wait = Wait-JqitSuiteLock -Holder $Holder -Suite $Suite -TimeoutMinutes $TimeoutMinutes -PollSeconds $PollSeconds -LockPath $LockPath
    if (-not $wait.Acquired) {
        $minutes = [int][math]::Round($wait.WaitedSeconds / 60)
        throw "suite lock held by $($wait.HeldBy) for $minutes min - stop with a handoff"
    }
    try {
        # N-suite-lock-inherited-claim (D-L43): the claim is ours, so a suite this block runs inherits it. $PID is the pid Enter wrote into the lock file.
        $env:JQIT_SUITE_LOCK_HOLDER_PID = [string]$PID
        & $ScriptBlock
    } finally {
        Remove-Item Env:JQIT_SUITE_LOCK_HOLDER_PID -ErrorAction SilentlyContinue
        Exit-JqitSelftestLock -Owner $Holder -LockPath $LockPath
    }
}

function Release-JqitSuiteLocksOfJob {
    # C987: the final `if: always()` step of a CI job calls this. It frees a suite lock of THIS job whose holder is proven DEAD (its pid is gone,
    # or now belongs to another process) the moment the job ends, instead of leaving it for the next claimant to take over. That is all it
    # covers. It does NOT cover a LIVE holder: a runner that lost communication keeps its suite running after GitHub closes the job, and the
    # jobs C987 was first briefed against were refused by exactly that - C1016's bounded wait (ci/run-suite.ps1) and C982's folder guard
    # (#1723) handle it, never this step. It releases ONLY a lock whose `job:` line equals this job's identity -- never another job's lock,
    # and never a lock with no `job:` line (a person's own run, or an older writer). The step is a separate process from the selftest that
    # claimed the lock, so the holder's pid is not the step's own pid and cannot be the match: the job identity GitHub sets is. A live holder's
    # lock is kept, with one line naming it. An empty identity (a run off CI) releases nothing. Returns the path of each lock it released.
    param([string]$JobId = (Get-JqitCiJobId), [string[]]$LockPath = @($JqitSuiteLockPath, $JqitSuiteLockPathLight))
    if (-not $JobId) { return }
    foreach ($path in $LockPath) {
        if (-not (Test-Path -LiteralPath $path)) { continue }
        $text = Get-Content -LiteralPath $path -Raw -Encoding UTF8
        $lockJob = if ($text -match '(?m)^job:\s*(.+)$') { $Matches[1].Trim() } else { '' }
        if (-not $lockJob) { continue }
        if ($lockJob -ne $JobId) { continue }
        # A live holder's lock is NEVER released here: a claimant that outlives a cancel or a step timeout
        # keeps its lock mid-run, and the next job's suite would otherwise run beside it. Only a holder
        # proven dead (pid gone, or the pid now another process: it started after the claim) is freed.
        $c987LockState = Get-JqitSuiteLockState -LockPath $path
        if (-not ($c987LockState.PidGone -or $c987LockState.PidReused)) {
            $c987Lease = if ($c987LockState.Until) { Format-JqitLockUntil -UntilUtc $c987LockState.Until } else { 'until: unknown' }
            Write-Host "kept the suite lock of job $JobId, its holder is still live: $path (holder '$($c987LockState.Owner)', pid $($c987LockState.Pid), claimed $((Get-Item -LiteralPath $path).LastWriteTimeUtc.ToString('o')), $c987Lease)"
            continue
        }
        $c987HeldSeconds = $null
        try { $c987HeldSeconds = [math]::Round(((Get-Date).ToUniversalTime() - (Get-Item -LiteralPath $path).LastWriteTimeUtc).TotalSeconds, 1) } catch { $null = $_ }
        Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
        Write-JqitSuiteLockHistory -Event 'reclaimed-as-stale' -LockPath $path -Suite $c987LockState.Suite -Owner $c987LockState.Owner -OwnerPid $c987LockState.Pid -HeldSeconds $c987HeldSeconds -Reason 'ci-job-end-holder-gone'
        Write-Host "released the suite lock this job held: $path (job $JobId)"
        $path
    }
}

# ---- C1092: the heavy-run lock's wait queue -------------------------------------------------------------------------------
# C1016 made a second heavy suite WAIT for the machine-wide lock, but gave the waiters no order: whoever polled first after the holder let go
# won, so a waiter could starve behind newer arrivals. A waiter now takes a TICKET on its first refusal - one small file in a folder beside the lock
# (<lock>.queue), named by the UTC tick it was taken at and its pid - and starts only when no live ticket sorts below its own and the lock is free.
# A run that finds tickets already there joins the back instead of starting, so a late arrival never jumps the queue. The folder is swept the way the
# lock is: a ticket whose process is gone, or is now another process (it started after the ticket was written), or that is older than three hours, is
# removed and never waited behind. The ticket is written under another name and renamed into place, so a reader never sees half a ticket.

function Get-JqitLockTicketDir {
    param([string]$LockPath = $JqitSuiteLockPath)
    return "$LockPath.queue"
}

function New-JqitLockTicket {
    # Takes a place in the queue for the lock at -LockPath. Returns { Path; Name; Owner; Pid }. -CallerPid is for a selftest (default: this process).
    param([Parameter(Mandatory)][string]$Owner, [string]$Suite = '', [string]$LockPath = $JqitSuiteLockPath, [int]$CallerPid = $PID)
    $dir = Get-JqitLockTicketDir -LockPath $LockPath
    if (-not (Test-Path -LiteralPath $dir)) { $null = New-Item -ItemType Directory -Path $dir -Force }
    $name = '{0:D19}-{1:D8}.ticket' -f [DateTime]::UtcNow.Ticks, $CallerPid
    $path = Join-Path $dir $name
    $tmp = "$path.tmp"
    "owner: $Owner`nsuite: $Suite`npid: $CallerPid`n" | Set-Content -LiteralPath $tmp -Encoding ascii
    Move-Item -LiteralPath $tmp -Destination $path -Force
    return [PSCustomObject]@{ Path = $path; Name = $name; Owner = $Owner; Pid = $CallerPid }
}

function Get-JqitLockQueue {
    # The LIVE tickets for the lock, lowest (earliest taken) first; a stale one is removed on the way and one line says so. -NowUtc is injectable.
    param([string]$LockPath = $JqitSuiteLockPath, $NowUtc, [int]$MaxAgeMinutes = 180)
    $dir = Get-JqitLockTicketDir -LockPath $LockPath
    if (-not (Test-Path -LiteralPath $dir)) { return @() }
    $nowUtc = if ($null -ne $NowUtc) { $NowUtc } else { (Get-Date).ToUniversalTime() }
    $names = @(Get-ChildItem -LiteralPath $dir -Filter '*.ticket' -File -ErrorAction SilentlyContinue | ForEach-Object { $_.Name })
    [Array]::Sort($names, [StringComparer]::Ordinal)   # a fixed-width tick then the pid: the same order on both engines (Sort-Object is not stable on 5.1)
    $live = @()
    foreach ($n in $names) {
        $p = Join-Path $dir $n
        $text = ''
        $mtime = $nowUtc
        try { $text = [System.IO.File]::ReadAllText($p); $mtime = (Get-Item -LiteralPath $p).LastWriteTimeUtc } catch { continue }   # taken or removed under us: not ours to judge
        $owner = if ($text -match '(?m)^owner:\s*(.+)$') { $Matches[1].Trim() } else { '' }
        $suite = if ($text -match '(?m)^suite:\s*(.*)$') { $Matches[1].Trim() } else { '' }
        $tPid = if ($text -match '(?m)^pid:\s*(\d+)\s*$') { [int]$Matches[1] } else { 0 }
        $why = ''
        if ($tPid -le 0) { $why = 'it names no process' }
        else {
            $proc = $null
            try { $proc = Get-Process -Id $tPid -ErrorAction Stop } catch { $why = 'its process is gone' }
            if (-not $why -and $proc) {
                # the same reused-pid rule as the lock's own: a process that started after the ticket was written cannot be the one that wrote it
                try { if ($proc.StartTime.ToUniversalTime() -gt $mtime.AddSeconds(2)) { $why = 'its pid now belongs to another process (reused)' } } catch { $null = $_ }
            }
        }
        if (-not $why -and ($nowUtc - $mtime).TotalMinutes -gt $MaxAgeMinutes) { $why = "it is older than $MaxAgeMinutes minutes" }
        if ($why) {
            Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
            Write-Host "swept a stale lock-queue ticket of '$owner' (suite: $suite, pid $tPid): $why"
            continue
        }
        $live += [PSCustomObject]@{ Name = $n; Path = $p; Owner = $owner; Suite = $suite; Pid = $tPid }
    }
    return $live
}

function Test-JqitLockTicketTurn {
    # True when no live ticket sorts below -Ticket's: it is the lowest, so it is its turn once the lock is free.
    param([Parameter(Mandatory)]$Ticket, [string]$LockPath = $JqitSuiteLockPath, $NowUtc)
    foreach ($t in @(Get-JqitLockQueue -LockPath $LockPath -NowUtc $NowUtc)) {
        if ([string]::CompareOrdinal([string]$t.Name, [string]$Ticket.Name) -lt 0) { return $false }
    }
    return $true
}

function Remove-JqitLockTicket {
    # Gives the place back; safe to call on every exit path, a ticket already gone is a no-op.
    param($Ticket)
    if ($Ticket -and $Ticket.Path) { Remove-Item -LiteralPath ([string]$Ticket.Path) -Force -ErrorAction SilentlyContinue }
}

# ---- C288: -Force is never silent -- log who forced, and why, at the point it actually bypasses ---

$JqitSuiteLockForceLogPath = Join-Path $HOME '.claude/otel-metrics/suite-lock-force.jsonl'

function Get-JqitSelftestForceParentClaudeInfo {
    # Walks the process ancestry from $PID looking for the nearest ancestor `claude.exe`, if any --
    # this suite most often runs as a pwsh child of a claude.exe worker/session, but also runs bare
    # from a human's own terminal with no claude.exe ancestor at all, which is not an error here.
    # Own copy of worker-lifecycle.ps1's ancestor-walk shape (Get-JqitCallerAncestorPids) -- this
    # file is dot-sourced early by every heavy suite and stays free of that file's own dependency
    # chain. -ProcessTable lets a selftest drive the walk from a fixture with no WMI call at all,
    # same reasoning worker-lifecycle.ps1's own doc comment gives for its version: ten per-pid
    # `Get-CimInstance -Filter` round-trips cost ~9 seconds measured live; one bulk query walked in
    # memory does not.
    param([int]$StartPid = $PID, [int]$MaxDepth = 10, $ProcessTable)
    if (-not $ProcessTable) {
        $ProcessTable = @{}
        try {
            foreach ($p in (Get-CimInstance Win32_Process -ErrorAction SilentlyContinue)) {
                if ($p.ProcessId) {
                    $ProcessTable[[int]$p.ProcessId] = [pscustomobject]@{
                        Parent = [int]$p.ParentProcessId; Name = [string]$p.Name; CommandLine = [string]$p.CommandLine
                    }
                }
            }
        } catch {}
    }
    $current = $StartPid
    $depth = 0
    $visited = @{}
    while ($current -and $depth -lt $MaxDepth -and -not $visited.ContainsKey($current)) {
        $visited[$current] = $true
        if (-not $ProcessTable.ContainsKey($current)) { break }
        $info = $ProcessTable[$current]
        if ($info.Name -ieq 'claude.exe') {
            $sessionId = $null
            if ($info.CommandLine -match '--session-id\s+(\S+)') { $sessionId = $Matches[1] }
            return [pscustomobject]@{ Found = $true; Pid = $current; SessionId = $sessionId }
        }
        $current = $info.Parent
        $depth++
    }
    return [pscustomobject]@{ Found = $false; Pid = $null; SessionId = $null }
}

<#
.SYNOPSIS
C315b: resolves the CALLING session's own role (worker, qa, helper or supervisor), so
Request-JqitSelftestGuard can tell a worker's own -Force apart from the seat's.

.DESCRIPTION
Walks the process ancestry to the nearest claude.exe (Get-JqitSelftestForceParentClaudeInfo, this
file's own ancestor walk), then matches that session's uuid against a lane record under
~/.claude/session-lanes/*.json. A RAW file read here, never readycheck's own Get-JqitSessionLanes,
since this file is dot-sourced by skills (language, modeltune, qa-pr, supervisor) that do not
otherwise carry a dependency on readycheck's own session-lane.ps1. A null result (no resolvable
ancestor, or no matching lane record, the shape the seat's own interactive window carries) is the
caller's own signal to treat -Force as allowed, same as today.
#>
function Get-JqitSelftestForceCallerRole {
    param(
        [string]$LaneDir = (Join-Path $HOME '.claude/session-lanes'),
        [scriptblock]$ParentClaudeInvoke = { Get-JqitSelftestForceParentClaudeInfo }
    )
    $parent = $ParentClaudeInvoke.Invoke()
    if (-not $parent.Found -or -not $parent.SessionId) { return $null }
    if (-not (Test-Path -LiteralPath $LaneDir)) { return $null }
    foreach ($f in Get-ChildItem -LiteralPath $LaneDir -Filter '*.json' -ErrorAction SilentlyContinue) {
        $rec = $null
        try { $rec = Get-Content -LiteralPath $f.FullName -Raw -ErrorAction Stop | ConvertFrom-Json } catch { continue }
        if ($rec.uuid -eq $parent.SessionId) { return [string]$rec.role }
    }
    return $null
}

function Write-JqitSuiteLockForceLog {
    # C288: -Force's own act of bypassing the memory floor and/or the suite lock is never silent --
    # appends ONE JSON line naming who forced, what was overridden, and (if given) why. Called once
    # per Request-JqitSelftestGuard invocation that actually bypassed something -- never once per
    # overridden thing, so a run that overrode BOTH the floor and the lock still logs a single row.
    param(
        [string]$LockHolder,
        [Nullable[double]]$FreeMemoryGB,
        [string]$Reason,
        [string]$LogPath = $JqitSuiteLockForceLogPath,
        [scriptblock]$ParentClaudeInvoke = { Get-JqitSelftestForceParentClaudeInfo }
    )
    $parent = $ParentClaudeInvoke.Invoke()
    $row = [ordered]@{
        ts              = (Get-Date).ToUniversalTime().ToString('o')
        pid             = $PID
        parentClaudePid = $(if ($parent.Found) { $parent.Pid } else { $null })
        parentSessionId = $(if ($parent.Found) { $parent.SessionId } else { $null })
        lockHolder      = $LockHolder
        freeMemoryGB    = $FreeMemoryGB
        reason          = $Reason
    }
    $json = ($row | ConvertTo-Json -Compress)
    $dir = Split-Path -Parent $LogPath
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    Add-Content -LiteralPath $LogPath -Value $json -Encoding utf8
    return $json
}

# ---- N-delta-real-worker-local-runs (ruling 48): a worker runs only the blocks it touched --------------
#
# A session whose lane record is a worker, qa or helper may run a SCOPED readycheck selftest (-Block <ids>, or -Component <id> for one
# component), under five minutes, and never queues on a suite lock. A -Full run, a run that selects more than one component (a sweep),
# a run past five minutes and a wait on the lock are refused with the one line below. The seat (role supervisor), a person at the keyboard
# and CI (no resolvable lane record) keep every switch. The estate-wide sweep blocks the brief template names ($JqitRuling48SweepBlockIds)
# do not count toward the component total: they are the guard against a new file or fixture and stay runnable.
$JqitRuling48Line = 'ruling 48: a worker runs only the selftest blocks it touched (one component, under five minutes, never -Full, never a wait on the suite lock) - push and read the PR''s checks'
$JqitRuling48Roles = @('worker', 'qa', 'helper')
$JqitRuling48Minutes = 5
$JqitRuling48SweepBlockIds = @('C664~3', 'C519~2', 'C774g', 'C651', 'C360')

function Get-JqitRuling48Verdict {
    # Pure: -Role is the caller's lane role (Get-JqitSelftestForceCallerRole; $null for the seat's own window and for CI), -Scoped says the run
    # was a -Component / -Block run, -Primary the blocks the run was asked for (objects with Id and Component). A sweep block does not count.
    param([string]$Role, [bool]$Scoped, $Primary = @())
    $allowed = [pscustomobject]@{ Refused = $false; Reason = ''; Worker = ($Role -in $JqitRuling48Roles) }
    if ($Role -notin $JqitRuling48Roles) { return $allowed }
    if (-not $Scoped) { return [pscustomobject]@{ Refused = $true; Reason = "$JqitRuling48Line (-Full, or a run with no -Block / -Component, is the whole suite)"; Worker = $true } }
    $count = @(@($Primary | Where-Object { $_.Id -notin $JqitRuling48SweepBlockIds } | ForEach-Object { $_.Component }) | Select-Object -Unique).Count
    if ($count -gt 1) { return [pscustomobject]@{ Refused = $true; Reason = "$JqitRuling48Line ($count components selected - that is a sweep)"; Worker = $true } }
    return $allowed
}

function Test-JqitRuling48Overrun {
    # True when the clock has passed a worker's five-minute deadline ($DeadlineTicks 0 means no deadline: the seat, a person, CI).
    param([long]$DeadlineTicks, [long]$NowTicks = [datetime]::UtcNow.Ticks)
    return ($DeadlineTicks -gt 0 -and $NowTicks -gt $DeadlineTicks)
}

function Get-JqitRuling48LockWaitMinutes {
    # How long a caller waits for the machine-wide heavy / light run lock: a worker never queues (0), everyone else keeps the 20 minutes.
    param([string]$Role)
    if ($Role -in $JqitRuling48Roles) { return 0 }
    return 20
}

function Get-JqitSuiteGuardRefusalText {
    # The ONE wording of a held-suite-lock refusal, read by Request-JqitSelftestGuard and by the early check below - so the line a caller reads
    # is the same wherever in the run the lock was found held.
    param([Parameter(Mandatory)][string]$Reason)
    return "refused: $Reason -- one heavy suite at a time machine-wide (Workforce Standard v1.11, governance #241). Pass -Force to override."
}

function Get-JqitHeavyRunHolderDesc {
    # The holder of the machine-wide heavy-run lock as one phrase: its name, its pid and when it took the lock (startedAt, as written on the lock).
    param([Parameter(Mandatory)]$State)
    return "'$($State.Holder)' (pid $($State.Pid), started $($State.StartedAt))"
}

function Get-JqitLockFirstRefusal {
    <#
    The lock check as the FIRST act of a scoped selftest run, before the launcher picks its blocks (a ~9 s parse of the 22 MB suite) and before
    any fixture is built. A read only - it claims nothing and writes nothing but one history row on a refusal - so the guard that follows still decides
    every claim exactly as before; a refusal here is the refusal the guard would have given, found earlier. Returns Refused and Reason.

    It refuses ONLY where the guard would refuse at once:
      - the per-suite lock is held by a live holder (and is not the run's own wrapper's claim, left to the guard to inherit);
      - the machine-wide lock is held and the caller is a worker, qa or helper (ruling 48: they never wait on it).
    A -Force run, a caller who waits on the machine-wide lock (the seat, a person, CI) and a lock whose holder is gone are all left to the guard, so
    no bypass is added or widened and no caller's retry or wait changes.
    #>
    param(
        [Parameter(Mandatory)][string]$Suite, [Parameter(Mandatory)][string]$Owner,
        [string]$Role, [switch]$Force, [string]$Asked = '',
        [string]$SuiteLockPath, [string]$HeavyRunLockPath, [string]$HolderPidEnv = $env:JQIT_SUITE_LOCK_HOLDER_PID,
        [Nullable[double]]$FreeMemoryGB
    )
    $none = [pscustomobject]@{ Refused = $false; Reason = '' }
    if ($Force) { return $none }
    $light = ((Get-JqitSuiteClass -Suite $Suite) -eq 'light')
    if (-not $PSBoundParameters.ContainsKey('SuiteLockPath')) { $SuiteLockPath = if ($light) { $JqitSuiteLockPathLight } else { $JqitSuiteLockPath } }
    if (-not $PSBoundParameters.ContainsKey('HeavyRunLockPath')) { $HeavyRunLockPath = if ($light) { $JqitLightRunLockPath } else { $JqitHeavyRunLockPath } }
    $state = Get-JqitSuiteLockState -LockPath $SuiteLockPath
    if ($state.Held) {
        # A lock held by the run's own wrapper is inherited by the guard (it proves descent from the holder); not decided here.
        if (-not $state.Malformed -and -not [string]::IsNullOrWhiteSpace($HolderPidEnv)) { return $none }
        $historyArgs = @{ Event = 'refused'; LockPath = $SuiteLockPath; Suite = $Suite; Asked = $Asked; Owner = $Owner; OwnerPid = $PID; HolderPid = $state.Pid; HolderOwner = [string]$state.Owner; Reason = $(if ($state.Malformed) { 'malformed-lock' } else { 'held' }) }
        if ($PSBoundParameters.ContainsKey('FreeMemoryGB')) { $historyArgs.FreeMemoryGB = $FreeMemoryGB }
        Write-JqitSuiteLockHistory @historyArgs
        return [pscustomobject]@{ Refused = $true; Reason = (Get-JqitSuiteGuardRefusalText -Reason (Get-JqitSuiteLockHeldReason -State $state -LockPath $SuiteLockPath)) }
    }
    if ($Role -in $JqitRuling48Roles) {
        $heavy = Get-JqitHeavyRunLockState -LockPath $HeavyRunLockPath
        if ($heavy.Held) {
            return [pscustomobject]@{ Refused = $true; Reason = "refused: the machine-wide heavy-run lock is held by $(Get-JqitHeavyRunHolderDesc -State $heavy), and a worker never waits on it (ruling 48)" }
        }
    }
    return $none
}

function Request-JqitSelftestGuard {
    # The combined C160 pre-flight a heavy suite calls before its first assertion: the memory admission
    # rule (K-18 b), then the lock. Both are skippable with -Force, and a forced pass is reported back
    # in ForcedNote so the caller can print it into its OWN capture -- a forced run must never look
    # identical to a clean one.
    #
    # -MemoryClass is the job class the rule admits this run under (memory-admission.json); omitted,
    # the suite decides (Get-JqitSuiteMemoryClass). An admitted run is MEASURED: -MeasureInvoke starts
    # the sampler on this process (default Start-JqitMemoryMeasurement) and its one line lands in
    # -MemoryLogPath. A fixture reading (-FreeMemoryGB) starts no sampler unless -MeasureInvoke is
    # given too, so the guard's own fixtures never write the real log.
    #
    # -FreeMemoryGB overrides the live CIM reading for a test fixture; omitted, it calls
    # Get-JqitFreeMemoryGB itself. A $null reading (off-Windows, or CIM unavailable) never gates --
    # an unknown answer is not evidence of low memory.
    param(
        [Parameter(Mandatory)][string]$Owner, [Parameter(Mandatory)][string]$Suite,
        [string]$MemoryClass, [switch]$Force,
        [Nullable[double]]$FreeMemoryGB, [string]$LockPath,
        [string]$ForceReason, [int]$MinutesUntil = 45, [string]$Asked = '',
        [string]$AdmissionConfigPath = $JqitMemoryAdmissionConfigPath,
        [string]$MemoryLogPath = (Get-JqitMemoryAdmissionLogPath),
        [scriptblock]$MeasureInvoke = { param($Class, $FreeBeforeGB, $What, $Forced) $null = Start-JqitMemoryMeasurement -Class $Class -TargetPid $PID -FreeBeforeGB $FreeBeforeGB -What $What -Forced $Forced -LogPath $MemoryLogPath },
        [scriptblock]$ForceLogInvoke = ${function:Write-JqitSuiteLockForceLog},
        <#
        C315b (w167's own self-report, 14:5x). -Force on the SUITE LOCK is a seat-only act.

        A worker, qa or helper role is refused outright, naming the holder, rather than bypassing
        another session's own heavy run. A supervisor role keeps today's behaviour unchanged, and
        so does no resolvable record at all, the shape the seat's own interactive window carries
        with no claude.exe ancestor to walk.
        #>
        [scriptblock]$CallerRoleInvoke = { Get-JqitSelftestForceCallerRole }
    )
    # C556: -Suite decides the class, and the class decides WHICH suite-lock file this claim uses --
    # only when the caller did not explicitly pin -LockPath itself (a fixture always does, and must
    # keep working against its own path unchanged).
    # K-18 b: a fixture pins its own -FreeMemoryGB or -LockPath (a real call never does); only a real call is measured and logged, unless -MeasureInvoke /
    # -MemoryLogPath is passed too - so the guard's own fixtures never write the real log or start a real sampler.
    $isFixture = ($PSBoundParameters.ContainsKey('FreeMemoryGB') -or $PSBoundParameters.ContainsKey('LockPath'))
    if (-not $PSBoundParameters.ContainsKey('LockPath')) {
        $LockPath = if ((Get-JqitSuiteClass -Suite $Suite) -eq 'light') { $JqitSuiteLockPathLight } else { $JqitSuiteLockPath }
    }
    if (-not $MemoryClass) { $MemoryClass = Get-JqitSuiteMemoryClass -Suite $Suite }
    $free = if ($PSBoundParameters.ContainsKey('FreeMemoryGB')) { $FreeMemoryGB } else { Get-JqitFreeMemoryGB }
    $adm = Test-JqitMemoryAdmission -Class $MemoryClass -FreeMemoryGB $free -ConfigPath $AdmissionConfigPath
    $memLow = (-not $adm.Admitted)
    # A refusal is recorded too (admitted false), unless a fixture reading is in play with no log of its own - the guard's fixtures never write the real log.
    $logLines = ($PSBoundParameters.ContainsKey('MemoryLogPath') -or -not $isFixture)
    if ($memLow -and -not $Force) {
        if ($logLines) { [void](Write-JqitMemoryAdmissionRefusal -Admission $adm -What $Suite -LogPath $MemoryLogPath) }
        return [PSCustomObject]@{ Allowed = $false; Reason = "$($adm.Reason) -- Workforce Standard v1.25 (K-18 b): one memory admission rule, one heavy suite at a time machine-wide. Pass -Force to override." }
    }
    if ($memLow -and $Force) {
        # CICD audit K-18 a: the CICD Standard says the memory admission rule "shall never be forced past by anyone but the seat". The
        # held-lock branch below always carried this refusal; the memory branch did not, so a worker's -Force walked straight past it.
        $floorRole = $CallerRoleInvoke.Invoke()
        if ($floorRole -in @('worker', 'qa', 'helper')) {
            $adm.Reason = "refused: -Force past the memory admission rule is a seat-only act (free: ${free}GB, class '$MemoryClass' budget $($adm.BudgetGB)GB, reserve $($adm.ReserveGB)GB). The seat forces the rule, a worker waits for memory or reports the reading to the seat."
            if ($logLines) { [void](Write-JqitMemoryAdmissionRefusal -Admission $adm -What $Suite -LogPath $MemoryLogPath) }
            return [PSCustomObject]@{
                Allowed = $false
                Reason  = $adm.Reason
            }
        }
    }
    $preState = Get-JqitSuiteLockState -LockPath $LockPath
    $lockWasHeld = $preState.Held
    if ($Force -and $lockWasHeld) {
        $callerRole = $CallerRoleInvoke.Invoke()
        if ($callerRole -in @('worker', 'qa', 'helper')) {
            # C456: same MALFORMED naming as Enter-JqitSelftestLock above, for the -Force refusal path.
            $holderDesc = if ($preState.Malformed) { "MALFORMED lock at ${LockPath}: $($preState.MalformedFirstLine)" } else { "held by '$($preState.Owner)'" }
            Write-JqitSuiteLockHistory -Event 'refused' -LockPath $LockPath -Suite $Suite -Asked $Asked -Owner $Owner -OwnerPid $PID -HolderPid $preState.Pid -HolderOwner ([string]$preState.Owner) -Reason 'force-seat-only' -FreeMemoryGB $free
            return [PSCustomObject]@{
                Allowed = $false
                Reason  = "refused: -Force on the suite lock is a seat-only act, $holderDesc. The seat forces a lock; a worker never waits on it (ruling 48) - push and read the PR's checks."
            }
        }
    }
    # N-suite-lock-inherited-claim (D-L43): a lock held by OUR wrapper (Invoke-JqitWithSuiteLock, pid in JQIT_SUITE_LOCK_HOLDER_PID) is inherited.
    # The wrapper owns the release, so this run writes no lock and Exit-JqitSelftestLock is then a no-op (its pid check does not match).
    # D-L46: the env var is a hint; this process must also descend from the holder (pid AND start time), read off the live parent chain.
    $inherited = $false
    if ($lockWasHeld -and -not [string]::IsNullOrWhiteSpace($env:JQIT_SUITE_LOCK_HOLDER_PID)) {
        $holderStart = $null
        $holderProc = Get-Process -Id ([int]$preState.Pid) -ErrorAction SilentlyContinue
        if ($holderProc) { try { $holderStart = $holderProc.StartTime } catch { $holderStart = $null } }
        $inherited = Test-JqitSuiteLockInherited -LockState $preState -HolderPidEnv $env:JQIT_SUITE_LOCK_HOLDER_PID -Chain (Get-JqitProcessChain) -LockHolder ([PSCustomObject]@{ Pid = $preState.Pid; StartTime = $holderStart })
    }
    if ($inherited) {
        $lock = [PSCustomObject]@{ Claimed = $true; StaleNote = $null }
        Write-JqitSuiteLockHistory -Event 'inherited' -LockPath $LockPath -Suite $Suite -Asked $Asked -Owner $Owner -OwnerPid $PID -HolderPid $preState.Pid -HolderOwner ([string]$preState.Owner) -FreeMemoryGB $free
    } else {
        $lock = Enter-JqitSelftestLock -Owner $Owner -Suite $Suite -LockPath $LockPath -MinutesUntil $MinutesUntil -Force:$Force -Asked $Asked -FreeMemoryGB $free
    }
    if (-not $lock.Claimed) {
        Write-JqitSuiteLockHistory -Event 'refused' -LockPath $LockPath -Suite $Suite -Asked $Asked -Owner $Owner -OwnerPid $PID -HolderPid $preState.Pid -HolderOwner ([string]$preState.Owner) -Reason $(if ($preState.Malformed) { 'malformed-lock' } else { 'held' }) -FreeMemoryGB $free
        return [PSCustomObject]@{ Allowed = $false; Reason = (Get-JqitSuiteGuardRefusalText -Reason $lock.Reason) }
    }
    $forcedBits = @()
    if ($Force -and $memLow) { $forcedBits += "the memory admission rule (free: ${free}GB, class '$MemoryClass' budget $($adm.BudgetGB)GB, reserve $($adm.ReserveGB)GB)" }
    if ($Force -and $lockWasHeld -and -not $inherited) {
        # C456: same MALFORMED naming, for the ForcedNote summary line.
        $heldDesc = if ($preState.Malformed) { "MALFORMED lock at ${LockPath}: $($preState.MalformedFirstLine)" } else { "held by '$($preState.Owner)'" }
        $forcedBits += "the suite lock (was $heldDesc)"
    }
    $forcedNote = $null
    if ($forcedBits.Count) {
        # ONE log row per call that actually bypassed something, never one per overridden thing.
        $logHolder = if ($lockWasHeld) { $preState.Owner } else { $null }
        $logLine = $ForceLogInvoke.Invoke($logHolder, $free, $ForceReason)
        $forcedNote = '-Force: overrode ' + ($forcedBits -join ' and ') + "`n$logLine"
    }
    # K-18 b: every admitted run is measured -- the sampler watches THIS process's own tree and writes the run's one line when it ends. A
    # fixture reading starts no sampler unless a -MeasureInvoke is passed as well (the guard's own fixtures never write the real log).
    if ($PSBoundParameters.ContainsKey('MeasureInvoke') -or -not $isFixture) {
        try { $null = $MeasureInvoke.Invoke($MemoryClass, $free, $Suite, [bool]($Force -and $memLow)) } catch { }
    }
    return [PSCustomObject]@{ Allowed = $true; ForcedNote = $forcedNote; Inherited = $inherited; LockPath = $LockPath }
}

# ---- C315: a machine-wide lock across DIFFERENT suites of the SAME class ----------------------------
#
# WHY THIS EXISTS, AND WHY IT IS NOT THE SAME THING AS THE C159/C160 LOCK ABOVE. The suite lock above
# ($JqitSuiteLockPath, Request-JqitSelftestGuard) already stops two runs of the SAME lock-aware suite
# colliding -- but only a suite that dot-sources THIS file and calls Request-JqitSelftestGuard ever
# checks it. Measured 2026-09-09 10:54: a Windows PowerShell 5.1 suite leg was OS-killed for low
# memory while OTHER heavy work ran completely UNLOCKED beside it on the same machine -- a different
# suite (or a `-self` run) that never dot-sources this file at all. `Invoke-JqitHeavyRunLock` is an
# ADDITIONAL, machine-wide layer every selftest entry point (readycheck's, language's, hooks',
# diagram's own selftest, and any future one) can claim regardless of which suite-specific lock (if
# any) it also holds -- never a replacement for the lock above, which is untouched by this section.
#
# C556: this was ONE lock file until 2026-09-15 -- every heavy selftest entry point competed for it
# regardless of size, so a 250MB light suite queued behind a 650MB heavy one that was never actually
# a memory risk to it. It is now TWO files, $JqitHeavyRunLockPath (below, unchanged path) and
# $JqitLightRunLockPath, chosen by -Class (see the suite-class section header further up this file for
# the registry that decides which class a suite is). One heavy suite at a time machine-wide, one light
# suite at a time machine-wide, and a light run never waits on a heavy one or vice versa.
#
# NB: NO -Force, EVER (C288 is the general estate rule; this lock is the SPECIFIC case C315 names it
# for), on EITHER file. A bypass flag that lets a caller simply ignore another genuine holder defeats
# the entire point of a machine-wide lock -- the fix for contention is to WAIT (bounded) or investigate
# the real holder, never to `-Force` past it. `(Get-Command Invoke-JqitHeavyRunLock).Parameters.Keys`
# never contains 'Force', and the selftest asserts that positively, not just "nobody happened to pass it".

$JqitHeavyRunLockPath = Join-Path $HOME ".claude/heavy-run$JqitSlotSuffix.lock"
# C556: the `light`-class twin -- same shape, same PID-liveness rule, same bounded wait, same
# pid-only release; see the suite-class section header above for why a light suite needs its own
# file rather than sharing this one (a light run must never queue behind a heavy one, or vice versa).
$JqitLightRunLockPath = Join-Path $HOME ".claude/light-run$JqitSlotSuffix.lock"
# C660: ONE append-only record of every dead-holder reclaim on either lock file, so a claim that
# silently overwrote a stale holder (the exact class this task exists to close - the hand mutex a
# worker broadcast tonight was overwritten once, with no trace of who reclaimed what) always leaves
# a row naming both sides. Never read by the lock state itself; a caller (Claim-JqitHeavyRun, a
# person) reads it directly.
$JqitHeavyRunHistoryPath = Join-Path $HOME '.claude/heavy-run-history.jsonl'

function Add-JqitHeavyRunHistoryRow {
    # C660: appends one JSON line recording a reclaim - never a release or a fresh claim over a
    # genuinely free lock, which are the ordinary path and need no audit trail of their own.
    param(
        [Parameter(Mandatory)][string]$ReclaimedHolder, [Parameter(Mandatory)][int]$ReclaimedPid,
        [string]$ReclaimedKind, [Parameter(Mandatory)][string]$NewHolder, [Parameter(Mandatory)][int]$NewPid,
        [string]$NewKind, [string]$HistoryPath = $JqitHeavyRunHistoryPath
    )
    $row = [ordered]@{
        ts = (Get-Date).ToUniversalTime().ToString('o')
        reclaimedHolder = $ReclaimedHolder; reclaimedPid = $ReclaimedPid; reclaimedKind = $ReclaimedKind
        newHolder = $NewHolder; newPid = $NewPid; newKind = $NewKind
    }
    $dir = Split-Path -Parent $HistoryPath
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    Add-Content -LiteralPath $HistoryPath -Value ($row | ConvertTo-Json -Compress) -Encoding utf8
}

function Get-JqitHeavyRunLockState {
    # Pure given a file: reads the lock's holder/pid/startedAt and says whether it is CURRENTLY held.
    # "Held" is decided on PID LIVENESS ALONE (no `until:`/mtime expiry the way the C159/C160 lock
    # above has) -- the stale-holder rule this lock exists to give: a crashed/killed holder's own
    # process is gone, so its lock is reclaimable ON THE SPOT, never waiting out a window. A lock
    # file with no readable `pid:` line (corrupt, hand-edited, or from an older writer) is judged the
    # same way an unknown answer is judged everywhere else in this file: not evidence of a live
    # holder, so NOT held -- reclaimable rather than wedging every future run forever on a technicality.
    param([string]$LockPath = $JqitHeavyRunLockPath)
    if (-not (Test-Path -LiteralPath $LockPath)) {
        return [PSCustomObject]@{ Held = $false; Holder = $null; Pid = $null; StartedAt = $null; Kind = $null }
    }
    $text = $null
    try { $text = Get-Content -LiteralPath $LockPath -Raw -ErrorAction Stop } catch {
        return [PSCustomObject]@{ Held = $false; Holder = $null; Pid = $null; StartedAt = $null; Kind = $null }
    }
    $holder = if ($text -match '(?m)^holder:\s*(.*)$') { $Matches[1].Trim() } else { '' }
    $pidRaw = if ($text -match '(?m)^pid:\s*(\d+)\s*$') { $Matches[1] } else { '' }
    $startedAt = if ($text -match '(?m)^startedAt:\s*(.+)$') { $Matches[1].Trim() } else { '' }
    # C660: an OPTIONAL field -- every writer before this task never set it, and every such lock file
    # is still read correctly (a $null/empty Kind, never a parse failure).
    $kind = if ($text -match '(?m)^kind:\s*(.+)$') { $Matches[1].Trim() } else { $null }
    $lockPid = $null
    if ($pidRaw) { $lockPid = [int]$pidRaw }
    $pidAlive = $false
    if ($lockPid) {
        try { $null = Get-Process -Id $lockPid -ErrorAction Stop; $pidAlive = $true } catch { $pidAlive = $false }
    }
    return [PSCustomObject]@{ Held = $pidAlive; Holder = $holder; Pid = $lockPid; StartedAt = $startedAt; Kind = $kind }
}

function Invoke-JqitHeavyRunLock {
    <#
    .SYNOPSIS
    C315: acquires or releases the ONE machine-wide heavy-run lock ($JqitHeavyRunLockPath, default
    ~/.claude/heavy-run.lock) that every heavy selftest entry point claims around its own run, so two
    DIFFERENT heavy suites (or a suite and a `-self` run) never compete for memory on the same
    machine unnoticed. Never a `-Force` escape hatch (C288) -- see the section header above.

    C556: -Class picks WHICH of the two lock files this call claims -- `heavy` (default,
    $JqitHeavyRunLockPath) or `light` ($JqitLightRunLockPath). Passing -LockPath explicitly still
    overrides either default, same as before this parameter existed.

    .PARAMETER Action
    'Acquire' (default) blocks -- genuinely waits, never fails fast on first contention -- until the
    lock is free, a dead holder is reclaimed, or -TimeoutMinutes elapses. 'Release' frees the lock,
    but ONLY when this process's own $PID is the one recorded on it -- a caller never releases a lock
    a DIFFERENT process holds, even under the same -Holder name (mirrors Exit-JqitSelftestLock's own
    ownership guard above, one layer stricter: by pid, not just by name). -Class decides which FILE a
    Release targets exactly the same way it decides an Acquire's file, so a light caller's Release
    can never touch the heavy file and vice versa -- there is no cross-class release path at all.

    .PARAMETER Holder
    Free text naming THIS caller -- e.g. "readycheck-selftest", "language-selftest", "qa-pr -self" --
    recorded on the lock file (with this process's pid and start time) so a caller waiting behind it,
    or a person reading the file by hand, can see who is actually running. Mandatory for -Action
    Acquire; ignored for -Action Release (release is judged on pid, never on the name matching).

    .PARAMETER Class
    C556: `heavy` (default) or `light` -- resolves -LockPath to $JqitHeavyRunLockPath or
    $JqitLightRunLockPath respectively, UNLESS the caller passed -LockPath explicitly (a fixture
    always does, and keeps working against its own path unchanged). An entry point names its own
    suite's class via Get-JqitSuiteClass; an unknown suite reads `heavy`, matching this parameter's
    own default -- the two fail-safes agree.

    .PARAMETER TimeoutMinutes / -PollIntervalSeconds
    Bounded wait -- the production default is 20 minutes. -PollIntervalSeconds governs the PRINT
    cadence (the current holder's pid, name, started time and how long it has been held, every 60
    seconds by default while waiting) -- the internal re-check runs roughly once a second regardless,
    so the lock is claimed promptly the moment it frees rather than only on the next print tick. Both
    injectable with real, SHORT values so a selftest can prove the wait genuinely happens without
    actually waiting 20 real minutes.

    .PARAMETER NoLock
    A selftest proving THIS function's own behaviour must be able to bypass the lock entirely --
    without it, the OUTER selftest run that already holds the lock around its own whole body would
    deadlock against the INNER fixture calls this function's own selftest rows make. Never passed by
    a production caller; every real entry point always takes the real lock.
    #>
    [CmdletBinding()]
    param(
        [ValidateSet('Acquire', 'Release')][string]$Action = 'Acquire',
        [string]$Holder,
        [ValidateSet('heavy', 'light')][string]$Class = 'heavy',
        [string]$LockPath,
        [double]$TimeoutMinutes = 20,
        [double]$PollIntervalSeconds = 60,
        [switch]$NoLock,
        # C660: the WINDOWS pid this claim is recorded/released under -- defaults to the calling
        # process's own $PID (every pre-C660 caller's real behaviour, unchanged), but a caller that
        # claims on behalf of a CHILD process it just spawned (Invoke-JqitHeavyRun.ps1) passes that
        # child's own pid instead, so the recorded holder is the process actually doing the work,
        # not the wrapper that started it. Bound to $TargetPid, never $Pid -- PowerShell's own $PID
        # is a READ-ONLY automatic variable (MEASURED: `param([int]$Pid = $PID)` throws "Cannot
        # overwrite variable Pid because it is read-only or constant" the instant the function is
        # called, both engines) -- the [Alias('Pid')] keeps the CALLER-facing `-Pid <n>` surface the
        # brief asks for without ever binding a variable named `$Pid`.
        [Alias('Pid')][int]$TargetPid = $PID,
        # C660: free-text classification written onto the lock (`kind:`) -- selftest/chain/com/
        # pytest/build/other. Purely descriptive; never gates a claim or a release.
        [ValidateSet('selftest', 'chain', 'com', 'pytest', 'build', 'other')][string]$Kind = 'other'
    )
    # C556: -LockPath, when the caller passes it explicitly, always wins -- every existing fixture
    # that pins its own throwaway path keeps working unchanged. Otherwise -Class alone decides the
    # file, for BOTH Acquire and Release, so a light caller's Release can only ever reach the light
    # file and a heavy caller's only the heavy one -- there is no code path that crosses the two.
    if (-not $PSBoundParameters.ContainsKey('LockPath')) {
        $LockPath = if ($Class -eq 'light') { $JqitLightRunLockPath } else { $JqitHeavyRunLockPath }
    }
    if ($NoLock) {
        return [PSCustomObject]@{ Acquired = $true; Released = $true; Bypassed = $true; Reason = $null; WaitedSeconds = 0 }
    }

    if ($Action -eq 'Release') {
        if (-not (Test-Path -LiteralPath $LockPath)) {
            return [PSCustomObject]@{ Released = $true; Reason = 'no lock file present -- nothing to release' }
        }
        $state = Get-JqitHeavyRunLockState -LockPath $LockPath
        if ($state.Pid -ne $TargetPid) {
            return [PSCustomObject]@{ Released = $false; Reason = "the lock is recorded as held by pid $($state.Pid) ('$($state.Holder)'), not the given pid ($TargetPid) -- never releases a lock this call did not itself acquire" }
        }
        Remove-Item -LiteralPath $LockPath -Force -ErrorAction SilentlyContinue
        return [PSCustomObject]@{ Released = $true; Reason = $null }
    }

    if (-not $Holder) { throw "Invoke-JqitHeavyRunLock -Action Acquire requires -Holder." }
    $dir = Split-Path -Parent $LockPath
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }

    $started = Get-Date
    $deadline = $started.AddMinutes($TimeoutMinutes)
    $lastPrint = $started
    while ($true) {
        $state = Get-JqitHeavyRunLockState -LockPath $LockPath
        if (-not $state.Held) {
            # A dead-pid (or absent) holder is reclaimable on the spot: clear whatever is on disk
            # (best-effort -- another waiter may already have cleared it) and attempt an ATOMIC,
            # exclusive create so two callers racing this same instant cannot both believe they won.
            # C660: a genuine PREVIOUS holder (a recorded pid that is no longer alive) is logged to
            # the history file BEFORE the file is cleared -- never for a simply-absent lock, which is
            # the ordinary first-claim path and not a reclaim of anyone's work.
            if ($state.Pid) {
                Add-JqitHeavyRunHistoryRow -ReclaimedHolder $state.Holder -ReclaimedPid $state.Pid -ReclaimedKind $state.Kind `
                    -NewHolder $Holder -NewPid $TargetPid -NewKind $Kind
            }
            Remove-Item -LiteralPath $LockPath -Force -ErrorAction SilentlyContinue
            $content = "holder: $Holder`npid: $TargetPid`nkind: $Kind`nstartedAt: $((Get-Date).ToUniversalTime().ToString('o'))`n"
            $claimed = $false
            try {
                $stream = [System.IO.File]::Open($LockPath, [System.IO.FileMode]::CreateNew, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
                try {
                    $bytes = [System.Text.Encoding]::ASCII.GetBytes($content)
                    $stream.Write($bytes, 0, $bytes.Length)
                } finally { $stream.Dispose() }
                $claimed = $true
            } catch [System.IO.IOException] {
                # Lost the race to another caller's own atomic create between the Test-Path/Held check
                # above and this one -- fall through to the wait below and try again next iteration.
                $claimed = $false
            }
            if ($claimed) {
                return [PSCustomObject]@{ Acquired = $true; Reason = $null; WaitedSeconds = [Math]::Round(((Get-Date) - $started).TotalSeconds, 1) }
            }
        }
        $now = Get-Date
        if ($now -ge $deadline) {
            $refreshed = Get-JqitHeavyRunLockState -LockPath $LockPath
            $holderDesc = if ($refreshed.Held) { Get-JqitHeavyRunHolderDesc -State $refreshed } else { 'unknown' }
            return [PSCustomObject]@{ Acquired = $false; Reason = "timed out after $TimeoutMinutes minute(s) waiting for the heavy-run lock, held by $holderDesc"; WaitedSeconds = [Math]::Round(($now - $started).TotalSeconds, 1) }
        }
        if (($now - $lastPrint).TotalSeconds -ge $PollIntervalSeconds) {
            $refreshed = Get-JqitHeavyRunLockState -LockPath $LockPath
            if ($refreshed.Held) {
                # NB: SAME TRAP task-meter.ps1's ConvertTo-JqitLaneDeclaredAtUtc already documents: a
                # plain `[datetime]` cast of an ISO-8601 'Z' string does not reliably parse as UTC on
                # both engines, and subtracting the wrong Kind silently produces a nonsense (even
                # negative) "held for" figure. RoundtripKind against the invariant culture is the
                # same fix used there.
                $startedUtc = $null
                try { $startedUtc = [datetime]::Parse($refreshed.StartedAt, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind) } catch {}
                $heldDesc = if ($startedUtc) { "held ~$([Math]::Round(((Get-Date).ToUniversalTime() - $startedUtc).TotalMinutes, 1)) min" } else { 'held (unknown duration)' }
                Write-Host "waiting for the heavy-run lock: held by '$($refreshed.Holder)' (pid $($refreshed.Pid)), started $($refreshed.StartedAt), $heldDesc"
            }
            $lastPrint = $now
        }
        $remainingSeconds = [Math]::Max(0.2, [Math]::Min($PollIntervalSeconds, ($deadline - $now).TotalSeconds))
        Start-Sleep -Milliseconds ([Math]::Max(200, [int]([Math]::Min(1.0, $remainingSeconds) * 1000)))
    }
}

# ---- C534b: a quiet-machine gate for assertions that time THIS box, live ---------------------------
#
# WHY THIS EXISTS (qa34, 2026-09-14 23:39, measured on #1237's pwsh 7 record leg): the suite carries
# assertions that time the LIVE machine -- `session-start-total-under-budget` read "the real hooks on
# this box total 217719 ms" while three suites and eight workers ran, turning a clean record leg red
# on a line that is not a verdict on the PR under test. The C418 Part C focus-watcher control is the
# same class (ruled a memory flake 2026-09-12 23:39). A red that depends on what else the box is
# doing right now is not evidence about the tree being tested.

$JqitQuietMachineFreeMemoryFloorGB = 6.0
$JqitQuietMachineCpuCeilingPercent = 40.0

function Get-JqitCpuLoadPercent {
    # Windows-only, like Get-JqitFreeMemoryGB above -- same accepted gap. Win32_Processor's own
    # LoadPercentage is the one CPU reading every Windows box already exposes with no extra sampling
    # window of our own to get wrong; averaged across every logical processor reported. Returns $null
    # (never throws) off Windows, if CIM is unavailable, or if no processor reports a reading.
    try {
        $procs = Get-CimInstance -ClassName Win32_Processor -ErrorAction Stop
        $loads = @($procs | Where-Object { $null -ne $_.LoadPercentage } | ForEach-Object { $_.LoadPercentage })
        if (-not $loads.Count) { return $null }
        return [math]::Round((($loads | Measure-Object -Average).Average), 1)
    } catch { return $null }
}

function Test-JqitQuietMachine {
    <#
    .SYNOPSIS
    C534b: true only when free memory, CPU load and the machine-wide heavy-run lock all say a
    live-timing assertion's own measurement right now would be a verdict on the PR under test, not on
    what else this box is doing.

    .DESCRIPTION
    Quiet = free memory over the floor (default 6 GB) AND CPU load under the ceiling (default 40
    percent) AND the heavy-run lock ($JqitHeavyRunLockPath) is not currently held by a LIVE, OTHER
    process. "Other" matters: readycheck's own selftest.ps1 claims this SAME lock, under its OWN
    pid, before its first assertion ever runs -- Get-JqitHeavyRunLockState reads that live self-held
    claim back as Held=$true, so without excluding the caller's own pid every gated assertion would
    read NOT quiet on every ordinary run, idle box or not (qa36 SEND-BACK, PR #1267: measured live --
    15 GB free, 3 pct CPU, Quiet=$false, "lock held by pid 13920", the running suite's own pid).
    -SelfPid (default $PID) is compared against the lock's own recorded pid; a match reads as no
    holder. Get-JqitHeavyRunLockState still does the dead-pid reclaim this needs for every OTHER
    holder (`Held` there is decided on PID liveness alone), so a stale lock left by a killed holder
    counts as no holder here with no extra work.

    Every live reading is an injectable seam (C394: a suite-harness fixture never reads live machine
    state bare) -- -FreeMemoryGB/-CpuPercent/-LockState override the corresponding live call outright;
    left unbound, each falls back to its own *Invoke scriptblock (the real reader by default, same
    `${function:...}` default-seam shape Request-JqitSelftestGuard's own -ForceLogInvoke already
    uses). A $null memory or CPU reading never gates as NOT quiet -- an unknown answer is not evidence
    the machine is busy, the same convention the memory-floor guard above already carries.

    .PARAMETER FreeMemoryFloorGB / -CpuCeilingPercent
    The two numeric thresholds, overridable per-call for a selftest row that wants to prove the
    comparison itself without leaning on the estate's own current figures.

    .PARAMETER SelfPid
    The calling process's own pid -- defaults to the real $PID, overridable so a selftest row can
    prove the self-exclusion without depending on its own real process id.
    #>
    param(
        [double]$FreeMemoryFloorGB = $JqitQuietMachineFreeMemoryFloorGB,
        [double]$CpuCeilingPercent = $JqitQuietMachineCpuCeilingPercent,
        [AllowNull()][Nullable[double]]$FreeMemoryGB,
        [AllowNull()][Nullable[double]]$CpuPercent,
        $LockState,
        [int]$SelfPid = $PID,
        # C1037: the CI slot this read belongs to. Left unbound, a LIVE read (none of the three readings injected) looks at the environment; a fixture
        # that injects its readings is not a live read and never reads the slot. A slot beside others is not a quiet machine: a timing row reads
        # the load of the slots running next to it, not the tree under test - it skips with 'concurrent slot <n> of <m>', never a silent flake.
        $CiSlot,
        [scriptblock]$FreeMemoryInvoke = ${function:Get-JqitFreeMemoryGB},
        [scriptblock]$CpuInvoke = ${function:Get-JqitCpuLoadPercent},
        [scriptblock]$LockStateInvoke = ${function:Get-JqitHeavyRunLockState}
    )
    $free = if ($PSBoundParameters.ContainsKey('FreeMemoryGB')) { $FreeMemoryGB } else { $FreeMemoryInvoke.Invoke() }
    $cpu = if ($PSBoundParameters.ContainsKey('CpuPercent')) { $CpuPercent } else { $CpuInvoke.Invoke() }
    $lock = if ($PSBoundParameters.ContainsKey('LockState')) { $LockState } else { $LockStateInvoke.Invoke() }

    $memOk = ($null -eq $free) -or ($free -gt $FreeMemoryFloorGB)
    $cpuOk = ($null -eq $cpu) -or ($cpu -lt $CpuCeilingPercent)
    $lockOk = (-not $lock.Held) -or ($lock.Pid -eq $SelfPid)
    $slot = if ($PSBoundParameters.ContainsKey('CiSlot')) { $CiSlot }
        elseif (-not ($PSBoundParameters.ContainsKey('FreeMemoryGB') -or $PSBoundParameters.ContainsKey('CpuPercent') -or $PSBoundParameters.ContainsKey('LockState'))) { Get-JqitCiSlot }
        else { $null }
    $slotOk = (-not $slot) -or (-not $slot.InCi) -or ([int]$slot.Slots -le 1)

    $quiet = $memOk -and $cpuOk -and $lockOk -and $slotOk
    $reasonBits = @()
    if (-not $memOk) { $reasonBits += "free $free GB" }
    if (-not $cpuOk) { $reasonBits += "cpu $cpu pct" }
    if (-not $lockOk) { $reasonBits += "lock held by pid $($lock.Pid)" }
    if (-not $slotOk) { $reasonBits += "concurrent slot $($slot.Number) of $($slot.Slots)" }
    $reason = if ($quiet) { $null } else { 'not a quiet machine - ' + ($reasonBits -join ', ') }
    return [PSCustomObject]@{
        Quiet = $quiet; FreeMemoryGB = $free; CpuPercent = $cpu
        LockHeld = $lock.Held; LockHolderPid = $lock.Pid; Reason = $reason
    }
}
