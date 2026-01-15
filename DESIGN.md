# Claude Researcher

Automated research tool that runs Claude Code periodically to track updates on topics you care about.

## How It Works

```
PC Startup → checker.ps1 (no Claude, just date check)
                  ↓
         Anything due? ─── No → Exit
                  ↓ Yes
         researcher.ps1 (calls Claude)
                  ↓
         Claude reads skills, searches web, writes reports
                  ↓
         Updates state.txt, optionally sends email
```

## Structure

```
claude-researcher/
├── checker.ps1             # Lightweight startup script (no Claude)
├── researcher.ps1          # Calls Claude when needed
├── state.txt               # Tracks last run per topic
├── config.yaml             # Global settings (SMTP, defaults)
│
├── topics/
│   └── {topic-name}/
│       ├── topic.yaml      # What to search, frequency, email settings
│       ├── learned.yaml    # Good sources (Claude updates this)
│       ├── seen.yaml       # Already reported items
│       └── reports/        # Output .md files
│
└── .claude/commands/
    ├── research.md         # Main research instructions
    ├── write-report.md     # Report formatting rules
    └── search-strategy.md  # How to search smartly
```

## Config Files

### Global: `config.yaml`
```yaml
defaults:
  frequency_days: 3
  max_report_age_days: 30

smtp:
  server: smtp.gmail.com
  port: 587
  user: your@gmail.com
  password_env: SMTP_PASSWORD  # reads from environment variable
```

### Topic: `topics/claude-code/topic.yaml`
```yaml
name: Claude Code Updates
enabled: true
frequency_days: 3

description: |
  Track new features, tools, MCP servers, and best practices
  for Claude Code CLI. Focus on practical updates.

seed_queries:
  - "Claude Code changelog"
  - "Claude Code new features"

keywords:
  - hooks
  - MCP
  - tools
  - automation

email:
  enabled: true
  recipients:
    - you@email.com
    - teammate@email.com
```

### State: `state.txt`
```
claude-code=2025-01-05
guitar-gear=2025-01-07
```

### Learned Sources: `topics/claude-code/learned.yaml`
```yaml
reliable:
  - url: code.claude.com/docs
    quality: high
  - url: github.com/anthropics/claude-code/releases
    quality: high

avoid:
  - "reddit speculation"
  - "outdated 2024 articles"

good_search_terms:
  - "Claude Code MCP"
  - "Claude Code hooks"
```

### Seen Items: `topics/claude-code/seen.yaml`
```yaml
items:
  - title: "Playwright MCP integration"
    url: "https://..."
    date: 2025-01-05
  - title: "New hooks system"
    url: "https://..."
    date: 2025-01-03
```

## Scripts

### `checker.ps1` - Runs on startup, no Claude
```powershell
$root = $PSScriptRoot
$stateFile = "$root\state.txt"
$topicsDir = "$root\topics"

# Parse state.txt
$state = @{}
if (Test-Path $stateFile) {
    Get-Content $stateFile | ForEach-Object {
        $parts = $_ -split "="
        $state[$parts[0]] = [datetime]$parts[1]
    }
}

# Check each topic
$needsRun = @()
Get-ChildItem $topicsDir -Directory | ForEach-Object {
    $configPath = "$($_.FullName)\topic.yaml"
    if (Test-Path $configPath) {
        $config = Get-Content $configPath -Raw
        if ($config -match "frequency_days:\s*(\d+)") {
            $freq = [int]$matches[1]
            $lastRun = $state[$_.Name]
            $daysSince = if ($lastRun) { ((Get-Date) - $lastRun).Days } else { 999 }

            if ($daysSince -ge $freq) {
                $needsRun += $_.Name
            }
        }
    }
}

# Only call Claude if needed
if ($needsRun.Count -gt 0) {
    & "$root\researcher.ps1" -Topics $needsRun
}
```

### `researcher.ps1` - Calls Claude
```powershell
param([string[]]$Topics)

$root = $PSScriptRoot
$topicList = $Topics -join ", "

# Run Claude
Set-Location $root
claude -p "Read .claude/commands/research.md and research these topics: $topicList. Follow the instructions exactly." --allowedTools "WebSearch,WebFetch,Read,Write,Edit,Glob,Bash(powershell:*)"

# Update state.txt
$stateFile = "$root\state.txt"
$today = (Get-Date).ToString("yyyy-MM-dd")
$state = @{}

if (Test-Path $stateFile) {
    Get-Content $stateFile | ForEach-Object {
        $parts = $_ -split "="
        $state[$parts[0]] = $parts[1]
    }
}

foreach ($topic in $Topics) {
    $state[$topic] = $today
}

$state.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" } | Set-Content $stateFile
```

## Skills (Claude Instructions)

### `.claude/commands/research.md`
```markdown
---
description: Research topics and write reports
allowed-tools: WebSearch, WebFetch, Read, Write, Edit, Glob
---

You are a research assistant. For each topic provided:

1. Read `topics/{name}/topic.yaml` for config
2. Read `topics/{name}/seen.yaml` to know what's already reported
3. Read `topics/{name}/learned.yaml` for reliable sources

4. Search broadly based on the topic description (not just fixed queries)
5. Check reliable sources from learned.yaml
6. Filter out items already in seen.yaml

7. If new relevant info found:
   - Follow format in /project:write-report
   - Save to `topics/{name}/reports/{YYYY-MM-DD}.md`
   - Update `topics/{name}/seen.yaml` with new items
   - Update `topics/{name}/learned.yaml` if you found good/bad sources

8. If email.enabled in topic.yaml:
   - Note which topics need email (researcher.ps1 handles sending)
```

### `.claude/commands/write-report.md`
```markdown
---
description: Report formatting rules
---

## Format Rules
- Start with 2-sentence TL;DR
- Bullet points, not paragraphs
- Code/tool names in `backticks`
- Include "Why it matters" for each finding
- End with actionable "Try this:" items

## Structure
# {Topic} Update - {Date}

## TL;DR
{2 sentences max}

## What's New
- **{Finding 1}**: {brief description}
  - Why it matters: {impact}
- **{Finding 2}**: ...

## Sources
- [Title](url)

## Try This
- [ ] {Actionable item}
```

## Setup: Task Scheduler

```powershell
# Run once to register startup task
$action = New-ScheduledTaskAction -Execute "powershell.exe" `
    -Argument "-WindowStyle Hidden -File C:\Users\israe\Documents\ClaudePU\claude-researcher\checker.ps1"

$trigger = New-ScheduledTaskTrigger -AtStartup
$trigger.Delay = "PT2M"

Register-ScheduledTask -TaskName "ClaudeResearcherCheck" `
    -Action $action -Trigger $trigger -RunLevel Highest `
    -Description "Check if Claude research is due"
```

To remove: `Unregister-ScheduledTask -TaskName "ClaudeResearcherCheck"`

## Email (Optional)

Add to `researcher.ps1` after Claude runs:
```powershell
# Send emails for topics that have it enabled
foreach ($topic in $Topics) {
    $config = Get-Content "$root\topics\$topic\topic.yaml" -Raw | ConvertFrom-Yaml
    if ($config.email.enabled) {
        $report = Get-ChildItem "$root\topics\$topic\reports\*.md" |
                  Sort-Object LastWriteTime -Descending |
                  Select-Object -First 1

        if ($report) {
            Send-ResearchEmail -To $config.email.recipients -Report $report.FullName
        }
    }
}
```

## Manual Commands

When in Claude Code session:
- `/project:research` - Run all due topics
- `/project:research-topic claude-code` - Run specific topic
- `.\checker.ps1` - Test the checker
- `.\researcher.ps1 -Topics "claude-code"` - Force run a topic
