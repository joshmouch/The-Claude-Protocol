#
# PostToolUse: Enforce concise responses from subagents
#
# Subagents should return concise reports (max 10 lines, ~500 chars)
# This reduces context usage and keeps orchestrator focused.
#

$RawInput = [Console]::In.ReadToEnd()
$ParsedInput = $RawInput | ConvertFrom-Json

$ToolName = $ParsedInput.tool_name

# Only check Task tool responses
if ($ToolName -ne 'Task') { exit 0 }

# Get the tool response
$Response = $ParsedInput.tool_result

if (-not $Response) { exit 0 }

# Count lines and characters
$LineCount = ($Response -split "`n").Count
$CharCount = $Response.Length

# Limits
$MaxLines = 10
$MaxChars = 500

# Check limits (warn but don't block - agent already completed)
if ($LineCount -gt $MaxLines -or $CharCount -gt $MaxChars) {
    @{
        hookSpecificOutput = @{
            hookEventName = 'PostToolUse'
            warning       = "Subagent response exceeded limits ($LineCount lines, $CharCount chars). Target: $MaxLines lines, $MaxChars chars. Consider asking agents for more concise reports."
        }
    } | ConvertTo-Json -Depth 5 -Compress
    exit 0
}

exit 0
