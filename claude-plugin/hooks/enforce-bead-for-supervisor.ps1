#
# PreToolUse:Task - Enforce bead exists before supervisor dispatch
#
# All supervisors must have BEAD_ID in prompt.
# This ensures all work is tracked.
#

$RawInput = [Console]::In.ReadToEnd()
$ParsedInput = $RawInput | ConvertFrom-Json

$ToolName = $ParsedInput.tool_name

if ($ToolName -ne 'Task') { exit 0 }

$SubagentType = $ParsedInput.tool_input.subagent_type
$Prompt = $ParsedInput.tool_input.prompt

# Only enforce for supervisors
if (-not $SubagentType -or $SubagentType -notmatch 'supervisor') { exit 0 }

# Exception: merge-supervisor is exempt from bead requirement
# Merge conflicts are incidental to other work, not tracked separately
if ($SubagentType -eq 'merge-supervisor') { exit 0 }

# Check for BEAD_ID in prompt
if (-not $Prompt -or -not $Prompt.Contains('BEAD_ID:')) {
    $DenyReason = @'
<bead-required>
All supervisor work MUST be tracked with a bead.

<action>
For standalone tasks:
  1. bd create "Task title" -d "Description"
  2. Dispatch with: BEAD_ID: {id}

For epic children:
  1. bd create "Epic" -d "..." --type epic
  2. bd create "Child" -d "..." --parent {EPIC_ID}
  3. Dispatch with: BEAD_ID: {child_id}, EPIC_ID: {epic_id}
</action>

Each task creates its own worktree at .worktrees/bd-{BEAD_ID}/
</bead-required>
'@
    @{
        hookSpecificOutput = @{
            hookEventName           = 'PreToolUse'
            permissionDecision      = 'deny'
            permissionDecisionReason = $DenyReason
        }
    } | ConvertTo-Json -Depth 5 -Compress
    exit 0
}

exit 0
