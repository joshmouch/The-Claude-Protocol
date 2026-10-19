#
# SessionStart: Show full task context for orchestrator
#

$BeadsDir = Join-Path $env:CLAUDE_PROJECT_DIR '.beads'

if (-not (Test-Path $BeadsDir -PathType Container)) {
    Write-Output "No .beads directory found. Run 'bd init' to initialize."
    exit 0
}

# Check if bd is available
$BdCmd = Get-Command bd -ErrorAction SilentlyContinue
if (-not $BdCmd) {
    Write-Output "beads CLI (bd) not found. Install from: https://github.com/steveyegge/beads"
    exit 0
}

# ============================================================
# Dirty Parent Check - Warn if main directory has uncommitted changes
# ============================================================
$RepoRoot = & git -C $env:CLAUDE_PROJECT_DIR rev-parse --show-toplevel 2>$null
if ($RepoRoot) {
    $Dirty = & git -C $RepoRoot status --porcelain 2>$null
    if ($Dirty) {
        Write-Output "WARNING: Main directory has uncommitted changes."
        Write-Output "   Agents should only work in .worktrees/"
        Write-Output ""
    }
}

# ============================================================
# Auto-cleanup: Detect merged PRs and cleanup worktrees
# ============================================================
$WorktreesDir = Join-Path $env:CLAUDE_PROJECT_DIR '.worktrees'
if (Test-Path $WorktreesDir -PathType Container) {
    $WorktreeListRaw = & git -C $RepoRoot worktree list --porcelain 2>$null
    if ($WorktreeListRaw) {
        $WorktreeListRaw | ForEach-Object {
            if ($_ -match '^worktree\s+(.+[/\\]\.worktrees[/\\]bd-.+)$') {
                $WorktreePath = $Matches[1]
                $BaseName = Split-Path $WorktreePath -Leaf
                $BeadId = $BaseName -replace '^bd-', ''
                $Branch = $BaseName

                # Check if branch was merged to main
                $MergedBranches = & git -C $RepoRoot branch --merged main 2>$null
                if ($MergedBranches -and ($MergedBranches | Where-Object { $_ -match $Branch })) {
                    Write-Output "$Branch was merged - consider cleaning up"
                    Write-Output "   Run: git worktree remove `"$WorktreePath`" && bd close `"$BeadId`""
                    Write-Output ""
                }
            }
        }
    }
}

# ============================================================
# Open PR Reminder
# ============================================================
$GhCmd = Get-Command gh -ErrorAction SilentlyContinue
if ($GhCmd) {
    $OpenPRsRaw = & gh pr list --author "@me" --state open --json number,title,headRefName 2>$null
    if ($OpenPRsRaw -and $OpenPRsRaw -ne '[]') {
        $OpenPRs = $OpenPRsRaw | ConvertFrom-Json
        if ($OpenPRs -and $OpenPRs.Count -gt 0) {
            Write-Output "You have open PRs:"
            foreach ($PR in $OpenPRs) {
                Write-Output "  #$($PR.number) $($PR.title) ($($PR.headRefName))"
            }
            Write-Output ""
        }
    }
}

Write-Output ""
Write-Output "## Task Status"
Write-Output ""

# Show in-progress beads first (highest priority)
$InProgress = & bd list --status in_progress 2>$null | Select-Object -First 5
$InProgressText = ($InProgress | Out-String).Trim()
if ($InProgressText) {
    Write-Output "### In Progress (resume these):"
    Write-Output $InProgressText
    Write-Output ""
}

# Show ready (unblocked) beads
$Ready = & bd ready 2>$null | Select-Object -First 5
$ReadyText = ($Ready | Out-String).Trim()
if ($ReadyText) {
    Write-Output "### Ready (no blockers):"
    Write-Output $ReadyText
    Write-Output ""
}

# Show blocked beads
$Blocked = & bd blocked 2>$null | Select-Object -First 3
$BlockedText = ($Blocked | Out-String).Trim()
if ($BlockedText) {
    Write-Output "### Blocked:"
    Write-Output $BlockedText
    Write-Output ""
}

# Show stale beads (no activity in 3 days)
$Stale = & bd stale --days 3 2>$null | Select-Object -First 3
$StaleText = ($Stale | Out-String).Trim()
if ($StaleText) {
    Write-Output "### Stale (no activity in 3 days):"
    Write-Output $StaleText
    Write-Output ""
}

# If nothing found
if (-not $InProgressText -and -not $ReadyText -and -not $BlockedText -and -not $StaleText) {
    Write-Output 'No active beads. Create one with: bd create "Task title" -d "Description"'
}

# ============================================================
# Knowledge Base - Surface recent learnings
# ============================================================
$KnowledgeFile = Join-Path $BeadsDir 'memory' 'knowledge.jsonl'
if ((Test-Path $KnowledgeFile) -and ((Get-Item $KnowledgeFile).Length -gt 0)) {
    $AllLines = Get-Content $KnowledgeFile
    $TotalEntries = $AllLines.Count

    Write-Output ""
    Write-Output "## Recent Knowledge ($TotalEntries entries)"
    Write-Output ""

    # Parse last 20 lines, dedup by key (latest wins), show 5 most recent
    $RecentEntries = $AllLines | Select-Object -Last 20 | ForEach-Object {
        try { $_ | ConvertFrom-Json } catch {}
    } | Where-Object { $_ -ne $null }

    if ($RecentEntries) {
        $Deduped = $RecentEntries |
            Group-Object key |
            ForEach-Object { $_.Group | Sort-Object ts -Descending | Select-Object -First 1 } |
            Sort-Object ts -Descending |
            Select-Object -First 5

        foreach ($Entry in $Deduped) {
            $TypeLabel = $Entry.type.ToUpper()
            if ($TypeLabel.Length -gt 5) { $TypeLabel = $TypeLabel.Substring(0, 5) }
            $ContentPreview = $Entry.content
            if ($ContentPreview.Length -gt 100) { $ContentPreview = $ContentPreview.Substring(0, 100) }
            Write-Output "  [$TypeLabel] $ContentPreview  ($($Entry.source))"
        }
    }

    Write-Output ""
    Write-Output "  Search: .beads/memory/recall.sh `"keyword`""
}

Write-Output ""
exit 0
