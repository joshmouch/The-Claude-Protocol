#
# PostToolUse:Task (async) - Auto-log dispatch prompts to bead comments
#
# When orchestrator dispatches a supervisor via Task(), capture the prompt
# and log it as a DISPATCH comment on the bead. This replaces manual
# INVESTIGATION logging -- the dispatch prompt IS the investigation record.
#

$RawInput = [Console]::In.ReadToEnd()
$ParsedInput = $RawInput | ConvertFrom-Json

$ToolName = $ParsedInput.tool_name

# Only process Task tool
if ($ToolName -ne 'Task') { exit 0 }

# Extract subagent_type
$SubagentType = $ParsedInput.tool_input.subagent_type

# Only log supervisor dispatches
if ($SubagentType -notlike '*supervisor*') { exit 0 }

# Extract prompt
$Prompt = $ParsedInput.tool_input.prompt
if (-not $Prompt) { exit 0 }

# Extract BEAD_ID from prompt
if ($Prompt -match 'BEAD_ID:\s+([A-Za-z0-9._-]+)') {
    $BeadId = $Matches[1]
} else {
    exit 0
}

# Truncate prompt at 2048 chars
if ($Prompt.Length -gt 2048) {
    $TruncatedPrompt = $Prompt.Substring(0, 2048)
} else {
    $TruncatedPrompt = $Prompt
}

# Log dispatch to bead (fail silently)
# Prefix: DISPATCH_PROMPT -- UI renders as collapsible "Prompt Used" entry
$CommentBody = "DISPATCH_PROMPT [$SubagentType]:`n`n$TruncatedPrompt"
try {
    & bd comment $BeadId $CommentBody 2>$null
} catch {
    # Fail silently
}

exit 0
