#
# SubagentStop: Enforce bead lifecycle - work verification
#

$RawInput = [Console]::In.ReadToEnd()
$ParsedInput = $RawInput | ConvertFrom-Json

$AgentTranscript = $ParsedInput.agent_transcript_path
$MainTranscript = $ParsedInput.transcript_path
$AgentId = $ParsedInput.agent_id

if (-not $AgentTranscript -or -not (Test-Path $AgentTranscript)) {
    Write-Output '{"decision":"approve"}'
    exit 0
}

# Extract last assistant text response from last 200 lines of transcript
$TranscriptTail = Get-Content $AgentTranscript -Tail 200
$LastResponse = ''
$ParsedEntries = $TranscriptTail | ForEach-Object {
    try { $_ | ConvertFrom-Json } catch {}
} | Where-Object { $_ -ne $null }

$AssistantTexts = @()
foreach ($Entry in $ParsedEntries) {
    if ($Entry.message -and $Entry.message.role -eq 'assistant' -and $Entry.message.content) {
        foreach ($ContentBlock in $Entry.message.content) {
            if ($ContentBlock.text) {
                $AssistantTexts += $ContentBlock.text
            }
        }
    }
}
if ($AssistantTexts.Count -gt 0) {
    $LastResponse = $AssistantTexts[-1]
}

# === LAYER 1: Extract subagent_type from transcript (fail open) ===
$SubagentType = ''
if ($AgentId -and $MainTranscript -and (Test-Path $MainTranscript)) {
    # Find parentToolUseID for this agent
    $AgentIdPattern = "`"agentId`":`"$AgentId`""
    $ParentToolUseId = ''
    $MatchLine = Select-String -Path $MainTranscript -Pattern $AgentIdPattern -SimpleMatch -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($MatchLine) {
        try {
            $Parsed = $MatchLine.Line | ConvertFrom-Json
            $ParentToolUseId = $Parsed.parentToolUseID
        } catch {}
    }

    if ($ParentToolUseId) {
        # Find the Task tool_use with this ID to extract subagent_type
        $ToolUsePattern = "`"id`":`"$ParentToolUseId`""
        $TaskLines = Select-String -Path $MainTranscript -Pattern $ToolUsePattern -SimpleMatch -ErrorAction SilentlyContinue
        foreach ($TaskLine in $TaskLines) {
            if ($TaskLine.Line -match '"name":"Task"' -or $TaskLine.Line -match '"name": "Task"') {
                try {
                    $TaskParsed = $TaskLine.Line | ConvertFrom-Json
                    foreach ($ContentBlock in $TaskParsed.message.content) {
                        if ($ContentBlock.type -eq 'tool_use' -and $ContentBlock.id -eq $ParentToolUseId) {
                            if ($ContentBlock.input.subagent_type) {
                                $SubagentType = $ContentBlock.input.subagent_type
                                break
                            }
                        }
                    }
                } catch {}
                if ($SubagentType) { break }
            }
        }
    }
}

# === LAYER 2: Check completion format (backup detection) ===
$HasBeadComplete = 0
$HasWorktreeOrBranch = 0

if ($LastResponse -match 'BEAD.*COMPLETE') { $HasBeadComplete = 1 }
if ($LastResponse -match '(Worktree:|Branch:).*bd-') { $HasWorktreeOrBranch = 1 }

# Determine if this is a supervisor (Layer 1) or has completion format (Layer 2)
$IsSupervisor = $SubagentType -match 'supervisor'

$NeedsVerification = $false
if ($IsSupervisor) { $NeedsVerification = $true }
if ($HasBeadComplete -ge 1 -and $HasWorktreeOrBranch -ge 1) { $NeedsVerification = $true }

# Skip verification if not needed
if (-not $NeedsVerification) {
    Write-Output '{"decision":"approve"}'
    exit 0
}

# Worker supervisor is exempt
if ($SubagentType -match 'worker') {
    Write-Output '{"decision":"approve"}'
    exit 0
}

# === VERIFICATION CHECKS ===

# Check 1: Completion format required for supervisors
if ($IsSupervisor -and ($HasBeadComplete -lt 1 -or $HasWorktreeOrBranch -lt 1)) {
    $BlockJson = @{
        decision = 'block'
        reason   = "Work verification failed: completion report missing.`n`nRequired format:`nBEAD {BEAD_ID} COMPLETE`nWorktree: .worktrees/bd-{BEAD_ID}`nFiles: [list]`nTests: pass`nSummary: [1 sentence]"
    } | ConvertTo-Json -Compress
    Write-Output $BlockJson
    exit 0
}

# Extract BEAD_ID from response
$BeadIdFromResponse = ''
if ($LastResponse -match 'BEAD\s+([A-Za-z0-9._-]+)') {
    $BeadIdFromResponse = $Matches[1]
}
$IsEpicChild = $BeadIdFromResponse -match '\.'

# Check 2: Comment required
$TranscriptContent = Get-Content $AgentTranscript -Raw -ErrorAction SilentlyContinue
$HasComment = 0
if ($TranscriptContent -match 'bd comment') { $HasComment = 1 }

if ($HasComment -lt 1) {
    $BlockJson = @{
        decision = 'block'
        reason   = "Work verification failed: no comment on bead.`n`nRun: bd comment {BEAD_ID} `"Completed: [summary]`""
    } | ConvertTo-Json -Compress
    Write-Output $BlockJson
    exit 0
}

# Check 3: Worktree verification
$RepoRoot = ''
try {
    $GitCommonDir = & git rev-parse --git-common-dir 2>$null
    if ($GitCommonDir) {
        $RepoRoot = (Resolve-Path (Join-Path $GitCommonDir '..')).Path
    }
} catch {}

$WorktreePath = Join-Path $RepoRoot '.worktrees' "bd-$BeadIdFromResponse"

if (-not (Test-Path $WorktreePath -PathType Container)) {
    $BlockJson = @{
        decision = 'block'
        reason   = "Work verification failed: worktree not found.`n`nCreate worktree first via API."
    } | ConvertTo-Json -Compress
    Write-Output $BlockJson
    exit 0
}

# Check 4: Uncommitted changes
$Uncommitted = & git -C $WorktreePath status --porcelain 2>$null
if ($Uncommitted) {
    $BlockJson = @{
        decision = 'block'
        reason   = "Work verification failed: uncommitted changes.`n`nRun in worktree:`n  git add -A && git commit -m `"...`""
    } | ConvertTo-Json -Compress
    Write-Output $BlockJson
    exit 0
}

# Check 5: Remote push
$HasRemote = & git -C $WorktreePath remote get-url origin 2>$null
if ($HasRemote) {
    $BranchName = "bd-$BeadIdFromResponse"
    $RemoteExists = & git -C $WorktreePath ls-remote --heads origin $BranchName 2>$null
    if (-not $RemoteExists) {
        $BlockJson = @{
            decision = 'block'
            reason   = "Work verification failed: branch not pushed.`n`nRun: git push -u origin bd-{BEAD_ID}"
        } | ConvertTo-Json -Compress
        Write-Output $BlockJson
        exit 0
    }
}

# Check 6: Bead status
$BeadShowRaw = & bd show $BeadIdFromResponse --json 2>$null
$BeadStatus = 'unknown'
if ($BeadShowRaw) {
    try {
        $BeadShowParsed = $BeadShowRaw | ConvertFrom-Json
        if ($BeadShowParsed -and $BeadShowParsed[0].status) {
            $BeadStatus = $BeadShowParsed[0].status
        }
    } catch {}
}

$ExpectedStatus = 'inreview'
if ($BeadStatus -ne $ExpectedStatus) {
    $BlockJson = @{
        decision = 'block'
        reason   = "Work verification failed: bead status is '$BeadStatus'.`n`nRun: bd update $BeadIdFromResponse --status $ExpectedStatus"
    } | ConvertTo-Json -Compress
    Write-Output $BlockJson
    exit 0
}

# Check 7: Verbosity limit
$DecodedResponse = $LastResponse
$LineCount = ($DecodedResponse -split "`n").Count
$CharCount = $DecodedResponse.Length

if ($LineCount -gt 15 -or $CharCount -gt 800) {
    $BlockJson = @{
        decision = 'block'
        reason   = "Work verification failed: response too verbose ($LineCount lines, $CharCount chars). Max: 15 lines, 800 chars."
    } | ConvertTo-Json -Compress
    Write-Output $BlockJson
    exit 0
}

Write-Output '{"decision":"approve"}'
exit 0
