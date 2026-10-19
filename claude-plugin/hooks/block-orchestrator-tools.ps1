#
# PreToolUse: Block orchestrator from implementation tools
#
# Orchestrators investigate and delegate - they don't implement.
#

$RawInput = [Console]::In.ReadToEnd()
$ParsedInput = $RawInput | ConvertFrom-Json

$ToolName = $ParsedInput.tool_name

# Always allow Task (delegation)
if ($ToolName -eq 'Task') { exit 0 }

# Detect SUBAGENT context - subagents get full tool access
$IsSubagent = $false

$TranscriptPath = $ParsedInput.transcript_path
$ToolUseId = $ParsedInput.tool_use_id

if ($TranscriptPath -and $ToolUseId) {
    $SessionDir = $TranscriptPath -replace '\.jsonl$', ''
    $SubagentsDir = Join-Path $SessionDir 'subagents'

    if (Test-Path $SubagentsDir -PathType Container) {
        $AgentFiles = Get-ChildItem -Path $SubagentsDir -Filter 'agent-*.jsonl' -ErrorAction SilentlyContinue
        foreach ($AgentFile in $AgentFiles) {
            $Match = Select-String -Path $AgentFile.FullName -Pattern "`"id`":`"$ToolUseId`"" -SimpleMatch -Quiet 2>$null
            if ($Match) {
                $IsSubagent = $true
                break
            }
        }
    }
}

if ($IsSubagent) { exit 0 }

# Allow Plan mode - orchestrator can write to ~/.claude/plans/
if ($ToolName -eq 'Edit' -or $ToolName -eq 'Write') {
    $FilePath = $ParsedInput.tool_input.file_path
    if ($FilePath -match '[/\\]\.claude[/\\]plans[/\\]') {
        exit 0
    }
}

# DENYLIST: Block implementation tools for orchestrator
$Blocked = @('Edit', 'Write', 'NotebookEdit')

if ($ToolName -in $Blocked) {
    $DenyJson = @{
        hookSpecificOutput = @{
            hookEventName          = 'PreToolUse'
            permissionDecision     = 'deny'
            permissionDecisionReason = "Tool '$ToolName' blocked. Orchestrators investigate and delegate via Task(). Supervisors implement."
        }
    } | ConvertTo-Json -Depth 5 -Compress
    Write-Output $DenyJson
    exit 0
}

# Validate provider_delegator agent invocations - block implementation agents
if ($ToolName -eq 'mcp__provider_delegator__invoke_agent') {
    $Agent = $ParsedInput.tool_input.agent
    $CodexAllowed = @('scout', 'detective', 'architect', 'scribe', 'code-reviewer')

    if ($Agent -notin $CodexAllowed) {
        $DenyJson = @{
            hookSpecificOutput = @{
                hookEventName          = 'PreToolUse'
                permissionDecision     = 'deny'
                permissionDecisionReason = "Agent '$Agent' cannot be invoked via Codex. Implementation agents (*-supervisor, discovery) must use Task() with BEAD_ID for beads workflow."
            }
        } | ConvertTo-Json -Depth 5 -Compress
        Write-Output $DenyJson
        exit 0
    }
}

# Validate Bash commands for orchestrator
if ($ToolName -eq 'Bash') {
    $Command = $ParsedInput.tool_input.command
    $FirstWord = ($Command -split '\s+', 2)[0]

    # ALLOW git commands (check second word for read vs write)
    if ($FirstWord -eq 'git') {
        $SecondWord = ($Command -split '\s+', 3)[1]
        $ReadOnlyGit = @('status', 'log', 'diff', 'branch', 'checkout', 'merge', 'fetch', 'remote', 'stash', 'show')
        $WriteGit = @('add', 'commit')

        if ($SecondWord -in $ReadOnlyGit) {
            exit 0
        }

        if ($SecondWord -in $WriteGit) {
            $DenyJson = @{
                hookSpecificOutput = @{
                    hookEventName          = 'PreToolUse'
                    permissionDecision     = 'deny'
                    permissionDecisionReason = "Git '$SecondWord' blocked for orchestrator. Supervisors handle commits."
                }
            } | ConvertTo-Json -Depth 5 -Compress
            Write-Output $DenyJson
            exit 0
        }
    }

    # ALLOW beads commands (with validation)
    if ($FirstWord -eq 'bd') {
        $SecondWord = ($Command -split '\s+', 3)[1]

        # Validate bd create requires description
        if ($SecondWord -eq 'create' -or $SecondWord -eq 'new') {
            if ($Command -notmatch '\s-d\s' -and $Command -notmatch '\s--description\s' -and $Command -notmatch '\s--description=') {
                $DenyJson = @{
                    hookSpecificOutput = @{
                        hookEventName          = 'PreToolUse'
                        permissionDecision     = 'deny'
                        permissionDecisionReason = 'bd create requires description (-d or --description) for supervisor context.'
                    }
                } | ConvertTo-Json -Depth 5 -Compress
                Write-Output $DenyJson
                exit 0
            }
        }

        exit 0
    }

    # Allow other bash commands (npm, cargo, etc. for investigation)
    exit 0
}

# Allow everything else
exit 0
