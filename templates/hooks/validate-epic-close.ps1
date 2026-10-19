#
# Hook: Validate bead close -- PR must be merged, epic children must be complete
# Prevents closing a bead whose branch has no merged PR
# Prevents closing an epic when children are still open
#
# NOTE: This hook reads from $env:CLAUDE_TOOL_INPUT, not stdin
#

$ToolInputRaw = $env:CLAUDE_TOOL_INPUT
if (-not $ToolInputRaw) { exit 0 }

# Parse TOOL_INPUT as JSON
$ParsedInput = $null
try {
    $ParsedInput = $ToolInputRaw | ConvertFrom-Json
} catch {
    exit 0
}

# Only check Bash commands containing "bd close"
$Command = $ParsedInput.command
if (-not $Command) { exit 0 }

# Check if this is a bd close command
if ($Command -notmatch 'bd\s+close') { exit 0 }

# Allow --force override
if ($Command -match '--force') { exit 0 }

# Extract the ID being closed (handles: bd close ID, bd close ID && ..., etc.)
if ($Command -match 'bd\s+close\s+([A-Za-z0-9._-]+)') {
    $CloseId = $Matches[1]
} else {
    exit 0
}

# === CHECK 1: PR merge validation ===
# Only applies if repo has a remote and branch exists
$Branch = "bd-$CloseId"

$HasRemote = $null
try {
    $HasRemote = & git remote get-url origin 2>$null
} catch {}

if ($HasRemote) {
    $RemoteBranch = $null
    try {
        $RemoteBranch = & git ls-remote --heads origin $Branch 2>$null
    } catch {}

    if ($RemoteBranch) {
        # Branch exists on remote -- check for merged PR
        $GhAvailable = $null
        try {
            $GhAvailable = Get-Command gh -ErrorAction SilentlyContinue
        } catch {}

        if ($GhAvailable) {
            $MergedPr = $null
            try {
                $MergedPr = & gh pr list --head $Branch --state merged --json number --jq '.[0].number' 2>$null
            } catch {}

            if (-not $MergedPr) {
                $DenyJson = @{
                    hookSpecificOutput = @{
                        hookEventName = 'PreToolUse'
                        permissionDecision = 'deny'
                        permissionDecisionReason = "Cannot close bead '$CloseId' -- branch '$Branch' has no merged PR. Create and merge a PR first, or use 'bd close $CloseId --force' to override."
                    }
                } | ConvertTo-Json -Depth 5 -Compress
                Write-Output $DenyJson
                exit 0
            }
        }
    }
}

# === CHECK 2: Epic children validation ===
# Check if this is an epic by looking at issue_type
$IssueType = $null
try {
    $BeadShowRaw = & bd show $CloseId --json 2>$null
    if ($BeadShowRaw) {
        $BeadShowData = $BeadShowRaw | ConvertFrom-Json
        if ($BeadShowData -and $BeadShowData.Count -gt 0) {
            $IssueType = $BeadShowData[0].issue_type
        }
    }
} catch {}

if ($IssueType -ne 'epic') {
    # Not an epic, allow close
    exit 0
}

# This is an epic - check if all children are complete
$Incomplete = 0
$IncompleteList = ''
try {
    $ListRaw = & bd list --json 2>$null
    if ($ListRaw) {
        $ListData = $ListRaw | ConvertFrom-Json
        $IncompleteChildren = @()
        foreach ($item in $ListData) {
            if ($item.id -like "$CloseId.*" -and $item.status -ne 'done' -and $item.status -ne 'closed') {
                $IncompleteChildren += "$($item.id) ($($item.status))"
            }
        }
        $Incomplete = $IncompleteChildren.Count
        $IncompleteList = $IncompleteChildren -join ', '
    }
} catch {}

if ($Incomplete -gt 0) {
    $DenyJson = @{
        hookSpecificOutput = @{
            hookEventName = 'PreToolUse'
            permissionDecision = 'deny'
            permissionDecisionReason = "Cannot close epic '$CloseId' - has $Incomplete incomplete children: $IncompleteList. Mark all children as done first."
        }
    } | ConvertTo-Json -Depth 5 -Compress
    Write-Output $DenyJson
    exit 0
}

# All checks passed, allow close
exit 0
