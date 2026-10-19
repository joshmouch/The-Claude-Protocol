#
# PreToolUse:Task - Soft reminder to set bead status before dispatch
#

$RawInput = [Console]::In.ReadToEnd()
$ParsedInput = $RawInput | ConvertFrom-Json

$Prompt = $ParsedInput.tool_input.prompt

# Only remind if dispatching a bead task (prompt contains BEAD_ID)
if ($Prompt -and $Prompt.Contains('BEAD_ID:')) {
    Write-Output 'IMPORTANT: Before dispatching, ensure bead is in_progress: bd update {BEAD_ID} --status in_progress'
}

exit 0
