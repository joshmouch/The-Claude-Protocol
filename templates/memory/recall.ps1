#
# recall.ps1 - Search the project knowledge base
#
# Usage:
#   .beads/memory/recall.ps1 "keyword"                  # Search by keyword
#   .beads/memory/recall.ps1 "keyword" -Type learned    # Filter by type
#   .beads/memory/recall.ps1 -Recent 10                 # Show N most recent
#   .beads/memory/recall.ps1 -Stats                     # Knowledge base stats
#   .beads/memory/recall.ps1 "keyword" -All             # Include archive
#

param(
    [Parameter(Position = 0)]
    [string]$Query,

    [string]$Type,

    [int]$Recent = 0,

    [switch]$All,

    [switch]$Stats,

    [switch]$Help
)

$ErrorActionPreference = 'Stop'

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$KnowledgeFile = Join-Path $ScriptDir 'knowledge.jsonl'
$ArchiveFile = Join-Path $ScriptDir 'knowledge.archive.jsonl'

if (-not (Test-Path $KnowledgeFile) -or (Get-Item $KnowledgeFile).Length -eq 0) {
    Write-Output 'No knowledge entries yet.'
    Write-Output 'Entries are created automatically from bd comment commands with INVESTIGATION: or LEARNED: prefixes.'
    exit 0
}

# Help mode
if ($Help) {
    Write-Output 'Usage: recall.ps1 [query] [-Type learned|investigation] [-All] [-Recent N] [-Stats]'
    exit 0
}

# Stats mode
if ($Stats) {
    $lines = Get-Content $KnowledgeFile
    $Total = $lines.Count
    $Learned = (Select-String -Path $KnowledgeFile -Pattern '"type":"learned"' -SimpleMatch).Count
    $Investigation = (Select-String -Path $KnowledgeFile -Pattern '"type":"investigation"' -SimpleMatch).Count
    $UniqueKeys = ($lines | ForEach-Object { ($_ | ConvertFrom-Json).key } | Sort-Object -Unique).Count
    $ArchiveCount = 0
    if (Test-Path $ArchiveFile) {
        $ArchiveCount = (Get-Content $ArchiveFile).Count
    }

    Write-Output '## Knowledge Base Stats'
    Write-Output "  Active entries: $Total"
    Write-Output "  Unique keys:    $UniqueKeys"
    Write-Output "  Learned:        $Learned"
    Write-Output "  Investigation:  $Investigation"
    Write-Output "  Archived:       $ArchiveCount"
    exit 0
}

# Recent mode
if ($Recent -gt 0) {
    Write-Output "## Recent Knowledge ($Recent entries)"
    Write-Output ''
    $recentLines = Get-Content $KnowledgeFile -Tail $Recent
    foreach ($line in $recentLines) {
        $entry = $line | ConvertFrom-Json
        $typeLabel = ($entry.type.ToUpper()).Substring(0, [Math]::Min(5, $entry.type.Length))
        $contentSnippet = $entry.content.Substring(0, [Math]::Min(120, $entry.content.Length))
        Write-Output "[$typeLabel] $($entry.key)"
        Write-Output "  $contentSnippet"
        Write-Output "  source=$($entry.source) bead=$($entry.bead)"
        Write-Output ''
    }
    exit 0
}

# Search mode (default)
if ([string]::IsNullOrEmpty($Query)) {
    Write-Output 'Usage: recall.ps1 <keyword> [-Type learned|investigation] [-All]'
    exit 1
}

# Build file list
$Files = @($KnowledgeFile)
if ($All -and (Test-Path $ArchiveFile)) {
    $Files = @($ArchiveFile, $KnowledgeFile)
}

# Search and collect results
$Results = @()
foreach ($file in $Files) {
    $lines = Get-Content $file
    foreach ($line in $lines) {
        if ($line -imatch [regex]::Escape($Query)) {
            $Results += $line
        }
    }
}

# Apply type filter
if (-not [string]::IsNullOrEmpty($Type)) {
    $Results = $Results | Where-Object { $_ -match "`"type`":`"$Type`"" }
}

if ($Results.Count -eq 0) {
    Write-Output "No knowledge entries matching '$Query'"
    if (-not [string]::IsNullOrEmpty($Type)) {
        Write-Output "  (filtered by type: $Type)"
    }
    exit 0
}

# Deduplicate by key (latest wins) and format output
$parsed = $Results | ForEach-Object { $_ | ConvertFrom-Json }
$deduped = $parsed |
    Group-Object key |
    ForEach-Object { $_.Group | Sort-Object ts -Descending | Select-Object -First 1 } |
    Sort-Object ts -Descending

foreach ($entry in $deduped) {
    $typeLabel = ($entry.type.ToUpper()).Substring(0, [Math]::Min(5, $entry.type.Length))
    $contentSnippet = $entry.content.Substring(0, [Math]::Min(200, $entry.content.Length))
    $tagsStr = if ($entry.tags) { ($entry.tags -join ',') } else { '' }
    Write-Output "[$typeLabel] $($entry.key)"
    Write-Output "  $contentSnippet"
    Write-Output "  source=$($entry.source) bead=$($entry.bead) tags=$tagsStr"
    Write-Output ''
}

exit 0
