#
# UserPromptSubmit: Force clarification on vague requests + epic reminder
#
# Uses plain text stdout for context injection (per Claude Code docs)
#

$RawInput = [Console]::In.ReadToEnd()
$ParsedInput = $RawInput | ConvertFrom-Json

$Prompt = $ParsedInput.prompt
$Length = if ($Prompt) { $Prompt.Length } else { 0 }

if ($Length -lt 50) {
    Write-Output @'
<system-reminder>
STOP. This request is too short to act on safely.

BEFORE doing anything else, you MUST use the AskUserQuestion tool to clarify:
- What specific outcome does the user want?
- What files/components are involved?
- Are there any constraints or preferences?

Do NOT guess. Do NOT start working. Ask first.
</system-reminder>
'@
}
elseif ($Length -lt 200) {
    Write-Output @'
<system-reminder>
This request may be ambiguous. Consider using AskUserQuestion to clarify before proceeding.
</system-reminder>
'@
}

# Always remind about epic workflow
Write-Output @'
<cross-domain-check>
CRITICAL: If this task spans multiple supervisors, you MUST create an EPIC.
Cross-domain = Epic. No exceptions.
</cross-domain-check>
'@

exit 0
