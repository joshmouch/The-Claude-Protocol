#
# PreToolUse: Block Edit/Write on main branch outside worktrees
#
# Supervisors must work in .worktrees/bd-{BEAD_ID}/ directories, not main.
# This prevents accidental commits to main directory.
#

$RawInput = [Console]::In.ReadToEnd()
$ParsedInput = $RawInput | ConvertFrom-Json

$ToolName = $ParsedInput.tool_name

# Only check Edit and Write tools
if ($ToolName -ne 'Edit' -and $ToolName -ne 'Write') { exit 0 }

# Get the file path being edited
$FilePath = $ParsedInput.tool_input.file_path

# Allow Plan mode files (outside repo)
if ($FilePath -match '[/\\]\.claude[/\\]plans[/\\]') {
    exit 0
}

# Allow if editing within .worktrees/ directory
if ($FilePath -match '[/\\]\.worktrees[/\\]') {
    exit 0
}

# Get current working directory
$Cwd = (Get-Location).Path

# Allow if currently inside a .worktrees/ directory
if ($Cwd -match '[/\\]\.worktrees[/\\]') {
    exit 0
}

# Check current branch (if we're in a git repo outside worktrees)
$CurrentBranch = $null
try {
    $CurrentBranch = & git branch --show-current 2>$null
} catch {
    # Not in a git repo or git not available
}

# Block if on main or master (and not in a worktree)
if ($CurrentBranch -eq 'main' -or $CurrentBranch -eq 'master') {
    $DenyJson = @{
        hookSpecificOutput = @{
            hookEventName = 'PreToolUse'
            permissionDecision = 'deny'
            permissionDecisionReason = "Cannot edit files on $CurrentBranch branch. Supervisors must work in worktrees.`n`nCreate a worktree first using the API:`n  POST /api/git/worktree { repo_path, bead_id }`n`nThen cd into .worktrees/bd-{BEAD_ID}/ to make changes."
        }
    } | ConvertTo-Json -Depth 5 -Compress
    Write-Output $DenyJson
    exit 0
}

exit 0
