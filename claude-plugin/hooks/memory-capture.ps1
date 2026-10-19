#
# PostToolUse:Bash (async) - Capture knowledge from bd comment commands
#
# Detects: bd comment {BEAD_ID} "LEARNED: ..."
# Extracts knowledge entries into .beads/memory/knowledge.jsonl
#

$RawInput = [Console]::In.ReadToEnd()
$ParsedInput = $RawInput | ConvertFrom-Json

$ToolName = $ParsedInput.tool_name

# Only process Bash tool
if ($ToolName -ne 'Bash') { exit 0 }

# Extract the command that was executed
$Command = $ParsedInput.tool_input.command
if (-not $Command) { exit 0 }

# Only process bd comment commands containing knowledge markers
if ($Command -notmatch 'bd\s+comment\s+') { exit 0 }
if ($Command -notmatch 'LEARNED:') { exit 0 }

# Extract BEAD_ID (argument after "bd comment")
if ($Command -match 'bd\s+comment\s+([A-Za-z0-9._-]+)\s+') {
    $BeadId = $Matches[1]
} else {
    exit 0
}

# Extract the comment body (content inside quotes after bead ID)
if ($Command -match "bd\s+comment\s+[A-Za-z0-9._-]+\s+[`"'](.+)[`"']\s*$") {
    $CommentBody = $Matches[1]
    if ($CommentBody.Length -gt 4096) {
        $CommentBody = $CommentBody.Substring(0, 4096)
    }
} else {
    exit 0
}

if (-not $CommentBody) { exit 0 }

# Determine type and extract content (voluntary LEARNED only)
$Type = ''
$Content = ''
if ($CommentBody -match 'LEARNED:\s*(.+)') {
    $Type = 'learned'
    $Content = $Matches[1]
    if ($Content.Length -gt 2048) {
        $Content = $Content.Substring(0, 2048)
    }
}

if (-not $Type -or -not $Content) { exit 0 }

# Generate key from content (type + slugified first 60 chars)
$SlugSource = $Content
if ($SlugSource.Length -gt 60) { $SlugSource = $SlugSource.Substring(0, 60) }
$Slug = $SlugSource.ToLower() -replace '[^a-z0-9]+', '-' -replace '^-|-$', ''
$Key = "${Type}-${Slug}"

# Detect source agent from CWD or transcript context
$Source = 'orchestrator'
$Cwd = $ParsedInput.cwd
if ($Cwd -and $Cwd -match '[/\\]\.worktrees[/\\]') {
    # Inside a worktree = supervisor is running
    $Source = 'supervisor'
}

# Build tags array - start with type tag
$TagsList = [System.Collections.Generic.List[string]]::new()
$TagsList.Add($Type)

# Scan content for known tech keywords and add matching tags
$TechKeywords = @(
    'swift', 'swiftui', 'appkit', 'menubar', 'api', 'security', 'test', 'database',
    'networking', 'ui', 'layout', 'performance', 'crash', 'bug', 'fix', 'workaround',
    'gotcha', 'pattern', 'convention', 'architecture', 'auth', 'middleware',
    'async', 'concurrency', 'model', 'protocol', 'adapter', 'scanner', 'engine'
)

foreach ($Tag in $TechKeywords) {
    if ($Content -match "(?i)$Tag") {
        $TagsList.Add($Tag)
    }
}

# Get timestamp
$Ts = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()

# Build JSON entry with proper escaping
$Entry = @{
    key     = $Key
    type    = $Type
    content = $Content
    source  = $Source
    tags    = @($TagsList)
    ts      = $Ts
    bead    = $BeadId
} | ConvertTo-Json -Compress

# Validate JSON
if (-not $Entry) { exit 0 }
try {
    $Entry | ConvertFrom-Json | Out-Null
} catch {
    exit 0
}

# Resolve memory directory
$ProjectDir = if ($env:CLAUDE_PROJECT_DIR) { $env:CLAUDE_PROJECT_DIR } else { '.' }
$MemoryDir = Join-Path $ProjectDir '.beads' 'memory'
New-Item -ItemType Directory -Force -Path $MemoryDir | Out-Null
$KnowledgeFile = Join-Path $MemoryDir 'knowledge.jsonl'

# Append entry
Add-Content -Path $KnowledgeFile -Value $Entry

# Rotation: archive oldest 500 when file exceeds 1000 lines
if (Test-Path $KnowledgeFile) {
    $Lines = Get-Content $KnowledgeFile
    $LineCount = $Lines.Count
    if ($LineCount -gt 1000) {
        $ArchiveFile = Join-Path $MemoryDir 'knowledge.archive.jsonl'
        $Lines[0..499] | Add-Content -Path $ArchiveFile
        $Lines[500..($Lines.Count - 1)] | Set-Content -Path $KnowledgeFile
    }
}

exit 0
