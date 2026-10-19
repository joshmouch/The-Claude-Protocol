#
# PreToolUse: Inject discipline skill reminder for supervisor dispatches
#
# When orchestrator dispatches a supervisor via Task(), remind them to
# invoke the subagents-discipline skill at the start of implementation.
#

$RawInput = [Console]::In.ReadToEnd()
$ParsedInput = $RawInput | ConvertFrom-Json

$ToolName = $ParsedInput.tool_name

# Only check Task tool
if ($ToolName -ne 'Task') { exit 0 }

# Check if dispatching a supervisor
$SubagentType = $ParsedInput.tool_input.subagent_type

# Only inject for supervisors (not code-reviewer, architect, etc.)
if ($SubagentType -and $SubagentType.Contains('-supervisor')) {
    Write-Output @'
<system-reminder>
SUPERVISOR DISPATCH: Before implementing, invoke `/subagents-discipline` skill.
This ensures verification-first development with DEMO blocks.
</system-reminder>
'@
}

exit 0
