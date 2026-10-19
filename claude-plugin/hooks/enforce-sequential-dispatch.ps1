#
# PreToolUse:Task - Enforce sequential dispatch and design doc existence
#
# For epic child tasks:
# 1. Blocks dispatch if bead is closed/done
# 2. Blocks dispatch if task has unresolved blockers
# 3. Blocks dispatch if epic has design path but file doesn't exist
#

$RawInput = [Console]::In.ReadToEnd()
$ParsedInput = $RawInput | ConvertFrom-Json

$ToolName = $ParsedInput.tool_name

if ($ToolName -ne 'Task') { exit 0 }

$SubagentType = $ParsedInput.tool_input.subagent_type
$Prompt = $ParsedInput.tool_input.prompt

# Only check for supervisors (not architect, scout, etc.)
if ($SubagentType -notmatch 'supervisor') { exit 0 }

# Worker-supervisor is exempt
if ($SubagentType -like '*worker*') { exit 0 }

# Extract BEAD_ID
if ($Prompt -match 'BEAD_ID:\s+([A-Za-z0-9._-]+)') {
    $BeadId = $Matches[1]
} else {
    exit 0
}

# Block dispatch to closed/done beads - create a new bead instead
$BeadShowRaw = $null
try {
    $BeadShowRaw = & bd show $BeadId --json 2>$null
} catch {}

if ($BeadShowRaw) {
    $BeadShowData = $BeadShowRaw | ConvertFrom-Json
    $BeadStatus = $null
    if ($BeadShowData -and $BeadShowData.Count -gt 0) {
        $BeadStatus = $BeadShowData[0].status
    }

    if ($BeadStatus -eq 'closed' -or $BeadStatus -eq 'done') {
        $Reason = @"
<closed-bead>
Bead $BeadId is already $BeadStatus. Do not reopen closed beads.

Create a new bead for follow-up work and relate it:

  bd create "Fix: [description]" -d "Follow-up to ${BeadId}: [details]"
  # Returns: {NEW_ID}
  bd dep relate {NEW_ID} $BeadId

Then dispatch with the NEW bead ID.
</closed-bead>
"@
        $DenyJson = @{
            hookSpecificOutput = @{
                hookEventName = 'PreToolUse'
                permissionDecision = 'deny'
                permissionDecisionReason = $Reason
            }
        } | ConvertTo-Json -Depth 5 -Compress
        Write-Output $DenyJson
        exit 0
    }
}

# Check if this is an epic child (contains dot)
if ($BeadId -match '\.') {
    # Extract EPIC_ID (everything before last dot)
    $EpicId = $BeadId -replace '\.[0-9]*$', ''

    # Check for unresolved blockers (exclude parent epic - it's not a real blocker)
    $BlockersRaw = $null
    try {
        $BlockersRaw = & bd dep list $BeadId --json 2>$null
    } catch {}

    if ($BlockersRaw) {
        $BlockersData = $BlockersRaw | ConvertFrom-Json
        $UnresolvedBlockers = @()
        foreach ($blocker in $BlockersData) {
            if ($blocker.id -ne $EpicId -and $blocker.status -ne 'done' -and $blocker.status -ne 'closed') {
                $UnresolvedBlockers += $blocker.id
            }
        }

        if ($UnresolvedBlockers.Count -gt 0) {
            $BlockersList = $UnresolvedBlockers -join ', '
            $Reason = @"
<blocked-task>
Cannot dispatch $BeadId - unresolved blockers: $BlockersList

Complete blocking tasks first, then dispatch this one.

Use: bd ready --json to see tasks with no blockers.
</blocked-task>
"@
            $DenyJson = @{
                hookSpecificOutput = @{
                    hookEventName = 'PreToolUse'
                    permissionDecision = 'deny'
                    permissionDecisionReason = $Reason
                }
            } | ConvertTo-Json -Depth 5 -Compress
            Write-Output $DenyJson
            exit 0
        }
    }

    # Check design doc exists (if epic has design field)
    $EpicShowRaw = $null
    try {
        $EpicShowRaw = & bd show $EpicId --json 2>$null
    } catch {}

    if ($EpicShowRaw) {
        $EpicShowData = $EpicShowRaw | ConvertFrom-Json
        $DesignPath = $null
        if ($EpicShowData -and $EpicShowData.Count -gt 0) {
            $DesignPath = $EpicShowData[0].design
        }

        if ($DesignPath -and -not (Test-Path $DesignPath)) {
            $Reason = @"
<design-doc-missing>
Epic $EpicId has design path '$DesignPath' but file doesn't exist.

<stop-and-think>
Before dispatching architect, verify you fully understand the epic:

1. Are the requirements clear and unambiguous?
2. Do you know the expected inputs/outputs?
3. Are there edge cases or constraints to consider?
4. Do you understand how this integrates with existing code?

If ANY ambiguity exists -> Use AskUserQuestion to clarify FIRST.
Do NOT dispatch architect with vague requirements.
</stop-and-think>

<next-steps>
If requirements are CLEAR:
  Task(
    subagent_type="architect",
    prompt="Create design doc for EPIC_ID: $EpicId
           Output: $DesignPath

           [Provide clear, specific requirements]"
  )

If requirements are UNCLEAR:
  AskUserQuestion(
    questions=[{
      "question": "[Your specific clarifying question]",
      "header": "Clarify",
      "options": [...],
      "multiSelect": false
    }]
  )
</next-steps>
</design-doc-missing>
"@
            $DenyJson = @{
                hookSpecificOutput = @{
                    hookEventName = 'PreToolUse'
                    permissionDecision = 'deny'
                    permissionDecisionReason = $Reason
                }
            } | ConvertTo-Json -Depth 5 -Compress
            Write-Output $DenyJson
            exit 0
        }
    }
}

exit 0
