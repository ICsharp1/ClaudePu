# ============================================================
# Claude Researcher - Single File Installer
# Run this script to install everything automatically
# ============================================================

# Check if running as Administrator
$isAdmin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

Write-Host ""
Write-Host "=== Claude Researcher Installer ===" -ForegroundColor Cyan
Write-Host ""

if (-not $isAdmin) {
    Write-Host "WARNING: Not running as Administrator" -ForegroundColor Yellow
    Write-Host ""
    Write-Host "Task Scheduler setup requires admin privileges." -ForegroundColor Yellow
    Write-Host "You have two options:" -ForegroundColor White
    Write-Host ""
    Write-Host "  1. Continue - Install everything, skip Task Scheduler (set it up later)" -ForegroundColor White
    Write-Host "  2. Exit - Restart PowerShell as Admin and run installer again" -ForegroundColor White
    Write-Host ""
    $choice = Read-Host "Enter choice (1 or 2)"

    if ($choice -eq "2") {
        Write-Host ""
        Write-Host "To run as Admin:" -ForegroundColor Cyan
        Write-Host "  1. Right-click PowerShell" -ForegroundColor White
        Write-Host "  2. Select 'Run as Administrator'" -ForegroundColor White
        Write-Host "  3. Run: powershell -ExecutionPolicy Bypass -File `"$PSCommandPath`"" -ForegroundColor White
        Write-Host ""
        exit 0
    }

    Write-Host ""
    Write-Host "Continuing without admin privileges..." -ForegroundColor Green
    Write-Host "Task Scheduler will be skipped (you can set it up later)" -ForegroundColor Yellow
    Write-Host ""
    Start-Sleep -Seconds 2
}

# Default install location
$defaultInstallPath = "$env:LOCALAPPDATA\ClaudeResearcher"
Write-Host "Where do you want to install Claude Researcher?" -ForegroundColor Yellow
$installPath = Read-Host "Install path [$defaultInstallPath]"
if ([string]::IsNullOrWhiteSpace($installPath)) { $installPath = $defaultInstallPath }

# Reports location
$defaultReportsPath = "$env:USERPROFILE\Documents\ClaudeResearcherReports"
Write-Host ""
Write-Host "Where do you want reports saved?" -ForegroundColor Yellow
$reportsPath = Read-Host "Reports path [$defaultReportsPath]"
if ([string]::IsNullOrWhiteSpace($reportsPath)) { $reportsPath = $defaultReportsPath }

# Create directories
New-Item -ItemType Directory -Path $installPath -Force | Out-Null
New-Item -ItemType Directory -Path "$installPath\topics" -Force | Out-Null
New-Item -ItemType Directory -Path "$installPath\.claude\commands" -Force | Out-Null
New-Item -ItemType Directory -Path $reportsPath -Force | Out-Null

Write-Host "Created directories" -ForegroundColor Green

# ============================================================
# EMBEDDED FILES
# ============================================================

# --- checker.ps1 ---
$checkerContent = @'
# Claude Researcher - Checker Script
$root = $PSScriptRoot
$stateFile = "$root\state.txt"
$topicsDir = "$root\topics"
$logFile = "$root\checker.log"

function Write-Log {
    param([string]$Message)
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    "$timestamp - $Message" | Add-Content $logFile
    Write-Host $Message
}

function Test-InternetConnection {
    try {
        $response = Invoke-WebRequest -Uri "https://www.google.com" -UseBasicParsing -TimeoutSec 10 -ErrorAction Stop
        return $response.StatusCode -eq 200
    } catch {
        return $false
    }
}

function Wait-ForInternet {
    param(
        [int]$MaxRetries = 3,
        [int]$WaitSeconds = 300  # 5 minutes
    )

    for ($i = 1; $i -le $MaxRetries; $i++) {
        if (Test-InternetConnection) {
            Write-Log "Internet connection available"
            return $true
        }

        if ($i -lt $MaxRetries) {
            Write-Log "No internet connection (attempt $i/$MaxRetries). Waiting $($WaitSeconds/60) minutes..."
            Start-Sleep -Seconds $WaitSeconds
        }
    }

    Write-Log "No internet connection after $MaxRetries attempts. Giving up."
    return $false
}

Write-Log "Checker started"

# Wait for internet before proceeding
if (-not (Wait-ForInternet)) {
    Write-Log "Checker finished (no internet)"
    exit 0
}

$state = @{}
if (Test-Path $stateFile) {
    Get-Content $stateFile | Where-Object { $_ -match "=" } | ForEach-Object {
        $parts = $_ -split "="
        if ($parts.Count -eq 2) {
            try { $state[$parts[0].Trim()] = [datetime]$parts[1].Trim() } catch {}
        }
    }
}

$needsRun = @()
if (Test-Path $topicsDir) {
    Get-ChildItem $topicsDir -Directory | ForEach-Object {
        $topicName = $_.Name
        $configPath = "$($_.FullName)\topic.yaml"
        if (Test-Path $configPath) {
            $config = Get-Content $configPath -Raw
            $enabled = -not ($config -match "enabled:\s*(false|no)")
            if ($enabled -and $config -match "frequency_days:\s*(\d+)") {
                $freq = [int]$matches[1]
                $lastRun = $state[$topicName]
                $daysSince = if ($lastRun) { ((Get-Date) - $lastRun).Days } else { 999 }
                Write-Log "Topic '$topicName': last run $daysSince days ago, frequency $freq days"
                if ($daysSince -ge $freq) { $needsRun += $topicName }
            }
        }
    }
}

if ($needsRun.Count -gt 0) {
    Write-Log "Topics due: $($needsRun -join ', ')"
    & "$root\researcher.ps1" -Topics $needsRun
} else {
    Write-Log "Nothing due today"
}
Write-Log "Checker finished"
'@

# --- researcher.ps1 ---
$researcherContent = @'
# Claude Researcher - Main Script
param([Parameter(Mandatory=$true)][string[]]$Topics)

$root = $PSScriptRoot
$stateFile = "$root\state.txt"
$configFile = "$root\config.yaml"
$logFile = "$root\researcher.log"

function Write-Log {
    param([string]$Message)
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    "$timestamp - $Message" | Add-Content $logFile
    Write-Host $Message
}

function Get-YamlValue {
    param([string]$Content, [string]$Key)
    if ($Content -match "(?m)^\s*${Key}\s*:\s*(.+)$") { return $matches[1].Trim().Trim('"').Trim("'") }
    return $null
}

function Get-YamlList {
    param([string]$Content, [string]$Key)
    $list = @()
    if ($Content -match "(?s)${Key}\s*:\s*\n((?:\s*-\s*.+\n?)+)") {
        $matches[1] -split "`n" | ForEach-Object {
            if ($_ -match "^\s*-\s*(.+)$") { $list += $matches[1].Trim() }
        }
    }
    return $list
}

function Get-Config {
    if (-not (Test-Path $configFile)) { return $null }
    $config = Get-Content $configFile -Raw
    return @{
        reports_path = Get-YamlValue $config "reports_path"
        smtp_enabled = (Get-YamlValue $config "enabled") -eq "true"
        smtp_server = Get-YamlValue $config "server"
        smtp_port = [int](Get-YamlValue $config "port")
        smtp_user = Get-YamlValue $config "user"
        smtp_password_env = Get-YamlValue $config "password_env"
    }
}

function Convert-MarkdownToHtml {
    param([string]$Markdown)
    $html = $Markdown
    $html = $html -replace "(?m)^### (.+)$", '<h3>$1</h3>'
    $html = $html -replace "(?m)^## (.+)$", '<h2>$1</h2>'
    $html = $html -replace "(?m)^# (.+)$", '<h1>$1</h1>'
    $html = $html -replace "\*\*([^\*]+)\*\*", '<strong>$1</strong>'
    $html = $html -replace "``([^``]+)``", '<code style="background:#f4f4f4;padding:2px 6px;border-radius:3px;">$1</code>'
    $html = $html -replace "\[([^\]]+)\]\(([^\)]+)\)", '<a href="$2" style="color:#007acc;">$1</a>'
    $lines = $html -split "`n"
    $result = @()
    $inList = $false
    foreach ($line in $lines) {
        if ($line -match "^\s*- (.+)$") {
            if (-not $inList) { $result += '<ul style="padding-left:20px;margin:10px 0;">'; $inList = $true }
            $result += "<li style='margin:5px 0;'>$($matches[1])</li>"
        } else {
            if ($inList) { $result += '</ul>'; $inList = $false }
            $result += $line
        }
    }
    if ($inList) { $result += '</ul>' }
    $html = $result -join "`n"
    $html = $html -replace "(?m)^---+$", '<hr style="border:none;border-top:1px solid #ddd;margin:20px 0;">'
    return $html
}

function Send-ResearchEmail {
    param([string]$Topic, [string]$ReportPath, [string[]]$Recipients, [hashtable]$Config)
    try {
        $reportContent = Get-Content $ReportPath -Raw -Encoding UTF8
        $reportDate = (Get-Item $ReportPath).BaseName
        $subject = "[$Topic] Research Update - $reportDate"
        if ($reportContent -match "## TL;DR\s*\n(.+)") {
            $tldr = $matches[1].Trim()
            if ($tldr.Length -gt 60) { $tldr = $tldr.Substring(0, 57) + "..." }
            $subject = "[$Topic] $tldr"
        }
        $htmlContent = Convert-MarkdownToHtml $reportContent
        $htmlBody = "<!DOCTYPE html><html><head><meta charset=`"utf-8`"></head><body style=`"font-family: -apple-system, BlinkMacSystemFont, Segoe UI, Roboto, sans-serif; line-height: 1.6; max-width: 600px; margin: 0 auto; padding: 20px; color: #333;`">$htmlContent</body></html>"
        $password = [Environment]::GetEnvironmentVariable($Config.smtp_password_env, "User")
        if (-not $password) { $password = [Environment]::GetEnvironmentVariable($Config.smtp_password_env, "Machine") }
        if (-not $password) { Write-Log "ERROR: SMTP password not found"; return $false }
        $securePassword = ConvertTo-SecureString $password -AsPlainText -Force
        $credential = New-Object System.Management.Automation.PSCredential($Config.smtp_user, $securePassword)
        Send-MailMessage -From $Config.smtp_user -To $Recipients -Subject $subject -Body $htmlBody -BodyAsHtml -SmtpServer $Config.smtp_server -Port $Config.smtp_port -UseSsl -Credential $credential -Encoding UTF8 -ErrorAction Stop
        Write-Log "Email sent to $($Recipients -join ', ')"
        return $true
    } catch {
        Write-Log "ERROR sending email: $($_.Exception.Message)"
        return $false
    }
}

Write-Log "Researcher started for topics: $($Topics -join ', ')"
$config = Get-Config
if (-not $config) { Write-Log "ERROR: config.yaml not found"; exit 1 }
$reportsPath = $config.reports_path
$today = (Get-Date).ToString("yyyy-MM-dd")
$topicList = $Topics -join ", "

$prompt = @"
Read the file .claude/commands/research.md and follow those instructions exactly.
Research these topics: $topicList
IMPORTANT - Report paths:
- Save reports to: $reportsPath\{topic-name}\{date}.md
- Topic configs are in: topics\{topic-name}\
Remember:
- Only create a report if there is something genuinely important
- If nothing significant found, do NOT create a report file
- Follow the short format in .claude/commands/write-report.md
- Update seen.yaml only if you wrote a report
"@

Write-Log "Calling Claude..."
Set-Location $root
try { claude -p $prompt --allowedTools "WebSearch,WebFetch,Read,Write,Edit,Glob,Bash(mkdir:*)"; Write-Log "Claude completed" }
catch { Write-Log "Claude failed: $_"; exit 1 }

$state = @{}
if (Test-Path $stateFile) {
    Get-Content $stateFile | Where-Object { $_ -match "=" } | ForEach-Object {
        $parts = $_ -split "="
        if ($parts.Count -eq 2) { $state[$parts[0].Trim()] = $parts[1].Trim() }
    }
}

foreach ($topic in $Topics) {
    $reportDir = Join-Path $reportsPath $topic
    $reportPath = Join-Path $reportDir "$today.md"
    if (Test-Path $reportPath) {
        $state[$topic] = $today
        Write-Log "Report created for '$topic'"
        $topicConfigPath = "$root\topics\$topic\topic.yaml"
        if ((Test-Path $topicConfigPath) -and $config.smtp_enabled) {
            $topicConfig = Get-Content $topicConfigPath -Raw
            $emailEnabled = $topicConfig -match "email:" -and $topicConfig -match "enabled:\s*true"
            if ($emailEnabled) {
                $recipients = Get-YamlList $topicConfig "recipients"
                if ($recipients.Count -gt 0) {
                    Write-Log "Sending email to: $($recipients -join ', ')"
                    Send-ResearchEmail -Topic $topic -ReportPath $reportPath -Recipients $recipients -Config $config
                }
            }
        }
    } else { Write-Log "No report for '$topic' - nothing significant found" }
}
$state.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" } | Set-Content $stateFile
Write-Log "Researcher finished"
'@

# --- .claude/commands/research.md ---
$researchSkill = @'
---
description: Research a topic and write a report. Use /project:research topic-name
argument-hint: [topic-name]
allowed-tools: WebSearch, WebFetch, Read, Write, Edit, Glob, Bash(mkdir:*)
---

# Research Instructions

You are a research assistant for a power user. Be extremely selective AND fact-check everything.

**Topic to research:** $ARGUMENTS (if empty, research all due topics)

**Reports path:** Read from `config.yaml` -> `reports_path`

## CRITICAL: Fact-Checking Rules

**Before including ANY item, you MUST:**
1. Verify it exists from at least 2 independent sources
2. For repos/models: actually check they exist on GitHub/HuggingFace via WebFetch
3. For benchmarks/stats: confirm the exact numbers from official sources only
4. For releases: verify the release date and version from official changelog/blog
5. If you cannot verify something - DO NOT INCLUDE IT

**NEVER:**
- Make up benchmark scores
- Include models/repos you have not verified exist
- Trust random blog posts without checking primary sources
- Include announced things that are not actually released yet
- Guess at pricing, parameters, or performance numbers

**If in doubt - leave it out.**

## For Each Topic:

### Step 1: Load Context
- Read `topics/{name}/topic.yaml` for config
- Read `topics/{name}/seen.yaml` to skip old news
- Read `topics/{name}/learned.yaml` for sources
- Read `topics/{name}/feedback.yaml` for user preferences (if exists)

### Step 2: Search and Verify
- Search broadly first
- For each potential finding:
  - Find the PRIMARY source (official blog, GitHub, HuggingFace)
  - WebFetch the primary source to confirm details
  - Cross-check with at least one other source
- Only proceed with verified information

### Step 3: Filter Ruthlessly

**INCLUDE only if:**
- Verified from primary source
- New major feature that changes workflows
- New tool/repo that EXISTS and is genuinely useful
- Breaking change or security fix
- Significant performance improvement with VERIFIED benchmarks

**SKIP:**
- Anything you cannot verify from primary source
- Rumors, announcements without releases
- Minor updates, bug fixes, docs
- Already in seen.yaml

### Step 4: Decision Point

**If you found 1+ verified important items:**
- Write report following `.claude/commands/write-report.md`
- Only include facts you personally verified via WebFetch
- Save to the reports path specified in the prompt
- Update seen.yaml and learned.yaml

**If nothing verified/important found:**
- Do NOT create a report file
- Log: "No significant updates for {topic}"

## Quality Bar
Two questions before including anything:
1. "Did I verify this from the primary source?"
2. "Would a power user actually change their workflow because of this?"

Both must be YES.

## Using Feedback

If `feedback.yaml` exists:

### First: Process new_feedback
If there's a `new_feedback:` section with entries, process it BEFORE researching:
1. Read each entry (they have timestamps and types like MORE/LESS/RATING/NOTE)
2. Move them to the appropriate sections:
   - `MORE:` entries → add to `more:` list
   - `LESS:` entries → add to `less:` list
   - `RATING:` entries → add to `ratings:` list
   - `NOTE:` entries → incorporate into `notes:` section
3. Clear the `new_feedback:` section (set to empty `[]`)
4. Save the cleaned-up feedback.yaml

### Then: Apply feedback to research
- **more**: Prioritize finding items matching these preferences
- **less**: Skip or deprioritize items matching these
- **notes**: General guidance on what the user values
- **ratings**: Learn from past report feedback - if user rated something bad, adjust accordingly

### After research: Update learned.yaml
- Sources that had good/verified info → add to `reliable`
- Sources with clickbait/unverified info → add to `avoid`
- Search terms that found good results → add to `good_search_terms`
'@

# --- .claude/commands/write-report.md ---
$writeReportSkill = @'
---
description: Format a research report. Called by /project:research
allowed-tools: Write, Read
---

# Report Format

Maximum 15-20 lines. Only the essentials.

```markdown
# {Topic} - {YYYY-MM-DD}

## TL;DR
{1 sentence. What is the one thing to know?}

## What is New
- **{Thing}**: {One line description} - [link]
- **{Thing}**: {One line description} - [link]

## Tools/Repos Worth Checking
- [{repo-name}](url) - {Why it is useful, one line}

## Try Now
- {One concrete action}
```

## Rules

1. **Max 5 items total** - If you have more, pick the best 5
2. **One line per item** - No paragraphs
3. **Links inline** - Not a separate sources section
4. **Tools/Repos section** - Only if you found something genuinely useful
5. **Try Now** - One action, not a checklist
6. **No fluff** - No footer, no empty sections
'@

# --- .claude/commands/add-topic.md ---
$addTopicSkill = @'
---
description: Add a new research topic. Use /project:add-topic or run add-topic.ps1
argument-hint: [topic-name]
allowed-tools: Read, Write, Bash(mkdir:*)
---

Help the user create a new research topic. Ask questions one at a time.

## Step 1: Read config to get reports path
Read `config.yaml` to get the `reports_path`.

## Step 2: Ask for topic details (one at a time)

1. **Topic name** - folder name, use kebab-case (e.g., `ai-models`, `web-dev-tools`)
2. **Description** - what to track and why (be detailed, this guides the search)
3. **Seed queries** - 2-4 starting search queries
4. **Keywords** - what makes something relevant to this topic
5. **Frequency** - how often to check in days (default: 3)

## Step 3: Ask about email notifications

Ask: "Do you want email notifications for this topic? (yes/no)"

If yes:
- Ask: "Enter email addresses (one per line, empty line when done):"
- Collect ALL email addresses they provide
- Can be 1 or many

## Step 4: Create the files

1. Create folder: `topics/{name}/`
2. Create reports folder at: `{reports_path}/{name}/`

3. Create `topics/{name}/topic.yaml`:
```yaml
name: {Friendly Name}
enabled: true
frequency_days: {frequency}

description: |
  {Their description}

seed_queries:
  - "{query1}"
  - "{query2}"

keywords:
  - {keyword1}
  - {keyword2}

email:
  enabled: {true/false}
  recipients:
    - {email1}
    - {email2}
```

4. Create `topics/{name}/learned.yaml`:
```yaml
reliable: []
avoid: []
good_search_terms: []
```

5. Create `topics/{name}/seen.yaml`:
```yaml
items: []
```

## Step 5: Confirm

Tell the user:
- Topic "{name}" created successfully
- Reports will be saved to: {reports_path}/{name}/
- Email notifications: {enabled/disabled}
- To run now: `.\researcher.ps1 -Topics "{name}"`
'@

# --- add-topic.ps1 ---
$addTopicScript = @'
# Claude Researcher - Add Topic
# Collects info then passes to Claude to create the topic

$root = $PSScriptRoot
$configFile = "$root\config.yaml"

if (-not (Test-Path $configFile)) {
    Write-Host "ERROR: config.yaml not found. Run installer first." -ForegroundColor Red
    exit 1
}

Write-Host ""
Write-Host "=== Add New Topic ===" -ForegroundColor Cyan
Write-Host ""

# Topic name
Write-Host "Topic name (kebab-case, e.g., ai-models, web-dev-tools):" -ForegroundColor Yellow
$topicName = Read-Host
if ([string]::IsNullOrWhiteSpace($topicName)) { Write-Host "Cancelled." -ForegroundColor Red; exit }
$topicName = $topicName.ToLower() -replace '\s+', '-'

if (Test-Path "$root\topics\$topicName") {
    Write-Host "Topic '$topicName' already exists!" -ForegroundColor Red
    exit 1
}

# Friendly name
Write-Host ""
Write-Host "Friendly name (e.g., 'AI Models', 'Web Dev Tools'):" -ForegroundColor Yellow
$friendlyName = Read-Host
if ([string]::IsNullOrWhiteSpace($friendlyName)) { $friendlyName = $topicName }

# Description
Write-Host ""
Write-Host "Description (what to track and why - be detailed):" -ForegroundColor Yellow
$description = Read-Host

# Seed queries
Write-Host ""
Write-Host "Seed search queries (comma-separated):" -ForegroundColor Yellow
$queriesInput = Read-Host

# Keywords
Write-Host ""
Write-Host "Keywords to look for (comma-separated):" -ForegroundColor Yellow
$keywordsInput = Read-Host

# Frequency
Write-Host ""
Write-Host "Check frequency in days (default: 3):" -ForegroundColor Yellow
$freqInput = Read-Host
$frequency = if ([string]::IsNullOrWhiteSpace($freqInput)) { 3 } else { $freqInput }

# Email
Write-Host ""
Write-Host "Enable email notifications? (y/n):" -ForegroundColor Yellow
$emailEnabled = Read-Host
$recipientsList = ""

if ($emailEnabled -eq 'y' -or $emailEnabled -eq 'Y') {
    Write-Host ""
    Write-Host "Enter email addresses (one per line, empty line when done):" -ForegroundColor Yellow
    $recipients = @()
    while ($true) {
        $email = Read-Host
        if ([string]::IsNullOrWhiteSpace($email)) { break }
        $recipients += $email
    }
    $recipientsList = $recipients -join ", "
    $emailEnabledText = "yes"
} else {
    $emailEnabledText = "no"
}

# Build prompt for Claude
Write-Host ""
Write-Host "Creating topic with Claude..." -ForegroundColor Cyan

$prompt = @"
Create a new research topic with these details:

Topic name (folder): $topicName
Friendly name: $friendlyName
Description: $description
Seed queries: $queriesInput
Keywords: $keywordsInput
Frequency: $frequency days
Email enabled: $emailEnabledText
Email recipients: $recipientsList

Read config.yaml to get the reports_path.

Create these files and folders:
1. Create folder: topics/$topicName/
2. Create reports folder at: {reports_path}/$topicName/
3. Create topics/$topicName/topic.yaml with proper YAML structure
4. Create topics/$topicName/learned.yaml with empty reliable/avoid/good_search_terms lists
5. Create topics/$topicName/seen.yaml with empty items list
6. Create topics/$topicName/feedback.yaml with template for user preferences (more/less/notes/ratings)

Make sure the YAML is properly formatted. For the description in topic.yaml, make it detailed and useful for guiding research - expand on what the user provided if needed.

After creating, confirm what was created.
"@

Set-Location $root
claude -p $prompt --allowedTools "Read,Write,Bash(mkdir:*)"

Write-Host ""
Write-Host "To run research now:" -ForegroundColor Yellow
Write-Host "  powershell -File `"$root\researcher.ps1`" -Topics `"$topicName`"" -ForegroundColor White
Write-Host ""
'@

# --- feedback.ps1 ---
$feedbackScript = @'
# Claude Researcher - Feedback Script
# Run this to give feedback and improve future research

$root = $PSScriptRoot
$topicsDir = "$root\topics"

Write-Host ""
Write-Host "=== Give Feedback ===" -ForegroundColor Cyan
Write-Host ""

# List topics
$topics = Get-ChildItem $topicsDir -Directory | Select-Object -ExpandProperty Name
if ($topics.Count -eq 0) {
    Write-Host "No topics found. Add a topic first." -ForegroundColor Red
    exit 1
}

Write-Host "Available topics:" -ForegroundColor Yellow
for ($i = 0; $i -lt $topics.Count; $i++) {
    Write-Host "  $($i + 1). $($topics[$i])" -ForegroundColor White
}
Write-Host ""
$selection = Read-Host "Select topic number"
$topicIndex = [int]$selection - 1

if ($topicIndex -lt 0 -or $topicIndex -ge $topics.Count) {
    Write-Host "Invalid selection." -ForegroundColor Red
    exit 1
}

$topicName = $topics[$topicIndex]
$feedbackFile = "$topicsDir\$topicName\feedback.yaml"

# Create feedback file if needed
if (-not (Test-Path $feedbackFile)) {
    @"
# Feedback for Claude Researcher
more: []
less: []
notes: ""
ratings: []
new_feedback: []
"@ | Set-Content $feedbackFile -Encoding UTF8
}

Write-Host ""
Write-Host "Topic: $topicName" -ForegroundColor Green
Write-Host ""
Write-Host "What kind of feedback?" -ForegroundColor Yellow
Write-Host "  1. I want MORE of something"
Write-Host "  2. I want LESS of something"
Write-Host "  3. Rate a recent report"
Write-Host "  4. General note/suggestion"
Write-Host ""
$feedbackType = Read-Host "Select (1-4)"

$timestamp = Get-Date -Format "yyyy-MM-dd HH:mm"
$feedbackEntry = ""

switch ($feedbackType) {
    "1" {
        Write-Host ""
        Write-Host "What do you want MORE of?" -ForegroundColor Yellow
        $input = Read-Host
        if ($input) { $feedbackEntry = "  - `"[$timestamp] MORE: $input`"" }
    }
    "2" {
        Write-Host ""
        Write-Host "What do you want LESS of?" -ForegroundColor Yellow
        $input = Read-Host
        if ($input) { $feedbackEntry = "  - `"[$timestamp] LESS: $input`"" }
    }
    "3" {
        Write-Host ""
        Write-Host "Report date? (e.g., 2026-01-08)" -ForegroundColor Yellow
        $reportDate = Read-Host
        Write-Host "Rating? (good/bad/too long/etc)" -ForegroundColor Yellow
        $rating = Read-Host
        if ($reportDate -and $rating) { $feedbackEntry = "  - `"[$timestamp] RATING $reportDate : $rating`"" }
    }
    "4" {
        Write-Host ""
        Write-Host "Your note:" -ForegroundColor Yellow
        $input = Read-Host
        if ($input) { $feedbackEntry = "  - `"[$timestamp] NOTE: $input`"" }
    }
    default { Write-Host "Invalid selection." -ForegroundColor Red; exit 1 }
}

if ($feedbackEntry) {
    $content = Get-Content $feedbackFile -Raw
    if ($content -match "new_feedback:") {
        $content = $content -replace "(new_feedback:\s*\[?\]?)", "new_feedback:`n$feedbackEntry"
    } else {
        $content = $content.TrimEnd() + "`n`nnew_feedback:`n$feedbackEntry`n"
    }
    $content | Set-Content $feedbackFile -Encoding UTF8
    Write-Host ""
    Write-Host "Feedback saved! Claude will process it on next run." -ForegroundColor Green
}

Write-Host ""
Write-Host "Feedback file (for manual editing):" -ForegroundColor Yellow
Write-Host "  $feedbackFile" -ForegroundColor Cyan
Write-Host ""
'@

# --- uninstall.ps1 ---
$uninstallScript = @'
# Claude Researcher - Uninstaller
# Removes Task Scheduler task and all files

$root = $PSScriptRoot
$configFile = "$root\config.yaml"

function Get-YamlValue {
    param([string]$Content, [string]$Key)
    if ($Content -match "(?m)^\s*${Key}\s*:\s*(.+)$") { return $matches[1].Trim().Trim('"').Trim("'") }
    return $null
}

Write-Host ""
Write-Host "=== Claude Researcher Uninstaller ===" -ForegroundColor Cyan
Write-Host ""

# Get reports path from config
$reportsPath = $null
if (Test-Path $configFile) {
    $config = Get-Content $configFile -Raw
    $reportsPath = Get-YamlValue $config "reports_path"
}

Write-Host "This will remove:" -ForegroundColor Yellow
Write-Host "  - Task Scheduler task (ClaudeResearcherCheck)" -ForegroundColor White
Write-Host "  - All files in: $root" -ForegroundColor White
if ($reportsPath) {
    Write-Host "  - (Optional) Reports in: $reportsPath" -ForegroundColor White
}
Write-Host ""
Write-Host "Are you sure? (yes/no):" -ForegroundColor Red
$confirm = Read-Host

if ($confirm -ne 'yes') {
    Write-Host "Cancelled." -ForegroundColor Yellow
    exit
}

# Remove Task Scheduler
Write-Host ""
Write-Host "Removing Task Scheduler task..." -ForegroundColor Yellow
try {
    Unregister-ScheduledTask -TaskName "ClaudeResearcherCheck" -Confirm:$false -ErrorAction SilentlyContinue
    Write-Host "Task removed" -ForegroundColor Green
} catch {
    Write-Host "Task not found or could not be removed (may need Admin)" -ForegroundColor Yellow
}

# Remove environment variable
Write-Host "Removing SMTP password from environment..." -ForegroundColor Yellow
[Environment]::SetEnvironmentVariable("SMTP_PASSWORD", $null, "User")
Write-Host "Environment variable removed" -ForegroundColor Green

# Ask about reports
if ($reportsPath -and (Test-Path $reportsPath)) {
    Write-Host ""
    Write-Host "Delete reports folder too? ($reportsPath) (y/n):" -ForegroundColor Yellow
    $deleteReports = Read-Host
    if ($deleteReports -eq 'y' -or $deleteReports -eq 'Y') {
        Remove-Item -Path $reportsPath -Recurse -Force
        Write-Host "Reports deleted" -ForegroundColor Green
    } else {
        Write-Host "Reports kept at: $reportsPath" -ForegroundColor White
    }
}

# Remove install folder (need to copy uninstaller out first)
Write-Host ""
Write-Host "Removing installation folder..." -ForegroundColor Yellow
$tempScript = "$env:TEMP\claude-researcher-cleanup.ps1"
@"
Start-Sleep -Seconds 2
Remove-Item -Path "$root" -Recurse -Force
Write-Host "Installation folder removed" -ForegroundColor Green
Write-Host ""
Write-Host "Claude Researcher has been uninstalled." -ForegroundColor Cyan
Start-Sleep -Seconds 3
"@ | Set-Content $tempScript -Encoding UTF8

Start-Process powershell -ArgumentList "-ExecutionPolicy Bypass -File `"$tempScript`"" -WindowStyle Normal
Write-Host "Cleanup scheduled. Goodbye!" -ForegroundColor Cyan
exit
'@

# --- guide.md ---
$guideContent = @'
# Claude Researcher - Quick Guide

## Commands

```powershell
# Add a new topic
powershell -File "INSTALLPATH\add-topic.ps1"

# Run research manually
powershell -File "INSTALLPATH\researcher.ps1" -Topics "topic-name"

# Give feedback to improve results
powershell -File "INSTALLPATH\feedback.ps1"

# Check what's due (runs automatically)
powershell -File "INSTALLPATH\checker.ps1"

# Uninstall
powershell -File "INSTALLPATH\uninstall.ps1"
```

## How It Works

1. **Checker** runs automatically on startup/daily
2. Checks each topic's `frequency_days` vs last run date
3. If due, calls **Researcher** which uses Claude to search the web
4. Reports saved to your reports folder as markdown
5. Optional email notification sent

## Files (per topic)

| File | Purpose |
|------|---------|
| `topic.yaml` | Name, description, frequency, email settings |
| `seen.yaml` | Items already reported (avoid duplicates) |
| `learned.yaml` | Good/bad sources Claude discovered |
| `feedback.yaml` | Your preferences (run feedback.ps1 to add) |

## Tips

- **Improve results:** Run `feedback.ps1` after reading reports
- **Manual run:** Use `researcher.ps1 -Topics "name"` anytime
- **Multiple topics:** `-Topics "topic1","topic2"`
- **Logs:** Check `checker.log` and `researcher.log` for issues

## Locations

- **Install:** INSTALLPATH
- **Reports:** REPORTSPATH
- **Feedback file:** `INSTALLPATH\topics\{name}\feedback.yaml`
'@

# ============================================================
# WRITE ALL FILES
# ============================================================

$checkerContent | Set-Content "$installPath\checker.ps1" -Encoding UTF8
$researcherContent | Set-Content "$installPath\researcher.ps1" -Encoding UTF8
$addTopicScript | Set-Content "$installPath\add-topic.ps1" -Encoding UTF8
$feedbackScript | Set-Content "$installPath\feedback.ps1" -Encoding UTF8
$uninstallScript | Set-Content "$installPath\uninstall.ps1" -Encoding UTF8
$guideContent.Replace("INSTALLPATH", $installPath).Replace("REPORTSPATH", $reportsPath) | Set-Content "$installPath\guide.md" -Encoding UTF8
$researchSkill | Set-Content "$installPath\.claude\commands\research.md" -Encoding UTF8
$writeReportSkill | Set-Content "$installPath\.claude\commands\write-report.md" -Encoding UTF8
$addTopicSkill | Set-Content "$installPath\.claude\commands\add-topic.md" -Encoding UTF8
"" | Set-Content "$installPath\state.txt" -Encoding UTF8

Write-Host "Extracted all files" -ForegroundColor Green

# ============================================================
# SMTP SETUP
# ============================================================

Write-Host ""
Write-Host "Do you want to set up email notifications? (y/n)" -ForegroundColor Yellow
$setupEmail = Read-Host

if ($setupEmail -eq 'y' -or $setupEmail -eq 'Y') {
    $smtpEmail = Read-Host "SMTP Email (e.g., yourname@gmail.com)"
    $smtpPassword = Read-Host "App Password" -AsSecureString
    $smtpPasswordPlain = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($smtpPassword))
    [Environment]::SetEnvironmentVariable("SMTP_PASSWORD", $smtpPasswordPlain, "User")
    Write-Host "SMTP password saved" -ForegroundColor Green
    $smtpEnabled = "true"
} else {
    $smtpEmail = ""
    $smtpEnabled = "false"
}

# ============================================================
# CONFIG FILE
# ============================================================

$configContent = @"
reports_path: $reportsPath

defaults:
  frequency_days: 3

smtp:
  enabled: $smtpEnabled
  server: smtp.gmail.com
  port: 587
  user: $smtpEmail
  password_env: SMTP_PASSWORD
"@

$configContent | Set-Content "$installPath\config.yaml" -Encoding UTF8
Write-Host "Config saved" -ForegroundColor Green

# ============================================================
# TASK SCHEDULER
# ============================================================

Write-Host ""
if ($isAdmin) {
    Write-Host "Run automatically on startup? (y/n)" -ForegroundColor Yellow
    $setupScheduler = Read-Host
} else {
    Write-Host "Skipping Task Scheduler setup (requires admin)" -ForegroundColor Yellow
    $setupScheduler = 'n'
}

# Always create setup-scheduler.ps1 for later use
$schedulerScript = @"
# Run as Admin to set up Task Scheduler
`$installPath = "$installPath"
Unregister-ScheduledTask -TaskName "ClaudeResearcherCheck" -Confirm:`$false -ErrorAction SilentlyContinue
`$action = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-WindowStyle Hidden -ExecutionPolicy Bypass -File `"`$installPath\checker.ps1`""

`$triggerStartup = New-ScheduledTaskTrigger -AtStartup
`$triggerStartup.Delay = "PT2M"
`$triggerDaily = New-ScheduledTaskTrigger -Daily -At "10:00AM"

`$stateChangeTrigger = Get-CimClass -ClassName MSFT_TaskSessionStateChangeTrigger -Namespace Root/Microsoft/Windows/TaskScheduler
`$triggerUnlock = New-CimInstance -CimClass `$stateChangeTrigger -ClientOnly
`$triggerUnlock.StateChange = 8
`$triggerUnlock.Delay = "PT1M"

`$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -DontStopOnIdleEnd
Register-ScheduledTask -TaskName "ClaudeResearcherCheck" -Action `$action -Trigger @(`$triggerStartup, `$triggerDaily, `$triggerUnlock) -Settings `$settings -Description "Claude Researcher" -RunLevel Highest -Force
Write-Host "Task Scheduler configured!" -ForegroundColor Green
"@
$schedulerScript | Set-Content "$installPath\setup-scheduler.ps1" -Encoding UTF8

if ($setupScheduler -eq 'y' -or $setupScheduler -eq 'Y') {
    try {
        Unregister-ScheduledTask -TaskName "ClaudeResearcherCheck" -Confirm:$false -ErrorAction SilentlyContinue
        $action = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-WindowStyle Hidden -ExecutionPolicy Bypass -File `"$installPath\checker.ps1`""

        # Multiple triggers: startup, daily at 10am, and on workstation unlock (hibernate resume)
        $triggerStartup = New-ScheduledTaskTrigger -AtStartup
        $triggerStartup.Delay = "PT2M"
        $triggerDaily = New-ScheduledTaskTrigger -Daily -At "10:00AM"

        # Workstation unlock trigger (handles hibernate/sleep resume)
        $stateChangeTrigger = Get-CimClass -ClassName MSFT_TaskSessionStateChangeTrigger -Namespace Root/Microsoft/Windows/TaskScheduler
        $triggerUnlock = New-CimInstance -CimClass $stateChangeTrigger -ClientOnly
        $triggerUnlock.StateChange = 8  # Session unlock
        $triggerUnlock.Delay = "PT1M"   # 1 minute delay after unlock

        $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -DontStopOnIdleEnd
        Register-ScheduledTask -TaskName "ClaudeResearcherCheck" -Action $action -Trigger @($triggerStartup, $triggerDaily, $triggerUnlock) -Settings $settings -Description "Claude Researcher - checks on startup, daily, and after unlock" -RunLevel Highest -Force -ErrorAction Stop | Out-Null
        Write-Host "Task Scheduler configured (startup + daily 10am + after unlock)" -ForegroundColor Green
    } catch {
        Write-Host ""
        Write-Host "Could not set up Task Scheduler (requires Admin)" -ForegroundColor Red
        Write-Host "To set it up later, run PowerShell as Admin and execute:" -ForegroundColor Yellow
        Write-Host "  powershell -ExecutionPolicy Bypass -File `"$installPath\setup-scheduler.ps1`"" -ForegroundColor White
    }
}

# ============================================================
# DONE
# ============================================================

Write-Host ""
Write-Host "=== Installation Complete ===" -ForegroundColor Cyan
Write-Host ""
Write-Host "Installed to: $installPath" -ForegroundColor White
Write-Host "Reports path: $reportsPath" -ForegroundColor White

if (-not $isAdmin -and ($setupScheduler -ne 'y' -and $setupScheduler -ne 'Y')) {
    Write-Host ""
    Write-Host "NOTE: Task Scheduler was not configured (requires admin)" -ForegroundColor Yellow
    Write-Host "To enable automatic research, run PowerShell as Admin and execute:" -ForegroundColor Yellow
    Write-Host "  powershell -ExecutionPolicy Bypass -File `"$installPath\setup-scheduler.ps1`"" -ForegroundColor White
}

Write-Host ""
Write-Host "Available commands:" -ForegroundColor Yellow
Write-Host "  powershell -File `"$installPath\add-topic.ps1`"" -ForegroundColor White
Write-Host "  powershell -File `"$installPath\feedback.ps1`"" -ForegroundColor White
Write-Host "  powershell -File `"$installPath\researcher.ps1`" -Topics `"topic-name`"" -ForegroundColor White
Write-Host "  powershell -File `"$installPath\checker.ps1`"" -ForegroundColor White
Write-Host "  powershell -File `"$installPath\uninstall.ps1`"" -ForegroundColor White
Write-Host ""
Write-Host "To get started, add your first topic:" -ForegroundColor Yellow
Write-Host "  powershell -File `"$installPath\add-topic.ps1`"" -ForegroundColor White
Write-Host ""
Write-Host "For help, see: $installPath\guide.md" -ForegroundColor Cyan
Write-Host ""
